"""Layouts: how a document looks. Each one is its own module; export it here.

A layout declares the facts type it can draw (see ../facts.py) and draws it with ../pdf_writer.py.
- classic:  coloured band, gridded table (invoices and credit notes)
- sidebar:  coloured sidebar, monospace header block, no grid (invoices and credit notes)
- minimal:  no colour, thin rules, grey labels (invoices and credit notes)
- utility:  utility bill with account box and usage/rate columns (needs UtilityBillFacts)
"""
from .base import Layout
from .classic import CLASSIC, Classic
from .minimal import MINIMAL, Minimal
from .sidebar import SIDEBAR, Sidebar
from .utility import UTILITY, Utility

__all__ = ["Layout", "Classic", "CLASSIC", "Minimal", "MINIMAL", "Sidebar", "SIDEBAR", "Utility", "UTILITY"]
