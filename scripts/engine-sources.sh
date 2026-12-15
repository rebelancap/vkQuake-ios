#!/usr/bin/env bash
#
# engine-sources.sh — print the engine's C sources for the iOS/visionOS builds,
# one absolute path per line, derived from the PROVEN macOS oracle build.
#
# Usage: engine-sources.sh [--engine-only] [EXCLUDE ...]
#   EXCLUDE   overlay-relative sources to leave out (e.g. Quake/sound/flac.c).
#             Every exclude must name a file the oracle actually compiles, so an
#             upstream rename fails here instead of silently re-including it.
#   --engine-only   only Quake/ sources (no generated shader/pak .c files) —
#             what the syntax checks want.
#
# Since upstream 1.38.0 the engine lives in Quake/<subsystem>/*.c and meson's
# object names encode the path with '_' (Quake_renderer_video_sdl.c.o), which
# cannot be split back into a path. So the list comes from meson's
# compile_commands.json for the `vkquake` target instead: exact source paths,
# overlay sources and generated SPIR-V/pak .c files alike. Fails loudly if the
# oracle is missing or stale, a listed source does not exist, or two sources
# share a basename (the device builds put every object in one flat directory).
#
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ORACLE="$ROOT/build/oracle"
OVERLAY="$ROOT/build/src-overlay"
CC_JSON="$ORACLE/compile_commands.json"

ENGINE_ONLY=0
if [ "${1:-}" = "--engine-only" ]; then ENGINE_ONLY=1; shift; fi

[ -f "$CC_JSON" ] || { echo "FATAL: $CC_JSON missing — build the oracle first (meson setup + ninja)" >&2; exit 1; }
[ -f "$OVERLAY/meson.build" ] || { echo "FATAL: overlay missing — run scripts/sync-overlay.sh" >&2; exit 1; }
if [ "$OVERLAY/meson.build" -nt "$CC_JSON" ]; then
	echo "FATAL: oracle is older than the overlay's meson.build — run: ninja -C build/oracle" >&2
	exit 1
fi

python3 -I - "$CC_JSON" "$ORACLE" "$OVERLAY" "$ENGINE_ONLY" "$@" <<'PY'
import json, os, sys
cc_json, oracle, overlay, engine_only = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4] == '1'
excludes = sys.argv[5:]
overlay_given = overlay
oracle, overlay = os.path.realpath(oracle), os.path.realpath(overlay)

def fatal(msg):
    print('FATAL: ' + msg, file=sys.stderr)
    sys.exit(1)

entries = json.load(open(cc_json))
srcs = []
for e in entries:
    if not e['output'].startswith('vkquake.p/') or not e['file'].endswith('.c'):
        continue  # other targets (bintoc, mkpak) and ObjC (input/mac.m: macOS only)
    path = os.path.realpath(os.path.join(e['directory'], e['file']))
    if path.startswith(overlay + '/'):
        rel = os.path.relpath(path, overlay)
        if not rel.startswith('Quake/'):
            fatal('unexpected overlay source outside Quake/: ' + rel)
        path = os.path.join(overlay_given, rel)  # callers strip this prefix
    elif os.path.dirname(path) == oracle:
        rel = None  # generated SPIR-V / embedded pak data, platform-independent
        if engine_only:
            continue
    else:
        fatal('source outside overlay and oracle: ' + path)
    if not os.path.isfile(path):
        fatal('source missing: ' + path)
    srcs.append((rel, path))

if not srcs:
    fatal('no vkquake sources in ' + cc_json)

rels = {rel for rel, _ in srcs if rel}
for x in excludes:
    if x not in rels:
        fatal('exclude %s is not compiled by the oracle (renamed upstream?)' % x)
srcs = [(rel, p) for rel, p in srcs if rel not in excludes]

seen = {}
for rel, p in srcs:
    b = os.path.basename(p)
    if b in seen:
        fatal('duplicate source basename %s: %s and %s' % (b, seen[b], p))
    seen[b] = p

for _, p in srcs:
    print(p)
PY
