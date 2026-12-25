# Corporate Card Module Documentation

## Overview

The Corporate Card module for Expense Agent supports manual employee-card expense entry, provider transaction import, matching, draft creation, reporting, and liability reconciliation in Business Central.

**Namespace:** `Microsoft.ExpenseAgent`  
**Access Level:** Internal workflow helpers; agent APIs require agent access

**Integration:** Extends the standard Expense Agent workflow

---

## Architecture

### Design Principles

1. **Automated Import Pipeline** - Provider-driven file import with field mapping validation
2. **File Import** - CSV and flat XML through Data Exchange mappings
3. **Configurable Creation Mode** - AutoDraft can create one draft per imported transaction
4. **Job Queue Setup** - Creates a daily job on hold; an administrator must enable it
5. **Standard Workflows** - Leverages platform Expense Report approval and G/L posting
6. **Observability** - Feature Telemetry for imports, matching, drafts, scheduling, and accounting transitions
7. **Accounting Boundary** - A dedicated corporate-card bank account represents the provider liability; the payment bank account represents real cash
8. **Independent Card Identity** - Corporate Card Id identifies the selected employee card; Credit Card Feed No. identifies an imported transaction and is not required for manual entry
9. **Late-Feed Safety** - Matching an existing expense changes provenance only; transferring an already-posted manual liability is a separate accountant action

### Workflow Stages

```
┌─────────────────────────────────────────────────────────────────────┐
│ STAGE 1: PROVIDER IMPORT                                            │
│ - Provider supplies uploaded transaction data                       │
│ - Data injected into Data Exchange framework                        │
│ - Field mapping validation via EACorpCardMapMgt                     │
│ - Transactions imported to staging table (EACorpCardTrans)          │
└─────────────────────────────────────────────────────────────────────┘
                                ↓
┌─────────────────────────────────────────────────────────────────────┐
│ STAGE 2: MERCHANT NORMALIZATION                                     │
│ - Case-insensitive substring patterns normalize merchant names      │
│ - Rules sorted by priority, first match wins                        │
│ - Normalized name stored for later use; MCC maps to category         │
│ - Codeunit: EACorpCardMerchantNorm (7420)                           │
└─────────────────────────────────────────────────────────────────────┘
                                ↓
┌─────────────────────────────────────────────────────────────────────┐
│ STAGE 3: TRANSACTION MATCHING                                       │
│ - Strategy 1: Exact amount/date match (score 50-100)                │
│ - Strategy 2: Fuzzy merchant name match via Levenshtein (70-100)     │
│ - No employee-only fallback: unmatched stays for manual review      │
│ - Both modes first match the explicitly selected employee card      │
│ - Legacy exact/fuzzy strategies run only in ManualLink mode         │
│ - Match type & score stored; transaction status updated             │
│ - Codeunit: EACorpCardEnhancedMatchMgt (7426)                       │
└─────────────────────────────────────────────────────────────────────┘
                                ↓
┌─────────────────────────────────────────────────────────────────────┐
│ STAGE 4: DRAFT CREATION / MANUAL MATCHING                           │
│ - AutoDraft creates a draft only when no existing match is found    │
│ - ManualLink mode: tries matching first, then optional draft create │
│ - Level 3 detail import is not implemented                           │
│ - Codeunit: EACorpCardExpWriter (7422)                              │
│ - MCC mapping to category: Codeunit EACorpCardMCCMgt (7427)         │
└─────────────────────────────────────────────────────────────────────┘
                                ↓
┌─────────────────────────────────────────────────────────────────────┐
│ STAGE 5: REPORT AGGREGATION                                         │
│ - Employee reviews drafts and existing expenses                     │
│ - Creates/updates Expense Report via standard Expense Agent UI      │
│ - EACorpCardReportMgt (7429) exists but has no callers               │
└─────────────────────────────────────────────────────────────────────┘
                                ↓
┌─────────────────────────────────────────────────────────────────────┐
│ STAGE 6: APPROVAL & POSTING                                         │
│ - Employee submits Expense Report for approval                      │
│ - Manager approves via standard Expense Agent workflow              │
│ - Report released, then posted through the standard workflow        │
│ - GL postings created via platform ExpenseReportPost (6987)         │
│ - EACorpCardApprovalMgt (7428) exists but has no callers             │
└─────────────────────────────────────────────────────────────────────┘
                                ↓
┌─────────────────────────────────────────────────────────────────────┐
│ STAGE 7: POSTED EXPENSE TRACEABILITY                                │
│ - Credit-card expense posting links the posted report               │
│ - Source corporate-card transaction status becomes Posted           │
│ - Feed-linked lines credit the provider's Corporate Card Bank       │
│ - Manual no-feed lines credit the card-payable G/L account           │
│ - Late feeds link history; accountant transfers liability separately│
│ - Creates no activity on the real Payment Bank Account              │
│ - Codeunit: EA Corp Card Post Mgt (7440)                            │
└─────────────────────────────────────────────────────────────────────┘
                                ↓
┌─────────────────────────────────────────────────────────────────────┐
│ STAGE 8: SETTLEMENT PREPARATION AND POSTING                         │
│ - Provider setup defines Corporate Card and Payment Bank Accounts   │
│ - One settlement groups one or more validated statements            │
│ - Account, currency, identity, and total snapshots are validated    │
│ - Ready to Post creates no journal or ledger entries                │
│ - Posting transfers Payment Bank to Corporate Card Bank             │
│ - Stores both bank ledger entries, transaction, and G/L register    │
│ - Codeunit: EA Corp Card Settlement Mgt (7443)                      │
└─────────────────────────────────────────────────────────────────────┘
                                ↓
┌─────────────────────────────────────────────────────────────────────┐
│ STAGE 9: RECONCILIATION AND PERIOD CLOSURE                          │
│ - Matches every transaction to exactly one card-bank ledger entry   │
│ - Verifies amount, currency, bank account, and posted report        │
│ - Revalidates the two posted settlement bank entries                │
│ - Captures reconciliation totals and closes the statement period    │
│ - Real payment-bank withdrawal uses standard Bank Acc. Reconcile    │
│ - Codeunit: EA Corp Card Statement Mgt (7441)                       │
└─────────────────────────────────────────────────────────────────────┘
                                ↓
┌─────────────────────────────────────────────────────────────────────┐
│ STAGE 10: REVERSAL AND CORRECTION                                   │
│ - Standard transaction reversal reverses both settlement entries    │
│ - Stores reversal bank entries, transaction, G/L register, and user │
│ - Preserves original settlement lines as inactive audit history     │
│ - Invalidates closed statements and preserves prior closure details │
│ - Corrected statements can be settled and closed again              │
│ - Canceling a posted expense returns its transaction to Matched      │
│ - Codeunits: Settlement, Statement, and Post Mgt                    │
└─────────────────────────────────────────────────────────────────────┘
```

---

## Objects Created

### Corporate Card Codeunits (selected)

The primary workflow codeunits in the `CorporateCard/Codeunits` folder include:

| ID | Name | Purpose | Key Procedures |
|----|------|---------|-----------------|
| 7420 | EACorpCardMerchantNorm | Merchant name normalization via case-insensitive substring patterns | NormalizeTransaction, FindMatchingRule, PatternMatches |
| 7421 | EACorpCardMatchMgt | Basic transaction matching (reference only) | MatchTransaction |
| 7422 | EACorpCardExpWriter | Draft Expense creation from transactions | CreateDraftFromTrans, LinkPosted, GetExpenseCategoryFromMCC |
| 7423 | EACorpCardPostImportOrch | Post-import orchestration pipeline | ProcessStatementPostImport |
| 7424 | EACorpCardAuditSubscribers | Centralized telemetry logging; report/approval logging methods are not called by the active workflow | LogImportStarted/Completed/Failed, LogMatchingCompleted, LogDraftCreated, LogReportCreatedFromCorpCard, LogReportSubmittedForApproval, LogReportApprovedForPosting, LogReportRejected |
| 7425 | EACorpCardJQMgt | Job Queue entry lifecycle management | ScheduleProviderImport, UnscheduleProviderImport, UpdateJobQueueFrequency |
| 7426 | EACorpCardEnhancedMatchMgt | Multi-strategy matching with fuzzy algorithm | EnhancedMatchTransaction, CalculateSimilarity, LevenshteinDistance |
| 7427 | EACorpCardMCCMgt | MCC validation and category mapping | ValidateAndMapMCC, GetExpenseCategoryForMCC, InitializeDefaultMCCMappings, IsValidMCC |
| 7428 | EACorpCardApprovalMgt | Unused approval helper; not connected to the standard workflow | SubmitReportForApproval, ReleaseReportForPosting, RejectReport |
| 7429 | EACorpCardReportMgt | Unused report aggregation helper | CreateReportFromCorpCardExpenses, AddExpenseToReport, ReleaseExpenseForReporting |
| 7433 | EACorpCardJQRunner | Job Queue entry point; no custom retry handling | OnRun (Job Queue trigger) |
| 7440 | EA Corp Card Post Mgt | Links posted expense reports and propagates posted-expense cancellation to corporate-card reconciliation | LinkPostedExpense, HandleCanceledPostedExpense |
| 7441 | EA Corp Card Statement Mgt | Validates imports, closes reconciled statement periods, and invalidates closure after corrections | ValidateStatement, ReopenStatement, GetReconciliationSummary, CloseStatement, InvalidateReconciliation |
| 7443 | EA Corp Card Settlement Mgt | Prepares, posts, validates, and reverses provider settlements | SetReadyToPost, Reopen, PostSettlement, ReverseSettlement |
| 7447 | EA Corp Card Selection Mgt | Validates employee-card ownership, eligibility, and selection; formats compact card labels | ValidateExpenseCard, ValidateReportLine, LookupCard, LookupReportLineCard, GetCardDisplay |
| 7448 | EA Corp Card Expense Match | Matches selected-card expenses across lifecycle states and links feed provenance without reposting | MatchExistingExpense, LinkExpense |
| 7449 | EA Corp Card Liability Mgt | Transfers and reverses an already-posted manual expense liability | TransferLiability, ReverseLiability |
| 7438 | EA Receipt Expense Match | Read-only matching of extracted receipt data to a card-created expense waiting for a receipt | FindMatchingExpense, CheckMatchingExpense |

