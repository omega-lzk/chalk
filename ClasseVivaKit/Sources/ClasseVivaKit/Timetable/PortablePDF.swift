import Foundation

/// Lettore di testo con posizioni per i PDF d'orario, in Swift puro: dove non c'è PDFKit (Android) fa la sua parte.
/// Copre quello che serve: oggetti in chiaro (anche senza tabella xref), flussi Flate, font semplici (MacRoman, WinAnsi)
/// e Type0 con `ToUnicode`. Non copre oggetti compressi (`ObjStm`), cifratura né `/Differences`: in quei casi
/// restituisce meno testo e il chiamante vede "nessuna griglia".
enum PortablePDF {
    struct Failure: Error {}

    /// Le pagine nell'ordine del documento, ognuna con i suoi pezzi di testo già ripuliti (`TextRun.normalize`).
    static func pages(of data: Data) throws -> [[TextRun]] {
        let file = try PDFFile(bytes: [UInt8](data))
        return file.pageObjects().map { page in
            var runs: [TextRun] = []
            let fonts = file.fonts(for: page)
            for content in file.contentStreams(of: page) {
                var interpreter = TextInterpreter(fonts: fonts)
                runs += interpreter.run(content)
            }
            let joined = TextRun.normalize(runs, joinWords: true)
            // Le etichette delle classi ("3I G.C.") stanno a sinistra della griglia, con una spaziatura più larga.
            guard let grid = Grid(runs: joined), let edge = grid.columns.map(\.minX).min() else { return joined }
            let left = joined.filter { $0.rect.maxX <= edge }
            let rest = joined.filter { $0.rect.maxX > edge }
            return TextRun.order(TextRun.normalize(left, joinWords: true, joinFactor: 0.7) + rest)
        }
    }
}

// MARK: - Oggetti PDF

indirect enum PDFValue {
    case null, bool(Bool), number(Double), name(String), string([UInt8]), array([PDFValue])
    case dict([String: PDFValue]), ref(Int), stream([String: PDFValue], [UInt8])

    var dict: [String: PDFValue]? {
        switch self {
        case .dict(let d), .stream(let d, _): return d
        default: return nil
        }
    }
    var array: [PDFValue]? { if case .array(let a) = self { return a } else { return nil } }
    var name: String? { if case .name(let n) = self { return n } else { return nil } }
    var double: Double? { if case .number(let n) = self { return n } else { return nil } }
}

struct PDFParser {
    let bytes: [UInt8]
    var i = 0

    init(bytes: [UInt8], at start: Int = 0) { self.bytes = bytes; i = start }

    static func isSpace(_ c: UInt8) -> Bool { c == 32 || c == 10 || c == 13 || c == 9 || c == 12 || c == 0 }
    static func isDelimiter(_ c: UInt8) -> Bool { "()<>[]{}/%".utf8.contains(c) }
    static func isRegular(_ c: UInt8) -> Bool { !isSpace(c) && !isDelimiter(c) }

    var atEnd: Bool { i >= bytes.count }

    mutating func skipSpace() {
        while i < bytes.count {
            if PDFParser.isSpace(bytes[i]) { i += 1 }
            else if bytes[i] == 37 { while i < bytes.count, bytes[i] != 10, bytes[i] != 13 { i += 1 } }
            else { break }
        }
    }

    mutating func token() -> String {
        let start = i
        while i < bytes.count, PDFParser.isRegular(bytes[i]) { i += 1 }
        return String(decoding: bytes[start..<i], as: UTF8.self)
    }

