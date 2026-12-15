//
//  InstanceIcon.swift
//  aem-manager-osx
//
//  Created by mceruti on 27.11.18.
//  Copyright © 2018 Matteo Ceruti. All rights reserved.
//

import Cocoa

@MainActor
enum InstanceIcons {

    static func getIcon(instance: AEMInstance) -> NSImage? {
        let number = instance.icon.last.map(String.init) ?? "1"
        return makeIcon(background: backgroundImage(instance: instance), overlay: number)
    }

    static func makeIcon(background: String, overlay: String) -> NSImage? {
        guard let bg = NSImage(named: background) else { return nil }
        guard let num = NSImage(named: overlay) else { return bg }

        let size = bg.size
        return NSImage(size: size, flipped: false) { rect in
            bg.draw(in: rect)
            num.draw(in: rect)
            return true
        }
    }

    static func backgroundImage(instance: AEMInstance) -> String {
        switch instance.status {
        case .running: return "running"
        case .disabled: return "disabled"
        case .starting_Stopping: return "starting"
        default: return "unknown"
        }
    }
}
