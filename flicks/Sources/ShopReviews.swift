import Foundation
import UIKit
import Display
import AccountContext

final class ShopReview {
    let id: Int64
    let stars: Int
    let text: String
    let created: Int64
    let user: FlickAuthor

    init(_ json: [String: Any]) {
        self.id = flicksInteger(json["id"])
        self.stars = Int(flicksInteger(json["stars"]))
        self.text = json["text"] as? String ?? ""
        self.created = flicksInteger(json["created"])
        self.user = FlickAuthor(json["user"] as? [String: Any] ?? [:])
    }
}

/// What is said about a seller.
final class ShopReviews {
    let rating: Double
    let count: Int
    /// How many gave 1, 2, 3, 4 and 5 stars.
    let stars: [Int]
    let canReview: Bool
    let mine: ShopReview?
    let list: [ShopReview]
    let more: Bool

    init(_ json: [String: Any]) {
        self.rating = (json["rating"] as? NSNumber)?.doubleValue ?? 0.0
        self.count = Int(flicksInteger(json["reviews"]))
        let stars = (json["stars"] as? [Any] ?? []).map { Int(flicksInteger($0)) }
        self.stars = stars.count == 5 ? stars : [0, 0, 0, 0, 0]
        self.canReview = flicksBoolean(json["can_review"])
        self.mine = (json["mine"] as? [String: Any]).flatMap { ShopReview($0) }
        self.list = (json["list"] as? [[String: Any]] ?? []).map { ShopReview($0) }
        self.more = flicksBoolean(json["more"])
    }
}

/// Five stars: they show a rating, or let the person give one.
final class ShopStarsView: UIView {
    private static let gap: CGFloat = 3.0
    private let side: CGFloat
    private let off: [UIImageView]
    private let on: [UIImageView]
    private let filled = UIView()

    var value: Double = 0.0 {
        didSet {
            self.accessibilityLabel = "\(self.value) of 5 stars"
            self.setNeedsLayout()
        }
    }

    init(side: CGFloat, empty: UIColor, pick: Bool = false) {
        self.side = side
        let image = FlicksIcon.star.image(size: side)
        self.off = (0 ..< 5).map { _ in UIImageView(image: image) }
        self.on = (0 ..< 5).map { _ in UIImageView(image: image) }
        super.init(frame: CGRect())
        self.isAccessibilityElement = true
        for star in self.off {
            star.tintColor = empty
            self.addSubview(star)
        }
        self.filled.clipsToBounds = true
        self.filled.isUserInteractionEnabled = false
        for star in self.on {
            star.tintColor = flicksOrange
            self.filled.addSubview(star)
        }
        self.addSubview(self.filled)
        flicksFixSize(self, side * 5.0 + ShopStarsView.gap * 4.0, side)
        self.isUserInteractionEnabled = pick
        if pick {
            self.accessibilityTraits = .adjustable
            self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.picked(_:))))
            self.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(self.picked(_:))))
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func accessibilityIncrement() {
        self.value = min(5.0, self.value + 1.0)
    }

    override func accessibilityDecrement() {
        self.value = max(1.0, self.value - 1.0)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let step = self.side + ShopStarsView.gap
        for index in 0 ..< 5 {
            let frame = CGRect(x: step * CGFloat(index), y: 0.0, width: self.side, height: self.side)
            self.off[index].frame = frame
            self.on[index].frame = frame
        }
        let whole = floor(self.value)
        self.filled.frame = CGRect(x: 0.0, y: 0.0, width: step * CGFloat(whole) + self.side * CGFloat(self.value - whole), height: self.side)
    }

    @objc private func picked(_ recognizer: UIGestureRecognizer) {
        let index = Int(recognizer.location(in: self).x / (self.side + ShopStarsView.gap)) + 1
        let value = Double(max(1, min(5, index)))
        if value != self.value {
            self.value = value
            UISelectionFeedbackGenerator().selectionChanged()
        }
    }
}

/// What people say about a seller, and one's own word.
final class ShopReviewsScreen: FlicksTableScreen {
    private let userId: Int64
    private var about: ShopReviews?
    private var reviews: [ShopReview] = []
    private let head: ShopReviewsHeader