    mutating func value() throws -> PDFValue {
        skipSpace()
        guard i < bytes.count else { throw PortablePDF.Failure() }
        switch bytes[i] {
        case 47: i += 1; return .name(nameBody())
        case 40: return .string(literalString())
        case 60:
            if i + 1 < bytes.count, bytes[i + 1] == 60 { i += 2; return try dictionary() }
            return .string(hexString())
        case 91:
            i += 1
            var items: [PDFValue] = []
            while true {
                skipSpace()
                guard i < bytes.count else { throw PortablePDF.Failure() }
                if bytes[i] == 93 { i += 1; break }
                items.append(try value())
            }
            return .array(items)
        case 43, 45, 46, 48...57:
            let text = token()
            guard let number = Double(text) else { return .null }
            if !text.contains("."), number >= 0, let reference = tryReference() { return .ref(reference) }
            return .number(number)
        default:
            let word = token()
            if word.isEmpty { i += 1; throw PortablePDF.Failure() }
            switch word {
            case "true": return .bool(true)
            case "false": return .bool(false)
            default: return .null
            }
        }
    }

    /// Dopo un intero: " 0 R" → numero dell'oggetto.
    private mutating func tryReference() -> Int? {
        let saved = i
        var j = i
        while j < bytes.count, PDFParser.isSpace(bytes[j]) { j += 1 }
        let genStart = j
        while j < bytes.count, bytes[j] >= 48, bytes[j] <= 57 { j += 1 }
        guard j > genStart else { return nil }
        while j < bytes.count, PDFParser.isSpace(bytes[j]) { j += 1 }
        guard j < bytes.count, bytes[j] == 82, j + 1 >= bytes.count || !PDFParser.isRegular(bytes[j + 1]) else { i = saved; return nil }
        i = j + 1
        // Il numero dell'oggetto è il token appena letto: lo ricaviamo all'indietro.
        var k = saved - 1
        while k >= 0, bytes[k] >= 48, bytes[k] <= 57 { k -= 1 }
        return Int(String(decoding: bytes[(k + 1)..<saved], as: UTF8.self))
    }

    private mutating func nameBody() -> String {
        var out: [UInt8] = []
        while i < bytes.count, PDFParser.isRegular(bytes[i]) {
            if bytes[i] == 35, i + 2 < bytes.count, let v = UInt8(String(decoding: bytes[i + 1...i + 2], as: UTF8.self), radix: 16) {
                out.append(v); i += 3
            } else { out.append(bytes[i]); i += 1 }
        }
        return String(decoding: out, as: UTF8.self)
    }

    private mutating func literalString() -> [UInt8] {
        i += 1
        var depth = 1
        var out: [UInt8] = []
        while i < bytes.count {
            let c = bytes[i]; i += 1
            if c == 92, i < bytes.count {
                let e = bytes[i]; i += 1
                switch e {
                case 110: out.append(10)
                case 114: out.append(13)
                case 116: out.append(9)
                case 98: out.append(8)
                case 102: out.append(12)
                case 48...55:
                    var v = Int(e - 48)
                    var n = 1
                    while n < 3, i < bytes.count, bytes[i] >= 48, bytes[i] <= 55 { v = v * 8 + Int(bytes[i] - 48); i += 1; n += 1 }
                    out.append(UInt8(v & 255))
                case 10: break
                case 13: if i < bytes.count, bytes[i] == 10 { i += 1 }
                default: out.append(e)
                }
            } else if c == 40 { depth += 1; out.append(c) }
            else if c == 41 { depth -= 1; if depth == 0 { break }; out.append(c) }
            else { out.append(c) }
        }
        return out
    }

    private mutating func hexString() -> [UInt8] {
        i += 1
        var digits: [UInt8] = []
        while i < bytes.count, bytes[i] != 62 {
            if let v = UInt8(String(UnicodeScalar(bytes[i])), radix: 16) { digits.append(v) }
            i += 1
        }
        i += 1
        if digits.count % 2 == 1 { digits.append(0) }
        return stride(from: 0, to: digits.count, by: 2).map { digits[$0] << 4 | digits[$0 + 1] }
    }

    private mutating func dictionary() throws -> PDFValue {
        var entries: [String: PDFValue] = [:]
        while true {
            skipSpace()
            guard i < bytes.count else { throw PortablePDF.Failure() }
            if bytes[i] == 62 { i += 2; break }
            guard bytes[i] == 47 else { i += 1; continue }
            i += 1
            let key = nameBody()
            entries[key] = try value()
        }
        return .dict(entries)
    }
}

