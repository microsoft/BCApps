# Invoice-specific Vendor Bank Account Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a W1 field for the vendor bank account a purchase document asks to be paid to, carry it through posting and vendor payments behind the `InvoiceSpecificVendorBankAccount` feature key, and move the ES, IT and NL local fields onto it under CLEAN30.

**Architecture:** One new W1 helper codeunit owns the feature-key check and answers every "which account?" question. Posting, payments, pages and the agent call it. ES, IT and NL edit their layer copies of the touched W1 files: their local lines run only with the key off, and their copy of the helper returns the local field with the key off. A one-way data update (and the version 33 upgrade) copies local values into field 288.

**Tech Stack:** AL (Business Central Base Application 30.0), BCApps country layers W1/ES/IT/NL, AL test framework (Tests-ERM, Application Test Library, country local test apps).

**Spec:** `docs/features/665597-vendor-bank-acc-in-purch-docs/DESIGN.md` (approved 2026-12-22). Read it first; this plan does not repeat its reasoning.

## Global Constraints

- Feature key ID: `'InvoiceSpecificVendorBankAccount'` (Text[50], `Locked = true`), read only through `"Feature Management Facade".IsEnabled(<key>, false)`.
- Key-dependent code and all local-field logic: `#if not CLEAN30` ... `#endif`, `ObsoleteState = Pending`, `ObsoleteTag = '30.0'`.
- Local field declarations: `#if not CLEANSCHEMA33` around the field; inside it `#if not CLEAN30` → `ObsoleteState = Pending; ObsoleteTag = '30.0';` `#else` → `ObsoleteState = Removed; ObsoleteTag = '33.0';` (pattern: `W1\BaseApp\Finance\FinancialReports\FinancialReport.Table.al` field 4). ObsoleteReason: `'Replaced by the field "Vendor Bank Account Code".'`
- Migration reads local fields by field number (DataTransfer or RecordRef) inside `#if not CLEANSCHEMA33`, never by name.
- New field: 288 `"Vendor Bank Account Code"`, `Code[20]`, Caption `'Vendor Bank Account Code'`, `DataClassification = CustomerContent`, `TableRelation = "Vendor Bank Account".Code where("Vendor No." = field("Pay-to Vendor No."))`, on tables 38, 120, 122, 124, 5109.
- New setup field: 288 `"Default Vendor Bank Account"` on "Purchases & Payables Setup" (312), enum `"Default Vendor Bank Account"`.
- New object IDs (verified free on 2026-12-22 by scanning `App\BCApps\src`, `App\Internal`, `App\Apps`, `App\Layers`; re-check before creating): enum 1382, codeunit 1384, codeunit 1386, codeunit 1388, enumextension value 1386, test library codeunit 130501, test codeunit 134656.
- No file under `src\Apps\CZ` or `src\Layers\CZ` changes.
- Everything is in Base Application (and its test apps). No E-Document or Payables Agent change.
- Every W1 edit is repeated in each ES/IT/NL copy of that file listed in the task (paths are relative to `App\BCApps\src\Layers\<CC>\BaseApp`). Line numbers are from BCApps `7ab2bc15a0`; re-locate by procedure name.
- Tests that switch the key (any use of codeunit 130501, and every `KeyOff...` test) are inside `#if not CLEAN30`, so test apps compile in CLEAN builds.
- Paths in this plan are relative to `App\BCApps\src\Layers\W1\BaseApp` unless they start with `Tests\` (relative to `App\BCApps\src\Layers\W1`) or name a country.

## Review Focus

1. Pay-to vendor with no bank accounts at all, setup "Preferred or First Account" → field stays blank, no error. Test: Task 2 `DefaultPreferredOrFirstNoAccountsLeavesBlank`.
2. Agent set BANK2 of vendor V, then the user changes the pay-to vendor to W → field is cleared and refilled from W, never left pointing at V's account. Test: Task 2 `ChangePayToVendorReplacesAccount`.
3. Applies-to ID where the first applied entry has a blank account and a later one has BANK2 → line keeps its current account and the mismatch notification is sent. Test: Task 7 `AppliesToIdFirstEntryBlankKeepsLineAccount`.
4. ES document opened before the key was turned on (only "Vendor Bank Acc. Code" filled) → after enabling and migration, posting puts the same account on the ledger entry. Test: Task 10 ES `MigrationThenPostKeepsAccountES`.
5. One vendor, same account, two currencies, Summarize per Vendor → two lines (currency is already in the buffer key), each to the same account. Test: Task 5 `SummarizedTwoCurrenciesSameAccount`.

## Prerequisites (need the user's OK; do before Task 1)

- Prerequisites done on 2026-12-22 (see `HANDOFF.md` section 0): platform update applied and the W1 environment refreshed. Still needed in the new session: `bc-al-mcp` configuration per country.
- Platform update: `Run\NST` is 30.0.59709.0, older than corext 30.0.60229.0. Run `.github\skills\bc-al-localenv\scripts\Update-BCPlatform.ps1 -InetRoot "C:\depot\NAV2" -CountryCode ES -PlanOnly`, then without `-PlanOnly`, then `Sync-BCSymbols.ps1` per printed country. It restarts all NAV2 services.
- A W1 environment: `bc-al-localenv` skill, mode `setup`, CountryCode `W1`. ES, IT and NL environments exist.
- AL tooling: `bc-al-mcp` skill (compile, publish, test) per country. CLEAN compile: `bc-compile-clean` skill.
- Commands used below: compile/publish "Base Application" and the test app with `bc-al-mcp` for `<CC>`; run tests with `RunALTestFromEnlistment.ps1 -ApplicationName "<test app>" -CountryCode <CC> -TestCodeunitId <id> [-TestProcedureRange <name>]` (see `Eng\Docs\al-testing.md`). W1 tests live in "Tests-ERM" (`Tests\ERM`).

---

### Task 1: Helper codeunit with key check, and test switch

**Files:**
- Create: `Purchases\Vendor\VendorBankAccountMgt.Codeunit.al` (codeunit 1384 "Vendor Bank Account Mgt.", namespace `Microsoft.Purchases.Vendor`, `Access = Public`)
- Create: `Tests\ApplicationTestLibrary\LibraryVendorBankAccFeat.Codeunit.al` (codeunit 130501 "Library - Vendor Bank Acc Feat", `EventSubscriberInstance = Manual`, inside `#if not CLEAN30`)
- Create: `Tests\ERM\ERMVendorBankAccPurchDoc.Codeunit.al` (codeunit 134656 "ERM Vendor Bank Acc Purch Doc", `Subtype = Test`, `TestPermissions = Disabled`)

