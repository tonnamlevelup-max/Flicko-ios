import Foundation

/// ข้อมูลตัวอย่างสำหรับเฟส 1 (ครีเอเตอร์สมมติทั้งหมด) จะถูกแทนด้วยข้อมูลจาก Supabase ในเฟส 2
enum MockData {
    static let meID = "me"

    static let defaultMe = UserProfile(
        id: meID,
        username: "you",
        displayName: "You",
        bio: "",
        avatarHue: 0.08
    )

    static let users: [UserProfile] = [
        UserProfile(id: "u_mali", username: "mali.cooks", displayName: "Mali Srisuk",
                    bio: "Street food & 15-minute recipes 🍜 Bangkok",
                    avatarHue: 0.04, followerCount: 128_400, followingCount: 210, likeCount: 2_340_000, isVerified: true),
        UserProfile(id: "u_tonkla", username: "tonkla.travels", displayName: "Tonkla Wong",
                    bio: "Backpacking Southeast Asia one bus at a time 🚌",
                    avatarHue: 0.55, followerCount: 86_200, followingCount: 340, likeCount: 1_120_000),
        UserProfile(id: "u_ploy", username: "ploy.moves", displayName: "Ploy Chaiyo",
                    bio: "Dance covers & original choreography 💃",
                    avatarHue: 0.9, followerCount: 412_000, followingCount: 98, likeCount: 6_900_000, isVerified: true),
        UserProfile(id: "u_kai", username: "kai.builds", displayName: "Kai Nakamura",
                    bio: "Tiny tech tips. Swift + Kotlin. Coffee.",
                    avatarHue: 0.62, followerCount: 23_900, followingCount: 155, likeCount: 210_000),
        UserProfile(id: "u_nina", username: "nina.draws", displayName: "Nina Park",
                    bio: "Watercolor in 60 seconds 🎨",
                    avatarHue: 0.76, followerCount: 57_300, followingCount: 402, likeCount: 880_000),
        UserProfile(id: "u_beam", username: "beam.fit", displayName: "Beam Rattana",
                    bio: "Home workouts, no equipment needed 💪",
                    avatarHue: 0.33, followerCount: 198_000, followingCount: 61, likeCount: 3_100_000, isVerified: true)
    ]

    static let sounds: [Sound] = [
        Sound(id: "s1", title: "Sunset Drive (Lo-fi Edit)", artist: "Flicko Beats", coverHue: 0.08),
        Sound(id: "s2", title: "original sound", artist: "mali.cooks", coverHue: 0.04),
        Sound(id: "s3", title: "Neon Steps", artist: "Ploy Chaiyo", coverHue: 0.9),
        Sound(id: "s4", title: "Rainy Window Loop", artist: "Kai Nakamura", coverHue: 0.6),
        Sound(id: "s5", title: "Monsoon Bounce (Extended Mix)", artist: "Studio Tuk-Tuk", coverHue: 0.45),
        Sound(id: "s6", title: "Morning Run 128 BPM", artist: "Beam Rattana", coverHue: 0.33)
    ]

    private static let captions: [String] = [
        "Pad kra pao in 10 minutes, no fancy tools 🌶️ #thaifood #recipe #quickmeals",
        "Sunrise at Doi Inthanon was worth the 4am alarm ☁️ #travel #chiangmai #sunrise",
        "New choreo for this beat, tag a friend who can keep up 👀 @tonkla.travels #dance #challenge",
        "Stop writing this in SwiftUI, do this instead #swiftui #iosdev #coding",
        "60-second watercolor sunset 🎨 #art #watercolor #satisfying",
        "No-equipment leg day you can do in your bedroom #workout #homeworkout #fitness",
        "ข้าวไข่เจียวกรอบๆ แบบร้านริมทาง #thaifood #streetfood",
        "Night train Bangkok → Chiang Mai, full tour of the sleeper cabin #travel #train",
        "Part 2 of the tutorial everyone asked for 🙏 #dance #tutorial",
        "Kotlin tip: use sealed interfaces for UI state #android #kotlin #coding",
        "Painting my cat from memory… how did I do? 🐱 #art #cats",
        "5-minute core burner, save this for later 🔥 #fitness #abs",
        "Mango sticky rice but make it 3 ingredients 🥭 #dessert #thaifood #recipe",
        "Hidden waterfall 40 minutes from the city 🌿 #travel #nature #hiddengem",
        "Freestyle at the night market with @mali.cooks 😂 #dance #friends",
        "This one keyboard shortcut saves me an hour a day #productivity #coding",
        "Trying ink + watercolor for the first time #art #satisfying",
        "Stretch routine for people who sit all day #fitness #stretching #wellness"
    ]

