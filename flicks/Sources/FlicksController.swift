import Foundation
import UIKit
import AVFoundation
import SwiftSignalKit
import TelegramCore
import AccountContext

func flicksInteger(_ value: Any?) -> Int64 {
    if let value = value as? NSNumber {
        return value.int64Value
    }
    if let value = value as? String {
        return Int64(value) ?? 0
    }
    return 0
}

func flicksBoolean(_ value: Any?) -> Bool {
    return (value as? NSNumber)?.boolValue ?? false
}

/// Somebody who uses Flicks.
final class FlickAuthor {
    let id: Int64
    let name: String
    let username: String
    let photo: String
    let me: Bool
    var following: Bool
    var blocked: Bool
    var followers: Int
    let followings: Int
    let likes: Int
    let flicks: Int
    let products: Int
    /// A seller whom the owner of the server has checked.
    let verified: Bool
    let reviews: Int
    let rating: Double

    init(_ json: [String: Any]) {
        self.id = flicksInteger(json["id"])
        self.name = json["name"] as? String ?? ""
        self.username = json["username"] as? String ?? ""
        self.photo = json["photo"] as? String ?? ""
        self.me = flicksBoolean(json["me"])
        self.following = flicksBoolean(json["following"])
        self.blocked = flicksBoolean(json["blocked"])
        self.followers = Int(flicksInteger(json["followers"]))
        self.followings = Int(flicksInteger(json["followings"]))
        self.likes = Int(flicksInteger(json["likes"]))
        self.flicks = Int(flicksInteger(json["reels"]))
        self.products = Int(flicksInteger(json["products"]))
        self.verified = flicksBoolean(json["verified"])
        self.reviews = Int(flicksInteger(json["reviews"]))
        self.rating = (json["rating"] as? NSNumber)?.doubleValue ?? 0.0
    }

    /// "★ 4.8 (12)"
    var ratingText: String {
        return self.reviews == 0 ? "No reviews yet" : "★ \(self.rating) (\(flicksNumber(self.reviews)))"
    }
}

/// One short video.
public final class Flick {
    let id: String
    let caption: String
    let status: String
    let error: String
    let size: CGSize
    let milliseconds: Int64
    let created: Int64
    let video: String
    let videoLow: String
    let cover: String
    let link: String
    var likes: Int
    var comments: Int
    let views: Int
    var liked: Bool
    var saved: Bool
    let user: FlickAuthor
    /// Only in the author's own list of numbers.
    let stats: FlickStats?
    /// The number of the request that puts this between the others, or 0.
    let ad: Int64
    var adSeen = false
    /// A promoted product, or an ad of Shelfgram itself, has no video.
    let product: ShopProduct?
    let isCard: Bool
    let title: String
    let text: String
    let button: String

    init(_ json: [String: Any]) {
        self.id = json["id"] as? String ?? ""
        self.caption = json["caption"] as? String ?? ""
        self.status = json["status"] as? String ?? ""
        self.error = json["error"] as? String ?? ""
        self.size = CGSize(width: CGFloat(flicksInteger(json["w"])), height: CGFloat(flicksInteger(json["h"])))
        self.milliseconds = flicksInteger(json["ms"])
        self.created = flicksInteger(json["created"])
        self.video = json["video"] as? String ?? ""
        self.videoLow = json["video_low"] as? String ?? ""
        self.cover = json["cover"] as? String ?? ""
        self.link = json["link"] as? String ?? ""
        self.likes = Int(flicksInteger(json["likes"]))
        self.comments = Int(flicksInteger(json["comments"]))
        self.views = Int(flicksInteger(json["views"]))
        self.liked = flicksBoolean(json["liked"])
        self.saved = flicksBoolean(json["saved"])
        // an ad belongs to nobody: blocking or following a person must not touch it
        self.user = FlickAuthor(json["user"] as? [String: Any] ?? ["id": -1])
        self.stats = (json["stats"] as? [String: Any]).flatMap { FlickStats($0) }
        let kind = json["kind"] as? String ?? ""
        self.ad = flicksInteger(json["ad"])
        self.product = (json["product"] as? [String: Any]).flatMap { ShopProduct($0) }
        self.isCard = kind == "product" || kind == "ad"
        self.title = json["title"] as? String ?? ""
        self.text = json["text"] as? String ?? ""
        self.button = json["button"] as? String ?? ""
    }
}

