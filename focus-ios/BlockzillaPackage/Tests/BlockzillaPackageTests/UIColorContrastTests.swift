/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/. */

import XCTest
import UIHelpers

final class UIColorContrastTests: XCTestCase {
    func testLightColorsPreferDarkContent() {
        XCTAssertTrue(UIColor.white.prefersDarkContent())
        XCTAssertTrue(UIColor(red: 0.96, green: 0.94, blue: 0.9, alpha: 1).prefersDarkContent())
        XCTAssertTrue(UIColor.systemYellow.prefersDarkContent(for: UITraitCollection(userInterfaceStyle: .light)))
    }

    func testDarkColorsPreferLightContent() {
        XCTAssertFalse(UIColor.black.prefersDarkContent())
        XCTAssertFalse(UIColor(red: 0.1, green: 0.1, blue: 0.12, alpha: 1).prefersDarkContent())
        XCTAssertFalse(UIColor(red: 0.05, green: 0.2, blue: 0.5, alpha: 1).prefersDarkContent())
    }

    func testDynamicColorsResolveForTheTraitCollection() {
        let background = UIColor.systemBackground
        XCTAssertTrue(background.prefersDarkContent(for: UITraitCollection(userInterfaceStyle: .light)))
        XCTAssertFalse(background.prefersDarkContent(for: UITraitCollection(userInterfaceStyle: .dark)))
    }
}
