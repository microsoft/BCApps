# Design: 665597 – Invoice-specific vendor bank account on purchase documents

- Work item: ADO 665597 (Slice), parent epic 536954 "[AI] Payables Agent".
- Platform feature key: `InvoiceSpecificVendorBankAccount`, registered in bc-platform commit `e0aed301370` (branch `features/665597-VendorBankAccInPurchDocs`).
- Country analysis: `inventories/` in this folder. Hand-off notes: `HANDOFF.md`.

## 1. Intent

Payables Agent reads the bank account that a vendor invoice asks to be paid to. Today Business Central has nowhere in W1 to keep that account on the purchase invoice. Payments always go to the vendor's "Preferred Bank Account Code". ES, IT, NL and CZ each solved this with their own local field.

This project adds one W1 field for the account, carries it to the vendor ledger entry, and makes vendor payments use it. It also starts the delocalization of the ES, IT and NL fields: behind a feature key, their values move to the W1 field, and their local code is marked for removal under CLEAN30. After the removal, only the W1 field and its logic remain, and ES, IT and NL keep the behavior they have today.

The Payables Agent and E-Document changes that fill the field are a separate pull request. This project gives them the field, the logic and one helper codeunit to call.

## 2. Goals, non-goals, anti-goals

**Goals**
- A W1 field on purchase documents, posted receipts, posted invoices, posted credit memos and archives that holds a bank account of the pay-to vendor.
- With the key on, the field reaches "Recipient Bank Account" on the vendor ledger entry for invoices, credit memos and prepayments.
- With the key on, Suggest Vendor Payments and Create Payment pay each entry to its own account, with one payment per vendor bank account when summarizing.
- ES, IT and NL keep today's behavior, with the key off and with the key on.
- With the key off, every country behaves exactly as today.
- Everything is in the Base Application.

**Non-goals**
- CZ. No CZ code changes in this project (see section 9).
- Payables Agent and E-Document changes go in a separate pull request (user decision). They are:
  1. Payee IBAN, SWIFT/BIC and account number fields on the draft table "E-Document Purchase Header".
  2. Filling them when reading PDFs (ADI and the AI model) and PEPPOL XML. Related: work item 641042.
  3. Matching the details to a bank account of the already-matched vendor, in the prepare-draft step.
  4. Calling `SetVendorBankAccount` in `EDocCreatePurchaseInvoice.CreatePurchaseInvoice`, after `PurchaseHeader.Insert(true)`.
  5. Agent review when no account matches, never creating a vendor bank account, and surfacing the feature key.
- Sales, service, reminders and employee bank account fields in any country.
- Creating vendor bank accounts from documents, autonomous posting or payment, bank statement matching.
- A snapshot of IBAN or SWIFT on the documents. The field stores only the code.
- FR Payment Management, NO remittance, BE EB payment journal, DK FIK and CH QR-Bill.

**Anti-goals (a failure even if it technically works)**
- Any change in behavior when the key is off.
- An ES, IT or NL user losing the default account they get today, or losing a value they entered, when the key is turned on or at the upgrade to version 33.
- A payment going to an account other than the one on the ledger entry, when the entry has one.
- Two payment lines for the same vendor and the same actual account, when summarizing.

## 3. Constraints

- **Base App version and CLEAN tags.** Base App is 30.0. Logic that depends on the key, and the local fields' logic, goes inside `#if not CLEAN30`, with `ObsoleteTag = '30.0'`. Field declarations of the local fields go inside `#if not CLEANSCHEMA33`: `Pending`/`'30.0'` without CLEAN30, `Removed`/`'33.0'` with CLEAN30. This follows `FinancialReport.Table.al` field 4 and the FR Payment Management app.
- **Feature key.** The platform key is global (no country filter), off by default, one-way, needs a data update, and becomes mandatory in version 33 (`MandatoryByVersion33Key`).
- **Country layers.** ES, IT and NL Base Apps are full copies of the W1 files they change. Each W1 edit must also be made in each country copy that exists, next to the country's own changes. The CZ layer has no copies of the files this project changes.

  | W1 file | ES | IT | NL | CZ |
  |---|---|---|---|---|
  | `PurchaseHeader.Table.al` | copy | copy | copy | none |
  | `GenJournalLine.Table.al` | copy | copy | copy | none |
  | `PurchPostInvoice.Codeunit.al` | copy | copy | none | none |
  | `SuggestVendorPayments.Report.al` | copy | copy | none | none |
  | `VendorPaymentBuffer.Table.al` | none | copy | none | none |
  | `PurchaseInvoice.Page.al` | copy | copy | copy | none |

  The builder checks every other file the change touches the same way.
