#!/usr/bin/env bash
set -euo pipefail

R='\033[0;31m'; G='\033[0;32m'; Y='\033[1;33m'; B='\033[0;34m'; N='\033[0m'
die() { echo -e "${R}[!]${N} $*" >&2; exit 1; }
info() { echo -e "${G}[+]${N} $*"; }
warn() { echo -e "${Y}[*]${N} $*"; }

KREL=$(uname -r)
MODDIR="/lib/modules/$KREL/kernel/drivers/net/wireless/mediatek/mt7601u"
HERE=$(cd "$(dirname "$0")" && pwd)

[[ $EUID -eq 0 ]] || die "Run as root: sudo $0"

detect_pm() {
    if command -v apt &>/dev/null; then PM="apt"; PKG_PREFIX="linux-headers-"
    elif command -v pacman &>/dev/null; then PM="pacman"; PKG_PREFIX="linux-headers"
    elif command -v xbps-install &>/dev/null; then PM="xbps"; PKG_PREFIX="linux-headers-"
    elif command -v dnf &>/dev/null; then PM="dnf"; PKG_PREFIX="kernel-devel"
    elif command -v zypper &>/dev/null; then PM="zypper"; PKG_PREFIX="kernel-devel"
    else die "No supported package manager found. Install kernel headers manually."
    fi
    info "Detected package manager: $PM"
}

install_deps() {
    local hdr_pkg=""
    case $PM in
        apt)
            apt update
            hdr_pkg="${PKG_PREFIX}$(uname -r | cut -d- -f1-2)"
            apt install -y build-essential "$hdr_pkg" 2>/dev/null || {
                hdr_pkg="${PKG_PREFIX}-$(uname -r | sed 's/-[^-]*$//')"
                apt install -y build-essential "$hdr_pkg"
            }
            ;;
        pacman)
            pacman -Sy --noconfirm base-devel
            hdr_pkg="${PKG_PREFIX}$(uname -r | cut -d. -f1-2)"
            pacman -S --noconfirm "$hdr_pkg" 2>/dev/null || {
                hdr_pkg="${PKG_PREFIX}-$(uname -r | cut -d- -f1)"
                pacman -S --noconfirm "$hdr_pkg"
            }
            ;;
        xbps)
            xbps-install -Syu
            local maj=$(uname -r | cut -d. -f1-2)
            xbps-install -y "${PKG_PREFIX}${maj}_1" 2>/dev/null || \
            xbps-install -y "${PKG_PREFIX}${maj}" 2>/dev/null || \
                die "Failed to install kernel headers. Try: sudo xbps-install -S linux${maj}-headers"
            xbps-install -y base-devel 2>/dev/null || true
            ;;
        dnf)
            dnf install -y "kernel-devel-$(uname -r)" gcc make perl 2>/dev/null || \
            dnf install -y kernel-devel gcc make perl
            ;;
        zypper)
            zypper install -y "kernel-devel-$(uname -r)" gcc make 2>/dev/null || \
            zypper install -y kernel-devel gcc make
            ;;
    esac

    if [ ! -d "/lib/modules/$KREL/build" ]; then
        warn "kernel headers installed but /lib/modules/$KREL/build missing"
        local src_dir
        for d in /usr/src/kernel-headers-* /usr/src/linux-* /usr/src/kernels/*; do
            [ -d "$d" ] && src_dir="$d" && break
        done
        [ -n "$src_dir" ] && ln -sf "$src_dir" "/lib/modules/$KREL/build" || \
            die "Can't find kernel headers directory"
    fi
    info "Kernel headers ready"
}

build_module() {
    info "Building patched mt7601u driver..."
    cd "$HERE/source"
    make -j$(nproc) KDIR="/lib/modules/$KREL/build" 2>&1 | tail -5
    [ -f mt7601u.ko ] || die "Build failed"
    info "Build successful"
}

install_module() {
    mkdir -p "$MODDIR"
    if [ -f "$MODDIR/mt7601u.ko" ] && [ ! -f "$MODDIR/mt7601u.ko.bak" ]; then
        cp "$MODDIR/mt7601u.ko" "$MODDIR/mt7601u.ko.bak"
        info "Backed up existing module"
    fi
    # Remove compressed stock modules
    rm -f "$MODDIR/mt7601u.ko.xz" "$MODDIR/mt7601u.ko.zst"
    cp "$HERE/source/mt7601u.ko" "$MODDIR/mt7601u.ko"
    depmod -a "$KREL"
    info "Installed: $MODDIR/mt7601u.ko"
}

reload_module() {
    info "Reloading module..."
    rmmod mt7601u 2>/dev/null || true
    modprobe mt7601u || {
        warn "modprobe failed, trying insmod..."
        insmod "$MODDIR/mt7601u.ko" || die "Failed to load module"
    }
    sleep 1
    IFACE=$(iw dev 2>/dev/null | awk '/Interface/{print $2; exit}')
    if [ -n "$IFACE" ]; then
        info "Interface $IFACE is up"
        PHY=$(iw dev "$IFACE" info 2>/dev/null | awk '/wiphy/{print "phy#"$2}')
        [ -n "$PHY" ] && iw phy "$PHY" info 2>/dev/null | sed -n '/Supported interface modes/,/Band/p' | head -8
    else
        warn "No interface. Unplug/replug the dongle or check dmesg"
    fi
}

post_msg() {
    echo
    info "Installation complete!"
    echo
    info "To set monitor + injection mode:"
    echo "  sudo ip link set $IFACE down"
    echo "  sudo iw dev $IFACE set monitor fcsfail control otherbss"
    echo "  sudo ip link set $IFACE up"
    echo
    info "Verify injection:"
    echo "  sudo aireplay-ng -9 $IFACE"
    echo
    info "If the kernel updates, rebuild with:"
    echo "  cd $HERE && sudo ./install.sh"
}

detect_pm
install_deps
build_module
install_module
reload_module
post_msg
