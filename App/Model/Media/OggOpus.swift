import AudioToolbox
import Foundation

/// Converts between Ogg Opus, the format of WhatsApp voice messages, and the CAF container iOS can record and play.
/// Both hold the same Opus packets, so nothing is re-encoded and no quality is lost.
enum OggOpus {
    struct FormatError: LocalizedError {
        var errorDescription: String? { "This voice message can't be read." }
    }

    struct Stream: Equatable {
        var packets: [Data]
        var channels: Int
        /// Samples at 48 kHz to skip at the start.
        var preSkip: Int
    }

    static func cafFile(fromOgg ogg: Data, to url: URL) throws {
        let stream = try parse(ogg)
        guard let first = stream.packets.first else { throw FormatError() }
        var format = AudioStreamBasicDescription(
            mSampleRate: 48000, mFormatID: kAudioFormatOpus, mFormatFlags: 0, mBytesPerPacket: 0,
            mFramesPerPacket: UInt32(frames(in: first)), mBytesPerFrame: 0,
            mChannelsPerFrame: UInt32(stream.channels), mBitsPerChannel: 0, mReserved: 0)
        var file: AudioFileID?
        try check(AudioFileCreateWithURL(url as CFURL, kAudioFileCAFType, &format, .eraseFile, &file))
        guard let file else { throw FormatError() }
        defer { AudioFileClose(file) }

        var bytes = Data()
        let descriptions = stream.packets.map { packet in
            defer { bytes.append(packet) }
            return AudioStreamPacketDescription(mStartOffset: Int64(bytes.count), mVariableFramesInPacket: 0,
                                                mDataByteSize: UInt32(packet.count))
        }
        var count = UInt32(descriptions.count)
        try bytes.withUnsafeBytes { buffer in
            try check(AudioFileWritePackets(file, false, UInt32(buffer.count), descriptions, 0, &count, buffer.baseAddress!))
        }
    }

    static func ogg(fromCAF url: URL) throws -> Data {
        var file: AudioFileID?
        try check(AudioFileOpenURL(url as CFURL, .readPermission, 0, &file))
        guard let file else { throw FormatError() }
        defer { AudioFileClose(file) }

        var format = AudioStreamBasicDescription()
        try property(file, kAudioFilePropertyDataFormat, &format)
        guard format.mFormatID == kAudioFormatOpus else { throw FormatError() }
        var packetCount: UInt64 = 0
        try property(file, kAudioFilePropertyAudioDataPacketCount, &packetCount)
        var maxSize: UInt32 = 0
        try property(file, kAudioFilePropertyPacketSizeUpperBound, &maxSize)
        var table = AudioFilePacketTableInfo()
        let hasTable = (try? property(file, kAudioFilePropertyPacketTableInfo, &table)) != nil
        // CAF counts priming in the file's own sample rate; Opus always counts at 48 kHz.
        let preSkip = hasTable ? Int(Double(table.mPrimingFrames) * 48000 / format.mSampleRate) : 312

        var packets: [Data] = []
        var buffer = [UInt8](repeating: 0, count: Int(maxSize))
        for index in 0..<Int64(packetCount) {
            var size = maxSize
            var count: UInt32 = 1
            var description = AudioStreamPacketDescription()
            try check(AudioFileReadPacketData(file, false, &size, &description, index, &count, &buffer))
            guard count == 1 else { break }
            packets.append(Data(buffer[0..<Int(size)]))
        }
        return write(Stream(packets: packets, channels: Int(format.mChannelsPerFrame), preSkip: preSkip))
    }

    // MARK: - Ogg

    static func parse(_ data: Data) throws -> Stream {
        let bytes = [UInt8](data)
        var position = 0
        var packets: [Data] = []
        var partial = Data()
        while position + 27 <= bytes.count {
            guard bytes[position..<position + 4].elementsEqual("OggS".utf8) else { throw FormatError() }
            let segmentCount = Int(bytes[position + 26])
            let tableStart = position + 27
            var body = tableStart + segmentCount
            guard body <= bytes.count else { throw FormatError() }
            for size in bytes[tableStart..<body].map({ Int($0) }) {
                // A file cut short still plays up to the cut.
                guard body + size <= bytes.count else {
                    body = bytes.count
                    break
                }
                partial.append(contentsOf: bytes[body..<body + size])
                body += size
                // A segment shorter than 255 bytes ends its packet.
                if size < 255 {
                    packets.append(partial)
                    partial = Data()
                }
            }
            position = body
        }
        guard packets.count > 2, let head = packets.first.map([UInt8].init), head.count >= 19,
              head.prefix(8).elementsEqual("OpusHead".utf8) else { throw FormatError() }
        return Stream(packets: packets.dropFirst(2).filter { !$0.isEmpty }, channels: Int(head[9]),
                      preSkip: Int(head[10]) | Int(head[11]) << 8)
    }