- **Field number 288** is free on "Purchase Header", "Purch. Rcpt. Header", "Purch. Inv. Header", "Purch. Cr. Memo Hdr." and "Purchase Header Archive" in W1, ES, IT and NL (where a copy exists). It matches "Recipient Bank Account" (288) on the journal line and the vendor ledger entry. `TransferFields` carries it from the header to the posted documents and the archive.

## 4. Approaches considered

1. **Check the key at each place it matters.** Every place that fills, posts or reads the account gets its own `if key on … else …` check, in W1 and in each country copy. Easy to read, matches the FI G/L Register example. Spreads the checks over about 10 places per layer, and CLEAN30 removal touches all of them.
2. **One helper codeunit (chosen).** A new W1 codeunit owns the key check and answers the account questions. Posting, payments and pages call it. ES, IT and NL change their copy of this codeunit so the key-off branch returns their local field, and put a key guard around each existing local line. The key logic sits in one place per layer, so it's easier to test and to remove, and the agent pull request can call it.
3. **A separate extension app (dropped).** The field, posting, setup and payment code must be in Base App, and an extension can't reorder the existing ES, IT and NL lines.

The user picked approach 2, with everything in the Base Application.

## 5. Design

### 5.1 Data model

- **Field 288 "Vendor Bank Account Code"**, Code[20], on "Purchase Header", "Purch. Rcpt. Header", "Purch. Inv. Header", "Purch. Cr. Memo Hdr." and "Purchase Header Archive". The name is the builder's call.
  - On "Purch. Rcpt. Header" it is for display only, as in ES today (user decision). No code reads it.
  - TableRelation: "Vendor Bank Account".Code where "Vendor No." = "Pay-to Vendor No.".
  - On "Purchase Header": a user change requires `Status = Open`. Changing "Pay-to Vendor No." clears it and then fills it again from the setup option (5.3).
  - The field means the vendor's account on every document type, credit memos and return orders included. This matches ES and NL.
- **Setup field on "Purchases & Payables Setup"**, for example "Default Vendor Bank Account", backed by a new enum with three values:

  | Value | Fill on pay-to change | Used by |
  |---|---|---|
  | Blank (default) | Leave empty | W1 and all other countries |
  | Preferred Account | Pay-to vendor's "Preferred Bank Account Code", or empty | ES, NL |
  | Preferred or First Account | Preferred account, else the pay-to vendor's first bank account, or empty | IT |

  The setup field and its enum are permanent; they are not CLEAN-tagged.
- **Page visibility.** With the key on, the W1 field shows on purchase documents, posted receipts (read-only), posted invoices, posted credit memos, archives and "Posted Purch. Invoice - Update", and the setup field shows on the setup page. With the key off, both are hidden. In ES, IT and NL the local field shows only with the key off. After CLEAN30, the W1 field and setup field are always visible.

### 5.2 The helper codeunit

A new W1 codeunit, for example "Vendor Bank Account Mgt.", is the only place that reads the feature key. It offers at least:

