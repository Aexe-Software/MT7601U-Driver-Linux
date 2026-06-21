#!/bin/sh
# Put the mt7601u into monitor mode and verify injection.
# Usage: ./monitor-inject.sh wlan0 6
IFACE="${1:-wlan0}"
CHAN="${2:-6}"
set -x
# detach from NetworkManager so it doesn't fight us
nmcli dev set "$IFACE" managed no 2>/dev/null || true
ip link set "$IFACE" down
iw dev "$IFACE" set monitor otherbss
ip link set "$IFACE" up
iw dev "$IFACE" set channel "$CHAN"
iw dev "$IFACE" info | grep -iE 'type|channel'
set +x
echo ">> injection self-test (needs aircrack-ng):"
aireplay-ng -9 "$IFACE"
# Capture:  tcpdump -i "$IFACE" -w cap.pcap
# Restore:  ip link set "$IFACE" down; iw dev "$IFACE" set type managed; \
#           ip link set "$IFACE" up; nmcli dev set "$IFACE" managed yes
