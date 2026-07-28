//
//  StorageLocations.swift
//  PhotoFence
//
//  Created by 이돈혁 on 7/28/26.
//

import Foundation

nonisolated struct StorageLocations: Sendable {
    let libraryRoot: URL
    let exportRoot: URL

    static func live(fileManager: FileManager = .default) throws -> StorageLocations {
        guard
            let applicationSupport = fileManager.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            ).first,
            let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
        else {
            throw PhotoFenceError.storageUnavailable
        }

        return StorageLocations(
            libraryRoot: applicationSupport.appending(
                path: "PhotoFence",
                directoryHint: .isDirectory
            ),
            exportRoot: documents.appending(
                path: "PhotoFenceExports",
                directoryHint: .isDirectory
            )
        )
    }
}
