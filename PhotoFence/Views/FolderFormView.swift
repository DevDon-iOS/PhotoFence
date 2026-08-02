//
//  FolderFormView.swift
//  PhotoFence
//
//  Created by 이돈혁 on 7/28/26.
//

import SwiftUI

struct FolderFormView: View {
    @State private var draft: FolderDraft

    var isSubmitting = false
    let onCancel: () -> Void
    let onCreate: (FolderDraft) -> Void

    init(
        initialDraft: FolderDraft = FolderDraft(),
        isSubmitting: Bool = false,
        onCancel: @escaping () -> Void,
        onCreate: @escaping (FolderDraft) -> Void
    ) {
        _draft = State(initialValue: initialDraft)
        self.isSubmitting = isSubmitting
        self.onCancel = onCancel
        self.onCreate = onCreate
    }

    private var fileNameExample: String {
        let identifier = draft.lineIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        let specimen = draft.specimenNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        let safeIdentifier = identifier.isEmpty ? "계통번호" : WindowsSafeName.component(from: identifier)
        let safeSpecimen = specimen.isEmpty ? "표본번호" : WindowsSafeName.component(from: specimen)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let components = calendar.dateComponents([.year, .month, .day], from: .now)
        let date = String(
            format: "%04d%02d%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
        return "\(safeIdentifier)_\(date)_\(safeSpecimen)_01.jpg"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PhotoFenceSpacing.section) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("새 촬영 폴더")
                        .font(.largeTitle.bold())
                        .foregroundStyle(PhotoFenceColors.primaryText)

                    Text("한 번 설정하면 촬영할 때마다 같은 파일명 규칙을 사용해요.")
                        .font(.body)
                        .foregroundStyle(PhotoFenceColors.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                PhotoFenceCard {
                    VStack(spacing: 22) {
                        folderField(
                            title: "폴더 이름",
                            message: "현장에서 바로 알아볼 수 있는 이름",
                            placeholder: "예: 블루베리",
                            text: $draft.displayName,
                            contentType: .organizationName
                        )

                        Divider()
                            .overlay(PhotoFenceColors.divider)

                        folderField(
                            title: "계통번호",
                            message: "파일명의 첫 번째 항목",
                            placeholder: "예: BB-12",
                            text: $draft.lineIdentifier
                        )

                        Divider()
                            .overlay(PhotoFenceColors.divider)

                        folderField(
                            title: "표본번호",
                            message: "파일명의 세 번째 항목",
                            placeholder: "예: S03",
                            text: $draft.specimenNumber
                        )
                    }
                }

                PhotoFenceCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("파일명 미리보기", systemImage: "doc.text")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(PhotoFenceColors.accent)

                        Text(fileNameExample)
                            .font(.system(.body, design: .monospaced, weight: .medium))
                            .foregroundStyle(PhotoFenceColors.primaryText)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)

                        Text("촬영 날짜와 순번은 자동으로 입력돼요.")
                            .font(.footnote)
                            .foregroundStyle(PhotoFenceColors.secondaryText)
                    }
                }
            }
            .padding(.horizontal, PhotoFenceSpacing.page)
            .padding(.top, 12)
            .padding(.bottom, 110)
        }
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("취소", action: onCancel)
                    .disabled(isSubmitting)
            }
        }
        .safeAreaInset(edge: .bottom) {
            PhotoFencePrimaryButton(
                title: isSubmitting ? "폴더 만드는 중" : "폴더 만들고 촬영하기",
                systemImage: "folder.badge.plus",
                isEnabled: draft.isValid && !isSubmitting
            ) {
                onCreate(draft)
            }
            .padding(.horizontal, PhotoFenceSpacing.page)
            .padding(.vertical, 12)
            .background(.ultraThinMaterial)
        }
        .photoFenceScreen()
    }

    private func folderField(
        title: String,
        message: String,
        placeholder: String,
        text: Binding<String>,
        contentType: UITextContentType? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title)
                .font(.headline)
                .foregroundStyle(PhotoFenceColors.primaryText)

            Text(message)
                .font(.footnote)
                .foregroundStyle(PhotoFenceColors.secondaryText)

            TextField(placeholder, text: text)
                .font(.body.weight(.medium))
                .foregroundStyle(PhotoFenceColors.primaryText)
                .tint(PhotoFenceColors.accent)
                .textContentType(contentType)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 14)
                .frame(minHeight: 52)
                .background(PhotoFenceColors.canvas)
                .clipShape(RoundedRectangle(cornerRadius: PhotoFenceRadius.compact, style: .continuous))
                .accessibilityLabel(title)
                .accessibilityHint(message)
        }
    }
}

#Preview {
    NavigationStack {
        FolderFormView(
            onCancel: {},
            onCreate: { _ in }
        )
    }
}
