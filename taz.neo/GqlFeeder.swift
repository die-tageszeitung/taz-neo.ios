//  GqlFeeder.swift
//
//  Created by Norbert Thies on 12.09.19.
//  Copyright © 2019 Norbert Thies. All rights reserved.
//

import UIKit
import NorthLib

/// **IDEAS/THOUGHTS ABOUT PUBLICATION DATES**
/// PUBLICATION DATES is used on Home to show Issues
/// at least the date is available, may the Image is not available
///
/// WHEN ADD ONE OR UPDATE LIST?
/// - on App Start
///    - old seperate Request update.... FeederContext > connect FeederReady > update...
///    - new within init gqlfeeder
///         - saves 1 Request
///         - update fetch check for new Issues seperatly > reduces request/response sizes
///         - **TODO** IMPLEMENT > TEST
/// - pull to refresh
///         - update PubDates
///         - **TODO** REFACTOR > TEST
/// - receive Push "newIssue"
///         - download given Issue and update List or add ONE!
///         - **TODO** IMPLEMENT > TEST
/// - on migration from 0.9.12 > 1.0.0 if started offline! **MUST HAVE**
///         -  ADD ALL KNOWN IN DB ISSUE DATES
///         - **TODO** IMPLEMENT > TEST

/// A protocol defining methods to use by GraphQL objects
protocol GQLObject: Decodable, ToString {
  /// A String listing the GraphQL field names of an GraphQL object
  static var fields: String { get }
}

/// Authentication status
enum GqlAuthStatus: String, CodableEnum {  
  /// valid authentication token provided
  case valid = "valid"      
  /// invalid (or no) token
  case invalid = "invalid(notValid)" 
  /// account provided by token is expired (ISO-Date in message)
  case expired = "expired(elapsed)"      
  /// ID not linked to subscription DEPRECIATED
  case unlinked = "unlinked(tazIdNotLinked)"
  /// new Status Code for migration
  case unlinkedAbo = "noAboLinked"
  // AboId exists but PW is wrong
  case notValidMail = "notValidMail" 
  /// AboId already linked to tazId
  case alreadyLinked = "alreadyLinked" 
  case unknown   = "unknown"   /// decoded from unknown string
} // GqlAuthStatus

/// A GqlAuthInfo describes an GqlAuthStatus with an optional message
struct GqlAuthInfo: GQLObject {  
  /// Authentication status
  var status:  GqlAuthStatus
  /// Optional message in case of !valid
  var message: String?
  /// Is delivery weekly?
  var oWeekly: Bool?
  var weekly: Bool { oWeekly ?? false }
  
  static var fields = "status message oWeekly:loginWeek"
  
  func toString() -> String {
    var ret = status.toString()
    if let msg = message { ret += ": (\(msg))" }
    ret += ", \(weekly ? "weekly" : "default") delivery"
    return ret
  }  
} // GqlAuthInfo

/// A GqlCustomerInfo describes an customer
struct GqlCustomerInfo: GQLObject {
  /// Authentication status
  var authInfo:  GqlAuthInfo
  /// Authentication status
  var customerType:  GqlCustomerType?
  /// Optional message in case of !valid
  var cancellation: String?
  /// Optional message in case of !valid
  var sampleType: String?
  
  static var fields = "authInfo{\(GqlAuthInfo.fields)} customerType cancellation sampleType"
  
  func toString() -> String {
    var ret = authInfo.toString()
    if let ct = customerType { ret += ": customerType(\(ct.toString()))" }
    if let msg = cancellation { ret += "cancellation: (\(msg))" }
    if let msg = sampleType { ret += "sampleType: (\(msg))" }
    return ret
  }
} // GqlCustomerInfo

/// Customer Type
enum GqlCustomerType: String, CodableEnum {
  case digital = "digital"  ///common digi abo
  case combo = "combo"  ///Kombiabo
  case sample = "sample" ///Probeabo
  case deliveryBreaker = "deliveryBreaker"///Lieferunterbrecher
  case unknown   = "unknown"   /// decoded from unknown or unused string e.g. promo
} // GqlCustomerType

/// A GqlAuthToken is returned upon an Authentication request
struct GqlAuthToken: GQLObject {  
  /// Authentication token (to use for further authentication)  
  var token: String?
  /// Authentication info
  var authInfo: GqlAuthInfo
  var customerType: GqlCustomerType?
  
  static var fields = "token authInfo{\(GqlAuthInfo.fields)} customerType"
  
  func toString() -> String {
    var ret: String
    if let str = token { 
      ret = authInfo.toString() + ": \(str.prefix(20))..." 
    }
    else { ret = authInfo.toString() }
    return ret
  }  
} // GqlAuthToken

/// GqlFile as defined by server
class GqlAudio: Audio, GQLObject {
  var gqlFile: GqlFile?
  var file: FileEntry? { return gqlFile }
  var duration: Float?
  var speaker: AudioSpeaker?
  var breaks: [Float]?
  var content: [Content]? { nil }
  var page: [Page]? { nil }
  static var fields =  "playtime duration speaker breaks gqlFile: file {\(GqlFile.fields)}"
} // GqlAudio


/// GqlFile as defined by server
class GqlFile: FileEntry, GQLObject {
  /// name of file relative to base URL
  var name: String
  /// Storage type of file
  var storageType: FileStorageType
  /// Modification time as String of seconds since 1970-01-01 00:00:00 UTC
  var sMoTime: String
  /// SHA256 of files' contents
  var sha256: String
  /// File size in bytes
  var sSize: String
  
  /// Modification time as Date
  var moTime: Date { return UsTime(sMoTime).date }
  
  /// Size as Int64
  var size: Int64 { return Int64(sSize)! }
  
  static var fields =  "name storageType sMoTime:moTime sha256 sSize:size"
} // GqlFile

/// A file storing an Image
class GqlImage: ImageEntry, GQLObject {
  /// Resolution of Image
  var resolution: ImageResolution  
  /// Type of Image
  var type: ImageType
  /// Tranparency
  var alpha: Float?
  /// Name of file relative to base URL
  var name: String
  /// Storage type of file
  var storageType: FileStorageType
  /// Modification time as String of seconds since 1970-01-01 00:00:00 UTC
  var sMoTime: String
  /// SHA256 of files' contents
  var sha256: String
  /// File size in bytes
  var sSize: String
  /// Optional sharable
  var oSharable: Bool?
  /// Is the image sharable
  var sharable: Bool { oSharable ?? false }
  
  /// Modification time as Date
  var moTime: Date { return UsTime(sMoTime).date }
  
  /// Size as Int64
  var size: Int64 { return Int64(sSize)! }
  
  //static var fields = "resolution type alpha \(GqlFile.fields)"
  static var fields = "resolution type alpha oSharable:sharable \(GqlFile.fields)"  
} // GqlImage

/// The Payload of files from the download server
class GqlPayload: Payload {
  var localDir: String?
  var remoteBaseUrl: String
  var remoteZipName: String?
  var files: [FileEntry]
  var issue: Issue? 
  var resources: Resources?
  
  /// Initialize Payload from Resources
  init(feeder: GqlFeeder, resources: GqlResources) {
    localDir = feeder.resourcesDir.path
    remoteBaseUrl = resources.resourceBaseUrl
    remoteZipName = resources.resourceZipName
    files = resources.files
    self.resources = resources
  }
  
  /// Initialize Payload from Issue
  init(feeder: GqlFeeder,
       issue: GqlIssue,
       isPages: Bool = false,
       withAudio: Bool = false) {
    localDir = feeder.issueDir(issue: issue)?.path
    remoteBaseUrl = issue.baseUrl
    remoteZipName = issue.zipName
    files = issue.files(isPages: isPages, withAudio: withAudio)
    self.issue = issue
  }
  
} // GqlPayload

