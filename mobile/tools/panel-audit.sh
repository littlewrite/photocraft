#!/usr/bin/env bash
# One panel component, one surface. This guards the shared mobile UI against a
# tool growing its own chrome again: a panel brings controls, the host brings
# `EditorPanelSurface`, and nothing presents an app screen as a sheet or a
# cover. Run by the iOS, Android and Harmony build scripts.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
shared="$root/Sources/PhotoCraftMobile"
ios="$root/ios/Sources"
failed=0

fail() {
  echo "panel-audit: $*" >&2
  failed=1
}

# The editor panels that must stay plain content.
panels=(
  AIPanel.swift
  AdjustPanel.swift
  CropPanel.swift
  DesktopToolPanel.swift
  DetailAdjustPanel.swift
  FilterPanel.swift
  LayersPanel.swift
  TextPanel.swift
  TransformPanel.swift
)

# 1. App UI lives in the view tree; a system sheet or a cover makes a page read
# as a dialog.
hits=$(grep -rn --include='*.swift' -E '\.(sheet|fullScreenCover)\(' "$shared" "$ios" || true)
if [ -n "$hits" ]; then
  printf '%s\n' "$hits" >&2
  fail "present app pages in the view tree, not with .sheet or .fullScreenCover"
fi

# 2. The foot owns close and commit. A panel with its own 关闭 / 收起 / 完成
# splits the contract between two places.
# 3. Every editor panel uses the shared inset and none paints the chrome.
for file in "${panels[@]}"; do
  path="$shared/$file"
  hits=$(grep -n -E 'Button\("(关闭|收起|完成)"\)' "$path" || true)
  if [ -n "$hits" ]; then
    printf '%s: %s\n' "$file" "$hits" >&2
    fail "$file carries a close or commit button; the foot owns it"
  fi
  if grep -q 'showsHeader' "$path"; then
    fail "$file has an optional header; the host owns the head"
  fi
  if ! grep -q '\.editorPanel()' "$path"; then
    fail "$file does not use editorPanel()"
  fi
  if grep -q 'background(MobileStyle.chrome)' "$path"; then
    fail "$file paints its own chrome; EditorPanelSurface owns it"
  fi
done

# 4. The hosts share the surface instead of re-creating it.
for file in "$shared/AdaptiveWorkspace.swift" "$ios/PhotoCraftIOSDemo.swift"; do
  if ! grep -q 'EditorPanelSurface' "$file"; then
    fail "$(basename "$file") does not host panels through EditorPanelSurface"
  fi
done

if [ "$failed" -ne 0 ]; then
  exit 1
fi
echo "panel-audit: shared panel surface OK"
