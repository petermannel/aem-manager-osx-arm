//
//  AemActions.swift
//  aem-manager-osx
//
//  Created by Peter Mannel-Wiedemann on 02.12.15.
//  Copyright © 2015 Peter Mannel-Wiedemann. All rights reserved.
//

import Foundation
import os.log

/// All actions run on the main actor: `AEMInstance` is a plain, non-Sendable model object
/// that is only ever touched from the main thread. Network calls use async/await and
/// resume on the main actor, so status updates never race with the UI.
@MainActor
enum AemActions {

    /// Candidate locations of the JProfiler agent on macOS. JProfiler ships it as
    /// `libjprofilerti.jnilib` (a universal binary); `.dylib` is accepted as well.
    static var jProfilerAgentCandidates = [
        "/Applications/JProfiler.app/Contents/Resources/app/bin/macos/libjprofilerti.jnilib",
        "/Applications/JProfiler.app/Contents/Resources/app/bin/macos/libjprofilerti.dylib",
    ]

    /// The first JProfiler agent that exists, or the default `.jnilib` path if none is found.
    static var jProfilerAgentPath: String {
        if let found = jProfilerAgentCandidates.first(where: { FileManager.default.fileExists(atPath: $0) }) {
            return found
        }
        os_log("JProfiler agent not found, using default path", type: .error)
        return jProfilerAgentCandidates[0]
    }

    /// Time a JVM started by this app may take to exit after a stop request before it is terminated.
    static var stopTimeout: TimeInterval = 120

    /// Quickstart processes started by this app, keyed by instance id (main-actor isolated).
    private static var processes = [String: Process]()
    /// Ids of instances started by this app for which a stop was requested.
    private static var stopRequested = Set<String>()

    /// Whether this app started the instance's JVM and it is still alive.
    static func isProcessRunning(_ instance: AEMInstance) -> Bool {
        return processes[instance.id]?.isRunning == true
    }

    /// Combines the polled HTTP status with what the app knows about its own JVM process.
    /// While our JVM is alive but AEM does not answer yet it is starting, and after a stop
    /// request it is stopping until the JVM has exited — even if AEM still reports "active".
    /// Instances started outside the app are judged by the HTTP status alone.
    nonisolated static func resolveStatus(polled: BundleStatus, processRunning: Bool, stopRequested: Bool) -> BundleStatus {
        guard processRunning else { return polled }
        if stopRequested { return .starting_Stopping }
        return polled == .notActive ? .starting_Stopping : polled
    }

    static func buildCommandLineArguments(_ instance: AEMInstance) -> [String] {
        var javaArgs = [String]()
        var jarArgs = [String]()

        // memory settings
        javaArgs.append("-Xms\(instance.heapMinSizeMB)M")
        javaArgs.append("-Xmx\(instance.heapMaxSizeMB)M")

        jarArgs.append("-p\(instance.port)")
        jarArgs.append("-Dadmin.password=\(instance.password)")

        // run modes
        let runModes = instance.runMode.rawValue.lowercased() + "," + (instance.runModeSampleContent ? "samplecontent" : "nosamplecontent")
        jarArgs.append("-r\(runModes)")

        // Debug
        if instance.jVMDebug && instance.jVMDebugPort > 0 {
            javaArgs.append("-agentlib:jdwp=transport=dt_socket,address=\(instance.jVMDebugPort),server=y,suspend=n")
        }
        if !instance.contextPath.isEmpty && instance.contextPath != "/" {
            jarArgs.append("-contextpath")
            jarArgs.append(instance.contextPath)
        }

        if instance.jProfiler && instance.jProfilerPort > 0 {
            javaArgs.append("-agentpath:\(jProfilerAgentPath)=port=\(instance.jProfilerPort)")
        }

        if instance.jConsole && instance.jConsolePort > 0 {
            javaArgs.append("-Dcom.sun.management.jmxremote.port=\(instance.jConsolePort)")
            javaArgs.append("-Dcom.sun.management.jmxremote.ssl=false")
            javaArgs.append("-Dcom.sun.management.jmxremote.authenticate=false")
        }
        if instance.customJVMArgsActive {
            // Process does not use a shell, so every argument must be passed separately
            javaArgs += splitArguments(instance.customJVMArgs)
        }

        javaArgs.append("-DhideConfigWizard=true")

        jarArgs.append("-nofork")

        if instance.showProcess {
            jarArgs.append("-v")
        }

        if !instance.openBrowser {
            jarArgs.append("-nobrowser")
        }

        javaArgs.append("-jar")
        javaArgs.append(instance.path)

        let args = javaArgs + jarArgs
        // The admin password is masked; custom JVM args may hold secrets too, so the line is private.
        let loggable = args.map { $0.hasPrefix("-Dadmin.password=") ? "-Dadmin.password=***" : $0 }
        os_log("Command Line Arguments: %{private}@", type: .info, loggable.joined(separator: " "))
        return args
    }