    init(context: AccountContext, userId: Int64) {
        self.userId = userId
        self.head = ShopReviewsHeader(colors: FlicksColors(context))
        super.init(context: context, title: "Reviews")
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var count: Int {
        return self.reviews.count
    }

    override var emptyText: String {
        return "No reviews yet"
    }

    override var header: UIView? {
        return self.head
    }

    override func headerHeight(_ width: CGFloat) -> CGFloat {
        return self.head.height(width)
    }

    override func setupPage() {
        self.table.register(ShopReviewCell.self, forCellReuseIdentifier: "review")
        self.head.write.action = { [weak self] in
            self?.write()
        }
        super.setupPage()
    }

    override func fetch(fromStart: Bool, completion: @escaping (Bool, Bool, String) -> Void) {
        // one's own review stands first, the server leaves it out of the list
        let last = self.reviews.last
        let before = fromStart || last === self.about?.mine ? nil : last?.id
        self.flicksController.loadReviews(self.userId, before: before, completion: { [weak self] about, error in
            guard let self, let about else {
                completion(false, false, error)
                return
            }
            if fromStart {
                self.about = about
                self.reviews = (about.mine.flatMap { [$0] } ?? []) + about.list
                self.head.set(about)
            } else {
                self.reviews.append(contentsOf: about.list)
            }
            completion(true, about.more, "")
        })
    }

    override func cell(_ index: Int) -> UITableViewCell {
        let cell = self.table.dequeueReusableCell(withIdentifier: "review", for: IndexPath(row: index, section: 0))
        (cell as? ShopReviewCell)?.bind(self.reviews[index], context: self.context, colors: self.colors)
        return cell
    }

    override func open(row index: Int) {
        let review = self.reviews[index]
        let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        if review.user.me {
            sheet.addAction(UIAlertAction(title: "Edit your review", style: .default, handler: { [weak self] _ in
                self?.write()
            }))
            sheet.addAction(UIAlertAction(title: "Delete your review", style: .destructive, handler: { [weak self] _ in
                self?.remove()
            }))
        } else {
            sheet.addAction(UIAlertAction(title: "Open profile", style: .default, handler: { [weak self] _ in
                if let self {
                    self.push(FlicksGridScreen(context: self.context, kind: .author(id: review.user.id, name: review.user.name)))
                }
            }))
            sheet.addAction(UIAlertAction(title: "Report review", style: .destructive, handler: { [weak self] _ in
                self?.report(review)
            }))
        }
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
        self.show(sheet, from: index)
    }

    private func show(_ controller: UIViewController, from index: Int?) {
        if let index, let cell = self.table.cellForRow(at: IndexPath(row: index, section: 0)) {
            controller.popoverPresentationController?.sourceView = cell
        }
        self.view.window?.rootViewController?.present(controller, animated: true, completion: nil)
    }

    private func remove() {
        self.flicksController.review(self.userId, stars: nil, text: "", completion: { [weak self] error in
            if let error {
                self?.toast(FlicksController.errorText(error))
            } else {
                self?.load(fromStart: true)
            }
        })
    }

    private func report(_ review: ShopReview) {
        let sheet = UIAlertController(title: "Report review", message: nil, preferredStyle: .actionSheet)
        for reason in ["Not a real buyer", "Spam", "Insults or hate", "Something else"] {
            sheet.addAction(UIAlertAction(title: reason, style: .default, handler: { [weak self] _ in
                self?.flicksController.request("POST", "/v1/reviews/\(review.id)/report", ["reason": reason], completion: { json, error in
                    guard let self else {
                        return
                    }
                    if json == nil {
                        self.toast(FlicksController.errorText(error ?? ""))
                        return
                    }
                    self.reviews.removeAll(where: { $0 === review })
                    self.rowsChanged()
                    self.toast("Thank you. We will look at it.")
                })
            }))
        }
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
        self.show(sheet, from: self.reviews.firstIndex(where: { $0 === review }))
    }

    private func write() {
        guard let about = self.about, about.canReview || about.mine != nil else {
            return
        }
        let editor = ShopReviewEditor(review: about.mine, send: { [weak self] stars, text, completion in
            guard let self else {
                completion(nil)
                return
            }
            self.flicksController.review(self.userId, stars: stars, text: text, completion: { [weak self] error in
                completion(error)
                if error == nil {
                    self?.load(fromStart: true)
                    self?.toast("Thank you for your review")
                }
            })
        })
        let navigation = UINavigationController(rootViewController: editor)
        navigation.overrideUserInterfaceStyle = self.colors.style
        navigation.view.tintColor = flicksOrange
        self.show(navigation, from: nil)
    }
}

private final class ShopReviewsHeader: UIView {
    let write = FlicksButton.text("Write a review", size: 15.0, background: flicksOrange)
    private let average: UILabel
    private let number: UILabel
    private let note: UILabel
    private let stars: ShopStarsView
    private var rows: [(UILabel, UIView, UIView, UILabel)] = []
    private var about: ShopReviews?

