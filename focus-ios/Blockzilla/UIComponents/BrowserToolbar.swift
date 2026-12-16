/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/. */

import UIKit
import Combine
import UIComponents
import UIHelpers

/// The browsing controls that float over the page in compact layouts: back and forward in one
/// glass capsule, and the menu and Erase buttons in another group. Only controls that can act
/// are shown.
public final class BrowserToolbar: UIView {
    /// Where the controls float.
    public enum Placement: Equatable {
        /// In one row with the URL bar, which fills `urlBarLayoutGuide` between the groups.
        case row
        /// In a column on the given screen edge, such as the camera column of the iPhone Duo outer screen.
        case rail(UIRectEdge)
    }

    public static let controlSize: CGFloat = 48
    private static let groupSpacing: CGFloat = 8
    private static let edgeInset: CGFloat = 16

    private let backgroundView = UIView()
    private let navigationCapsule = Glass.makeCapsule()
    private let navigationStack = UIStackView()
    private let actionsContainer = Glass.makeContainer(spacing: BrowserToolbar.groupSpacing / 2)
    private let actionsStack = UIStackView()

    /// The space the URL bar fills between the groups when `placement` is `.row`.
    public let urlBarLayoutGuide = UILayoutGuide()

    private lazy var backButton: UIButton = {
        let backButton = UIButton()
        backButton.setImage(Glass.symbol("chevron.backward", fallback: .backActive), for: .normal)
        backButton.accessibilityLabel = UIConstants.strings.browserBack
        backButton.isHidden = true
        return backButton
    }()

    private lazy var forwardButton: UIButton = {
        let forwardButton = UIButton()
        forwardButton.setImage(Glass.symbol("chevron.forward", fallback: .forwardActive), for: .normal)
        forwardButton.accessibilityLabel = UIConstants.strings.browserForward
        forwardButton.isHidden = true
        return forwardButton
    }()

    private lazy var deleteButton: UIButton = {
        let deleteButton = UIButton()
        deleteButton.setImage(Glass.symbol("trash", fallback: .delete), for: .normal)
        deleteButton.accessibilityIdentifier = "URLBar.deleteButton"
        deleteButton.accessibilityLabel = UIConstants.strings.eraseSiri
        deleteButton.isEnabled = false
        deleteButton.applyGlassStyle(prominent: true, tint: .accent)
        return deleteButton
    }()

    private lazy var contextMenuButton: UIButton = {
        let contextMenuButton = UIButton()
        contextMenuButton.setImage(Glass.symbol("ellipsis", fallback: .hamburgerMenu), for: .normal)
        contextMenuButton.tintColor = .primaryText
        contextMenuButton.showsMenuAsPrimaryAction = true
        contextMenuButton.menu = UIMenu(children: [])
        contextMenuButton.accessibilityLabel = UIConstants.strings.browserSettings
        contextMenuButton.accessibilityIdentifier = "HomeView.settingsButton"
        contextMenuButton.applyGlassStyle()
        return contextMenuButton
    }()

    public var placement: Placement = .row {
        didSet {
            guard placement != oldValue else { return }
            applyPlacement()
        }
    }

    /// The color of the page behind the controls, so their glass and icons can contrast with it.
    public var chromeColor: UIColor? {
        didSet {
            backgroundView.backgroundColor = Glass.isAvailable ? .clear : chromeColor ?? .foundation
            overrideUserInterfaceStyle = chromeColor.map { $0.prefersDarkContent() ? .light : .dark } ?? .unspecified
        }
    }

    /// How far the controls have shrunk away while the page scrolls, from 0 (shown) to 1 (hidden).
    public var collapseProgress: CGFloat = 0 {
        didSet {
            let alpha = max(0, 1 - collapseProgress * 2)
            let scale = 1 - 0.3 * collapseProgress
            for group in [navigationCapsule, actionsContainer] {
                group.alpha = alpha
                group.transform = CGAffineTransform(scaleX: scale, y: scale)
            }
        }
    }