/// A list of resource files
class GqlResources: Resources, GQLObject {  
  /// Current resource version
  var resourceVersion: Int
  /// Base URL of resource files
  var resourceBaseUrl: String
  /// name of resource zip file (under resourceBaseUrl)
  var resourceZipName: String  
  /// List of files
  var files: [GqlFile]
  var resourceFiles: [FileEntry] { return files }
  var _isDownloading: Bool? = nil
  var isDownloading: Bool {
    get { if _isDownloading != nil { return _isDownloading! } else { return false } }
    set { _isDownloading = newValue }
  }
  var _isComplete: Bool? = nil
  var isComplete: Bool {
    get { if _isComplete != nil { return _isComplete! } else { return false } }
    set { _isComplete = newValue }
  }
  var gqlPayload: GqlPayload?
  var payload: Payload? { return gqlPayload! }///force unwrap here to find API Change Errors
  
  static var fields = """
  resourceVersion 
  resourceBaseUrl 
  resourceZipName: resourceZip
  files: resourceList { \(GqlFile.fields) }
  """   
    
  enum CodingKeys: String, CodingKey {
    case resourceVersion
    case resourceBaseUrl
    case resourceZipName
    case files
  }

  required init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    resourceVersion = try container.decode(Int.self, forKey: .resourceVersion)
    resourceBaseUrl = try container.decode(String.self, forKey: .resourceBaseUrl)
    resourceZipName = try container.decode(String.self, forKey: .resourceZipName)
    files = try container.decode([GqlFile].self, forKey: .files)
  }
  
  func setPayload(feeder: GqlFeeder) {
    self.gqlPayload = GqlPayload(feeder: feeder, resources: self)
  }
  
} //  GqlResources

/// The author of an article
class GqlAuthor: Author, GQLObject {
  /// Name of author
  var name: String?
  var serverId: Int?
  /// Photo (if any)
  var image: GqlImage?
  var photo: ImageEntry? { return image }
  
  static var fields = "name serverId: id image: imageAuthor { \(GqlImage.fields) }"
}

/// One Article of an Issue
class GqlArticle: Article, GQLObject {
  var realPrimaryIssue: GqlIssue?
  /// Issue where this Article is stored
  var primaryIssue: Issue? { 
    get { realPrimaryIssue } 
    set { realPrimaryIssue = (newValue as! GqlIssue) }
  }
  /// Server-provided article ID
  /// The only verified ID in the archive
  var contentId: Int64?
  /// MediaSync ID originating from InterRed
  /// Intended to be unique, but may contain inconsistencies
  var serverId: Int64?
  /// File storing article HTML
  var articleHtml: GqlFile
  var html: FileEntry? { return articleHtml }
  ///pdf for sharing
  var gqlPdf: GqlFile?
  var pdf: FileEntry? { return gqlPdf }
  var gqlAudio: GqlAudio?
  var audioItem: Audio?{ return gqlAudio }
  /// Article title
  var title: String?
  /// Article teaser
  var teaser: String?
  var articleType: ArticleType?
  /// Link to online version of this article
  var onlineLink: String?
  /// List of PDF page (-file) names containing this article
  var pageNames: [String]?
  /// List of Images (photos)
  var imageList: [GqlImage]?
  var images: [ImageEntry]? { return imageList }
  /// List of Icons
  var iconList: [GqlImage]?
  var icons: [ImageEntry]? { return iconList }
  /// List of authors
  var authorList: [GqlAuthor]?
  var authors: [Author]? { return authorList }
  var readingDuration: Int?

  static var fields = """
  articleHtml { \(GqlFile.fields) }
  gqlPdf:pdf { \(GqlFile.fields) }
  gqlAudio: audio { \(GqlAudio.fields) }
  title
  teaser
  onlineLink
  articleType
  pageNames: pageNameList
  serverId: mediaSyncId
  contentId: id
  readingDuration: readMinutes
  imageList { \(GqlImage.fields) }
  iconList { \(GqlImage.fields) }
  authorList { \(GqlAuthor.fields) }
  """
  
  static var fieldsMinimum = """
  articleHtml { \(GqlFile.fields) }
  gqlAudio: audio { \(GqlAudio.fields) }
  title
  teaser
  onlineLink
  articleType
  serverId: mediaSyncId
  contentId: id
  readingDuration: readMinutes
  imageList { \(GqlImage.fields) }
  iconList { \(GqlImage.fields) }
  authorList { \(GqlAuthor.fields) }
  """
}

/// A Section of an Issue
class GqlSection: Section, GQLObject {
  var realPrimaryIssue: GqlIssue?
  /// Issue where this Section is stored
  var primaryIssue: Issue? { 
    get { realPrimaryIssue } 
    set { realPrimaryIssue = (newValue as! GqlIssue) }
  }
  /// server id
  var contentId: Int64?
  /// File storing section HTML
  var sectionHtml: GqlFile
  var html: FileEntry? { return sectionHtml }
  var gqlAudio: GqlAudio?
  var audioItem: Audio?{ return gqlAudio }
  /// Name of section
  var name: String
  /// Optional title (not to display in table of contents)
  var extendedTitle: String?
  /// Type of section
  var type: SectionType
  /// List of articles
  var articleList: [GqlArticle]?
  var articles: [Article]? { return articleList }
  /// List of Images
  var imageList: [GqlImage]?
  var images: [ImageEntry]? { return imageList }
  /// Optional list of Authors in this section (currently empty)
  var authors: [Author]? { return nil }
  /// Navigation button
  var sectionNavButton: GqlImage?
  var navButton: ImageEntry? { return sectionNavButton }
  
  static var fields = """
  sectionHtml { \(GqlFile.fields) }
  name: title
  contentId: id
  extendedTitle
  type
  gqlAudio: podcast { \(GqlAudio.fields) }
  sectionNavButton: navButton { \(GqlImage.fields) }
  articleList { \(GqlArticle.fields) }
  imageList { \(GqlImage.fields) }
  """
} // GqlSection

/// A Frame represents one frame of an article or other
/// box on a PDF page
class GqlFrame: Frame, GQLObject {
  /// Coordinates of frame
  var x1: Float
  var y1: Float
  var x2: Float
  var y2: Float
  /// Link to either local file (eg. Article) or to remote object
  var link: String?
  
  static var fields = "x1 y1 x2 y2 link"
} // Frame

/// A PDF page of an Issue
class GqlPage: Page, GQLObject {
  /// File storing PDF
  var pagePdf: GqlFile
  var pdf: FileEntry? { return pagePdf }
  /// Facsimile if first page
  var gqlFacsimile: GqlImage?
  var gqlAudio: GqlAudio?
  var audioItem: Audio?{ return gqlAudio }
  var facsimile: ImageEntry? { return gqlFacsimile }
  /// Page title (if any)
  var title: String?
  /// Page number (or some String numbering the page in some way)
  var pagina: String?
  /// Type of page
  var type: PageType
  var adIdList: [String]?
  /// Frames in page
  var frameList: [GqlFrame]?
  var frames: [Frame]? { return frameList }
  ///add the following field to test errors on requests
  ///gqlFacsimile: facsimileTestForErrorAndEndlessReturn { \(GqlImage.fields) }
  
  static var fields = """
  pagePdf { \(GqlFile.fields) }
  gqlAudio: podcast { \(GqlAudio.fields) }
  title
  pagina
  type
  frameList { \(GqlFrame.fields) }
  adIdList
  """
} // GqlPage

/// The Moment is a list of Images identifying an Issue
class GqlMoment: Moment, GQLObject {
  /// The images in different resolutions
  public var imageList: [GqlImage]
  public var creditList: [GqlImage]?  
  public var momentList: [GqlFile]?
  public var images: [ImageEntry] { return imageList }
  public var creditedImages: [ImageEntry] { return creditList ?? [] }
  public var animation: [FileEntry] { return momentList ?? [] }

  static var fields = """
    imageList { \(GqlImage.fields) }
    creditList { \(GqlImage.fields) }
    momentList { \(GqlFile.fields) }
  """
} // GqlMoment

///
class GqlPublicationDate: PublicationDate, GQLObject {
  var feeds: [any Feed]
  var sDate: String
  var date: Date {
      return UsTime(iso: sDate, tz: GqlFeeder.tz).date
  }
  static var fields: String { Self.fields() }
  
