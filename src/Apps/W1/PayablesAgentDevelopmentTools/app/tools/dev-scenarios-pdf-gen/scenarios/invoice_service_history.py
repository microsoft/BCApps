"""Invoice for services billed before. AL: src/Scenarios/Catalog/InvoiceServiceHistory/ (codeunit "PADev Invoice
Service History": the vendor's two posted invoices with the same services, and the accounts they went to; interface
and enum "PADev Service History Variant").
"""
from facts import InvoiceFacts, Line, consistent_invoice, line
from fixture_library import CRONUS, KESTREL
from layouts import CLASSIC, MINIMAL, Layout
from scenario import Scenario, Variant

# The service descriptions of the vendor's posted invoices (AL: the posted invoice fixtures of the scenario).
IT_SUPPORT = "Managed IT support, monthly retainer"
LICENCES = "Microsoft 365 Business Standard licences"
TRAVEL = "On-site engineer visit, travel"


class ServiceHistoryVariant(Variant):
    """Defaults = BASE: the services worded as on the previous invoices."""
    layout: Layout[InvoiceFacts] = MINIMAL
    lines: tuple[Line, ...] = (line(IT_SUPPORT, 1, 850.00, ""), line(LICENCES, 27, 10.30, ""), line(TRAVEL, 1, 71.20, ""))

    def facts(self) -> InvoiceFacts:
        return consistent_invoice(KESTREL, CRONUS, "KCS-2026-1002", "05/11/2026", "05/12/2026", self.lines, 0.25)


class Base(ServiceHistoryVariant):
    """AL: codeunit "PADev SvcHistory Base"."""
    code = "BASE"


class Reworded(ServiceHistoryVariant):
    """AL: codeunit "PADev SvcHistory Reworded". The same services in the vendor's new wording, in another order."""
    code = "REWORDED"
    layout = CLASSIC
    lines = (
        line("Engineer travel to your London office (19/11)", 1, 71.20, ""),
        line("IT support - November 2026 (retainer)", 1, 850.00, ""),
        line("M365 Business Standard - 27 users", 27, 10.30, ""),
    )


class InvoiceServiceHistory(Scenario[ServiceHistoryVariant]):
    al_name = "Invoice Service History"
    pdf_name = "InvoiceServiceHistory"
    variants = [Base(), Reworded()]

    def document(self, v: ServiceHistoryVariant):
        return v.layout, v.facts()