### Corporate Card Pages and Page Extensions

| ID | Name | Type | Purpose |
|----|------|------|----------|
| 7431 | EACorpCardCards | List | Corporate card configuration and assignment |
| 7432 | EACorpCardExceptions | List | Import exceptions with resolution tracking |
| 7433 | EACorpCardTransList | List | Imported transaction listing with expense linking |
| 7434 | EACorpCardProviders | List | Provider administration with scheduling actions |
| 7435 | EACorpCardMCCMap | List | Merchant category code to expense category mapping |
| 7437 | EACorpCardMerchantRules | List | Merchant name substring rules |
| 7438 | EACorpCardDashboard | Card | Import reconciliation dashboard with navigation |
| 7439 | EACorpCardJQSchedule | ListPlus | Job Queue schedule management UI for providers |
| 7445 | EACorpCardJQScheduleSubpage | ListPart | Read-only Job Queue entry details filtered by provider |
| 7441 | EACorpCardDashboardFactbox | ListPart | Recent import statements sorted chronologically |
| 7442 | EACorpCardStatisticsFactbox | CardPart | KPI statistics (30-day rolling aggregation) |
| 7443 | EA Corp Card Statements | List | Provider statement list and status overview |
| 7444 | EA Corp Card Statement | Document | Provider statement header, matching, and validation |
| 7436 | EA Corp Card Details | List | Level 3 detail view (no current import populates it) |
| 7446 | EA Corp Card Statement Trans | ListPart | Read-only transactions belonging to the provider statement |
| 7430 | EA Corp Card Settlements | List | Provider settlement list and status overview |
| 7447 | EA Corp Card Settlement | Document | Settlement header, statement selection, and readiness validation |
| 7448 | EA Corp Card Settlement Lines | ListPart | Validated provider statements included in a settlement |
| 7450 | EA Corp Card Lookup | List | Read-only employee-card selection with provider short name and configured card identification digits |
| 7451 | Expense Corporate Cards API | API | Read-only, single-expense-user card catalog |
| 7425 | EA Card Expense Matches API | API | `expenseUsers({id})/cardExpenseMatches`: read-only receipt-to-card-expense matching |
| 7421 | EA Card Receipt Data API | API | `expenses({id})/cardReceiptData`: stages a receipt and its extracted data and applies them to a card expense waiting for a receipt |
| 7422 | EA Card Receipt Particip. API | API | `cardReceiptParticipants` subpage of the card receipt data API |
| 7423 | EA Card Receipt Items API | API | `cardReceiptItems` subpage of the card receipt data API |
| 7424 | EA Card Receipt VAT Spec. API | API | `cardReceiptVATSpecifications` subpage of the card receipt data API |
| 7452 | EA Card Liability Transfer | StandardDialog | Posting-date selection for a manual liability transfer |
| 7440 | EA Payment Rec. Journal | Page extension | Shows corporate card transaction and posted expense report references |
| 7441 | EA Bank Account Stmt. Lines | Page extension | Shows durable corporate card and posted expense report references |
| 7442 | EA Bank Acc. Ledger Entries | Page extension | Shows the originating corporate card transaction |

### Tables and Table Extensions

The module retains its existing Expense Agent records and models provider statements separately from standard banking records:

- **EA Corp Card Statement** - Imported statement header, source metadata, period, currency, total, counters, and validation status
- **EA Corp Card Settlement** - Provider settlement identity, amount, account snapshots, posting references, reversal references, and lifecycle status
- **EA Corp Card Settlement Line** - Links complete validated statements to one settlement, snapshots statement values, and retains inactive reversed relationships for audit
- **EACorpCardTrans** - Child statement transaction, enrichment, expense matching, workflow, audit record, and liability transfer/reversal references
- **EA Corp Card Trans Detail** - Level 3 detail schema; current CSV/XML imports do not populate it
- **EACorpCard** - Card configuration, expense-user assignment, validity dates, and provider short-name FlowField
- **EA Corp Card Provider** - Provider configuration, including a Short Name of up to four characters
- **Expense** - Individual expense records with Corporate Card Id separate from Credit Card Feed No.
- **Expense Report Header / Line** - Report aggregation; lines preserve Corporate Card Id
- **Posted Expense Report Line** - Preserves card identity and original manual card-payable account, signed amounts, currency, and currency factor for later liability transfer
- **Data Exch.** / **Data Exch. Field** - File import mapping (platform)
- **Job Queue Entry** - Scheduled job storage (platform)
- **Bank Acc. Reconciliation Line** (table extension 7440) - Working link to the transaction and posted expense report
- **Bank Account Statement Line** (table extension 7441) - Durable posted-statement links
- **Bank Account Ledger Entry** (table extension 7442) - Durable transaction link on the bank entry
- **Gen. Journal Line** (table extension 7443) - Carries the transaction reference through standard posting
- **EA Card Expense Match Buffer** (table 7420) - Temporary request/response buffer for the card expense matches API
- **EA Card Receipt Data** (table 7427) - Staged receipt file and extracted values for the card receipt data API; deleted once applied
- **EA Card Receipt Participant** (table 7432), **EA Card Receipt Item** (table 7433) and **EA Card Receipt VAT Spec.** (table 7434) - Staged participants, itemization and VAT specification lines of the receipt data

---

## Data Flow

### Import Flow

```
Import statement (file-based feeds)
    → Selects a file and writes directly to Data Exch. File Content
    → Does not create a statement if file selection is canceled
            ↓
Provider.Download()
    → Reuses the selected file's Data Exchange record
    → Automated feed implementations download their own input
            ↓
Provider.ParseToStaging()
    → Validates field mappings (EACorpCardMapMgt)
    → Imports data to EACorpCardTrans (Status=Imported)
    → Includes mapped MCC values for CSV/XML transactions
    → Calls EACorpCardPostImportOrch.ProcessStatementPostImport()
            ↓
EACorpCardPostImportOrch.ProcessStatementPostImport()
    → For each transaction:
        1. EACorpCardMerchantNorm.NormalizeTransaction()
        2. Revalidate and link any expense-based card-resolution candidate
        3. Otherwise try EA Corp Card Expense Match.MatchExistingExpense()
        4. If still unmatched and Create Mode = AutoDraft: create a draft
        5. Otherwise try legacy enhanced matching in ManualLink mode
        6. If still unmatched in ManualLink and Auto-Create is enabled: create a draft
    → Process each transaction independently after the import commits
    → Record processing failures as transaction exceptions; other rows continue
    → Log results via AuditSubscribers
            ↓
Provider.Ack()
    → Raises OnAfterAck (does not change statement status)
Import orchestrator
    → Marks successful statement as Imported; failed statement as Failed
    → Deletes the source Data Exchange record and parsed fields on success or failure
    → Retains statement file name, SHA256 hash, and import diagnostics
```

File content is never stored on the provider master record. A failed file import requires selecting the file again; there is no retained input for an unattended retry. Cleanup occurs when the orchestrator finalizes the attempt, not as crash recovery after a terminated session.

### Matching Algorithm

**Selected-card matching (both AutoDraft and ManualLink):**

Before creating a draft, processing checks for an existing credit-card expense with the same Corporate Card Id, expense user, exact amount, and currency, within the configured date window. The expense must not already have a feed link. This check is not restricted to Open expenses: released expenses, expenses already on reports, and posted expenses can also match.

- Multiple exact candidates require review; the module does not choose one arbitrarily.
- If no exact candidate exists but a same-card candidate has a different amount within the configured tolerance, processing records an exception rather than creating a duplicate draft.
- Linking updates the expense and its associated report or active posted report line. It does not reopen documents, recalculate amounts, or post expense or VAT again.
- A posted match sets the transaction to Posted and preserves the posted report reference. This status does not mean that a provider-bank liability entry has been created; a manual liability transfer may still be required.
- A no-suffix candidate resolved during import is revalidated before linking.

**Legacy strategy priority (ManualLink only, after selected-card matching):**

1. **Exact Amount-Date Match** (Score: 50-100)
   - Query: Same user, Status=Open, credit-card reimbursement, not linked to a card transaction, Currency match; selected card is blank or matches the transaction
   - Criteria: Amount within tolerance, Date within window
   - Score: `100 - (DateDiffDays × 5) - ((AmountDiff / Tolerance) × 10)`
   - Returns: Match Type=Full

