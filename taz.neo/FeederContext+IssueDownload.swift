//
//  FeederContext+IssueDownload.swift
//  taz.neo
//
//  Created by Ringo Müller on 07.08.23.
//  Copyright © 2023 Norbert Thies. All rights reserved.
//

import Foundation
import NorthLib
import UIKit

extension FeederContext {
  
  /// Download partial Payload of Issue
  private func downloadPartialIssue(issue: StoredIssue) {
    self.debug("isConnected: \(isConnected) isAuth: \(isAuthenticated) issueDate: \(issue.date.short)")
    self.dloader.downloadPayload(payload: issue.payload as! StoredPayload, atEnd: { [weak self] err in
      var res: Result<StoredIssue,Error>
      if err == nil {
        issue.isOvwComplete = true
        res = .success(issue)
        ArticleDB.save()
        self?.didDownload(issue)
      }
      else { res = .failure(err!) }
      Notification.send("issueOverview", result: res, sender: issue)
    })
  }
  
  /// Download complete Payload of Issue
  func downloadCompleteIssue(issue: StoredIssue, isAutomatically: Bool) {
    self.debug("isConnected: \(isConnected) isAuth: \(isAuthenticated)")
    guard let issueProviderFeed = selectedFeed else {
      log("Error cannot download: currently no selectedFeed")
      return
    }
    markStartDownload(feed: issueProviderFeed, issue: issue, isAutomatically: isAutomatically) { (dlId, tstart) in
      issue.isDownloading = true
      self.dloader.downloadPayload(payload: issue.payload as! StoredPayload,
                                   onProgress: { (bytesLoaded,totalBytes) in
        Notification.send("issueProgress", content: (bytesLoaded,totalBytes),
                          sender: issue)
      }) {[weak self] err in
        issue.isDownloading = false
        var res: Result<StoredIssue,Error>
        if err == nil {
          res = .success(issue)
          issue.isComplete = true
          issue.versionLocal = issue.versionRemote
          ArticleDB.save()
          self?.didDownload(issue)
          //inform DownloadStatusButton: download finished
          Notification.send("issueProgress", content: (Int64(1),Int64(1)), sender: issue)
        }
        else { res = .failure(err!) }
        self?.markStopDownload(dlId: dlId, tstart: tstart)
        guard let issueDate = issue.safeDate else { return }
        TazAppEnvironment.setDownloadDone(issueDate.ISO8601)
        Notification.send("issue", result: res, sender: issue)
      }
    }
  }
  
