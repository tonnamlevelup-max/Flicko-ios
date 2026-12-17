import SwiftUI
import UIKit

/// สีและสไตล์ของแบรนด์ Flicko (ของเราเอง ไม่ใช้สีของแอปอื่น)
enum Theme {
    /// Periwinkle #7B83F7 (สีหลัก)
    static let brand = Color(red: 0.482, green: 0.514, blue: 0.969)
    /// Cyan #5ED3F3 (ปลายไล่สี)
    static let brandSecondary = Color(red: 0.369, green: 0.827, blue: 0.953)
    /// Lavender #A78BFA (สีเสริม)
    static let brandPink = Color(red: 0.655, green: 0.545, blue: 0.980)
    /// ฟ้า #5ED3F3 ใช้กับปุ่มบันทึก
    static let saved = Color(red: 0.369, green: 0.827, blue: 0.953)
    /// ฟ้าน้ำทะเล #38BDF8 ใช้กับเครื่องหมาย Verified
    static let verified = Color(red: 0.220, green: 0.741, blue: 0.973)

    /// เทาเข้มอมน้ำเงิน (แทนดำสนิท)
    static let background = Color(red: 0.110, green: 0.114, blue: 0.133)
    static let surface = Color(red: 0.137, green: 0.141, blue: 0.165)
    static let surfaceRaised = Color(red: 0.192, green: 0.196, blue: 0.224)
    static let divider = Color.white.opacity(0.12)
    static let textSecondary = Color.white.opacity(0.62)
    static let textTertiary = Color.white.opacity(0.42)

    static let brandGradient = LinearGradient(
        colors: [brand, brandSecondary],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let likeGradient = LinearGradient(
        colors: [brandPink, brand],
        startPoint: .top,
        endPoint: .bottom
    )
}

/// เครื่องหมาย Verified (โล่สีฟ้า)
struct VerifiedBadge: View {
    var size: CGFloat = 14

    var body: some View {
        Image(systemName: "checkmark.seal.fill")
            .font(.system(size: size))
            .symbolRenderingMode(.palette)
            .foregroundStyle(Color.white, Theme.verified)
            .accessibilityLabel(Text("Verified"))
    }
}

/// รูปโปรไฟล์: รูปจริงถ้ามี ไม่งั้นเป็นตัวอักษรย่อบนพื้นไล่สี
struct AvatarView: View {
    let user: UserProfile?
    var size: CGFloat = 48

    /// รูปที่เพิ่งเลือก (ยังไม่อัปโหลด) ใช้แสดงตัวอย่างในหน้าแก้ไขโปรไฟล์
    var localImage: UIImage? = nil

    var body: some View {
        ZStack {
            Circle().fill(gradient)
            Text(initial)
                .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
            photo
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }

    @ViewBuilder
    private var photo: some View {
        if let image = localImage {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else if let text = user?.avatarURL, text.hasPrefix("http"), let url = URL(string: text) {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    image
                        .resizable()
                        .scaledToFill()
                } else {
                    Color.clear
                }
            }
        }
    }

    private var hue: Double {
        user?.avatarHue ?? 0.6
    }

    private var initial: String {
        let name: String = user?.shownName ?? "?"
        return String(name.prefix(1)).uppercased()
    }

    private var gradient: LinearGradient {
        let second: Double = (hue + 0.12).truncatingRemainder(dividingBy: 1.0)
        let top = Color(hue: hue, saturation: 0.62, brightness: 0.95)
        let bottom = Color(hue: second, saturation: 0.75, brightness: 0.72)
        return LinearGradient(colors: [top, bottom], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// รูปภาพที่เติมเต็มกรอบโดยไม่ดันขนาด layout
struct FillImage: View {
    let name: String?

    var body: some View {
        Color.black
            .overlay {
                if let name = name {
                    if name.hasPrefix("http"), let url = URL(string: name) {
                        AsyncImage(url: url) { image in
                            image
                                .resizable()
                                .scaledToFill()
                        } placeholder: {
                            Theme.surfaceRaised
                        }
                    } else {
                        Image(name)
                            .resizable()
                            .scaledToFill()
                    }
                }
            }
            .clipped()
    }
}

struct ProfileRoute: Hashable {
    let userID: String
}
