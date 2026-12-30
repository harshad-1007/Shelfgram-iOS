import Foundation
import UIKit
import AVFoundation
import PhotosUI
import UniformTypeIdentifiers
import Display
import AccountContext

/// Asks for a video, from the camera or the gallery, then for its caption, and posts it.
/// `covered` is told (true, false) when a page comes over the app, and (false, posted) when all of them are gone.
func flicksCompose(context: AccountContext, from controller: ViewController, source: UIView, covered: @escaping (Bool, Bool) -> Void) {
    guard let window = controller.view.window, let root = window.rootViewController else {
        return
    }
    let composer = FlicksComposer(context: context, root: root, covered: covered)
    let sheet = UIAlertController(title: "New Flick", message: nil, preferredStyle: .actionSheet)
    if UIImagePickerController.isSourceTypeAvailable(.camera) {
        sheet.addAction(UIAlertAction(title: "Camera", style: .default, handler: { _ in
            composer.openCamera()
        }))
    }
    sheet.addAction(UIAlertAction(title: "Gallery", style: .default, handler: { _ in
        composer.openGallery()
    }))
    sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
    sheet.popoverPresentationController?.sourceView = source
    root.present(sheet, animated: true, completion: nil)
}

private final class FlicksComposer: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate, PHPickerViewControllerDelegate {
    private static var current: FlicksComposer?

    private let context: AccountContext
    private weak var root: UIViewController?
    private let covered: (Bool, Bool) -> Void

    init(context: AccountContext, root: UIViewController, covered: @escaping (Bool, Bool) -> Void) {
        self.context = context
        self.root = root
        self.covered = covered
        super.init()
    }

    func openCamera() {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        if status == .denied || status == .restricted {
            let alert = UIAlertController(title: "Camera", message: "Allow the camera for this app in the iPhone's Settings.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
            alert.addAction(UIAlertAction(title: "Settings", style: .default, handler: { _ in
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url, options: [:], completionHandler: nil)
                }
            }))
            self.root?.present(alert, animated: true, completion: nil)
            return
        }
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = [UTType.movie.identifier]
        picker.cameraCaptureMode = .video
        picker.videoQuality = .typeHigh
        picker.videoMaximumDuration = FlicksController.maximumDuration
        picker.delegate = self
        self.start(picker)
    }

    func openGallery() {
        var configuration = PHPickerConfiguration()
        configuration.filter = .videos
        configuration.selectionLimit = 1
        configuration.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        self.start(picker)
    }

    private func start(_ picker: UIViewController) {
        FlicksComposer.current = self
        self.covered(true, false)
        picker.modalPresentationStyle = .fullScreen
        self.root?.present(picker, animated: true, completion: nil)
    }

    private func finish(posted: Bool) {
        FlicksComposer.current = nil
        self.covered(false, posted)
    }

    private static func newFile(_ source: URL) -> URL {
        try? FileManager.default.createDirectory(at: FlicksController.uploadFolder, withIntermediateDirectories: true, attributes: nil)
        let type = source.pathExtension.isEmpty ? "mov" : source.pathExtension
        return FlicksController.uploadFolder.appendingPathComponent(UUID().uuidString + "." + type)
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true, completion: {
            self.finish(posted: false)
        })
    }

    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        var file: URL?
        if let url = info[.mediaURL] as? URL {
            let copy = FlicksComposer.newFile(url)
            if (try? FileManager.default.moveItem(at: url, to: copy)) != nil || (try? FileManager.default.copyItem(at: url, to: copy)) != nil {
                file = copy
            }
        }
        let picked = file
        picker.dismiss(animated: true, completion: {
            self.picked(picked)
        })
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        guard let provider = results.first?.itemProvider else {
            picker.dismiss(animated: true, completion: {
                self.finish(posted: false)
            })
            return
        }
        // a video that is only in iCloud takes a while
        let wait = UIAlertController(title: "Loading…", message: nil, preferredStyle: .alert)
        let progress = FlicksBox<Progress?>(nil)
        let cancelled = FlicksBox<Bool>(false)
        picker.dismiss(animated: true, completion: {
            wait.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: { _ in
                cancelled.value = true
                progress.value?.cancel()
                self.finish(posted: false)
            }))
            self.root?.present(wait, animated: true, completion: {
                progress.value = provider.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier, completionHandler: { url, _ in
                    // the file is gone when this closure ends
                    let copy = url.flatMap { FlicksComposer.newFile($0) }
                    let copied = url != nil && copy != nil && (try? FileManager.default.copyItem(at: url!, to: copy!)) != nil
                    DispatchQueue.main.async {
                        if cancelled.value {
                            if copied, let copy {
                                try? FileManager.default.removeItem(at: copy)
                            }
                            return
                        }
                        wait.dismiss(animated: true, completion: {
                            self.picked(copied ? copy : nil)
                        })
                    }
                })
            })
        })
    }

    private func picked(_ file: URL?) {
        guard let file else {
            let alert = UIAlertController(title: nil, message: FlicksController.errorText("bad_video"), preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default, handler: nil))
            self.root?.present(alert, animated: true, completion: nil)
            self.finish(posted: false)
            return
        }
        let caption = FlicksCaptionController(file: file, done: { [weak self] caption in
            guard let self else {
                return
            }
            if let caption {
                FlicksController.get(self.context).upload(source: file, caption: caption)
            } else {
                try? FileManager.default.removeItem(at: file)
            }
            self.finish(posted: caption != nil)
        })
        caption.modalPresentationStyle = .fullScreen
        self.root?.present(caption, animated: true, completion: nil)
    }
}

