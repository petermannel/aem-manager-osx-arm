//
//  StatusBarItem.swift
//  aem-manager-osx
//
//  Created by mceruti on 26.11.18.
//  Copyright © 2015-18 Peter Mannel-Wiedemann.
//  Additional Fixes and Tweaks by Matteo Ceruti
//  All rights reserved.
//

import Foundation
import Cocoa

// The aem instance's Status Bar Item
@MainActor
final class StatusBarItem {
    
    internal let statusBarItem:NSStatusItem!
    internal let instance: AEMInstance!
    internal let menu: StatusBarInstanceMenu!
    
    init(target: ViewController!, instance: AEMInstance){
        self.instance = instance;
        statusBarItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusBarItem.button?.image = InstanceIcons.getIcon(instance: instance)
        menu = StatusBarInstanceMenu(target:target, instance: {instance})
        statusBarItem.menu = self.menu
    }
    
    // remove this item from the system's status menubar
    func removeFromStatusBar(){
        NSStatusBar.system.removeStatusItem(self.statusBarItem)
    }
    
    func updateStatus(){
        menu.updateStatus()
        statusBarItem.button?.image = InstanceIcons.getIcon(instance: instance)
    }
    
    
    
}
