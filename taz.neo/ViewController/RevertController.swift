//
//  RevertController.swift
//  taz.neo
//
//  Created by Ringo Müller-Gromes on 11.12.26.
//  Copyright © 2026 Ringo Müller-Gromes. All rights reserved.
//
import UIKit
import NorthLib

// MARK: - Helper to ensure Revert is only shown in Bookmarks

extension TazAppEnvironment {
  static var activeBookmarksViewController: UIViewController? {
    guard let tabVC
            = TazAppEnvironment.sharedInstance.rootViewController
            as? MainTabVC else { return nil }
    guard tabVC.selectedIndex == 1,
          let bookmarksNC = tabVC.selectedViewController as? UINavigationController else { return nil }
    return bookmarksNC.viewControllers.last
  }
}

// MARK: - Window

private final class RevertWindow: UIWindow {
  
  weak var popoverView: UIView?
  
  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    guard let popoverView else { return nil }
    
    let pointInPopover = popoverView.convert(point, from: self)
    
    guard popoverView.bounds.contains(pointInPopover) else {
      return nil
    }
    
    return super.hitTest(point, with: event)
  }
}

// MARK: - RevertController

class RevertController: UIViewController, UIStyleChangeDelegate {
  var notificationObservers: [Notification.Observer] = []
  
  public static func finishLast() {
    (activeWindow?.rootViewController as? RevertController)?.finish(tapped: false, animated: false)
  }
  
  private static var activeWindow: RevertWindow?
  
  private var finishHandler: ((Bool) -> Void)?
  private var isClosing = false
  
  private weak var overlayWindow: RevertWindow?
  private weak var underlyingWindow: UIWindow?
  
  private var outsideTapRecognizer: UITapGestureRecognizer?
  private var outsidePanRecognizer: UIPanGestureRecognizer?
  private var popoverWidthConstraint: NSLayoutConstraint?
  
  private let bottomDistance: CGFloat
  private let padding: CGFloat = 9
  
  private let topLabel: UILabel = {
    let label = UILabel()
    label.numberOfLines = 0
    label.boldContentFont()
    label.textColor = .label
    return label
  }()
  
  private let leftLabel: UILabel = {
    let label = UILabel()
    label.numberOfLines = 0
    label.contentFont()
    label.textColor = .label
    return label
  }()
  
  private let rightLabel: UILabel = {
    let label = UILabel()
    label.numberOfLines = 0
    label.boldContentFont()
    label.textColor = .label
    label.textAlignment = .right
    return label
  }()
  
  private let popoverView: UIView = {
    let view = UIView()
    view.translatesAutoresizingMaskIntoConstraints = false
    view.layer.cornerRadius = 5
    view.clipsToBounds = false
    return view
  }()
  
  private lazy var bottomLabels: UIStackView = {
    let stack = UIStackView(arrangedSubviews: [
      leftLabel,
      rightLabel
    ])
    stack.axis = .horizontal
    stack.alignment = .bottom
    stack.distribution = .fill
    stack.spacing = 12
    return stack
  }()
  
  private lazy var contentStack: UIStackView = {
    let stack = UIStackView(arrangedSubviews: [
      topLabel,
      bottomLabels
    ])
    stack.axis = .vertical
    stack.spacing = 2
    stack.translatesAutoresizingMaskIntoConstraints = false
    return stack
  }()
  
  // MARK: - Initialization
  
