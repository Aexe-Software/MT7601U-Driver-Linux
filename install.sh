#!/bin/sh
# mt7601u (AP/STA/Monitor/Injection) installer
# Builds from source if kernel headers are present, otherwise tries
# a bundled prebuilt module or auto-installs headers.
set -e

KREL=$(uname -r)
MODDIR="/lib/modules/$KREL/kernel/drivers/net/wireless/mediatek/mt7601u"
HERE=$(cd "$(dirname "$0")" && pwd)

echo ">> mt7601u installer for kernel $KREL"

[ "$(id -u)" = "0" ] || { echo "!! run as root: sudo $0"; exit 1; }

detect_pm() {
	if command -v apt >/dev/null 2>&1; then PM="apt"
	elif command -v pacman >/dev/null 2>&1; then PM="pacman"
	elif command -v xbps-install >/dev/null 2>&1; then PM="xbps"
	elif command -v dnf >/dev/null 2>&1; then PM="dnf"
	elif command -v zypper >/dev/null 2>&1; then PM="zypper"
	else PM=""; fi
}

install_headers() {
	major=$(echo "$KREL" | cut -d. -f1-2)
	case $PM in
		apt)
			apt update >/dev/null 2>&1
			apt install -y build-essential linux-headers-$major 2>/dev/null ||
			apt install -y build-essential linux-headers-$(echo "$KREL" | sed 's/-[^-]*$//')
			;;
		pacman)
			pacman -Sy --noconfirm base-devel >/dev/null 2>&1
			pacman -S --noconfirm linux-headers 2>/dev/null ||
			pacman -S --noconfirm linux-headers-$major
			;;
		xbps)
			xbps-install -Syu >/dev/null 2>&1
			xbps-install -y linux-headers-${major}_1 2>/dev/null ||
			xbps-install -y linux-headers-$major 2>/dev/null ||
			xbps-install -y linux${major}-headers 2>/dev/null ||
			{ echo "!! failed to install kernel headers"; exit 1; }
			xbps-install -y base-devel >/dev/null 2>&1 || true
			;;
		dnf)
			dnf install -y kernel-devel-$(uname -r) gcc make perl 2>/dev/null ||
			dnf install -y kernel-devel gcc make perl
			;;
		zypper)
			zypper install -y kernel-devel-$(uname -r) gcc make 2>/dev/null ||
			zypper install -y kernel-devel gcc make
			;;
	esac

	if [ ! -d "/lib/modules/$KREL/build" ]; then
		for d in /usr/src/kernel-headers-* /usr/src/linux-* /usr/src/kernels/*; do
			[ -d "$d" ] && ln -sf "$d" "/lib/modules/$KREL/build" && break
		done
	fi
	[ -d "/lib/modules/$KREL/build" ] || { echo "!! kernel headers not found"; exit 1; }
	echo "   kernel headers ready"
}

backup() {
	if [ -f "$MODDIR/mt7601u.ko" ] && [ ! -f "$MODDIR/mt7601u.ko.orig.bak" ]; then
		cp "$MODDIR/mt7601u.ko" "$MODDIR/mt7601u.ko.orig.bak"
		echo "   backed up stock module -> mt7601u.ko.orig.bak"
	fi
}

install_ko() {
	mkdir -p "$MODDIR"
	backup
	rm -f "$MODDIR/mt7601u.ko.xz" "$MODDIR/mt7601u.ko.zst"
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
	if [ -f "$PRE" ]; then
		install_ko "$PRE"
	else
		echo ">> no prebuilt; attempting to install headers"
		detect_pm
		[ -z "$PM" ] && { echo "!! no package manager detected."; echo "!! install kernel headers manually."; exit 1; }
		echo "   detected: $PM"
		install_headers
		echo ">> building module"
		make -C "$HERE/source" KDIR="/lib/modules/$KREL/build"
		install_ko "$HERE/source/mt7601u.ko"
	fi
fi

echo ">> reloading module"
rmmod mt7601u 2>/dev/null || true
modprobe mt7601u 2>/dev/null || modprobe mt7601u || insmod "$MODDIR/mt7601u.ko"
echo ">> done. interface modes:"
PHY=$(ls /sys/class/ieee80211 2>/dev/null | head -1)
[ -n "$PHY" ] && iw phy "$PHY" info 2>/dev/null | sed -n '/Supported interface modes/,/Band/p' | head -8 || true
