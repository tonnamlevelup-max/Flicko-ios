import AVFoundation
import CoreTransferable
import UIKit
import UniformTypeIdentifiers

/// วิดีโอที่พร้อมตัดต่อ (จากกล้องหลายช่วง หรือจากคลังรูป)
struct EditorSource: Identifiable {
    let id: UUID = UUID()
    let asset: AVAsset
    let duration: Double
    /// Duet / Stitch: วางภาพหลายคลิปไว้แล้ว (ตัดช่วง/ฟิลเตอร์ไม่ได้)
    var videoComposition: AVVideoComposition? = nil
    var remix: RemixChoice? = nil
}

/// Duet (อัดคู่ข้างกัน) / Stitch (ต่อท้ายช่วงแรกของคลิปอื่น)
struct RemixChoice: Identifiable, Equatable {
    enum Kind: String {
        case duet, stitch
    }

    let kind: Kind
    /// คลิปต้นฉบับ
    let sourceURL: URL
    let username: String
    let soundTitle: String
    let soundArtist: String
    let soundHue: Double
    var soundID: String? = nil

    var id: String { kind.rawValue + "|" + sourceURL.absoluteString }

    /// ช่วงแรกของคลิปต้นฉบับที่ใช้ใน Stitch (วินาที)
    static let stitchSeconds: Double = 5

    var defaultCaption: String {
        "#" + kind.rawValue + " @" + username + " "
    }

    var sound: SoundChoice? {
        guard kind == .duet else { return nil }
        return SoundChoice(title: soundTitle, artist: soundArtist, hue: soundHue, sourceURL: sourceURL, soundID: soundID)
    }
}

enum VideoProcessingError: LocalizedError {
    case noVideoTrack
    case exportFailed(String)
    case tooLarge

    var errorDescription: String? {
        switch self {
        case .noVideoTrack: return "No video track"
        case .exportFailed(let message): return message
        case .tooLarge: return "Video is too large"
        }
    }
}

/// ไฟล์วิดีโอที่เลือกจากคลังรูป (คัดลอกมาไว้ในโฟลเดอร์ชั่วคราวของแอป)
struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let ext: String = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let copy: URL = FileManager.default.temporaryDirectory
                .appendingPathComponent("flicko-pick-\(UUID().uuidString).\(ext)")
            try FileManager.default.copyItem(at: received.file, to: copy)
            return PickedMovie(url: copy)
        }
    }
}

enum VideoProcessing {
    /// ไฟล์ที่อัปโหลดได้ไม่เกิน 50 MB (ข้อจำกัด Supabase ฟรี) เผื่อไว้ที่ 45 MB
    static let maxUploadBytes: Int = 45 * 1024 * 1024

