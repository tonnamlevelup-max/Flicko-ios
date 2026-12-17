import SwiftUI
import AVFoundation

/// ตัดต่อพื้นฐาน: เลือกช่วงเริ่ม/จบ, ใส่แคปชัน แล้วโพสต์ (บีบไฟล์ + อัปโหลด)
struct VideoEditorView: View {
    let source: EditorSource
    var sound: SoundChoice? = nil
    /// เปิดมาจากร่าง (โพสต์แล้วลบร่าง / บันทึกซ้ำเขียนทับร่างเดิม)
    var draft: VideoDraft? = nil
    let onBack: () -> Void
    let onPosted: () -> Void

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer

    @State private var player: AVPlayer? = nil
    @State private var start: Double = 0
    @State private var end: Double = 1
    @State private var caption: String = ""
    @State private var stageKey: String? = nil
    @State private var errorKey: String? = nil
    @State private var style = EditStyle()
    @State private var soundAsset: AVAsset? = nil
    @State private var soundPlayer: AVPlayer? = nil
    @State private var chosenSound: SoundChoice? = nil
    @State private var didSetUp: Bool = false
    @State private var showMusic: Bool = false
    @FocusState private var captionFocused: Bool
    @FocusState private var textFocused: Bool

    private static let captionLimit: Int = 300

