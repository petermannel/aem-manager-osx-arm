//
//  InstanceMenu.swift
//  aem-manager-osx
//
//  Created by mceruti on 27.11.18.
//  Copyright © 2018 Peter Mannel-Wiedemann.
//  Fixes and additional Tweaks by Matteo Ceruti.
//  All rights reserved.
//

import Foundation
import Cocoa


@MainActor
protocol InstanceMenuDelegate {
    
    func deleteInstance(_ instance: AEMInstanceSupplier)
    func newInstance()
    func editInstance(_ instance: AEMInstanceSupplier)
    
    func startInstance(_ instance: AEMInstanceSupplier)
    func stopInstance(_ instance: AEMInstanceSupplier)
    func openAuthor(_ instance: AEMInstanceSupplier)
    
    func openCRX(_ instance: AEMInstanceSupplier)
    func openCRXDE(_ instance: AEMInstanceSupplier)
    func openFelixConsole(_ instance: AEMInstanceSupplier)
    func openInstanceFolder(_ instance: AEMInstanceSupplier)
    func openRequestLog(_ instance: AEMInstanceSupplier)
    func openErrorLog(_ instance: AEMInstanceSupplier)
    
}


// Represents the Instances-Menu. It is also used for the context-menu. Therefore I had to introduce the abstraction AEMInstanceSupplier
// that supplies the AEM-Instance in question to support all those cases.
// The status-bar item's menus inherit from this class. See StatusBarInstanceMenu below
@MainActor
class InstanceMenu : NSMenu {
    internal let instance: AEMInstanceSupplier
    internal let target: InstanceMenuDelegate!
    
    init(target: InstanceMenuDelegate!, instance: @escaping AEMInstanceSupplier){
        
        self.instance = instance
        self.target = target
        
        super.init(title: "Instances")
        
        autoenablesItems = true
        
        addItems()
    }
    
    fileprivate func addItems(){
        addNewInstanceItem()
        addEditInstanceItem()
        addDeleteItem()
        
        addItem(NSMenuItem.separator())
        
        addStandardMenuItems()
    }
    
    fileprivate func addStandardMenuItems() {
        addItem(InstanceMenuItem(t: "Start Instance", kind: .start, a: {self.target.startInstance(self.instance)}, k: "",self.instance))
        
        addItem(InstanceMenuItem(t: "Stop Instance", kind: .stop, a: {self.target.stopInstance(self.instance)}, k: "",self.instance))
        
        addItem(NSMenuItem.separator())
        
        addItem(InstanceMenuItem(t: "Open Author/Publish", a: {self.target.openAuthor(self.instance)}, k: "",self.instance))
        
        addItem(InstanceMenuItem(t: "Open CRX", a: {self.target.openCRX(self.instance)}, k: "",self.instance))
        
        addItem(InstanceMenuItem(t: "Open CRXDE Lite", a: {self.target.openCRXDE(self.instance)}, k: "",self.instance))
        
        addItem(InstanceMenuItem(t: "Open Felix Console", a: {self.target.openFelixConsole(self.instance)}, k: "",self.instance))
        
        addItem(NSMenuItem.separator())
        
        addItem(InstanceMenuItem(t: "Open in \"Finder\"", a: {self.target.openInstanceFolder(self.instance)}, k: "",self.instance))
        
        addItem(NSMenuItem.separator())
        
        addItem(InstanceMenuItem(t: "Error Log", a: {self.target.openErrorLog(self.instance)}, k: "", self.instance))
        
        addItem(InstanceMenuItem(t: "Request Log", a: {self.target.openRequestLog(self.instance)}, k: "",self.instance))
    }
    
    fileprivate func addEditInstanceItem() {
        addItem(InstanceMenuItem(t: "Edit", a: {self.target.editInstance(self.instance)}, k: "", self.instance))
    }
    
    fileprivate func addNewInstanceItem() {
        addItem(NewInstanceMenuItem(t: "New", a: {self.target.newInstance()}, k: "n",{nil}))
    }
    
    fileprivate func addDeleteItem(){
        addItem(InstanceMenuItem(t: "Delete", a: {self.target.deleteInstance(self.instance)}, k: String(UnicodeScalar(NSBackspaceCharacter)!),self.instance))
    }

    required init(coder decoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    /// Start makes sense only for an instance that is not up.
    nonisolated static func canStart(_ status: BundleStatus) -> Bool {
        switch status {
        case .notActive, .unknown, .disabled: return true
        case .running, .starting_Stopping: return false
        }
    }
    
    /// Stop makes sense only for an instance that is up or on its way.
    nonisolated static func canStop(_ status: BundleStatus) -> Bool {
        return !canStart(status)
    }
}



@MainActor
class StatusBarInstanceMenu : InstanceMenu {
    
    internal var statusMenuItem:NSMenuItem?
    
    
    override init(target: InstanceMenuDelegate!, instance: @escaping AEMInstanceSupplier){
        super.init(target: target,instance: instance)
    }
    
    fileprivate func addStatusItem() {
        statusMenuItem = NSMenuItem(title: instance()!.name, action: nil, keyEquivalent: "")
        statusMenuItem!.isEnabled = false
        statusMenuItem!.image = InstanceIcons.statusDot(instance()!.status)
        
        addItem(statusMenuItem!)
    }
    
    fileprivate override func addItems() {
        addStatusItem()
        
        addItem(NSMenuItem.separator())
        
        addEditInstanceItem()
        
        addItem(NSMenuItem.separator())
        
        addStandardMenuItems()
    }
    
    
   
    
    func updateStatus(){
        statusMenuItem?.title = getStatusText()
        if let status = instance()?.status {
            statusMenuItem?.image = InstanceIcons.statusDot(status)
        }
    }
    
    func getStatusText() -> String {
        return StatusBarInstanceMenu.getStatusText(instance: self.instance())
    }
    
    static func getStatusText(instance: AEMInstance?) -> String {
        guard let instance = instance else { return "" }
        return "\(instance.name) (\(instance.status.rawValue))"
    }
    
    required init(coder decoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

@MainActor
class NewInstanceMenuItem : InstanceMenuItem {
    
    override func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        return true
    }
}

@MainActor
class InstanceMenuItem : NSMenuItem, NSMenuItemValidation {
    /// Start and Stop are only enabled when the instance's status allows them.
    enum Kind { case start, stop, other }
    
    var actionClosure: @MainActor () -> Void
    internal let instance : AEMInstanceSupplier
    let kind: Kind
    
    init(t: String, kind: Kind = .other, a: @escaping @MainActor () -> Void, k: String, _ instance: @escaping AEMInstanceSupplier ) {
        self.actionClosure = a
        self.instance = instance;
        self.kind = kind
        super.init(title: t, action: #selector(InstanceMenuItem.action(sender:)), keyEquivalent: k)
        self.target = self;
       
    }
    
    required init(coder decoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    @objc func action(sender: InstanceMenuItem) {
        self.actionClosure()
    }
    
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard let instance = instance() else { return false }
        switch kind {
        case .start: return InstanceMenu.canStart(instance.status)
        case .stop: return InstanceMenu.canStop(instance.status)
        case .other: return true
        }
    }
    
   
}

