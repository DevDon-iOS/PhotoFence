//
//  CameraPreview.swift
//  PhotoFence
//
//  Created by 이돈혁
//

@preconcurrency import AVFoundation
import SwiftUI
import UIKit

struct CameraPreview: UIViewRepresentable {
    let captureSession: AVCaptureSession
    var onTapToFocus: (CGPoint) -> Void
    var onRotationAngleChange: (CGFloat) -> Void

    init(
        captureSession: AVCaptureSession,
        onTapToFocus: @escaping (CGPoint) -> Void = { _ in },
        onRotationAngleChange: @escaping (CGFloat) -> Void = { _ in }
    ) {
        self.captureSession = captureSession
        self.onTapToFocus = onTapToFocus
        self.onRotationAngleChange = onRotationAngleChange
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onTapToFocus: onTapToFocus,
            onRotationAngleChange: onRotationAngleChange
        )
    }

    func makeUIView(context: Context) -> CameraPreviewView {
        let view = CameraPreviewView()
        view.previewLayer.session = captureSession
        view.previewLayer.videoGravity = .resizeAspectFill
        view.onRotationAngleChange = context.coordinator.applyRotationAngle

        let focusGesture = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleFocusGesture(_:))
        )
        view.addGestureRecognizer(focusGesture)
        return view
    }

    func updateUIView(_ view: CameraPreviewView, context: Context) {
        if view.previewLayer.session !== captureSession {
            view.previewLayer.session = captureSession
        }
        context.coordinator.onTapToFocus = onTapToFocus
        context.coordinator.onRotationAngleChange = onRotationAngleChange
    }

    static func dismantleUIView(_ view: CameraPreviewView, coordinator: Coordinator) {
        view.previewLayer.session = nil
    }

    final class Coordinator: NSObject {
        var onTapToFocus: (CGPoint) -> Void
        var onRotationAngleChange: (CGFloat) -> Void

        init(
            onTapToFocus: @escaping (CGPoint) -> Void,
            onRotationAngleChange: @escaping (CGFloat) -> Void
        ) {
            self.onTapToFocus = onTapToFocus
            self.onRotationAngleChange = onRotationAngleChange
        }

        @objc
        func handleFocusGesture(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? CameraPreviewView else { return }
            let layerPoint = gesture.location(in: view)
            let devicePoint = view.previewLayer.captureDevicePointConverted(
                fromLayerPoint: layerPoint
            )
            onTapToFocus(devicePoint)
        }

        func applyRotationAngle(_ angle: CGFloat) {
            onRotationAngleChange(angle)
        }
    }
}

final class CameraPreviewView: UIView {
    var onRotationAngleChange: ((CGFloat) -> Void)?
    private var appliedRotationAngle: CGFloat?

    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    var previewLayer: AVCaptureVideoPreviewLayer {
        guard let layer = layer as? AVCaptureVideoPreviewLayer else {
            preconditionFailure("CameraPreviewView requires AVCaptureVideoPreviewLayer.")
        }
        return layer
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard
            let interfaceOrientation = window?.windowScene?.interfaceOrientation,
            let angle = interfaceOrientation.videoRotationAngle,
            appliedRotationAngle != angle
        else {
            return
        }

        if previewLayer.connection?.isVideoRotationAngleSupported(angle) == true {
            previewLayer.connection?.videoRotationAngle = angle
        }
        appliedRotationAngle = angle
        onRotationAngleChange?(angle)
    }
}

private extension UIInterfaceOrientation {
    var videoRotationAngle: CGFloat? {
        switch self {
        case .portrait:
            90
        case .portraitUpsideDown:
            270
        case .landscapeLeft:
            0
        case .landscapeRight:
            180
        default:
            nil
        }
    }
}
