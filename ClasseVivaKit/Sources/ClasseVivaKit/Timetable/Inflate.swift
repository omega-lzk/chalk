import Foundation

/// Decompressione zlib/deflate (RFC 1950/1951) senza dipendenze: serve a leggere i PDF dove non c'è PDFKit.
enum Inflate {
    struct Failure: Error {}

    static func zlib(_ data: [UInt8]) throws -> [UInt8] {
        guard data.count > 2, data[0] & 0x0f == 8 else { throw Failure() }
        return try raw(Array(data[2...]))
    }

    static func raw(_ input: [UInt8]) throws -> [UInt8] {
        var reader = BitReader(data: input)
        var out: [UInt8] = []
        var final = false
        repeat {
            final = try reader.bits(1) == 1
            switch try reader.bits(2) {
            case 0:
                reader.alignToByte()
                guard reader.pos + 4 <= input.count else { throw Failure() }
                let length = Int(input[reader.pos]) | Int(input[reader.pos + 1]) << 8
                reader.pos += 4
                guard reader.pos + length <= input.count else { throw Failure() }
                out.append(contentsOf: input[reader.pos..<reader.pos + length])
                reader.pos += length
            case 1:
                try codes(&reader, &out, fixedLiterals, fixedDistances)
            case 2:
                let (literals, distances) = try dynamicTables(&reader)
                try codes(&reader, &out, literals, distances)
            default:
                throw Failure()
            }
        } while !final
        return out
    }

    // MARK: Interni

    private struct BitReader {
        let data: [UInt8]
        var pos = 0
        var bit = 0

        mutating func bits(_ count: Int) throws -> Int {
            var value = 0
            for k in 0..<count {
                guard pos < data.count else { throw Failure() }
                value |= Int((data[pos] >> UInt8(bit)) & 1) << k
                bit += 1
                if bit == 8 { bit = 0; pos += 1 }
            }
            return value
        }

        mutating func alignToByte() {
            if bit != 0 { bit = 0; pos += 1 }
        }
    }

    private struct Huffman {
        var counts = [Int](repeating: 0, count: 16)
        var symbols: [Int]

        init(lengths: [Int]) {
            symbols = [Int](repeating: 0, count: lengths.count)
            for length in lengths { counts[length] += 1 }
            counts[0] = 0
            var offsets = [Int](repeating: 0, count: 16)
            for length in 1..<15 { offsets[length + 1] = offsets[length] + counts[length] }
            for (symbol, length) in lengths.enumerated() where length != 0 {
                symbols[offsets[length]] = symbol
                offsets[length] += 1
            }
        }

        func decode(_ reader: inout BitReader) throws -> Int {
            var code = 0, first = 0, index = 0
            for length in 1...15 {
                code |= try reader.bits(1)
                let count = counts[length]
                if code - count < first { return symbols[index + (code - first)] }
                index += count
                first += count
                first <<= 1
                code <<= 1
            }
            throw Failure()
        }
    }

    private static let lengthBase = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]
    private static let lengthExtra = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]
    private static let distanceBase = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577]
    private static let distanceExtra = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]

    private static let fixedLiterals = Huffman(lengths: (0..<288).map { $0 < 144 ? 8 : $0 < 256 ? 9 : $0 < 280 ? 7 : 8 })
    private static let fixedDistances = Huffman(lengths: [Int](repeating: 5, count: 30))

    private static func codes(_ reader: inout BitReader, _ out: inout [UInt8], _ literals: Huffman, _ distances: Huffman) throws {
        while true {
            let symbol = try literals.decode(&reader)
            if symbol < 256 {
                out.append(UInt8(symbol))
            } else if symbol == 256 {
                return
            } else {
                let index = symbol - 257
                guard index < lengthBase.count else { throw Failure() }
                let length = lengthBase[index] + (try reader.bits(lengthExtra[index]))
                let slot = try distances.decode(&reader)
                guard slot < distanceBase.count else { throw Failure() }
                let distance = distanceBase[slot] + (try reader.bits(distanceExtra[slot]))
                guard distance <= out.count else { throw Failure() }
                for _ in 0..<length { out.append(out[out.count - distance]) }
            }
        }
    }

    private static func dynamicTables(_ reader: inout BitReader) throws -> (Huffman, Huffman) {
        let literalCount = try reader.bits(5) + 257
        let distanceCount = try reader.bits(5) + 1
        let codeLengthCount = try reader.bits(4) + 4
        guard literalCount <= 286, distanceCount <= 30 else { throw Failure() }
        let order = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]
        var codeLengths = [Int](repeating: 0, count: 19)
        for i in 0..<codeLengthCount { codeLengths[order[i]] = try reader.bits(3) }
        let lengthCode = Huffman(lengths: codeLengths)
        var lengths: [Int] = []
        while lengths.count < literalCount + distanceCount {
            let symbol = try lengthCode.decode(&reader)
            if symbol < 16 {
                lengths.append(symbol)
            } else {
                var value = 0, repeats = 0
                switch symbol {
                case 16:
                    guard let last = lengths.last else { throw Failure() }
                    value = last
                    repeats = 3 + (try reader.bits(2))
                case 17: repeats = 3 + (try reader.bits(3))
                default: repeats = 11 + (try reader.bits(7))
                }
                lengths.append(contentsOf: [Int](repeating: value, count: repeats))
            }
        }
        guard lengths.count == literalCount + distanceCount else { throw Failure() }
        return (Huffman(lengths: Array(lengths[..<literalCount])), Huffman(lengths: Array(lengths[literalCount...])))
    }
}
