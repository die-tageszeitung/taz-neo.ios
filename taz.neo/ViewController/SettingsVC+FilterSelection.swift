//
//  SettingsVC+FilterSelection.swift
//  taz.neo
//
//  Created by Ringo Müller-Gromes on 11.12.26.
//  Copyright © 2026 Ringo Müller-Gromes. All rights reserved.
//

import NorthLib
import UIKit

extension SettingsVC{
  func updateFilterSelectionCell(){
    filterSelectionCell.setValue(currentFilterSelection.title)
  }
  
  func showFilterSelection() {
    let items = [
      SettingsSelectionViewController<FilterSelection>.Item(
        .menu,
        title: FilterSelection.menu.title,
        detailText: FilterSelection.menu.detailText
      ),
      SettingsSelectionViewController<FilterSelection>.Item(
        .buttons,
        title: FilterSelection.buttons.title,
        detailText: FilterSelection.buttons.detailText
      ),
      SettingsSelectionViewController<FilterSelection>.Item(
        .both,
        title: FilterSelection.both.title,
        detailText: FilterSelection.both.detailText
      )
    ]
    
    let controller = SettingsSelectionViewController(
      title: "Filterauswahl",
      explanation: "Lege fest, wie die Filterauswahl in der Ausgabenübersicht (Home) angezeigt wird.",
      items: items,
      selectedOption: currentFilterSelection
    ) { [weak self] selection in
      guard let self else { return }
      self.currentFilterSelection = selection
      self.updateFilterSelectionCell()
    }
    
    navigationController?.pushViewController(
      controller,
      animated: true
    )
  }
}

enum FilterSelection: String, CaseIterable {
  case menu
  case buttons
  case both
  
  var title: String {
    switch self {
      case .menu:    return "Menü"
      case .buttons: return "Schaltflächen"
      case .both:    return "Menü und Schaltflächen"
    }
  }
  
  var detailText: String? {
    switch self {
      case .both:
        return "Zeigt die Filterauswahl sowohl im Darstellungsmenü als auch direkt als Schaltflächen in der Ausgabenübersicht an."
      case .menu:
        return "Zeigt die Filterauswahl ausschließlich im Darstellungsmenü der Ausgabenübersicht an."
      case .buttons:
        return "Zeigt die Filterauswahl ausschließlich als Schaltflächen in der Ausgabenübersicht an. (Standard)"
    }
  }
}
