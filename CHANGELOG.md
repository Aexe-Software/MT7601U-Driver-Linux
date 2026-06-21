# Changelog

## v1.0 — AP / STA / Monitor / Injection

First public release. Based on the upstream Linux `mt7601u` driver, with:

- **AP mode beaconing implemented** (`mac.c`, `main.c`):
  - `mt7601u_mac_set_beacon()` writes `TXWI + beacon` into the hardware
    beacon RAM (`MT_BEACON_BASE`).
  - `mt7601u_mac_set_beacon_enable()` arms the beacon timer
    (`TIMER_EN | SYNC_MODE | TBTT_EN | BEACON_TX`).
  - `bss_info_changed()` handles `BSS_CHANGED_BEACON` /
    `BSS_CHANGED_BEACON_ENABLED` and pulls the live beacon from mac80211.
  - Upstream STA path left unchanged (all timer programming is AP-only).
- **Packet injection**: `mt7601u_tx()` falls back to a fake `mon_wcid` for
  frames with no `vif`/`sta`, so radiotap-injected frames are transmitted.
- **Monitor**: `NL80211_FEATURE_ACTIVE_MONITOR`, `AP`/`AP-VLAN`/`monitor`
  interface types advertised.
- Out-of-tree build cleanups: portable tracepoint include
  (`TRACE_INCLUDE_PATH .` + `CFLAGS_trace.o := -I$(src)`), `gcc-15` friendly.

Verified on kernel 6.12.81-ophub (aarch64): STA stable, injection 100%,
AP serves a real client (association + DHCP + two-way data, 0% loss).
