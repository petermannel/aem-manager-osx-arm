//
//  AppDelegate.swift
//  aem-manager-osx
//
//  Created by Peter Mannel-Wiedemann on 27.11.15.
//
//

import Cocoa

@main
class AppDelegate: NSObject, NSApplicationDelegate {

    private var controller: AppController?

    func applicationDidFinishLaunching(_ aNotification: Notification) {
        guard let url = AEMInstance.defaultStorageURL else {
            fatalError("No Documents folder")
        }
        let controller = AppController(store: InstanceStore(fileURL: url))
        self.controller = controller
        controller.showMainWindow()
        controller.checkForNewVersion(userInitiated: false)
    }

    /// The menu bar items keep working when the window is closed.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { controller?.showMainWindow() }
        return true
    }

    @IBAction func checkVersionUpdate(_ sender: Any?) {
        controller?.checkForNewVersion(userInitiated: true)
    }

    @IBAction func showHelp(_ sender: Any?) {
        controller?.showHelp()
    }
}