**Interfaces:**
- Produces (1384): `procedure IsInvoiceSpecificVendorBankAccountEnabled(): Boolean` (`#if not CLEAN30`); `[IntegrationEvent(false, false)] local procedure OnAfterIsInvoiceSpecificVendorBankAccountEnabled(var IsEnabled: Boolean)` (`#if not CLEAN30`); `procedure GetFeatureKey(): Text[50]` (`#if not CLEAN30`).
- Produces (130501): `procedure SetEnabled(NewEnabled: Boolean)`; subscriber to `OnAfterIsInvoiceSpecificVendorBankAccountEnabled` that sets `IsEnabled := Enabled`. Tests use `BindSubscription(LibraryVendorBankAccFeat)` after `SetEnabled`.

- [ ] **Step 1: Write the failing tests** in 134656

```al
[Test] procedure FeatureSwitchOnAndOff()
// SetEnabled(true) + BindSubscription → Assert.IsTrue(VendorBankAccountMgt.IsInvoiceSpecificVendorBankAccountEnabled(), '')
// SetEnabled(false) → Assert.IsFalse(...)
```

- [ ] **Step 2: Compile Tests-ERM for W1; expect compile errors for missing codeunits 1384/130501.**
- [ ] **Step 3: Implement codeunit 1384 (key members only) and 130501.** Pattern: `FICoreFeatureManagement.Codeunit.al` and `FIGLRegisterFeatureHandler.Codeunit.al` in `src\Apps\FI\FICore`.
- [ ] **Step 4: Publish Base Application, Application Test Library, Tests-ERM (W1); run 134656. Expected: PASS.**
- [ ] **Step 5: Commit** `feat(665597): add vendor bank account helper and feature switch`.

---

### Task 2: Data model, setup option and default on new documents

