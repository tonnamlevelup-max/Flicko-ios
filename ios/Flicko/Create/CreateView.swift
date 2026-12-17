import SwiftUI
import PhotosUI
import AVFoundation
import UIKit

/// หน้าสร้างคลิป: อัดด้วยกล้อง (กดค้าง = อัดระหว่างกด, แตะ = เริ่ม/หยุด) หรือเลือกจากคลังรูป
struct CreateView: View {
    var sound: SoundChoice? = nil
    var remix: RemixChoice? = nil

    @EnvironmentObject private var loc: Localizer
    @Environment(\.dismiss) private var dismiss

    @StateObject private var recorder = CameraRecorder()
    @State private var timerSeconds: Int = 0
    @State private var countdown: Int? = nil
    @State private var pickerItem: PhotosPickerItem? = nil
    @State private var editorSource: EditorSource? = nil
    @State private var isPreparing: Bool = false
    @State private var errorKey: String? = nil
    @State private var confirmDiscard: Bool = false
    @State private var pressStartedAt: Date? = nil
    @State private var startedByThisPress: Bool = false
    @State private var soundPlayer: AVPlayer? = nil
    @State private var remixAsset: AVAsset? = nil
    @State private var remixPlayer: AVPlayer? = nil
    @State private var remixDuration: Double = 0

    var body: some View {
        ZStack {
            if let source = editorSource {
                VideoEditorView(
                    source: source,
                    sound: remix == nil ? sound : nil,
                    onBack: { editorSource = nil },
                    onPosted: { close(discard: true) }
                )
                .transition(.move(edge: .trailing))
            } else {
                cameraScreen
                    .overlay(alignment: .top) {
                        if let remix = remix {
                            remixBadge(remix)
                        } else if let sound = sound {
                            soundBadge(sound)
                        }
                    }
            }
        }
        .background(Color.black.ignoresSafeArea())
        .onAppear {
            recorder.start()
            prepareSound()
            prepareRemix()
        }
        .onChange(of: recorder.isRecording) { _, recording in
            syncSound(recording: recording)
            syncRemix(recording: recording)
        }
        .onChange(of: recorder.totalSeconds) { _, seconds in
            // Duet ยาวได้ไม่เกินต้นฉบับ / Stitch ต้องเหลือที่ให้ช่วงแรกของต้นฉบับ
            if let limit = remixLimit, recorder.isRecording, seconds >= limit {
                recorder.stopRecording()
            }
        }
        .onChange(of: editorSource == nil) { _, inCamera in
            if !inCamera {
                soundPlayer?.pause()
            }
        }
        .onDisappear {
            soundPlayer?.pause()
            soundPlayer = nil
            remixPlayer?.pause()
            remixPlayer = nil
            recorder.stop()
            AudioSessionConfigurator.configure()
        }
        .onChange(of: pickerItem) { _, item in
            guard let item = item else { return }
            loadPicked(item)
        }
        .confirmationDialog(loc.t("create.discardTitle"), isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button(loc.t("create.discard"), role: .destructive) { close(discard: true) }
            Button(loc.t("common.cancel"), role: .cancel) {}
        }
    }

    // MARK: - Camera screen

