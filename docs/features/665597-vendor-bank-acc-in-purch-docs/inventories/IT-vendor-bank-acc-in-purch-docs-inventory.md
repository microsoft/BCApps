# IT Vendor Bank Account on Purchase Documents - Delocalization Inventory

## Metadata
- **Country Code:** IT
- **Feature:** Vendor bank account on purchase documents ("Bank Account", field 12172)
- **Generated:** 2026-12-21
- **Source:** AL LSP (App/Views/IT)
- **Work item:** ADO 665597. The W1 slice adds field 288 to "Purchase Header", "Purch. Inv. Header", "Purch. Cr. Memo Hdr." and "Purchase Header Archive", and posts it to "Recipient Bank Account".
- **Paths:** In this enlistment the IT layer is `App/BCApps/src/Layers/IT/` (the skill's `App/Layers/IT/`). The `App/Views/IT` files are symlinks to these layer files, so line numbers are the same.
- **How references were found:** Searches ran after a clean language-server restart with only the IT projects loaded. `findReferences` on "Bank Account" (12172): "Purchase Header" 11 references, "Purch. Inv. Header" 0, "Purchase Header Archive" 0. `findReferences` on W1 "Recipient Bank Account" in "Vendor Ledger Entry" (17) and "Gen. Journal Line" (49). `findReferences` on Vendor "Preferred Bank Account Code" (12). Each reference was compared with the W1 copy of its file (`git diff --no-index`). Only IT-added lines are listed.
- **Scope:** Purchase side only. The sales and service field "Bank Account" (12172) is on 5 sales tables and 3 service table extensions. It is noted under Observations but not traced.

## Core Objects

IT has no objects of its own for this feature. The feature is an IT field on standard purchase tables plus IT code in standard objects. The IT Vendor Bills objects that read the posted account are listed under Detailed Code Modifications.

### Tables

| Object Name | ID | File | Fields |
|---|---|---|---|

### Codeunits

| Object Name | ID | File | Key Procedures |
|---|---|---|---|

### Reports

| Object Name | ID | File | Purpose |
|---|---|---|---|

### Pages

| Object Name | ID | File | Purpose |
|---|---|---|---|

---

## Extension Symbols

### Fields on Standard Objects

| Host Object | Field Name | Field ID | Type | Purpose |
|---|---|---|---|---|
| "Purchase Header" (Table 38) | "Bank Account" | 12172 | Code[20] | Vendor bank account to pay for this document. TableRelation `"Vendor Bank Account".Code where("Vendor No." = field("Pay-to Vendor No."))`. Has no OnValidate trigger. Filled when "Buy-from Vendor No." is validated. |
| "Purch. Inv. Header" (Table 122) | "Bank Account" | 12172 | Code[20] | Posted copy, filled by TransferFields. Its TableRelation uses "Buy-from Vendor No.", not "Pay-to Vendor No.". No page shows it and no code reads it. |
| "Purchase Header Archive" (Table 5109) | "Bank Account" | 12172 | Code[20] | Archived copy, filled by TransferFields. Its TableRelation uses "Buy-from Vendor No.". No page shows it and no code reads it. |

"Purch. Cr. Memo Hdr." (Table 124) and "Purch. Rcpt. Header" (Table 120) have no field 12172. Posted credit memos and receipts do not keep the value.

### Detailed Code Modifications

#### "Purchase Header" (Table 38) - `App/BCApps/src/Layers/IT/BaseApp/Purchases/Document/PurchaseHeader.Table.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| field(12172) "Bank Account" (declaration) | 3205-3209 | NEW | Field declaration. |
| "Buy-from Vendor No." - OnValidate | 209-216 | BLOCK | Filters the pay-to vendor's bank accounts, narrowed to the vendor's "Preferred Bank Account Code" when that is set. Sets "Bank Account" to the first match, or blank if nothing matches. With no preferred account, the result is the pay-to vendor's first bank account. Line 218 in the same IT block is withholding tax and out of scope. |

**Variables added:** VendBankAccount (Record "Vendor Bank Account", global, line 3512)

---

#### "Purch. Inv. Header" (Table 122) - `App/BCApps/src/Layers/IT/BaseApp/Purchases/History/PurchInvHeader.Table.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| field(12172) "Bank Account" (declaration) | 785-789 | NEW | Field declaration in the IT field block (lines 727-798). |

**Variables added:** none

---

#### "Purchase Header Archive" (Table 5109) - `App/BCApps/src/Layers/IT/BaseApp/Purchases/Archive/PurchaseHeaderArchive.Table.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| field(12172) "Bank Account" (declaration) | 1026-1030 | NEW | Field declaration in the IT field block (lines 912-1097). |

**Variables added:** none

---

#### "Purch. Post Invoice" (Codeunit 816) - `App/BCApps/src/Layers/IT/BaseApp/Purchases/Posting/PurchPostInvoice.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| PostLedgerEntry | 758 | INLINE | `GenJnlLine."Recipient Bank Account" := PurchHeader."Bank Account";` The value reaches the vendor ledger entry of the invoice or credit memo. The other lines of the IT block (752-759) set due date, payment terms, payment discount, payment reference, payment method and related entry. The block runs **before** the W1 call `GenJnlLine.CopyFromPurchHeaderPayment(PurchHeader)` on line 765. |

**Variables added:** none

---

#### "Purchase-Post Prepayments" (Codeunit 444) - `App/BCApps/src/Layers/IT/BaseApp/Purchases/Posting/PurchasePostPrepayments.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| PostVendorEntry | 1405 | INLINE | `GenJnlLine."Recipient Bank Account" := PurchHeader."Bank Account";` Prepayment documents carry the account. This line runs **after** the W1 call `GenJnlLine.CopyFromPurchHeaderPrepmtPost` on line 1387. It is part of IT block 1404-1407. |

**Variables added:** none

---

#### "SEPA CT-Prepare Source" (Codeunit 1222) - `App/BCApps/src/Layers/IT/BaseApp/Bank/DirectDebit/SEPACTPrepareSource.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| InsertTempGenJnlLine | 108-138 | NEW | Builds a SEPA credit transfer line from an IT vendor bill line. Line 126 sets `"Recipient Bank Account" := VendorBillLine."Vendor Bank Acc. No."`. |

**Variables added:** none (new procedure)

---

#### "Suggest Vendor Bills" (Report 12177, IT local) - `App/BCApps/src/Layers/IT/BaseApp/Local/Bank/Payment/SuggestVendorBills.Report.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| "Vendor Ledger Entry" - OnAfterGetRecord | 33-34 | INLINE | With "Use Same ABI Code", an entry is included only if its "Recipient Bank Account" is a vendor bank account with the same ABI as the paying bank. Entries with a blank account are skipped in this mode. |
| CreateLine | 128 | INLINE | `VendorBillLine."Vendor Bank Acc. No." := "Vendor Ledger Entry"."Recipient Bank Account";` Each bill line ("Vendor Bill Line", Table 12182, field 12) pays to the account of its ledger entry. |

**Variables added:** none (IT-only object)

---

### Extension Objects (TableExt, PageExt, Codeunits)

| Object | File | Purpose |
|---|---|---|

None on the purchase side. The IT service table and page extensions carry the customer-side field, which is out of scope.

### Pages/Controls Referencing Core Objects

| Host Page | What | Purpose |
|---|---|---|
| "Purchase Order" (Page 50) | "Bank Account" in group "Invoice Details", after "Payment Method Code" | Lets the user edit the document account |
| "Purchase Invoice" (Page 51) | "Bank Account" in group "Invoice Details", after "Payment Method Code" | Lets the user edit the document account |
| "Subcontracting Order" (Page 12152, IT local) | "Bank Account" in group "Invoicing" | Lets the user edit the document account |

The field does not appear on the quote, credit memo, blanket order or return order pages, on posted invoice pages, or on archive pages.

## Permissions

| Permission Set | Core Objects Referenced |
|---|---|

None. Fields on standard tables need no permission entries.

## Tests

| Test Codeunit (ID) | File | Covers |
|---|---|---|
| "ERM  Miscellaneous" (144127) | App/BCApps/src/Layers/IT/Tests/Local/ERMMiscellaneous.Codeunit.al | PurchaseHeaderVendorBankAcc (scenario 361754): the field relates to "Pay-to Vendor No.". PrefferedBankAccInPurchHeader (219280): the vendor's preferred account fills the field. EmptyPrefferedBankAccInPurchHeader (219280): with no preferred account, the vendor's first bank account by code fills it. The same codeunit has the sales and service versions: SalesHeaderCustomerBankAcc, PrefferedBankAccInSalesHeader, EmptyPrefferedBankAccInSalesHeader, PrefferedBankAccInServiceHeader, EmptyPrefferedBankAccInServiceHeader. |
| "IT - SEPA CBI CT Test" (144020) | App/BCApps/src/Layers/IT/Tests/Local/ITSEPACBICTTest.Codeunit.al | Indirect. ExportTwoPaymentsWithDiffVendorsButSameBankSetupCombined sets "Recipient Bank Account" on payment lines for the CBI export. |

No IT test references the vendor ledger entry's "Recipient Bank Account". Posting, prepayments and Suggest Vendor Bills are not covered for this field.

## Demo Data

### DemoTool

| Codeunit | File | Purpose |
|---|---|---|

No IT demo data sets "Bank Account" on purchase documents. Vendors get a preferred account from W1 code ("Create C/V Bank Account", line 166, the same as W1). Demo documents therefore get the field through the IT default.

### ContosoCoffee

| Codeunit | File | Purpose |
|---|---|---|

No IT Contoso data sets the field or a preferred account.

## Summary Statistics

| Category | Count |
|---|---|
| Core Tables | 0 |
| Core Codeunits | 0 |
| Core Reports | 0 |
| Core Pages | 0 |
| Fields on Standard Objects | 3 |
| Modified Standard Objects | 6 |
| Modified IT Local Objects | 1 |
| Pages Showing the Field | 3 (1 IT local) |
| Test Codeunits | 1 direct, 1 indirect |
| Demo Data Codeunits | 0 |

## Observations for the W1 Slice

1. **Default value.** IT fills the field when "Buy-from Vendor No." is validated: the preferred account, or else the pay-to vendor's first bank account. Changing only "Pay-to Vendor No." does not update it, although the TableRelation is on Pay-to. ES resets the field on "Pay-to Vendor No." and never picks a first account.
2. **Tables differ from the W1 plan.** IT has the field on the archive (as W1 plans) but not on posted credit memos or receipts. The posted invoice and archive relations point to "Buy-from Vendor No.". No page shows the posted or archived value.
3. **Order of posting code.** For invoices and credit memos, IT's line 758 runs before `CopyFromPurchHeaderPayment` (line 765). A W1 assignment inside that procedure would overwrite IT's value; in ES the order is the other way round. For prepayments, IT's line 1405 runs after `CopyFromPurchHeaderPrepmtPost` (line 1387), so IT's value would win there.
4. **Payment.** IT does not change Suggest Vendor Payments, the Vendor Payment Buffer or manual application. IT's own payment flow (Suggest Vendor Bills, then "Vendor Bill Line", then SEPA credit transfer) uses the ledger entry's account. With "Use Same ABI Code", entries without an account are skipped.
5. **No safeguards.** The field has no "Status = Open" check. Nothing prevents deleting a vendor bank account that open documents use.
6. **Sales and service, out of scope.** "Bank Account" (12172) is on "Sales Header", "Sales Shipment Header", "Sales Invoice Header", "Sales Cr.Memo Header" and "Sales Header Archive", and on 3 service table extensions. Customer ledger entries get it from `SalesPostInvoice.Codeunit.al` PostLedgerEntry (675-682), `SalesPostPrepayments.Codeunit.al` PostCustomerEntry (1523-1529) and `ServicePostInvoice.Codeunit.al` PostLedgerEntry (420-427).
