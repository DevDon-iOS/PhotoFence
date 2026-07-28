//
//  PhotoLibraryStoreTests.swift
//  PhotoFenceTests
//
//  Created by 이돈혁 on 7/28/26.
//

import CryptoKit
import Foundation
import Testing
import UIKit
import ZIPFoundation
@testable import PhotoFence

@Suite("Photo library storage")
@MainActor
struct PhotoLibraryStoreTests {
    @Test("동시 예약에서도 촬영 순번과 파일명이 겹치지 않는다")
    func reservesUniqueSequences() async throws {
        let fixture = try StoreFixture()
        defer { fixture.remove() }

        let folder = try await fixture.store.createFolder(
            from: FolderDraft(
                displayName: "블루베리",
                lineIdentifier: "BLUE",
                specimenNumber: "S01"
            ),
            now: fixture.captureDate
        )
        let first = try await fixture.store.prepareCapture(
            in: folder.id,
            capturedAt: fixture.captureDate,
            timeZone: fixture.timeZone
        )
        let second = try await fixture.store.prepareCapture(
            in: folder.id,
            capturedAt: fixture.captureDate,
            timeZone: fixture.timeZone
        )

        #expect(first.sequence == 1)
        #expect(first.fileName == "BLUE_20260723_S01_01.jpg")
        #expect(second.sequence == 2)
        #expect(second.fileName == "BLUE_20260723_S01_02.jpg")

        try await fixture.store.cancelCapture(first)
        try await fixture.store.cancelCapture(second)
    }

    @Test("파일명 날짜와 manifest 시간대가 같은 기준을 사용한다")
    func usesCaptureTimeZoneForFileName() async throws {
        let fixture = try StoreFixture()
        defer { fixture.remove() }
        let previousDayTimeZone = try #require(TimeZone(secondsFromGMT: -12 * 60 * 60))

        let folder = try await fixture.store.createFolder(
            from: FolderDraft(
                displayName: "블루베리",
                lineIdentifier: "BLUE",
                specimenNumber: "S01"
            ),
            now: fixture.captureDate
        )
        let intent = try await fixture.store.prepareCapture(
            in: folder.id,
            capturedAt: fixture.captureDate,
            timeZone: previousDayTimeZone
        )

        #expect(intent.fileName == "BLUE_20260722_S01_01.jpg")
        #expect(intent.timeZoneIdentifier == previousDayTimeZone.identifier)
        try await fixture.store.cancelCapture(intent)
    }

    @Test("취소한 촬영 intent로는 JPEG를 저장하지 않는다")
    func rejectsCancelledCapture() async throws {
        let fixture = try StoreFixture()
        defer { fixture.remove() }

        let folder = try await fixture.store.createFolder(
            from: FolderDraft(
                displayName: "블루베리",
                lineIdentifier: "BLUE",
                specimenNumber: "S01"
            ),
            now: fixture.captureDate
        )
        let intent = try await fixture.store.prepareCapture(
            in: folder.id,
            capturedAt: fixture.captureDate
        )
        try await fixture.store.cancelCapture(intent)

        do {
            _ = try await fixture.store.commitPhoto(
                makeJPEG(width: 20, height: 20),
                for: intent
            )
            Issue.record("취소된 촬영이 저장되었습니다.")
        } catch let error as PhotoFenceError {
            #expect(error == .captureNotPrepared)
        }
    }

    @Test("초 미만 시각으로 준비한 실촬영 JPEG를 저장한다")
    func storesCapturePreparedAtFractionalSecond() async throws {
        let fixture = try StoreFixture()
        defer { fixture.remove() }
        let capturedAt = Date(timeIntervalSince1970: 1_753_672_800.987_654)

        let folder = try await fixture.store.createFolder(
            from: FolderDraft(
                displayName: "블루베리",
                lineIdentifier: "BLUE",
                specimenNumber: "S01"
            ),
            now: capturedAt
        )
        let intent = try await fixture.store.prepareCapture(
            in: folder.id,
            capturedAt: capturedAt,
            timeZone: fixture.timeZone
        )

        let record = try await fixture.store.commitPhoto(
            makeJPEG(width: 32, height: 24),
            for: intent
        )

        #expect(record.capturedAt == capturedAt)
        #expect(record.fileName == intent.fileName)
    }

