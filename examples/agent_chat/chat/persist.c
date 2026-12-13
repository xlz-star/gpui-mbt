// state.json 的原子替换：写好临时文件后改名，覆盖旧文件。

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#endif

#include "moonbit.h"

// 线程日期按系统本地时间显示，包含当前夏令时偏移。
MOONBIT_FFI_EXPORT double agent_chat_local_tz_offset(void) {
  time_t now = time(NULL);
  struct tm local;
#ifdef _WIN32
  if (localtime_s(&local, &now) != 0) return 0;
  return difftime(_mkgmtime(&local), now) * 1000.0;
#else
  if (localtime_r(&now, &local) == NULL) return 0;
  return local.tm_gmtoff * 1000.0;
#endif
}

#ifdef _WIN32

// UTF-8 转 UTF-16（多出一个结尾 0）。路径不是合法的 UTF-8 时返回 NULL。
static wchar_t *agent_chat_widen(const char *utf8) {
  int n = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8, -1, NULL, 0);
  if (n <= 0) {
    return NULL;
  }
  wchar_t *wide = (wchar_t *)malloc((size_t)n * sizeof(wchar_t));
  if (wide == NULL) {
    return NULL;
  }
  if (MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8, -1, wide, n) <= 0) {
    free(wide);
    return NULL;
  }
  return wide;
}

// 标准库的 rename 在 Windows 上不会覆盖已有的文件，要用 MoveFileExW。杀毒软件或
// 索引服务偶尔会短暂占着目标文件，这时重试几次。
static int agent_chat_replace(const wchar_t *from, const wchar_t *to) {
  for (int attempt = 0; attempt < 5; attempt++) {
    if (MoveFileExW(from, to, MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) {
      return 1;
    }
    DWORD error = GetLastError();
    if (error != ERROR_ACCESS_DENIED && error != ERROR_SHARING_VIOLATION &&
        error != ERROR_LOCK_VIOLATION) {
      return 0;
    }
    Sleep(20);
  }
  return 0;
}

#endif

// `from`、`to` 是以 0 结尾的 UTF-8 路径。成功返回 0。
MOONBIT_FFI_EXPORT int32_t agent_chat_rename(moonbit_bytes_t from,
                                             moonbit_bytes_t to) {
#ifdef _WIN32
  wchar_t *wide_from = agent_chat_widen((const char *)from);
  wchar_t *wide_to = agent_chat_widen((const char *)to);
  int ok = wide_from != NULL && wide_to != NULL &&
           agent_chat_replace(wide_from, wide_to);
  free(wide_from);
  free(wide_to);
  return ok ? 0 : -1;
#else
  return rename((const char *)from, (const char *)to) == 0 ? 0 : -1;
#endif
}