- `IsInvoiceSpecificVendorBankAccountEnabled()`: reads the key through "Feature Management Facade" and raises an `OnAfterIsEnabled` event that tests can subscribe to, as in "FI Core Feature Management". The procedure and the event are inside `#if not CLEAN30`.
- `GetDefaultVendorBankAccount(PurchaseHeader)`: the account a document gets on a pay-to change, per the setup option.
- `GetRecipientBankAccount(PurchaseHeader)`: the account that goes on the journal line at posting. Key on: the W1 field. Key off: empty in W1. In ES, IT and NL, their copy returns the local field when the key is off.
- `GetPaymentBankAccount(VendorLedgerEntry)`: the account a payment for this entry goes to. The entry's "Recipient Bank Account" if not empty, else the vendor's current preferred account.
- `SetVendorBankAccount(PurchaseHeader, Code)`: for the agent pull request. Validates the code against the pay-to vendor's accounts and sets the field. It raises an error when the key is off, because posting would then ignore the field. Like a user change, it requires `Status = Open`.

Exact names and the split of procedures are the builder's call.

### 5.3 Default on new documents

With the key on, validating "Pay-to Vendor No." sets the W1 field from `GetDefaultVendorBankAccount`. Validating "Buy-from Vendor No." sets the pay-to vendor, so it covers IT's trigger. Copying a document copies the field. With the key off, the W1 field isn't filled and the local fields behave as today.

### 5.4 Posting

- `CopyFromPurchHeaderPayment` (invoices and credit memos) and `CopyFromPurchHeaderPrepmtPost` (prepayments) set "Gen. Journal Line"."Recipient Bank Account" from `GetRecipientBankAccount`, but only when it returns a value. With the key off in W1 it returns empty, so nothing changes.
- "Vendor Ledger Entry" already copies the field from the journal line.
- In ES, IT and NL, each existing local assignment to "Recipient Bank Account" gets a guard so it runs only with the key off:

  | Country | Local line | Where |
  |---|---|---|
  | ES | `PurchPostInvoice.Codeunit.al:775` | after `CopyFromPurchHeaderPayment` |
  | ES | `GenJournalLine.Table.al` in `CopyFromPurchHeaderPrepmtPost` | inside the procedure |
  | IT | `PurchPostInvoice.Codeunit.al:758` | before `CopyFromPurchHeaderPayment` |
  | IT | `PurchasePostPrepayments.Codeunit.al:1405` | after `CopyFromPurchHeaderPrepmtPost` |
  | NL | `GenJournalLine.Table.al` in `CopyFromPurchHeaderPayment` | inside the procedure |
  | NL | `PurchasePostPrepayments.Codeunit.al:1314` | after `CopyFromPurchHeaderPrepmtPost` |

  Line numbers are from BCApps `7ab2bc15a0`. The simplest form is to replace each local line with the helper call, so the key-off branch of the country helper returns the local field and the key-on branch returns the W1 field.

### 5.5 Payments

With the key on:

- **Suggest Vendor Payments and Create Payment** use `GetPaymentBankAccount` for each ledger entry. The result goes into "Vendor Payment Buffer" and is part of its key, so summarized lines split per actual account. A blank entry and an entry carrying the preferred account give one line, not two. Each line gets its own Document No. and Applies-to ID. Without summarizing, each line gets its entry's account.
- **Stored account wins (user decision).** An entry's "Recipient Bank Account" is used even when it is only a copy of the preferred account at posting time. For example, W1 journal-posted invoices get one from `GetVendorAccount` (`GenJournalLine.Table.al:7904`). A stale account is fixed through "Vend. Entry-Edit". No marker field is added.
- **Credit memos and other negative entries (user decision).** When summarizing, they net only inside their own account group. A group whose total is zero or less gets no payment line, and its entries stay open for a later run. This extends the existing per-currency rule in `ClearNegative`. Example: INV1 1,000 on BANK2 and CM1 −300 blank (preferred BANK1) give one line of 1,000 to BANK2; CM1 stays open. Giving CM1 the account BANK2 makes the run pay 700.
- **Checks.** The account is part of the grouping for every "Bank Payment Type" except "Computer Check" and "Manual Check". For checks, lines group as today, so a vendor gets one check. Blank is included, because W1 SEPA export doesn't require a payment type.
- **Manual application** in the payment journal, following ES and NL (`SetJournalLineFieldsFromApplication` in their copies; user decision):
  - "Applies-to Doc. No." takes the applied entry's account, if it has one.
  - "Applies-to ID" takes the account of the first applied entry, if it has one.
  - Clearing the application goes back to the vendor's preferred account.
  - The ES and NL code moves under the key-off branch.