    private var placementConstraints: [NSLayoutConstraint] = []
    private var guideLeadingToEdge: NSLayoutConstraint?
    private var guideLeadingToNavigation: NSLayoutConstraint?

    public var contextMenuButtonAnchor: UIView { contextMenuButton }
    public var deleteButtonAnchor: UIView { deleteButton }

    let viewModel: URLBarViewModel
    private var cancellables = Set<AnyCancellable>()

    public init(viewModel: URLBarViewModel) {
        self.viewModel = viewModel
        super.init(frame: CGRect.zero)
        bindButtonActions()
        bindViewModelEvents()

        backgroundView.backgroundColor = Glass.isAvailable ? .clear : .foundation
        backgroundView.isUserInteractionEnabled = false
        backgroundView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(backgroundView)

        for button in [backButton, forwardButton] {
            button.tintColor = .primaryText
            navigationStack.addArrangedSubview(button)
        }
        for button in [contextMenuButton, deleteButton] {
            actionsStack.addArrangedSubview(button)
        }
        actionsStack.spacing = Self.groupSpacing
        for view in [backButton, forwardButton, contextMenuButton, deleteButton] {
            view.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                view.widthAnchor.constraint(equalToConstant: Self.controlSize),
                view.heightAnchor.constraint(equalToConstant: Self.controlSize)
            ])
        }

        navigationCapsule.isHidden = true
        for (container, stack) in [(navigationCapsule, navigationStack), (actionsContainer, actionsStack)] {
            container.translatesAutoresizingMaskIntoConstraints = false
            stack.translatesAutoresizingMaskIntoConstraints = false
            addSubview(container)
            Glass.contentView(of: container).addSubview(stack)
            NSLayoutConstraint.activate([
                stack.topAnchor.constraint(equalTo: container.topAnchor),
                stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                stack.bottomAnchor.constraint(equalTo: container.bottomAnchor)
            ])
        }

        addLayoutGuide(urlBarLayoutGuide)
        NSLayoutConstraint.activate([
            backgroundView.topAnchor.constraint(equalTo: topAnchor),
            backgroundView.leadingAnchor.constraint(equalTo: leadingAnchor),
            backgroundView.trailingAnchor.constraint(equalTo: trailingAnchor),
            backgroundView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        applyPlacement()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Lets touches that miss the controls through to the URL bar and the page below.
    override public func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        if !Glass.isAvailable, case .row = placement { return super.point(inside: point, with: event) }
        return [navigationCapsule, actionsContainer].contains { group in
            !group.isHidden && group.alpha > 0.01 && group.frame.contains(point)
        }
    }

    private func applyPlacement() {
        NSLayoutConstraint.deactivate(placementConstraints)
        let isRail = placement != .row
        navigationStack.axis = isRail ? .vertical : .horizontal
        actionsStack.axis = isRail ? .vertical : .horizontal

        switch placement {
        case .row:
            let guideLeading = urlBarLayoutGuide.leadingAnchor
            let leadingToEdge = guideLeading.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: Self.edgeInset)
            let leadingToNavigation = guideLeading.constraint(equalTo: navigationCapsule.trailingAnchor, constant: Self.groupSpacing)
            guideLeadingToEdge = leadingToEdge
            guideLeadingToNavigation = leadingToNavigation
            placementConstraints = [
                navigationCapsule.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor,
                                                           constant: Self.edgeInset),
                navigationCapsule.centerYAnchor.constraint(equalTo: centerYAnchor),
                actionsContainer.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor,
                                                           constant: -Self.edgeInset),
                actionsContainer.centerYAnchor.constraint(equalTo: centerYAnchor),
                urlBarLayoutGuide.topAnchor.constraint(equalTo: topAnchor),
                urlBarLayoutGuide.bottomAnchor.constraint(equalTo: bottomAnchor),
                urlBarLayoutGuide.trailingAnchor.constraint(equalTo: actionsContainer.leadingAnchor,
                                                            constant: -Self.groupSpacing),
                navigationCapsule.isHidden ? leadingToEdge : leadingToNavigation
            ]
        case .rail(let edge):
            var guide: UILayoutGuide = safeAreaLayoutGuide
            var centerX = centerXAnchor
            if #available(iOS 27.2, *) {
                guide = layoutGuide(for: .bar(onEdge: edge))
                centerX = guide.centerXAnchor
            }
            guideLeadingToEdge = nil
            guideLeadingToNavigation = nil
            placementConstraints = [
                navigationCapsule.topAnchor.constraint(equalTo: guide.topAnchor, constant: Self.groupSpacing),
                navigationCapsule.centerXAnchor.constraint(equalTo: centerX),
                actionsContainer.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -(UIConstants.layout.urlBarMargin - 4)),
                actionsContainer.centerXAnchor.constraint(equalTo: centerX)
            ]
        }
        NSLayoutConstraint.activate(placementConstraints)
        updateNavigationVisibility(canGoBack: viewModel.canGoBack, canGoForward: viewModel.canGoForward)
    }

    /// In a row, forward is left to the edge swipe and the menu, as in Safari, to leave the URL
    /// bar room. A rail has room for both.
    private func updateNavigationVisibility(canGoBack: Bool, canGoForward: Bool) {
        let canGoForward = canGoForward && placement != .row
        let showsNavigation = canGoBack || canGoForward
        guard backButton.isHidden == canGoBack || forwardButton.isHidden == canGoForward || navigationCapsule.isHidden == showsNavigation else { return }
        let animate = window != nil
        let update = {
            self.backButton.isHidden = !canGoBack
            self.forwardButton.isHidden = !canGoForward
            self.navigationCapsule.isHidden = !showsNavigation
            self.navigationCapsule.alpha = showsNavigation ? max(0, 1 - self.collapseProgress * 2) : 0
            if self.placement == .row, let toEdge = self.guideLeadingToEdge, let toNavigation = self.guideLeadingToNavigation {
                toEdge.isActive = !showsNavigation
                toNavigation.isActive = showsNavigation
            }
            self.superview?.layoutIfNeeded()
        }
        if animate {
            UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0, options: .allowUserInteraction, animations: update)
        } else {
            update()
        }
    }

    private func bindButtonActions() {
        backButton
            .publisher(event: .touchUpInside)
            .sink { [unowned self] _ in
                self.viewModel
                    .viewActionSubject
                    .send(.backButtonTap)
            }
            .store(in: &cancellables)

        forwardButton
            .publisher(event: .touchUpInside)
            .sink { [unowned self] _ in
                self.viewModel
                    .viewActionSubject
                    .send(.forwardButtonTap)
            }
            .store(in: &cancellables)

        deleteButton
            .publisher(event: .touchUpInside)
            .sink { [unowned self] _ in
                self.viewModel
                    .viewActionSubject
                    .send(.deleteButtonTap)
            }
            .store(in: &cancellables)

        contextMenuButton.publisher(event: .menuActionTriggered)
            .sink { [unowned self] _ in
                self.viewModel.viewActionSubject.send(.contextMenuTap(anchor: self.contextMenuButton))
            }
            .store(in: &cancellables)
    }

    private func bindViewModelEvents() {
        viewModel.$canGoBack
            .combineLatest(viewModel.$canGoForward)
            .sink { [weak self] canGoBack, canGoForward in
                self?.updateNavigationVisibility(canGoBack: canGoBack, canGoForward: canGoForward)
            }
            .store(in: &cancellables)

        viewModel
            .$canDelete
            .sink { [deleteButton] in
                deleteButton.isEnabled = $0
            }
            .store(in: &cancellables)
    }
}
