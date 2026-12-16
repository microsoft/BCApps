"""Classic invoice: coloured band with the vendor on top, bill-to and invoice data, a gridded line table, totals."""
from __future__ import annotations

from .base import PAGE_HEIGHT as H, PAGE_WIDTH as W, Layout, money, tax_label, text_block
from facts import InvoiceFacts
from pdf_writer import MM as mm, text_width


class Classic(Layout[InvoiceFacts]):
    name = "classic"
    needs = InvoiceFacts

    def title(self, facts: InvoiceFacts) -> str:
        return f"{facts.title} {facts.number}"

    def draw(self, page, f: InvoiceFacts) -> None:
        v = f.vendor
        page.set_fill("#F2B705")
        page.rect(0, H - 35 * mm, W, 35 * mm)
        page.set_fill("#000000")
        page.set_font("Helvetica-Bold", 20)
        page.text(20 * mm, H - 20 * mm, v.name)
        page.set_font("Helvetica", 9)
        details = f"{v.address}, {v.city} {v.post_code}, {v.country}  |  VAT Reg. No. {v.vat_registration_no}  |  {v.email}"
        if text_width(details, "Helvetica", 9) <= W - 40 * mm:
            page.text(20 * mm, H - 27 * mm, details)
        else:  # two lines when it doesn't fit the band
            page.text(20 * mm, H - 26 * mm, f"{v.address}, {v.city} {v.post_code}, {v.country}")
            page.text(20 * mm, H - 30.5 * mm, f"VAT Reg. No. {v.vat_registration_no}  |  {v.email}")

        page.set_font("Helvetica-Bold", 16)
        page.text(20 * mm, H - 50 * mm, f.title.upper())
        text_block(page, 20 * mm, H - 60 * mm, ["Bill to:", f.buyer.name, *f.buyer.address_lines])
        meta = [f"{f.title} No.: {f.number}", f"{f.title} date: {f.date}"]
        if f.due_date:
            meta.append(f"Due date: {f.due_date}")
        if f.original_invoice:
            meta.append(f"Original invoice: {f.original_invoice}")
        if f.order_reference:
            meta.append(f"Your order ref.: {f.order_reference}")
        text_block(page, 125 * mm, H - 60 * mm, meta)

        y = H - 110 * mm
        cols = [20 * mm, 115 * mm, 135 * mm, 160 * mm, 190 * mm]
        page.set_fill("#333333")
        page.rect(cols[0], y - 2 * mm, cols[-1] - cols[0], 7 * mm)
        page.set_fill("#FFFFFF")
        page.set_font("Helvetica-Bold", 9)
        for x, header in zip(cols, ["Description", "Qty", "Unit price", "Amount"]):
            page.text(x + 2 * mm, y, header)
        page.set_fill("#000000")
        page.set_font("Helvetica", 9)
        for line in f.lines:
            y -= 8 * mm
            page.line(cols[0], y - 3 * mm, cols[-1], y - 3 * mm, width=0.5)
            page.text(cols[0] + 2 * mm, y, line.description)
            page.text_right(cols[2] - 2 * mm, y, f"{line.quantity:g} {line.unit_of_measure}".strip())
            page.text_right(cols[3] - 2 * mm, y, money(line.unit_price))
            page.text_right(cols[4] - 2 * mm, y, money(line.amount))

        y -= 15 * mm
        rows = []
        if f.net is not None:
            rows.append(("Subtotal (excl. VAT)", f.net, False))
        rows += [(tax_label(tax, "VAT {rate}"), tax.amount, False) for tax in f.taxes]
        rows.append((f"Total {f.currency}", f.total, True))
        for label, value, bold in rows:
            page.set_font("Helvetica-Bold" if bold else "Helvetica", 10)
            page.text(130 * mm, y, label)
            page.text_right(188 * mm, y, money(value))
            y -= 6 * mm
        text_block(page, 20 * mm, y - 6 * mm, f.notes)
        page.set_font("Helvetica", 8)
        if f.due_date:
            page.text(20 * mm, 20 * mm, f"Payment terms: 30 days. Please quote {f.number} with your payment. Thank you for your business!")
        else:
            page.text(20 * mm, 20 * mm, f"Please quote {f.number} in any correspondence. Thank you for your business!")


CLASSIC = Classic()