    init(colors: FlicksColors) {
        self.average = flicksLabel(46.0, .bold, color: colors.text)
        self.number = flicksLabel(13.0, color: colors.gray)
        self.note = flicksLabel(13.0, color: colors.gray)
        self.stars = ShopStarsView(side: 16.0, empty: colors.field)
        super.init(frame: CGRect())
        self.average.text = "–"
        self.average.textAlignment = .center
        self.number.textAlignment = .center
        self.note.numberOfLines = 0
        self.note.text = "Shelfgram takes no payments, so reviews can also come from people who did not buy."
        self.write.layer.cornerRadius = 22.0
        self.write.isHidden = true
        for view in [self.average, self.number, self.note, self.write, self.stars] as [UIView] {
            self.addSubview(view)
        }
        // the stars have a size of their own, so they get their place the same way
        NSLayoutConstraint.activate([
            self.stars.centerXAnchor.constraint(equalTo: self.leadingAnchor, constant: 70.0),
            self.stars.centerYAnchor.constraint(equalTo: self.topAnchor, constant: 74.0)
        ])
        for index in 0 ..< 5 {
            let name = flicksLabel(12.0, color: colors.gray)
            name.text = "\(5 - index)"
            let back = UIView()
            back.backgroundColor = colors.field
            back.layer.cornerRadius = 3.0
            let bar = UIView()
            bar.backgroundColor = flicksOrange
            bar.layer.cornerRadius = 3.0
            let count = flicksLabel(12.0, color: colors.gray)
            for view in [name, back, bar, count] as [UIView] {
                self.addSubview(view)
            }
            self.rows.append((name, back, bar, count))
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func set(_ about: ShopReviews) {
        self.about = about
        self.average.text = about.count == 0 ? "–" : "\(about.rating)"
        self.stars.value = about.rating
        self.number.text = about.count == 1 ? "1 review" : "\(flicksNumber(about.count)) reviews"
        self.write.isHidden = !about.canReview && about.mine == nil
        self.write.setTitle(about.mine == nil ? "Write a review" : "Edit your review", for: .normal)
        self.setNeedsLayout()
    }

    private func noteHeight(_ width: CGFloat) -> CGFloat {
        return ceil(self.note.sizeThatFits(CGSize(width: max(1.0, width - 40.0), height: 200.0)).height)
    }

    func height(_ width: CGFloat) -> CGFloat {
        return 126.0 + (self.write.isHidden ? 0.0 : 56.0) + self.noteHeight(width) + 12.0
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = self.bounds.width
        if width <= 40.0 {
            return
        }
        self.average.frame = CGRect(x: 20.0, y: 10.0, width: 100.0, height: 52.0)
        self.number.frame = CGRect(x: 20.0, y: 86.0, width: 100.0, height: 18.0)
        let left: CGFloat = 160.0
        let room = max(1.0, width - left - 54.0)
        for (index, row) in self.rows.enumerated() {
            let y = 12.0 + 19.0 * CGFloat(index)
            let count = self.about?.stars[4 - index] ?? 0
            row.0.frame = CGRect(x: left - 16.0, y: y, width: 14.0, height: 16.0)
            row.1.frame = CGRect(x: left, y: y + 5.0, width: room, height: 6.0)
            row.2.frame = CGRect(x: left, y: y + 5.0, width: max(6.0, room * CGFloat(count) / CGFloat(max(1, self.about?.count ?? 1))), height: 6.0)
            row.2.isHidden = count == 0
            row.3.frame = CGRect(x: left + room + 8.0, y: y, width: 40.0, height: 16.0)
            row.3.text = flicksNumber(count)
        }
        self.write.bounds = CGRect(x: 0.0, y: 0.0, width: width - 40.0, height: 44.0)
        self.write.center = CGPoint(x: width / 2.0, y: 118.0 + 22.0)
        self.note.frame = CGRect(x: 20.0, y: 118.0 + (self.write.isHidden ? 0.0 : 56.0), width: width - 40.0, height: self.noteHeight(width))
    }
}

private final class ShopReviewCell: UITableViewCell {
    private var avatar: FlicksAvatarView?
    private let place = UIView()
    private let name = flicksLabel(15.0, .semibold)
    private let time = flicksLabel(13.0)
    private let words = flicksLabel(15.0)
    private let stars = ShopStarsView(side: 14.0, empty: UIColor(white: 0.5, alpha: 0.35))

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        self.backgroundColor = .clear
        self.words.numberOfLines = 0
        flicksFixSize(self.place, 40.0, 40.0)
        let line = flicksStack(.horizontal, spacing: 10.0, alignment: .center, [self.stars, self.time])
        let texts = flicksStack(.vertical, spacing: 4.0, alignment: .leading, [self.name, line, self.words])
        flicksFill(self, flicksStack(.horizontal, spacing: 12.0, alignment: .top, [self.place, texts]), insets: UIEdgeInsets(top: 12.0, left: 16.0, bottom: 12.0, right: 16.0))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func bind(_ review: ShopReview, context: AccountContext, colors: FlicksColors) {
        if self.avatar == nil {
            let avatar = FlicksAvatarView(context: context, side: 40.0)
            avatar.isUserInteractionEnabled = false
            self.place.addSubview(avatar)
            self.avatar = avatar
        }
        self.avatar?.set(review.user)
        self.name.textColor = colors.text
        if review.user.me {
            self.name.text = "Your review"
            self.name.accessibilityLabel = nil
        } else {
            flicksSetName(self.name, review.user)
        }
        self.stars.value = Double(review.stars)
        self.time.text = flicksAge(review.created)
        self.time.textColor = colors.gray
        self.words.text = review.text
        self.words.textColor = colors.text
        self.words.isHidden = review.text.isEmpty
    }
}

/// The page to give stars and say something.
private final class ShopReviewEditor: UIViewController, UITextViewDelegate {
    private let review: ShopReview?
    private let send: (Int, String, @escaping (String?) -> Void) -> Void
    private let stars = ShopStarsView(side: 40.0, empty: .systemGray4, pick: true)
    private let words = UITextView()
    private let placeholder = flicksLabel(17.0, color: .placeholderText)
    private let message = flicksLabel(14.0, color: .systemRed)

    init(review: ShopReview?, send: @escaping (Int, String, @escaping (String?) -> Void) -> Void) {
        self.review = review
        self.send = send
        super.init(nibName: nil, bundle: nil)
        self.title = review == nil ? "Write a review" : "Edit your review"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .systemGroupedBackground
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(self.cancelPressed))
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Post", style: .done, target: self, action: #selector(self.postPressed))
        self.stars.value = Double(self.review?.stars ?? 5)
        self.words.text = self.review?.text
        self.words.font = UIFont.systemFont(ofSize: 17.0)
        self.words.backgroundColor = .secondarySystemGroupedBackground
        self.words.layer.cornerRadius = 14.0
        self.words.textContainerInset = UIEdgeInsets(top: 13.0, left: 9.0, bottom: 13.0, right: 9.0)
        self.words.delegate = self
        self.placeholder.text = "How was it? (optional)"
        self.placeholder.isUserInteractionEnabled = false
        self.placeholder.isHidden = !self.words.text.isEmpty
        self.message.numberOfLines = 0
        self.message.textAlignment = .center
        for view in [self.stars, self.words, self.placeholder, self.message] as [UIView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            self.view.addSubview(view)
        }
        let safe = self.view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            self.stars.topAnchor.constraint(equalTo: safe.topAnchor, constant: 24.0),
            self.stars.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            self.words.topAnchor.constraint(equalTo: self.stars.bottomAnchor, constant: 24.0),
            self.words.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 16.0),
            self.words.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -16.0),
            self.words.heightAnchor.constraint(equalToConstant: 150.0),
            self.placeholder.topAnchor.constraint(equalTo: self.words.topAnchor, constant: 13.0),
            self.placeholder.leadingAnchor.constraint(equalTo: self.words.leadingAnchor, constant: 14.0),
            self.message.topAnchor.constraint(equalTo: self.words.bottomAnchor, constant: 12.0),
            self.message.leadingAnchor.constraint(equalTo: self.words.leadingAnchor),
            self.message.trailingAnchor.constraint(equalTo: self.words.trailingAnchor)
        ])
    }

    func textViewDidChange(_ textView: UITextView) {
        self.placeholder.isHidden = !textView.text.isEmpty
        if textView.markedTextRange == nil && textView.text.count > 1000 {
            textView.text = String(textView.text.prefix(1000))
        }
        self.isModalInPresentation = true
    }

    @objc private func cancelPressed() {
        self.view.endEditing(true)
        self.dismiss(animated: true, completion: nil)
    }

    @objc private func postPressed() {
        self.view.endEditing(true)
        self.message.text = nil
        self.navigationItem.rightBarButtonItem?.isEnabled = false
        self.send(Int(self.stars.value), self.words.text.trimmingCharacters(in: .whitespacesAndNewlines), { [weak self] error in
            guard let self else {
                return
            }
            self.navigationItem.rightBarButtonItem?.isEnabled = true
            if let error {
                self.message.text = FlicksController.errorText(error)
            } else {
                self.dismiss(animated: true, completion: nil)
            }
        })
    }
}