2. **Fuzzy Merchant Name Match** (Score: 70-100)
   - Query: Same user, Status=Open, credit-card reimbursement, not linked to a card transaction; selected card is blank or matches the transaction; does not compare amount, currency, date, or sign
   - Algorithm: Levenshtein distance (max 100 char)
   - Similarity: `1 - (EditDistance / MaxLen)`, threshold ≥ 0.70
   - Returns: Match Type=Expense

In ManualLink mode, transactions with no selected-card, exact, or fuzzy match remain Imported for manual review or become drafts when Auto-Create is enabled. AutoDraft creates a draft when the shared existing-expense checks find no match. There is no employee-only fallback.

**Levenshtein Algorithm:**
- Dynamic programming 2D matrix (max 100×100)
- Handles character insertions, deletions, substitutions
- Case-insensitive (text normalized to lowercase)
- Returns edit distance (0 = identical, MaxLen = completely different)

### Expense Report Creation Flow

```
Employee adds draft expenses to an Expense Report in the standard UI
    → Submits for approval through the standard Expense Agent workflow
    → Approved report is released and posted by ExpenseReportPost (6987)
    → For expenses linked to a card transaction, posting credits the
      provider's Corporate Card Bank Account and creates its bank ledger entry
    → For manually entered credit-card expenses without a feed, posting credits
      the employee posting group's card-paid G/L account and saves liability snapshots
    → EA Corp Card Post Mgt links the posted report to the transaction
    → Transaction status becomes Posted
    → Does not create a Payment Bank Account settlement entry
```

`EACorpCardTrans` remains the source audit record for matching the provider transaction to the expense. The separate `EACorpCardReportMgt` and `EACorpCardApprovalMgt` helpers have no callers; do not use them as a description of the active workflow. Provider-statement settlement and payment-bank reconciliation are separate processes.

### Provider Statement Reconciliation

```
Provider statement header
    → Identifies provider, statement number, period, currency, and provider total
            ↓
EACorpCardTrans child records
    → Are imported directly as the statement transactions
    → Preserve provider transaction identity, card, date, amount, and currency
            ↓
Statement validation
    → Rejects missing imported transactions
    → Rejects duplicate provider statement identities and incomplete imports
    → Rejects transactions that are not matched to an expense
    → Verifies period, currency, and statement total
            ↓
Status = Validated
```

Provider statement validation creates no journal, Payment Application, Bank Account Ledger Entry, or bank reconciliation. Settlement posting is a later and separate process.

### Reversal and Correction Lifecycle

Posted settlements are reversed through the standard Business Central transaction reversal API. The reversal creates the compensating G/L and Bank Account Ledger Entries and applies the standard safeguards for already-reversed, closed, or reconciled bank entries. The settlement retains the original and reversal entry references, transaction number, G/L register, reason, date-time, and user.

Reversal marks the original settlement-to-statement lines as inactive instead of deleting them. A closed statement moves to `ReconciliationRequired`; its prior closure count, amount, date-time, and user are preserved as audit history. The corrected statement can then be included in a replacement settlement and closed again after reconciliation.

Canceling a posted expense report is separate from transferring its liability. Cancellation first reverses the original expense posting, then reverses any active liability transfer. The related statement closure is invalidated, the corporate-card transaction returns from `Posted` to `Matched`, and its posted report reference is cleared. Standard country-specific expense reversal restrictions apply to cancellation; they are not a prerequisite for transferring an otherwise valid, unreversed liability.

### Late Feeds and Manual Liability Transfers

Selecting a card does not require an imported transaction. The accounting path depends on whether the feed is linked when the report posts:

| Feed timing | Expense posting | Subsequent processing |
|-------------|-----------------|-----------------------|
| Feed linked before posting | Credits the provider's Corporate Card Bank Account | Normal statement settlement and reconciliation |
| No feed at posting | Credits the employee posting group's card-paid G/L account | Saves the original liability account, signed amounts, currency/factor, and line dimensions |
| Feed arrives after posting | No new expense or VAT posting | Links the existing posted expense; an accountant transfers its original liability to the provider bank |

For an already-posted manual expense:

1. Import the provider statement. Selected-card matching links the existing expense and posted report line without creating another expense.
2. Open **Corporate Card Transactions**, select the linked transaction, and choose **Transfer Card Liability**.
3. Enter a posting date on or after the original expense report posting date.
4. The transfer clears the original card-payable G/L liability and posts the corresponding provider Corporate Card Bank Account entry. It uses the original posting snapshots and dimensions, not the current employee posting-group account or a new exchange rate. It does not post expense or VAT again or move cash from the Payment Bank Account.
5. Continue with statement settlement and reconciliation. Closure requires exactly one active, nonreversed provider-bank entry for the transaction with the correct account, currency, and signed amount.

**Transfer Card Liability is a corrective reclassification, not a Posted Expense Report reversal.** A separate journal posting clears the original card-payable G/L account against the provider's Corporate Card Bank Account and creates the Bank Account Ledger Entry needed for reconciliation. The original report remains posted and uncanceled, its original transaction remains unreversed, and its expense and VAT entries are unchanged. The provider bank represents the card liability, not a cash payment.

The transfer requires corporate-card administrator execution permission, a unique active posted report line, an unreversed original posting, complete liability snapshots, compatible currencies, and matching original/feed amounts. It rejects duplicate transfers and an existing active transaction-linked bank entry. An LCY provider bank can clear a foreign-currency original liability only when the feed's LCY amount equals the original liability LCY amount; a foreign-currency bank must match the original liability currency and amount.

Use **Reverse Card Liability Transfer** on the transaction to reverse only the transfer through standard accounting reversal. This restores the original card-payable liability without canceling or reversing the Posted Expense Report. The reversal preserves its references and invalidates statement reconciliation. Only report cancellation undoes both the original expense and an active liability transfer. A reversed transfer cannot be transferred again on the same transaction; audit history is retained. Historical posted lines without complete liability snapshots cannot use this automated transfer.

---

## Configuration & Setup

### Pre-Deployment (Instance Setup)

1. **Enable Expense Agent**
   - Navigate: Expense Agent Setup
   - Flag: "Enable Agent" = true
   - Set No. Series for Expenses and Expense Reports

2. **Configure Providers**
   - Navigate: Corp Card Providers
   - For each provider: Set Code, Name, Enable flag
    - Set **Short Name** (up to four characters), used with the card's configured identification digits in lookups and document displays
    - Set **No. of Identification Digits**: a non-extensible choice of **4** (default), **5**, or **6** for this provider
    - Set **Corp Card ID No. Series** to automatically assign internal card IDs when saving new cards with a blank **Card Id**. Separate provider series should use distinct prefixes because IDs are unique across all providers. Existing IDs are preserved; manual ID entry follows the configured series' **Manual Nos.** setting. Without a series, enter the ID manually.
    - Select the feed type and configure its Data Exchange definition and mapping
    - XML column paths must include the full line path, for example `/CorporateCardTransactions/Transaction/MCC`; the standard importer derives each column's relative path from the line's Data Line Tag
    - Use **Import statement** to select and immediately import a CSV or flat XML file
    - Use **Create sample scenario** on **Corporate Card Providers** to create and post samples for the selected provider only. The action is promoted under **Process**. **Create corp card samples** on **Expense Agent Setup** opens this provider list.
    - Each provider sample registers its own employee cards using that provider's identification length, imports 60 CSV or XML transactions into two statements, posts expense reports, and posts two settlements using the provider's bank accounts. CSV and XML samples can be run independently in either order; repeating a sample for the same provider is rejected. Creating samples requires agent-management permission and confirmation because it enables **Require Corporate Card** company-wide.
    - Default setup seeds a card number series for each built-in provider when none is configured. Sample creation also seeds a series for the selected provider if needed, but never replaces an existing selection. New sample cards receive IDs automatically from that series; legacy sample cards keep their IDs. Reserved `EA-SAMPLE-` external references identify numbered sample cards on repeated setup, and statement splitting uses the actual card IDs rather than assuming a numbering format.

3. **Configure Import Parameters**
    - Navigate: Expense Agent Setup → Corporate Card
    - Corp Card Create Mode
    - Corp Card Date Match Window (default: 7; applying defaults resets 0 to 7)
    - Corp Card Amount Tolerance (default: 5; applying defaults resets 0 to 5)
    - Corp Card Auto Create Draft (first-time default: true)
    - Corp Card Default Provider

4. **Assign Employee Cards**
   - Open **Corporate Cards** and set the provider, internal Card Id, masked card number, and Expense User No.
   - Configure validity dates as needed and leave eligible cards unblocked
   - The selected card must belong to the expense user and be valid on the expense date

5. **Enable Approval Workflow (Optional)**
   - Navigate: Expense Agent Setup
   - Flag: "Enable Approval Workflow" = true
   - Configure approvers per employee/department

### Post-Deployment (First-Time Tasks)

