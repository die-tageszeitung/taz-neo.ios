//
//  StarAnimator.swift
//  taz.neo
//
//  Created by Ringo Müller-Gromes on 14.12.26.
//  Copyright © 2026 Ringo Müller-Gromes. All rights reserved.
//


import UIKit

final class StarAnimator {
  
  static func animate(in view: UIView,
                      duration: TimeInterval = 0.4,
                      completion: (() -> Void)? = nil) {
    let starView = UIImageView()
    let img = UIImage(named: "star-fill")?
      .withRenderingMode(.alwaysTemplate)

    starView.image = img
    starView.tintColor = Const.Colors.appIconGrey
    
    starView.contentMode = .scaleAspectFit
    starView.alpha = 0
    starView.translatesAutoresizingMaskIntoConstraints = false
    
    view.superview?.addSubview(starView)
    
    NSLayoutConstraint.activate([
      starView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      starView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
      starView.widthAnchor.constraint(equalToConstant: 36),
      starView.heightAnchor.constraint(equalToConstant: 36)
    ])
    
    view.layoutIfNeeded()

    // Step 1: Fade out view and fade in star
    UIView.animate(
      withDuration: duration,
      delay: 0,
      options: [.curveEaseOut],
      animations: {
        view.alpha = 0
        starView.alpha = 1
        starView.transform = CGAffineTransform(scaleX: 2, y: 2)
      },
      completion: { _ in

        // Step 2: Move star up-left and fade out
        UIView.animate(
          withDuration: duration,
          delay: 0,
          options: [.curveEaseOut],
          animations: {
            starView.transform = CGAffineTransform(
              translationX: -80,
              y: -500
            ).scaledBy(x: 3.25, y: 3.25)
            starView.alpha = 0
          },
          completion: { _ in
            starView.removeFromSuperview()
            completion?()
          }
        )
      }
    )
  }
}
