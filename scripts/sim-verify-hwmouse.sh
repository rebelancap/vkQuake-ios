#!/usr/bin/env bash
#
# sim-verify-hwmouse.sh <ios> — issue #6 hardware-mouse button table (overlay 0040):
# same boot as sim-verify.sh, then drives vkq_fakehwmouse and asserts the engine's
# own button history (vkq_mouse). Boilerplate below is sim-verify.sh's:
#
# sim-verify.sh <ios|visionos> — install the sim build in the session's own
# simulator, inject rerelease id1, boot, drive to real map content via the
# console bridge (localhost:27999 — sims share the Mac loopback, so verify ONE
# platform at a time), and capture content screenshots into artifacts/sim/.
#
# This is the mandatory pre-OTA gate (CLAUDE.md REMOTE OPERATIONS): screenshots,
# never logs alone. Sims are THIS session's own (created 2026-07-11, D-025):
#   vkQuake-iPhone-Air   E9D5BD7B-D5EB-4841-A894-300D41AE2236  (iOS 26.5)
#   vkQuake-Vision-Pro   5ACC8FB7-17D2-450B-8A88-F8FD5FC5792F  (visionOS 26.5, 4K)
#
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUNDLE=com.rebelancap.vkquake
PORT=27999

case "${1:-}" in
ios)      UDID=E9D5BD7B-D5EB-4841-A894-300D41AE2236; APP="$ROOT/build/ios-sim/xcode/Release-iphonesimulator/vkQuake.app" ;;
visionos) UDID=5ACC8FB7-17D2-450B-8A88-F8FD5FC5792F; APP="$ROOT/build/visionos-sim/xcode/Release-xrsimulator/vkQuake.app" ;;
*) echo "usage: $0 <ios|visionos>" >&2; exit 2 ;;
esac
# MP-DL1: the two devices above are this project's own, on older runtimes. A round
# working in a ~/dev lane (iPhone 17 Pro Max / Apple Vision Pro on 27.0) overrides
# the device without forking the script — and without ever creating one.
UDID=${VKQ_SIM_UDID:-$UDID}
PLAT="$1"
ARTS="$ROOT/artifacts/sim"
STAMPD=$(date '+%Y-%m-%d')

[ -d "$APP" ] || { echo "FATAL: sim app missing — run scripts/build-sim.sh $PLAT" >&2; exit 1; }
xcrun simctl bootstatus "$UDID" -b >/dev/null

# one bridge at a time on the shared loopback
if nc -z -G 1 127.0.0.1 $PORT 2>/dev/null; then
	echo "FATAL: port $PORT already in use — another bridge (device tunnel or other sim app) is live" >&2
	exit 1
fi

xcrun simctl terminate "$UDID" $BUNDLE 2>/dev/null || true
echo "== install"
xcrun simctl install "$UDID" "$APP"

echo "== inject game data (rerelease id1, APFS clone)"
CONT=$(xcrun simctl get_app_container "$UDID" $BUNDLE data)
DOCS="$CONT/Documents"
mkdir -p "$DOCS/rerelease/id1"
[ -f "$DOCS/rerelease/id1/pak0.pak" ] || cp -c "$ROOT/gamedata/rerelease/id1/pak0.pak" "$DOCS/rerelease/id1/pak0.pak"
ls -lh "$DOCS/rerelease/id1/pak0.pak"

# r_indirect 0 via injected autoexec.cfg: the SIMULATOR's Metal device does not
# support indirect drawing — MoltenVK rejects vkCmdDrawIndexedIndirect
# (VK_ERROR_FEATURE_NOT_PRESENT) and the engine Sys_Errors on
# vkEndCommandBuffer(-8) at the first world frame. All indirect call sites are
# gated on r_indirect (R_DrawIndirectBrushes*), and quake.rc execs autoexec.cfg
# before startdemos (verified in console.log ordering), so this covers the whole
# session. autoexec.cfg is the mechanism because simctl-launch argv does NOT
# reach the engine through the scene-grafted SDL main path (tried; crash
# persisted). Real devices support indirect draws; the shipped build and its
# data are untouched — this file exists only in the sim container.
# volume/bgmvolume 0: anything launched for testing on this Mac must be silent
# (~/.claude/CLAUDE.md). Sim container only; the shipped defaults are untouched.
printf 'r_indirect 0\nvolume 0\nbgmvolume 0\n' > "$DOCS/rerelease/id1/autoexec.cfg"

