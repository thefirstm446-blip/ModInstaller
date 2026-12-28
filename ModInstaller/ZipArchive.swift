import Foundation
import Compression

enum ZipArchiveError: LocalizedError {
    case notZip
    case unsupported(String)
    case badEntry(String)

    var errorDescription: String? {
        switch self {
        case .notZip:
            return "ไฟล์นี้ไม่ใช่ ZIP ที่ถูกต้อง"
        case .unsupported(let message):
            return message
        case .badEntry(let name):
            return "ไฟล์ใน ZIP เสียหาย: \(name)"
        }
    }
}

/// Small ZIP reader: reads the central directory and extracts every entry,
/// keeping the folder structure. Supports stored (0) and deflated (8) entries.
enum ZipArchive {
    /// Extracts all files from the ZIP to `destination`. Returns the number of files written.
    static func extract(zipURL: URL, to destination: URL) throws -> Int {
        let data = try Data(contentsOf: zipURL, options: .mappedIfSafe)
        let fm = FileManager.default
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)

        let eocd = try findEndOfCentralDirectory(data)
        let entryCount = Int(u16(data, eocd + 10))
        let cdOffset = Int(u32(data, eocd + 16))

        var offset = cdOffset
        var extracted = 0
        for _ in 0..<entryCount {
            guard offset + 46 <= data.count, u32(data, offset) == 0x02014b50 else {
                throw ZipArchiveError.notZip
            }
            let method = u16(data, offset + 10)
            let compSize = Int(u32(data, offset + 20))
            let uncompSize = Int(u32(data, offset + 24))
            let nameLen = Int(u16(data, offset + 28))
            let extraLen = Int(u16(data, offset + 30))
            let commentLen = Int(u16(data, offset + 32))
            let localOffset = Int(u32(data, offset + 42))
            guard offset + 46 + nameLen <= data.count else { throw ZipArchiveError.notZip }

            let nameRange = (offset + 46)..<(offset + 46 + nameLen)
            let rawName = String(decoding: data.subdata(in: nameRange), as: UTF8.self)
            offset += 46 + nameLen + extraLen + commentLen

            if rawName.hasSuffix("/") || rawName.hasSuffix("\\") {
                let dirPath = try safePath(rawName)
                if !dirPath.isEmpty {
                    try fm.createDirectory(at: destination.appendingPathComponent(dirPath), withIntermediateDirectories: true)
                }
                continue
            }
            let path = try safePath(rawName)
            guard !path.isEmpty else { continue }

            if compSize == 0xFFFF_FFFF || uncompSize == 0xFFFF_FFFF || localOffset == 0xFFFF_FFFF {
                throw ZipArchiveError.unsupported("ไม่รองรับ ZIP64: \(rawName)")
            }
            guard localOffset + 30 <= data.count, u32(data, localOffset) == 0x04034b50 else {
                throw ZipArchiveError.badEntry(rawName)
            }
            let localNameLen = Int(u16(data, localOffset + 26))
            let localExtraLen = Int(u16(data, localOffset + 28))
            let start = localOffset + 30 + localNameLen + localExtraLen
            guard start + compSize <= data.count else { throw ZipArchiveError.badEntry(rawName) }

            let compressed = data.subdata(in: start..<(start + compSize))
            let raw: Data
            switch method {
            case 0:
                raw = compressed
            case 8:
                raw = try inflate(compressed, expected: uncompSize, name: rawName)
            default:
                throw ZipArchiveError.unsupported("ไม่รองรับวิธีบีบอัด ZIP (\(method)): \(rawName)")
            }

            let outURL = destination.appendingPathComponent(path)
            try fm.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: outURL.path) {
                try fm.removeItem(at: outURL)
            }
            try raw.write(to: outURL, options: [])
            extracted += 1
        }
        return extracted
    }

    // MARK: - ZIP parsing helpers

    private static func findEndOfCentralDirectory(_ data: Data) throws -> Int {
        let base = data.startIndex
        guard data.count >= 22 else { throw ZipArchiveError.notZip }
        let lowest = max(0, data.count - 65557)
        var i = data.count - 22
        while i >= lowest {
            if data[base + i] == 0x50, data[base + i + 1] == 0x4b,
               data[base + i + 2] == 0x05, data[base + i + 3] == 0x06 {
                return i
            }
            i -= 1
        }
        throw ZipArchiveError.notZip
    }

    private static func u16(_ data: Data, _ offset: Int) -> UInt16 {
        let b = data.startIndex + offset
        return UInt16(data[b]) | (UInt16(data[b + 1]) << 8)
    }

    private static func u32(_ data: Data, _ offset: Int) -> UInt32 {
        let b = data.startIndex + offset
        return UInt32(data[b])
            | (UInt32(data[b + 1]) << 8)
            | (UInt32(data[b + 2]) << 16)
            | (UInt32(data[b + 3]) << 24)
    }

    /// Rejects entries that would leave the destination folder.
    private static func safePath(_ rawName: String) throws -> String {
        let normalized = rawName.replacingOccurrences(of: "\\", with: "/")
        if normalized.hasPrefix("/") { throw ZipArchiveError.badEntry(rawName) }
        var parts: [String] = []
        for part in normalized.split(separator: "/").map(String.init) {
            if part.isEmpty || part == "." { continue }
            if part == ".." || part.contains(":") { throw ZipArchiveError.badEntry(rawName) }
            parts.append(part)
        }
        return parts.joined(separator: "/")
    }

    // MARK: - Raw DEFLATE (Compression framework)

    private static func inflate(_ input: Data, expected: Int, name: String) throws -> Data {
        if input.isEmpty { return Data() }
        let stream = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
        defer { stream.deallocate() }
        guard compression_stream_init(stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK else {
            throw ZipArchiveError.unsupported("แตกไฟล์ ZIP ไม่ได้: \(name)")
        }
        defer { compression_stream_destroy(stream) }

        let chunk = 64 * 1024
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: chunk)
        defer { buffer.deallocate() }

        var output = Data()
        output.reserveCapacity(max(min(expected, 1 << 24), 64))
        var failed = false

        input.withUnsafeBytes { rawBuffer in
            guard let base = rawBuffer.bindMemory(to: UInt8.self).baseAddress else { return }
            stream.pointee.src_ptr = base
            stream.pointee.src_size = input.count
            var status = COMPRESSION_STATUS_OK
            repeat {
                stream.pointee.dst_ptr = buffer
                stream.pointee.dst_size = chunk
                status = compression_stream_process(stream, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
                if status == COMPRESSION_STATUS_ERROR {
                    failed = true
                    break
                }
                let produced = chunk - stream.pointee.dst_size
                if produced > 0 {
                    output.append(buffer, count: produced)
                }
                if status == COMPRESSION_STATUS_OK && produced == 0 && stream.pointee.src_size == 0 {
                    break
                }
            } while status == COMPRESSION_STATUS_OK
        }

        if failed { throw ZipArchiveError.badEntry(name) }
        if expected > 0 && output.count != expected {
            throw ZipArchiveError.badEntry(name)
        }
        return output
    }
}
