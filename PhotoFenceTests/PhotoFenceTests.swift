//
//  PhotoFenceTests.swift
//  PhotoFenceTests
//
//  Created by 이돈혁 on 7/28/26.
//

import Foundation
import Testing
@testable import PhotoFence

@Suite("PhotoFence")
struct PhotoFenceTests {
    @Test(
        "Windows 파일명에 사용할 수 없는 문자를 안전하게 바꾼다",
        arguments: [
            ("블루:베리?", "블루_베리_"),
            ("CON", "_CON"),
            ("com1.txt", "_com1.txt"),
            ("촬영 폴더. ", "촬영 폴더"),
            ("..", ""),
        ]
    )
    func sanitizesWindowsFileNames(input: String, expected: String) {
        #expect(WindowsSafeName.component(from: input) == expected)
    }

    @Test("긴 입력도 APFS와 Windows에 안전한 길이로 제한한다")
    func limitsWindowsFileNameLength() {
        let value = WindowsSafeName.component(from: String(repeating: "블루베리", count: 100))
        #expect(value.utf8.count <= 80)
        #expect(!value.isEmpty)
    }

    @Test("규칙에 맞는 촬영 파일명을 만든다")
    func generatesCaptureFileName() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let capturedAt = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 7, day: 23, hour: 9))
        )
        let folder = SurveyFolder(
            displayName: "블루베리",
            lineIdentifier: "BLUE",
            specimenNumber: "S01",
            createdAt: capturedAt
        )

        let fileName = try CaptureFileNameGenerator.fileName(
            folder: folder,
            capturedAt: capturedAt,
            sequence: 3,
            calendar: calendar
        )

        #expect(fileName == "BLUE_20260723_S01_03.jpg")
    }

    @Test("기기 달력과 무관하게 Gregorian 촬영일자를 사용한다")
    func usesGregorianCaptureDate() throws {
        var gregorianCalendar = Calendar(identifier: .gregorian)
        gregorianCalendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let capturedAt = try #require(
            gregorianCalendar.date(
                from: DateComponents(year: 2026, month: 7, day: 23, hour: 9)
            )
        )
        let folder = SurveyFolder(
            displayName: "블루베리",
            lineIdentifier: "BLUE",
            specimenNumber: "S01",
            createdAt: capturedAt
        )
        var buddhistCalendar = Calendar(identifier: .buddhist)
        buddhistCalendar.timeZone = gregorianCalendar.timeZone

        let fileName = try CaptureFileNameGenerator.fileName(
            folder: folder,
            capturedAt: capturedAt,
            sequence: 1,
            calendar: buddhistCalendar
        )

        #expect(fileName == "BLUE_20260723_S01_01.jpg")
    }

    @Test(
        "카메라 초점 좌표를 장치 관심 지점 범위로 제한한다",
        arguments: [
            (CGPoint(x: -0.2, y: 0.5), CGPoint(x: 0, y: 0.5)),
            (CGPoint(x: 0.25, y: 0.75), CGPoint(x: 0.25, y: 0.75)),
            (CGPoint(x: 1.4, y: 1.2), CGPoint(x: 1, y: 1)),
        ]
    )
    func clampsCameraFocusPoint(input: CGPoint, expected: CGPoint) {
        #expect(CameraCaptureService.normalizedFocusPoint(input) == expected)
    }
}
