#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <pthread.h>
#include <signal.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#include "moonbit.h"
#include "../background/background.h"

// 子进程：posix_spawnp 启动，标准输入、输出、错误各接一根管道。一个读线程用
// poll 同时读输出和错误，按行推进两个消息流（`@background.Stream`）；两边都读到
// 结尾后等子进程退出，以退出状态结束两个流。第一次写标准输入时启动写线程：
// 主线程把数据放进队列就返回，写线程按顺序写进管道，子进程不读时卡住的是写
// 线程而不是主线程。两个线程都只跑 C 代码。
//
// 子进程自成一个进程组（组号等于它的 pid），kill 发给整个组，连同它启动的
// 孙进程一起结束。

extern char **environ;

// 写队列里的一段数据。
typedef struct gpui_proc_chunk {
  struct gpui_proc_chunk *next;
  size_t len;
  uint8_t data[];
} gpui_proc_chunk;

typedef struct {
  pid_t pid;
  // 启动失败时的 errno，成功为 0
  int32_t error;
  // 写线程启动前归主线程，之后归写线程；-1 表示已关闭
  int stdin_fd;
  // 读线程用
  int stdout_fd;
  int stderr_fd;
  gpui_bg_stream *out;
  gpui_bg_stream *err;
  // 以下由 gpui_proc_mutex 保护
  // 读线程等到子进程退出（还没回收，pid 不会被复用）后置 1，之后不再发信号
  int32_t exited;
  // MoonBit 对象、读线程、写线程（启动后）各一份
  int32_t refs;
  // 写队列，写线程从头取
  gpui_proc_chunk *queue_head;
  gpui_proc_chunk *queue_tail;
  pthread_cond_t write_cond;
  // 写线程已启动
  int32_t writer;
  // 不再接受写入；写线程写完队列后关闭标准输入
  int32_t closing;
  // 写失败时的 errno，之后的写入都报这个错
  int32_t write_error;
} gpui_proc;

static pthread_mutex_t gpui_proc_mutex = PTHREAD_MUTEX_INITIALIZER;

static void gpui_proc_fatal(const char *message) {
  fprintf(stderr, "gpui-mbt process: %s\n", message);
  abort();
}

static void gpui_proc_release(gpui_proc *p) {
  pthread_mutex_lock(&gpui_proc_mutex);
  p->refs -= 1;
  int32_t free_it = p->refs == 0;
  pthread_mutex_unlock(&gpui_proc_mutex);
  if (free_it) {
    pthread_cond_destroy(&p->write_cond);
    free(p);
  }
}

static void gpui_proc_signal(gpui_proc *p, int sig) {
  pthread_mutex_lock(&gpui_proc_mutex);
  if (p->pid > 0 && !p->exited) {
    kill(-p->pid, sig);
  }
  pthread_mutex_unlock(&gpui_proc_mutex);
}

// 不再接受写入。写线程在跑时由它写完排队的数据再关闭标准输入，否则直接关闭。
static void gpui_proc_close_input(gpui_proc *p) {
  int fd = -1;
  pthread_mutex_lock(&gpui_proc_mutex);
  if (!p->closing) {
    p->closing = 1;
    if (p->writer) {
      pthread_cond_signal(&p->write_cond);
    } else {
      fd = p->stdin_fd;
      p->stdin_fd = -1;
    }
  }
  pthread_mutex_unlock(&gpui_proc_mutex);
  if (fd >= 0) {
    close(fd);
  }
}

// MoonBit 释放子进程对象：关闭标准输入（排队的数据照样写完），子进程读到结尾。
// 不结束子进程：调用方可能只留着输出流，继续读到子进程退出。
static void gpui_proc_finalize(void *payload) {
  gpui_proc *p = *(gpui_proc **)payload;
  gpui_proc_close_input(p);
  gpui_proc_release(p);
}

static void gpui_proc_close_pair(int fds[2]) {
  if (fds[0] >= 0) {
    close(fds[0]);
  }
  if (fds[1] >= 0) {
    close(fds[1]);
  }
}

