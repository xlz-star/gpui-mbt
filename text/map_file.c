// 把字体文件只读映射进内存，当作 MoonBit 的 Bytes 用。
//
// 字体动辄几十上百 MB（苹方 78 MB，彩色 emoji 192 MB），整份读进堆会全部算进
// 进程的内存占用。映射进来的页面是干净的文件页，只有真正读到的部分才会调入，
// 系统需要时可以随时丢弃，不算进占用。
//
// MoonBit 的 Bytes 是一块数据前面紧挨着 8 字节的对象头（引用计数和长度）。这里
// 先占一段匿名内存：第一页的最后 8 字节写对象头，从第二页开始用 MAP_FIXED 把
// 文件映射上去。引用计数写成常驻（和编译进程序的字面量一样），运行时不会去
// 释放它；字体加载后一直用到进程结束，不需要解除映射。
//
// 文件映射是只读的，Bytes 在 MoonBit 里本来也不可改。数据后面至少留一个 0 字节，
// 和运行时分配的 Bytes 一致。

#include <fcntl.h>
#include <stdint.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

#include "moonbit.h"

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
                                  MAP_PRIVATE | MAP_ANON, -1, 0);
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
  struct moonbit_object *header = Moonbit_object_header(data);
  header->rc = (int32_t)(((uint32_t)MOONBIT_STATIC_RC_COUNT << MOONBIT_RC_COUNT_SHIFT) |
                         (uint32_t)moonbit_BLOCK_KIND_VAL_ARRAY);
  header->meta = (uint32_t)size;
  return data;
}
