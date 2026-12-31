import Foundation
import UIKit
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import AvatarNode

/// Colours of the plain pages (profile, people, saved), after the app's theme.
struct FlicksColors {
    let background: UIColor
    let text: UIColor
    let gray: UIColor
    let field: UIColor
    let style: UIUserInterfaceStyle

    init(_ context: AccountContext) {
        let theme = context.sharedContext.currentPresentationData.with({ $0 }).theme
        let dark = theme.overallDarkAppearance
        self.background = theme.list.plainBackgroundColor
        self.text = theme.list.itemPrimaryTextColor
        self.gray = theme.list.itemSecondaryTextColor
        self.field = dark ? UIColor(white: 1.0, alpha: 0.12) : UIColor(white: 0.0, alpha: 0.07)
        self.style = dark ? .dark : .light
    }
}

func flicksLabel(_ size: CGFloat, _ weight: UIFont.Weight = .regular, color: UIColor = .white, shadow: Bool = false) -> UILabel {
    let label = UILabel()
    label.font = UIFont.systemFont(ofSize: size, weight: weight)
    label.textColor = color
    if shadow {
        label.layer.shadowColor = UIColor.black.cgColor
        label.layer.shadowOpacity = 0.4
        label.layer.shadowRadius = 2.0
        label.layer.shadowOffset = CGSize(width: 0.0, height: 0.6)
    }
    return label
}

/// Puts a name into a label, with our orange badge behind it for sellers who were checked.
/// Telegram's own blue one stays Telegram's.
func flicksSetName(_ label: UILabel, _ author: FlickAuthor, suffix: String = "", name: String? = nil) {
    let name = name ?? author.name
    guard author.verified, let font = label.font else {
        label.text = name + suffix
        label.accessibilityLabel = nil
        return
    }
    let side = ceil(font.pointSize * 1.05)
    let attachment = NSTextAttachment()
    attachment.image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { _ in
        let rect = CGRect(x: 0.0, y: 0.0, width: side, height: side)
        FlicksIcon.seal.image(size: side).withTintColor(flicksOrange, renderingMode: .alwaysOriginal).draw(in: rect)
        FlicksIcon.check.image(size: side).withTintColor(.white, renderingMode: .alwaysOriginal).draw(in: rect)
    }
    attachment.bounds = CGRect(x: 0.0, y: (font.capHeight - side) / 2.0, width: side, height: side)
    let color: UIColor = label.textColor
    let text = NSMutableAttributedString(string: name + " ")
    text.append(NSAttributedString(attachment: attachment))
    text.append(NSAttributedString(string: suffix))
    text.addAttributes([.font: font, .foregroundColor: color], range: NSRange(location: 0, length: text.length))
    label.attributedText = text
    label.accessibilityLabel = name + ", verified" + suffix
}

/// A button that runs a closure and shrinks a little while it is pressed.
final class FlicksButton: UIButton {
    var action: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.addTarget(self, action: #selector(self.pressed), for: .touchUpInside)
        self.adjustsImageWhenHighlighted = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    static func icon(_ icon: FlicksIcon, size: CGFloat, label: String, color: UIColor = .white) -> FlicksButton {
        let button = FlicksButton(frame: CGRect())
        button.setImage(icon.image(size: size), for: .normal)
        button.tintColor = color
        button.accessibilityLabel = label
        return button
    }

    static func text(_ text: String, size: CGFloat, color: UIColor = .white, background: UIColor? = nil) -> FlicksButton {
        let button = FlicksButton(frame: CGRect())
        button.setTitle(text, for: .normal)
        button.setTitleColor(color, for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: size, weight: .semibold)
        button.backgroundColor = background
        return button
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted != oldValue {
                let pressed = self.isHighlighted
                UIView.animate(withDuration: 0.15, delay: 0.0, options: [.allowUserInteraction, .beginFromCurrentState], animations: {
                    self.transform = pressed ? CGAffineTransform(scaleX: 0.88, y: 0.88) : .identity
                }, completion: nil)
            }
        }
    }

