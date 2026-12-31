import Foundation
import UIKit
import AVFoundation
import TelegramPresentationData

/// Orange, or the colour chosen with Shelfgram Premium.
let flicksOrange = shelfgramOrange(0xff5a1f)

/// The video of one Flick, ready to play and starting over at its end.
final class FlicksPlayer {
    let player = AVPlayer()
    var changed: (() -> Void)?

    private let url: URL?
    private var observations: [NSKeyValueObservation] = []
    private var endObserver: NSObjectProtocol?

    init(url: URL?) {
        self.url = url
        self.player.actionAtItemEnd = .none
        self.player.allowsExternalPlayback = false
        self.load()
    }

    deinit {
        if let endObserver = self.endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
    }

    private func load() {
        self.observations.removeAll()
        if let endObserver = self.endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
        guard let url = self.url else {
            return
        }
        let item = AVPlayerItem(url: url)
        item.preferredForwardBufferDuration = 8.0
        self.player.replaceCurrentItem(with: item)
        let notify: () -> Void = { [weak self] in
            DispatchQueue.main.async {
                self?.changed?()
            }
        }
        self.observations.append(item.observe(\.status, changeHandler: { _, _ in
            notify()
        }))
        self.observations.append(self.player.observe(\.timeControlStatus, changeHandler: { _, _ in
            notify()
        }))
        self.endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main, using: { [weak self] _ in
            self?.player.seek(to: .zero)
        })
    }

    var isFailed: Bool {
        return self.url == nil || self.player.currentItem?.status == .failed
    }

    var isWaiting: Bool {
        return self.player.timeControlStatus == .waitingToPlayAtSpecifiedRate
    }

    var duration: Double {
        let seconds = self.player.currentItem?.duration.seconds ?? 0.0
        return seconds.isFinite ? max(0.0, seconds) : 0.0
    }

    var position: Double {
        let seconds = self.player.currentTime().seconds
        return seconds.isFinite ? max(0.0, seconds) : 0.0
    }

    func retry() {
        self.load()
    }

    func rewind() {
        self.player.seek(to: .zero)
    }

    func seek(to fraction: Double) {
        self.player.seek(to: CMTime(seconds: self.duration * fraction, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func stop() {
        self.player.pause()
        self.changed = nil
        self.observations.removeAll()
        self.player.replaceCurrentItem(with: nil)
    }
}

final class FlicksVideoView: UIView {
    override class var layerClass: AnyClass {
        return AVPlayerLayer.self
    }

    var playerLayer: AVPlayerLayer {
        return self.layer as! AVPlayerLayer
    }
}

/// Loads small pictures: covers, and photos of people Telegram does not know here.
final class FlicksImages {
    private static let cache: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.countLimit = 200
        cache.totalCostLimit = 120 * 1024 * 1024
        return cache
    }()

    static func load(_ url: URL, completion: @escaping (UIImage?) -> Void) {
        if let image = self.cache.object(forKey: url as NSURL) {
            completion(image)
            return
        }
        URLSession.shared.dataTask(with: url, completionHandler: { data, response, _ in
            let loaded = (response as? HTTPURLResponse)?.statusCode == 200
            let image: UIImage? = loaded ? data.flatMap { UIImage(data: $0) }.flatMap { $0.preparingForDisplay() ?? $0 } : nil
            DispatchQueue.main.async {
                if let image {
                    FlicksImages.cache.setObject(image, forKey: url as NSURL, cost: Int(image.size.width * image.size.height * image.scale * image.scale * 4.0))
                }
                completion(image)
            }
        }).resume()
    }
}

final class FlicksImageView: UIImageView {
    private var url: URL?

    func set(_ url: URL?) {
        if self.url == url && self.image != nil {
            return
        }
        self.url = url
        self.image = nil
        guard let url else {
            return
        }
        FlicksImages.load(url, completion: { [weak self] image in
            if let self, self.url == url {
                self.image = image
            }
        })
    }
}
