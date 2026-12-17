import AVFoundation
import CoreTransferable
import UIKit
import UniformTypeIdentifiers

/// วิดีโอที่พร้อมตัดต่อ (จากกล้องหลายช่วง หรือจากคลังรูป)
struct EditorSource: Identifiable {
    let id: UUID = UUID()
    let asset: AVAsset
    let duration: Double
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

    /// ตัดช่วง + บีบเป็น mp4 ขนาด 540x960 (ถ้ายังใหญ่เกินจะลดคุณภาพอีกรอบ)
    static func exportForUpload(_ source: EditorSource, start: Double, end: Double) async throws -> URL {
        let range = CMTimeRange(
            start: CMTime(seconds: start, preferredTimescale: 600),
            end: CMTime(seconds: end, preferredTimescale: 600)
        )
        let presets: [String] = [AVAssetExportPreset960x540, AVAssetExportPresetMediumQuality, AVAssetExportPresetLowQuality]
        for preset in presets {
            let output: URL = FileManager.default.temporaryDirectory
                .appendingPathComponent("flicko-upload-\(UUID().uuidString).mp4")
            try await export(source.asset, preset: preset, range: range, to: output)
            let size: Int = (try? FileManager.default.attributesOfItem(atPath: output.path)[.size] as? Int) ?? 0
            if size > 0 && size <= maxUploadBytes {
                return output
            }
            try? FileManager.default.removeItem(at: output)
        }
        throw VideoProcessingError.tooLarge
    }

    private static func export(_ asset: AVAsset, preset: String, range: CMTimeRange, to url: URL) async throws {
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            throw VideoProcessingError.exportFailed("Cannot create export session")
        }
        session.outputURL = url
        session.outputFileType = .mp4
        session.timeRange = range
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
