# CZ Vendor Bank Account on Purchase Documents - Delocalization Inventory

## Metadata
- **Country Code:** CZ
- **Feature:** Bank account on purchase documents ("Bank Account Code CZL", field 11720, plus bank-detail fields 11721-11726), Core Localization Pack for Czech
- **Generated:** 2026-12-21
- **Source:** AL LSP (App/Views/CZ and the CZ apps)
- **Work item:** ADO 665597. The W1 slice adds field 288 to "Purchase Header", "Purch. Inv. Header", "Purch. Cr. Memo Hdr." and "Purchase Header Archive", and posts it to "Recipient Bank Account".
- **Where the code lives:** CZ implements this in extension apps under `App/BCApps/src/Apps/CZ/`:
  - Core Localization Pack: fields, defaulting, posting, edits.
  - Banking Documents: payment orders and bank-statement matching.
  - Advance Payments.
  - Compensation.

  The CZ Base App layer (`App/BCApps/src/Layers/CZ/BaseApp`) has no code for it. Line numbers are from the app source files.
- **How references were found:**
  - The searches ran after a clean language-server restart. Loaded projects: the CZ Base App view, Core Localization Pack (app and test), Banking Documents (app and test), Advance Payments and Compensation.
  - `findReferences` on field 11720 in six table extensions: purchase header (36 references), posted invoice (12), posted credit memo (3), archive (7), vendor ledger entry (12) and journal line (33). These searches reach all loaded CZ apps.
  - The CZ apps get "Base Application" through the "Application" package. So searches that start from W1 fields in the CZ Base App do not see CZ app code. W1 fields used by CZ apps ("Preferred Bank Account Code", "Recipient Bank Account") were found by text search of `App/BCApps/src/Apps/CZ`.
- **Scope:** The purchase side and its payment chain. Sales, service, reminders, finance charge memos and the customer side use the same field. They are noted under Observations but not traced.

## Core Objects

CZ has no objects dedicated to this feature. The objects below are shared CZ localization objects that use the field: table extensions, event subscribers, Banking Documents and Advance Payments.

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
| "Purchase Header" (Table 38), via "Purchase Header CZL" (TableExt 11705) | "Bank Account Code CZL" | 11720 | Code[20] | Bank account for this document. Quotes, orders, invoices and blanket orders relate to the pay-to vendor's bank accounts. Credit memos and return orders relate to **your own** "Bank Account". OnValidate requires "Status = Open" when the user changes it, then copies or clears the bank details. |
| "Purchase Header" (Table 38) | "Bank Account No. CZL", "Bank Branch No. CZL", "Bank Name CZL", "Transit No. CZL", "IBAN CZL", "SWIFT Code CZL" | 11721-11726 | Text[30], Text[20], Text[100], Text[20], Code[50], Code[20] | Read-only snapshot of the selected account's details. |
| "Purchase Header" (Table 38) | "Third Party Bank Account CZL" | 11779 | Boolean (FlowField) | Whether the selected vendor bank account is a third-party account. |
| "Purch. Inv. Header" (Table 122), via "Purch. Inv. Header CZL" (TableExt 11730) | "Bank Account Code CZL" and details 11721-11726 | 11720 | Code[20] | Posted copy, filled by TransferFields. Relates to the pay-to vendor's bank accounts. Not editable on the page; "Posted Purch. Invoice - Update" can change it. |
| "Purch. Cr. Memo Hdr." (Table 124), via "Purch. Cr. Memo Hdr. CZL" (TableExt 11731) | "Bank Account Code CZL" and details 11721-11726 | 11720 | Code[20] | Posted copy. Relates to your own "Bank Account". Not editable. |
| "Purchase Header Archive" (Table 5109), via "Purchase Header Archive CZL" (TableExt 11733) | "Bank Account Code CZL" and details 11721-11726 | 11720 | Code[20] | Archived copy, with the same conditional relation as the header. |
| "Gen. Journal Line" (Table 81), via "Gen. Journal Line CZL" (TableExt 11723) | "Bank Account Code CZL" and "Bank Account No. CZL" (11721), "Transit No. CZL" (11724), "IBAN CZL" (11725), "SWIFT Code CZL" (11726) | 11720 | Code[20] | Carries the account through posting. The relation depends on account type and document type: a vendor invoice or refund points to a vendor bank account; a vendor payment or credit memo points to your bank account. |
| "Vendor Ledger Entry" (Table 25), via "Vendor Ledger Entry CZL" (TableExt 11721) | "Bank Account Code CZL" and details 11721, 11724-11726 | 11720 | Code[20] | The account posted on each entry. Payment orders read it from here. |
| "Posted Gen. Journal Line" (Table 181), via "Posted Gen. Journal Line CZL" (TableExt 31021) | "Bank Account Code CZL" | 11720 | Code[20] | Posted journal copy. Not traced. |

