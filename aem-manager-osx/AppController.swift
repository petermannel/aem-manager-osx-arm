//
//  AppController.swift
//  aem-manager-osx
//
//  Owns the main window, the editors, the status bar items and the status timer, and carries
//  out every instance action (menus, toolbar, list).
//

import Cocoa
import Combine
import SwiftUI
import os.log

@MainActor
final class AppController: NSObject, ObservableObject, InstanceMenuDelegate {

    let store: InstanceStore
    @Published var selectedID: String?

    private var mainWindow: NSWindow?
    private var editors = [String: EditorWindowController]()   // key: instance id, "" for a new instance
    private var statusItems = [String: StatusBarItem]()
    private var subscriptions = Set<AnyCancellable>()
    private var timer: Timer?
    /// A menu toolbar item has no action, so toolbar validation skips it; enabled by hand.
    private weak var openToolbarItem: NSMenuToolbarItem?

    init(store: InstanceStore) {
        self.store = store
        super.init()
        store.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.storeDidChange() }
            }
            .store(in: &subscriptions)
        syncStatusItems()
        installInstancesMenu()
        timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.store.pollStatus() }
        }
        store.pollStatus()
    }

    private var selectedInstance: AEMInstance? {
        selectedID.flatMap { store.instance(id: $0) }
    }

    // MARK: store changes

    private func storeDidChange() {
        if let id = selectedID, store.instance(id: id) == nil {
            selectedID = nil
        }
        syncStatusItems()
        refreshToolbar()
        reportSaveError()
    }

    /// Tells the user when the instance list could not be written.
    private func reportSaveError() {
        guard let message = store.saveError else { return }
        store.clearSaveError()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Instances could not be saved"
        alert.informativeText = message
        if let window = mainWindow, window.isVisible {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }

    /// Enables the toolbar items for the current selection and status.
    func refreshToolbar() {
        mainWindow?.toolbar?.validateVisibleItems()
        openToolbarItem?.isEnabled = selectedInstance != nil
    }

    private func syncStatusItems() {
        let diff = StatusItemSync.diff(current: Set(statusItems.keys), wanted: store.instances)
        for id in diff.remove {
            statusItems.removeValue(forKey: id)?.removeFromStatusBar()
        }
        for id in diff.add {
            if let instance = store.instance(id: id) {
                statusItems[id] = StatusBarItem(target: self, instance: instance)
            }
        }
        statusItems.values.forEach { $0.updateStatus() }
    }

    // MARK: windows

    func showMainWindow() {
        if mainWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 420),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
            window.title = "AEM Manager"
            window.isReleasedWhenClosed = false
            window.setFrameAutosaveName("AEMManagerMainWindow")
            window.contentViewController = NSHostingController(rootView: MainContent(controller: self))
            window.setContentSize(NSSize(width: 720, height: 420))
            let toolbar = NSToolbar(identifier: "MainToolbar")
            toolbar.delegate = self
            toolbar.displayMode = .iconOnly
            window.toolbar = toolbar
            if #available(macOS 11.0, *) { window.toolbarStyle = .unified }
            window.center()
            mainWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        mainWindow?.makeKeyAndOrderFront(nil)
        reportUnreadableInstanceFile()
    }

    private func showEditor(for draft: InstanceDraft) {
        let key = draft.id ?? ""
        if let open = editors[key] {
            open.showWindow(nil)
            open.window?.makeKeyAndOrderFront(nil)
            return
        }
        let editor = EditorWindowController(
            draft: draft,
            onSave: { [weak self] saved in self?.store.upsert(saved) },
            onClose: { [weak self] in self?.editors[key] = nil })
        editors[key] = editor
        NSApp.activate(ignoringOtherApps: true)
        editor.showWindow(nil)
    }

    /// Tells the user once that the instance file could not be read and where the original is kept.
    private func reportUnreadableInstanceFile() {
        guard let backup = AEMInstance.unreadableFileBackup else { return }
        AEMInstance.unreadableFileBackup = nil
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Saved instances could not be read"
        alert.informativeText = "The instance file was kept as \(backup.path). The instance list starts empty."
        if let window = mainWindow {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }

    private func notifyNoInstanceSelected() {
        let alert = NSAlert()
        alert.messageText = "No instance selected"
        alert.informativeText = "Select an instance in the list first."
        alert.runModal()
    }

    /// Adds the "Instances" menu to the main menu, acting on the selected instance.
    private func installInstancesMenu() {
        guard let mainMenu = NSApp.mainMenu else { return }
        let item = NSMenuItem(title: "Instances", action: nil, keyEquivalent: "")
        item.submenu = InstanceMenu(target: self, instance: { [weak self] in self?.selectedInstance })
        mainMenu.insertItem(item, at: min(1, mainMenu.numberOfItems))
    }

    // MARK: version check and help

    func checkForNewVersion(userInitiated: Bool) {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        let url = URL(string: "https://api.github.com/repos/wcm-io-devops/aem-manager-osx/releases/latest")!
        Task { [weak self] in
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  var tagName = json["tag_name"] as? String else {
                os_log("Can not fetch latest version", type: .error)
                if userInitiated { self?.showAlert("Could not check for a new version", "GitHub could not be reached.") }
                return
            }
            if tagName.hasPrefix("v") { tagName.removeFirst() }
            if version.versionToInt().lexicographicallyPrecedes(tagName.versionToInt()) {
                self?.showAlert("A new version is available",
                                "Version \(tagName) is available on GitHub (you have \(version)).")
            } else if userInitiated {
                self?.showAlert("AEM Manager is up to date", "Version \(version) is the latest version.")
            }
        }
    }

    func showHelp() {
        if let url = URL(string: "https://experienceleague.adobe.com/en/docs/experience-manager-65/content/implementing/deploying/deploying/custom-standalone-install") {
            NSWorkspace.shared.open(url)
        }
    }

    private func showAlert(_ message: String, _ info: String) {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = info
        alert.runModal()
    }

    // MARK: InstanceMenuDelegate

    func newInstance() {
        showEditor(for: InstanceDraft.newInstance())
    }

    func editInstance(_ instance: AEMInstanceSupplier) {
        guard let instance = instance() else { return notifyNoInstanceSelected() }
        showEditor(for: InstanceDraft(instance))
    }

    func deleteInstance(_ instance: AEMInstanceSupplier) {
        guard let instance = instance() else { return notifyNoInstanceSelected() }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Delete \"\(instance.name)\"?"
        alert.informativeText = store.isProcessRunning(id: instance.id)
            ? "The instance is running and will be stopped. This cannot be undone."
            : "This cannot be undone."
        let delete = alert.addButton(withTitle: "Delete")
        if #available(macOS 11.0, *) { delete.hasDestructiveAction = true }
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        editors[instance.id]?.close()
        store.delete(id: instance.id)
    }

    func startInstance(_ instance: AEMInstanceSupplier) {
        guard let instance = instance() else { return notifyNoInstanceSelected() }
        if let error = AemActions.startInstance(instance) {
            os_log("Start failed: %{public}@", type: .error, error)
        }
        store.statusDidChange()
    }

    func stopInstance(_ instance: AEMInstanceSupplier) {
        guard let instance = instance() else { return notifyNoInstanceSelected() }
        AemActions.stopInstance(instance)
        store.statusDidChange()
    }

    func openAuthor(_ instance: AEMInstanceSupplier) { open(.authorPublish, instance()) }
    func openCRX(_ instance: AEMInstanceSupplier) { open(.crx, instance()) }
    func openCRXDE(_ instance: AEMInstanceSupplier) { open(.crxde, instance()) }
    func openFelixConsole(_ instance: AEMInstanceSupplier) { open(.felixConsole, instance()) }
    func openInstanceFolder(_ instance: AEMInstanceSupplier) { open(.finder, instance()) }
    func openErrorLog(_ instance: AEMInstanceSupplier) { open(.errorLog, instance()) }
    func openRequestLog(_ instance: AEMInstanceSupplier) { open(.requestLog, instance()) }

    func open(_ target: OpenTarget, _ instance: AEMInstance?) {
        guard let instance else { return notifyNoInstanceSelected() }
        let base = AEMInstance.getUrlWithContextPath(instance)
        func openURL(_ string: String) {
            if let url = URL(string: string) { NSWorkspace.shared.open(url) }
        }
        func openLog(_ name: String) {
            let url = AEMInstance.getLogBaseFolder(instance).appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: url.path) { NSWorkspace.shared.open(url) }
        }
        switch target {
        case .authorPublish: openURL(base)
        case .crx: openURL(base + "/crx/explorer/")
        case .crxde:
            AemActions.enableDavex(instance)
            openURL(base + "/crx/de/")
        case .felixConsole: openURL(base + "/system/console")
        case .finder: NSWorkspace.shared.selectFile(instance.path, inFileViewerRootedAtPath: "")
        case .errorLog: openLog("error.log")
        case .requestLog: openLog("request.log")
        }
    }

    /// Actions for the list, which works with instance ids.
    fileprivate var listActions: InstanceListActions {
        InstanceListActions(
            add: { [weak self] in self?.newInstance() },
            edit: { [weak self] id in self?.editInstance { self?.store.instance(id: id) } },
            delete: { [weak self] id in self?.deleteInstance { self?.store.instance(id: id) } },
            start: { [weak self] id in self?.startInstance { self?.store.instance(id: id) } },
            stop: { [weak self] id in self?.stopInstance { self?.store.instance(id: id) } },
            open: { [weak self] target, id in self?.open(target, self?.store.instance(id: id)) })
    }
}

