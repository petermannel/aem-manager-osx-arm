//
//  StatusBarItem.swift
//  aem-manager-osx
//
//  Created by mceruti on 26.11.18.
//  Copyright © 2015-18 Peter Mannel-Wiedemann.
//  Additional Fixes and Tweaks by Matteo Ceruti
//  All rights reserved.
//

import Cocoa

/// The status bar item of one AEM instance.
@MainActor
final class StatusBarItem {

    let instance: AEMInstance
    private let statusBarItem: NSStatusItem
    private let menu: StatusBarInstanceMenu

    init(target: InstanceMenuDelegate, instance: AEMInstance) {
        self.instance = instance
        statusBarItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusBarItem.button?.image = InstanceIcons.getIcon(instance: instance)
        menu = StatusBarInstanceMenu(target: target, instance: { instance })
        statusBarItem.menu = menu
    }

    /// Removes this item from the system's status bar.
    func removeFromStatusBar() {
        NSStatusBar.system.removeStatusItem(statusBarItem)
    }

    func updateStatus() {
        menu.updateStatus()
        statusBarItem.button?.image = InstanceIcons.getIcon(instance: instance)
    }
}

/// Which status bar items have to be added or removed so that exactly the instances
/// with "show icon" have one.
@MainActor
enum StatusItemSync {
    static func diff(current: Set<String>, wanted: [AEMInstance]) -> (add: [String], remove: [String]) {
        let visible = wanted.filter(\.showIcon).map(\.id)
        let visibleSet = Set(visible)
        let add = visible.filter { !current.contains($0) }
        let remove = current.filter { !visibleSet.contains($0) }.sorted()
        return (add, remove)
    }
}
