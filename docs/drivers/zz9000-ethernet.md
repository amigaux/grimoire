---
title: "Case Study: ZZ9000 ethernet driver (zzn0)"
summary: How the MNT ZZ9000's ethernet port behaves under its two firmware lines (MNT's 1.x and the 2.8 line from 2.8.0), and how the amigaux zz9knet module (char major 57, interface zzn0) drives it on both kernel lines, Zorro II and III. Tested in emulation only.
status: draft
---

# Case Study: ZZ9000 ethernet driver (zzn0)

The MNT **ZZ9000** is a Zorro II/III graphics card with an ethernet port. Its graphics side has had an
Amix driver since 2026-07 ([zz9000](case-studies/zz9000.md)); its ethernet got one in 2026-11:
**`zz9knet`**, an amigaux loadable module, a STREAMS DLPI ethernet provider like the
[Z3660's `zen0`](z3660-ethernet-driver.md), with the interface **`zzn0`** (and `zzn1` for a second
card) ✅. It runs on both kernel lines (k30, the 68030; k46, the 68040 and 68060) and takes the card as
a Zorro II or a Zorro III board ✅.

> **Status: tested in emulation only.** Nobody has run `zz9knet` on a real ZZ9000 yet 🟡. A related
> driver, written separately by the GitHub user **pete02a**, is reported working on a real card (see
> [a real-card result](#a-real-card-result-reported-by-pete02a)); that is their result, not a test of
> this one.

The card shows the host one received frame at a time and sends inside a register write. That is
simple, but the card's firmware comes in **two lines that show received frames differently**, and a
driver has to tell them apart. Most of this page is about that.

## At a glance

| Property | Value | Tag |
|---|---|---|
| Module | `zz9knet`, boot class: loads at start-up when a ZZ9000 is present, beside the card's graphics module `z3660rtg` | ✅ |
| Match | `zorro:6d6e:03` (Zorro II, product 3) and `zorro:6d6e:04` (Zorro III, product 4), the same keys as `z3660rtg`; each module loads on its own match | ✅ |
| Device | character major **57**, `/dev/zzn0` minor 0 ([registry](../reference/major-number-registry.md)) | ✅ |
| Packages | `zz9knet-k30`, `zz9knet-k46`; they need `kbootset` 1.1.0.261128-47 or later, the first whose registry knows major 57 | ✅ |
| Published | 1.0.0-1, written from MNT's firmware, in the 1.1 package repository since 2026-11-29; 1.1.0-1, which adds the 2.8 line, in the amix tree since 2026-11-30, not yet in the repository | ✅ |
| Default mode | polled, every clock tick; `intr=6` (INT6) or `intr=2` (INT2) after a self-test | ✅ |
| Tested | host tests against models of both firmware lines; rows in emulation, where the emulator behaves as the 2.8 line | ✅ |
| Not tested | any real card | 🟡 |
| Licence | MIT; the card's facts were read from the firmware and driver sources named below, for facts only, no code taken | ✅ |

## The two firmware lines

| | MNT firmware (1.x) | The 2.8 line (2.8.0 on) |
|---|---|---|
| Who | MNT Research's own firmware; `main` reports **1.13** | BlitterStudio's firmware, tags 2.8.0, 2.8.1, 2.9.0, 2.9.1 read |
| Version at `0xC0` | 1.13 | 2.8, 2.9 |
| `0x8A` | unused, reads 0 | `ETH_CONFIG`: capability word, bit 0 always set |
| Backlog | 32 frames | 128 frames |
| Empty window | an older frame shown again | an all-zero header |
| Release (`0x82`) | any value written | the frame's serial, or 1; anything else refused |
| Serials | from 1, wrapping through 0 | from 2, never 0 or 1; from 2 again after a receive restart |
| Link state | none | `0x8A` bit 8, from 2.8.1 |

All ✅ from each line's source, except MNT's "older frame shown again", which follows from its slot
handling and has not been observed on a card 🟡.

**Telling them apart.** A driver takes the 2.8 line's rules when the version at `0xC0` reads 2.8 or more,
or bit 0 of the word at `0x8A` is set; MNT's 1.13 does neither and every 2.8-line tag does both ✅.
Firmware nobody has read (BlitterStudio releases before 2.8.0, MNT releases other than the `main`
read) is safest under MNT's rules, which never take a frame twice 🟡.

## How the card's ethernet works

Everything the ethernet uses lies in the **board's first 64 KiB**, at the same offsets on both bus
forms and both firmware lines ✅:

```text
board + 0x0000 … 0x00FF   registers (16-bit)
board + 0x2000 … 0x5FFF   the received frame shown now
board + 0x6000 … 0x7FFF   boot ROM
board + 0x8000 … 0x9FFF   the frame to send
board + 0xA000 …          USB storage
board + 0x10000 …         card memory (the framebuffer)
```

The card is AutoConfig manufacturer `0x6d6e`, product 3 as a Zorro II board and 4 as a Zorro III
board ✅. Both firmware lines answer a register read with the aligned longword at that address and
give the 68k the half it addressed, so `0x82`, `0x86`, `0x8A` and `0x8E` read as the low halves of
`0x80`, `0x84`, `0x88` and `0x8C` ✅.

| Offset | Write | Read | Tag |
|---|---|---|---|
| `0x04` CONFIG | bit 3 set: acknowledge (bit 4 ethernet, bit 5 audio, bit 6 vblank); bit 3 and bit 7 clear: bit 0 is the ethernet interrupt enable, and 0 also clears a pending one; bit 7 set: the vblank enable only | bit 0 ethernet pending, bit 1 audio | ✅ |
| `0x80` ETH_TX | the frame's length: the card sends the TX window | the send result, 0 = sent | ✅ |
| `0x82` ETH_RX | release the frame shown | — | ✅ |
| `0x84`, `0x86`, `0x88` MAC | the station address, two bytes each; a write to `0x88` applies it | the station address | ✅ |
| `0x8A` | MNT: unused; 2.8 line: `ETH_CONFIG` commands | MNT: 0; 2.8 line: capabilities and link | ✅ |
| `0x8C`, `0x8E` | — | MNT: unused; 2.8 line: receive status and counts | ✅ |
| `0xC0` | — | firmware version, major and minor | ✅ |

**Transmit.** Copy the bare frame to `0x8000` and write its length to `0x80`; a read of `0x80` gives the
result ✅. The firmware sends inside that register write (🟡: its handler calls the send routine
directly; how long a real card holds the bus is not measured). Both firmware lines put the result in
the **high byte** of the word read (their own "FIXME"), the emulator in the low byte; "sent" reads 0
either way, so test for 0 only ✅. The 2.8 line's results are 0 sent, 1 not ready, 2 and 3 buffer
errors, 4 a timeout ✅.

**Receive.** The card shows **one frame at a time** at `0x2000`: a 16-bit length, a 16-bit serial
(big-endian), then the frame. A write to `0x82` releases it and shows the next. There is no cursor
register and no view of the other frames held ✅. Whether a frame is new is the driver's comparison of
its serial with the last one taken. The serial counts **every** frame the card received, dropped ones
too, so gaps are normal; it wraps at 65536 ✅. When the backlog is full a new frame is dropped (its
serial still counted) and the held ones stay ✅. The 2.8 line writes the header as one aligned 32-bit
store, so a longword read gets the length and serial of one frame ✅.

**The window after the backlog empties.** On **MNT's line** the firmware goes back to its first slot
without clearing it, so the window shows that slot's earlier frame again, with its older serial 🟡. A
driver that tests only "differs from the last serial", as MNT's own AmigaOS driver and NetBSD's
`zz9k_if.c` do, takes that frame twice. On the **2.8 line** a released slot is cleared, so an empty
window reads an all-zero header and a frame shown is always one not yet released ✅.

**The 2.8 line restarts its receive side.** The backlog is cleared and the serials start again at 2
on: a write to `0x88` (a new station address), a synchronous send that takes over 1 ms (2.8.0 on), a
stall of the asynchronous send, and a change of the receive offset (both 2.9.0 on) ✅. A driver that
takes only frames whose serial is ahead of the last one calls every frame after a restart old, and
stalls. This is from the source; no restart has been seen on a card 🟡.

**`ETH_CONFIG` at `0x8A` (2.8 line).** Read: bit 0 multicast hash, bit 1 link state (2.8.1 on), bit 2
receive offset (2.9.0 on), bit 8 link ready (2.8.1 on: set once auto-negotiation has completed and
the controller runs, **never cleared** when a cable is pulled later) ✅. Write: multicast hash commands,
and `0x1000 | 1` for the receive offset: frames then start 2 bytes later, at `+6`, and their length
word has bit 15 set. The offset is off after every Amiga reset ✅. MNT's firmware has no link
register: it sets the PHY up at start and the host cannot read link or speed ✅.

**Interrupts.** The default line is INT6. A card can be set up to raise INT2 instead (🟡: MNT's driver
picks its interrupt chain from `ENV:ZZ9K_INT2` and the emulator from `zz9000_int2`; how a card is set
to INT2 is not in the firmware's register file). The firmware raises the ethernet interrupt again
while it holds a frame and the enable is on: MNT's on every pass of its main loop, 2.9.x at most every
0.5 ms ✅. Nobody but the card's driver acknowledges it, so an unacknowledged one keeps INT6 asserted.
See [quirk 14](../how-it-works/quirks.md#14-an-unhandled-board-interrupt-storms-the-kernel): the
Z3660 met the same storm.

**A stale header, up to 2.8.x.** A 68k read of the receive window could be answered from the card's
L2 cache with a header 0.1–4 ms old, so an interrupt-driven driver could be told of a frame not yet
there; 2.9.0 fixed it ✅ (the firmware's own note). What else such a read can show is not known 🟡.

**The station address.** Every card starts with the same one, **68:82:F2:00:01:00** ✅. Two ZZ9000s on
one network collide unless all but one are changed. MNT's driver writes the first two words twice
each before the last, with no reason given ✅. On the 2.8 line the write to `0x88` also restarts the
receive side, so a driver should set it only before receive starts.

## How zz9knet follows those rules

- **The serial rule.** The driver takes a frame when its serial is 1–32767 ahead of the last one taken
  ✅. That rejects MNT's old frame shown again.
- **The release.** It releases a frame by writing that frame's serial, which both lines take, and never
  writes to `0x82` while the window is empty ✅.
- **The 2.8 line's restart.** A frame behind the serial rule is taken once the same header has shown,
  unchanged, for two clock ticks, and the count goes on from it: no frame is lost and nothing waits a
  second ✅ (host-tested; the emulator never restarts). The two ticks are longer than the stale header
  of a 2.8.x card.
- **A watchdog, MNT's line only.** If the card held frames while showing one the rule rejects, receive
  would stop for good, because the window moves only on a release. The driver cannot read the card's
  backlog, so it releases when nothing new has shown for a second and the window shows an old frame,
  or when three interrupts in a row found nothing new ✅. On the 2.8 line it never releases a frame it
  has not read: there a release takes whatever is shown, also a frame that has just arrived ✅.
- **Interrupts.** No `spl` masks level 6 in these kernels
  ([interrupt levels](loadable-modules.md#interrupt-levels)), so with `intr=6` the level-6 handler only turns the card's
  interrupt off, notes the work and raises level 2 from software; frames are taken at level 2 ✅. With
  `intr=2` the level-2 handler does it all. In both modes a handler also sits on the other line: a card
  that raises the line it was not told to use is turned to polling, with a console message ✅. A
  start-up self-test checks the handlers; later, a frame that waits three ticks with no interrupt puts
  the board back to polling ✅.
- **Bus width.** Frames move by longwords on Zorro III and by words on Zorro II; on Zorro III the header
  is read as one longword ✅. The card never writes into Amiga memory, so no bounce buffer is needed ✅.
- **The receive offset.** The driver never turns it on, but takes a 2.8-line frame whose length has bit
  15 set as starting at `0x2006` ✅.

The module maps the first 64 KiB of the board: on k46 non-cacheable through `dev_kvmap`; on k30 the
identity map below 1 GiB (Zorro II) and `sptalloc` above it (Zorro III) ✅.

## Using it

```sh
apkg install zz9knet-k46          # or zz9knet-k30; brings kbootset 1.1.0.261128-47 if older
echo 'zzn0 dhcp' >> /etc/inet/interfaces
```

It takes effect at the next start. Each card found prints one console line, for example ✅:

```text
zzn0: ZZ9000, Zorro 3 at 0x40000000, firmware 2.9 (2.8 line), 02:66:01:00:00:03 (set by mac=), polled, link up
```

The bracket names the firmware line found (1.1.0-1 on); on the 2.8 line from 2.8.1 the line ends
with the link (`link up`, `no link yet`). Settings go in `/etc/conf/modreg.local.d/zz9knet`, one
`param name=value` a line, then `kbootset build` and `kbootset commit`; they apply at the next start ✅.

| Parameter | Default | Meaning |
|---|---|---|
| `intr` | `0` | `0` polled every clock tick; `6` the card's INT6; `2` INT2, for a card set up to raise it |
| `mac` | `card` | the first card's station address (e.g. `02:66:01:00:00:03`), or `card` to keep the card's own |
| `mac1` | `card` | the same for the second card |
| `fwline` | `auto` | the firmware line: `auto` tells it at start-up, `mnt` or `2.8` names it (1.1.0-1 on) |

With more than one ZZ9000 on a network, give all but one their own `mac=`; a locally administered
address (second hex digit 2, 6, a or e) is the safe choice ✅. The manual page is zz9knet(7).

## Testing in emulation

Amiberry emulates the ZZ9000's ethernet (upstream since 2026-09-25) with the backends `slirp` (the
default), `slirp_inbound`, a host tap or bridge by interface name, and pcap when built; the keys are
`zz9000_net=` and `zz9000_int2=` ✅. **It behaves as the 2.8 line:** it reports firmware 2.8, holds
128 frames, reads an empty window as zero, takes only the frame's serial or 1 as a release, and
numbers serials from 2 ✅. It differs in four ways: serials number queued frames only (no gaps), there
is no capability word at `0x8A` (it reads back the last write, 0 when nothing was written), no link
and no receive restart ✅. So emulator runs exercise a driver's **2.8-line path, not MNT's**. Amiberry's
own notes list TAP, Zorro II, INT2 and long transfers as not yet qualified ✅.

What ran, on released 1.1.2 systems in emulation, each installing `zz9knet` with `apkg` and giving
the card its own `mac=` ✅:

- ping (56, 1000 and 1472 bytes, both directions) and three 4 MiB ftp round trips compared by sha256,
  on k30 and k46, Zorro II and III, polled, INT6 and INT2: no loss, no errors;
- two 30-minute soaks under ftp, a ping every 50 ms and a CPU-busy guest: 2.1 million frames on k46
  and 1.07 million on k30, no serial gap, no ping lost;
- a card left on INT6 with `intr=2` (the driver said so and polled), ten `ifdown`/`ifup` cycles under
  ping, two cards on one network, a Z3660 `zen0` beside a ZZ9000 `zzn0`, and X on the same card while
  pinging;
- `fwline=mnt`, the MNT path's code against the emulator (which never shows an old frame again), and
  `apkg upgrade` from 1.0.0-1 to 1.1.0-1 on both lines, the local parameters kept.

MNT's line is covered by the host tests' model of its firmware and by reading its source only 🟡.

## A real-card result, reported by pete02a

The 2.8 line's differences were first shown by **pete02a**'s ZZ9000 ethernet driver for Amix
([`pete02a/amix-zz9000-lan-preview`](https://github.com/pete02a/amix-zz9000-lan-preview), MIT) and its
results on a real card: that the card wants the frame's serial as the release, that the send result
is in the high byte, and that `0x8A` and the 2-byte offset exist. zz9knet 1.1.0-1's 2.8-line support
was written after checking each point in the firmware's source, per release; no code was taken from
their driver ✅.

Their README reports their driver (a different driver) running polled on a real **Zorro III ZZ9000
with firmware 2.9.1**, in an A3000 with a 68040 under Amix 1.1.2 on the 68040 line, with 16-bit
register and window access, the release by serial and synchronous sending 🟡. It calls these earlier
results, not a run of the published tree, and gives no logs; it also mentions the Zorro II form on
real hardware. Nothing about interrupts, 32-bit access, the 68030 line or MNT's firmware. This project
has not reproduced it 🟡.

**Still unproven on a real card, both lines** 🟡: the bus hold while the card sends, how soon it
interrupts after a frame and how often it raises again; longword frame copies on Zorro III; whether the
station address really needs its first words written twice; how a card is set to raise INT2; the real
Zorro III window's size and placement; the non-cacheable mapping on a real 68040 or 68060. On MNT's
line: everything in its column above. On the 2.8 line: the restart and the two-tick resync, the
stale header against that wait, the link bit, the receive offset, and 2.8.0, 2.8.1 and 2.9.0 each.

## See also

- [Z3660 ethernet driver (zen0)](z3660-ethernet-driver.md) — the same kind of driver for the Z3660's
  onboard ethernet; zz9knet was written from it and the X-Surf module `xsurf`. Both cards can storm INT6.
- [Case study: zz9000](case-studies/zz9000.md) — the card's graphics driver (`z3660rtg`, char 49).
- [Loadable modules](loadable-modules.md) — module classes, `$match`, `kbootset` and interrupt levels.
- [Major-number registry](../reference/major-number-registry.md) — char 57 and the shared `6d6e` keys.
- [Writing a STREAMS driver](writing-a-streams-driver.md) · [Networking](../how-it-works/networking.md).

## Sources

- amix [`kernel/drivers/zz9knet`](https://github.com/amigaux/amix/tree/master/kernel/drivers/zz9knet) on
  `master` @ `b11261a0` (2026-11-30): `README.md` (the firmware lines, the parameters, how it works,
  the emulation results and the unproven list, the credits), `docs/facts.md` (the card's behaviour with
  a source for each fact, F1–F17), `man/zz9knet.7`, `module/Master` (`$class boot`,
  `$match zorro:6d6e:03,zorro:6d6e:04`, `$majors c:57`, the four parameters), `module/VERSION`
  (1.1.0-1), `CHANGELOG.md` (1.0.0-1 on 2026-11-29, 1.1.0-1 on 2026-11-30) ✅.
- amix `docs/WHATS-NEW.md` (package update 2026-11-29: `zz9knet-k30`/`-k46` 1.0.0-1 with `kbootset`
  1.1.0.261128-47) and the 1.1 catalog at <http://pkg.amigaux.org/1.1/catalog> (both packages at
  1.0.0-1 with `kbootset=1.1.0.261128-47`), read 2026-11-30 ✅.
- MNT ZZ9000 firmware (ZZ9000OS), [source.mnt.re amiga/zz9000-firmware](https://source.mnt.re/amiga/zz9000-firmware)
  `main` @ `55948dc` (2026-10-05; reports 1.13): `main.c`, `ethernet.c`, `ethernet.h`, `zz_regs.h`,
  `memorymap.h` (GPL-3.0-or-later; read for facts) ✅.
- The 2.8 line, [BlitterStudio/zz9000-firmware](https://github.com/BlitterStudio/zz9000-firmware) tags
  v2.8.0 (`672d096`), v2.8.1, v2.9.0, v2.9.1 (`ffaf221`): the same files plus `ethernet_mcast.c`
  (GPL-3.0-or-later; read for facts) ✅.
- MNT's AmigaOS `ZZ9000Net.device` (`net/device.c`, as published 2026-11-28) and NetBSD
  `sys/arch/amiga/dev/zz9k_if.c` (2-clause BSD), read for facts ✅.
- [Amiberry](https://github.com/BlitterStudio/amiberry) `src/zz9000.cpp`,
  `src/include/zz9000_net_protocol.h`, `docs/zz9000-net.md` (ZZ9000 networking since PR #2356,
  2026-09-25), read in a build that merges v8.4.2 (`7fa1772`) ✅.
- [`pete02a/amix-zz9000-lan-preview`](https://github.com/pete02a/amix-zz9000-lan-preview) @ `295960de`:
  `README.md` (the real-card results), `z3/module/zz9000eth.c`, `zzrx.h` (MIT; read for facts). The
  real-card result is their report 🟡.
- [`sources/research-brief.md`](https://github.com/amigaux/grimoire/blob/master/sources/research-brief.md)
  §21, the `kernel/drivers/zz9knet` entry (2026-11-30).
