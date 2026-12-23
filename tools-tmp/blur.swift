import AppKit

let out = CommandLine.arguments[1]
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let workspace = NSWorkspace.shared
print("macOS \(ProcessInfo.processInfo.operatingSystemVersionString); reduce transparency \(workspace.accessibilityDisplayShouldReduceTransparency); increase contrast \(workspace.accessibilityDisplayShouldIncreaseContrast)")

final class Stripes: NSView {
    override func draw(_ dirty: NSRect) {
        let colors: [NSColor] = [.systemRed, .systemYellow, .systemGreen, .systemBlue, .white]
        for (i, x) in stride(from: 0, to: bounds.width, by: 80).enumerated() {
            colors[i % colors.count].setFill()
            NSRect(x: x, y: 0, width: 80, height: bounds.height).fill()
        }
    }
}

func window(_ frame: NSRect, _ level: Int) -> NSWindow {
    let w = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
    w.isReleasedWhenClosed = false
    w.level = NSWindow.Level(rawValue: level)
    return w
}

let back = window(NSRect(x: 40, y: 60, width: 900, height: 560), 3)
back.contentView = Stripes(frame: NSRect(x: 0, y: 0, width: 900, height: 560))
let front = window(NSRect(x: 90, y: 110, width: 800, height: 460), 4)
front.isOpaque = false
front.backgroundColor = .clear
front.appearance = NSAppearance(named: .darkAqua)
let content = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 460))
content.wantsLayer = true
front.contentView = content
var effects: [(String, NSVisualEffectView)] = []
for (column, state) in [("active", NSVisualEffectView.State.active), ("inactive", .inactive), ("follows", .followsWindowActiveState)].enumerated() {
    for (row, material) in [("ours-29", 29), ("sidebar", NSVisualEffectView.Material.sidebar.rawValue)].enumerated() {
        let view = NSVisualEffectView(frame: NSRect(x: 20 + column * 260, y: 240 - row * 220, width: 240, height: 200))
        view.blendingMode = .behindWindow
        view.material = NSVisualEffectView.Material(rawValue: material.1)!
        view.state = state.1
        content.addSubview(view)
        effects.append(("\(state.0) \(material.0)", view))
    }
}
back.orderFrontRegardless()
front.orderFrontRegardless()

func describe(_ layer: CALayer, _ depth: Int) -> String {
    let fill = layer.backgroundColor.map { "fill \($0.components ?? []) alpha \($0.alpha)" } ?? "no fill"
    let filters = (layer.backgroundFilters ?? []).count + (layer.filters ?? []).count
    var text = String(repeating: "  ", count: depth) + "\(type(of: layer)) hidden \(layer.isHidden) opacity \(layer.opacity) \(fill) filters \(filters)\n"
    for child in layer.sublayers ?? [] { text += describe(child, depth + 1) }
    return text
}

DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
    print("front is key \(front.isKeyWindow)")
    for (name, view) in effects { print("== \(name)"); if let layer = view.layer { print(describe(layer, 0), terminator: "") } }
    let shot = Process()
    shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    shot.arguments = ["-x", out]
    try? shot.run()
    shot.waitUntilExit()
    print("screencapture exit \(shot.terminationStatus)")
    exit(0)
}
app.run()
