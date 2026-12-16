# Focus on iPhone Duo: before and after

Screenshots from the iPhone Duo simulator (iOS 27.2, `iOS-27-2-iPhone19-4` runtime, Xcode 27.2),
taken with Focus launched on each screen, at the same steps: home, typing an address, a web page
and the menu.

- `outer-screen-before-after.png`: the outer screen (folded), 466 × 678 pt, with an 84 pt column
  on the right for the camera and the status bar.
- `inner-screen-before-after.png`: the inner screen (open), 669 × 951 pt.

## What was wrong

`UIScreen.main` on iPhone Duo is always the outer screen, whichever screen the window is on, and
the device idiom is `.phone` on both screens. Focus chose its layout from those two values in
`viewWillTransition` and in a few other places, and from the trait collection in `viewDidLoad`,
so the two disagreed on the inner screen:

- Inner screen: the trait collection (regular width and height) gave the iPad URL bar, while the
  idiom check kept the phone toolbar at the bottom. The URL bar was narrow and centered, the menu
  appeared twice and the page lost 44 pt of height. The search suggestions prompt took its height
  from `UIScreen.main` (the outer screen) and clipped its text.
- Outer screen: the bottom toolbar ignored the right safe area, so its menu button sat in the
  camera column, and the logo and shortcuts were centered on the full width instead of the space
  beside that column.

## What changed

- `BrowserLayout` (in `UIHelpers`) decides the layout from the size classes: the tablet layout
  for regular width and height, the toolset in the URL bar for that and for compact height.
  `BrowserViewController` applies it on launch, on size transitions (with the size classes the
  view is about to have) and whenever the size classes change, and rebuilds the shortcuts when
  the layout changes.
- The values read from `UIScreen.main` once in `UIConstants` are gone. The smallest split view is
  measured against the window's own screen, and the suggestions prompt and the tracking
  protection sheet use the window's height.
- The bottom toolbar, the home logo, the tips and the shortcuts stay inside the safe area.

## Outer screen: toolbar as a side rail

On the outer screen the bottom toolbar took 78 pt of height (44 pt of buttons plus the 34 pt home
indicator area), while the 84 pt column beside the content held only the camera and the status
bar. Focus now puts back, forward, erase and the menu in that column as a vertical rail, near the
bottom where the thumb reaches, and drops the bottom toolbar. The web page goes from 382 × 544 pt
to 382 × 592 pt. `outer-screen-side-rail.png` compares the two.

- `BrowserLayout.sideRailEdge(for:)` chooses the rail when the safe area has a wide inset on one
  side only. That is the Duo's outer screen and not any other iPhone, iPad or split view, which
  keep the bottom toolbar. Layouts with the tools in the URL bar never get a rail.
- On iOS 27.2 and later the buttons sit in the system's bar region for that edge
  (`layoutGuide(for: .bar(onEdge:))`). On the outer screen that is the column below the camera,
  `{394, 174, 48, 470}` in window coordinates, which matches the camera's occlusion region that
  `reservedRegions(kind: .occlusion)` reports.
- The rail stays put while the URL bar collapses on scroll, because it takes no page height.

## Outer screen: chrome in the page's colour

The rail and the URL bar strip used to be Focus's lavender toolbar colour, which made a coloured
frame around the page on the outer screen. They now take the page's background colour
(`WKWebView.underPageBackgroundColor`, observed with KVO). The rail runs the full height of the
camera column, so the column, the URL bar strip and the page read as one surface, the way Safari
tints its bars. `outer-screen-page-colors.png` shows cream, near-black, blue and white pages,
going back to a page, and the home screen after erasing.

- Icons, the URL field and the status bar switch between light and dark to stay legible:
  `UIColor.prefersDarkContent(for:)` (in `UIHelpers`, unit-tested) compares the colour's WCAG
  relative luminance with 0.179, where black and white text contrast equally. Dark pages use
  Focus's own dark-mode URL field.
- Colour changes animate. Erasing returns to the normal home screen, and the inner screen, other
  iPhones and iPads keep the usual toolbar colours: the page colour applies only to a side rail
  while browsing.

## Testing folds

Xcode 27.3 can fold the simulator from a UI test: `XCUIDevice.shared.hinge?.angle` (0 closed,
`.pi` open). The setter works only on the iOS 27.3 runtime (`iOS-27-3`). On the 27.2 iPhone Duo
runtime, setting or reading the angle is "unsupported on this device". `fold-postures.png` shows
both screens folded and unfolded with the app open. Folding while browsing moves Focus between
the rail on the outer screen and the toolset in the URL bar on the inner screen, and back.

## Everywhere: page colour and Liquid Glass

The page colour now applies to all browser chrome while browsing, on every device: the URL bar
strip, the status bar area, the bottom toolbar, and a backdrop that fills any column beside the
content, such as the camera column of the Duo's inner screen. On iOS 26 and later the controls are
Liquid Glass: the toolbar buttons sit in one interactive glass capsule (floating at the bottom on
iPhone, upright in the rail on the Duo's outer screen), the URL field is a glass capsule, and the
URL bar's buttons use the `.glass()` button style. Earlier systems keep the previous look.
`glass-everywhere.png` shows the Duo closed and open, an iPhone 18 Pro and an iPad mini.

## Redesign: the page under floating glass

The browser now follows Safari's Liquid Glass layout. On iOS 26 and later:

- **One bar at the bottom on phones.** On iPhone in portrait and on the Duo's outer screen, the
  URL field is a floating glass capsule at the bottom, within reach of the thumb. It rides on the
  keyboard while typing. Back sits to its left; the menu (`…`) and Erase sit to its right.
  Erase is the one prominent, tinted button. Wide layouts (Duo open, iPad, iPhone in landscape)
  keep the bar at the top, with back and forward grouped in one capsule.
- **The page fills the screen.** The web view runs under the status bar and the controls, which
  tell WebKit what they cover through `WKWebView.obscuredContentInsets`. A soft scroll edge
  effect fades the page where it meets the controls.
- **Only controls that work are shown.** Back appears once there is somewhere to go back to. On
  the phone row, forward is in the menu and the edge swipe, as in Safari. The Duo's camera column
  has room for both, so the rail shows back and forward at the top and the menu and Erase at the
  bottom.
- **Shrink, don't hide.** Scrolling down shrinks the bar to a small glass capsule with the domain,
  and the controls beside it fade away. Scrolling back up brings them back.
- **System symbols.** `chevron.backward`, `chevron.forward`, `trash` and `ellipsis` replace the
  custom icons.

Folding mid-page moves the bar between the bottom and the top and keeps the top of the page clear
of it. The home screen now decides whether to show the logo from its window's shape rather than
the device orientation, which was wrong after folding. `redesign-iphone.png`,
`redesign-outer.png`, `redesign-wide.png` and `redesign-ipad.png` show each layout.
