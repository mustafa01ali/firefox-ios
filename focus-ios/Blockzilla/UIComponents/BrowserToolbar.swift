/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/. */

import UIKit
import Combine
import UIComponents
import UIHelpers

public final class BrowserToolbar: UIView {
    private let backgroundLoading = GradientBackgroundView()
    private let backgroundDark = UIView()
    private let backgroundBright = UIView()
    private let stackView = UIStackView()
    private let backgroundView = UIView()
    private let buttonCapsule = Glass.makeCapsule()

    private lazy var backButton: UIButton = {
        let backButton = UIButton()
        backButton.setImage(.backActive, for: .normal)
        backButton.contentEdgeInsets = UIConstants.layout.toolbarButtonInsets
        backButton.accessibilityLabel = UIConstants.strings.browserBack
        backButton.isEnabled = false
        return backButton
    }()

    private lazy var forwardButton: UIButton = {
        let forwardButton = UIButton()
        forwardButton.setImage(.forwardActive, for: .normal)
        forwardButton.contentEdgeInsets = UIConstants.layout.toolbarButtonInsets
        forwardButton.accessibilityLabel = UIConstants.strings.browserForward
        forwardButton.isEnabled = false
        return forwardButton
    }()

    private lazy var deleteButton: UIButton = {
        let deleteButton = UIButton()
        deleteButton.setImage(.delete, for: .normal)
        deleteButton.contentEdgeInsets = UIConstants.layout.toolbarButtonInsets
        deleteButton.accessibilityIdentifier = "URLBar.deleteButton"
        deleteButton.isEnabled = false
        return deleteButton
    }()

