// Genera un PDF d'orario inventato (nessun dato reale) con la stessa griglia di `SyntheticTimetable` nei test:
// 2 classi ("1A", "1AG"), 3 giorni × 3 ore. Uso: swift scripts/make-orario-prova.swift <uscita.pdf>
import CoreGraphics
import CoreText
import Foundation

let out = CommandLine.arguments.dropFirst().first ?? "orario-prova.pdf"
var box = CGRect(x: 0, y: 0, width: 842, height: 700)
guard let ctx = CGContext(URL(fileURLWithPath: out) as CFURL, mediaBox: &box, nil) else { fatalError("PDF non creato") }

func text(_ s: String, x: CGFloat, y: CGFloat, size: CGFloat = 8) {
    let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
    ctx.textPosition = CGPoint(x: x, y: y)
    CTLineDraw(line, ctx)
}

let days = ["lunedì", "martedì", "mercoledì"], hours = 3, left: CGFloat = 100, width: CGFloat = 60, headerY: CGFloat = 500
let rows = [("1A", "MAT"), ("1AG", "ITA")]
ctx.beginPDFPage(nil)
text("Orario dal 1 dicembre", x: left, y: 600, size: 10)
for (d, day) in days.enumerated() { text(day, x: left + CGFloat(d * hours) * width + 60, y: 530) }
let columns = days.count * hours
for c in 0..<columns { text("\(8 + c % hours)h00", x: left + CGFloat(c) * width, y: headerY) }
text("\(8 + hours)h00", x: left + CGFloat(columns) * width, y: headerY)
for (r, row) in rows.enumerated() {
    let y = headerY - 60 - CGFloat(r) * 60
    text(row.0, x: 20, y: y)
    for c in 0..<columns {
        let center = left + CGFloat(c) * width + width / 2 - 1
        text(row.1, x: center - 10, y: y + 6)
        text("DOCA", x: center - 10, y: y - 6)
    }
}
ctx.endPDFPage()
ctx.closePDF()
