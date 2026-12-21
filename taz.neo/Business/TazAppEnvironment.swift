//
//  TazAppEnvironment.swift
//  taz.neo
//
//  Created by Ringo Müller on 01.03.22.
//  Copyright © 2022 Norbert Thies. All rights reserved.
//

import NorthLib
import UIKit
import BackgroundTasks

class TazAppEnvironment: NSObject, DoesLog, NotificationObserving {
  
  var notificationObservers: [Notification.Observer] = []
  var helpButtonBottomOffset: CGFloat = 56.0 ///56 == default/initial tabbar height
  deinit { removeObservers() }
  
  var invalidUniversalLinkOpenPopup = false
  
  var appOpenedByUniversalLinkUrl: URL?
  
  @Default("autoSyncBookmarks")
  var autoSyncBookmarks: Bool
  
  @Default("requestedSyncBookmarks")
  var requestedSyncBookmarks: Bool
  
  fileprivate var lastBackgroundDownloadingIssueDateKey: String?
  
  class Spinner: UIViewController {
    #warning("Required? try to remove and test, handled in MainTabVc, but for startup?")
    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
      super.viewWillTransition(to: size, with: coordinator)
      Notification.send(Const.NotificationNames.viewSizeTransition,
                        content: size,
                        error: nil,
                        sender: nil)
    }
    
