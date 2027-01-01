import Foundation
import UIKit
import AVFoundation
import ImageIO
import PhotosUI
import UniformTypeIdentifiers
import AccountContext

/// A photo of a product: one it has already, or a new one.
final class ShopPhoto {
    let path: String
    let image: UIImage?
    let data: Data?

    init(path: String) {
        self.path = path
        self.image = nil
        self.data = nil
    }

    init(image: UIImage, data: Data) {
        self.path = ""
        self.image = image
        self.data = data
    }

    func show(in view: FlicksImageView) {
        if let image = self.image {
            view.set(nil)
            view.image = image
        } else {
            view.set(FlicksController.url(self.path))
        }
    }
}

/// A new product, or changes to one: photos, name, price and description.
final class ShopEditorController: UIViewController, UITextFieldDelegate, UITextViewDelegate, PHPickerViewControllerDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    private let flicksController: FlicksController
    private let product: ShopProduct?
    private let saved: (ShopProduct) -> Void

    private let scroll = UIScrollView()
    private let photo = FlicksImageView()
    private let photoButton = UIButton(type: .custom)
    private let photoHint = flicksLabel(15.0, .medium, color: UIColor(white: 0.35, alpha: 1.0))
    private let photoLoading = UIActivityIndicatorView(style: .medium)
    private let name = UITextField()
    private let price = UITextField()
    private let details = UITextView()
    private let placeholder = flicksLabel(16.0, color: .placeholderText)
    private let message = flicksLabel(14.0, color: .systemRed)
    private static let limit = 8
    private var photos: [ShopPhoto]
    private var photosChanged = false
    private let strip = UIScrollView()
    private let stripRow = UIStackView()
    private var stripHeight: NSLayoutConstraint?
    private var saving = false

    init(context: AccountContext, product: ShopProduct?, saved: @escaping (ShopProduct) -> Void) {
        self.flicksController = FlicksController.get(context)
        self.product = product
        self.saved = saved
        self.photos = (product?.photos ?? []).map { ShopPhoto(path: $0) }
        super.init(nibName: nil, bundle: nil)
        self.title = product == nil ? "New product" : "Edit product"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .systemGroupedBackground
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(self.cancelPressed))
        self.scroll.alwaysBounceVertical = true
        self.scroll.keyboardDismissMode = .interactive
        self.scroll.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(self.scroll)

        self.photo.backgroundColor = ShopStyle.photo
        self.photo.contentMode = .scaleAspectFill
        self.photo.clipsToBounds = true
        self.photo.layer.cornerRadius = 26.0
        self.photo.layer.cornerCurve = .continuous
        self.photoHint.text = "Add a photo"
        self.photoHint.textAlignment = .center
        self.photoHint.isUserInteractionEnabled = false
        self.photoLoading.color = .darkGray
        self.photoButton.accessibilityLabel = "Add a photo"
        self.photoButton.addTarget(self, action: #selector(self.addPhotoPressed), for: .touchUpInside)
        self.strip.showsHorizontalScrollIndicator = false
        self.stripRow.axis = .horizontal
        self.stripRow.spacing = 8.0
        self.stripRow.translatesAutoresizingMaskIntoConstraints = false
        self.strip.addSubview(self.stripRow)

        for (field, text, hint) in [(self.name, self.product?.name, "Name"), (self.price, self.product?.price, "Price, for example 59$")] {
            field.text = text
            field.placeholder = hint
            field.font = UIFont.systemFont(ofSize: 17.0)
            field.backgroundColor = .secondarySystemGroupedBackground
            field.layer.cornerRadius = 14.0
            field.leftView = UIView(frame: CGRect(x: 0.0, y: 0.0, width: 14.0, height: 10.0))
            field.leftViewMode = .always
            field.clearButtonMode = .whileEditing
            field.returnKeyType = .next
            field.delegate = self
            field.addTarget(self, action: #selector(self.textChanged), for: .editingChanged)
        }
        self.price.autocorrectionType = .no
        self.details.text = self.product?.details
        self.details.font = UIFont.systemFont(ofSize: 17.0)
        self.details.backgroundColor = .secondarySystemGroupedBackground
        self.details.layer.cornerRadius = 14.0
        self.details.textContainerInset = UIEdgeInsets(top: 13.0, left: 9.0, bottom: 13.0, right: 9.0)
        self.details.delegate = self
        self.placeholder.font = UIFont.systemFont(ofSize: 17.0)
        self.placeholder.text = "Description"
        self.placeholder.isHidden = !self.details.text.isEmpty
        self.placeholder.isUserInteractionEnabled = false
        self.message.numberOfLines = 0
        self.message.textAlignment = .center

        for view in [self.photo, self.photoHint, self.photoLoading, self.photoButton, self.strip, self.name, self.price, self.details, self.placeholder, self.message] as [UIView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            self.scroll.addSubview(view)
        }
        let content = self.scroll.contentLayoutGuide
        let width = self.scroll.frameLayoutGuide
        let stripHeight = self.strip.heightAnchor.constraint(equalToConstant: 0.0)
        self.stripHeight = stripHeight
        NSLayoutConstraint.activate([
            self.scroll.topAnchor.constraint(equalTo: self.view.topAnchor),
            self.scroll.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            self.scroll.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            self.scroll.bottomAnchor.constraint(equalTo: self.view.keyboardLayoutGuide.topAnchor),
            content.widthAnchor.constraint(equalTo: width.widthAnchor),
            self.photo.topAnchor.constraint(equalTo: content.topAnchor, constant: 16.0),
            self.photo.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            self.photo.widthAnchor.constraint(equalToConstant: 230.0),
            self.photo.heightAnchor.constraint(equalToConstant: 206.0),
            self.photoHint.centerXAnchor.constraint(equalTo: self.photo.centerXAnchor),
            self.photoHint.centerYAnchor.constraint(equalTo: self.photo.centerYAnchor),
            self.photoLoading.centerXAnchor.constraint(equalTo: self.photo.centerXAnchor),
            self.photoLoading.centerYAnchor.constraint(equalTo: self.photo.centerYAnchor),
            self.photoButton.topAnchor.constraint(equalTo: self.photo.topAnchor),
            self.photoButton.bottomAnchor.constraint(equalTo: self.photo.bottomAnchor),
            self.photoButton.leadingAnchor.constraint(equalTo: self.photo.leadingAnchor),
            self.photoButton.trailingAnchor.constraint(equalTo: self.photo.trailingAnchor),
            self.strip.topAnchor.constraint(equalTo: self.photo.bottomAnchor, constant: 12.0),
            self.strip.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16.0),
            self.strip.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16.0),
            stripHeight,
            self.stripRow.topAnchor.constraint(equalTo: self.strip.contentLayoutGuide.topAnchor),
            self.stripRow.leadingAnchor.constraint(equalTo: self.strip.contentLayoutGuide.leadingAnchor),
            self.stripRow.trailingAnchor.constraint(equalTo: self.strip.contentLayoutGuide.trailingAnchor),
            self.stripRow.bottomAnchor.constraint(equalTo: self.strip.contentLayoutGuide.bottomAnchor),
            self.name.topAnchor.constraint(equalTo: self.strip.bottomAnchor, constant: 12.0),
            self.name.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16.0),
            self.name.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16.0),
            self.name.heightAnchor.constraint(equalToConstant: 50.0),
            self.price.topAnchor.constraint(equalTo: self.name.bottomAnchor, constant: 10.0),
            self.price.leadingAnchor.constraint(equalTo: self.name.leadingAnchor),
            self.price.trailingAnchor.constraint(equalTo: self.name.trailingAnchor),
            self.price.heightAnchor.constraint(equalToConstant: 50.0),
            self.details.topAnchor.constraint(equalTo: self.price.bottomAnchor, constant: 10.0),
            self.details.leadingAnchor.constraint(equalTo: self.name.leadingAnchor),
            self.details.trailingAnchor.constraint(equalTo: self.name.trailingAnchor),
            self.details.heightAnchor.constraint(equalToConstant: 150.0),
            self.placeholder.topAnchor.constraint(equalTo: self.details.topAnchor, constant: 13.0),
            self.placeholder.leadingAnchor.constraint(equalTo: self.details.leadingAnchor, constant: 14.0),
            self.message.topAnchor.constraint(equalTo: self.details.bottomAnchor, constant: 12.0),
            self.message.leadingAnchor.constraint(equalTo: self.name.leadingAnchor),
            self.message.trailingAnchor.constraint(equalTo: self.name.trailingAnchor),
            self.message.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16.0)
        ])
        self.showPhotos()
        self.updateSave()
    }

    /// The first one large, as people will see it in the shop, and all of them below.
    private func showPhotos() {
        if let first = self.photos.first {
            first.show(in: self.photo)
        } else {
            self.photo.set(nil)
            self.photo.image = nil
        }
        self.photoHint.isHidden = !self.photos.isEmpty
        for view in self.stripRow.arrangedSubviews {
            view.removeFromSuperview()
        }
        self.stripHeight?.constant = self.photos.isEmpty ? 0.0 : 60.0
        if self.photos.isEmpty {
            return
        }
        for (index, photo) in self.photos.enumerated() {
            let small = FlicksImageView()
            small.backgroundColor = ShopStyle.photo
            small.contentMode = .scaleAspectFill
            photo.show(in: small)
            self.addSmall(small, label: "Photo \(index + 1)", action: { [weak self] button in
                self?.photoPressed(photo, source: button)
            })
        }
        if self.photos.count < ShopEditorController.limit {
            let plus = UIImageView(image: FlicksIcon.plus.image(size: 26.0))
            plus.contentMode = .center
            plus.tintColor = flicksOrange
            plus.backgroundColor = .secondarySystemGroupedBackground
            self.addSmall(plus, label: "Add more photos", action: { [weak self] _ in
                self?.addPhotoPressed()
            })
        }
    }

    private func addSmall(_ view: UIView, label: String, action: @escaping (UIView) -> Void) {
        let button = FlicksButton(frame: CGRect())
        button.accessibilityLabel = label
        button.clipsToBounds = true
        button.layer.cornerRadius = 14.0
        view.isUserInteractionEnabled = false
        view.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(view)
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 60.0),
            button.heightAnchor.constraint(equalToConstant: 60.0),
            view.topAnchor.constraint(equalTo: button.topAnchor),
            view.bottomAnchor.constraint(equalTo: button.bottomAnchor),
            view.leadingAnchor.constraint(equalTo: button.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: button.trailingAnchor)
        ])
        button.action = { [weak button] in
            if let button {
                action(button)
            }
        }
        self.stripRow.addArrangedSubview(button)
    }

    private func photoPressed(_ photo: ShopPhoto, source: UIView) {
        let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        if self.photos.first !== photo {
            sheet.addAction(UIAlertAction(title: "Make it the first photo", style: .default, handler: { [weak self] _ in
                self?.movePhoto(photo, first: true)
            }))
        }
        sheet.addAction(UIAlertAction(title: "Remove photo", style: .destructive, handler: { [weak self] _ in
            self?.movePhoto(photo, first: false)
        }))
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
        sheet.popoverPresentationController?.sourceView = source
        self.present(sheet, animated: true, completion: nil)
    }

    private func movePhoto(_ photo: ShopPhoto, first: Bool) {
        self.photos.removeAll(where: { $0 === photo })
        if first {
            self.photos.insert(photo, at: 0)
        }
        self.photosChanged = true
        self.showPhotos()
        self.changed()
    }

    private func updateSave() {
        if self.saving {
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.startAnimating()
            self.navigationItem.rightBarButtonItem = UIBarButtonItem(customView: spinner)
        } else {
            let save = UIBarButtonItem(title: self.product == nil ? "Add" : "Save", style: .done, target: self, action: #selector(self.savePressed))
            save.isEnabled = !self.photos.isEmpty && !self.nameText.isEmpty && !self.priceText.isEmpty
            self.navigationItem.rightBarButtonItem = save
        }
    }

    private var nameText: String {
        return (self.name.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var priceText: String {
        return (self.price.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// From now on a swipe down does not throw the text away.
    private func changed() {
        self.isModalInPresentation = true
        self.message.text = nil
        self.updateSave()
    }

    @objc private func textChanged() {
        for (field, limit) in [(self.name, 100), (self.price, 24)] {
            if field.markedTextRange == nil, let text = field.text, text.count > limit {
                field.text = String(text.prefix(limit))
            }
        }
        self.changed()
    }

    func textViewDidChange(_ textView: UITextView) {
        self.placeholder.isHidden = !textView.text.isEmpty
        if textView.markedTextRange == nil && textView.text.count > 3000 {
            textView.text = String(textView.text.prefix(3000))
        }
        self.changed()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField === self.name {
            self.price.becomeFirstResponder()
        } else {
            self.details.becomeFirstResponder()
        }
        return false
    }

    @objc private func cancelPressed() {
        self.view.endEditing(true)
        self.dismiss(animated: true, completion: nil)
    }

    @objc private func savePressed() {
        self.view.endEditing(true)
        self.saving = true
        self.isModalInPresentation = true
        self.navigationItem.leftBarButtonItem?.isEnabled = false
        self.scroll.isUserInteractionEnabled = false
        self.message.text = nil
        self.updateSave()
        self.flicksController.saveProduct(id: self.product?.id, name: self.nameText, price: self.priceText, details: self.details.text.trimmingCharacters(in: .whitespacesAndNewlines), photos: self.photosChanged ? self.photos : nil, completion: { [weak self] product, error in
            guard let self else {
                return
            }
            self.saving = false
            self.navigationItem.leftBarButtonItem?.isEnabled = true
            self.scroll.isUserInteractionEnabled = true
            self.updateSave()
            guard let product else {
                self.message.text = error == "need_plan" ? "You have as many products as fit without a plan. The Seller plan, in Settings under Creator Tools, makes room for more." : FlicksController.errorText(error)
                return
            }
            let saved = self.saved
            self.dismiss(animated: true, completion: nil)
            saved(product)
        })
    }

    // MARK: the photo

    @objc private func addPhotoPressed() {
        self.view.endEditing(true)
        if self.photos.count >= ShopEditorController.limit {
            self.message.text = "A product can have up to 8 photos."
            return
        }
        if !UIImagePickerController.isSourceTypeAvailable(.camera) {
            self.openGallery()
            return
        }
        let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Camera", style: .default, handler: { [weak self] _ in
            self?.openCamera()
        }))
        sheet.addAction(UIAlertAction(title: "Gallery", style: .default, handler: { [weak self] _ in
            self?.openGallery()
        }))
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
        sheet.popoverPresentationController?.sourceView = self.photoButton
        self.present(sheet, animated: true, completion: nil)
    }

    private func openCamera() {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        if status == .denied || status == .restricted {
            self.message.text = "Allow the camera for this app in the iPhone's Settings."
            return
        }
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = [UTType.image.identifier]
        picker.delegate = self
        self.present(picker, animated: true, completion: nil)
    }

    private func openGallery() {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = max(1, ShopEditorController.limit - self.photos.count)
        configuration.selection = .ordered
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        self.present(picker, animated: true, completion: nil)
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true, completion: nil)
    }

    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        let image = info[.originalImage] as? UIImage
        picker.dismiss(animated: true, completion: nil)
        self.addPhotos([image.flatMap { ShopPhotoFile.smaller($0) }])
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true, completion: nil)
        if results.isEmpty {
            return
        }
        self.photoHint.isHidden = true
        self.photoLoading.startAnimating()
        self.photoButton.isEnabled = false
        self.strip.isUserInteractionEnabled = false
        let images = FlicksBox<[Int: UIImage]>([:])
        let group = DispatchGroup()
        for (index, result) in results.enumerated() {
            group.enter()
            let _ = result.itemProvider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier, completionHandler: { data, _ in
                let image = data.flatMap { ShopPhotoFile.smaller($0) }
                DispatchQueue.main.async {
                    images.value[index] = image
                    group.leave()
                }
            })
        }
        let count = results.count
        group.notify(queue: .main, execute: { [weak self] in
            self?.photoLoading.stopAnimating()
            self?.photoButton.isEnabled = true
            self?.strip.isUserInteractionEnabled = true
            self?.addPhotos((0 ..< count).map { images.value[$0] })
        })
    }

    private func addPhotos(_ images: [UIImage?]) {
        var failed = false
        for image in images {
            if let image, let data = image.jpegData(compressionQuality: 0.88), self.photos.count < ShopEditorController.limit {
                self.photos.append(ShopPhoto(image: image, data: data))
                self.photosChanged = true
            } else {
                failed = true
            }
        }
        self.showPhotos()
        self.changed()
        if failed {
            self.message.text = FlicksController.errorText("not_photo")
        }
    }
}

/// Makes a photo small enough to send. Works on any thread.
private enum ShopPhotoFile {
    private static let side: CGFloat = 1600.0

    /// Read small right away: a photo of 48 megapixels would take 200 MB otherwise.
    static func smaller(_ data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(ShopPhotoFile.side)
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return ShopPhotoFile.smaller(UIImage(cgImage: image))
    }

    /// On white: a photo without a background would turn black as JPEG.
    static func smaller(_ image: UIImage) -> UIImage? {
        let longest = max(image.size.width, image.size.height)
        if longest <= 0.0 {
            return nil
        }
        let scale = min(1.0, ShopPhotoFile.side / longest)
        let size = CGSize(width: max(1.0, floor(image.size.width * scale)), height: max(1.0, floor(image.size.height * scale)))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: CGPoint(), size: size))
            image.draw(in: CGRect(origin: CGPoint(), size: size))
        }
    }
}
