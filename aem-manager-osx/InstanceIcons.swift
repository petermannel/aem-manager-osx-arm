//
//  InstanceIcons.swift
//  aem-manager-osx
//
//  Created by mceruti on 27.11.18.
//  Copyright © 2018 Matteo Ceruti. All rights reserved.
//
//  Menu bar icons are drawn from an SF Symbol: sharp on every display, and the cube follows
//  the menu bar's light or dark appearance. A dot shows the status, a digit the instance number.
//

import Cocoa

@MainActor
enum InstanceIcons {

    nonisolated static let menuBarIconSize = NSSize(width: 24, height: 18)
    nonisolated static let statusDotSize = NSSize(width: 10, height: 10)

    nonisolated static func statusColor(_ status: BundleStatus) -> NSColor {
        switch status {
        case .running: return .systemGreen
        case .starting_Stopping: return .systemOrange
        case .notActive, .unknown, .disabled: return .systemGray
        }
    }

    /// "Number N" (1…8) → N, anything else → 1
    static func iconNumber(_ instance: AEMInstance) -> Int {
        return InstanceDraft.iconNumber(fromIconName: instance.icon)
    }

    static func getIcon(instance: AEMInstance) -> NSImage {
        let image = menuBarIcon(status: instance.status, number: iconNumber(instance))
        image.accessibilityDescription = "\(instance.name): \(instance.status.rawValue)"
        return image
    }

    /// Built from plain values only: AppKit may call the drawing handler on any thread.
    nonisolated static func menuBarIcon(status: BundleStatus, number iconNumber: Int) -> NSImage {
        let color = statusColor(status)
        let number = String(iconNumber)
        let cube = NSImage(systemSymbolName: "cube.fill", accessibilityDescription: nil)
            ?? NSImage(systemSymbolName: "cube", accessibilityDescription: nil)

        let image = NSImage(size: menuBarIconSize, flipped: false) { rect in
            // Resolved at draw time, so the cube follows the menu bar appearance.
            let symbolConfig = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
            if let cube = cube?.withSymbolConfiguration(symbolConfig) {
                let tinted = tint(cube, with: .labelColor)
                let size = tinted.size
                tinted.draw(in: NSRect(x: 1, y: (rect.height - size.height) / 2, width: size.width, height: size.height))
            }

            // status dot, bottom right, with a ring so it stands out on the cube
            let dot = NSRect(x: rect.maxX - 9, y: 1, width: 7, height: 7)
            NSColor.windowBackgroundColor.setFill()
            NSBezierPath(ovalIn: dot.insetBy(dx: -1, dy: -1)).fill()
            color.setFill()
            NSBezierPath(ovalIn: dot).fill()

            // instance number, top right
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.boldSystemFont(ofSize: 8),
                .foregroundColor: NSColor.labelColor,
            ]
            let text = NSAttributedString(string: number, attributes: attributes)
            let textSize = text.size()
            text.draw(at: NSPoint(x: rect.maxX - textSize.width - 1, y: rect.maxY - textSize.height))
            return true
        }
        image.isTemplate = false
        return image
    }

    /// A filled circle in the status color, for menu and list rows.
    nonisolated static func statusDot(_ status: BundleStatus) -> NSImage {
        let color = statusColor(status)
        let image = NSImage(size: statusDotSize, flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1)).fill()
            return true
        }
        image.accessibilityDescription = status.rawValue
        return image
    }

    /// Draws a template symbol in the given color.
    nonisolated private static func tint(_ symbol: NSImage, with color: NSColor) -> NSImage {
        let size = symbol.size
        return NSImage(size: size, flipped: false) { rect in
            symbol.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }
}
