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

    /// `tint` as the fill of a prominent glass control, whose label is white: a light tint is
    /// made deeper and more saturated, so the label keeps at least 4.5:1 contrast.
    public static func prominentFill(for tint: UIColor) -> UIColor {
        UIColor { traits in
            let color = tint.resolvedColor(with: traits)
            var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
            guard color.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha) else { return color }
            var fill = color
            var steps = 0
            while contrastWithWhite(fill) < 4.5 && steps < 12 {
                saturation = min(1, saturation + 0.05)
                brightness *= 0.93
                fill = UIColor(hue: hue, saturation: saturation, brightness: brightness, alpha: alpha)
                steps += 1
            }
            return fill
        }
    }

    private static func contrastWithWhite(_ color: UIColor) -> CGFloat {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return 21 }
        func linear(_ c: CGFloat) -> CGFloat { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        return 1.05 / (luminance + 0.05)
    }

    /// A non-interactive glass fill for the background of a control, or `nil` before iOS 26.
    /// A `tint` makes the glass more opaque, for text over busy content.
    public static func makeBackground(tint: UIColor? = nil) -> UIView? {
        guard #available(iOS 26.0, *) else { return nil }
        let effect = UIGlassEffect(style: .regular)
        effect.tintColor = tint
        let view = UIVisualEffectView(effect: effect)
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
            // Prominent glass always draws its label white, so a light tint is deepened enough
            // for the white label to read.
            tintColor = Glass.prominentFill(for: tint ?? .tintColor)
            configuration.baseForegroundColor = .white
        } else {
            configuration.baseForegroundColor = tintColor
        }
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6)
        self.configuration = configuration
    }
}
