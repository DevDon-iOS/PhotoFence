//
//  CameraController.swift
//  PhotoFence
//
//  Created by 이돈혁
//

@preconcurrency import AVFoundation
import Foundation
import Observation

@MainActor
@Observable
final class CameraController {
    private(set) var state: CameraState = .idle
    private(set) var isCapturing = false
    private(set) var zoomFactor: CGFloat = 1
    private(set) var zoomRange: ClosedRange<CGFloat> = 1...1
    private(set) var focusErrorMessage: String?
    var flashMode: CameraFlashMode = .off

    @ObservationIgnored
    private let service: CameraCaptureService

    @ObservationIgnored
    private var preparationTask: Task<Void, Never>?

    @ObservationIgnored
    private var preparationGeneration = 0

    @ObservationIgnored
    private var zoomGeneration = 0

    @ObservationIgnored
    private var focusErrorTask: Task<Void, Never>?

    @ObservationIgnored
    private var focusGeneration = 0

    var captureSession: AVCaptureSession {
        service.captureSession
    }

    init(service: CameraCaptureService = CameraCaptureService()) {
        self.service = service
    }

    deinit {
        preparationTask?.cancel()
        focusErrorTask?.cancel()
        let service = service
        Task {
            await service.stopRunning()
        }
    }

    func prepareAndStart() {
        guard preparationTask == nil else { return }
        preparationGeneration += 1
        let generation = preparationGeneration

        preparationTask = Task { [weak self] in
            guard let self else { return }
            defer {
                if preparationGeneration == generation {
                    preparationTask = nil
                }
            }

            let authorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
            switch authorizationStatus {
            case .authorized:
                await configureAndStart(generation: generation)
            case .notDetermined:
                state = .requestingPermission
                let isGranted = await AVCaptureDevice.requestAccess(for: .video)
                guard
                    !Task.isCancelled,
                    preparationGeneration == generation
                else {
                    return
                }
                if isGranted {
                    await configureAndStart(generation: generation)
                } else {
                    state = .denied
                }
            case .denied:
                state = .denied
            case .restricted:
                state = .restricted
            @unknown default:
                state = .unavailable("카메라 권한 상태를 확인할 수 없습니다.")
            }
        }
    }

    func resume() {
        preparationTask?.cancel()
        preparationTask = nil
        prepareAndStart()
    }

    func stop() {
        preparationTask?.cancel()
        preparationTask = nil
        preparationGeneration += 1
        let generation = preparationGeneration
        preparationTask = Task { [weak self] in
            guard let self else { return }
            defer {
                if preparationGeneration == generation {
                    preparationTask = nil
                }
            }

            guard
                !Task.isCancelled,
                preparationGeneration == generation
            else {
                return
            }
            await service.stopRunning()
            guard
                !Task.isCancelled,
                preparationGeneration == generation
            else {
                return
            }
            if state == .running {
                state = .ready
            }
        }
    }

    func capturePhoto() async throws -> Data {
        guard state == .running, !isCapturing else {
            throw CameraCaptureError.notPrepared
        }

        isCapturing = true
        defer { isCapturing = false }

        do {
            return try await service.capturePhoto(flashMode: flashMode)
        } catch {
            state = .failed(Self.message(for: error))
            throw error
        }
    }

    func setZoomFactor(_ factor: CGFloat) {
        let requestedFactor = min(max(factor, zoomRange.lowerBound), zoomRange.upperBound)
        zoomGeneration += 1
        let generation = zoomGeneration
        zoomFactor = requestedFactor

        Task { [weak self] in
            guard let self else { return }
            do {
                let appliedFactor = try await service.setZoomFactor(requestedFactor)
                guard zoomGeneration == generation else { return }
                zoomFactor = appliedFactor
            } catch {
                guard zoomGeneration == generation else { return }
                state = .failed(Self.message(for: error))
            }
        }
    }

    func focus(at devicePoint: CGPoint) {
        guard state == .running else { return }
        focusGeneration += 1
        let generation = focusGeneration
        focusErrorTask?.cancel()
        focusErrorMessage = nil

        Task { [weak self] in
            guard let self else { return }
            do {
                try await service.focus(at: devicePoint)
            } catch {
                guard
                    state == .running,
                    focusGeneration == generation
                else {
                    return
                }
                presentFocusError()
            }
        }
    }

    func setVideoRotationAngle(_ angle: CGFloat) {
        Task {
            await service.setVideoRotationAngle(angle)
        }
    }

    func cycleFlashMode() {
        let modes = CameraFlashMode.allCases
        guard let index = modes.firstIndex(of: flashMode) else {
            flashMode = .off
            return
        }
        flashMode = modes[(index + 1) % modes.count]
    }

    private func configureAndStart(generation: Int) async {
        state = .preparing

        do {
            let configuredZoomRange = try await service.configure()
            guard
                !Task.isCancelled,
                preparationGeneration == generation
            else {
                return
            }
            zoomRange = configuredZoomRange
            zoomFactor = min(max(1, zoomRange.lowerBound), zoomRange.upperBound)
            state = .ready
            try await service.startRunning()
            guard
                !Task.isCancelled,
                preparationGeneration == generation
            else {
                return
            }
            state = .running
        } catch let error as CameraCaptureError {
            guard
                !Task.isCancelled,
                preparationGeneration == generation
            else {
                return
            }
            state = Self.state(for: error)
        } catch {
            guard
                !Task.isCancelled,
                preparationGeneration == generation
            else {
                return
            }
            state = .failed(error.localizedDescription)
        }
    }

    private static func state(for error: CameraCaptureError) -> CameraState {
        switch error {
        case .permissionDenied:
            .denied
        case .permissionRestricted:
            .restricted
        case .noBackCamera:
            .unavailable(message(for: error))
        default:
            .failed(message(for: error))
        }
    }

    private func presentFocusError() {
        focusErrorMessage = "초점을 맞추지 못했어요. 다시 탭해 주세요."
        focusErrorTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(2))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.focusErrorMessage = nil
        }
    }

    private static func message(for error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}