final class FlickComment {
    let id: Int64
    let text: String
    let created: Int64
    let user: FlickAuthor

    init(_ json: [String: Any]) {
        self.id = flicksInteger(json["id"])
        self.text = json["text"] as? String ?? ""
        self.created = flicksInteger(json["created"])
        self.user = FlickAuthor(json["user"] as? [String: Any] ?? [:])
    }
}

/// A new Flick on its way to the server.
final class FlicksUpload {
    enum State {
        case preparing
        case sending
        case processing
        case done
        case failed
    }

    let source: URL
    let caption: String
    var prepared: URL?
    var state: State = .preparing
    var progress: Float = 0.0
    var error: String = ""
    var flick: Flick?

    init(source: URL, caption: String) {
        self.source = source
        self.caption = caption
    }
}

/// Everything the app asks the Flicks server, one object per account. Used on the main thread only.
public final class FlicksController {
    static let uploadsChanged = Notification.Name("ShelfgramFlicksUploadsChanged")
    /// Something about the Flicks on other pages is new: "user" and "following", "removedFlick", "removedUser" or "saved".
    static let flicksChanged = Notification.Name("ShelfgramFlicksChanged")
    /// The numbers of somebody's profile are new.
    static let peopleChanged = Notification.Name("ShelfgramFlicksPeopleChanged")
    /// `unread` is new.
    static let noticesChanged = Notification.Name("ShelfgramFlicksNoticesChanged")
    static let maximumDuration: Double = 179.0
    static let maximumSize: Int64 = 300 * 1024 * 1024