    private lazy var contextMenuButton: UIButton = {
        let contextMenuButton = UIButton()
        contextMenuButton.setImage(.hamburgerMenu, for: .normal)
        contextMenuButton.tintColor = .primaryText
        if #available(iOS 14.0, *) {
            contextMenuButton.showsMenuAsPrimaryAction = true
            contextMenuButton.menu = UIMenu(children: [])
        }
        contextMenuButton.accessibilityLabel = UIConstants.strings.browserSettings
        contextMenuButton.accessibilityIdentifier = "HomeView.settingsButton"
        contextMenuButton.contentEdgeInsets = UIConstants.layout.toolbarButtonInsets
        NSLayoutConstraint.activate([
            contextMenuButton.widthAnchor.constraint(equalToConstant: UIConstants.layout.contextMenuIconSize),
            contextMenuButton.heightAnchor.constraint(equalToConstant: UIConstants.layout.contextMenuIconSize)
        ])
        return contextMenuButton
    }()

    /// The screen edge the toolbar stands on as a vertical rail beside the web content,
    /// or `nil` for a horizontal toolbar below it.
    public var railEdge: UIRectEdge? {
        didSet {
            guard railEdge != oldValue else { return }
            stackView.axis = railEdge == nil ? .horizontal : .vertical
            stackView.distribution = railEdge == nil ? .fillEqually : .equalCentering
            contextMenuButton.contentEdgeInsets = railEdge == nil ? UIConstants.layout.toolbarButtonInsets : .zero
            // The menu button is shorter than the others, so pad below it to center its icon as far
            // from the end of the rail as the back button's.
            let menuPadding = (UIConstants.layout.browserToolbarHeight - UIConstants.layout.contextMenuIconSize) / 2
            stackView.isLayoutMarginsRelativeArrangement = railEdge != nil
            stackView.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 0, bottom: railEdge == nil ? 0 : menuPadding, trailing: 0)
            NSLayoutConstraint.deactivate(railConstraints + horizontalConstraints)
            railConstraints = railEdge.map(makeRailConstraints) ?? []
            NSLayoutConstraint.activate(railEdge == nil ? horizontalConstraints : railConstraints)
        }
    }

    /// The color behind the buttons, such as the background of the page, with icons that contrast
    /// with it. `nil` keeps the toolbar's own colors.
    public var chromeColor: UIColor? {
        didSet {
            backgroundView.backgroundColor = chromeColor ?? .foundation
            overrideUserInterfaceStyle = chromeColor.map { $0.prefersDarkContent() ? .light : .dark } ?? .unspecified
        }
    }

    private var horizontalConstraints: [NSLayoutConstraint] = []
    private var railConstraints: [NSLayoutConstraint] = []

    public var contextMenuButtonAnchor: UIView { contextMenuButton }
    public var deleteButtonAnchor: UIView { deleteButton }

    let viewModel: URLBarViewModel
    private var cancellables = Set<AnyCancellable>()

    public init(viewModel: URLBarViewModel) {
        self.viewModel = viewModel
        super.init(frame: CGRect.zero)
        bindButtonActions()
        bindViewModelEvents()

        backgroundView.backgroundColor = .foundation
        backgroundView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(backgroundView)

        stackView.distribution = .fillEqually
        stackView.insetsLayoutMarginsFromSafeArea = false

        stackView.addArrangedSubview(backButton)
        stackView.addArrangedSubview(forwardButton)
        stackView.addArrangedSubview(deleteButton)
        stackView.addArrangedSubview(contextMenuButton)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        buttonCapsule.translatesAutoresizingMaskIntoConstraints = false
        addSubview(buttonCapsule)
        Glass.contentView(of: buttonCapsule).addSubview(stackView)

        NSLayoutConstraint.activate([
            backgroundView.topAnchor.constraint(equalTo: topAnchor),
            backgroundView.leadingAnchor.constraint(equalTo: leadingAnchor),
            backgroundView.trailingAnchor.constraint(equalTo: trailingAnchor),
            backgroundView.bottomAnchor.constraint(equalTo: bottomAnchor),

            stackView.topAnchor.constraint(equalTo: buttonCapsule.topAnchor),
            stackView.leadingAnchor.constraint(equalTo: buttonCapsule.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: buttonCapsule.trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: buttonCapsule.bottomAnchor)
        ])

        let capsuleInset: CGFloat = buttonCapsule is UIVisualEffectView ? 16 : 0
        horizontalConstraints = [
            buttonCapsule.topAnchor.constraint(equalTo: topAnchor),
            buttonCapsule.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: capsuleInset),
            buttonCapsule.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -capsuleInset),
            buttonCapsule.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor),
            buttonCapsule.heightAnchor.constraint(equalToConstant: UIConstants.layout.browserToolbarHeight)
        ]
        NSLayoutConstraint.activate(horizontalConstraints)
    }

    /// Pins the buttons to the bottom of the system's bar region on `edge`, which keeps them clear
    /// of the camera on iPhone Duo, or to the bottom of the whole toolbar before iOS 27.2.
    private func makeRailConstraints(edge: UIRectEdge) -> [NSLayoutConstraint] {
        var guide: UILayoutGuide = safeAreaLayoutGuide
        var centerX = centerXAnchor
        if #available(iOS 27.2, *) {
            guide = layoutGuide(for: .bar(onEdge: edge))
            centerX = guide.centerXAnchor
        }
        let menuPadding = (UIConstants.layout.browserToolbarHeight - UIConstants.layout.contextMenuIconSize) / 2
        let height = buttonCapsule.heightAnchor.constraint(equalToConstant: UIConstants.layout.browserToolbarHeight * 4 + menuPadding)
        height.priority = .defaultHigh
        return [
            buttonCapsule.topAnchor.constraint(greaterThanOrEqualTo: guide.topAnchor),
            buttonCapsule.centerXAnchor.constraint(equalTo: centerX),
            buttonCapsule.widthAnchor.constraint(equalToConstant: UIConstants.layout.browserToolbarHeight + 4),
            buttonCapsule.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
            height
        ]
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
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

        let event: UIControl.Event
        if #available(iOS 14.0, *) {
            event = .menuActionTriggered
        } else {
            event = .touchUpInside
        }
        contextMenuButton.publisher(event: event)
            .sink { [unowned self] _ in
                self.viewModel.viewActionSubject.send(.contextMenuTap(anchor: self.contextMenuButton))
            }
            .store(in: &cancellables)
    }

    private func bindViewModelEvents() {
        viewModel
            .$canGoBack
            .sink { [backButton] in
                backButton.isEnabled = $0
                backButton.alpha = $0 ? 1 : UIConstants.layout.browserToolbarDisabledOpacity
            }
            .store(in: &cancellables)

        viewModel
            .$canGoForward
            .sink { [forwardButton] in
                forwardButton.isEnabled = $0
                forwardButton.alpha = $0 ? 1 : UIConstants.layout.browserToolbarDisabledOpacity
            }
            .store(in: &cancellables)

        viewModel
            .$canDelete
            .sink { [deleteButton] in
                deleteButton.isEnabled = $0
                deleteButton.alpha = $0 ? 1 : UIConstants.layout.browserToolbarDisabledOpacity
            }
            .store(in: &cancellables)
    }
}
