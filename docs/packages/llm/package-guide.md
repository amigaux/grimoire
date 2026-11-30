---
title: Porting a Package with an LLM Tool
summary: What to give an LLM coding tool (Claude Code, Codex and the like) before it ports a package to amix — the documents to read, the recipe shape it must follow, the build in amix's container, the gates as the judge rather than the exit status, the emulator test, the pull request, and how to report — with the mistakes such tools make on SVR4.0.
status: reviewed
---

# Porting a package with an LLM tool

This page is for a developer who wants an LLM coding tool, such as Claude Code or Codex, to do much
of the work of porting a package to amix. The tool will write a plausible recipe for any Unix.
Amix is SVR4.0 from 1992 with a 1991 libc, and the defaults a tool brings from Linux are wrong
there in ways that compile cleanly, so it needs grounded documents and a judge it cannot argue
with. amix provides both: its documents, and gates that read the object code ✅. Give it the
[AGENTS.md template](agents-template.md) so the rules bind every session.

The human pages come first: [how amix builds a package](../package-system.md),
[the walk-through](../porting-walkthrough.md), [sending a package](../pull-request.md) and
[porting traps](../porting-traps.md). This page says how to hand them to a tool.

## 1. What to point the tool at

| Source | What the tool gets from it |
|---|---|
| This site's [`llms.txt`](https://grimoire.amigaux.org/llms.txt) and `llms-full.txt` | the platform facts, each with a confidence tag |
| amix `build/pkg/README.md` | the recipe shape and every `package.sh` key |
| amix `build/pkg/pkgbuild.sh` (its header) | the hooks and variables a `build.sh` may use |
| amix `build/pkg/common/gcc14-env.sh` (its header) | what GCC 14 changes and what each gate refuses |
| amix `userland/packages/CONTRIBUTING.md` | the eight rules every recipe follows |
| amix `userland/packages/docs/` | porting, coexistence, man pages, the traps behind the recipes |
| two existing recipes close to the job | `grep` for a configure build, `bzip2` for a plain Makefile, `libjpeg` for libtool and a shared library |

Tell it to read before writing, and to name the file behind each decision in the recipe's
`README.md`. Tell it that facts from Linux, the BSDs and later SVR4 releases do not carry over: if
the documents do not say it, it is a question to test.

## 2. The shape of the work

A port is one directory, built by amix's driver ✅. The tool writes, in this order:

1. `package.sh` (assignments only) with the upstream URL and the sha256 **it computed from its
   own download**, never one it remembers;
2. `build.sh` with only the hooks it needs;
3. the `prototype`, by hand, matching what `stage` installs;
4. `patches/` if needed, each with its reason in its header;
5. `tests/smoke.sh` in pre-POSIX Bourne shell;
6. `README.md`: the version choice, each seed and patch and why, what was left out.

