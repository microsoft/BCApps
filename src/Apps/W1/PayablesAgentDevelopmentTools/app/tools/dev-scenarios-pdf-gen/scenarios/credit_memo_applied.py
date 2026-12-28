"""Credit note for a posted invoice. AL: src/Scenarios/Catalog/CreditMemoApplied/ (codeunit "PADev Credit Memo Applied":
posted invoice SOS-10180 of Sunshine, 20 x A4 paper at 4.50 and 4 x desk lamp at 39.00; interface and enum "PADev Credit
Memo Variant").
"""
from facts import InvoiceFacts, Line, consistent_invoice, line
from fixture_library import A4_PAPER, CRONUS, DESK_LAMP, SUNSHINE
from layouts import CLASSIC, MINIMAL, Layout
from scenario import Scenario, Variant

ORIGINAL_INVOICE = "SOS-10180"  # the vendor invoice No. of the AL posted invoice fixture


class CreditMemoVariant(Variant):
    """Defaults = BASE: 2 damaged desk lamps credited."""
    layout: Layout[InvoiceFacts] = CLASSIC
    number = "SOS-CN-0042"
    lines: tuple[Line, ...] = (line(DESK_LAMP, 2, 39.00),)
    notes: tuple[str, ...] = (f"Credit for 2 lamps damaged in delivery, invoiced on {ORIGINAL_INVOICE}.",)

    def facts(self) -> InvoiceFacts:
        return consistent_invoice(SUNSHINE, CRONUS, self.number, "18/11/2026", "", self.lines, 0.25,
                                  title="Credit note", original_invoice=ORIGINAL_INVOICE, notes=self.notes)


class Base(CreditMemoVariant):
    """AL: codeunit "PADev CreditMemo Base"."""
    code = "BASE"


class PriceAdjustment(CreditMemoVariant):
    """AL: codeunit "PADev CreditMemo Price Adj.". A price difference on the paper of the same invoice."""
    code = "PRICE-ADJUSTMENT"
    layout = MINIMAL
    number = "SOS-CN-0043"
    lines = (line(f"Price adjustment: {A4_PAPER}", 20, 0.50),)
    notes = (f"Invoice {ORIGINAL_INVOICE} charged 4.50 per pack instead of the agreed 4.00.",)


class CreditMemoApplied(Scenario[CreditMemoVariant]):
    al_name = "Credit Memo Applied"
    pdf_name = "CreditMemoApplied"
    variants = [Base(), PriceAdjustment()]

    def document(self, v: CreditMemoVariant):
        return v.layout, v.facts()
