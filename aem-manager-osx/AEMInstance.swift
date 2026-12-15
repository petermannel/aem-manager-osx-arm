//
//  AEMInstance.swift
//  aem-manager-osx
//
//  Created by Peter Mannel-Wiedemann on 28.11.15.
//
//

import Cocoa
import os.log

typealias AEMInstanceSupplier = @MainActor () -> AEMInstance?

final class AEMInstance: NSObject, NSSecureCoding {

    static let supportsSecureCoding = true

    static let defaultPort = 4502
    static let defaultHeapMinMB = 128
    static let defaultHeapMaxMB = 2056
    static let defaultJProfilerPort = 8849
    static let defaultJConsolePort = 9999
    /// Only quickstart-based AEM (5.5 / 6.x / AEMaaCS SDK) is supported. The value is kept
    /// unchanged because it is persisted in existing instance files.
    static let defaultType = "AEM 5.5, 6.0 or higher"

    var id = UUID().uuidString
    var name: String = ""
    var path: String = ""

    var type: String = defaultType

    var status: BundleStatus = .notActive

    var hostName = "localhost"
    var port = defaultPort
    var contextPath = ""
    var javaExecutable = "/usr/bin/java"
    var userName = "admin"
    var password = "admin"
    var runMode: RunMode = .Author
    var runModeSampleContent = false
    var heapMinSizeMB = defaultHeapMinMB
    var heapMaxSizeMB = defaultHeapMaxMB
    var jVMDebug = false
    var jVMDebugPort = 0
    var jProfiler = false
    var jProfilerPort = defaultJProfilerPort
    var jConsole = false
    var jConsolePort = 0
    var customJVMArgsActive = false
    var customJVMArgs = ""
    var showIcon = true
    var icon = "Number 1"
    var showProcess = false
    var openBrowser = false

    override init() {
        super.init()
    }

    // MARK: persistence

    /// Set when the instance file could not be read and was moved aside; the UI reports it once.
    @MainActor static var unreadableFileBackup: URL?
    /// A file that could not be read and also not be moved aside: never overwrite it.
    @MainActor private static var protectedFile: URL?

    @MainActor @discardableResult
    static func save(_ instances: [AEMInstance]) -> Bool {
        guard let url = defaultStorageURL else { return false }
        return save(instances, to: url)
    }

    @MainActor @discardableResult
    static func save(_ instances: [AEMInstance], to url: URL) -> Bool {
        if url == protectedFile {
            os_log("Not saving: the unreadable instance file could not be backed up", type: .error)
            return false
        }
        do {
            let data = try NSKeyedArchiver.archivedData(withRootObject: instances, requiringSecureCoding: true)
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            os_log("Can not save instances: %{public}@", type: .error, error.localizedDescription)
            return false
        }
    }

    @MainActor
    static func loadAEMInstances() -> [AEMInstance] {
        guard let url = defaultStorageURL else { return [] }
        return loadAEMInstances(from: url)
    }

