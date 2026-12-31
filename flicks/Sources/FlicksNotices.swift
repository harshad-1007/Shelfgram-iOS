import Foundation
import UIKit
import Display
import AccountContext

/// Somebody liked, commented, followed or reviewed, or a request was answered.
final class FlickNotice {
    let id: Int64
    let kind: String
    let created: Int64
    let seen: Bool
    let flick: String
    let cover: String
    let text: String
    let stars: Int
    let user: FlickAuthor
    /// Only with the kind "order": the answer to a request.
    let order: ShelfOrder?

    init(_ json: [String: Any]) {
        self.id = flicksInteger(json["id"])
        self.kind = json["kind"] as? String ?? ""
        self.created = flicksInteger(json["created"])
        self.seen = flicksBoolean(json["seen"])
        self.flick = json["reel"] as? String ?? ""
        self.cover = json["cover"] as? String ?? ""
        self.text = json["text"] as? String ?? ""
        self.stars = Int(flicksInteger(json["stars"]))
        self.user = FlickAuthor(json["user"] as? [String: Any] ?? [:])
        self.order = (json["order"] as? [String: Any]).flatMap { ShelfOrder($0) }
    }

    /// Stands in front, in bold.
    var name: String {
        guard let order = self.order else {
            return self.user.name
        }
        return order.name + (order.isPromotion && !order.title.isEmpty ? " “\(order.line)”" : "")
    }

    /// What follows the name.
    var words: String {
        if let order = self.order {
            return order.status == "declined" ? ": your request was declined" : " is active until " + shelfDate(order.until)
        }
        switch self.kind {
        case "like":
            return " liked your Flick"
        case "comment":
            return " commented: " + self.text
        case "review":
            return " gave you \(self.stars) " + (self.stars == 1 ? "star" : "stars") + (self.text.isEmpty ? "" : ": " + self.text)
        default:
            return " started following you"
        }
    }
}

/// Who liked, commented, followed or reviewed. Opening it marks them as seen.
final class FlicksNoticesScreen: FlicksTableScreen {
    private var notices: [FlickNotice] = []
    private var opening = false

    init(context: AccountContext) {
        super.init(context: context, title: "Activity")
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var count: Int {
        return self.notices.count
    }

    override var emptyText: String {
        return "Likes, comments, new followers and reviews show up here."
    }

    override func setupPage() {
        self.table.register(FlicksNoticeCell.self, forCellReuseIdentifier: "notice")
        super.setupPage()
    }

    override func fetch(fromStart: Bool, completion: @escaping (Bool, Bool, String) -> Void) {
        self.flicksController.loadNotices(before: fromStart ? nil : self.notices.last?.id, completion: { [weak self] notices, more, error in
            if let self, let notices {
                self.notices = fromStart ? notices : self.notices + notices
                if fromStart, let first = notices.first {
                    self.flicksController.noticesSeen(first.id)
                }
            }
            completion(notices != nil, more, error)
        })
    }

    override func cell(_ index: Int) -> UITableViewCell {
        let notice = self.notices[index]
        let cell = self.table.dequeueReusableCell(withIdentifier: "notice", for: IndexPath(row: index, section: 0))
        (cell as? FlicksNoticeCell)?.bind(notice, context: self.context, colors: self.colors)
        return cell
    }

    override func open(row index: Int) {
        let notice = self.notices[index]
        if let order = notice.order {
            self.push(order.isPromotion ? ShelfOrdersScreen(context: self.context) : ShelfPlanScreen(context: self.context, seller: order.kind == "seller"))
            return
        }
        if notice.kind == "review" {
            self.push(ShopReviewsScreen(context: self.context, userId: self.flicksController.userId))
            return
        }
        if notice.flick.isEmpty {
            self.push(FlicksGridScreen(context: self.context, kind: .author(id: notice.user.id, name: notice.user.name)))
            return
        }
        if self.opening {
            return
        }
        self.opening = true
        self.flicksController.loadFlick(notice.flick, completion: { [weak self] flick, error in
            guard let self else {
                return
            }
            self.opening = false
            if let flick {
                self.push(FlicksScreen(context: self.context, flicks: [flick], position: 0))
            } else {
                self.toast(FlicksController.errorText(error))
            }
        })
    }
}

private final class FlicksNoticeCell: UITableViewCell {
    private var avatar: FlicksAvatarView?
    private let place = UIView()
    private let mark = UIImageView(image: FlicksIcon.promote.image(size: 24.0))
    private let words = flicksLabel(15.0)
    private let time = flicksLabel(13.0)
    private let cover = FlicksImageView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        self.words.numberOfLines = 3
        self.cover.contentMode = .scaleAspectFill
        self.cover.clipsToBounds = true
        self.cover.layer.cornerRadius = 8.0
        flicksFixSize(self.place, 44.0, 44.0)
        self.mark.frame = CGRect(x: 0.0, y: 0.0, width: 44.0, height: 44.0)
        self.mark.contentMode = .center
        self.mark.tintColor = .white
        self.mark.backgroundColor = flicksOrange
        self.mark.layer.cornerRadius = 22.0
        self.mark.clipsToBounds = true
        self.place.addSubview(self.mark)
        self.cover.translatesAutoresizingMaskIntoConstraints = false
        // gives way when the stack hides it
        let coverWidth = self.cover.widthAnchor.constraint(equalToConstant: 36.0)
        coverWidth.priority = UILayoutPriority(999.0)
        NSLayoutConstraint.activate([coverWidth, self.cover.heightAnchor.constraint(equalToConstant: 50.0)])
        let texts = flicksStack(.vertical, spacing: 2.0, alignment: .leading, [self.words, self.time])
        flicksFill(self, flicksStack(.horizontal, spacing: 12.0, alignment: .center, [self.place, texts, self.cover]), insets: UIEdgeInsets(top: 9.0, left: 14.0, bottom: 9.0, right: 14.0))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func bind(_ notice: FlickNotice, context: AccountContext, colors: FlicksColors) {
        if self.avatar == nil {
            let avatar = FlicksAvatarView(context: context, side: 44.0)
            avatar.isUserInteractionEnabled = false
            self.place.addSubview(avatar)
            self.avatar = avatar
        }
        self.mark.isHidden = notice.order == nil
        self.avatar?.isHidden = notice.order != nil
        if notice.order == nil {
            self.avatar?.set(notice.user)
        }
        let text = NSMutableAttributedString(string: notice.name, attributes: [.font: UIFont.systemFont(ofSize: 15.0, weight: .semibold), .foregroundColor: colors.text])
        text.append(NSAttributedString(string: notice.words, attributes: [.font: UIFont.systemFont(ofSize: 15.0), .foregroundColor: colors.text]))
        self.words.attributedText = text
        self.time.text = flicksAge(notice.created)
        self.time.textColor = colors.gray
        let cover = notice.order?.cover ?? notice.cover
        self.cover.isHidden = cover.isEmpty
        self.cover.set(cover.isEmpty ? nil : FlicksController.url(cover))
        self.backgroundColor = notice.seen ? .clear : flicksOrange.withAlphaComponent(0.1)
    }
}
