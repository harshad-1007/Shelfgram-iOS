import Foundation
import UIKit

/// Shelfgram's own icons, drawn on a grid of 24. A path holds only M, L, C and Z with absolute numbers.
struct FlicksIcon {
    let path: String
    let filled: Bool

    static let flicks = FlicksIcon(path: "M 8.3 4.3 L 8.3 12.9 C 8.299 13.296 8.51 13.661 8.854 13.858 C 9.197 14.054 9.619 14.051 9.96 13.85 L 17.26 9.55 C 17.598 9.353 17.805 8.991 17.805 8.6 C 17.805 8.209 17.598 7.847 17.26 7.65 L 9.96 3.35 C 9.619 3.149 9.197 3.146 8.854 3.342 C 8.51 3.539 8.299 3.904 8.3 4.3 Z M 6.2 17.3 C 9.6 19.3 14.4 19.3 17.8 17.3 M 9.1 21.2 C 11 21.7 13 21.7 14.9 21.2", filled: false)
    static let camera = FlicksIcon(path: "M 6.5 6 L 13.5 6 C 15.157 6 16.5 7.343 16.5 9 L 16.5 15 C 16.5 16.657 15.157 18 13.5 18 L 6.5 18 C 4.843 18 3.5 16.657 3.5 15 L 3.5 9 C 3.5 7.343 4.843 6 6.5 6 Z M 16.5 11 L 20.5 8.3 L 20.5 15.7 L 16.5 13 M 10 9.3 L 10 14.7 M 7.3 12 L 12.7 12", filled: false)
    static let comment = FlicksIcon(path: "M 7.5 4 L 16.5 4 C 18.709 4 20.5 5.791 20.5 8 L 20.5 13 C 20.5 15.209 18.709 17 16.5 17 L 13.2 17 L 8.5 20.7 L 8.5 17 L 7.5 17 C 5.291 17 3.5 15.209 3.5 13 L 3.5 8 C 3.5 5.791 5.291 4 7.5 4 Z M 8.2 9 L 15.8 9 M 8.2 12.3 L 12.8 12.3", filled: false)
    static let like = FlicksIcon(path: "M 12.6 2.9 C 13.1 6 11.6 7.6 9.9 9.4 C 9.4 8.5 9 7.7 8.8 6.7 C 6.3 8.9 4.7 11.6 4.7 14.1 C 4.7 18.2 7.9 21.2 12 21.2 C 16.1 21.2 19.3 18.2 19.3 14.1 C 19.3 9.4 16.3 5.7 12.6 2.9 Z M 12 21 C 10.1 21 8.8 19.7 8.8 18 C 8.8 16.4 10.1 15.3 12 13.6 C 13.9 15.3 15.2 16.4 15.2 18 C 15.2 19.7 13.9 21 12 21 Z", filled: false)
    static let likeFilled = FlicksIcon(path: "M 12.6 2.9 C 13.1 6 11.6 7.6 9.9 9.4 C 9.4 8.5 9 7.7 8.8 6.7 C 6.3 8.9 4.7 11.6 4.7 14.1 C 4.7 18.2 7.9 21.2 12 21.2 C 16.1 21.2 19.3 18.2 19.3 14.1 C 19.3 9.4 16.3 5.7 12.6 2.9 Z M 12 19.4 C 13.5 19.4 14.5 18.4 14.5 17.1 C 14.5 15.9 13.5 15 12 13.6 C 10.5 15 9.5 15.9 9.5 17.1 C 9.5 18.4 10.5 19.4 12 19.4 Z", filled: true)
    static let more = FlicksIcon(path: "M 5 8.2 L 19 8.2 M 5 12.2 L 14.5 12.2 M 5 16.2 L 10 16.2", filled: false)
    static let play = FlicksIcon(path: "M 7.5 5.7 L 7.5 18.3 C 7.498 18.877 7.806 19.41 8.307 19.696 C 8.809 19.982 9.425 19.976 9.92 19.68 L 20.42 13.38 C 20.91 13.093 21.21 12.568 21.21 12 C 21.21 11.432 20.91 10.907 20.42 10.62 L 9.92 4.32 C 9.425 4.024 8.809 4.018 8.307 4.304 C 7.806 4.59 7.498 5.123 7.5 5.7 Z", filled: true)
    static let save = FlicksIcon(path: "M 8 3.5 L 16 3.5 C 17.933 3.5 19.5 5.067 19.5 7 L 19.5 17 C 19.5 18.933 17.933 20.5 16 20.5 L 8 20.5 C 6.067 20.5 4.5 18.933 4.5 17 L 4.5 7 C 4.5 5.067 6.067 3.5 8 3.5 Z M 9.2 3.7 L 9.2 12.2 L 12 10.1 L 14.8 12.2 L 14.8 3.7", filled: false)
    static let saveFilled = FlicksIcon(path: "M 8 2.6 L 8.4 2.6 L 8.4 12.2 C 8.394 12.51 8.568 12.796 8.847 12.933 C 9.125 13.07 9.458 13.034 9.7 12.84 L 12 11.1 L 14.3 12.84 C 14.542 13.034 14.875 13.07 15.153 12.933 C 15.432 12.796 15.606 12.51 15.6 12.2 L 15.6 2.6 L 16 2.6 C 18.43 2.6 20.4 4.57 20.4 7 L 20.4 17 C 20.4 19.43 18.43 21.4 16 21.4 L 8 21.4 C 5.57 21.4 3.6 19.43 3.6 17 L 3.6 7 C 3.6 4.57 5.57 2.6 8 2.6 Z M 10 2.6 L 14 2.6 L 14 10.55 L 12.48 9.4 C 12.196 9.187 11.804 9.187 11.52 9.4 L 10 10.55 Z", filled: true)
    static let share = FlicksIcon(path: "M 4 19.6 C 4.3 13.1 8 9.6 14.3 9.4 L 14.3 5.2 L 20.5 11.5 L 14.3 17.8 L 14.3 13.6 C 10 13.5 6.7 15.2 4 19.6 Z", filled: false)
    static let gift = FlicksIcon(path: "M 5 11.5 L 5 17.5 C 5 19.2 6.3 20.5 8 20.5 L 16 20.5 C 17.7 20.5 19 19.2 19 17.5 L 19 11.5 M 4.8 7.8 L 19.2 7.8 C 19.9 7.8 20.5 8.4 20.5 9.1 L 20.5 10.2 C 20.5 10.9 19.9 11.5 19.2 11.5 L 4.8 11.5 C 4.1 11.5 3.5 10.9 3.5 10.2 L 3.5 9.1 C 3.5 8.4 4.1 7.8 4.8 7.8 Z M 12 7.8 L 12 20.5 M 12 7.8 C 10.5 3.5 6.5 2.8 6.5 5.6 C 6.5 7.2 8.5 7.8 12 7.8 C 15.5 7.8 17.5 7.2 17.5 5.6 C 17.5 2.8 13.5 3.5 12 7.8", filled: false)
    static let bag = FlicksIcon(path: "M 11 20 L 8 20 C 6.6 20 5.4 19 5.2 17.6 L 3.8 10.4 C 3.6 9.4 4.3 8.6 5.3 8.6 L 18.7 8.6 C 19.7 8.6 20.4 9.4 20.2 10.4 L 20 11.6 M 7.8 8.6 C 7.8 6 9.6 4 12 4 C 14.4 4 16.2 6 16.2 8.6 M 17.4 20.4 L 17.4 14.6 M 14.8 17 L 17.4 14.4 L 20 17", filled: false)
    static let heart = FlicksIcon(path: "M 12 19.8 C 6.6 16.4 3.6 13 3.6 9.4 C 3.6 6.8 5.6 4.9 8 4.9 C 9.7 4.9 11.2 5.8 12 7.3 C 12.8 5.8 14.3 4.9 16 4.9 C 18.4 4.9 20.4 6.8 20.4 9.4 C 20.4 13 17.4 16.4 12 19.8 Z", filled: false)
    static let heartFilled = FlicksIcon(path: "M 12 19.8 C 6.6 16.4 3.6 13 3.6 9.4 C 3.6 6.8 5.6 4.9 8 4.9 C 9.7 4.9 11.2 5.8 12 7.3 C 12.8 5.8 14.3 4.9 16 4.9 C 18.4 4.9 20.4 6.8 20.4 9.4 C 20.4 13 17.4 16.4 12 19.8 Z", filled: true)
    static let bell = FlicksIcon(path: "M 6 10 C 6 6.6 8.6 4 12 4 C 15.4 4 18 6.6 18 10 L 18 13.6 L 19.6 16.2 C 19.9 16.8 19.5 17.5 18.8 17.5 L 5.2 17.5 C 4.5 17.5 4.1 16.8 4.4 16.2 L 6 13.6 Z M 9.8 20.3 C 10.9 21.2 13.1 21.2 14.2 20.3", filled: false)
    static let stats = FlicksIcon(path: "M 5 19.5 L 5 13 M 12 19.5 L 12 4.5 M 19 19.5 L 19 9.5", filled: false)
    static let star = FlicksIcon(path: "M 12 2.8 L 14.9 8.8 L 21.4 9.7 L 16.7 14.3 L 17.8 20.8 L 12 17.7 L 6.2 20.8 L 7.3 14.3 L 2.6 9.7 L 9.1 8.8 Z", filled: true)
    static let seal = FlicksIcon(path: "M 12 1.5 L 14.8 3.6 L 18.2 3.5 L 19.3 6.8 L 22.1 8.8 L 21 12 L 22.1 15.2 L 19.3 17.2 L 18.2 20.5 L 14.8 20.4 L 12 22.5 L 9.2 20.4 L 5.8 20.5 L 4.7 17.2 L 1.9 15.2 L 3 12 L 1.9 8.8 L 4.7 6.8 L 5.8 3.5 L 9.2 3.6 Z", filled: true)
    static let check = FlicksIcon(path: "M 7.4 12.3 L 10.7 15.4 L 16.6 9", filled: false)
    static let premium = FlicksIcon(path: "M 5 3.5 L 13 3.5 C 14 3.5 14.5 4 14.5 5 L 14.5 13 C 14.5 14 14 14.5 13 14.5 L 5 14.5 C 4 14.5 3.5 14 3.5 13 L 3.5 5 C 3.5 4 4 3.5 5 3.5 Z M 17.8 9.5 L 19 9.5 C 20 9.5 20.5 10 20.5 11 L 20.5 19 C 20.5 20 20 20.5 19 20.5 L 11 20.5 C 10 20.5 9.5 20 9.5 19 L 9.5 17.8", filled: false)
    static let promote = FlicksIcon(path: "M 4 17 L 9.5 11.5 L 13.5 15.5 L 20 8.5 M 14.8 7.5 L 20.5 7.5 L 20.5 13.2", filled: false)
    static let accounts = FlicksIcon(path: "M 9 11 C 11.2 11 13 9.2 13 7 C 13 4.8 11.2 3 9 3 C 6.8 3 5 4.8 5 7 C 5 9.2 6.8 11 9 11 Z M 2.5 20 C 2.5 16.5 5 14.2 9 14.2 C 13 14.2 15.5 16.5 15.5 20 M 18.5 8 L 18.5 14 M 15.5 11 L 21.5 11", filled: false)
    static let lock = FlicksIcon(path: "M 7.5 10.5 L 16.5 10.5 C 18 10.5 19 11.5 19 13 L 19 17.5 C 19 19 18 20 16.5 20 L 7.5 20 C 6 20 5 19 5 17.5 L 5 13 C 5 11.5 6 10.5 7.5 10.5 Z M 8 10.5 L 8 7.5 C 8 5.2 9.7 3.5 12 3.5 C 14.3 3.5 16 5.2 16 7.5 L 16 10.5 M 12 14 L 12 16.5", filled: false)
    static let translate = FlicksIcon(path: "M 3.5 6 L 13 6 M 8.25 3.5 L 8.25 6 M 11 6 C 10.2 9.8 7.5 12.6 3.8 14 M 5.6 9 C 6.8 11.4 8.8 13.1 11.4 14 M 12 20.5 L 16.3 10.5 L 20.6 20.5 M 13.4 17.3 L 19.2 17.3", filled: false)
    static let plus = FlicksIcon(path: "M 12 5 L 12 19 M 5 12 L 19 12", filled: false)
    static let close = FlicksIcon(path: "M 6 6 L 18 18 M 18 6 L 6 18", filled: false)
    static let back = FlicksIcon(path: "M 15 5 L 8 12 L 15 19", filled: false)

