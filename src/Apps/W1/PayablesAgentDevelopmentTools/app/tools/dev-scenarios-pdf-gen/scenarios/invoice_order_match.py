"""Invoice for a received order. AL: src/Scenarios/Catalog/InvoiceOrderMatch/ (codeunit "PADev Invoice Order Match":
purchase order PADEV-PO-1001, 4 chairs and 6 monitor stands, received in full; interface and enum "PADev Order Match
Variant").
"""
from facts import InvoiceFacts, Line, consistent_invoice, line
from fixture_library import BRIGHTLINE, CRONUS, ERGONOMIC_CHAIR, MONITOR_STAND
from layouts import MINIMAL, SIDEBAR, Layout
from scenario import Scenario, Variant

ORDER_NO = "PADEV-PO-1001"  # the No. of the AL purchase order fixture


class OrderMatchVariant(Variant):
    """Defaults = BASE: quotes the order, lines worded as ordered."""
    layout: Layout[InvoiceFacts] = SIDEBAR
    invoice_no = "BLF-2026-0457"
    order_reference: str | None = ORDER_NO
    lines: tuple[Line, ...] = (line(ERGONOMIC_CHAIR, 4, 189.00), line(MONITOR_STAND, 6, 42.00))

    def facts(self) -> InvoiceFacts:
        return consistent_invoice(BRIGHTLINE, CRONUS, self.invoice_no, "14/11/2026", "14/12/2026", self.lines, 0.25,
                                  order_reference=self.order_reference)


class Base(OrderMatchVariant):
    """AL: codeunit "PADev OrderMatch Base"."""
    code = "BASE"


class NoReference(OrderMatchVariant):
    """AL: codeunit "PADev OrderMatch No Reference". No order reference, the vendor's own wording, another order."""
    code = "NO-REFERENCE"
    layout = MINIMAL
    invoice_no = "BLF-2026-0458"
    order_reference = None
    lines = (line("Monitor riser, adjustable height", 6, 42.00), line("Mesh-back ergonomic task chair", 4, 189.00))


class InvoiceOrderMatch(Scenario[OrderMatchVariant]):
    al_name = "Invoice Order Match"
    pdf_name = "InvoiceOrderMatch"
    variants = [Base(), NoReference()]

    def document(self, v: OrderMatchVariant):
        return v.layout, v.facts()
