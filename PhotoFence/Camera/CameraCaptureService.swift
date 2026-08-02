//
//  CameraCaptureService.swift
//  PhotoFence
//
//  Created by 이돈혁
//

@preconcurrency import AVFoundation
import Foundation

actor CameraCaptureService {
    nonisolated let captureSession = AVCaptureSession()

    private let photoOutput = AVCapturePhotoOutput()
    private var videoInput: AVCaptureDeviceInput?
    private var captureProcessors: [Int64: PhotoCaptureProcessor] = [:]
    private var isConfigured = false

    func configure() throws -> ClosedRange<CGFloat> {
        if isConfigured, let device = videoInput?.device {
            return zoomRange(for: device)
        }

        captureSession.beginConfiguration()
        defer { captureSession.commitConfiguration() }

        captureSession.sessionPreset = .photo

        guard let camera = Self.preferredBackCamera() else {
            throw CameraCaptureError.noBackCamera
        }

        do {
            let input = try AVCaptureDeviceInput(device: camera)
            guard captureSession.canAddInput(input) else {
                throw CameraCaptureError.cannotAddInput
            }
            captureSession.addInput(input)
            videoInput = input
        } catch let error as CameraCaptureError {
            throw error
        } catch {
            throw CameraCaptureError.captureFailed(error.localizedDescription)
        }

        guard captureSession.canAddOutput(photoOutput) else {
            throw CameraCaptureError.cannotAddOutput
        }
        captureSession.addOutput(photoOutput)

        photoOutput.maxPhotoQualityPrioritization = .quality
        if let largestDimensions = largestPhotoDimensions(for: camera) {
            photoOutput.maxPhotoDimensions = largestDimensions
        }

        isConfigured = true
        return zoomRange(for: camera)
    }

    func startRunning() throws {
        guard isConfigured else {
            throw CameraCaptureError.notPrepared
        }
        guard !captureSession.isRunning else { return }
        captureSession.startRunning()
        guard captureSession.isRunning else {
            throw CameraCaptureError.configurationFailed
        }
    }

    func stopRunning() {
        guard captureSession.isRunning else { return }
        captureSession.stopRunning()
    }

    func capturePhoto(flashMode: CameraFlashMode) async throws -> Data {
        guard isConfigured, captureSession.isRunning else {
            throw CameraCaptureError.notPrepared
        }
        guard photoOutput.availablePhotoCodecTypes.contains(.jpeg) else {
            throw CameraCaptureError.jpegUnavailable
        }

        let settings = AVCapturePhotoSettings(
            format: [AVVideoCodecKey: AVVideoCodecType.jpeg]
        )
        settings.photoQualityPrioritization = .quality

        let dimensions = photoOutput.maxPhotoDimensions
        if dimensions.width > 0, dimensions.height > 0 {
            settings.maxPhotoDimensions = dimensions
        }

        if let device = videoInput?.device,
           device.hasFlash,
           photoOutput.supportedFlashModes.contains(flashMode.captureMode) {
            settings.flashMode = flashMode.captureMode
        } else {
            settings.flashMode = .off
        }

        return try await withCheckedThrowingContinuation { continuation in
            let captureID = settings.uniqueID
            let processor = PhotoCaptureProcessor(
                continuation: continuation,
                completion: { [weak self] in
                    Task {
                        await self?.removeCaptureProcessor(for: captureID)
                    }
                }
            )
            captureProcessors[captureID] = processor
            photoOutput.capturePhoto(with: settings, delegate: processor)
        }
    }

    func setZoomFactor(_ requestedFactor: CGFloat) throws -> CGFloat {
        guard let device = videoInput?.device else {
            throw CameraCaptureError.notPrepared
        }

        let range = zoomRange(for: device)
        let factor = min(max(requestedFactor, range.lowerBound), range.upperBound)

        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = factor
            device.unlockForConfiguration()
            return factor
        } catch {
            throw CameraCaptureError.captureFailed(error.localizedDescription)
        }
    }

    func focus(at devicePoint: CGPoint) throws {
        guard captureSession.isRunning, let device = videoInput?.device else {
            throw CameraCaptureError.notPrepared
        }

        let point = Self.normalizedFocusPoint(devicePoint)
        let focusMode = preferredFocusMode(for: device)
        let exposureMode = preferredExposureMode(for: device)
        let canSetFocusPoint = device.isFocusPointOfInterestSupported && focusMode != nil
        let canSetExposurePoint = device.isExposurePointOfInterestSupported && exposureMode != nil

        guard canSetFocusPoint || canSetExposurePoint else { return }

        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }

            if canSetFocusPoint, let focusMode {
                device.focusPointOfInterest = point
                device.focusMode = focusMode
            }

            if canSetExposurePoint, let exposureMode {
                device.exposurePointOfInterest = point
                device.exposureMode = exposureMode
            }
        } catch {
            throw CameraCaptureError.captureFailed(error.localizedDescription)
        }
    }

    nonisolated static func normalizedFocusPoint(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: min(max(point.x, 0), 1),
            y: min(max(point.y, 0), 1)
        )
    }

    func setVideoRotationAngle(_ angle: CGFloat) {
        guard
            let connection = photoOutput.connection(with: .video),
            connection.isVideoRotationAngleSupported(angle)
        else {
            return
        }
        connection.videoRotationAngle = angle
    }

    private func removeCaptureProcessor(for id: Int64) {
        captureProcessors[id] = nil
    }

    private func largestPhotoDimensions(
        for device: AVCaptureDevice
    ) -> CMVideoDimensions? {
        device.activeFormat.supportedMaxPhotoDimensions.max {
            Int64($0.width) * Int64($0.height) <
                Int64($1.width) * Int64($1.height)
        }
    }

    private func zoomRange(for device: AVCaptureDevice) -> ClosedRange<CGFloat> {
        let minimum = max(device.minAvailableVideoZoomFactor, 1)
        let maximum = max(min(device.maxAvailableVideoZoomFactor, 10), minimum)
        return minimum...maximum
    }

    private func preferredFocusMode(
        for device: AVCaptureDevice
    ) -> AVCaptureDevice.FocusMode? {
        if device.isFocusModeSupported(.continuousAutoFocus) {
            return .continuousAutoFocus
        }
        if device.isFocusModeSupported(.autoFocus) {
            return .autoFocus
        }
        return nil
    }

    private func preferredExposureMode(
        for device: AVCaptureDevice
    ) -> AVCaptureDevice.ExposureMode? {
        if device.isExposureModeSupported(.continuousAutoExposure) {
            return .continuousAutoExposure
        }
        if device.isExposureModeSupported(.autoExpose) {
            return .autoExpose
        }
        return nil
    }

    private static func preferredBackCamera() -> AVCaptureDevice? {
        let discoverySession = AVCaptureDevice.DiscoverySession(
            deviceTypes: [
                .builtInTripleCamera,
                .builtInDualWideCamera,
                .builtInDualCamera,
                .builtInWideAngleCamera
            ],
            mediaType: .video,
            position: .back
        )

        return discoverySession.devices.first
    }
}

