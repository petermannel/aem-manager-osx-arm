import AppKit

@MainActor func runIconTests() {
    section("Menu bar: icons, Start/Stop gating, status item sync")

    check(InstanceIcons.statusColor(.running) == .systemGreen, "running -> green")
    check(InstanceIcons.statusColor(.starting_Stopping) == .systemOrange, "starting/stopping -> orange")
    for s: BundleStatus in [.notActive, .unknown, .disabled] {
        check(InstanceIcons.statusColor(s) == .systemGray, "\(s.rawValue) -> gray")
    }

    func instance(icon: String, status: BundleStatus = .notActive, showIcon: Bool = true, id: String? = nil) -> AEMInstance {
        let i = AEMInstance(); i.icon = icon; i.status = status; i.showIcon = showIcon
        if let id { i.id = id }
        return i
    }
    check(InstanceIcons.iconNumber(instance(icon: "Number 3")) == 3, "icon number 3")
    for icon in ["Number 9", "x", ""] {
        check(InstanceIcons.iconNumber(instance(icon: icon)) == 1, "icon '\(icon)' -> 1")
    }

    let image = InstanceIcons.getIcon(instance: instance(icon: "Number 2", status: .running))
    check(image.size == NSSize(width: 24, height: 18), "menu bar icon is 24x18 pt", "\(image.size)")
    check(!image.isTemplate, "menu bar icon is not a template (keeps status color)")
    var rect = NSRect(origin: .zero, size: image.size)
    check(image.cgImage(forProposedRect: &rect, context: nil, hints: nil) != nil, "menu bar icon renders")
    let dot = InstanceIcons.statusDot(.starting_Stopping)
    var dotRect = NSRect(origin: .zero, size: dot.size)
    check(dot.size == NSSize(width: 10, height: 10) && dot.cgImage(forProposedRect: &dotRect, context: nil, hints: nil) != nil,
          "status dot is 10x10 pt and renders")

    // Start/Stop gating
    for (s, start, stop) in [(BundleStatus.notActive, true, false), (.unknown, true, false), (.disabled, true, false),
                             (.running, false, true), (.starting_Stopping, false, true)] {
        check(InstanceMenu.canStart(s) == start && InstanceMenu.canStop(s) == stop, "Start/Stop for \(s.rawValue)")
    }
    let running = instance(icon: "Number 1", status: .running)
    let startItem = InstanceMenuItem(t: "Start Instance", kind: .start, a: {}, k: "", { running })
    let stopItem = InstanceMenuItem(t: "Stop Instance", kind: .stop, a: {}, k: "", { running })
    let otherItem = InstanceMenuItem(t: "Open CRX", a: {}, k: "", { running })
    check(!startItem.validateMenuItem(startItem) && stopItem.validateMenuItem(stopItem) && otherItem.validateMenuItem(otherItem),
          "menu: Start disabled and Stop enabled while running")
    running.status = .notActive
    check(startItem.validateMenuItem(startItem) && !stopItem.validateMenuItem(stopItem), "menu: Start enabled and Stop disabled when not active")
    let none = InstanceMenuItem(t: "Start Instance", kind: .start, a: {}, k: "", { nil })
    check(!none.validateMenuItem(none), "menu: nothing selected -> disabled")

    // Status item sync
    let a = instance(icon: "Number 1", id: "a"), b = instance(icon: "Number 2", id: "b")
    let hiddenB = instance(icon: "Number 2", showIcon: false, id: "b")
    var d = StatusItemSync.diff(current: [], wanted: [a, b])
    check(d.add == ["a", "b"] && d.remove.isEmpty, "sync: add both, in order")
    d = StatusItemSync.diff(current: ["a", "b"], wanted: [a])
    check(d.add.isEmpty && d.remove == ["b"], "sync: remove instance that is gone")
    d = StatusItemSync.diff(current: ["a"], wanted: [a, hiddenB])
    check(d.add.isEmpty && d.remove.isEmpty, "sync: hidden instance is not added")
    d = StatusItemSync.diff(current: ["a", "b"], wanted: [a, hiddenB])
    check(d.add.isEmpty && d.remove == ["b"], "sync: icon switched off -> removed")
    d = StatusItemSync.diff(current: ["b"], wanted: [b, a])
    check(d.add == ["a"] && d.remove.isEmpty, "sync: only the missing one is added")
}

@MainActor func runOpenTargetTests() {
    section("List: context menu titles")
    check(OpenTarget.finder.menuTitle == "Show in Finder", "Finder entry reads 'Show in Finder'", OpenTarget.finder.menuTitle)
    check(OpenTarget.crx.menuTitle == "Open CRX" && OpenTarget.errorLog.menuTitle == "Open Error Log", "other entries start with 'Open'")
}

/// AppKit may run an image's drawing handler on any thread; that must not trap.
@MainActor func runOffMainDrawingTests() async {
    section("Menu bar: icons can be drawn off the main thread")
    let i = AEMInstance(); i.icon = "Number 4"; i.status = .running
    let icon = InstanceIcons.getIcon(instance: i)
    let dot = InstanceIcons.statusDot(.starting_Stopping)
    let images = UncheckedImages(icon: icon, dot: dot)
    let rendered = await Task.detached {
        var r1 = NSRect(origin: .zero, size: images.icon.size)
        var r2 = NSRect(origin: .zero, size: images.dot.size)
        return pthread_main_np() == 0
            && images.icon.cgImage(forProposedRect: &r1, context: nil, hints: nil) != nil
            && images.dot.cgImage(forProposedRect: &r2, context: nil, hints: nil) != nil
    }.value
    check(rendered, "icon and status dot render on a background thread")
}

struct UncheckedImages: @unchecked Sendable { let icon: NSImage; let dot: NSImage }
