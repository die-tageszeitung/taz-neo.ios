//
//  SceneDelegate.swift
//  taz.neo
//
//  Created by Ringo Müller on 06.02.26.
//  Copyright © 2026 taz. All rights reserved.
//

import UIKit
import NorthLib

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
  
  var window: UIWindow?

  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    guard let windowScene = scene as? UIWindowScene else { return }
    
    let window = UIWindow(windowScene: windowScene)
    window.rootViewController = TazAppEnvironment.sharedInstance.rootViewController
    window.makeKeyAndVisible()
    applyInterfaceStyleGlobally()
    self.window = window
    
    // handle Push if any
    if let notification = connectionOptions.notificationResponse {
      Log.appStartContext = .handlePushNotification
      TazAppEnvironment.openedFromNotificationCenter =
      notification.notification.request.content.userInfo.articlePushData
    } else {
      Log.appStartContext = .foregroundUserStarted
    }
    
    // handle Universal Link if any on appstart
    if let activity = connectionOptions.userActivities.first(
      where: {$0.activityType == NSUserActivityTypeBrowsingWeb}),
       let url = activity.webpageURL {
      TazAppEnvironment.sharedInstance.receiveUniversalLink(url)
    }
    
    // handle Shortcut if any
    if let shortcutItem = connectionOptions.shortcutItem {
        TazAppEnvironment.sharedInstance.handleShortcutItem(shortcutItem)
    }
  }
  
  func windowScene(
    _ windowScene: UIWindowScene,
    performActionFor shortcutItem: UIApplicationShortcutItem,
    completionHandler: @escaping (Bool) -> Void
  ) {
      TazAppEnvironment.sharedInstance.handleShortcutItem(shortcutItem)
      completionHandler(true)
  }
  
  func applyInterfaceStyleGlobally() {
    UIWindow.activeKeyWindow?.apply(colorMode: Defaults.colorMode)
//    let colorMode = Defaults.colorMode
//    UIApplication.shared.connectedScenes
//      .compactMap { $0 as? UIWindowScene }
//      .flatMap { $0.windows }
//      .forEach {
//        $0.apply(colorMode: colorMode)
//      }
  }
  
  func scene(
    _ scene: UIScene,
    didReceiveRemoteNotification userInfo: [AnyHashable : Any],
    fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
  ) {
      TazAppEnvironment.openedFromNotificationCenter = userInfo.articlePushData
      completionHandler(.noData)
  }

  // handle Universal Link in running app
  func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
    guard
      userActivity.activityType == NSUserActivityTypeBrowsingWeb,
      let url = userActivity.webpageURL
    else {
      return
    }
    TazAppEnvironment.sharedInstance.receiveUniversalLink(url)
  }
}