// MARK: - File

struct PDFFile {
    let bytes: [UInt8]
    private(set) var objects: [Int: PDFValue] = [:]
    private var generations: [Int: Int] = [:]

    /// Cerca "N G obj" in tutto il file, senza fidarsi della tabella xref (che può mancare o essere sbagliata).
    init(bytes: [UInt8]) throws {
        self.bytes = bytes
        guard bytes.starts(with: Array("%PDF".utf8)) || bytes.prefix(1024).contains(37) else { throw PortablePDF.Failure() }
        var i = 0
        let marker = Array("obj".utf8)
        while i + 3 <= bytes.count {
            guard bytes[i] == marker[0], bytes[i + 1] == marker[1], bytes[i + 2] == marker[2],
                  i > 0, PDFParser.isSpace(bytes[i - 1]),
                  i + 3 == bytes.count || !PDFParser.isRegular(bytes[i + 3]),
                  let (number, generation) = PDFFile.objectNumber(before: i, in: bytes) else { i += 1; continue }
            var parser = PDFParser(bytes: bytes, at: i + 3)
            guard let object = try? PDFFile.object(&parser) else { i += 3; continue }
            objects[number] = object
            generations[number] = generation
            i = max(parser.i, i + 3)
        }
        guard !objects.isEmpty else { throw PortablePDF.Failure() }
        try decryptStreamsIfNeeded()
    }

    /// Se il file è cifrato (gestore Standard RC4, password vuota) decifra i flussi; altrimenti lo dichiara non leggibile.
    private mutating func decryptStreamsIfNeeded() throws {
        guard let trailer = PDFFile.trailer(in: bytes), let reference = trailer["Encrypt"] else { return }
        var encryptNumber: Int?
        var dictionary: [String: PDFValue]?
        if case .ref(let number) = reference { encryptNumber = number; dictionary = objects[number]?.dict } else { dictionary = reference.dict }
        guard let dictionary, case .array(let ids)? = trailer["ID"], case .string(let id)? = ids.first,
              let decryptor = PDFCrypto.Decryptor(encrypt: dictionary, id: id) else { throw PortablePDF.Failure() }
        for (number, value) in objects where number != encryptNumber {
            guard case .stream(let dict, let raw) = value, dict["Type"]?.name != "XRef" else { continue }
            objects[number] = .stream(dict, decryptor.decrypt(raw, object: number, generation: generations[number] ?? 0))
        }
    }

    /// L'ultimo `trailer << … >>` del file.
    private static func trailer(in bytes: [UInt8]) -> [String: PDFValue]? {
        let word = Array("trailer".utf8)
        var i = bytes.count - word.count
        while i >= 0 {
            if bytes[i] == word[0], Array(bytes[i..<i + word.count]) == word {
                var parser = PDFParser(bytes: bytes, at: i + word.count)
                return (try? parser.value())?.dict
            }
            i -= 1
        }
        return nil
    }

    private static func objectNumber(before index: Int, in bytes: [UInt8]) -> (Int, Int)? {
        var j = index - 1
        while j >= 0, PDFParser.isSpace(bytes[j]) { j -= 1 }
        let genEnd = j
        let genStart: Int
        while j >= 0, bytes[j] >= 48, bytes[j] <= 57 { j -= 1 }
        guard j < genEnd else { return nil }
        genStart = j + 1
        while j >= 0, PDFParser.isSpace(bytes[j]) { j -= 1 }
        let numEnd = j
        while j >= 0, bytes[j] >= 48, bytes[j] <= 57 { j -= 1 }
        guard j < numEnd else { return nil }
        guard let number = Int(String(decoding: bytes[(j + 1)...numEnd], as: UTF8.self)),
              let generation = Int(String(decoding: bytes[genStart...genEnd], as: UTF8.self)) else { return nil }
        return (number, generation)
    }

