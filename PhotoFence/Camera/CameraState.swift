//
//  CameraState.swift
//  PhotoFence
//
//  Created by 이돈혁
//

import AVFoundation
import Foundation

nonisolated enum CameraState: Equatable, Sendable {
    case idle
    case requestingPermission
    case preparing
    case ready
    case running
    case denied
    case restricted
    case unavailable(String)
    case failed(String)

    var canShowPreview: Bool {
        switch self {
        case .ready, .running:
            true
        default:
            false
        }
    }
}

nonisolated enum CameraFlashMode: String, CaseIterable, Identifiable, Sendable {
    case off
    case auto
    case on

    var id: Self { self }

    var systemImageName: String {
        switch self {
        case .off:
            "bolt.slash.fill"
        case .auto:
            "bolt.badge.a.fill"
        case .on:
            "bolt.fill"
        }
    }

    var title: String {
        switch self {
        case .off:
            "끔"
        case .auto:
            "자동"
        case .on:
            "켬"
        }
    }

    var captureMode: AVCaptureDevice.FlashMode {
        switch self {
        case .off:
            .off
        case .auto:
            .auto
        case .on:
            .on
        }
    }
}

nonisolated enum CameraCaptureError: LocalizedError, Sendable {
    case permissionDenied
    case permissionRestricted
    case noBackCamera
    case cannotAddInput
    case cannotAddOutput
    case configurationFailed
    case notPrepared
    case jpegUnavailable
    case invalidPhotoData
    case captureFailed(String)

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            "설정에서 PhotoFence의 카메라 접근을 허용해 주세요."
        case .permissionRestricted:
            "이 기기에서는 카메라 사용이 제한되어 있습니다."
        case .noBackCamera:
            "사용할 수 있는 후면 카메라가 없습니다."
        case .cannotAddInput:
            "카메라 입력을 촬영 세션에 연결하지 못했습니다."
        case .cannotAddOutput:
            "사진 출력을 촬영 세션에 연결하지 못했습니다."
        case .configurationFailed:
            "카메라 촬영 환경을 준비하지 못했습니다."
        case .notPrepared:
            "카메라가 아직 준비되지 않았습니다."
        case .jpegUnavailable:
            "이 기기에서는 JPEG 촬영을 사용할 수 없습니다."
        case .invalidPhotoData:
            "촬영한 사진 데이터를 읽지 못했습니다."
        case let .captureFailed(message):
            "사진 촬영에 실패했습니다. \(message)"
        }
    }
}
