#!/usr/bin/env bash
# ios-syntax-check.sh — the sibling of vr-syntax-check.sh for the PLAIN iOS
# target (VKQ_IOS without VKQ_VISIONOS). R5 touches gl_screen.c, which is shared
# by both apps, so "the visionOS build is green" is not the same claim as "the
# iPhone build still compiles" — and the iPhone app is the shipping one.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
CC=$(xcrun --sdk iphoneos -f clang)
O="$ROOT/build/src-overlay"; D="$ROOT/build/ios-deps"
DEFS="-DUSE_SDL3 -DVKQ_IOS=1 -DTASK_AFFINITY_NOT_AVAILABLE -D_FILE_OFFSET_BITS=64 -DUSE_CODEC_VORBIS"
INCS="-I$O/Quake -I$O/Quake/third_party/mimalloc -I$D/sdl-prefix/include -I$D/moltenvk/include -I$D/codec-prefix/include"
# Arguments: engine sources relative to Quake/ (renderer/video_sdl, menu/menu.c,
# Quake/client/parse.c all work), or --all for EVERY engine source the device
# builds compile (scripts/engine-sources.sh, same codec excludes). Since 1.38.0
# the tree is Quake/<subsystem>/*.c; a bare old flat name (gl_vidsdl) is an error.
EXCLUDE="Quake/sound/flac.c Quake/sound/mpg123.c Quake/sound/opus.c Quake/sound/mp3tag.c"
files=()
if [ "${1:-}" = "--all" ]; then
	srclist=$("$ROOT/scripts/engine-sources.sh" --engine-only $EXCLUDE) || exit 1
	while IFS= read -r s; do files+=("${s#$O/Quake/}"); done <<< "$srclist"
else
	for f in "$@"; do f=${f#Quake/}; files+=("${f%.c}.c"); done
fi
[ ${#files[@]} -gt 0 ] || { echo "usage: $(basename "$0") --all | <subsystem/file[.c]> ..." >&2; exit 2; }
fail=0
for f in "${files[@]}"; do
	[ -f "$O/Quake/$f" ] || { echo "=== $f: no such overlay source ($O/Quake/$f) ==="; fail=1; continue; }
	out=$($CC -isysroot "$SDK" -target arm64-apple-ios16.0 -O1 -fsyntax-only \
		-Werror=implicit-function-declaration -Wall $DEFS $INCS "$O/Quake/$f" 2>&1 | head -30)
	if [ -n "$out" ]; then
		echo "=== $f ==="; echo "$out"; fail=1
	else
		echo "OK  $f (iOS)"
	fi
done
exit $fail
