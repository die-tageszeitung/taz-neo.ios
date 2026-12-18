//
//  BackgroundDownloadService+AppResume.swift
//  taz.neo
//
//  Created by Ringo Müller on 20.05.25.
//  Copyright © 2025 Norbert Thies. All rights reserved.
//

import Foundation
import NorthLib

/// MARK: - Application Resume Handling
extension BackgroundDownloadService {
  ///fast & lightweight...do not load from json!
  func handleEnterForeground() {
    onThread { [weak self] in
      self?.backgroundSession.resume(archived: false, priority: 1.0)
    }
    if tempStorage.hasActiveDownloads {
      log("BackgroundDownload: App entered foreground, execute pending tasks...")
      if let feed = TazAppEnvironment.sharedInstance.feederContext?.masterFeed {
        handlePendingTasks(in: feed)
        return
      }
      Notification.receiveOnce(Const.NotificationNames.feederReady){[weak self] _ in
        guard let feed = TazAppEnvironment.sharedInstance.feederContext?.masterFeed else { return }
        self?.handlePendingTasks(in: feed)
      }
    }
  }
}