    @Test("원본 JPEG와 manifest를 저장하고 Windows ZIP으로 무결하게 반출한다")
    func storesAndExportsJPEG() async throws {
        let fixture = try StoreFixture()
        defer { fixture.remove() }
        let jpeg = try makeJPEG(width: 96, height: 64)

        let folder = try await fixture.store.createFolder(
            from: FolderDraft(
                displayName: "블루베리",
                lineIdentifier: "BLUE",
                specimenNumber: "S01"
            ),
            now: fixture.captureDate
        )
        let intent = try await fixture.store.prepareCapture(
            in: folder.id,
            capturedAt: fixture.captureDate,
            timeZone: fixture.timeZone
        )
        let record = try await fixture.store.commitPhoto(jpeg, for: intent)

        #expect(record.fileName == "BLUE_20260723_S01_01.jpg")
        #expect(record.pixelWidth == 96)
        #expect(record.pixelHeight == 64)
        #expect(record.byteCount == Int64(jpeg.count))
        #expect(record.sha256 == SHA256.hash(data: jpeg).hexString)

        let originalURL = await fixture.store.photoURL(for: record)
        #expect(try Data(contentsOf: originalURL) == jpeg)

        let snapshot = try await fixture.store.load()
        #expect(snapshot.records(for: folder.id) == [record])
        #expect(snapshot.folders.first?.photoCount == 1)

        let manifestURL = fixture.locations.libraryRoot
            .appending(path: "Folders", directoryHint: .isDirectory)
            .appending(path: folder.id.uuidString, directoryHint: .isDirectory)
            .appending(path: "manifest.json")
        let manifest = try decodeManifest(at: manifestURL)
        #expect(manifest.schemaVersion == FolderManifest.currentSchemaVersion)
        #expect(manifest.folder.id == folder.id)
        #expect(manifest.photos == [record])

        let exported = try await fixture.store.exportFolder(folder.id, now: fixture.captureDate)
        #expect(exported.photoCount == 1)
        #expect(exported.url.pathExtension == "zip")
        #expect(exported.byteCount > 0)

        let archive = try Archive(url: exported.url, accessMode: .read)
        let photoPath = "블루베리/\(record.fileName)"
        let manifestPath = "블루베리/manifest.json"
        let entry = try #require(archive[photoPath])
        #expect(archive[manifestPath] != nil)

        var extracted = Data()
        _ = try archive.extract(entry) { chunk in
            extracted.append(chunk)
        }
        #expect(extracted == jpeg)
        #expect(SHA256.hash(data: extracted).hexString == record.sha256)
    }

    @Test("삭제하면 원본과 manifest 레코드를 함께 제거한다")
    func deletesPhotoAndRecord() async throws {
        let fixture = try StoreFixture()
        defer { fixture.remove() }
        let jpeg = try makeJPEG(width: 40, height: 30)

        let folder = try await fixture.store.createFolder(
            from: FolderDraft(
                displayName: "딸기",
                lineIdentifier: "STRAWBERRY",
                specimenNumber: "S02"
            ),
            now: fixture.captureDate
        )
        let intent = try await fixture.store.prepareCapture(
            in: folder.id,
            capturedAt: fixture.captureDate
        )
        let record = try await fixture.store.commitPhoto(jpeg, for: intent)
        let originalURL = await fixture.store.photoURL(for: record)

        try await fixture.store.deleteRecord(record.id, in: folder.id)

        #expect(!FileManager.default.fileExists(atPath: originalURL.path))
        let snapshot = try await fixture.store.load()
        #expect(snapshot.records(for: folder.id).isEmpty)
        #expect(snapshot.folders.first?.photoCount == 0)

        let nextIntent = try await fixture.store.prepareCapture(
            in: folder.id,
            capturedAt: fixture.captureDate
        )
        #expect(nextIntent.sequence == 2)
        #expect(nextIntent.fileName == "STRAWBERRY_20260723_S02_02.jpg")
        try await fixture.store.cancelCapture(nextIntent)
    }