    private static func object(_ parser: inout PDFParser) throws -> PDFValue {
        let value = try parser.value()
        guard case .dict(let dictionary) = value else { return value }
        parser.skipSpace()
        let keyword = Array("stream".utf8)
        guard parser.i + 6 <= parser.bytes.count, Array(parser.bytes[parser.i..<parser.i + 6]) == keyword else { return value }
        var start = parser.i + 6
        if start < parser.bytes.count, parser.bytes[start] == 13 { start += 1 }
        if start < parser.bytes.count, parser.bytes[start] == 10 { start += 1 }
        let end = streamEnd(from: start, length: dictionary["Length"]?.double.map(Int.init), in: parser.bytes)
        parser.i = end
        return .stream(dictionary, Array(parser.bytes[start..<end]))
    }

    private static func streamEnd(from start: Int, length: Int?, in bytes: [UInt8]) -> Int {
        let tail = Array("endstream".utf8)
        func isEnd(_ at: Int) -> Bool {
            var j = at
            while j < bytes.count, PDFParser.isSpace(bytes[j]) { j += 1 }
            return j + tail.count <= bytes.count && Array(bytes[j..<j + tail.count]) == tail
        }
        if let length, start + length <= bytes.count, isEnd(start + length) { return start + length }
        var j = start
        while j + tail.count <= bytes.count {
            if bytes[j] == tail[0], Array(bytes[j..<j + tail.count]) == tail { return j }
            j += 1
        }
        return bytes.count
    }

    func resolve(_ value: PDFValue?) -> PDFValue? {
        var current = value
        var hops = 0
        while case .ref(let number)? = current, hops < 20 { current = objects[number]; hops += 1 }
        return current
    }

    func streamData(_ value: PDFValue?) -> [UInt8]? {
        guard case .stream(let dictionary, let raw)? = resolve(value) else { return nil }
        var filters: [String] = []
        switch resolve(dictionary["Filter"]) {
        case .name(let name)?: filters = [name]
        case .array(let items)?: filters = items.compactMap { resolve($0)?.name }
        default: break
        }
        var data = raw
        for filter in filters {
            guard filter == "FlateDecode" || filter == "Fl" else { return nil }
            guard let inflated = try? Inflate.zlib(data) else { return nil }
            data = inflated
        }
        return data
    }

    // MARK: Pagine

    /// Le pagine nell'ordine dell'albero `/Pages`; se non c'è, per numero d'oggetto.
    func pageObjects() -> [[String: PDFValue]] {
        let catalog = objects.values.compactMap(\.dict).first { $0["Type"]?.name == "Catalog" }
        var pages: [[String: PDFValue]] = []
        func walk(_ node: PDFValue?, inherited: [String: PDFValue], depth: Int) {
            guard depth < 32, let dict = resolve(node)?.dict else { return }
            var inherited = inherited
            if let resources = dict["Resources"] { inherited["Resources"] = resources }
            if let kids = resolve(dict["Kids"])?.array {
                for kid in kids { walk(kid, inherited: inherited, depth: depth + 1) }
            } else {
                var page = dict
                if page["Resources"] == nil, let resources = inherited["Resources"] { page["Resources"] = resources }
                pages.append(page)
            }
        }
        if let catalog { walk(catalog["Pages"], inherited: [:], depth: 0) }
        if pages.isEmpty {
            pages = objects.sorted { $0.key < $1.key }.compactMap { $0.value.dict }.filter { $0["Type"]?.name == "Page" }
        }
        return pages
    }

    func contentStreams(of page: [String: PDFValue]) -> [[UInt8]] {
        switch resolve(page["Contents"]) {
        case .array(let items)?: return items.compactMap { streamData($0) }
        case .stream?: return [streamData(page["Contents"])].compactMap { $0 }
        default: return []
        }
    }

    func fonts(for page: [String: PDFValue]) -> [String: PDFFont] {
        guard let table = resolve(resolve(page["Resources"])?.dict?["Font"])?.dict else { return [:] }
        return table.compactMapValues { reference in resolve(reference)?.dict.map { PDFFont(dict: $0, in: self) } }
    }
}

