#pragma once
#include_next <spawn.h>
#include <errno.h>

// iOS SDK 禁用 addchdir。让运行时的 spawn_job_worker 按原有错误路径返回。
#define posix_spawn_file_actions_addchdir_np(actions, path) ENOSYS
