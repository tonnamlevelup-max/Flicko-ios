import AVFoundation
import SwiftUI
import UIKit

struct RecordedSegment: Identifiable, Equatable {
    let id: UUID = UUID()
    let url: URL
    let duration: Double
}

/// กล้องอัดวิดีโอแบบหลายช่วง (กดค้าง/แตะ) ด้วย AVCaptureMovieFileOutput
/// - งานของกล้องทำบน sessionQueue เสมอ (startRunning บล็อกเธรด)
/// - ค่าที่หน้าจอใช้ (@Published) แก้บน main thread เท่านั้น
final class CameraRecorder: NSObject, ObservableObject, AVCaptureFileOutputRecordingDelegate {
    enum Status: Equatable {
        case idle
        case ready
        case denied
        case unavailable
    }

    static let maxDuration: Double = 60
    static let minDuration: Double = 1

    @Published private(set) var status: Status = .idle
    @Published private(set) var segments: [RecordedSegment] = []
    @Published private(set) var isRecording: Bool = false
    @Published private(set) var currentSegmentSeconds: Double = 0
    @Published private(set) var position: AVCaptureDevice.Position = .back

    let session: AVCaptureSession = AVCaptureSession()

    private let sessionQueue: DispatchQueue = DispatchQueue(label: "com.flicko.camera")
    private let movieOutput: AVCaptureMovieFileOutput = AVCaptureMovieFileOutput()
    private var videoInput: AVCaptureDeviceInput?
    private var configured: Bool = false
    private var recordingStartedAt: Date?
    private var tickTimer: Timer?

    var recordedSeconds: Double {
        segments.reduce(0) { $0 + $1.duration }
    }

    var totalSeconds: Double {
        recordedSeconds + currentSegmentSeconds
    }

    var canFlip: Bool {
        !isRecording && segments.isEmpty
    }

    // MARK: - Lifecycle (เรียกจาก main thread)

    func start() {
        requestAccess { [weak self] granted in
            guard let self = self else { return }
            guard granted else {
                self.status = .denied
                return
            }
            self.sessionQueue.async {
                let ok: Bool = self.configureIfNeeded()
                if ok && !self.session.isRunning {
                    self.session.startRunning()
                }
                DispatchQueue.main.async {
                    self.status = ok ? .ready : .unavailable
                }
            }
        }
    }

    func stop() {
        stopTick()
        sessionQueue.async {
            if self.movieOutput.isRecording {
                self.movieOutput.stopRecording()
            }
            if self.session.isRunning {
                self.session.stopRunning()
            }
        }
    }

    private func requestAccess(_ completion: @escaping (Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .video) { videoGranted in
            AVCaptureDevice.requestAccess(for: .audio) { _ in
                DispatchQueue.main.async {
                    completion(videoGranted)
                }
            }
        }
    }

    // MARK: - Configuration (sessionQueue)

    private func configureIfNeeded() -> Bool {
        if configured { return videoInput != nil }
        configured = true
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        // ตั้งเสียงเอง: อัดไมค์ได้พร้อมกับเล่นเสียงที่เลือก ("ใช้เสียงนี้") ออกลำโพง
        session.automaticallyConfiguresApplicationAudioSession = false
        let audioSession = AVAudioSession.sharedInstance()
        try? audioSession.setCategory(.playAndRecord, mode: .videoRecording, options: [.defaultToSpeaker, .allowBluetoothA2DP])
        try? audioSession.setActive(true)

        if session.canSetSessionPreset(.hd1280x720) {
            session.sessionPreset = .hd1280x720
        }
        guard let device = CameraRecorder.camera(.back),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            return false
        }
        session.addInput(input)
        videoInput = input

        if AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
           let mic = AVCaptureDevice.default(for: .audio),
           let micInput = try? AVCaptureDeviceInput(device: mic),
           session.canAddInput(micInput) {
            session.addInput(micInput)
        }

