# tools/host-net — put a networked Amix on your real LAN (Amiberry)

These are the host-side helpers that make an **Amiberry-emulated Amix** appear as a
**real, reachable host on your physical LAN** — with working DNS and internet — and
keep it that way across reboots. They encode exactly the setup verified in
[the LAN networking guide](../../docs/getting-started/networking-on-the-lan.md)
(first-hand, 2026-06: Amiberry 8.1.6, Amix 2.1 / SVR4.0). ✅

## The model: routed TAP + per-address proxy ARP (not an L2 bridge)

Amiberry 8.x can attach its emulated **A2065** Ethernet card to a Linux **TAP**
device (`a2065=tap0`). We then make the host a tiny **proxy-ARP router** between
that TAP and the LAN NIC, and route the guest's reserved `/32` at the TAP.

On the LAN side the host answers ARP **for the guest's address only**, on the one
interface `ETH` (`ip neigh replace proxy $GUEST_IP dev $ETH`); `net.ipv4.conf.$ETH.proxy_arp`
stays `0`. Interface-wide proxy ARP there would make Linux answer for any address it
routes out of another interface, so a host with two interfaces in the same subnet
(wired and Wi-Fi on one LAN, say) would answer for every address on the LAN and other
devices would see address conflicts 🟡. The TAP keeps interface-wide proxy ARP so the
guest's ARP for the gateway gets an answer; only the guest is behind it.

Run as a service on a host with a wired and a wireless interface in the guest's subnet,
Docker present and `ETH` pinned: the host holds exactly one proxy entry, the guest's
address on the wired interface; `proxy_arp` reads `0` on both LAN interfaces and `1` on
the TAP; and the ARP check below comes out as written ✅. Guest traffic end to end over
the TAP in this form has not been run yet (no guest was booted on it) 🟡.

`ETH` should be set. Without it, `amix-lan-up.sh` takes the default-route interface and
stops, asking for `ETH=`, when that interface is wireless or another interface also has
an address in the guest's subnet 🟡 (checked in a dry run only, not on a live host).

Why routed rather than a true L2 bridge:

- It **never touches the host's own IP, default route, or NetworkManager**, so it
  cannot knock the host off the network (important when the same NIC is your only
  uplink). A bridge has to move the host IP onto `br0` — a needless risk here.
- `a2065=tap0` uses `/dev/net/tun` (a `TUNSETIFF` attach, no `cap_net_admin`), **not
  libpcap** — so it works in restricted environments where pcap capture is blocked.
- The guest still gets a genuine LAN IP, is pingable from other LAN hosts, and
  reaches the gateway / DNS / internet. (A true L2 bridge is also fine if you
  prefer it — `ip link add br0 type bridge`, enslave the NIC + `tap0`, move the
  host IP onto `br0`, and set `a2065=tap0`. Same Amiberry/guest config.)

## Files