    private static var all: [Int64: FlicksController] = [:]
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 15.0
        return URLSession(configuration: configuration)
    }()

    public static func get(_ context: AccountContext) -> FlicksController {
        let id = context.account.peerId.id._internalGetInt64Value()
        if let current = self.all[id] {
            current.context = context
            return current
        }
        if self.all.isEmpty {
            try? FileManager.default.removeItem(at: self.uploadFolder)
        }
        let result = FlicksController(context: context, userId: id)
        self.all[id] = result
        return result
    }

    static var uploadFolder: URL {
        return FileManager.default.temporaryDirectory.appendingPathComponent("flicks-upload", isDirectory: true)
    }

    private weak var context: AccountContext?
    let userId: Int64
    private var token: String?
    private var loginWaiting: [(String?) -> Void] = []
    private(set) var uploads: [FlicksUpload] = []
    private var known: [Int64: FlickAuthor] = [:]
    private var knownAsked: [Int64: Double] = [:]
    private var shown: [Int64: [ShopProduct]] = [:]
    private var ready = Set<Int64>()
    /// Likes, comments, followers and reviews that have not been looked at.
    private(set) var unread = 0
    private var noticeTimer: Foundation.Timer?
    private var plansAsked = -10000.0

    private init(context: AccountContext, userId: Int64) {
        self.context = context
        self.userId = userId
    }

    // MARK: the server's address

    static var server: String {
        if let saved = UserDefaults.standard.string(forKey: "shelfgram_flicks_server"), !saved.isEmpty {
            return saved
        }
        return Bundle.main.object(forInfoDictionaryKey: "ShelfgramServer") as? String ?? ""
    }

    static func setServer(_ value: String) {
        var address = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if !address.isEmpty && !address.lowercased().hasPrefix("http://") && !address.lowercased().hasPrefix("https://") {
            address = "http://" + address
        }
        while address.hasSuffix("/") {
            address.removeLast()
        }
        UserDefaults.standard.set(address, forKey: "shelfgram_flicks_server")
        for (_, controller) in self.all {
            controller.token = nil
            controller.known.removeAll()
            controller.knownAsked.removeAll()
            controller.shown.removeAll()
            controller.ready.removeAll()
        }
    }

    static func url(_ path: String) -> URL? {
        if path.isEmpty {
            return nil
        }
        if path.hasPrefix("http://") || path.hasPrefix("https://") {
            return URL(string: path)
        }
        return URL(string: self.server + path)
    }

    /// A link to a home address opens for nobody else, so it is not put into messages.
    static var serverIsPublic: Bool {
        guard let host = URL(string: self.server)?.host?.lowercased() else {
            return false
        }
        if host == "localhost" || !host.contains(".") || host.contains(":") {
            return false
        }
        let parts = host.components(separatedBy: ".").map { Int($0) }
        if parts.count == 4, let first = parts[0], let second = parts[1], parts[2] != nil, parts[3] != nil {
            if first == 10 || first == 127 || (first == 192 && second == 168) || (first == 172 && second >= 16 && second <= 31) {
                return false
            }
        }
        return true
    }

    static func errorText(_ error: String) -> String {
        switch error {
        case "network":
            return "Can't reach the Flicks server."
        case "sign_in":
            return "Could not sign in to Flicks."
        case "banned":
            return "Your account can't use Flicks."
        case "too_fast":
            return "Too many at once. Try again in a while."
        case "too_big":
            return "This file is too big."
        case "too_long":
            return "This video is too long."
        case "not_found", "blocked":
            return "This is no longer available."
        case "not_photo", "no_photo":
            return "This photo can't be used."
        case "too_many":
            return "Your shop is full."
        case "need_plan":
            return "This needs the Seller plan."
        case "already":
            return "You already asked for this, or it is running."
        case "not_shown":
            return "It is hidden or sold out, so nobody would see it."
        case "no_review":
            return "You can't review this seller."
        case "interrupted":
            return "Stopped because the app was left. Try again."
        case "not_video", "bad_video", "too_short":
            return "This video can't be used."
        default:
            return "Something went wrong. Try again."
        }
    }

    // MARK: requests

    private static func send(_ method: String, _ path: String, token: String?, body: [String: Any]?, completion: @escaping ([String: Any]?, Int, String?) -> Void) {
        guard !self.server.isEmpty, let url = URL(string: self.server + path) else {
            DispatchQueue.main.async {
                completion(nil, 0, "network")
            }
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        if let token {
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONSerialization.data(withJSONObject: body, options: [])
        }
        self.session.dataTask(with: request, completionHandler: { data, response, _ in
            let answer = FlicksController.read(data, response)
            DispatchQueue.main.async {
                completion(answer.0, answer.1, answer.2)
            }
        }).resume()
    }

    private static func read(_ data: Data?, _ response: URLResponse?) -> ([String: Any]?, Int, String?) {
        guard let response = response as? HTTPURLResponse else {
            return (nil, 0, "network")
        }
        var json: [String: Any]?
        if let data {
            json = (try? JSONSerialization.jsonObject(with: data, options: [])) as? [String: Any]
        }
        if response.statusCode == 200, let json {
            return (json, 200, nil)
        }
        return (nil, response.statusCode, json?["error"] as? String ?? "server")
    }

    private func login(_ completion: @escaping (String?) -> Void) {
        self.loginWaiting.append(completion)
        if self.loginWaiting.count > 1 {
            return
        }
        let finish: (String?) -> Void = { [weak self] error in
            guard let self else {
                return
            }
            let waiting = self.loginWaiting
            self.loginWaiting.removeAll()
            for f in waiting {
                f(error)
            }
        }
        let key = Bundle.main.object(forInfoDictionaryKey: "ShelfgramDevKey") as? String ?? ""
        guard let context = self.context, !key.isEmpty else {
            finish("sign_in")
            return
        }
        let userId = self.userId
        let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: context.account.peerId))
        |> deliverOnMainQueue).startStandalone(next: { [weak self] peer in
            guard let peer, case let .user(user) = peer else {
                finish("sign_in")
                return
            }
            let who: [String: Any] = [
                "id": userId,
                "first_name": user.firstName ?? "",
                "last_name": user.lastName ?? "",
                "username": user.addressName ?? ""
            ]
            FlicksController.send("POST", "/v1/login", token: nil, body: ["dev_key": key, "user": who], completion: { json, _, error in
                if let token = json?["token"] as? String {
                    self?.token = token
                    UserDefaults.standard.set(true, forKey: "shelfgram_flicks_used_\(userId)")
                    finish(nil)
                } else {
                    finish(error ?? "sign_in")
                }
            })
        })
    }

    func request(_ method: String, _ path: String, _ body: [String: Any]? = nil, completion: @escaping ([String: Any]?, String?) -> Void) {
        self.withToken { [weak self] token, error in
            guard let token else {
                completion(nil, error)
                return
            }
            FlicksController.send(method, path, token: token, body: body, completion: { json, status, error in
                guard status == 401, let self else {
                    completion(json, error)
                    return
                }
                // signed out by the server: sign in anew, once
                if self.token == token {
                    self.token = nil
                }
                self.withToken { token, error in
                    guard let token else {
                        completion(nil, error)
                        return
                    }
                    FlicksController.send(method, path, token: token, body: body, completion: { json, _, error in
                        completion(json, error)
                    })
                }
            })
        }
    }

    private func withToken(_ completion: @escaping (String?, String?) -> Void) {
        if let token = self.token {
            completion(token, nil)
            return
        }
        self.login { [weak self] error in
            completion(self?.token, error ?? "sign_in")
        }
    }

    private func requestFlicks(_ method: String, _ path: String, _ body: [String: Any]? = nil, completion: @escaping ([Flick]?, Bool, String) -> Void) {
        self.request(method, path, body, completion: { json, error in
            guard let json else {
                completion(nil, false, error ?? "server")
                return
            }
            let list = json["reels"] as? [[String: Any]] ?? []
            completion(list.map { Flick($0) }, flicksBoolean(json["more"]), "")
        })
    }

    func loadFeed(following: Bool, exclude: [String], completion: @escaping ([Flick]?, Bool, String) -> Void) {
        self.requestFlicks("POST", "/v1/feed", ["tab": following ? "following" : "foryou", "exclude": Array(exclude.suffix(500)), "ads": !following], completion: completion)
    }

    func loadUserFlicks(_ userId: Int64, before: Int64?, completion: @escaping ([Flick]?, Bool, String) -> Void) {
        self.requestFlicks("GET", "/v1/users/\(userId)/reels" + (before.flatMap { "?before=\($0)" } ?? ""), completion: completion)
    }

    func loadSaved(offset: Int, completion: @escaping ([Flick]?, Bool, String) -> Void) {
        self.requestFlicks("GET", "/v1/saved?offset=\(offset)", completion: completion)
    }

    func loadFlick(_ id: String, completion: @escaping (Flick?, String) -> Void) {
        self.request("GET", "/v1/reels/\(id)", completion: { json, error in
            completion(json.flatMap { Flick($0) }, error ?? "")
        })
    }

    func loadUser(_ id: Int64, completion: @escaping (FlickAuthor?, String) -> Void) {
        self.request("GET", "/v1/users/\(id)", completion: { [weak self] json, error in
            let author = json.flatMap { FlickAuthor($0) }
            if let self, author != nil || error == "not_found" {
                let before = self.known[id]
                self.known[id] = author
                if before?.followers != author?.followers || before?.followings != author?.followings || before?.flicks != author?.flicks || before?.products != author?.products || before?.verified != author?.verified || before?.reviews != author?.reviews || before?.rating != author?.rating {
                    NotificationCenter.default.post(name: FlicksController.peopleChanged, object: self)
                }
            }
            completion(author, error ?? "")
        })
    }

    func loadPeople(_ userId: Int64, followers: Bool, after: Int64?, completion: @escaping ([FlickAuthor]?, Bool, String) -> Void) {
        let path = "/v1/users/\(userId)/" + (followers ? "followers" : "following") + (after.flatMap { "?after=\($0)" } ?? "")
        self.request("GET", path, completion: { json, error in
            guard let json else {
                completion(nil, false, error ?? "server")
                return
            }
            let list = json["users"] as? [[String: Any]] ?? []
            completion(list.map { FlickAuthor($0) }, flicksBoolean(json["more"]), "")
        })
    }

    func loadComments(_ flickId: String, before: Int64?, completion: @escaping ([FlickComment]?, Bool, String) -> Void) {
        self.request("GET", "/v1/reels/\(flickId)/comments" + (before.flatMap { "?before=\($0)" } ?? ""), completion: { json, error in
            guard let json else {
                completion(nil, false, error ?? "server")
                return
            }
            let list = json["comments"] as? [[String: Any]] ?? []
            completion(list.map { FlickComment($0) }, flicksBoolean(json["more"]), "")
        })
    }

    func addComment(_ flickId: String, text: String, completion: @escaping (FlickComment?, String) -> Void) {
        self.request("POST", "/v1/reels/\(flickId)/comments", ["text": text], completion: { json, error in
            completion(json.flatMap { FlickComment($0) }, error ?? "")
        })
    }

    func watched(_ flickId: String, milliseconds: Int) {
        self.request("POST", "/v1/reels/\(flickId)/view", ["ms": milliseconds], completion: { _, _ in })
    }

    /// The numbers in the person's own profile are asked for anew, after a follow or a new product.
    func refreshMe() {
        self.loadUser(self.userId, completion: { _, _ in })
    }

    func tell(_ info: [AnyHashable: Any]) {
        NotificationCenter.default.post(name: FlicksController.flicksChanged, object: self, userInfo: info)
    }

    /// `flick` is the one that made the person follow: its author sees how many it brought.
    func setFollowing(_ userId: Int64, _ on: Bool, flick: String? = nil, completion: @escaping (String?) -> Void) {
        var body: [String: Any]?
        if on, let flick {
            body = ["reel": flick]
        }
        self.request(on ? "POST" : "DELETE", "/v1/users/\(userId)/follow", body, completion: { [weak self] json, error in
            if json != nil {
                self?.tell(["user": userId, "following": on])
                self?.refreshMe()
                self?.loadUser(userId, completion: { _, _ in })
            }
            completion(json == nil ? error ?? "server" : nil)
        })
    }

    // MARK: the shop

    func loadProducts(_ userId: Int64, before: Int64?, completion: @escaping ([ShopProduct]?, Bool, String) -> Void) {
        self.request("GET", "/v1/users/\(userId)/products" + (before.flatMap { "?before=\($0)" } ?? ""), completion: { json, error in
            guard let json else {
                completion(nil, false, error ?? "server")
                return
            }
            let list = json["products"] as? [[String: Any]] ?? []
            completion(list.map { ShopProduct($0) }, flicksBoolean(json["more"]), "")
        })
    }

    /// Adds a product, or changes the one with `id`. `photos` in their order; without them the old ones stay.
    func saveProduct(id: String?, name: String, price: String, details: String, photos: [ShopPhoto]?, completion: @escaping (ShopProduct?, String) -> Void) {
        let save: ([String]?) -> Void = { [weak self] names in
            var body: [String: Any] = ["name": name, "price": price, "description": details]
            if let names {
                body["photos"] = names
            }
            self?.request("POST", "/v1/products" + (id.flatMap { "/" + $0 } ?? ""), body, completion: { json, error in
                if json != nil {
                    self?.refreshMe()
                }
                completion(json.flatMap { ShopProduct($0) }, error ?? "")
            })
        }
        guard let photos else {
            save(nil)
            return
        }
        // a small question first, so that the token is good when the photos go out
        self.request("GET", "/v1/notices/unread", completion: { [weak self] json, error in
            guard let self, json != nil else {
                completion(nil, error ?? "server")
                return
            }
            self.sendPhotos(photos, names: [], completion: { names, error in
                if let names {
                    save(names)
                } else {
                    completion(nil, error)
                }
            })
        })
    }

    /// One after another; those the product has already are only named.
    private func sendPhotos(_ photos: [ShopPhoto], names: [String], completion: @escaping ([String]?, String) -> Void) {
        guard names.count < photos.count else {
            completion(names, "")
            return
        }
        guard let data = photos[names.count].data else {
            self.sendPhotos(photos, names: names + [photos[names.count].path], completion: completion)
            return
        }
        guard let token = self.token, let url = URL(string: FlicksController.server + "/v1/products/photo") else {
            completion(nil, "server")
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60.0
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        FlicksController.session.uploadTask(with: request, from: data, completionHandler: { [weak self] data, response, _ in
            let answer = FlicksController.read(data, response)
            DispatchQueue.main.async {
                if let self, let name = answer.0?["photo"] as? String {
                    self.sendPhotos(photos, names: names + [name], completion: completion)
                } else {
                    completion(nil, answer.2 ?? "server")
                }
            }
        }).resume()
    }

    func deleteProduct(_ id: String, completion: @escaping (String?) -> Void) {
        self.request("DELETE", "/v1/products/\(id)", completion: { [weak self] json, error in
            if json != nil {
                self?.refreshMe()
            }
            completion(json == nil ? error ?? "server" : nil)
        })
    }

    /// A hidden product stays in the shop, but only its owner sees it.
    func setProductHidden(_ id: String, _ hidden: Bool, completion: @escaping (String?) -> Void) {
        self.request("POST", "/v1/products/\(id)/hide", ["hidden": hidden], completion: { json, error in
            completion(json == nil ? error ?? "server" : nil)
        })
    }

    func setProductSold(_ id: String, _ sold: Bool, completion: @escaping (String?) -> Void) {
        self.request("POST", "/v1/products/\(id)/sold", ["sold": sold], completion: { json, error in
            completion(json == nil ? error ?? "server" : nil)
        })
    }

    // MARK: reviews of sellers

    func loadReviews(_ userId: Int64, before: Int64?, completion: @escaping (ShopReviews?, String) -> Void) {
        self.request("GET", "/v1/users/\(userId)/reviews" + (before.flatMap { "?before=\($0)" } ?? ""), completion: { json, error in
            completion(json.flatMap { ShopReviews($0) }, error ?? "server")
        })
    }

    /// Without stars one's own review is taken back.
    func review(_ userId: Int64, stars: Int?, text: String, completion: @escaping (String?) -> Void) {
        var body: [String: Any]?
        if let stars {
            body = ["stars": stars, "text": text]
        }
        self.request(stars == nil ? "DELETE" : "POST", "/v1/users/\(userId)/review", body, completion: { [weak self] json, error in
            if json != nil {
                self?.loadUser(userId, completion: { _, _ in })
            }
            completion(json == nil ? error ?? "server" : nil)
        })
    }

    // MARK: the numbers of a creator

    func loadStats(days: Int, completion: @escaping (FlickStats?, String) -> Void) {
        let zone = TimeZone.current.secondsFromGMT() / 60
        self.request("GET", "/v1/stats?days=\(days)&zone=\(zone)", completion: { json, error in
            completion(json.flatMap { FlickStats($0) }, error ?? "server")
        })
    }

    func loadStats(flick: String, completion: @escaping (FlickStats?, String) -> Void) {
        self.request("GET", "/v1/reels/\(flick)/stats", completion: { json, error in
            completion(json.flatMap { FlickStats($0) }, error ?? "server")
        })
    }

    func loadFlicksWithStats(before: Int64?, completion: @escaping ([Flick]?, Bool, String) -> Void) {
        self.requestFlicks("GET", "/v1/stats/reels" + (before.flatMap { "?before=\($0)" } ?? ""), completion: completion)
    }

    // MARK: who liked, commented, followed or reviewed

    /// Asked for while the app is open; to wake a closed app the server would need Apple's push service.
    func watchNotices() {
        if self.noticeTimer == nil {
            let timer = Foundation.Timer(timeInterval: 45.0, repeats: true, block: { [weak self] _ in
                self?.checkNotices()
            })
            RunLoop.main.add(timer, forMode: .common)
            self.noticeTimer = timer
        }
        self.checkNotices()
    }

    private func checkNotices() {
        guard UIApplication.shared.applicationState == .active, UserDefaults.standard.bool(forKey: "shelfgram_flicks_used_\(self.userId)") else {
            return
        }
        if CACurrentMediaTime() - self.plansAsked > 1800.0 {
            // Premium may have come or ended
            self.plansAsked = CACurrentMediaTime()
            self.loadPlans { _, _ in }
        }
        self.request("GET", "/v1/notices/unread?orders=1", completion: { [weak self] json, _ in
            if let json {
                self?.setUnread(Int(flicksInteger(json["unread"])))
            }
        })
    }

    private func setUnread(_ count: Int) {
        if self.unread != count {
            self.unread = count
            NotificationCenter.default.post(name: FlicksController.noticesChanged, object: self)
        }
    }

    func loadNotices(before: Int64?, completion: @escaping ([FlickNotice]?, Bool, String) -> Void) {
        self.request("GET", "/v1/notices?orders=1" + (before.flatMap { "&before=\($0)" } ?? ""), completion: { json, error in
            guard let json else {
                completion(nil, false, error ?? "server")
                return
            }
            let list = json["notices"] as? [[String: Any]] ?? []
            completion(list.map { FlickNotice($0) }, flicksBoolean(json["more"]), "")
        })
    }

    /// All up to this one have been looked at.
    func noticesSeen(_ last: Int64) {
        self.request("POST", "/v1/notices/seen", ["last": last], completion: { [weak self] json, _ in
            if let json {
                self?.setUnread(Int(flicksInteger(json["unread"])))
            }
        })
    }

    // MARK: the rows in a Telegram profile

    /// Somebody's numbers for a profile. In other people's profiles nothing is asked until Flicks was used once:
    /// who never opens Flicks tells the server nothing about anybody.
    /// `updated` runs when the server has told what changes the page: the first numbers, or products.
    public func profile(userId: Int64, updated: (() -> Void)? = nil) -> FlicksProfileNumbers? {
        let isMe = userId == self.userId
        guard isMe || UserDefaults.standard.bool(forKey: "shelfgram_flicks_used_\(self.userId)") else {
            return nil
        }
        let now = CACurrentMediaTime()
        if now - (self.knownAsked[userId] ?? -1000.0) > 30.0 {
            self.knownAsked[userId] = now
            let isNew = !self.ready.contains(userId)
            self.loadUser(userId, completion: { [weak self] author, _ in
                guard let self else {
                    return
                }
                self.ready.insert(userId)
                guard let author else {
                    if isNew {
                        updated?()
                    }
                    return
                }
                if isMe || author.products == 0 {
                    if isNew || self.shown[userId]?.isEmpty == false {
                        self.shown[userId] = nil
                        updated?()
                    }
                    return
                }
                // together with the numbers, so that the page moves once
                if isNew {
                    self.ready.remove(userId)
                }
                self.loadProducts(userId, before: nil, completion: { [weak self] products, _, _ in
                    if let self {
                        self.ready.insert(userId)
                        if let products {
                            self.shown[userId] = products
                        }
                    }
                    updated?()
                })
            })
        }
        if let author = self.known[userId], isMe || self.ready.contains(userId) {
            return FlicksProfileNumbers(flicks: author.flicks, followers: author.followers, following: author.followings, products: author.products, trust: author.verified ? "Verified seller" : "Reviews", rating: author.products > 0 || author.reviews > 0 ? author.ratingText : nil)
        }
        return isMe ? FlicksProfileNumbers(flicks: nil, followers: nil, following: nil, products: nil, trust: "Reviews", rating: nil) : nil
    }

    /// What somebody else's profile shows of their shop.
    func shownProducts(_ userId: Int64) -> [ShopProduct] {
        return self.shown[userId] ?? []
    }

    public func hasShownProducts(userId: Int64) -> Bool {
        return !self.shownProducts(userId).isEmpty
    }

    func removeShown(_ product: ShopProduct, userId: Int64) {
        self.shown[userId]?.removeAll(where: { $0.id == product.id })
    }

    // MARK: a new Flick

    private func changed() {
        NotificationCenter.default.post(name: FlicksController.uploadsChanged, object: self)
    }

    /// `source` is the app's own copy of the video.
    func upload(source: URL, caption: String) {
        let upload = FlicksUpload(source: source, caption: caption)
        self.uploads.append(upload)
        self.start(upload)
    }

    func retry(_ upload: FlicksUpload) {
        guard case .failed = upload.state else {
            return
        }
        self.start(upload)
    }

    func dismiss(_ upload: FlicksUpload) {
        self.uploads.removeAll(where: { $0 === upload })
        try? FileManager.default.removeItem(at: upload.source)
        if let prepared = upload.prepared {
            try? FileManager.default.removeItem(at: prepared)
        }
        self.changed()
    }

    private func start(_ upload: FlicksUpload) {
        upload.error = ""
        upload.progress = 0.0
        upload.state = .preparing
        self.changed()

        // the phone lets an app work on for a short while after it is left
        let background = FlicksBox<UIBackgroundTaskIdentifier>(.invalid)
        let endBackground: () -> Void = {
            if background.value != .invalid {
                UIApplication.shared.endBackgroundTask(background.value)
                background.value = .invalid
            }
        }
        background.value = UIApplication.shared.beginBackgroundTask(withName: "Flick", expirationHandler: {
            endBackground()
        })
        let end: (String?) -> Void = { [weak self] error in
            if let error {
                upload.state = .failed
                upload.error = error
            } else {
                upload.state = .done
                self?.refreshMe()
            }
            self?.changed()
            endBackground()
        }

        let proceed: (URL) -> Void = { [weak self] file in
            // a fresh sign-in first: a refusal after 300 MB would be a pity
            self?.request("GET", "/v1/saved?offset=0", completion: { json, error in
                guard let self else {
                    return
                }
                guard json != nil else {
                    end(error ?? "server")
                    return
                }
                self.transfer(upload, file: file, end: end)
            })
        }
        if let prepared = upload.prepared {
            proceed(prepared)
            return
        }
        flicksPrepareVideo(upload.source, completion: { file, problem in
            guard let file else {
                end(problem)
                return
            }
            upload.prepared = file
            proceed(file)
        })
    }

    private func transfer(_ upload: FlicksUpload, file: URL, end: @escaping (String?) -> Void) {
        let size = ((try? FileManager.default.attributesOfItem(atPath: file.path))?[.size] as? NSNumber)?.int64Value ?? 0
        if size > FlicksController.maximumSize {
            end("too_big")
            return
        }
        let caption = upload.caption.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        guard size > 0, let token = self.token, let url = URL(string: FlicksController.server + "/v1/reels?caption=" + caption) else {
            end("server")
            return
        }
        upload.state = .sending
        self.changed()
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60.0
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("video/mp4", forHTTPHeaderField: "Content-Type")
        let observation = FlicksBox<NSKeyValueObservation?>(nil)
        let task = FlicksController.session.uploadTask(with: request, fromFile: file, completionHandler: { [weak self] data, response, _ in
            let answer = FlicksController.read(data, response)
            DispatchQueue.main.async {
                observation.value?.invalidate()
                observation.value = nil
                guard let json = answer.0 else {
                    end(answer.2 ?? "server")
                    return
                }
                upload.state = .processing
                self?.changed()
                self?.poll(upload, id: Flick(json).id, attempt: 0, end: end)
            }
        })
        observation.value = task.observe(\.countOfBytesSent, changeHandler: { [weak self] task, _ in
            let progress = Float(Double(task.countOfBytesSent) / Double(size))
            DispatchQueue.main.async {
                if case .sending = upload.state, progress - upload.progress >= 0.01 {
                    upload.progress = min(1.0, progress)
                    self?.changed()
                }
            }
        })
        task.resume()
    }

    private func poll(_ upload: FlicksUpload, id: String, attempt: Int, end: @escaping (String?) -> Void) {
        if attempt >= 300 {
            end("server")
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (attempt < 20 ? 1.0 : 3.0), execute: { [weak self] in
            self?.loadFlick(id, completion: { flick, error in
                if let flick, flick.status == "ready" {
                    upload.flick = flick
                    end(nil)
                } else if let flick, flick.status == "failed" {
                    end(flick.error.isEmpty ? "bad_video" : flick.error)
                } else if flick == nil && error != "network" {
                    end(error)
                } else {
                    self?.poll(upload, id: id, attempt: attempt + 1, end: end)
                }
            })
        })
    }
}