1. **Apply Corp Card Default Settings**
    - Navigate: Expense Agent Setup → Setup → Apply corp card default settings
    - Runs codeunit EACreateCorpCardSetup and now also initializes MCC mappings and related Expense Categories.
    - Creates the LCY bank account `CORPCARD` for future provider-settlement scenarios, but does not assign it to individual cards.
    - Reuses `CHECKING`, `PREC`, and `SEPA CAMT` configuration when those standard records are available; this does not add CAMT corporate-card import support.
    - MCC/category seeding is idempotent (existing records are not duplicated).
    - Creates/defaults `CORPCARDCSV` with Short Name **VISA** and `CORPCARDXML` with Short Name **AMEX**. Setup and upgrade replace blank or generated code-prefix short names while preserving other custom short names.

    Seeded MCC mappings from sample feeds:
    - 4112 (Rail Passenger Transport) → GROUNDTRAN
    - 4121 (Taxicabs and Limousines) → GROUNDTRAN
    - 4511 (Airlines) → AIRLINE
    - 4722 (Travel Agencies) → AIRLINE
    - 5111 (Office Supplies) → MISC
    - 5541 (Service Stations) → CAR
    - 5812 (Restaurants) → MEALS
    - 5943 (Stationery and Office Stores) → MISC
    - 7011 (Hotels and Lodging) → HOTELS
    - 7523 (Parking Lots and Garages) → PARKING

    Legacy demo mappings retained:
    - 7394 (Car Rental) → RENTALCARS
    - 7399 (Business Services) → MISC
    - 5542 (Fuel Dispensers) → CAR

2. **Contoso Demo Data**
    - Adds the dedicated LCY bank account `CORPCARD` for corporate card settlement
    - Configures the standard Payment Reconciliation number series and bank statement import format
    - Uses the shared provider defaults: **VISA** for CSV and **AMEX** for XML
    - Registers employee cards during master-data setup; sample credit-card expenses reuse an existing, unblocked card assigned to the expense user and valid on the expense date
    - Demo cards have no validity-start restriction so they can be used for historical sample expenses; creating an expense never creates a provider or card

### Level 3 Details

CSV/XML import does not insert `EA Corp Card Trans Detail` rows, so Level 3 VAT specification creation and total-difference warnings are not reached in the current import flow. The expense writer contains a helper for detail rows supplied by another source; if rows are present, it assigns `Expense VAT Specification` line numbers explicitly, starting at 1.

3. **Access Corporate Card Features**
   - Navigate: Expense Management Role Center → Corporate Card group
   - Available actions:
     - **Corp Card Dashboard:** View import statistics & recent statements
     - **Corp Card Providers:** Manage providers & scheduling
     - **Corp Card Setup:** Opens Expense Agent Setup (Corporate Card group)
     - **Corporate Cards:** Manage card assignments
     - **Merchant Normalization Rules:** Add substring patterns
     - **MCC Code Mappings:** Map category codes to expense categories

4. **Add Custom Merchant Rules**
   - From Role Center: Corp Card → Merchant Normalization Rules
   - For each pattern: Set text to find, normalized name, and priority. Matching ignores case and strips `*` characters before searching. The rule's Expense Category field is not applied by normalization; draft categorization uses MCC mapping.
   - Active flag: Enable/disable rules without deletion

5. **Schedule Provider Imports**
   - From Role Center: Corp Card → Corp Card Providers
   - For each enabled automated-feed provider:
     - Action: Schedule Import
     - Creates a recurring Job Queue entry for 08:00 daily (1440 minutes), regardless of the provider's Import Frequency setting
     - Entry starts **On Hold**; set it to Ready in Job Queue Entries to run it
     - The feed implementation downloads its own input and manages acknowledgment and retry progress
     - Maximum number of job-queue attempts is 3; the module does not implement a separate retry loop
   - Built-in Data Exchange, CSV, and XML feeds are interactive only. Their Schedule Import action is disabled; existing jobs targeting them are skipped.

### Statement Card Identification

`Card Id` is an internal Business Central code, not a credit card number. Do not include it in statement files or Data Exchange mappings. Statement files retain the legacy `CardLast4` CSV column or XML element name, but its value must contain exactly the **4**, **5**, or **6** trailing numeric digits configured in the provider's **No. of Identification Digits** field on **Corporate Card Providers**. The default remains four digits, and different providers can use different lengths. Full numbers and other values are rejected without copying the supplied value into diagnostics. Leading zeroes are preserved.

Generated demo cards and payloads use their provider's configured length. Static samples contain four-digit suffixes (`0001` through `0006`) and require the default setting on the importing provider. When changing a provider's setting, update its real cards' masked numbers and payloads to include the required digits; existing card numbers and historical transactions are not rewritten or padded.

Enter **digits only** in **Masked Card No.**, up to the selected provider's **No. of Identification Digits**. The field is mandatory: it cannot be cleared, and a card cannot be saved without it. Masking symbols, letters, spaces, and punctuation are rejected rather than removed. Leading zeroes are preserved. The digit limit is also checked when saving a card, changing its provider, or reducing a provider's limit; shorten the identification digits before reducing the limit. Existing legacy masked values remain readable.

Card resolution is provider-scoped:

- A supplied `CardLast4` must identify exactly one card whose `Masked Card No.` ends in those digits. Configure only a masked value ending in the configured number of digits on the Corporate Cards page. A blocked or ambiguous card produces a row exception; an unrecognized suffix never falls back to another employee's expense.
- If `CardLast4` is empty, the importer requires exactly one open, unlinked credit-card expense with the same transaction date, amount, and currency, and exactly one card for that expense user and provider. The resolved internal card and expense candidate are saved in staging.
- Post-import processing rechecks the fallback match under an expense-table lock before linking. If it changed or is no longer unique, the transaction becomes an exception rather than creating a new draft or guessing another expense. A valid fallback links the existing expense even in AutoDraft mode.

Unknown or blocked cards, missing references without a unique expense match, and invalid suffixes are reported as row-level validation exceptions. Other valid rows can still import. Existing custom mappings to `Card Id` must be changed; the built-in mapping setup replaces its legacy card-ID mapping with **Card Identification Digits**, a separate six-character transaction field. The existing `Card Last 4` field retains its four-character type and stores the trailing four digits for compatibility. Existing mappings to that legacy field also accept the provider-configured suffix without truncating it before validation. Transaction displays fall back to `Card Last 4` for historical records that do not have the new field populated.

---

## Telemetry Events

Corporate-card events use `Feature Telemetry` under the existing Expense Agent feature name (`ExpenseAgentSetup.GetFeatureName()`). Each event has its own ID and name, so they appear in the standard Expense Agent feature usage reports. Import failures use `LogError`; the other events use `LogUsage`. The import failure records the controlled import stage, not the raw error text.

### Import Lifecycle (0000UCS - 0000UCU)

| Event ID | Event | Trigger | Verbosity | Data |
|----------|-------|---------|-----------|------|
| 0000UCS | ImportStarted | Provider starts import | Usage | Provider Code, Statement Entry No. |
| 0000UCT | ImportCompleted | Statement finishes successfully | Usage | Provider Code, Statement Entry No., Imported count, Exception count, Duplicate count |
| 0000UCU | ImportFailed | Statement fails | Error | Provider Code, Statement Entry No., Import stage (not raw error text) |

### Processing Pipeline (0000UCV - 0000UCX)

| Event ID | Event | Trigger | Verbosity | Data |
|----------|-------|---------|-----------|------|
| 0000UCV | MatchingCompleted | Post-import matching finishes | Usage | Matched count, Unmatched count |
| 0000UCW | DraftCreated | New expense draft created | Usage | Transaction Entry No., Expense No. |
| 0000UCX | JobQueueScheduled | Import job queued | Usage | Provider Code, Frequency |

### Report Workflow (0000UCY - 0000UD1)

| Event ID | Event | Trigger | Verbosity | Data |
|----------|-------|---------|-----------|------|
| 0000UCY | ReportCreatedFromCorpCard | Unused ReportMgt helper | Usage | No custom dimensions |
| 0000UCZ | ReportSubmittedForApproval | Unused ApprovalMgt helper | Usage | No custom dimensions |
| 0000UD0 | ReportApprovedForPosting | Unused ApprovalMgt helper | Usage | No custom dimensions |
| 0000UD1 | ReportRejected | Unused ApprovalMgt helper | Usage | No custom dimensions |

`0000UCY`–`0000UD1` have no active callers through the standard report workflow; they are defined but do not fire in normal corporate-card processing.

### Accounting Lifecycle (0000UD2 - 0000UD4)

| Event ID | Event | Trigger | Type | Data |
|----------|-------|---------|------|------|
| 0000UD2 | StatementClosed | Statement reconciliation closes | Usage | Provider Code, Statement Entry No. |
| 0000UD3 | SettlementPosted | Provider settlement posts | Usage | Provider Code, Settlement Entry No. |
| 0000UD4 | SettlementReversed | Posted settlement reverses | Usage | Provider Code, Settlement Entry No. |

---

## Integration Points

### With Existing Objects