    convenience init() {
      self.init(nibName: nil, bundle: nil)
      self.view.backgroundColor = .black
      let spinner = UIActivityIndicatorView()
      view.addSubview(spinner)
      spinner.style = .medium
      spinner.color = .white
      spinner.centerAxis()
      spinner.startAnimating()//spinner startet initial auf langsamen Gerät nicht
      let lb = UILabel()
      lb.text = "Aktualisiere Daten..."
      lb.textAlignment = .center
      view.addSubview(lb)
      lb.numberOfLines = 0
      pin(lb.left, to: view.left, dist: 10.0)
      pin(lb.right, to: view.right, dist: -10.0)
      lb.contentFont(size: 13.0)
      lb.textColor = .lightGray
      pin(lb.top, to: spinner.bottom, dist: 20.0)
      onMain(after: 8.0) {
        lb.text = "Ups, das dauert aber heute lang!\n\nBitte überprüfen Sie Ihre Internetverbindung oder tippen Sie bitte hier, um uns einen Fehler zu melden."
        lb.onTapping {_ in
          TazAppEnvironment.sharedInstance.showFeedbackErrorReport(screenshot: UIWindow.screenshot)
          lb.text = "Falls das Problem weiterhin besteht und die taz Server erreichbar sind:\n• Fehlerbericht wurde erfolgreich gesendet\n• taz.de ist im Browser erreichbar\nbeenden Sie bitte die App und starten sie diese neu."
        }
      }
    }
  }
  
  var audioDisclaimerPlayed: Bool = false
  
  private var threeFingerAlertOpen: Bool = false
  private var devGestureRecognizer: UIGestureRecognizer?
  
  var shouldShowNotifications = true
  
  public private(set) lazy var rootViewController: UIViewController = {
    // Startup Splash Screen!
    Spinner()
  }() {
    didSet {
      if let old = oldValue as? MainTabVC {
        old.cleanup()
      }
      //return;//Simulate Connect Errors
      guard let window = UIApplication.shared.activeKeyWindow else { return }
      window.hideAnimated { [weak self] in
        guard let self = self else { return }
        window.rootViewController = self.rootViewController
        window.showAnimated()
        self.setupTopMenus(targetWindow: window)
      }
    }
  }
  
  public static var masterFeed: StoredFeed? { sharedInstance.feederContext?.masterFeed }
  public static var storedFeeder: StoredFeeder? { sharedInstance.feederContext?.storedFeeder }
  public static var selectedFeed: StoredFeed? {
    get {  sharedInstance.feederContext?.selectedFeed }
    set {
      Usage.track(Usage.event.home.showFeed, name: newValue?.displayName)
      sharedInstance.feederContext?.selectedFeed = newValue
    }
  }
  
  public static let sharedInstance = TazAppEnvironment()
  ///shared startup info
  public static var openedFromNotificationCenter:PushNotification.Payload.ArticlePushData?
  
  lazy var consoleLogger = Log.Logger()
  public static let fileLogger = Log.FileLogger()
  var fileLogger:Log.FileLogger  {  Self.fileLogger }
  var feederContext: FeederContext? { didSet {
    oldValue?.netAvailability.netAvailability = nil
    oldValue?.removeObservers()
  }}
  var service: IssueOverviewService? { didSet { oldValue?.removeObservers() }}
  let net = NetAvailability()
  
  var authenticator: Authenticator? { return feederContext?.authenticator }
  
  //ToDo Refactor this, make a small Business which includes Settings, Accound Expired, handle login with expiredAccount ... when implement login with expiredAccount
  ///Last error: loggedIn with Expired Account, ExpiredAccountFeederError was not unset when login with other account, when this also expiures (in one App Session!) popup not shown, no more "Ihr Konto ist wieder aktiv"
  ///...expired Info not shown in Settings until App-Restart; Under demo Article No Info
  public var expiredAccountInfoShown = false {
    didSet {
      if expiredAccountInfoShown == false {
        feederContext?.clearExpiredAccountFeederError()
      }
    }
  }
  
  var nextWindowSize: CGSize

  @Key("dataPolicyAccepted")
  public var dataPolicyAccepted: Bool
  
  @Key("tazAccountLoginCount")
  public var tazAccountLoginCount: Int
  
  @Key("usageTrackingAcceptanceTesting")
  fileprivate var usageTrackingAcceptanceTesting: Bool
  
  @Default("articleTextSize")
  private var articleTextSize: Int
  
  public internal(set) var isErrorReporting = false {
    didSet {
      print("isErrorReporting set to: \(isErrorReporting)")
    }
  }
  public internal(set) var gqlErrorShown = false
  public internal(set) var lastErrormessage: String?
  private var isForeground = false
  
  override init(){
    nextWindowSize = UIWindow.size
    super.init()
    Notification.receive(UIApplication.willResignActiveNotification, observer: self) { [weak self] _ in
      self?.goingBackground()
    }
    Notification.receive(UIApplication.willEnterForegroundNotification, observer: self) { [weak self] _ in
      self?.goingForeground()
    }
    Notification.receive(UIApplication.willTerminateNotification, observer: self) { [weak self] _ in
      self?.appWillTerminate()
    }
    setup()
    registerForStyleUpdates()
  }
  
  func setup(){
    setupLogging()
    setupFeeder()
  }
  
  func setupLogging() {
    Log.setupLogging(caller: self,
                     fileLogger: Self.fileLogger,
                     errorReportingDelegate: self,
                     net: net)
  }
  
  func startup() {
    let dfl = Defaults.singleton
    let nStarted = dfl["nStarted"]!.int!
    let lastStarted = dfl["lastStarted"]!.usTime
    var lastTerminated = " killed (no time)"
    if let last = dfl["lastTerminated"] {
      let lastTime = last.usTime
      if lastTime.sec > 1 { lastTerminated = lastTime.toString() }
    }
    log("Startup: #\(nStarted), last: \(lastStarted.toString()) - \(lastTerminated)")
    log("=========================================================================")
    logKeychain(msg: "initial")
    logSystemEvents()
    let now = UsTime.now
    dfl["nStarted"] = "\(nStarted + 1)"
    dfl["lastStarted"] = "\(now.sec)"
    dfl["lastTerminated"] = "0"
    SharedTazFont.register(Const.Fonts.tazFont())
    showHome()
    feederContext?.updateResources(toVersion: -1)
    ///initially setup can register otherwise the first login call did not has register form even if possible
    onMainAfter { [weak self] in
      self?.log("can register? \(StoreBusiness.canRegister)")
      guard let trackingId = Usage.shared.visitorId else { return }
      guard SettingsVC.isSpecialSettingAvailable || self?.isTazUser() == true else { return }
      self?.log("Matomo ID for internal Users (alpha-Apps, Simulator and taz.de Users only):\n\(trackingId)")
    }
  }
  
  func goingBackground() {
    isForeground = false
    ArticleDB.save()
    debug("Database saved")
    BackgroundDownloadService.shared.handleGoingBackground()
    debug("Going background")
  }
  
  func goingForeground() {
    isForeground = true
    debug("Entering foreground is connected?: \(feederContext?.isConnected ?? false)")
  }
  
  func appWillTerminate() {
    RevertController.finishLast()///ensure last deleted Bookmark is persisted
    ArticleDB.save()//You have 5 Seconds!!
    log("App is going to be terminated")
    Defaults.singleton["lastTerminated"] = "\(UsTime.now.sec)"
  }
 
  func deleteAll() {
    reset(isDelete: true)
  }
  
  private func deleteData() {
    for f in Dir.appSupport.scan() {
      debug("remove: \(f)")
      File(f).remove()
    }
    log("App data deleted.")
  }
  
  func reset(isDelete: Bool = true) {
    log("⚠️ RESET CALLED \(isDelete)")
    let oldRoot = rootViewController
    rootViewController = Spinner()
    oldRoot.removeObserversRecursively()
    oldRoot.dismiss(animated: false)
    service = nil
    feederContext?.release(isRemove: isDelete) { [weak self] in
      guard let self else { return }
      Bookmarks.reinitialize()
      Defaults.reinitialize()
      CloudDefaults.reinitialize()
      self.feederContext = nil
      if isDelete { self.deleteData() }
      self.setupFeeder(isStartup: false)
    }
  }
  

  static var hasValidAuth: Bool { Self.sharedInstance.hasValidAuth }
  static var isAuthenticated: Bool { Self.sharedInstance.isAuthenticated }
  
  var isAuthenticated: Bool {
    feederContext?.isAuthenticated
    ?? (DefaultAuthenticator.getUserData().token != nil)
  }
  
  var hasValidAuth: Bool { !shouldAuthenticate }
  
  ///show login or expired Form
  var shouldAuthenticate: Bool{ !isAuthenticated || Defaults.expiredAccount }
  
  func deleteUserData(logoutFromServer: Bool = false, resetAppState: Bool) {
    SimpleAuthenticator.deleteUserData(logoutFromServer: logoutFromServer)
    Defaults.expiredAccountDate = nil
    if resetAppState == true {
      let dfl = Defaults.singleton
      dfl["isTextNotification"] = "true"
      Defaults.deleteAppStateDefaults()
    }
    feederContext?.gqlFeeder.authToken = nil
    feederContext?.endPolling()
    
    autoSyncBookmarks = false
    requestedSyncBookmarks = false
    
    logKeychain(msg: "after delete")
    onThreadAfter {
      Notification.send(Const.NotificationNames.logoutUserDataDeleted)
    }
    expiredAccountInfoShown = false
    feederContext?.setupRemoteNotifications(force: true)
    feederContext?.checkForNewIssues()
  }
  
  func testNotification(type: NotificationType) {
    if let pushToken = Defaults.singleton["pushToken"] {
      feederContext?.gqlFeeder.testNotification(pushToken: pushToken, request: type) {_ in}
    }
  }
  
  func setupFeeder(isStartup: Bool = true) {
    let feeder = Defaults.currentFeeder
    log("Connecting to feeder: \(feeder.name)")
    Notification.receiveOnce("feederReady", observer: self) { [weak self] notification in
      guard let self, let fctx = notification.sender as? FeederContext else { return }
      self.debug(fctx.storedFeeder?.toString() ?? "-")
      if isStartup { self.startup() }
      else {
        log("Setup Feeder after App Reset...rotate logfile")
        TazAppEnvironment.fileLogger.rotateIfNeeded(force: true)
        self.showHome()
      }
      
      if let sf = feederContext?.masterFeed {
        let latestLocalIssue = StoredIssue.latest(feed: sf)
        if latestLocalIssue?.isComplete == false {
          BackgroundDownloadService.downloadNewIssueOnAppForeground(caller: "setupFeeder, latest local issue (\(latestLocalIssue?.date.short ?? "-")) is incompleete")
        }
      }
      else {
        log("ERROR cannot finalizePendingDownloads, missing SortFeed")
      }
      _ = Usage.shared//init usage, setup Tracking
      
      if let link = appOpenedByUniversalLinkUrl {
        appOpenedByUniversalLinkUrl = nil
        receiveUniversalLink(link)
      }
    }
    feederContext = FeederContext(name: feeder.name, url: feeder.url)
  }
  
  // Logs Keychain variables if in debug mode
  func logKeychain(msg: String? = nil) {
    var str = ""
    for k in ["id", "password", "token", "dataPolicyAccepted"] {
      var val = Keychain.singleton[k]
      if k == "password" && val != nil { val = "defined (but hidden on purpose)" }
      else if k == "token" && val != nil { val = val![0..<30] }
      str += "  \(k): \(val ?? "undefined")\n"
    }
    str = str[0..<str.count-1]
    var intro = "Keychain variables"
    if let msg = msg { intro += " (\(msg))" }
    intro += ":\n"
    debug("\(intro)\(str)")
  }
  
  func logRelevantSettings() {
    let settings = """
        Current app settings for diagnostics
        ---
        \(Defaults.singleton.currentValues.sorted().joined(separator: ", "))
        ---
        \(self.deviceDiagnostics)
        ---
        BackgroundSession.hasOpenDownloads: \(BackgroundDownloadService.shared.backgroundSession.hasOpenDownloads)
        BackgroundDownloadService.tempStorage.hasActiveDownloads: \(BackgroundDownloadService.shared.tempStorage.hasActiveDownloads)
        ---
    """
    self.log(settings)
  }
  
  var deviceDiagnostics:String {
    UIDevice.current.isBatteryMonitoringEnabled = true
    let lastBoot = Date(timeIntervalSinceNow: -ProcessInfo.processInfo.systemUptime)
    let batteryLevel = UIDevice.current.batteryLevel
    let batteryState = UIDevice.current.batteryState.customDescription
    let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    UIDevice.current.isBatteryMonitoringEnabled = false
    return("""
      last device restart: \(lastBoot.dateAndTime)
      battery: \(batteryLevel * 100)%, batteryState: \(batteryState), is lowPower mode: \(lowPower)
      """)
  }
  
  func logSystemEvents() {
    
    NotificationCenter.default.addObserver(forName: NSNotification.Name.NSProcessInfoPowerStateDidChange,
                                           object: nil,
                                           queue: nil,
                                           using: { [weak self] _ in
      self?.log("isLowPowerModeEnabled: \(ProcessInfo.processInfo.isLowPowerModeEnabled)")
    })
    
    NotificationCenter.default.addObserver(forName: UIApplication.backgroundRefreshStatusDidChangeNotification,
                                           object: nil,
                                           queue: nil,
                                           using: { [weak self] _ in
      self?.log("backgroundRefreshStatus: \(UIApplication.shared.backgroundRefreshStatus)")
    })
    
    self.log("isLowPowerModeEnabled: \(ProcessInfo.processInfo.isLowPowerModeEnabled)")
    self.log("backgroundRefreshStatus: \(UIApplication.shared.backgroundRefreshStatus)")
  }
  
  func showHome() {
    guard let feederContext = self.feederContext else {
      log("FeaderContextNot ready!")
      return
    }
    guard let selectedFeed = feederContext.selectedFeed as? StoredFeed else {
      log("StoredFeeder not ready!")
      Notification.receiveOnce(Const.NotificationNames.publicationDatesChanged, observer: self){[weak self] _ in
        self?.showHome()
      }
      return
    }
    let issueOverviewService = service ?? IssueOverviewService(feederContext: feederContext, selectedFeed: selectedFeed)
    Usage.track(Usage.event.home.showFeed, name: selectedFeed.displayName.appending(" (initial)"))
    self.service = issueOverviewService
    self.rootViewController = MainTabVC(feederContext: feederContext,
                                        service: issueOverviewService)
    feederContext.setupRemoteNotifications()
  }
  
  #warning("TODO: unify with DefaultAuthenticator.isTazLogin")
  private func isTazUser() -> Bool {
    let dfl = Defaults.singleton
    let id = dfl["id"]
    if let id = id, id =~ ".*\\@taz\\.de$" { return true }
    return false
  }
  
  // is called after successful login
  func addThreeFingerMenu(targetWindow:UIWindow?) {
    guard devGestureRecognizer == nil else { return }
    let reportLPress3 = UILongPressGestureRecognizer(target: self,
        action: #selector(threeFingerTouch))
    reportLPress3.numberOfTouchesRequired = 3
    targetWindow?.isUserInteractionEnabled = true
    targetWindow?.addGestureRecognizer(reportLPress3)
    devGestureRecognizer = reportLPress3
  }
  
  static func checkcDevMenu() {
    guard let window = UIApplication.shared.activeKeyWindow else { return }
    let env = TazAppEnvironment.sharedInstance
    if env.isTazUser() { env.addThreeFingerMenu(targetWindow: window) }
    else if let recog = env.devGestureRecognizer, !App.isAlpha {
      window.removeGestureRecognizer(recog)
      env.devGestureRecognizer = nil
    }
  }
  
  func setupTopMenus(targetWindow:UIWindow) {
    self.threeFingerAlertOpen = false
    let reportLPress2 = UILongPressGestureRecognizer(target: self,
        action: #selector(twoFingerErrorReportActivated))
    reportLPress2.numberOfTouchesRequired = 2
    targetWindow.isUserInteractionEnabled = true
    targetWindow.addGestureRecognizer(reportLPress2)
    if App.isAlpha || isTazUser() { addThreeFingerMenu(targetWindow: targetWindow) }
  }
  
  @objc func threeFingerTouch(_ sender: UIGestureRecognizer) {
    if threeFingerAlertOpen { return } else { threeFingerAlertOpen = true }
    var actions: [UIAlertAction] = []
    let dfl = Defaults.singleton
    
    let akActive = self.usageTrackingAcceptanceTesting ? "Aktiv" : "Inaktiv"
    
    actions.append(Alert.action("Abo-Push anfordern") {[weak self] _ in self?.testNotification(type: NotificationType.subscription) })
    actions.append(Alert.action("Download-Push anfordern") {[weak self] _ in self?.testNotification(type: NotificationType.newIssue) })
    actions.append(Alert.action("Tracking AK Test: \(akActive)") {[weak self] _ in
      guard let self = self else { return }
      self.usageTrackingAcceptanceTesting = !self.usageTrackingAcceptanceTesting})
    if App.isAlpha { actions.append(contentsOf: UIAlertAction.developerPushActions(callback: { _ in })) }
    let sMin = Alert.action("Simuliere höhere Minimalversion") { _ in
      dfl["simulateFailedMinVersion"] = "true"
      Alert.confirm(title: "Beenden",
                    message: "Die App wird jetzt beendet, zum Simulieren bitte neu starten") { terminate in
        if terminate { exit(0) }
      }
    }
    actions.append(sMin)
    let sCheck = Alert.action("Simuliere höhere Version im AppStore") { _ in
      dfl["simulateNewVersion"] = "true"
      Alert.confirm(title: "Beenden",
                    message: "Die App wird jetzt beendet, zum Simulieren bitte neu starten") { terminate in
        if terminate { exit(0) }
      }
    }
    actions.append(sCheck)
    
    actions.append(UIAlertAction.simulateIssueRefresh{_ in})
    
    ///Simulate App Termination by System not forced by user
    ///may wait some minutes to test backgroud data update by push
    if (DefaultAuthenticator.getUserData().id ?? "") == "ringo.mueller@taz.de" {
      actions.append(Alert.action("App beenden") {_ in exit(0)})
    }
    
    let title = App.appInfo + "\n" + App.authInfo(with: feederContext)
    Alert.actionSheet(title: title,
                      actions: actions) { [weak self] in
      self?.threeFingerAlertOpen = false
    }
  }
  
  @objc func twoFingerErrorReportActivated(_ sender: UIGestureRecognizer) {
    if isErrorReporting == true { return }//Prevent multiple Calls
    showFeedbackErrorReport(screenshot: UIWindow.screenshot)
  }
  
  func showFeedbackErrorReport(_ feedbackType: FeedbackType? = nil, screenshot: UIImage? = nil, messageText: String? = nil) {
    isErrorReporting = true //No Check here to ensure error reporting is available at least from settings
    logRelevantSettings()
    FeedbackComposer.showWith(logData: fileLogger.mem?.data,
                              messageText: messageText,
                              screenshot: screenshot,
                              feederContext: self.feederContext,
                              feedbackType: feedbackType) {[weak self] didSend in
      self?.log("Feedback send? \(didSend)")
      self?.isErrorReporting = false
    }
  }

  
  static func updateDefaultsIfNeeded(){
    let dfl = Defaults.singleton
    ///No Force Write here! Only set missing values
    dfl.setDefaults(values: ConfigDefaults)
  }
  
  static func setupDefaultStyles(){
    if let defaultFontName = Const.Fonts.contentFontName,
       let defaultFont10 =  UIFont(name: defaultFontName, size: 10){
      UITabBarItem.appearance()
        .setTitleTextAttributes([NSAttributedString.Key.font:defaultFont10],
                                for: .normal)
      let appearance = UIToolbarAppearance()
      appearance.configureWithOpaqueBackground()  // macht den Hintergrund undurchsichtig
      appearance.backgroundColor = Const.Colors.iOSDark.secondarySystemBackground
//      appearance.backgroundColor = Const.Colors.iOSDark.secondarySystemBackground
      UIToolbar.appearance().standardAppearance = appearance
      if #available(iOS 15.0, *) {
        UIToolbar.appearance().scrollEdgeAppearance = appearance
      }
      //Not working
      // UILabel.appearance(whenContainedInInstancesOf: [UIDatePicker.self]) ...
      // UILabel.appearance().font = Const.Fonts.contentFont
            
//      UITabBarItem.appearance()
//        .setTitleTextAttributes([NSAttributedString.Key.font:defaultFont10],
//                                for: .selected)
//      #warning("in search ugly fly in effect in simulator")
//      UIBarButtonItem.appearance(whenContainedInInstancesOf: [UISearchBar.self])
//        .setTitleTextAttributes([NSAttributedString.Key.font:defaultFont],
//                                for: .normal)
//      UIBarButtonItem.appearance(whenContainedInInstancesOf: [UISearchBar.self])
//        .setTitleTextAttributes([NSAttributedString.Key.font:defaultFont],
//                                for: .selected)
    }
    else {
      Log.log("Error default taz Font missing")
    }
  }
}