  static func fields(loadAllPublicationDates: Bool = false) -> String {      
    var startArg = ""
    if loadAllPublicationDates == false,
        let last = TazAppEnvironment.sharedInstance.feederContext?.latestPublicationDateForSelectedFeed {
      startArg = """
                 (start:"\(last.isoDate(tz: GqlFeeder.tz))")
                 """
    }
    return "gqlPublicationDates:publicationDates\(startArg)"
  }
  
  var sValidityDate: String?
  var validityDate: Date?
  
  enum CodingKeys: String, CodingKey {
    case sDate
    case sValidityDate
  }
  
  func toString() -> String {
    guard let vd = validityDate else {
      return "date: \(date.short)"
    }
    return "date: \(date.short) - \(vd.short)"
  }
  
  required init(from sDate: String) {
    self.sDate = sDate
    self.feeds = []
  }
  
  required init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    sDate = try container.decode(String.self, forKey: .sDate)
    self.feeds = []
  }
  
}// GqlPublicationDate

class GqlValidityDate: GQLObject {
  var sDate: String
  var date: Date {
    return UsTime(iso: sDate, tz: GqlFeeder.tz).date
  }
  var sValidityDate: String?
  var validityDate: Date? {
    guard let d = sValidityDate else { return nil }
    return UsTime(iso: d, tz: GqlFeeder.tz).date
  }
  
  static var fields: String {
    ///PreventChrash on background Thread
    if Thread.isMainThread == false {
      return ""
    }
    var startArg = ""
    if let last = TazAppEnvironment.sharedInstance.feederContext?.latestPublicationDateForSelectedFeed {
      startArg = """
                 (start:"\(last.isoDate(tz: GqlFeeder.tz))")
                 """
    }
    return """
           gqlValidityDates:validityDates\(startArg){
             sDate: date
             sValidityDate: validityDate
          }
          """
  }
  
  enum CodingKeys: String, CodingKey {
    case sDate
    case sValidityDate
  }
  
  func toString() -> String {
    guard let vd = validityDate else {
      return "date: \(date.short)"
    }
    return "date: \(date.short) - \(vd.short)"
  }
  
  required init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    sDate = try container.decode(String.self, forKey: .sDate)
    sValidityDate = try container.decodeIfPresent(String.self, forKey: .sValidityDate)
  }
}// GqlValidityDate

/// One Issue of a Feed
class GqlIssue: Issue, GQLObject {
  var masterFeed: Feed?
  /// The Feed containing this Issue
  var feed: Feed { get { masterFeed! } set { masterFeed = newValue } }
  /// Issue date
  var sDate: String 
  var date: Date { return UsTime(iso: sDate, tz: GqlFeeder.tz).date }
  var fullDownloadedDate: Date?
  /// date until issue is valid if more then one
  var sValidityDate: String?
  var validityDate: Date? {
    guard let dateString = sValidityDate, dateString.length > 8 else { return nil }
    return UsTime(iso: dateString, tz: GqlFeeder.tz).date }
  /// Modification time as String of seconds since 1970-01-01 00:00:00 UTC
  var sMoTime: String?
  /// Modification time as Date
  var moTime: Date { 
    guard let mtime = sMoTime else { return date }
    return UsTime(mtime).date 
  }
  /// Is this Issue a week end edition?
  var isWeekend: Bool { return sIsWeekend ?? false }
  var sIsWeekend: Bool?
  /// Issue defining images
  var gqlMoment: GqlMoment
  var moment: Moment? { return gqlMoment }
  /// persistent Issue key
  var key: String?
  /// Base URL of all files of this Issue
  var baseUrl: String
  /// Issue status
  var status: IssueStatus
  /// remote Version number of an issue
  var versionRemote: Int?
  /// local Version number of an issue, 0 by default
  var versionLocal: Int? { 0 }
  /// last content for "weiterlesen"
  var lastContent: Content?
  /// Minimal resource version for this issue
  var minResourceVersion: Int
  /// Name of zip file with all data minus PDF
  var zipName: String?
  /// Name of zip file with all data plus PDF
  var zipNamePdf: String?
  /// Name of zip file with all audio
  var zipAudioName: String?
  /// Issue imprint
  var gqlImprint: GqlArticle?
  var imprint: Article? { return gqlImprint }
  /// List of sections in this Issue
  var sectionList: [GqlSection]?
  var sections: [Section]? { return sectionList }
  /// List of PDF pages (if any)
  var pageList : [GqlPage]?
  var pages: [Page]? {
    if isOverview,
       let titlePage = pageList?.first(where: {$0.pagina == "1"}),
       titlePage.title == "Seite 1" {
        return [titlePage] as? [Page]
    }
    return pageList
  }
  
  var isOverview: Bool = false
  var isAutodownloading: Bool = false
  
  var _isDownloading: Bool? = nil
  var isDownloading: Bool {
    get { if _isDownloading != nil { return _isDownloading! } else { return false } }
    set { _isDownloading = newValue }
  }
  var _isComplete: Bool? = nil
  var isComplete: Bool {
    get { if _isComplete != nil { return _isComplete! } else { return false } }
    set { _isComplete = newValue }
  }
  /// Not used in GqlIssue
  var lastSection: Int? { get { return nil } set {} }
  /// Not used in GqlIssue
  var lastArticle: Int? { get { return nil } set {} }
  var lastArticleScrollPos: CGFloat? { get { return nil } set {} }
  /// Not used in GqlIssue
  var lastPage: Int?  { get { return nil } set {} }
  var lastReadWasPage: Bool { get { false } set {} }
  var gqlPayload: GqlPayload? = nil
  var payload: Payload { return gqlPayload! }
  
  enum CodingKeys: String, CodingKey {
    case sDate
    case sValidityDate
    case sMoTime
    case sIsWeekend
    case gqlMoment
    case key
    case baseUrl
    case status
    case versionRemote
    case minResourceVersion
    case zipName
    case zipNamePdf
    case zipAudioName
    case gqlImprint
    case sectionList
    case pageList
  }

  required init(from decoder: Decoder) throws {
    masterFeed = TazAppEnvironment.sharedInstance.feederContext?.masterFeed
    let container = try decoder.container(keyedBy: CodingKeys.self)
    sDate = try container.decode(String.self, forKey: .sDate)
    sValidityDate = try container.decodeIfPresent(String.self, forKey: .sValidityDate)
    sMoTime = try container.decodeIfPresent(String.self, forKey: .sMoTime)
    sIsWeekend = try container.decodeIfPresent(Bool.self, forKey: .sIsWeekend)
    gqlMoment = try container.decode(GqlMoment.self, forKey: .gqlMoment)
    key = try container.decodeIfPresent(String.self, forKey: .key)
    baseUrl = try container.decode(String.self, forKey: .baseUrl)
    status = try container.decode(IssueStatus.self, forKey: .status)
    minResourceVersion = try container.decode(Int.self, forKey: .minResourceVersion)
    versionRemote = try container.decodeIfPresent(Int.self, forKey: .versionRemote)
    zipName = try container.decodeIfPresent(String.self, forKey: .zipName)
    zipNamePdf = try container.decodeIfPresent(String.self, forKey: .zipNamePdf)
    zipAudioName = try container.decodeIfPresent(String.self, forKey: .zipAudioName)
    gqlImprint = try container.decodeIfPresent(GqlArticle.self, forKey: .gqlImprint)
    sectionList = try container.decodeIfPresent([GqlSection].self, 
                                                forKey: .sectionList)
    pageList = try container.decodeIfPresent([GqlPage].self, forKey: .pageList)
  }
  
  func setPayload(feeder: GqlFeeder, isPages: Bool = false, withAudio: Bool = false) {
    self.gqlPayload = GqlPayload(feeder: feeder, issue: self, isPages: isPages, withAudio: withAudio)
  }