final class FlicksBox<T> {
    var value: T

    init(_ value: T) {
        self.value = value
    }
}

func flicksNumber(_ value: Int) -> String {
    func short(_ number: Double, _ suffix: String) -> String {
        let tenths = Int(number * 10.0)
        return tenths % 10 == 0 || tenths >= 1000 ? "\(tenths / 10)\(suffix)" : "\(tenths / 10).\(tenths % 10)\(suffix)"
    }
    if value >= 1_000_000 {
        return short(Double(value) / 1_000_000.0, "M")
    }
    if value >= 1_000 {
        return short(Double(value) / 1_000.0, "K")
    }
    return "\(value)"
}

/// Makes a plain mp4 of at most 1080p and three minutes, whatever the camera or another app recorded.
private func flicksPrepareVideo(_ source: URL, completion: @escaping (URL?, String) -> Void) {
    let asset = AVURLAsset(url: source)
    let result = FlicksController.uploadFolder.appendingPathComponent(UUID().uuidString + ".mp4")
    guard !asset.tracks(withMediaType: .video).isEmpty, let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPreset1280x720) ?? AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetMediumQuality) else {
        completion(nil, "bad_video")
        return
    }
    export.outputURL = result
    export.outputFileType = .mp4
    export.shouldOptimizeForNetworkUse = true
    if asset.duration.seconds > FlicksController.maximumDuration {
        export.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: FlicksController.maximumDuration, preferredTimescale: 600))
    }
    export.exportAsynchronously(completionHandler: {
        let done = export.status == .completed
        let left = export.status == .cancelled || (export.error as NSError?)?.code == AVError.Code.operationInterrupted.rawValue
        DispatchQueue.main.async {
            completion(done ? result : nil, left ? "interrupted" : "bad_video")
        }
    })
}
