---
title: How amix Builds a Package
summary: How the packaged userland in amix is arranged — one directory per package under userland/packages, package.sh metadata, build.sh hooks, a hand-written prototype, patches, the smoke test and the porting README; categories and sets; static and shared variants and the .s revision; dependency floors; the /opt/amix prefix and where /opt/amix/bin sits on the login PATH; the object-code gates and the reproducible roll.
status: reviewed
---

# How amix builds a package

Amix's own packages, from `gzip` to CDE, are built from the [amix](https://github.com/amigaux/amix)
repository. Each is a small recipe that fetches an upstream source, cross-compiles it with GCC 14,
checks the object code and rolls an SVR4 `.pkg` datastream that the stock `pkgadd` on an Amix box
installs ✅. This page describes the parts of a recipe and the rules they follow. The
[walk-through](porting-walkthrough.md) builds one from a tarball,
[sending a package](pull-request.md) covers the pull request, and
[porting traps](porting-traps.md) lists what bites on SVR4.0.

The authority for everything here is amix itself: `build/pkg/README.md` (the framework and every
`package.sh` key), `userland/packages/CONTRIBUTING.md` (the rules a recipe follows) and
`userland/packages/docs/` (porting, coexistence, man pages) ✅. Where this page and those files
differ, the files win.

## Where things live ✅

| Path in amix | What it holds |
|---|---|
| `userland/packages/<name>/` | one package's recipe; the directory is named for the catalog name |
| `userland/base/pkg/<name>/` | the base packages a machine boots with (`amix-base`, `amixrt`, `dhcp-client`, …), same recipe shape |
| `userland/packages/INDEX.md`, `conf/` | the package table and the catalog configuration lines, **generated** from every `package.sh`; never edited by hand |
| `build/pkg/` | the packaging framework: the driver `pkgbuild.sh`, the build styles, `pkgmeta`, `check-packages`, the shared harness in `common/` |
| `userland/pkgtools/` | the package manager (`apkg`, the Heirloom `pkgadd` engine, the catalog tools); its `NOTES.md` defines the `.pkg` and catalog formats |
| `out/` | everything a build writes: work trees, fetched tarballs, logs, the rolled `.pkg` files; ignored by git |

Git tracks recipes, tools and documents only. A build never writes into the checkout outside
`out/` ✅.

## One directory per package ✅

```
<name>/
  package.sh        the metadata: KEY=value assignments only
  build.sh          optional hooks only
  src/              our own source, when there is no upstream tarball
  prototype         the hand-written SVR4 payload; `i pkginfo` is generated
  prototype.shared  the shared variant's payload, if the recipe has one
  postinstall …     install scripts of its own, when INSTALL_SCRIPTS names them
  patches/*.patch   applied in name order, each with its reason in its header
  tests/smoke.sh    the on-box acceptance test
  man/              manual pages of our own, where upstream ships none
  README.md         what the port needed, and why
```

### `package.sh`: the metadata

`package.sh` holds assignments and nothing else. The driver and `pkgmeta` both read it by sourcing
it with `/bin/sh`, so they never disagree about a value ✅. The keys a new userland package
normally sets:

