#pragma once
#include <errno.h>
#include <stdlib.h>

// iOS 的 libc 提供 arc4random_buf，保留 getentropy 每次最多 256 字节的约定。
static inline int getentropy(void *buf, size_t length) {
  if (length > 256) {
    errno = EIO;
    return -1;
  }
  arc4random_buf(buf, length);
  return 0;
}
