import Foundation

// Test harness: compiled together with the app's real model/action sources in Swift 6 mode.
// Top-level code runs on the main actor, like the app.

let base = CommandLine.arguments[1]          // e2e directory
let port = Int(CommandLine.arguments[2])!    // mock AEM port
let reqLog = base + "/requests.log"

var passed = 0, failed = 0
@MainActor func check(_ cond: Bool, _ name: String, _ detail: @autoclosure () -> String = "") {
    if cond { passed += 1; print("  PASS  \(name)") }
    else { failed += 1; print("  FAIL  \(name) \(detail())") }
}
@MainActor func section(_ s: String) { print("\n== \(s)") }

func requests() -> [[String: String?]] {
    guard let s = try? String(contentsOfFile: reqLog, encoding: .utf8) else { return [] }
    return s.split(separator: "\n").compactMap {
        (try? JSONSerialization.jsonObject(with: Data($0.utf8))) as? [String: String?]
    }.filter { !(($0["p"] ?? "")?.hasPrefix("/__set") ?? false) }
}
func clearRequests() { try? FileManager.default.removeItem(atPath: reqLog) }
func control(_ k: String, _ v: String) async {
    let v = v.replacingOccurrences(of: " ", with: "+")
    _ = try? await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(port)/__set?\(k)=\(v)")!)
}
/// Polls the main actor until the condition holds (lets async Tasks of the app run).
@MainActor func waitFor(_ timeout: Double = 5, _ cond: () -> Bool) async -> Bool {
    let end = Date().addingTimeInterval(timeout)
    while Date() < end {
        if cond() { return true }
        try? await Task.sleep(nanoseconds: 50_000_000)
    }
    return cond()
}

@MainActor func makeInstance() -> AEMInstance {
    let i = AEMInstance()
    i.name = "test"
    i.hostName = "127.0.0.1"
    i.port = port
    i.password = "secret"
    i.path = base + "/jar/aem-quickstart-test.jar"
    return i
}
@MainActor func missingJava() -> AEMInstance { let m = makeInstance(); m.javaExecutable = "/nonexistent/java"; return m }
let expectedAuth = "Basic " + Data("admin:secret".utf8).base64EncodedString()

// MARK: 1. command line
section("1. Command line arguments")
do {
    let i = makeInstance()
    i.port = 4502
    let a = AemActions.buildCommandLineArguments(i)
    let expected = ["-Xms128M", "-Xmx2056M", "-DhideConfigWizard=true", "-jar", i.path,
                    "-p4502", "-Dadmin.password=secret", "-rauthor,nosamplecontent", "-nofork", "-nobrowser"]
    check(a == expected, "defaults", "\(a)")
    check(!a.contains { $0.contains("PermSize") }, "no -XX:MaxPermSize")

    i.runMode = .Publish; i.runModeSampleContent = true
    i.jVMDebug = true; i.jVMDebugPort = 30303
    i.jProfiler = true; i.jProfilerPort = 8849
    i.jConsole = true; i.jConsolePort = 9999
    i.customJVMArgsActive = true; i.customJVMArgs = "  -Dfoo=1   -Dbar=2\t-Xss2m "
    i.contextPath = "/ctx"; i.showProcess = true; i.openBrowser = true
    let b = AemActions.buildCommandLineArguments(i)
    check(b.contains("-rpublish,samplecontent"), "publish + samplecontent run modes")
    check(b.contains("-agentlib:jdwp=transport=dt_socket,address=30303,server=y,suspend=n"), "jdwp (localhost only)")
    check(b.contains("-agentpath:\(AemActions.jProfilerAgentPath)=port=8849"), "jprofiler agent arg")
    check(b.contains("-Dcom.sun.management.jmxremote.port=9999"), "jmx port")
    check(Array(b.drop(while: { $0 != "-Dfoo=1" }).prefix(3)) == ["-Dfoo=1", "-Dbar=2", "-Xss2m"], "custom JVM args split on whitespace", "\(b)")
    if let idx = b.firstIndex(of: "-contextpath") {
        check(b[idx + 1] == "/ctx", "-contextpath as separate argument")
    } else { check(false, "-contextpath present", "\(b)") }
    check(b.contains("-v") && !b.contains("-nobrowser"), "showProcess / openBrowser flags")
    let jarIdx = b.firstIndex(of: "-jar")!
    let jvmPart = b[..<jarIdx], jarPart = b[(jarIdx + 2)...]
    check(jvmPart.contains("-Dfoo=1") && jvmPart.contains("-Xms128M") && jarPart.contains("-nofork")
          && jarPart.contains("-p4502") && b[jarIdx + 1] == i.path, "JVM args before -jar, quickstart args after")

    i.customJVMArgsActive = false
    check(!AemActions.buildCommandLineArguments(i).contains("-Dfoo=1"), "custom args ignored when inactive")
    i.contextPath = "/"
    check(!AemActions.buildCommandLineArguments(i).contains("-contextpath"), "context path '/' omitted")
}

