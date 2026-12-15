//
//  InstanceListView.swift
//  aem-manager-osx
//
//  Main window content: the instances with a status dot, name, URL and status.
//

import SwiftUI

/// Places an instance can be opened in, shared by the toolbar and the context menu.
enum OpenTarget: CaseIterable {
    case authorPublish, crx, crxde, felixConsole, finder, errorLog, requestLog

    var title: String {
        switch self {
        case .authorPublish: return "Author/Publish"
        case .crx: return "CRX"
        case .crxde: return "CRXDE Lite"
        case .felixConsole: return "Felix Console"
        case .finder: return "Show in Finder"
        case .errorLog: return "Error Log"
        case .requestLog: return "Request Log"
        }
    }

    /// Title in the context menu: "Open …", except for the Finder entry.
    var menuTitle: String {
        self == .finder ? title : "Open \(title)"
    }
}

/// What the list can ask the app to do. Actions that concern one instance get its id.
struct InstanceListActions {
    let add: () -> Void
    let edit: (String) -> Void
    let delete: (String) -> Void
    let start: (String) -> Void
    let stop: (String) -> Void
    let open: (OpenTarget, String) -> Void
}

struct InstanceListView: View {

    @ObservedObject var store: InstanceStore
    @Binding var selection: String?
    let actions: InstanceListActions

    var body: some View {
        Group {
            if store.instances.isEmpty {
                emptyState
            } else {
                list
            }
        }
        .frame(minWidth: 480, minHeight: 260)
    }

    private var list: some View {
        List(selection: $selection) {
            ForEach(store.instances, id: \.id) { instance in
                InstanceRow(name: instance.name,
                            url: AEMInstance.getUrlWithContextPath(instance),
                            status: instance.status)
                    .tag(instance.id)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        selection = instance.id
                        actions.edit(instance.id)
                    }
                    .simultaneousGesture(TapGesture().onEnded { selection = instance.id })
                    .contextMenu { contextMenu(for: instance) }
            }
        }
        .listStyle(.inset(alternatesRowBackgrounds: true))
    }

    @ViewBuilder
    private func contextMenu(for instance: AEMInstance) -> some View {
        let id = instance.id
        Button("Edit…") { actions.edit(id) }
        Button("Delete…") { actions.delete(id) }
        Divider()
        Button("Start Instance") { actions.start(id) }
            .disabled(!InstanceMenu.canStart(instance.status))
        Button("Stop Instance") { actions.stop(id) }
            .disabled(!InstanceMenu.canStop(instance.status))
        Divider()
        ForEach(OpenTarget.allCases, id: \.self) { target in
            Button(target.menuTitle) { actions.open(target, id) }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "cube")
                .font(.system(size: 40))
                .foregroundColor(.secondary)
            Text("No instances")
                .font(.title3)
            Text("Add an AEM quickstart jar to manage it from here and from the menu bar.")
                .font(.callout)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
            Button("Add Instance", action: actions.add)
                .keyboardShortcut(.defaultAction)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// One row. Takes plain values so that SwiftUI notices every change.
private struct InstanceRow: View {
    let name: String
    let url: String
    let status: BundleStatus

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: InstanceIcons.statusDot(status))
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.headline)
                Text(url).font(.subheadline).foregroundColor(.secondary)
            }
            Spacer()
            Text(status.rawValue)
                .font(.callout)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }
}