  /**
   Get an Issue from Server or local DB
   
   This method retrieves a complete Issue (ie downloaded Issue with complete structural
   data) from the database. If necessary all files are downloaded from the server.
   */
  public func getCompleteIssue(issue: StoredIssue, 
                               isPages: Bool = false,
                               isAutomatically: Bool,
                               force: Bool = false,
                               withAudio: Bool = false,
                               errorNotificationMessage: String = "issueStructure") {
    /// prevent unexpected Behaviour e.g. with: issue.date != dissue.date
    if issue.isBookmarkIssue || issue.safeDate == nil { return }
    self.log("isConnected: \(isConnected) isAuth: \(isAuthenticated) issueDate:  \(issue.date.short)")
    Usage.track(isAutomatically ? Usage.event.issue.autoDownload : Usage.event.issue.download,
                name: issue.date.ISO8601,
                dimensions: Usage.event.issue.downloadDim(pdf: isPages,
                                                           audio: withAudio))

    if issue.isDownloading
        || TazAppEnvironment.isDownloading(issue.date.ISO8601) {
      Notification.receiveOnce("issue", from: issue, observer: self) { [weak self] notif in
        self?.getCompleteIssue(issue: issue, isPages: isPages, isAutomatically: isAutomatically, force: force, withAudio: withAudio)
      }
      log("not downloading twice, due active download")
      return
    }
    let loadPages = isPages || autoloadPdf
    let force = force || withAudio && issue.isAudioComplete == false
    guard needsUpdate(issue: issue, toShowPdf: loadPages) || force == true else {
      Notification.send("issue", result: .success(issue), sender: issue)
      return
    }
    if issue.date.timeIntervalSinceReferenceDate >= (masterFeed?.lastIssue.timeIntervalSinceReferenceDate ?? 0){
      ///only remember the latest issuedate to prevent an additional background download
      TazAppEnvironment.setDownloadStart(issue.date.ISO8601)
    }
    if self.isConnected, let selectedFeed = selectedFeed {
      let requestAutoloadPDF ///Request autodownload pdf if required
      = isPages == true ///only for PDF Downloads
      && autoloadPdf == false ///if autoloadPdf is disabled
      && autoloadPdfRequested == false ///autoloadPdfRequested never answered before
      && true ///PDF not loaded yet; guard statement above
      && needsUpdate(issue: issue, toShowPdf: false) == false///"App Ansicht" already downloaded => no update for app ansicht needed
      log("fetch issue: \(issue.date.short)")
      gqlFeeder.issues(feed: selectedFeed,
                       date: issue.date,
                       key: issue.key,
                       count: 1,
                       isOverview: false,///Full Issue == default
                       isPages: loadPages,
                       withAudio: withAudio) {[weak self] (res, _) in
        guard let self else { return }
        if let issues = res.value(), issues.count == 1 {
          let dissue = issues[0]
          if issue.date != dissue.date {
            ///*NOTE:*After Server switch testserver maybe did not have the requested issue!
            self.error("Cannot Update issue \(issue.date.short)/\(issue.isWeekend ? "weekend" : "weekday") with issue \(dissue.date.short)/\(dissue.isWeekend ? "weekend" : "weekday") \(self.masterFeed?.cycle.toString() ?? "-")")
            let unexpectedResult : Result<[Issue], Error>
              = .failure(DownloadError(message: "Weekend Login cannot load weekday issues", handled: true))
            Notification.send(errorNotificationMessage, result: unexpectedResult, sender: issue)
            Alert.message(title: "Fehler", message: Localized("error"))
            TazAppEnvironment.setDownloadDone(issue.date.ISO8601)
            return
          }
          let issueUpdateStart = CFAbsoluteTimeGetCurrent()
          FetchCounter.fetchCount = 0
          FetchCounter.fetchTime = 0
          issue.update(from: dissue)
          self.log("""
issueUpdateTime for issue with date \(dissue.date.short): \(String(format: "%.5f", CFAbsoluteTimeGetCurrent() - issueUpdateStart))s
fetch time: \(FetchCounter.fetchTime)
fetch counter: \(FetchCounter.fetchCount)
                       loadPages: \(loadPages)
""")
          /// **Set Local Version here because here is the Full Download!**
          issue.versionLocal = issue.versionRemote
          issue.isAudioComplete = withAudio && res.error() == nil
          ArticleDB.save()
          Notification.receiveOnce("resourcesReady", observer: self) { _ in
            ///Not errorNotificationMessage here!
            Notification.send("issueStructure", result: .success(issue), sender: issue)
          }
          self.downloadIssue(issue: issue, isComplete: true, isAutomatically: isAutomatically)
        }
        else if let err = res.error() {
          let errorResult : Result<[Issue], Error>
            = .failure(DownloadError(handled: false, enclosedError: err))
          Notification.send(errorNotificationMessage,
                            result: errorResult,
                            sender: issue)
        }
        else {
          //prevent ui deadlock
          let unexpectedResult : Result<[Issue], Error>
            = .failure(DownloadError(message: "Unexpected Behaviour", handled: false))
          Notification.send(errorNotificationMessage, result: unexpectedResult, sender: issue)
        }
        TazAppEnvironment.setDownloadDone(issue.date.ISO8601)
      }
      ///Request autodownload pdf if required
      if requestAutoloadPDF {
        let alwaysLoadButton = UIAlertAction(title: "Immer mitladen",
                                             style: .default) { [weak self] _ in
          self?.autoloadPdf = true
          self?.autoloadPdfRequested = true
        }
        let neverLoadButton = UIAlertAction(title: "Nicht automatisch mitladen",
                                              style: .default) { [weak self] _ in
          self?.autoloadPdf = false
          self?.autoloadPdfRequested = true
        }
        let notNowButton = UIAlertAction(title: "Jetzt nicht", style: .cancel)
        Alert.message(title: "Zeitungsansicht automatisch mitladen?", message: "Die Zeitungsansicht bietet klassisches Lesegefühl, benötigt jedoch zusätzliches Datenvolumen.\nDas automatische Mitladen kann jederzeit in den Einstellungen geändert werden.", actions: [alwaysLoadButton, neverLoadButton, notNowButton])
      }
    }
    else {
      TazAppEnvironment.setDownloadDone(issue.date.ISO8601)
      #warning("ToDO AddRetry here its easily possible!")
      if errorNotificationMessage != "issue" {
        ///show offline alert if not first update request, otherwise 2 Alerts will be shown
        OfflineAlert.show(type: .issueDownload)
      }
      let res : Result<Any, Error>
        = .failure(DownloadError(message: "no connection", handled: true))
      Notification.send(errorNotificationMessage, result: res, sender: issue)
    }
  }
  