| Object | Integration | Purpose |
|--------|-----------|---------|
| **Data Exchange Framework** | Used for file parsing | Validates field mappings via EACorpCardMapMgt |
| **Expense Table** | Receives drafted transactions | Individual expense records created on no match |
| **Expense Report Header/Line** | Aggregates expenses | Report-level approval & GL posting |
| **EA Corp Card Statement/Transaction** | Provider statement reconciliation | Verifies imported statement transactions against expenses |
| **Bank Acc. Reconciliation/Line** | Not used by provider statement validation | Matches the posted settlement withdrawal on the Payment Bank Account to the real bank statement |
| **Bank Account Ledger Entry** | Corporate-card liability and settlement accounting | Expense posting creates the card-account liability; settlement posting and reversal create the bank-to-bank transfer entries |
| **Job Queue Entry** | Stores recurring automated-feed import schedule | Created On Hold at 1440-minute intervals, maximum 3 attempts; administrator must enable it |
| **Expense Status Enum** | Defines workflow states | Open → Released → Pending Approval → (Posted via Report) |
| **MCC Merchant Category Codes** | Category mapping | 4-digit codes map to Expense Category for G/L account determination |
| **Expense Management Role Center** | Navigation hub | "Corporate Card" group with 6 actions for dashboard/cards/setup/config |
| **Expense User Page** | Employee integration | CorporateCards action shows employee's corporate card cards |

### Agent API Card Selection

The read-only `corporateCards` entity set is published by `microsoft/expense/beta`. It requires agent access and is read only through the expense user:

```http
GET .../api/microsoft/expense/beta/companies({companyId})/expenseUsers({expenseUserId})/corporateCards
```

Any other request, including the top-level `corporateCards` route with a `$filter` on `expenseUserNumber`, is rejected with 400 Bad Request.

The catalog returns unblocked cards for that expense user, including `corporateCardId`, `identificationDigits`, `noOfIdentificationDigits`, `lastFourDigits`, `providerCode`, `providerShortName`, currency, and validity dates. `identificationDigits` uses that card's provider-configured length, exposed numerically as `noOfIdentificationDigits`; the legacy `lastFourDigits` property always returns four digits. It does not filter by an expense date; callers must consider the dates, and expense validation enforces eligibility.

Use the returned internal `corporateCardId` when creating or updating an eligible manual expense or standalone report line. Expense, report-line, and posted-report-line APIs expose card identity. `creditCardFeedNo` remains read-only and is assigned by import/matching, not by the caller.

On an open report, a line copied from a manual expense that isn't linked to a card transaction can change its `paymentMethodCode` or `corporateCardId`, including clearing the card to switch to another payment method. The source expense takes the same payment method, reimbursement type and card, so card matching and the line stay consistent. Lines linked to a card transaction stay locked.

### Expense Source and Receipt Collection

The `expenses` API exposes a read-only `source` field. `Manual` is the default, including for existing expenses. Drafts created from imported corporate card transactions have source `CorporateCard`. Matching a transaction to an existing expense does not change its source.

Once an expense is created from a corporate card transaction or matched to one, its amount, expense date, currency, merchant name, payment method and corporate card cannot be changed. A merchant name the transaction left blank can be filled in once; after that it is locked too. A matched manual expense keeps its `Manual` source. Category, description, participants, itemization and justification remain editable under the ordinary document-status rules.

The same fields are locked on every report line with a nonzero `Credit Card Feed No.`, including standalone lines and lines copied from a matched manual expense. Release and posting still independently check a linked line against the transaction. Per diem or mileage calculations that would change a locked amount or currency are rejected. While a card expense or line waits for its receipt (no receipt and no no-receipt reason), the receipt-dependent checks are skipped: the receipt number, the category's detail requirement, the itemization total and the justification requirement. Attachment, merchant and other applicable policy checks still run, also at report release. Once the receipt is attached, also directly, or a no-receipt reason such as a lost or not-needed receipt is set, all rules apply, including **Receipt No. Mandatory**. Because the card amount cannot be changed, a fixed, minimum or maximum amount condition is accepted when the card expense or line has a justification; without one, the amount violation stays. The justification always comes from the user, including one staged with the receipt data; receipt extraction never fills justifications or notes.

The `expenses` API exposes a read-only, filterable `cardExpenseAwaitingReport` FlowField. It is `true` when the expense has `CorporateCard` source, a nonzero feed number, no report and status `Open` or `Released`. It indicates whether the expense awaits a **report**, not a receipt: an attachment or no-receipt declaration does not change the result. A matched manual expense is `false`.

```http
GET .../api/microsoft/expense/beta/companies({companyId})/expenseUsers({expenseUserId})/expenses?$filter=cardExpenseAwaitingReport eq true
```

Clients can detect support by checking for the `cardExpenseAwaitingReport` property on the `expense` entity in `$metadata`.

### Adding a Card Expense Before Its Category Is Known

The Expense Agent can add an expense created from a card transaction to an open report for the same expense user:

```http
POST .../expenseReports({reportId})/Microsoft.NAV.addCardExpenseToReport
{ "expenseId": "{expenseId}" }
```

The action accepts only `CorporateCard`-source expenses that are linked to a card transaction (nonzero feed number) and not already on a report. It releases an open expense without requiring its category, then adds it as a submitted report line; a released expense can be added directly. Standard add requires a released expense. Standard expense release and report release still require a category.

### Receipt Matching (Card Expense Matches API)

When a receipt has been extracted, the client asks Business Central which pending card expense it belongs to. The expense user comes only from the URL; nothing is written.

```http
POST .../api/microsoft/expense/beta/companies({companyId})/expenseUsers({expenseUserId})/cardExpenseMatches
{ "expenseDate": "2026-06-01", "amount": 42.50, "currencyCode": "EUR", "merchantName": "Contoso Coffee", "cardLast4": "1234" }
```

Candidates are the user's card expenses that are still waiting for a receipt: open or released card expenses that are not on an expense report (for example after they were removed from a report), and card expenses on an open expense report whose line has no receipt and no lost-receipt declaration. Such a line counts even when its expense still has the lost-receipt declaration whose copy was cancelled on the line; applying a receipt to it also deletes the expense's declaration and clears its no receipt fields. They must have the same currency (LCY may be blank or the LCY code), the exact amount, and an expense date within **Corp Card Date Match Window** days of the receipt date. The optional `cardLast4` property retains its legacy name but accepts a provider-configured suffix. When its numeric length matches at least one of the user's card providers, candidates must be paid with one of that user's cards whose provider requires that length and whose **Masked Card No.** ends in those digits. Values invalid for all of the user's card providers are ignored. Without valid card digits nothing proves the receipt was paid by card, so a candidate must also have a similar merchant name: a similarity of at least 0.6 (Levenshtein), where the shorter name is also compared with the start of the longer one, so "Fourth Coffee" fits "FOURTH COFFEE CANARY WHARF". A receipt without a merchant name and card digits therefore matches nothing. Candidates are scored on date distance (5 points per day) and merchant name similarity; the highest score wins and ties keep the lowest expense number. The response `expenseId` is the matching expense, or an empty GUID when there is no match.

For a matched open expense that is not on a report:

- The receipt is uploaded through `expenses({id})/attachments` while the expense is **Open**; attachments cannot be changed once the expense is no longer open.
- Release requires an `expenseCategory`. Drafts get a category only for mapped MCCs.
- A report line for the expense uses the expense's `expenseDate` (the transaction date), not the receipt date.

For a matched released expense or an expense already on an open report, use the **Card Receipt Data API** below. Do not reopen it or use the ordinary attachments API to bypass its status or report restrictions.

To check whether a receipt fits one specific off-report card expense (`cardExpenseAwaitingReport eq true`) that still needs a receipt, post the same data with its `expenseId`:

```http
POST .../expenseUsers({expenseUserId})/cardExpenseMatches
{ "expenseId": "{expenseId}", "expenseDate": "2026-06-01", "amount": 42.50, "currencyCode": "EUR" }
```

Only that expense is checked, with the same rules as above, including `cardLast4` when it is sent. The merchant name is not checked, because the expense was chosen explicitly. The response `expenseId` is the same expense when the receipt fits, or an empty GUID when it does not. On a fit, the requirements above apply to that expense.

To check a receipt that replaces the current receipt of a specific card expense, also send `"replaceReceipt": true`. The expense may then already have a receipt or a lost-receipt declaration, as long as it is open or released and not on a report, or on an open report. `replaceReceipt` is ignored when `expenseId` is blank, so automatic matching never proposes an expense that already has a receipt.

### Applying a Receipt to a Card Expense (Card Receipt Data API)

A card expense that is waiting for a receipt, including one whose line is on an open expense report, gets its receipt through `cardReceiptData` instead of the attachments API:

1. `POST .../expenses({expenseId})/cardReceiptData` with `fileName` and the extracted values (`expenseCategory`, `description`, `justification`, `expenseExtDocNo`, `merchantRegistrationNo`, `merchantVATRegistrationNo`); `cardReceiptParticipants` (type, employee number, name, organization, email), `cardReceiptItems` (subcategory, description, start date, quantity, daily rate) and `cardReceiptVATSpecifications` (VAT %, VAT base, VAT amount, amount) can be sent in the same request. LCY amounts are calculated from the expense currency. The expense comes from the URL; an `expenseId` in the body that names a different expense is rejected with 400.
2. Upload raw file bytes with `PATCH .../cardReceiptData({id})/attachmentContent`, `Content-Type: application/octet-stream` and `If-Match: *`. This property is an `Edm.Stream`, not an inline base64 JSON value.
3. `POST .../cardReceiptData({id})/Microsoft.NAV.apply`. The response is the expense.

Apply attaches the missing receipt to the expense and, when the expense is on an open report, to its line with the same **Document Reference ID**. It fills only empty fields; amount, currency, date, merchant, card and payment method always come from the card transaction. Manual expenses and lines, expenses on a report that is not open, and expenses that already have a receipt are rejected.

