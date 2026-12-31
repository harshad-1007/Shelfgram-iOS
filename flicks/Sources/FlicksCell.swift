import Foundation
import UIKit
import AVFoundation
import AccountContext
import UIKitRuntimeUtils

protocol FlicksCellDelegate: AnyObject {
    func flickLike(_ cell: FlicksCell, on: Bool)
    func flickSave(_ cell: FlicksCell)
    func flickFollow(_ cell: FlicksCell)
    func flickAuthor(_ cell: FlicksCell)
    func flickComments(_ cell: FlicksCell)
    func flickShare(_ cell: FlicksCell)
    func flickGift(_ cell: FlicksCell)
    func flickMore(_ cell: FlicksCell, source: UIView)
    /// The card of a promoted product or an ad was tapped.
    func flickCard(_ cell: FlicksCell, picture: UIView?)
    func flickRemoveAds()
    func flickUserPaused(_ paused: Bool)
    func flickSeeking(_ seeking: Bool)
}

/// The thin line at the bottom: how far the video is; a drag moves through it.
final class FlicksSeekView: UIView {
    var seeking: ((Bool) -> Void)?
    var seeked: ((Double) -> Void)?
    var canSeek: (() -> Bool)?
    private(set) var isDragging = false
    private var progress: CGFloat = 0.0
    private let back = UIView()
    private let front = UIView()
    private let knob = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.back.backgroundColor = UIColor(white: 1.0, alpha: 0.25)
        self.front.backgroundColor = .white
        self.knob.backgroundColor = .white
        self.knob.layer.cornerRadius = 6.0
        self.knob.isHidden = true
        for view in [self.back, self.front, self.knob] {
            view.isUserInteractionEnabled = false
            self.addSubview(view)
        }
        let pan = UILongPressGestureRecognizer(target: self, action: #selector(self.dragged(_:)))
        pan.minimumPressDuration = 0.0
        self.addGestureRecognizer(pan)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setProgress(_ value: Double) {
        if !self.isDragging {
            self.progress = CGFloat(max(0.0, min(1.0, value)))
            self.update()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.update()
    }

    private func update() {
        let width = max(0.0, self.bounds.width - 28.0)
        let height: CGFloat = self.isDragging ? 5.0 : 2.0
        let y = self.bounds.height - 8.0 - height / 2.0
        self.back.frame = CGRect(x: 14.0, y: y, width: width, height: height)
        self.front.frame = CGRect(x: 14.0, y: y, width: width * self.progress, height: height)
        self.back.layer.cornerRadius = height / 2.0
        self.front.layer.cornerRadius = height / 2.0
        self.knob.frame = CGRect(x: 14.0 + width * self.progress - 6.0, y: self.bounds.height - 14.0, width: 12.0, height: 12.0)
        self.knob.isHidden = !self.isDragging
    }

    @objc private func dragged(_ recognizer: UILongPressGestureRecognizer) {
        switch recognizer.state {
        case .began:
            guard self.canSeek?() ?? false else {
                recognizer.isEnabled = false
                recognizer.isEnabled = true
                return
            }
            self.isDragging = true
            self.seeking?(true)
        case .changed:
            break
        default:
            if self.isDragging {
                if case .ended = recognizer.state {
                    self.seeked?(Double(self.progress))
                }
                self.isDragging = false
                self.seeking?(false)
                self.update()
            }
            return
        }
        if self.isDragging {
            self.progress = max(0.0, min(1.0, (recognizer.location(in: self).x - 14.0) / max(1.0, self.bounds.width - 28.0)))
            self.update()
        }
    }
}

/// One Flick over the whole page: video, buttons, author and caption.
final class FlicksCell: UICollectionViewCell, UIGestureRecognizerDelegate {
    weak var delegate: FlicksCellDelegate?
    private(set) var flick: Flick?
    private(set) var player: FlicksPlayer?
    private var isPlaying = false
    private var isFast = false
    private var isExpanded = false
    private var bottomInset: CGFloat = 0.0
    private var timer: Foundation.Timer?
    private var loadingTimer: Foundation.Timer?
    private var readyObservation: NSKeyValueObservation?

    private let video = FlicksVideoView()
    private let cover = FlicksImageView()
    private let shadeTop = CAGradientLayer()
    private let shadeBottom = CAGradientLayer()
    private let touch = UIView()
    private let pauseIcon = UIImageView(image: FlicksIcon.play.image(size: 72.0))
    private let heart = UIImageView(image: FlicksIcon.likeFilled.image(size: 110.0))
    private let loading = UIActivityIndicatorView(style: .large)
    private let error = FlicksButton.text("", size: 15.0)
    private let speed = flicksLabel(13.0, .semibold)
    private let info = UIView()
    private var avatar: FlicksAvatarView?
    private let name = flicksLabel(15.0, .semibold, shadow: true)
    private let follow = FlicksButton.text("", size: 13.0, background: UIColor(white: 1.0, alpha: 0.2))
    private let caption = flicksLabel(14.0, shadow: true)
    private let buttons = UIView()
    private let like = FlicksButton.icon(.like, size: 30.0, label: "Like")
    private let comment = FlicksButton.icon(.comment, size: 30.0, label: "Comments")
    private let share = FlicksButton.icon(.share, size: 30.0, label: "Share")
    private let gift = FlicksButton.icon(.gift, size: 30.0, label: "Send a Gift")
    private let save = FlicksButton.icon(.save, size: 30.0, label: "Save")
    private let more = FlicksButton.icon(.more, size: 30.0, label: "More")
    private let likeCount = flicksLabel(12.0, .semibold, shadow: true)
    private let commentCount = flicksLabel(12.0, .semibold, shadow: true)
    let seek = FlicksSeekView()
    private let promoted = flicksLabel(12.0, .semibold)
    private var ad: FlicksAdView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.contentView.backgroundColor = .black
        self.contentView.clipsToBounds = true
        self.video.playerLayer.videoGravity = .resizeAspectFill
        self.cover.contentMode = .scaleAspectFill
        self.cover.clipsToBounds = true
        self.contentView.addSubview(self.video)
        self.contentView.addSubview(self.cover)
        self.shadeTop.colors = [UIColor(white: 0.0, alpha: 0.4).cgColor, UIColor(white: 0.0, alpha: 0.0).cgColor]
        self.shadeBottom.colors = [UIColor(white: 0.0, alpha: 0.0).cgColor, UIColor(white: 0.0, alpha: 0.7).cgColor]
        self.contentView.layer.addSublayer(self.shadeTop)
        self.contentView.layer.addSublayer(self.shadeBottom)

        self.pauseIcon.tintColor = .white
        self.pauseIcon.alpha = 0.0
        self.contentView.addSubview(self.pauseIcon)
        self.loading.color = .white
        self.contentView.addSubview(self.loading)

        self.speed.text = "2x"
        self.speed.textAlignment = .center
        self.speed.backgroundColor = UIColor(white: 0.0, alpha: 0.5)
        self.speed.layer.cornerRadius = 14.0
        self.speed.clipsToBounds = true
        self.speed.alpha = 0.0
        self.contentView.addSubview(self.speed)

        self.contentView.addSubview(self.touch)
        let single = UITapGestureRecognizer(target: self, action: #selector(self.tapped))
        let double = UITapGestureRecognizer(target: self, action: #selector(self.doubleTapped(_:)))
        double.numberOfTapsRequired = 2
        single.require(toFail: double)
        let long = UILongPressGestureRecognizer(target: self, action: #selector(self.held(_:)))
        long.minimumPressDuration = 0.35
        self.touch.addGestureRecognizer(single)
        self.touch.addGestureRecognizer(double)
        self.touch.addGestureRecognizer(long)
        self.touch.isAccessibilityElement = true
        self.touch.accessibilityLabel = "Flick"

        self.error.titleLabel?.numberOfLines = 0
        self.error.titleLabel?.textAlignment = .center
        self.error.isHidden = true
        self.error.action = { [weak self] in
            self?.error.isHidden = true
            self?.player?.retry()
            if let self, self.isPlaying {
                self.player?.player.play()
            }
        }
        self.contentView.addSubview(self.error)

        self.heart.tintColor = flicksOrange
        self.heart.alpha = 0.0
        self.contentView.addSubview(self.heart)

        self.name.isUserInteractionEnabled = true
        self.name.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.authorTapped)))
        self.info.addSubview(self.name)
        self.follow.layer.cornerRadius = 15.0
        self.follow.action = { [weak self] in
            guard let self else {
                return
            }
            self.delegate?.flickFollow(self)
        }
        self.info.addSubview(self.follow)
        self.caption.numberOfLines = 2
        self.caption.isUserInteractionEnabled = true
        self.caption.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.captionTapped)))
        self.info.addSubview(self.caption)
        self.promoted.text = "Promoted"
        self.promoted.textAlignment = .center
        self.promoted.backgroundColor = UIColor(white: 1.0, alpha: 0.2)
        self.promoted.layer.cornerRadius = 11.0
        self.promoted.clipsToBounds = true
        self.info.addSubview(self.promoted)
        self.contentView.addSubview(self.info)

        for label in [self.likeCount, self.commentCount] {
            label.textAlignment = .center
            self.buttons.addSubview(label)
        }
        for button in [self.like, self.comment, self.share, self.gift, self.save, self.more] {
            button.addShadow()
            self.buttons.addSubview(button)
        }
        self.like.action = { [weak self] in
            guard let self, let flick = self.flick else {
                return
            }
            self.delegate?.flickLike(self, on: !flick.liked)
        }
        self.comment.action = { [weak self] in
            guard let self else {
                return
            }
            self.delegate?.flickComments(self)
        }
        self.share.action = { [weak self] in
            guard let self else {
                return
            }
            self.delegate?.flickShare(self)
        }
        self.gift.action = { [weak self] in
            guard let self else {
                return
            }
            self.delegate?.flickGift(self)
        }
        self.save.action = { [weak self] in
            guard let self else {
                return
            }
            self.delegate?.flickSave(self)
        }
        self.more.action = { [weak self] in
            guard let self else {
                return
            }
            self.delegate?.flickMore(self, source: self.more)
        }
        self.contentView.addSubview(self.buttons)

        self.seek.disablesInteractiveTransitionGestureRecognizer = true
        self.seek.canSeek = { [weak self] in
            return (self?.player?.duration ?? 0.0) > 0.0
        }
        self.seek.seeking = { [weak self] value in
            self?.delegate?.flickSeeking(value)
        }
        self.seek.seeked = { [weak self] value in
            self?.player?.seek(to: value)
        }
        self.contentView.addSubview(self.seek)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.timer?.invalidate()
        self.loadingTimer?.invalidate()
    }

    func bind(_ flick: Flick, context: AccountContext, bottomInset: CGFloat) {
        let other = self.flick?.id != flick.id
        self.flick = flick
        self.bottomInset = bottomInset
        if self.avatar == nil {
            let avatar = FlicksAvatarView(context: context, side: 36.0)
            avatar.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.authorTapped)))
            avatar.isAccessibilityElement = true
            avatar.accessibilityTraits = .button
            self.info.addSubview(avatar)
            self.avatar = avatar
        }
        if other {
            self.setPlayer(nil)
            self.isExpanded = false
            self.caption.numberOfLines = 2
            self.cover.set(FlicksController.url(flick.cover))
            self.seek.setProgress(0.0)
            self.pauseIcon.alpha = 0.0
        }
        self.avatar?.set(flick.user)
        self.avatar?.accessibilityLabel = flick.user.name
        flicksSetName(self.name, flick.user)
        self.caption.text = flick.caption
        self.promoted.isHidden = flick.ad == 0
        self.updateAd(flick)
        self.update()
    }

    /// A card covers the video and everything that belongs to it.
    private func updateAd(_ flick: Flick) {
        guard flick.isCard else {
            self.ad?.isHidden = true
            return
        }
        let ad: FlicksAdView
        if let current = self.ad {
            ad = current
        } else {
            ad = FlicksAdView(frame: self.contentView.bounds)
            ad.open = { [weak self] in
                if let self {
                    self.delegate?.flickCard(self, picture: self.ad?.picture)
                }
            }
            ad.removeAds = { [weak self] in
                self?.delegate?.flickRemoveAds()
            }
            self.contentView.addSubview(ad)
            self.ad = ad
        }
        ad.isHidden = false
        ad.bind(flick, bottomInset: self.bottomInset)
    }

    /// Likes, comments, saves and follows changed.
    func update() {
        guard let flick = self.flick else {
            return
        }
        self.follow.isHidden = flick.user.me
        self.gift.isHidden = flick.user.me
        self.follow.setTitle(flick.user.following ? "Following" : "Follow", for: .normal)
        self.like.setImage((flick.liked ? FlicksIcon.likeFilled : FlicksIcon.like).image(size: 30.0), for: .normal)
        self.like.tintColor = flick.liked ? flicksOrange : .white
        self.save.setImage((flick.saved ? FlicksIcon.saveFilled : FlicksIcon.save).image(size: 30.0), for: .normal)
        self.likeCount.text = flick.likes > 0 ? flicksNumber(flick.likes) : ""
        self.commentCount.text = flick.comments > 0 ? flicksNumber(flick.comments) : ""
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = self.contentView.bounds.size
        guard size.width > 0.0, size.height > 0.0 else {
            return
        }
        var videoSize = size
        if let flick = self.flick, flick.size.width > 0.0, flick.size.height > 0.0 {
            // an upright video fills the screen, its edges may be cut a little; any other is shown whole
            let fill = max(size.width / flick.size.width, size.height / flick.size.height)
            let fit = min(size.width / flick.size.width, size.height / flick.size.height)
            let scale = fill / fit <= 1.4 ? fill : fit
            videoSize = CGSize(width: flick.size.width * scale, height: flick.size.height * scale)
        }
        let videoFrame = CGRect(x: (size.width - videoSize.width) / 2.0, y: (size.height - videoSize.height) / 2.0, width: videoSize.width, height: videoSize.height)
        self.video.frame = videoFrame
        self.cover.frame = videoFrame
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.shadeTop.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: 130.0)
        self.shadeBottom.frame = CGRect(x: 0.0, y: size.height - 340.0, width: size.width, height: 340.0)
        CATransaction.commit()

        self.ad?.frame = CGRect(origin: CGPoint(), size: size)
        self.touch.frame = CGRect(origin: CGPoint(), size: size)
        let center = CGPoint(x: size.width / 2.0, y: size.height / 2.0)
        self.pauseIcon.bounds = CGRect(x: 0.0, y: 0.0, width: 72.0, height: 72.0)
        self.pauseIcon.center = center
        self.loading.center = center
        self.error.frame = CGRect(x: 32.0, y: center.y - 50.0, width: size.width - 64.0, height: 100.0)
        self.speed.frame = CGRect(x: center.x - 22.0, y: 110.0, width: 44.0, height: 28.0)
        self.seek.frame = CGRect(x: 0.0, y: size.height - self.bottomInset - 26.0, width: size.width, height: 26.0)

        let infoWidth = size.width - 14.0 - 76.0
        self.avatar?.frame = CGRect(x: 0.0, y: 0.0, width: 36.0, height: 36.0)
        let nameWidth = min(self.name.sizeThatFits(CGSize(width: 1000.0, height: 36.0)).width, max(60.0, infoWidth - 46.0 - 110.0))
        self.name.frame = CGRect(x: 46.0, y: 0.0, width: nameWidth, height: 36.0)
        let followWidth = self.follow.sizeThatFits(CGSize(width: 200.0, height: 30.0)).width + 24.0
        self.follow.frame = CGRect(x: 46.0 + nameWidth + 10.0, y: 3.0, width: followWidth, height: 30.0)
        let captionHeight = (self.caption.text ?? "").isEmpty ? 0.0 : ceil(self.caption.sizeThatFits(CGSize(width: infoWidth, height: 400.0)).height)
        self.caption.frame = CGRect(x: 0.0, y: 44.0, width: infoWidth, height: captionHeight)
        var infoHeight = captionHeight > 0.0 ? 44.0 + captionHeight : 36.0
        if !self.promoted.isHidden {
            self.promoted.frame = CGRect(x: 0.0, y: infoHeight + 8.0, width: 78.0, height: 22.0)
            infoHeight += 30.0
        }
        self.info.frame = CGRect(x: 14.0, y: size.height - self.bottomInset - 28.0 - infoHeight, width: infoWidth, height: infoHeight)

        var y: CGFloat = 0.0
        let rows: [(FlicksButton, UILabel?)] = [(self.like, self.likeCount), (self.comment, self.commentCount), (self.share, nil), (self.gift, nil), (self.save, nil), (self.more, nil)]
        for (button, label) in rows where !button.isHidden {
            button.bounds = CGRect(x: 0.0, y: 0.0, width: 52.0, height: 42.0)
            button.center = CGPoint(x: 30.0, y: y + 21.0)
            y += 42.0
            if let label {
                label.frame = CGRect(x: 0.0, y: y - 2.0, width: 60.0, height: 18.0)
            }
            if button !== self.more {
                y += 20.0
            }
        }
        self.buttons.frame = CGRect(x: size.width - 66.0, y: size.height - self.bottomInset - 24.0 - y, width: 60.0, height: y)
    }

    // MARK: video

    func setPlayer(_ player: FlicksPlayer?) {
        if self.player === player {
            return
        }
        self.player?.changed = nil
        self.player = player
        self.isPlaying = false
        self.readyObservation = nil
        self.timer?.invalidate()
        self.timer = nil
        self.cover.isHidden = false
        self.error.isHidden = true
        self.video.playerLayer.player = player?.player
        if let player {
            player.changed = { [weak self] in
                self?.playerChanged()
            }
            self.readyObservation = self.video.playerLayer.observe(\.isReadyForDisplay, options: [.initial], changeHandler: { [weak self] _, _ in
                DispatchQueue.main.async {
                    if let self, self.player != nil, self.video.playerLayer.isReadyForDisplay {
                        self.cover.isHidden = true
                    }
                }
            })
        }
        self.playerChanged()
    }

    private func playerChanged() {
        self.loadingTimer?.invalidate()
        self.loadingTimer = nil
        let failed = self.player?.isFailed ?? false
        if failed {
            self.error.setTitle(FlicksController.errorText("network") + "\nTry Again", for: .normal)
        }
        self.error.isHidden = !failed
        if self.isPlaying, !failed, let player = self.player, player.isWaiting {
            // a short wait needs no spinner
            self.loadingTimer = Foundation.Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false, block: { [weak self] _ in
                if let self, self.isPlaying, self.player?.isWaiting ?? false {
                    self.loading.startAnimating()
                }
            })
        } else {
            self.loading.stopAnimating()
        }
    }

    func setPlaying(_ play: Bool, byUser: Bool) {
        guard let player = self.player else {
            return
        }
        if !play {
            self.setFast(false)
        }
        self.isPlaying = play
        if play {
            if player.player.rate == 0.0 {
                player.player.play()
            }
        } else {
            player.player.pause()
        }
        let paused = !play && byUser
        UIView.animate(withDuration: 0.16, delay: 0.0, options: [.beginFromCurrentState], animations: {
            self.pauseIcon.alpha = paused ? 0.75 : 0.0
            self.pauseIcon.transform = paused ? .identity : CGAffineTransform(scaleX: 1.3, y: 1.3)
        }, completion: nil)
        self.timer?.invalidate()
        self.timer = nil
        if play {
            let timer = Foundation.Timer(timeInterval: 1.0 / 20.0, repeats: true, block: { [weak self] _ in
                guard let self, let player = self.player else {
                    return
                }
                let duration = player.duration
                self.seek.setProgress(duration > 0.0 ? player.position / duration : 0.0)
            })
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
        self.playerChanged()
    }

    private func setFast(_ fast: Bool) {
        if self.isFast == fast {
            return
        }
        self.isFast = fast
        if self.isPlaying {
            self.player?.player.rate = fast ? 2.0 : 1.0
        }
        UIView.animate(withDuration: 0.12, animations: {
            self.speed.alpha = fast ? 1.0 : 0.0
            self.info.alpha = fast ? 0.0 : 1.0
            self.buttons.alpha = fast ? 0.0 : 1.0
        })
    }

    // MARK: touches

    @objc private func tapped() {
        if self.player != nil {
            self.delegate?.flickUserPaused(self.isPlaying)
        }
    }

    @objc private func doubleTapped(_ recognizer: UITapGestureRecognizer) {
        guard let flick = self.flick else {
            return
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        self.popHeart(recognizer.location(in: self.contentView))
        if !flick.liked {
            self.delegate?.flickLike(self, on: true)
        }
    }

    @objc private func held(_ recognizer: UILongPressGestureRecognizer) {
        switch recognizer.state {
        case .began:
            if self.isPlaying {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                self.setFast(true)
            }
        case .ended, .cancelled, .failed:
            self.setFast(false)
        default:
            break
        }
    }

    @objc private func authorTapped() {
        self.delegate?.flickAuthor(self)
    }

    @objc private func captionTapped() {
        self.isExpanded = !self.isExpanded
        self.caption.numberOfLines = self.isExpanded ? 14 : 2
        self.setNeedsLayout()
    }

    private func popHeart(_ point: CGPoint) {
        self.heart.layer.removeAllAnimations()
        self.heart.transform = .identity
        self.heart.bounds = CGRect(x: 0.0, y: 0.0, width: 110.0, height: 110.0)
        self.heart.center = CGPoint(x: point.x, y: point.y - 20.0)
        let turn = CGAffineTransform(rotationAngle: CGFloat.random(in: -0.26 ... 0.26))
        self.heart.transform = turn.scaledBy(x: 0.3, y: 0.3)
        self.heart.alpha = 1.0
        UIView.animate(withDuration: 0.4, delay: 0.0, usingSpringWithDamping: 0.5, initialSpringVelocity: 0.0, options: [], animations: {
            self.heart.transform = turn
        }, completion: { finished in
            if !finished {
                return
            }
            UIView.animate(withDuration: 0.26, delay: 0.1, options: [], animations: {
                self.heart.alpha = 0.0
                self.heart.center.y -= 60.0
                self.heart.transform = turn.scaledBy(x: 1.25, y: 1.25)
            }, completion: nil)
        })
    }
}
