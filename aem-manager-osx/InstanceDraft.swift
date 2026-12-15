//
//  InstanceDraft.swift
//  aem-manager-osx
//
//  Editable copy of an AEM instance used by the editor. Numbers are kept as text so that
//  invalid input can be shown next to the field instead of being lost.
//

import Foundation

struct InstanceDraft: Equatable {

    enum Field: Hashable {
        case name, hostName, port, path, heapMin, heapMax, jvmDebugPort, jProfilerPort, jConsolePort
    }

    static let requiredMessage = "Required"
    static let portMessage = "Port must be between 1 and 65535"
    static let positiveNumberMessage = "Must be a whole number greater than 0"
    static let heapOrderMessage = "Must not be less than Heap Min"

    /// nil for an instance that does not exist yet
    var id: String?

    var name = ""
    var hostName = ""
    var contextPath = ""
    var path = ""
    var javaExecutable = ""
    var userName = ""
    var password = ""
    var customJVMArgs = ""

    var port = ""
    var heapMin = ""
    var heapMax = ""
    var jvmDebugPort = ""
    var jProfilerPort = ""
    var jConsolePort = ""

    var runMode: RunMode = .Author
    var sampleContent = false
    var jvmDebug = false
    var jProfiler = false
    var jConsole = false
    var customJVMArgsActive = false

    var showIcon = true
    var showProcess = false
    var openBrowser = false
    /// 1…8, stored in the instance as "Number N"
    var iconNumber = 1

    @MainActor init(_ instance: AEMInstance) {
        id = instance.id
        name = instance.name
        hostName = instance.hostName
        contextPath = instance.contextPath
        path = instance.path
        javaExecutable = instance.javaExecutable
        userName = instance.userName
        password = instance.password
        customJVMArgs = instance.customJVMArgs
        port = String(instance.port)
        heapMin = String(instance.heapMinSizeMB)
        heapMax = String(instance.heapMaxSizeMB)
        jvmDebugPort = String(instance.jVMDebugPort)
        jProfilerPort = String(instance.jProfilerPort)
        jConsolePort = String(instance.jConsolePort)
        runMode = instance.runMode
        sampleContent = instance.runModeSampleContent
        jvmDebug = instance.jVMDebug
        jProfiler = instance.jProfiler
        jConsole = instance.jConsole
        customJVMArgsActive = instance.customJVMArgsActive
        showIcon = instance.showIcon
        showProcess = instance.showProcess
        openBrowser = instance.openBrowser
        iconNumber = InstanceDraft.iconNumber(fromIconName: instance.icon)
    }

    /// A draft for a new instance, with the defaults of a fresh `AEMInstance`.
    @MainActor static func newInstance() -> InstanceDraft {
        var draft = InstanceDraft(AEMInstance())
        draft.id = nil
        return draft
    }

    /// "Number N" with N in 1…8 → N, anything else → 1
    static func iconNumber(fromIconName icon: String) -> Int {
        guard icon.hasPrefix("Number "), let n = Int(icon.dropFirst("Number ".count)), (1...8).contains(n) else {
            return 1
        }
        return n
    }

    var validationErrors: [Field: String] {
        var errors = [Field: String]()
        func required(_ value: String, _ field: Field) {
            if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                errors[field] = InstanceDraft.requiredMessage
            }
        }
        func checkPort(_ value: String, _ field: Field) {
            if InstanceDraft.portValue(value) == nil { errors[field] = InstanceDraft.portMessage }
        }

        required(name, .name)
        required(hostName, .hostName)
        required(path, .path)
        checkPort(port, .port)

        let minHeap = InstanceDraft.positiveValue(heapMin)
        let maxHeap = InstanceDraft.positiveValue(heapMax)
        if minHeap == nil { errors[.heapMin] = InstanceDraft.positiveNumberMessage }
        if maxHeap == nil {
            errors[.heapMax] = InstanceDraft.positiveNumberMessage
        } else if let minHeap, let maxHeap, maxHeap < minHeap {
            errors[.heapMax] = InstanceDraft.heapOrderMessage
        }

        if jvmDebug { checkPort(jvmDebugPort, .jvmDebugPort) }
        if jProfiler { checkPort(jProfilerPort, .jProfilerPort) }
        if jConsole { checkPort(jConsolePort, .jConsolePort) }
        return errors
    }

    var isValid: Bool { validationErrors.isEmpty }

    /// Writes the draft into the instance. Id and status of the instance stay untouched.
    /// Port fields of disabled options that do not hold a valid port keep the instance's value.
    @MainActor func apply(to instance: AEMInstance) {
        precondition(isValid, "apply(to:) needs a valid draft")
        instance.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        instance.hostName = hostName.trimmingCharacters(in: .whitespacesAndNewlines)
        instance.contextPath = contextPath
        instance.path = path
        instance.javaExecutable = javaExecutable
        instance.userName = userName
        instance.password = password
        instance.customJVMArgs = customJVMArgs
        instance.port = InstanceDraft.portValue(port)!
        instance.heapMinSizeMB = InstanceDraft.positiveValue(heapMin)!
        instance.heapMaxSizeMB = InstanceDraft.positiveValue(heapMax)!
        if let p = InstanceDraft.portValue(jvmDebugPort) { instance.jVMDebugPort = p }
        if let p = InstanceDraft.portValue(jProfilerPort) { instance.jProfilerPort = p }
        if let p = InstanceDraft.portValue(jConsolePort) { instance.jConsolePort = p }
        instance.runMode = runMode
        instance.runModeSampleContent = sampleContent
        instance.jVMDebug = jvmDebug
        instance.jProfiler = jProfiler
        instance.jConsole = jConsole
        instance.customJVMArgsActive = customJVMArgsActive
        instance.showIcon = showIcon
        instance.showProcess = showProcess
        instance.openBrowser = openBrowser
        instance.icon = "Number \(iconNumber)"
    }

    private static func positiveValue(_ text: String) -> Int? {
        guard let n = Int(text.trimmingCharacters(in: .whitespaces)), n > 0 else { return nil }
        return n
    }

    private static func portValue(_ text: String) -> Int? {
        guard let n = positiveValue(text), n <= 65535 else { return nil }
        return n
    }
}
