import Foundation
import UIKit
import AccountContext

/// The comments of a Flick in a sheet over it.
func flicksCommentsController(context: AccountContext, flick: Flick, changed: @escaping () -> Void, openAuthor: @escaping (FlickAuthor) -> Void) -> UIViewController {
    let comments = FlicksCommentsController(context: context, flick: flick, changed: changed, openAuthor: openAuthor)
    let navigation = UINavigationController(rootViewController: comments)
    navigation.overrideUserInterfaceStyle = FlicksColors(context).style
    navigation.view.tintColor = flicksOrange
    if let sheet = navigation.sheetPresentationController {
        sheet.detents = [.medium(), .large()]
        sheet.prefersGrabberVisible = true
        sheet.prefersScrollingExpandsWhenScrolledToEdge = false
    }
    return navigation
}

func flicksAge(_ created: Int64) -> String {
    let seconds = max(0, Int64(Date().timeIntervalSince1970) - created)
    if seconds < 60 {
        return "now"
    } else if seconds < 3600 {
        return "\(seconds / 60)m"
    } else if seconds < 86400 {
        return "\(seconds / 3600)h"
    } else if seconds < 7 * 86400 {
        return "\(seconds / 86400)d"
    }
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .none
    return formatter.string(from: Date(timeIntervalSince1970: Double(created)))
}

private final class FlicksCommentCell: UITableViewCell {
    private var avatar: FlicksAvatarView?
    private let name = flicksLabel(13.0, .semibold)
    private let comment = flicksLabel(15.0)
    private var openAuthor: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        self.backgroundColor = .clear
        self.selectionStyle = .none
        self.comment.numberOfLines = 0
        self.contentView.addSubview(self.name)
        self.contentView.addSubview(self.comment)
        self.name.isUserInteractionEnabled = true
        self.name.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.authorTapped)))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func bind(_ comment: FlickComment, context: AccountContext, colors: FlicksColors, openAuthor: @escaping () -> Void) {
        if self.avatar == nil {
            let avatar = FlicksAvatarView(context: context, side: 34.0)
            avatar.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.authorTapped)))
            self.contentView.addSubview(avatar)
            self.avatar = avatar
        }
        self.avatar?.set(comment.user)
        self.name.textColor = colors.gray
        flicksSetName(self.name, comment.user, suffix: "  ·  " + flicksAge(comment.created))
        self.comment.text = comment.text
        self.comment.textColor = colors.text
        self.openAuthor = openAuthor
        self.setNeedsLayout()
    }

    @objc private func authorTapped() {
        self.openAuthor?()
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let text = self.comment.sizeThatFits(CGSize(width: max(1.0, size.width - 74.0), height: 10000.0))
        return CGSize(width: size.width, height: max(50.0, ceil(text.height) + 36.0))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = self.contentView.bounds.size
        self.avatar?.frame = CGRect(x: 14.0, y: 8.0, width: 34.0, height: 34.0)
        self.name.frame = CGRect(x: 58.0, y: 7.0, width: max(0.0, size.width - 74.0), height: 18.0)
        self.comment.frame = CGRect(x: 58.0, y: 27.0, width: max(0.0, size.width - 74.0), height: max(0.0, size.height - 35.0))
    }
}

private final class FlicksCommentsController: UIViewController, UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate {
    private let context: AccountContext
    private let flick: Flick
    private let flicksController: FlicksController
    private let colors: FlicksColors
    private let changed: () -> Void
    private let openAuthor: (FlickAuthor) -> Void
    private var comments: [FlickComment] = []
    private var more = false
    private var loading = false
    private var sending = false

    private let table = UITableView(frame: CGRect(), style: .plain)
    private let empty: UILabel
    private let bar = UIView()
    private let field = UITextField()
    private let send = UIButton(type: .system)