#if TAZ
//App Context Menu helper
extension TazAppEnvironment {
  
  //#warning("ToDo: 0.9.4 Server Switch without App Restart")
  /// server switch helper
  /// initiate server switch request switch with confirm alert
  /// - Parameter shortcutServer: new server to use identified by shortcut item
  func handleServerSwitch(to shortcutServer: Shortcuts) {
    if Defaults.currentServer == shortcutServer {//already selected!
      Toast.show("\(shortcutServer.title) wird bereits verwendet!")
      return
    }
    
    let switchServerHandler: (Any?) -> Void = { [weak self]_ in
      self?.doServerSwitch(to: shortcutServer)
    }
    
    let serverSwitchAction = UIAlertAction(title: "Ja Server wechseln",
                                   style: .destructive,
                                   handler: switchServerHandler )
    let cancelAction = UIAlertAction(title: "Abbrechen", style: .cancel)
    
    let switchText
    = "Möchten Sie den Server vom "
    + Defaults.currentServer.title
    +  " zum "
    + shortcutServer.title
    + "wechseln?"
    + "\nDie App wird im Anschluss beendet und muss manuell neu gestartet werden!"
    
    Alert.message(title: "Achtung Serverwechsel!",
                  message: switchText,
                  actions: [serverSwitchAction,  cancelAction],
                  presentationController: rootViewController)
  }
  

