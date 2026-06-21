# mt7601u — STA / AP / Monitor / Injection

A patched MediaTek **MT7601U** (USB ID `148f:7601`) `mac80211` driver that adds
the features the in-tree driver never had: a **working AP mode** (real beacons
in the air) and **raw packet injection**, on top of the upstream STA and
monitor support.

Built and verified against kernel **6.12.81-ophub** (aarch64), but it is
plain out-of-tree `mac80211` code and builds on any reasonably recent kernel.

## What works

| Mode | Status | How it was verified |
|------|--------|---------------------|
| **STA** (client) | ✅ stable | Associated to a WPA2 AP, 40 MHz MCS4, 0% ping loss — used as a box's live uplink during the whole test. |
| **Monitor + RX** | ✅ | `iw set monitor`, captured foreign traffic. |
| **Packet injection** | ✅ | `aireplay-ng -9`: *"Injection is working!"*, directed probes **30/30 = 100%**. |
| **AP** (master) | ✅ **new** | `hostapd` open **and** WPA2-PSK; a phone associated, got a DHCP lease, ping **5/5, 0% loss**, two-way data (rx 54 / tx 6 Mbit). |

## Why AP needed a patch

The upstream `mt7601u` advertises `AP` as an interface type but **never uploads
a beacon to the MAC's beacon RAM**, so `hostapd` reaches `AP-ENABLED` while the
radio transmits nothing — clients never see the network.

This driver adds the missing piece:

* `mt7601u_mac_set_beacon()` — builds a TXWI (1 Mbit CCK, HW-stamped TSF) and
  burst-writes `TXWI + beacon` into the hardware beacon RAM (`MT_BEACON_BASE`).
* `mt7601u_mac_set_beacon_enable()` — arms the beacon timer
  (`TIMER_EN | SYNC_MODE | TBTT_EN | BEACON_TX`). The hardware then re-transmits
  the beacon every TBTT on its own — no host involvement.
* `bss_info_changed()` now handles `BSS_CHANGED_BEACON` /
  `BSS_CHANGED_BEACON_ENABLED`, pulling the live beacon via
  `ieee80211_beacon_get()`.

STA behaviour is left **byte-for-byte identical to upstream** — all beacon-timer
programming lives in the new AP-only path.

The monitor/injection path uses a fake `mon_wcid` fallback in `mt7601u_tx()` so
radiotap frames with no `vif`/`sta` are transmitted instead of dropped.

## Install

### From source (recommended — needs `linux-headers-$(uname -r)`)

```sh
./install.sh
```

It builds `source/`, backs up the stock module to `mt7601u.ko.orig.bak`,
installs, runs `depmod`, and reloads.

Manual build:

```sh
cd source
make            # KDIR=/lib/modules/$(uname -r)/build by default
sudo cp mt7601u.ko /lib/modules/$(uname -r)/kernel/drivers/net/wireless/mediatek/mt7601u/
sudo depmod -a && sudo modprobe -r mt7601u && sudo modprobe mt7601u
```

### Prebuilt

`prebuilt/mt7601u-6.12.81-ophub.ko` — drop-in for that exact kernel only
(`install.sh` uses it automatically when no headers are present).

## Usage

* **AP:** `hostapd -B examples/hostapd-wpa2.conf` (or `-open.conf`), then give
  `wlan0` an IP and a DHCP server — see comments in the example files.
* **Monitor + injection:** `examples/monitor-inject.sh wlan0 6`.
* **STA:** nothing to do — NetworkManager/wpa_supplicant work out of the box.

## Notes / limits

* Single-radio chip: AP **or** STA **or** monitor at a time, not concurrently.
* 2.4 GHz only, 20 MHz, 802.11b/g/n single-stream — that's all the MT7601U has.
* AP beacon is sent at 1 Mbit CCK (standard for beacons); data rates are picked
  by the rate controller as usual.

## Credits

Based on the upstream Linux `mt7601u` driver by Felix Fietkau and Jakub
Kicinski. AP-beaconing and injection patches added on top. GPL-2.0.