    /// ต่อหลายช่วงที่อัดจากกล้องเป็นวิดีโอเดียว
    static func merge(_ urls: [URL]) async throws -> EditorSource {
        let composition = AVMutableComposition()
        guard let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let audioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw VideoProcessingError.noVideoTrack
        }
        var cursor: CMTime = .zero
        var hasAudio: Bool = false
        for (index, url) in urls.enumerated() {
            let asset = AVURLAsset(url: url)
            let duration: CMTime = try await asset.load(.duration)
            let range = CMTimeRange(start: .zero, duration: duration)
            let videos: [AVAssetTrack] = try await asset.loadTracks(withMediaType: .video)
            guard let sourceVideo = videos.first else { continue }
            try videoTrack.insertTimeRange(range, of: sourceVideo, at: cursor)
            if index == 0 {
                videoTrack.preferredTransform = try await sourceVideo.load(.preferredTransform)
            }
            let audios: [AVAssetTrack] = try await asset.loadTracks(withMediaType: .audio)
            if let sourceAudio = audios.first {
                try audioTrack.insertTimeRange(range, of: sourceAudio, at: cursor)
                hasAudio = true
            }
            cursor = CMTimeAdd(cursor, duration)
        }
        if !hasAudio {
            composition.removeTrack(audioTrack)
        }
        guard cursor.seconds > 0 else { throw VideoProcessingError.noVideoTrack }
        return EditorSource(asset: composition, duration: cursor.seconds)
    }

    static func load(_ url: URL) async throws -> EditorSource {
        let asset = AVURLAsset(url: url)
        let duration: CMTime = try await asset.load(.duration)
        let videos: [AVAssetTrack] = try await asset.loadTracks(withMediaType: .video)
        guard !videos.isEmpty, duration.seconds > 0 else { throw VideoProcessingError.noVideoTrack }
        return EditorSource(asset: asset, duration: duration.seconds)
    }

    /// ตัดช่วงที่เลือกเป็นวิดีโอใหม่ ถ้าเลือก "ใช้เสียงนี้" จะใช้เสียงจากคลิปต้นฉบับแทนเสียงไมค์
    static func trimmed(_ source: EditorSource, start: Double, end: Double, sound: AVAsset?) async throws -> AVAsset {
        let composition = AVMutableComposition()
        let range = CMTimeRange(
            start: CMTime(seconds: start, preferredTimescale: 600),
            end: CMTime(seconds: end, preferredTimescale: 600)
        )
        guard let sourceVideo = try await source.asset.loadTracks(withMediaType: .video).first,
              let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw VideoProcessingError.noVideoTrack
        }
        try videoTrack.insertTimeRange(range, of: sourceVideo, at: .zero)
        videoTrack.preferredTransform = try await sourceVideo.load(.preferredTransform)

        let audioSource: AVAssetTrack?
        let audioStart: CMTime
        if let sound = sound {
            audioSource = try await sound.loadTracks(withMediaType: .audio).first
            audioStart = .zero
        } else {
            audioSource = try await source.asset.loadTracks(withMediaType: .audio).first
            audioStart = range.start
        }
        if let audioSource = audioSource,
           let audioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            let available: CMTimeRange = try await audioSource.load(.timeRange)
            var cursor: CMTime = .zero
            // เสียงสั้นกว่าคลิป: วนเสียงซ้ำจนครบความยาว
            while CMTimeCompare(cursor, range.duration) < 0 {
                let remaining: CMTime = CMTimeSubtract(range.duration, cursor)
                let from: CMTime = CMTimeCompare(cursor, .zero) == 0 ? audioStart : available.start
                let usable: CMTime = CMTimeSubtract(CMTimeRangeGetEnd(available), from)
                guard usable.seconds > 0.05 else { break }
                let piece: CMTime = CMTimeMinimum(usable, remaining)
                try audioTrack.insertTimeRange(CMTimeRange(start: from, duration: piece), of: audioSource, at: cursor)
                cursor = CMTimeAdd(cursor, piece)
                if sound == nil { break }
            }
        }
        return composition
    }

    /// ตัดช่วง + ใส่ฟิลเตอร์/ข้อความ/เสียง + บีบเป็น mp4 ขนาด 540x960 (ถ้ายังใหญ่เกินจะลดคุณภาพอีกรอบ)
    static func exportForUpload(
        _ source: EditorSource,
        start: Double,
        end: Double,
        style: EditStyle = EditStyle(),
        sound: AVAsset? = nil
    ) async throws -> URL {
        let asset: AVAsset = try await trimmed(source, start: start, end: end, sound: sound)
        let videoComposition: AVVideoComposition? = await VideoEffects.composition(for: asset, style: style)
        let presets: [String] = [AVAssetExportPreset960x540, AVAssetExportPresetMediumQuality, AVAssetExportPresetLowQuality]
        for preset in presets {
            let output: URL = FileManager.default.temporaryDirectory
                .appendingPathComponent("flicko-upload-\(UUID().uuidString).mp4")
            try await export(asset, preset: preset, videoComposition: videoComposition, to: output)
            let size: Int = (try? FileManager.default.attributesOfItem(atPath: output.path)[.size] as? Int) ?? 0
            if size > 0 && size <= maxUploadBytes {
                return output
            }
            try? FileManager.default.removeItem(at: output)
        }
        throw VideoProcessingError.tooLarge
    }

    private static func export(_ asset: AVAsset, preset: String, videoComposition: AVVideoComposition?, to url: URL) async throws {
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            throw VideoProcessingError.exportFailed("Cannot create export session")
        }
        session.outputURL = url
        session.outputFileType = .mp4
        if let videoComposition = videoComposition {
            session.videoComposition = videoComposition
        }
        session.shouldOptimizeForNetworkUse = true
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            session.exportAsynchronously {
                if session.status == .completed {
                    continuation.resume()
                } else {
                    let message: String = session.error?.localizedDescription ?? "Export failed"
                    continuation.resume(throwing: VideoProcessingError.exportFailed(message))
                }
            }
        }
    }

    /// รูปปก JPEG จากวินาทีที่ระบุ
    static func coverJPEG(from url: URL, at seconds: Double) async -> Data? {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 540, height: 960)
        let time = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        guard let result = try? await generator.image(at: time) else { return nil }
        return UIImage(cgImage: result.image).jpegData(compressionQuality: 0.75)
    }
}