  static var ovwFields = """
  sDate: date
  versionRemote: version
  sValidityDate: validityDate
  sMoTime: moTime
  sIsWeekend: isWeekend
  gqlMoment: moment { \(GqlMoment.fields) } 
  baseUrl 
  status
  minResourceVersion
  pageList { \(GqlPage.fields) }
  key 
  """
  
  static var fields = """
  \(ovwFields)
  zipName
  zipNamePdf: zipPdfName
  zipAudioName
  gqlImprint: imprint { \(GqlArticle.fields) }
  sectionList { \(GqlSection.fields) }
  """
} // GqlIssue


class GqlIssueVersion: IssueVersion, GQLObject {
  var sDate: String
  var date: Date { return UsTime(iso: sDate, tz: GqlFeeder.tz).date }
  var versionRemote: Int
  /// local Version number of an issue, 0 by default
  enum CodingKeys: String, CodingKey {
    case sDate
    case versionRemote
  }

  required init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    sDate = try container.decode(String.self, forKey: .sDate)
    versionRemote = try container.decode(Int.self, forKey: .versionRemote)
  }
  
  static var fields = """
    sDate: date, versionRemote: version
  """
    
  func toString() -> String { "Issue: \(date.short) Version: \(versionRemote)"}
} // GqlIssue


/// A Feed of publication issues and articles
class GqlFeed: Feed, GQLObject {
  var gqlFeeder: GqlFeeder!
  /// The Feeder offering this Feed
  var feeder: Feeder { gqlFeeder }
  /// Type of Feed e.g. master, podcast
  var type: FeedType
  /// Server ID of the feed
  var feedId: Int
  /// Name of Feed
  var name: String
  /// Publication cycle
  var cycle: PublicationCycle
  /// width/height of "Moment"-Image
  var momentRatio: Float
  /// Number of issues available
  var issueCnt: Int
  /// Date of last issue available (newest)
  var sLastIssue: String
  var lastIssue: Date { return UsTime(iso: sLastIssue, tz: GqlFeeder.tz).date }
  /// Date of first issue available (oldest)
  var sFirstIssue: String  
  var firstIssue: Date { return UsTime(iso: sFirstIssue, tz: GqlFeeder.tz).date }
  var sFirstSearchableIssue: String
  var firstSearchableIssue: Date? { return UsTime(iso: sFirstSearchableIssue, tz: GqlFeeder.tz).date }
  /// The Issues requested of this Feed
  var gqlIssues: [GqlIssue]?
  var issues: [Issue]? { return gqlIssues }
  /// The maybe updated issue Versions Issues requested of this Feed
  var gqlIssueVersions: [GqlIssueVersion]?
  var issueVersions: [IssueVersion]? { return gqlIssueVersions }
  var publicationDates: [PublicationDate]?

  enum CodingKeys: String, CodingKey {
    case name, cycle, feedType, feedId, momentRatio, issueCnt, sLastIssue, sFirstIssue, sFirstSearchableIssue, gqlIssues, gqlIssueVersions, gqlValidityDates, gqlPublicationDates
  }

  required init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    name = try container.decode(String.self, forKey: .name)
    cycle = try container.decode(PublicationCycle.self, forKey: .cycle)
    momentRatio = try container.decode(Float.self, forKey: .momentRatio)
    issueCnt = try container.decode(Int.self, forKey: .issueCnt)
    feedId = try container.decode(Int.self, forKey: .feedId)
    sLastIssue = try container.decode(String.self, forKey: .sLastIssue)
    sFirstIssue = try container.decode(String.self, forKey: .sFirstIssue)
    sFirstSearchableIssue = try container.decode(String.self, forKey: .sFirstSearchableIssue)
    gqlIssues = try container.decodeIfPresent([GqlIssue].self, forKey: .gqlIssues)
    gqlIssueVersions = try container.decodeIfPresent([GqlIssueVersion].self, forKey: .gqlIssueVersions)
    type = try container.decode(FeedType.self, forKey: .feedType)

    
    ///Encode gqlPublicationDates and gqlValidityDates and generate PublicationDates for persist in DB
    let gqlPublicationDates
    = try container.decodeIfPresent([String].self, forKey: .gqlPublicationDates)
    let gqlValidityDates
    = try container.decodeIfPresent([GqlValidityDate].self, forKey: .gqlValidityDates)
    publicationDates = []
    
    for gpd in gqlPublicationDates ?? [] {
      let pd = GqlPublicationDate(from: gpd)
      if let gvd = gqlValidityDates?.first(where: { $0.sDate == gpd }){
        pd.validityDate = gvd.validityDate
      }
      publicationDates?.append(pd)
    }
  }
  static var fields: String { Self.fields() }
  
  static func fields(loadAllPublicationDates: Bool = false) -> String {
        return """
          name cycle momentRatio issueCnt
          feedId: id
          feedType: type
          sLastIssue: issueMaxDate
          sFirstIssue: issueMinDate
          sFirstSearchableIssue: issueMinSearchDate
          \(GqlPublicationDate.fields(loadAllPublicationDates:loadAllPublicationDates))
          \(GqlValidityDate.fields)
        """
  }
} // class GqlFeed

/// GqlAppInfo stores data regarding the running App as provided by the server
class GqlAppInfo: GQLObject {
  /// minimal App version required
  var minVersion: String?
  
  static var fields = "minVersion"
  
  func toString() -> String {
    return "minVersion: \(minVersion ?? "0")"
  }
  
  public static func query(feeder: GqlFeeder, closure: @escaping(Result<GqlAppInfo,Error>)->()) {
    let request = """
      appInfo: app(os: "iOS", type: "native") {
        \(GqlAppInfo.fields)
      }
    """
    guard let session = feeder.gqlSession else { 
      closure(.failure(Log.error("No GraphQl Session")))
      return
    }
    session.query(graphql: request, type: [String:GqlAppInfo].self) { (res, _) in
      var ret: Result<GqlAppInfo,Error>
      switch res {
      case .success(let str): 
        let appInfo = str["appInfo"]!
        ret = .success(appInfo)
      case .failure(let err):   ret = .failure(err)
      }
      closure(ret)
    }
  }
}

/// GqlFeederStatus stores some Feeder specific data
class GqlFeederStatus: GQLObject {  
  /// Authentication Info
  var authInfo: GqlAuthInfo
  /// Current resource version
  var resourceVersion: Int
  /// Base URL of resource files
  var resourceBaseUrl: String
  /// Base URL of global files
  var resourceZipName: String
  /// Base URL of global files
  var globalBaseUrl: String
  /// Feeds this Feeder provides
  var feeds: [GqlFeed]
  
  static var fields: String { fields() }///Initial call do not use for updates
  
  /// Returns the GraphQL fields for loading the feeder and its feeds.
  ///
  /// If a stored feeder exists, publication and validity dates are loaded
  /// starting at the latest locally known issue. Without a stored feeder,
  /// all dates are loaded for the initial setup.
  ///
  /// If `feedToLoadAllPublicationDates` is set, only that feed is requested
  /// and all of its publication and validity dates are loaded without a start date.
  ///
  /// All feeds are requested when no specific feed is given. This also allows
  /// newly added feeds to be detected.
  ///
  /// `issueVersionsCount` controls how many issue versions are requested.
  /// If `0`, issue versions are omitted.
  static func fields(storedFeeder: StoredFeeder? = nil,
                     feedToLoadAllPublicationDates: Feed? = nil,
                     issueVersionsCount: Int = 0 ) -> String {
    
    let startArg: String

    if feedToLoadAllPublicationDates == nil,
       let latestPublicationDate = storedFeeder?.feeds.compactMap(\.lastIssue).max() {
      startArg = "(start:\"\(latestPublicationDate.isoDate(tz: GqlFeeder.tz))\")"
    } else {
      startArg = ""
    }
    let feedNameArg = feedToLoadAllPublicationDates.map { "(name:\"\($0.name)\")" } ?? ""

    let issueVersions = issueVersionsCount > 0
      ? """
        gqlIssueVersions: issueList(limit: \(issueVersionsCount)) {
          \(GqlIssueVersion.fields)
        }
        """
      : ""

    return """
      authInfo{\(GqlAuthInfo.fields)}
      resourceVersion
      resourceBaseUrl
      resourceZipName: resourceZip,
      globalBaseUrl
      feeds: feedList\(feedNameArg) {
        name
        cycle
        momentRatio
        issueCnt
        feedId: id
        feedType: type
        sLastIssue: issueMaxDate
        sFirstIssue: issueMinDate
        sFirstSearchableIssue: issueMinSearchDate
        gqlPublicationDates: publicationDates\(startArg)
        gqlValidityDates: validityDates\(startArg) {
          sDate: date
          sValidityDate: validityDate
        }
        \(issueVersions)
      }
      """
  }
  
