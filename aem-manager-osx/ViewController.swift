//
//  ViewController.swift
//  aem-manager-osx
//
//  Created by Peter Mannel-Wiedemann on 27.11.15.
//
//

import Cocoa

import os.log

class ViewController: NSViewController, InstanceMenuDelegate {
  
    
    // MARK: properties
    @IBOutlet weak var table: NSTableView!
    
    
    var instances = AEMInstance.loadAEMInstances()
    weak var selectedInstance: AEMInstance?
    
    var guiarray:[NSWindowController] = []
    var statusBarItems: [StatusBarItem] = []
    
    var timer: Timer?
    
    override func viewDidAppear() {
        super.viewDidAppear()
        reportUnreadableInstanceFile()
        checkVersion()
        
        if timer == nil {
            timer = Timer.scheduledTimer(timeInterval: 4.0, target: self, selector: #selector(ViewController.checkStatus), userInfo: nil, repeats: true)
        }
    }
    
    @objc func checkStatus(){
        for instance in instances {
            AemActions.checkBundleState(instance) { [weak self] in
                self?.refreshStatus()
            }
        }
    }
    
    /// Shows the current status in the table and the status bar items.
    func refreshStatus(){
        table.reloadData()
        statusBarItems.forEach { $0.updateStatus() }
    }
    
    /// Tells the user once that the instance file could not be read and where the original is kept.
    func reportUnreadableInstanceFile() {
        guard let backup = AEMInstance.unreadableFileBackup else { return }
        AEMInstance.unreadableFileBackup = nil
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Saved instances could not be read"
        alert.informativeText = "The instance file was kept as \(backup.path). The instance list starts empty."
        if let window = view.window {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }
    
    @IBAction func checkVersionUpdate(_ sender: NSMenuItem){
        checkVersion()
    }
    
    func checkVersion(){
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        
        let url = URL(string: "https://api.github.com/repos/wcm-io-devops/aem-manager-osx/releases/latest")!
        
        Task { [weak self] in
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  var tagName = json["tag_name"] as? String else {
                os_log("Can not fetch latest version", type: .error)
                return
            }
            if tagName.hasPrefix("v") {
                tagName.removeFirst()
            }
            os_log("Version: %@ --- Tagname: %@", type: .info, version, tagName)
            
            if version.versionToInt().lexicographicallyPrecedes(tagName.versionToInt()) {
                self?.performSegue(withIdentifier: "versionInfo", sender: self)
            }
        }
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        table.dataSource = self
        table.delegate = self
        
        NotificationCenter.default.addObserver(self, selector: #selector(ViewController.reloadTableData(_:)), name: NSNotification.Name(rawValue: "reload"), object: nil)
        
        
        let mm = NSMenuItem(title: "Instances", action: nil, keyEquivalent: "")

        NSApp.mainMenu?.insertItem(mm, at: 1)
        NSApp.mainMenu?.setSubmenu(InstanceMenu(target:self,instance:{self.selectedInstance}), for: mm)
   
        
        initStatusBarItems()
    }
    
    func initStatusBarItems(){
        
        statusBarItems.forEach {
            item in item.removeFromStatusBar()
        }
        statusBarItems.removeAll()
        
        for instance in instances{
            if instance.showIcon {
                statusBarItems.append(StatusBarItem(target: self, instance: instance))
            }
        }
        
        
    }
    
    override var representedObject: Any? {
        didSet {
            // Update the view, if already loaded.
        }
    }
    
    @IBAction func editInstance(_ sender: NSMenuItem) {
        editInstance({selectedInstance})
    }
    
    func editInstance(_ instance: AEMInstanceSupplier) {
        
        if let instance = instance() {
            
            // open preferences dialog with instance
            if let winCrtl = storyboard!.instantiateController(withIdentifier: "aemInstanceGUI") as? NSWindowController {
                if let aemInstanceGui = winCrtl.contentViewController as? AemInstanceController{
                    // add data
                    aemInstanceGui.aeminstance = instance
                    aemInstanceGui.instances = instances
                    os_log("Edit Instance with name : %@ and id: %@",type:.info,aemInstanceGui.aeminstance!.name, aemInstanceGui.aeminstance!.id)
                }
                winCrtl.showWindow(self)
                guiarray.append(winCrtl)
            }
        }
        else {
            notifyNoInstanceSelected()
        }
        
    }
    
    @IBAction func doubleClickInstance(_ sender: NSObject) {
        if table.selectedRow >= 0 {
            editInstance({selectedInstance})
        }
    }
    
    func openContextMenu() -> NSMenu? {
        if(selectedInstance != nil) {
            return InstanceMenu(target: self, instance: { self.selectedInstance })
        }
        return nil
    }
    
    func newInstance() {
        
        // open new preferences dialog
        if let winCrtl = storyboard!.instantiateController(withIdentifier: "aemInstanceGUI") as? NSWindowController {
            
            if let aemInstanceGui = winCrtl.contentViewController as? AemInstanceController{
                // add data
                aemInstanceGui.aeminstance = AEMInstance()
                aemInstanceGui.instances = instances
                
                os_log("New Instance with id: %@",type:.info, aemInstanceGui.aeminstance!.id)
            }
            winCrtl.showWindow(self)
            guiarray.append(winCrtl)
        }
        
    }
    
    func deleteInstance(_ instance: AEMInstanceSupplier) {
        
        if let instance = instance() {
        
            if instances.contains(instance){
                instances.removeAll { $0 == instance }
                
                AEMInstance.save(instances)
                
                NotificationCenter.default.post(name: Notification.Name(rawValue: "reload"), object: nil)
                
            }
        }
        else {
            notifyNoInstanceSelected()
        }
        
    }
    
    func notifyNoInstanceSelected(){
        performSegue(withIdentifier: "noInstance", sender: self)
    }
    
    func startInstance(_ instance: AEMInstanceSupplier) {
        
        if let instance = instance() {
            AemActions.startInstance(instance)
            refreshStatus()
        } else {
            notifyNoInstanceSelected()
        }
 
    }
    
    
    func stopInstance(_ instance: AEMInstanceSupplier) {
        if let instance = instance() {
            AemActions.stopInstance(instance)
            refreshStatus()
        }
        else {
            notifyNoInstanceSelected()
        }
    }

    
    func openAuthor(_ instance: AEMInstanceSupplier) {
        if let instance = instance() {
            if let url = URL(string: AEMInstance.getUrlWithContextPath(instance)){
                NSWorkspace.shared.open(url)
            }
        }
        else {
            notifyNoInstanceSelected()
        }
    }

    
    func openCRX(_ instance: AEMInstanceSupplier) {
        
        if let instance = instance() {
            openFuncCRX(instance)
        }
         else {
            notifyNoInstanceSelected()
        }
        
    }

    
    func openFuncCRX(_ instance: AEMInstance){
        let url = AEMInstance.getUrlWithContextPath(instance) + "/crx/explorer/"
        if let openUrl = URL(string:url){
            NSWorkspace.shared.open(openUrl)
        }
    }
    
    @IBAction func showHelp(_ sender: NSMenuItem) {
        
        let url = "https://experienceleague.adobe.com/en/docs/experience-manager-65/content/implementing/deploying/deploying/custom-standalone-install"
        if let openUrl = URL(string:url){
            NSWorkspace.shared.open(openUrl)
        }
    }
    
    
    func openCRXDE(_ instance: AEMInstanceSupplier) {
        if let instance = instance() {
            openCRXDEFunc(instance)
        }
        else {
            notifyNoInstanceSelected()
        }
    }
    
    func openInstanceFolder(_ instance: AEMInstanceSupplier) {
        if let instance = instance() {
            openInstanceFolderFunc(instance)
        }
        else {
            notifyNoInstanceSelected()
        }
    }
    
    func openInstanceFolderFunc(_ instance: AEMInstance){
        NSWorkspace.shared.selectFile(instance.path, inFileViewerRootedAtPath: "")
        
    }
    
    
    func openCRXDEFunc(_ instance : AEMInstance) {
        let url = AEMInstance.getUrlWithContextPath(instance) + "/crx/de/"
        
        // enable davex
        AemActions.enableDavex(instance)
        
        if let openUrl = URL(string: url){
            NSWorkspace.shared.open(openUrl)
        }
    }
    
    
    func openFelixConsole(_ instance: AEMInstanceSupplier) {
        if let instance = instance() {
            openFelixConsoleFunc(instance)
        }
        else {
            notifyNoInstanceSelected()
        }
    }
    
    func openFelixConsoleFunc(_ instance: AEMInstance){
        let url = AEMInstance.getUrlWithContextPath(instance) + "/system/console"
        if let openUrl = URL(string: url){
            NSWorkspace.shared.open(openUrl)
        }
    }
    
 
    
    func openErrorLog(_ instance: AEMInstanceSupplier) {
        if let instance = instance() {
            openErrorLogFunc(instance)
        }
        else {
            notifyNoInstanceSelected()
        }
    }
    
    func openErrorLogFunc(_ instance: AEMInstance){
        openLogFile(instance, log: "error.log")
    }
    
    func openLogFile(_ instance:AEMInstance, log: String){
        let url = AEMInstance.getLogBaseFolder(instance).appendingPathComponent(log)
        
        if FileManager.default.fileExists(atPath: url.path){
            NSWorkspace.shared.open(url)
        }
    }
    
    func openRequestLog(_ instance: AEMInstanceSupplier) {
        if let instance = instance() {
            openRequestLogFunc(instance)
        }
        else {
            notifyNoInstanceSelected()
        }
    }
    
    
    func openRequestLogFunc(_ instance: AEMInstance){
        openLogFile(instance, log: "request.log")
    }
    
    @objc func reloadTableData(_ notification: Notification){
        instances = AEMInstance.loadAEMInstances()
        table.reloadData()
        initStatusBarItems()
    }
    
    
//    func validateMenuItem(_ menuItem: InstanceMenuItem) -> Bool {
//        return selectedInstance != nil
//    }
  
}





extension ViewController: NSTableViewDataSource , NSTableViewDelegate {
    
    
    func numberOfRows(in tableView: NSTableView) -> Int {
        return instances.count
    }
    
    func tableView(_ tableView: NSTableView, objectValueFor tableColumn: NSTableColumn?, row: Int) -> Any? {
        if let coid = tableColumn?.identifier {
            switch coid.rawValue {
            case "name": return instances[row].name
            case "path": return instances[row].path
            case "type": return instances[row].type
            case "status":
                let status = instances[row].status
                return status.rawValue;
                
            case "url": return AEMInstance.getUrl(instances[row])
            default: break
            }
            
        }
        return nil
    }
    
    func tableViewSelectionDidChange(_ notification: Notification) {
        if table.selectedRow >= 0 {
            os_log("Selected instance in table with name : %@ and id: %@",type:.info,instances[table.selectedRow].name, instances[table.selectedRow].id)
            // set seletected instance
            selectedInstance = instances[table.selectedRow]
        }
        else {
            selectedInstance = nil
        }
    }

    
}

extension String {
    func versionToInt() -> [Int] {
        return self.components(separatedBy: ".")
            .map {
                Int.init($0) ?? 0
        }
    }
}

