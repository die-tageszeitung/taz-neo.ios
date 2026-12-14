//
//  DissolveAnimator.swift
//  taz.neo
//
//  Created by Ringo Müller-Gromes on 11.12.26.
//  Copyright © 2026 Ringo Müller-Gromes. All rights reserved.
//

import UIKit


final class DissolveAnimator {
  
  static func dissolve(
    _ view: UIView,
    duration: TimeInterval = 0.55,
    columns: Int = 18,
    rows: Int = 24,
    removeOriginalFromSuperview: Bool = true,
    completion: (() -> Void)? = nil
  ) {
    guard
      let container = view.superview,
      view.bounds.width > 0,
      view.bounds.height > 0
    else {
      completion?()
      return
    }
    
    // Snapshot der gesamten View erstellen
    let format = UIGraphicsImageRendererFormat()
    format.scale = view.traitCollection.displayScale
    format.opaque = false
    
    let renderer = UIGraphicsImageRenderer(
      size: view.bounds.size,
      format: format
    )
    
    let snapshot = renderer.image { context in
      if !view.drawHierarchy(
        in: view.bounds,
        afterScreenUpdates: true
      ) {
        view.layer.render(in: context.cgContext)
      }
    }
    
    guard let cgImage = snapshot.cgImage else {
      completion?()
      return
    }
    
    // Animationscontainer an Position der Original-View
    let overlay = UIView(
      frame: view.convert(view.bounds, to: container)
    )
    overlay.backgroundColor = .clear
    overlay.isUserInteractionEnabled = false
    overlay.clipsToBounds = false
    
    container.addSubview(overlay)
    view.isHidden = true
    
    let group = DispatchGroup()
    
    let pixelWidth = cgImage.width
    let pixelHeight = cgImage.height
    
    let scaleX = view.bounds.width / CGFloat(pixelWidth)
    let scaleY = view.bounds.height / CGFloat(pixelHeight)
    
    // Snapshot in einzelne Fragmente zerlegen
    for row in 0..<rows {
      for column in 0..<columns {
        
        let x1 = pixelWidth * column / columns
        let x2 = pixelWidth * (column + 1) / columns
        let y1 = pixelHeight * row / rows
        let y2 = pixelHeight * (row + 1) / rows
        
        let cropRect = CGRect(
          x: x1,
          y: y1,
          width: x2 - x1,
          height: y2 - y1
        )
        
        guard let fragment = cgImage.cropping(
          to: cropRect
        ) else {
          continue
        }
        
        let image = UIImage(
          cgImage: fragment,
          scale: snapshot.scale,
          orientation: .up
        )
        let frame = CGRect(
          x: CGFloat(x1) * scaleX,
          y: CGFloat(y1) * scaleY,
          width: CGFloat(x2 - x1) * scaleX,
          height: CGFloat(y2 - y1) * scaleY
        )
        
        let tile = UIImageView(image: image)
        tile.frame = frame
        tile.contentMode = .scaleToFill
        tile.clipsToBounds = false
        
        overlay.addSubview(tile)
        // Sanft nach oben driftende Partikel

        // Horizontale Streuung: überwiegend zur Mitte hin
        let centerX = frame.midX / overlay.bounds.width
        let distanceFromCenter = abs(centerX - 0.5)

        // Am Rand etwas mehr horizontale Bewegung
        let horizontalSpread = 8 + distanceFromCenter * 20

        let dx = CGFloat.random(
            in: 10-horizontalSpread...horizontalSpread+60
        )

        // Alle Partikel bewegen sich nach oben
        // Leichte individuelle Variation
        let dy = CGFloat.random(in: -75 ... -35)

        // Sehr dezente Rotation
        let rotation = CGFloat.random(in: -0.10...0.10)

        // Nur minimal schrumpfen
        let scale = CGFloat.random(in: 0.92...0.98)

        let finalTransform = CGAffineTransform(
            translationX: dx,
            y: dy
        )
        .rotated(by: rotation)
        .scaledBy(x: scale, y: scale)

        let delay = Double.random(in: 0...0.25)

        group.enter()

        UIView.animate(
            withDuration: duration,
            delay: delay,
            options: [.curveEaseInOut, .beginFromCurrentState],
            animations: {
                tile.transform = finalTransform
                tile.alpha = 0
            },
            completion: { _ in
                tile.removeFromSuperview()
                group.leave()
            }
        )

      }
    }
    
    group.notify(queue: .main) {
      overlay.removeFromSuperview()
      
      if removeOriginalFromSuperview {
        view.removeFromSuperview()
      } else {
        view.isHidden = false
      }
      
      completion?()
    }
  }
  
}
