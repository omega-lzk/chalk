import Foundation

/// Cifratura "Standard" dei PDF (RC4, V1/V2, revisioni 2 e 3) con la password per aprire vuota: è quella degli orari che
/// vietano solo la copia. PDFKit la gestisce da solo; qui serve al lettore portabile. Non copre AES (V4/V5): in quel caso
/// `PortablePDF` segnala l'errore invece di restituire un orario vuoto.
enum PDFCrypto {
    static func md5(_ message: [UInt8]) -> [UInt8] {
        let shifts: [UInt32] = [7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
                                5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
                                4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
                                6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21]
        let constants: [UInt32] = (0..<64).map { UInt32((abs(sin(Double($0 + 1))) * 4294967296.0).rounded(.down)) }
        var a0: UInt32 = 0x67452301, b0: UInt32 = 0xefcdab89, c0: UInt32 = 0x98badcfe, d0: UInt32 = 0x10325476

        var data = message
        data.append(0x80)
        while data.count % 64 != 56 { data.append(0) }
        let bitLength = UInt64(message.count) &* 8
        for i in 0..<8 { data.append(UInt8((bitLength >> (8 * UInt64(i))) & 0xff)) }

        for chunk in stride(from: 0, to: data.count, by: 64) {
            let words: [UInt32] = (0..<16).map { i in
                let o = chunk + i * 4
                return UInt32(data[o]) | UInt32(data[o + 1]) << 8 | UInt32(data[o + 2]) << 16 | UInt32(data[o + 3]) << 24
            }
            var a = a0, b = b0, c = c0, d = d0
            for i in 0..<64 {
                var f: UInt32
                var g: Int
                switch i {
                case 0..<16: f = (b & c) | (~b & d); g = i
                case 16..<32: f = (d & b) | (~d & c); g = (5 * i + 1) % 16
                case 32..<48: f = b ^ c ^ d; g = (3 * i + 5) % 16
                default: f = c ^ (b | ~d); g = (7 * i) % 16
                }
                f = f &+ a &+ constants[i] &+ words[g]
                a = d; d = c; c = b
                b = b &+ ((f << shifts[i]) | (f >> (32 - shifts[i])))
            }
            a0 = a0 &+ a; b0 = b0 &+ b; c0 = c0 &+ c; d0 = d0 &+ d
        }
        return [a0, b0, c0, d0].flatMap { word in (0..<4).map { UInt8((word >> (8 * UInt32($0))) & 0xff) } }
    }

    static func rc4(key: [UInt8], data: [UInt8]) -> [UInt8] {
        guard !key.isEmpty else { return data }
        var s = [UInt8](0...255)
        var j = 0
        for i in 0..<256 {
            j = (j + Int(s[i]) + Int(key[i % key.count])) & 255
            s.swapAt(i, j)
        }
        var out = [UInt8](); out.reserveCapacity(data.count)
        var i = 0
        j = 0
        for byte in data {
            i = (i + 1) & 255
            j = (j + Int(s[i])) & 255
            s.swapAt(i, j)
            out.append(byte ^ s[(Int(s[i]) + Int(s[j])) & 255])
        }
        return out
    }

    /// Chiave di file e chiavi per oggetto del gestore Standard con password vuota.
    struct Decryptor {
        private let key: [UInt8]

        private static let padding: [UInt8] = [
            0x28, 0xBF, 0x4E, 0x5E, 0x4E, 0x75, 0x8A, 0x41, 0x64, 0x00, 0x4E, 0x56, 0xFF, 0xFA, 0x01, 0x08,
            0x2E, 0x2E, 0x00, 0xB6, 0xD0, 0x68, 0x3E, 0x80, 0x2F, 0x0C, 0xA9, 0xFE, 0x64, 0x53, 0x69, 0x7A]

        /// `nil` se il gestore non è quello che sappiamo leggere.
        init?(encrypt: [String: PDFValue], id: [UInt8]) {
            guard encrypt["Filter"]?.name == "Standard",
                  case .number(let v)? = encrypt["V"], v == 1 || v == 2,
                  case .number(let r)? = encrypt["R"], r == 2 || r == 3,
                  case .string(let owner)? = encrypt["O"], owner.count >= 32,
                  case .number(let p)? = encrypt["P"] else { return nil }
            let length = v == 1 ? 40 : Int(encrypt["Length"]?.double ?? 40)
            guard length >= 40, length <= 128, length % 8 == 0 else { return nil }
            let size = length / 8
            let permissions = UInt32(truncatingIfNeeded: Int64(p))
            var input = Decryptor.padding + owner.prefix(32)
            input += (0..<4).map { UInt8((permissions >> (8 * UInt32($0))) & 0xff) }
            input += id
            var hash = PDFCrypto.md5(input)
            if r == 3 { for _ in 0..<50 { hash = PDFCrypto.md5(Array(hash.prefix(size))) } }
            key = Array(hash.prefix(size))
        }

        func decrypt(_ data: [UInt8], object: Int, generation: Int) -> [UInt8] {
            var input = key
            input += [UInt8(object & 255), UInt8((object >> 8) & 255), UInt8((object >> 16) & 255)]
            input += [UInt8(generation & 255), UInt8((generation >> 8) & 255)]
            return PDFCrypto.rc4(key: Array(PDFCrypto.md5(input).prefix(min(key.count + 5, 16))), data: data)
        }
    }
}
