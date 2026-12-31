import Foundation
import UIKit
import AccountContext

/// The numbers of a person; nil where the server has not told them yet.
public struct FlicksProfileNumbers: Equatable {
    public let flicks: Int?
    public let followers: Int?
    public let following: Int?
    public let products: Int?
    /// The row about a seller: what it says, and the rating; nil for those who sell nothing.
    public let trust: String
    public let rating: String?
}

/// Flicks, followers and following side by side, for the profile page of Telegram.
public final class FlicksProfileStripView: UIView {
    public static let height: CGFloat = 66.0

    /// 0: Flicks, 1: followers, 2: following
    public var open: ((Int) -> Void)?

    private let userId: Int64
    private let flicksController: FlicksController
    private var numbers: [UILabel] = []
    private var titles: [UILabel] = []
    private var buttons: [FlicksButton] = []
    private var observer: NSObjectProtocol?

    public init(context: AccountContext, userId: Int64) {
        self.userId = userId
        self.flicksController = FlicksController.get(context)
        super.init(frame: CGRect())
        for (index, title) in ["Flicks", "Followers", "Following"].enumerated() {
            let button = FlicksButton(frame: CGRect())
            button.action = { [weak self] in
                self?.open?(index)
            }
            let number = flicksLabel(19.0, .semibold)
            number.textAlignment = .center
            let label = flicksLabel(13.0)
            label.textAlignment = .center
            label.text = title
            button.addSubview(number)
            button.addSubview(label)
            self.addSubview(button)
            self.numbers.append(number)
            self.titles.append(label)
            self.buttons.append(button)
        }
        self.observer = NotificationCenter.default.addObserver(forName: FlicksController.peopleChanged, object: self.flicksController, queue: .main, using: { [weak self] _ in
            self?.updateNumbers()
        })
        self.updateNumbers()
    }

    required public init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let observer = self.observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    private func updateNumbers() {
        let known = self.flicksController.profile(userId: self.userId)
        for (index, value) in [known?.flicks, known?.followers, known?.following].enumerated() {
            let text = value.flatMap { flicksNumber($0) } ?? "–"
            self.numbers[index].text = text
            self.buttons[index].accessibilityLabel = (self.titles[index].text ?? "") + ", " + text
        }
    }

    public func update(width: CGFloat, text: UIColor, gray: UIColor) {
        self.updateNumbers()
        let part = floor(width / 3.0)
        for index in 0 ..< self.buttons.count {
            self.numbers[index].textColor = text
            self.titles[index].textColor = gray
            self.buttons[index].bounds = CGRect(x: 0.0, y: 0.0, width: part, height: FlicksProfileStripView.height)
            self.buttons[index].center = CGPoint(x: part * (CGFloat(index) + 0.5), y: FlicksProfileStripView.height / 2.0)
            self.numbers[index].frame = CGRect(x: 0.0, y: 11.0, width: part, height: 24.0)
            self.titles[index].frame = CGRect(x: 0.0, y: 36.0, width: part, height: 18.0)
        }
    }
}

/// The orange square icons of Shelfgram's rows in Settings and in a profile.
public enum FlicksRowIcon {
    case flicks
    case saved
    case shop
    case stats
    case reviews
    case premium
    case seller

    public func image() -> UIImage {
        let icon: FlicksIcon
        switch self {
        case .flicks:
            icon = .flicks
        case .saved:
            icon = .save
        case .shop:
            icon = .bag
        case .stats:
            icon = .stats
        case .reviews:
            icon = .star
        case .premium:
            icon = .premium
        case .seller:
            icon = .promote
        }
        let size = CGSize(width: 30.0, height: 30.0)
        return UIGraphicsImageRenderer(size: size).image { _ in
            flicksOrange.setFill()
            UIBezierPath(roundedRect: CGRect(origin: CGPoint(), size: size), cornerRadius: 8.0).fill()
            icon.image(size: 22.0).withTintColor(.white, renderingMode: .alwaysOriginal).draw(in: CGRect(x: 4.0, y: 4.0, width: 22.0, height: 22.0))
        }.withRenderingMode(.alwaysOriginal)
    }
}