echo "== launch (bridge enabled)"
# MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS=0: on the SIMULATOR, MoltenVK's Metal
# argument buffers (default on) silently break every descriptor read — all
# texture samples return zero, giving an entirely black screen (2D included)
# with zero mvk-errors. Diagnosed empirically 2026-07-11; devices are fine.
# SDL_JOYSTICK_MFI=0: the simulator forwards any game controller paired to the
# MAC into the guest, SDL opens it, and the shell correctly hides the whole touch
# overlay whenever the engine holds a gamepad. That is why NO sim screenshot in
# this project's history has ever shown the touch controls (diagnosed 2026-07-28:
# inGame=1 ctrl=1 hidden=1). Disabling SDL's MFi backend keeps the sim on the
# touch path so the on-screen controls are actually verifiable here.
SIMCTL_CHILD_VKQ_CONSOLE_BRIDGE=1 SIMCTL_CHILD_MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS=0 \
SIMCTL_CHILD_SDL_JOYSTICK_MFI=0 \
	xcrun simctl launch "$UDID" $BUNDLE

echo "== waiting for console bridge on :$PORT"
ok=0
for i in $(seq 1 60); do
	if nc -z -G 1 127.0.0.1 $PORT 2>/dev/null; then ok=1; break; fi
	sleep 1
done
[ "$ok" = 1 ] || { echo "FATAL: bridge never opened — engine likely died; boot.log:" >&2; tail -30 "$DOCS/boot.log" 2>/dev/null >&2; exit 1; }

mkdir -p "$ARTS"
sleep 4 # let the engine settle into the demo/menu loop
xcrun simctl io "$UDID" screenshot "$ARTS/$STAMPD-$PLAT-boot.png" >/dev/null
echo "== boot screenshot: $ARTS/$STAMPD-$PLAT-boot.png"

