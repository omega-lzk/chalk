#!/usr/bin/env python3
"""Genera un PDF d'orario inventato (nessun dato reale) cifrato come gli orari veri: gestore "Standard" V1/R2,
RC4 a 40 bit, nessuna password per aprirlo, copia del testo vietata. Stessa griglia di `SyntheticTimetable` e di
`orario-prova.pdf` (2 classi, 3 giorni x 3 ore). Cifratura scritta qui, indipendente dal lettore in Swift.
Uso: python3 scripts/make-orario-cifrato.py <uscita.pdf>"""
import hashlib
import struct
import sys
import zlib

PAD = bytes.fromhex("28BF4E5E4E758A4164004E56FFFA01082E2E00B6D0683E802F0CA9FE6453697A")


def rc4(key: bytes, data: bytes) -> bytes:
    s = list(range(256))
    j = 0
    for i in range(256):
        j = (j + s[i] + key[i % len(key)]) % 256
        s[i], s[j] = s[j], s[i]
    out = bytearray()
    i = j = 0
    for byte in data:
        i = (i + 1) % 256
        j = (j + s[i]) % 256
        s[i], s[j] = s[j], s[i]
        out.append(byte ^ s[(s[i] + s[j]) % 256])
    return bytes(out)


# --- cifratura Standard R2 (PDF 1.7, algoritmi 3.2-3.5) ---
file_id = hashlib.md5(b"chalk-orario-prova").digest()
owner = hashlib.md5(PAD).digest()[:5]
o_value = rc4(owner, PAD)
p_value = -3900
key = hashlib.md5(PAD + o_value + struct.pack("<i", p_value) + file_id).digest()[:5]
u_value = rc4(key, PAD)


def object_key(num: int, gen: int = 0) -> bytes:
    return hashlib.md5(key + struct.pack("<I", num)[:3] + struct.pack("<I", gen)[:2]).digest()[:min(len(key) + 5, 16)]


# --- contenuto: la griglia di SyntheticTimetable ---
days = ["lunedì", "martedì", "mercoledì"]
hours, left, width, header_y = 3, 100, 60, 500
rows = [("1A", "MAT"), ("1AG", "ITA")]
ops = []


def text(s: str, x: float, y: float, size: int = 8) -> None:
    encoded = s.encode("cp1252").replace(b"\\", b"\\\\").replace(b"(", b"\\(").replace(b")", b"\\)")
    ops.append(b"BT /F1 %d Tf 1 0 0 1 %g %g Tm (%s) Tj ET" % (size, x, y, encoded))


text("Orario dal 1 dicembre", left, 600, 10)
for d, day in enumerate(days):
    text(day, left + d * hours * width + 60, 530)
columns = len(days) * hours
for c in range(columns):
    text("%dh00" % (8 + c % hours), left + c * width, header_y)
text("%dh00" % (8 + hours), left + columns * width, header_y)
for r, (label, code) in enumerate(rows):
    y = header_y - 60 - r * 60
    text(label, 20, y)
    for c in range(columns):
        center = left + c * width + width / 2 - 1
        text(code, center - 10, y + 6)
        text("DOCA", center - 10, y - 6)
content = zlib.compress(b"\n".join(ops))

# --- oggetti (il 1 è il dizionario di cifratura, come nei PDF veri) ---
widths = " ".join(["556"] * 224)
objects = {
    2: b"<< /Type /Catalog /Pages 3 0 R >>",
    3: b"<< /Type /Pages /Kids [4 0 R] /Count 1 >>",
    4: b"<< /Type /Page /Parent 3 0 R /MediaBox [0 0 842 700] /Contents 5 0 R /Resources << /Font << /F1 6 0 R >> >> >>",
    6: ("<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding /WinAnsiEncoding /FirstChar 32 /LastChar 255 /Widths [%s] >>" % widths).encode(),
}
encrypted_stream = rc4(object_key(5), content)
out = bytearray(b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
offsets = {}


def emit(num: int, body: bytes) -> None:
    offsets[num] = len(out)
    out.extend(b"%d 0 obj\n" % num + body + b"\nendobj\n")


emit(1, b"<< /Filter /Standard /R 2 /V 1 /O <%s> /U <%s> /P %d >>" % (o_value.hex().encode(), u_value.hex().encode(), p_value))
for num in (2, 3, 4):
    emit(num, objects[num])
emit(5, b"<< /Filter /FlateDecode /Length %d >>\nstream\n" % len(encrypted_stream) + encrypted_stream + b"\nendstream")
emit(6, objects[6])
xref = len(out)
out.extend(b"xref\n0 7\n0000000000 65535 f \n")
for num in range(1, 7):
    out.extend(b"%010d 00000 n \n" % offsets[num])
out.extend(b"trailer\n<< /Size 7 /Root 2 0 R /Encrypt 1 0 R /ID [<%s> <%s>] >>\nstartxref\n%d\n%%%%EOF\n" % (file_id.hex().encode(), file_id.hex().encode(), xref))
open(sys.argv[1], "wb").write(out)