Then it regenerates `INDEX.md` and `conf/` with **both** packages directories and runs
`make -C build check-packages` ([walk-through §8](../porting-walkthrough.md#8-regenerate-the-index-and-run-the-packages-check-run)).

## 3. The build is amix's container, and the gates are the judge

```sh
make tools SYSTEM=../amix-system
make recipes/<name> SYSTEM=../amix-system
```

The tool builds only this way: no cross compiler of its own, no host gcc, no other flags than the
harness's ✅. When a build stops, the reason is in `out/build/userland/<name>.log`, and the tool
reads that log rather than guessing. When it passes, the log's gate lines (`CLEAN`, `D4 ok`,
`FPU`, `NEEDED ok`, `LLPRINTF ok`) go into the report.

The mistakes LLM tools make here, and what the harness answers:

| The tool's instinct | What happens on amix |
|---|---|
| silence an error with `-Wno-error` or `-w` | the gates fail a build whose `make.log` shows `-Wno-error`; declare the function (`-include $AMIX_GCC14_DECLS`) ✅ |
| add `-mcpu=68060`, `-m68040` or `-march` "for speed" | 040/060-only FPU forms SIGSYS on a 68881/68882; the FPU gate refuses them ✅ |
| `-D_FILE_OFFSET_BITS=64`, `%lld`, `%jd` | 32-bit `off_t`; libc's printf mishandles `ll`, and the ll-printf gate fails the binary ✅ |
| link `-lacompat` for `snprintf` | `libamixc99` already owns it; the compat gate fails a GCC 14 link that names acompat ✅ |
| a relative symlink in the payload | the stock `pkgadd` corrupts it; use an absolute target or a hard link ✅ |
| trust configure's `config.h` | probes can read the host; assert the answers in `post_configure` ✅ |
| assume `/dev/urandom`, `/proc/<pid>/stat`, `regcomp`, `setenv`, `mkstemp` | none is in stock Amix; see [porting traps](../porting-traps.md) ✅ |
| edit `INDEX.md` or `conf/` by hand | they are generated; `check-packages` fails until regenerated ✅ |
| a smoke test in bash | the box's `/bin/sh` is pre-POSIX: backticks, `expr`, no `grep -q` ✅ |
| "the build exited 0, so it works" | proves nothing on this platform; the gates and the smoke test decide ✅ |

## 4. Test on an emulator, through apkg

The tool can prepare everything for the box: the private repository on the host
(`gen-catalog.py -o R R/pkgs`), the private `apkg.conf`, and the staged smoke test
([walk-through §10](../porting-walkthrough.md#10-test-on-an-emulated-amix)). Whether it drives the
emulator itself depends on your setup; the [real hardware page](../../drivers/llm/real-hardware.md)
of the driver guide covers giving a tool access to a box and what stays the human's. Commands sent
to the box are short (the console truncates a canonical line at about 256 characters), and the tool
holds one telnet session for a batch, since SVR4 `inetd` shuts a service off for 10 minutes after
40 connections in a minute ✅.

## 5. The pull request is yours

The tool may prepare the branch and the commits; opening the pull request, and what it says, is the
contributor's act, and the maintainers of amix review and merge it
([sending a package](../pull-request.md#review-and-merge)). Before you open it:

- run `tools/privacy-check --range upstream/master..HEAD`;
- keep the tool's own files (`AGENTS.md`, `CLAUDE.md`, `.claude/`) out of the branch: amix carries
  none, and the privacy check refuses them in the maintainers' commits ✅;
- commit messages are brief, say what changed, and carry no AI attribution lines (no
  `Co-Authored-By` for a tool, no "generated with"): the privacy check refuses those in the
  maintainers' commits too ✅, and amix keeps a contributor's commits exactly as written;
- the pull request says what was run and on what: the build's gate lines, the emulator and its CPU,
  the smoke test's output.

## 6. How to report

Ask the tool to end each session with:

- **what changed** (files) and **what was run** (commands), with the gate lines and the smoke
  test's verdict;
- **which facts it relied on**, with the page or file and its tag; a 🟡 or 🔴 fact named as such;
- **what it did not do** or could not check, plainly.

A finding about the platform that the documents lack (a missing declaration, a libc function that
misbehaves) belongs in the recipe's `README.md` and in an issue or discussion on amix.

## See also

- [An AGENTS.md for a package port](agents-template.md).
- [Writing an Amix driver with an LLM tool](../../drivers/llm/driver-guide.md) — the same approach
  for drivers.
- [Porting traps](../porting-traps.md).

## Sources

- amix `build/pkg/README.md`, `build/pkg/pkgbuild.sh`, `build/pkg/common/gcc14-env.sh`,
  `userland/packages/CONTRIBUTING.md`, `userland/packages/docs/porting.md` (§3.6 the shell, §7 the
  console and inetd), `tools/privacy-check` (classes 2 and 5), `CONTRIBUTING.md` (contributors'
  commits kept as written), at amix `caa8a427`, read 2026-11-27; checked again at amix
  `2a4ea2ab`, 2026-11-30. ✅
- The runs of the [walk-through](../porting-walkthrough.md), 2026-11-27. ✅
