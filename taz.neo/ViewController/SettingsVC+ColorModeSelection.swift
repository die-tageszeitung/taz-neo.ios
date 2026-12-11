//
//  SettingsVC+ColorModeSelection.swift
//  taz.neo
//
//  Created by Ringo Müller-Gromes on 11.12.26.
//  Copyright © 2026 Ringo Müller-Gromes. All rights reserved.
//


import NorthLib
import UIKit

extension SettingsVC{
  func updateColorModeSelectionCell(){
    colorModeCell.setValue(Defaults.colorMode.longTitle)
  }
  
  func showColorModeSelection() {
    let items = [
      SettingsSelectionViewController<ColorMode>.Item(
        .light,
        title: ColorMode.light.longTitle,
        detailText: nil
      ),
      SettingsSelectionViewController<ColorMode>.Item(
        .dark,
        title: ColorMode.dark.longTitle,
        detailText: nil
      ),
      SettingsSelectionViewController<ColorMode>.Item(
        .system,
        title: ColorMode.system.longTitle,
        detailText: ColorMode.system.detailText
      )
    ]
    
    /**
     * explanation text options:
     * 1. Auswahl zwischen heller und dunkler Darstellung oder automatische Übernahme der Systemeinstellung.
     * 2. Festlegung der hellen oder dunklen Darstellung von Inhalten und Bedienelementen. Alternativ wird die Systemeinstellung übernommen.
     * 3. Hier kann zwischen heller und dunkler Darstellung gewählt oder die Geräteeinstellung übernommen werden.
     * 4. Festlegung der hellen oder dunklen Darstellung von Inhalten und Bedienelementen oder Übernahme der Systemeinstellung.
     */
    let controller = SettingsSelectionViewController(
      title: "Erscheinungsbild",
      explanation: "Festlegung der hellen oder dunklen Darstellung von Inhalten und Bedienelementen oder Übernahme der Systemeinstellung.",
      items: items,
      selectedOption: Defaults.colorMode
    ) { [weak self] selection in
      guard let self else { return }
      Defaults.colorMode = selection
      self.updateColorModeSelectionCell()
    }
    
    navigationController?.pushViewController(
      controller,
      animated: true
    )
  }
}



enum ColorMode: String, CaseIterable {
  case light
  case dark
  case system

  var shortTitle: String {
    switch self {
    case .light:  return "Hell"
    case .dark:   return "Dunkel"
    case .system: return "Wie im System"
    }
  }

  var detailText: String? {
    switch self {
    case .light:
      return "Die App wird immer im hellen Erscheinungsbild angezeigt."
    case .dark:
      return "Die App wird immer im dunklen Erscheinungsbild angezeigt."
    case .system:
      return "Die App übernimmt automatisch die Geräteeinstellung."
    }
  }

  var longTitle: String {
    switch self {
      case .light: return "Heller Hintergrund"
      case .dark: return "Dunkler Hintergrund"
      case .system: return "wie System"
    }
  }
}
