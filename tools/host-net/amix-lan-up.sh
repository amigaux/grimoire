#!/bin/sh
# amix-lan-up.sh -- put an Amiberry-emulated Amix guest on the real LAN.
#
# Model: a routed TAP + per-address proxy ARP, NOT an L2 bridge. The host answers
# ARP on the LAN interface ($ETH) for the guest's one address only (an
# `ip neigh ... proxy` entry) and forwards packets to a TAP that Amiberry's
# emulated A2065 attaches to (config line: a2065=tap0). This makes the guest a
# real, reachable host on the LAN *without ever touching the host's own IP /
# default route / NetworkManager* -- so it cannot knock the host off the network.
# (A true L2 bridge also works; see README.md for the trade-off.)
#
# Interface-wide proxy ARP (net.ipv4.conf.$ETH.proxy_arp=1) is deliberately NOT
# used on the LAN side: with it, the host answers ARP for any address it routes
# out of another interface, so a host with two interfaces on one subnet (wired and
# Wi-Fi, say) answers for every address of the LAN and other devices see address
# conflicts. Only the TAP gets interface-wide proxy ARP; it faces just the guest.
#
# Usage: sudo sh amix-lan-up.sh [--dry-run]
#
# With nothing set, the script works everything out and says what it chose:
#   ETH         the default route's interface. It stops instead of guessing when
#               that interface is wireless or another interface also has an
#               address in its subnet; set ETH=<interface> then.
#   GUEST_IP    the guest's address and TAP_ANCHOR, the host's /32 on the tap: two
#   TAP_ANCHOR  free addresses of ETH's subnet, from the top of the range down,
#               each skipped when it is the host's, the gateway, in the neighbour
#               table, or answers arping (as root) or ping. Only a private
#               (RFC 1918) subnet of /24 to /30 is used.
# The choice is saved in $STATE, with the tap's name, and reused by every later
# run (the systemd unit's too), so the guest's address stays the same. Values given
# in the environment win and are saved. At the end the script prints the .uae lines
# and the guest's /etc/inet/interfaces lines.
#
# A tap that already exists is used only when $STATE names it. One that something
# else made (another emulator set-up, an earlier version of this script) is never
# taken over: a real run stops and says so; set TAP=<another name>, or remove it.
# --dry-run prints the choice and changes nothing (it does probe the addresses).
#
# Idempotent. Run as root. Tested 2026-06 on Ubuntu-family host with Docker
# present, Amiberry 8.1.6, Amix 2.1 (SVR4.0), with the interface-wide LAN-side
# proxy ARP of that time. The per-address form has run as the service on a host
# with ETH pinned, and on 2026-12-07 with no values on a wired home /24 with an
# amigaux 1.1.4 guest: the choice (probed with ping; no arping on that host),
# a second run, guest traffic from the host and the LAN, and amix-lan-down.sh.
# The wireless and two-interface refusals and the arping probe ran against stubs.
set -e

DRY=0
case "${1:-}" in
    --dry-run|-n) DRY=1 ;;
    '') ;;
    *) echo "usage: amix-lan-up.sh [--dry-run]" >&2; exit 2 ;;
esac

TAP="${TAP:-tap0}"
TAP_OWNER="${TAP_OWNER:-$(logname 2>/dev/null || echo "${SUDO_USER:-}")}"
STATE="${STATE:-/var/lib/amix-lan/addresses}"
SYSNET="${SYSNET:-/sys/class/net}"

die() { echo "amix-lan: $*" >&2; exit 1; }
say() { echo "[amix-lan] $*"; }

[ "$DRY" = 1 ] || [ "$(id -u)" = 0 ] || die "run it as root (sudo), or with --dry-run to see the choice"

