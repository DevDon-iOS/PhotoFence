//
//  PhotoFenceModel.swift
//  PhotoFence
//
//  Created by 이돈혁 on 7/28/26.
//

import Foundation
import Observation

@MainActor
@Observable
final class PhotoFenceModel {
    struct PresentedError: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    private(set) var snapshot: LibrarySnapshot = .empty
    private(set) var selectedFolderID: UUID?
    private(set) var thumbnailURLs: [UUID: URL] = [:]
    private(set) var isLoading = false
    private(set) var isExporting = false
    var presentedError: PresentedError?

    @ObservationIgnored
    private let store: PhotoLibraryStore?

    @ObservationIgnored
    private let userDefaults: UserDefaults

    @ObservationIgnored
    private let selectedFolderKey = "selectedSurveyFolderID"

    @ObservationIgnored
    private let initializationError: Error?

    var folders: [SurveyFolder] {
        snapshot.folders
    }

    var selectedFolder: SurveyFolder? {
        folder(withID: selectedFolderID)
    }

    init(
        store: PhotoLibraryStore? = nil,
        userDefaults: UserDefaults = .standard
    ) {
        self.userDefaults = userDefaults
        if let store {
            self.store = store
            initializationError = nil
        } else {
            do {
                self.store = try PhotoLibraryStore.live()
                initializationError = nil
            } catch {
                self.store = nil
                initializationError = error
            }
        }

        if
            let rawValue = userDefaults.string(forKey: selectedFolderKey),
            let folderID = UUID(uuidString: rawValue)
        {
            selectedFolderID = folderID
        }
    }

    func load() async {
        guard !isLoading else { return }
        guard let store else {
            present(initializationError ?? PhotoFenceError.storageUnavailable)
            return
        }

        isLoading = true
        defer { isLoading = false }
        do {
            try await refresh(from: store)
            restoreSelection()
        } catch {
            present(error)
        }
    }

    func selectFolder(_ folder: SurveyFolder) {
        selectedFolderID = folder.id
        userDefaults.set(folder.id.uuidString, forKey: selectedFolderKey)
    }

    func folder(withID id: UUID?) -> SurveyFolder? {
        guard let id else { return nil }
        return snapshot.folders.first { $0.id == id }
    }

    func records(in folderID: UUID) -> [CaptureRecord] {
        snapshot.records(for: folderID)
    }

    func latestRecord(in folderID: UUID) -> CaptureRecord? {
        records(in: folderID).max { $0.capturedAt < $1.capturedAt }
    }

    func thumbnailURL(for record: CaptureRecord) -> URL? {
        thumbnailURLs[record.id]
    }

    func createFolder(_ draft: FolderDraft) async -> SurveyFolder? {
        guard let store else {
            present(initializationError ?? PhotoFenceError.storageUnavailable)
            return nil
        }

        do {
            let createdFolder = try await store.createFolder(from: draft)
            try await refresh(from: store)
            selectFolder(createdFolder)
            return folder(withID: createdFolder.id)
        } catch {
            present(error)
            return nil
        }
    }

    func prepareCapture(in folderID: UUID) async throws -> CaptureIntent {
        guard let store else {
            throw initializationError ?? PhotoFenceError.storageUnavailable
        }
        return try await store.prepareCapture(in: folderID)
    }

    func cancelCapture(_ intent: CaptureIntent) async {
        guard let store else { return }
        do {
            try await store.cancelCapture(intent)
        } catch {
            present(error)
        }
    }

    func commitPhoto(_ data: Data, for intent: CaptureIntent) async throws -> CaptureRecord {
        guard let store else {
            throw initializationError ?? PhotoFenceError.storageUnavailable
        }

        let record = try await store.commitPhoto(data, for: intent)
        try await refresh(from: store)
        return record
    }

    func deleteRecord(_ record: CaptureRecord) async {
        guard let store else {
            present(initializationError ?? PhotoFenceError.storageUnavailable)
            return
        }

        do {
            try await store.deleteRecord(record.id, in: record.folderID)
            try await refresh(from: store)
        } catch {
            present(error)
        }
    }

    func exportFolder(_ folderID: UUID) async -> ExportedArchive? {
        guard !isExporting else { return nil }
        guard let store else {
            present(initializationError ?? PhotoFenceError.storageUnavailable)
            return nil
        }

        isExporting = true
        defer { isExporting = false }
        do {
            return try await store.exportFolder(folderID)
        } catch {
            present(error)
            return nil
        }
    }

    func present(_ error: Error) {
        let message = (error as? LocalizedError)?.errorDescription
            ?? error.localizedDescription
        presentedError = PresentedError(
            title: "작업을 완료하지 못했어요",
            message: message
        )
    }

    private func refresh(from store: PhotoLibraryStore) async throws {
        let newSnapshot = try await store.load()
        var newThumbnailURLs: [UUID: URL] = [:]
        for records in newSnapshot.recordsByFolder.values {
            for record in records {
                newThumbnailURLs[record.id] = await store.thumbnailURL(for: record)
            }
        }
        snapshot = newSnapshot
        thumbnailURLs = newThumbnailURLs
    }

    private func restoreSelection() {
        if let selectedFolderID, folder(withID: selectedFolderID) != nil {
            return
        }
        guard let firstFolder = snapshot.folders.first else {
            selectedFolderID = nil
            userDefaults.removeObject(forKey: selectedFolderKey)
            return
        }
        selectFolder(firstFolder)
    }
}