// `argv` 是 `argc` 个以 0 结尾的 UTF-8 字符串首尾相接；`cwd` 为空表示不切换
// 目录，否则同样以 0 结尾。总是返回对象，失败时 gpui_proc_errno 不为 0。
MOONBIT_FFI_EXPORT void *gpui_proc_spawn(moonbit_bytes_t argv_bytes, int32_t argc,
                                         moonbit_bytes_t cwd) {
  gpui_proc **payload =
      (gpui_proc **)moonbit_make_external_object(gpui_proc_finalize, sizeof(gpui_proc *));
  gpui_proc *p = (gpui_proc *)calloc(1, sizeof(gpui_proc));
  if (p == NULL) {
    gpui_proc_fatal("out of memory");
  }
  p->pid = -1;
  p->stdin_fd = -1;
  p->stdout_fd = -1;
  p->stderr_fd = -1;
  p->refs = 1;
  pthread_cond_init(&p->write_cond, NULL);
  *payload = p;

  char **argv = (char **)calloc((size_t)argc + 1, sizeof(char *));
  if (argv == NULL) {
    gpui_proc_fatal("out of memory");
  }
  char *cursor = (char *)argv_bytes;
  for (int32_t i = 0; i < argc; i++) {
    argv[i] = cursor;
    cursor += strlen(cursor) + 1;
  }

  int in[2] = {-1, -1}, out[2] = {-1, -1}, err[2] = {-1, -1};
  if (pipe(in) != 0 || pipe(out) != 0 || pipe(err) != 0) {
    p->error = errno;
    gpui_proc_close_pair(in);
    gpui_proc_close_pair(out);
    gpui_proc_close_pair(err);
    free(argv);
    return payload;
  }
  // 不让同时启动的其他子进程继承这些管道，否则本进程的读端永远等不到结尾；
  // dup2 到子进程 0、1、2 号描述符时这个标记会被清掉
  int all[6] = {in[0], in[1], out[0], out[1], err[0], err[1]};
  for (int i = 0; i < 6; i++) {
    fcntl(all[i], F_SETFD, FD_CLOEXEC);
  }

  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  posix_spawn_file_actions_adddup2(&actions, in[0], 0);
  posix_spawn_file_actions_adddup2(&actions, out[1], 1);
  posix_spawn_file_actions_adddup2(&actions, err[1], 2);
  if (Moonbit_array_length(cwd) > 0) {
    posix_spawn_file_actions_addchdir_np(&actions, (const char *)cwd);
  }
  posix_spawnattr_t attr;
  posix_spawnattr_init(&attr);
  short flags = POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF;
#ifdef POSIX_SPAWN_CLOEXEC_DEFAULT
  flags |= POSIX_SPAWN_CLOEXEC_DEFAULT;
#endif
  posix_spawnattr_setflags(&attr, flags);
  posix_spawnattr_setpgroup(&attr, 0);
  sigset_t mask;
  sigemptyset(&mask);
  posix_spawnattr_setsigmask(&attr, &mask);
  sigset_t defaults;
  sigemptyset(&defaults);
  sigaddset(&defaults, SIGPIPE);
  posix_spawnattr_setsigdefault(&attr, &defaults);

  pid_t pid = -1;
  int rc = posix_spawnp(&pid, argv[0], &actions, &attr, argv, environ);
  posix_spawn_file_actions_destroy(&actions);
  posix_spawnattr_destroy(&attr);
  free(argv);
  close(in[0]);
  close(out[1]);
  close(err[1]);
  if (rc != 0) {
    p->error = rc;
    close(in[1]);
    close(out[0]);
    close(err[0]);
    return payload;
  }
  // 子进程退出后再写标准输入，不要让 SIGPIPE 结束本进程
#ifdef F_SETNOSIGPIPE
  fcntl(in[1], F_SETNOSIGPIPE, 1);
#else
  signal(SIGPIPE, SIG_IGN);
#endif
  p->pid = pid;
  p->stdin_fd = in[1];
  p->stdout_fd = out[0];
  p->stderr_fd = err[0];
  p->out = gpui_bg_stream_create();
  p->err = gpui_bg_stream_create();
  return payload;
}

MOONBIT_FFI_EXPORT int32_t gpui_proc_errno(void *object) {
  return (*(gpui_proc **)object)->error;
}

MOONBIT_FFI_EXPORT moonbit_bytes_t gpui_proc_strerror(int32_t error) {
  const char *message = strerror(error);
  size_t len = strlen(message);
  moonbit_bytes_t bytes = moonbit_make_bytes((int32_t)len, 0);
  memcpy(bytes, message, len);
  return bytes;
}

MOONBIT_FFI_EXPORT void *gpui_proc_stdout(void *object) {
  return gpui_bg_stream_object((*(gpui_proc **)object)->out);
}

MOONBIT_FFI_EXPORT void *gpui_proc_stderr(void *object) {
  return gpui_bg_stream_object((*(gpui_proc **)object)->err);
}

MOONBIT_FFI_EXPORT int32_t gpui_proc_pid(void *object) {
  return (int32_t)(*(gpui_proc **)object)->pid;
}

