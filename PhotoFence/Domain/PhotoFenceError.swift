//
//  PhotoFenceError.swift
//  PhotoFence
//
//  Created by 이돈혁 on 7/28/26.
//

import Foundation

nonisolated enum PhotoFenceError: Error, Equatable, LocalizedError, Sendable {
    case storageUnavailable
    case invalidFolderName
    case invalidLineIdentifier
    case invalidSpecimenNumber
    case folderNotFound
    case captureNotPrepared
    case invalidJPEG
    case fileAlreadyExists
    case missingPhotoFile
    case archiveVerificationFailed
    case libraryCorrupted
    case cameraPermissionDenied
    case cameraUnavailable
    case cameraConfigurationFailed
    case captureFailed

    var errorDescription: String? {
        switch self {
        case .storageUnavailable:
            "사진을 저장할 공간을 준비하지 못했어요."
        case .invalidFolderName:
            "촬영 폴더 이름을 확인해 주세요."
        case .invalidLineIdentifier:
            "계통번호를 확인해 주세요."
        case .invalidSpecimenNumber:
            "표본번호를 확인해 주세요."
        case .folderNotFound:
            "선택한 촬영 폴더를 찾지 못했어요."
        case .captureNotPrepared:
            "촬영 정보를 준비하지 못했어요."
        case .invalidJPEG:
            "촬영 결과가 올바른 JPEG 파일이 아니에요."
        case .fileAlreadyExists:
            "같은 이름의 사진이 이미 있어요."
        case .missingPhotoFile:
            "반출할 사진 파일을 찾지 못했어요."
        case .archiveVerificationFailed:
            "Windows용 ZIP 파일을 확인하지 못했어요."
        case .libraryCorrupted:
            "사진 보관함의 복구가 필요해요. 원본은 삭제하지 않았습니다."
        case .cameraPermissionDenied:
            "카메라 사용 권한이 필요해요."
        case .cameraUnavailable:
            "이 기기에서 카메라를 사용할 수 없어요."
        case .cameraConfigurationFailed:
            "카메라를 준비하지 못했어요."
        case .captureFailed:
            "사진을 촬영하지 못했어요."
        }
    }
}