  func toString() -> String {
    var ret = """
      authentication:  \(authInfo.toString())
      resourceVersion: \(resourceVersion)
      resourceBaseUrl: \(resourceBaseUrl)
        resourceZipName: \(resourceZipName)
      globalBaseUrl:   \(globalBaseUrl)
      Feeds:
    """
    for f in feeds {
      ret += "\n\(f.toString().indent(by: 4))"
    }
    return ret
  }  
} // GqlFeederStatus

public extension Feeder {
  var masterFeed: Feed? { TazAppEnvironment.masterFeed }
}

/**
 The GqlFeeder implements the Feeder protocol to manage the communication
 with a Feeder providing data feeds (publications).
 
 This class provides the necessary functionality to handle all data transfer 
 operations with the taz/lmd GraphQL server.
 */
open class GqlFeeder: Feeder, DoesLog {
  public private(set) var isUpdating:Bool = false

  /// Time zone Feeder lives in ;-(
  public static var tz = "Europe/Berlin"
  public var timeZone: String { return GqlFeeder.tz }

  /// URL of GraphQL server
  public var baseUrl: String
  /// Authentication token got from server
  public var authToken: String? { didSet { gqlSession?.authToken = authToken } }
  /// title/name of Feeder
  public var title: String
  /// The last time feeds have been requested
  public var lastUpdated: Date?
  /// Current resource version
  public var resourceVersion: Int {
    guard let st = status else { return -1 }
    return st.resourceVersion
  }
  /// base URL of global files
  public var globalBaseUrl: String {
    guard let st = status else { return "" }
    return st.globalBaseUrl
  }
  /// base URL of resource files
  public var resourceBaseUrl: String {
    guard let st = status else { return "" }
    return st.resourceBaseUrl
  }
  
  /// URL of resource zip
  public var resourceZipUrl: String? {
    guard let st = status,
          st.resourceBaseUrl.length > 8,
          st.resourceZipName.length > 4 else { return nil }
    return st.resourceBaseUrl + "/" +  st.resourceZipName
  }
  /// The Feeds this Feeder is providing
  public var feeds: [Feed] {
    guard let st = status else { return [] }
    return st.feeds
  }

  private var _gqlSession: GraphQlSession?
  
  /// The GraphQL server delivering the Feeds
  public var gqlSession: GraphQlSession? {
    set { _gqlSession = newValue }
    get { return _gqlSession }
  }
  /// Last weekly status
  private var wasWeekly = false
  
  let deviceType = "apple"
  lazy var deviceInfoString : String = {
    var deviceFormat = ""
    switch Device.singleton {
      case .iPad :  deviceFormat = "tablet"
      case .iPhone: deviceFormat = "mobile"
      default:deviceFormat = "desktop"
    }
    
    //Taz App (de.taz.taz.2) Version 0.4.9 (#2020090951)
    let appVersion = "\(App.name) (\(App.bundleIdentifier)) Ver.:\(App.bundleVersion) #\(App.buildNumber)"
    return ""
      + "deviceType: \(deviceType), "   //apple Default
      + "deviceName: \"\(Utsname.machineModel)\", "
      //e.g. iPhone12,3 (modelName) for iPhone 11 Pro (modelNameReadable)
      + "deviceFormat: \(deviceFormat), " //e.g.: mobile, tablet
      + "appVersion: \"\(appVersion)\", " //e.g.: Taz App (de.taz.taz.2) Version 0.4.9 (#2020090951)
      + "deviceOS: \"iOS \(UIDevice.current.systemVersion)\""
  }()
  
  
  // The FeederStatus
  var status: GqlFeederStatus?
  
  public func toString() -> String {
    guard let st = status else { return "Error: No Feeder status available" }
    return "Feeder (\(lastUpdated?.isoTime() ?? "unknown time")):\n" + 
      "  title:           \(title)\n" +
      "  baseUrl:         \(baseUrl)\n" +
      "  token:           \((authToken ?? "undefined").prefix(20))...\n" +
      st.toString()
  }
  
  /// Initilialize with name/title and URL of GraphQL server
  required public init(title: String,
                       url: String,
                       token: String?) {
    self.baseUrl = url
    self.title = title
    self.gqlSession = GraphQlSession(url, authToken: token)
  }
  
  //ToDo: Ensure this is just done once not on every net status Change
  public func updateStatus(storedFeeder: StoredFeeder? = nil,
                           feedToLoadAllPublicationDates: Feed? = nil,
                           issueVersionsCount: Int = 0,
                           closure: @escaping(Result<Feeder,Error>)->()){
    isUpdating = true
    let wasAuthenticated: Bool = authToken != nil
    feederStatus(storedFeeder: storedFeeder,
                 feedToLoadAllPublicationDates: feedToLoadAllPublicationDates,
                 issueVersionsCount: issueVersionsCount) { [weak self] (res) in
      guard let self = self else {
        self?.debug("...deallocated!")
        let userInfo
        = [NSLocalizedDescriptionKey: "Self deallocated before completion"]
        closure(.failure(NSError(domain: "updateStatus",
                                 code: -1,
                                 userInfo: userInfo)))
        return
      }
      self.log("feederStatus->res \(res)")
      var ret: Result<Feeder,Error>
      switch res {
        case .success(let st):
          if gqlSession?.isBackground == false {
            self.checkResponse(authInfo: st.authInfo, wasAuthenticated: wasAuthenticated)
          }
          ret = .success(self)
          self.status = st
        case .failure(let err):
          ret = .failure(err)
      }
      self.lastUpdated =  Date()
      closure(ret)
      self.isUpdating = false
    }
  }
  
  /// Close gqlSession and release resources
  public func release() {
    gqlSession?.release()
    gqlSession = nil
    status = nil
  }
  
  /// Check whether the delivery status has been changed, returns true if it has
  public func deliveryChanged() -> Bool {
    guard let status else { return false }
    return status.authInfo.weekly != wasWeekly
  }
  
