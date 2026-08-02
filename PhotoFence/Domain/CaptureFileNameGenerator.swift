//
//  CaptureFileNameGenerator.swift
//  PhotoFence
//
//  Created by 이돈혁 on 7/28/26.
//

import Foundation

nonisolated enum CaptureFileNameGenerator {
    static func fileName(
        folder: SurveyFolder,
        capturedAt: Date,
        sequence: Int,
        calendar: Calendar = .current
    ) throws -> String {
        let identifier = WindowsSafeName.component(from: folder.lineIdentifier)
        guard !identifier.isEmpty else {
            throw PhotoFenceError.invalidLineIdentifier
        }

        let specimen = WindowsSafeName.component(from: folder.specimenNumber)
        guard !specimen.isEmpty else {
            throw PhotoFenceError.invalidSpecimenNumber
        }

        var gregorianCalendar = Calendar(identifier: .gregorian)
        gregorianCalendar.timeZone = calendar.timeZone
        let components = gregorianCalendar.dateComponents(
            [.year, .month, .day],
            from: capturedAt
        )
        guard
            let year = components.year,
            let month = components.month,
            let day = components.day
        else {
            throw PhotoFenceError.captureNotPrepared
        }

        let date = String(format: "%04d%02d%02d", year, month, day)
        let sequenceValue = String(format: "%02d", max(sequence, 1))
        return "\(identifier)_\(date)_\(specimen)_\(sequenceValue).jpg"
    }
}
