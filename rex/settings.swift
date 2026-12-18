// Only read and change appearance keys. Never export the Rex preference domain.
import Foundation

typealias Settings = [String: Any]
let themeKey = "Workspace.customThemes"
let darkKey = "Workspace.darkThemeID"
let appearance: Settings = [
    "Workspace.appearance": "dark",
    "Workspace.terminalFontName": "JetBrainsMono Nerd Font Mono",
    "Workspace.terminalFontPointSize": 22.0,
    "Workspace.terminalCellHeightPercent": 0.0,
    "Workspace.terminalUsesDisplayP3": false,
    "Workspace.interfaceStyle": "blendTheme",
    "Workspace.usesPaneGlass": true,
    "Workspace.paneDensity": "comfortable"
]

func rgb(_ r: Int, _ g: Int, _ b: Int) -> Settings {
    ["red": Double(r)/255, "green": Double(g)/255, "blue": Double(b)/255,
     "alpha": 1, "colorSpace": "srgb"]
}

func color(_ hex: String) throws -> Settings {
    guard hex.count == 6, let n = UInt32(hex, radix: 16) else {
        throw CocoaError(.fileReadCorruptFile)
    }
    return rgb(Int(n >> 16), Int(n >> 8 & 255), Int(n & 255))
}

func dracula(_ url: URL) throws -> Settings {
    let source = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? Settings
    guard let ansi = source?["ansi"] as? [String], ansi.count == 16 else {
        throw CocoaError(.fileReadCorruptFile)
    }
    // The remaining 240 colors are the standard xterm cube and grayscale ramp.
    var base: Settings = [:]
    let levels = [0, 95, 135, 175, 215, 255]
    for i in 0..<216 {
        base[String(16+i)] = rgb(levels[i/36], levels[i/6%6], levels[i%6])
    }
    for i in 0..<24 {
        let v = 8 + i*10
        base[String(232+i)] = rgb(v, v, v)
    }
    var palette: Settings = ["ansi": try ansi.map(color), "paletteBase": base,
                             "paletteOverrides": Settings(), "paletteGenerate": false,
                             "paletteHarmonious": false]
    for key in ["foreground", "background", "cursor", "cursorText", "selectionBackground", "selectionForeground"] {
        palette[key] = try color(source?[key] as? String ?? "")
    }
    return palette
}

func changes(_ existing: Settings, palette: Settings) throws -> Settings {
    var updates = appearance
    var themes: [Settings] = []
    if let stored = existing[themeKey] {
        guard let data = stored as? Data,
              let decoded = try JSONSerialization.jsonObject(with: data) as? [Settings],
              decoded.allSatisfy({ $0["id"] is String && $0["palette"] is Settings }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        themes = decoded
    }
    // JSONSerialization can round color components differently on a round trip.
    let storedPalette = try JSONSerialization.jsonObject(
        with: JSONSerialization.data(withJSONObject: palette)) as? NSDictionary
    if let theme = themes.first(where: {
        $0["name"] as? String == "Dracula" && $0["appearance"] as? String == "dark"
        && ($0["palette"] as? NSDictionary == palette as NSDictionary
            || $0["palette"] as? NSDictionary == storedPalette)
    }) {
        updates[darkKey] = theme["id"]
    } else {
        let id = "custom-" + UUID().uuidString
        // Rex's serialized source tag for an imported terminal color palette.
        themes.append(["id": id, "name": "Dracula", "appearance": "dark",
                       "source": ["ghosttyFile": ["fileName": "Dracula"]],
                       "createdAt": Date.timeIntervalSinceReferenceDate, "palette": palette])
        updates[themeKey] = try JSONSerialization.data(withJSONObject: themes)
        updates[darkKey] = id
    }
    return updates.filter { !(($0.value as AnyObject).isEqual(existing[$0.key])) }
}

#if !TEST
func install() throws {
    // Preferences belong to the logged-in user even when HOME is overridden.
    let home = FileManager.default.homeDirectoryForCurrentUser
    guard let account = getpwuid(getuid()),
          home.path == String(cString: account.pointee.pw_dir),
          home.path == ProcessInfo.processInfo.environment["HOME"] else {
        print("  skip: Rex preferences belong to a different home directory")
        return
    }
    let domain = "com.superlogical.rex" as CFString
    let user = kCFPreferencesCurrentUser
    let host = kCFPreferencesAnyHost
    let keys = (Array(appearance.keys) + [themeKey, darkKey]) as CFArray
    let prefs = CFPreferencesCopyMultiple(keys, domain, user, host) as NSDictionary
    guard let existing = prefs as? Settings else { throw CocoaError(.fileReadCorruptFile) }
    let palette = try dracula(URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                              .appendingPathComponent("dracula.json"))
    let updates = try changes(existing, palette: palette)
    if updates.isEmpty { print("  unchanged: Rex appearance"); return }
    guard CommandLine.arguments.dropFirst().elementsEqual(["--apply"]) else {
        print("  [dry] Rex appearance: " + updates.keys.sorted().joined(separator: ", "))
        return
    }
    let dir = home.appendingPathComponent(".dotfiles-backup/rex-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                             attributes: [.posixPermissions: 0o700])
    let backup = dir.appendingPathComponent("appearance.plist")
    let data = try PropertyListSerialization.data(fromPropertyList: existing, format: .binary, options: 0)
    try data.write(to: backup, options: .atomic)
    print("  backup: " + backup.path)
    CFPreferencesSetMultiple(updates as CFDictionary, nil, domain, user, host)
    guard CFPreferencesSynchronize(domain, user, host) else { throw CocoaError(.fileWriteUnknown) }
    print("  updated: Rex appearance (reopen Rex to see changes)")
}

do { try install() } catch {
    fputs("Rex appearance could not be applied: \(error)\n", stderr)
    exit(1)
}
#endif