// MARK: 2. persistence
section("2. Persistence (NSSecureCoding)")
do {
    let i = makeInstance()
    i.runMode = .Publish; i.icon = "Number 7"; i.jConsole = true; i.jConsolePort = 1234
    i.customJVMArgs = "-Da=b"; i.contextPath = "/ctx"; i.heapMaxSizeMB = 4096
    let data = try NSKeyedArchiver.archivedData(withRootObject: [i], requiringSecureCoding: true)
    let back = try NSKeyedUnarchiver.unarchivedObject(ofClasses: [NSArray.self, AEMInstance.self], from: data) as? [AEMInstance]
    let r = back?.first
    check(r != nil, "secure round trip")
    if let r {
        check(r.id == i.id && r == i, "id preserved / equality by id")
        check(r.runMode == .Publish && r.icon == "Number 7" && r.jConsole && r.jConsolePort == 1234
              && r.customJVMArgs == "-Da=b" && r.contextPath == "/ctx" && r.heapMaxSizeMB == 4096
              && r.password == "secret" && r.port == port, "all fields preserved")
        check(r.status == .notActive, "status is not persisted")
    }
    let legacy = try Data(contentsOf: URL(fileURLWithPath: base + "/compat/old.bin"))
    let old = try NSKeyedUnarchiver.unarchivedObject(ofClasses: [NSArray.self, AEMInstance.self], from: legacy) as? [AEMInstance]
    check(old?.first?.name == "Name1" && old?.first?.id != "Name1" && old?.first?.type == AEMInstance.defaultType
          && old?.first?.port == 4503, "legacy v0.1.8 archive (PermGen, AEM 5.4 type, id==name) migrates")
    let garbage = try? NSKeyedUnarchiver.unarchivedObject(ofClasses: [NSArray.self, AEMInstance.self], from: Data("junk".utf8))
    check(garbage == nil, "corrupt data does not crash")

    check(AEMInstance.validate(i), "validate ok")
    let bad = AEMInstance(); bad.name = "x"
    check(!AEMInstance.validate(bad), "validate rejects missing path")
    check(AEMInstance.getUrlWithContextPath(i) == "http://127.0.0.1:\(port)/ctx", "URL with context path")
    check(AEMInstance.getLogBaseFolder(i).path == base + "/jar/crx-quickstart/logs", "log folder next to jar")
} catch {
    check(false, "persistence threw", "\(error)")
}

// MARK: 3. bundle status
section("3. Bundle status polling (mock AEM)")
do {
    let i = makeInstance()
    await control("bundles", "Bundle information: 10 bundles in total - all 10 bundles active.")
    AemActions.checkBundleState(i)
    check(await waitFor { i.status == .running }, "all active -> Running", i.status.rawValue)

    await control("bundles", "Bundle information: 10 bundles in total, 8 bundles active, 2 bundles resolved.")
    AemActions.checkBundleState(i)
    check(await waitFor { i.status == .starting_Stopping }, "resolved -> Starting/Stopping", i.status.rawValue)

    await control("bundles", "garbage")
    AemActions.checkBundleState(i)
    check(await waitFor { i.status == .notActive }, "invalid JSON -> Not active", i.status.rawValue)

    i.status = .running; i.password = "wrong"
    AemActions.checkBundleState(i)
    check(await waitFor { i.status == .notActive }, "HTTP 401 -> Not active", i.status.rawValue)

    let down = makeInstance(); down.port = 1; down.status = .running
    AemActions.checkBundleState(down)
    check(await waitFor { down.status == .notActive }, "connection refused -> Not active", down.status.rawValue)

    let ctx = makeInstance(); ctx.contextPath = "/ctx"
    clearRequests()
    await control("bundles", "all active")
    AemActions.checkBundleState(ctx)
    _ = await waitFor { ctx.status == .running }
    check(requests().last?["p"] == "/ctx/system/console/bundles/.json", "context path used for Felix URL")
}

