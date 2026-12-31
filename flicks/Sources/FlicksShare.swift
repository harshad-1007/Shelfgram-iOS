import Foundation
import UIKit
import AVFoundation
import SwiftSignalKit
import TelegramCore
import Display
import AccountContext
import LocalizedPeerData

// A Flick in a chat. It is sent as a normal Telegram video, so it plays for everybody, also in other Telegram apps and
// when our server is out of reach. The file's name says which Flick it is: Shelfgram marks it, and opens it in Flicks.

private func matchedId(_ pattern: String, _ text: String) -> String? {
    guard let expression = try? NSRegularExpression(pattern: "^" + pattern + "$", options: []) else {
        return nil
    }
    let string = text as NSString
    guard let match = expression.firstMatch(in: text, options: [], range: NSRange(location: 0, length: string.length)), match.numberOfRanges > 1 else {
        return nil
    }
    return string.substring(with: match.range(at: 1))
}

/// The id of the Flick this file is, or nil.
func flicksId(_ file: TelegramMediaFile) -> String? {
    guard file.isVideo, let name = file.fileName, name.hasPrefix("flick_") else {
        return nil
    }
    return matchedId("flick_([A-Za-z0-9_-]{6,40})\\.mp4", name)
}

private func flicksId(link: String) -> String? {
    guard let url = URL(string: link), let host = url.host?.lowercased(), url.scheme == "http" || url.scheme == "https" else {
        return nil
    }
    let builtIn = (Bundle.main.object(forInfoDictionaryKey: "ShelfgramServer") as? String).flatMap { URL(string: $0)?.host?.lowercased() }
    guard host == URL(string: FlicksController.server)?.host?.lowercased() || host == builtIn else {
        return nil
    }
    return matchedId("/r/([A-Za-z0-9_-]{6,40})", url.path)
}

// MARK: sending

/// Loads the videos that are shared, each once. Used on the main thread only.
private final class FlicksDownloads {
    private static var waiting: [String: [(URL?) -> Void]] = [:]

    static func load(_ flick: Flick, completion: @escaping (URL?) -> Void) {
        let manager = FileManager.default
        guard let caches = manager.urls(for: .cachesDirectory, in: .userDomainMask).first, let url = FlicksController.url(flick.video) else {
            completion(nil)
            return
        }
        let folder = caches.appendingPathComponent("flicks-shared", isDirectory: true)
        let file = folder.appendingPathComponent("flick_" + flick.id + ".mp4")
        if manager.fileExists(atPath: file.path) {
            completion(file)
            return
        }
        if self.waiting[flick.id] != nil {
            self.waiting[flick.id]?.append(completion)
            return
        }
        self.waiting[flick.id] = [completion]
        try? manager.createDirectory(at: folder, withIntermediateDirectories: true, attributes: nil)
        for old in (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey], options: [])) ?? [] {
            if let date = (try? old.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate, date.timeIntervalSinceNow < -3.0 * 86400.0 {
                try? manager.removeItem(at: old)
            }
        }
        let id = flick.id
        URLSession.shared.downloadTask(with: url, completionHandler: { location, response, _ in
            var loaded = false
            if let location, (response as? HTTPURLResponse)?.statusCode == 200 {
                loaded = (try? FileManager.default.moveItem(at: location, to: file)) != nil || FileManager.default.fileExists(atPath: file.path)
            }
            let result: URL? = loaded ? file : nil
            DispatchQueue.main.async {
                let waiting = FlicksDownloads.waiting.removeValue(forKey: id) ?? []
                for f in waiting {
                    f(result)
                }
            }
        }).resume()
    }
}

private func flicksFile(_ flick: Flick) -> Signal<URL, ShareControllerError> {
    return Signal { subscriber in
        DispatchQueue.main.async {
            FlicksDownloads.load(flick, completion: { file in
                if let file {
                    subscriber.putNext(file)
                    subscriber.putCompletion()
                } else {
                    subscriber.putError(.generic)
                }
            })
        }
        return EmptyDisposable
    }
}

