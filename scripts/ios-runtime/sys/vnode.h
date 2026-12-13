#pragma once
// iOS 公开了 getattrlist 的 ATTR_CMN_OBJTYPE，但没有发布 sys/vnode.h。
// MoonBit 的 dir.c 和 fs.c 按 Darwin enum vtype 解读此字段。
enum vtype { VNON, VREG, VDIR, VBLK, VCHR, VLNK, VSOCK, VFIFO };
