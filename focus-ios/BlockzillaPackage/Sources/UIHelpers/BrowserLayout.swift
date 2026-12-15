/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/. */

import UIKit

/// The browser's layout for the space the window has, decided by its size classes rather than by
/// the device type or `UIScreen.main`. A device with more than one screen, such as iPhone Duo, gives
/// the window a different screen and size classes on each, while `UIScreen.main` stays the same.
public struct BrowserLayout: Equatable {
    /// The tablet layout: a centered URL bar and larger shortcuts. Regular width and height, as on
    /// iPad full screen or on the inner screen of iPhone Duo.
    public let isRegular: Bool

    /// Whether back, forward and the menu sit in the URL bar instead of a bottom toolbar: in the
    /// tablet layout, and wherever the height is compact, as on an iPhone in landscape.
    public let showsToolsetInURLBar: Bool

    public init(horizontalSizeClass: UIUserInterfaceSizeClass, verticalSizeClass: UIUserInterfaceSizeClass) {
        isRegular = horizontalSizeClass == .regular && verticalSizeClass == .regular
        showsToolsetInURLBar = isRegular || verticalSizeClass == .compact
    }

    public init(traitCollection: UITraitCollection) {
        self.init(horizontalSizeClass: traitCollection.horizontalSizeClass,
                  verticalSizeClass: traitCollection.verticalSizeClass)
    }

    /// Whether `width` is the narrowest split view, under 45% of the width of the window's screen.
    public static func isSmallestSplitView(width: CGFloat, screenWidth: CGFloat) -> Bool {
        return width < screenWidth * 0.45
    }
}