### Detailed Code Modifications

For CZ, these are extension objects (table extensions and event subscribers). CZ changes no Base App code. NEW marks a field or procedure that exists for this feature. INLINE marks lines inside a larger CZ procedure.

#### "Purchase Header CZL" (TableExtension 11705) - `App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/TableExtensions/PurchaseHeaderCZL.TableExt.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| field(11720) "Bank Account Code CZL" | 112-160 | NEW | Conditional relation (vendor bank account, or your own bank account on credit documents). OnValidate checks "Status = Open" on user change, then calls UpdateBankInfoCZL. |
| fields 11721-11726 (bank details) | 161-200 | NEW | Read-only snapshot fields. |
| field(11779) "Third Party Bank Account CZL" | 254-261 | NEW | FlowField on "Vendor Bank Account". |
| UpdateBankInfoCZL | 505-515 | NEW | Writes the code and the six details. |
| GetDefaulBankAccountNoCZL | 517-526 | NEW | Your default bank account for credit documents, by responsibility center and currency. |

**Variables added:** none

---

#### "Purch. Inv. Header CZL" (TableExtension 11730) - `App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/TableExtensions/PurchInvHeaderCZL.TableExt.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| field(11720) "Bank Account Code CZL" | 45-71 | NEW | Relates to the pay-to vendor's bank accounts. OnValidate refreshes the details; "Posted Purch. Invoice - Update" uses this. |
| fields 11721-11726 | 72-107 | NEW | Posted snapshot. |
| UpdateBankInfoCZL | 228-238 | NEW | Writes the code and the details. |

**Variables added:** none

---

#### "Purch. Cr. Memo Hdr. CZL" (TableExtension 11731) - `App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/TableExtensions/PurchCrMemoHdrCZL.TableExt.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| field(11720) "Bank Account Code CZL" | 42-48 | NEW | Relates to your own "Bank Account". Not editable. |
| fields 11721-11726 | 49-85 | NEW | Posted snapshot. |

**Variables added:** none

---

#### "Purchase Header Archive CZL" (TableExtension 11733) - `App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/TableExtensions/PurchaseHeaderArchiveCZL.TableExt.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| field(11720) "Bank Account Code CZL" | 38-44 | NEW | Same conditional relation as the header. |
| fields 11721-11726 | 45-81 | NEW | Archived snapshot. |

**Variables added:** none

---

#### "Gen. Journal Line CZL" (TableExtension 11723) - `App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/TableExtensions/GenJournalLineCZL.TableExt.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| field(11720) "Bank Account Code CZL" | 58-139 | NEW | Relation and OnValidate depend on account type and document type. Copies the details from the vendor, customer or company bank account; any other combination raises an error. |
| fields 11721, 11724-11726 | 140-166 | NEW | Account no., transit no., IBAN, SWIFT. |
| UpdateBankInfoCZL | 310-318 | NEW | Writes the code and the details. |

**Variables added:** none

---

#### "Vendor Ledger Entry CZL" (TableExtension 11721) - `App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/TableExtensions/VendorLedgerEntryCZL.TableExt.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| field(11720) "Bank Account Code CZL" | 38-80 | NEW | Relation by document type: invoice, refund, reminder or finance charge memo point to a vendor bank account; credit memo or payment point to your bank account. OnValidate copies the details. |
| fields 11721, 11724-11726 | 81-106 | NEW | Account no., transit no., IBAN, SWIFT. |
| UpdateBankInfoCZL | 122-130 | NEW | Writes the code and the details. |

**Variables added:** none

---

#### "Purchase Header Handler CZL" (Codeunit 11744) - `App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/Codeunits/PurchaseHeaderHandlerCZL.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| UpdateBankInfoAndRegNosOnValidatePurchaseHeaderPayToVendorNo | 48-56 | NEW | Subscriber to "Purchase Header".OnValidatePurchaseHeaderPayToVendorNoOnBeforeCheckDocType. Credit documents get your default bank account; other documents get the pay-to vendor's "Preferred Bank Account Code". Runs on every pay-to change. |
| UpdateBankAccountOnInitPurchHeader | 84-93 | NEW | Subscriber to OnInitFromPurchHeader. Copies the code and all details from the source document. |

