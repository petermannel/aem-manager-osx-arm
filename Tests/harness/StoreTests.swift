import Foundation

@MainActor func runStoreTests() async {
    section("Store: instance list, saving and status")

    let dir = base + "/store-tests"
    try? FileManager.default.removeItem(atPath: dir)
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    let file = URL(fileURLWithPath: dir + "/.aeminstances.bin")

    check(AEMInstance.defaultStorageURL?.lastPathComponent == ".aeminstances.bin", "default storage file name unchanged")

    let store = InstanceStore(fileURL: file)
    check(store.instances.isEmpty, "missing file -> empty store")

    var draft = InstanceDraft.newInstance()
    draft.name = "author"; draft.path = base + "/jar/aem-quickstart-test.jar"
    draft.hostName = "127.0.0.1"; draft.port = String(port); draft.password = "secret"
    let added = store.upsert(draft)
    check(added != nil && store.instances.count == 1, "upsert of a new draft adds an instance")
    check(AEMInstance.loadAEMInstances(from: file).map(\.name) == ["author"], "added instance is saved")
    guard let added else { return }
    check(store.instance(id: added.id) === added, "instance(id:) finds it")

    // Editing a running instance keeps the object and its status
    added.status = .running
    var edit = InstanceDraft(added)
    edit.name = "x2"
    let edited = store.upsert(edit)
    check(edited === added && added.status == .running && added.name == "x2", "upsert keeps status of running instance")
    check(AEMInstance.loadAEMInstances(from: file).map(\.name) == ["x2"], "edit is saved")

    var invalid = InstanceDraft(added)
    invalid.port = "nope"
    check(store.upsert(invalid) == nil && added.port == port, "invalid draft is rejected, nothing changes")

    // pollStatus against the mock
    await control("bundles", "all active")
    added.status = .notActive
    let revision = store.statusRevision
    store.pollStatus()
    check(await waitFor { added.status == .running }, "pollStatus updates the status", added.status.rawValue)
    check(store.statusRevision > revision, "status change bumps statusRevision")
    let r2 = store.statusRevision
    store.statusDidChange()
    check(store.statusRevision == r2 + 1, "statusDidChange bumps statusRevision")

    // A draft whose instance was deleted meanwhile must not bring it back
    let stale = InstanceDraft(added)
    store.delete(id: added.id)
    check(store.instances.isEmpty, "delete removes the instance")
    check(store.upsert(stale) == nil && store.instances.isEmpty, "upsert of deleted id is ignored")
    check(AEMInstance.loadAEMInstances(from: file).isEmpty, "deletion is saved")
    store.delete(id: "unknown")
    check(store.instances.isEmpty, "deleting an unknown id is harmless")

    // A second store on the same file sees what the first saved
    _ = store.upsert(draft)
    check(InstanceStore(fileURL: file).instances.map(\.name) == ["author"], "store loads the saved file")
}
