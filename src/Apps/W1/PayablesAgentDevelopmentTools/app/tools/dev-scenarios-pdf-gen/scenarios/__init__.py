"""One module per AL scenario (enum "PADev Scenario"). Register each scenario here, in the enum's order."""
from .credit_memo_applied import CreditMemoApplied
from .invoice_new_vendor import InvoiceNewVendor
from .invoice_no_order import InvoiceNoOrder
from .invoice_order_match import InvoiceOrderMatch
from .invoice_service_history import InvoiceServiceHistory
from .invoice_utility_bill import InvoiceUtilityBill

SCENARIOS = [InvoiceNoOrder(), InvoiceServiceHistory(), InvoiceNewVendor(), InvoiceOrderMatch(), InvoiceUtilityBill(),
             CreditMemoApplied()]