  /**
   Authenticate with server.
   
   If the authentication was successful, the provided authentication token
   is written to self.authToken and passed to 'closure' as Result.success.
   If an error was encountered, the closure is called with Result.failure and
   an Error is passed along. If this Error is of type FeederError, then
   a GqlAuthInfo object is written to self.status.authInfo and may be interpreted
   for further information.
   
   - parameters:
     - account:  tazId or AboId
     - password: account password
     - closure:  is called when the communication with the server has been
                 finished
     - result:   Either auth token or Error
  */
  public func authenticate(account: String, password: String,
    closure: @escaping(_ result: Result<String,Error>)->()) {
    guard let gqlSession = self.gqlSession else {
      closure(.failure(fatal("Not connected"))); return
    }
    let request = """
      authToken: authentificationToken(\(self.deviceInfoString), 
    user: \(account.quote()), password: \(password.quote())) {
        \(GqlAuthToken.fields)
      }
    """
    wasWeekly = status?.authInfo.weekly ?? false
    gqlSession.query(graphql: request, type: [String:GqlAuthToken].self) { [weak self] (res, _) in
      var ret: Result<String,Error>
      switch res {
        case .success(let auth):
          let atoken = auth["authToken"]!
          self?.status?.authInfo = atoken.authInfo
          if let token = atoken.token {
            self?.authToken = token
          }
          switch atoken.authInfo.status {
            case .expired, .unlinked, .unlinkedAbo, .invalid, .alreadyLinked, .notValidMail, .unknown:
              if let token = atoken.token {
                self?.authToken = token
              }
              ret = .failure(AuthStatusError(status: atoken.authInfo.status,
                                             customerType: atoken.customerType,
                                             message: atoken.authInfo.message,
                                             token: atoken.token))
              
            case .valid:
              ret = .success(atoken.token!)
          }
        case .failure(let err):
          self?.log("test: \(err)")
          ret = .failure(err)
      }
      closure(ret)
    }
  }
  
  
  /// Send server notification/device/user infos after successful authentication
  public func notification(pushToken: String?, oldToken: String?, 
    isTextNotification: Bool, closure: @escaping(Result<Bool,Error>)->()) {
    guard let gqlSession = self.gqlSession else { 
      closure(.failure(fatal("Not connected"))); return
    }
    
    if pushToken == nil && oldToken == nil {
      closure(.failure(error("one token must not be nil either oldToken or (new) pushToken")))
      return
    }
    
    let pToken = (pushToken == nil) ? "" : "pushToken: \"\(pushToken!)\","
    let oToken = (oldToken == nil) ? "" : "oldToken: \"\(oldToken!)\","
    let request = """
      notification(\(pToken), \(oToken) 
                   textNotification: \(isTextNotification ? "true" : "false"),
                   appVersionCode: \(App.bundleVersionCode),
                   \(deviceInfoString)
                  )
    """
    gqlSession.mutation(graphql: request, type: [String:Bool].self) { (res, _) in
      var ret: Result<Bool,Error>
      switch res {
      case .success(let dict):   
        let status = dict["notification"]!
        ret = .success(status)
      case .failure(let err):  ret = .failure(err)
      }
      closure(ret)
    }
  }
    
  /// Request push notification from server (test purpose).
  public func testNotification(pushToken: String?, request: NotificationType, 
                               closure: @escaping(Result<Bool,Error>)->()) {
    guard let gqlSession = self.gqlSession else { 
      closure(.failure(fatal("Not connected"))); return
    }
    guard let pushToken = pushToken else { 
      closure(.failure(error("Notification not allowed"))); return
    }
    let request = """
      testNotification(
        pushToken: "\(pushToken)",
        sendRequest: \(request.external),
        \(deviceInfoString),
        isSilent: true
      )
    """
    gqlSession.mutation(graphql: request, type: [String:Bool].self) { (res, _) in
      var ret: Result<Bool,Error>
      switch res {
      case .success(let dict):   
        let status = dict["testNotification"]!
        ret = .success(status)
      case .failure(let err):  ret = .failure(err)
      }
      closure(ret)
    }
  }

  /// Requests a ResourceList object from the server
  public func resources(fromData: Data? = nil, returnOnMain: Bool,  closure: @escaping(Result<Resources,Error>, Data?)->()) {
    guard let gqlSession = self.gqlSession else {
      closure(.failure(fatal("Not connected")), nil); return
    }
    let request = """
      resources: product {
        \(GqlResources.fields)
      }
    """
    log("updateResources from \(fromData == nil ? "server" : "data")")
//    if let jsonData = fromData, String(data: jsonData, encoding: .utf8) != nil  {
//      log("updateResources from data")
//      ///let jsonString = String(data: jsonData, encoding: .utf8)
//      ///log("updateResources from data \(jsonString)")
//    }
//    else {
//      log("updateResources from server")
//    }
    
    gqlSession.query(graphql: request, type: [String:GqlResources].self,
                     fromData: fromData, returnOnMain: returnOnMain) { (res, data) in
      var ret: Result<Resources,Error>
      switch res {
      case .success(let str): 
        let resources = str["resources"]!
        resources.setPayload(feeder: self)
        ret = .success(resources)
      case .failure(let err):   ret = .failure(err)
      }
      closure(ret, data)
    }
  }
  
  public func resources(closure: @escaping (Result<Resources, Error>, Data?) -> ()) {
    resources(fromData: nil, returnOnMain:  true, closure: closure)
  }

  // Get GqlFeederStatus
  func feederStatus(storedFeeder: StoredFeeder?,
                    feedToLoadAllPublicationDates: Feed? = nil,
                    issueVersionsCount: Int = 0,
                    closure: @escaping(Result<GqlFeederStatus,Error>)->()) {
    guard let gqlSession = self.gqlSession else {
      closure(.failure(fatal("Not connected"))); return
    }
    
    let request = """
      feederStatus: product {
        \(GqlFeederStatus.fields(storedFeeder: storedFeeder,
                feedToLoadAllPublicationDates: feedToLoadAllPublicationDates,
    issueVersionsCount: issueVersionsCount))
    }
    """
    log("request feeder status with return on\(gqlSession.isBackground ? "Background" : "Main")")
    gqlSession.query(graphql: request, type: [String:GqlFeederStatus].self, returnOnMain: !gqlSession.isBackground) { [weak self] (res, _) in
      guard let self = self else { return }
      var ret: Result<GqlFeederStatus,Error>
      switch res {
      case .success(let fs):
        guard let fst = fs["feederStatus"] else {
          closure(.failure(self.fatal("Missing feederStatus in GraphQL response")))
          return
        }
        for feed in fst.feeds { feed.gqlFeeder = self }
        ret = .success(fst)
      case .failure(let err):  ret = .failure(err)
      }
      closure(ret)
    }
  }
  
  var latestIssue: Date?
  
//  var publicationDatesParam: String {
//    guard let latestIssue = latestIssue else {
//      return """
//        publicationDates
//        validityDate{date, validityDate}
//        """
//    }
//    return """
//      publicationDates(start: \"\(latestIssue.isoDate(tz: GqlFeeder.tz))\")
//      validityDate{date, validityDate}
//      """
//  }
  #warning("TODO UPDATE ON PULL TO REFRESH COMES LATER")
  /*
  // Update PublicationDates
  public func publicationDates(feed: Feed,
                               fromDate: Date?,
                               closure: @escaping(Result<PublicationDates,Error>)->()) {
    struct PublicationDatesRequest: Decodable {
      var authInfo: GqlAuthInfo
      var publicationDates: [GqlPublicationDates]
      static func request(feed: Feed, date: Date?) -> String {
        var dateArg = """
                        publicationDates
                        validityDate
                    """
        if let date = date {
          dateArg = """
                    publicationDates(start: \"\(date.isoDate(tz: GqlFeeder.tz))\")
                    validityDate
                    """
        }
        return """
        publicationDatesRequest: product {
          authInfo { \(GqlAuthInfo.fields) }
            publicationDates: feedList(name:"\(feed.name)") {
            name
            cycle
            \(dateArg)
          }
        }
        """
      }
    }
    guard let gqlSession = self.gqlSession else {
      closure(.failure(fatal("Not connected"))); return
    }
    
    let request = PublicationDatesRequest.request(feed: feed,
                                                  date: fromDate)
    gqlSession.query(graphql: request, type: [String:PublicationDatesRequest].self) {[weak self] (res) in
      guard let self = self else { return }
      switch res {
        case .success(let dict):
          let response = dict["publicationDatesRequest"]
          if let pubDates = response?.publicationDates,
             pubDates.count == 1,
             let pubDObj = pubDates.first {
            closure(.success(pubDObj))
            return
          }
        case .failure(let err):
          closure(.failure(err))
      }
      closure( .failure(self.error(DefaultError(message: "unexpected"))))
    }
  }
  */
 
  
  struct FeedRequest: Decodable {
    var authInfo: GqlAuthInfo
    var feeds: [GqlFeed]
    static func request(feedName: String,
                        date: Date?,
                        key: String?,
                        count: Int,
                        isOverview: Bool,
                        latestKnownPublicationDate: Date?) -> String {
      var dateArg = ""
      if let date = date {
        dateArg = ",issueDate:\"\(date.isoDate(tz: GqlFeeder.tz))\""
      }
      var keyArg = ""
      if let key = key {
        keyArg = ",key:\"\(key)\""
      }
      
      return """
      feedRequest: product {
        authInfo { \(GqlAuthInfo.fields) }
        feeds: feedList(name:"\(feedName)") {
            \(GqlFeed.fields)
          gqlIssues: issueList(limit:\(count)\(dateArg)\(keyArg)) {
            \(isOverview ? GqlIssue.ovwFields : GqlIssue.fields)
          }
        }
      }
      """
    }
  }
  