// MARK: - main window content

/// Bridges the controller's selection into the list.
private struct MainContent: View {
    @ObservedObject var controller: AppController

    var body: some View {
        InstanceListView(store: controller.store,
                         selection: $controller.selectedID,
                         actions: controller.listActions)
            .onChange(of: controller.selectedID) { _ in
                controller.refreshToolbar()
            }
    }
}

// MARK: - toolbar

private extension NSToolbarItem.Identifier {
    static let newInstance = NSToolbarItem.Identifier("new")
    static let editInstance = NSToolbarItem.Identifier("edit")
    static let deleteInstance = NSToolbarItem.Identifier("delete")
    static let startInstance = NSToolbarItem.Identifier("start")
    static let stopInstance = NSToolbarItem.Identifier("stop")
    static let openInstance = NSToolbarItem.Identifier("open")
}

extension AppController: NSToolbarDelegate, NSToolbarItemValidation {

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.newInstance, .editInstance, .deleteInstance, .space, .startInstance, .stopInstance, .flexibleSpace, .openInstance]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        func button(_ label: String, _ symbol: String, _ action: Selector) -> NSToolbarItem {
            let item = NSToolbarItem(itemIdentifier: id)
            item.label = label
            item.paletteLabel = label
            item.toolTip = label
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
            item.target = self
            item.action = action
            if #available(macOS 11.0, *) { item.isBordered = true }
            return item
        }
        switch id {
        case .newInstance: return button("New", "plus", #selector(toolbarNew))
        case .editInstance: return button("Edit", "pencil", #selector(toolbarEdit))
        case .deleteInstance: return button("Delete", "trash", #selector(toolbarDelete))
        case .startInstance: return button("Start", "play.fill", #selector(toolbarStart))
        case .stopInstance: return button("Stop", "stop.fill", #selector(toolbarStop))
        case .openInstance:
            let item = NSMenuToolbarItem(itemIdentifier: id)
            item.label = "Open"
            item.paletteLabel = "Open"
            item.toolTip = "Open"
            item.image = NSImage(systemSymbolName: "arrow.up.forward.app", accessibilityDescription: "Open")
            item.showsIndicator = true
            let menu = NSMenu()
            for target in OpenTarget.allCases {
                let entry = NSMenuItem(title: target.title, action: #selector(toolbarOpen(_:)), keyEquivalent: "")
                entry.target = self
                entry.representedObject = target.title
                menu.addItem(entry)
            }
            item.menu = menu
            item.target = self
            item.autovalidates = false
            item.isEnabled = selectedInstance != nil
            openToolbarItem = item
            return item
        default: return nil
        }
    }

    func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
        let instance = selectedInstance
        switch item.itemIdentifier {
        case .newInstance: return true
        case .startInstance: return instance.map { InstanceMenu.canStart($0.status) } ?? false
        case .stopInstance: return instance.map { InstanceMenu.canStop($0.status) } ?? false
        default: return instance != nil
        }
    }

    @objc private func toolbarNew() { newInstance() }
    @objc private func toolbarEdit() { editInstance { [weak self] in self?.selectedInstance } }
    @objc private func toolbarDelete() { deleteInstance { [weak self] in self?.selectedInstance } }
    @objc private func toolbarStart() { startInstance { [weak self] in self?.selectedInstance } }
    @objc private func toolbarStop() { stopInstance { [weak self] in self?.selectedInstance } }
    @objc private func toolbarOpen(_ sender: NSMenuItem) {
        guard let title = sender.representedObject as? String,
              let target = OpenTarget.allCases.first(where: { $0.title == title }) else { return }
        open(target, selectedInstance)
    }
}

extension String {
    func versionToInt() -> [Int] {
        return self.components(separatedBy: ".").map { Int($0) ?? 0 }
    }
}