// MARK: - Font

struct PDFFont {
    var twoByte = false
    var toUnicode: [Int: String] = [:]
    var widths: [Int: Double] = [:]
    var defaultWidth = 500.0
    var encoding: [Int: Character] = [:]

    init(dict: [String: PDFValue], in file: PDFFile) {
        if dict["Subtype"]?.name == "Type0" {
            twoByte = true
            if let descendant = file.resolve(file.resolve(dict["DescendantFonts"])?.array?.first)?.dict {
                defaultWidth = file.resolve(descendant["DW"])?.double ?? 1000
                if let list = file.resolve(descendant["W"])?.array { parseCIDWidths(list.map { file.resolve($0) ?? .null }) }
            }
        } else {
            let first = Int(file.resolve(dict["FirstChar"])?.double ?? 0)
            for (offset, width) in (file.resolve(dict["Widths"])?.array ?? []).enumerated() {
                if let w = file.resolve(width)?.double { widths[first + offset] = w }
            }
            if let missing = file.resolve(file.resolve(dict["FontDescriptor"])?.dict?["MissingWidth"])?.double { defaultWidth = missing }
            let base = file.resolve(dict["Encoding"])
            let name = base?.name ?? base?.dict?["BaseEncoding"]?.name
            encoding = name == "MacRomanEncoding" ? PDFFont.macRoman : PDFFont.winAnsi
        }
        if let data = file.streamData(dict["ToUnicode"]) { parseToUnicode(data) }
    }

    private mutating func parseCIDWidths(_ list: [PDFValue]) {
        var i = 0
        while i < list.count {
            guard let start = list[i].double.map(Int.init), i + 1 < list.count else { break }
            if let group = list[i + 1].array {
                for (offset, w) in group.enumerated() { if let w = w.double { widths[start + offset] = w } }
                i += 2
            } else if let end = list[i + 1].double.map(Int.init), i + 2 < list.count, let w = list[i + 2].double {
                if end >= start, end - start < 70_000 { for cid in start...end { widths[cid] = w } }
                i += 3
            } else { break }
        }
    }

    private mutating func parseToUnicode(_ data: [UInt8]) {
        var parser = PDFParser(bytes: data)
        var operands: [PDFValue] = []
        while !parser.atEnd {
            parser.skipSpace()
            guard !parser.atEnd else { break }
            let c = parser.bytes[parser.i]
            if c == 60 || c == 91 || c == 47 || (c >= 48 && c <= 57) {
                if let value = try? parser.value() { operands.append(value) } else { parser.i += 1 }
                continue
            }
            let word = parser.token()
            if word.isEmpty { parser.i += 1; continue }
            if word == "endbfchar" {
                var k = 0
                while k + 1 < operands.count {
                    if case .string(let src) = operands[k], case .string(let dst) = operands[k + 1] { toUnicode[PDFFont.code(src)] = PDFFont.utf16(dst) }
                    k += 2
                }
            } else if word == "endbfrange" {
                var k = 0
                while k + 2 < operands.count {
                    guard case .string(let lo) = operands[k], case .string(let hi) = operands[k + 1] else { k += 3; continue }
                    let low = PDFFont.code(lo), high = PDFFont.code(hi)
                    if high >= low, high - low < 70_000 {
                        if case .string(let dst) = operands[k + 2] {
                            var units = PDFFont.units(dst)
                            for code in low...high {
                                toUnicode[code] = String(decoding: units, as: UTF16.self)
                                if !units.isEmpty { units[units.count - 1] &+= 1 }
                            }
                        } else if case .array(let items) = operands[k + 2] {
                            for (offset, item) in items.enumerated() { if case .string(let dst) = item { toUnicode[low + offset] = PDFFont.utf16(dst) } }
                        }
                    }
                    k += 3
                }
            }
            if word.hasPrefix("begin") || word.hasPrefix("end") { operands.removeAll() }
        }
    }