    private var cameraScreen: some View {
        ZStack {
            cameraLayer
            VStack(spacing: 0) {
                topBar
                Spacer()
                if let errorKey = errorKey {
                    Text(loc.t(errorKey))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.black.opacity(0.6)))
                        .padding(.bottom, 12)
                }
                bottomControls
            }
            if let countdown = countdown {
                Text("\(countdown)")
                    .font(.system(size: 120, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.white)
                    .shadow(color: Color.black.opacity(0.5), radius: 10)
                    .transition(.scale.combined(with: .opacity))
                    .id(countdown)
            }
            if isPreparing {
                Color.black.opacity(0.6).ignoresSafeArea()
                ProgressView()
                    .tint(Color.white)
                    .scaleEffect(1.4)
            }
        }
    }

    @ViewBuilder
    private var cameraLayer: some View {
        switch recorder.status {
        case .ready:
            if remix?.kind == .duet {
                // Duet: กล้องเราซ้าย ต้นฉบับขวา
                HStack(spacing: 0) {
                    CameraPreview(session: recorder.session)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                    PlayerLayerView(player: remixPlayer)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black)
                        .clipped()
                }
                .ignoresSafeArea()
            } else {
                CameraPreview(session: recorder.session)
                    .ignoresSafeArea()
            }
        case .denied:
            messageLayer(icon: "video.slash.fill", key: "create.cameraDenied", showSettings: true)
        case .unavailable:
            messageLayer(icon: "video.slash.fill", key: "create.cameraUnavailable", showSettings: false)
        case .idle:
            Color.black.ignoresSafeArea()
        }
    }

    private func messageLayer(icon: String, key: String, showSettings: Bool) -> some View {
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 44))
                .foregroundStyle(Theme.textTertiary)
            Text(loc.t(key))
                .font(.system(size: 15))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            if showSettings {
                Button(loc.t("create.openSettings")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.brand)
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
    }

    // MARK: - Top bar: ปิด, แถบเวลา, สลับกล้อง, จับเวลา

    private var topBar: some View {
        VStack(spacing: 10) {
            SegmentProgressBar(
                segments: recorder.segments.map { $0.duration },
                current: recorder.currentSegmentSeconds,
                maxDuration: CameraRecorder.maxDuration
            )
            .padding(.horizontal, 12)
            .padding(.top, 6)

            HStack(alignment: .top) {
                CircleIconButton(systemName: "xmark") {
                    if recorder.segments.isEmpty {
                        close(discard: true)
                    } else {
                        confirmDiscard = true
                    }
                }
                .accessibilityLabel(Text(loc.t("common.close")))
                Spacer()
                VStack(spacing: 18) {
                    sideButton(icon: "arrow.triangle.2.circlepath.camera", title: loc.t("create.flip"), enabled: recorder.canFlip) {
                        recorder.flip()
                    }
                    sideButton(
                        icon: "timer",
                        title: timerSeconds == 0 ? loc.t("create.timerOff") : "\(timerSeconds)s",
                        enabled: !recorder.isRecording
                    ) {
                        timerSeconds = timerSeconds == 0 ? 3 : (timerSeconds == 3 ? 10 : 0)
                    }
                }
            }
            .padding(.horizontal, 14)
        }
    }

    private func sideButton(icon: String, title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 24, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(Color.white.opacity(enabled ? 1 : 0.35))
            .shadow(color: Color.black.opacity(0.4), radius: 3)
            .frame(width: 56)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    // MARK: - Bottom: คลังรูป / ลบช่วงล่าสุด, ปุ่มอัด, ถัดไป

    private var bottomControls: some View {
        HStack(alignment: .center) {
            leftControl
                .frame(width: 80)
            Spacer()
            RecordButton(isRecording: recorder.isRecording)
                .gesture(recordGesture)
                .accessibilityLabel(Text(loc.t(recorder.isRecording ? "create.stop" : "create.record")))
                .accessibilityAddTraits(.isButton)
            Spacer()
            nextControl
                .frame(width: 80)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 24)
    }

    @ViewBuilder
    private var leftControl: some View {
        if recorder.segments.isEmpty && !recorder.isRecording {
            PhotosPicker(selection: $pickerItem, matching: .videos, photoLibrary: .shared()) {
                VStack(spacing: 4) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 26))
                    Text(loc.t("create.upload"))
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(Color.white)
            }
        } else if !recorder.isRecording {
            Button {
                recorder.deleteLastSegment()
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "delete.left.fill")
                        .font(.system(size: 26))
                    Text(loc.t("create.undo"))
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(Color.white)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var nextControl: some View {
        if !recorder.isRecording && recorder.recordedSeconds >= CameraRecorder.minDuration {
            Button(action: goToEditor) {
                Image(systemName: "checkmark")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(Theme.brand))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(loc.t("create.next")))
        }
    }

    /// แตะสั้น = เริ่ม/หยุด, กดค้าง = อัดเฉพาะตอนกด
    private var recordGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                guard pressStartedAt == nil else { return }
                pressStartedAt = Date()
                if recorder.isRecording {
                    startedByThisPress = false
                    recorder.stopRecording()
                } else if countdown == nil {
                    startedByThisPress = true
                    beginRecording()
                }
            }
            .onEnded { _ in
                let held: Double = Date().timeIntervalSince(pressStartedAt ?? Date())
                pressStartedAt = nil
                if startedByThisPress && held >= 0.35 && timerSeconds == 0 && recorder.isRecording {
                    recorder.stopRecording()
                }
                startedByThisPress = false
            }
    }

    private func beginRecording() {
        errorKey = nil
        guard recorder.status == .ready else { return }
        guard recorder.recordedSeconds < CameraRecorder.maxDuration else { return }
        if timerSeconds == 0 {
            recorder.startRecording()
            return
        }
        Task {
            for value in stride(from: timerSeconds, through: 1, by: -1) {
                withAnimation(.easeOut(duration: 0.2)) { countdown = value }
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
            withAnimation { countdown = nil }
            recorder.startRecording()
        }
    }

    // MARK: - Actions

    private func goToEditor() {
        let urls: [URL] = recorder.segments.map { $0.url }
        isPreparing = true
        Task {
            do {
                let source: EditorSource = try await VideoProcessing.merge(urls)
                editorSource = try await applyRemix(source)
            } catch {
                errorKey = "create.prepareFailed"
            }
            isPreparing = false
        }
    }

    private func loadPicked(_ item: PhotosPickerItem) {
        isPreparing = true
        errorKey = nil
        Task {
            defer {
                isPreparing = false
                pickerItem = nil
            }
            do {
                guard let movie = try await item.loadTransferable(type: PickedMovie.self) else {
                    errorKey = "create.prepareFailed"
                    return
                }
                editorSource = try await applyRemix(try await VideoProcessing.load(movie.url))
            } catch {
                errorKey = "create.prepareFailed"
            }
        }
    }

    private func close(discard: Bool) {
        if discard {
            recorder.discardAll()
        }
        dismiss()
    }
}

