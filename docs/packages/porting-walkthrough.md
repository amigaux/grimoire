---
title: "From a Tarball to a .pkg: Porting a Package to Amix"
summary: A worked walk-through of adding a package to amix — clone, the amix-system files and the build container, building an existing recipe to check the setup, writing package.sh, build.sh and the prototype for a new tool (Info-ZIP UnZip 6.0 as the example), reading the gates when a build stops, regenerating INDEX.md and conf/, make check-packages, and testing the rolled .pkg on an emulated Amix with apkg from a private file:// repository.
status: reviewed
---

# From a tarball to a .pkg

This page takes one upstream tarball to a rolled, gated `.pkg` that installs on Amix, using amix's
own build container, so that nothing but docker is needed on the host. The example is
**Info-ZIP UnZip 6.0**, which stock Amix lacks. It is a worked example, not an amix package: the
recipe below was written for this page and built on 2026-11-27, and every command marked "run"
was run in a fresh clone of amix `caa8a427` on a Linux x86-64 host with docker ✅. The emulator
step at the end is taken from amix's documents and apkg's manual and was not run for this page 🟡.

Read [how amix builds a package](package-system.md) first for what each file is; this page shows
the order you write them in.

## What you need ✅

- **Linux on x86-64, with docker** — the supported build host. podman (`CONTAINER=podman`) and
  other hosts are untested. Your user must be able to run containers; the build runs in them as
  you, not as root.
- **A full clone**, never a shallow one: a package's epoch is read from the history, and the build
  refuses a shallow clone.
- **Disk**: about 3 GB for the two build images, plus the checkout and the system files (about
  0.5 GB) and `out/` (a single small recipe writes a few MB).
- **Network** for the first run: GitHub, `ghcr.io` for the published images, and the package
  source's own site.
- Nothing else: no cross compiler, no Amiga and no Kickstart on the host.

## 1. Fork, clone and get the build container (run) ✅