    @Test("불완전한 JPEG partial은 다음 실행에서 정리하고 라이브러리를 연다")
    func removesInvalidPartialDuringRecovery() async throws {
        let fixture = try StoreFixture()
        defer { fixture.remove() }

        let folder = try await fixture.store.createFolder(
            from: FolderDraft(
                displayName: "감자",
                lineIdentifier: "POTATO",
                specimenNumber: "S03"
            ),
            now: fixture.captureDate
        )
        let intent = try await fixture.store.prepareCapture(
            in: folder.id,
            capturedAt: fixture.captureDate
        )
        let partialURL = fixture.locations.libraryRoot
            .appending(path: "Folders", directoryHint: .isDirectory)
            .appending(path: folder.id.uuidString, directoryHint: .isDirectory)
            .appending(path: ".\(intent.id.uuidString).partial")
        let jpeg = try makeJPEG(width: 48, height: 32)
        try Data(jpeg.dropLast(2)).write(to: partialURL)

        let reloadedStore = PhotoLibraryStore(
            locations: fixture.locations,
            calendar: fixture.calendar
        )
        let snapshot = try await reloadedStore.load()

        #expect(snapshot.records(for: folder.id).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: partialURL.path))
        let pendingURL = fixture.locations.libraryRoot
            .appending(path: "Pending", directoryHint: .isDirectory)
            .appending(path: "\(intent.id.uuidString).json")
        #expect(!FileManager.default.fileExists(atPath: pendingURL.path))
    }

    @Test("삭제 도중 종료되면 journal을 사용해 원본을 복원한다")
    func restoresInterruptedDeletion() async throws {
        let fixture = try StoreFixture()
        defer { fixture.remove() }
        let jpeg = try makeJPEG(width: 48, height: 32)

        let folder = try await fixture.store.createFolder(
            from: FolderDraft(
                displayName: "고구마",
                lineIdentifier: "SWEETPOTATO",
                specimenNumber: "S04"
            ),
            now: fixture.captureDate
        )
        let intent = try await fixture.store.prepareCapture(
            in: folder.id,
            capturedAt: fixture.captureDate
        )
        let record = try await fixture.store.commitPhoto(jpeg, for: intent)
        let originalURL = await fixture.store.photoURL(for: record)

        let trashName = "\(UUID().uuidString)-\(record.fileName)"
        let trashURL = fixture.locations.libraryRoot
            .appending(path: "Trash", directoryHint: .isDirectory)
            .appending(path: folder.id.uuidString, directoryHint: .isDirectory)
            .appending(path: trashName)
        try FileManager.default.moveItem(at: originalURL, to: trashURL)

        let deletion = TestPendingDeletion(
            id: UUID(),
            record: record,
            photoTrashName: trashName,
            thumbnailTrashName: "\(UUID().uuidString)-thumbnail.jpg",
            requestedAt: fixture.captureDate
        )
        let journalURL = fixture.locations.libraryRoot
            .appending(path: "PendingDeletions", directoryHint: .isDirectory)
            .appending(path: "\(deletion.id.uuidString).json")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(deletion).write(to: journalURL, options: .atomic)

        let reloadedStore = PhotoLibraryStore(
            locations: fixture.locations,
            calendar: fixture.calendar
        )
        let snapshot = try await reloadedStore.load()

        #expect(snapshot.records(for: folder.id) == [record])
        #expect(try Data(contentsOf: originalURL) == jpeg)
        #expect(!FileManager.default.fileExists(atPath: trashURL.path))
        #expect(!FileManager.default.fileExists(atPath: journalURL.path))
    }

    private func makeJPEG(width: Int, height: Int) throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(
            size: CGSize(width: width, height: height),
            format: format
        )
        let image = renderer.image { context in
            UIColor(red: 0.15, green: 0.3, blue: 0.8, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        return try #require(image.jpegData(compressionQuality: 0.96))
    }

    private func decodeManifest(at url: URL) throws -> FolderManifest {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(FolderManifest.self, from: Data(contentsOf: url))
    }
}

private struct StoreFixture {
    let root: URL
    let locations: StorageLocations
    let calendar: Calendar
    let timeZone: TimeZone
    let captureDate: Date
    let store: PhotoLibraryStore

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appending(path: "PhotoFenceTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        locations = StorageLocations(
            libraryRoot: root.appending(path: "Library", directoryHint: .isDirectory),
            exportRoot: root.appending(path: "Exports", directoryHint: .isDirectory)
        )
        timeZone = try #require(TimeZone(secondsFromGMT: 0))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.calendar = calendar
        captureDate = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 7, day: 23, hour: 9))
        )
        store = PhotoLibraryStore(locations: locations, calendar: calendar)
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}

private struct TestPendingDeletion: Codable {
    let id: UUID
    let record: CaptureRecord
    let photoTrashName: String
    let thumbnailTrashName: String
    let requestedAt: Date
}

private nonisolated extension Digest {
    var hexString: String {
        map { String(format: "%02x", $0) }.joined()
    }
}