**Files:**
- Create: `Purchases\Setup\DefaultVendorBankAccount.Enum.al` (enum 1382 "Default Vendor Bank Account", `Extensible = true`): `value(0; Blank) { Caption = ' '; }`, `value(1; "Preferred Account")`, `value(2; "Preferred or First Account")`.
- Modify: `Purchases\Setup\PurchasesPayablesSetup.Table.al` (+ ES, IT copies): field 288 `"Default Vendor Bank Account"`; Enum 1382; ToolTip `'Specifies which vendor bank account new purchase documents get when you select the pay-to vendor.'`
- Modify: `Purchases\Document\PurchaseHeader.Table.al` (+ ES, IT, NL): field 288 with OnValidate `if CurrFieldNo = FieldNo("Vendor Bank Account Code") then TestField(Status, Status::Open);`. In "Pay-to Vendor No." OnValidate, right before `OnValidatePurchaseHeaderPayToVendorNoOnBeforeCheckDocType` (W1 line 296): `#if not CLEAN30 if VendorBankAccountMgt.IsInvoiceSpecificVendorBankAccountEnabled() then #endif "Vendor Bank Account Code" := VendorBankAccountMgt.GetDefaultVendorBankAccount(Rec);`
- Modify: `Purchases\History\PurchRcptHeader.Table.al` (+ ES, IT), `Purchases\History\PurchInvHeader.Table.al` (+ ES, IT, NL), `Purchases\History\PurchCrMemoHdr.Table.al` (+ ES, IT, NL), `Purchases\Archive\PurchaseHeaderArchive.Table.al` (+ IT): field 288, no OnValidate. TableRelation on these uses `"Pay-to Vendor No."` of the same table.
- Modify: `Purchases\Vendor\VendorBankAccountMgt.Codeunit.al`.
- Local guards in the layer copies of "Purchase Header" (`#if not CLEAN30` + `if not VendorBankAccountMgt.IsInvoiceSpecificVendorBankAccountEnabled() then`): ES reset of "Vendor Bank Acc. Code" on pay-to; IT block in "Buy-from Vendor No." OnValidate (IT lines 209-216); NL line 274 in "Pay-to Vendor No.". Local field declarations get the Global Constraints obsolete pattern in this task (ES 7000001 on tables 38, 120, 122, 124; IT 12172 on 38, 122, 5109; NL 11000001 on 38, 122, 124).
- Test: `Tests\ERM\ERMVendorBankAccPurchDoc.Codeunit.al`.

**Interfaces:**
- Produces (1384): `procedure GetDefaultVendorBankAccount(PurchaseHeader: Record "Purchase Header"): Code[20]` — reads setup option; Blank → `''`; "Preferred Account" → pay-to vendor's "Preferred Bank Account Code"; "Preferred or First Account" → preferred, else first "Vendor Bank Account" of the pay-to vendor (by primary key), else `''`. Same for all document types.

- [ ] **Step 1: Write the failing tests** (key on via 130501 unless stated; vendor V has BANK1 preferred and BANK2)

```al
DefaultBlankLeavesFieldEmpty            // option Blank → invoice field = ''
DefaultPreferredAccount                 // option Preferred → 'BANK1'
DefaultPreferredOrFirstWithoutPreferred // V without preferred, option PreferredOrFirst → first account code
DefaultPreferredOrFirstNoAccountsLeavesBlank // vendor without bank accounts → '' and no error
ChangePayToVendorReplacesAccount        // set BANK2 of V, Validate Pay-to W (W preferred WBANK) → 'WBANK'
CreditMemoGetsVendorAccount             // option Preferred, credit memo → 'BANK1'
ChangeOnReleasedDocumentFails           // release, Validate field → asserterror, TestField Status
KeyOffNoFill                            // key off, option Preferred → ''
PostedDocumentsAndArchiveCarryField     // BANK2 on order; post receive+invoice; archive → field = 'BANK2' on 120, 122, archive; credit memo → 124
CopyDocumentCopiesField                 // Copy Document Mgt. from invoice with BANK2 → new invoice 'BANK2'
```

- [ ] **Step 2: Run 134656; expect compile failure (field/enum/procedure missing).**
- [ ] **Step 3: Implement the enum, fields, setup field, `GetDefaultVendorBankAccount` and the pay-to fill in W1, then the ES/IT/NL copies and local guards.**
- [ ] **Step 4: Run 134656 in W1. Expected: PASS. Compile Base Application for ES, IT, NL. Expected: no errors.**
- [ ] **Step 5: Commit** `feat(665597): add vendor bank account field and default option`.

---

### Task 3: Pages

**Files (control after "Payment Method Code" in the payment group, `ApplicationArea = Basic, Suite`, ToolTip `'Specifies the vendor bank account to pay for this document. If blank, payments use the vendor''s preferred bank account.'`; `#if not CLEAN30` `Visible = VendorBankAccFeatureEnabled;` set in OnOpenPage from the helper):**
- Modify: `Purchases\Document\PurchaseQuote.Page.al` (+ ES, IT, NL), `PurchaseOrder.Page.al` (+ ES, IT, NL), `PurchaseInvoice.Page.al` (+ ES, IT, NL), `PurchaseCreditMemo.Page.al` (+ ES, IT, NL), `BlanketPurchaseOrder.Page.al` (+ ES, IT), `PurchaseReturnOrder.Page.al` (+ ES, IT, NL).
- Modify (`Editable = false`): `Purchases\History\PostedPurchaseReceipt.Page.al` (+ ES), `PostedPurchaseInvoice.Page.al` (+ ES, IT, NL), `PostedPurchaseCreditMemo.Page.al` (+ ES, IT, NL), `Purchases\Archive\PurchaseOrderArchive.Page.al` (+ IT), `PurchaseQuoteArchive.Page.al`, `PurchaseReturnOrderArchive.Page.al`, `BlanketPurchaseOrderArchive.Page.al`.
- Modify: `Purchases\Setup\PurchasesPayablesSetup.Page.al` (+ ES, IT): field 288 in the group holding "Copy Inv. No. To Pmt. Ref.", same visibility rule.
- Modify the ES/IT/NL local controls on the same pages: `Visible = not VendorBankAccFeatureEnabled` inside `#if not CLEAN30`; whole control inside `#if not CLEAN30`.
- Test: `Tests\ERM\ERMVendorBankAccPurchDoc.Codeunit.al`.

