//
//  FolderDetailView.swift
//  PhotoFence
//
//  Created by 이돈혁 on 7/28/26.
//

import SwiftUI

struct FolderDetailView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let folder: SurveyFolder
    let records: [CaptureRecord]
    let thumbnailURL: (CaptureRecord) -> URL?
    let onOpenCamera: () -> Void
    let onExport: () -> Void
    let onDeleteRecord: (CaptureRecord) -> Void
    var isExporting = false

    @State private var pendingDeletion: CaptureRecord?

    private let columns = [
        GridItem(.adaptive(minimum: 148), spacing: 12, alignment: .top)
    ]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: PhotoFenceSpacing.section) {
                folderSummary
                gallerySection
            }
            .padding(.horizontal, PhotoFenceSpacing.page)
            .padding(.top, 12)
            .padding(.bottom, 110)
        }
        .navigationTitle(folder.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            PhotoFencePrimaryButton(
                title: "이 폴더에 촬영",
                systemImage: "camera.fill",
                action: onOpenCamera
            )
            .padding(.horizontal, PhotoFenceSpacing.page)
            .padding(.vertical, 12)
            .background(.ultraThinMaterial)
        }
        .alert(
            "사진을 삭제할까요?",
            isPresented: Binding(
                get: { pendingDeletion != nil },
                set: { if !$0 { pendingDeletion = nil } }
            ),
            presenting: pendingDeletion
        ) { record in
            Button("삭제", role: .destructive) {
                pendingDeletion = nil
                onDeleteRecord(record)
            }
            Button("취소", role: .cancel) {
                pendingDeletion = nil
            }
        } message: { record in
            Text("\(record.fileName)은 이 기기에서 삭제됩니다.")
        }
        .photoFenceScreen()
    }

    private var folderSummary: some View {
        PhotoFenceCard {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("사진 \(records.count)장")
                            .font(.title2.bold())
                            .foregroundStyle(PhotoFenceColors.primaryText)

                        if let lastCapture = records.map(\.capturedAt).max() {
                            Text("최근 촬영 \(lastCapture.formatted(date: .abbreviated, time: .shortened))")
                                .font(.subheadline)
                                .foregroundStyle(PhotoFenceColors.secondaryText)
                        } else {
                            Text("아직 촬영한 사진이 없어요.")
                                .font(.subheadline)
                                .foregroundStyle(PhotoFenceColors.secondaryText)
                        }
                    }

                    Spacer(minLength: 12)

                    Image(systemName: "folder.fill")
                        .font(.title2)
                        .foregroundStyle(PhotoFenceColors.accent)
                        .frame(width: 48, height: 48)
                        .background(PhotoFenceColors.accentWeak)
                        .clipShape(Circle())
                        .accessibilityHidden(true)
                }

                Group {
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 12) {
                            accessibilitySummaryItem(title: "계통번호", value: folder.lineIdentifier)
                            accessibilitySummaryItem(title: "표본번호", value: folder.specimenNumber)
                        }
                    } else {
                        HStack(spacing: 0) {
                            summaryItem(title: "계통번호", value: folder.lineIdentifier)
                            Divider()
                                .overlay(PhotoFenceColors.divider)
                            summaryItem(title: "표본번호", value: folder.specimenNumber)
                        }
                    }
                }
                .accessibilityElement(children: .combine)

                PhotoFenceSecondaryButton(
                    title: isExporting ? "ZIP 만드는 중" : "Windows용 ZIP 내보내기",
                    systemImage: "square.and.arrow.up",
                    isEnabled: !isExporting,
                    isLoading: isExporting,
                    action: onExport
                )
                .accessibilityHint("사진 원본과 manifest 파일을 ZIP으로 묶습니다.")
            }
        }
    }

    private var gallerySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("촬영 사진")
                .font(.title3.bold())
                .foregroundStyle(PhotoFenceColors.primaryText)

            if records.isEmpty {
                PhotoFenceCard {
                    PhotoFenceEmptyState(
                        systemImage: "camera",
                        title: "첫 사진을 촬영해 보세요",
                        message: "사진은 이 폴더에 자동 저장되고 파일명도 바로 정리돼요."
                    )
                }
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                    ForEach(records.sorted { $0.capturedAt > $1.capturedAt }) { record in
                        photoTile(record)
                    }
                }
            }
        }
    }

    private func photoTile(_ record: CaptureRecord) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topTrailing) {
                thumbnail(record)

                Menu {
                    Button("삭제", systemImage: "trash", role: .destructive) {
                        pendingDeletion = record
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.headline)
                        .foregroundStyle(PhotoFenceColors.primaryText)
                        .frame(width: 40, height: 40)
                        .background(.ultraThinMaterial)
                        .clipShape(Circle())
                        .padding(8)
                }
                .accessibilityLabel("\(record.fileName) 사진 메뉴")
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("촬영 \(record.sequence)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PhotoFenceColors.primaryText)

                Text(record.fileName)
                    .font(.caption)
                    .foregroundStyle(PhotoFenceColors.secondaryText)
                    .lineLimit(2)
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 4)
        }
        .padding(8)
        .background(PhotoFenceColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: PhotoFenceRadius.control, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func thumbnail(_ record: CaptureRecord) -> some View {
        LocalThumbnailView(url: thumbnailURL(record))
        .frame(maxWidth: .infinity)
        .aspectRatio(4 / 3, contentMode: .fit)
        .background(PhotoFenceColors.canvas)
        .clipShape(RoundedRectangle(cornerRadius: PhotoFenceRadius.compact, style: .continuous))
        .clipped()
        .accessibilityLabel("\(record.fileName) 미리보기")
    }

    private func summaryItem(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(PhotoFenceColors.secondaryText)
            Text(value)
                .font(.body.weight(.semibold))
                .foregroundStyle(PhotoFenceColors.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func accessibilitySummaryItem(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(PhotoFenceColors.secondaryText)
            Text(value)
                .font(.body.weight(.semibold))
                .foregroundStyle(PhotoFenceColors.primaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct LocalThumbnailView: View {
    let url: URL?

    @State private var image: Image?
    @State private var didFinishLoading = false

    var body: some View {
        Group {
            if let image {
                image
                    .resizable()
                    .scaledToFill()
            } else if didFinishLoading {
                Image(systemName: "photo")
                    .font(.title2)
                    .foregroundStyle(PhotoFenceColors.secondaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView()
                    .tint(PhotoFenceColors.accent)
            }
        }
        .task(id: url) {
            image = nil
            didFinishLoading = false

            guard let url else {
                didFinishLoading = true
                return
            }

            let data = await Task.detached(priority: .utility) {
                try? Data(contentsOf: url)
            }.value

            if let data, let uiImage = UIImage(data: data) {
                image = Image(uiImage: uiImage)
            }
            didFinishLoading = true
        }
    }
}

#Preview("사진 있음") {
    let folder = SurveyFolder(
        displayName: "블루베리",
        lineIdentifier: "BB-12",
        specimenNumber: "S03",
        photoCount: 2
    )

    NavigationStack {
        FolderDetailView(
            folder: folder,
            records: [
                CaptureRecord(
                    id: UUID(),
                    folderID: folder.id,
                    fileName: "BB-12_20260728_S03_01.jpg",
                    capturedAt: .now,
                    timeZoneIdentifier: "Asia/Seoul",
                    sequence: 1,
                    pixelWidth: 4_032,
                    pixelHeight: 3_024,
                    byteCount: 2_400_000,
                    sha256: "preview"
                )
            ],
            thumbnailURL: { _ in nil },
            onOpenCamera: {},
            onExport: {},
            onDeleteRecord: { _ in }
        )
    }
}