| Key | What it is |
|---|---|
| `NAME` | the catalog name, also the directory's name |
| `PKG` | the SVR4 package instance, **at most 9 characters**: the stock `pkgadd` drops a longer name without a word |
| `VERSION`, `PKGREV` | the upstream version and the package revision; the package's version is `VERSION-PKGREV` |
| `SUMMARY`, `DESC` | one line each: pkginfo `NAME` and the catalog description; pkginfo `DESC` |
| `CATEGORY` | one of the catalog groups: system, network, utility, archive, library, shell, language, text, editor, documentation, development, multimedia, x11, games, source |
| `SET` | the install sets the package is in: base, minimal, standard, full, developer, x11, extra. New userland goes in `extra` |
| `LICENSE` | an SPDX identifier or expression |
| `URL`, `SHA256` | the one upstream tarball and its sha256 |
| `STYLE` | `configure` (the default: `./configure --host`, then make), `make` (a plain Makefile, tools given on make's command line) or `hooks` (the recipe's own `build` hook) |
| `TOOLCHAIN` | `gcc14` (the default, GCC 14 for userland), `period` (gcc 2.7.2.3, for a tool that must link only the stock libraries) or `none` (a script-only package that compiles nothing) |
| `PREFIX` | `/opt/amix` (the default) |
| `DEPENDS`, `BUILD_DEPENDS` | catalog names; see [dependencies](#dependencies-and-floors) |
| `SRCDIR`, `PATCH_STRIP` | the directory the tarball unpacks to (default `$NAME-$VERSION`) and `patch -p` |
| `SOURCE_EPOCH` | the time stamp of every file in the rolled datastream; see [one version, one set of bytes](#one-version-one-set-of-bytes) |

`build/pkg/README.md` documents the rest, which a first package rarely needs: `CONFFILES` for
configuration files the administrator edits, `SYSTEM_PATHS` for the base packages' paths outside
`/opt/amix`, `FORKPIN` and `FORKDIRS` for sources taken from a pinned fork, `SRCPKG`, `PREBUILT`,
`STOCK_ETC`, `STOCK_PATCHED`, `MAN_REPLACES`, `APKG_DESC`, `ESSENTIAL` and `INSTALL_SCRIPTS`
([install scripts](#install-scripts)) ✅.

### `build.sh`: hooks only

`build.sh` is sourced after the build environment and defines functions the driver calls ✅:

| Hook | When |
|---|---|
| `configure_args` | prints extra `./configure` arguments (STYLE=configure) |
| `pre_configure` | exports configure seeds, `ac_cv_…` answers a cross build cannot run (STYLE=configure) |
| `post_configure` | asserts what `config.h` says (STYLE=configure) |
| `make_args` | prints extra make arguments or targets |
| `build` | STYLE=hooks only: configures and builds, writing every compile line into `$BUILD/make.log` |
| `post_build` | asserts the build |
| `stage` | copies the payload into `$DEST`; binaries unstripped, the driver gates and strips them |

It may also set `EXTRA_CFLAGS` (configure and make), `MAKE_CFLAGS` (make only),
`ASM_REVIEWED` (why assembly files in the tree are acceptable) and `ZERO_OK` (payload paths allowed
to be empty) ✅. The hooks see the harness as `$COMMON`, the checkout as `$REPO`, the recipe
directory as `$HERE`, and the toolchain as `$CC`, `$AMIX_CFLAGS`, `$AMIX_HOST_TRIPLET` and
friends ✅.

### `prototype`: written by hand

The prototype lists every object of the payload with its type, mode, owner and group. It is
committed exactly as the installed layout, with no host paths: the roll runs `pkgmk -r <staged
tree>`, which resolves each line against the staged files ✅. `i pkginfo` is generated by `pkgmeta`
from `package.sh`. `pkgmeta check` reads the prototype and refuses, among other things ✅:

- an object outside `PREFIX`, the man tree `/opt/amix/man`, `/etc`, `/var` and `SYSTEM_PATHS`;
- a shared directory that is not `d … 0755 root sys`: `/opt`, `/opt/amix`, `/opt/amix/doc`,
  `/opt/amix/man`, its section directories, `whatis.d` and `replaces.d`. Many packages declare
  them, and the stock `pkgadd -n` stops on an attribute that differs from the one already
  registered;
- an object under `/etc/rc.d`, and a run-level link outside the boot bands;
- an `i` line other than `i pkginfo` and the install scripts `INSTALL_SCRIPTS` lists, and a file
  with one of the six SVR4 script names that it does not list.

It warns, without refusing, about a command in a `bin/` or `sbin/` directory, or a configuration
file, that has no manual page in the payload ✅.

### Install scripts {#install-scripts}

A package can carry install scripts of its own for what a prototype line cannot say, such as a
link whose target depends on the system it is installed on ✅. `INSTALL_SCRIPTS` in `package.sh`
names them, from `preinstall`, `postinstall`, `preremove` and `postremove` (pkgadd runs the first
two, pkgrm the others); each is a file of that name in the package directory and one `i <name>`
line of the prototype, and the roll stamps it with the epoch's time and a fixed mode like everything
else ✅. `request` and `checkinstall` are refused, because apkg runs `pkgadd -n`, where neither may
ask ✅. Such a package installs and removes without questions only through apkg's own engine
(APKGENG's `pkgadd` and `pkgrm`); the stock ones ask the super-user scripts question ✅.
`libsockfix` is the recipe that uses them (`postinstall`, `preremove`) ✅. The rules still say to
prefer pure file payloads where they will do ✅.

### Patches, tests and the README

- **Patches** are unified diffs, applied in name order, each with its reason in its header ✅.
  They carry the licence of the program they modify, not amix's ✅.
- **`tests/smoke.sh`** is the on-box acceptance check: it runs on Amix, so it is written for the
  1992 pre-POSIX Bourne shell (backticks, `expr`, no `grep -q`, no `printf(1)`), and it checks
  what the program prints rather than its exit status ✅. `userland/packages/tools/pkg-smoke/`
  stages it, with its fixtures, for a run on the box ✅.
- **`README.md`** says what the port needed and why: the version chosen, each configure seed and
  patch, what was left out ✅. Analysis goes there, not in commit messages ✅.
- **Manual pages** install as `/opt/amix/man/<sect>/<name>` (troff, no suffix, a name of at most
  14 bytes), aliases as one-line `.so` files, and a `whatis.d/<PKG>` fragment;
  `userland/packages/tools/manpages.sh` does the relayout from upstream's `man<N>/<name>.<N>`
  ✅ ([commands cheat sheet](../reference/commands-cheatsheet.md) has the stock `man` side).

## Categories and sets ✅

A package's **category** is a catalog field for browsing, not a directory. Its **set** says which
install includes it: `base` is in every install beside the chosen set, and the packaged GNU/BSD
userland is in `extra` ✅. On the package host the userland is served from `pkgs/extra/` ✅
([package repository](../how-it-works/package-repository.md)).

## Static and shared variants ✅

A recipe that builds its libraries both ways has a `prototype.shared` beside its `prototype`. The
shared variant is the same package (`PKG`, catalog name, conffiles, source and epoch) at version
`VERSION-SHARED_PKGREV`, where `SHARED_PKGREV` is `PKGREV`, a dot and a lowercase word: `14.s`,
version `6.3-14.s` ✅. apkg splits versions at `.` and `-` and compares a non-numeric pair as
strings, so `6.3-14.s` sorts above `6.3-14` and below `6.3-15` ✅. The driver's `VARIANT` picks
which is built (`shared` unless it says `static`); a recipe without a `prototype.shared` builds
its one variant, static ✅. A box has one variant or the other, and a catalog holds the variant its
build was made with ✅. In 1.1.3, X11R6.3, Motif and CDE ship only their shared variants, and x11contrib
and xztop ship as shared variants ✅.

A program linked against a GCC 14 shared library needs `libamixrt.so.1`, the toolchain's runtime
built position-independent, from the base package `amixrt` ✅. The shared variants say so with a
dependency floor such as `amixrt>=1.0-5` ✅.

## Dependencies and floors ✅

`DEPENDS` and `BUILD_DEPENDS` name catalog packages, space-separated ✅. Dependencies are a
catalog field, written into the generated `deps.conf`, and `apkg` resolves them recursively; SVR4
`depend(4)` files are not used ✅. A `DEPENDS` word may carry a floor, `name>=version`
(`amixrt>=1.0-5`): the lowest version the package works with. It goes into the catalog line as
written; apkg 0.3.14 and later upgrade an installed dependency below the floor first, and an older
apkg refuses the package as a missing dependency ✅. `BUILD_DEPENDS` takes names only, and the
build orders recipes so that each is built after what it names ✅.

## Where a package installs, and the login PATH ✅

New packages install under **`/opt/amix`** (`bin`, `lib`, `man`, `doc`, …), a tree no stock package
owns ✅. They never write, replace or symlink over a stock path, so the stock `pkgadd` conflict
check never fires and a stock `pkgrm` can never take a package's file with it ✅. `/usr/local` is
left to the machine's user; the two oldest packages, `acompat` and `patch`, predate the rule and
still use it ✅.

On an installed system **`/opt/amix/bin` is last on the login PATH**: the installer's first boot
writes `/etc/profile.d/opt-amix.sh`, which appends it ✅. So:

- a tool stock lacks (`less`, `gzip`, `rsync`, `unzip`) runs by its name;
- a tool stock also has (`tar`, `grep`, `diff`, `make`, `ls`) runs the **stock** program by its
  name, and the packaged one by its full path, `/opt/amix/bin/grep`, or for a user who puts
  `/opt/amix/bin` first in `~/.profile` ✅.

No package edits `/etc/profile`; a package that needs a PATH directory ships an
`/etc/profile.d/<name>.sh` drop-in ✅. A script in a package that runs another packaged program
names it by its full path (grep's `egrep` wrapper execs `/opt/amix/bin/grep`) ✅. A command run
through `ssh` without a login (`ssh box command`, and the `scp` or `rsync` it starts) gets the same
order from dropbear 2026.94-7 on, with `/opt/amix/bin` last ✅. amix's
`userland/packages/docs/coexistence.md` gives the reasoning ✅.

## The gates: object code, not exit status ✅

A recipe's build ends in gates that read the object code, because a clean exit from an Amix cross
toolchain has proved nothing more than once ✅. Under GCC 14 they include ✅:

- the m68k SVR4 ELF check and the undefined-symbol listing;
- the no-imported-assembly check: assembly files in the source tree stop the build unless the
  recipe says why they are harmless (`ASM_REVIEWED`);
- the strict **68060 gate**: no 64-bit `MUL.L`/`DIV.L`, `movep`, `cmp2`, `chk2` or `cas2` in any
  file, archive or rolled datastream, checked by three scanners;
- the **FPU gate**: no 68040/68060-only FPU instruction form; the rest are counted per binary;
- the **ll-printf gate**: a binary that imports a libc `printf` function and carries an
  `ll`/`j`/`q`/`L` integer conversion fails unless the recipe has reviewed it;
- the compile-flag gates (`-mno-strict-align` on every compile, no `-Wno-error` reaching make);
- the shared host tools gate: `gencat`, `bdftopcf`, `mkfontdir`, `imake` and `makedepend` come
  from amix's `build/hosttools`, never the build host's.

The roll then checks the datastream: every object's class is in pkginfo's `CLASSES` (the stock
`pkgadd` skips unlisted classes without a word), and a package whose object names do not all fit
s5's 14 bytes is marked `APKG_FSTYPE=ufs`, which apkg refuses to install on s5 ✅. What the gates
catch, and why, is on the [porting traps](porting-traps.md) page.

## One version, one set of bytes ✅

The roll is reproducible: two rolls of one recipe from the same inputs give the same bytes,
wherever the checkout is and whoever rolls it ✅. Every time stamp in the datastream is the
package version's **epoch**: `SOURCE_EPOCH` in `package.sh`, or else the time of the last commit
that changed the package directory ✅. GCC 14 remaps build paths to `/build`, `/src` and `/gcc14`,
and a build-host path left in a payload is refused ✅.

The rule that follows: **a package version names one set of bytes, in every release** ✅. A
changed package takes a new `PKGREV`; a version that has been rolled into a catalog is never rolled
again with other bytes, and `pkgmeta guard` refuses a name at two versions ✅. Any commit that
touches a package directory — a README line or a prototype comment included — moves the epoch,
so it needs either a new `PKGREV` or a `SOURCE_EPOCH` that holds the old time ✅. A new
directory with no commit yet has no epoch, and the driver stops until it is committed or sets
`SOURCE_EPOCH` ✅ (run 2026-11-27).

## See also

- [From a tarball to a .pkg](porting-walkthrough.md) — the walk-through.
- [Sending a package](pull-request.md) — the pull request, CI, licences and review.
- [Porting traps](porting-traps.md) — what SVR4.0 and its libc do to a port.
- [Package management](../how-it-works/package-management.md) — the stock SVR4 `pkgadd` side.
- [The package repository](../how-it-works/package-repository.md) — catalogs, apkg and publishing.
- [The toolchain](../drivers/toolchain.md) — the two cross compilers.

## Sources

- amix `build/pkg/README.md` (the package directory, every `package.sh` key, variants, `pkgmeta`,
  one version per name, the roll, the s5 gate), `build/pkg/pkgbuild.sh` (the hooks and variables,
  the defaults), `userland/packages/CONTRIBUTING.md` (layout and the eight rules),
  `userland/packages/README.md` (the PATH order, licensing), `userland/packages/docs/coexistence.md`
  (prefix, never overwrite, PATH order, `pkgadd` conflicts) and `docs/man-pages.md`, at amix
  `caa8a427`, read 2026-11-27. ✅
- amix `build/pkg/common/gcc14-env.sh` (the GCC 14 gates and environment) and
  `userland/base/pkg/amixrt/package.sh`, read 2026-11-27. ✅
- amix `docs/WHATS-NEW.md` 1.1.3 (the shared variants that ship), read 2026-11-27. ✅
- At amix `2a4ea2ab`, read 2026-11-30: `build/pkg/README.md` and `build/pkg/pkgbuild.sh`
  (`INSTALL_SCRIPTS` and its `pkgmeta check` refusals), `userland/packages/CONTRIBUTING.md`
  (install scripts in the layout, rule 5), `userland/packages/libsockfix/package.sh` and
  `README.md`, `userland/packages/dropbear/README.md` (a remote command's PATH, 2026.94-7); the
  rest of this page checked again there. ✅
- A build of a new recipe in a fresh clone of amix `caa8a427`, in the published build container:
  the driver's refusal of an uncommitted directory without `SOURCE_EPOCH`, 2026-11-27. ✅