private func flicksMedia(_ flick: Flick, file: URL, context: AccountContext) -> TelegramMediaFile? {
    guard let size = ((try? FileManager.default.attributesOfItem(atPath: file.path))?[.size] as? NSNumber)?.int64Value, size > 0 else {
        return nil
    }
    let asset = AVURLAsset(url: file)
    var dimensions = flick.size
    var previews: [TelegramMediaImageRepresentation] = []
    let generator = AVAssetImageGenerator(asset: asset)
    generator.appliesPreferredTrackTransform = true
    generator.maximumSize = CGSize(width: 320.0, height: 320.0)
    if let frame = try? generator.copyCGImage(at: .zero, actualTime: nil) {
        let image = UIImage(cgImage: frame)
        if dimensions.width <= 0.0 || dimensions.height <= 0.0 {
            dimensions = image.size
        }
        if let data = image.jpegData(compressionQuality: 0.6) {
            let resource = LocalFileMediaResource(fileId: Int64.random(in: Int64.min ... Int64.max))
            context.engine.resources.storeResourceData(id: EngineMediaResource.Id(resource.id), data: data)
            previews.append(TelegramMediaImageRepresentation(dimensions: PixelDimensions(image.size), resource: resource, progressiveSizes: [], immediateThumbnailData: nil, hasVideo: false, isPersonal: false))
        }
    }
    let id = Int64.random(in: Int64.min ... Int64.max)
    let resource = LocalFileReferenceMediaResource(localFilePath: file.path, randomId: id, isUniquelyReferencedTemporaryFile: false, size: size)
    let seconds = asset.duration.seconds
    let duration = seconds.isFinite && seconds > 0.0 ? seconds : Double(flick.milliseconds) / 1000.0
    return TelegramMediaFile(
        fileId: EngineMedia.Id(namespace: Namespaces.Media.LocalFile, id: id),
        partialReference: nil,
        resource: resource,
        previewRepresentations: previews,
        videoThumbnails: [],
        videoCover: nil,
        immediateThumbnailData: nil,
        mimeType: "video/mp4",
        size: size,
        attributes: [
            .FileName(fileName: "flick_" + flick.id + ".mp4"),
            .Video(duration: duration, size: PixelDimensions(dimensions), flags: [.supportsStreaming], preloadSize: nil, coverTime: nil, videoCodec: nil)
        ],
        alternativeRepresentations: []
    )
}

private func flicksMessages(_ flick: Flick, media: TelegramMediaFile, text: String, peerId: EnginePeer.Id, threadId: Int64?, stars: StarsAmount?, silent: Bool) -> [EnqueueMessage] {
    var attributes: [EngineMessage.Attribute] = []
    if let stars {
        attributes.append(PaidStarsMessageAttribute(stars: stars, postponeSending: false))
    }
    if silent {
        attributes.append(NotificationInfoMessageAttribute(flags: .muted))
    }
    let title = "Flick by " + flick.user.name
    var caption = flick.caption.trimmingCharacters(in: .whitespacesAndNewlines)
    if caption.count > 900 { // Telegram allows 1024 with the first line
        caption = String(caption.prefix(899)).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }
    var videoAttributes = attributes
    if FlicksController.serverIsPublic, let link = FlicksController.url(flick.link)?.absoluteString {
        videoAttributes.append(TextEntitiesMessageAttribute(entities: [MessageTextEntity(range: 0 ..< (title as NSString).length, type: .TextUrl(url: link))]))
    }
    func message(_ text: String, _ attributes: [EngineMessage.Attribute], _ media: AnyMediaReference?) -> EnqueueMessage {
        let reply = threadId.map { EngineMessageReplySubject(messageId: EngineMessage.Id(peerId: peerId, namespace: Namespaces.Message.Cloud, id: Int32(clamping: $0)), quote: nil, innerSubject: nil) }
        return .message(text: text, attributes: attributes, inlineStickers: [:], mediaReference: media, threadId: threadId, replyToMessageId: reply, replyToStoryId: nil, localGroupingKey: nil, correlationId: nil, bubbleUpEmojiOrStickersets: [])
    }
    var result: [EnqueueMessage] = []
    if !text.isEmpty {
        result.append(message(text, attributes, nil))
    }
    result.append(message(caption.isEmpty ? title : title + "\n" + caption, videoAttributes, .standalone(media: media)))
    return result
}

