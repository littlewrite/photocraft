#!/usr/bin/env bash
# Gap-4 gate: every literal `pc_ui_bridge_request` string the shared SwiftUI
# source can emit must be answered by the Harmony ArkTS host dispatcher.
#
# Why this exists: the shared tree discards the result of every
# pc_ui_bridge_request call (`_ = "...".withCString { pc_ui_bridge_request }`),
# so an unanswered request is a control that looks tappable but does nothing —
# exactly the "fake clickable" regression ADR-013 must not reintroduce on
# Harmony. A bare `return -1` stub is not a handler. This makes that contract
# machine-checkable instead of relying on reading the two files side by side.
#
# Usage: mobile/tools/harmony-bridge-audit.sh [swift-dir] [entry-ability]
#   swift-dir      shared SwiftUI sources (default: PhotoCraftMobile)
#   entry-ability  Harmony host dispatcher (default: product EntryAbility.ets)
set -euo pipefail

cd "$(dirname "$0")/../.."

swift_dir="${1:-mobile/Sources/PhotoCraftMobile}"
ability="${2:-mobile/harmony/entry/src/main/ets/entryability/EntryAbility.ets}"

[[ -d "$swift_dir" ]] || { echo "shared source dir not found: $swift_dir" >&2; exit 1; }
[[ -f "$ability" ]] || { echo "Harmony host dispatcher not found: $ability" >&2; exit 1; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# Literal request names the shared UI can emit. Filter on the same line to
# avoid picking up unrelated quoted strings; localCameraCommand forwards a
# dynamic JSON command and is not a fixed request name, so it is not listed.
{ grep -rhoE '"[a-z][a-z-]+"\.withCString \{ pc_ui_bridge_request' "$swift_dir"/*.swift \
    || true; } | grep -oE '"[a-z][a-z-]+"' | tr -d '"' | sort -u > "$work/emitted.txt"

# Request names the ArkTS dispatcher actually selects on (both accepted and
# explicitly rejected branches count as "answered": the branch decides).
{ grep -oE "what [=!]== '[a-z][a-z-]+'" "$ability" || true; } \
  | grep -oE "'[a-z][a-z-]+'" | tr -d "'" | sort -u > "$work/handled.txt"

comm -23 "$work/emitted.txt" "$work/handled.txt" > "$work/unhandled.txt"

status=0
echo "emitted by shared UI : $(wc -l < "$work/emitted.txt" | tr -d ' ')"
echo "answered by Harmony  : $(wc -l < "$work/handled.txt" | tr -d ' ')"
if [[ -s "$work/unhandled.txt" ]]; then
  echo "FAIL these requests leave a tappable control with no Harmony handler:" >&2
  sed 's/^/  /' "$work/unhandled.txt" >&2
  echo "Either route them in EntryAbility.ets or grey out the owning control." >&2
  status=1
else
  echo "OK: every literal bridge request has a Harmony host branch."
fi
exit "$status"
