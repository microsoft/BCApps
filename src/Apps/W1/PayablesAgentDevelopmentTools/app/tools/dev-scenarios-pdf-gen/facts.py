"""Facts: what layouts need to draw a document. Plain, immutable data; no BC and no scenario knowledge.

Facts are what the document PRINTS, not what it should add up to: amounts, taxes and totals are given, never derived,
so a variant can print inconsistent documents (a wrong total, an off-by-a-cent line, no tax breakdown, ...). The helpers
`line` and `consistent_invoice` build the common, arithmetically consistent case; start from them and change what the
variant needs (dataclasses.replace).

Values that BC is supposed to know (vendor identity, item descriptions, prices) must match the AL fixtures of the
scenario that uses them (see fixture_library.py and the scenario's AL folder).
"""
from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True)
class Party:
    """A vendor as printed on its documents."""
    name: str
    address: str
    post_code: str
    city: str
    country: str
    vat_registration_no: str
    email: str


@dataclass(frozen=True)
class Buyer:
    """Who the document is addressed to (the BC company)."""
    name: str
    address_lines: tuple[str, ...]


@dataclass(frozen=True)
class Line:
    description: str
    quantity: float
    unit_price: float
    amount: float              # printed as is (see `line` for quantity x unit price)
    unit_of_measure: str = "PCS"


@dataclass(frozen=True)
class TaxLine:
    """One tax row of the totals. The layout words it from `rate` in its own style, unless `label` is given."""
    rate: float | None         # e.g. 0.20; None = no rate printed
    amount: float
    label: str | None = None   # replaces the layout's wording, e.g. 'Reverse charge'


@dataclass(frozen=True)
class InvoiceFacts:
    """An invoice or a credit note (title), as printed."""
    vendor: Party
    buyer: Buyer
    number: str
    date: str                  # printed as is (e.g. dd/mm/yyyy)
    due_date: str              # blank = not printed (e.g. a credit note)
    lines: tuple[Line, ...]
    net: float | None          # subtotal excluding tax; None = the row is not printed
    taxes: tuple[TaxLine, ...] # empty = no tax rows
    total: float
    currency: str = "GBP"
    order_reference: str | None = None      # the buyer's purchase order the document quotes
    title: str = "Invoice"                  # e.g. "Credit note"
    original_invoice: str | None = None     # the invoice a credit note refers to
    notes: tuple[str, ...] = ()             # free text near the totals


@dataclass(frozen=True)
class UtilityBillFacts(InvoiceFacts):
    """A utility bill: an invoice with the supply details utility companies print."""
    headline: str = "Your bill"   # e.g. "Your electricity bill"
    account_no: str = ""
    supply_period: str = ""
    meter_point: str = ""          # blank = not printed


def totals(lines: tuple[Line, ...], vat_rate: float) -> dict:
    """net, taxes and total of a document that adds up: net = sum of the line amounts, one VAT row at vat_rate.
    For any facts type: InvoiceFacts(..., **totals(lines, 0.25))."""
    net = round(sum(l.amount for l in lines), 2)
    vat = round(net * vat_rate, 2)
    return {"net": net, "taxes": (TaxLine(vat_rate, vat),), "total": round(net + vat, 2)}


def line(description: str, quantity: float, unit_price: float, unit_of_measure: str = "PCS") -> Line:
    """A line whose amount is quantity x unit price."""
    return Line(description, quantity, unit_price, round(quantity * unit_price, 2), unit_of_measure)


def consistent_invoice(vendor: Party, buyer: Buyer, number: str, date: str, due_date: str, lines: tuple[Line, ...],
                       vat_rate: float, **extra) -> InvoiceFacts:
    """An invoice (or credit note, title=...) that adds up, see `totals`. vat_rate is what the document prints; BC
    computes its own VAT from its posting setup. extra: the optional InvoiceFacts fields (order_reference, title, ...)."""
    return InvoiceFacts(vendor, buyer, number, date, due_date, lines, **totals(lines, vat_rate), **extra)