  func doServerSwitch(to shortcutServer: Shortcuts) {
    let oldRoot =  self.rootViewController
    
    let intermediateVc = StartupVC()
    intermediateVc.text = "Bitte warten!\nWechsle zu:\n\(shortcutServer.title)\nDie App wird gleich beendet und muss manuell neu gestartet werden!"
    self.rootViewController = intermediateVc
    
    onMainAfter {[weak self] in
      guard let self else { return }
      self.reset(isDelete: false)
      if let tab = oldRoot as? MainTabVC {
        for case let navCtrl as UINavigationController in tab.viewControllers ?? [] {
          navCtrl.popToRootViewController(animated: false)
          navCtrl.dismiss(animated: false)
        }
        for ctrl in tab.viewControllers ?? [] {
          if let navCtrl = ctrl as? UINavigationController {
            for ctrl in navCtrl.viewControllers {
              NotificationCenter.default.removeObserver(ctrl)
            }
            navCtrl.popToRootViewController(animated: false)
          }
          NotificationCenter.default.removeObserver(ctrl)
          ctrl.dismiss(animated: false)
        }
        tab.viewControllers = []
      }
      Defaults.currentServer = shortcutServer
      onMainAfter(3) {
        exit(0)
//        self?.setup()
      }
    }
  }
  
