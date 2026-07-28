//
//  ContentView.swift
//  PhotoFence
//
//  Created by 이돈혁 on 7/23/26.
//

import SwiftUI

struct ContentView: View {
    private enum Destination: Hashable {
        case folder(UUID)
    }

    @State private var model: PhotoFenceModel
    @State private var path: [Destination] = []
    @State private var isCreatingFolder = false
    @State private var isSubmittingFolder = false
    @State private var cameraFolder: SurveyFolder?
    @State private var pendingCameraFolder: SurveyFolder?
    @State private var exportedArchive: ExportedArchive?

    @MainActor
    init() {
        _model = State(initialValue: PhotoFenceModel())
    }

    @MainActor
    init(model: PhotoFenceModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        @Bindable var model = model

        NavigationStack(path: $path) {
            ZStack {
                HomeView(
                    folders: model.folders,
                    selectedFolderID: model.selectedFolderID,
                    onSelectFolder: model.selectFolder,
                    onCreateFolder: { isCreatingFolder = true },
                    onOpenFolder: { path.append(.folder($0.id)) },
                    onOpenCamera: openCamera
                )
                .allowsHitTesting(!model.isLoading)
                .accessibilityHidden(model.isLoading)

                if model.isLoading {
                    Color.black.opacity(0.08)
                        .ignoresSafeArea()
                        .overlay {
                            ProgressView("사진 보관함 여는 중")
                                .padding(20)
                                .background(.regularMaterial)
                                .clipShape(
                                    RoundedRectangle(
                                        cornerRadius: PhotoFenceRadius.control,
                                        style: .continuous
                                    )
                                )
                                .accessibilityAddTraits(.isModal)
                        }
                }
            }
            .navigationDestination(for: Destination.self) { destination in
                switch destination {
                case let .folder(folderID):
                    folderDetail(folderID)
                }
            }
        }
        .sheet(
            isPresented: $isCreatingFolder,
            onDismiss: {
                if let pendingCameraFolder {
                    self.pendingCameraFolder = nil
                    cameraFolder = pendingCameraFolder
                }
            }
        ) {
            NavigationStack {
                FolderFormView(
                    isSubmitting: isSubmittingFolder,
                    onCancel: { isCreatingFolder = false },
                    onCreate: { draft in
                        guard !isSubmittingFolder else { return }
                        isSubmittingFolder = true
                        Task {
                            defer { isSubmittingFolder = false }
                            guard let folder = await model.createFolder(draft) else { return }
                            pendingCameraFolder = folder
                            isCreatingFolder = false
                        }
                    }
                )
            }
            .interactiveDismissDisabled()
        }
        .fullScreenCover(item: $cameraFolder) { folder in
            CaptureCameraView(
                folder: folder,
                model: model,
                onClose: { cameraFolder = nil },
                onOpenGallery: {
                    cameraFolder = nil
                    if path.last != .folder(folder.id) {
                        path.append(.folder(folder.id))
                    }
                }
            )
        }
        .sheet(item: $exportedArchive) { archive in
            ExportResultView(
                archive: archive,
                onClose: { exportedArchive = nil }
            )
        }
        .alert(item: $model.presentedError) { error in
            Alert(
                title: Text(error.title),
                message: Text(error.message),
                dismissButton: .default(Text("확인"))
            )
        }
        .task {
            await model.load()
        }
        .preferredColorScheme(.light)
    }

    @ViewBuilder
    private func folderDetail(_ folderID: UUID) -> some View {
        if let folder = model.folder(withID: folderID) {
            FolderDetailView(
                folder: folder,
                records: model.records(in: folderID),
                thumbnailURL: model.thumbnailURL,
                onOpenCamera: { openCamera(folder) },
                onExport: {
                    Task {
                        exportedArchive = await model.exportFolder(folderID)
                    }
                },
                onDeleteRecord: { record in
                    Task {
                        await model.deleteRecord(record)
                    }
                },
                isExporting: model.isExporting
            )
        } else {
            ContentUnavailableView(
                "폴더를 찾지 못했어요",
                systemImage: "folder.badge.questionmark",
                description: Text("홈으로 돌아가 촬영 폴더를 다시 선택해 주세요.")
            )
            .photoFenceScreen()
        }
    }

    private func openCamera(_ folder: SurveyFolder) {
        model.selectFolder(folder)
        cameraFolder = folder
    }
}

#Preview("빈 보관함") {
    ContentView(
        model: PhotoFenceModel(
            store: nil,
            userDefaults: UserDefaults(suiteName: "PhotoFencePreview") ?? .standard
        )
    )
}