    init(context: AccountContext, flick: Flick, changed: @escaping () -> Void, openAuthor: @escaping (FlickAuthor) -> Void) {
        self.context = context
        self.flick = flick
        self.flicksController = FlicksController.get(context)
        self.colors = FlicksColors(context)
        self.changed = changed
        self.openAuthor = openAuthor
        self.empty = flicksLabel(15.0, color: self.colors.gray)
        super.init(nibName: nil, bundle: nil)
        self.title = "Comments"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = self.colors.background
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(self.closePressed))

        self.table.backgroundColor = .clear
        self.table.separatorStyle = .none
        self.table.rowHeight = UITableView.automaticDimension
        self.table.estimatedRowHeight = 60.0
        self.table.keyboardDismissMode = .interactive
        self.table.dataSource = self
        self.table.delegate = self
        self.table.register(FlicksCommentCell.self, forCellReuseIdentifier: "comment")
        self.empty.textAlignment = .center
        self.empty.numberOfLines = 0
        self.empty.text = "Loading…"
        self.empty.isUserInteractionEnabled = true
        self.empty.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.retryPressed)))
        self.field.placeholder = "Add a comment…"
        self.field.font = UIFont.systemFont(ofSize: 16.0)
        self.field.textColor = self.colors.text
        self.field.backgroundColor = self.colors.field
        self.field.layer.cornerRadius = 20.0
        self.field.leftView = UIView(frame: CGRect(x: 0.0, y: 0.0, width: 16.0, height: 1.0))
        self.field.leftViewMode = .always
        self.field.returnKeyType = .send
        self.field.delegate = self
        self.field.addTarget(self, action: #selector(self.fieldChanged), for: .editingChanged)
        self.send.setTitle("Post", for: .normal)
        self.send.titleLabel?.font = UIFont.systemFont(ofSize: 16.0, weight: .semibold)
        self.send.tintColor = flicksOrange
        self.send.isEnabled = false
        self.send.addTarget(self, action: #selector(self.sendPressed), for: .touchUpInside)
        self.bar.backgroundColor = self.colors.background

        for view in [self.table, self.empty, self.bar, self.field, self.send] as [UIView] {
            view.translatesAutoresizingMaskIntoConstraints = false
        }
        self.view.addSubview(self.table)
        self.view.addSubview(self.empty)
        self.view.addSubview(self.bar)
        self.bar.addSubview(self.field)
        self.bar.addSubview(self.send)
        NSLayoutConstraint.activate([
            self.table.topAnchor.constraint(equalTo: self.view.topAnchor),
            self.table.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            self.table.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            self.table.bottomAnchor.constraint(equalTo: self.bar.topAnchor),
            self.empty.topAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.topAnchor, constant: 48.0),
            self.empty.leadingAnchor.constraint(equalTo: self.view.leadingAnchor, constant: 24.0),
            self.empty.trailingAnchor.constraint(equalTo: self.view.trailingAnchor, constant: -24.0),
            self.bar.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            self.bar.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            self.bar.bottomAnchor.constraint(equalTo: self.view.keyboardLayoutGuide.topAnchor),
            self.bar.heightAnchor.constraint(equalToConstant: 56.0),
            self.field.leadingAnchor.constraint(equalTo: self.bar.leadingAnchor, constant: 12.0),
            self.field.centerYAnchor.constraint(equalTo: self.bar.centerYAnchor),
            self.field.heightAnchor.constraint(equalToConstant: 40.0),
            self.send.leadingAnchor.constraint(equalTo: self.field.trailingAnchor, constant: 4.0),
            self.send.trailingAnchor.constraint(equalTo: self.bar.trailingAnchor, constant: -4.0),
            self.send.centerYAnchor.constraint(equalTo: self.bar.centerYAnchor),
            self.send.widthAnchor.constraint(equalToConstant: 60.0),
            self.send.heightAnchor.constraint(equalToConstant: 44.0)
        ])
        self.load()
    }

    @objc private func closePressed() {
        self.dismiss(animated: true, completion: nil)
    }

    @objc private func retryPressed() {
        if self.comments.isEmpty && !self.loading {
            self.empty.text = "Loading…"
            self.load()
        }
    }

    private func load() {
        if self.loading {
            return
        }
        self.loading = true
        self.flicksController.loadComments(self.flick.id, before: self.comments.last?.id, completion: { [weak self] comments, more, error in
            guard let self else {
                return
            }
            self.loading = false
            if comments != nil {
                self.more = more
            }
            if let comments {
                self.comments.append(contentsOf: comments)
                self.table.reloadData()
                self.updateEmpty()
            } else if self.comments.isEmpty {
                self.empty.text = FlicksController.errorText(error) + "\nTap to try again"
            }
        })
    }

    private func updateEmpty() {
        self.empty.text = self.comments.isEmpty ? "No comments yet" : ""
    }

    private func toast(_ text: String) {
        let covered = self.view.bounds.height - self.bar.frame.minY
        flicksToast(text, in: self.view, bottom: max(0.0, covered))
    }

    @objc private func fieldChanged() {
        self.send.isEnabled = !self.sending && !(self.field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        self.sendPressed()
        return false
    }

    @objc private func sendPressed() {
        let text = String((self.field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000))
        if text.isEmpty || self.sending {
            return
        }
        self.sending = true
        self.fieldChanged()
        self.flicksController.addComment(self.flick.id, text: text, completion: { [weak self] comment, error in
            guard let self else {
                return
            }
            self.sending = false
            if let comment {
                self.field.text = ""
                self.comments.insert(comment, at: 0)
                self.flick.comments += 1
                self.changed()
                self.table.reloadData()
                self.updateEmpty()
                self.table.scrollToRow(at: IndexPath(row: 0, section: 0), at: .top, animated: true)
            } else {
                self.toast(FlicksController.errorText(error))
            }
            self.fieldChanged()
        })
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.comments.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "comment", for: indexPath)
        let comment = self.comments[indexPath.row]
        (cell as? FlicksCommentCell)?.bind(comment, context: self.context, colors: self.colors, openAuthor: { [weak self] in
            guard let self else {
                return
            }
            let openAuthor = self.openAuthor
            self.dismiss(animated: true, completion: {
                openAuthor(comment.user)
            })
        })
        return cell
    }

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        if self.more && indexPath.row > self.comments.count - 6 {
            self.load()
        }
    }

    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let comment = self.comments[indexPath.row]
        guard comment.user.me || self.flick.user.me else {
            return nil
        }
        let delete = UIContextualAction(style: .destructive, title: "Delete", handler: { [weak self] _, _, completion in
            completion(false)
            self?.askDelete(comment)
        })
        let result = UISwipeActionsConfiguration(actions: [delete])
        result.performsFirstActionWithFullSwipe = false
        return result
    }

    func tableView(_ tableView: UITableView, contextMenuConfigurationForRowAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        let comment = self.comments[indexPath.row]
        let canDelete = comment.user.me || self.flick.user.me
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil, actionProvider: { [weak self] _ in
            var actions = [UIAction(title: "Copy", handler: { _ in
                UIPasteboard.general.string = comment.text
            })]
            if canDelete {
                actions.append(UIAction(title: "Delete", attributes: .destructive, handler: { _ in
                    self?.askDelete(comment)
                }))
            }
            return UIMenu(title: "", children: actions)
        })
    }

    private func askDelete(_ comment: FlickComment) {
        self.present(flicksConfirm(title: "Delete comment?", text: comment.text, button: "Delete", action: { [weak self] in
            self?.delete(comment)
        }), animated: true, completion: nil)
    }

    private func delete(_ comment: FlickComment) {
        self.flicksController.request("DELETE", "/v1/comments/\(comment.id)", completion: { [weak self] json, error in
            guard let self else {
                return
            }
            if json == nil {
                self.toast(FlicksController.errorText(error ?? ""))
                return
            }
            self.comments.removeAll(where: { $0.id == comment.id })
            self.flick.comments = max(0, self.flick.comments - 1)
            self.changed()
            self.table.reloadData()
            self.updateEmpty()
        })
    }
}