  /// app icon shortcut action handler
  /// - Parameter shortcutItem: selected shortcut item
  func handleShortcutItem(_ shortcutItem: UIApplicationShortcutItem) {
    switch shortcutItem.type {
      case Shortcuts.liveServer.type:
        handleServerSwitch(to: Shortcuts.liveServer)
      case Shortcuts.testServer.type:
        handleServerSwitch(to: Shortcuts.testServer)
      case Shortcuts.lmdServer.type:
        handleServerSwitch(to: Shortcuts.lmdServer)
      case Shortcuts.playBookmarks.type:
        if UIApplication.shared.applicationState == .active {
          playBookmarks()
          return
        }
        onMainAfter(0.3) { [weak self] in
          self?.playBookmarks()
        }
      case Shortcuts.playLatestIssue.type:
        if UIApplication.shared.applicationState == .active {
          playLatestIssue()
          return
        }
        onMainAfter(1.3) { [weak self] in
          self?.playLatestIssue()
        }
      case "AppInformation":
        break;
      default:
        Toast.show("Aktion nicht verfügbar!")
        break;
    }
  }
}
#endif // TAZ

// Issue Download Extension, to prevent multiple downloads from BackgroundDownload/Resume and User Interaction...
extension TazAppEnvironment {
  static func setDownloadStart(_ issueDateKey: String){
    if let oldKey = sharedInstance.lastBackgroundDownloadingIssueDateKey {
      Log.log("WARNING:: download started for: \(issueDateKey), but already downloading: \(oldKey)")
    }
    sharedInstance.lastBackgroundDownloadingIssueDateKey = issueDateKey
  }
  
