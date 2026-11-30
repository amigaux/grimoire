---
title: An AGENTS.md for a Package Port
summary: A ready-to-copy AGENTS.md for porting a package to amix with an LLM coding tool — read the grimoire and amix's packaging documents first, the recipe shape, build only in amix's container, the gates decide, no -Wno-error or CPU flags, the stock shell for anything on the box, regenerate the index, keep tool files out of the branch, brief commits, and how to report — with the reason behind each rule.
status: reviewed
---

# An AGENTS.md for a package port

LLM coding tools read a file at the start of a session: `AGENTS.md` for Codex and most others,
`CLAUDE.md` for Claude Code (which can simply point at `AGENTS.md`). For a package port, keep that
file **in your own working directory beside the amix clone, not in the amix branch**: amix carries
no tool files ✅. Copy the template, fill in the bracketed parts, and the rules of the
[LLM package guide](package-guide.md) bind every session. The reasons are
[below the template](#why-each-rule).

## The template

````markdown
# AGENTS.md — rules for AI coding tools porting a package to amix

The job: port [program and version] to Amiga UNIX (Amix), the SVR4.0 system for 68030 and
68040/68060 Amigas, as an amix package in userland/packages/[name]. The amix clone is
[path]; amix-system is [path]. Follow these rules exactly.

## 1. Read before you write

- Platform facts come from the Amix grimoire, https://grimoire.amigaux.org: start at llms.txt,
  search llms-full.txt. Its packages section is the guide for this job.
- Trust its confidence tags: ✅ verified, 🟡 reported, 🔴 unverified. Rely on ✅; say so when
  you rely on 🟡; never raise a tag.
- In amix read: build/pkg/README.md, the header of build/pkg/pkgbuild.sh, the header of
  build/pkg/common/gcc14-env.sh, userland/packages/CONTRIBUTING.md and userland/packages/docs/.
  Use userland/packages/[grep | bzip2 | libjpeg] as the pattern.
- Facts from Linux, the BSDs or later SVR4 releases do not carry over. If the documents do not
  say it, test it.

## 2. The recipe

- One directory: package.sh (assignments only), build.sh (hooks only), a hand-written
  prototype, patches/ (each with its reason in its header), tests/smoke.sh, README.md.
- The source is fetched by URL and checked by sha256. Compute the sha256 from your own
  download. Never commit an upstream tree, a tarball, a binary or a .pkg.
- PKG at most 9 characters. LICENSE as SPDX. The payload under /opt/amix; the upstream
  licence text in /opt/amix/doc/[name]/; man pages in /opt/amix/man/<sect>/<name>.
- Shared directories are `d none <path> 0755 root sys`. Names fit 14 bytes. Symbolic links
  have absolute targets, or use hard links.
- README.md says why: the version chosen, each configure seed and patch, what was left out.

## 3. Build only in amix's container

- `make tools SYSTEM=[amix-system]`, then `make recipes/[name] SYSTEM=[amix-system]`.
  Never build or install a cross compiler, never use the host's gcc.
- Use $CC and $AMIX_CFLAGS as the harness sets them. Never add -mcpu, -m68040, -m68060 or
  -march. Never add -Wno-error or -w: declare a missing function with
  `-include $AMIX_GCC14_DECLS` or the right header.
- No -D_FILE_OFFSET_BITS=64; no %lld or %jd through libc's printf. Never link acompat.
- A build that exits 0 proves nothing. Read out/build/userland/[name].log: the gate lines
  decide. Assert in post_configure/post_build every answer a seed or flag was meant to give.
- After any package.sh change: `python3 -I build/pkg/pkgmeta index userland/packages
  userland/base/pkg -o userland/packages/INDEX.md`, `python3 -I build/pkg/pkgmeta fragments
  userland/packages userland/base/pkg -o userland/packages/conf`, then
  `make -C build check-packages`. Never edit INDEX.md or conf/ by hand.
- Any commit to the package directory moves its epoch. A changed package takes a new PKGREV;
  a change that must not move the bytes (a README line) needs SOURCE_EPOCH set in package.sh
  first.

## 4. Anything that runs on the box

- /bin/sh is pre-POSIX: backticks, expr, no $(...), no $((...)), no local, no arrays, no
  printf(1), no grep -q. smoke.sh checks what the program prints, and ends in one PASS or
  FAIL line.
- Keep each command sent to the box short (under 200 bytes); push a script for anything
  longer. Hold one telnet session for a batch: inetd shuts a service off after 40
  connections in a minute.
- The box's digest is `sum -r`. Copy files in binary mode.

## 5. Commits and the branch

- Brief commits: an imperative subject of at most 72 characters, saying what changed; a body
  only for facts the diff cannot show. No Co-Authored-By for a tool, no "generated with".
- Never commit AGENTS.md, CLAUDE.md or .claude/ into amix.
- Run `python3 tools/privacy-check --range upstream/master..HEAD` before the branch is pushed.
- Do not push and do not open a pull request; [the contributor] does.

## 6. Reporting

End every session with: what changed (files); what was run (commands) with the gate lines
and the smoke test's verdict; the facts relied on, with page or file and tag; what was not
done or could not be checked.
````

## Why each rule

| Rule | Reason |
|---|---|
| Grimoire and amix documents first | Amix's lore is often wrong, and the documents are grounded and tagged ([writing for LLMs](../../contributing/writing-for-llms.md)) ✅ |
| sha256 from your own download | the fetcher verifies the digest before extracting; a remembered digest is a guess ✅ |
| `PKG` ≤ 9, 14-byte names, `0755 root sys`, absolute links | the stock `pkgadd` drops a long instance silently, s5 keeps 14 bytes, `pkgadd -n` stops on differing shared directories, and it corrupts relative link targets ✅ ([porting traps](../porting-traps.md#packaging-traps)) |
| Container only, harness flags only | the build container carries the pinned toolchains, and the gates check the pins and the flags (`-mno-strict-align` on every compile) ✅ |
| No `-mcpu=68060` or `-m68040` | they emit 040/060-only FPU forms that SIGSYS on a 68881/68882 ✅ |
| No `-Wno-error` | an undeclared call that compiles passes arguments wrongly; the gates refuse it ✅ |
| No 64-bit offsets or `%lld` | 32-bit `off_t`; libc's printf treats `ll` as `l` ✅ |
| Never acompat | under GCC 14 each compat symbol has one owner, `libamixc99` ✅ |
| Exit status proves nothing | the toolchain history has silent miscompiles; the gates read the object code ✅ |
| Regenerate with both directories | they are one catalog; CI's `check-packages` compares both ✅ (run) |
| New `PKGREV`, or a pinned `SOURCE_EPOCH` | one version names one set of bytes, and the epoch moves with any commit to the directory unless `SOURCE_EPOCH` holds it (rule 8 of amix's packages `CONTRIBUTING.md`) ✅ |
| Pre-POSIX shell on the box | `/bin/sh` predates POSIX ✅ |
| Short commands, one session | the console truncates canonical input at about 256 characters, and `inetd` throttles at 40 connections a minute ✅ |
| Brief commits, no attribution, no tool files | amix's commit rules; the privacy check's classes 2 and 5 ✅ |
| The contributor opens the pull request | it is a public act, and the pull request should say what was run ✅ |

## See also

- [Porting a package with an LLM tool](package-guide.md).
- [An AGENTS.md for a driver repository](../../drivers/llm/agents-template.md).
- [Sending a package](../pull-request.md).

## Sources

- amix `CONTRIBUTING.md`, `build/pkg/README.md`, `build/pkg/pkgbuild.sh`,
  `build/pkg/common/gcc14-env.sh`, `userland/packages/CONTRIBUTING.md`,
  `userland/packages/docs/porting.md` (§3.6, §7) and `tools/privacy-check`, at amix `caa8a427`,
  read 2026-11-27; checked again at amix `2a4ea2ab` (the `pkgmeta index` command in full, rule 8 on
  the epoch), 2026-11-30. ✅
- The runs of the [walk-through](../porting-walkthrough.md), 2026-11-27. ✅
