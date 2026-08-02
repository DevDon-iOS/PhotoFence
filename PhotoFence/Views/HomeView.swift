//
//  HomeView.swift
//  PhotoFence
//
//  Created by 이돈혁 on 7/28/26.
//

import SwiftUI

struct HomeView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let folders: [SurveyFolder]
    let selectedFolderID: UUID?
    let onSelectFolder: (SurveyFolder) -> Void
    let onCreateFolder: () -> Void
    let onOpenFolder: (SurveyFolder) -> Void
    let onOpenCamera: (SurveyFolder) -> Void

    private var selectedFolder: SurveyFolder? {
        folders.first { $0.id == selectedFolderID }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: PhotoFenceSpacing.section) {
                titleSection

                if let selectedFolder {
                    activeFolderCard(selectedFolder)
                } else {
                    noActiveFolderCard
                }

                folderSection
            }
            .padding(.horizontal, PhotoFenceSpacing.page)
            .padding(.top, 12)
            .padding(.bottom, 36)
        }
        .navigationTitle("PhotoFence")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onCreateFolder) {
                    Image(systemName: "folder.badge.plus")
                        .fontWeight(.semibold)
                }
                .accessibilityLabel("새 촬영 폴더 만들기")
            }
        }
        .photoFenceScreen()
    }

    private var titleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("촬영 폴더를 선택하세요")
                .font(.largeTitle.bold())
                .foregroundStyle(PhotoFenceColors.primaryText)

            Text("폴더를 고르면 이후 사진이 같은 규칙으로 정리돼요.")
                .font(.body)
                .foregroundStyle(PhotoFenceColors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func activeFolderCard(_ folder: SurveyFolder) -> some View {
        PhotoFenceCard {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        PhotoFenceStatusPill(title: "현재 촬영 폴더", systemImage: "checkmark")

                        Text(folder.displayName)
                            .font(.title2.bold())
                            .foregroundStyle(PhotoFenceColors.primaryText)
                            .lineLimit(2)
                    }

                    Spacer(minLength: 12)

                    Button {
                        onOpenFolder(folder)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.headline)
                            .foregroundStyle(PhotoFenceColors.secondaryText)
                            .frame(width: 44, height: 44)
                            .background(PhotoFenceColors.canvas)
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("\(folder.displayName) 폴더 열기")
                }

                folderMetadata(folder)

                PhotoFencePrimaryButton(
                    title: "사진 촬영",
                    systemImage: "camera.fill"
                ) {
                    onOpenCamera(folder)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var noActiveFolderCard: some View {
        PhotoFenceCard {
            VStack(spacing: 20) {
                PhotoFenceEmptyState(
                    systemImage: "folder.badge.questionmark",
                    title: folders.isEmpty ? "촬영 폴더가 없어요" : "촬영 폴더를 선택해 주세요",
                    message: folders.isEmpty
                        ? "계통번호와 표본번호를 등록하면 바로 촬영할 수 있어요."
                        : "아래 목록에서 사진을 저장할 폴더를 골라 주세요."
                )

                if folders.isEmpty {
                    PhotoFencePrimaryButton(
                        title: "첫 폴더 만들기",
                        systemImage: "plus"
                    ) {
                        onCreateFolder()
                    }
                }
            }
        }
    }

    private var folderSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("조사 폴더")
                    .font(.title3.bold())
                    .foregroundStyle(PhotoFenceColors.primaryText)

                Spacer()

                Text("\(folders.count)개")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(PhotoFenceColors.secondaryText)
            }

            if folders.isEmpty {
                Text("새 폴더를 만들면 이곳에서 촬영 대상을 바꿀 수 있어요.")
                    .font(.subheadline)
                    .foregroundStyle(PhotoFenceColors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(folders) { folder in
                    folderRow(folder)
                }
            }

            if !folders.isEmpty {
                PhotoFenceSecondaryButton(
                    title: "새 폴더 만들기",
                    systemImage: "folder.badge.plus"
                ) {
                    onCreateFolder()
                }
            }
        }
    }

    private func folderRow(_ folder: SurveyFolder) -> some View {
        let isSelected = folder.id == selectedFolderID

        return HStack(spacing: 8) {
            Button {
                onSelectFolder(folder)
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isSelected ? PhotoFenceColors.accent : PhotoFenceColors.secondaryText)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 5) {
                        Text(folder.displayName)
                            .font(.headline)
                            .foregroundStyle(PhotoFenceColors.primaryText)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)

                        Text("\(folder.lineIdentifier) · \(folder.specimenNumber) · 사진 \(folder.photoCount)장")
                            .font(.subheadline)
                            .foregroundStyle(PhotoFenceColors.secondaryText)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                    }

                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(folder.displayName), 사진 \(folder.photoCount)장")
            .accessibilityValue(isSelected ? "현재 촬영 폴더" : "선택되지 않음")
            .accessibilityHint("이 폴더를 촬영 폴더로 선택합니다.")

            Button {
                onOpenFolder(folder)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.subheadline.bold())
                    .foregroundStyle(PhotoFenceColors.secondaryText)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(folder.displayName) 폴더 열기")
        }
        .padding(PhotoFenceSpacing.card)
        .background(isSelected ? PhotoFenceColors.accentWeak : PhotoFenceColors.surface)
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: PhotoFenceRadius.card, style: .continuous)
                    .stroke(PhotoFenceColors.accent.opacity(0.35), lineWidth: 1)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: PhotoFenceRadius.card, style: .continuous))
    }

    private func folderMetadata(_ folder: SurveyFolder) -> some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    accessibilityMetadataItem(title: "계통번호", value: folder.lineIdentifier)
                    accessibilityMetadataItem(title: "표본번호", value: folder.specimenNumber)
                    accessibilityMetadataItem(title: "사진", value: "\(folder.photoCount)장")
                }
            } else {
                HStack(spacing: 0) {
                    metadataItem(title: "계통번호", value: folder.lineIdentifier)
                    Divider()
                        .overlay(PhotoFenceColors.divider)
                    metadataItem(title: "표본번호", value: folder.specimenNumber)
                    Divider()
                        .overlay(PhotoFenceColors.divider)
                    metadataItem(title: "사진", value: "\(folder.photoCount)장")
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func metadataItem(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(PhotoFenceColors.secondaryText)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PhotoFenceColors.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
    }

    private func accessibilityMetadataItem(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption)
                .foregroundStyle(PhotoFenceColors.secondaryText)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PhotoFenceColors.primaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

#Preview("선택된 폴더") {
    let blueberry = SurveyFolder(
        displayName: "블루베리",
        lineIdentifier: "BB-12",
        specimenNumber: "S03",
        photoCount: 18
    )

    NavigationStack {
        HomeView(
            folders: [
                blueberry,
                SurveyFolder(
                    displayName: "산수유",
                    lineIdentifier: "CS-02",
                    specimenNumber: "S01",
                    photoCount: 7
                )
            ],
            selectedFolderID: blueberry.id,
            onSelectFolder: { _ in },
            onCreateFolder: {},
            onOpenFolder: { _ in },
            onOpenCamera: { _ in }
        )
    }
}

#Preview("빈 폴더") {
    NavigationStack {
        HomeView(
            folders: [],
            selectedFolderID: nil,
            onSelectFolder: { _ in },
            onCreateFolder: {},
            onOpenFolder: { _ in },
            onOpenCamera: { _ in }
        )
    }
}