  static func setDownloadDone(_ issueDateKey: String){
    guard sharedInstance.lastBackgroundDownloadingIssueDateKey == issueDateKey else { return }
    sharedInstance.lastBackgroundDownloadingIssueDateKey = nil
  }
  
  static func isDownloading(_ issueDateKey: String) -> Bool {
    return sharedInstance.lastBackgroundDownloadingIssueDateKey == issueDateKey
  }
}

// Player extension
extension TazAppEnvironment {
  func playBookmarks(){
    guard let bmIssue = Bookmarks.shared.bookmarkIssue else { return }
    ArticlePlayer.singleton.play(issue: bmIssue,
                                 startFromArticle: nil,
                                 enqueueType: .replaceCurrent,
                                 loadIssueIfNeeded: false)
  }
  
  func playLatestIssue(){
    guard let feederContext = feederContext,
          feederContext.masterFeed != nil,
          let si = feederContext.getLatestStoredIssue() else {
      LocalNotifications.notifyOfflineListenNotPossible()
      return
    }
    ArticlePlayer.singleton.play(issue: si,
                                 startFromArticle: nil,
                                 enqueueType: .replaceCurrent)
  }
}

extension TazAppEnvironment : UIStyleChangeDelegate {
  func applyStyles() {
    if let img  = UIImage(name:"xmark")?
      .imageWithInsets(UIEdgeInsets(top: 1, left: 9, bottom: 1, right: 9),
                       tintColor: Const.SetColor.taz(.textFieldClear).color) {
      UIButton.appearance(whenContainedInInstancesOf: [UITextField.self]).setImage(img, for: .normal)
    }
  }
}