The expense and its report line are checked independently for empty fields. A category or participant list already entered on the line is not overwritten by receipt data applied to the expense. Empty extracted values clear nothing. Participant, itemization and VAT specification collections are added only when that target has none; participants also require a category that uses participants, and expense itemization an itemized category. When the receipt fills a missing category, participants the user entered are kept only if the new category uses participants; otherwise they are removed, as on a manual category change, and the receipt's participants are not added.

This action is an exception only for applying a missing receipt. It temporarily opens the underlying expense inside the transaction and restores its original status afterwards: an expense on a report stays **Submitted**, and a released expense not on a report stays **Released**. A released expense goes through the release checks again before it is released, so receipt data that would leave it in a state release rejects, such as a project without a project task, fails the apply. Subsequent edits, replacement and deletion use the existing attachment restrictions: the expense must be **Open** and not on a report, and the shared receipt cannot be changed independently on the report line. No permanent receipt-specific lock is added; if the expense is later open and off the report, its attachments follow the normal rules. Retrying while a receipt is attached is rejected with 400 and does not create another attachment, unless `replaceReceipt` is set. Staged data whose apply failed is kept until new data is staged for the same expense; only the latest staged data per expense is kept.

#### Declaring a Lost Card Receipt

Card transactions are added to expense reports automatically and the user works on the report line, so the receipt of a card line on an open report is declared lost on the line, not on its expense. `POST .../expenseReportLines({id})/Microsoft.NAV.createNoReceiptDeclaration` with `reason` and `attestationConfirmed` uses the same checks as the expense action: **Allow No Receipt** must be enabled in **Expense Agent Setup**, the reason must not be empty and the attestation must be confirmed. The line must be linked to a card transaction and must not have an original receipt. The line gets the **Lost Receipt** type, the reason and the **Non-Compliant** status, and a **No Receipt Declaration** PDF is attached to the line; the report prints the line's values. The line's `noReceiptDeclarationId` is the `id` of that attachment in `expenseReportLineAttachments`. It also points at the line's own copy when the declaration was copied from the expense or the line was moved to another report. A declaration the line already had, including the copy of an expense declaration, is replaced. The expense is not changed. Changing the line's description or justification, or filling in a merchant name the transaction left blank, all of which the declaration prints, deletes the declaration PDF and clears `noReceiptDeclarationId`; the line stays **Lost Receipt**, and the report can't be released until the receipt is declared lost again. Under the category's **Amount Limit for No Receipt**, the line becomes **Receipt not needed** instead. `POST .../expenseReportLines({id})/Microsoft.NAV.cancelNoReceiptDeclaration` deletes the line's declaration, clears the no receipt fields and recalculates **Receipt not needed** from the category's amount limit. Both actions require an open report. A card line under the category's **Amount Limit for No Receipt** gets **Receipt not needed** automatically, but its receipt can still be declared lost. A declaration is kept under that limit, also when a category change puts a declared card line under it, when its expense is added to a report or when the line is moved; cancelling it restores **Receipt not needed**. The `ReceiptCompliance` capability reports whether these actions are available; like `NoReceipt`, it requires **Allow No Receipt**.

#### Replacing a Card Receipt

To replace the receipt of a card expense, send `"replaceReceipt": true` when staging the data in step 1; the other steps are the same. The flag must be set when staging, because staging already checks the expense. It is accepted for a card expense that has a receipt or a lost-receipt declaration and is open or released and not on a report, or that is on an open report, also when only its report line has a lost-receipt declaration; expenses on a submitted, approved or posted report are rejected with 400. An expense that is still waiting for a receipt is also accepted. In one transaction, apply then:

1. For a lost-receipt declaration, deletes the declaration attachments of the expense and its report line and clears the no receipt fields and compliance status on whichever of the two was declared lost, so the user can supply a receipt they found later.
2. Deletes all itemization and VAT specification lines of the expense and its report line. When the line had VAT specification lines, it is no longer **VAT Liable**; the new receipt's VAT specification lines make it VAT liable again.
3. Replaces the file of the current receipt in place: the attachment identified by **Receipt Entry** on the expense gets the new file, and the line's **Receipt Entry** attachment is pointed at the same **Document Reference ID**, without the attachment restriction. Both keep their IDs, so they stay the receipt, and other attachments, such as supporting documents added later, are kept. Without a current receipt, the new receipt is attached and copied to the line as for a missing receipt. The line's policy evaluation is invalidated, so earlier policy verdicts become stale even when no line field changes.
4. Overwrites category, description, justification, receipt number, merchant registration number and merchant VAT registration number on the expense and the line with every non-blank extracted value. Blank values keep the current value. Amount, currency, date, merchant, card and payment method still come from the card transaction.
5. Adds the new itemization and VAT specification lines with the same rules as for a missing receipt. Participants follow the rules above: the receipt's participants are only added when the target has none.

The report line keeps its line number and its other fields. The expense status is restored as for a missing receipt. The `CardReceiptReplace` capability reports that this backend supports replacing card receipts.

When a new table is filled from receipt data, `DeleteReceiptDetails` in **EA Card Receipt Data Apply** must delete it as well, or a replaced receipt leaves the old receipt's data behind.

### Deleting and Moving Card Expenses

Direct deletion of any expense with a nonzero `Credit Card Feed No.` is rejected by the expense table's delete trigger, regardless of its source. Deleting its report line, directly or by deleting the open report, leaves the unposted expense **Released**, off-report and still linked to the original transaction.

Moving a line between open reports for the same expense user copies its card fields and child records to the target, including the attachment's **Document Reference ID**, before deleting the source with `Delete(true)`. The operation then points the underlying expense at the target report and restores **Submitted** within the same transaction. The moved line retains its feed link and receipt; moving does not leave the expense off a report.

### Upgrade Behavior

Upgrade fills blank Corporate Card Id values on expenses, report lines, and posted report lines from their existing feed transaction links. Expense source is preserved: legacy expenses remain Manual because a feed link does not distinguish an imported draft from a manually linked expense. New feed-created drafts are explicitly marked CorporateCard when created. It also initializes provider short names through the same defaults used by setup. Existing manually selected card identities and custom provider short names are retained.

The identity backfill does not create liability accounting snapshots for old posted reports. Automated late-feed liability transfer requires the snapshots recorded when a manual no-feed expense posts.

### With External Systems

| System | Method | Details |
|--------|--------|---------|
| **Bank/Card Processor** | Provider.Download() | File payload import via Data Exchange |
| **GL (via Report Posting)** | ExpenseReportPost (6987) | Platform handles journal creation |
| **Banking** | Standard journal posting, transaction reversal, and Bank Acc. Reconciliation | Posts and reverses settlement transfers; reconciles the Payment Bank Account withdrawal |
| **Approval Workflow** | Standard Expense Agent workflow | Uses existing approval rules & routes |

---

## Navigation & UI Integration

### Role Center Hub (ExpenseManagementRoleCenter)

A **"Corporate Card"** section is available in the main Expense Management Role Center with 6 actions:

```
ExpenseManagementRoleCenter (6933)
└── Corporate Card Group
    ├─ Corp Card Dashboard (7438)
    │  └─ Shows: Recent statements, statistics, import status
    │  └─ Actions: Providers, Transactions, Statements, Exceptions, Setup
    ├─ Corp Card Providers (7434)
    │  └─ Manage provider credentials & scheduling
    ├─ Corporate Cards (7431)
    │  └─ Manage card configuration and assignments
    ├─ Corp Card Setup
    │  └─ Opens Expense Agent Setup (Corporate Card settings)
    ├─ Merchant Normalization Rules (7437)
    │  └─ Create/edit substring patterns for merchant standardization
    └─ MCC Code Mappings (7435)
       └─ Map merchant category codes to expense categories
```

**Access:** Expense Management Role Center → Sections → Corporate Card

### Dashboard Navigation

The **EACorpCardDashboard** (Card page 7438) provides navigation:

| Navigation Area | Target | Purpose |
|-----------------|--------|---------|
| Providers | EACorpCardProviders (7434) | View/manage all providers |
| Transactions | EACorpCardTransList (7433) | View imported transactions |
| Statements | EA Corp Card Statements (7443) | View imported statements |
| Exceptions | EACorpCardExceptions (7432) | View & resolve import errors |
| Setup | Expense Agent Setup (6996) | Configure import parameters |

### Employee Integration

The **Expense User Card** includes:

- A promoted **Corporate Cards** action under its existing related information
- Filters: Shows only corporate cards for that Expense User No.
- Navigates to: **EACorpCardCards** page
- Available to users with card-table read permission and a nonblank Expense User No.

This action is on the Expense User Card, not the standard Employee Card. **Corporate Cards** is also available through Tell Me and the Expense Management Role Center.

### Manual Expense Entry

1. Create an expense and select its **Expense User**.
2. Set **Payment Method** to **CARD**, or another payment method configured for Credit Card reimbursement. Payment Method is visible without expanding Show more.
3. Use the **Corporate Card** lookup to choose one of that expense user's unblocked cards valid on the expense date. Entries show the provider Short Name followed by the configured card identification digits, for example `VISA 0001` with four digits or `AMEX 001234` with six.
4. Complete and save the draft. A selected card is required when releasing a credit-card expense or report line, not merely when saving an unfinished draft.