# Dotted quad <-> number, and checks.
n() { echo "$1" | awk -F. '{ printf "%.0f\n", ((($1 * 256) + $2) * 256 + $3) * 256 + $4 }'; }
q() { awk -v v="$1" 'BEGIN { printf "%d.%d.%d.%d\n", int(v / 16777216) % 256, int(v / 65536) % 256, int(v / 256) % 256, v % 256 }'; }
is_quad() { echo "$1" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$'; }
is_doc() { case "$1" in 192.0.2.*|198.51.100.*|203.0.113.*) return 0 ;; esac; return 1; }
is_private() {
    case "$1" in
        10.*|192.168.*) return 0 ;;
        172.*) o=$(echo "$1" | cut -d. -f2); [ "$o" -ge 16 ] && [ "$o" -le 31 ] ;;
        *) return 1 ;;
    esac
}
is_wireless() { [ -d "$SYSNET/$1/wireless" ] || [ -e "$SYSNET/$1/phy80211" ]; }

# Interfaces other than the TAP with an IPv4 address whose subnet holds $1.
subnet_ifaces() {
    ip -o -4 addr show scope global 2>/dev/null | awk -v g="$1" -v tap="$TAP" '
        function n(a,  p) { split(a, p, "."); return ((p[1] * 256 + p[2]) * 256 + p[3]) * 256 + p[4] }
        $2 != tap && $3 == "inet" {
            split($4, c, "/"); size = 2 ^ (32 - c[2])
            if (int(n(c[1]) / size) == int(n(g) / size)) print $2
        }' | sort -u
}
in_eth_subnet() { subnet_ifaces "$1" | grep -qx "$ETH"; }

# Saved values: KEY=value lines of the keys below, each checked before use.
saved() {
    [ -r "$STATE" ] || return 0
    sed -n "s/^$1=\\([0-9A-Za-z_.:-]*\\)\$/\\1/p" "$STATE" | head -1
}

# 1. The LAN interface.
SAVED_ETH="$(saved ETH)"
if [ -z "${ETH:-}" ] && [ -n "$SAVED_ETH" ] && ip link show "$SAVED_ETH" >/dev/null 2>&1; then
    ETH="$SAVED_ETH"
    say "LAN interface $ETH (saved in $STATE)"
