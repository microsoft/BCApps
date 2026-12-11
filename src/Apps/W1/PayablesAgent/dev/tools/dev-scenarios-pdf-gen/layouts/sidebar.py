"""Sidebar invoice: a coloured sidebar with the vendor, a monospace invoice block, no grid, a highlighted amount due."""
from __future__ import annotations

from .base import PAGE_HEIGHT as H, Layout, money, tax_label, text_block
from facts import InvoiceFacts
from pdf_writer import MM as mm

ACCENT = "#1F3A5F"


class Sidebar(Layout[InvoiceFacts]):
    name = "sidebar"
    needs = InvoiceFacts

    def title(self, facts: InvoiceFacts) -> str:
        return f"{facts.title} {facts.number}"

    def draw(self, page, f: InvoiceFacts) -> None:
        v = f.vendor
        page.set_fill(ACCENT)
        page.rect(0, 0, 60 * mm, H)
        page.set_fill("#FFFFFF")
        page.set_font("Helvetica-Bold", 13)
        y = H - 25 * mm
        for word in v.name.split():
            page.text(8 * mm, y, word)
            y -= 6 * mm
        text_block(page, 8 * mm, y - 6 * mm,
                   [v.address, v.city, v.post_code, v.country, "", "VAT", v.vat_registration_no, "", v.email], size=8, leading=10)

        page.set_fill(ACCENT)
        page.set_font("Helvetica-Bold", 26)
        page.text(70 * mm, H - 28 * mm, f.title)
        page.set_fill("#000000")
        meta = [f"Number   {f.number}", f"Issued   {f.date}"]
        if f.due_date:
            meta.append(f"Due      {f.due_date}")
        if f.original_invoice:
            meta.append(f"Invoice  {f.original_invoice}")
        if f.order_reference:
            meta.append(f"Order    {f.order_reference}")
        text_block(page, 70 * mm, H - 40 * mm, meta, font="Courier", size=9)
        text_block(page, 140 * mm, H - 40 * mm, ["Invoiced to", f.buyer.name, *f.buyer.address_lines], size=9)

        y = H - 85 * mm
        page.set_font("Helvetica-Bold", 9)
        page.text(70 * mm, y, "ITEM")
        page.text_right(150 * mm, y, "UNITS")
        page.text_right(172 * mm, y, "PRICE")
        page.text_right(195 * mm, y, "LINE TOTAL")
        page.set_font("Helvetica", 9)
        for line in f.lines:
            y -= 9 * mm
            page.text(70 * mm, y, line.description)
            page.text_right(150 * mm, y, f"{line.quantity:g}")
            page.text_right(172 * mm, y, money(line.unit_price))
            page.text_right(195 * mm, y, money(line.amount))

        y -= 14 * mm
        page.line(130 * mm, y + 5 * mm, 195 * mm, y + 5 * mm, width=0.5)
        rows = [("Net", f.net)] if f.net is not None else []
        rows += [(tax_label(tax, "VAT @ {rate}"), tax.amount) for tax in f.taxes]
        for label, value in rows:
            page.text(130 * mm, y, label)
            page.text_right(195 * mm, y, money(value))
            y -= 6 * mm
        y -= 4 * mm
        page.set_fill(ACCENT)
        page.rect(128 * mm, y - 3 * mm, 69 * mm, 9 * mm)
        page.set_fill("#FFFFFF")
        page.set_font("Helvetica-Bold", 11)
        page.text(130 * mm, y, f"Amount due ({f.currency})" if f.due_date else f"Total credit ({f.currency})")
        page.text_right(195 * mm, y, money(f.total))
        page.set_fill("#000000")
        text_block(page, 70 * mm, y - 15 * mm, f.notes)


SIDEBAR = Sidebar()
