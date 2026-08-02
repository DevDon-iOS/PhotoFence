//
//  PhotoFenceTheme.swift
//  PhotoFence
//
//  Created by 이돈혁 on 7/28/26.
//

import SwiftUI

enum PhotoFenceColors {
    static let canvas = Color(red: 246 / 255, green: 247 / 255, blue: 249 / 255)
    static let surface = Color.white
    static let primaryText = Color(red: 23 / 255, green: 28 / 255, blue: 37 / 255)
    static let secondaryText = Color(red: 104 / 255, green: 114 / 255, blue: 130 / 255)
    static let accent = Color(red: 71 / 255, green: 87 / 255, blue: 217 / 255)
    static let accentWeak = Color(red: 237 / 255, green: 240 / 255, blue: 255 / 255)
    static let divider = Color(red: 233 / 255, green: 236 / 255, blue: 241 / 255)
    static let success = Color(red: 0 / 255, green: 122 / 255, blue: 80 / 255)
    static let danger = Color(red: 180 / 255, green: 35 / 255, blue: 54 / 255)
}

enum PhotoFenceSpacing {
    static let page: CGFloat = 20
    static let card: CGFloat = 20
    static let section: CGFloat = 28
    static let item: CGFloat = 12
}

enum PhotoFenceRadius {
    static let card: CGFloat = 20
    static let control: CGFloat = 16
    static let compact: CGFloat = 12
}

struct PhotoFenceScreenBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(PhotoFenceColors.canvas.ignoresSafeArea())
            .tint(PhotoFenceColors.accent)
    }
}

extension View {
    func photoFenceScreen() -> some View {
        modifier(PhotoFenceScreenBackground())
    }
}