        if session.canAddOutput(movieOutput) {
            session.addOutput(movieOutput)
        }
        applyConnectionSettings(front: false)
        return true
    }

    private static func camera(_ position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
    }

    private func applyConnectionSettings(front: Bool) {
        guard let connection = movieOutput.connection(with: .video) else { return }
        if connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = front
        }
    }

    // MARK: - Flip (ทำได้ก่อนเริ่มอัดเท่านั้น เพื่อให้ทุกช่วงต่อกันได้)

    func flip() {
        guard canFlip else { return }
        let target: AVCaptureDevice.Position = position == .back ? .front : .back
        sessionQueue.async {
            guard let current = self.videoInput,
                  let device = CameraRecorder.camera(target),
                  let newInput = try? AVCaptureDeviceInput(device: device) else { return }
            self.session.beginConfiguration()
            self.session.removeInput(current)
            if self.session.canAddInput(newInput) {
                self.session.addInput(newInput)
                self.videoInput = newInput
            } else {
                self.session.addInput(current)
            }
            self.applyConnectionSettings(front: target == .front)
            self.session.commitConfiguration()
            let applied: AVCaptureDevice.Position = self.videoInput?.device.position ?? .back
            DispatchQueue.main.async {
                self.position = applied
            }
        }
    }

    // MARK: - Recording

    func startRecording() {
        guard status == .ready, !isRecording, recordedSeconds < CameraRecorder.maxDuration else { return }
        let url: URL = FileManager.default.temporaryDirectory
            .appendingPathComponent("flicko-seg-\(UUID().uuidString).mov")
        isRecording = true
        currentSegmentSeconds = 0
        recordingStartedAt = Date()
        startTick()
        sessionQueue.async {
            guard !self.movieOutput.isRecording else { return }
            self.movieOutput.startRecording(to: url, recordingDelegate: self)
        }
    }

    func stopRecording() {
        guard isRecording else { return }
        stopTick()
        sessionQueue.async {
            if self.movieOutput.isRecording {
                self.movieOutput.stopRecording()
            }
        }
    }

    func deleteLastSegment() {
        guard !isRecording, let last = segments.last else { return }
        try? FileManager.default.removeItem(at: last.url)
        segments.removeLast()
    }

    func discardAll() {
        for segment in segments {
            try? FileManager.default.removeItem(at: segment.url)
        }
        segments = []
    }

    private func startTick() {
        stopTick()
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    private func stopTick() {
        tickTimer?.invalidate()
        tickTimer = nil
    }

    private func tick() {
        guard let started = recordingStartedAt else { return }
        currentSegmentSeconds = Date().timeIntervalSince(started)
        if totalSeconds >= CameraRecorder.maxDuration {
            stopRecording()
        }
    }

    // MARK: - AVCaptureFileOutputRecordingDelegate (เรียกจากเธรดใดก็ได้)

    func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: Error?
    ) {
        let seconds: Double = output.recordedDuration.seconds
        DispatchQueue.main.async {
            self.stopTick()
            self.isRecording = false
            self.currentSegmentSeconds = 0
            self.recordingStartedAt = nil
            let usable: Bool = seconds.isFinite && seconds >= 0.2
            if usable && FileManager.default.fileExists(atPath: outputFileURL.path) {
                self.segments.append(RecordedSegment(url: outputFileURL, duration: seconds))
            } else {
                try? FileManager.default.removeItem(at: outputFileURL)
            }
        }
    }
}

/// ภาพจากกล้องแบบเต็มจอ
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.backgroundColor = .black
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {}
}

final class PreviewUIView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    var previewLayer: AVCaptureVideoPreviewLayer {
        // layerClass กำหนดเป็น AVCaptureVideoPreviewLayer ไว้แล้ว
        layer as! AVCaptureVideoPreviewLayer
    }

    /// iPad หมุนจอได้: หมุนภาพพรีวิวตามทิศของหน้าจอ (คลิปที่อัดยังเป็นแนวตั้งเสมอ)
    override func layoutSubviews() {
        super.layoutSubviews()
        guard let connection = previewLayer.connection else { return }
        let angle: CGFloat = PreviewUIView.angle(for: window?.windowScene?.interfaceOrientation ?? .portrait)
        if connection.isVideoRotationAngleSupported(angle), connection.videoRotationAngle != angle {
            connection.videoRotationAngle = angle
        }
    }

    private static func angle(for orientation: UIInterfaceOrientation) -> CGFloat {
        switch orientation {
        case .landscapeLeft: return 180
        case .landscapeRight: return 0
        case .portraitUpsideDown: return 270
        default: return 90
        }
    }
}