  private init(
    topText: String,
    leftText: String,
    rightText: String,
    bottomDistance: CGFloat,
    finishHandler: @escaping (Bool) -> Void
  ) {
    self.bottomDistance = max(0, bottomDistance)
    self.finishHandler = finishHandler
    
    super.init(nibName: nil, bundle: nil)
    
    topLabel.text = topText
    leftLabel.text = leftText
    let attributedRightText
    = NSMutableAttributedString(string: rightText)
    attributedRightText.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: NSRange(location: 0, length: attributedRightText.length))
    rightLabel.attributedText = attributedRightText
  }
  
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }
  
  // MARK: - Public
  
  static func show(
    topText: String = "Artikel",
    leftText: String = "entfernt",
    rightText: String = "Rückgängig?",
    bottomDistance: CGFloat,
    finishHandler: @escaping (Bool) -> Void
  ) {
    guard Thread.isMainThread else {
      DispatchQueue.main.async {
        show(
          topText: topText,
          leftText: leftText,
          rightText: rightText,
          bottomDistance: bottomDistance,
          finishHandler: finishHandler
        )
      }
      return
    }
    
    // Close an existing RevertController first.
    if let existing = activeWindow?.rootViewController as? RevertController {
      existing.finish(tapped: false, animated: true)
      onMain {
        show(
          topText: topText,
          leftText: leftText,
          rightText: rightText,
          bottomDistance: bottomDistance,
          finishHandler: finishHandler
        )
      }
      return
    }
    
    // Find the active application window.
    guard
      let scene = UIApplication.shared.connectedScenes
        .compactMap({ $0 as? UIWindowScene })
        .first(where: { $0.activationState == .foregroundActive }),
      let appWindow = scene.windows.first(where: { $0.isKeyWindow })
        ?? scene.windows.first(where: { !$0.isHidden })
    else {
      return
    }
    
    let controller = RevertController(
      topText: topText,
      leftText: leftText,
      rightText: rightText,
      bottomDistance: bottomDistance,
      finishHandler: finishHandler
    )
    
    let window = RevertWindow(windowScene: scene)
    window.frame = scene.coordinateSpace.bounds
    window.windowLevel = .normal + 1
    window.backgroundColor = .clear
    window.isOpaque = false
    window.rootViewController = controller
    
    controller.overlayWindow = window
    controller.underlyingWindow = appWindow
    
    controller.loadViewIfNeeded()
    
    window.popoverView = controller.popoverView
    
    controller.setupOutsideTap()
    
    activeWindow = window
    
    window.alpha = 0
    window.isHidden = false
    
    UIView.animate(withDuration: 0.2) {
      window.alpha = 1
    }
  }
  
  // MARK: - View Lifecycle
  
  override func viewDidLoad() {
    super.viewDidLoad()
    
    view.backgroundColor = .clear
    
    view.addSubview(popoverView)
    popoverView.addSubview(contentStack)
    
    pin(popoverView.right, to: view.rightGuide(), dist: -7)
    pin(popoverView.bottom, to: view.bottomGuide(), dist: -bottomDistance)
    pin(popoverView.left, greaterThanOrEqualTo: view.left, dist: 9)
    popoverWidthConstraint = popoverView.pinWidth(280)
    pin(contentStack, to: popoverView, dist: padding)
    
    popoverView.addGestureRecognizer(
      UITapGestureRecognizer(
        target: self,
        action: #selector(handlePopoverTap)
      )
    )
    
    registerForStyleUpdates()
    applyStyles()
  }
  
  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    
    let width = min(280, max(0, view.bounds.width - 18))
    popoverWidthConstraint?.constant = width
  }
  
  // MARK: - Styling
  
  func applyStyles() {
    popoverView.backgroundColor =
    Const.SetColor.taz(.popoverSheetBackground).color
    
    if Defaults.darkMode {
      popoverView.addBorder(Const.Colors.appIconGrey, 0.3)
    }
    else {
      popoverView.shadow()
      popoverView.layer.shadowOffset = CGSize(width: 1, height: 1)
    }
    [leftLabel, rightLabel, topLabel].forEach {
      $0.textColor = Const.SetColor.ios(.label).color
    }
  }
  
  // MARK: - Outside Touches
  
  private func setupOutsideTap() {
    guard let underlyingWindow else { return }
    
    let tap = UITapGestureRecognizer(
      target: self,
      action: #selector(handleOutsideTap)
    )
    
    tap.cancelsTouchesInView = false
    tap.delaysTouchesBegan = false
    tap.delaysTouchesEnded = false
    tap.delegate = self
    
    underlyingWindow.addGestureRecognizer(tap)
    outsideTapRecognizer = tap
    
    let pan = UIPanGestureRecognizer(
      target: self,
      action: #selector(handleOutsidePan(_:))
    )
    
    pan.cancelsTouchesInView = false
    pan.delaysTouchesBegan = false
    pan.delaysTouchesEnded = false
    pan.delegate = self
    
    underlyingWindow.addGestureRecognizer(pan)
    outsidePanRecognizer = pan
  }
  
  @objc private func handlePopoverTap() {
    finish(tapped: true)
  }
  
  @objc private func handleOutsideTap() {
    finish(tapped: false)
  }
  
  @objc private func handleOutsidePan(_ recognizer: UIPanGestureRecognizer) {
    guard recognizer.state == .began else { return }
    finish(tapped: false)
  }
  
  // MARK: - Cleanup
  
  private func finish(
    tapped: Bool,
    animated: Bool = true
  ) {
    guard !isClosing else { return }
    isClosing = true
    
    let handler = finishHandler
    finishHandler = nil
    
    // Remove the recognizer from the underlying app window.
    if let recognizer = outsideTapRecognizer {
      underlyingWindow?.removeGestureRecognizer(recognizer)
      outsideTapRecognizer = nil
    }
    
    if let recognizer = outsidePanRecognizer {
      underlyingWindow?.removeGestureRecognizer(recognizer)
      outsidePanRecognizer = nil
    }
    
    let window = overlayWindow
    
    // Notify the caller exactly once.
    handler?(tapped)
    
    let cleanup = { [weak self, weak window] in
      guard let self else { return }
      
      window?.rootViewController = nil
      window?.isHidden = true
      
      if Self.activeWindow === window {
        Self.activeWindow = nil
      }
      
      self.overlayWindow = nil
      self.underlyingWindow = nil
    }
    
    guard animated else { cleanup();  return  }
    
    if tapped {
      StarAnimator.animate(in: popoverView, completion: cleanup)
    }
    else {
      DissolveAnimator.dissolve(popoverView, duration: 0.65, columns: 80, rows: 30, completion: cleanup)
    }
  }
  
  // MARK: - Deinitialization
  deinit {
    if let recognizer = outsideTapRecognizer {
      underlyingWindow?.removeGestureRecognizer(recognizer)
    }
    
    if let recognizer = outsidePanRecognizer {
      underlyingWindow?.removeGestureRecognizer(recognizer)
    }
  }
}

// MARK: - Gesture Recognizer Delegate

extension RevertController: UIGestureRecognizerDelegate {
  
  func gestureRecognizer(
    _ gestureRecognizer: UIGestureRecognizer,
    shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
  ) -> Bool {
    true
  }
}