send () { printf '%s\n' "$1" | nc -w 2 127.0.0.1 $PORT >/dev/null || true; sleep "${2:-0.4}"; }
echo "== console: map e1m1"
send 'map e1m1' 6
echo "== hold fire from device 4660, duplicate press from 22136"
send 'vkq_fakehwmouse 4660 1 1' 0.3
send 'vkq_fakehwmouse 22136 1 1' 1.2
xcrun simctl io "$UDID" screenshot "$ARTS/$STAMPD-$PLAT-hwmouse-held.png" >/dev/null
# Every hardware mouse object is ONE button stream: the newest edge wins.
send 'vkq_fakehwmouse 4660 1 0' 0.6     # release on the other object -> key UP
send 'vkq_fakehwmouse 22136 1 0' 0.5    # the other object's lone late release: ignored (1.2.3.6: never a click)
send 'vkq_fakehwmouse 22136 1 1' 0.3    # press...
send 'vkq_fakehwmouse 22136 remove' 0.6 # ...and the object vanishes holding it -> released
send 'vkq_fakehwmouse 4660 1 1' 0.3     # the next click must NOT be swallowed
send 'vkq_fakehwmouse 4660 1 0' 0.3
send 'vkq_fakehwmouse 4660 3 0' 0.3     # stray release: ignored
# --- the reporter's 1.2.3.2 dump: left clicks on a NAMELESS object (afa0), the
# named Razer object (6b50) carries the right button and only some left edges.
send 'vkq_fakehwmouse name Razer' 0.2
send 'vkq_fakehwmouse 27472 3 1' 0.3    # 0x6b50: right button held (forward)
send 'vkq_fakehwmouse 44960 1 1' 0.3    # 0xafa0: left press
send 'vkq_fakehwmouse 27472 1 1' 0.3    # 6b50 catches up: no second click
send 'vkq_fakehwmouse 27472 1 0' 0.3    # release arrives on 6b50 only -> key UP
send 'vkq_fakehwmouse 27472 3 0' 0.3    # right released, left stays up
send 'vkq_fakehwmouse 44960 1 0' 0.5    # afa0's lone release: ignored
# --- catching up is NOT a click: 6b50 goes stale on b1, then reports b1+b3 up together
send 'vkq_fakehwmouse 27472 3 1' 0.3
send 'vkq_fakehwmouse 27472 1 1' 0.3
send 'vkq_fakehwmouse 44960 1 0' 0.3    # release arrives on afa0 -> key UP, 6b50 stale
send 'vkq_fakehwmouse 27472 1 0; vkq_fakehwmouse 27472 3 0' 0.5 # same instant: 6b50 is not b1's carrier -> echo dropped (E)
send 'vkq_fakehwmouse 27472 2 0' 0.3    # terminator (stray)
# --- UIKit pointer clicks (pointer not locked) join the same stream
send 'vkq_fakehwmouse ptr 1 1' 0.3       # click via UIKit: D on the pseudo device
send 'vkq_fakehwmouse ptr 1 0' 0.3
send 'vkq_fakehwmouse ptr 1 1' 0.3       # press via UIKit...
send 'vkq_fakehwmouse 27472 1 0' 0.3    # ...released by the GCMouse object: key UP
send 'vkq_fakehwmouse ptr 2 1' 0.3       # secondary -> SDL button 3 (right)
send 'vkq_fakehwmouse ptr 2 0' 0.3
# --- the 1.2.3.6 loop: the named object says "left down" together with "right down"
# while nobody presses fire; it is not b1's carrier (afa0 is) -> dropped, no shot.
send 'vkq_fakehwmouse 44960 1 1' 0.3
send 'vkq_fakehwmouse 44960 1 0' 0.3
send 'vkq_fakehwmouse 27472 1 1; vkq_fakehwmouse 27472 3 1' 0.5
send 'vkq_fakehwmouse 27472 3 0' 0.3
send 'vkq_fakehwmouse 27472 1 0' 0.3    # alone, 300 ms later: a real edge from a non-carrier is applied (after 20 ms)
send 'vkq_mouse' 1.5
xcrun simctl io "$UDID" screenshot "$ARTS/$STAMPD-$PLAT-hwmouse-after.png" >/dev/null
LOG="$DOCS/console.log"; [ -f "$LOG" ] || LOG="$DOCS/boot.log"
echo "== engine button history"
grep -a -E '^  (buttons:|g[0-9] |[ -]*[0-9.]+s [DURGXCE] b)' "$LOG" | tail -44
want=(
'D b1 dev=1234 g0 key 0>1 tbl=01'
'D b1 dev=5678 g0 key 1>1 tbl=01'
'U b1 dev=1234 g0 key 1>0 tbl=00'
'U b1 dev=5678 g0 key 0>0 tbl=00'
'D b1 dev=5678 g0 key 0>1 tbl=01'
'R b0 dev=5678 g0'
'U b1 dev=5678 g0 key 1>0 tbl=00'
'D b1 dev=1234 g0 key 0>1 tbl=01'
'U b1 dev=1234 g0 key 1>0 tbl=00'
'U b3 dev=1234 g0 key 0>0 tbl=00'
'D b3 dev=6b50 g0 key 0>1 tbl=04'
'D b1 dev=afa0 g0 key 0>1 tbl=05'
'D b1 dev=6b50 g0 key 1>1 tbl=05'
'U b1 dev=6b50 g0 key 1>0 tbl=04'
'U b3 dev=6b50 g0 key 1>0 tbl=00'
'U b1 dev=afa0 g0 key 0>0 tbl=00'
'D b3 dev=6b50 g0 key 0>1 tbl=04'
'D b1 dev=6b50 g0 key 0>1 tbl=05'
'U b1 dev=afa0 g0 key 1>0 tbl=04'
'E b1 dev=6b50 g-1 key 0>0 tbl=04'
'U b3 dev=6b50 g0 key 1>0 tbl=00'
'U b2 dev=6b50 g0 key 0>0 tbl=00'
'D b1 dev=5200 g0 key 0>1 tbl=01'
'U b1 dev=5200 g0 key 1>0 tbl=00'
'D b1 dev=5200 g0 key 0>1 tbl=01'
'U b1 dev=6b50 g0 key 1>0 tbl=00'
'D b2 dev=5200 g0 key 0>1 tbl=02'
'U b2 dev=5200 g0 key 1>0 tbl=00'
'D b1 dev=afa0 g0 key 0>1 tbl=01'
'U b1 dev=afa0 g0 key 1>0 tbl=00'
'E b1 dev=6b50 g-1 key 0>0 tbl=00'
'D b3 dev=6b50 g0 key 0>1 tbl=04'
'U b3 dev=6b50 g0 key 1>0 tbl=00'
'U b1 dev=6b50 g0 key 0>0 tbl=00'
)
hist=$(grep -a -E '^ +-?[0-9.]+s [DURGXCE] b' "$LOG" | tail -${#want[@]} | sed -E 's/^ +-?[0-9.]+s //; s/ poll=.*//')
i=0; fail=0
while IFS= read -r line; do
	case "$line" in "${want[$i]}"*) ;; *) echo "MISMATCH line $((i+1)): got '$line' want '${want[$i]}'"; fail=1 ;; esac
	i=$((i+1))
done <<< "$hist"
[ "$i" = "${#want[@]}" ] || { echo "MISMATCH: $i history lines, want ${#want[@]}"; fail=1; }
xcrun simctl terminate "$UDID" $BUNDLE 2>/dev/null || true
[ "$fail" = 0 ] || { echo "SIM VERIFY HWMOUSE: FAIL"; exit 1; }
echo "SIM VERIFY HWMOUSE: PASS — inspect $ARTS/$STAMPD-$PLAT-hwmouse-held.png (weapon firing)"
