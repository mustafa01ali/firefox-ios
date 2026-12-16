/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/. */

import UIKit

public enum Glass {
    /// Whether this system draws Liquid Glass (iOS 26 and later).
    public static var isAvailable: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }

    /// A capsule of interactive Liquid Glass on iOS 26 and later, or a plain view before. Put
    /// content in `contentView(of:)` so touches reach it through the glass.
    public static func makeCapsule() -> UIView {
        guard #available(iOS 26.0, *) else { return UIView() }
        let effect = UIGlassEffect(style: .regular)
        effect.isInteractive = true
        let view = UIVisualEffectView(effect: effect)
        view.cornerConfiguration = .capsule()
        return view
    }

    /// The view to add content to: the glass's content view, or `container` itself.
    public static func contentView(of container: UIView) -> UIView {
        (container as? UIVisualEffectView)?.contentView ?? container
    }

    /// A view whose glass children blend into each other as they move close, on iOS 26 and later.
    public static func makeContainer(spacing: CGFloat) -> UIView {
        guard #available(iOS 26.0, *) else { return UIView() }
        let effect = UIGlassContainerEffect()
        effect.spacing = spacing
        return UIVisualEffectView(effect: effect)
    }

    /// The SF Symbol `name` on iOS 26 and later, where controls use system symbols, or `fallback`.
    public static func symbol(_ name: String, fallback: UIImage) -> UIImage {
        guard #available(iOS 26.0, *), let image = UIImage(systemName: name) else { return fallback }
        return image
    }

    /// A non-interactive glass fill for the background of a control, or `nil` before iOS 26.
    public static func makeBackground() -> UIView? {
        guard #available(iOS 26.0, *) else { return nil }
        let view = UIVisualEffectView(effect: UIGlassEffect(style: .regular))
        view.cornerConfiguration = .capsule()
        view.isUserInteractionEnabled = false
        return view
    }
}

public extension UIButton {
    /// Gives the button a Liquid Glass background on iOS 26 and later, keeping its image and tint.
    /// A `prominent` button is tinted with `tint` to mark the main action of its group.
    func applyGlassStyle(prominent: Bool = false, tint: UIColor? = nil) {
        guard #available(iOS 26.0, *) else { return }
        var configuration: UIButton.Configuration = prominent ? .prominentGlass() : .glass()
        configuration.image = image(for: .normal)
        if prominent {
            tintColor = tint
            configuration.baseForegroundColor = .white
        } else {
            configuration.baseForegroundColor = tintColor
        }
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6)
        self.configuration = configuration
    }
}