// ---- 读线程 ----

typedef struct {
  uint8_t *data;
  size_t len;
  size_t cap;
  // [0, scanned) 里没有换行符
  size_t scanned;
} gpui_proc_buffer;

static void gpui_proc_buffer_append(gpui_proc_buffer *b, const uint8_t *src, size_t n) {
  if (b->len + n > b->cap) {
    size_t cap = b->cap == 0 ? 4096 : b->cap;
    while (cap < b->len + n) {
      cap *= 2;
    }
    uint8_t *data = (uint8_t *)realloc(b->data, cap);
    if (data == NULL) {
      gpui_proc_fatal("out of memory");
    }
    b->data = data;
    b->cap = cap;
  }
  memcpy(b->data + b->len, src, n);
  b->len += n;
}

// 推送一行，去掉行尾的 \r（\r\n 换行）。
static void gpui_proc_push_line(gpui_bg_stream *stream, const uint8_t *line, size_t len) {
  if (len > 0 && line[len - 1] == '\r') {
    len -= 1;
  }
  gpui_bg_stream_push(stream, line, len);
}

// 推送缓冲区里所有完整的行，剩下不完整的一行移到开头。
static void gpui_proc_emit_lines(gpui_bg_stream *stream, gpui_proc_buffer *b) {
  size_t start = 0;
  for (size_t i = b->scanned; i < b->len; i++) {
    if (b->data[i] == '\n') {
      gpui_proc_push_line(stream, b->data + start, i - start);
      start = i + 1;
    }
  }
  if (start > 0) {
    memmove(b->data, b->data + start, b->len - start);
    b->len -= start;
  }
  b->scanned = b->len;
}

static void *gpui_proc_reader(void *arg) {
  gpui_proc *p = (gpui_proc *)arg;
  gpui_bg_stream *streams[2] = {p->out, p->err};
  gpui_proc_buffer buffers[2];
  memset(buffers, 0, sizeof(buffers));
  struct pollfd fds[2] = {{p->stdout_fd, POLLIN, 0}, {p->stderr_fd, POLLIN, 0}};
  int open = 2;
  static const size_t chunk_size = 64 * 1024;
  uint8_t *chunk = (uint8_t *)malloc(chunk_size);
  if (chunk == NULL) {
    gpui_proc_fatal("out of memory");
  }
  while (open > 0) {
    if (poll(fds, 2, -1) < 0) {
      if (errno == EINTR) {
        continue;
      }
      break;
    }
    for (int i = 0; i < 2; i++) {
      if (fds[i].fd < 0 || fds[i].revents == 0) {
        continue;
      }
      ssize_t n = read(fds[i].fd, chunk, chunk_size);
      if (n > 0) {
        gpui_proc_buffer_append(&buffers[i], chunk, (size_t)n);
        gpui_proc_emit_lines(streams[i], &buffers[i]);
      } else if (n == 0 || (errno != EINTR && errno != EAGAIN)) {
        // 结尾没有换行的最后一行
        if (buffers[i].len > 0) {
          gpui_proc_push_line(streams[i], buffers[i].data, buffers[i].len);
        }
        close(fds[i].fd);
        fds[i].fd = -1;
        open -= 1;
      }
    }
  }
  for (int i = 0; i < 2; i++) {
    if (fds[i].fd >= 0) {
      close(fds[i].fd);
    }
    free(buffers[i].data);
  }
  free(chunk);

  // 先等子进程退出但不回收：标记之前它的 pid 不会被复用，kill 不会发错进程
  siginfo_t info;
  while (waitid(P_PID, (id_t)p->pid, &info, WEXITED | WNOWAIT) < 0 && errno == EINTR) {
  }
  pthread_mutex_lock(&gpui_proc_mutex);
  p->exited = 1;
  pthread_mutex_unlock(&gpui_proc_mutex);
  int status = 0;
  pid_t r;
  do {
    r = waitpid(p->pid, &status, 0);
  } while (r < 0 && errno == EINTR);
  int32_t code = -1;
  if (r >= 0) {
    if (WIFEXITED(status)) {
      code = WEXITSTATUS(status);
    } else if (WIFSIGNALED(status)) {
      code = 128 + WTERMSIG(status);
    }
  }
  gpui_bg_stream_finish(p->out, code);
  gpui_bg_stream_finish(p->err, code);
  gpui_proc_release(p);
  return NULL;
}

