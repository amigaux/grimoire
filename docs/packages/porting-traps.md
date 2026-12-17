---
title: Porting Traps for Amix Packages
summary: The traps a package author meets porting software to Amix (SVR4.0, 1992) with GCC 14 — FPU instructions a 68881/68882 or an FPU-less part lacks, the 68060's missing instructions, implicit declarations as errors and amix-decls.h, the libc gaps and who owns each symbol (libamixc99, amixrt, never acompat under GCC 14), 64-bit printf, configure probes, 14-byte file names on s5, the stock kernel's 16 MiB soft limits, /dev/urandom, non-blocking connect and SO_RCVBUF, relative symlinks, the pre-POSIX shell, and the older traps that still hold.
status: reviewed
---

# Porting traps for Amix packages

Every trap below has stopped a real amix package or produced a wrong binary that exited 0 ✅. Each
entry says what you see, why, and what to do, and points to the full account. The build's gates
catch many of them; the rest are for the recipe and its `README.md` to answer. Unless an entry
says otherwise it is about the default userland compiler, GCC 14 (`TOOLCHAIN=gcc14`) ✅. The
traps of the period compiler, gcc 2.7.2.3, are in amix's `userland/packages/docs/porting.md` and
on the [toolchain page](../drivers/toolchain.md).

## The rule behind all of them ✅

**Verify the encoding and the output, never the exit status.** A clean exit from an Amix cross
build has proved nothing more than once, so every amix build ends in gates that read the object
code, and every package ends in a smoke test that reads what the program prints ✅. When a
configure answer, a flag or a patch is meant to change the build, assert that it did, in
`post_configure` or `post_build` ✅.

## Floating point and the FPU ✅ {#floating-point-and-the-fpu}

- **GCC 14 builds hard-float, for the 68020 through the 68060** (`-m68020-60`), so its FPU code is
  the 68881 instruction set ✅. A binary that uses floating point needs a 68881/68882 or an 040/060
  FPU; on an FPU-less part (68LC040, 68LC060) it relies on the kernel's FPU emulation ✅.
- **Never pass `-mcpu=68060` or `-m68040`**: they also emit the 040/060-only FPU forms (`fdmove`,
  `fdadd`, …), which a 68881/68882 lacks; a GCC 14 `make` built that way died with SIGSYS on a
  68030 with a 68882 ✅. The FPU gate refuses any such form in a payload, whatever the flags ✅.
- **A program that only prints can still execute FPU code.** The compat `vsnprintf` saves `%fp2`,
  so any call to `snprintf` executes an FPU instruction ✅, and the stock libc's `_doprnt` carries
  FPU instructions on its `%e`/`%f`/`%g` paths ✅. The gate counts the FPU instructions in each
  binary and records the number; a count of 0 means the binary runs without an FPU ✅.