    func image(size: CGFloat) -> UIImage {
        let scale = size / 24.0
        let bezier = self.bezier()
        bezier.apply(CGAffineTransform(scaleX: scale, y: scale))
        let image = UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { _ in
            UIColor.white.set()
            if self.filled {
                bezier.usesEvenOddFillRule = true
                bezier.fill()
            } else {
                bezier.lineWidth = 1.8 * scale
                bezier.lineCapStyle = .round
                bezier.lineJoinStyle = .round
                bezier.stroke()
            }
        }
        return image.withRenderingMode(.alwaysTemplate)
    }

    private func bezier() -> UIBezierPath {
        let result = UIBezierPath()
        let parts = self.path.components(separatedBy: " ")
        var index = 0
        func point() -> CGPoint {
            guard index + 1 < parts.count, let x = Double(parts[index]), let y = Double(parts[index + 1]) else {
                index = parts.count
                return CGPoint()
            }
            index += 2
            return CGPoint(x: x, y: y)
        }
        while index < parts.count {
            let command = parts[index]
            index += 1
            switch command {
            case "M":
                result.move(to: point())
            case "L":
                result.addLine(to: point())
            case "C":
                let first = point()
                let second = point()
                let end = point()
                result.addCurve(to: end, controlPoint1: first, controlPoint2: second)
            default:
                result.close()
            }
        }
        return result
    }
}
