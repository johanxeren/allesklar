import Observation
import Photos
import SwiftUI

@MainActor
@Observable
final class AppModel {
    enum Phase: Equatable {
        case loading, needsPermission, denied, ready
        case failed(String)
    }

    private(set) var phase = Phase.loading
    private(set) var months: [MonthSummary] = []
    private(set) var marked = MarkedSummary(count: 0, bytes: 0, unknownSizes: 0)
    private(set) var totals = Totals(deletedCount: 0, freedBytes: 0)
    private(set) var hasLimitedAccess = false
    /// Goes up whenever the photo library was read again.
    private(set) var libraryVersion = 0
    private(set) var isDeleting = false

    private(set) var errorMessage: String?
    var hasError: Bool {
        get { errorMessage != nil }
        set { if !newValue { errorMessage = nil } }
    }

    @ObservationIgnored private var cleaner: Cleaner?
    @ObservationIgnored private var assets: [String: PHAsset] = [:]
    @ObservationIgnored private var observer: PhotoLibraryObserver?
    @ObservationIgnored private var pendingReload: Task<Void, Never>?

    // MARK: Start and access

    func start() async {
        guard cleaner == nil else { return }
        do {
            let folder = URL.applicationSupportDirectory.appending(path: "Progress")
            cleaner = try Cleaner.open(path: folder.appending(path: "journal.jsonl").path)
        } catch {
            phase = .failed(error.localizedDescription)
            return
        }
        await refreshAccess()
    }

    func requestAccess() async {
        _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        await refreshAccess()
    }

    func refreshAccess() async {
        guard cleaner != nil else { return }
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        hasLimitedAccess = status == .limited
        switch status {
        case .authorized, .limited:
            guard observer == nil else { return }
            observer = PhotoLibraryObserver { [weak self] in
                Task { @MainActor in self?.scheduleReload() }
            }
            await reload()
        case .notDetermined:
            phase = .needsPermission
        default:
            phase = .denied
        }
    }

    /// iCloud can report many changes in a row, so they are handled together.
    private func scheduleReload() {
        pendingReload?.cancel()
        pendingReload = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await reload()
        }
    }

    private func reload() async {
        guard let cleaner else { return }
        assets = await Task.detached(priority: .userInitiated) {
            let loaded = PhotoLibrary.loadAssets()
            cleaner.setLibrary(assets: PhotoLibrary.describe(loaded, calendar: .current))
            return Dictionary(loaded.map { ($0.localIdentifier, $0) }) { first, _ in first }
        }.value
        libraryVersion += 1
        refreshSummaries()
        phase = .ready
        await measure(cleaner.markedWithoutSize())
    }

    private func refreshSummaries() {
        guard let cleaner else { return }
        months = cleaner.months()
        marked = cleaner.markedSummary()
        totals = cleaner.totals()
    }

    // MARK: Swiping

    func asset(_ id: String) -> PHAsset? { assets[id] }

    func undecided(in month: UInt32, limit: UInt32) -> [String] {
        cleaner?.undecided(month: month, limit: limit) ?? []
    }

    func canUndo(in month: UInt32) -> Bool {
        cleaner?.canUndo(month: month) ?? false
    }

    func decide(_ id: String, _ choice: Choice) {
        perform { try $0.decide(id: id, choice: choice) }
        if choice == .delete {
            Task { await measure([id]) }
        }
    }

    func undo(in month: UInt32) -> String? {
        perform { try $0.undo(month: month) } ?? nil
    }

    func resetMonth(_ month: UInt32) {
        perform { try $0.resetMonth(month: month) }
    }

    // MARK: Deletion list

    func markedIDs() -> [String] { cleaner?.marked() ?? [] }

    func restore(_ id: String) {
        perform { try $0.restore(id: id) }
    }

    func deleteMarked() async {
        guard !isDeleting else { return }
        isDeleting = true
        defer { isDeleting = false }

        let doomed = markedIDs().compactMap { assets[$0] }.filter { $0.canPerform(.delete) }
        guard !doomed.isEmpty else {
            errorMessage = "Diese Fotos lassen sich nicht löschen."
            return
        }
        do {
            guard try await PhotoLibrary.delete(doomed) else { return }
            perform { try $0.confirmDeleted(ids: doomed.map(\.localIdentifier)) }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Looks up file sizes in the background, because this can be slow.
    private func measure(_ ids: [String]) async {
        guard let cleaner else { return }
        let targets = ids.compactMap { assets[$0] }
        guard !targets.isEmpty else { return }
        await Task.detached(priority: .utility) {
            for asset in targets {
                if let size = PhotoLibrary.fileSize(of: asset) {
                    // Only the size display suffers if this cannot be saved.
                    try? cleaner.setSize(id: asset.localIdentifier, bytes: size)
                }
            }
        }.value
        marked = cleaner.markedSummary()
    }

    @discardableResult
    private func perform<T>(_ action: (Cleaner) throws -> T) -> T? {
        guard let cleaner else { return nil }
        defer { refreshSummaries() }
        do {
            return try action(cleaner)
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }
}