    static func write(_ stream: Stream) -> Data {
        var head = Data("OpusHead".utf8)
        head.append(contentsOf: [1, UInt8(stream.channels)])
        head.appendLittleEndian(UInt16(stream.preSkip))
        head.appendLittleEndian(UInt32(48000))
        head.append(contentsOf: [0, 0, 0])
        var tags = Data("OpusTags".utf8)
        tags.appendLittleEndian(UInt32(3))
        tags.append(contentsOf: "Pip".utf8)
        tags.appendLittleEndian(UInt32(0))

        let serial = UInt32.random(in: 1 ... .max)
        var result = page([head], flags: 2, granule: 0, serial: serial, sequence: 0)
        result += page([tags], flags: 0, granule: 0, serial: serial, sequence: 1)

        var sequence: UInt32 = 2
        var granule: UInt64 = 0
        var index = 0
        while index < stream.packets.count {
            // A page holds at most 255 segments; about a second of audio keeps seeking precise.
            var group: [Data] = []
            var segments = 0
            while index < stream.packets.count, group.count < 50,
                  segments + stream.packets[index].count / 255 + 1 <= 255 {
                let packet = stream.packets[index]
                group.append(packet)
                segments += packet.count / 255 + 1
                granule += UInt64(frames(in: packet))
                index += 1
            }
            guard !group.isEmpty else { break }
            result += page(group, flags: index == stream.packets.count ? 4 : 0, granule: granule, serial: serial, sequence: sequence)
            sequence += 1
        }
        return result
    }

    private static func page(_ packets: [Data], flags: UInt8, granule: UInt64, serial: UInt32, sequence: UInt32) -> Data {
        var segments: [UInt8] = []
        for packet in packets {
            segments += [UInt8](repeating: 255, count: packet.count / 255)
            segments.append(UInt8(packet.count % 255))
        }
        var page = Data("OggS".utf8)
        page.append(contentsOf: [0, flags])
        page.appendLittleEndian(granule)
        page.appendLittleEndian(serial)
        page.appendLittleEndian(sequence)
        page.appendLittleEndian(UInt32(0))
        page.append(UInt8(segments.count))
        page.append(contentsOf: segments)
        packets.forEach { page.append($0) }
        withUnsafeBytes(of: checksum(page).littleEndian) { page.replaceSubrange(22..<26, with: $0) }
        return page
    }

    private static let checksumTable: [UInt32] = (0..<256).map { index in
        (0..<8).reduce(UInt32(index) << 24) { value, _ in value & 0x8000_0000 != 0 ? value << 1 ^ 0x04C1_1DB7 : value << 1 }
    }

    private static func checksum(_ data: Data) -> UInt32 {
        data.reduce(0) { $0 << 8 ^ checksumTable[Int(UInt8($0 >> 24) ^ $1)] }
    }

    /// Length of an Opus packet in 48 kHz samples, from its first bytes (RFC 6716, section 3.1).
    static func frames(in packet: Data) -> Int {
        guard let first = packet.first else { return 0 }
        let config = Int(first >> 3)
        let size = switch config {
        case 0..<12: [480, 960, 1920, 2880][config % 4]
        case 12..<16: [480, 960][config % 2]
        default: [120, 240, 480, 960][config % 4]
        }
        switch first & 3 {
        case 0: return size
        case 1, 2: return size * 2
        default: return packet.count > 1 ? size * Int(packet[packet.startIndex + 1] & 0x3F) : size
        }
    }

    // MARK: - Helpers

    private static func check(_ status: OSStatus) throws {
        guard status == noErr else { throw FormatError() }
    }

    private static func property<T>(_ file: AudioFileID, _ id: AudioFilePropertyID, _ value: inout T) throws {
        var size = UInt32(MemoryLayout<T>.size)
        try withUnsafeMutablePointer(to: &value) { try check(AudioFileGetProperty(file, id, &size, $0)) }
    }
}

private extension Data {
    mutating func appendLittleEndian(_ value: some FixedWidthInteger) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}