private nonisolated final class PhotoCaptureProcessor:
    NSObject,
    AVCapturePhotoCaptureDelegate,
    @unchecked Sendable
{
    private let continuation: CheckedContinuation<Data, Error>
    private let completion: @Sendable () -> Void
    private let lock = NSLock()
    private var processingResult: Result<Data, Error>?
    private var hasFinished = false

    nonisolated init(
        continuation: CheckedContinuation<Data, Error>,
        completion: @escaping @Sendable () -> Void
    ) {
        self.continuation = continuation
        self.completion = completion
    }

    nonisolated func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        let result: Result<Data, Error>
        if let error {
            result = .failure(CameraCaptureError.captureFailed(error.localizedDescription))
        } else if let data = photo.fileDataRepresentation(), !data.isEmpty {
            // Preserve the JPEG container and EXIF metadata produced by AVFoundation.
            result = .success(data)
        } else {
            result = .failure(CameraCaptureError.invalidPhotoData)
        }

        lock.lock()
        if !hasFinished {
            processingResult = result
        }
        lock.unlock()
    }

    nonisolated func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: Error?
    ) {
        if let error {
            finish(.failure(CameraCaptureError.captureFailed(error.localizedDescription)))
            return
        }

        lock.lock()
        let result = processingResult ?? .failure(CameraCaptureError.invalidPhotoData)
        lock.unlock()
        finish(result)
    }

    private nonisolated func finish(_ result: Result<Data, Error>) {
        lock.lock()
        guard !hasFinished else {
            lock.unlock()
            return
        }
        hasFinished = true
        lock.unlock()

        continuation.resume(with: result)
        completion()
    }
}