- **Notification on mismatch (user decision).** With the key on, the payment journal shows a non-blocking notification, with "Don't show again" in "My Notifications", in two cases:
  1. The entries under one Applies-to ID carry different non-blank accounts. The text names the account the payment goes to and suggests separate lines or Suggest Vendor Payments.
  2. The user changes "Recipient Bank Account" on a line that is applied to an entry with a different non-blank account.

  No notification when the applied entries share one account. No confirm dialog, so API calls and agents aren't blocked. The chosen account is the same with or without the notification.
- **Remittance advice.** The E-Document remittance advice groups by journal template, batch, account and Document No. (`EDocRemittanceAdviceMgt.Codeunit.al`, `SetGroupFilters`). Since each account gets its own Document No., no E-Document change is expected. The builder checks reports 399 and 400 the same way, and fixes them in Base App if they group by vendor only.
- **Country payment flows.** IT Vendor Bills and NL Telebank read the ledger entry's account, so they need no change. ES Cartera bills carry the account into Cartera documents; the builder confirms where Cartera reads it, and points it at the W1 value when the key is on.

With the key off, all of this behaves as today.

### 5.6 Posted documents and master data

- **"Posted Purch. Invoice - Update"** (page 1351, codeunit 1405 "Purch. Inv. Header - Edit"): with the key on, the W1 field can be edited there. The change also updates "Recipient Bank Account" on the invoice's open vendor ledger entry.
- **"Vend. Entry-Edit"**: with the key on, changing "Recipient Bank Account" on an invoice's ledger entry also updates the W1 field on the posted invoice.
- **Deleting a vendor bank account**: W1 already blocks this when open ledger entries use it (`VendorBankAccount.Table.al`, OnDelete). Add the same block for open purchase documents whose W1 field uses it.

### 5.7 Migration and upgrade

- **One migration procedure** copies the local value into field 288. It's idempotent and guarded by one upgrade tag.

  | Country | Source field | Tables migrated |
  |---|---|---|
  | ES | "Vendor Bank Acc. Code" (7000001) | Purchase Header, Purch. Rcpt. Header, Purch. Inv. Header, Purch. Cr. Memo Hdr. |
  | IT | "Bank Account" (12172) | Purchase Header, Purch. Inv. Header, Purchase Header Archive |
  | NL | "Bank Account Code" / "Bank Account" (11000001) | Purchase Header, Purch. Inv. Header, Purch. Cr. Memo Hdr. |

  It also sets the setup option: Preferred Account in ES and NL, Preferred or First Account in IT. In W1 and other countries it moves no data and leaves the option on Blank. Ledger entries already hold the account in ES, IT and NL, so they aren't migrated.
- **Two callers**, following `UpgradePaymentManagementFR.Codeunit.al`:
  - the feature's data update codeunit ("Feature Data Update" interface, new value in enum "Feature To Update"), when a company turns the key on;
  - the Base App upgrade, when the app's major version is 33 or higher, for companies that never turned it on.
- The source fields are read through RecordRef or DataTransfer by field number, inside `#if not CLEANSCHEMA33`, so the migration still compiles in version 33 when the local fields are `Removed`.
- **New companies** in ES, IT and NL get the country value of the setup option at company initialization, in the country layer. This code is permanent.

### 5.8 What CLEAN30 removes

- In W1: the key check in the helper, every key-off branch, the data update codeunit and its "Feature To Update" value, and the key-dependent page visibility.
- In ES, IT and NL: the local fields' logic, page controls and the guarded local posting and application lines. Their field declarations become `Removed` under CLEAN30 and disappear under CLEANSCHEMA33.
- What stays: field 288, the setup option and enum, the helper without the key check, the payment rules, the posted-document sync, the delete check, the upgrade at version 33 and the per-country setup default.