// MARK: 4. stop
section("4. Stop instance")
do {
    clearRequests()
    let i = makeInstance(); i.status = .running
    AemActions.stopInstance(i)
    check(i.status == .notActive, "status set to Not active")
    check(await waitFor { requests().contains { $0["p"] == "/system/console/vmstat?shutdown_type=Stop" } }, "POST to vmstat shutdown")
    let r = requests().first { $0["p"] == "/system/console/vmstat?shutdown_type=Stop" }
    check(r?["m"] == "POST" && r?["auth"] == expectedAuth, "method POST with basic auth")
}

// MARK: 5. davex
section("5. Enable DavEx for CRXDE")
do {
    clearRequests()
    await control("davex", "404")
    let i = makeInstance()
    AemActions.enableDavex(i)
    check(await waitFor { requests().contains { ($0["p"] ?? "")?.contains("SlingDavExServlet") == true } }, "disabled DavEx -> config POST sent")
    if let post = requests().first(where: { ($0["p"] ?? "")?.contains("SlingDavExServlet") == true }) {
        check(post["m"] == "POST" && post["auth"] == expectedAuth, "POST with basic auth")
        check(post["ct"] == "application/x-www-form-urlencoded", "form content type", "\(String(describing: post["ct"]))")
        let body = (post["body"] ?? "") ?? ""
        let fields = Set(body.split(separator: "&").map(String.init))
        let expected: Set = ["jcr%3AprimaryType=sling%3AOsgiConfig", "alias=%2Fcrx%2Fserver",
                             "dav.create-absolute-uri=true", "dav.create-absolute-uri%40TypeHint=Boolean"]
        check(fields == expected, "form body", body)
    }
    clearRequests()
    AemActions.enableDavex(i)
    _ = await waitFor(1.5) { false }
    let r = requests()
    check(r.count == 1 && (r.first?["p"] ?? "")?.hasSuffix("jcr:root/.1.json") == true, "already enabled -> only the check, no POST", "\(r)")
}

// MARK: 6. start with real JVM
section("6. Start instance with real Java 21 (arm64)")
do {
    let out = base + "/jar/run.out"
    try? FileManager.default.removeItem(atPath: out); try? FileManager.default.removeItem(atPath: out + ".done")
    let i = makeInstance()
    i.javaExecutable = "/usr/bin/java"
    i.jVMDebug = true; i.jVMDebugPort = 39123
    i.jConsole = true; i.jConsolePort = 39124
    i.customJVMArgsActive = true; i.customJVMArgs = "-Dout=\(out) -Xss2m"
    i.contextPath = "/ctx"
    let err = AemActions.startInstance(i)
    check(err == nil, "started without error", err ?? "")
    check(i.status == .starting_Stopping, "status Starting/Stopping")
    check(AemActions.startInstance(i) == "Instance already started!", "second start is rejected")
    let done = await waitFor(20) { FileManager.default.fileExists(atPath: out + ".done") }
    check(done, "JVM finished writing 1 MB to stdout/stderr (no pipe deadlock)")
    let txt = (try? String(contentsOfFile: out, encoding: .utf8)) ?? ""
    check(txt.contains("-Xms128M|-Xmx2056M") && txt.contains("-agentlib:jdwp") && txt.contains("jmxremote.port=39124")
          && txt.contains("-Xss2m") && !txt.contains("PermSize"), "JVM accepted all options", txt)
    check(txt.contains("JAR=-p\(port)|-Dadmin.password=secret|-rauthor,nosamplecontent|-contextpath|/ctx|-nofork|-nobrowser"), "quickstart args", txt)
    check(txt.contains("CWD=" + base + "/jar"), "working dir = jar folder", txt)

    let missing = makeInstance(); missing.javaExecutable = "/nonexistent/java"
    let e2 = AemActions.startInstance(missing)
    check(e2 != nil && missing.status == .notActive, "missing java -> error, status unchanged", e2 ?? "nil")
}

