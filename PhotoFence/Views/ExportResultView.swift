//
//  ExportResultView.swift
//  PhotoFence
//
//  Created by 이돈혁 on 7/28/26.
//

import SwiftUI

struct ExportResultView: View {
    let archive: ExportedArchive
    let onClose: () -> Void

    private var formattedSize: String {
        ByteCountFormatter.string(
            fromByteCount: archive.byteCount,
            countStyle: .file
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PhotoFenceSpacing.section) {
                    PhotoFenceCard {
                        VStack(alignment: .leading, spacing: 14) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 42))
                                .foregroundStyle(PhotoFenceColors.success)
                                .accessibilityHidden(true)

                            Text("Windows용 ZIP을 만들었어요")
                                .font(.title2.bold())
                                .foregroundStyle(PhotoFenceColors.primaryText)

                            Text("\(archive.photoCount)장 · \(formattedSize)")
                                .font(.body)
                                .foregroundStyle(PhotoFenceColors.secondaryText)

                            Text(archive.url.lastPathComponent)
                                .font(.system(.footnote, design: .monospaced))
                                .foregroundStyle(PhotoFenceColors.primaryText)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        Text("Windows PC로 옮기기")
                            .font(.title3.bold())
                            .foregroundStyle(PhotoFenceColors.primaryText)

                        PhotoFenceCard {
                            VStack(alignment: .leading, spacing: 18) {
                                instruction(
                                    number: 1,
                                    title: "USB로 iPhone 연결",
                                    message: "Windows PC에서 Apple Devices 앱을 열어 주세요."
                                )
                                instruction(
                                    number: 2,
                                    title: "PhotoFence 파일 열기",
                                    message: "파일 공유에서 PhotoFence의 PhotoFenceExports 폴더를 선택해 주세요."
                                )
                                instruction(
                                    number: 3,
                                    title: "ZIP 복사",
                                    message: "지금 만든 ZIP을 PC 폴더로 복사하면 됩니다."
                                )
                            }
                        }
                    }

                    ShareLink(item: archive.url) {
                        Label("다른 방법으로 보내기", systemImage: "square.and.arrow.up")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .foregroundStyle(.white)
                            .background(PhotoFenceColors.accent)
                            .clipShape(
                                RoundedRectangle(
                                    cornerRadius: PhotoFenceRadius.control,
                                    style: .continuous
                                )
                            )
                    }
                    .accessibilityHint("파일 앱이나 클라우드 저장소로 ZIP을 보냅니다.")
                }
                .padding(.horizontal, PhotoFenceSpacing.page)
                .padding(.vertical, 20)
            }
            .navigationTitle("반출 완료")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료", action: onClose)
                }
            }
            .photoFenceScreen()
        }
    }

    private func instruction(number: Int, title: String, message: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(number)")
                .font(.subheadline.bold())
                .foregroundStyle(PhotoFenceColors.accent)
                .frame(width: 30, height: 30)
                .background(PhotoFenceColors.accentWeak)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(PhotoFenceColors.primaryText)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(PhotoFenceColors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    ExportResultView(
        archive: ExportedArchive(
            url: URL(fileURLWithPath: "/Documents/PhotoFence_20260728_블루베리.zip"),
            photoCount: 28,
            byteCount: 148_000_000
        ),
        onClose: {}
    )
}