Fork [amigaux/amix](https://github.com/amigaux/amix) on GitHub, then clone **your fork** in full:

```sh
git clone https://github.com/<you>/amix.git && cd amix
git remote add upstream https://github.com/amigaux/amix.git
system/fetch-amix-system ../amix-system      # the Commodore system files, at the pinned commit
make tools SYSTEM=../amix-system             # the build container images
```

`system/fetch-amix-system` fetches [amigaux/amix-system](https://github.com/amigaux/amix-system) at
the commit `system/amix-system.pin` names and checks every file against `system/MANIFEST.sha256`
(here: 4107 files and 152 links checked, in 3 seconds) ✅. `make tools` pulls the published
images `toolchain/image.ref` names by digest (about 0.9 GB to download), checks that their pins
are the checkout's and that their GCC 14 is the pinned build, and tags them
`amix-toolchain:dist` and `amix-toolchain:media` ✅. `TOOLS_FROM_SOURCE=1` builds the images
instead (19 minutes on a 32-thread machine with no docker cache, per `docs/BUILDING.md`) ✅.
After a toolchain pin changes upstream, run `make tools` again ✅.

## 2. Build an existing package to check the setup (run) ✅

```sh
make recipes/grep SYSTEM=../amix-system
```

This builds `userland/packages/grep` inside the build container, with the checkout at `/src` and
the system files read-only at `/system` ✅. It printed

```
pkg build/userland/pkg/grep-2.5.1a-10.pkg md5 8870c848546d2316cf82220c6b1eb6cb size 158208
```

and took 43 seconds, most of it building the host package tools once ✅. What a build leaves:

| Path | What |
|---|---|
| `out/build/userland/pkg/<PKG>-<VERSION>-<PKGREV>.pkg` | the rolled datastream |
| `out/build/userland/<name>.log` | the whole build log: fetch, patches, build, gates, roll |
| `out/build/userland/<name>/` | the work tree, `configure.log`, `make.log`, the staged payload `dest/`, `BUILD.txt`, `catalog.line` |

`make recipes/<name>` and `sh build/dist.sh recipes/<name>` are the same build ✅. A recipe can also
be built directly on the host with `sh build/pkg/pkgbuild.sh userland/packages/<name>` once the
toolchains are there (`toolchain/extract-g14.sh` copies the container's GCC 14 out; output under
`out/pkg/`), but the container is the reference ✅.

## 3. Choose the tool and its version ✅

Before writing anything, three questions, from amix's porting and coexistence documents:

- **Does it add something over stock?** Port a tool only if the version chosen gives users
  something stock Amix lacks. UnZip does: stock has no `.zip` tools at all.
- **Which version?** Prefer the oldest release that has the features you want. Releases from the
  1990s were written in C89 or K&R C, carry SVR4 branches that were tested on systems like this
  one, and do not assume a 2020s libc ✅. UnZip 6.0 (2009) is the last release and is plain C.
- **What will bite?** Walk the [porting traps](porting-traps.md): floating point, 64-bit
  integers and `printf`, missing libc calls, curses, `/proc`, file name lengths, shell scripts,
  install scripts.

Check that the name is free: `NAME` is the catalog name and the directory name, and `PKG`, the
SVR4 instance, is at most 9 characters ✅. `userland/packages/INDEX.md` lists every name taken.

## 4. Write `package.sh` ✅

```sh
# package.sh -- Info-ZIP UnZip 6.0; assignments only.
NAME=unzip
PKG=unzip
VERSION=6.0
PKGREV=1
SOURCE_EPOCH=1795046400   # 2026-11-19 00:00 UTC
SUMMARY="UnZip 6.0 - list, test and extract .zip archives"
DESC="Info-ZIP UnZip 6.0 under /opt/amix: unzip, zipinfo, funzip and unzipsfx with their manual pages. Stock Amix has no .zip tools."
CATEGORY=archive
SET=extra
LICENSE=Info-ZIP
URL=https://downloads.sourceforge.net/infozip/unzip60.tar.gz
SHA256=036d96991646d0449ed0aa952e4fbe21b476ce994abc276e49d30e686708bd37
SRCDIR=unzip60
STYLE=hooks
TOOLCHAIN=gcc14
PREFIX=/opt/amix
DEPENDS=""
BUILD_DEPENDS=""
```

- Take the sha256 from your own download (`sha256sum unzip60.tar.gz`); the fetcher checks it
  **before** extracting anything ✅. The source is fetched at build time and never committed ✅.
- `SOURCE_EPOCH`: without it, the epoch is the time of the last commit that changed the
  directory, and an uncommitted new directory has none, so the driver stops with
  `[FAIL] no epoch: package.sh sets no SOURCE_EPOCH and … has no commit to take it from` ✅ (run).
  Either commit the directory before the first build, or set `SOURCE_EPOCH` (amix's own `libjpeg`
  recipe sets one). Either way, a later commit to the directory needs a new `PKGREV` or a kept
  epoch ([one version, one set of bytes](package-system.md#one-version-one-set-of-bytes)).
- UnZip's Makefile wants a platform target and flags rather than a configure run, so the recipe
  uses `STYLE=hooks` and builds it itself. A GNU-style tarball usually needs only the default
  `STYLE=configure` and a few hooks (amix's `grep` recipe is a short example).

Check it before building:

```sh
python3 -I build/pkg/pkgmeta check userland/packages/unzip
```

## 5. Write `build.sh` ✅

```sh
# build.sh -- unzip hooks for build/pkg/pkgbuild.sh.
# Hooks only; the reasons are in README.md.

UZ_DEFS="-I. -DUNIX -DSYSV -DNO_LARGE_FILE_SUPPORT -DNO_ZIP64_SUPPORT -DNO_LCHMOD -DNO_LCHOWN -DGOT_UTIMBUF -include utime.h -include $AMIX_GCC14_DECLS"

build() {
	make -f unix/Makefile unzip funzip unzipsfx CC="$CC" LD="$CC" \
		CF="$AMIX_CFLAGS $UZ_DEFS" LF2= >> "$BUILD/make.log" 2>&1 || {
		tail -30 "$BUILD/make.log" >&2; echo "[FAIL] make" >&2; exit 1; }
}

stage() {
	b="$DEST$PREFIX/bin"; m="$DEST$PREFIX/man/man1"; d="$DEST$PREFIX/doc/unzip"
	mkdir -p "$b" "$m" "$d"
	cp unzip funzip unzipsfx "$b/"
	ln "$b/unzip" "$b/zipinfo"
	cp man/unzip.1 man/zipinfo.1 man/funzip.1 man/unzipsfx.1 "$m/"
	cp LICENSE README "$d/"
	chmod 0755 "$b"/*
	chmod 0644 "$m"/* "$d"/*
	. "$HERE/../tools/manpages.sh"
	amix_man_relayout
	amix_man_whatis
}

# crc_i386.S and the qdos, human68k and acorn .s files are other platforms'
# fast paths; the unix build without -DASM_CRC compiles crc32.c and inflate.c.
ASM_REVIEWED="other platforms' assembly only; no -DASM_CRC, the C crc32 and inflate are built"
```

- The `build` hook writes every compile line into `$BUILD/make.log`: the gates read that log ✅.
- `$CC` is the pinned GCC 14 with Amix's predefines, and `$AMIX_CFLAGS` is
  `-m68020-60 -mno-strict-align -O2 -Wall` ✅ (run: the build log prints both). Pass them through;
  do not choose a CPU or FPU flag of your own ([traps](porting-traps.md#floating-point-and-the-fpu)).
- `stage` installs into `$DEST` with the upstream licence text under `/opt/amix/doc/<tool>/` ✅,
  and the man-page helpers move upstream's `man1/unzip.1` to `/opt/amix/man/1/unzip` and write the
  `whatis.d` fragment ✅.
- `zipinfo` is a **hard link**. A symbolic link would need an absolute target, because the stock
  `pkgadd` corrupts a relative one ✅.

## 6. Write the prototype ✅

```
# prototype -- Info-ZIP UnZip 6.0 under /opt/amix (written by hand).
i pkginfo
d none /opt 0755 root sys
d none /opt/amix 0755 root sys
d none /opt/amix/bin 0755 root sys
f none /opt/amix/bin/unzip 0755 root bin
l none /opt/amix/bin/zipinfo=/opt/amix/bin/unzip
f none /opt/amix/bin/funzip 0755 root bin
f none /opt/amix/bin/unzipsfx 0755 root bin
d none /opt/amix/man 0755 root sys
d none /opt/amix/man/1 0755 root sys
f none /opt/amix/man/1/unzip 0644 root bin
f none /opt/amix/man/1/zipinfo 0644 root bin
f none /opt/amix/man/1/funzip 0644 root bin
f none /opt/amix/man/1/unzipsfx 0644 root bin
d none /opt/amix/man/whatis.d 0755 root sys
f none /opt/amix/man/whatis.d/unzip 0644 root bin
d none /opt/amix/doc 0755 root sys
d none /opt/amix/doc/unzip 0755 root sys
f none /opt/amix/doc/unzip/LICENSE 0644 root bin
f none /opt/amix/doc/unzip/README 0644 root bin
```

Every shared directory is `0755 root sys`, every name fits 14 bytes, and nothing is outside
`/opt/amix` ✅. `l` is a hard link in prototype grammar. List exactly what `stage` installs: the
driver checks the staged tree against the prototype ✅.

## 7. Build, and read the gates when it stops (run) ✅

```sh
make recipes/unzip SYSTEM=../amix-system
less out/build/userland/unzip.log
```

The first builds of this recipe stopped three times, each time with the reason in the log, and
each is a trap every port meets:

1. **No epoch** (step 4): fixed with `SOURCE_EPOCH`.
2. **Assembly in the tree**: `ASM WARN assembly sources present …` and
   `[FAIL] assembly in the tree and no ASM_REVIEWED`. The tarball carries x86, QDOS, Human68k and
   Acorn assembly. None of it is built for Unix without `-DASM_CRC`, which the recipe says in
   `ASM_REVIEWED`. Had a fast path been for m68k, the rule is to disable it and assert that the
   C path was compiled ✅.
3. **Implicit declarations are errors under GCC 14**: `unix/unix.c` stopped with
   `implicit declaration of function 'fchmod'` and `… 'utime'`. The Amix headers never declare
   `fchmod`; amix's `build/pkg/common/gcc14/amix-decls.h` does, through `-include
   $AMIX_GCC14_DECLS` ✅. `utime` is declared in `<utime.h>`, which UnZip includes only on the
   systems it knows, so the recipe adds `-include utime.h -DGOT_UTIMBUF`. Declaring the function
   is the fix; `-Wno-error` is not, and the gates refuse it ✅.

The fourth build passed and printed the gates' verdicts ✅:

```
  CLEAN unzip (24776 insns, 9 switch tables sized, 33 long mul/div, none 64-bit; no movep/cmp2/chk2/cas2)
  D4 ok   … (no 64-bit mul/div, movep, cmp2/chk2/cas2; all three scanners)
  FPU      unzip: 0 FPU instructions (runs without an FPU), no 040/060-only form
  NEEDED ok  unzip: interp /usr/lib/libc.so.1, NEEDED /usr/lib/libc.so.1
  LLPRINTF ok  unzip: no ll/j/q/L integer conversion in its data sections
  one-version: unzip 6.0-1 is listed in no root: a new version
  built   /src/out/build/userland/pkg/unzip-6.0-1.pkg (337408 bytes, newc verified, md5 f39f2628…)
  catalog: unzip|6.0-1|unzip|unzip-6.0-1.pkg|f39f2628…|337408|none|archive|UnZip 6.0 - list, test and extract .zip archives
```

`-DNO_LARGE_FILE_SUPPORT -DNO_ZIP64_SUPPORT` keep 64-bit file offsets and `%ll` formats out:
Amix has a 32-bit `off_t`, and its libc `printf` mishandles `ll`
([traps](porting-traps.md#64-bit-integers-and-printf)) ✅. The `-Wformat-overflow` warnings GCC 14
prints for UnZip's `zipinfo.c` are warnings; read them, but they do not stop the build.

## 8. Regenerate the index and run the packages check (run) ✅

A new or changed `package.sh` makes `INDEX.md` and the catalog fragments in `conf/` stale, and
CI's check fails until they are regenerated ✅. Regenerate them with **both** packages directories,
from the top of the checkout:

```sh
python3 -I build/pkg/pkgmeta index userland/packages userland/base/pkg -o userland/packages/INDEX.md
python3 -I build/pkg/pkgmeta fragments userland/packages userland/base/pkg -o userland/packages/conf
make -C build check-packages
```

The two directories are one catalog, and `check-packages` compares the files against both ✅
(run: with `userland/packages` alone, the base packages fall out of `INDEX.md` and `conf/`, and the
check reports `INDEX.md is out of date`). For UnZip the result is one new row in `INDEX.md`, a
`unzip: archive` line in `conf/cats.conf` and `unzip` in the `extra` line of `conf/sets.conf` ✅.

Then the host tests CI runs that touch packages, which need only python3, a C compiler, make and
zlib's headers on the host ✅:

```sh
make -C build test                                  # pkgmeta, the driver, the roll (run: 2 min 21 s)
python3 tools/privacy-check --range upstream/master..HEAD   # after you commit
```

## 9. Write the smoke test ✅

`tests/smoke.sh` runs on the Amix box, as root, from the package's staged directory, and must
work under the 1992 Bourne shell ✅. Make it check what the program prints, one feature per check,
and end with one PASS or FAIL line, as amix's `grep/tests/smoke.sh` does ✅. For UnZip that would
be: extract a small fixture archive, compare the extracted bytes with `sum -r` (the only digest a
stock box has), and list it with `zipinfo`. A fixture file can be listed in `tests/fixtures` or
generated by `tests/mkfixture.py` on the host ✅.

## 10. Test on an emulated Amix 🟡

Test on an emulator first; [Amix on Amiberry](../getting-started/emulation-amiberry.md),
[WinUAE](../getting-started/emulation-winuae.md) and
[FS-UAE](../getting-started/emulation-fs-uae.md) set one up, and
[putting Amix on your LAN](../getting-started/networking-on-the-lan.md) gives it a network. Two
routes put the package on the box.

**Through apkg, from a private repository.** A directory is an apkg repository when the
datastreams are in its `pkgs/` and `gen-catalog.py` has written its catalog ✅. On the host (run):

```sh
mkdir -p ../repo/pkgs
cp out/build/userland/pkg/unzip-6.0-1.pkg ../repo/pkgs/
python3 -I userland/pkgtools/tools/repo/gen-catalog.py -o ../repo ../repo/pkgs
# gen-catalog: wrote ../repo/catalog: 1 package(s), 0 skipped
```

Copy `catalog`, `catalog.md5` and `pkgs/` to the box in **binary** mode (FTP `put` is the reliable
direction), for example to `/var/tmp/repo` ✅, which the next boot empties
([every boot empties `/tmp` and `/var/tmp`](../how-it-works/boot-process.md#rmtmpfiles)). Then, as root on the box, point a private apkg
configuration at it, so the system's own `/etc/apkg.conf` and catalog stay as they are 🟡:

```sh
cat > /var/tmp/apkg-test.conf <<EOF
repo=file:///var/tmp/repo
cachedir=/var/tmp/apkg-test/cache
EOF
apkg -c /var/tmp/apkg-test.conf update
apkg -c /var/tmp/apkg-test.conf install unzip
pkgchk unzip                       # re-checks every installed object; 0 is clean
/opt/amix/bin/unzip -v
apkg -c /var/tmp/apkg-test.conf remove unzip
```

apkg's manual documents `-c <conffile>`, `repo=file://<dir>` and `cachedir`; the catalog lives in
the cache directory's parent, which is why the private configuration names its own ✅. A key the
file does not name takes its built-in default ✅.

**With the stock `pkgadd`, from the datastream.** This is the route amix's own smoke loop takes:
`userland/packages/tools/pkg-smoke/prepare.sh userland/packages/<name>` stages the datastream, the
tests and a non-interactive `admin` file, and its `guest.sh` runs `pkgadd -n -a admin -d <file>`,
`pkgchk`, the smoke test and `pkgrm` on the box ✅. `pkgadd -n` without an admin file stops at the
first question ✅. Use the box's `/usr/apkg/bin/pkgadd` when it is installed, as `guest.sh` does:
the stock one mangles a relative symbolic-link target ✅.

When it passes, commit and send it: [sending a package](pull-request.md).

## See also

- [How amix builds a package](package-system.md) — every file and key.
- [Porting traps](porting-traps.md) — what stops a build or breaks a binary.
- [Sending a package](pull-request.md) — the pull request.
- [Porting a package with an LLM tool](llm/package-guide.md).

## Sources

- Commands run 2026-11-27 in a fresh full clone of amix `caa8a427` on Linux x86-64 with docker
  29: `system/fetch-amix-system`, `make tools` (the published images by digest), `make
  recipes/grep`, the UnZip recipe on this page through four builds, `pkgmeta index` and
  `fragments`, `make -C build check-packages`, `make -C build test`, `gen-catalog.py` into a local
  repository; the outputs quoted are those runs'. ✅
- amix `docs/BUILDING.md` (host requirements, `make tools`, the container, `make recipes/<name>`),
  `build/pkg/README.md`, `build/pkg/pkgbuild.sh`, `userland/packages/CONTRIBUTING.md`,
  `userland/packages/docs/porting.md` §4 (version choice) and `docs/coexistence.md` §5 (value
  over stock), `userland/packages/grep/` and `libjpeg/` (example recipes),
  `userland/packages/tools/pkg-smoke/` and `client-e2e-onbox.sh`, read 2026-11-27. ✅
- amix `userland/pkgtools/docs/design.md` (a local repository has the same layout) and
  `src/apkg/apkg.1` and `README.md` (`-c`, `repo=file://`, `cachedir`), read 2026-11-27; the
  on-box apkg commands were not run for this page. ✅ / 🟡
- The paths, commands and recipe rules on this page checked again by reading at amix `2a4ea2ab`,
  2026-11-30 (`userland/packages/CONTRIBUTING.md` now gives the `pkgmeta index` command with its
  `-o`; the `grep` recipe is still 2.5.1a-10). The builds were not run again. ✅
- Info-ZIP UnZip 6.0, `unzip60.tar.gz`, sha256 `036d9699…6708bd37`, fetched 2026-11-27. ✅
- `/var/tmp` emptied at every boot: amix-system `988b0f8` `etc/init.d/RMTMPFILES`, read 2026-12-07 ✅
  ([boot process](../how-it-works/boot-process.md#rmtmpfiles)).
