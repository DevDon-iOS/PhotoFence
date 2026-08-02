//
//  CaptureCameraView.swift
//  PhotoFence
//
//  Created by 이돈혁 on 7/28/26.
//

import SwiftUI
import UIKit

struct CaptureCameraView: View {
    let folder: SurveyFolder
    let model: PhotoFenceModel
    let onClose: () -> Void
    let onOpenGallery: () -> Void

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var camera = CameraController()
    @State private var isSaving = false
    @State private var savedMessage: String?
    @State private var gestureStartZoom: CGFloat = 1
    @State private var messageTask: Task<Void, Never>?

    private var latestRecord: CaptureRecord? {
        model.latestRecord(in: folder.id)
    }

    private var zoomFactors: [CGFloat] {
        let candidates: [CGFloat] = [1, 2, 3]
        let available = candidates.filter { camera.zoomRange.contains($0) }
        return available.isEmpty ? [camera.zoomRange.lowerBound] : available
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if camera.state.canShowPreview {
                CameraPreview(
                    captureSession: camera.captureSession,
                    onTapToFocus: camera.focus,
                    onRotationAngleChange: camera.setVideoRotationAngle
                )
                .ignoresSafeArea()
                .simultaneousGesture(zoomGesture)
                .accessibilityLabel("카메라 미리보기")
                .accessibilityHint("화면을 탭해 초점을 맞추고 두 손가락으로 확대할 수 있습니다.")
            } else {
                cameraStateContent
            }

            VStack(spacing: 0) {
                topBar
                if let focusErrorMessage = camera.focusErrorMessage {
                    Text(focusErrorMessage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(.black.opacity(0.62))
                        .clipShape(Capsule())
                        .transition(.opacity)
                        .accessibilityAddTraits(.isStaticText)
                }
                Spacer(minLength: 20)
                if camera.state == .running {
                    captureControls
                }
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .task {
            gestureStartZoom = camera.zoomFactor
            camera.prepareAndStart()
        }
        .onDisappear {
            messageTask?.cancel()
            camera.stop()
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .active:
                camera.resume()
            case .inactive, .background:
                camera.stop()
            @unknown default:
                break
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            cameraIconButton(
                systemName: "xmark",
                accessibilityLabel: "카메라 닫기",
                action: onClose
            )

            Spacer(minLength: 0)

            Label(folder.displayName, systemImage: "folder.fill")
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(minHeight: 40)
                .background(.black.opacity(0.5))
                .clipShape(Capsule())
                .accessibilityLabel("현재 촬영 폴더")
                .accessibilityValue(folder.displayName)

            Spacer(minLength: 0)

            cameraIconButton(
                systemName: camera.flashMode.systemImageName,
                accessibilityLabel: "플래시 \(camera.flashMode.title)",
                action: camera.cycleFlashMode
            )
            .disabled(camera.state != .running)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 28)
        .background(
            LinearGradient(
                colors: [.black.opacity(0.72), .clear],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private var captureControls: some View {
        VStack(spacing: 22) {
            if let savedMessage {
                Text(savedMessage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(.black.opacity(0.62))
                    .clipShape(Capsule())
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    .accessibilityAddTraits(.isStaticText)
            }

            HStack(spacing: 8) {
                ForEach(zoomFactors, id: \.self) { factor in
                    Button {
                        gestureStartZoom = factor
                        camera.setZoomFactor(factor)
                    } label: {
                        Text(zoomTitle(factor))
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(isSelectedZoom(factor) ? .black : .white)
                            .frame(width: 44, height: 44)
                            .background(
                                isSelectedZoom(factor)
                                    ? Color.white
                                    : Color.black.opacity(0.48)
                            )
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("줌 \(zoomTitle(factor))")
                    .accessibilityAddTraits(isSelectedZoom(factor) ? .isSelected : [])
                }
            }

            HStack {
                Button(action: onOpenGallery) {
                    Group {
                        if let latestRecord {
                            LocalThumbnailView(url: model.thumbnailURL(for: latestRecord))
                        } else {
                            Image(systemName: "photo")
                                .font(.title3)
                                .foregroundStyle(.white)
                        }
                    }
                    .frame(width: 54, height: 54)
                    .background(.white.opacity(0.16))
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: PhotoFenceRadius.compact,
                            style: .continuous
                        )
                    )
                    .overlay {
                        RoundedRectangle(
                            cornerRadius: PhotoFenceRadius.compact,
                            style: .continuous
                        )
                        .stroke(.white.opacity(0.75), lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("촬영 사진 보기")

                Spacer()

                Button(action: capturePhoto) {
                    ZStack {
                        Circle()
                            .stroke(.white, lineWidth: 5)
                            .frame(width: 78, height: 78)

                        Circle()
                            .fill(.white)
                            .frame(width: 64, height: 64)
                            .scaleEffect(isSaving ? 0.86 : 1)

                        if isSaving {
                            ProgressView()
                                .tint(.black)
                        }
                    }
                    .frame(width: 88, height: 88)
                }
                .buttonStyle(.plain)
                .disabled(isSaving || camera.isCapturing)
                .accessibilityLabel(isSaving ? "사진 저장 중" : "사진 촬영")
                .accessibilityHint("\(folder.displayName) 폴더에 자동 저장합니다.")

                Spacer()

                Color.clear
                    .frame(width: 54, height: 54)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 28)
        }
        .padding(.top, 28)
        .padding(.bottom, 24)
        .background(
            LinearGradient(
                colors: [.clear, .black.opacity(0.82)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    @ViewBuilder
    private var cameraStateContent: some View {
        VStack(spacing: 18) {
            switch camera.state {
            case .idle, .requestingPermission, .preparing:
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
                Text(
                    camera.state == .requestingPermission
                        ? "카메라 권한을 확인하고 있어요"
                        : "카메라를 준비하고 있어요"
                )
                .foregroundStyle(.white)

            case .denied:
                stateMessage(
                    systemName: "camera.fill",
                    title: "카메라 권한이 필요해요",
                    message: "설정에서 PhotoFence의 카메라 접근을 허용해 주세요."
                )
                Button("설정 열기") {
                    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                    openURL(url)
                }
                .buttonStyle(.borderedProminent)

            case .restricted:
                stateMessage(
                    systemName: "camera.fill",
                    title: "카메라 사용이 제한됐어요",
                    message: "기기의 사용 제한 설정을 확인해 주세요."
                )

            case let .unavailable(message):
                stateMessage(
                    systemName: "camera.slash.fill",
                    title: "카메라를 사용할 수 없어요",
                    message: message
                )

            case let .failed(message):
                stateMessage(
                    systemName: "exclamationmark.triangle.fill",
                    title: "카메라를 다시 준비해 주세요",
                    message: message
                )
                Button("다시 시도", action: camera.prepareAndStart)
                    .buttonStyle(.borderedProminent)

            case .ready, .running:
                EmptyView()
            }
        }
        .multilineTextAlignment(.center)
        .padding(32)
    }

    private func stateMessage(systemName: String, title: String, message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: systemName)
                .font(.system(size: 38))
                .foregroundStyle(.white)
                .accessibilityHidden(true)
            Text(title)
                .font(.title3.bold())
                .foregroundStyle(.white)
            Text(message)
                .font(.body)
                .foregroundStyle(.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func cameraIconButton(
        systemName: String,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.body.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.black.opacity(0.48))
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }

    private var zoomGesture: some Gesture {
        MagnificationGesture()
            .onChanged { scale in
                camera.setZoomFactor(gestureStartZoom * scale)
            }
            .onEnded { _ in
                gestureStartZoom = camera.zoomFactor
            }
    }

    private func capturePhoto() {
        guard !isSaving, !camera.isCapturing else { return }
        isSaving = true

        Task {
            defer { isSaving = false }

            let intent: CaptureIntent
            do {
                intent = try await model.prepareCapture(in: folder.id)
            } catch {
                model.present(error)
                return
            }

            let data: Data
            do {
                data = try await camera.capturePhoto()
            } catch {
                await model.cancelCapture(intent)
                model.present(error)
                return
            }

            do {
                _ = try await model.commitPhoto(data, for: intent)
                showSaveConfirmation()
            } catch {
                model.present(error)
            }
        }
    }

    private func showSaveConfirmation() {
        let photoCount = model.records(in: folder.id).count
        let message = "\(folder.displayName)에 저장했어요 · \(photoCount)장"
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        UIAccessibility.post(notification: .announcement, argument: message)

        messageTask?.cancel()
        withAnimation(reduceMotion ? .linear(duration: 0.15) : .snappy) {
            savedMessage = message
        }
        messageTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.18)) {
                savedMessage = nil
            }
        }
    }

    private func isSelectedZoom(_ factor: CGFloat) -> Bool {
        abs(camera.zoomFactor - factor) < 0.08
    }

    private func zoomTitle(_ factor: CGFloat) -> String {
        factor.rounded() == factor
            ? "\(Int(factor))×"
            : String(format: "%.1f×", factor)
    }
}
