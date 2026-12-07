---
title: Putting Amix on your real LAN (Amiberry)
summary: Three ways to network an Amiberry-emulated Amix, tested with amigaux 1.1.4 on Amiberry 8.5.0 and an 8.4.2-based build — Amiberry's user-mode network (slirp; one .uae line, nothing on the host, the guest's default `* dhcp`, outbound only); a bridge with DHCP (`a2065=tap0`, guest untouched); and a real LAN host with its own static address on a routed TAP plus proxy ARP, set up by a host script that chooses the addresses and prints the lines to copy. Includes a machine config that runs 1.1.4 on both builds, and the stock 2.1 file edits for systems without amix-base.
status: draft
---

# Putting Amix on your real LAN (Amiberry)

This page connects an emulated Amix to your network, from the simplest way (outbound only,
nothing to set up) to a **real, reachable host on your physical LAN** — with a static IP, a
working default gateway, **DNS name resolution and internet access**, reachable inbound
(telnet/ssh/ftp), and **coming up automatically at boot**. Every way below was run on
2026-12-07 with the published amigaux 1.1.4 image on a Linux host, under Amiberry **8.5.0** (the
newest release, built from its tag) and under an Amiberry **8.4.2**-based build, unless a
section says otherwise ✅. The routed TAP was first verified end to end in 2026-06 on Amiberry
**8.1.6** with stock Amix **2.1 / SVR4.0** ✅.

