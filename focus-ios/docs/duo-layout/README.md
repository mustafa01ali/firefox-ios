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