    private static func code(_ bytes: [UInt8]) -> Int { bytes.reduce(0) { $0 << 8 | Int($1) } }
    private static func units(_ bytes: [UInt8]) -> [UInt16] {
        stride(from: 0, to: bytes.count - 1, by: 2).map { UInt16(bytes[$0]) << 8 | UInt16(bytes[$0 + 1]) }
    }
    private static func utf16(_ bytes: [UInt8]) -> String { String(decoding: units(bytes), as: UTF16.self) }

    /// Codici di un testo mostrato: 1 o 2 byte ciascuno.
    func codes(_ bytes: [UInt8]) -> [Int] {
        guard twoByte else { return bytes.map(Int.init) }
        return stride(from: 0, to: bytes.count - 1, by: 2).map { Int(bytes[$0]) << 8 | Int(bytes[$0 + 1]) }
    }

    func text(for code: Int) -> String {
        if let mapped = toUnicode[code] { return mapped }
        if let character = encoding[code] { return String(character) }
        return code < 128 ? String(UnicodeScalar(UInt8(code))) : ""
    }

    func width(of code: Int) -> Double { widths[code] ?? defaultWidth }

    private static let macRoman: [Int: Character] = table(
        "ÄÅÇÉÑÖÜáàâäãåçéèêëíìîïñóòôöõúùûü†°¢£§•¶ß®©™´¨≠ÆØ∞±≤≥¥µ∂∑∏π∫ªºΩæø¿¡¬√ƒ≈∆«»…\u{00A0}ÀÃÕŒœ–—“”‘’÷◊ÿŸ⁄€‹›ﬁﬂ‡·‚„‰ÂÊÁËÈÍÎÏÌÓÔ?ÒÚÛÙıˆ˜¯˘˙˚¸˝˛ˇ")
    private static let winAnsi: [Int: Character] = {
        var t = table("€?‚ƒ„…†‡ˆ‰Š‹Œ?Ž??‘’“”•–—˜™š›œ?žŸ", from: 0x80)
        for code in 0xA0...0xFF { t[code] = Character(UnicodeScalar(UInt8(code))) }
        return t
    }()

    private static func table(_ characters: String, from start: Int = 0x80) -> [Int: Character] {
        var t: [Int: Character] = [:]
        for (offset, character) in characters.enumerated() { t[start + offset] = character }
        return t
    }
}

// MARK: - Contenuto della pagina

struct Matrix {
    var a = 1.0, b = 0.0, c = 0.0, d = 1.0, e = 0.0, f = 0.0
    /// `self` applicata prima, poi `other` (come nella spec PDF: `self × other`).
    func then(_ o: Matrix) -> Matrix {
        Matrix(a: a * o.a + b * o.c, b: a * o.b + b * o.d, c: c * o.a + d * o.c, d: c * o.b + d * o.d,
               e: e * o.a + f * o.c + o.e, f: e * o.b + f * o.d + o.f)
    }
    func apply(_ x: Double, _ y: Double) -> (Double, Double) { (a * x + c * y + e, b * x + d * y + f) }
    static func from(_ n: [Double]) -> Matrix? { n.count == 6 ? Matrix(a: n[0], b: n[1], c: n[2], d: n[3], e: n[4], f: n[5]) : nil }
}

struct TextInterpreter {
    let fonts: [String: PDFFont]
    private var ctm = Matrix()
    private var stack: [Matrix] = []
    private var tm = Matrix(), tlm = Matrix()
    private var font: PDFFont?
    private var size = 0.0, charSpace = 0.0, wordSpace = 0.0, scale = 1.0, leading = 0.0, rise = 0.0
    private var runs: [TextRun] = []

    init(fonts: [String: PDFFont]) { self.fonts = fonts }