    func addShadow() {
        self.layer.shadowColor = UIColor.black.cgColor
        self.layer.shadowOpacity = 0.35
        self.layer.shadowRadius = 1.5
        self.layer.shadowOffset = CGSize(width: 0.0, height: 0.5)
    }

    @objc private func pressed() {
        self.action?()
    }
}

/// The photo Telegram has for this person, otherwise the one the server knows, otherwise a letter.
final class FlicksAvatarView: UIView {
    private let context: AccountContext
    private let side: CGFloat
    private let letter = flicksLabel(16.0, .semibold)
    private let picture = FlicksImageView()
    private var node: AvatarNode?
    private var shownId: Int64?
    private let disposable = MetaDisposable()

    init(context: AccountContext, side: CGFloat) {
        self.context = context
        self.side = side
        super.init(frame: CGRect(x: 0.0, y: 0.0, width: side, height: side))
        self.clipsToBounds = true
        self.layer.cornerRadius = side / 2.0
        self.backgroundColor = UIColor(white: 0.35, alpha: 1.0)
        self.letter.font = UIFont.systemFont(ofSize: side * 0.42, weight: .semibold)
        self.letter.textAlignment = .center
        self.letter.frame = self.bounds
        self.addSubview(self.letter)
        self.picture.contentMode = .scaleAspectFill
        self.picture.frame = self.bounds
        self.addSubview(self.picture)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.disposable.dispose()
    }

    override var intrinsicContentSize: CGSize {
        return CGSize(width: self.side, height: self.side)
    }

    func set(_ author: FlickAuthor) {
        if self.shownId == author.id {
            return
        }
        self.shownId = author.id
        self.letter.text = String(author.name.prefix(1)).uppercased()
        self.picture.set(author.photo.isEmpty ? nil : URL(string: author.photo))
        self.node?.view.isHidden = true
        let peerId = EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: EnginePeer.Id.Id._internalFromInt64Value(author.id))
        self.disposable.set((self.context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
        |> deliverOnMainQueue).start(next: { [weak self] peer in
            guard let self, let peer else {
                return
            }
            let node: AvatarNode
            if let current = self.node {
                node = current
            } else {
                node = AvatarNode(font: avatarPlaceholderFont(size: self.side * 0.42))
                node.isUserInteractionEnabled = false
                node.frame = self.bounds
                self.node = node
                self.addSubview(node.view)
            }
            node.view.isHidden = false
            node.setPeer(context: self.context, theme: self.context.sharedContext.currentPresentationData.with({ $0 }).theme, peer: peer, displayDimensions: CGSize(width: self.side, height: self.side))
        }))
    }
}

/// A short text over the page that goes away by itself.
func flicksToast(_ text: String, in view: UIView, bottom: CGFloat) {
    let label = flicksLabel(15.0, .medium)
    label.numberOfLines = 0
    label.text = text
    let size = label.sizeThatFits(CGSize(width: min(420.0, view.bounds.width - 72.0), height: 200.0))
    let box = UIView(frame: CGRect(x: floor((view.bounds.width - size.width - 32.0) / 2.0), y: view.bounds.height - bottom - size.height - 40.0, width: size.width + 32.0, height: size.height + 24.0))
    box.backgroundColor = UIColor(white: 0.13, alpha: 0.94)
    box.layer.cornerRadius = 16.0
    box.isUserInteractionEnabled = false
    label.frame = CGRect(x: 16.0, y: 12.0, width: size.width, height: size.height)
    box.addSubview(label)
    box.alpha = 0.0
    view.addSubview(box)
    UIAccessibility.post(notification: .announcement, argument: text)
    UIView.animate(withDuration: 0.2, animations: {
        box.alpha = 1.0
    }, completion: { _ in
        UIView.animate(withDuration: 0.25, delay: 2.4, options: [], animations: {
            box.alpha = 0.0
        }, completion: { _ in
            box.removeFromSuperview()
        })
    })
}

func flicksConfirm(title: String, text: String, button: String, action: @escaping () -> Void) -> UIAlertController {
    let alert = UIAlertController(title: title, message: text, preferredStyle: .alert)
    alert.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
    alert.addAction(UIAlertAction(title: button, style: .destructive, handler: { _ in
        action()
    }))
    return alert
}