  // Get Issues
  @available(*, deprecated, message: "Migrate to Issues+FeedResponse @see below")
  public func issues(feed: Feed,
                     date: Date? = nil,
                     key: String? = nil,
                     count: Int = 20, 
                     isOverview: Bool = false,
                     isPages: Bool = false,
                     withAudio: Bool = false,
                     latestKnownPublicationDate: Date? = nil,
                     returnOnMain: Bool = true,
                     isBackGround: Bool = false,
    closure: @escaping(Result<[Issue],Error>, Data?)->()) {
    guard let gqlSession = self.gqlSession else {
      closure(.failure(fatal("Not connected")), nil); return
    }
    let wasAuthenticated: Bool = authToken != nil
    let request = FeedRequest.request(feedName: feed.name, date: date, key: key,
                                      count: count, isOverview: isOverview, latestKnownPublicationDate: latestKnownPublicationDate)
    gqlSession.query(graphql: request,
      type: [String:FeedRequest].self, returnOnMain: returnOnMain) {[weak self]  (res, data) in
      self?.log("Request done with return on main?: \(returnOnMain) isBg  \(isBackGround)")
      guard let self = self else { return }
      var ret: Result<[Issue],Error>? = nil
      switch res {
      case .success(let frq):  
        guard let frqResponse = frq["feedRequest"] else { return }
          if isBackGround == false {
            self.checkResponse(authInfo: frqResponse.authInfo, wasAuthenticated: wasAuthenticated)
          }
          if let fName = (feed as? StoredFeed)?.pr.name,
              let issues = frqResponse.feeds.first(where: {$0.name == fName})?.issues, issues.count > 0 {
            for issue in issues {
              if isOverview {
                (issue as? GqlIssue)?.isOverview = true
              }
              (issue as? GqlIssue)?.setPayload(feeder: self, isPages: isPages, withAudio: withAudio)
              if let sections = issue.sections as? [GqlSection] {
                for section in sections {
                  section.primaryIssue = issue
                  if let articles = section.articles as? [GqlArticle] {
                    for article in articles {
                      article.primaryIssue = issue
                    }
                  }
                }
              }
            }
            ret = .success(issues)
          }
          else {
            ret = .failure(FeederError.unexpectedResponse(
              "Server didn't return issues"))
          }
      case .failure(let err):
        ret = .failure(err)
      }
      closure(ret!, data)
    }
  }
  
  
  // Get Issues
  public func feedWithIssues(feed: Feed,
                     date: Date? = nil,
                     key: String? = nil,
                     count: Int = 20,
                     isOverview: Bool = false,
                     isPages: Bool = false,
                     withAudio: Bool = false,
                     latestKnownPublicationDate: Date?,
                     returnOnMain: Bool = true,
                     isBackGround: Bool = false,
    closure: @escaping(Result<Feed,Error>, Data?)->()) {
    guard let gqlSession = self.gqlSession else {
      closure(.failure(fatal("Not connected")), nil); return
    }
    let wasAuthenticated: Bool = authToken != nil
    let request = FeedRequest.request(feedName: feed.name, date: date, key: key,
                                      count: count, isOverview: isOverview, latestKnownPublicationDate: latestKnownPublicationDate)
    let params = """
            :::feedWithIssues passed params :::
      feedname: \(feed.name) 
      date: \(date?.short ?? "-") 
      key: \(key ?? "nil") 
      count:\(count) 
      isOverview: \(isOverview)
      latestKnownPublicationDate: \(latestKnownPublicationDate?.short ?? "-")
      """
    debug(params)
    debug("request \(request)")
    gqlSession.query(graphql: request,
      type: [String:FeedRequest].self, returnOnMain: returnOnMain) {[weak self]  (res, data) in
      self?.log("Request done with return on main?: \(returnOnMain) isBg  \(isBackGround)")
      guard let self = self else { return }
      var ret: Result<Feed,Error>? = nil
      switch res {
      case .success(let frq):
        guard let frqResponse = frq["feedRequest"] else { return }
          if isBackGround == false {
            self.checkResponse(authInfo: frqResponse.authInfo, wasAuthenticated: wasAuthenticated)
          }
          if let feedResponse = frqResponse.feeds.first(where: {$0.name == feed.name}) {
            feedResponse.gqlFeeder = self
            for issue in feedResponse.issues ?? [] {
              if isOverview { (issue as? GqlIssue)?.isOverview = true }
              (issue as? GqlIssue)?.setPayload(feeder: self, isPages: isPages, withAudio: withAudio)
              if let sections = issue.sections as? [GqlSection] {
                for section in sections {
                  section.primaryIssue = issue
                  if let articles = section.articles as? [GqlArticle] {
                    for article in articles {
                      article.primaryIssue = issue
                    }
                  }
                }
              }
            }
            ret = .success(feedResponse)
          }
          else {
            ret = .failure(FeederError.unexpectedResponse(
              "Server didn't return issues"))
          }
      case .failure(let err):
        ret = .failure(err)
      }
      closure(ret!, data)
    }
  }
  
  
  
//  // Get Issue
//  public func issue(feed: Feed, date: Date? = nil, key: String? = nil,
//                    isPages: Bool = false,
//                    closure: @escaping(Result<Issue,Error>)->()) { 
//    issues(feed: feed, date: date, key: key, count: 1, isOverview: false,
//           isPages: isPages) { res in
//      if let issues = res.value() {
//        if issues.count > 0 { closure(.success(issues[0])) }
//        else { 
//          closure(.failure(FeederError.unexpectedResponse(
//            "Server didn't return issues")))
//        }
//      }
//      else { closure(.failure(res.error()!)) }
//    }
//  }
//    
  /// Signal server that download has been started
  public func startDownload(feedName: String, issue: Issue, isPush: Bool,
                            pushToken: String?, isAutomatically: Bool,
                            returnOnMain: Bool = true,
                            closure: @escaping(Result<String,Error>)->()) {
    /// The following did not work due issue has a duplicate maybe in
    /// Feeder (Download) or Database and will be updated ...soon with this values,
    /// unfortunately with wrong data if set download here
    /// ...a downloaded issue may get downloadind flag again
    //issue.isDownloading = true
    //if isAutomatically { issue.isAutodownloading = true }
    
    guard let gqlSession = self.gqlSession else {
      closure(.failure(fatal("Not connected"))); return
    }
    
    var pToken = ""
    if let t = pushToken { pToken = "pushToken: \"\(t)\"," }
    
    let isTextNotification = Defaults.isTextNotification
    
    let request = """
    downloadStart(
      feedName: "\(feedName)", 
      issueDate: "\(self.date2a(issue.date))",
      appVersionCode: \(App.bundleVersionCode),
      isPush: \(isPush ? "true" : "false"),
      \(pToken)
      isAutomatically: \(isAutomatically ? "true" : "false"),
      textNotification: \(isTextNotification ? "true" : "false"),
      installationId: "\(App.installationId)",
       \(deviceInfoString)
    )
    """
    gqlSession.mutation(graphql: request, type: [String:String].self, returnOnMain: returnOnMain) { (res, _) in
      var ret: Result<String,Error>
      switch res {
      case .success(let dict):   
        let status = dict["downloadStart"]!
        ret = .success(status)
      case .failure(let err):  ret = .failure(err)
      }
      closure(ret)
    }
  }

  /// Signal server that download has been finished
  public func stopDownload(dlId: String,
                           seconds: Double,
                           returnOnMain: Bool = true,
                           closure: @escaping(Result<Bool,Error>)->()) {
    guard let gqlSession = self.gqlSession else {
      closure(.failure(fatal("Not connected"))); return
    }
    let request = """
      downloadStop(\(deviceInfoString), downloadId: "\(dlId)", downloadTime: \(seconds))
    """
    gqlSession.mutation(graphql: request, type: [String:Bool].self, returnOnMain: returnOnMain) { (res, _) in
      var ret: Result<Bool,Error>
      switch res {
      case .success(let dict):   
        let status = dict["downloadStop"]!
        ret = .success(status)
      case .failure(let err):  ret = .failure(err)
      }
      closure(ret)
    }
  }
  
