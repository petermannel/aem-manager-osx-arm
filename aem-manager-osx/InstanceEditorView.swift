//
//  InstanceEditorView.swift
//  aem-manager-osx
//
//  Editor for one AEM instance: a sectioned form that validates every field as you type.
//

import SwiftUI
import UniformTypeIdentifiers

struct InstanceEditorView: View {

    @State private var draft: InstanceDraft
    private let onSave: (InstanceDraft) -> Void
    private let onCancel: () -> Void

    init(draft: InstanceDraft, onSave: @escaping (InstanceDraft) -> Void, onCancel: @escaping () -> Void) {
        _draft = State(initialValue: draft)
        self.onSave = onSave
        self.onCancel = onCancel
    }

    private var errors: [InstanceDraft.Field: String] { draft.validationErrors }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section(header: SectionHeader("General")) {
                    field("Name", text: $draft.name, error: .name)
                    field("Host", text: $draft.hostName, error: .hostName)
                    field("Port", text: $draft.port, error: .port)
                    field("Context Path", text: $draft.contextPath, prompt: "/")
                    Picker("Run Mode", selection: $draft.runMode) {
                        Text("Author").tag(RunMode.Author)
                        Text("Publish").tag(RunMode.Publish)
                    }
                    .pickerStyle(.segmented)
                    Toggle("Install sample content on first start", isOn: $draft.sampleContent)
                }

                Section(header: SectionHeader("Quickstart & Java")) {
                    fileField("Quickstart Jar", text: $draft.path, error: .path, jarOnly: true)
                    fileField("Java", text: $draft.javaExecutable, error: nil, jarOnly: false)
                    field("User", text: $draft.userName)
                    SecureField("Password", text: $draft.password)
                    field("Heap Min (MB)", text: $draft.heapMin, error: .heapMin)
                    field("Heap Max (MB)", text: $draft.heapMax, error: .heapMax)
                }

                Section(header: SectionHeader("Debugging")) {
                    toggledPort("JVM Debugging", isOn: $draft.jvmDebug, port: $draft.jvmDebugPort, error: .jvmDebugPort)
                    toggledPort("JProfiler", isOn: $draft.jProfiler, port: $draft.jProfilerPort, error: .jProfilerPort)
                    toggledPort("JConsole (JMX)", isOn: $draft.jConsole, port: $draft.jConsolePort, error: .jConsolePort)
                    Toggle("Custom JVM arguments", isOn: $draft.customJVMArgsActive)
                    TextField("JVM arguments", text: $draft.customJVMArgs, prompt: Text("-Dfoo=bar -Xss2m"))
                        .disabled(!draft.customJVMArgsActive)
                        .labelsHidden()
                }

                Section(header: SectionHeader("Menu Bar & Startup")) {
                    Toggle("Show icon in menu bar", isOn: $draft.showIcon)
                    Picker("Icon number", selection: $draft.iconNumber) {
                        ForEach(1...8, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .disabled(!draft.showIcon)
                    Toggle("Show process window", isOn: $draft.showProcess)
                    Toggle("Open browser after start", isOn: $draft.openBrowser)
                }
            }
            .modifier(GroupedFormStyle())
            .padding(.horizontal, 4)

            Divider()
            HStack {
                if !draft.isValid {
                    Label("Please fix the marked fields", systemImage: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                        .font(.callout)
                }
                Spacer()
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Save") { onSave(draft) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!draft.isValid)
            }
            .padding(12)
        }
        .frame(minWidth: 520, minHeight: 560)
    }

    // MARK: building blocks

    private func field(_ title: String, text: Binding<String>, error: InstanceDraft.Field? = nil, prompt: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            TextField(title, text: text, prompt: prompt.map { Text($0) })
            errorText(error)
        }
    }

    private func fileField(_ title: String, text: Binding<String>, error: InstanceDraft.Field?, jarOnly: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                TextField(title, text: text)
                Button("Choose…") {
                    if let path = chooseFile(jarOnly: jarOnly) { text.wrappedValue = path }
                }
            }
            errorText(error)
        }
    }

    private func toggledPort(_ title: String, isOn: Binding<Bool>, port: Binding<String>, error: InstanceDraft.Field) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Toggle(title, isOn: isOn)
                Spacer()
                TextField("Port", text: port)
                    .frame(width: 80)
                    .disabled(!isOn.wrappedValue)
                    .labelsHidden()
            }
            errorText(error)
        }
    }

    @ViewBuilder
    private func errorText(_ field: InstanceDraft.Field?) -> some View {
        if let field, let message = errors[field] {
            Text(message)
                .font(.caption)
                .foregroundColor(.red)
        }
    }

    private func chooseFile(jarOnly: Bool) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.resolvesAliases = true
        if jarOnly, let jar = UTType(filenameExtension: "jar") {
            panel.allowedContentTypes = [jar]
        }
        return panel.runModal() == .OK ? panel.url?.path : nil
    }
}

private struct SectionHeader: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title).font(.headline)
    }
}

/// Grouped form look where available (macOS 13+), plain form on macOS 12.
private struct GroupedFormStyle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 13.0, *) {
            content.formStyle(.grouped)
        } else {
            content.padding()
        }
    }
}

/// Window for one editor. Closes itself after Save or Cancel.
@MainActor
final class EditorWindowController: NSWindowController, NSWindowDelegate {

    /// nil while editing a new instance
    let instanceID: String?
    private var onClose: (() -> Void)?

    init(draft: InstanceDraft, onSave: @escaping (InstanceDraft) -> Void, onClose: @escaping () -> Void = {}) {
        instanceID = draft.id
        self.onClose = onClose
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 640),
                              styleMask: [.titled, .closable, .resizable],
                              backing: .buffered, defer: false)
        window.title = draft.id == nil ? "New Instance" : draft.name
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self

        let view = InstanceEditorView(
            draft: draft,
            onSave: { [weak self] saved in
                onSave(saved)
                self?.close()
            },
            onCancel: { [weak self] in self?.close() })
        window.contentViewController = NSHostingController(rootView: view)
        window.setContentSize(NSSize(width: 560, height: 640))
        window.center()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func windowWillClose(_ notification: Notification) {
        onClose?()
        onClose = nil
    }
}