private func flicksCanSend(_ peer: EnginePeer?, text: Bool) -> Bool {
    switch peer {
    case let .channel(channel):
        return channel.hasBannedPermission(.banSendVideos) == nil && (!text || channel.hasBannedPermission(.banSendText) == nil)
    case let .legacyGroup(group):
        return !group.hasBannedPermission(.banSendVideos) && (!text || !group.hasBannedPermission(.banSendText))
    default:
        return true
    }
}

func flicksShare(context: AccountContext, flick: Flick, done: @escaping (String) -> Void) {
    FlicksDownloads.load(flick, completion: { _ in }) // while the person chooses a chat
    let report: ([EnginePeer]) -> Void = { sentTo in
        // the sheet goes away at the same time
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: {
            if sentTo.count > 1 {
                done("Flick sent to \(sentTo.count) chats")
            } else if let peer = sentTo.first {
                done("Flick sent to " + (peer.id == context.account.peerId ? "Saved Messages" : peer.compactDisplayTitle))
            } else {
                done("Videos can't be sent to this chat.")
            }
        })
    }
    let controller = context.sharedContext.makeShareScreen(context: context, params: ShareControllerParams(subject: .fromExternal(1, { peerIds, threadIds, stars, text, account, silent in
        guard let account = account as? ShareControllerAppAccountContext else {
            return .fail(.generic)
        }
        let target = account.context
        let peers = target.engine.data.get(EngineDataMap(peerIds.map(TelegramEngine.EngineData.Item.Peer.Peer.init(id:))))
        |> castError(ShareControllerError.self)
        let send = combineLatest(queue: Queue.mainQueue(), flicksFile(flick), peers)
        |> take(1)
        |> mapToSignal { file, peers -> Signal<ShareControllerExternalStatus, ShareControllerError> in
            let allowed = peerIds.filter { flicksCanSend(peers[$0].flatMap { $0 }, text: !text.isEmpty) }
            let sentTo = allowed.compactMap { peers[$0].flatMap { $0 } }
            if allowed.isEmpty {
                report([])
                return .single(.done)
            }
            var signals: [Signal<Bool, NoError>] = []
            for peerId in allowed {
                guard let media = flicksMedia(flick, file: file, context: target) else {
                    return .fail(.generic)
                }
                let messages = flicksMessages(flick, media: media, text: text, peerId: peerId, threadId: threadIds[peerId], stars: stars[peerId], silent: silent)
                signals.append(enqueueMessages(account: target.account, peerId: peerId, messages: messages)
                |> take(1)
                |> map { _ -> Bool in
                    return true
                })
            }
            return combineLatest(signals)
            |> castError(ShareControllerError.self)
            |> map { _ -> ShareControllerExternalStatus in
                report(sentTo)
                return .done
            }
        }
        return .single(.preparing(false))
        |> then(send)
    }), showInChat: nil, externalShare: false))
    context.sharedContext.mainWindow?.present(controller, on: .root)
}

// MARK: opening

private var flicksFailedAt: Double?
private var flicksOpeningOutside = false