For the routed TAP on **amigaux 1.1**, the guest half is one line in `/etc/inet/interfaces`
(plus a `dns` line):
amix-base's `ifup` sets the address, the default route and DNS from it at every boot
([Step 3](#step-3-inside-amix-amigaux-11)) ✅. The hand edits a stock 2.1 system needs
(`/etc/inet/hosts`, `rc.inet`, the DNS library swap, `S69inet`) are kept below under
[Step 3 on stock Amix 2.1 only](#step-3-on-stock-amix-21-only).

For the routed TAP, the result, with the **example values** used throughout. They are documentation addresses (RFC 5737, `192.0.2.0/24`): substitute your own LAN's free address, gateway and DNS servers everywhere they appear below.

| | |
|---|---|
| Amix IP | `192.0.2.38/24` (`aen0`) |
| Gateway | `192.0.2.1` (your LAN's gateway) |
| DNS | `192.0.2.14`, `192.0.2.23` (your LAN's DNS servers) |
| From the LAN | `ping 192.0.2.38`, `telnet 192.0.2.38` reach Amix |
| From Amix | `ping www.google.com`, internet, NFS, etc. |

It builds on the conceptual [networking page](../how-it-works/networking.md) (the SVR4 STREAMS stack, `aen0`, static-IP/no-DHCP, DNS-off-by-default) and [the Amiberry page](emulation-amiberry.md): **Amiberry 8.x fully runs and installs Amix** — its A3000 on-board SCSI emulates the disk (ID 6) and tape (ID 4) — and adds real A2065 networking. ✅

> Substitute your own IP/gateway/DNS throughout. The host-side helper in
> [`tools/host-net/`](https://github.com/amigaux/grimoire/tree/master/tools/host-net/) chooses
> the interface and two free addresses of your LAN itself and prints the lines for the
> `.uae` file and the guest (see Step 1); it refuses these documentation addresses.

## Three ways to network an emulated Amix

| Way | When to choose it | Status |
|---|---|---|
| **[Amiberry's user-mode network](#slirp)** (slirp) | Outbound access (`apkg`, `ftp` out, name lookups) with nothing set up on the host and no root: the emulator itself carries the guest's traffic, and other machines do not reach the guest by its own address | ✅ (both builds) |
| **[A bridge, with DHCP](#bridge)** | A wired host where a bridge is acceptable: the guest is an ordinary LAN host and takes its address from your DHCP server, with nothing typed in the guest | ✅ guest half (both builds, in a private network namespace); 🟡 on a real host bridge |
| **A routed TAP with proxy ARP** ([Step 1](#step-1-host-side-proxy-arp-routed-tap) onwards) | The guest needs its own address on your LAN, reachable from other machines, and you want no bridge: the host forwards at the IP layer, so its own address and route stay untouched | ✅ (both builds, on a wired home LAN; 2026-06, stock 2.1) |

## First: a machine config that runs amigaux 1.1 {#machine}

All three ways start from a machine that boots. These lines ran the published amigaux 1.1.4
image on both builds, booting in 30 to 45 seconds, with `apkg update` and `apkg install` working
on the first try ✅. Put them in your `.uae` file, with your own Kickstart and disk image paths:

```ini
cpu_model=68030
fpu_model=68882
mmu_model=68030
cpu_compatible=false
cpu_24bit_addressing=false
cpu_speed=max
cycle_exact=false
cachesize=0
chipset_compatible=A3000
chipmem_size=4
a3000mem_size=64
scsi_a3000=true
kickstart_rom_file=Kickstart v2.04 r37.175 (1991)(Commodore)(A3000).rom
hardfile2=rw,DH0:/path/to/amix-1.1.4-k30-4g.img,32,1,2,512,0,,scsi6_a3000
```

What each of the less obvious lines prevents, on both builds ✅:

- **`cpu_24bit_addressing=false`**: without it the CPU keeps 24-bit addressing, and the screen
  stays grey.
- **`a3000mem_size=64`**: with no fast RAM the boot stops at `amix-boot: L4 no memory`. 64 MB
  needs the 1.1 kernel; a stock 2.1 kernel takes at most 16 MB
  ([Amix on Amiberry](emulation-amiberry.md#minimum-machine-config)).
- **`chipmem_size=4`**: with 512 KB of chip RAM the console reports
  `bitmap allocation failed at plane 0`.
- **`cycle_exact=false`**: with cycle-exact timing the first `apkg update` after each boot fails
  with `catalog md5 mismatch` and leaves no catalog, so `apkg install` then says to run
  `apkg update` first; the second update works. Why is not known.
- **`cpu_speed=max`**: the boot and transfers are faster; on its own it does not cure the
  `apkg` failure above.
- **Keep `fpu_model` after `cpu_model`**: the `cpu_model` line clears the FPU. **Do not add a
  `cpu_type=` line** after `cpu_model`: it resets the model, and the machine did not boot.

The network lines for each way follow.

## The easiest way: Amiberry's user-mode network (slirp) {#slirp}

Amiberry can carry the guest's traffic itself, through its built-in user-mode network stack
(slirp). Nothing is set up on the host, nothing runs as root, and an amigaux 1.1 guest needs no
change at all: the `* dhcp` line a fresh install writes in `/etc/inet/interfaces` takes its
address from Amiberry ✅.

**In the `.uae` file**, added to the [machine config](#machine), one line for an A2065 ✅:

```
a2065=slirp
```

or, for an X-Surf-100 (Zorro II), two ✅:

```
xsurf100z2_rom_file=:ENABLED
xsurf100z2_rom_options=slirp
```

or, for a ZZ9000, the board's own lines and its network ✅:

```
gfxcard_type=ZZ9000_Z3
gfxcard_size=128
zz9000_net=slirp
```

Keep `zz9000_net=slirp`: Amiberry 8.5.0 puts the ZZ9000 on slirp without it, but the
8.4.2-based build leaves the card's ethernet disconnected, so its driver loads and asks for a
lease and `zzn0` never comes up ✅.

**In the guest**, nothing. At boot `ifup` takes a DHCP lease from Amiberry and sets ✅:

| | |
|---|---|
| Address | `10.0.2.15/24` (on `aen0`; `xsf0` for the X-Surf-100, `zzn0` for the ZZ9000) |
| Default route | `10.0.2.2` |
| Name server | Amiberry's own, at `.3` of the same network, in `/etc/resolv.conf` |

With that, `ping pkg.amigaux.org`, `apkg update` and `apkg install` work ✅. If you have
changed the `interfaces` file to a static line for your LAN, put `* dhcp` back for this way.
The guest answers on the network 30 to 47 seconds after the emulator starts ✅. A first boot left at its defaults names the machine `amix-ffff`, since
Amiberry's DHCP gives no host name, and it keeps that name until a line of the `interfaces`
file gives one with `name` ✅.

**What it does not do:**

- **Nothing reaches the guest by its address.** `10.0.2.15` exists only inside the emulator;
  the host and other machines reach the guest only through ports you forward (below) ✅.
- **One network card per emulator** on this way: a second card on slirp is refused with
  `SLIRP is already in use by another network card` ✅.
- **No IP datagrams larger than the MTU.** On Amiberry 8.5.0, built from its tag with GCC 15.2
  at `-O3`, the guest's `ping -s 10.0.2.2 4000` (a datagram sent in three fragments) killed the
  emulator with a segmentation fault; 1400 and 2000 bytes did not ✅. The 8.4.2-based build,
  which carries a fix to slirp's fragment reassembly, survived 4000 bytes ✅. So avoid UDP and
  ICMP datagrams over about 1500 bytes through slirp, such as NFS over UDP with 8 KiB
  transfers. Ordinary traffic did not fragment: DNS, `apkg`, telnet, ssh, and 4 MiB copied each
  way by `scp` crossed slirp on both builds ✅. Release packages built with another compiler or
  other flags may differ; not checked.

**Reaching the guest from the host: forwarded ports.** Each `slirp_redir` line in the `.uae`
file forwards one port of the host to one port of the guest, as
`slirp_redir=tcp:<host port>:<guest port>:10.0.2.15` ✅:

```
slirp_redir=tcp:2323:23:10.0.2.15
slirp_redir=tcp:2222:22:10.0.2.15
```

and then, on the host ✅:

```sh
telnet 127.0.0.1 2323                     # the guest's login prompt
ssh -p 2222 root@127.0.0.1                # the guest's dropbear, with a stock OpenSSH client
scp -O -P 2222 file root@127.0.0.1:/tmp/  # -O: see below
```

- **The guest's address cannot be left out.** `slirp_redir=tcp:2347:23` is accepted, and a
  connection to the port is opened and closed at once ✅.
- **Use host ports from 1024 up.** Amiberry's variant `a2065=slirp_inbound` forwards the
  host's ports 21, 22, 23 and 80 to the guest, but an ordinary Linux user may not open ports
  below 1024: as such a user it opens nothing and logs nothing ✅. On a host that runs its own
  SSH server, `ssh -p 22 localhost` then logs in to the host, not the guest 🟡.
- **`scp` needs `-O`.** OpenSSH 9 and later copy over SFTP by default, and the dropbear
  package has no SFTP server, so a plain `scp` ends with `scp: Connection closed` ✅; `-O` uses
  the old protocol, which works (4 MiB each way, the same SHA-256 at both ends) ✅. `sftp` fails
  for the same reason 🟡. `ssh` needs no option ✅.
- **FTP** (`slirp_redir=tcp:2121:21:10.0.2.15`) works only in active mode, and not from
  `127.0.0.1`: connect to the host's own LAN address and the forwarded port, with passive mode
  off ✅. A passive transfer timed out, and an active one to `127.0.0.1` failed with
  `425 Can't build data connection` ✅.

## A bridge, with DHCP {#bridge}

The guest becomes one more machine on your wired LAN and takes its address, router and name
servers from your DHCP server, as a fresh amigaux 1.1 install's `* dhcp` line asks; nothing is
typed in the guest. The host puts its wired interface and a tap into one bridge.

**How far this has been run:** the guest half in full on both builds (a lease, the router and
name server from DHCP, `apkg update` and `apkg install`) ✅, on a bridge and tap built the same
way inside a private network namespace on the host, with a DHCP server (dnsmasq) on the bridge
standing in for your router. A bridge holding a real host's wired interface has not been
run 🟡.

**In the `.uae` file**, added to the [machine config](#machine), the A2065 on the tap ✅:

```
a2065=tap0
```

The card's MAC address is then `00:80:10` followed by the tap's last three bytes, and stays
the same from boot to boot ✅; see [Step 2](#step-2-amiberry-config) for choosing one yourself.

**Not the X-Surf-100 on Amiberry 8.5.0.** On a bridged tap its DHCP requests go out and the
server's offers reach the tap, but the guest never takes the offer ✅: 8.5.0's NE2000-family
boards do not read what arrives on a tap 🟡 (from source; the 8.4.2-based build carries a fix,
and there the X-Surf-100 got its lease within 30 seconds ✅). The X-Surf-100 works on
[slirp](#slirp) on both builds.

**On the host**, as root, once per start of the host 🟡 (the commands of the namespace run,
not run on a real host's interface):

```sh
ip link add br0 type bridge
ip link set <wired interface> master br0     # its address must move to br0
ip tuntap add dev tap0 mode tap user <your user name>
ip link set tap0 master br0
ip link set tap0 up
ip link set br0 up
```

then give `br0` the host's address, by a DHCP client on `br0` or a bridge profile in
NetworkManager. Until then the host itself is off the network, so do not do this over a
remote login to the host 🟡. A wireless interface cannot be put in such a bridge in the
usual way; use the [user-mode network](#slirp) or the routed TAP there 🟡.

## Why this works on Amiberry (and the design choice)

- **Amiberry ≥ 8.0** added a **TAP backend** for the emulated **A2065** card: set
  `a2065=tap0` and Amiberry attaches the card to a Linux TAP via `TUNSETIFF`. This
  uses `/dev/net/tun` (no `cap_net_admin`, no libpcap), which is why it works even
  in locked-down environments where pcap capture is blocked. ✅
- We then run the **host as a proxy-ARP router** between that TAP and the LAN NIC,
  routing the guest's `/32` at the TAP. This makes Amix a real LAN host **without
  ever touching the host's own IP, default route, or NetworkManager** — so it can't
  knock the host off the network. ✅
- On the LAN side the host answers ARP for the **guest's one address only** (a proxy
  entry, `ip neigh replace proxy <guest> dev <LAN NIC>`), never interface-wide. Interface-wide
  proxy ARP (`net.ipv4.conf.<NIC>.proxy_arp=1`) makes Linux answer for any address it
  routes out of another interface: on a host with two interfaces in one subnet (wired
  and Wi-Fi on the same LAN, say), that is every address of the LAN, and other devices
  see address conflicts 🟡. The TAP side keeps interface-wide proxy ARP, since only the
  guest is behind it. On a host with a wired and a wireless interface in the guest's
  subnet, the host held exactly one proxy entry (the guest's, on the wired interface)
  and `proxy_arp` read `0` on both LAN interfaces and `1` on the TAP ✅. Guest traffic
  over the TAP in this form ran on 2026-12-07: another machine on the LAN pinged the guest,
  and its neighbour table held the guest's address with the host's wired MAC, the same entry
  as the host's own address ✅.
- A **true L2 bridge** (`br0` enslaving the NIC + `tap0`, host IP moved onto `br0`)
  also works and is more "native", but it momentarily blips the host's connectivity
  and risks the uplink for no functional gain here. The guest then takes its address
  by DHCP: see [the bridge](#bridge).

## Step 1 — Host side (proxy-ARP routed TAP)

On an ordinary home LAN, run the helper with no values, from a copy of the
[grimoire repository](https://github.com/amigaux/grimoire):

```sh
git clone https://github.com/amigaux/grimoire.git && cd grimoire
```

First see what it would choose (this needs no root), then run it:

```sh
sh tools/host-net/amix-lan-up.sh --dry-run     # prints the choice, changes nothing
sudo sh tools/host-net/amix-lan-up.sh
```

With nothing set, it works out everything and says what it chose ✅ (run as root twice on
2026-12-07 on a Linux host on a wired home `/24`, once for each Amiberry build: the same choice
each time, a second run that kept it, and `amix-lan-down.sh`; the host had no `arping`, so
the addresses were probed with `ping` only, and the `arping` path is checked against stubbed
commands only 🟡):

- **The LAN interface (`ETH`)** is the one the default route uses, and the **gateway** is that
  route's router. It stops with a message asking for `ETH=` when that interface is wireless,
  or when another interface also has an address in the same subnet, rather than guess.
- **Two free addresses** of that subnet: the guest's (`GUEST_IP`) and the host's end of the
  tap (`TAP_ANCHOR`). It tries from the top of the range downwards and skips an address that
  is the host's or the gateway's, is in the host's neighbour table, or answers `arping` (as
  root) or `ping`. It uses only a private subnet (`10.`, `172.16.`–`172.31.`, `192.168.`) of
  `/24` to `/30`, and otherwise stops and asks for the two addresses.
- **It keeps the choice** in `/var/lib/amix-lan/addresses` and every later run, the
  [boot-time service](#persistence-survives-reboot) included, uses the same addresses, so the
  guest's line never has to change. `amix-lan-down.sh` removes everything else the script
  set up and leaves only that file, on purpose ✅; delete it to choose again, or to leave the
  host exactly as it was before the first run ✅:
  ```sh
  sudo sh tools/host-net/amix-lan-down.sh
  sudo rm /var/lib/amix-lan/addresses
  ```
- **It never takes over a tap it did not make.** The saved file names the tap; when a tap of
  that name already exists and the file does not name it (another emulator set-up made it,
  say), a real run stops and says so. Name another device with `TAP=<name>`. In the same way
  `amix-lan-down.sh` removes only the set-up the file names; an earlier version's set-up, with
  no saved file, is removed with `sudo env GUEST_IP=<its address> sh amix-lan-down.sh`.
- **At the end it prints what to copy**: the two `.uae` lines for
  [Step 2](#step-2-amiberry-config), and the guest's two lines for
  [Step 3](#step-3-inside-amix-amigaux-11), an `aen0 static` line with the chosen address,
  prefix and gateway and a `dns` line naming the router.

A device that is switched off does not answer a probe, so make sure your router's DHCP pool
cannot hand out the two addresses: reserve them in the router, or keep its pool below them.
The script says this too, but only on the run that chooses them.
A host without `arping` (Ubuntu installs none by default) probes with `ping` alone and says
so, `(probed with ping)`; a device that ignores `ping` is then not seen either ✅.

> **Choose your addresses yourself (the manual way).** Values you give win over the
> automatic choice, and are kept the same way.
>
> 1. **`GUEST_IP`**: an address of your own LAN that nothing else uses, best outside the
>    range your router's DHCP hands out.
> 2. **`TAP_ANCHOR`**: a second unused address of the same LAN. The host puts it on its end
>    of the tap; nothing else on the LAN uses it.
> 3. **Gateway**: your router, the address after `via` in `ip route show default`. Your
>    router is usually the name server too.
> 4. **`ETH`**: the interface name after `dev` in the same `ip route show default`.
>
> For example, on a LAN whose addresses begin `192.168.0.`, with the router at `.1` and the
> wired interface `eno1`, take the guest at `.200` and the anchor at `.201`:
>
> ```sh
> N=192.168.0
> sudo env ETH=eno1 GUEST_IP=$N.200 TAP_ANCHOR=$N.201 sh tools/host-net/amix-lan-up.sh
> ```
>
> The same guest address and gateway go into the guest's line in
> [Step 3](#step-3-inside-amix-amigaux-11): `aen0  static  <your network>.200/24  gw <your
> network>.1`, and `dns <your network>.1`. The script prints those lines with the full
> addresses filled in. The documentation addresses on this page (`192.0.2.x`) never work on a
> real LAN, and the script refuses them.

On a host whose only LAN link is Wi-Fi, name the wireless interface in `ETH` yourself: the
script never picks one on its own. Proxy ARP for one address works over Wi-Fi in principle,
since the access point sees only the host's MAC, but this has not been run over Wi-Fi 🟡.

That is exactly equivalent to (LAN NIC shown as `$ETH`):

```sh
# user-owned TAP Amiberry attaches to (no caps needed)
sudo ip tuntap add dev tap0 mode tap user "$USER"
sudo ip link set tap0 up
sudo ip link set tap0 mtu 1400                       # the script's default (TAP_MTU)
sudo ip addr replace 192.0.2.17/32 dev tap0          # host-side anchor (host<->guest)

# route the guest's /32 at the tap, with a same-subnet source
sudo ip route replace 192.0.2.38/32 dev tap0 src 192.0.2.17

# make the host a proxy-ARP router: for the guest's address only on the LAN side,
# interface-wide on the tap (net.ipv4.conf.$ETH.proxy_arp stays 0)
sudo sysctl -wq net.ipv4.ip_forward=1
sudo ip neigh replace proxy 192.0.2.38 dev $ETH
sudo sysctl -wq net.ipv4.conf.tap0.proxy_arp=1

# allow forwarding past Docker's FORWARD=DROP policy (DOCKER-USER if Docker present,
# else FORWARD; the script adds each rule only when it is not there yet)
sudo iptables -I DOCKER-USER 1 -i tap0 -o $ETH -j ACCEPT
sudo iptables -I DOCKER-USER 1 -i $ETH -o tap0 -j ACCEPT
```

The TAP's MTU of 1400 is the script's default, kept from an earlier Amiberry; `TAP_MTU`
sets another, and the comment in `amix-lan-up.sh` says what the value rests on ✅.

> **Gotcha — Docker.** If Docker is installed it sets the iptables `FORWARD` policy
> to `DROP`; without the two ACCEPT rules above, the host will answer ARP for the
> guest but silently drop its forwarded packets, and `ping <gateway>` from Amix
> returns *"no answer"*. This is the single most confusing host-side failure. ✅
>
> `tap0` shows state **DOWN / NO-CARRIER until Amiberry attaches to it** — that is
> normal; the carrier comes up when the emulator opens the device. ✅

## Step 2 — Amiberry config

Add the two lines the script printed to the [machine config](#machine) in your `.uae`
file (a complete example is committed at
[`tools/amix-amiberry.uae`](https://github.com/amigaux/grimoire/blob/master/tools/amix-amiberry.uae)) ✅:

```ini
a2065=tap0
bsdsocket_emu=false
```

> **Gotcha — no `a2065_rom_options=mac=…` line on its own.** Amiberry takes the card's network
> from that line too: with only a MAC in it, the card goes to slirp without a word, `tap0`
> stays `NO-CARRIER`, and the guest comes up at `10.0.2.15` behind the host instead of on your
> LAN ✅ (both builds). `a2065=tap0` alone gives the card the MAC `00:80:10` followed by the
> tap's last three bytes, the same from boot to boot ✅, and the routed TAP works with whatever
> MAC the guest has, since the host answers ARP for it ✅. To choose the MAC yourself, name the
> tap in the same line, keeping the Commodore prefix `00:80:10` ✅ (both builds):
>
> ```ini
> a2065=tap0
> a2065_rom_options=mac=00:80:10:00:00:38,tap0
> ```
>
> On the host tested, the tap had the same MAC each time it was made, so the guest's MAC did
> not change either; whether a tap keeps its MAC when it is made anew depends on the host 🟡.

Then start Amiberry with that `.uae` file and use its window. Launching headless is possible
(`Xvfb` + a controlling TTY + `xdotool`); see [Headless operation](#headless-operation-optional).

## Step 3 — Inside Amix: amigaux 1.1 {#step-3-inside-amix-amigaux-11}

On amigaux 1.1, `/etc/inet/interfaces` says how every network interface is set up, and the
boot's `ifup -a` (from `/etc/init.d/inetinit`) applies it ✅. The installer's first boot writes
the file from your answers; edit it as root on the console. For this recipe, `aen0` (the
A2065) needs a static line with the guest's address and the gateway, and a `dns` line names
your name servers:

```text
# /etc/inet/interfaces
aen0  static  192.0.2.38/24  gw 192.0.2.1
dns   192.0.2.14 192.0.2.23
```

Then check it and apply it, or reboot:

```sh
ifup -n          # which line applies to each interface, and every mistake in the file
ifup aen0        # applies the line now; running it again changes nothing
```

What `ifup` does with those two lines, at every boot ✅:

- **Address and route.** It links `aen0` under IP if IP does not know it yet, sets the address
  and mask with `ifconfig`, and sets the default route from `gw`. The `/24` can be left out for
  an address whose old class gives the right mask.
- **Hosts.** It writes this host's line in `/etc/inet/hosts`; `name <host>` on the line also
  sets the machine's name (`/etc/nodename`).
- **DNS.** With a name server known, it writes `/etc/resolv.conf` (name servers only), links
  `/usr/lib/libsocket.so` to `libsockdns.so`, takes `/etc/netconfig` from
  `/etc/netconfig.DNS`, empties `/etc/domain` and clears the kernel's domain. These are the
  stock 2.1 steps [below](#3c-dns-library-swap-transport-table-resolvconf), done for you.
  `ifup` never turns DNS off; the way back to `/etc/inet/hosts` alone is in `ifup(1M)`.
- **No slow boot.** Every boot-time `ifconfig` that `ifup` and `inetinit` run takes a literal
  address (`lo0` is `127.0.0.1`), so the 2.1 trap of boot-time lookups hanging before the
  route exists [below](#3c-dns-library-swap-transport-table-resolvconf) does not arise.

A `domain example.com` line is optional; it is used only for the full name in
`/etc/inet/hosts` and is never given to the resolver ✅. Mistakes are reported with their line
number by `ifup -n` and in the boot log, `/var/adm/rclog/ifup` ✅.

**Use a static line on a routed TAP, not `dhcp`.** A public install writes `* dhcp`, but the
host routes only the guest's one address to the TAP and forwards no broadcasts, so a DHCP
request from the guest never reaches your DHCP server 🟡 (follows from the routing; not run).
With no lease and no address on the line, `ifup` leaves the interface down ✅. A DHCP set-up
belongs to the [bridged way](#bridge).

Run `ifup -n` before `ifup`: given a line it cannot read, `ifup aen0` takes the interface
down (`aen0: off`) and still exits with 0 ✅.

The other names `ifup` knows (`zen0`, `xsf0`, `zzn0`) are in `interfaces(4)` ✅. This guest
half ran on 2026-12-07 on amigaux 1.1.4 under both builds, with `a2065=tap0` and the two
lines exactly as the script printed them, and `ifup aen0` did what is described above: the
router and DNS answered, `apkg update` and `apkg install` worked, telnet, ssh and `scp -O`
reached the guest from the host, and another machine on the LAN pinged it (3 of 3) ✅. A TAP
MTU of 1400 carried 4 MiB by `scp` each way; 1500 was not measured.

## Step 3 on stock Amix 2.1 only {#step-3-on-stock-amix-21-only}

**Skip this section on amigaux 1.1**: `ifup` does all of it from `/etc/inet/interfaces`. On
1.1, `/etc/inet/network-config` and `rc.inet` are kept empty for instructions written for the
stock system, and since the interfaces come up in the background, a line added there may run
before `aen0` is up ✅. What follows is for a stock Amix 2.1 system with no amix-base, as
verified in 2026-06 ✅.

Three files make the network come up automatically at every boot. Edit them as
root (over the console, or once networking is up, over `telnet`/`ftp`).

### 3a. `/etc/inet/hosts` — the key to boot-time bring-up

At boot, `/etc/init.d/inetinit` sources `/etc/inet/network-config`, which runs:

```sh
/usr/amiga/bin/aen -S && /usr/sbin/slink addaen /dev/aen0 aen0 \
    && /usr/sbin/ifconfig aen0 `uname -n` up -trailers
```

So `aen0`'s address is **whatever `` `uname -n` `` (here: `amix`) resolves to in
`/etc/inet/hosts`**. If that file is empty, you get `ifconfig: amix: bad value` at
boot and no interface. Populate it (`/etc/hosts` is a symlink to this file):

```text
127.0.0.1     localhost loghost
192.0.2.38  amix amix.localdomain
192.0.2.1   gateway
192.0.2.14  ns1
192.0.2.23  ns2
```

No explicit netmask is needed: `192.0.2.x` takes the class-C default (`ffffff00`
= `/24`) automatically. ✅

### 3b. Default route — in `/etc/inet/rc.inet`

`rc.inet` (run right after `network-config`) is where the persistent default route
lives. Add (note the **mandatory metric** — `1`):

```sh
/usr/sbin/route add default 192.0.2.1 1
```

### 3c. DNS — library swap + transport table + resolv.conf

Amix resolves from `/etc/hosts` only until you enable DNS. Two libraries are
involved — swap **both**:

```sh
# 1. gethostbyname() path (ping, telnet, ftp clients): swap libsocket -> libsockdns
cp /usr/lib/libsocket.so /usr/lib/libsocket.so.orig
ln -f /usr/lib/libsockdns.so /usr/lib/libsocket.so

# 2. TLI/netdir path: activate the DNS-enabled transport table
cp /etc/netconfig /etc/netconfig.TCP
cp /etc/netconfig.DNS /etc/netconfig          # adds /usr/lib/resolv.so to tcp/udp/...

# 3. resolver config — nameservers ONLY, no `domain`/`search` (see the gotcha)
cat > /etc/resolv.conf <<'EOF'
nameserver 192.0.2.14
nameserver 192.0.2.23
EOF
```

> **⚠️ Also fix the boot-time `ifconfig`s, or every boot gets ~3 min slower.** As
> soon as DNS is enabled (the `libsockdns` link above), the two `ifconfig` calls
> that bring up `lo0` and `aen0` at boot **each hang ~90 s** (~180 s total), because
> they take **hostnames**, and `gethostbyname()` now tries **DNS first** — but they
> run *before* the default route is installed (`route add default …` is later, in
> [`/etc/inet/rc.inet`](#3b-default-route-in-etcinetrcinet)), so with no route to the
> nameservers each lookup burns the full resolver retransmit schedule before falling
> back to `/etc/hosts`. Stock (DNS-off) Amix resolves these names from `/etc/hosts`
> instantly, which is exactly why the trap appears **only after** you enable DNS, and
> why the [Step 3a `/etc/inet/hosts`](#3a-etcinethosts-the-key-to-boot-time-bring-up)
> recipe is *not* enough on its own once DNS is on. The fix is to give both boot-time
> `ifconfig`s a **literal IP** so no resolver call happens before the network is up
> (boot **210 s → 29 s**; runtime DNS for clients/mail is untouched). ✅

```sh
# /etc/rc2.d/S69inet        -- the loopback bring-up
-   /usr/sbin/ifconfig lo0 localhost up
+   /usr/sbin/ifconfig lo0 127.0.0.1 up

# /etc/inet/network-config  -- the aen0 bring-up (replaces the `uname -n` from Step 3a)
-   /usr/sbin/ifconfig aen0 `uname -n` up -trailers
+   /usr/sbin/ifconfig aen0 192.0.2.38 up -trailers   # this host's static IP, literal
```

`lo0` is always `127.0.0.1`; `aen0` uses this host's own static address (the same
`.38` already in `/etc/inet/hosts`). Configuring your own interface should never
depend on a name service, so this is the correct design regardless. ✅

> **Editing gotchas for `/etc/rc2.d/S69inet` — read before you `sed`:**
>
> - **`S69inet` is a hardlink.** The same inode is also `/etc/init.d/inetinit`. Edit
>   it **in place** so both names stay in sync — `sed` to a temp then `cat >` the
>   original, or use `ed`. Do **not** `mv`/unlink and recreate, or you break the link
>   and `inetinit` keeps the old (slow) behaviour:
>   ```sh
>   sed 's/ifconfig lo0 localhost up/ifconfig lo0 127.0.0.1 up/' \
>       /etc/rc2.d/S69inet > /tmp/S69inet.new && cat /tmp/S69inet.new > /etc/rc2.d/S69inet
>   ```
> - **Never leave a backup named `S*` inside `/etc/rc2.d/`.** `rc2` runs
>   `for f in /etc/rc2.d/S*` at boot, so a copy like `S69inet.bak` or `S69inet.orig`
>   **gets executed too** (verified against the live `/etc/rc2` glob). Park backups
>   **outside** that directory:
>   ```sh
>   cp /etc/rc2.d/S69inet /root/S69inet.orig     # NOT /etc/rc2.d/S69inet.orig
>   ```
> - This no-route boot hang is **independent of** the `/etc/domain` "general
>   weirdness" below — a box with an already-empty `/etc/domain` still hangs the full
>   180 s. They are two different problems; fix both. ✅

> **Gotcha — leave the domain UNSET (`/etc/domain`).** This is the documented Amix
> "[general weirdness](https://www.amigaunix.com/doku.php/networking)": if a domain
> is set, the resolver **appends it to every lookup — even fully-qualified names** —
> so `www.google.com` is queried as `www.google.com.<yourdomain>`. With a wildcard
> in your local zone this resolves to the *wrong* address and the lookup never falls
> back. The domain is set at `sysinit` from **`/etc/domain`** (via
> `domainname \`cat /etc/domain\``). Empty it:
> ```sh
> cp /etc/domain /etc/domain.orig
> cp /dev/null /etc/domain          # or: echo nodomain > /etc/domain
> domainname ""                     # apply now, without a reboot
> ```
> `options ndots:1` in `resolv.conf` does **not** help — this old resolver ignores
> it. Cosmetic side effect: the console banner becomes `Node: amix` instead of
> `amix.<domain>` (the FQDN still resolves via `/etc/inet/hosts`). ✅

## Verification checklist

```sh
# On the guest (amigaux 1.1): ifup -n shows the line aen0 takes, and no mistakes.
# From the host:
ping -c 3 192.0.2.38                  # -> replies
AMIX_HOST=192.0.2.38 AMIX_PASS='<root password>' python3 tools/host-net/amixsh.py \
        'ifconfig aen0' 'netstat -rn' 'domainname' 'ping 192.0.2.1' 'ping www.google.com'
# Expect: aen0 inet 192.0.2.38 netmask ffffff00 ; default -> 192.0.2.1 via aen0 ;
#         domainname empty ; "192.0.2.1 is alive" ; "www.google.com is alive"

# From any other LAN machine:
telnet 192.0.2.38                     # -> Amix login: prompt
```

Check the host's ARP answers from another Linux machine on the LAN (iputils `arping`;
other `arping` versions spell the interface option `-i`):

```sh
arping -I <interface> -c 3 192.0.2.38    # every reply from ONE MAC: the host's wired LAN interface
arping -I <interface> -c 3 192.0.2.99    # an unused address: no reply at all
arping -I <interface> -c 3 192.0.2.1     # another device: replies only from that device's own MAC
```

On the host, `ip neigh show proxy` lists the guest's address on the LAN interface
and nothing else of ours, and `sysctl net.ipv4.conf.<LAN interface>.proxy_arp` is `0`. ✅
(run on a host with a wired and a wireless interface in one subnet)

SVR4 `ping host` is single-shot ("`host is alive`" / "`no answer`"), not a
continuous stream — handy for scripting. ✅

If the disk was prepared on another machine or in an emulator with another memory layout, run
`rm /etc/netstat_data` on the box before trusting `netstat` or `ifconfig`. They cache kernel
addresses in that file, and a cache written under another kernel load address gives read errors or
empty lists; the next `netstat` rebuilds it ✅ ([quirk 104](../how-it-works/quirks.md#104-netstat-data-cache)).

## Persistence (survives reboot)

- **Guest, amigaux 1.1:** `/etc/inet/interfaces` is the one file; the boot's `ifup -a`
  applies it every time, and no package owns it, so an upgrade leaves it alone ✅.
- **Guest, stock 2.1:** everything in the 2.1 Step 3 is on-disk (`/etc/inet/hosts`, `rc.inet`,
  `/etc/resolv.conf`, `/etc/netconfig`, the `libsocket.so` link, empty `/etc/domain`)
  and is re-applied by the normal SVR4 boot. **Reboot-verified**: after
  `shutdown -i6`, `aen0` comes up at `.38`, the route is set, `domainname` is empty,
  and `ping www.google.com` works — with zero manual steps. ✅
- **Host:** the `ip`/`sysctl`/`iptables` state is not persistent. Install the
  service so it's recreated at boot. Run `amix-lan-up.sh` by hand once first, so the
  addresses are chosen and saved: the service then reuses them, and the interface too,
  from `/var/lib/amix-lan/addresses` ✅ (a second run by hand; the service itself with a
  saved file not run 🟡). Values set in a drop-in win
  over the saved ones. Set `TAP_OWNER` to the user who runs Amiberry: a service has no
  login user, so without it the TAP is created owned by root ✅.
  ```sh
  sudo install -m 755 tools/host-net/amix-lan-up.sh tools/host-net/amix-lan-down.sh /usr/local/sbin/
  sudo install -m 644 tools/host-net/amix-lan.service /etc/systemd/system/
  sudo mkdir -p /etc/systemd/system/amix-lan.service.d
  printf '[Service]\nEnvironment=TAP_OWNER=<user>\n' |
      sudo tee /etc/systemd/system/amix-lan.service.d/local.conf
  sudo systemctl daemon-reload && sudo systemctl enable --now amix-lan.service
  ```

## Headless operation (optional)

Useful for automation / agents driving Amix without a visible window:

- Run Amiberry under `Xvfb` with a **controlling TTY** and software rendering:
  `DISPLAY=:77 SDL_RENDER_DRIVER=software script -qfc "amiberry -f amix-amiberry.uae" /dev/null`
  (start `Xvfb :77 -screen 0 1280x1024x24 -nolisten tcp` first; drive the console
  with `xdotool windowfocus <id>` + `xdotool type/key`, screenshot with
  `import -window root`). ✅
- Add `use_gui=no` to the `.uae` file for a run with nobody at the window: without it
  Amiberry shows its settings window first and waits for **Start**, even when told to skip
  it ✅.
- Once `aen0` is up, skip the console entirely and use the LAN: scripted shell via
  [`tools/host-net/amixsh.py`](https://github.com/amigaux/grimoire/blob/master/tools/host-net/amixsh.py) (telnet) and file
  uploads via [`amixput.py`](https://github.com/amigaux/grimoire/blob/master/tools/host-net/amixput.py) (FTP). ✅

## See also

- [Networking (concepts)](../how-it-works/networking.md) — the SVR4 STREAMS stack, `aen0`, DNS-off-by-default, the `route` metric, and `ifup` on amigaux 1.1.
- [ZZ9000 ethernet](../drivers/zz9000-ethernet.md) — Amiberry's emulated ZZ9000 network card and its backends, including user-mode networking.
- [Z3660 ethernet driver case study](../drivers/z3660-ethernet-driver.md) — the **real-hardware** native-ethernet path: a physical A4000 + Z3660 as a LAN host over `zen0` (a native STREAMS/DLPI driver), as opposed to this page's emulated-A2065-on-a-host-TAP recipe. Same SVR4 boot-time bring-up files apply.
- [Amix on Amiberry](emulation-amiberry.md) — install and run status, the A4091 and headless recipes.
- [`tools/host-net/`](https://github.com/amigaux/grimoire/tree/master/tools/host-net/) — the host scripts, systemd unit, and telnet/ftp helpers used here.
- [Quirks](../how-it-works/quirks.md) — DNS-off, the `route` metric, the domain-append trap, and the **DNS-enable slow-boot** (literal-IP `ifconfig` fix).
- [amigaunix.com — networking](https://www.amigaunix.com/doku.php/networking) — the community source that documents the `/etc/domain` "general weirdness".

## Sources

- amix-base's `interfaces(4)` and `ifup(1M)` (the line format, `dns` and `domain`, what `ifup`
  does at boot, DNS turned on, the way back), `userland/base/net/ifup.subr` (literal addresses in
  every boot-time `ifconfig`), `inetinit` (`lo0` at `127.0.0.1`, `ifup -a`) and `link.d/aen` (the
  A2065 as `aen0`), `network-config(4)` (the two stock files kept empty), at amix tag `1.1`
  (amix-base 1.0-34) and again at amix `master` `fcc74b5c`,
  read 2026-12-07 ✅. amix `media/docs/installer.md` and `l11-disk.md` (the first boot writes the
  file; a public profile writes `* dhcp`), read 2026-12-07 ✅.
- `tools/host-net/amix-lan-up.sh` as committed (the TAP MTU of 1400 and `TAP_MTU`, the
  `DOCKER-USER`/`FORWARD` choice, rules added only once), read 2026-12-07 ✅. Its automatic
  choice of the interface, gateway and two free addresses, the saved file, `--dry-run` and the
  printed lines: `sh -n`, ShellCheck and dry runs against stubbed `ip`, `arping` and `ping`
  on 2026-12-07 (a plain `/24`, addresses in use by ARP, the neighbour table and ping, a
  wireless default route, two interfaces in one subnet, a `/16` and a public subnet refused,
  documentation addresses refused, a tap it did not make refused, runs as root with stubs that
  saved the choice and reused it) 🟡; and one `--dry-run` without root on a Linux host on a
  wired home `/24`, which chose two addresses by `ping` and the router as gateway, and warned
  about an existing tap that no saved file named ✅. Run as root on 2026-12-07 on a Linux host
  with Docker on a wired home `/24`, with no values: the interface, gateway and two addresses
  (probed with `ping`; no `arping` on the host), one proxy entry, two `DOCKER-USER` rules, the
  saved file; a second run that kept everything; `amix-lan-down.sh`, after which only the saved
  file differed from the host as found ✅. The `arping` probe is checked against stubs only 🟡.
- First-hand reproduction, 2026-06-02: Amiberry 8.1.6 (`a2065=tap0`, A2065 attached to a host TAP, MAC `00:80:10:00:00:38`), Amix 2.1 on `Amix.hdf` at `scsi6_a3000`; host = Linux on `192.0.2.0/24` with Docker. Verified host↔guest, gateway/DNS/internet, inbound telnet/ftp, and **reboot persistence** (aen0/route/DNS auto-up after `shutdown -i6`).
- Runs on 2026-12-07 under upstream Amiberry v8.5.0, built from its tag with GCC 15.2 at `-O3`,
  and again under the 8.4.2-based build: the machine config above line by line (24-bit
  addressing, no fast RAM, 512 KB chip RAM, cycle-exact timing and `apkg`, `cpu_speed`, a
  `cpu_type=` line); `a2065=slirp` with ssh and `scp -O`; the fragmented `ping` at 1400, 2000
  and 4000 bytes; the A2065's `.uae` forms on a tap (alone, with a MAC-only options line in
  either order, with `mac=…,tap0`) and the MAC each gave; the routed TAP with the script's lines
  and a LAN peer; the A2065 and the X-Surf-100 on a bridged tap with DHCP; the ZZ9000 with and
  without `zz9000_net=slirp` ✅. The X-Surf-100's receive path on a tap in 8.5.0: from source 🟡.
- A test run on 2026-12-07: a fresh amigaux 1.1.4 install (68030) left at its defaults (`* dhcp`),
  under an Amiberry 8.4.2-based build (commit `9d0119a`), with `a2065=slirp`, with the X-Surf-100
  on slirp, with the ZZ9000 on slirp, and with `a2065=slirp_inbound`: the lease and resolver
  above, `ping`, `apkg update` and `apkg install`, telnet through a `slirp_redir` port, FTP
  through a forwarded port in active and passive mode from `127.0.0.1` and from the host's LAN
  address, and the ZZ9000 left disconnected on that build without `zz9000_net=slirp` ✅. Amiberry's source at that commit: `src/slirp/ctl.h`
  (the guest's `10.0.2.15`), `src/cfgfile.cpp` (the `slirp_redir` fields), `src/ethernet.cpp`
  (`slirp_inbound`: ports 21–23 and 80) ✅. Further runs the same day, same guest and build:
  the ZZ9000 with `zz9000_net=slirp`; a `slirp_redir` line without the guest's address; ssh
  and 4 MiB `scp -O` each way through `slirp_redir`, with a stock OpenSSH 10.2 client;
  `slirp_inbound` as an ordinary user; the X-Surf-100 on a tap in a bridge inside a private
  network namespace with dnsmasq for DHCP; and the routed TAP with the script's lines, from
  the host and from another LAN machine ✅.
- Amiberry 8.0.0 release + PRs [#1784](https://github.com/BlitterStudio/amiberry/pull/1784) (TAP backend, `a2065=tap0`/`a2065=br0`), [#1777](https://github.com/BlitterStudio/amiberry/pull/1777) (PCAP bridged rewrite), [#1774](https://github.com/BlitterStudio/amiberry/pull/1774) (config parse fix). Source: `src/cfgfile.cpp`, `src/ethernet.cpp`, `src/osdep/amiberry_uaenet.cpp`, `src/a2065.cpp`.
- Amix boot path: `/etc/inittab` (`S2::sysinit:/etc/sysinit`), `/etc/sysinit` (`domainname \`cat /etc/domain\``), `/etc/init.d/inetinit`, `/etc/inet/network-config` (`ifconfig aen0 \`uname -n\` up -trailers`), `/etc/inet/rc.inet` — read directly off the running system.
- DNS enable: `/etc/netconfig.DNS` (adds `/usr/lib/resolv.so`), `/usr/lib/libsockdns.so` — present on the install; the `domain`-append behaviour matches [amigaunix.com networking notes](https://www.amigaunix.com/doku.php/networking) and was confirmed via a `gethostbyname()` probe.
- DNS-enable slow-boot + literal-IP fix: The A4091-on-Amix project — networking investigation, 2026-06-07 (reproduced locally ✅) — instrumented `/etc/rc2` per-script timing on Amix 2.1c under Amiberry, isolating the ~180 s hang to the two boot-time `gethostbyname()` calls; boot **210 s → 29 s** after the fix. `/etc/rc2.d/S69inet` (hardlinked to `/etc/init.d/inetinit`), `/etc/inet/network-config` (`ifconfig aen0 \`uname -n\`` → literal IP), `/etc/inet/rc.inet` (default route runs *after* `network-config`) — read directly off the running system; `for f in /etc/rc2.d/S*` glob confirms backup S\* files execute at boot.
- LAN-side proxy ARP for the guest's address only: the `proxy` form of iproute2's `ip neigh`
  (`ip-neighbour(8)`). The scripts were checked with `sh -n`, ShellCheck and a dry run against
  stubbed `ip`/`sysctl`/`iptables`, then run as the service on 2026-11-13 on a Linux host with
  Docker and a wired and a wireless interface in the guest's subnet, `ETH` pinned: clean start
  and restart (over an older version's rules), one proxy entry, `proxy_arp` `0`/`0`/`1`, the
  `arping` check as written, and the root-owned TAP without `TAP_OWNER` ✅. Not run there: the
  `ETH` refusal 🟡. Guest traffic over the TAP and `amix-lan-down.sh` with `ETH` unset ran on
  2026-12-07 ✅.
- The **`/etc/netstat_data` address cache** (first-party record, 2026-11-30) ✅/🔴 — the stale cache on a disk moved between load addresses (`0x07000000` → `0x08000000`, stock 2.1c and two other kernel builds, a real A4000 and an emulator) and its rebuild after `rm`; detail and citations in [quirk 104](../how-it-works/quirks.md#104-netstat-data-cache).
- Research brief §11 (networking) and the conceptual [networking page](../how-it-works/networking.md).