The Corporate Card field remains visible. It is editable only for an Open credit-card expense with an Expense User and no feed link. Use the lookup rather than typing a display label. **Credit Card Feed No.** is read-only provenance populated by import/matching; leave it empty for manual entry. Once a feed is linked, its card identity must agree with the selected card.

Report and posted report lines preserve the selected card and show the compact label. Referenced cards cannot be deleted while expenses or report history still use them.

### List Relationships

Pages are interlinked with drill-down actions:

| Page | Drill-Down Actions |
|------|-------------------|
| EA Corp Card Statements (7443) | → Open statement, validate statement |
| EACorpCardTransList (7433) | → Open Provider Statement, Open Matched Expense, Transfer Card Liability, Reverse Card Liability Transfer, Level 3 Details (empty for current imports) |
| EACorpCardExceptions (7432) | → Mark Resolved, View Statement, View Transaction |

---

## Key Features

### Intelligent Matching

- **Both Modes:** Match the explicitly selected employee card to existing expenses, including released, reported, and posted expenses
- **ManualLink:** If shared matching finds nothing, tries legacy exact amount/date match, then fuzzy merchant-name match; no employee-only fallback
- **Fuzzy Algorithm:** Levenshtein distance with a 70% threshold, considering merchant names only
- **Scoring:** Exact matching scores 50–100; fuzzy matching scores 70–100
- **Configurable:** Selected-card matching uses the date window and exact amounts; tolerance flags near-amount candidates for review rather than silently linking them

### Draft-Per-Transaction Mode

- **AutoDraft:** One unmatched imported transaction creates one draft expense
- **Amount Integrity:** Draft amount equals transaction amount
- **Duplicate Prevention:** Existing selected-card expenses and validated no-suffix candidates are linked before creating a draft

### Merchant Normalization

- **Substring Patterns:** Case-insensitive merchant-name matching (asterisks stripped)
- **Priority-Based:** Rules sorted by priority, first match wins
- **Category Mapping:** Drafts use MCC mappings; a merchant rule's Expense Category field is not used by normalization
- **MCC Integration:** 4-digit code mapping with auto-created category seeds

### Job Queue Scheduling

- **Daily Job Setup:** Creates a 1440-minute recurring entry at 08:00, initially On Hold
- **Automated Feeds Only:** Built-in Data Exchange, CSV, and XML feeds require interactive file selection and cannot be scheduled
- **Job Queue Attempts:** Configured maximum of 3; no custom retry loop
- **Manual Enablement:** Administrator must set the entry to Ready; the automated feed supplies its own input
- **Manageable:** UI for schedule creation and removal

### Comprehensive Logging

- **Feature Telemetry:** Expense Agent usage and error events for imports, matching, drafts, scheduling, statement closure, and settlement posting/reversal
- **Defined but Unused:** Four report/approval events have no active callers
- **Error Tracking:** Import failures log a controlled stage through `LogError`; detailed errors surface separately

### Expense Posting Boundary

- ✅ **No Employee Reimbursement:** Credit-card expenses do not create employee reimbursement entries
- ✅ **Liability Posting:** Feed-linked credit-card lines credit the provider's Corporate Card Bank Account and create a Bank Account Ledger Entry; manual no-feed lines use the employee posting group's card-paid G/L account even when a card is selected
- ✅ **Late-Feed Accounting:** Linking a posted expense creates no accounting entries; a separate administrator action transfers its original liability without repeating expense or VAT posting
- ✅ **No Premature Settlement:** Expense posting does not create a Payment Bank Account settlement entry
- ✅ **Traceability:** The corporate-card transaction retains its linked expense and posted expense report

### Provider Statement Boundary

- ✅ **Single Imported Model:** The statement header owns the imported corporate-card transactions directly
- ✅ **No Duplicate Storage:** No second statement-line copy or transaction-linking step is required
- ✅ **Reconciliation Controls:** Incomplete imports, duplicate statements, import exceptions, and expense-unmatched transactions block validation
- ✅ **Balanced Statement:** Period, currency, and total must agree before validation
- ✅ **No Bank Activity:** Statement matching and validation create no banking records

### Reversal Boundary

- ✅ **Standard Accounting Reversal:** Settlement correction uses the standard transaction reversal API
- ✅ **Immutable Audit History:** Reversed settlement relationships remain as inactive lines
- ✅ **Closure Invalidation:** Corrections move closed statements to `ReconciliationRequired` and preserve the previous closure snapshot
- ✅ **Replacement Lifecycle:** Corrected statements can be settled and closed again
- ✅ **Bank Reconciliation Safeguards:** Standard reversal restrictions prevent reversal of closed or reconciled bank entries

---

## Error Handling & Recovery

### Import Errors

| Scenario | Action | Result |
|----------|--------|--------|
| Invalid file format or missing mapping | Import raises an error | Whole statement marked Failed; error shown to user |
| Missing mapped field on a row | Validation exception recorded when row validation returns false | Row rejected; other valid rows can continue |
| Unknown/blocked card, card without an Expense User, or blocked MCC mapping | Import raises an error | Whole statement marked Failed, not merely an unmatched row |
| No data in file | Import fails with explicit error | Statement marked Failed with diagnostics |

### Matching Errors

| Scenario | Action | Result |
|----------|--------|--------|
| Multiple exact selected-card candidates | Requires review | Transaction processing exception; no arbitrary link or duplicate draft |
| Same-card candidate differs within amount tolerance | Requires amount review | Transaction processing exception; no duplicate draft |
| No shared selected-card match or eligible open expense in ManualLink mode | Exact and fuzzy matches fail | Draft created if Auto-Create is enabled; otherwise transaction stays Imported |
| Amount tolerance = 0 | Exact matching permits only an equal amount | Applying setup defaults resets 0 to 5; fuzzy matching does not check amount |
| Card has no Expense User during draft creation | Draft creation raises an error | Post-import transaction processing exception; other rows continue |

Post-import failures roll back that transaction's processing, retain the rejection reason, and create a `PostImportProcessing` exception. Reprocessing an eligible exception retries the row and resolves its processing exceptions after success.

### Level 3 Details

The current import does not populate detail rows, so the VAT specification and total-difference warning paths in `EACorpCardExpenseWriter` do not run for CSV/XML imports. The transaction list has a Level 3 Details action, but it has nothing to show unless another source supplies those rows.

### Job Queue Errors

| Scenario | Action | Result |
|----------|--------|--------|
| Entry remains On Hold | Job Queue does not run it | Administrator must set it to Ready |
| Provider import failure | Import orchestrator marks the statement Failed and reports the error | Job Queue's configured maximum is 3 attempts; JQRunner has no custom retry loop |
| File import fails | Source Data Exchange record and parsed fields are deleted; metadata and diagnostics remain | Use Import statement and select the file again |
| Scheduled job targets a file-based feed | Built-in Data Exchange, CSV, and XML feeds are skipped, including in all-provider batches | Use the interactive Import statement action instead |
| Provider marked disabled | JQRunner skips it | Re-enable the provider before scheduling another import |

All-provider batches fetch one enabled automated-feed provider at a time, without holding a provider result set across commits. Each provider import owns its transaction boundaries. Custom automated-feed implementations must manage their own acknowledgment and retry progress; file-based feeds are never included in a batch.

---

## Performance Considerations

### Statement Processing

- Non-strict Data Exchange fallback reuses raw values cached by column during the existing field scan. The cache is reset for each line, avoiding repeated field queries without retaining the whole statement.
- Expense-based card resolution loads the provider's card assignments and credit-card payment methods once per call. Candidate expenses use temporary-record lookups rather than per-expense database queries; the selected card is reread before checking whether it is blocked.
- Processing visits each imported transaction to normalize the merchant and attempt shared existing-expense matching before mode-specific draft creation or legacy matching.
- Automated-feed Job Queue entries are created On Hold; enable the entry and configure the feed before relying on background import. File-based feeds use interactive Import statement instead. No statement-size or throughput benchmark is guaranteed.

### Memory

- **Levenshtein matrix:** 100×100 dynamic programming (capped at 100 chars per string)
- **Merchant rules:** Queried in priority order per transaction, using case-insensitive substring matching
- **Transaction buffer:** ProcessStatementPostImport uses FindSet/Next (streaming, low memory)

### Database

- **Indexes recommended:**
  - EACorpCardTrans: (Statement No., Status)
  - EACorpCardTrans: (Expense User No., Trans Date, Amount)
  - Expense: (Expense User No., Status, Currency)
  - Expense: (Expense Report No.)

---

## Testing Checklist

