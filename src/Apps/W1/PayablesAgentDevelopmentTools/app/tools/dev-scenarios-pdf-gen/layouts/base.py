"""Layout: the abstraction for how a document looks.

A layout declares the facts it can turn into a document (`needs`, e.g. InvoiceFacts) and draws them on a page
(pdf_writer.Canvas, no third-party dependencies). It knows nothing about scenarios: a scenario variant picks a layout and
builds the facts for it (see ../scenario.py). Unchanged facts give byte-identical files.
"""
from __future__ import annotations

from pathlib import Path
from typing import ClassVar, Generic, TypeVar

from facts import TaxLine
from pdf_writer import A4, Canvas

F = TypeVar("F")

PAGE_WIDTH, PAGE_HEIGHT = A4


class Layout(Generic[F]):
    name: ClassVar[str]
    needs: ClassVar[type]

    def render(self, path: Path, facts: F) -> None:
        if not isinstance(facts, self.needs):
            raise TypeError(f"layout {self.name} needs {self.needs.__name__}, got {type(facts).__name__}")
        page = Canvas(A4)
        self.draw(page, facts)
        page.save(path, self.title(facts))

    def title(self, facts: F) -> str:
        return self.name

    def draw(self, page: Canvas, facts: F) -> None:
        raise NotImplementedError

    def __repr__(self) -> str:
        return f"<layout {self.name}>"


def money(value: float) -> str:
    return f"{value:,.2f}"


def tax_label(tax: TaxLine, wording: str) -> str:
    """The tax row's label: its own, or the layout's wording with {rate} (e.g. 'VAT {rate}' -> 'VAT 20%')."""
    if tax.label is not None:
        return tax.label
    if tax.rate is None:
        return wording.replace("{rate}", "").strip(" @")
    return wording.replace("{rate}", f"{tax.rate * 100:g}%")


def text_block(page: Canvas, x: float, y: float, rows, size: float = 9, leading: float = 12, font: str = "Helvetica") -> float:
    page.set_font(font, size)
    for row in rows:
        page.text(x, y, row)
        y -= leading
    return y
