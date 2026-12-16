"""Minimal invoice: no colour, thin rules, the title in light grey on the right, labels in small grey capitals."""
from __future__ import annotations

from .base import PAGE_HEIGHT as H, Layout, money, tax_label, text_block
from facts import InvoiceFacts
from pdf_writer import MM as mm

GREY = "#888888"
RULE = "#BBBBBB"


class Minimal(Layout[InvoiceFacts]):
    name = "minimal"
    needs = InvoiceFacts

    def title(self, facts: InvoiceFacts) -> str:
        return f"{facts.title} {facts.number}"

    def draw(self, page, f: InvoiceFacts) -> None:
        v = f.vendor
        page.set_font("Helvetica-Bold", 15)
        page.text(20 * mm, H - 25 * mm, v.name)
        page.set_fill(GREY)
        text_block(page, 20 * mm, H - 31 * mm,
                   [v.address, f"{v.city} {v.post_code}", v.country, f"VAT {v.vat_registration_no}", v.email], size=8, leading=10)
        page.set_font("Helvetica", 30)
        page.text_right(190 * mm, H - 27 * mm, f.title.lower())

        meta = [("no.", f.number), ("date", f.date)]
        if f.due_date:
            meta.append(("due", f.due_date))
        if f.original_invoice:
            meta.append(("for invoice", f.original_invoice))
        if f.order_reference:
            meta.append(("your order", f.order_reference))
        y = H - 40 * mm
        for label, value in meta:
            page.set_fill(GREY)
            page.set_font("Helvetica", 7)
            page.text_right(160 * mm, y, label.upper())
            page.set_fill("#000000")
            page.set_font("Helvetica", 9)
            page.text_right(190 * mm, y, value)
            y -= 5 * mm

        page.set_fill(GREY)
        page.set_font("Helvetica", 7)
        page.text(20 * mm, H - 72 * mm, "BILLED TO")
        page.set_fill("#000000")
        text_block(page, 20 * mm, H - 77 * mm, [f.buyer.name, *f.buyer.address_lines], size=9, leading=11)

        y = H - 110 * mm
        page.set_fill(GREY)
        page.set_font("Helvetica", 7)
        page.text(20 * mm, y, "DESCRIPTION")
        page.text_right(135 * mm, y, "QTY")
        page.text_right(160 * mm, y, "UNIT PRICE")
        page.text_right(190 * mm, y, "AMOUNT")
        page.line(20 * mm, y - 2.5 * mm, 190 * mm, y - 2.5 * mm, width=0.4, color=RULE)
        page.set_fill("#000000")
        page.set_font("Helvetica", 9)
        for line in f.lines:
            y -= 7 * mm
            page.text(20 * mm, y, line.description)
            page.text_right(135 * mm, y, f"{line.quantity:g}")
            page.text_right(160 * mm, y, money(line.unit_price))
            page.text_right(190 * mm, y, money(line.amount))
        page.line(20 * mm, y - 3.5 * mm, 190 * mm, y - 3.5 * mm, width=0.4, color=RULE)

        y -= 11 * mm
        rows = [("Subtotal", f.net)] if f.net is not None else []
        rows += [(tax_label(tax, "VAT {rate}"), tax.amount) for tax in f.taxes]
        page.set_font("Helvetica", 9)
        for label, value in rows:
            page.text_right(160 * mm, y, label)
            page.text_right(190 * mm, y, money(value))
            y -= 5.5 * mm
        page.line(130 * mm, y + 2 * mm, 190 * mm, y + 2 * mm, width=0.4, color=RULE)
        y -= 3 * mm
        page.set_font("Helvetica-Bold", 11)
        page.text_right(160 * mm, y, f"Total {f.currency}")
        page.text_right(190 * mm, y, money(f.total))

        text_block(page, 20 * mm, y - 15 * mm, f.notes, size=9)
        page.set_fill(GREY)
        page.set_font("Helvetica", 7)
        page.text(20 * mm, 18 * mm, f"Questions about this document? {v.email}")


MINIMAL = Minimal()
