// 把字体文件只读映射进内存，当作 MoonBit 的 Bytes 用。
//
// 字体动辄几十上百 MB（苹方 78 MB，彩色 emoji 192 MB），整份读进堆会全部算进
// 进程的内存占用。映射进来的页面是干净的文件页，只有真正读到的部分才会调入，
// 系统需要时可以随时丢弃，不算进占用。
//
// MoonBit 的 Bytes 是一块数据前面紧挨着 8 字节的对象头（引用计数和长度）。这里
// 先占一段地址：数据前面留一块可写内存放对象头，数据区把文件映射上去。引用计数
// 写成常驻（和编译进程序的字面量一样），运行时不会去释放它；字体加载后一直用到
// 进程结束，不需要解除映射。
//
// 文件映射是只读的，Bytes 在 MoonBit 里本来也不可改。数据后面至少留一个 0 字节，
// 和运行时分配的 Bytes 一致。
//
// macOS、iOS、Linux、Android、鸿蒙：用运行时页大小计算布局，先用 mmap 占一段匿名内存，
// 第一页的最后 8 字节写对象头，从第二页开始用 MAP_FIXED 把文件映射上去。
// Windows：映射视图的起始地址必须按分配粒度（64 KB）对齐，而且不能压在已保留的
// 地址上。先保留一段连续地址再释放，在头部提交一块可写内存，紧接着用
// MapViewOfFileEx 在指定地址映射文件；两步之间地址可能被别的线程占走，失败就重试。

#if !defined(_WIN32) && !defined(_GNU_SOURCE)
#define _GNU_SOURCE
#endif

#include <stdint.h>

#if defined(_WIN32)
#include <stdlib.h>
#include <windows.h>
#else
#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>
#endif

#include "moonbit.h"

#if !defined(_WIN32) && !defined(MAP_ANONYMOUS)
#define MAP_ANONYMOUS MAP_ANON
#endif

// 给映射出来的数据区补上对象头：引用计数常驻，长度是文件大小。
static void write_header(uint8_t *data, size_t size) {
  struct moonbit_object *header = Moonbit_object_header(data);
  header->rc = (int32_t)(((uint32_t)MOONBIT_STATIC_RC_COUNT << MOONBIT_RC_COUNT_SHIFT) |
                         (uint32_t)moonbit_BLOCK_KIND_VAL_ARRAY);
  header->meta = (uint32_t)size;
}

#if defined(_WIN32)

static size_t round_up(size_t value, size_t unit) {
  return (value + unit - 1) / unit * unit;
}

// `path` 是以 0 结尾的 UTF-8 路径。失败时返回空的 Bytes，调用方改用普通读取。
MOONBIT_FFI_EXPORT moonbit_bytes_t gpui_text_map_file(moonbit_bytes_t path) {
  int wide_length =
      MultiByteToWideChar(CP_UTF8, 0, (const char *)path, -1, NULL, 0);
  if (wide_length <= 0) {
    return moonbit_empty_int8_array;
  }
  wchar_t *wide = (wchar_t *)malloc((size_t)wide_length * sizeof(wchar_t));
  if (wide == NULL) {
    return moonbit_empty_int8_array;
  }
  MultiByteToWideChar(CP_UTF8, 0, (const char *)path, -1, wide, wide_length);
  HANDLE file = CreateFileW(wide, GENERIC_READ,
                            FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                            NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
  free(wide);
  if (file == INVALID_HANDLE_VALUE) {
    return moonbit_empty_int8_array;
  }
  LARGE_INTEGER length;
  if (!GetFileSizeEx(file, &length) || length.QuadPart <= 0 ||
      length.QuadPart >= INT32_MAX) {
    CloseHandle(file);
    return moonbit_empty_int8_array;
  }
  // 映射对象自己持有文件，文件句柄可以马上关
  HANDLE mapping = CreateFileMappingW(file, NULL, PAGE_READONLY, 0, 0, NULL);
  CloseHandle(file);
  if (mapping == NULL) {
    return moonbit_empty_int8_array;
  }
  SYSTEM_INFO info;
  GetSystemInfo(&info);
  size_t page = (size_t)info.dwPageSize;
  size_t granularity = (size_t)info.dwAllocationGranularity;
  size_t size = (size_t)length.QuadPart;
  // 视图最后一页超出文件的部分补 0；文件大小正好是整页时数据后面没有补零，
  // 放弃映射，改用普通读取
  if (size % page == 0) {
    CloseHandle(mapping);
    return moonbit_empty_int8_array;
  }
  size_t view = round_up(size, granularity);
  uint8_t *data = NULL;
  for (int attempt = 0; attempt < 16 && data == NULL; attempt++) {
    uint8_t *region = (uint8_t *)VirtualAlloc(NULL, granularity + view,
                                              MEM_RESERVE, PAGE_NOACCESS);
    if (region == NULL) {
      break;
    }
    VirtualFree(region, 0, MEM_RELEASE);
    uint8_t *head = (uint8_t *)VirtualAlloc(region, granularity,
                                            MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE);
    if (head == NULL) {
      continue;
    }
    data = (uint8_t *)MapViewOfFileEx(mapping, FILE_MAP_READ, 0, 0, size,
                                      region + granularity);
    if (data == NULL) {
      VirtualFree(head, 0, MEM_RELEASE);
    }
  }
  // 视图自己持有映射对象，句柄可以关
  CloseHandle(mapping);
  if (data == NULL) {
    return moonbit_empty_int8_array;
  }
  write_header(data, size);
  return data;
}

#else

// `path` 是以 0 结尾的 UTF-8 路径。失败时返回空的 Bytes，调用方改用普通读取。
MOONBIT_FFI_EXPORT moonbit_bytes_t gpui_text_map_file(moonbit_bytes_t path) {
  int fd = open((const char *)path, O_RDONLY | O_CLOEXEC);
  if (fd < 0) {
    return moonbit_empty_int8_array;
  }
  struct stat st;
  if (fstat(fd, &st) != 0 || st.st_size <= 0 || st.st_size >= INT32_MAX) {
    close(fd);
    return moonbit_empty_int8_array;
  }
  size_t page = (size_t)sysconf(_SC_PAGESIZE);
  size_t size = (size_t)st.st_size;
  size_t body = (size + 1 + page - 1) / page * page;
  uint8_t *base = (uint8_t *)mmap(NULL, page + body, PROT_READ | PROT_WRITE,
                                  MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
  if (base == MAP_FAILED) {
    close(fd);
    return moonbit_empty_int8_array;
  }
  uint8_t *data = base + page;
  if (mmap(data, size, PROT_READ, MAP_PRIVATE | MAP_FIXED, fd, 0) == MAP_FAILED) {
    munmap(base, page + body);
    close(fd);
    return moonbit_empty_int8_array;
  }
  close(fd);
  write_header(data, size);
  return data;
}

#endif