  /// Tell server we are starting to download
  func markStartDownload(feed: Feed, issue: Issue, isAutomatically: Bool, closure: @escaping (String?, UsTime)->()) {
    let isPush = pushToken != nil
    debug("Sending start of download to server (manual) issueDateKey: \(issue.date.ISO8601)")
    self.gqlFeeder.startDownload(feed: feed, issue: issue, isPush: isPush, pushToken: self.pushToken, isAutomatically: isAutomatically) { res in
      closure(res.value(), UsTime.now)
    }
  }
  
  /// Tell server we stopped downloading
  func markStopDownload(dlId: String?, tstart: UsTime) {
    if let dlId = dlId {
      let nsec = UsTime.now.timeInterval - tstart.timeInterval
      log("Sending stop of download to server (manual) id: \(dlId)")
      self.gqlFeeder.stopDownload(dlId: dlId, seconds: nsec){[weak self] _ in
        self?.cleanupOldIssues()
      }
    }
  }

  // MARK: - Async download notifications to server (currently unused)
  /*
  
  func markStartDownloadAsync(feed: Feed, issue: Issue, isAutomatically: Bool) async -> (String?, UsTime) {
      return await withCheckedContinuation { continuation in
          markStartDownload(feed: feed, issue: issue, isAutomatically: isAutomatically) { dlId, time in
              continuation.resume(returning: (dlId, time))
          }
      }
  }

  func markStopDownloadAsync(dlId: String?, tstart: UsTime) async {
      guard let dlId = dlId else { return }
      return await withCheckedContinuation { continuation in
          let nsec = UsTime.now.timeInterval - tstart.timeInterval
          log("Sending stop of download to server")
          self.gqlFeeder.stopDownload(dlId: dlId, seconds: nsec) { [weak self] _ in
              self?.cleanupOldIssues()
              continuation.resume()
          }
      }
  }
   */
  
  ///check is new issue was available since popup should be shown (Step1)
  func didDownload(_ issue: Issue){
    BackgroundDownloadService.shared.updateLatestIssueDownloadDate(ifNewer: issue.date)
    guard issue.date == self.masterFeed?.lastIssue else { return }
    guard let momentPublicationDate = issue.moment?.files.first?.moTime else { return }
    ///momentPublicationDate is in UTC timeIntervalSinceNow calculates also with utc, so timeZone calculation needed!
    //is called multiple times!
    //debug("New Issue:\n  issue Date: \(issue.date)\n  defaultFeed.lastIssue: \(self.defaultFeed.lastIssue)\n  defaultFeed.lastUpdated: \(self.defaultFeed.lastUpdated)\n  defaultFeed.lastIssueRead: \(self.defaultFeed.lastIssueRead)")
    NotificationBusiness
      .sharedInstance
      .showPopupIfNeeded(newIssueAvailableSince: -momentPublicationDate.timeIntervalSinceNow)
    
  }
  
  
  /// Download Issue files and resources if necessary
  private func downloadIssue(issue: StoredIssue, isComplete: Bool = false, isAutomatically: Bool) {
    self.debug("isConnected: \(isConnected) isAuth: \(isAuthenticated)\(Defaults.expiredAccount ? " Expired!" : "") isComplete: \(isComplete) issueDate: \(issue.date.short) isDownloading: \(issue.isDownloading)")
    Notification.receiveOnce("resourcesReady", observer: self) { [weak self] err in
      guard let self = self else { return }
      self.dloader.createIssueDir(issue: issue)
      if self.isConnected {
        if isComplete { self.downloadCompleteIssue(issue: issue, isAutomatically: isAutomatically) }
        else { self.downloadPartialIssue(issue: issue) }
      }
      else {
        OfflineAlert.show(type: .issueDownload)
      }
    }
    updateResources(toVersion: issue.minResourceVersion)
  }
  
}
