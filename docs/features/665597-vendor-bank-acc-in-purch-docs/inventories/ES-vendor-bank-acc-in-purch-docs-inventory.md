# ES Vendor Bank Account on Purchase Documents - Delocalization Inventory

## Metadata
- **Country Code:** ES
- **Feature:** Vendor bank account on purchase documents ("Vendor Bank Acc. Code", field 7000001)
- **Generated:** 2026-12-21
- **Source:** AL LSP (App/Views/ES)
- **Work item:** ADO 665597. The W1 slice adds field 288 to "Purchase Header", "Purch. Inv. Header", "Purch. Cr. Memo Hdr." and "Purchase Header Archive", and posts it to "Recipient Bank Account".
- **Paths:** In this enlistment the ES layer is `App/BCApps/src/Layers/ES/` (the skill's `App/Layers/ES/`). Line numbers come from these files. They are byte-identical to the `App/Views/ES` files that the language server read.
- **How references were found:** `findReferences` on the four "Vendor Bank Acc. Code" fields (26 references). `findReferences` on W1 "Recipient Bank Account" in "Vendor Ledger Entry" (28) and "Gen. Journal Line" (73). `findReferences` on Vendor "Preferred Bank Account Code" (18). Each reference was compared with the W1 copy of its file (`git diff --no-index`). Only ES-added lines are listed.
- **Scope:** Purchase side only. The sales and service field "Cust. Bank Acc. Code" (7000001) is on 4 sales tables and 5 service table extensions. It is noted under Observations but not traced.

## Core Objects

ES has no objects of its own for this feature. The feature is an ES field on standard purchase tables plus ES code in standard objects. The Cartera (bills) objects that read the field are listed under Detailed Code Modifications.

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
| "Purchase Header" (Table 38) | "Vendor Bank Acc. Code" | 7000001 | Code[20] | Vendor bank account to pay for this document. TableRelation `"Vendor Bank Account".Code where("Vendor No." = field("Pay-to Vendor No."))`. Has no OnValidate trigger. Filled from the pay-to vendor's "Preferred Bank Account Code". |
| "Purch. Rcpt. Header" (Table 120) | "Vendor Bank Acc. Code" | 7000001 | Code[20] | Posted copy. TransferFields fills it because the field number is the same. Same TableRelation. |
| "Purch. Inv. Header" (Table 122) | "Vendor Bank Acc. Code" | 7000001 | Code[20] | Posted copy, filled by TransferFields. Same TableRelation. |
| "Purch. Cr. Memo Hdr." (Table 124) | "Vendor Bank Acc. Code" | 7000001 | Code[20] | Posted copy, filled by TransferFields. Same TableRelation. |

"Purchase Header Archive" (Table 5109) has no ES copy and no field 7000001. Archived documents do not keep the value.

### Detailed Code Modifications

#### "Purchase Header" (Table 38) - `App/BCApps/src/Layers/ES/BaseApp/Purchases/Document/PurchaseHeader.Table.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| field(7000001) "Vendor Bank Acc. Code" (declaration) | 3005-3009 | NEW | Field declaration in the ES field block (lines 2950-3019). |
| "Pay-to Vendor No." - OnValidate | 306-307 | INLINE | `"Vendor Bank Acc. Code" := Vend."Preferred Bank Account Code";` Each validation of "Pay-to Vendor No." resets the field to the new pay-to vendor's preferred account, overwriting a value entered by hand. |

**Variables added:** none

---

#### "Purch. Rcpt. Header" (Table 120) - `App/BCApps/src/Layers/ES/BaseApp/Purchases/History/PurchRcptHeader.Table.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| field(7000001) "Vendor Bank Acc. Code" (declaration) | 599-603 | NEW | Field declaration in the ES field block (lines 590-613). |

**Variables added:** none

---

#### "Purch. Inv. Header" (Table 122) - `App/BCApps/src/Layers/ES/BaseApp/Purchases/History/PurchInvHeader.Table.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| field(7000001) "Vendor Bank Acc. Code" (declaration) | 738-742 | NEW | Field declaration in the ES field block (lines 729-752). |

**Variables added:** none

---

#### "Purch. Cr. Memo Hdr." (Table 124) - `App/BCApps/src/Layers/ES/BaseApp/Purchases/History/PurchCrMemoHdr.Table.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| field(7000001) "Vendor Bank Acc. Code" (declaration) | 685-689 | NEW | Field declaration in the ES field block (lines 676-699). |

**Variables added:** none

---

#### "Purch. Post Invoice" (Codeunit 816) - `App/BCApps/src/Layers/ES/BaseApp/Purchases/Posting/PurchPostInvoice.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| PostLedgerEntry | 775 | INLINE | `GenJnlLine."Recipient Bank Account" := PurchHeader."Vendor Bank Acc. Code";` This line runs after the W1 call `GenJnlLine.CopyFromPurchHeaderPayment(PurchHeader)` on line 772. W1 `CopyFromGenJnlLine` then copies the value to the vendor ledger entry of the invoice or credit memo. The other lines of the ES block (775-785) are SII and auto-invoice fields and are out of scope. |

**Variables added:** none

---

#### "Gen. Journal Line" (Table 81) - `App/BCApps/src/Layers/ES/BaseApp/Finance/GeneralLedger/Journal/GenJournalLine.Table.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| CopyFromPurchHeaderPrepmtPost | 7452 | INLINE | `"Recipient Bank Account" := PurchHeader."Vendor Bank Acc. Code";` Prepayment invoices copy the document account to their vendor ledger entry. |
| SetJournalLineFieldsFromApplication | 6718, 6736, 6744, 6752-6753, 6769 | INLINE | Manual application in a payment journal copies the applied vendor ledger entry's "Recipient Bank Account" to the journal line. With "Applies-to ID" it uses the first applied entry (line 6744). With "Applies-to Doc. No." it uses the applied entry (lines 6752-6753). For customers it keeps the customer ledger entry's account (line 6736). It then calls SetApplnRecipientBankAccount (line 6769). |
| SetApplnRecipientBankAccount | 8578-8596 | NEW | If "Applies-to Doc. No." is blank, validates "Recipient Bank Account" with the vendor's or customer's "Preferred Bank Account Code". Otherwise validates it with the applied entry's account, if that is not blank. |
| SetRecipientBankAccount | 8709-8717 | NEW | Validates "Recipient Bank Account" with the given code. Does nothing if the code is blank. |

**Variables added:** RecBankAccount (Code[20], local to SetJournalLineFieldsFromApplication)

---

#### "Suggest Vendor Payments" (Report 393) - `App/BCApps/src/Layers/ES/BaseApp/Purchases/Payables/SuggestVendorPayments.Report.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| InsertGenJournalLine | 957-961 | INLINE | Gets the vendor ledger entry from the buffer. Copies its "Bill No." (Cartera) to the payment line. If its "Recipient Bank Account" is not blank, copies it too, replacing the vendor's preferred account that W1 set. With Summarize per Vendor, the buffer's "Vendor Ledg. Entry No." is 0 (line 823), so the ledger entry account is not used. |

**Variables added:** VendLedgEntry3 (Record "Vendor Ledger Entry", local to InsertGenJournalLine)

---

#### "Vendor Bank Account" (Table 288) - `App/BCApps/src/Layers/ES/BaseApp/Purchases/Vendor/VendorBankAccount.Table.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| OnRename | 363-367 | INLINE | Sets the vendor's "Preferred Bank Account Code" to the account's new code when the account is renamed. This also happens when the renamed account was not the preferred one. |

**Variables added:** none

---

#### "SEPA CT-Prepare Source" (Codeunit 1222) - `App/BCApps/src/Layers/ES/BaseApp/Bank/DirectDebit/SEPACTPrepareSource.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| CreateTempJnlLines | 71-102 | BLOCK | Builds the SEPA credit transfer lines from the payable Cartera docs of a payment order. Line 89 sets `"Recipient Bank Account" := CarteraDoc."Cust./Vendor Bank Acc. Code"`. Cartera filled that field from the document account. |

**Variables added:** PaymentOrder (Record "Payment Order"), CarteraDoc (Record "Cartera Doc.")

---

#### "Invoice-Split Payment" (Codeunit 7000005, ES local, Cartera) - `App/BCApps/src/Layers/ES/BaseApp/Local/Finance/ReceivablesPayables/InvoiceSplitPayment.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| SplitPurchInv | 382 | INLINE | When a purchase invoice is split into bills, the journal line that closes the invoice entry (Document Type blank) sets `"Recipient Bank Account" := PurchHeader."Vendor Bank Acc. Code"`. |
| SplitPurchInv | 445 | INLINE | The bill lines (Document Type Bill, one per installment) set the same field. |

**Variables added:** none (ES-only object)

---

#### "Document-Post" (Codeunit 7000006, ES local, Cartera) - `App/BCApps/src/Layers/ES/BaseApp/Local/Finance/ReceivablesPayables/DocumentPost.Codeunit.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| GJLInfoToDoc | 210-211 | INLINE | Sets `CarteraDoc."Cust./Vendor Bank Acc. Code" := GenJnlLine."Recipient Bank Account"`. Payment orders, N34 export and SEPA export read the account from this Cartera doc field. Lines 226-227 apply to customers only. |

**Variables added:** none (ES-only object)

---

#### "Settle Docs. in Posted PO" (Report 7000082, ES local, Cartera) - `App/BCApps/src/Layers/ES/BaseApp/Local/Purchases/Payables/SettleDocsinPostedPO.Report.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| OnAfterGetRecord | 90, 135 | INLINE | Settlement journal lines validate "Recipient Bank Account" with the vendor ledger entry's account. |

**Variables added:** none (ES-only object)

---

#### "Redraw Payable Bills" (Report 7000083, ES local, Cartera) - `App/BCApps/src/Layers/ES/BaseApp/Local/Purchases/Payables/RedrawPayableBills.Report.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| OnAfterGetRecord | 111, 119 | INLINE | Redrawn bills take "Cust./Vendor Bank Acc. Code" from the posted or closed Cartera doc. |

**Variables added:** none (ES-only object)

---

#### "Partial Settl. - Payable" (Report 7000085, ES local, Cartera) - `App/BCApps/src/Layers/ES/BaseApp/Local/Purchases/Payables/PartialSettlPayable.Report.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| OnAfterGetRecord | 80, 126 | INLINE | Settlement journal lines validate "Recipient Bank Account" with the vendor ledger entry's account. |

**Variables added:** none (ES-only object)

---

### Extension Objects (TableExt, PageExt, Codeunits)

| Object | File | Purpose |
|---|---|---|

None on the purchase side. The ES service table and page extensions carry the customer-side field, which is out of scope.

### Pages/Controls Referencing Core Objects

| Host Page | What | Purpose |
|---|---|---|
| "Purchase Quote" (Page 49) | ES group `Payment` with "Vendor Bank Acc. Code" | Lets the user edit the document account |
| "Purchase Order" (Page 50) | "Vendor Bank Acc. Code" in the pay-to group `Control95` | Edit the document account. Shown only when Pay-to is not the default vendor (ApplicationArea = Advanced). |
| "Purchase Invoice" (Page 51) | ES group `Payment` with "Vendor Bank Acc. Code" | Lets the user edit the document account |
| "Purchase Credit Memo" (Page 52) | ES group `Payment` with "Vendor Bank Acc. Code" | Lets the user edit the document account |
| "Blanket Purchase Order" (Page 509) | ES group `Payment` with "Vendor Bank Acc. Code" | Lets the user edit the document account |
| "Posted Purchase Receipt" (Page 136) | ES group `Payment` with "Vendor Bank Acc. Code" (read-only) | Shows the posted value |
| "Posted Purchase Invoice" (Page 138) | ES group `Payment` with "Vendor Bank Acc. Code" (Editable = false) | Shows the posted value |
| "Posted Purchase Credit Memo" (Page 140) | ES group `Payment` with "Vendor Bank Acc. Code" (read-only) | Shows the posted value |
| "Cartera Journal" (Page 7000036, ES local) | "Recipient Bank Account" control | Shows the W1 field on Cartera journal lines |

"Purchase Return Order" has no control for the field.

## Permissions

| Permission Set | Core Objects Referenced |
|---|---|

None. Fields on standard tables need no permission entries.

## Tests

| Test Codeunit (ID) | File | Covers |
|---|---|---|
| "ERM Miscellaneous ES" (144072) | App/BCApps/src/Layers/ES/Tests/Local/ERMMiscellaneousES.Codeunit.al | Document account against preferred account, through prepayment and Suggest Vendor Payments: SuggestVendorPmtAfterPrepmtWithoutPreferredBankAcc, SuggestVendorPmtAfterPrepmtWithPreferredBankAcc, SuggestVendorPmtAfterPrepmtWithoutPreferredBankAccAndModifyHeaderVendBankAcc, SuggestVendorPmtAfterPrepmtWithPreferredBankAccAndBlankHeaderVendBankAcc, SuggestVendorPmtAfterPrepmtWithPreferredBankAccAndModifyHeaderVendBankAcc. Manual application: RecipientBankAccountOnPaymentJnlLineIsMatchToAppliedPurchInvoice, RecipientBankAccountOnPaymentJnlLineIsMatchToPreferredBankAccountWhenClearAppliedPurchDoc, RecipientBankAccountRetrivedFromVendorNotFromVendorLedgerEntryWhileApplied (bug 523612). Same codeunit, sales side: RecipientBankAccountOnPaymentJnlLineIsMatchToAppliedSalesInvoice, RecipientBankAccountOnPaymentJnlLineIsMatchToPreferredBankAccountWhenClearAppliedSalesDoc. TryCorrectClosedPostedPurchInvoice and TryCancelClosedPostedPurchInvoice use the field only in setup. |
| "Cartera Paym. Settlement" (147501) | App/BCApps/src/Layers/ES/Tests/Local/CarteraPaymSettlement.Codeunit.al | PassReciptBankAccountIntoVenodrLedgerAsPerSelectedVendorBankAccount: the document account reaches the vendor ledger entry through Cartera |
| "ERM Cartera Journal Posting" (144013) | App/BCApps/src/Layers/ES/Tests/Local/ERMCarteraJournalPosting.Codeunit.al | Indirect. ExportOneBillOnPaymentJournalWhenMultipleLinesPostedOnCarteraJournal uses the vendor's preferred account and "Recipient Bank Account" on the exported payment journal. |
| "Payment Order Elec. Export" (147508) | App/BCApps/src/Layers/ES/Tests/Local/PaymentOrderElecExport.Codeunit.al | Indirect. The payment-order export tests set up the vendor's preferred account (helper CreateVendorWithBankAccount). |
| "Library - Cartera Payables" (143010) | App/BCApps/src/Layers/ES/Tests/TestLibraries/LibraryCarteraPayables.Codeunit.al | Test library. CreateVendorBankAccount sets the vendor's preferred account. |

ES's copies of W1 test codeunits outside `Tests/Local` add no lines that use these fields.

## Demo Data

### DemoTool

| Codeunit | File | Purpose |
|---|---|---|

No ES demo data sets "Vendor Bank Acc. Code". Demo vendors get a preferred bank account from W1 code ("Create C/V Bank Account", line 183, the same as W1). Demo purchase documents therefore get the field through the ES default.

### ContosoCoffee

| Codeunit | File | Purpose |
|---|---|---|

No ES Contoso data sets "Vendor Bank Acc. Code" or a preferred account. "Create ES Vendor Bank Account" (10817) only adds vendor bank account BEE.

## Summary Statistics

| Category | Count |
|---|---|
| Core Tables | 0 |
| Core Codeunits | 0 |
| Core Reports | 0 |
| Core Pages | 0 |
| Fields on Standard Objects | 4 |
| Modified Standard Objects | 9 |
| Modified ES Local Objects (Cartera) | 5 |
| Pages Showing the Field | 8 |
| Test Codeunits | 2 direct, 3 indirect (incl. 1 library) |
| Demo Data Codeunits | 0 |

## Observations for the W1 Slice

1. **Default value.** ES sets the field to the vendor's preferred account. It resets it each time "Pay-to Vendor No." is validated. The work item leaves this as an open decision; ES chose to set the default.
2. **Field rules ES lacks.** The field has no "Status = Open" check. Nothing prevents deleting a vendor bank account that open documents use. Receipts have the field but archives do not. The W1 slice plans the opposite: archive yes, receipt no.
3. **Posting.** Invoices and credit memos get the account in "Purch. Post Invoice".PostLedgerEntry, right after `CopyFromPurchHeaderPayment`. An ES line there would overwrite a W1 assignment inside `CopyFromPurchHeaderPayment`. Prepayments get it in `CopyFromPurchHeaderPrepmtPost`, the procedure the W1 slice changes, so the ES layer copy will conflict with the W1 change. Credit memo ledger entries also receive the account.
4. **Payment suggestion.** ES uses the ledger entry's account only for unsummarized lines. ES has no split per bank account under Summarize per Vendor. The W1 slice adds that split through the Vendor Payment Buffer key.
5. **Manual application.** ES already copies the applied entry's account, for both "Applies-to ID" and "Applies-to Doc. No.". It falls back to the preferred account when the application is cleared. This is the W1 slice's "manual application" item.
6. **Cartera.** Bills created from the invoice carry the account into Cartera docs. From there it flows to payment orders, SEPA credit transfer and N34 export. This ES payment path does not use Suggest Vendor Payments.
7. **Rename.** Renaming any vendor bank account makes it the vendor's preferred account.
8. **Sales and service, out of scope.** "Cust. Bank Acc. Code" (7000001) is on "Sales Header", "Sales Shipment Header", "Sales Invoice Header" and "Sales Cr.Memo Header", and on 5 service table extensions. Related ES code: "Sales Post Invoice".PostLedgerEntry (649-658), `CopyFromSalesHeaderPrepmtPost` (7565), the customer branch of manual application, and Cartera `SplitSalesInv` and `ServInvoiceSplitPayment`.