// MARK: - Duet / Stitch

extension VideoProcessing {
    static let remixSize = CGSize(width: 540, height: 960)

    /// Duet: คลิปเราซ้าย ต้นฉบับขวา ยาวเท่าคลิปที่สั้นกว่า เสียงสองฝั่งผสมกัน
    static func duet(own: AVAsset, original: AVAsset, remix: RemixChoice) async throws -> EditorSource {
        let composition = AVMutableComposition()
        let ownDuration: CMTime = try await own.load(.duration)
        let originalDuration: CMTime = try await original.load(.duration)
        let length: CMTime = CMTimeMinimum(ownDuration, originalDuration)
        let range = CMTimeRange(start: .zero, duration: length)

        let left = try await addVideo(from: own, range: range, at: .zero, to: composition)
        let right = try await addVideo(from: original, range: range, at: .zero, to: composition)
        try await addAudio(from: own, range: range, at: .zero, to: composition, track: nil)
        try await addAudio(from: original, range: range, at: .zero, to: composition, track: nil)

        let half: CGFloat = remixSize.width / 2
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = range
        instruction.layerInstructions = [
            layer(left, target: CGRect(x: 0, y: 0, width: half, height: remixSize.height), at: .zero),
            layer(right, target: CGRect(x: half, y: 0, width: half, height: remixSize.height), at: .zero)
        ]
        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = remixSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: 30)
        videoComposition.instructions = [instruction]
        return EditorSource(asset: composition, duration: length.seconds, videoComposition: videoComposition, remix: remix)
    }

    /// Stitch: ช่วงแรกของต้นฉบับ (ไม่เกิน 5 วินาที) แล้วต่อด้วยคลิปของเรา
    static func stitch(own: AVAsset, original: AVAsset, remix: RemixChoice) async throws -> EditorSource {
        let composition = AVMutableComposition()
        let originalDuration: CMTime = try await original.load(.duration)
        let ownDuration: CMTime = try await own.load(.duration)
        let first: CMTime = CMTimeMinimum(originalDuration, CMTime(seconds: RemixChoice.stitchSeconds, preferredTimescale: 600))
        let firstRange = CMTimeRange(start: .zero, duration: first)
        let ownRange = CMTimeRange(start: .zero, duration: ownDuration)

        let head = try await addVideo(from: original, range: firstRange, at: .zero, to: composition)
        let tail = try await addVideo(from: own, range: ownRange, at: first, to: composition)
        let audio: AVMutableCompositionTrack? = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        try await addAudio(from: original, range: firstRange, at: .zero, to: composition, track: audio)
        try await addAudio(from: own, range: ownRange, at: first, to: composition, track: audio)

        let full = CGRect(origin: .zero, size: remixSize)
        let headInstruction = AVMutableVideoCompositionInstruction()
        headInstruction.timeRange = firstRange
        headInstruction.layerInstructions = [layer(head, target: full, at: .zero)]
        let tailInstruction = AVMutableVideoCompositionInstruction()
        tailInstruction.timeRange = CMTimeRange(start: first, duration: ownDuration)
        tailInstruction.layerInstructions = [layer(tail, target: full, at: first)]

        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = remixSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: 30)
        videoComposition.instructions = [headInstruction, tailInstruction]
        let total: CMTime = CMTimeAdd(first, ownDuration)
        return EditorSource(asset: composition, duration: total.seconds, videoComposition: videoComposition, remix: remix)
    }

    /// บีบไฟล์ Duet / Stitch (ภาพถูกจัดวางไว้แล้วใน videoComposition)
    static func exportComposed(_ source: EditorSource) async throws -> URL {
        let presets: [String] = [AVAssetExportPreset960x540, AVAssetExportPresetMediumQuality, AVAssetExportPresetLowQuality]
        for preset in presets {
            let output: URL = FileManager.default.temporaryDirectory
                .appendingPathComponent("flicko-upload-\(UUID().uuidString).mp4")
            try await export(source.asset, preset: preset, videoComposition: source.videoComposition, to: output)
            let size: Int = (try? FileManager.default.attributesOfItem(atPath: output.path)[.size] as? Int) ?? 0
            if size <= maxUploadBytes {
                return output
            }
            try? FileManager.default.removeItem(at: output)
        }
        throw VideoProcessingError.tooLarge
    }

    private struct PlacedTrack {
        let track: AVMutableCompositionTrack
        let naturalSize: CGSize
        let transform: CGAffineTransform
    }

    private static func addVideo(from asset: AVAsset, range: CMTimeRange, at time: CMTime, to composition: AVMutableComposition) async throws -> PlacedTrack {
        guard let source = try await asset.loadTracks(withMediaType: .video).first,
              let track = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw VideoProcessingError.noVideoTrack
        }
        try track.insertTimeRange(range, of: source, at: time)
        let natural: CGSize = try await source.load(.naturalSize)
        let transform: CGAffineTransform = try await source.load(.preferredTransform)
        return PlacedTrack(track: track, naturalSize: natural, transform: transform)
    }

    private static func addAudio(
        from asset: AVAsset,
        range: CMTimeRange,
        at time: CMTime,
        to composition: AVMutableComposition,
        track: AVMutableCompositionTrack?
    ) async throws {
        guard let source = try await asset.loadTracks(withMediaType: .audio).first else { return }
        let available: CMTimeRange = try await source.load(.timeRange)
        let usable: CMTimeRange = CMTimeRangeGetIntersection(range, otherRange: available)
        guard usable.duration.seconds > 0.05 else { return }
        let target: AVMutableCompositionTrack? = track
            ?? composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        let offset: CMTime = CMTimeAdd(time, CMTimeSubtract(usable.start, range.start))
        try target?.insertTimeRange(usable, of: source, at: offset)
    }

    /// วางคลิปให้เต็มกรอบ target แบบครอปส่วนเกิน (aspect fill) โดยคิดการหมุนของคลิปด้วย
    private static func layer(_ placed: PlacedTrack, target: CGRect, at time: CMTime) -> AVMutableVideoCompositionLayerInstruction {
        let instruction = AVMutableVideoCompositionLayerInstruction(assetTrack: placed.track)
        let displayRect: CGRect = CGRect(origin: .zero, size: placed.naturalSize).applying(placed.transform)
        let oriented: CGAffineTransform = placed.transform
            .concatenating(CGAffineTransform(translationX: -displayRect.minX, y: -displayRect.minY))
        let width: CGFloat = abs(displayRect.width)
        let height: CGFloat = abs(displayRect.height)
        guard width > 0, height > 0 else { return instruction }
        let scale: CGFloat = max(target.width / width, target.height / height)
        let visibleWidth: CGFloat = target.width / scale
        let visibleHeight: CGFloat = target.height / scale
        let cropX: CGFloat = (width - visibleWidth) / 2
        let cropY: CGFloat = (height - visibleHeight) / 2
        let cropInDisplay = CGRect(x: cropX, y: cropY, width: visibleWidth, height: visibleHeight)
        let cropInNatural: CGRect = cropInDisplay.applying(oriented.inverted()).standardized
        let final: CGAffineTransform = oriented
            .concatenating(CGAffineTransform(translationX: -cropX, y: -cropY))
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: target.minX, y: target.minY))
        instruction.setTransform(final, at: time)
        instruction.setCropRectangle(cropInNatural, at: time)
        return instruction
    }
}