  /// send error report to server
  public func errorReport(
    message:String?,
    lastAction:String?,
    conditions:String?,
    deviceData:DeviceData?,
    errorProtocol:String?,
    eMail:String?,//comes from Server
    screenshotName:String?,
    screenshot:String?,
    finished: @escaping(Result<Bool,Error>)->()) {
    
    guard let gqlSession = self.gqlSession else {
      finished(.failure(fatal("Not connected"))); return
    }
    
    var fields:[String:Any] = [:]


    fields["deviceOS"] = "iOS \(UIDevice.current.systemVersion)"
    fields["deviceName"] = Utsname.machineModel
    fields["eMail"] = eMail
    //    fields["deviceVersion"] = deviceVersion
    fields["appVersion"] = "\(App.name) (\(App.bundleIdentifier)) Ver.:\(App.bundleVersion) #\(App.buildNumber)"
    fields["installationId"] = App.installationId
    fields["storageAvailable"] = deviceData?.storageAvailable
    fields["storageUsed"] = deviceData?.storageUsed
    fields["ramAvailable"] = deviceData?.ramAvailable
    fields["ramUsed"] = deviceData?.ramUsed
    fields["pushToken"] = Defaults.singleton["pushToken"]
    fields["screenshotName"] = screenshotName
    fields["screenshot"] = screenshot
    
    // Data as Array = Dict     remove nil values     map key: value
    var arrayData = fields.compactMapValues{$0}.map{"\($0.key): \"\($0.value)\""}
    
    arrayData += "deviceType: \(Device.deviceType)"
    arrayData += "deviceFormat: \(Device.deviceFormat)"
    if let errorProt = errorProtocol {
      arrayData += "errorProtocol: \(errorProt.quote())"
    }
    
    if let msg = message {
        arrayData += "message: \(msg.quote())"
    }
    
    if let la = lastAction {
         arrayData += "lastAction: \(la.quote())"
    }
    
    if let cond = conditions {
        arrayData += "conditions: \(cond.quote())"
    } 
    
    let request = "errorReport(\(arrayData.joined(separator: ", ")))"
    
    gqlSession.mutation(graphql: request, type: [String:Bool].self) { (res, _) in
      var ret: Result<Bool,Error>
      switch res {
        case .success(let dict):
          //        let status = dict["whatever"]!
          print("success: \(dict)")
          ret = .success(true)
        case .failure(let err):  ret = .failure(err)
      }
      finished(ret)
    }
  }
} // GqlFeeder

extension GqlFeeder {
  
  
  /// Checks Auth Status
  /// - Parameters:
  ///   - authInfo: response authInfo
  ///   - wasAuthenticated: request was auth
  func checkResponse(authInfo: GqlAuthInfo,
                     wasAuthenticated: Bool) {
    ///Do not handle unauth requests!
    guard wasAuthenticated else { return }
    
    var err: FeederError? = nil
    if authInfo.status == .valid
        && Defaults.expiredAccountDate != nil { //account not expired anymore
      TazAppEnvironment.sharedInstance.expiredAccountInfoShown = false
      TazAppEnvironment.sharedInstance.feederContext?.clearExpiredAccountFeederError()
      Defaults.expiredAccountDate = nil
      self.log("Account Reactivation")
      Notification.send(Const.NotificationNames.authenticationSucceeded,
                        content: "Ihr Abo ist wieder aktiv!")
      //Usage.track(uEvt.subscriptionStatus(.SubcriptionRenewed))///Is already tracked by expiredAccountDate change
    }
    else if authInfo.status == .expired
              && TazAppEnvironment.sharedInstance.expiredAccountInfoShown == false {
      err = FeederError.expiredAccount(authInfo.message)
      TazAppEnvironment.sharedInstance.expiredAccountInfoShown = true
    }
    else if authInfo.status != .expired
              && authInfo.status != .valid {
      self.log("Invalid Auth Status: \(authInfo.status) for FeedRequest. WasAuth:\(wasAuthenticated) SessionAuth: \(gqlSession?.authToken?.length ?? 0 > 10)")
      err = FeederError.changedAccount(authInfo.message)
    }
    err?.handle()
  }
}

extension FeederError {
  /// Handles feeder errors by triggering the appropriate UI alert or action.
  func handle() {
    let currentFeederErrorReason = TazAppEnvironment.sharedInstance.feederContext?.currentFeederErrorReason
    
    // Prevent multiple appearances of the same alert
    if let curr = currentFeederErrorReason, curr === self {
      // Avoid adding closures to prevent redundant calls and possible errors
      // (e.g., multiple invocations of getOwvIssue).
      Log.log("Closure not added")
      return
    }
    
    Log.debug("handleFeederError for: \(self)")
    TazAppEnvironment.sharedInstance.feederContext?.currentFeederErrorReason = self
    var text = ""
    var buttonTitle:String? = nil
    var additionalActions: [UIAlertAction]? = nil
    
    switch self {
      case .expiredAccount:
        text = "Ihr Abonnement ist am \(self.expiredAccountDate?.gDate() ?? "-") abgelaufen.\nSie können bereits heruntergeladene Ausgaben weiterhin lesen.\n\nUm auf weitere Ausgaben zuzugreifen, melden Sie sich bitte mit einem aktiven Abo an. Für Fragen zu Ihrem Abonnement kontaktieren Sie bitte unseren Service via: digiabo@taz.de."
        
        // Show the alert only once after expiration
        if Defaults.expiredAccountDate != nil {
          return
        }
        
        if Defaults.expiredAccountDate == nil {
          Defaults.expiredAccountDate = self.expiredAccountDate ?? Date()
        }
        
        // Update the subscription status and attempt re-authentication
        TazAppEnvironment.sharedInstance.feederContext?.updateSubscriptionStatus { _ in
          TazAppEnvironment.sharedInstance.feederContext?.authenticator?.authenticate(with: nil)
        }
        return // Prevent default alert popup

      case .invalidAccount:
        text = "Ihre Kundendaten sind nicht korrekt."
        fallthrough

      case .changedAccount:
        let gqlFeeder = TazAppEnvironment.sharedInstance.feederContext?.gqlFeeder
        text = "Ihre Kundendaten haben sich geändert.\n\nSie wurden abgemeldet. Bitte melden Sie sich erneut an!"
        buttonTitle = "Abbrechen"
        Log.debug("OLD Token: ...\((Defaults.singleton["token"] ?? "").suffix(20)) used: \(Defaults.singleton["token"] == gqlFeeder?.authToken) 4ses: \(gqlFeeder?.gqlSession?.authToken == gqlFeeder?.authToken)")
        
        let loginAction = UIAlertAction(title: "Anmelden", style: .default) { _ in ///OK/ABbrechen already has cancel 2 will crash
          TazAppEnvironment.sharedInstance.feederContext?.authenticator?.authenticate(with: nil)
        }
        additionalActions = [loginAction]
        // Log out and clear user data while keeping the app state
        TazAppEnvironment.sharedInstance.deleteUserData(logoutFromServer: true, resetAppState: false)

      case .unexpectedResponse:
        Alert.message(title: "Fehler", message: "Es gab ein Problem bei der Kommunikation mit dem Server") {
          exit(0)
        }

      case .minVersionRequired:
        break
    }
    
    // Display the error alert with additional actions if applicable
    Alert.message(title: "Fehler", message: text, additionalActions: additionalActions, buttonTitle: buttonTitle, closure: {
      // Reset the error reason; avoid re-authenticating to prevent overlay issues, especially with expired accounts.
      TazAppEnvironment.sharedInstance.feederContext?.currentFeederErrorReason = nil
    })
  }
}
