import SwiftUI
import UIKit

/// สีและสไตล์ของแบรนด์ Flicko (ของเราเอง ไม่ใช้สีของแอปอื่น)
enum Theme {
    /// Vermilion #FF5A36
    static let brand = Color(red: 1.0, green: 0.353, blue: 0.212)
    /// Violet #8B5CF6
    static let brandSecondary = Color(red: 0.545, green: 0.361, blue: 0.965)
    /// Magenta #E03E8C
    static let brandPink = Color(red: 0.878, green: 0.243, blue: 0.549)
    /// Amber #FFC53D ใช้กับปุ่มบันทึก
    static let saved = Color(red: 1.0, green: 0.773, blue: 0.239)

    static let background = Color.black
    static let surface = Color(white: 0.08)
    static let surfaceRaised = Color(white: 0.14)
    static let divider = Color.white.opacity(0.1)
    static let textSecondary = Color.white.opacity(0.6)
    static let textTertiary = Color.white.opacity(0.4)

    static let brandGradient = LinearGradient(
        colors: [brandSecondary, brandPink, brand],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let likeGradient = LinearGradient(
        colors: [brandPink, brand],
        startPoint: .top,
        endPoint: .bottom
    )
}

/// รูปโปรไฟล์แบบตัวอักษรย่อบนพื้นไล่สี (เฟส 1 ยังไม่มีรูปจริง)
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
