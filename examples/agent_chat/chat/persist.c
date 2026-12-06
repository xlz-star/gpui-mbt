// state.json 的原子替换：写好临时文件后改名，覆盖旧文件。

#include <stdint.h>
#include <stdio.h>

#include "moonbit.h"

// `from`、`to` 是以 0 结尾的 UTF-8 路径。成功返回 0。
MOONBIT_FFI_EXPORT int32_t agent_chat_rename(moonbit_bytes_t from,
                                             moonbit_bytes_t to) {
  return rename((const char *)from, (const char *)to) == 0 ? 0 : -1;
}
