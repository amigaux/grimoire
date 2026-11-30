---
title: Sending a Package to amix
summary: The pull request that adds a package to amix — fork and branch off master (the release line takes new packages), what the pull request must contain, what CI and the privacy check look at and what they do not, the licence rules (amix is MIT, a package keeps its upstream licence and ships its text; no CLA, no sign-off), review and merge by the maintainers of amix without squashing, the contributor named as the package's maintainer, and what happens after the merge.
status: reviewed
---

# Sending a package to amix

A package reaches amix as a pull request against `master` of
[amigaux/amix](https://github.com/amigaux/amix) ✅. This page is the checklist for that pull request
and what happens to it. The recipe itself is described in
[how amix builds a package](package-system.md) and built in the
[walk-through](porting-walkthrough.md).

## Branch off `master` ✅

Work on amix happens on `master`: contributors fork it and open a pull request against it, and a
point release of 1.1 is built at a commit of it ✅. Fork amix, branch off an up-to-date `master`
and open the pull request against `master` ✅:

```sh
git fetch upstream
git switch -c unzip upstream/master
# … the recipe, the regenerated INDEX.md and conf/ …
git push -u origin unzip
```

`master` is never rewritten, so a commit hash cited anywhere stays valid ✅. Keep a pull request
to one topic: one package, or one package and the library it needs ✅.

## What the pull request contains ✅

- **The package directory** `userland/packages/<name>/`: `package.sh`, the `prototype`
  (and `prototype.shared` for a shared variant), `build.sh` if the recipe has hooks, `patches/`
  with each reason in its header, `tests/smoke.sh`, `man/` for pages of your own, install scripts
  if the package needs them (`INSTALL_SCRIPTS`, see
  [how amix builds a package](package-system.md#install-scripts)), and `README.md` saying what the
  port needed and why, with **you named as the package's maintainer**.
- **The regenerated `userland/packages/INDEX.md` and `userland/packages/conf/`**, made with both
  packages directories ([walk-through §8](porting-walkthrough.md#8-regenerate-the-index-and-run-the-packages-check-run)).
  They are generated files: never edit them by hand.
- **Nothing else from the build.** No upstream source tree, no tarball, no built binary and no
  `.pkg`: the source is fetched at build time by URL and sha256, and everything a build writes stays
  in the ignored `out/` ✅.
- **Nothing SVR4-derived**: no stock Amix header, library, object or binary. The toolchain's
  sysroot provides them at build time ✅.
- **Never** Commodore system files, Kickstart ROMs, disk or card images, or large binaries ✅.

`userland/packages/NOTICE` lists the licence of every program the packages contain, and `INDEX.md`
(generated) lists each package's ✅. The guides do not say whether a pull request adds a line to
`NOTICE` or an entry to `userland/packages/CHANGELOG.md`.

### Commit messages ✅

An imperative subject of at most 72 characters that says what changed; a body only for the facts
the diff cannot show: why, hashes, checksums, measured numbers ✅. Analysis goes in the recipe's
`README.md` ✅. Your commits are merged as you wrote them, so write them for the history ✅.

## Licences ✅

- **amix is MIT**, and a contribution comes in under the same licence: **no CLA and no sign-off
  line** ✅.
- **A packaged program keeps its own licence.** `package.sh` names it as an SPDX identifier or
  expression (`LICENSE=GPL-2.0-or-later`; `LICENSE="MIT AND X11"` for several), and the package
  **ships the upstream licence text** under `<prefix>/doc/<tool>/`, listed in the prototype ✅.
  The pinned source URL and sha256 beside the patches are the corresponding source of the binary
  ✅.
- **Patches** carry the licence of the program they modify; amix's MIT grant does not extend to
  them, nor to the packaged program or its binaries ✅.
- A directory that carries someone else's code keeps its own licence file ✅.
- Built binaries link the stock Amix startup objects and shared `libc.so.1`; their distribution
  was approved by Amiga Corporation on 2026-09-23 ✅. Statically linking other stock object code,
  such as the stock `libm.a`, into a payload is something the publish-side licence gate looks for
  ✅ ([package repository](../how-it-works/package-repository.md)).

## What CI looks at ✅

`.github/workflows/ci.yml` runs on every pull request against `master` ✅. Three jobs:

| Job | What it does for a package pull request |
|---|---|
| **privacy** | `tools/privacy-check` over the pull request's commits, base to head, public classes only |
| **host tests** | among others `make -C build test` (pkgmeta, the driver, the roll) and **`make -C build check-packages`**: every `package.sh` passes `pkgmeta check`, one version per name over both variants, `BUILD_DEPENDS` without a cycle, and `INDEX.md` and `conf/` are current |
| **kit** | the build container, the dlm kit and modules, and the packaging harness's selftests (the 68060 and GCC 14 gates, the one-version guard, the reproducible roll) |

**CI does not build your package.** No job runs `make recipes/<name>` ✅. Build it, read its gates
and run its smoke test yourself, and say in the pull request what you ran.

`CONTRIBUTING.md` asks that CI pass; `docs/ci.md` says it is not yet a required check for a merge,
and that a red run is a finding to fix ✅.

### The privacy check ✅

`tools/privacy-check` refuses five classes of material ✅:

1. private network addresses (RFC 1918 IPv4, IPv6 ULA);
2. local tool files (`CLAUDE.md`, `CLAUDE.local.md`, `AGENTS.md`, `.claude/`);
3. secrets: private keys, token shapes, passwords in configuration files, password hashes,
   `.netrc` and SSH key files;
4. disk and ROM images, compiled Python, blobs over 2 MB, and the system files listed in
   `system/MANIFEST.sha256`;
5. AI attribution in commit messages.

Classes 1, 3 and 4 apply to every commit; classes 2 and 5 to the maintainers' own commits, since
contributors' commits are kept as written ✅. Run it before you push:

```sh
python3 tools/privacy-check --range upstream/master..HEAD
```

Exit 0 is clean, 1 lists the hits, 2 is a usage error ✅. Keep tool files out of the pull request
in any case: amix carries none.

## Review and merge

The maintainers of amix review the pull request and merge it; today that is the project owner's
account, the one entry in `.github/CODEOWNERS` ✅. Sending a package does not give you write access
to amix, a code-owner entry or a merge of your own: the merge is always the maintainers' step. A
pull request is **merged without squashing**, so its commits stay as written; `master` is never
rewritten ✅.

You are named as the package's maintainer in its `README.md`. That file is also where the reasons
behind each seed and patch are written down ✅.

## After the merge ✅

- A merged package is in the source, not yet on any machine. **Pull requests never publish
  anything** ✅.
- Packages reach users through a release's repository, `http://pkg.amigaux.org/<release>`. A
  **point release** adds to its release's repository without starting a new one ✅: 1.1.3
  (2026-11-27) was packages only, among them new ones (`x11contrib`, `regex`, `libjpeg`, `cxxrt`),
  and a 1.1, 1.1.1 or 1.1.2 system took them with `apkg` ✅. A package can also be added between
  releases: the package update of 2026-11-29 put `libsockfix` and the ZZ9000 ethernet modules into
  the 1.1 repository with no new release number ✅.
- **Publishing is a manual maintainer step** (pkgtools' `tools/repo/publish.sh`) ✅. The release
  step keeps every published file byte for byte and refuses a published name and version whose
  bytes differ ✅ — which is why a merged package's directory takes a new `PKGREV` for any later
  change ([one version, one set of bytes](package-system.md#one-version-one-set-of-bytes)).
- On a box, a published package installs with `apkg install <name>`, and a fixed one arrives with
  `apkg upgrade` ✅.

## Checklist

- [ ] Branch off `upstream/master`; one topic.
- [ ] `package.sh`: `PKG` ≤ 9 characters, SPDX `LICENSE`, `URL` and `SHA256` of the upstream
      tarball, `SET=extra`, a fitting `CATEGORY`.
- [ ] The payload under `/opt/amix`; shared directories `0755 root sys`; names ≤ 14 bytes or the
      package is UFS-only; symbolic links absolute, or hard links.
- [ ] Upstream licence text in `/opt/amix/doc/<tool>/`; manual pages in `/opt/amix/man/<sect>/`.
- [ ] `make recipes/<name> SYSTEM=…` builds and every gate passes; no `-Wno-error`.
- [ ] `INDEX.md` and `conf/` regenerated with both directories; `make -C build check-packages`
      passes; `make -C build test` passes.
- [ ] `tests/smoke.sh` written for the Bourne shell; installed, smoke-tested, `pkgchk`ed and
      removed on an emulated Amix.
- [ ] `README.md` gives the version choice, each configure seed and patch, and what was left out,
      and names you as the package's maintainer.
- [ ] `tools/privacy-check --range upstream/master..HEAD` is clean; no tool files; brief commit
      messages.
- [ ] The pull request says what you ran and on what (emulator, CPU, kernel line).

## See also

- [How amix builds a package](package-system.md).
- [From a tarball to a .pkg](porting-walkthrough.md).
- [Porting traps](porting-traps.md).
- [The package repository](../how-it-works/package-repository.md) — catalogs, publishing, the
  licence gates.

## Sources

- amix `CONTRIBUTING.md` (fork, branch, pull request against `master`, no squash, CI, MIT with no
  CLA or sign-off, what never goes in, commit messages), `docs/RELEASING.md` (master never
  rewritten, releases, package updates), `docs/ci.md` and `.github/workflows/ci.yml` (the jobs; not
  yet required), `.github/CODEOWNERS`, `tools/privacy-check` (the five classes, `--range`, whose
  commits are ours), at amix `caa8a427`, read 2026-11-27, and checked again at amix `2a4ea2ab`,
  2026-11-30. ✅
- amix `userland/packages/CONTRIBUTING.md` (rules, publishing is manual, pull requests never
  publish), `userland/packages/README.md` and `NOTICE` (licensing), `release/README.md` (a point
  release adds to its repository; published bytes kept), `docs/WHATS-NEW.md` 1.1.3, read
  2026-11-27; `docs/WHATS-NEW.md` (the package update of 2026-11-29) and `build/pkg/README.md`
  (`INSTALL_SCRIPTS`) at amix `2a4ea2ab`, read 2026-11-30. ✅
- The review policy for package pull requests (the maintainers of amix review and merge; the
  contributor is named as the package's maintainer in its `README.md`), first-party record,
  2026-11-30.
- amix `userland/pkgtools/tools/repo/payload-licence-gate.py` (stock object code in a payload),
  read 2026-11-27. ✅
- `tools/privacy-check --help` and an empty-range run in a fresh clone, 2026-11-27. ✅