/// Opens the Flick with its likes and comments; when that is not possible soon, the fallback runs instead.
private func flicksOpen(context: AccountContext, id: String, navigationController: NavigationController, fallback: @escaping () -> Void) {
    if let failedAt = flicksFailedAt, CACurrentMediaTime() - failedAt < 60.0 {
        fallback()
        return
    }
    let over = FlicksBox<Bool>(false)
    let shown = navigationController.viewControllers.last
    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: { [weak navigationController, weak shown] in
        if !over.value {
            over.value = true
            flicksFailedAt = CACurrentMediaTime()
            if let navigationController, navigationController.viewControllers.last === shown {
                fallback()
            }
        }
    })
    FlicksController.get(context).loadFlick(id, completion: { [weak navigationController, weak shown] flick, error in
        if flick != nil {
            flicksFailedAt = nil
        }
        if over.value {
            return
        }
        over.value = true
        if let flick, flick.status == "ready", let navigationController {
            // the person went elsewhere meanwhile
            if navigationController.viewControllers.last === shown {
                navigationController.pushViewController(FlicksScreen(context: context, flicks: [flick], position: 0))
            }
        } else {
            if error == "network" {
                flicksFailedAt = CACurrentMediaTime()
            }
            fallback()
        }
    })
}

/// A tap on a Flick in a chat. False when this is no Flick, or it has to open as a normal video.
public func flicksOpenMessage(_ params: OpenChatMessageParams, fallback: @escaping () -> Void) -> Bool {
    if flicksOpeningOutside || FlicksController.server.isEmpty {
        return false
    }
    switch params.mode {
    case .timecode, .link:
        return false
    default:
        break
    }
    guard params.mediaSubject == nil, let navigationController = params.navigationController else {
        return false
    }
    for media in params.message.media {
        if let file = media as? TelegramMediaFile, let id = flicksId(file) {
            params.dismissInput()
            flicksOpen(context: params.context, id: id, navigationController: navigationController, fallback: {
                flicksOpeningOutside = true
                fallback()
                flicksOpeningOutside = false
            })
            return true
        }
    }
    return false
}

/// A link to a Flick opens in the app. False when it is none.
public func flicksOpenLink(_ link: String, context: AccountContext, navigationController: NavigationController?, dismissInput: @escaping () -> Void, fallback: @escaping () -> Void) -> Bool {
    guard !flicksOpeningOutside, let navigationController, let id = flicksId(link: link) else {
        return false
    }
    dismissInput()
    flicksOpen(context: context, id: id, navigationController: navigationController, fallback: {
        flicksOpeningOutside = true
        fallback()
        flicksOpeningOutside = false
    })
    return true
}

// MARK: the mark on the video in a chat

public final class FlicksMarkView: UIView {
    private let icon = UIImageView(image: FlicksIcon.play.image(size: 14.0))
    private let label = flicksLabel(12.0, .semibold)

    /// Shows, moves or removes the mark on a video of this size.
    public static func update(_ current: FlicksMarkView?, file: TelegramMediaFile?, in container: @autoclosure () -> UIView, size: CGSize) -> FlicksMarkView? {
        guard let file, flicksId(file) != nil, size.width >= 100.0, size.height >= 60.0 else {
            current?.removeFromSuperview()
            return nil
        }
        let view = container()
        let mark = current ?? FlicksMarkView(frame: CGRect(x: 0.0, y: 0.0, width: 66.0, height: 22.0))
        if mark.superview !== view {
            view.addSubview(mark)
        } else {
            view.bringSubviewToFront(mark)
        }
        mark.frame = CGRect(x: 8.0, y: size.height - 30.0, width: 66.0, height: 22.0)
        return mark
    }

    override public init(frame: CGRect) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
        self.backgroundColor = UIColor(white: 0.0, alpha: 0.5)
        self.layer.cornerRadius = 11.0
        self.icon.tintColor = flicksOrange
        self.icon.frame = CGRect(x: 7.0, y: 4.0, width: 14.0, height: 14.0)
        self.addSubview(self.icon)
        self.label.text = "Flicks"
        self.label.frame = CGRect(x: 24.0, y: 3.0, width: 40.0, height: 16.0)
        self.addSubview(self.label)
    }

    required public init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