/// แถบความยาวด้านบน: แต่ละช่วงคั่นด้วยเส้นขาว
struct SegmentProgressBar: View {
    let segments: [Double]
    let current: Double
    let maxDuration: Double

    var body: some View {
        GeometryReader { geo in
            let width: CGFloat = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.25))
                HStack(spacing: 2) {
                    ForEach(Array(segments.enumerated()), id: \.offset) { item in
                        Rectangle()
                            .fill(Theme.brand)
                            .frame(width: barWidth(item.element, total: width))
                    }
                    if current > 0 {
                        Rectangle()
                            .fill(Theme.brandPink)
                            .frame(width: barWidth(current, total: width))
                    }
                }
                .clipShape(Capsule())
            }
        }
        .frame(height: 5)
    }

    private func barWidth(_ seconds: Double, total: CGFloat) -> CGFloat {
        guard maxDuration > 0 else { return 0 }
        let ratio: Double = min(1.0, max(0.0, seconds / maxDuration))
        return max(2, CGFloat(ratio) * total)
    }
}

struct RecordButton: View {
    let isRecording: Bool

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.9), lineWidth: 6)
                .frame(width: 84, height: 84)
            RoundedRectangle(cornerRadius: isRecording ? 8 : 34, style: .continuous)
                .fill(Theme.brandGradient)
                .frame(width: isRecording ? 36 : 68, height: isRecording ? 36 : 68)
        }
        .frame(width: 92, height: 92)
        .contentShape(Circle())
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isRecording)
    }
}

struct CircleIconButton: View {
    let systemName: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Color.white)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color.black.opacity(0.35)))
        }
        .buttonStyle(.plain)
    }
}


// MARK: - ใช้เสียงนี้: เล่นเสียงตามระหว่างอัด (ต่อจากความยาวที่อัดไปแล้ว)
extension CreateView {
    func soundBadge(_ sound: SoundChoice) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "music.note")
                .font(.system(size: 13, weight: .bold))
            Text(sound.displayTitle)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Capsule().fill(Color.black.opacity(0.55)))
        .padding(.top, 64)
        .padding(.horizontal, 60)
        .allowsHitTesting(false)
    }

    func prepareSound() {
        guard let sound = sound, soundPlayer == nil else { return }
        Task {
            let local: URL = await VideoCache.shared.prefetch(sound.sourceURL) ?? sound.sourceURL
            soundPlayer = AVPlayer(url: local)
        }
    }

    func syncSound(recording: Bool) {
        guard let audio = soundPlayer else { return }
        if recording {
            let offset: Double = recorder.recordedSeconds
            audio.seek(to: CMTime(seconds: offset, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            audio.play()
        } else {
            audio.pause()
        }
    }
}


// MARK: - Duet / Stitch
extension CreateView {
    /// เวลาที่อัดได้สูงสุด (nil = ใช้ค่าปกติ 60 วินาที)
    var remixLimit: Double? {
        guard let remix = remix else { return nil }
        switch remix.kind {
        case .duet:
            return remixDuration > 0 ? min(CameraRecorder.maxDuration, remixDuration) : nil
        case .stitch:
            return CameraRecorder.maxDuration - RemixChoice.stitchSeconds
        }
    }

    func remixBadge(_ remix: RemixChoice) -> some View {
        let key: String = remix.kind == .duet ? "remix.duetWith" : "remix.stitchHint"
        return HStack(spacing: 6) {
            Image(systemName: remix.kind == .duet ? "rectangle.split.2x1" : "scissors")
                .font(.system(size: 13, weight: .bold))
            Text(loc.format(key, remix.username))
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Capsule().fill(Color.black.opacity(0.55)))
        .padding(.top, 64)
        .padding(.horizontal, 60)
        .allowsHitTesting(false)
    }

    func prepareRemix() {
        guard let remix = remix, remixAsset == nil else { return }
        Task {
            let local: URL = await VideoCache.shared.prefetch(remix.sourceURL) ?? remix.sourceURL
            let asset = AVURLAsset(url: local)
            remixAsset = asset
            if let duration = try? await asset.load(.duration) {
                remixDuration = duration.seconds
            }
            if remix.kind == .duet {
                remixPlayer = AVPlayer(playerItem: AVPlayerItem(asset: asset))
            }
        }
    }

    func syncRemix(recording: Bool) {
        guard let player = remixPlayer else { return }
        if recording {
            let offset: Double = recorder.recordedSeconds
            player.seek(to: CMTime(seconds: offset, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            player.play()
        } else {
            player.pause()
        }
    }

    /// คลิปที่อัด/เลือกเสร็จแล้ว → ประกอบเป็น Duet หรือ Stitch
    func applyRemix(_ own: EditorSource) async throws -> EditorSource {
        guard let remix = remix else { return own }
        guard let original = remixAsset else { throw VideoProcessingError.exportFailed("Original not ready") }
        switch remix.kind {
        case .duet:
            return try await VideoProcessing.duet(own: own.asset, original: original, remix: remix)
        case .stitch:
            return try await VideoProcessing.stitch(own: own.asset, original: original, remix: remix)
        }
    }
}