| File | Purpose |
|---|---|
| `amix-lan-up.sh`   | Idempotent host setup: TAP, proxy ARP for the guest's address, ip_forward, `/32` route, forward rules (Docker-aware). |
| `amix-lan-down.sh` | Full teardown; clears an interface-wide `proxy_arp=1` that older versions set. With `ETH` unset it finds the LAN interface from what `amix-lan-up.sh` left (dry run only 🟡). |
| `amix-lan.service` | systemd unit so the host side comes up at boot (after `docker.service`). |
| `amixsh.py`        | Run shell commands on Amix over telnet, scripted (no PTY). Good for automation / agents. [Limits and exit status](#amixshpy-limits-and-exit-status) below. |
| `test-amixsh.py`   | Tests for `amixsh.py`'s exit status against a fake login and shell. Needs no Amix box, and so tests the script's logic, not a real tty. |
| `amixput.py`       | Upload a file to Amix via FTP (PASV, root). |

**Set your own addresses.** The built-in defaults are RFC 5737 documentation addresses
(`192.0.2.0/24`), which will not work on a real LAN. Everything comes from the environment:

| Variable | Used by | Meaning (example default) |
|---|---|---|
| `GUEST_IP` | `amix-lan-up.sh`, `amix-lan-down.sh` | the Amix guest's address on your LAN (`192.0.2.38`) |
| `TAP_ANCHOR` | `amix-lan-up.sh` | a host-side `/32` on the TAP, any address unused on your LAN (`192.0.2.17`) |
| `ETH` | `amix-lan-up.sh`, `amix-lan-down.sh` | the wired LAN interface; set it (unset: the default-route interface, refused when unsafe, see above) |
| `TAP`, `TAP_OWNER` | `amix-lan-up.sh` (`TAP` also `amix-lan-down.sh`) | TAP name (`tap0`), TAP owner (the invoking user) |
| `TAP_MTU` | `amix-lan-up.sh` | the TAP's MTU (`1400`); the script's comment says what that rests on and what is unmeasured |
| `AMIX_HOST`, `AMIX_PORT`, `AMIX_USER`, `AMIX_PASS` | `amixsh.py`, `amixput.py`, `amixsync.py` | the guest to talk to (`192.0.2.38`), FTP port, login (`root` / a placeholder password) |
| `AMIX_TIMEOUT` | `amixsh.py` | seconds to wait for each command (`60`) |

For example: `GUEST_IP=192.0.2.50 TAP_ANCHOR=192.0.2.250 ETH=eth0 sudo -E sh amix-lan-up.sh`,
then `AMIX_HOST=192.0.2.50 python3 amixsh.py 'uname -a'`.

## `amixsh.py`: limits and exit status

| Exit | Meaning |
|---|---|
| `0` | every command's end marker arrived with status 0 |
| any other | the first non-zero status a command returned, which may also be `2` or `124` |
| `2`, with a message on stderr | a line over 237 bytes was refused, and nothing was sent |
| `124`, with a message on stderr | a command's end marker did not arrive within `AMIX_TIMEOUT`; later commands are not sent |

- **Line length.** Measured on a 68030 box, a 229-byte line answers, while a 269-byte line answers
  nothing and neither does anything later in that login ✅. See
  [quirk 99](../../docs/how-it-works/quirks.md#99-canonical-line-wedge) for the 256-byte limit behind
  this. `amixsh.py` refuses a line over 237 bytes before it logs in. Split a long line into several
  arguments: they run in the same login.
- **`124` means the marker did not arrive, not that the command stopped.** It may still be running
  on the box, or the connection may have dropped. For a long job, raise `AMIX_TIMEOUT`, or start it
  in the background with `nohup` and poll its log: a background job without `nohup` did not finish
  once the login ended ✅ ([quirk 39](../../docs/how-it-works/quirks.md#39-transport-ampersand-law)).
- **Commands that read standard input.** The marker line follows the command straight away, so a
  foreground command that reads input takes the marker as its input, and the result is a `124`. On
  a 68030 guest, `cat` echoed the marker line, and `read x; echo got=$x` printed
  `got=echo D''ONE_$?_<nonce>` ✅. An interactive prompt would take that line as its answer, so don't
  run one through `amixsh.py`.
- **Filtering the output.** The marker prints as `DONE_<status>_<nonce>`, with a new nonce each run,
  so text in a command or its output cannot pass for it. Each command's output in `amixsh.py`'s
  stdout still holds the echoed `echo D''ONE_$?_<nonce>` line, usually ahead of the command's own
  output because it is sent straight after the command. The marker follows the shell's prompt, as
  `# DONE_0_<nonce>`, so don't anchor on a line starting with `DONE_`. The command's own output
  still starts at column 0 ✅.
- **`false` exits 255 on Amix**, so `amixsh.py false` exits 255, not 1
  ([quirk 12](../../docs/how-it-works/quirks.md#12-binsh-is-pre-posix)).

## Quick start

```sh
# 1. Host side (once per boot, or install the service below):
sudo env GUEST_IP=192.0.2.38 ETH=<wired interface> sh amix-lan-up.sh

# 2. Start Amiberry with the A2065 on the TAP. In your .uae config:
#       a2065=tap0
#       a2065_rom_options=mac=00:80:10:00:00:38     # MUST be Commodore OUI 00:80:10; unique on your LAN
#       bsdsocket_emu=false
#    (plus the usual A3000 / KS 2.04 / 68030+MMU / scsi_a3000 Amix settings)

# 3. In the guest, once: on amigaux 1.1 a line in /etc/inet/interfaces,
#       aen0  static  <GUEST_IP>/24  gw <gateway>      (and: dns <name servers>)
#    on stock 2.1 the file edits in the guide. aen0 then comes up at every boot.
#    Then from the host:
ping "$GUEST_IP"
AMIX_HOST="$GUEST_IP" python3 amixsh.py 'ifconfig aen0' 'ping www.google.com'
```

## Install the boot-time service (host persistence)

```sh
sudo cp amix-lan-up.sh amix-lan-down.sh /usr/local/sbin/
sudo chmod 755 /usr/local/sbin/amix-lan-up.sh /usr/local/sbin/amix-lan-down.sh
sudo cp amix-lan.service /etc/systemd/system/
# pin the wired interface, the TAP's owner and your addresses in a drop-in:
sudo mkdir -p /etc/systemd/system/amix-lan.service.d
printf '[Service]\nEnvironment=ETH=<wired interface> TAP_OWNER=<user> GUEST_IP=192.0.2.38 TAP_ANCHOR=192.0.2.17\n' |
    sudo tee /etc/systemd/system/amix-lan.service.d/local.conf
sudo systemctl daemon-reload
sudo systemctl enable --now amix-lan.service
```

Set `TAP_OWNER` to the user who runs Amiberry: started from systemd there is no login
user, so without it the TAP is created owned by root ✅. The unit starts and restarts
cleanly with these scripts, including a restart over the rules an older version left ✅.

Undo: `sudo systemctl disable --now amix-lan.service` (it runs `amix-lan-down.sh`).

## Check the ARP answers

From another Linux machine on the LAN (iputils `arping`; other versions use `-i` for
the interface):

```sh
arping -I <interface> -c 3 192.0.2.38   # replies, all from one MAC: the host's wired interface
arping -I <interface> -c 3 192.0.2.99   # an address nobody uses: no reply
```

Any other address gets no answer from the host: replies, if any, come from the device
that owns it. On the host, `ip neigh show proxy` shows the guest's address on `ETH`
only, and `sysctl net.ipv4.conf.$ETH.proxy_arp` is `0`. ✅ (run on a host with a wired
and a wireless interface in one subnet)

> The TAP has **no carrier until Amiberry attaches to it**, so the guest is only
> reachable while Amiberry is running — the service just makes the routing/ARP
> plumbing ready so launching Amiberry "just works".

See [the full guide](../../docs/getting-started/networking-on-the-lan.md) for the
in-guest configuration (on amigaux 1.1 one line in `/etc/inet/interfaces`; on stock 2.1 the
`/etc/inet/hosts`, DNS and `/etc/domain` steps) and the verification checklist.
