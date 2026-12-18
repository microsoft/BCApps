"""A minimal, dependency-free PDF writer: one page, the standard Helvetica fonts, text, lines and filled rectangles.

Fonts: Helvetica, Helvetica-Bold, Courier (monospace). Enough for synthetic invoices, nothing more: no images, no
wrapping, Latin-1 text only. The standard fonts are not
embedded (every PDF reader has them). Output is reproducible: no dates or random ids, so unchanged drawing commands
give byte-identical files.
Coordinates are PDF points from the bottom-left corner of the page (1 mm = MM points).
"""
from __future__ import annotations

from pathlib import Path

MM = 72 / 25.4
A4 = (595.2756, 841.8898)

# Adobe's standard metrics (advance widths per 1000 units) for the printable ASCII range, chr(32)..chr(126).
_WIDTHS = {
    "Helvetica": [
        278, 278, 355, 556, 556, 889, 667, 191, 333, 333, 389, 584, 278, 333, 278, 278, 556, 556, 556, 556, 556, 556,
        556, 556, 556, 556, 278, 278, 584, 584, 584, 556, 1015, 667, 667, 722, 722, 667, 611, 778, 722, 278, 500, 667,
        556, 833, 722, 778, 667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 278, 278, 278, 469, 556, 333, 556,
        556, 500, 556, 556, 278, 556, 556, 222, 222, 500, 222, 833, 556, 556, 556, 556, 333, 500, 278, 556, 500, 722,
        500, 500, 500, 334, 260, 334, 584,
    ],
    "Helvetica-Bold": [
        278, 333, 474, 556, 556, 889, 722, 238, 333, 333, 389, 584, 278, 333, 278, 278, 556, 556, 556, 556, 556, 556,
        556, 556, 556, 556, 333, 333, 584, 584, 584, 611, 975, 722, 722, 722, 722, 667, 611, 778, 722, 278, 556, 722,
        611, 833, 722, 778, 667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 333, 278, 333, 584, 556, 333, 556,
        611, 556, 611, 556, 333, 611, 611, 278, 278, 556, 278, 889, 611, 611, 611, 611, 389, 556, 333, 611, 556, 778,
        556, 556, 500, 389, 280, 389, 584,
    ],
    "Courier": [600] * 95,
}
_FONT_RESOURCES = {"Helvetica": "F1", "Helvetica-Bold": "F2", "Courier": "F3"}
_DEFAULT_WIDTH = 556  # characters outside printable ASCII (e.g. Latin-1 accents): close enough for alignment


def text_width(text: str, font: str, size: float) -> float:
    widths = _WIDTHS[font]
    return sum(widths[ord(ch) - 32] if 32 <= ord(ch) <= 126 else _DEFAULT_WIDTH for ch in text) * size / 1000


def _hex_rgb(color: str) -> str:
    color = color.lstrip("#")
    r, g, b = (int(color[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return f"{r:.3f} {g:.3f} {b:.3f}"


def _escape(text: str) -> bytes:
    raw = text.encode("latin-1")
    return raw.replace(b"\\", b"\\\\").replace(b"(", b"\\(").replace(b")", b"\\)")


def _num(value: float) -> str:
    return f"{value:.2f}".rstrip("0").rstrip(".")


class Canvas:
    """Collects drawing commands for one page; save() writes the PDF."""

    def __init__(self, page_size: tuple[float, float] = A4):
        self.width, self.height = page_size
        self._ops: list[bytes] = []
        self._font = "Helvetica"
        self._size = 9.0
        self._fill = "0 0 0"

    def set_font(self, font: str, size: float) -> None:
        if font not in _WIDTHS:
            raise ValueError(f"unsupported font {font!r}: use one of {sorted(_WIDTHS)}")
        self._font, self._size = font, size

    def set_fill(self, color: str) -> None:
        """Colour of text and filled shapes, '#RRGGBB'."""
        self._fill = _hex_rgb(color)

    def text(self, x: float, y: float, text: str) -> None:
        self._ops.append(
            f"BT {self._fill} rg /{_FONT_RESOURCES[self._font]} {_num(self._size)} Tf {_num(x)} {_num(y)} Td (".encode()
            + _escape(text) + b") Tj ET")

    def text_right(self, x: float, y: float, text: str) -> None:
        self.text(x - text_width(text, self._font, self._size), y, text)

    def line(self, x1: float, y1: float, x2: float, y2: float, width: float = 1.0, color: str = "#000000") -> None:
        self._ops.append(f"{_hex_rgb(color)} RG {_num(width)} w {_num(x1)} {_num(y1)} m {_num(x2)} {_num(y2)} l S".encode())

    def rect(self, x: float, y: float, w: float, h: float) -> None:
        """Filled rectangle in the current fill colour."""
        self._ops.append(f"{self._fill} rg {_num(x)} {_num(y)} {_num(w)} {_num(h)} re f".encode())

    def save(self, path: Path, title: str = "") -> None:
        content = b"\n".join(self._ops)
        objects = [
            b"<< /Type /Catalog /Pages 2 0 R >>",
            b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
            (f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {_num(self.width)} {_num(self.height)}] "
             f"/Resources << /Font << /F1 5 0 R /F2 6 0 R /F3 7 0 R >> >> /Contents 4 0 R >>").encode(),
            f"<< /Length {len(content)} >>\nstream\n".encode() + content + b"\nendstream",
            b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>",
            b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>",
            b"<< /Type /Font /Subtype /Type1 /BaseFont /Courier /Encoding /WinAnsiEncoding >>",
            b"<< /Title (" + _escape(title) + b") /Producer (dev-scenarios-pdf-gen) >>",
        ]
        out = bytearray(b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
        offsets = []
        for number, body in enumerate(objects, start=1):
            offsets.append(len(out))
            out += f"{number} 0 obj\n".encode() + body + b"\nendobj\n"
        xref = len(out)
        out += f"xref\n0 {len(objects) + 1}\n0000000000 65535 f \n".encode()
        out += b"".join(f"{offset:010d} 00000 n \n".encode() for offset in offsets)
        out += f"trailer\n<< /Size {len(objects) + 1} /Root 1 0 R /Info {len(objects)} 0 R >>\nstartxref\n{xref}\n%%EOF\n".encode()
        Path(path).write_bytes(bytes(out))
