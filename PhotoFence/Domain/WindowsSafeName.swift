//
//  WindowsSafeName.swift
//  PhotoFence
//
//  Created by 이돈혁 on 7/28/26.
//

import Foundation

nonisolated enum WindowsSafeName {
    private static let forbiddenCharacters = CharacterSet(charactersIn: "<>:\"/\\|?*")
        .union(.controlCharacters)

    private static let reservedNames: Set<String> = {
        var names: Set<String> = ["CON", "PRN", "AUX", "NUL"]
        for index in 1...9 {
            names.insert("COM\(index)")
            names.insert("LPT\(index)")
        }
        return names
    }()

    static func component(
        from rawValue: String,
        replacement: Character = "_",
        maxUTF8Bytes: Int = 80
    ) -> String {
        let normalized = rawValue.precomposedStringWithCanonicalMapping
        let replacedScalars = normalized.unicodeScalars.map { scalar -> Character in
            forbiddenCharacters.contains(scalar) ? replacement : Character(String(scalar))
        }

        var value = String(replacedScalars)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        while value.last == "." || value.last == " " {
            value.removeLast()
        }

        while value.utf8.count > maxUTF8Bytes, !value.isEmpty {
            value.removeLast()
        }

        while value.last == "." || value.last == " " {
            value.removeLast()
        }

        if value == "." || value == ".." {
            value = ""
        }

        let stem = value.split(separator: ".", maxSplits: 1).first.map(String.init) ?? value
        if reservedNames.contains(stem.uppercased()) {
            value = "_\(value)"
            while value.utf8.count > maxUTF8Bytes, !value.isEmpty {
                value.removeLast()
            }
        }

        return value
    }
}