- [ ] Open Expense User Card → Corporate Cards and verify the owner filter, including a user with no cards
- [ ] Verify CSV/XML provider defaults show VISA/AMEX and preserve custom provider short names when reapplied
- [ ] Create a new expense, select its Expense User and CARD, and verify Corporate Card becomes editable immediately
- [ ] Select a card through the compact-label lookup and save without a feed transaction
- [ ] Verify blocked, wrong-owner, or out-of-date cards cannot be selected and release requires a card
- [ ] Verify Corporate Card remains visible but disabled for ineligible expense states
- [ ] Verify a manual no-feed expense posts to the card-payable G/L account and preserves original liability snapshots
- [ ] Import a late feed against Open, released, reported, and posted selected-card expenses in both creation modes; verify no duplicate draft or repeat expense/VAT posting
- [ ] Verify multiple exact matches and near-amount selected-card matches require review rather than creating drafts
- [ ] Transfer a posted manual liability and verify only the original payable G/L and provider bank change, using original amounts and dimensions; the report stays posted and uncanceled, with no original expense or VAT reversal
- [ ] Verify duplicate transfers, missing snapshots, incompatible currencies, and amount mismatches are rejected
- [ ] Reverse the liability transfer and verify the original card-payable liability is restored without canceling the report, with reconciliation invalidation and retained audit references
- [ ] Cancel a posted expense with an active liability transfer and verify both accounting effects are reversed
- [ ] Import a provider CSV file with 10+ transactions
- [ ] In ManualLink mode, verify exact and fuzzy matching against eligible open expenses
- [ ] With Auto-Create enabled, verify unmatched transactions become drafts
- [ ] Create expense report and add 3-5 expenses
- [ ] Submit report for approval
- [ ] Manager approves/rejects (if approval workflow enabled)
- [ ] Post report and verify GL journal entries created
- [ ] Verify the corporate-card transaction is linked to the posted expense report and has status Posted
- [ ] Verify feed-linked expense-report posting creates a provider Corporate Card Bank Account Ledger Entry, but no Payment Bank Account settlement entry
- [ ] Verify feed-linked credit-card expense posting credits the provider Corporate Card Bank Account
- [ ] Import a provider statement with its transactions
- [ ] Verify missing, duplicate, and expense-unmatched transactions block statement validation
- [ ] Verify statement period, currency, and total validation
- [ ] Verify a validated statement creates no journal or banking records
- [ ] Verify settlement posting debits the Corporate Card Bank Account and credits the Payment Bank Account
- [ ] Verify settlement posting stores both bank ledger entry numbers, transaction number, and G/L register
- [ ] Verify a posted settlement cannot be posted again
- [ ] Verify each statement transaction has exactly one correctly signed corporate-card bank entry
- [ ] Verify missing, duplicate, wrong-account, wrong-currency, and wrong-amount bank entries block closure
- [ ] Verify the posted settlement pair is unchanged before closure
- [ ] Verify statement closure captures reconciled count, amount, user, and date-time
- [ ] Verify the statement-period corporate-card liability clears to zero
- [ ] Verify closed statements and their transactions are immutable
- [ ] Reverse a posted settlement and verify compensating bank entries and reversal audit references
- [ ] Verify reversal invalidates statement closure and preserves the previous closure snapshot
- [ ] Verify reversed settlement lines remain as inactive audit history
- [ ] Post a replacement settlement and verify the corrected statement can be closed again
- [ ] Cancel a posted expense and verify its statement requires reconciliation and its transaction returns to Matched
- [ ] Verify already-reversed, closed, or bank-reconciled settlement entries cannot be reversed
- [ ] Check import/matching/draft/job-scheduling telemetry in Application Insights (if configured)

---

## Known Limitations

1. **MCC Category Scope:** Demo MCC/category mappings are seeded for sample coverage; production tenants should review and extend mappings based on local card programs
2. **Max String Length:** Levenshtein algorithm capped at 100 characters (longer strings truncated)
3. **Pattern Syntax:** Merchant normalization uses substring matching, not regular expressions; `*` characters are stripped
4. **Report Helpers:** Corporate-card ReportMgt and ApprovalMgt have no callers; approval runs through the standard Expense Agent workflow
5. **Receipt Matching Inputs:** Receipt matching relies on client-extracted data (date, amount, currency, merchant); Business Central does not run OCR, and receipt merchant names are not normalized before comparison
6. **Reversal Prerequisites:** Standard Business Central reversal restrictions apply; closed, reconciled, or already-reversed bank entries must be corrected through the relevant standard process
7. **Runtime Test Infrastructure:** Posting and reversal integration tests require a Business Central AL test runtime; compiler validation alone does not execute them
8. **Level 3 Import:** No current CSV/XML import creates detail rows or VAT specifications from Level 3 data
9. **Scheduled Imports:** Schedule action creates an On Hold daily entry and does not use the provider Import Frequency setting
10. **Historical Manual Liabilities:** Automated transfer requires complete original posting snapshots; backfilling card identity does not reconstruct historical accounting snapshots
11. **Transfer Corrections:** A reversed manual liability transfer cannot be transferred again on the same transaction

---

## Future Enhancements

- [ ] **Multi-Transaction Grouping:** Detect related transactions for per-diem/group expenses
- [ ] **Vendor Master Integration:** Link transactions to vendor records (AP reconciliation)
- [ ] **Rule-Based Auto-Approval:** Trusted vendor/amount workflows (no manager review)
- [ ] **Advanced Reporting:** Reconciliation reports, variance analysis, expense trends
- [ ] **ML-Based Categorization:** Machine learning for MCC/category prediction

---

## Support & Troubleshooting

### Corporate Card Cannot Be Selected

**Symptom:** The Corporate Card field is disabled or its lookup has no eligible cards.
**Check:**
1. Select an Expense User and a payment method configured for Credit Card reimbursement, such as CARD.
2. The expense must be Open and must not already have a Credit Card Feed No.
3. Configure cards for that exact Expense User No.; check Blocked and validity dates against the Expense Date.
4. Open Expense User Card → Corporate Cards to review assignments. Check the provider Short Name and masked card number if the compact label is incomplete.
5. If the field is missing entirely after updating the source, publish the updated app and reopen the page; the current Expense Card keeps this field visible.

### Late Feed Linked but Liability Is Not Reconciled

**Symptom:** A transaction is Posted and linked to a manual expense, but statement closure reports a missing provider-bank entry.
**Check:**
1. A late feed changes provenance only; it does not move the original G/L liability automatically.
2. An authorized accountant must use Corporate Card Transactions → Transfer Card Liability.
3. Check original posting snapshots, unreversed expense posting, provider-bank configuration, compatible currencies, and matching signed amounts.
4. Do not retry by creating another expense. Resolve any transfer error explicitly; historical lines without snapshots cannot use the automated action.

### Import Not Running

**Symptom:** No new transactions in staging  
**Check:**
1. Provider enabled? → EACorpCardProvider.Enabled = true
2. File-based feed? → Use Import statement and select a file for every attempt, including retries
3. Automated feed Job Queue entry created? → EACorpCardProviders page, Schedule Import action
4. Automated feed Job Queue entry set to Ready? → New entries start On Hold

### Matching Accuracy Low

**Symptom:** Many transactions unmatched  
**Check:**
1. Selected the correct card? → Both modes match explicit-card expenses first; only ManualLink runs legacy exact/fuzzy strategies
2. Exact-match date window or amount tolerance too narrow? → Review Expense Agent Setup settings
3. Merchant names different? → Add substring normalization rules in EACorpCardMerchantRule
4. No open unlinked expenses for the user? → Fuzzy matching only checks merchant name and user, not amount/date/currency

### Draft Expenses Not Created

**Symptom:** Unmatched transactions but no drafts  
**Check:**
1. Auto-Create enabled? → Set Expense Agent Setup."Corp Card Auto Create Draft" = true
2. Existing selected-card expense? → Both modes reuse eligible matches instead of creating duplicates; check for review exceptions
3. Expense User No. valid? → Verify transaction has expense user linked
4. Transaction status? → Should be Status=Imported before post-import processing

### File Format Visibility

**Symptom:** Unsure which profile will be used for import  
**Check:** Corp Card Providers page → Feed Type, Data Exch Def Code, and Data Exch Map Code. CSV and flat XML are supported. Choose the matching feed type and mapping before selecting the file; a CAMT-looking file name does not enable CAMT import.

### Level 3 Detail Visibility

**Symptom:** Level 3 Details action shows no VAT/tax sub-lines

**Check:** This is expected for current CSV/XML imports; no detail rows are created.

### Unresolved Card Validation Exceptions

**Symptom:** Import exceptions report that no card could be identified, or that the supplied suffix is ambiguous or blocked.
**Check:**
1. The file supplies `CardLast4`, not the internal `Card Id` or a full number.
2. The suffix has the configured number of numeric digits, and exactly one unblocked card for the provider has a masked number ending in those digits.
3. Without a suffix, exactly one open, unlinked credit-card expense matches the transaction date, amount, and currency, with exactly one provider card for its expense user.
4. Verify provider `Data Exch Def Code`/`Data Exch Map Code` still point to the expected line definition and do not map internal card identifiers.

---

## Object ID Allocation

**Corporate-card allocation in app.json:** 7420–7459 (40 IDs per object type). The app also declares 6900–6999 and 7073–7147; `EA Corp Card Stats Calculator` uses codeunit 6913.

Corporate-card objects also live outside the CorporateCard folder, including the agent card API (page 7451), the receipt matching API (page 7425, table 7420 under `APIs/CardExpenseMatches`), the card receipt data API (pages 7421–7424, tables 7427 and 7432–7434 under `APIs/CardReceiptData`), setup/upgrade code, and expense/report integration.

---

**Document Version:** 1.9

**Last Updated:** 2026-11-03

**Module Status:** Active (manual employee-card selection, CSV/flat XML import, duplicate-safe draft creation, late-feed matching, manual liability transfer/reversal, and provider-bank reconciliation; Level 3 import is not implemented)
