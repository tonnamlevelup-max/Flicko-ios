import AVFoundation
import CoreImage
import UIKit

/// ฟิลเตอร์สีของคลิป
enum VideoFilter: String, CaseIterable, Identifiable {
    case none, vivid, warm, cool, fade, chrome, mono, noir

    var id: String { rawValue }

    var titleKey: String { "filter." + rawValue }

    /// ใส่ฟิลเตอร์ให้ภาพ 1 เฟรม
    func apply(to image: CIImage) -> CIImage {
        switch self {
        case .none:
            return image
        case .vivid:
            return image.applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: 1.45, kCIInputContrastKey: 1.08
            ])
        case .warm:
            return image.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": CIVector(x: 6500, y: 0), "inputTargetNeutral": CIVector(x: 5000, y: 0)
            ])
        case .cool:
            return image.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": CIVector(x: 6500, y: 0), "inputTargetNeutral": CIVector(x: 8500, y: 0)
            ])
        case .fade:
            return image.applyingFilter("CIPhotoEffectFade")
        case .chrome:
            return image.applyingFilter("CIPhotoEffectChrome")
        case .mono:
            return image.applyingFilter("CIPhotoEffectMono")
        case .noir:
            return image.applyingFilter("CIPhotoEffectNoir")
        }
    }
}

/// ตำแหน่งข้อความบนคลิป
enum TextPosition: String, CaseIterable, Identifiable {
    case top, center, bottom

    var id: String { rawValue }
    var titleKey: String { "editor.textPos." + rawValue }
}

/// การแต่งคลิปที่ผู้ใช้เลือก
struct EditStyle: Equatable {
    var filter: VideoFilter = .none
    var text: String = ""
    var textPosition: TextPosition = .center

    static let textLimit: Int = 60

    var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isPlain: Bool {
        filter == .none && trimmedText.isEmpty
    }
}

enum VideoEffects {
    /// สร้าง video composition ที่ใส่ฟิลเตอร์ + ข้อความ (nil = ไม่ต้องแต่ง)
    static func composition(for asset: AVAsset, style: EditStyle) async -> AVVideoComposition? {
        guard !style.isPlain else { return nil }
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let natural = try? await track.load(.naturalSize),
              let transform = try? await track.load(.preferredTransform) else { return nil }
        let display: CGSize = displaySize(natural: natural, transform: transform)
        guard display.width > 0, display.height > 0 else { return nil }
        let orientation: CGImagePropertyOrientation = imageOrientation(for: transform)
        let overlay: CIImage? = textImage(style.trimmedText, position: style.textPosition, size: display)
        let filter: VideoFilter = style.filter

        guard let composition = try? await AVMutableVideoComposition.videoComposition(
            with: asset,
            applyingCIFiltersWithHandler: { request in
                var frame: CIImage = request.sourceImage
                // บางเวอร์ชันของ iOS ส่งเฟรมมาแบบยังไม่หมุน: หมุนเองให้ตรงกับขนาดที่ต้องแสดง
                if !VideoEffects.matches(frame.extent.size, display) {
                    frame = frame.oriented(orientation)
                }
                frame = frame.transformed(by: CGAffineTransform(translationX: -frame.extent.origin.x, y: -frame.extent.origin.y))
                var output: CIImage = filter.apply(to: frame)
                if let overlay = overlay {
                    output = overlay.composited(over: output)
                }
                request.finish(with: output.cropped(to: CGRect(origin: .zero, size: display)), context: nil)
            }
        ) else { return nil }
        composition.renderSize = display
        return composition
    }

    private static func matches(_ lhs: CGSize, _ rhs: CGSize) -> Bool {
        abs(lhs.width - rhs.width) < 2 && abs(lhs.height - rhs.height) < 2
    }

    static func displaySize(natural: CGSize, transform: CGAffineTransform) -> CGSize {
        let rect: CGRect = CGRect(origin: .zero, size: natural).applying(transform)
        return CGSize(width: abs(rect.width).rounded(), height: abs(rect.height).rounded())
    }

    private static func imageOrientation(for t: CGAffineTransform) -> CGImagePropertyOrientation {
        if t.a == 0 && t.b == 1 && t.c == -1 && t.d == 0 { return .right }
        if t.a == 0 && t.b == -1 && t.c == 1 && t.d == 0 { return .left }
        if t.a == -1 && t.b == 0 && t.c == 0 && t.d == -1 { return .down }
        if t.a == 0 && t.b == 1 && t.c == 1 && t.d == 0 { return .leftMirrored }
        if t.a == 0 && t.b == -1 && t.c == -1 && t.d == 0 { return .rightMirrored }
        return .up
    }

    /// วาดข้อความ (ตัวหนาสีขาว พื้นดำโปร่ง) เป็นภาพขนาดเท่าคลิป
    static func textImage(_ text: String, position: TextPosition, size: CGSize) -> CIImage? {
        guard !text.isEmpty else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image: UIImage = renderer.image { _ in
            let fontSize: CGFloat = size.width * 0.07
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: fontSize, weight: .heavy),
                .foregroundColor: UIColor.white,
                .paragraphStyle: paragraph
            ]
            let maxWidth: CGFloat = size.width * 0.84
            let bounds: CGRect = (text as NSString).boundingRect(
                with: CGSize(width: maxWidth, height: size.height),
                options: [.usesLineFragmentOrigin],
                attributes: attributes,
                context: nil
            )
            let textHeight: CGFloat = ceil(bounds.height)
            let y: CGFloat = textY(position: position, canvas: size.height, textHeight: textHeight)
            let padding: CGFloat = fontSize * 0.45
            let box = CGRect(
                x: (size.width - ceil(bounds.width)) / 2 - padding,
                y: y - padding * 0.6,
                width: ceil(bounds.width) + padding * 2,
                height: textHeight + padding * 1.2
            )
            UIColor.black.withAlphaComponent(0.45).setFill()
            UIBezierPath(roundedRect: box, cornerRadius: padding).fill()
            (text as NSString).draw(
                with: CGRect(x: (size.width - maxWidth) / 2, y: y, width: maxWidth, height: textHeight),
                options: [.usesLineFragmentOrigin],
                attributes: attributes,
                context: nil
            )
        }
        guard let cg = image.cgImage else { return nil }
        // UIKit วาดจากบนลงล่าง Core Image นับจากล่างขึ้นบน: CIImage(cgImage:) จัดการให้แล้ว
        return CIImage(cgImage: cg)
    }

    private static func textY(position: TextPosition, canvas: CGFloat, textHeight: CGFloat) -> CGFloat {
        switch position {
        case .top: return canvas * 0.14
        case .center: return (canvas - textHeight) / 2
        case .bottom: return canvas * 0.72 - textHeight
        }
    }
}

/// เสียงที่เลือกจากหน้าเพลง ("ใช้เสียงนี้")
struct SoundChoice: Identifiable, Equatable {
    let title: String
    let artist: String
    let hue: Double
    /// คลิปต้นฉบับที่จะดึงเสียงมาใช้
    let sourceURL: URL
    /// กลุ่มเสียงของต้นฉบับ (คลิปใหม่จะไปอยู่หน้าเพลงเดียวกัน)
    var soundID: String? = nil

    var id: String { soundID ?? (title + "|" + artist) }

    var displayTitle: String {
        artist.isEmpty ? title : title + " · " + artist
    }
}
