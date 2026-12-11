//
//  PropertyWrapper.swift
//  taz.neo
//
//  Created by Ringo Müller-Gromes on 11.12.26.
//  Copyright © 2026 Ringo Müller-Gromes. All rights reserved.
//

import NorthLib
import UIKit

@propertyWrapper
struct DefaultEnum<Enum: RawRepresentable> where Enum.RawValue == String {
  
  private let key: String
  private let defaultValue: Enum
  
  var wrappedValue: Enum {
    get {
      guard let rawValue = UserDefaults.standard.string(forKey: key),
            let value = Enum(rawValue: rawValue) else {
        return defaultValue
      }
      return value
    }
    set {
      UserDefaults.standard.set(newValue.rawValue, forKey: key)
    }
  }
  
  init(
    _ key: String,
    default defaultValue: Enum
  ) {
    self.key = key
    self.defaultValue = defaultValue
  }
}
