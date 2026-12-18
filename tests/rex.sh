#!/usr/bin/env bash
# Test theme merging in memory. No macOS preferences are read or written.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname -s) == Darwin ]] || { echo "Rex appearance checks require macOS."; exit 0; }
{
  cat rex/settings.swift
  cat <<'SWIFT'
let palette = try dracula(URL(fileURLWithPath: "rex/dracula.json"))
let clean = try changes([:], palette: palette)
precondition(clean["Workspace.terminalFontPointSize"] as? Double == 22)
precondition((palette["paletteBase"] as? Settings)?.count == 240)
let second = try changes(clean, palette: palette)
precondition(second.isEmpty)
let other: Settings = ["name": "Dracula", "id": "original", "appearance": "dark", "palette": ["a": 1]]
let before: Settings = [themeKey: try JSONSerialization.data(withJSONObject: [other]),
                        darkKey: "original", "unrelated": "leave alone"]
let result = try changes(before, palette: palette)
let themes = try JSONSerialization.jsonObject(with: result[themeKey] as! Data) as! [Settings]
precondition(themes.count == 2 && (themes[0] as NSDictionary).isEqual(other as NSDictionary))
precondition(result["unrelated"] == nil && result[darkKey] as? String == themes[1]["id"] as? String)
let merged = before.merging(result) { _, new in new }
let again = try changes(merged, palette: palette)
precondition(again.isEmpty)
let invalid = try? changes([themeKey: Data("broken".utf8)], palette: palette)
precondition(invalid == nil)
print("Rex appearance checks passed.")
SWIFT
} | /usr/bin/swift -D TEST -