    static let videos: [Video] = {
        let authorIDs: [String] = ["u_mali", "u_tonkla", "u_ploy", "u_kai", "u_nina", "u_beam"]
        let soundIDs: [String] = ["s2", "s1", "s3", "s4", "s5", "s6"]
        var result: [Video] = []
        for index in 0..<captions.count {
            let authorIndex: Int = index % authorIDs.count
            let clipNumber: Int = ((index + index / 6) % 6) + 1
            let base: Int = (index * 7_919) % 97 + 3
            let id: String = String(format: "v%02d", index + 1)
            let video = Video(
                id: id,
                authorID: authorIDs[authorIndex],
                videoURL: "bundle://clip\(clipNumber).mp4",
                thumbnailName: "thumb_clip\(clipNumber)",
                caption: captions[index],
                soundID: soundIDs[authorIndex],
                likeCount: base * 1_337,
                saveCount: base * 97,
                shareCount: base * 41,
                viewCount: base * 18_211,
                createdAt: Date(timeIntervalSinceNow: -Double(index + 1) * 5_400.0)
            )
            result.append(video)
        }
        return result
    }()

    private static let commentTexts: [String] = [
        "This is so satisfying 😍",
        "How long did this take you?",
        "Need the full tutorial!!",
        "สวยมากกก",
        "Saved for later 🔖",
        "The transition at the end 🔥",
        "ชอบเพลงนี้มากเลย",
        "I watched this 10 times already",
        "Underrated creator fr",
        "ทำตามแล้ว อร่อยมาก",
        "Where is this place??",
        "Can you do a part 2?"
    ]

    private static let replyTexts: [String] = [
        "Same here 😂",
        "Agreed!",
        "จริงที่สุด",
        "Thank you so much 🙏"
    ]

    static let comments: [Comment] = {
        let authorIDs: [String] = users.map { $0.id }
        var result: [Comment] = []
        for (videoIndex, video) in videos.enumerated() {
            let count: Int = 4 + (videoIndex % 4)
            for n in 0..<count {
                let textIndex: Int = (videoIndex * 3 + n) % commentTexts.count
                let author: String = authorIDs[(videoIndex + n + 1) % authorIDs.count]
                let commentID: String = "\(video.id)_c\(n)"
                let hoursAgo: Double = Double(n * 3 + videoIndex % 5 + 1)
                result.append(Comment(
                    id: commentID,
                    videoID: video.id,
                    authorID: author,
                    text: commentTexts[textIndex],
                    likeCount: ((videoIndex + 2) * (count - n) * 37) % 2_400,
                    createdAt: Date(timeIntervalSinceNow: -hoursAgo * 3_600.0),
                    parentID: nil
                ))
                if n == 0 || n == 2 {
                    let replyAuthor: String = video.authorID
                    result.append(Comment(
                        id: "\(commentID)_r",
                        videoID: video.id,
                        authorID: replyAuthor,
                        text: replyTexts[(videoIndex + n) % replyTexts.count],
                        likeCount: (videoIndex * 13 + n) % 180,
                        createdAt: Date(timeIntervalSinceNow: -(hoursAgo - 0.5) * 3_600.0),
                        parentID: commentID
                    ))
                }
            }
        }
        return result
    }()

    /// ค่าเริ่มต้นของผู้ใช้ใหม่: ติดตามครีเอเตอร์ไว้ 2 คน เพื่อให้แท็บ Following มีคลิป
    static var initialState: LocalState {
        LocalState(me: defaultMe, followingIDs: ["u_mali", "u_ploy"])
    }
}
