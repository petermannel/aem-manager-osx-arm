//
//  InstanceStore.swift
//  aem-manager-osx
//
//  The instance list of the app: loading, saving, editing and status polling in one place.
//  Windows and status bar items observe it.
//

import Combine
import Foundation

@MainActor
final class InstanceStore: ObservableObject {

    @Published private(set) var instances: [AEMInstance]
    /// Increases whenever the status of an instance changed.
    @Published private(set) var statusRevision = 0
    /// Set when the instance list could not be written; the UI tells the user.
    @Published private(set) var saveError: String?

    let fileURL: URL

    init(fileURL: URL) {
        self.fileURL = fileURL
        instances = AEMInstance.loadAEMInstances(from: fileURL)
    }

    func instance(id: String) -> AEMInstance? {
        return instances.first { $0.id == id }
    }

    /// Saves a draft: a draft without id becomes a new instance, a draft with a known id updates
    /// that same instance (its status is kept). Returns nil for an invalid draft or an id that
    /// no longer exists (deleted meanwhile); nothing is changed then.
    @discardableResult
    func upsert(_ draft: InstanceDraft) -> AEMInstance? {
        guard draft.isValid else { return nil }
        let instance: AEMInstance
        if let id = draft.id {
            guard let existing = self.instance(id: id) else { return nil }
            instance = existing
            draft.apply(to: instance)
            instances = instances      // publish the change
        } else {
            instance = AEMInstance()
            draft.apply(to: instance)
            instances.append(instance)
        }
        save()
        return instance
    }

    /// True while a JVM this app started for the instance is still alive.
    func isProcessRunning(id: String) -> Bool {
        guard let instance = instance(id: id) else { return false }
        return AemActions.isProcessRunning(instance)
    }

    /// Removes the instance. A JVM this app started for it is stopped first,
    /// because once the instance is gone nothing in the app could stop it.
    func delete(id: String) {
        guard let instance = instance(id: id) else { return }
        if AemActions.isProcessRunning(instance) {
            AemActions.stopInstance(instance)
        }
        instances.removeAll { $0.id == id }
        save()
    }

    /// Polls every instance; a changed status bumps `statusRevision`.
    func pollStatus() {
        for instance in instances {
            AemActions.checkBundleState(instance) { [weak self] in
                self?.statusDidChange()
            }
        }
    }

    /// To be called after a status was changed directly (start, stop).
    func statusDidChange() {
        statusRevision += 1
    }

    func clearSaveError() {
        saveError = nil
    }

    private func save() {
        if AEMInstance.save(instances, to: fileURL) {
            saveError = nil
        } else {
            saveError = "Your changes could not be saved to \(fileURL.path). They are kept until AEM Manager quits."
        }
    }
}