**Variables added:** none

---

#### "Purchase Posting Handler CZL" (Codeunit 31039) - `App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/Codeunits/PurchasePostingHandlerCZL.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| UpdateSymbolsAndBankAccountOnPostLedgerEntryOnBeforeGenJnlPostLine | 130-143 | NEW | Subscriber to "Purch. Post Invoice Events".OnPostLedgerEntryOnBeforeGenJnlPostLine, so it runs for invoices and credit memos. Copies "Bank Account Code CZL", account no., IBAN, SWIFT and transit no. to the journal line (lines 138-142), together with the payment symbols. It does not set W1 "Recipient Bank Account". |

**Variables added:** none

---

#### "Vend. Ledger Entry Handler CZL" (Codeunit 31134) - `App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/Codeunits/VendLedgerEntryHandlerCZL.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| UpdateEntryOnAfterCopyVendorLedgerEntryFromGenJnlLine | 10-21 | NEW | Subscriber to "Vendor Ledger Entry".OnAfterCopyVendLedgerEntryFromGenJnlLine. Copies the code and details from the journal line to the ledger entry. |

**Variables added:** none

---

#### "Vend. Entry-Edit Handler CZL" (Codeunit 31135) - `App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/Codeunits/VendEntryEditHandlerCZL.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| UpdateEntryOnBeforeVendLedgEntryModify | 8-20 | NEW | Subscriber to "Vend. Entry-Edit".OnBeforeVendLedgEntryModify. Editing a ledger entry keeps the code and details. |

**Variables added:** none

---

#### "Purch. Inv. Header - Edit CZL" (Codeunit 11759) - `App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/Codeunits/PurchInvHeaderEditCZL.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| PurchInvoiceEditOnBeforePurchInvHeaderModify | 23-36 | NEW | Posted-invoice update validates the new "Bank Account Code CZL" on the posted invoice (line 31), which refreshes the details. |
| PurchInvoiceEditOnBeforeUpdateVendorLedgerEntryAfterSetValues | 39-51 | NEW | Copies the code and details to the vendor ledger entry (lines 42-46), keeping the invoice and the entry in sync. |

**Variables added:** none

---

#### "Company Bank Acc. Handler CZL" (Codeunit 31447) - `App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/Codeunits/CompanyBankAccHandlerCZL.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| PurchaseUpdateBankAccountCodeCZLOnAfterSetCompanyBankAccount | 57-64 | NEW | When "Currency Code" changes on a credit document, resets the field to your default bank account. |
| PurchaseUpdateBankAccountCodeCZLOnAfterValidateEventResponsibilityCenter | 67-78 | NEW | Does the same when "Responsibility Center" changes, unless a currency and an account are already set. |
| PurchInvoiceChangedOnAfterRecordChanged | 140-149 | NEW | "Posted Purch. Invoice - Update" counts a changed "Bank Account Code CZL" as a change, so the user can save it. |

**Variables added:** none

---

#### "Copy Document Mgt. Handler CZL" (Codeunit 11740) - `App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/Codeunits/CopyDocumentMgtHandlerCZL.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| UpdateBankInfoOnCopyPurchDocUpdateHeaderOnBeforeUpdateVendLedgerEntry | 59-82 | NEW | When a document is copied between a credit type and a non-credit type, clears the payment symbols and resets the account. Credit documents get your default bank account; others get the vendor's preferred account. |

**Variables added:** none

---

#### "Gen. Journal Line Handler CZL" (Codeunit 11746) - `App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/Codeunits/GenJournalLineHandlerCZL.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| UpdateBankInfoOnAfterGenJnlLineDocumentTypeValidate | 24-27 | NEW | Clears the journal line's account when "Document Type" changes. |
| UpdateBankInfoOnAfterGenJnlLineBiilToPayToNoValidate | 30-33 | NEW | Clears it when "Bill-to/Pay-to No." changes. |

**Variables added:** none

---

