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
            NSLayoutConstraint.deactivate(railConstraints + horizontalConstraints)
            railConstraints = railEdge.map(makeRailConstraints) ?? []
            NSLayoutConstraint.activate(railEdge == nil ? horizontalConstraints : railConstraints)
            updateRailAppearance()
        }
    }

    /// The color of the rail, such as the background of the page beside it, with icons that contrast
    /// with it. `nil`, and any horizontal toolbar, keep the toolbar's own colors.
    public var railBackgroundColor: UIColor? {
        didSet { updateRailAppearance() }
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

        stackView.addArrangedSubview(backButton)
        stackView.addArrangedSubview(forwardButton)
        stackView.addArrangedSubview(deleteButton)
        stackView.addArrangedSubview(contextMenuButton)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stackView)

        NSLayoutConstraint.activate([
            backgroundView.topAnchor.constraint(equalTo: topAnchor),
            backgroundView.leadingAnchor.constraint(equalTo: leadingAnchor),
            backgroundView.trailingAnchor.constraint(equalTo: trailingAnchor),
            backgroundView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])

        horizontalConstraints = [
            stackView.topAnchor.constraint(equalTo: topAnchor),
            stackView.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor),
            stackView.heightAnchor.constraint(equalToConstant: UIConstants.layout.browserToolbarHeight)
        ]
        NSLayoutConstraint.activate(horizontalConstraints)
    }

    private func updateRailAppearance() {
        let color = railEdge == nil ? nil : railBackgroundColor
        backgroundView.backgroundColor = color ?? .foundation
        overrideUserInterfaceStyle = color.map { $0.prefersDarkContent() ? .light : .dark } ?? .unspecified
    }

    /// Pins the buttons to the bottom of the system's bar region on `edge`, which keeps them clear
    /// of the camera on iPhone Duo, or to the bottom of the whole toolbar before iOS 27.2.
    private func makeRailConstraints(edge: UIRectEdge) -> [NSLayoutConstraint] {
        var guide: UILayoutGuide = safeAreaLayoutGuide
        if #available(iOS 27.2, *) {
            guide = layoutGuide(for: .bar(onEdge: edge))
        }
        let height = stackView.heightAnchor.constraint(equalToConstant: UIConstants.layout.browserToolbarHeight * 4)
        height.priority = .defaultHigh
        return [
            stackView.topAnchor.constraint(greaterThanOrEqualTo: guide.topAnchor),
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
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