    mutating func run(_ content: [UInt8]) -> [TextRun] {
        var parser = PDFParser(bytes: content)
        var operands: [PDFValue] = []
        while true {
            parser.skipSpace()
            guard !parser.atEnd else { break }
            let c = parser.bytes[parser.i]
            if (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 39 || c == 34 || c == 42 {
                let op = parser.token()
                if op == "BI" { skipInlineImage(&parser) } else { apply(op, operands) }
                operands.removeAll(keepingCapacity: true)
            } else if let value = try? parser.value() {
                operands.append(value)
            } else { parser.i += 1 }
        }
        return runs
    }

    private func skipInlineImage(_ parser: inout PDFParser) {
        let end = Array("EI".utf8)
        while parser.i + 2 <= parser.bytes.count {
            if parser.bytes[parser.i] == end[0], parser.bytes[parser.i + 1] == end[1],
               parser.i == 0 || PDFParser.isSpace(parser.bytes[parser.i - 1]),
               parser.i + 2 >= parser.bytes.count || PDFParser.isSpace(parser.bytes[parser.i + 2]) { parser.i += 2; return }
            parser.i += 1
        }
    }

    private mutating func apply(_ op: String, _ args: [PDFValue]) {
        let n = args.compactMap(\.double)
        switch op {
        case "q": stack.append(ctm)
        case "Q": if let last = stack.popLast() { ctm = last }
        case "cm": if let m = Matrix.from(n) { ctm = m.then(ctm) }
        case "BT": tm = Matrix(); tlm = Matrix()
        case "Tf": if let name = args.first?.name { font = fonts[name] }; if n.count >= 1 { size = n[n.count - 1] }
        case "Tc": charSpace = n.first ?? 0
        case "Tw": wordSpace = n.first ?? 0
        case "Tz": scale = (n.first ?? 100) / 100
        case "TL": leading = n.first ?? 0
        case "Ts": rise = n.first ?? 0
        case "Td": if n.count == 2 { move(n[0], n[1]) }
        case "TD": if n.count == 2 { leading = -n[1]; move(n[0], n[1]) }
        case "Tm": if let m = Matrix.from(n) { tm = m; tlm = m }
        case "T*": move(0, -leading)
        case "Tj": if case .string(let s)? = args.first { show([.string(s)]) }
        case "TJ": if let items = args.first?.array { show(items) }
        case "'": move(0, -leading); if case .string(let s)? = args.first { show([.string(s)]) }
        case "\"":
            if args.count == 3, let aw = args[0].double, let ac = args[1].double, case .string(let s) = args[2] {
                wordSpace = aw; charSpace = ac; move(0, -leading); show([.string(s)])
            }
        default: break
        }
    }

    private mutating func move(_ x: Double, _ y: Double) {
        tlm = Matrix(e: x, f: y).then(tlm)
        tm = tlm
    }

    /// Un'operazione di testo = un pezzo (il `TJ` intero resta unito, con gli spostamenti applicati).
    private mutating func show(_ items: [PDFValue]) {
        guard let font else { return }
        var text = ""
        var advance = 0.0
        for item in items {
            switch item {
            case .number(let adjust): advance -= adjust / 1000 * size * scale
            case .string(let bytes):
                for code in font.codes(bytes) {
                    text += font.text(for: code)
                    let spacing = charSpace + (!font.twoByte && code == 32 ? wordSpace : 0)
                    advance += (font.width(of: code) / 1000 * size + spacing) * scale
                }
            default: break
            }
        }
        // Gli spazi dei pezzi restano (contano per le sigle come "L CHIM"); li toglie `TextRun.normalize` a unione fatta.
        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, size != 0 {
            let toPage = tm.then(ctm)
            let (x0, y0) = toPage.apply(0, rise - 0.2 * size)
            let (x1, y1) = toPage.apply(advance, rise + 0.8 * size)
            runs.append(TextRun(text: text, rect: CGRect(x: min(x0, x1), y: min(y0, y1), width: abs(x1 - x0), height: abs(y1 - y0))))
        }
        tm = Matrix(e: advance, f: 0).then(tm)
    }
}