#### "Unreliable Payer Mgt. CZL" (Codeunit 11758) - `App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/Codeunits/UnreliablePayerMgtCZL.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| CheckUnreliablePayerOnAfterReleasePurchaseDoc | 338-355 | INLINE | Subscriber to "Release Purchase Document".OnAfterReleasePurchaseDoc; the procedure spans lines 312-356. For non-credit documents, release asks for confirmation in three cases: the document has no account and the public-account check applies; the account is not published in the Czech VAT-payer register; or the account is foreign. |

**Variables added:** none

---

#### "Unreliable Payer Entry CZL" (Table 11753) - `App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/Tables/UnreliablePayerEntryCZL.Table.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| CreateVendorBankAccountCZL | 151 | INLINE | Creating a vendor bank account from a register entry can make it the vendor's preferred account (procedure lines 105-155). |

**Variables added:** none

---

#### "Payment Order Line CZB" (Table 31257, Banking Documents) - `App/BCApps/src/Apps/CZ/BankingDocumentsLocalization/app/Src/Tables/PaymentOrderLineCZB.Table.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| "No." - OnValidate (vendor) | 116 | INLINE | A line entered for a vendor takes the vendor's "Preferred Bank Account Code". |
| AppliesToVendLedgEntryNo | 1023-1031 | INLINE | A line applied to a vendor ledger entry takes the entry's "Bank Account Code CZL", account no., IBAN, SWIFT and transit no. (procedure lines 1005-1038). |

**Variables added:** none

---

#### "Suggest Payments CZB" (Report 31280, Banking Documents) - `App/BCApps/src/Apps/CZ/BankingDocumentsLocalization/app/Src/Reports/SuggestPaymentsCZB.Report.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| AddVendLedgEntry | 543 | INLINE | Creates one payment-order line per open vendor ledger entry by applying it, so each line pays to that entry's account. There is no grouping per vendor. |

**Variables added:** none

---

#### "Iss. Payment Order Header CZB" (Table 31258, Banking Documents) - `App/BCApps/src/Apps/CZ/BankingDocumentsLocalization/app/Src/Tables/IssPaymentOrderHeaderCZB.Table.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| CreatePaymentJournal | 393 | INLINE | Creates payment journal lines from an issued payment order and validates W1 "Recipient Bank Account" with the line's account, for W1 payment export (procedure lines 343-412). This is the only place where CZ sets the W1 field. |

**Variables added:** none

---

#### "Match Bank Payment CZB" (Codeunit 31362, Banking Documents) - `App/BCApps/src/Apps/CZ/BankingDocumentsLocalization/app/Src/Codeunits/MatchBankPaymentCZB.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| FillMatchBankPaymentBufferVendor | 325-332 | INLINE | Bank-statement matching uses the journal line's "Bank Account Code CZL" to narrow the vendor bank accounts. Lines 257-264 are the customer version. |

**Variables added:** none

---

#### "Create General Journal CZB" (Report 31287, Banking Documents) - `App/BCApps/src/Apps/CZ/BankingDocumentsLocalization/app/Src/Reports/CreateGeneralJournalCZB.Report.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| CreateGeneralJournalLine | 253 | INLINE | Journal lines created from bank statements take "Bank Account Code CZL" from the statement line. |

**Variables added:** none

---

#### "Create Purch. Adv. Letter CZZ" (Report 31029, Advance Payments) - `App/BCApps/src/Apps/CZ/AdvancePaymentsLocalization/app/Src/Reports/CreatePurchAdvLetterCZZ.Report.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| CreateAdvanceLetterHeader | 198-200 | INLINE | An advance letter created from a purchase order takes the order's bank account code, account no. and branch no. |

**Variables added:** none

---

#### "Purch. Adv. Letter Header CZZ" (Table 31008, Advance Payments) - `App/BCApps/src/Apps/CZ/AdvancePaymentsLocalization/app/Src/Tables/PurchAdvLetterHeaderCZZ.Table.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| "Pay-to Vendor No." - OnValidate | 121 | INLINE | The advance letter takes the vendor's preferred account. |

**Variables added:** none

---

#### "Payment Order Line CZZ" (TableExtension 31039 on "Payment Order Line CZB", Advance Payments) - `App/BCApps/src/Apps/CZ/AdvancePaymentsLocalization/app/Src/TableExtensions/PaymentOrderLineCZZ.TableExt.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| field(31000) "Purch. Advance Letter No. CZZ" - OnValidate | 67-81 | INLINE | A payment line for an advance letter uses the letter's account and details, or else the vendor's preferred account. |

