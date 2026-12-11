//
//  Helper.swift
//  taz.neo
//
//  Created by Ringo on 01.09.20.
//  Copyright © 2020 Norbert Thies. All rights reserved.
//

import UIKit
import NorthLib

extension UIWindow {
  func apply(colorMode: ColorMode){
    switch colorMode {
      case .light: overrideUserInterfaceStyle = .light
      case .dark: overrideUserInterfaceStyle = .dark
      case .system: overrideUserInterfaceStyle = .unspecified
    }
  }
}

extension Defaults{
  static var colorMode: ColorMode {
    get {
      ColorMode(rawValue: Defaults.singleton["colorMode"] ?? "") ?? .light
    }
    set {
      guard colorMode != newValue else { return }
      
      Defaults.singleton["colorMode"] = newValue.rawValue
      UIWindow.activeKeyWindow?.apply(colorMode: newValue)
      Notification.send(globalStylesChangedNotification)
    }
  }
  
  /// The currently active appearance, independent of the selected preference.
  static var darkMode: Bool {
    UIWindow.activeKeyWindow?.traitCollection.userInterfaceStyle == .dark
  }
  
  private static var tmpLastKnownPushToken:String?
  
  static var lastKnownPushToken : String? {
    get {
      return tmpLastKnownPushToken ?? Defaults.singleton["lastKnownPushToken"] }
    set {
      guard newValue != nil else { Log.log("not delete lastKnownPushToken" ); return }
      Defaults.singleton["lastKnownPushToken"] = newValue
      tmpLastKnownPushToken = newValue
    }
  }
  
  struct articleTextSize {
    @Default("articleTextSize")
    static var articleTextSize: Int {
      didSet {
        print("articleTextSize changed to: \(articleTextSize)")
        calculateMinColumnWidth()
      }
    }
    
    static let lbl = UILabel()
    
    static func calculateMinColumnWidth() {
      print("calculateMinColumnWidth")
      /// 49 Char Blindtext to determine the column width minimal complexity
      onMain {
        lbl.numberOfLines = 0
        lbl.text = "die Tageszeitung, Politik, Zukunft, Gesellschaft"
        lbl.doLayout()
        print("label width for \(lbl.text?.count ?? 0) is: \(lbl.width)")
      }
    }
    
    @discardableResult
    static func increase() -> Int {
      let isIpad = Device.isIpad
      guard articleTextSize < (isIpad ? 400 : 250) else { return articleTextSize }
      articleTextSize += articleTextSize < 200 ? 10 : articleTextSize < 250 ? 25 : 50
      return articleTextSize
    }
    
    @discardableResult
    static func decrease() -> Int {
      guard articleTextSize > 50 else { return articleTextSize }
      articleTextSize -= articleTextSize <= 200 ? 10 : articleTextSize <= 250 ? 25 : 50
      return articleTextSize
    }
    
    @discardableResult
    static func set(_ newValue: Int? = 100) -> Int {
      if let val = newValue, 30 < val, val < (Device.isIpad ? 400 : 250) { articleTextSize = val }
      return articleTextSize
    }
  }
  
  static var usageTrackingAllowed : Bool? {
    get {
      return Defaults.singleton["usageTrackingAllowed"]?.bool
    }
    set {
      Defaults.singleton["usageTrackingAllowed"] = newValue?.stringRepresentation
    }
  }
}

fileprivate extension Bool {
  var stringRepresentation: String {
    return self == true ? "true" : "false"
  }
}
