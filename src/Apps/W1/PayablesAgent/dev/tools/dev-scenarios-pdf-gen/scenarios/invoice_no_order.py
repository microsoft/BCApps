"""Invoice from a known vendor (no order). AL: src/Scenarios/Catalog/InvoiceNoOrder/ (codeunit "PADev Invoice No Order",
interface and enum "PADev Invoice No Order Variant", one codeunit per variant in Variants/).
"""
from facts import InvoiceFacts, Line, Party, consistent_invoice, line
from fixture_library import A4_PAPER, BRIGHTLINE, CABLE_TRAY, CRONUS, DESK_LAMP, DESK_ORGANISER, ERGONOMIC_CHAIR, MONITOR_STAND, SUNSHINE
from layouts import CLASSIC, SIDEBAR, Layout
from scenario import Scenario, Variant


class NoOrderVariant(Variant):
    """What can distinguish the documents of one 'Invoice from a known vendor (no order)' from another.
    The defaults are the BASE variant's values (as the default bodies of the AL variant interface).
    The document adds up by default (facts); a variant that prints something else overrides facts, e.g.
    `return dataclasses.replace(super().facts(), total=...)`."""
    layout: Layout[InvoiceFacts] = CLASSIC
    vendor: Party = SUNSHINE
    invoice_no = "SOS-10231"
    date = "10/11/2026"
    due_date = "10/12/2026"
    lines: tuple[Line, ...] = (line(A4_PAPER, 10, 4.50), line(DESK_LAMP, 2, 39.00))
    vat_rate = 0.25  # what the PDF prints; BC computes its own VAT from the posting setup the fixtures copy

    def facts(self) -> InvoiceFacts:
        return consistent_invoice(self.vendor, CRONUS, self.invoice_no, self.date, self.due_date, self.lines, self.vat_rate)


class Base(NoOrderVariant):
    """AL: codeunit "PADev InvNoOrder Base"."""
    code = "BASE"


class OtherVendor(NoOrderVariant):
    """AL: codeunit "PADev InvNoOrder Other Vendor"."""
    code = "OTHER-VENDOR"
    layout = SIDEBAR
    vendor = BRIGHTLINE
    invoice_no = "BLF-2026-0412"
    date = "12/11/2026"
    due_date = "12/12/2026"
    lines = (
        line(ERGONOMIC_CHAIR, 2, 189.00),
        line(MONITOR_STAND, 3, 42.00),
        line(DESK_ORGANISER, 6, 18.50),
        line(CABLE_TRAY, 4, 24.00),
    )


class InvoiceNoOrder(Scenario[NoOrderVariant]):
    al_name = "Invoice No Order"
    pdf_name = "InvoiceNoOrder"
    variants = [Base(), OtherVendor()]

    def document(self, v: NoOrderVariant):
        return v.layout, v.facts()