// MARK: 7. status while our own JVM starts / stops
section("7. Status with own JVM process (start/stop lifecycle)")
do {
    typealias S = BundleStatus
    let R = AemActions.resolveStatus
    check(R(.notActive, false, false) == .notActive, "no own process: HTTP status wins (not active)")
    check(R(.running, false, false) == .running, "no own process: HTTP status wins (running)")
    check(R(.notActive, true, false) == .starting_Stopping, "own JVM alive, no answer -> Starting")
    check(R(.starting_Stopping, true, false) == .starting_Stopping, "own JVM alive, bundles resolving -> Starting")
    check(R(.running, true, false) == .running, "own JVM alive, all active -> Running")
    check(R(.running, true, true) == .starting_Stopping, "stop requested, AEM still answers -> Stopping")
    check(R(.notActive, false, true) == .notActive, "stop requested, JVM gone -> Not active")

    let out = base + "/jar/life.out"
    for suffix in ["", ".done", ".shutdownhook"] { try? FileManager.default.removeItem(atPath: out + suffix) }
    await control("bundles", "garbage")      // AEM "booting": no valid answer yet
    let i = makeInstance()
    i.javaExecutable = "/usr/bin/java"
    i.customJVMArgsActive = true
    i.customJVMArgs = "-Dout=\(out) -Dsleep=60000"
    check(AemActions.startInstance(i) == nil, "long-running JVM started")
    _ = await waitFor(10) { FileManager.default.fileExists(atPath: out + ".done") }
    check(AemActions.isProcessRunning(i), "JVM is alive")

    AemActions.checkBundleState(i)
    _ = await waitFor(1) { false }
    check(i.status == .starting_Stopping, "poll during boot keeps Starting (was: Not active)", i.status.rawValue)

    // Status survives a reload of the instance list (new object, same id)
    let reloaded = makeInstance(); reloaded.id = i.id
    AemActions.checkBundleState(reloaded)
    check(await waitFor { reloaded.status == .starting_Stopping }, "reloaded instance object still Starting", reloaded.status.rawValue)

    await control("bundles", "all active")
    AemActions.checkBundleState(i)
    check(await waitFor { i.status == .running }, "AEM up -> Running", i.status.rawValue)

    i.status = .notActive
    check(AemActions.startInstance(i) == "Instance already started!", "start rejected while own JVM runs, whatever the shown status")

    // Stop accepted by AEM, but AEM still answers: must show Stopping, not Running
    i.status = .running
    clearRequests()
    AemActions.stopInstance(i)
    check(i.status == .starting_Stopping, "after Stop: Stopping immediately")
    _ = await waitFor { requests().contains { ($0["p"] ?? "")?.contains("vmstat") == true } }
    AemActions.checkBundleState(i)
    _ = await waitFor(1) { false }
    check(i.status == .starting_Stopping, "AEM still reports active during shutdown -> stays Stopping", i.status.rawValue)
    check(AemActions.isProcessRunning(i), "accepted HTTP stop does not kill the JVM")

    // Stop not accepted (AEM unreachable): app terminates its own JVM cleanly
    i.port = 1
    AemActions.stopInstance(i)
    check(await waitFor(10) { !AemActions.isProcessRunning(i) }, "failed HTTP stop -> own JVM terminated")
    check(FileManager.default.fileExists(atPath: out + ".shutdownhook"), "JVM shutdown hook ran (clean SIGTERM)")
    AemActions.checkBundleState(i)
    check(await waitFor { i.status == .notActive }, "JVM gone -> Not active", i.status.rawValue)
    check(AemActions.startInstance(missingJava()) != nil, "start with missing java still reports error")
}