    /// Splits a command line like a POSIX shell does: whitespace separates arguments,
    /// single and double quotes group text (and are removed), a backslash escapes the next
    /// character (inside double quotes only `"` and `\`, inside single quotes nothing).
    nonisolated static func splitArguments(_ line: String) -> [String] {
        var args = [String]()
        var current = ""
        var inArgument = false
        var quote: Character? = nil
        var escaped = false

        for c in line {
            if escaped {
                // inside double quotes a backslash only escapes " and \ (POSIX)
                if quote == "\"" && c != "\"" && c != "\\" { current.append("\\") }
                current.append(c); escaped = false; inArgument = true
            } else if let q = quote {
                if c == q {
                    quote = nil
                } else if c == "\\" && q == "\"" {
                    escaped = true
                } else {
                    current.append(c)
                }
            } else if c == "\\" {
                escaped = true; inArgument = true
            } else if c == "\"" || c == "'" {
                quote = c; inArgument = true
            } else if c.isWhitespace {
                if inArgument { args.append(current); current = ""; inArgument = false }
            } else {
                current.append(c); inArgument = true
            }
        }
        if escaped { current.append("\\") }
        if inArgument { args.append(current) }
        return args
    }

    /// Starts the quickstart jar. Returns an error message, or nil on success.
    @discardableResult
    static func startInstance(_ instance: AEMInstance) -> String? {

        if isProcessRunning(instance) || instance.status == .running || instance.status == .starting_Stopping {
            return "Instance already started!"
        }

        let task = Process()
        task.executableURL = URL(fileURLWithPath: instance.javaExecutable)
        task.arguments = buildCommandLineArguments(instance)
        task.currentDirectoryURL = URL(fileURLWithPath: instance.path).deletingLastPathComponent()

        // The handlers below run on background threads: they capture only Sendable values.
        let id = instance.id
        let name = instance.name

        // Drain the output continuously. Reading only after exit would block the JVM
        // as soon as the pipe buffer is full.
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
            } else if let text = String(data: data, encoding: .utf8) {
                os_log("[%{public}@] %{public}@", type: .debug, name, text)
            }
        }

        task.terminationHandler = { process in
            let code = process.terminationStatus
            let exited = ObjectIdentifier(process)
            Task { @MainActor in
                // The instance may have been started again meanwhile: only clear our own entry.
                guard let current = processes[id], ObjectIdentifier(current) == exited else {
                    os_log("Old JVM of instance %{public}@ exited with status %d", type: .info, name, code)
                    return
                }
                let expected = stopRequested.remove(id) != nil
                os_log("Instance %{public}@ exited with status %d", type: (code == 0 || expected) ? .info : .error, name, code)
                processes[id] = nil
            }
        }

        do {
            try task.run()
        } catch {
            os_log("Can not start instance: %{public}@", type: .error, error.localizedDescription)
            return error.localizedDescription
        }

        processes[id] = task
        stopRequested.remove(id)
        instance.status = .starting_Stopping
        return nil
    }

    private static func authorizedRequest(_ urlString: String, _ instance: AEMInstance) -> URLRequest? {
        guard let url = URL(string: urlString) else {
            os_log("Invalid URL: %{public}@", type: .error, urlString)
            return nil
        }
        let credential = Data("\(instance.userName):\(instance.password)".utf8).base64EncodedString()
        var request = URLRequest(url: url)
        request.setValue("Basic \(credential)", forHTTPHeaderField: "Authorization")
        return request
    }

    private static func formEncoded(_ params: [(String, String)]) -> Data {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+:/@")
        func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s }
        return Data(params.map { "\(enc($0.0))=\(enc($0.1))" }.joined(separator: "&").utf8)
    }

    /// Enables the DavEx servlet (needed by CRXDE Lite) if it is still disabled. Runs asynchronously.
    static func enableDavex(_ instance: AEMInstance) {
        let base = AEMInstance.getUrlWithContextPath(instance)
        guard let check = authorizedRequest(base + "/crx/server/crx.default/jcr:root/.1.json", instance),
              var enable = authorizedRequest(base + "/apps/system/config/org.apache.sling.jcr.davex.impl.servlets.SlingDavExServlet", instance)
        else { return }

        enable.httpMethod = "POST"
        enable.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        enable.httpBody = formEncoded([
            ("jcr:primaryType", "sling:OsgiConfig"),
            ("alias", "/crx/server"),
            ("dav.create-absolute-uri", "true"),
            ("dav.create-absolute-uri@TypeHint", "Boolean"),
        ])

        Task {
            do {
                let (_, response) = try await URLSession.shared.data(for: check)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard status == 404 else {
                    os_log("Davex servlet enabled (HTTP %d)", type: .info, status)
                    return
                }
                os_log("Davex servlet disabled, enabling it", type: .info)
                let (_, enableResponse) = try await URLSession.shared.data(for: enable)
                os_log("Enable Davex servlet: HTTP %d", type: .info, (enableResponse as? HTTPURLResponse)?.statusCode ?? 0)
            } catch {
                os_log("Can not enable Davex servlet: %{public}@", type: .error, error.localizedDescription)
            }
        }
    }

    static func stopInstance(_ instance: AEMInstance) {
        let stopUrl = AEMInstance.getUrlWithContextPath(instance) + "/system/console/vmstat?shutdown_type=Stop"
        guard var request = authorizedRequest(stopUrl, instance) else { return }
        request.httpMethod = "POST"

        let id = instance.id
        let name = instance.name
        // The JVM this stop is meant for (nil if the instance was not started by this app)
        let target = processes[id].flatMap { $0.isRunning ? ObjectIdentifier($0) : nil }
        if target != nil {
            stopRequested.insert(id)
            instance.status = .starting_Stopping
        } else {
            instance.status = .notActive
        }

        /// Sends SIGTERM to the JVM if it is still the one this stop was meant for.
        /// SIGTERM runs the JVM shutdown hooks, so the repository is closed cleanly.
        func terminateIfStillRunning(_ reason: StaticString) {
            guard let target, let process = processes[id], ObjectIdentifier(process) == target,
                  process.isRunning else { return }
            os_log(reason, type: .info, name)
            process.terminate()
        }

        Task {
            var accepted = false
            do {
                let (_, response) = try await URLSession.shared.data(for: request)
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                // Redirects are followed, so e.g. a login page would end in 200 as well;
                // the timeout below covers a stop that was answered but not carried out.
                accepted = (200..<300).contains(code)
                if !accepted {
                    os_log("Stop request answered with HTTP %d", type: .error, code)
                }
            } catch {
                os_log("Can not stop instance: %{public}@", type: .error, error.localizedDescription)
            }
            if !accepted {
                // AEM did not accept the stop (e.g. still booting): terminate our own JVM instead.
                terminateIfStillRunning("Stop not accepted, terminating JVM of instance %{public}@")
                return
            }
            try? await Task.sleep(nanoseconds: UInt64(stopTimeout * 1_000_000_000))
            terminateIfStillRunning("JVM of instance %{public}@ did not exit after stop, terminating it")
        }
    }

    /// Polls the instance asynchronously; `onChange` runs on the main actor when the status changed.
    static func checkBundleState(_ instance: AEMInstance, onChange: @escaping @MainActor () -> Void = {}) {
        let felixUrl = AEMInstance.getUrlWithContextPath(instance) + "/system/console/bundles/.json"
        guard var request = authorizedRequest(felixUrl, instance) else { return }
        request.httpMethod = "GET"
        request.timeoutInterval = 3

        Task {
            let polled = await bundleStatus(for: request)
            let newStatus = resolveStatus(polled: polled,
                                          processRunning: isProcessRunning(instance),
                                          stopRequested: stopRequested.contains(instance.id))
            if newStatus != instance.status {
                instance.status = newStatus
                onChange()
            }
        }
    }

    /// Queries the Felix console and maps the result to a status. The network wait does not
    /// block the main actor. (No `@concurrent`, which would require Swift 6.2 / Xcode 26.)
    nonisolated private static func bundleStatus(for request: URLRequest) async -> BundleStatus {
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let status = json["status"] as? String
        else {
            return .notActive
        }
        return (status.contains("resolved") || status.contains("installed")) ? .starting_Stopping : .running
    }
}