    /// Loads the instances. If the file exists but cannot be read or decoded, it is moved aside
    /// (so the next save cannot overwrite the user's instances) and `unreadableFileBackup` is set.
    @MainActor
    static func loadAEMInstances(from url: URL) -> [AEMInstance] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        do {
            let data = try Data(contentsOf: url)
            let decoded = try NSKeyedUnarchiver.unarchivedObject(ofClasses: [NSArray.self, AEMInstance.self], from: data)
            guard let instances = decoded as? [AEMInstance] else {
                throw CocoaError(.coderReadCorrupt)
            }
            return instances
        } catch {
            os_log("Can not load instances: %{public}@", type: .error, error.localizedDescription)
            let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
            let backup = url.deletingLastPathComponent()
                .appendingPathComponent(url.lastPathComponent + ".unreadable-" + stamp)
            do {
                try FileManager.default.moveItem(at: url, to: backup)
                unreadableFileBackup = backup
            } catch {
                os_log("Can not move unreadable instance file aside: %{public}@", type: .error, error.localizedDescription)
                protectedFile = url
            }
            return []
        }
    }

    static func validate(_ instance: AEMInstance) -> Bool {
        return !(instance.name.isEmpty || instance.path.isEmpty || instance.hostName.isEmpty || instance.port <= 0)
    }

    override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? AEMInstance else { return false }
        return other.id == id
    }

    override var hash: Int {
        return id.hashValue
    }

    static func getUrl(_ instance: AEMInstance) -> String {
        return "http://\(instance.hostName):\(instance.port)"
    }

    static func getUrlWithContextPath(_ instance: AEMInstance) -> String {
        return getUrl(instance) + instance.contextPath
    }

    static func getLogBaseFolder(_ instance: AEMInstance) -> URL {
        return URL(fileURLWithPath: instance.path)
            .deletingLastPathComponent()
            .appendingPathComponent("crx-quickstart/logs", isDirectory: true)
    }

    // MARK: NSSecureCoding

    required convenience init?(coder decoder: NSCoder) {
        self.init()

        func string(_ key: String) -> String? {
            return decoder.decodeObject(of: NSString.self, forKey: key) as String?
        }

        name = string("name") ?? ""

        let decodedId = string("id") ?? ""
        // mceruti: Version 0.1.7 did write the instance's name as its id,
        // so we give it a proper new id
        if !decodedId.isEmpty && decodedId != name {
            id = decodedId
        }

        // Older versions also supported "AEM 5.4 or lower"; that type is no longer supported.
        if let decodedType = string("type"), decodedType != AEMInstance.defaultType {
            os_log("Instance %@ had unsupported type '%@'; treating it as AEM quickstart", type: .info, name, decodedType)
        }
        type = AEMInstance.defaultType

        path = string("path") ?? path
        hostName = string("hostName") ?? hostName
        contextPath = string("contextPath") ?? contextPath
        javaExecutable = string("javaExecutable") ?? javaExecutable
        userName = string("userName") ?? userName
        password = string("password") ?? password
        runMode = string("runMode").flatMap(RunMode.init(rawValue:)) ?? .Author
        runModeSampleContent = decoder.decodeBool(forKey: "runModeSampleContent")

        port = decoder.decodeInteger(forKey: "port")
        heapMinSizeMB = decoder.decodeInteger(forKey: "heapMinSizeMB")
        heapMaxSizeMB = decoder.decodeInteger(forKey: "heapMaxSizeMB")

        jVMDebug = decoder.decodeBool(forKey: "jVMDebug")
        jConsole = decoder.decodeBool(forKey: "jConsole")
        jProfiler = decoder.decodeBool(forKey: "jProfiler")
        customJVMArgsActive = decoder.decodeBool(forKey: "customJVMArgsActive")

        jVMDebugPort = decoder.decodeInteger(forKey: "jVMDebugPort")
        jConsolePort = decoder.decodeInteger(forKey: "jConsolePort")
        jProfilerPort = decoder.decodeInteger(forKey: "ProfilerPort")
        customJVMArgs = string("customJVMArgs") ?? ""

        showIcon = decoder.decodeBool(forKey: "showIcon")
        showProcess = decoder.decodeBool(forKey: "showProcess")
        openBrowser = decoder.decodeBool(forKey: "openBrowser")
        icon = string("icon") ?? icon
    }

    func encode(with coder: NSCoder) {
        coder.encode(id, forKey: "id")
        coder.encode(name, forKey: "name")
        coder.encode(type, forKey: "type")
        coder.encode(path, forKey: "path")
        coder.encode(hostName, forKey: "hostName")
        coder.encode(contextPath, forKey: "contextPath")
        coder.encode(javaExecutable, forKey: "javaExecutable")
        coder.encode(userName, forKey: "userName")
        coder.encode(password, forKey: "password")
        coder.encode(runMode.rawValue, forKey: "runMode")
        coder.encode(runModeSampleContent, forKey: "runModeSampleContent")

        coder.encode(port, forKey: "port")
        coder.encode(heapMinSizeMB, forKey: "heapMinSizeMB")
        coder.encode(heapMaxSizeMB, forKey: "heapMaxSizeMB")

        coder.encode(jVMDebug, forKey: "jVMDebug")
        coder.encode(jConsole, forKey: "jConsole")
        coder.encode(jProfiler, forKey: "jProfiler")
        coder.encode(customJVMArgsActive, forKey: "customJVMArgsActive")

        coder.encode(jVMDebugPort, forKey: "jVMDebugPort")
        coder.encode(jConsolePort, forKey: "jConsolePort")
        coder.encode(jProfilerPort, forKey: "ProfilerPort")
        coder.encode(customJVMArgs, forKey: "customJVMArgs")

        coder.encode(showIcon, forKey: "showIcon")
        coder.encode(showProcess, forKey: "showProcess")
        coder.encode(openBrowser, forKey: "openBrowser")
        coder.encode(icon, forKey: "icon")
    }

    /// Where the instances are stored: ~/Documents/.aeminstances.bin
    static var defaultStorageURL: URL? {
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent(".aeminstances.bin")
    }
}
