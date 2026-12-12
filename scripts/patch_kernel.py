#!/usr/bin/env python3
"""Small, idempotent source fixes needed to build with CONFIG_OVERLAY_FS=y.

Samsung never enabled overlayfs in the stock config, so this call site was never
compiled: fs/overlayfs/super.c calls rkp_set_mnt_flags()/rkp_reset_mnt_flags()
(defined in fs/namespace.c under CONFIG_RKP_NS_PROT) without any prototype.
"""
import sys

DECLS = """
/* build fix: prototypes for Samsung RKP mount-flag helpers (fs/namespace.c) */
#ifdef CONFIG_RKP_NS_PROT
extern void rkp_set_mnt_flags(struct vfsmount *mnt, int flags);
extern void rkp_reset_mnt_flags(struct vfsmount *mnt, int flags);
#endif
"""


def patch_overlayfs(root: str) -> bool:
    path = f"{root}/fs/overlayfs/super.c"
    src = open(path, encoding="utf-8", errors="replace").read()
    if "extern void rkp_set_mnt_flags" in src:
        print("[patch] overlayfs/super.c already patched")
        return False

    lines = src.splitlines(keepends=True)
    last_include = -1
    for i, line in enumerate(lines[:120]):
        if line.lstrip().startswith("#include"):
            last_include = i
    if last_include < 0:
        sys.exit("cannot find includes in fs/overlayfs/super.c")

    lines.insert(last_include + 1, DECLS)
    open(path, "w", encoding="utf-8").write("".join(lines))
    print(f"[patch] inserted RKP prototypes after line {last_include + 1} of fs/overlayfs/super.c")
    return True


def patch_proca_makefile(root: str) -> bool:
    """security/proca/Makefile builds s_os/proca_lsm.o but does not add its own
    directory to the include path (the sibling security/samsung/proca copy does)."""
    path = f"{root}/security/proca/Makefile"
    src = open(path, encoding="utf-8", errors="replace").read()
    if "-I$(srctree)/security/proca/" in src:
        print("[patch] security/proca/Makefile already patched")
        return False
    old = "ccflags-y += -Isecurity/samsung/five/"
    if old not in src:
        print("[patch] WARN: expected ccflags line not found in security/proca/Makefile")
        return False
    src = src.replace(old, "ccflags-y += -I$(srctree)/security/proca/\n" + old, 1)
    open(path, "w", encoding="utf-8").write(src)
    print("[patch] added -I$(srctree)/security/proca/ to security/proca/Makefile")
    return True


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "."
    patch_overlayfs(root)
    patch_proca_makefile(root)


if __name__ == "__main__":
    main()
