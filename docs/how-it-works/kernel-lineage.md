---
title: Kernel Lineage
summary: Which AT&T System V source the Amix 2.1c kernel comes from — SVR4.0 Version 2, the trunk near where the i386 release branched, through Motorola's 68k port — with the evidence from Amix's own files kept apart from a comparison with third-party source trees.
status: draft
---

# Kernel Lineage

**The Amix 2.1c kernel is AT&T UNIX System V Release 4.0, Version 2.** Its base is the SVR4.0 trunk at
about the point where AT&T's i386 release branched, which is later than the published 3B2 SVR4.0 source
and earlier than the published i386 one. It reached the 68000 family through Motorola's port, and
Commodore added the Amiga code on top 🟡 (inferred from the evidence below; the exact AT&T load name is
not recorded anywhere).

The evidence comes in two kinds, kept apart on this page:

- **[A](#a-what-amixs-own-files-show)** is what the files Amix itself ships show. Anyone with the
  public [`amigaux/amix-system`](https://github.com/amigaux/amix-system) tree can check it.
- **[B](#b-a-comparison-with-published-att-source-trees)** is a comparison of the shipped kernel with
  two AT&T source trees that third parties have put on GitHub. That comparison is given here as
  aggregate figures only. No AT&T source text is on this site.

For what the kernel does, see [kernel architecture](kernel-architecture.md). For the release history
of Amix itself, see the [overview](overview.md) and the [version matrix](../reference/versions.md).

## A. What Amix's own files show

Everything in this section was read in the shipped 2.1c tree (`usr/include` and the relink kit
`usr/sys`, at patch level 2a) ✅.

### The release marker

The relink kit's `master.d/kernel` sets `REL = "4.0"` and `VER = "2"`: SVR4.0, Version 2 ✅.

The copyright lines run up to 1990. About 300 shipped files say `Copyright (c) 1984, 1986, 1987, 1988,
1989 AT&T`, and 72 say `Copyright (c) 1990 UNIX System Laboratories, Inc.` next to an AT&T line ending in
1990 ✅.

### AT&T's 3B2 is still in the headers

The 3B2 (WE32x00) was AT&T's own machine line. Amix keeps traces of it that do nothing on an
Amiga ✅:

- `sys/sys3b.h`, the 3B2's machine-specific system call interface, and `SYS_sys3b` (number 50) in
  `sys/syscall.h`;
- `u3b2` conditional blocks in 20 shipped headers, among them `a.out.h`, `core.h`, `ieeefp.h`,
  `sys/sysmacros.h`, `sys/fs/ufs_inode.h` and several `netinet` headers;
- `sys/hdelog.h`, the hard-disk error logger, whose comments are about 3B2 disk drivers.

### The header idents

227 headers in `usr/include/sys` carry an AT&T `head.sys` `#ident` with a revision number: 103 at 11.x
revisions (from 11.1 up to 11.68) and 124 at 1.x ✅. These revisions are what section B compares.

### Motorola

The 68k pieces that are not Commodore's come from Motorola ✅:

- `sys/elf_68K.h` (the 68k ELF definitions) carries a 1989 Motorola copyright and Motorola's licence
  notice, under an `sgs-inc` ident.
- `sys/sit.h` is an empty AT&T header whose comment says it is no longer needed because the
  Motorola kernel auto-configures its console and clock handlers.
- `sys/trap.h` describes its trap numbers as those of the Motorola 68K.

So the kernel Commodore started from was already a Motorola 68k SVR4 kernel 🟡 (inferred from these
files; no Motorola or Commodore document saying so has been found).

### XENIX and i386 compatibility, kept

Amix keeps SVR4.0's XENIX compatibility ✅:

- the `xnamfs` file system (XENIX semaphores and shared data), with its own `master.d/xnamfs`;
- `SYS_xenix` (number 40) in `sys/syscall.h`, and the XENIX time and shared-data tunables in
  `master.d/kernel`;
- the symbols `cxenix` and `stri386ioctl` in the `os` object of the relink kit;
- 8 headers with a `Copyright (c) 1987, 1988 Microsoft Corporation` notice (`deflt.h`, `std.h`,
  `sum.h`, `sys/locking.h`, `sys/proctl.h`, `sys/sd.h`, `sys/timeb.h`, `sys/ulimit.h`).

### Other origins named in the shipped files

| Origin | Where Amix's files name it ✅ |
|---|---|
| Sun Microsystems | about 155 files with a `(c) 1986,1987,1988,1989 Sun Microsystems` line: the virtual memory headers (`vm/`, `sys/vm*.h`, `sys/mman.h`, `sys/swap.h`), RPC (`rpc/`, `rpcsvc/`), NFS (`nfs/`), DES (`des/`), kernel TLI (`sys/t_kuser.h`), sockets, and the `master.d` files for `nfs`, `krpc`, `klm`, `ktli`, `des` and the TCP/IP modules |
| The Regents of the University of California | 148 files saying they contain 4.3 BSD material under licence from the Regents |
| Lachman Associates | 27 headers (5 in `net/`, 22 in `netinet/`) with `Copyright 1987, 1988, 1989 Lachman Associates, Incorporated (LAI)`: the STREAMS TCP/IP stack |
| Microsoft | the 8 XENIX headers above |
| Commodore | the `usr/sys/amiga` tree (machine-language `ml`, `boot`, `console`, `floppy`, `driver` with the Amiga drivers' sources, `kernel`), with 45 files carrying a Commodore notice, most of them in `boot` |

The shipped UFS headers carry only the AT&T and USL lines, with no Sun notice ✅.

## B. A comparison with published AT&T source trees

On 2026-11-11 the 2.1c kernel was compared with two AT&T SVR4.0 trees, one for the 3B2 and one for
the i386, published by a third party on GitHub (not AT&T or its successors) ✅ (first-party record,
2026-11-11). This page calls them the 3B2 tree and the i386 tree.

Neither tree is the exact load Commodore used. The 3B2 tree's own `master.d/kernel` also says
`REL = "4.0"`, `VER = "2"`, and it records no load name ✅.

### Header revisions

The 227 `head.sys` idents of section A against the same headers in each tree ✅:

| Compared with | Equal | Amix newer | Amix older | No counterpart |
|---|---:|---:|---:|---:|
| 3B2 tree | 117 | 105 (one of them a branch off the 3B2 revision) | **0** | 5 |
| i386 tree | 13 | 0 | 189 (188 of them branches that start exactly at Amix's revision) | 25 |

So the 3B2 tree is an earlier point of the SVR4.0 trunk than Amix, and the i386 release branched off
the trunk at exactly the revisions Amix has ✅. Amix's base is that trunk at about the point the i386
release branched 🟡 (the reading of these counts).

### How much of the kernel is unmodified SVR4

Each tree's C text was compiled the way the Amix kernel was built: with GCC 1.40.5, against the Amix
headers, with flags matched to each unit. Each of the 2,847 C functions in the shipped relink kit's
objects was then compared byte for byte with the result ✅:

| Same bytes as Amix | Functions | Share |
|---|---:|---:|
| from the 3B2 tree | 1,550 | 54 % |
| from the i386 tree | 2,205 | 77 % |
| from either tree | 2,342 | 82 % |

- The 662 functions that differ from the 3B2 text but match the i386 text are differences between
  AT&T loads, not changes of Commodore's ✅.
- 505 functions (18 %) match neither tree. That is an **upper bound** on Commodore's and Motorola's
  changes plus the m68k code, because it also counts functions the comparison could not compile
  against the Amix headers ✅.

By part, with the better of the two trees ✅:

- **Unmodified throughout:** `rpc` (137 functions), `ktli` (18) and `klm` (10) match the i386 text
  entirely.
- **Almost unmodified:** `netinet` 220 of 241 (the Lachman stack is in the AT&T trees too), `fs/nfs`
  153 of 166, `fs/rfs` 339 of 397, `disp` 75 of 76.
- **No counterpart at all:** the machine-language `ml` units, `io/fpu.c`, `io/module.c` and
  `os/sysm68k.c`. These are the Commodore and m68k additions.
- **Most changed:** the MMU layer in `vm` (`vm_hat.c`; `vm_page.c` also differs, because the Amix build
  keeps line-numbered assertions that the plain text compiles out), the machine-dependent `os` files
  (`trap.c`, `machdep.c` and `startup.c` do not compile against the Amix headers; `ddi.c`, `predki.c`,
  `scalls.c` and `cmn_err.c` compile but differ), and `des` (3 of 6 differ).

### Stock kernel defects are AT&T's

Of 40 defects drawn at random from a catalogue of defects read in the 2.1c kernel, 33 are present in
the 3B2 text as well, 1 is not, 5 are in code the 3B2 tree does not have, and 1 is half present 🟡
(each verdict is one reading, not re-checked). So the defects you meet in the stock kernel are, as a
rule, AT&T's and not Commodore's.

### Limits

- The exact AT&T load name of Amix's base is not recorded in either tree or in Amix 🟡.
- The figures are for the **2.1c kernel only**. The userland was not compared.
- "Same bytes" means unmodified in effect: text that differs only in a comment or a redundant cast
  compiles to the same code.
- Functions are paired by name within the same-named file, so functions that moved between files are
  not compared.

## See also

- [Kernel architecture](kernel-architecture.md): what the kernel does, and the relink kit in `/usr/sys`.
- [Overview](overview.md): Amix's history and the community account of its lineage.
- [Version matrix](../reference/versions.md): 2.1, the 2a patch and the 2.1c kernel.
- [Reverse-engineering the kernel](../drivers/kernel-reverse-engineering.md): reading the shipped kernel.

## Sources

- **Section A** ✅: the shipped 2.1c tree in [`amigaux/amix-system`](https://github.com/amigaux/amix-system)
  (commit `debb2e1`), read 2026-11-12: `usr/sys/master.d/kernel` (`REL`, `VER`, the XENIX tunables),
  `usr/sys/master.d/xnamfs`, `usr/include/sys/{sys3b,syscall,hdelog,elf_68K,sit,trap}.h`, the `head.sys` idents of
  `usr/include/sys`, the `u3b2` conditionals, the copyright notices across `usr/include` and `usr/sys`,
  and the symbol strings of `usr/sys/os/exp`.
- **Section B** ✅/🟡: the 2026-11-11 comparison of the 2.1c kernel with two AT&T SVR4.0 trees, one for
  the 3B2 and one for the i386, published by a third party on GitHub (first-party record, 2026-11-11). Aggregate figures
  only; no AT&T text was copied, and the trees were not kept. The defect-sample verdicts are 🟡.
- The lineage reading (trunk at the i386 branch point, through Motorola's port) is an inference from
  both sections 🟡.