enum FeedName:String { case taz = "taz", LMd = "LMd" }

// Defaults Server Switch extension
extension Defaults{
#if TAZ  
  ///Helper to get current server from user defaults
  fileprivate static var currentServer : Shortcuts {
    get {
      switch Defaults.singleton["currentServer"] {
        case Shortcuts.testServer.type:
          return .testServer
        case Shortcuts.lmdServer.type:
          return .lmdServer
        default:
          return .liveServer
      }
    }
    set {
      ///only update if changed
      if Defaults.singleton["currentServer"] != newValue.type {
        Defaults.singleton["currentServer"] = newValue.type
      }
    }
  }

  static var currentFeeder : (name: String, url: String) {
    get {
      if Defaults.useTestServer {
        return (name: "taz",
                url: "https://testdl.taz.de/appGraphQl")
      }
      switch Defaults.singleton["currentServer"] {
        case Shortcuts.testServer.type:
          return (name: "taz-test",
                  url: "https://testdl.taz.de/appGraphQl")
        case Shortcuts.lmdServer.type:
          return (name: "LMd",
                  url: "https://dl.monde-diplomatique.de/appGraphQl")
        default:
          return (name: "taz",
                  url: "https://dl.taz.de/appGraphQl")
      }
    }
  }
#else
  static var currentFeeder : (name: String, url: String, feed: String) {
    return (name: "LMd", url: "https://dl.monde-diplomatique.de/appGraphQl")
  }
#endif // TAZ
}

#if TAZ
/// Helper to add App Shortcuts to App-Icon
/// Warning View Logger did not work untill MainNC -> setupLogging ...   viewLogger is disabled!
/// @see: Log.append(logger: consoleLogger, /*viewLogger,*/ fileLogger)
enum Shortcuts{
  
  static func currentItems() -> [UIApplicationShortcutItem]{
    var itms:[UIApplicationShortcutItem]
    = [Shortcuts.playLatestIssue.shortcutItem]
    if Bookmarks.shared.bookmarkSection?.articles?.count ?? 0 > 0 {
      itms.append(Shortcuts.playBookmarks.shortcutItem)
    }
    // No Server Switch for Release App
    if App.isRelease { return itms }
    itms.append(Shortcuts.liveServer.shortcutItem)
    itms.append(Shortcuts.testServer.shortcutItem)
    itms.append(Shortcuts.lmdServer.shortcutItem)
    return itms
  }
  
  case liveServer, testServer, lmdServer, feedback, playBookmarks, playLatestIssue
  
  /// Identifier for shortcut item
  var type:String{
    switch self {
      case .liveServer: return "shortcutItemLiveServer"
      case .testServer: return "shortcutItemTestServer"
      case .lmdServer: return "shortcutItemLMdServer"
      case .feedback: return "shortcutItemFeedback"
      case .playBookmarks: return "shortcutItemBookmarks"
      case .playLatestIssue: return "shortcutItemLatestIssue"
    }
  }
  
  /// human readable title
  var title:String{
    switch self {
      case .liveServer: return "Live Server"
      case .testServer: return "Test Server"
      case .lmdServer: return "LMd Server"
      case .feedback: return "Feedback"
      case .playBookmarks: return "Leseliste abspielen"
      case .playLatestIssue: return "Aktuelle Ausgabe abspielen"
    }
  }