elif [ -z "${ETH:-}" ]; then
    ETH="$(ip route show default 2>/dev/null | awk '/^default/ { for (i = 1; i < NF; i++) if ($i == "dev") { print $(i + 1); exit } }')"
    [ -n "$ETH" ] || die "cannot determine the LAN interface (no default route); set ETH=<interface>"
    is_wireless "$ETH" && die "the default-route interface $ETH is wireless; set ETH=<wired interface>"
    if [ -n "${GUEST_IP:-}" ]; then REF="$GUEST_IP"; else REF="$(ip -o -4 addr show dev "$ETH" scope global 2>/dev/null | awk '$3 == "inet" { split($4, c, "/"); print c[1]; exit }')"; fi
    [ -n "$REF" ] || die "$ETH has no IPv4 address; set ETH=<interface>"
    IN_SUBNET="$(subnet_ifaces "$REF" | tr '\n' ' ' | sed 's/ $//')"
    # shellcheck disable=SC2086  # split the interface list into $1, $2, ...
    set -- $IN_SUBNET
    if [ $# -gt 1 ]; then
        die "several interfaces have an address in $REF's subnet ($IN_SUBNET); set ETH=<wired interface>"
    fi
    if [ $# -eq 1 ] && [ "$1" != "$ETH" ]; then
        die "$REF's subnet is on $1, the default route on $ETH; set ETH=<wired interface>"
    fi
    say "LAN interface $ETH (the default route's)"
fi
ip link show "$ETH" >/dev/null 2>&1 || die "no interface $ETH"

# ETH's own address and prefix, and the gateway.
ETH_CIDR="$(ip -o -4 addr show dev "$ETH" scope global 2>/dev/null | awk '$3 == "inet" { print $4; exit }')"
GW="$(ip route show default dev "$ETH" 2>/dev/null | awk '/^default/ { for (i = 1; i < NF; i++) if ($i == "via") { print $(i + 1); exit } }')"
BITS="${ETH_CIDR#*/}"

# The tap: never take over one this script did not make.
if ip link show "$TAP" >/dev/null 2>&1 && [ "$(saved TAP)" != "$TAP" ]; then
    FOREIGN="$TAP already exists and $STATE does not name it, so this script did not set it up; a real run stops rather than re-address it. Set TAP=<another name>, or remove it first (sudo ip link del $TAP) if it is an earlier amix-lan-up.sh's"
    if [ "$DRY" = 1 ]; then echo "amix-lan: warning: $FOREIGN" >&2; else die "$FOREIGN"; fi
fi

# 2. The two addresses: given, else saved, else chosen.
[ -n "${GUEST_IP:-}" ] || { GUEST_IP="$(saved GUEST_IP)"; [ -z "$GUEST_IP" ] || FROM_G="saved in $STATE"; }
[ -n "${TAP_ANCHOR:-}" ] || { TAP_ANCHOR="$(saved TAP_ANCHOR)"; [ -z "$TAP_ANCHOR" ] || FROM_A="saved in $STATE"; }

PROBE=ping
[ "$(id -u)" = 0 ] && command -v arping >/dev/null 2>&1 && arping -V 2>&1 | grep -q iputils && PROBE="arping and ping"
in_use() {
    ip -o -4 addr show 2>/dev/null | awk -v a="$1" '{ split($4, c, "/"); if (c[1] == a) f = 1 } END { exit !f }' && return 0
    [ "$1" = "$GW" ] && return 0
    ip -4 neigh show proxy 2>/dev/null | awk -v a="$1" '$1 == a { f = 1 } END { exit !f }' && return 0
    ip -4 neigh show to "$1" dev "$ETH" 2>/dev/null | grep -q lladdr && return 0
    if [ "$PROBE" != ping ] && arping -c 2 -w 3 -I "$ETH" "$1" 2>/dev/null | grep -Eq 'reply from|Received [1-9]'; then return 0; fi
    ping -c 1 -W 1 -n "$1" >/dev/null 2>&1 && return 0
    return 1
}
choose() {   # choose <address to skip> [<start below>]: the highest free address of ETH's subnet
    [ -n "$ETH_CIDR" ] || die "$ETH has no IPv4 address to choose from; set GUEST_IP and TAP_ANCHOR"
    case "$BITS" in 2[4-9]|30) ;; *) die "$ETH's subnet $ETH_CIDR is not a /24 to /30; set GUEST_IP and TAP_ANCHOR to free addresses of your LAN" ;; esac
    is_private "${ETH_CIDR%/*}" || die "$ETH's subnet $ETH_CIDR is not a private LAN; set GUEST_IP and TAP_ANCHOR"
    size=$(awk -v b="$BITS" 'BEGIN { printf "%.0f", 2 ^ (32 - b) }')
    base=$(awk -v a="$(n "${ETH_CIDR%/*}")" -v s="$size" 'BEGIN { printf "%.0f", int(a / s) * s }')
    c=$((base + size - 2)); tries=0
    [ -z "${2:-}" ] || c=$(($(n "$2") - 1))
    while [ "$c" -gt "$base" ] && [ "$tries" -lt 32 ]; do
        a="$(q "$c")"; c=$((c - 1))
        [ "$a" = "$1" ] && continue
        tries=$((tries + 1))
        if in_use "$a"; then say "  $a is in use, skipped" >&2; else echo "$a"; return 0; fi
    done
    die "no free address found at the top of $ETH_CIDR; set GUEST_IP and TAP_ANCHOR"
}
if [ -z "$GUEST_IP" ]; then say "choosing two free addresses in $ETH_CIDR (probed with $PROBE)"; GUEST_IP="$(choose "${TAP_ANCHOR:-}")"; FROM_G="chosen"; fi
if [ -z "$TAP_ANCHOR" ]; then
    if [ "${FROM_G:-}" = chosen ]; then TAP_ANCHOR="$(choose "$GUEST_IP" "$GUEST_IP")"; else TAP_ANCHOR="$(choose "$GUEST_IP")"; fi
    FROM_A="chosen"
fi
: "${FROM_G:=given}" "${FROM_A:=given}"

is_quad "$GUEST_IP" || die "GUEST_IP=$GUEST_IP is not an IPv4 address"
is_quad "$TAP_ANCHOR" || die "TAP_ANCHOR=$TAP_ANCHOR is not an IPv4 address"
[ "$GUEST_IP" != "$TAP_ANCHOR" ] || die "GUEST_IP and TAP_ANCHOR are the same address; they must be two"
if [ "$DRY" = 0 ]; then
    is_doc "$GUEST_IP" && die "GUEST_IP=$GUEST_IP is a documentation address (RFC 5737); it never works on a real LAN"
    is_doc "$TAP_ANCHOR" && die "TAP_ANCHOR=$TAP_ANCHOR is a documentation address (RFC 5737); it never works on a real LAN"
fi
in_eth_subnet "$GUEST_IP" || echo "amix-lan: warning: GUEST_IP $GUEST_IP is not in $ETH's subnet${ETH_CIDR:+ ($ETH_CIDR)}; the guest needs an address of your LAN" >&2
in_eth_subnet "$TAP_ANCHOR" || echo "amix-lan: warning: TAP_ANCHOR $TAP_ANCHOR is not in $ETH's subnet${ETH_CIDR:+ ($ETH_CIDR)}; the guest answers the host only on its own subnet" >&2

say "guest $GUEST_IP ($FROM_G), tap anchor $TAP_ANCHOR ($FROM_A), LAN $ETH${ETH_CIDR:+ $ETH_CIDR}, gateway ${GW:-none found}"

# What goes into Amiberry's .uae and the guest's /etc/inet/interfaces (interfaces(4)).
guest_lines() {
    mac=$(echo "$GUEST_IP" | awk -F. '{ printf "00:80:10:00:%02x:%02x", $3, $4 }')
    echo
    echo "In Amiberry's .uae file (the MAC must keep the Commodore prefix 00:80:10):"
    echo "    a2065=$TAP"
    echo "    a2065_rom_options=mac=$mac"
    echo "    bsdsocket_emu=false"
    echo "In the guest's /etc/inet/interfaces (amigaux 1.1), as root:"
    echo "    aen0  static  $GUEST_IP/${BITS:-24}  gw ${GW:-<your router>}"
    echo "    dns   ${GW:-<your router>}"
    echo "(the dns line names your router, which most home routers answer for; name your"
    echo "own name servers there instead if you have them). Then reboot the guest or run ifup aen0."
    if [ "$FROM_G" = chosen ] || [ "$FROM_A" = chosen ]; then
        echo "Make sure your router's DHCP pool cannot hand out $GUEST_IP or $TAP_ANCHOR:"
        echo "reserve them, or keep the pool below them."
    fi
}

if [ "$DRY" = 1 ]; then
    guest_lines
    say "dry run: nothing changed, nothing saved"
    exit 0
fi

mkdir -p "$(dirname "$STATE")"
printf 'TAP=%s\nETH=%s\nGUEST_IP=%s\nTAP_ANCHOR=%s\n' "$TAP" "$ETH" "$GUEST_IP" "$TAP_ANCHOR" > "$STATE"
say "saved in $STATE: TAP=$TAP ETH=$ETH GUEST_IP=$GUEST_IP TAP_ANCHOR=$TAP_ANCHOR"
say "guest=$GUEST_IP tap=$TAP eth=$ETH owner=${TAP_OWNER:-root} anchor=$TAP_ANCHOR"

# 1. Persistent, user-owned TAP. Amiberry attaches to it via TUNSETIFF
#    (a2065=tap0) -- this needs NO cap_net_admin and uses /dev/net/tun, not
#    libpcap, which is what makes it work where pcap-bridged setups are blocked.
if ! ip link show "$TAP" >/dev/null 2>&1; then
    if [ -n "$TAP_OWNER" ]; then
        ip tuntap add dev "$TAP" mode tap user "$TAP_OWNER"
    else
        ip tuntap add dev "$TAP" mode tap
    fi
fi
ip link set "$TAP" up
# Cap the tap MTU so the host advertises a smaller TCP MSS to the guest. 1400 comes
# from an earlier Amiberry, measured 2026-06-22: bulk transfers off the box (ftp GET,
# large writes) stalled at ~4 KB while small transfers and host->guest pushes worked,
# and a 1.5 MB GET went from 0 bytes to a full transfer once mtu <= 1450. It was read
# then as the emulated A2065 dropping full ~1500-byte frames on TX.
#
# That is not reproduced guest to guest on 2026-11-05 on Amiberry 1621e26 (on branch
# amix-v842 of the amiberry fork), with two guests on bridged taps at 1500: ftp of
# 8.4 MB each way at a mean of ~1507 bytes per frame,
# and NFS 8 KiB reads and writes of 16-24 MiB, completed with no stall. With those
# taps at 1400, pings of 1400 data bytes and up between the guests got no reply, and
# an 8 KiB soft-mount NFS read failed with `Bad address`. The first soft-mount write
# of a measurement failed twice, once at each MTU, unexplained; 8 later writes did not.
#
# Guest to host, a full-size ICMP echo (1472 data bytes, 3 packets) got replies even
# with a tap at 1400, so the guest's full frame reached the host. The likely reason,
# inferred with no capture, is that a tap's MTU limits frames going out to the guest,
# not what the guest writes in.
#
# Not measured yet: TCP guest to host at MSS 1460, single frames above 1400 from host
# to guest, this LAN tap above 1400, which Amiberry commit changed the behaviour, and
# real hardware. So the default stays until then.
# On the guest, `ifconfig aen0 mtu 1400` is refused (`mtu: bad value`); other forms
# of that command are untested.
ip link set "$TAP" mtu "${TAP_MTU:-1400}"
ip addr replace "$TAP_ANCHOR/32" dev "$TAP"

# 2. Route the guest's /32 out the tap, with a same-subnet source address so the
#    host itself can originate traffic to the guest (ping/telnet/ftp from host).
ip route replace "$GUEST_IP/32" dev "$TAP" src "$TAP_ANCHOR"

# 3. Proxy ARP. LAN side: answer for the guest's address only, on $ETH only;
#    any entry for it left on another interface is removed, so exactly one
#    interface answers. Tap side: interface-wide, so the guest's ARP for the
#    gateway and other LAN hosts gets the host's answer. ip_forward lets the
#    host route between the two.
sysctl -wq net.ipv4.ip_forward=1
ip -4 neigh show proxy 2>/dev/null | awk -v g="$GUEST_IP" -v e="$ETH" '$1 == g && $2 == "dev" && $3 != e { print $3 }' |
    while read -r OLD; do ip neigh del proxy "$GUEST_IP" dev "$OLD" 2>/dev/null || true; done
ip neigh replace proxy "$GUEST_IP" dev "$ETH"
sysctl -wq "net.ipv4.conf.$TAP.proxy_arp=1"
if [ "$(cat "/proc/sys/net/ipv4/conf/$ETH/proxy_arp" 2>/dev/null)" = 1 ]; then
    echo "amix-lan: warning: interface-wide proxy_arp is on for $ETH (an older amix-lan-up.sh, or set" >&2
    echo "amix-lan:   elsewhere); it is not needed now, and amix-lan-down.sh clears it" >&2
fi

# 4. Permit forwarding even when Docker has set the FORWARD policy to DROP.
#    DOCKER-USER is evaluated before Docker's own rules and is never flushed by
#    Docker, so it is the durable place for these ACCEPTs. Fall back to FORWARD.
if iptables -t filter -L DOCKER-USER >/dev/null 2>&1; then CHAIN=DOCKER-USER; else CHAIN=FORWARD; fi
add_rule() { iptables -C "$CHAIN" "$@" 2>/dev/null || iptables -I "$CHAIN" 1 "$@"; }
add_rule -i "$TAP" -o "$ETH" -j ACCEPT
add_rule -i "$ETH" -o "$TAP" -j ACCEPT

say "up. Start Amiberry with the lines below (a full example: tools/amix-amiberry.uae)."
guest_lines
echo "On stock Amix 2.1 (no amix-base), the guest is set up by hand instead: see the LAN guide."