**Variables added:** none

---

#### "Match Bank Payment Handler CZZ" (Codeunit 31390, Advance Payments) - `App/BCApps/src/Apps/CZ/AdvancePaymentsLocalization/app/Src/Codeunits/MatchBankPaymentHandlerCZZ.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| FillMatchBankPaymentBufferPurchaseAdvance | 108-115 | INLINE | Bank-statement matching for purchase advances uses the journal line's "Bank Account Code CZL". Lines 52-59 are the sales version. |

**Variables added:** none

---

### Extension Objects (TableExt, PageExt, Codeunits)

| Object | File | Purpose |
|---|---|---|
| "Purchase Header CZL" (TE 11705) | App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/TableExtensions/PurchaseHeaderCZL.TableExt.al | Field 11720, details 11721-11726, FlowField 11779 |
| "Purch. Inv. Header CZL" (TE 11730) | App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/TableExtensions/PurchInvHeaderCZL.TableExt.al | Posted invoice copy |
| "Purch. Cr. Memo Hdr. CZL" (TE 11731) | App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/TableExtensions/PurchCrMemoHdrCZL.TableExt.al | Posted credit memo copy (your bank account) |
| "Purchase Header Archive CZL" (TE 11733) | App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/TableExtensions/PurchaseHeaderArchiveCZL.TableExt.al | Archive copy |
| "Gen. Journal Line CZL" (TE 11723) | App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/TableExtensions/GenJournalLineCZL.TableExt.al | Journal line field used during posting |
| "Vendor Ledger Entry CZL" (TE 11721) | App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/TableExtensions/VendorLedgerEntryCZL.TableExt.al | Posted account per entry |
| "Posted Gen. Journal Line CZL" (TE 31021) | App/BCApps/src/Apps/CZ/CoreLocalizationPack/app/Src/TableExtensions/PostedGenJournalLineCZL.TableExt.al | Posted journal copy (not traced) |

The code units are listed under Detailed Code Modifications.

### Pages/Controls Referencing Core Objects

| Host Page | What | Purpose |
|---|---|---|
| "Purchase Quote" (Page 49) | "Bank Account Code CZL" and 6 detail controls, via "Purchase Quote CZL" (PE 11737) | Lets the user edit the document account and see its details |
| "Purchase Order" (Page 50) | Same, via "Purchase Order CZL" (PE 11738) | Edit |
| "Purchase Invoice" (Page 51) | Same, via "Purchase Invoice CZL" (PE 11739) | Edit |
| "Purchase Credit Memo" (Page 52) | Same, via "Purchase Credit Memo CZL" (PE 11740) | Edit (your bank account) |
| "Purchase Return Order" (Page 6640) | Same, via "Purchase Return Order CZL" (PE 11741) | Edit (your bank account) |
| "Blanket Purchase Order" (Page 509) | Same, via "Blanket Purchase Order CZL" (PE 31067) | Edit |
| "Posted Purchase Invoice" (Page 138) | Same, via "Posted Purchase Invoice CZL" (PE 11744) | Shows the posted value |
| "Posted Purchase Credit Memo" (Page 140) | Same, via "Posted Purch. Credit Memo CZL" (PE 11746) | Shows the posted value |
| "Posted Purch. Invoice - Update" (Page 1351) | "Bank Account Code CZL", via "Posted Purch. Inv. Update CZL" (PE 31144) | Lets the user change the account after posting |
| Purchase order, quote and return-order archive pages | Code and details, via PE 11775, 11774 and 11776 | Shows the archived value |
| "Vendor Ledger Entries" (Page 29) | Code and 4 details, via "Vendor Ledger Entries CZL" (PE 31016) | Shows the posted account |
| "Payment Journal", "Purchase Journal", "General Journal" | Code and 4 details, via PE 11724, 31033 and 11722 | Journal-line account |
| Purchase list pages (quotes, orders, invoices, credit memos, return orders, blanket orders, posted invoices, posted credit memos, archives) | "Bank Account Code CZL" column | List column |
| "Compens. Vendor LE Subform CZC" (Page 31281, Compensation) | Vendor ledger entry's "Bank Account Code CZL" | Shows the account in compensations |

## Permissions

| Permission Set | Core Objects Referenced |
|---|---|

None. Fields on extended tables need no permission entries.

## Tests

