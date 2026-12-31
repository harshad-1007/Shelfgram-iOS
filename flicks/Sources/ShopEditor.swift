import Foundation
import UIKit
import AVFoundation
import ImageIO
import PhotosUI
import UniformTypeIdentifiers
import AccountContext

/// A new product, or changes to one: photo, name, price and description.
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
    private var newPhoto: Data?
    private var saving = false

    init(context: AccountContext, product: ShopProduct?, saved: @escaping (ShopProduct) -> Void) {
        self.flicksController = FlicksController.get(context)
        self.product = product
        self.saved = saved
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
        self.photoButton.accessibilityLabel = "Photo"
        self.photoButton.addTarget(self, action: #selector(self.photoPressed), for: .touchUpInside)
        if let product = self.product {
            self.photo.set(FlicksController.url(product.photo))
            self.photoHint.isHidden = true
        }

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

        for view in [self.photo, self.photoHint, self.photoLoading, self.photoButton, self.name, self.price, self.details, self.placeholder, self.message] as [UIView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            self.scroll.addSubview(view)
        }
        let content = self.scroll.contentLayoutGuide
        let width = self.scroll.frameLayoutGuide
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
            self.name.topAnchor.constraint(equalTo: self.photo.bottomAnchor, constant: 20.0),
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
        self.updateSave()
    }

    private func updateSave() {
        if self.saving {
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.startAnimating()
            self.navigationItem.rightBarButtonItem = UIBarButtonItem(customView: spinner)
        } else {
            let save = UIBarButtonItem(title: self.product == nil ? "Add" : "Save", style: .done, target: self, action: #selector(self.savePressed))
            save.isEnabled = (self.newPhoto != nil || self.product != nil) && !self.nameText.isEmpty && !self.priceText.isEmpty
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
        self.flicksController.saveProduct(id: self.product?.id, name: self.nameText, price: self.priceText, details: self.details.text.trimmingCharacters(in: .whitespacesAndNewlines), photo: self.newPhoto, completion: { [weak self] product, error in
            guard let self else {
                return
            }
            self.saving = false
            self.navigationItem.leftBarButtonItem?.isEnabled = true
            self.scroll.isUserInteractionEnabled = true
            self.updateSave()
            guard let product else {
                self.message.text = FlicksController.errorText(error)
                return
            }
            let saved = self.saved
            self.dismiss(animated: true, completion: nil)
            saved(product)
        })
    }

    // MARK: the photo

    @objc private func photoPressed() {
        self.view.endEditing(true)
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
        configuration.selectionLimit = 1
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
        self.setPhoto(image.flatMap { ShopPhoto.smaller($0) })
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true, completion: nil)
        guard let provider = results.first?.itemProvider else {
            return
        }
        self.photoHint.isHidden = true
        self.photoLoading.startAnimating()
        self.photoButton.isEnabled = false
        let _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier, completionHandler: { [weak self] data, _ in
            let image = data.flatMap { ShopPhoto.smaller($0) }
            DispatchQueue.main.async {
                self?.photoLoading.stopAnimating()
                self?.photoButton.isEnabled = true
                self?.setPhoto(image)
            }
        })
    }

    private func setPhoto(_ image: UIImage?) {
        guard let image, let data = image.jpegData(compressionQuality: 0.88) else {
            self.photoHint.isHidden = self.photo.image != nil
            self.message.text = FlicksController.errorText("not_photo")
            return
        }
        self.photo.set(nil)
        self.photo.image = image
        self.photoHint.isHidden = true
        self.newPhoto = data
        self.changed()
    }
}

/// Makes a photo small enough to send. Works on any thread.
private enum ShopPhoto {
    private static let side: CGFloat = 1600.0

    /// Read small right away: a photo of 48 megapixels would take 200 MB otherwise.
    static func smaller(_ data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(ShopPhoto.side)
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return ShopPhoto.smaller(UIImage(cgImage: image))
    }

    /// On white: a photo without a background would turn black as JPEG.
    static func smaller(_ image: UIImage) -> UIImage? {
        let longest = max(image.size.width, image.size.height)
        if longest <= 0.0 {
            return nil
        }
        let scale = min(1.0, ShopPhoto.side / longest)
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
