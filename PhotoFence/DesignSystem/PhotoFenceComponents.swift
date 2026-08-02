//
//  PhotoFenceComponents.swift
//  PhotoFence
//
//  Created by 이돈혁 on 7/28/26.
//

import SwiftUI

struct PhotoFenceCard<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(PhotoFenceSpacing.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PhotoFenceColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: PhotoFenceRadius.card, style: .continuous))
    }
}

struct PhotoFencePrimaryButton: View {
    let title: String
    let systemImage: String?
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
            }
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 56)
            .padding(.horizontal, 18)
            .foregroundStyle(.white)
            .background(isEnabled ? PhotoFenceColors.accent : PhotoFenceColors.secondaryText.opacity(0.35))
            .clipShape(RoundedRectangle(cornerRadius: PhotoFenceRadius.control, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityHint(isEnabled ? "" : "필수 정보를 먼저 입력해 주세요.")
    }
}

struct PhotoFenceSecondaryButton: View {
    let title: String
    let systemImage: String?
    var isEnabled = true
    var isLoading = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                        .tint(PhotoFenceColors.accent)
                } else if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
            }
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, 16)
            .foregroundStyle(PhotoFenceColors.primaryText)
            .background(PhotoFenceColors.surface)
            .overlay {
                RoundedRectangle(cornerRadius: PhotoFenceRadius.control, style: .continuous)
                    .stroke(PhotoFenceColors.divider, lineWidth: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: PhotoFenceRadius.control, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || isLoading)
    }
}

struct PhotoFenceStatusPill: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .foregroundStyle(PhotoFenceColors.accent)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(PhotoFenceColors.accentWeak)
            .clipShape(Capsule())
    }
}

struct PhotoFenceEmptyState: View {
    let systemImage: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(PhotoFenceColors.accent)
                .frame(width: 52, height: 52)
                .background(PhotoFenceColors.accentWeak)
                .clipShape(Circle())
                .accessibilityHidden(true)

            Text(title)
                .font(.headline)
                .foregroundStyle(PhotoFenceColors.primaryText)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(PhotoFenceColors.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }
}
