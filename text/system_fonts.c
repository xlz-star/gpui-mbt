// 系统字体：Linux 上用 fontconfig 找字体文件，Windows 上取字体目录。
//
// 三个平台的代码放在同一个文件里，用预处理分支区分，`moon.pkg` 里的 native-stub
// 在各平台上写法一样。Linux 上要链接 fontconfig（-lfontconfig），编译时要有
// fontconfig 的头文件。macOS 不用这里的查询函数，它的字体都在固定路径下。

#include <stdint.h>
#include <string.h>

#if defined(_WIN32)
#include <windows.h>
#include <wchar.h>
#elif !defined(__APPLE__)
#include <fontconfig/fontconfig.h>
#include <strings.h>
#endif

#include "moonbit.h"

#if !defined(_WIN32) && !defined(__APPLE__)

static moonbit_bytes_t make_bytes(const void *data, size_t length) {
  moonbit_bytes_t bytes = moonbit_make_bytes((int32_t)length, 0);
  memcpy(bytes, data, length);
  return bytes;
}

// moon_cosmic 只认 TrueType / OpenType 及其合集，位图字体和 Type 1 不要。
static int is_loadable_font(const char *path) {
  size_t length = strlen(path);
  if (length < 4) {
    return 0;
  }
  const char *extension = path + length - 4;
  return strcasecmp(extension, ".ttf") == 0 || strcasecmp(extension, ".otf") == 0 ||
         strcasecmp(extension, ".ttc") == 0 || strcasecmp(extension, ".otc") == 0;
}

// 字体文件路径；不是能加载的文件时返回 NULL。
static const char *font_path(FcPattern *font) {
  FcChar8 *file = NULL;
  if (FcPatternGetString(font, FC_FILE, 0, &file) != FcResultMatch) {
    return NULL;
  }
  return is_loadable_font((const char *)file) ? (const char *)file : NULL;
}

// 向 fontconfig 要一份字体文件的路径（UTF-8，不带结尾的 0），找不到返回空的 Bytes。
// `family` 是族名或 `sans-serif`、`monospace`、`emoji` 这样的通用族，可以为空；
// `lang` 是 `zh-cn` 这样的语言标签，可以为空；`weight` 取 CSS 字重，600 起算粗体；
// `code` 不为 0 时，只要有这个码点字形的字体，按 fontconfig 的偏好顺序取第一个，
// 为 0 时取最匹配的字体。
MOONBIT_FFI_EXPORT moonbit_bytes_t gpui_text_find_font(moonbit_bytes_t family,
                                                       moonbit_bytes_t lang,
                                                       int32_t weight,
                                                       int32_t italic,
                                                       int32_t code) {
  moonbit_bytes_t found = moonbit_empty_int8_array;
  if (!FcInit()) {
    return found;
  }
  FcPattern *pattern = FcPatternCreate();
  if (pattern == NULL) {
    return found;
  }
  if (family[0] != 0) {
    FcPatternAddString(pattern, FC_FAMILY, (const FcChar8 *)family);
#ifdef FC_COLOR
    if (strcmp((const char *)family, "emoji") == 0) {
      FcPatternAddBool(pattern, FC_COLOR, FcTrue);
    }
#endif
  }
  if (lang[0] != 0) {
    FcPatternAddString(pattern, FC_LANG, (const FcChar8 *)lang);
  }
  FcPatternAddBool(pattern, FC_SCALABLE, FcTrue);
  FcPatternAddInteger(pattern, FC_WEIGHT,
                      weight >= 600 ? FC_WEIGHT_BOLD : FC_WEIGHT_REGULAR);
  FcPatternAddInteger(pattern, FC_SLANT, italic ? FC_SLANT_ITALIC : FC_SLANT_ROMAN);
  FcConfigSubstitute(NULL, pattern, FcMatchPattern);
  FcDefaultSubstitute(pattern);
  FcResult result;
  if (code == 0) {
    FcPattern *match = FcFontMatch(NULL, pattern, &result);
    if (match != NULL) {
      const char *path = font_path(match);
      if (path != NULL) {
        found = make_bytes(path, strlen(path));
      }
      FcPatternDestroy(match);
    }
  } else {
    FcFontSet *fonts = FcFontSort(NULL, pattern, FcTrue, NULL, &result);
    if (fonts != NULL) {
      for (int i = 0; i < fonts->nfont; i++) {
        FcCharSet *charset = NULL;
        if (FcPatternGetCharSet(fonts->fonts[i], FC_CHARSET, 0, &charset) !=
                FcResultMatch ||
            !FcCharSetHasChar(charset, (FcChar32)code)) {
          continue;
        }
        const char *path = font_path(fonts->fonts[i]);
        if (path != NULL) {
          found = make_bytes(path, strlen(path));
          break;
        }
      }
      FcFontSetDestroy(fonts);
    }
  }
  FcPatternDestroy(pattern);
  return found;
}

#else

// 只有 Linux 用 fontconfig；其他平台没有这个查询。
MOONBIT_FFI_EXPORT moonbit_bytes_t gpui_text_find_font(moonbit_bytes_t family,
                                                       moonbit_bytes_t lang,
                                                       int32_t weight,
                                                       int32_t italic,
                                                       int32_t code) {
  (void)family;
  (void)lang;
  (void)weight;
  (void)italic;
  (void)code;
  return moonbit_empty_int8_array;
}

#endif

// Windows 的字体目录（UTF-8，不带结尾的 0）：`user` 为 0 是系统目录
// （`%WINDIR%\Fonts`），为 1 是当前用户安装字体的目录
// （`%LOCALAPPDATA%\Microsoft\Windows\Fonts`）。取不到或者不是 Windows 时返回空的 Bytes。
MOONBIT_FFI_EXPORT moonbit_bytes_t gpui_text_windows_font_dir(int32_t user) {
#if defined(_WIN32)
  wchar_t dir[MAX_PATH + 64];
  size_t used;
  const wchar_t *suffix;
  if (user) {
    DWORD length = GetEnvironmentVariableW(L"LOCALAPPDATA", dir, MAX_PATH);
    if (length == 0 || length >= MAX_PATH) {
      return moonbit_empty_int8_array;
    }
    used = length;
    suffix = L"\\Microsoft\\Windows\\Fonts";
  } else {
    UINT length = GetWindowsDirectoryW(dir, MAX_PATH);
    if (length == 0 || length >= MAX_PATH) {
      return moonbit_empty_int8_array;
    }
    used = length;
    suffix = L"\\Fonts";
  }
  wmemcpy(dir + used, suffix, wcslen(suffix) + 1);
  int wide_length = (int)wcslen(dir);
  int length = WideCharToMultiByte(CP_UTF8, 0, dir, wide_length, NULL, 0, NULL, NULL);
  if (length <= 0) {
    return moonbit_empty_int8_array;
  }
  moonbit_bytes_t bytes = moonbit_make_bytes(length, 0);
  WideCharToMultiByte(CP_UTF8, 0, dir, wide_length, (char *)bytes, length, NULL, NULL);
  return bytes;
#else
  (void)user;
  return moonbit_empty_int8_array;
#endif
}
