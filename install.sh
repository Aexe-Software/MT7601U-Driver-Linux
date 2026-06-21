#!/bin/sh
# mt7601u (AP/STA/Monitor/Injection) installer
# Builds from source if kernel headers are present, otherwise installs the
# bundled prebuilt module for 6.12.81-ophub.
set -e

KREL=$(uname -r)
MODDIR="/lib/modules/$KREL/kernel/drivers/net/wireless/mediatek/mt7601u"
HERE=$(cd "$(dirname "$0")" && pwd)

echo ">> mt7601u installer for kernel $KREL"

backup() {
    if [ -f "$MODDIR/mt7601u.ko" ] && [ ! -f "$MODDIR/mt7601u.ko.orig.bak" ]; then
        cp "$MODDIR/mt7601u.ko" "$MODDIR/mt7601u.ko.orig.bak"
        echo "   backed up stock module -> mt7601u.ko.orig.bak"
    fi
}

install_ko() {
    mkdir -p "$MODDIR"
    backup
    rm -f "$MODDIR/mt7601u.ko.xz"
    cp "$1" "$MODDIR/mt7601u.ko"
    depmod -a "$KREL"
    echo ">> installed: $MODDIR/mt7601u.ko"
}

if [ -d "/lib/modules/$KREL/build" ]; then
    echo ">> kernel headers found, building from source"
    make -C "$HERE/source" KDIR="/lib/modules/$KREL/build"
    install_ko "$HERE/source/mt7601u.ko"
else
    echo ">> no kernel headers; trying bundled prebuilt module"
    PRE="$HERE/prebuilt/mt7601u-$KREL.ko"
    if [ ! -f "$PRE" ]; then
        echo "!! no prebuilt module for $KREL and no headers to build."
        echo "!! install linux-headers-$KREL and re-run, or build on a matching box."
        exit 1
    fi
    install_ko "$PRE"
fi

echo ">> reloading module"
rmmod mt7601u 2>/dev/null || true
modprobe mt7601u 2>/dev/null || modprobe mt7601u || insmod "$MODDIR/mt7601u.ko"
echo ">> done. interface modes:"
PHY=$(ls /sys/class/ieee80211 2>/dev/null | head -1)
[ -n "$PHY" ] && iw phy "$PHY" info 2>/dev/null | sed -n '/Supported interface modes/,/Band/p' | head -8 || true