- On a stock 68030 kernel without an FPU, an FPU instruction is not SIGFPE: see
  [quirk 74](../how-it-works/quirks.md#74-no-fpu-signal-panic) ✅.
- **`atof`/`strtod` drift above about 1e50**, and `DBL_MAX` parses catastrophically wrong ✅ (amix
  `porting.md` §3.5, measured on the box). Whether that is stock libc or the FPU emulation is
  unresolved 🔴. A package that parses large floating-point text says so in its description, or
  brings its own parser.

## The 68060's missing instructions ✅

The 68060 dropped the 64-bit `MUL.L`/`DIV.L` forms and `movep`, `cmp2`, `chk2` and `cas2`; Amix
kills a process that uses them rather than emulate them ✅. GCC 14 at `-m68020-60` never emits the
64-bit multiply and divide forms ✅. The strict 68060 gate checks every file, archive and rolled
datastream with three scanners ✅. When a scanner cannot size a GCC 14 switch table, it loses step
and reports table words as instructions: amix's `libjpeg` compiles the one file that does so with
`-fno-jump-tables` ✅. [Checking for the 68060](../drivers/toolchain.md#checking-for-the-68060-check-68060-safepy)
has the scanner.

## Implicit declarations are errors ✅

GCC 14 compiles gnu17, where an implicit function declaration is an **error** ✅. The Amix headers
declare none of `socket`, `connect`, `select`, `syslog`, `gethostname`, `fchmod`,
`getrlimit`/`setrlimit`, `seteuid`/`setegid` and others, so ordinary network and file code stops
compiling ✅. The fix is a prototype: add `-include $AMIX_GCC14_DECLS` (amix's
`build/pkg/common/gcc14/amix-decls.h`), in `MAKE_CFLAGS` when configure must not see it ✅. **Never
`-Wno-error`**: an undeclared call that compiles is the old K&R trap, where a `double` passes
through an undeclared function as garbage, and the gates fail a build whose `make.log` shows a
`-Wno-error` ✅. A header Amix has but the program includes only on systems it knows, such as
`<utime.h>`, can be added with `-include` ✅ (run: the UnZip example in the
[walk-through](porting-walkthrough.md#7-build-and-read-the-gates-when-it-stops-run)).

## The header gate under GCC 14 ✅

Amix's headers show a different API depending on `__STDC__`. GCC 14's fixincludes rewrote that gate
to `!defined(__STRICT_ANSI__)`, so in a gnu17 compile the headers show their **full** view
(`sigset_t`, `sigsetjmp`, the POSIX signal API), which the period compiler never saw without
`-D_POSIX_SOURCE` ✅. `-std=c17` restores the strict view ✅. So configure answers can differ from a
period build's; amix diffs each ported recipe's `config.h` against the period one ✅. The
three-key matrix of `-U__STDC__`, `-D_POSIX_SOURCE` and `-D_XOPEN_SOURCE` in amix's `porting.md`
§2.4.1 is the **period** compiler's.

## Configure probes ✅

- Configure runs **on the build host**, as a cross-configure with `--host=m68k-cbm-sysv4`; its
  run-tests cannot execute, so each must be answered with an `ac_cv_…` seed in `pre_configure`,
  and each seed justified in a comment ✅. Seed the answers that are wrong, and record the ones you
  deliberately did not seed ✅.
- Probes of the era call functions they never declare, which GCC 14 would fail on the declaration;
  the configure run alone gets `AMIX_CONFIGURE_LENIENT`, so each probe is decided by the linker.
  The build itself is strict ✅.
- **Prefer link tests to compile tests, and check the result**: assert in `post_configure` that
  `config.h` says what the target has. amix's `grep` refuses a `HAVE_STRINGS_H`, since Amix has no
  `<strings.h>` and that answer means a probe read the host's headers ✅.
- Pass tool paths explicitly (`ed_PROGRAM=/usr/bin/ed`): `AC_PATH_PROG` probes the build host ✅.
- Some functions exist only as `static` wrappers in the headers (`stat`, `lstat`, `fstat`, `mknod`
  around `_xstat` and friends), so a link probe calls them absent: tar's configure said no `lstat`
  and archived what every symlink points at, until the recipe seeded `ac_cv_func_lstat=yes` ✅.
  The opposite lie happens too: `valloc` and `_sys_siglist` are declared but not exported ✅.
- A `HAVE_*`/`NO_*` macro can silently remove a feature instead of failing: zlib's configure,
  not seeing `vsnprintf`, switched `gzprintf` to unbounded `vsprintf` ✅. Check the artifact
  (`nm`), not the configure log ✅.
- There is no pkg-config on the build container; a recipe brings its own m4 macros ✅. The host
  tools whose output Amix reads (`gencat`, `bdftopcf`, `mkfontdir`, `imake`, `makedepend`) come
  from amix's `build/hosttools`; autoconf 2.71, automake 1.16.5 and libtool 2.4.7 are the
  container's ([amix `docs/build-tools.md`](https://github.com/amigaux/amix/blob/master/docs/build-tools.md)) ✅.

## The libc gap, and who owns each symbol ✅

Stock Amix's libc is a 1990–1992 SVR4.0 surface ✅. Under GCC 14 **one owner per symbol** holds ✅:

| Symbol | Owner under GCC 14 |
|---|---|
| `snprintf`, `vsnprintf`, `usleep`, `strcasecmp`, `strncasecmp`, `strsignal`, `__cxa_atexit` | `libamixc99`, the toolchain's runtime, linked into every binary by the specs; the fixed headers declare them |
| `gettimeofday` | the static member of `usr/ccs/lib/libc.so` that `-lc` reaches |
| `setenv`, `unsetenv`, `mkstemp` | **no owner**: a recipe that needs them carries a shim |
| sockets | `-lsocket -lnsl`, in that order |

- **`acompat` (libamixcompat) is never linked into a GCC 14 port**; it is the period toolchain's
  shim, and the compat gate fails a build whose link line names it ✅.
- **`amixrt`** is the base package holding `/usr/lib/libamixrt.so.1`: `libamixc99` built
  position-independent, plus what `libc.so.1` does not export. A program linked against a GCC 14
  shared library needs it, and a shared variant declares a floor such as `amixrt>=1.0-5` ✅.
- **`getpwnam()` crashes on its first call in the stock shared libc** ✅. amix's harness carries
  `build/pkg/common/amix-pwgr.c`, which defines the four passwd and group lookups as small
  `/etc/passwd` parsers linked into the executable; the build asserts they are defined, not
  imported ✅. Any tool that maps a uid to a name (`ls -l`, `ps`, `tar`) meets this.
- **No POSIX `regcomp`/`regexec`** in the stock libraries ✅. Bundle a regex (grep's
  `--with-included-regex`, asserted), use the `regex` package (Henry Spencer's library), or use
  `regcmp` from `libgen.a` where the program already has a backend for it ✅.
- **Curses**: the sysroot has SVR4 curses/terminfo as a static `libcurses.a` in `/usr/ccs/lib`,
  and the `ncurses` package (6.6, static) is in amix for programs that need ncurses ✅.
- **`/proc` is 37 `PIOC*` ioctls**, not text files, and `nlist()` returns an alignment instead of an
  address for a COMMON kernel symbol, reporting success: a tool that reads `/proc` or kernel
  statistics is a rewrite, not a port ✅ ([toolchain](../drivers/toolchain.md#svr4-proc-is-37-pioc-ioctls-not-linux-style-text-files),
  [load averages](../how-it-works/load-averages.md)). `SVR4` is not predefined, because it sends
  some code down that route ✅.
- The [porting surface](../drivers/toolchain.md#the-porting-surface-libc-and-library-gaps-modern-c-assumes)
  on the toolchain page has the rest: `vfork`, pseudo-terminals, the stock `libm.a`.

## 64-bit integers and printf ✅ {#64-bit-integers-and-printf}

- **libc's `printf`, `fprintf`, `sprintf` and `vfprintf` treat `ll` as `l`**: the high word prints
  and every later argument is 4 bytes out of step ✅. Only the compat `snprintf`/`vsnprintf` are
  right ✅. The ll-printf gate fails a binary that imports a libc `printf` function and carries an
  `ll`/`j`/`q`/`L` integer conversion, unless the recipe has reviewed it and says why in
  `AMIX_LL_PRINTF_REVIEWED` ✅.
- **`off_t` is 32 bits**; there is no large-file interface. Keep `-D_FILE_OFFSET_BITS=64` out of the
  build (amix's `bzip2` asserts it), and switch off a program's 64-bit file code (UnZip's
  `NO_LARGE_FILE_SUPPORT`, `NO_ZIP64_SUPPORT`) ✅.
- `long double` I/O (`%Lf`) mis-steps 🟡.

## File names: 14 bytes on s5, 9 for a package ✅

- **s5**, one of Amix's two disk filesystems, keeps 14 bytes of a name ✅. The roll marks a package
  whose object names do not all fit as UFS-only (`APKG_FSTYPE=ufs`), and apkg refuses to install it
  on s5 ✅; within the limit, no two names in one directory may share their first 14 bytes ✅.
  `python3` is UFS-only for its `__pycache__` names ✅.
- A **manual page** name is at most 14 bytes ✅; a prototype **class** name is 1–12 characters, so
  its `i.<class>` script fits ✅.
- **`PKG`, the package instance, is at most 9 characters**: the stock `pkgadd` drops a longer name
  without a word ✅. When the catalog name is longer (`diffutils` → `diffutil`), `pkgmeta` writes
  the `names.conf` line ✅.
- A prototype cannot represent a path with a space, `=` or `$` ✅.

## Resource limits: 16 MiB on a stock kernel ✅

The stock 1992 kernel sets the soft and hard data limits, the stack limits and the virtual memory
limits to **16 MiB** (`0x1000000`), and the soft open-file limit to 64 (master file `kernel` in
amix-system's `usr/sys/master.d`) ✅. The amix kernels since 2026-11-01 (the 68030 cut
68030-261101-68 and the 68040/68060 cut 68060-261101-56, so every 1.1 kernel) make the soft data
and virtual memory limits unlimited and keep a **16 MiB soft stack** ✅. A package that needs more
than 16 MiB of data says so: on a stock kernel it fails to grow there ✅. The login file-size limit
is raised by `amix-base` (`ULIMIT=4194303` in `/etc/default/login`) ✅.

## Random numbers: `/dev/urandom` ✅

Stock Amix has no random device ✅. Amix 1.1 has one in the **`random`** module, a package in the
1.1 repository for both kernel lines (`c 48`: `/dev/random` minor 0, `/dev/urandom` minor 1;
ChaCha20, never blocking, the seed kept across reboots) ✅. A package that reads `/dev/urandom` (dropbear, CPython's hash seeds and `os.urandom`)
needs it ✅. **prngd** is something else: an entropy daemon speaking the EGD protocol on a unix
socket, for software that can use one; it provides no device ✅. A program should fail clearly, or
fall back as amix's `python3` wrapper does, when the device cannot be read ✅.

## Packaging traps ✅

- **The stock `pkgadd` corrupts a relative symbolic-link target**: it prepends the install root, so
  `../local/bin/patch` becomes `/../local/bin/patch`, and it reports success ✅. Use absolute
  targets or hard links (`l`) ✅. libtool's relative `.so` links must be rewritten in `stage`, as
  amix's `libjpeg` does ✅.
- **Shared directories are `0755 root sys` in every package**; the stock `pkgadd -n` stops on a
  shared directory whose attributes differ from the registered ones ✅.
- **An object whose class is not in pkginfo's `CLASSES` is skipped without a word** by the stock
  `pkgadd`; the roll refuses such a package ✅
  ([package management](../how-it-works/package-management.md#unlisted-class-skipped)).
- **A `BASEDIR` line stops the stock `pkgadd`**; amix packages use absolute paths ✅
  ([package management](../how-it-works/package-management.md#basedir-stops-stock-pkgadd)).
- **Prefer pure file payloads**: amix's porting notes still call SVR4 install scripts under the
  1992 shell unproven ✅. Where a prototype line cannot say it, `INSTALL_SCRIPTS` names the
  package's own `preinstall`, `postinstall`, `preremove` or `postremove`; `request` and
  `checkinstall` are refused, and such a package installs without questions only through apkg's
  engine, not the stock `pkgadd` ✅ ([install scripts](package-system.md#install-scripts)). A boot
  step goes in `/etc/init.d` with its run-level links in the permitted bands, never under
  `/etc/rc.d` ✅.
- **No `.la` and no `.pc` files**: libtool's `.la` names the build tree, and Amix has no
  pkg-config ✅.
- **The `NEEDED` name of a shared library is a file**: libtool's `libfoo.so.N.M.K` is renamed to
  the soname, with `libfoo.so` a link to it, as `libc.so.1` is ✅.

## Sockets ✅ {#sockets}

- **A non-blocking `connect()` needs `O_NDELAY`, not `O_NONBLOCK`** ✅. Under `O_NONBLOCK` the
  stock `libsocket` reports writable at once, and what the program writes before the connection is
  up is lost without an error; a refused connect is not reported either. Connect under `O_NDELAY`,
  then switch flags ([networking](../how-it-works/networking.md#nonblocking-connect)).
- **Leave `SO_RCVBUF` alone, or keep it at 16 KiB or less** ✅. The receive buffer is the TCP window
  the box offers, and a window larger than the kernel's TCP input queue lets a sender burst past it:
  the excess is dropped without a count and costs a retransmission timeout per segment. The default
  is 4096. Upstream NcFTP raises its data sockets to 64 KiB, which made passive downloads several
  times slower; the amix recipe drops that raise from 3.2.7-3. `SO_SNDBUF` made no difference ✅
  ([networking](../how-it-works/networking.md#tcp-receive-window)).
- **An accepted socket does not inherit the listener's `SO_RCVBUF`** ✅: set it on each accepted
  socket if you set it at all.

## Scripts that run on the box ✅

`/bin/sh` on Amix predates POSIX ✅. A smoke test, a wrapper or a boot step uses backticks (no
`$(…)`), `expr` (no `$((…))`), no `local`, no arrays, no `printf(1)` and no `grep -q` ✅. `while read
… done < file` runs in a subshell, `mkdir -p` fails on an existing leaf, and `wc -c` pads its
number ✅ ([toolchain](../drivers/toolchain.md#the-pre-posix-binsh-caveat)). Stock `sed` drops a final
line with no newline ([quirk 88](../how-it-works/quirks.md#88-sed-drops-unterminated-line)) ✅.

## Transfers and the box ✅

- FTP `put` to the box is reliable; `get` from it is not above about 1 KB ✅.
- The box has no `md5` or `cksum`; `sum -r` is the digest, so print it on the host at build time
  (the build log lists `sum-r` for every binary) ✅.
- SVR4 `inetd` disables a service for 10 minutes after 40 connections in 60 seconds: hold one
  session open for a batch of commands ✅.
- A `TZ` without a leading colon crashes every `localtime()` caller, and `TZ` is parsed in place
  ([quirk 89](../how-it-works/quirks.md#89-tz-parsed-in-place)) ✅.

## See also

- [How amix builds a package](package-system.md) — the gates and the rules.
- [From a tarball to a .pkg](porting-walkthrough.md) — three of these traps met in one build.
- [The toolchain](../drivers/toolchain.md) — both compilers, their defects, the porting surface.
- [Quirks](../how-it-works/quirks.md) — the platform's numbered traps.

## Sources

- amix `build/pkg/common/gcc14-env.sh` (the GCC 14 environment and gates: CPU and FPU flags,
  predefines, the header gate under fixincludes, implicit declarations, lenient configure, one owner
  per symbol, 64-bit printf, the 68060 and FPU gates) and `build/pkg/common/gcc14/amix-decls.h`,
  at amix `caa8a427`, read 2026-11-27. ✅
- amix `userland/packages/CONTRIBUTING.md`, `docs/porting.md` (§3 the OS surface, §3.5 float
  parsing, §3.6 the shell, §4 versions, §4.1 a real cross-configure, §7 transfers and inetd),
  `docs/recipes.md` (symlink targets, the D4 gate) and `docs/man-pages.md`; the recipes and
  READMEs of `grep`, `tar`, `zlib`, `bzip2`, `libjpeg`, `python3`, `dropbear` and `prngd`,
  read 2026-11-27. ✅
- amix `build/pkg/README.md` (the s5 gate, class names, `PKG` length) and `docs/build-tools.md`,
  read 2026-11-27. ✅
- amix-system `988b0f8` `usr/sys/master.d/kernel` (the stock rlimit table); amix
  `kernel/k30/CHANGELOG.md` 2026-11-01 and `kernel/k30/build-cross-kernel.sh` (`--stock-proc-limits`),
  `kernel/port/pkg/kernel-k46-m/pin.sh` (cut -56), `userland/base/CHANGELOG.md` 2026-10-31
  (`ULIMIT`), read 2026-11-27. ✅
- amix `kernel/modules/random/README.md` (the devices and generator), read 2026-11-27. ✅
- At amix `2a4ea2ab`, read 2026-11-30: `build/pkg/README.md` (`INSTALL_SCRIPTS`),
  `userland/packages/CONTRIBUTING.md` rule 5 and `docs/porting.md` (install scripts still
  unproven); the other entries checked again there. ✅
- The socket entries (first-party record, 2026-12-16/17) ✅: the measurements and readings cited on
  [networking](../how-it-works/networking.md#sources); amix `userland/packages/ncftp` `README.md`
  and `patches/05-amix-data-socket-receive-buffer.patch` (`57c4aff4`), read 2026-12-17.
- [Toolchain](../drivers/toolchain.md), [quirks](../how-it-works/quirks.md) and
  [package management](../how-it-works/package-management.md) on this site, for the entries they
  cover in full. ✅