| Test Codeunit (ID) | File | Covers |
|---|---|---|
| "Banking Documents CZB" (148079) | App/BCApps/src/Apps/CZ/BankingDocumentsLocalization/test/Src/BankingDocumentsCZB.Codeunit.al | PaymentsSuggestionFromPostedPurchInvoice: Suggest Payments creates a payment-order line with the invoice's "Bank Account Code CZL". BlockingEntriesToPaymentOrder and SuggestPaymentsWithPaymentPartialSuggestion use invoices with an account in setup (helper CreatePurchaseInvoice). |

No Core Localization Pack test references the field. The only CZ-layer test that uses it (`Tests/SCM-Service/ServiceOrderCheck.Codeunit.al`) is on the service side.

## Demo Data

### DemoTool

| Codeunit | File | Purpose |
|---|---|---|
| "Create Company Information" (101079, CZ copy) | App/BCApps/src/Layers/CZ/DemoTool/CreateCompanyInformation.Codeunit.al | Sets the company "Default Bank Account Code CZL" (line 68). Credit documents use it by default. |

The vendor preferred-account line in `CreateCVBankAccount.Codeunit.al` (line 168) is W1 code.

### ContosoCoffee

| Codeunit | File | Purpose |
|---|---|---|
| "Create Company Information CZ" (31195) | App/BCApps/src/Apps/CZ/ContosoCoffeeDemoDatasetCZ/app/DemoData/Foundation/1. Setup Data/CreateCompanyInformationCZ.Codeunit.al | Sets the company "Default Bank Account Code CZL" (line 28). |

## Summary Statistics

| Category | Count |
|---|---|
| Core Tables | 0 |
| Core Codeunits | 0 |
| Core Reports | 0 |
| Core Pages | 0 |
| Fields on Standard Objects | 7 tables (field 11720 plus bank details) |
| Modified Standard Objects | 0 (no Base App changes) |
| CZ Table Extensions with the field | 7 |
| CZ Objects with related code (besides the table extensions) | 19 (Core Localization Pack 10, Banking Documents 5, Advance Payments 4) |
| Pages Showing the Field (purchase side) | 16 page extensions, plus list pages and 1 Compensation page |
| Test Codeunits | 1 |
| Demo Data Codeunits | 2 |

## Observations for the W1 Slice

1. **Separate chain, W1 field unused.** CZ never fills W1 "Recipient Bank Account" when posting. The document account goes to "Bank Account Code CZL" on the journal line and then on the vendor ledger entry, together with account no., IBAN, SWIFT and transit no. W1 "Recipient Bank Account" is set only when an issued payment order creates a payment journal. To use the W1 field, CZ must either fill both fields or switch its payment orders to the W1 field.
2. **Bank details are snapshotted.** When the code is set, CZ copies the account number, IBAN, SWIFT, bank name, branch and transit number onto the document, the posted documents, the journal line and the ledger entry. Later edits to the vendor bank account do not change posted documents. The W1 slice stores only the code.
3. **Credit memos use your own account.** On credit memos and return orders the field holds your own bank account, by default the one for the responsibility center and currency. This is one concrete answer to the slice's open question about credit memos.
4. **Default value.** CZ uses the vendor's preferred account and resets it on every pay-to validation, as ES and NL do. It also resets the account when a document is copied between credit and non-credit types.
5. **Rules the slice wants, already in CZ.** The field has a "Status = Open" check on user change. "Posted Purch. Invoice - Update" edits the account and keeps the vendor ledger entry in sync. "Vend. Entry-Edit" keeps it. The archive has the field.
6. **Payment.** CZ pays through Banking Documents payment orders. Suggest Payments makes one line per ledger entry, each with that entry's account, and does not summarize per vendor. Lines entered by hand default to the vendor's preferred account.
7. **CZ-only rules.** Release runs an unreliable-payer check. It asks for confirmation when the account is missing, is not published in the Czech VAT-payer register, or is foreign. CZ can also create vendor bank accounts from register entries. The slice, by contrast, never creates accounts from documents.
8. **W1 prepayments.** No CZ code carries the account into W1 prepayment postings. Purchase advance letters (Advance Payments) carry it instead.
9. **Other documents, out of scope.** Sales, service, reminders, finance charge memos, customer ledger entries and posted journal lines use the same field 11720. Responsibility centers and company information have "Default Bank Account Code CZL".
