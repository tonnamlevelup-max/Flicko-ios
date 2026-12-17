import CryptoKit
import Foundation

/// แคชวิดีโอบนเครื่อง (Caches/flicko-videos สูงสุด 300 MB ลบไฟล์ที่ไม่ได้ใช้นานที่สุดก่อน)
/// - คลิปถัดไปในฟีดถูกดาวน์โหลดเก็บไว้ล่วงหน้า แล้วเล่นจากไฟล์ในเครื่อง
/// - ดูซ้ำไม่ต้องดึงจาก Supabase อีก = ลื่นขึ้นและประหยัดโควตา egress
actor VideoCache {
    static let shared = VideoCache()

    private static let maxBytes: Int64 = 300 * 1024 * 1024

    private var inFlight: [URL: Task<URL?, Never>] = [:]

    nonisolated static var directory: URL {
        let base: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("flicko-videos", isDirectory: true)
    }

    nonisolated static func fileURL(for remote: URL) -> URL {
        let digest = SHA256.hash(data: Data(remote.absoluteString.utf8))
        let name: String = digest.map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(name).appendingPathExtension("mp4")
    }

    /// ไฟล์ในแคช (ถ้ามี) เรียกได้จากทุก thread
    nonisolated static func cachedFile(for remote: URL) -> URL? {
        guard !remote.isFileURL else { return remote }
        let file: URL = fileURL(for: remote)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        // อัปเดตเวลาใช้งานล่าสุด เพื่อให้ LRU ลบไฟล์ที่ไม่ได้ดูนานก่อน
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
        return file
    }

    /// ดาวน์โหลดเก็บไว้ (ถ้ายังไม่มี) คืนไฟล์ในเครื่อง หรือ nil ถ้าล้มเหลว
    func prefetch(_ remote: URL) async -> URL? {
        if remote.isFileURL { return remote }
        if let file = VideoCache.cachedFile(for: remote) { return file }
        if let running = inFlight[remote] { return await running.value }

        let task = Task<URL?, Never> {
            do {
                let (temp, response) = try await URLSession.shared.download(from: remote)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    try? FileManager.default.removeItem(at: temp)
                    return nil
                }
                let dir: URL = VideoCache.directory
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let target: URL = VideoCache.fileURL(for: remote)
                try? FileManager.default.removeItem(at: target)
                try FileManager.default.moveItem(at: temp, to: target)
                return target
            } catch {
                return nil
            }
        }
        inFlight[remote] = task
        let result: URL? = await task.value
        inFlight[remote] = nil
        if result != nil { trim() }
        return result
    }

    /// ขนาดแคชทั้งหมด (ไบต์)
    func sizeBytes() -> Int64 {
        entries().reduce(Int64(0)) { total, entry in total + entry.size }
    }

    func clear() {
        try? FileManager.default.removeItem(at: VideoCache.directory)
    }

    private struct Entry {
        let url: URL
        let size: Int64
        let date: Date
    }

    private func entries() -> [Entry] {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
        let files: [URL] = (try? FileManager.default.contentsOfDirectory(
            at: VideoCache.directory,
            includingPropertiesForKeys: keys
        )) ?? []
        return files.map { file in
            let values = try? file.resourceValues(forKeys: Set(keys))
            let size: Int64 = Int64(values?.fileSize ?? 0)
            let date: Date = values?.contentModificationDate ?? Date.distantPast
            return Entry(url: file, size: size, date: date)
        }
    }

    private func trim() {
        var all: [Entry] = entries().sorted { $0.date < $1.date }
        var total: Int64 = all.reduce(Int64(0)) { sum, entry in sum + entry.size }
        while total > VideoCache.maxBytes, !all.isEmpty {
            let oldest: Entry = all.removeFirst()
            try? FileManager.default.removeItem(at: oldest.url)
            total -= oldest.size
        }
    }
}