// 启动读线程。只能在 gpui_proc_stdout / gpui_proc_stderr 之后调用一次。
MOONBIT_FFI_EXPORT void gpui_proc_start(void *object) {
  gpui_proc *p = *(gpui_proc **)object;
  pthread_mutex_lock(&gpui_proc_mutex);
  p->refs += 1;
  pthread_mutex_unlock(&gpui_proc_mutex);
  pthread_attr_t attr;
  pthread_attr_init(&attr);
  pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED);
  pthread_t thread;
  if (pthread_create(&thread, &attr, gpui_proc_reader, p) != 0) {
    gpui_proc_fatal("pthread_create failed");
  }
  pthread_attr_destroy(&attr);
}

// ---- 写线程 ----

// 把 `data` 全部写进 `fd`，阻塞到写完。成功返回 0，否则返回 errno。
static int32_t gpui_proc_write_all(int fd, const uint8_t *data, size_t len) {
  size_t done = 0;
  while (done < len) {
    ssize_t n = write(fd, data + done, len - done);
    if (n < 0) {
      if (errno == EINTR) {
        continue;
      }
      return errno;
    }
    done += (size_t)n;
  }
  return 0;
}

// 按顺序写队列里的数据，直到关闭标准输入（队列写完后）或写失败（丢掉剩下的）。
static void *gpui_proc_writer(void *arg) {
  gpui_proc *p = (gpui_proc *)arg;
  pthread_mutex_lock(&gpui_proc_mutex);
  int fd = p->stdin_fd;
  for (;;) {
    while (p->queue_head == NULL && !p->closing) {
      pthread_cond_wait(&p->write_cond, &gpui_proc_mutex);
    }
    gpui_proc_chunk *chunk = p->queue_head;
    if (chunk == NULL) {
      break;
    }
    p->queue_head = chunk->next;
    if (p->queue_head == NULL) {
      p->queue_tail = NULL;
    }
    pthread_mutex_unlock(&gpui_proc_mutex);
    int32_t error = gpui_proc_write_all(fd, chunk->data, chunk->len);
    free(chunk);
    pthread_mutex_lock(&gpui_proc_mutex);
    if (error != 0) {
      p->write_error = error;
      while (p->queue_head != NULL) {
        gpui_proc_chunk *next = p->queue_head->next;
        free(p->queue_head);
        p->queue_head = next;
      }
      p->queue_tail = NULL;
      break;
    }
  }
  p->stdin_fd = -1;
  pthread_mutex_unlock(&gpui_proc_mutex);
  close(fd);
  gpui_proc_release(p);
  return NULL;
}

// ---- 主线程上的操作 ----

// 把 `data` 复制进写队列，由写线程按顺序写进标准输入，不等待。标准输入已经
// 关闭、之前的写入失败或子进程已经退出时不写，返回 errno；否则返回 0。
MOONBIT_FFI_EXPORT int32_t gpui_proc_write(void *object, moonbit_bytes_t data) {
  gpui_proc *p = *(gpui_proc **)object;
  size_t len = (size_t)Moonbit_array_length(data);
  gpui_proc_chunk *chunk = (gpui_proc_chunk *)malloc(sizeof(gpui_proc_chunk) + len);
  if (chunk == NULL) {
    gpui_proc_fatal("out of memory");
  }
  chunk->next = NULL;
  chunk->len = len;
  memcpy(chunk->data, data, len);
  pthread_mutex_lock(&gpui_proc_mutex);
  int32_t error = p->write_error != 0 ? p->write_error
                  : p->closing        ? EBADF
                  : p->exited         ? EPIPE
                                      : 0;
  if (error == 0) {
    if (p->queue_tail != NULL) {
      p->queue_tail->next = chunk;
    } else {
      p->queue_head = chunk;
    }
    p->queue_tail = chunk;
    chunk = NULL;
    if (p->writer) {
      pthread_cond_signal(&p->write_cond);
    } else {
      p->writer = 1;
      p->refs += 1;
      pthread_attr_t attr;
      pthread_attr_init(&attr);
      pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED);
      pthread_t thread;
      if (pthread_create(&thread, &attr, gpui_proc_writer, p) != 0) {
        gpui_proc_fatal("pthread_create failed");
      }
      pthread_attr_destroy(&attr);
    }
  }
  pthread_mutex_unlock(&gpui_proc_mutex);
  free(chunk);
  return error;
}

MOONBIT_FFI_EXPORT void gpui_proc_close_stdin(void *object) {
  gpui_proc_close_input(*(gpui_proc **)object);
}

MOONBIT_FFI_EXPORT void gpui_proc_kill(void *object, int32_t sig) {
  gpui_proc_signal(*(gpui_proc **)object, sig);
}