    var body: some View {
        VStack(spacing: 0) {
            header
            preview
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if source.remix == nil {
                        soundSection
                    }
                    if let remix = source.remix {
                        remixBanner(remix)
                    } else {
                        trimSection
                        filterSection
                        textSection
                    }
                    captionSection
                    if let errorKey = errorKey {
                        Text(loc.t(errorKey))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.brand)
                    }
                    PrimaryButton(
                        title: loc.t(stageKey ?? "editor.post"),
                        isBusy: stageKey != nil,
                        isEnabled: stageKey == nil && end - start >= CameraRecorder.minDuration,
                        action: post
                    )
                    Button(action: saveDraft) {
                        Label(loc.t("drafts.save"), systemImage: "tray.and.arrow.down")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surfaceRaised))
                    }
                    .buttonStyle(.plain)
                    .disabled(stageKey != nil)
                    Text(loc.t("editor.rules"))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textTertiary)
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Color.black.ignoresSafeArea())
        .onAppear(perform: setUp)
        .onDisappear {
            player?.pause()
            player = nil
            soundPlayer?.pause()
            soundPlayer = nil
        }
        .task {
            await loopWithinRange()
        }
        .task(id: styleKey) {
            await applyPreviewStyle()
        }
        .disabled(stageKey != nil)
        .sheet(isPresented: $showMusic) {
            MusicPickerSheet(currentID: chosenSound?.soundID) { choice in
                selectSound(choice)
            }
            .environmentObject(loc)
        }
    }

    private var header: some View {
        HStack {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(loc.t("common.back")))
            Spacer()
            Text(loc.t("editor.title"))
                .font(.system(size: 17, weight: .semibold))
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 8)
    }

    private var preview: some View {
        ZStack {
            Color.black
            PlayerLayerView(player: player)
        }
        .aspectRatio(9.0 / 16.0, contentMode: .fit)
        .frame(maxHeight: 360)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.top, 4)
    }

    // MARK: - Trim

    private var maxEnd: Double {
        source.duration
    }

    private var trimSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(loc.t("editor.trim"))
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Text(loc.format("editor.length", String(format: "%.1f", end - start)))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
            }
            labeledSlider(title: loc.t("editor.start"), value: $start, range: 0...max(0.01, maxEnd - CameraRecorder.minDuration))
            labeledSlider(title: loc.t("editor.end"), value: $end, range: min(CameraRecorder.minDuration, maxEnd)...max(CameraRecorder.minDuration, maxEnd))
            Color.clear.frame(height: 0)
                .onChange(of: start) { _, newValue in startChanged(newValue) }
                .onChange(of: end) { _, newValue in endChanged(newValue) }
            if source.duration > CameraRecorder.maxDuration {
                Text(loc.t("editor.maxHint"))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private func labeledSlider(title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 56, alignment: .leading)
            Slider(value: value, in: range)
                .tint(Theme.brand)
            Text(String(format: "%.1fs", value.wrappedValue))
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 48, alignment: .trailing)
        }
    }

    /// บังคับช่วงให้อยู่ระหว่าง 1–60 วินาที เมื่อเลื่อนตัวเลื่อนจุดเริ่ม
    private func startChanged(_ newValue: Double) {
        let limited: Double = min(newValue, end - CameraRecorder.minDuration)
        if limited != newValue {
            start = limited
            return
        }
        if end - start > CameraRecorder.maxDuration {
            end = start + CameraRecorder.maxDuration
        }
        seek(to: start)
    }

    /// บังคับช่วงให้อยู่ระหว่าง 1–60 วินาที เมื่อเลื่อนตัวเลื่อนจุดจบ
    private func endChanged(_ newValue: Double) {
        let limited: Double = max(newValue, start + CameraRecorder.minDuration)
        if limited != newValue {
            end = limited
            return
        }
        if end - start > CameraRecorder.maxDuration {
            start = end - CameraRecorder.maxDuration
        }
        seek(to: max(start, end - 1.5))
    }

    // MARK: - Sound / Filters / Text

    private func remixBanner(_ remix: RemixChoice) -> some View {
        let key: String = remix.kind == .duet ? "remix.duetWith" : "remix.stitchWith"
        return HStack(spacing: 8) {
            Image(systemName: remix.kind == .duet ? "rectangle.split.2x1" : "scissors")
                .foregroundStyle(Theme.brand)
            Text(loc.format(key, remix.username))
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
            Spacer()
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surfaceRaised))
    }

    /// เพลงประกอบ: เลือกจากคลังเพลงของ Flicko หรือเอาออก
    private var soundSection: some View {
        HStack(spacing: 8) {
            Image(systemName: "music.note")
                .foregroundStyle(Theme.brand)
            Text(chosenSound?.displayTitle ?? loc.t("music.add"))
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
            Spacer()
            Button(loc.t(chosenSound == nil ? "music.browse" : "music.change")) {
                showMusic = true
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.brandSecondary)
            if chosenSound != nil {
                Button {
                    selectSound(nil)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.textTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(loc.t("music.remove")))
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surfaceRaised))
    }

    /// เปลี่ยนเพลง: หยุดเพลงเก่า โหลดเพลงใหม่ (nil = ใช้เสียงจากคลิปเอง)
    private func selectSound(_ choice: SoundChoice?) {
        soundPlayer?.pause()
        soundPlayer = nil
        soundAsset = nil
        chosenSound = choice
        if choice == nil {
            player?.isMuted = false
        } else {
            loadSound()
        }
    }

    private func loadSound() {
        guard let sound = chosenSound, soundPlayer == nil else { return }
        player?.isMuted = true
        Task {
            let local: URL = await VideoCache.shared.prefetch(sound.sourceURL) ?? sound.sourceURL
            guard chosenSound == sound else { return }
            let asset = AVURLAsset(url: local)
            soundAsset = asset
            let audio = AVPlayer(playerItem: AVPlayerItem(asset: asset))
            soundPlayer = audio
            seek(to: start)
            restartSound()
        }
    }

    private func soundBanner(_ sound: SoundChoice) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "music.note")
                .foregroundStyle(Theme.brand)
            Text(sound.displayTitle)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
            Spacer()
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surfaceRaised))
    }

    private var styleKey: String {
        style.filter.rawValue + "|" + style.textPosition.rawValue + "|" + style.trimmedText
    }

    private var filterSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(loc.t("editor.filters"))
                .font(.system(size: 15, weight: .semibold))
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(VideoFilter.allCases) { filter in
                        Button {
                            style.filter = filter
                        } label: {
                            Text(loc.t(filter.titleKey))
                                .font(.system(size: 13, weight: .semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(
                                    Capsule().fill(style.filter == filter ? Theme.brand : Theme.surfaceRaised)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private var textSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(loc.t("editor.text"))
                .font(.system(size: 15, weight: .semibold))
            TextField(loc.t("editor.textPlaceholder"), text: $style.text)
                .focused($textFocused)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surfaceRaised))
                .onChange(of: style.text) { _, newValue in
                    if newValue.count > EditStyle.textLimit {
                        style.text = String(newValue.prefix(EditStyle.textLimit))
                    }
                }
            if !style.trimmedText.isEmpty {
                Picker(loc.t("editor.text"), selection: $style.textPosition) {
                    ForEach(TextPosition.allCases) { position in
                        Text(loc.t(position.titleKey)).tag(position)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
    }

    /// พรีวิวฟิลเตอร์/ข้อความแบบสด (รอพิมพ์หยุดก่อนนิดหนึ่ง)
    private func applyPreviewStyle() async {
        // Duet / Stitch จัดภาพไว้แล้ว ไม่ใส่ฟิลเตอร์ทับ
        guard source.videoComposition == nil else { return }
        try? await Task.sleep(nanoseconds: 250_000_000)
        guard !Task.isCancelled else { return }
        let composition: AVVideoComposition? = await VideoEffects.composition(for: source.asset, style: style)
        guard !Task.isCancelled else { return }
        player?.currentItem?.videoComposition = composition
    }

    // MARK: - Caption

    private var captionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(loc.t("editor.caption"))
                .font(.system(size: 15, weight: .semibold))
            TextField(loc.t("editor.captionPlaceholder"), text: $caption, axis: .vertical)
                .lineLimit(3...6)
                .focused($captionFocused)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surfaceRaised))
                .onChange(of: caption) { _, newValue in
                    if newValue.count > VideoEditorView.captionLimit {
                        caption = String(newValue.prefix(VideoEditorView.captionLimit))
                    }
                }
            HStack {
                Button {
                    caption += caption.isEmpty || caption.hasSuffix(" ") ? "#" : " #"
                    captionFocused = true
                } label: {
                    Label(loc.t("editor.hashtag"), systemImage: "number")
                        .font(.system(size: 13, weight: .semibold))
                }
                .buttonStyle(.bordered)
                .tint(Color.white)
                Spacer()
                Text("\(caption.count)/\(VideoEditorView.captionLimit)")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    // MARK: - Playback

    private func setUp() {
        if !didSetUp {
            didSetUp = true
            chosenSound = sound
            if let draft = draft {
                caption = draft.caption
                style = draft.style
            }
        }
        if player == nil {
            let item = AVPlayerItem(asset: source.asset)
            if let composition = source.videoComposition {
                item.videoComposition = composition
            }
            let newPlayer = AVPlayer(playerItem: item)
            newPlayer.isMuted = false
            player = newPlayer
            end = min(source.duration, CameraRecorder.maxDuration)
            start = 0
            if let remix = source.remix, caption.isEmpty {
                caption = remix.defaultCaption
            }
            newPlayer.play()
        }
        loadSound()
    }

    /// เสียงที่เลือกเริ่มใหม่พร้อมกับช่วงที่ตัด
    private func restartSound() {
        guard let audio = soundPlayer else { return }
        audio.seek(to: .zero)
        if stageKey == nil {
            audio.play()
        }
    }

    private func seek(to seconds: Double) {
        player?.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    /// เล่นวนเฉพาะช่วงที่เลือก
    private func loopWithinRange() async {
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 100_000_000)
            guard let player = player else { continue }
            let now: Double = player.currentTime().seconds
            if now.isFinite && (now >= end || now < start - 0.25) {
                seek(to: start)
                restartSound()
                if stageKey == nil {
                    player.play()
                }
            }
        }
    }

    // MARK: - Post

    private func post() {
        captionFocused = false
        textFocused = false
        errorKey = nil
        player?.pause()
        soundPlayer?.pause()
        let chosenStyle: EditStyle = style
        let chosenSound: SoundChoice? = self.chosenSound
        let chosenSoundAsset: AVAsset? = soundAsset
        stageKey = "editor.stage.compressing"
        let trimmedStart: Double = start
        let trimmedEnd: Double = end
        let text: String = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            do {
                if chosenSound != nil && chosenSoundAsset == nil {
                    throw VideoProcessingError.exportFailed("Sound not ready")
                }
                let file: URL
                if source.videoComposition != nil {
                    file = try await VideoProcessing.exportComposed(source)
                } else {
                    file = try await VideoProcessing.exportForUpload(
                        source,
                        start: trimmedStart,
                        end: trimmedEnd,
                        style: chosenStyle,
                        sound: chosenSoundAsset
                    )
                }
                let postedSound: SoundChoice? = chosenSound ?? source.remix?.sound
                let cover: Data? = await VideoProcessing.coverJPEG(from: file, at: 0.3)
                try await store.postVideo(fileURL: file, cover: cover, caption: text, sound: postedSound) { stage in
                    switch stage {
                    case .uploadingVideo: stageKey = "editor.stage.uploading"
                    case .uploadingCover: stageKey = "editor.stage.cover"
                    case .publishing: stageKey = "editor.stage.publishing"
                    }
                }
                try? FileManager.default.removeItem(at: file)
                if let draft = draft {
                    DraftLibrary.shared.delete(draft.id)
                }
                store.toastKey = "editor.posted"
                stageKey = nil
                onPosted()
            } catch let error as VideoProcessingError {
                stageKey = nil
                if case .tooLarge = error {
                    errorKey = "editor.error.tooLarge"
                } else {
                    errorKey = "create.prepareFailed"
                }
                player?.play()
            } catch let error as APIError {
                stageKey = nil
                errorKey = AuthService.errorKey(for: error) == "error.network" ? "error.network" : "editor.error.upload"
                player?.play()
            } catch {
                stageKey = nil
                errorKey = "editor.error.upload"
                player?.play()
            }
        }
    }

    // MARK: - Draft

    /// บันทึกเป็นร่างในเครื่อง: เก็บช่วงที่ตัดแล้ว (เสียงเดิม ไม่ใส่ฟิลเตอร์) + การตั้งค่าไว้แก้ต่อ
    private func saveDraft() {
        captionFocused = false
        textFocused = false
        errorKey = nil
        player?.pause()
        soundPlayer?.pause()
        let meta = VideoDraft(
            id: draft?.id ?? UUID().uuidString,
            caption: caption,
            style: style,
            sound: chosenSound ?? source.remix?.sound
        )
        let trimmedStart: Double = start
        let trimmedEnd: Double = end
        let isDraftSource: Bool = draft != nil && trimmedStart <= 0.01 && abs(trimmedEnd - source.duration) < 0.05
        stageKey = "drafts.saving"
        Task {
            do {
                let file: URL
                if isDraftSource, let draft = draft {
                    // ไม่ได้ตัดเพิ่ม: ใช้ไฟล์ร่างเดิม ไม่ต้องบีบซ้ำ
                    file = DraftLibrary.videoURL(draft.id)
                } else if source.videoComposition != nil {
                    file = try await VideoProcessing.exportComposed(source)
                } else {
                    file = try await VideoProcessing.exportForUpload(source, start: trimmedStart, end: trimmedEnd)
                }
                let cover: Data? = await VideoProcessing.coverJPEG(from: file, at: 0.3)
                try DraftLibrary.shared.save(video: file, cover: cover, draft: meta)
                store.toastKey = "drafts.saved"
                stageKey = nil
                onPosted()
            } catch {
                stageKey = nil
                errorKey = "drafts.saveFailed"
                player?.play()
            }
        }
    }
}
