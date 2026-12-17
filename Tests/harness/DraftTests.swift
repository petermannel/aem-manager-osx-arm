import Foundation

@MainActor func runDraftTests() {
    section("Draft: editable copy of an instance with field validation")

    var d = InstanceDraft.newInstance()
    check(d.id == nil, "new draft has no id")
    check(Set(d.validationErrors.keys) == [.name, .path], "new draft: only name and jar file missing", "\(d.validationErrors)")
    check(d.validationErrors[.name] == "Required" && d.validationErrors[.path] == "Required", "missing fields say Required")

    d.name = "  "; d.path = "/x/aem.jar"
    check(d.validationErrors[.name] == "Required", "whitespace-only name is missing")
    d.name = "author"
    check(d.isValid, "filled draft is valid", "\(d.validationErrors)")

    d.port = " 4502 "
    check(d.validationErrors[.port] == nil, "port with surrounding blanks is accepted")
    for bad in ["4502a", "", "0", "65536", "-1"] {
        d.port = bad
        check(d.validationErrors[.port] == "Port must be between 1 and 65535", "port '\(bad)' is rejected")
    }
    d.port = "4502"

    d.hostName = ""
    check(d.validationErrors[.hostName] == "Required", "empty host is missing")
    d.hostName = "localhost"

    d.heapMin = "2048"; d.heapMax = "1024"
    check(d.validationErrors[.heapMax] == "Must not be less than Heap Min", "heap max below min")
    d.heapMin = "-1"; d.heapMax = "1024"
    check(d.validationErrors[.heapMin] == "Must be a whole number greater than 0", "negative heap min")
    d.heapMin = "128"; d.heapMax = "abc"
    check(d.validationErrors[.heapMax] == "Must be a whole number greater than 0", "non-numeric heap max")
    d.heapMax = "2048"

    d.jvmDebug = false; d.jvmDebugPort = "x"
    check(d.validationErrors[.jvmDebugPort] == nil, "debug port ignored while debugging is off")
    d.jvmDebug = true
    check(d.validationErrors[.jvmDebugPort] == "Port must be between 1 and 65535", "debug port checked when on")
    d.jvmDebug = false
    d.jProfiler = true; d.jProfilerPort = "70000"
    check(d.validationErrors[.jProfilerPort] == "Port must be between 1 and 65535", "JProfiler port checked when on")
    d.jProfiler = false
    d.jConsole = true; d.jConsolePort = "0"
    check(d.validationErrors[.jConsolePort] == "Port must be between 1 and 65535", "JConsole port checked when on")
    d.jConsole = false
    check(d.isValid, "valid again after fixing everything", "\(d.validationErrors)")

    // Round trip
    let source = AEMInstance()
    source.name = "pub"; source.hostName = "h"; source.port = 4503; source.contextPath = "/ctx"
    source.path = "/a.jar"; source.javaExecutable = "/j"; source.userName = "u"; source.password = "p"
    source.runMode = .Publish; source.runModeSampleContent = true
    source.heapMinSizeMB = 256; source.heapMaxSizeMB = 4096
    source.jVMDebug = true; source.jVMDebugPort = 30303; source.jProfiler = true; source.jProfilerPort = 8849
    source.jConsole = true; source.jConsolePort = 9999; source.customJVMArgsActive = true; source.customJVMArgs = "-Da=b"
    source.showIcon = false; source.showProcess = true; source.openBrowser = true; source.icon = "Number 3"
    var e = InstanceDraft(source)
    check(e.id == source.id && e.port == "4503" && e.iconNumber == 3 && e.runMode == .Publish, "draft reads instance")
    e.port = " 4504 "; e.iconNumber = 5
    let target = AEMInstance(); target.status = .running
    let targetID = target.id
    e.apply(to: target)
    check(target.name == "pub" && target.hostName == "h" && target.port == 4504 && target.contextPath == "/ctx"
          && target.path == "/a.jar" && target.javaExecutable == "/j" && target.userName == "u" && target.password == "p"
          && target.runMode == .Publish && target.runModeSampleContent
          && target.heapMinSizeMB == 256 && target.heapMaxSizeMB == 4096
          && target.jVMDebug && target.jVMDebugPort == 30303 && target.jProfiler && target.jProfilerPort == 8849
          && target.jConsole && target.jConsolePort == 9999 && target.customJVMArgsActive && target.customJVMArgs == "-Da=b"
          && !target.showIcon && target.showProcess && target.openBrowser && target.icon == "Number 5",
          "apply writes every field")
    check(target.id == targetID && target.status == .running, "apply keeps id and status")

    // Disabled debug options keep whatever port text they have; apply must not crash on it
    var f = InstanceDraft(source)
    f.jvmDebug = false; f.jvmDebugPort = "junk"
    let g = AEMInstance(); g.jVMDebugPort = 4711
    f.apply(to: g)
    check(!g.jVMDebug && g.jVMDebugPort == 4711, "invalid port of a disabled option keeps the target's value")

    for icon in ["Number 9", "garbage", ""] {
        let i = AEMInstance(); i.icon = icon
        check(InstanceDraft(i).iconNumber == 1, "icon '\(icon)' -> number 1")
    }
}
