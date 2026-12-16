/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/. */

import XCTest
import UIHelpers

final class BrowserLayoutTests: XCTestCase {
    func testPhonePortraitAndDuoOuterScreenUseThePhoneLayout() {
        let layout = BrowserLayout(horizontalSizeClass: .compact, verticalSizeClass: .regular)
        XCTAssertFalse(layout.isRegular)
        XCTAssertFalse(layout.showsToolsetInURLBar)
    }

    func testPhoneLandscapeMovesTheToolsetIntoTheURLBar() {
        for horizontal in [UIUserInterfaceSizeClass.compact, .regular] {
            let layout = BrowserLayout(horizontalSizeClass: horizontal, verticalSizeClass: .compact)
            XCTAssertFalse(layout.isRegular)
            XCTAssertTrue(layout.showsToolsetInURLBar)
        }
    }

    func testIPadAndDuoInnerScreenUseTheRegularLayout() {
        let layout = BrowserLayout(horizontalSizeClass: .regular, verticalSizeClass: .regular)
        XCTAssertTrue(layout.isRegular)
        XCTAssertTrue(layout.showsToolsetInURLBar)
    }

    func testNarrowIPadSplitViewUsesThePhoneLayout() {
        let layout = BrowserLayout(horizontalSizeClass: .compact, verticalSizeClass: .regular)
        XCTAssertFalse(layout.isRegular)
        XCTAssertFalse(layout.showsToolsetInURLBar)
    }

    func testTraitCollectionInitializerMatchesSizeClasses() {
        let traits = UITraitCollection(traitsFrom: [
            UITraitCollection(horizontalSizeClass: .regular),
            UITraitCollection(verticalSizeClass: .regular)
        ])
        XCTAssertEqual(BrowserLayout(traitCollection: traits),
                       BrowserLayout(horizontalSizeClass: .regular, verticalSizeClass: .regular))
    }

    func testDuoOuterScreenCameraColumnTakesTheRail() {
        let insets = UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 84)
        XCTAssertEqual(BrowserLayout.sideRailEdge(for: insets), .right)
        XCTAssertEqual(BrowserLayout.sideRailEdge(for: UIEdgeInsets(top: 0, left: 84, bottom: 34, right: 0)), .left)
    }

    func testEvenOrNarrowInsetsKeepTheBottomToolbar() {
        XCTAssertNil(BrowserLayout.sideRailEdge(for: UIEdgeInsets(top: 62, left: 0, bottom: 34, right: 0)))
        XCTAssertNil(BrowserLayout.sideRailEdge(for: UIEdgeInsets(top: 0, left: 62, bottom: 21, right: 62)))
        XCTAssertNil(BrowserLayout.sideRailEdge(for: UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 44)))
    }

    func testSmallestSplitViewIsMeasuredAgainstTheWindowsScreen() {
        XCTAssertTrue(BrowserLayout.isSmallestSplitView(width: 320, screenWidth: 1024))
        XCTAssertFalse(BrowserLayout.isSmallestSplitView(width: 507, screenWidth: 1024))
        XCTAssertFalse(BrowserLayout.isSmallestSplitView(width: 669, screenWidth: 669))
        XCTAssertFalse(BrowserLayout.isSmallestSplitView(width: 466, screenWidth: 466))
    }
}
