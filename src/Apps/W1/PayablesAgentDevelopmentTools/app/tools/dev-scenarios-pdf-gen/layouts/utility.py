"""Utility bill: brand band, an account box (account, bill No., dates, supply period, meter point), the amount due up
front, then the charges with usage and unit rates (4 decimals, as utilities print them)."""
from __future__ import annotations

from .base import PAGE_HEIGHT as H, PAGE_WIDTH as W, Layout, money, tax_label, text_block
from facts import UtilityBillFacts
from pdf_writer import MM as mm

BRAND = "#2E7D32"
PANEL = "#EEF3EE"


class Utility(Layout[UtilityBillFacts]):
    name = "utility"
    needs = UtilityBillFacts

    def title(self, facts: UtilityBillFacts) -> str:
        return f"Bill {facts.number}"

    def draw(self, page, f: UtilityBillFacts) -> None:
        v = f.vendor
        page.set_fill(BRAND)
        page.rect(0, H - 22 * mm, W, 22 * mm)
        page.set_fill("#FFFFFF")
        page.set_font("Helvetica-Bold", 18)
        page.text(15 * mm, H - 14 * mm, v.name)
        page.set_font("Helvetica", 11)
        page.text_right(195 * mm, H - 14 * mm, f.headline)

        page.set_fill("#000000")
        text_block(page, 15 * mm, H - 35 * mm, [f.buyer.name, *f.buyer.address_lines], size=9, leading=11)

        page.set_fill(PANEL)
        page.rect(110 * mm, H - 68 * mm, 85 * mm, 38 * mm)
        page.set_fill("#000000")
        rows = [("Account number", f.account_no), ("Bill number", f.number), ("Bill date", f.date),
                ("Supply period", f.supply_period), ("Meter point", f.meter_point), ("Your reference", f.order_reference)]
        rows = [(label, value) for label, value in rows if value]
        y = H - 37 * mm
        for label, value in rows:
            page.set_font("Helvetica", 8)
            page.text(113 * mm, y, label)
            page.set_font("Helvetica-Bold", 8)
            page.text_right(192 * mm, y, value)
            y -= 5.5 * mm

        page.set_fill(BRAND)
        page.rect(15 * mm, H - 88 * mm, 180 * mm, 13 * mm)
        page.set_fill("#FFFFFF")
        page.set_font("Helvetica-Bold", 12)
        page.text(19 * mm, H - 83 * mm, f"Amount due: {f.currency} {money(f.total)}")
        page.set_font("Helvetica", 10)
        page.text_right(191 * mm, H - 83 * mm, f"by direct debit on {f.due_date}" if f.due_date else "")

        y = H - 102 * mm
        page.set_fill(BRAND)
        page.set_font("Helvetica-Bold", 10)
        page.text(15 * mm, y, "Your charges")
        page.set_fill("#000000")
        y -= 8 * mm
        page.set_font("Helvetica-Bold", 8)
        page.text(15 * mm, y, "Charge")
        page.text_right(125 * mm, y, "Usage")
        page.text_right(160 * mm, y, "Rate")
        page.text_right(195 * mm, y, f"Amount ({f.currency})")
        page.line(15 * mm, y - 2 * mm, 195 * mm, y - 2 * mm, width=0.6, color=BRAND)
        page.set_font("Helvetica", 9)
        for line in f.lines:
            y -= 7 * mm
            page.text(15 * mm, y, line.description)
            page.text_right(125 * mm, y, f"{line.quantity:,g} {line.unit_of_measure}")
            page.text_right(160 * mm, y, f"{line.unit_price:.4f}")
            page.text_right(195 * mm, y, money(line.amount))
        page.line(15 * mm, y - 3 * mm, 195 * mm, y - 3 * mm, width=0.3, color="#999999")

        y -= 10 * mm
        rows = [("Total charges before VAT", f.net)] if f.net is not None else []
        rows += [(tax_label(tax, "VAT at {rate}"), tax.amount) for tax in f.taxes]
        for label, value in rows:
            page.text(110 * mm, y, label)
            page.text_right(195 * mm, y, money(value))
            y -= 6 * mm
        page.set_font("Helvetica-Bold", 10)
        page.text(110 * mm, y, "Total for this period")
        page.text_right(195 * mm, y, money(f.total))

        text_block(page, 15 * mm, y - 15 * mm, f.notes, size=9)
        page.set_fill("#666666")
        page.set_font("Helvetica", 7)
        page.text(15 * mm, 15 * mm, f"{v.name}, {v.address}, {v.city} {v.post_code}  |  VAT Reg. No. {v.vat_registration_no}  |  {v.email}")


UTILITY = Utility()
