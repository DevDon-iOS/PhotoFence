//
//  PhotoFenceTests.swift
//  PhotoFenceTests
//
//  Created by 이돈혁 on 7/28/26.
//

import Testing
@testable import PhotoFence

@Suite("PhotoFence")
struct PhotoFenceTests {
    @Test("테스트 타깃이 앱 모듈을 불러온다")
    func importsApplicationModule() {
        #expect(true)
    }
}