/// The video once more, with a caption to write under it.
private final class FlicksCaptionController: UIViewController, UITextViewDelegate {
    private let player: FlicksPlayer
    private let done: (String?) -> Void
    private let video = FlicksVideoView()
    private let bar = UIView()
    private let field = UITextView()
    private let placeholder = flicksLabel(16.0, color: UIColor(white: 1.0, alpha: 0.5))
    private let cancel = FlicksButton.text("Cancel", size: 17.0)
    private let post = FlicksButton.text("Post", size: 16.0, background: flicksOrange)

    init(file: URL, done: @escaping (String?) -> Void) {
        self.player = FlicksPlayer(url: file)
        self.done = done
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.overrideUserInterfaceStyle = .dark
        self.view.backgroundColor = .black
        self.video.playerLayer.player = self.player.player
        self.video.playerLayer.videoGravity = .resizeAspect
        self.video.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.videoTapped)))
        self.bar.backgroundColor = UIColor(white: 0.08, alpha: 0.95)
        self.field.backgroundColor = UIColor(white: 1.0, alpha: 0.12)
        self.field.textColor = .white
        self.field.font = UIFont.systemFont(ofSize: 16.0)
        self.field.layer.cornerRadius = 16.0
        self.field.textContainerInset = UIEdgeInsets(top: 10.0, left: 10.0, bottom: 10.0, right: 10.0)
        self.field.delegate = self
        self.placeholder.text = "Write a caption…"
        self.placeholder.isUserInteractionEnabled = false
        self.post.layer.cornerRadius = 22.0
        self.cancel.addShadow()
        self.cancel.action = { [weak self] in
            self?.close(nil)
        }
        self.post.action = { [weak self] in
            guard let self else {
                return
            }
            self.close(self.field.text.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        for view in [self.video, self.bar, self.field, self.placeholder, self.cancel, self.post] as [UIView] {
            view.translatesAutoresizingMaskIntoConstraints = false
        }
        self.view.addSubview(self.video)
        self.view.addSubview(self.bar)
        self.view.addSubview(self.cancel)
        self.bar.addSubview(self.field)
        self.bar.addSubview(self.placeholder)
        self.bar.addSubview(self.post)
        NSLayoutConstraint.activate([
            self.video.topAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.topAnchor),
            self.video.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            self.video.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            self.video.bottomAnchor.constraint(equalTo: self.bar.topAnchor),
            self.cancel.topAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.topAnchor),
            self.cancel.leadingAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.leadingAnchor, constant: 8.0),
            self.cancel.widthAnchor.constraint(equalToConstant: 88.0),
            self.cancel.heightAnchor.constraint(equalToConstant: 48.0),
            self.bar.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            self.bar.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            self.bar.bottomAnchor.constraint(equalTo: self.view.keyboardLayoutGuide.topAnchor),
            self.bar.heightAnchor.constraint(equalToConstant: 104.0),
            self.field.leadingAnchor.constraint(equalTo: self.bar.leadingAnchor, constant: 12.0),
            self.field.topAnchor.constraint(equalTo: self.bar.topAnchor, constant: 12.0),
            self.field.bottomAnchor.constraint(equalTo: self.bar.bottomAnchor, constant: -12.0),
            self.placeholder.leadingAnchor.constraint(equalTo: self.field.leadingAnchor, constant: 15.0),
            self.placeholder.topAnchor.constraint(equalTo: self.field.topAnchor, constant: 10.0),
            self.post.leadingAnchor.constraint(equalTo: self.field.trailingAnchor, constant: 12.0),
            self.post.trailingAnchor.constraint(equalTo: self.bar.trailingAnchor, constant: -12.0),
            self.post.centerYAnchor.constraint(equalTo: self.bar.centerYAnchor),
            self.post.widthAnchor.constraint(equalToConstant: 84.0),
            self.post.heightAnchor.constraint(equalToConstant: 44.0)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        self.player.player.play()
    }

    private func close(_ caption: String?) {
        self.view.endEditing(true)
        self.player.stop()
        let done = self.done
        self.dismiss(animated: true, completion: {
            done(caption)
        })
    }

    @objc private func videoTapped() {
        if self.field.isFirstResponder {
            self.view.endEditing(true)
        } else if self.player.player.rate == 0.0 {
            self.player.player.play()
        } else {
            self.player.player.pause()
        }
    }

    func textViewDidChange(_ textView: UITextView) {
        self.placeholder.isHidden = !textView.text.isEmpty
        if textView.markedTextRange == nil && textView.text.count > 2200 {
            textView.text = String(textView.text.prefix(2200))
        }
    }
}