  /// ShortcutItem generation Helper for app icon context menu
  var shortcutItem:UIApplicationShortcutItem { get {
    let active = Defaults.currentServer == self
    var icon:UIApplicationShortcutIcon?
    switch self {
      case .playBookmarks, .playLatestIssue:
        icon = UIApplicationShortcutIcon(type: .audio)
      default:
        icon = active ? UIApplicationShortcutIcon(type: .confirmation) : nil
    }
    
    return UIApplicationShortcutItem(type: self.type,
                                     localizedTitle: self.title,
                                     localizedSubtitle: active ? "aktiv" : nil,
                                     icon: icon)
    }
  }
}
#endif // TAZ

// App extension to decide whether lmd or taz app is running
extension App {
  /// Are we running the taz app?
  static var isTAZ: Bool {
    #if TAZ
      return true
    #else
      return false
    #endif
  }
  
  /// Are we running the lmd app?
  static var isLMD: Bool { 
    #if LMD
      return true
    #else
      return false
    #endif
  }
  
  /// Background Refresh Task ID.
  /// Must match entry in Info.plist under `BGTaskSchedulerPermittedIdentifiers`.
  /// @see Info.plist
  static var backgroundTaskRefreshId: String {
      #if LMD
      return "de.taz.lmd.neo.refresh"
      #else
      return "de.taz.taz.2.refresh"
      #endif
  }
  
  /// Are we running the taz app?
  static var shortName: String {
    #if TAZ
      return "taz"
    #else
      return "LMd"
    #endif
  }
  
  /// AppIcon from Assets in given size
  static func appIcon(size: String) -> String {
    #if TAZ
      return "AppIcon\(size)"
    #else
      return "AppIconLMD\(size)"
    #endif
  }
} // App


extension Log {
  /// Enable logging to file and otional to view
  static func setupLogging(caller: DoesLog,
                           fileLogger: FileLogger,
                           errorReportingDelegate: TazAppEnvironment? = nil,
                           net: NetAvailability? = nil) {
    Log.log("Setting up logging")
    Log.append(logger: fileLogger)

    #if DEBUG
    let isDebug = true
    Log.minLogLevel = .Debug
    #else
    let isDebug = false
    Log.minLogLevel = .Info
    #endif
//    Log.minLogLevel = isDebug ? .Debug : .Info///generates warning
    HttpSession.isDebug = false//or isDebug
    PdfRenderService.isDebug = false
    ZoomedImageView.isDebug = false
    Log.onFatal { msg in
      caller.log("fatal closure called, error id: \(msg.id)")
      errorReportingDelegate?.reportFatalError(err: msg)
    }
    net?.onChange { (flags) in caller.log("net changed: \(flags)") }
    net?.whenUp { caller.log("Network up") }
    net?.whenDown { caller.log("Network down") }
    if net?.isAvailable == false { caller.error("Network not available") }
    ///this is the first entry in log after appending fileLoger
    ///
    ///due Compiler type check error collect data before add to string
    let appName:String = App.name
    let bundleVersion:String = App.bundleVersion
    let buildNumber:String = App.buildNumber
    let bundleIdentifier:String = App.bundleIdentifier
    let systemName:String = UIDevice.current.systemName
    let systemVersion:String = UIDevice.current.systemVersion
    let gitHash:String = BuildConst.hash
    let appSupportPath:String = Dir.appSupportPath
    let isTAZ:String = App.isTAZ ? "true" : "false"
    let logString = """
      ============================= Appstart =================================
      App: \(appName) \(bundleVersion)-\(buildNumber)
      \(bundleIdentifier)
      Device: \(systemName) \(systemVersion)
      git-hash: \(gitHash)
      Path: \(appSupportPath)
      isTAZ: \(isTAZ)
      ========================================================================
      """
    log(logString)
  }
}

extension UIDevice.BatteryState {
  var customDescription: String {
    switch self {
      case .unknown: return "unknown"
      case .unplugged: return "unplugged"
      case .charging: return "charging"
      case .full: return "full"
      @unknown default: return "unknown future state"
    }
  }
}

extension Issue {
  var masterIssueDir : Dir? {
    TazAppEnvironment.sharedInstance.feederContext?.storedFeeder?.issueDir(issue: self)
  }
}

extension Article {
  var masterIssueDir : Dir? {
    guard let issueDate = (self as? SearchArticle)?.originalIssueDate
            ?? self.issueDate else { return nil }
      return TazAppEnvironment.sharedInstance.feederContext?.storedFeeder?.issueDir(date: issueDate)
  }
}