- [ ] **Step 1: Write the failing tests**

```al
InvoicePageShowsFieldWhenKeyOn   // TestPage "Purchase Invoice": Assert.IsTrue(PurchaseInvoice."Vendor Bank Account Code".Visible(), '')
InvoicePageHidesFieldWhenKeyOff  // Assert.IsFalse(...Visible(), '')
SetupPageShowsOptionWhenKeyOn    // TestPage "Purchases & Payables Setup"."Default Vendor Bank Account".Visible()
```

- [ ] **Step 2: Run; expect FAIL (control missing).**
- [ ] **Step 3: Add controls in W1 and copies.**
- [ ] **Step 4: Run 134656 (W1). Expected: PASS. Compile ES, IT, NL. Expected: no errors.**
- [ ] **Step 5: Commit** `feat(665597): show vendor bank account on purchase pages`.

---

### Task 4: Posting

**Files:**
- Modify: `Finance\GeneralLedger\Journal\GenJournalLine.Table.al` (+ ES, IT, NL): in `CopyFromPurchHeaderPayment` (W1 7288) and `CopyFromPurchHeaderPrepmtPost` (W1 7244), before the `OnAfter...` event: `if VendorBankAccountMgt.GetRecipientBankAccount(PurchHeader) <> '' then "Recipient Bank Account" := VendorBankAccountMgt.GetRecipientBankAccount(PurchHeader);` (call once into a local variable).
- Modify local lines to call the helper instead (guarded per Global Constraints): ES `Purchases\Posting\PurchPostInvoice.Codeunit.al:775`, ES `GenJournalLine.Table.al` line in `CopyFromPurchHeaderPrepmtPost`, IT `PurchPostInvoice.Codeunit.al:758`, IT `Purchases\Posting\PurchasePostPrepayments.Codeunit.al:1405`, NL `GenJournalLine.Table.al` line in `CopyFromPurchHeaderPayment`, NL `PurchasePostPrepayments.Codeunit.al:1314`. With the key on, these lines do nothing; the W1 assignment wins.
- Modify ES Cartera: `ES\BaseApp\Local\Finance\ReceivablesPayables\InvoiceSplitPayment.Codeunit.al` `SplitPurchInv` lines 382 and 445: `"Recipient Bank Account" := VendorBankAccountMgt.GetRecipientBankAccount(PurchHeader);`
- Modify: `Purchases\Vendor\VendorBankAccountMgt.Codeunit.al` (+ ES, IT, NL copies of this file).
- Test: W1 `ERMVendorBankAccPurchDoc.Codeunit.al`.

**Interfaces:**
- Produces (1384): `procedure GetRecipientBankAccount(PurchaseHeader: Record "Purchase Header"): Code[20]`. W1: key on → field 288; key off → `''`. ES/IT/NL copies: key on → field 288; key off → local field (ES "Vendor Bank Acc. Code", IT "Bank Account", NL "Bank Account Code"). After CLEAN30 every copy returns field 288.

- [ ] **Step 1: Write the failing tests**

```al
PostInvoiceNonPreferredAccountReachesVLE   // BANK2 on invoice, post → VendorLedgerEntry."Recipient Bank Account" = 'BANK2'
PostCreditMemoAccountReachesVLE            // credit memo BANK2 → VLE 'BANK2'
PostPrepaymentAccountReachesVLE            // order 100% prepmt, BANK2, PostPrepaymentInvoice → prepayment VLE 'BANK2'
PostInvoiceBlankFieldLeavesVLEBlank        // key on, field '' → VLE '' (W1 posting doesn't set it today)
PostInvoiceKeyOffIgnoresField              // key off, force field 288 := 'BANK2' via Modify → VLE ''
```

- [ ] **Step 2: Run; expect FAIL on the first three.**
- [ ] **Step 3: Implement `GetRecipientBankAccount`, the two W1 assignments, the country copies, and the ES Cartera lines.**
- [ ] **Step 4: Run 134656 (W1). Expected: PASS. Compile ES, IT, NL. Expected: no errors.**
- [ ] **Step 5: Commit** `feat(665597): post vendor bank account to vendor ledger entries`.

---

### Task 5: Suggest Vendor Payments

