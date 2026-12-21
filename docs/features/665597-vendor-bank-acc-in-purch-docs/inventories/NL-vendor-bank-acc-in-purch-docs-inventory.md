# NL Vendor Bank Account on Purchase Documents - Delocalization Inventory

## Metadata
- **Country Code:** NL
- **Feature:** Vendor bank account on purchase documents ("Bank Account Code" on documents, "Bank Account" on posted documents, field 11000001)
- **Generated:** 2026-12-21
- **Source:** AL LSP (App/Views/NL)
- **Work item:** ADO 665597. The W1 slice adds field 288 to "Purchase Header", "Purch. Inv. Header", "Purch. Cr. Memo Hdr." and "Purchase Header Archive", and posts it to "Recipient Bank Account".
- **Paths:** In this enlistment the NL layer is `App/BCApps/src/Layers/NL/` (the skill's `App/Layers/NL/`). The `App/Views/NL` files are symlinks to these layer files, so line numbers are the same.
- **How references were found:** Searches ran after a clean language-server restart with only the NL projects loaded. `findReferences` on field 11000001: "Purchase Header" (11), "Purch. Inv. Header" (1), "Purch. Cr. Memo Hdr." (1). `findReferences` on the page controls that show the field, to catch test-page use. `findReferences` on W1 "Recipient Bank Account" in "Vendor Ledger Entry" (26) and "Gen. Journal Line" (51), and on Vendor "Preferred Bank Account Code" (28). Each reference was compared with the W1 copy of its file (`git diff --no-index`). Only NL-added lines are listed.
- **Scope:** Purchase side only. The sales, service and employee equivalents are noted under Observations but not traced.

## Core Objects

NL has no objects of its own for this feature. The feature is an NL field on standard purchase tables plus NL code in standard objects. The NL Telebank objects that read the account are listed under Detailed Code Modifications.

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
| "Purchase Header" (Table 38) | "Bank Account Code" | 11000001 | Code[20] | Vendor bank account to pay for this document. TableRelation `"Vendor Bank Account".Code where("Vendor No." = field("Pay-to Vendor No."))`. Has no OnValidate trigger. Filled from the pay-to vendor's "Preferred Bank Account Code". |
| "Purch. Inv. Header" (Table 122) | "Bank Account" | 11000001 | Code[20] | Posted copy. TransferFields fills it because the field number is the same (the name differs). Its TableRelation uses "Buy-from Vendor No.". |
| "Purch. Cr. Memo Hdr." (Table 124) | "Bank Account" | 11000001 | Code[20] | Posted copy, filled by TransferFields. Its TableRelation uses "Buy-from Vendor No.". |

"Purch. Rcpt. Header" (Table 120) and "Purchase Header Archive" (Table 5109) have no field 11000001.

### Detailed Code Modifications

#### "Purchase Header" (Table 38) - `App/BCApps/src/Layers/NL/BaseApp/Purchases/Document/PurchaseHeader.Table.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| field(11000001) "Bank Account Code" (declaration) | 2910-2914 | NEW | Field declaration. |
| "Pay-to Vendor No." - OnValidate | 274 | INLINE | `"Bank Account Code" := Vend."Preferred Bank Account Code";` Each validation of "Pay-to Vendor No." resets the field to the new pay-to vendor's preferred account. Line 273 in the same NL block is "Transaction Mode Code" (Telebank). |

**Variables added:** none

---

#### "Purch. Inv. Header" (Table 122) - `App/BCApps/src/Layers/NL/BaseApp/Purchases/History/PurchInvHeader.Table.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| field(11000001) "Bank Account" (declaration) | 732-736 | NEW | Field declaration in the NL field block (lines 727-736). |

**Variables added:** none

---

#### "Purch. Cr. Memo Hdr." (Table 124) - `App/BCApps/src/Layers/NL/BaseApp/Purchases/History/PurchCrMemoHdr.Table.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| field(11000001) "Bank Account" (declaration) | 684-688 | NEW | Field declaration in the NL field block (lines 674-688). |

**Variables added:** none

---

#### "Gen. Journal Line" (Table 81) - `App/BCApps/src/Layers/NL/BaseApp/Finance/GeneralLedger/Journal/GenJournalLine.Table.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| CopyFromPurchHeaderPayment | 7356 | INLINE | `"Recipient Bank Account" := PurchHeader."Bank Account Code";` Invoices and credit memos copy the document account to their vendor ledger entry. This is the same W1 procedure the slice will change. Line 7355 is "Transaction Mode Code". |
| SetJournalLineFieldsFromApplication | 6614, 6622 | INLINE | Manual application in a payment journal copies the applied vendor ledger entry's "Recipient Bank Account" to the journal line. Line 6614 handles "Applies-to ID" (first applied entry); line 6622 handles "Applies-to Doc. No.". |
| SetRecipientBankAccount | 8543-8551 | NEW | Validates "Recipient Bank Account" with the given code. Does nothing if the code is blank. |

**Variables added:** none

---

#### "Purchase-Post Prepayments" (Codeunit 444) - `App/BCApps/src/Layers/NL/BaseApp/Purchases/Posting/PurchasePostPrepayments.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| PostVendorEntry | 1314 | INLINE | `GenJnlLine."Recipient Bank Account" := PurchHeader."Bank Account Code";` Prepayment documents carry the account. This line runs after the W1 call `CopyFromPurchHeaderPrepmtPost` on line 1312. Line 1313 is "Transaction Mode Code". |

**Variables added:** none

---

#### "Vend. Entry-Edit" (Codeunit 113) - `App/BCApps/src/Layers/NL/BaseApp/Purchases/Payables/VendEntryEdit.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| OnRun | 55 | INLINE | `VendLedgEntry."Recipient Bank Account" := Rec."Recipient Bank Account";` Assigns the field directly. W1 line 64 already validates the same field, so this line is redundant. Line 54 is "Transaction Mode Code". |

**Variables added:** none

---

#### "SEPA CT-Prepare Source" (Codeunit 1222) - `App/BCApps/src/Layers/NL/BaseApp/Bank/DirectDebit/SEPACTPrepareSource.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| CreateTempJnlLines | 69-120 | BLOCK | Builds the SEPA credit transfer lines from Telebank payment history lines. Line 102 sets `"Recipient Bank Account" := PaymentHistoryLine.Bank`. |

**Variables added:** see the NL block (payment history records)

---

#### "Get Proposal Entries" (Report 11000000, NL local, Telebank) - `App/BCApps/src/Layers/NL/BaseApp/Local/Bank/Payment/GetProposalEntries.Report.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| "Vendor Ledger Entry" (request filter) | 79 | INLINE | Users can filter open vendor entries by "Recipient Bank Account". |
| "Vendor Ledger Entry" - OnAfterGetRecord | 108 | INLINE | `DetailLine.Bank := "Recipient Bank Account";` Each detail line keeps the account of its ledger entry. |
| "Detail Line" - OnAfterGetRecord | 198 | INLINE | When the transaction mode combines entries, the matching proposal line is found by our bank, account, **Bank**, transaction mode, currency and date. The result is one payment per vendor bank account. |

**Variables added:** none (NL-only object)

---

#### "Proposal Line" (Table 11000000, NL local, Telebank) - `App/BCApps/src/Layers/NL/BaseApp/Local/Bank/Payment/ProposalLine.Table.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| "Account No." - OnValidate | 87-88 | INLINE | A proposal line entered by hand takes "Bank" from the vendor's "Preferred Bank Account Code". |

**Variables added:** none (NL-only object)

---

#### "Process Proposal Lines" (Codeunit 11000000, NL local, Telebank) - `App/BCApps/src/Layers/NL/BaseApp/Local/Bank/Payment/ProcessProposalLines.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| CreatePaymentHistoryLine | 553 | INLINE | `PaymentHistoryLine.Bank := ProposalLine.Bank;` The payment history line used for export keeps the proposal line's account. |

**Variables added:** none (NL-only object)

---

### Extension Objects (TableExt, PageExt, Codeunits)

| Object | File | Purpose |
|---|---|---|

None on the purchase side. The NL service table and page extensions carry the customer-side field, which is out of scope.

### Pages/Controls Referencing Core Objects

| Host Page | What | Purpose |
|---|---|---|
| "Purchase Quote" (Page 49) | "Bank Account Code" after "Transaction Mode Code" | Lets the user edit the document account |
| "Purchase Order" (Page 50) | "Bank Account Code" after "Transaction Mode Code" | Lets the user edit the document account |
| "Purchase Invoice" (Page 51) | "Bank Account Code" after "Transaction Mode Code" | Lets the user edit the document account |
| "Purchase Credit Memo" (Page 52) | "Bank Account Code" after "Transaction Mode Code" | Lets the user edit the document account |
| "Purchase Return Order" (Page 6640) | "Bank Account Code" after "Transaction Mode Code" | Lets the user edit the document account |
| "Posted Purchase Invoice" (Page 138) | "Bank Account" after "Transaction Mode" (Editable = false) | Shows the posted value |
| "Posted Purchase Credit Memo" (Page 140) | "Bank Account" after "Transaction Mode" (Editable = false) | Shows the posted value |
| "Vendor Ledger Entries" (Page 29) | NL control "Recipient Bank Account" after "Transaction Mode Code" | Shows the W1 field. W1's own `RecipientBankAcc` control is also on the page, so it appears twice. |
| "General Journal" (Page 39) | NL control "Recipient Bank Account" after "Transaction Mode Code" | Shows the W1 field on journal lines |

The field is not on the "Blanket Purchase Order" page.

## Permissions

| Permission Set | Core Objects Referenced |
|---|---|

None. Fields on standard tables need no permission entries.

## Tests

| Test Codeunit (ID) | File | Covers |
|---|---|---|
| "UT PAG Telebank" (144036) | App/BCApps/src/Layers/NL/Tests/Local/UTPAGTelebank.Codeunit.al | Lookup of "Bank Account Code" on the document pages: OnLookupBankAccountCodePurchaseQuote, ...PurchaseOrder, ...PurchaseReturnOrder, ...PurchaseInvoice, ...PurchaseCreditMemo. |
| "ERM Purchase Doc. Amounts" (144032) | App/BCApps/src/Layers/NL/Tests/Local/ERMPurchaseDocAmounts.Codeunit.al | RecipientBankAccountRetrivedFromVendorNotFromVendorLedgerEntryWhileApplied: the document account reaches the ledger entry, and manual application takes it (bug 523612, same test as ES). |
| "Purchase Document - VAT" (144541) | App/BCApps/src/Layers/NL/Tests/Local/PurchaseDocumentVAT.Codeunit.al | The Telebank proposal line's Bank equals the invoice's "Bank Account Code": GetProposalEntriesReportForPurchInvWithCurrency, ...WithNewCurrency, ...WithoutCurrency, ...WithOurBankCurrency, GetProposalEntriesSeparateLinesByForeignCurrency, GetProposalEntriesReportForMultiplePurchInvWithCurrency. |
| "UT COD Telebank" (144057) | App/BCApps/src/Layers/NL/Tests/Local/UTCODTelebank.Codeunit.al | OnRunVendorEntryEdit: editing "Recipient Bank Account" on a ledger entry. OnRunSEPACTPrepareSource: the SEPA credit transfer line takes the payment history line's bank. |
| "UT TAB Telebank" (144055) | App/BCApps/src/Layers/NL/Tests/Local/UTTABTelebank.Codeunit.al | Indirect. OnValidateAccountNoGenJournalLineVend and related tests: "Recipient Bank Account" on a journal line comes from the vendor's preferred account (W1 behavior), with an NL variant for employees. |

Indirect, only setting a vendor's preferred account in setup: "ERM MISC" (144018), "ERM Telebank" (144037), "Test SEPA PAIN 008.001.02" (144102), "Test SEPA CT v03" (144101), "Test SEPA CT v09" (144103), "Test SEPA PAIN 008.001.08" (144104), "ERM Cash Bank Giro Journal" (144009).

## Demo Data

### DemoTool

| Codeunit | File | Purpose |
|---|---|---|
| "Create Local Funct. Demo Data" (160000) | App/BCApps/src/Layers/NL/DemoTool/CreateLocalFunctDemoData.Codeunit.al | Indirect. Sets the vendor's "Preferred Bank Account Code" (line 518; customers on line 494). Demo purchase documents get "Bank Account Code" through the NL default. |

### ContosoCoffee

| Codeunit | File | Purpose |
|---|---|---|

No NL Contoso data sets the field or a preferred account.

## Summary Statistics

| Category | Count |
|---|---|
| Core Tables | 0 |
| Core Codeunits | 0 |
| Core Reports | 0 |
| Core Pages | 0 |
| Fields on Standard Objects | 3 |
| Modified Standard Objects | 7 |
| Modified NL Local Objects (Telebank) | 3 |
| Pages Showing the Field | 7 (plus 2 pages with an extra "Recipient Bank Account" control) |
| Test Codeunits | 4 direct, 8 indirect |
| Demo Data Codeunits | 1 (indirect) |

## Observations for the W1 Slice

1. **Closest to the W1 plan.** NL already sets "Recipient Bank Account" inside `CopyFromPurchHeaderPayment`, where the W1 slice will add its own line. The NL layer copy of "Gen. Journal Line" would then have two assignments in one procedure. For prepayments NL uses "Purchase-Post Prepayments".PostVendorEntry, after `CopyFromPurchHeaderPrepmtPost`, so NL's value would win there.
2. **Default value.** NL resets the field to the pay-to vendor's preferred account on each "Pay-to Vendor No." validation, the same as ES.
3. **Tables.** Posted invoices and credit memos have the field but under another name ("Bank Account"), and their relations point to "Buy-from Vendor No.". Receipts and archives do not have it. The W1 slice plans an archive field.
4. **Manual application.** NL copies the applied entry's account, as ES does. Unlike ES, it does not fall back to the preferred account when the application is cleared.
5. **Payment split already exists in Telebank.** NL does not change Suggest Vendor Payments. Telebank proposals carry each ledger entry's account to its detail line, and combined entries make one payment per vendor bank account. That is the split the W1 slice wants for Summarize per Vendor. Payment history and the SEPA credit transfer export keep the account.
6. **Small issues.** "Vend. Entry-Edit" has a redundant direct assignment next to W1's Validate. "Vendor Ledger Entries" shows "Recipient Bank Account" twice.
7. **No safeguards.** The field has no "Status = Open" check. Nothing prevents deleting a vendor bank account that open documents use.
8. **Sales, service and employee, out of scope.** "Bank Account Code" is on "Sales Header"; "Bank Account" is on "Sales Invoice Header" and "Sales Cr.Memo Header"; 6 service table extensions carry the same field. Related NL code: `CopyFromSalesHeaderPayment` (7451-7452), "Sales-Post Prepayments".PostCustomerEntry (1474-1475) and `ServDocumentMgtNL`. For employees, `GetEmployeeAccount` (8012) and `GetEmployeeBalAccount` (8071) set "Recipient Bank Account" to the employee number.
