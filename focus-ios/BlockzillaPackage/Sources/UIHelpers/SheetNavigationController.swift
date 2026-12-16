/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/. */

import UIKit

/// A navigation controller for sheets such as Settings, whose bar holds the only way out (Done or
/// Back).
public final class SheetNavigationController: UINavigationController {
    override public init(rootViewController: UIViewController) {
        super.init(rootViewController: rootViewController)
        Self.keepBarVisible(on: rootViewController)
    }

    override public init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }

    required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
    }

    override public func pushViewController(_ viewController: UIViewController, animated: Bool) {
        Self.keepBarVisible(on: viewController)
        super.pushViewController(viewController, animated: animated)
    }

    /// The presentation to use from `window`. On a screen with a sensor column beside the content
    /// (the iPhone Duo's outer screen) the system puts the bar's leading items, such as Back, in
    /// that column; a form sheet stops short of it, so they could not be tapped. Full screen covers
    /// the column.
    public static func presentationStyle(in window: UIWindow?) -> UIModalPresentationStyle {
        guard let window else { return .formSheet }
        let insets = window.safeAreaInsets
        let sideColumn = window.traitCollection.verticalSizeClass == .regular
            && window.traitCollection.horizontalSizeClass == .compact
            && max(insets.left, insets.right) > 0
        return sideColumn ? .fullScreen : .formSheet
    }

    /// On iOS 27 the system may minimize a navigation bar while its content scrolls, which on a
    /// short screen (the iPhone Duo's outer screen) takes the title and Done away; here it stays.
    private static func keepBarVisible(on viewController: UIViewController) {
        if #available(iOS 27.0, *) {
            var minimization = viewController.navigationItem.navigationBarMinimization
            minimization.minimizationBehavior = .never
            viewController.navigationItem.navigationBarMinimization = minimization
        }
    }
}