**Files:**
- Modify: `Purchases\Payables\VendorPaymentBuffer.Table.al` (+ IT): field 288 `"Recipient Bank Account"` `Code[20]`; add it to `Key1` after `"Remit-to Code"`. `CopyFieldsToGenJournalLine` (line 163): if the buffer field is not blank, `GenJournalLine.Validate("Recipient Bank Account", ...)`.
- Modify: `Purchases\Payables\SuggestVendorPayments.Report.al` (+ ES, IT): in `MakeGenJnlLines` (755), after `CopyFieldsFromVendorLedgerEntry`, set `TempVendorPaymentBuffer."Recipient Bank Account" := VendorBankAccountMgt.GetPaymentBankAccount(VendLedgEntry, BankPmtType)`. In `InsertGenJournalLine` (860), after `Validate("Account No.")` (904), apply the buffer's account through `CopyFieldsToGenJournalLine`. Netting rule: extend `ClearNegative` (1049) to group by currency **and** `GetPaymentBankAccount` (get the "Vendor Ledger Entry" from `TempPayableVendorLedgerEntry."Vendor Ledg. Entry No."`), deleting entries of groups whose total is < 0 and adding that total back to `AmountAvailable`, exactly as it does per currency today; also skip inserting summarized buffer lines with `Amount <= 0`.
- ES copy: guard ES `InsertGenJournalLine` block (ES lines 957-961) with key off.
- Modify: `Purchases\Vendor\VendorBankAccountMgt.Codeunit.al`.
- Test: W1 `ERMVendorBankAccPurchDoc.Codeunit.al`; helpers from codeunit 134076 "ERM Suggest Vendor Payment" (`Tests\Dimension\ERMSuggestVendorPayment.Codeunit.al`, `InitializeRequest` usage at 2823).

