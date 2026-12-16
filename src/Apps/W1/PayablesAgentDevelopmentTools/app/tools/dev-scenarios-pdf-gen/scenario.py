"""Scenario and variant: the PDF side of the AL scenarios (enum "PADev Scenario", src/Scenarios/Catalog/<Scenario>/).

Naming conventions connect AL and Python (no data file in between):
- One module per AL scenario in scenarios/: enum value 'Invoice No Order' -> folder InvoiceNoOrder -> invoice_no_order.py.
- A variant has the AL variant code (the value name of the scenario's variant enum, e.g. BASE, OTHER-VENDOR).
- Its document is <pdf_name>.<CODE>.pdf, the name the AL variant returns from GetPdfResourceName.
- Only variants with their own document are listed. Variants where only the BC data differs reuse another variant's
  PDF in AL and don't appear here.

Roles:
- A Layout (layouts/) knows how a document looks and which facts it needs.
- A scenario defines its own Variant class with what can differ between its documents (e.g. the layout, the lines);
  each variant is a subclass that overrides only what it changes.
- The scenario combines them: document(variant) -> (layout, facts).
"""
from __future__ import annotations

from pathlib import Path
from typing import Any, ClassVar, Generic, TypeVar

from layouts import Layout


class Variant:
    code: ClassVar[str]

    def __repr__(self) -> str:
        return f"<variant {self.code}>"


V = TypeVar("V", bound=Variant)


class Scenario(Generic[V]):
    al_name: ClassVar[str]       # AL enum value name, e.g. 'Invoice No Order'
    pdf_name: ClassVar[str]      # file name prefix, e.g. 'InvoiceNoOrder'
    variants: ClassVar[list]     # list[V]

    def document(self, variant: V) -> tuple[Layout, Any]:
        raise NotImplementedError

    def pdf_file(self, variant: V) -> str:
        return f"{self.pdf_name}.{variant.code}.pdf"

    def check(self) -> None:
        codes = [v.code for v in self.variants]
        if not codes:
            raise ValueError(f"{self.al_name}: no variants")
        if len(set(codes)) != len(codes):
            raise ValueError(f"{self.al_name}: duplicate variant codes {codes}")
        for code in codes:
            if not code or code != code.upper() or len(code) > 20 or "." in code or " " in code:
                raise ValueError(f"{self.al_name}: variant code {code!r} must be non-empty, upper case, max 20, no dots or spaces (AL Code[20])")

    def render(self, out: Path) -> list[Path]:
        self.check()
        written = []
        for variant in self.variants:
            layout, facts = self.document(variant)
            path = out / self.pdf_file(variant)
            layout.render(path, facts)
            written.append(path)
        return written