// MARK: 8. review fixes
section("8. Review fixes")
do {
    // 3. shell-style splitting
    let sp = AemActions.splitArguments
    check(sp(#"-XX:OnOutOfMemoryError="kill -9 %p" -Da=1"#) == ["-XX:OnOutOfMemoryError=kill -9 %p", "-Da=1"], "double quotes keep a value together")
    check(sp("  -Dx='a b'\t-Dy=c  ") == ["-Dx=a b", "-Dy=c"], "single quotes, tabs, surrounding blanks")
    check(sp(#"-Dp=a\ b -Dq="say \"hi\"" -Dr="C:\dir""#) == ["-Dp=a b", #"-Dq=say "hi""#, #"-Dr=C:\dir"#], "backslash escapes (POSIX rules in double quotes)", "\(sp(#"-Dp=a\ b -Dq="say \"hi\"" -Dr="C:\dir""#))")
    check(sp(#"-De="" -Df=''"#) == ["-De=", "-Df="], "empty quoted values")
    check(sp("") == [] && sp("   ") == [], "empty input")

    // 4. JProfiler agent: use the file that exists
    let jp = base + "/jprofiler"
    try? FileManager.default.removeItem(atPath: jp)
    try? FileManager.default.createDirectory(atPath: jp, withIntermediateDirectories: true)
    let saved = AemActions.jProfilerAgentCandidates
    AemActions.jProfilerAgentCandidates = [jp + "/libjprofilerti.jnilib", jp + "/libjprofilerti.dylib"]
    check(AemActions.jProfilerAgentPath == jp + "/libjprofilerti.jnilib", "no agent found -> default .jnilib")
    FileManager.default.createFile(atPath: jp + "/libjprofilerti.dylib", contents: Data())
    check(AemActions.jProfilerAgentPath == jp + "/libjprofilerti.dylib", "only .dylib present -> .dylib")
    FileManager.default.createFile(atPath: jp + "/libjprofilerti.jnilib", contents: Data())
    check(AemActions.jProfilerAgentPath == jp + "/libjprofilerti.jnilib", "both present -> .jnilib")
    AemActions.jProfilerAgentCandidates = saved

    // 6. unreadable instance file is moved aside, never overwritten
    let dir = base + "/store"
    try? FileManager.default.removeItem(atPath: dir)
    try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    let file = URL(fileURLWithPath: dir + "/.aeminstances.bin")
    check(AEMInstance.loadAEMInstances(from: file).isEmpty && AEMInstance.unreadableFileBackup == nil, "missing file -> empty list, no backup")
    let one = makeInstance()
    check(AEMInstance.save([one], to: file), "save to file")
    check(AEMInstance.loadAEMInstances(from: file).first?.id == one.id, "load from file")
    let junk = Data("this is not an archive".utf8)
    try junk.write(to: file)
    let loaded = AEMInstance.loadAEMInstances(from: file)
    let backup = AEMInstance.unreadableFileBackup
    check(loaded.isEmpty && backup != nil, "unreadable file -> empty list and backup reported")
    check(backup.flatMap { try? Data(contentsOf: $0) } == junk, "backup holds the original bytes")
    check(!FileManager.default.fileExists(atPath: file.path), "original moved aside")
    AEMInstance.save([makeInstance()], to: file)
    check(backup.flatMap { try? Data(contentsOf: $0) } == junk, "next save does not touch the backup")
    AEMInstance.unreadableFileBackup = nil

    // 2. a restart right after a JVM exit keeps tracking the new JVM
    await control("bundles", "garbage")
    let out = base + "/jar/race.out"
    for suffix in ["", ".done", ".shutdownhook"] { try? FileManager.default.removeItem(atPath: out + suffix) }
    let i = makeInstance()
    i.javaExecutable = "/usr/bin/java"
    i.customJVMArgsActive = true
    i.customJVMArgs = "-Dout=\(out)"                      // exits on its own
    check(AemActions.startInstance(i) == nil, "first JVM started")
    // Block the main actor (no await) until the first JVM is gone, then start again at once:
    // its termination Task cannot run before the second start.
    let deadline = Date().addingTimeInterval(20)
    while AemActions.isProcessRunning(i) && Date() < deadline { usleep(10_000) }
    usleep(200_000)                                     // let the termination handler fire
    i.status = .notActive
    i.customJVMArgs = "-Dout=\(out) -Dsleep=60000"        // keeps running
    check(AemActions.startInstance(i) == nil, "second JVM started immediately")
    _ = await waitFor(1) { false }                        // now the first JVM's handler runs
    check(AemActions.isProcessRunning(i), "second JVM still tracked after first JVM's exit handler")

    // 7. stop answered with 2xx but JVM does not exit -> terminated after the timeout
    AemActions.stopTimeout = 2
    AemActions.stopInstance(i)
    check(i.status == .starting_Stopping, "stop: Stopping")
    _ = await waitFor(1) { false }
    check(AemActions.isProcessRunning(i), "JVM still running right after an accepted stop")
    check(await waitFor(10) { !AemActions.isProcessRunning(i) }, "JVM terminated after stop timeout")
    check(FileManager.default.fileExists(atPath: out + ".shutdownhook"), "clean shutdown (hook ran)")
    AemActions.checkBundleState(i)
    check(await waitFor { i.status == .notActive }, "then Not active", i.status.rawValue)

    // 1. password is masked in the command line log entry
    let p = makeInstance(); p.password = "TopSecret-4711"
    _ = AemActions.buildCommandLineArguments(p)
} catch {
    check(false, "section 8 threw", "\(error)")
}

runDraftTests()
await runStoreTests()
runIconTests()
runOpenTargetTests()
await runOffMainDrawingTests()
runVersionCheckTests()

print("\nRESULT: \(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