**Interfaces:**
- Produces (1384): `procedure GetPaymentBankAccount(VendorLedgerEntry: Record "Vendor Ledger Entry"; BankPaymentType: Enum "Bank Payment Type"): Code[20]` — key off → `''`; `BankPaymentType` in ["Computer Check", "Manual Check"] → `''`; else entry's "Recipient Bank Account" if not blank, else the vendor's current "Preferred Bank Account Code".
- `''` in the buffer means "no split; the journal line keeps what `GetVendorAccount` set" (today's behavior).

- [ ] **Step 1: Write the failing tests** (key on; V preferred BANK1; Electronic Payment unless stated)

```al
SummarizedSplitsPerAccount         // INV1 1000 BANK2, INV2 500 blank → 2 lines: (BANK2,1000),(BANK1,500); different Document No. and Applies-to ID; INV1."Applies-to ID" = line1."Applies-to ID"
SummarizedBlankAndPreferredMerge   // INV1 300 blank, INV2 200 BANK1 → 1 line BANK1 500
NotSummarizedUsesEntryAccount      // INV1 BANK2, INV2 blank → lines BANK2, BANK1
SummarizedCreditMemoNetsInGroup    // INV1 1000 BANK2, INV2 500 blank, CM1 -300 blank → (BANK2,1000),(BANK1,200)
SummarizedNegativeGroupNoLine      // INV1 1000 BANK2, CM1 -300 blank → 1 line (BANK2,1000); CM1 stays open, "Applies-to ID" = ''
SummarizedComputerCheckNoSplit     // BankPmtType Computer Check, INV1 BANK2, INV2 blank → 1 line 1500
SummarizedBlankPaymentTypeSplits   // BankPmtType ' ' → 2 lines
SummarizedTwoCurrenciesSameAccount // INV1 EUR BANK2, INV2 USD BANK2 → 2 lines, both BANK2
KeyOffSummarizedOneLine            // key off, INV1 BANK2 (set on VLE) → 1 line BANK1 (today's behavior)
SEPAExportUsesEntryAccount         // export lines from SummarizedSplitsPerAccount via "SEPA CT-Fill Export Buffer"; IBAN of BANK2 on its line
RemittanceAdviceJournalListsBothLines // REPORT 399 on SummarizedSplitsPerAccount lines → both Document Nos with 1000 and 500 (LibraryReportDataset)
```

- [ ] **Step 2: Run; expect FAIL.**
- [ ] **Step 3: Implement `GetPaymentBankAccount`, buffer field and key, report changes, ES/IT copies.**
- [ ] **Step 4: Run 134656 and 134076 (W1). Expected: PASS (134076 unchanged).**
- [ ] **Step 5: Commit** `feat(665597): split suggested vendor payments per bank account`.

---

### Task 6: Create Payment page

**Files:**
- Modify: `Purchases\Payables\CreatePayment.Page.al` (+ ES): in `MakeGenJnlLines` (214), set the buffer's "Recipient Bank Account" from `GetPaymentBankAccount(VendorLedgerEntry, <page Bank Payment Type>)` before the `Find`/`Insert` (267/277); in `CopyTempPaymentBufferToGenJournalLines` (292) let `CopyFieldsToGenJournalLine` apply it. Same netting rule: buffer lines with `Amount <= 0` produce no journal line.
- Test: W1 `ERMVendorBankAccPurchDoc.Codeunit.al`; page-run pattern from codeunit 134263 "Test Bank Payment Application" (`Tests\Bank\TestBankPaymentApplication.Codeunit.al:1693`, handler 2700).

- [ ] **Step 1: Write the failing test** `CreatePaymentSplitsPerAccount` — INV1 1000 BANK2, INV2 500 blank, select both on "Vendor Ledger Entries", "Create Payment" with Electronic Payment → 2 journal lines (BANK2,1000),(BANK1,500).
- [ ] **Step 2: Run; expect FAIL.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run 134656 and 134263 (W1). Expected: PASS.**
- [ ] **Step 5: Commit** `feat(665597): split Create Payment per bank account`.

---

### Task 7: Manual application and mismatch notification

**Files:**
- Modify: `Finance\GeneralLedger\Journal\GenJournalLine.Table.al` (+ ES, IT, NL): in `SetJournalLineFieldsFromApplication` (6539), vendor branch, call `VendorBankAccountMgt.SetRecipientBankAccountFromApplication(Rec)` (key on only). ES/NL local code in their copies of this procedure goes under key off. Where the application is cleared (ES has the fallback), W1 sets `"Recipient Bank Account"` back to the vendor's preferred account when key on. In "Recipient Bank Account" OnValidate (2705): call `VendorBankAccountMgt.CheckRecipientBankAccountMismatch(Rec)`.
- Modify: `Purchases\Vendor\VendorBankAccountMgt.Codeunit.al`.
- Test: W1 `ERMVendorBankAccPurchDoc.Codeunit.al` (`[SendNotificationHandler]`).

**Interfaces:**
- Produces (1384): `procedure SetRecipientBankAccountFromApplication(var GenJournalLine: Record "Gen. Journal Line")` — "Applies-to Doc. No." → applied entry's account if not blank; "Applies-to ID" → first applied entry's (lowest "Entry No.") account if not blank, else keep the line's account; then send notification 1 when applied entries carry ≥2 distinct non-blank accounts, or any non-blank account differs from the line's.
- Produces (1384): `procedure CheckRecipientBankAccountMismatch(GenJournalLine: Record "Gen. Journal Line")` — when the line is applied and an applied entry has a different non-blank account, send notification 2.
- Notification IDs: mixed accounts `0f2a12c0-53c4-4e78-9520-31d0643947e6`, changed account `92d1ff3d-7f9e-460b-8745-73fbdf21308b`. Register both via `"My Notifications".InsertDefault` in a subscriber to `OnInitializingNotificationWithDefaultState`; send only if `MyNotifications.IsEnabled(<id>)`. Texts: `'The applied entries have different vendor bank accounts. This payment goes to %1. To pay each entry to its own account, use separate payment lines or Suggest Vendor Payments.'` and `'The payment no longer goes to the vendor bank account on the applied entry (%1).'` Add a "Don't show again" action.

- [ ] **Step 1: Write the failing tests**

```al
AppliesToDocNoTakesEntryAccount            // payment line V, Applies-to Doc. No. = INV1 (BANK2) → line 'BANK2'
AppliesToIdTakesFirstEntryAccount          // INV1 BANK2 (lower entry no), INV2 BANK2 → 'BANK2', no notification
AppliesToIdMixedSendsNotification          // INV1 BANK2, INV2 BANK3 → 'BANK2', notification 0f2a12c0… sent
AppliesToIdFirstEntryBlankKeepsLineAccount // INV1 blank, INV2 BANK2 → 'BANK1', notification sent
ClearApplicationRestoresPreferred          // clear Applies-to Doc. No. → 'BANK1'
ChangeAccountOnAppliedLineNotifies         // applied to INV1 BANK2, Validate 'BANK1' → notification 92d1ff3d… sent
KeyOffApplicationUnchanged                 // key off, Applies-to Doc. No. INV1 BANK2 → 'BANK1' (W1 today)
```

- [ ] **Step 2: Run; expect FAIL.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run 134656 (W1). Expected: PASS. Compile ES, IT, NL.**
- [ ] **Step 5: Commit** `feat(665597): take bank account from applied vendor entries`.

---

### Task 8: Posted invoice update, ledger entry edit, delete protection

**Files:**
- Modify: `Purchases\History\PostedPurchInvoiceUpdate.Page.al` (+ ES): control for field 288 after "Payment Method Code" (line 53), visible with key on; include it in `RecordChanged` (110).
- Modify: `Purchases\History\PurchInvHeaderEdit.Codeunit.al`: OnRun copies field 288 (next to line 21); `UpdateVendorLedgerEntry` (37) sets `VendorLedgerEntry."Recipient Bank Account" := PurchInvHeader."Vendor Bank Account Code"` when key on.
- Modify: `Purchases\Payables\VendEntryEdit.Codeunit.al` (+ IT, NL): `UpdatePurchInvHeader` (98) sets `PurchInvHeader."Vendor Bank Account Code" := ...VendLedgEntry."Recipient Bank Account"` when key on.
- Modify: `Purchases\Vendor\VendorBankAccount.Table.al` (+ ES, IT, NL): OnDelete, after the ledger-entry check: key on → error `'You cannot delete this bank account because it is used on one or more purchase documents.'` if a "Purchase Header" exists with "Pay-to Vendor No." = "Vendor No." and field 288 = Code.
- Test: W1 `ERMVendorBankAccPurchDoc.Codeunit.al`; page handler pattern from 134658 "Edit Posted Documents" (`Tests\ERM\EditPostedDocuments.Codeunit.al:1653`).

- [ ] **Step 1: Write the failing tests**

```al
PostedInvoiceUpdateSyncsVLE        // posted BANK1 → "Posted Purch. Invoice - Update" set BANK2 → Purch. Inv. Header and VLE 'BANK2'
VendEntryEditSyncsPostedInvoice    // VLE."Recipient Bank Account" := 'BANK2'; Codeunit.Run("Vend. Entry-Edit") → Purch. Inv. Header field 'BANK2'
DeleteBankAccountUsedOnOpenDocFails // invoice with BANK2 → asserterror VendorBankAccount.Delete(true); expected error text
DeleteBankAccountKeyOffAllowed      // key off → delete succeeds
```

- [ ] **Step 2: Run; expect FAIL.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run 134656 and 134658 (W1). Expected: PASS.**
- [ ] **Step 5: Commit** `feat(665597): keep posted invoice and ledger entry bank account in sync`.

---

### Task 9: API for the agent

**Files:**
- Modify: `Purchases\Vendor\VendorBankAccountMgt.Codeunit.al`.

**Interfaces:**
- Produces (1384): `procedure SetVendorBankAccount(var PurchaseHeader: Record "Purchase Header"; VendorBankAccountCode: Code[20])` — key off → error `'Turn on the feature update "Invoice-specific vendor bank accounts" on the Feature Management page to store a vendor bank account on purchase documents.'` (ErrorInfo with navigation action to page "Feature Management", as in `GetGLRegisterDisabledErrorInfo`); `TestField(Status, Open)`; `Validate("Vendor Bank Account Code", ...)` (relation checks the pay-to vendor); `Modify(true)`.

- [ ] **Step 1: Write the failing tests** `SetVendorBankAccountSetsField`, `SetVendorBankAccountKeyOffFails` (assert error text), `SetVendorBankAccountReleasedFails`, `SetVendorBankAccountOtherVendorsAccountFails`.
- [ ] **Step 2: Run; expect FAIL.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run 134656 (W1). Expected: PASS.**
- [ ] **Step 5: Commit** `feat(665597): add SetVendorBankAccount for Payables Agent`.

---

### Task 10: Data update, upgrade, migration and country defaults

**Files:**
- Create: `Purchases\Vendor\FeatureVendorBankAccount.Codeunit.al` (codeunit 1386 "Feature - Vendor Bank Account" implements "Feature Data Update"; whole file `#if not CLEAN30`, obsolete Pending '30.0'). Pattern: `Finance\FinancialReports\FeatureFinReportDefault.Codeunit.al`. `IsDataUpdateRequired` → `not UpgradeTag.HasUpgradeTag(<tag>)`; `UpdateData` → `VendorBankAccUpgrade.UpdateData()` + `FeatureDataUpdateMgt.LogTask`; `GetTaskDescription` → `'Copies the local vendor bank account on purchase documents to the new Vendor Bank Account Code field and sets the default option in Purchases & Payables Setup.'`
- Modify: `FeatureToUpdateBaseApp.EnumExt.al`: `#if not CLEAN30 value(1386; InvoiceSpecificVendorBankAccount) { Implementation = "Feature Data Update" = "Feature - Vendor Bank Account"; ObsoleteState = Pending; ObsoleteTag = '30.0'; ... } #endif`. The value name must equal the platform key ID.
- Create: `Purchases\Vendor\VendorBankAccUpgrade.Codeunit.al` (codeunit 1388 "Vendor Bank Acc. Upgrade", `Subtype = Upgrade`, permanent). `OnUpgradePerCompany`: if `HybridDeployment.VerifyCanStartUpgrade` and `NavApp` current module major ≥ 33 → `UpdateData()`. `procedure UpdateData()`: exit if tag; set setup option to `VendorBankAccountMgt.GetCountryDefaultVendorBankAccount()`; `MigrateLocalFields()` (W1: empty body); set tag. ES/IT/NL copies of this file implement `MigrateLocalFields` with one DataTransfer per table (same table as source and destination, `AddFieldValue(<local field no>, 288)`, source filter `<local field no> <> ''`) inside `#if not CLEANSCHEMA33`: ES 7000001 on 38, 120, 122, 124; IT 12172 on 38, 122, 5109; NL 11000001 on 38, 122, 124.
- Modify: `OtherCapabilities\Upgrade\UpgradeTagDefinitions.Codeunit.al` (+ IT): `procedure GetInvoiceSpecificVendorBankAccountUpgradeTag(): Code[250]` returning `'MS-665597-InvoiceSpecificVendorBankAccount-20261222'`; register it in the per-company tag list.
- Modify: `Purchases\Vendor\VendorBankAccountMgt.Codeunit.al` (+ ES, IT, NL): `procedure GetCountryDefaultVendorBankAccount(): Enum "Default Vendor Bank Account"` — W1 Blank; ES and NL "Preferred Account"; IT "Preferred or First Account". Permanent.
- Modify: `Foundation\Company\CompanyInitialize.Codeunit.al` (+ ES, NL; IT has no copy, so the W1 call covers IT through IT's helper copy): at the `PurchSetup.Init()` (line 334), set field 288 from `GetCountryDefaultVendorBankAccount()`.
- Tests: W1 `ERMVendorBankAccPurchDoc.Codeunit.al`; ES `ES\Tests\Local\ERMMiscellaneousES.Codeunit.al` (144072); IT `IT\Tests\Local\ERMMiscellaneous.Codeunit.al` (144127); NL `NL\Tests\Local\UTTABTelebank.Codeunit.al` (144055).

- [ ] **Step 1: Write the failing tests**

```al
// W1
UpgradeUpdateDataSetsTagNoData      // UpdateData() → tag set; setup option Blank
UpgradeUpdateDataIsIdempotent       // run twice → no error, same result
// ES (144072)
MigrationCopiesLocalAccountES       // header/receipt/inv/cr memo with "Vendor Bank Acc. Code" = BANK2 → field 288 = BANK2; setup = "Preferred Account"
MigrationThenPostKeepsAccountES     // open invoice with ES field BANK2, key off → UpdateData, key on → post → VLE 'BANK2'
// IT (144127)
MigrationCopiesLocalAccountIT       // header/inv/archive 12172 → 288; setup = "Preferred or First Account"
// NL (144055)
MigrationCopiesLocalAccountNL       // header/inv/cr memo 11000001 → 288; setup = "Preferred Account"
```

- [ ] **Step 2: Run each; expect FAIL.**
- [ ] **Step 3: Implement W1 objects, then ES/IT/NL copies.**
- [ ] **Step 4: Run W1 134656; ES 144072; IT 144127; NL 144055. Expected: PASS.**
- [ ] **Step 5: Commit** `feat(665597): migrate local vendor bank account fields`.

---

### Task 11: Country regression, key on and key off

**Files:**
- Test: ES 144072, IT 144127, NL 144055 (add key-on cases); existing local tests named in the inventories (ES 147501, 144013; IT 144020; NL 144036, 144032, 144541, 144057).

- [ ] **Step 1: Write the key-on tests** (one per country): `KeyOnNewInvoiceGetsCountryDefault<CC>` (setup option from `GetCountryDefaultVendorBankAccount`, new invoice → preferred, or first for IT) and `KeyOnPostUsesW1Field<CC>` (W1 field BANK2, local field BANK1 → VLE 'BANK2').
- [ ] **Step 2: Run them; expect PASS if Tasks 2-10 are complete, else fix.**
- [ ] **Step 3: Run the existing local tests listed above, key off (default). Expected: PASS, no changes to their code.**
- [ ] **Step 4: Run W1 tests 134076, 134263, 134403, 132571, 134658 in ES, IT and NL. Expected: PASS.**
- [ ] **Step 5: Commit** `test(665597): country regression for vendor bank account`.

---

### Task 12: CLEAN compile and CZ check

- [ ] **Step 1: `bc-compile-clean` for "Base Application" W1, ES, IT, NL and their test apps (CLEAN30 and CLEANSCHEMA33 defined). Expected: no errors; no reference to local fields outside `#if not CLEANSCHEMA33`; no use of `IsInvoiceSpecificVendorBankAccountEnabled` outside `#if not CLEAN30`.**
- [ ] **Step 2: Build "Base Application" and Core Localization Pack for CZ without CLEAN. Expected: no errors; `git diff --stat` shows no path under `src\Apps\CZ` or `src\Layers\CZ`.**
- [ ] **Step 3: Run W1 134656 under the CLEAN build. Expected: PASS (key checks removed; tests bind 130501 only inside `#if not CLEAN30`).**
- [ ] **Step 4: Commit any fixes** `fix(665597): CLEAN30 compile`.