## 6. Testing

Focused regression tests, in W1 Base App tests unless a country behavior is the point. Tests turn the key on or off through the helper's `OnAfterIsEnabled` event, with a manual-subscriber test codeunit, as in "FI GLRegister Feature Handler".

- Key on, non-preferred account on an invoice reaches the posted invoice and the ledger entry. Same for a credit memo and a prepayment.
- Key on, Suggest Vendor Payments without summarizing, and with Summarize per Vendor: the BANK1 / blank / BANK2 example gives two lines with separate Document No. and Applies-to ID. Create Payment gives the same split.
- Key on, Summarize per Vendor with a credit memo: netting happens inside its account group only; a group with a total of zero or less gets no line and its entries stay open.
- Key on, Summarize per Vendor with "Computer Check": one line per vendor, no split.
- Key on, SEPA credit transfer export uses the entry's account.
- Key on, manual application by Applies-to Doc. No. takes the entry's account, and by Applies-to ID takes the first entry's account.
- Key on, the mismatch notification appears for mixed accounts under one Applies-to ID and for a changed account on an applied line, and not when the accounts match.
- Key on, posting a receipt copies the field to the posted receipt.
- Key on, "Posted Purch. Invoice - Update" and "Vend. Entry-Edit" keep both sides in sync.
- Key on, deleting a vendor bank account used on an open document fails.
- Key on, each setup option value fills a new invoice as described.
- Key off, W1: no field fill, posting and payments unchanged.
- ES, IT and NL: key off gives today's results (existing country tests stay green). Key on with the migration gives the same account on new and existing documents as before.
- Migration: idempotent, covers each table in section 5.7, and sets the setup option per country.

## 7. Calls made during design (all approved by the user on 2026-12-22)

- Field name "Vendor Bank Account Code", setup field name and enum value names.
- Only "Pay-to Vendor No." triggers the fill. IT's trigger on "Buy-from Vendor No." is covered because that sets the pay-to vendor.
- The data update and the upgrade set the setup option per country.
- "Vend. Entry-Edit" writes back to the posted invoice.
- The Payables Agent and E-Document extraction belong to the separate agent pull request.

Confirmed by the user after the first draft: `SetVendorBankAccount` errors when the key is off and requires an open document; check payments don't split per account; Applies-to ID takes the first entry's account, with a mismatch notification; W1 adds the field to "Purch. Rcpt. Header" and ES receipts are migrated.

## 7a. Open pull requests that touch the same files (as of 2026-12-22)

- microsoft/BCApps #14772 (US employee payments, ACH) changes `GenJournalLine.Table.al` in several layers, including ES, and ES `SuggestVendorPayments.Report.al`. Expect merge conflicts, not design conflicts.
- microsoft/BCApps #9185 (extract IT withholding tax) changes IT `PurchaseHeader.Table.al` and `GenJournalLine.Table.al`. Its "Buy-from Vendor No." block sits right next to IT's bank account block (lines 209-218).

## 8. Left to the builder

- Object IDs (codeunit, enum, setup field), using the free-ID tooling.
- Where the upgrade code sits in Base App, and the upgrade tag names.
- The exact page placement of the field and setup option.
- How ES Cartera reads the account, and the matching change.
- Whether reports 399 and 400 need a grouping change.
- Any other W1 file the change touches that has an ES, IT or NL copy.

## 9. Known limitations: CZ

CZ gets no changes in this project. The CZ layer has no copies of the changed files, so CZ gets the W1 code as is.

- With the key on, and in every CZ company after version 33, CZ purchase pages show both the W1 field and "Bank Account Code CZL".
- CZ posting doesn't touch "Recipient Bank Account", so the W1 field reaches the ledger entry. CZ payment orders read the CZ field, so the agent's account reaches only W1 payments.
- On CZ credit memos, "Bank Account Code CZL" holds your own bank account, while the W1 field holds the vendor's.
- The migration moves no CZ data.

The user will address CZ in a follow-up task.
