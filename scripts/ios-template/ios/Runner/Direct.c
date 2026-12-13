#include "buffer/GPUIBufferMoonBit.h"
#include <stdlib.h>
#include <string.h>
#include <sys/utsname.h>
#include <unistd.h>

int32_t app_page_size(void) {
    return getpagesize();
}

static void release_info(void *context, const void *bytes, size_t length) {
    free(context);
}

// 只交给 MoonBit machine 字段的视图，最后一个引用释放时再回收整个 utsname。
gpui_buffer_object_t app_machine(void) {
    struct utsname *info = malloc(sizeof(*info));
    if (!info) abort();
    size_t size = uname(info) == 0 ? strlen(info->machine) : 0;
    GPUIBuffer *buffer = gpui_buffer_create_external(info->machine, size, release_info, info);
    if (!buffer) abort();
    return gpui_buffer_wrap(buffer);
}
