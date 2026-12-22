"""Utility bill for a one-line order. AL: src/Scenarios/Catalog/InvoiceUtilityBill/ (codeunit "PADev Invoice Utility
Bill": purchase order PADEV-PO-1002, one G/L line for the bill's net total, received; interface and enum "PADev Utility
Bill Variant").
The net total of a variant's charges is its AL GetOrderAmount: change the charges here, change the amount there.
"""
from facts import Line, Party, UtilityBillFacts, line, totals
from fixture_library import CRONUS, NORTHGRID, SKYLINE
from layouts import UTILITY
from scenario import Scenario, Variant


class UtilityBillVariant(Variant):
    """Defaults = BASE: Northgrid electricity, net 1,547.03."""
    vendor: Party = NORTHGRID
    headline = "Your electricity bill"
    number = "NGE-7781-1026"
    account_no = "7781 0042 19"
    meter_point = "20 0012 3456 7890 1"
    charges: tuple[Line, ...] = (
        line("Standing charge", 31, 0.65, "days"),
        line("Day units", 4820, 0.241, "kWh"),
        line("Night units", 1960, 0.153, "kWh"),
        line("Climate Change Levy", 6780, 0.0078, "kWh"),
        line("Metering services", 1, 12.50, "month"),
    )
    notes: tuple[str, ...] = ("Electricity supplied to 5 The Ring, London W2 8HG.",)

    def facts(self) -> UtilityBillFacts:
        return UtilityBillFacts(
            self.vendor, CRONUS, self.number, "02/11/2026", "16/11/2026", self.charges, **totals(self.charges, 0.25),
            headline=self.headline, account_no=self.account_no, supply_period="01/10/2026 - 31/10/2026",
            meter_point=self.meter_point, notes=self.notes)


class Base(UtilityBillVariant):
    """AL: codeunit "PADev UtilityBill Base"."""
    code = "BASE"


class Telecom(UtilityBillVariant):
    """AL: codeunit "PADev UtilityBill Telecom". Net 326.52."""
    code = "TELECOM"
    vendor = SKYLINE
    headline = "Your phone and broadband bill"
    number = "SKY-30418-1026"
    account_no = "30418 7720"
    meter_point = ""
    charges = (
        line("Line rental", 3, 18.00, "lines"),
        line("Fibre broadband 500 Mb", 1, 42.00, "month"),
        line("Mobile plans", 12, 15.00, "plans"),
        line("Calls to UK mobiles", 384, 0.045, "min"),
        line("International calls", 57, 0.32, "min"),
        line("Roaming data", 2.5, 6.00, "GB"),
    )
    notes = ("Business account: 3 landlines, 1 broadband connection, 12 mobile plans.",)


class InvoiceUtilityBill(Scenario[UtilityBillVariant]):
    al_name = "Invoice Utility Bill"
    pdf_name = "InvoiceUtilityBill"
    variants = [Base(), Telecom()]

    def document(self, v: UtilityBillVariant):
        return UTILITY, v.facts()
