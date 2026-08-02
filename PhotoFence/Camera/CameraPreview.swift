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
        focusGesture.cancelsTouchesInView = false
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
            view.showFocusIndicator(at: layerPoint)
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
    private let focusIndicatorLayer = CAShapeLayer()
    private var focusIndicatorGeneration = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureFocusIndicator()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureFocusIndicator()
    }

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

    func showFocusIndicator(at point: CGPoint) {
        let diameter: CGFloat = 72
        let radius = diameter / 2
        let clampedPoint = CGPoint(
            x: min(max(point.x, radius), max(bounds.width - radius, radius)),
            y: min(max(point.y, radius), max(bounds.height - radius, radius))
        )

        focusIndicatorGeneration += 1
        let generation = focusIndicatorGeneration
        focusIndicatorLayer.removeAllAnimations()
        focusIndicatorLayer.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        focusIndicatorLayer.position = clampedPoint
        focusIndicatorLayer.path = UIBezierPath(
            roundedRect: focusIndicatorLayer.bounds.insetBy(dx: 1, dy: 1),
            cornerRadius: 8
        ).cgPath
        focusIndicatorLayer.opacity = 1

        guard !UIAccessibility.isReduceMotionEnabled else {
            hideFocusIndicator(after: 0.8, generation: generation)
            return
        }

        let scaleAnimation = CABasicAnimation(keyPath: "transform.scale")
        scaleAnimation.fromValue = 1.28
        scaleAnimation.toValue = 1
        scaleAnimation.duration = 0.18
        scaleAnimation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        focusIndicatorLayer.add(scaleAnimation, forKey: "focusScale")
        hideFocusIndicator(after: 0.85, generation: generation)
    }

    private func configureFocusIndicator() {
        focusIndicatorLayer.fillColor = UIColor.clear.cgColor
        focusIndicatorLayer.strokeColor = UIColor.systemYellow.cgColor
        focusIndicatorLayer.lineWidth = 2
        focusIndicatorLayer.opacity = 0
        focusIndicatorLayer.shadowColor = UIColor.black.cgColor
        focusIndicatorLayer.shadowOpacity = 0.45
        focusIndicatorLayer.shadowRadius = 2
        focusIndicatorLayer.shadowOffset = .zero
        layer.addSublayer(focusIndicatorLayer)
    }

    private func hideFocusIndicator(after delay: TimeInterval, generation: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, focusIndicatorGeneration == generation else { return }
            CATransaction.begin()
            CATransaction.setAnimationDuration(UIAccessibility.isReduceMotionEnabled ? 0 : 0.2)
            focusIndicatorLayer.opacity = 0
            CATransaction.commit()
        }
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
