"""Invoice from an unknown vendor. AL: src/Scenarios/Catalog/InvoiceNewVendor/ (codeunit "PADev Invoice New Vendor": the
items are fixtures, the vendor is not; the vendor a run creates is found by the name and VAT registration no. printed
here; interface and enum "PADev New Vendor Variant").
"""
from facts import InvoiceFacts, Line, Party, consistent_invoice, line
from fixture_library import BLUEWATER, BUSINESS_CARDS, CRONUS, FERNHILL, FLYERS, ROLL_UP_BANNER
from layouts import MINIMAL, SIDEBAR, Layout
from scenario import Scenario, Variant


class NewVendorVariant(Variant):
    """Defaults = BASE."""
    layout: Layout[InvoiceFacts] = MINIMAL
    vendor: Party = FERNHILL  # AL: GetCreatedVendor (same name and VAT registration no.)
    invoice_no = "FPS-0388"
    date = "03/11/2026"
    due_date = "03/12/2026"
    lines: tuple[Line, ...] = (line(BUSINESS_CARDS, 4, 32.00), line(FLYERS, 2, 85.00), line(ROLL_UP_BANNER, 1, 120.00))

    def facts(self) -> InvoiceFacts:
        return consistent_invoice(self.vendor, CRONUS, self.invoice_no, self.date, self.due_date, self.lines, 0.25)


class Base(NewVendorVariant):
    """AL: codeunit "PADev NewVendor Base"."""
    code = "BASE"


class OtherVendor(NewVendorVariant):
    """AL: codeunit "PADev NewVendor Other Vendor"."""
    code = "OTHER-VENDOR"
    layout = SIDEBAR
    vendor = BLUEWATER
    invoice_no = "BWS-1147"
    date = "06/11/2026"
    due_date = "06/12/2026"
    lines = (line(ROLL_UP_BANNER, 3, 120.00), line(BUSINESS_CARDS, 2, 32.00))


class InvoiceNewVendor(Scenario[NewVendorVariant]):
    al_name = "Invoice New Vendor"
    pdf_name = "InvoiceNewVendor"
    variants = [Base(), OtherVendor()]

    def document(self, v: NewVendorVariant):
        return v.layout, v.facts()
