package com.flicko.app.data

/** ข้อมูลตัวอย่างสำหรับเฟส 1 (ครีเอเตอร์สมมติทั้งหมด) ตรงกับฝั่ง iOS */
object MockData {
    const val ME_ID = "me"

    val defaultMe = UserProfile(
        id = ME_ID,
        username = "you",
        displayName = "You",
        avatarHue = 0.08f,
    )

    val users: List<UserProfile> = listOf(
        UserProfile("u_mali", "mali.cooks", "Mali Srisuk", "Street food & 15-minute recipes 🍜 Bangkok",
            0.04f, null, 128_400, 210, 2_340_000, true),
        UserProfile("u_tonkla", "tonkla.travels", "Tonkla Wong", "Backpacking Southeast Asia one bus at a time 🚌",
            0.55f, null, 86_200, 340, 1_120_000, false),
        UserProfile("u_ploy", "ploy.moves", "Ploy Chaiyo", "Dance covers & original choreography 💃",
            0.9f, null, 412_000, 98, 6_900_000, true),
        UserProfile("u_kai", "kai.builds", "Kai Nakamura", "Tiny tech tips. Swift + Kotlin. Coffee.",
            0.62f, null, 23_900, 155, 210_000, false),
        UserProfile("u_nina", "nina.draws", "Nina Park", "Watercolor in 60 seconds 🎨",
            0.76f, null, 57_300, 402, 880_000, false),
        UserProfile("u_beam", "beam.fit", "Beam Rattana", "Home workouts, no equipment needed 💪",
            0.33f, null, 198_000, 61, 3_100_000, true),
    )

    val sounds: List<Sound> = listOf(
        Sound("s1", "Sunset Drive (Lo-fi Edit)", "Flicko Beats", 0.08f),
        Sound("s2", "original sound", "mali.cooks", 0.04f),
        Sound("s3", "Neon Steps", "Ploy Chaiyo", 0.9f),
        Sound("s4", "Rainy Window Loop", "Kai Nakamura", 0.6f),
        Sound("s5", "Monsoon Bounce (Extended Mix)", "Studio Tuk-Tuk", 0.45f),
        Sound("s6", "Morning Run 128 BPM", "Beam Rattana", 0.33f),
    )

    private val captions = listOf(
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
        "Stretch routine for people who sit all day #fitness #stretching #wellness",
    )

    val videos: List<Video> = run {
        val authorIds = listOf("u_mali", "u_tonkla", "u_ploy", "u_kai", "u_nina", "u_beam")
        val soundIds = listOf("s2", "s1", "s3", "s4", "s5", "s6")
        val now = System.currentTimeMillis()
        captions.mapIndexed { index, caption ->
            val authorIndex = index % authorIds.size
            val clipNumber = ((index + index / 6) % 6) + 1
            val base = (index * 7_919) % 97 + 3
            Video(
                id = String.format(java.util.Locale.US, "v%02d", index + 1),
                authorId = authorIds[authorIndex],
                videoUrl = "bundle://clip$clipNumber.mp4",
                thumbnail = "thumb_clip$clipNumber",
                caption = caption,
                soundId = soundIds[authorIndex],
                likeCount = base * 1_337,
                saveCount = base * 97,
                shareCount = base * 41,
                viewCount = base * 18_211,
                createdAtMillis = now - (index + 1) * 5_400_000L,
            )
        }
    }

    private val commentTexts = listOf(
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
        "Can you do a part 2?",
    )

    private val replyTexts = listOf("Same here 😂", "Agreed!", "จริงที่สุด", "Thank you so much 🙏")

    val comments: List<Comment> = run {
        val authorIds = users.map { it.id }
        val now = System.currentTimeMillis()
        val result = mutableListOf<Comment>()
        videos.forEachIndexed { videoIndex, video ->
            val count = 4 + (videoIndex % 4)
            for (n in 0 until count) {
                val commentId = "${video.id}_c$n"
                val hoursAgo = (n * 3 + videoIndex % 5 + 1).toLong()
                result.add(
                    Comment(
                        id = commentId,
                        videoId = video.id,
                        authorId = authorIds[(videoIndex + n + 1) % authorIds.size],
                        text = commentTexts[(videoIndex * 3 + n) % commentTexts.size],
                        likeCount = ((videoIndex + 2) * (count - n) * 37) % 2_400,
                        createdAtMillis = now - hoursAgo * 3_600_000L,
                        parentId = null,
                    )
                )
                if (n == 0 || n == 2) {
                    result.add(
                        Comment(
                            id = "${commentId}_r",
                            videoId = video.id,
                            authorId = video.authorId,
                            text = replyTexts[(videoIndex + n) % replyTexts.size],
                            likeCount = (videoIndex * 13 + n) % 180,
                            createdAtMillis = now - hoursAgo * 3_600_000L + 1_800_000L,
                            parentId = commentId,
                        )
                    )
                }
            }
        }
        result
    }

    /** ผู้ใช้ใหม่ติดตามครีเอเตอร์ไว้ 2 คน เพื่อให้แท็บ Following มีคลิป */
    val initialState: LocalState
        get() = LocalState(me = defaultMe, followingIds = setOf("u_mali", "u_ploy"))
}
