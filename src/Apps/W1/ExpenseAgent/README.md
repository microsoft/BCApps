# Todo: Missing documentation of the expense agent module.

# Expense Agent policy itemization capability

The `microsoft/expense/beta` API always returns the `expenseCapabilities` entry
`ITEMIZATIONFORPOLICIES` with `isEnabled: true`. Capability names use the
existing uppercase Code field format. It indicates support for itemization
driven by enabled category policies with nonblank policy text, except for
mileage and per diem expenses. It doesn't indicate whether a particular
expense requires itemization and doesn't depend on the **Evaluate Policies**
setting.

Rule validation reports missing itemization only when **Expense Detail Required**
is **Itemize**, not when itemization applies only because of a category policy.
Existing itemizations still undergo currency validation.

The `expenses` API exposes the read-only boolean `supportsItemization`. It's
true when the expense's detail requirement is **Itemize** or a category policy
makes itemization applicable. It's false for mileage, per diem, or an expense
without either condition. This indicates itemization applicability, not whether
the expense's current status permits editing. Other child-record validations,
such as requiring a subcategory for explicit **Itemize**, still apply.

# Expense Agent no-receipt API

The `microsoft/expense/beta` API exposes no-receipt support through the
`expenseCapabilities` entry `noReceipt` (capability ordinal 9). It is enabled
only when the current company's **Expense Agent Setup / Allow No Receipt**
setting is enabled.

## Fields and policy

`expenseCategories` exposes `amountLimitForNoReceipt` as a decimal in local
currency (LCY), alongside the existing `attachmentEnforcement` field.
An expense is automatically classified as **Receipt not needed** only when
no-receipt support is enabled and its `amountLCY` is strictly below the
category's threshold. Equality requires receipt proof. The **Not needed under
limit** enforcement policy requires an original receipt or a current declaration
at or above the limit.

`expenses` retains the existing read-only `amountLCY` field; `currencyLCY`
identifies that currency. There is no `amountInLocalCurrency` alias. Its
read-only no-receipt fields are:

- `noReceiptType`
- `noReceiptReason`
- `noReceiptDeclarationId`
- `noReceiptDeclarationCurrent`

Default-schema enum names use Business Central's XML name encoding:

| AL member | Ordinal | API enum name |
| --- | --- | --- |
| ` ` | 0 | `_x0020_` |
| `Lost Receipt` | 1 | `Lost_x0020_Receipt` |
| `Receipt not needed` | 2 | `Receipt_x0020_not_x0020_needed` |

The existing attachment-enforcement members remain unchanged:
`_x0020_` (0), `Warning` (1), `Error` (2), and
`Not_x0020_needed_x0020_under_x0020_limit` (3). These identifiers are not
localized captions.

## Draft, edit, then declare

An Open expense may be saved before merchant, description, category, currency,
and amount are finalized. Existing expense-user scoping and number-series
configuration still apply. Creating or editing a draft does not attest or
generate a document.

For scoped insertion, POST to `expenseUsers({id})/expenses` without
`expenseUserNumber` or `expenseUserSystemId`. The Expenses API enables
`PopulateAllFields` so the navigation's single-value filter fills the non-key
**Expense User No.** field. `currencyCode: ""` selects LCY. The top-level
`expenses` endpoint continues to accept an explicit expense user.

Save the selected category and other core fields before checking
`noReceiptType`. The server recomputes the automatic exemption even when the
LCY amount has not changed, including category switches and threshold changes.
Date changes recalculate exchange rates; currency-only API edits also validate
the currency and recalculate LCY.

When proof is required and the original receipt is unavailable, obtain a
nonblank reason and explicit confirmation from the user, then POST:

```text
expenses({id})/Microsoft.NAV.createNoReceiptDeclaration
```

```json
{"reason": "The original receipt was lost.", "attestationConfirmed": true}
```

The bound action invokes **No Receipt Declaration Mgt. / CreateDeclaration**.
It requires an Open expense that is not associated with a report, the existing
expense prerequisites, company permission, a nonblank reason, and explicit
attestation. It rejects expenses with an original receipt. It creates a
system-generated PDF attachment and updates the declaration fields. It never
infers confirmation from saving an expense.

To cancel, POST `{}` to:

```text
expenses({id})/Microsoft.NAV.cancelNoReceiptDeclaration
```

Cancellation also requires an Open, unreported expense. It removes only the
generated declaration, clears its metadata, and recomputes the automatic
exemption. Both actions use the existing updated-entity action result.

An expense that is **Receipt not needed** can still be declared lost. The
declaration switches it to **Lost Receipt** and is kept while it stays current,
also when the expense is added to a report. Cancelling it restores
**Receipt not needed**.

Changing category, currency, date, amount, description, or reason makes a
declaration stale. If proof is still required, the **Lost Receipt** type and
old PDF remain until the user regenerates with fresh confirmation or cancels.
An edit that makes a nonzero expense exempt removes the obsolete generated
declaration and its attestation metadata and selects **Receipt not needed**.
A temporary zero amount during category validation does not discard an
existing declaration. Returning an exempt expense to the threshold or above
requires new proof; an old declaration is never restored automatically.

Release still rejects stale/missing declarations and the combination of an
original receipt and a lost-receipt declaration. Existing report approval
safeguards remain in force.

## Receipt requirement check

To learn whether an expense needs a receipt without saving it, POST to
`expenseUsers({id})/receiptRequirementChecks`:

```json
{"expenseCategory": "MEALS", "amount": 25, "currencyCode": "EUR", "expenseDate": "2027-11-03"}
```

The response returns the request values with `receiptRequired`. It is `false`
when **Allow No Receipt** is enabled and the amount in local currency is below
the category's **Amount Limit for No Receipt**, or when the category's
attachment enforcement is `Warning` or blank, because a missing receipt then
never blocks release. Otherwise it is `true`: the expense report can't be
released without a receipt or a current no receipt declaration. The amount is
converted to local currency with the exchange rate on `expenseDate`, or on the
work date when the date is blank. `expenseCategory` and a non-zero `amount` are
required. `currencyCode` and `expenseDate` can be
omitted for local currency amounts. As on `expenses`, a `currencyCode` equal to
the LCY code is treated as local currency, and the response returns the LCY
code for local currency amounts.

The check saves nothing and uses no number series. It uses the same procedures
(codeunit **EA Receipt Requirement**) that expenses and expense report lines
use to calculate the currency factor, the LCY amount and the no receipt type,
so its result matches a saved expense. It fails like expense validation: the
category must be filled in and active, the currency must exist and have an
exchange rate on the date. For a card expense report line, send the line's
category, amount, currency and date. The endpoint supports `$batch`. The
`ReceiptCompliance` capability (ordinal 16) reports that it's available; like
`NoReceipt`, it requires **Allow No Receipt**.

## Regression coverage

`Expense No Receipt API Test` covers top-level and scoped blank drafts, additive fields, default
enum serialization, currency-only PATCH, explicit-attestation action
parameters, and receipt requirement checks. `Expense No Rule Test` covers strict LCY thresholds, category and
setup changes, stale declarations, generation/regeneration/cancellation,
original-receipt and Open-only guards, and the automatic transition from lost
receipt to exemption. `Expense Capabilities API Test` verifies the company
setting in both states.

These AL tests require the existing Business Central test environment.

# Interim approval controls

## Available approvers

Use `GET expenseUsers({id})/availableApprovers` to list expense users with
`canApprove: true` and an employee link. The parent expense user is included
if they meet these conditions. The collection is read-only and supports standard OData
filtering, paging, and `$expand=availableApprovers`.

Each entry exposes the same scalar fields as `expenseUsers`: `id`, `number`,
`employeeNumber`, `name`, `eMail`, `jobTitle`, `canApprove`, `employeeStatus`,
`approvalLimitLCY`, and `unlimitedApproval`. Caller filters can't override
the approval or employee-link constraints.

This is a company-wide lookup, not a report-specific eligibility check.
It doesn't filter by report amount, final approver, or alternate coverage,
and it isn't gated by **Allow Interim Approvers**. Assignment and submission
continue to enforce their existing validation.

The top-level `availableApprovers` collection returns the same approver list.
`Expense Users API Test` covers nested navigation, conflicting caller
filters, and parent inclusion when expanding multiple expense users.

## Assignment setting

**Configure Expense Agent / Allow Interim Approvers** controls new interim
approver assignments. It's enabled by default for new and upgraded setups.
The `expenseCapabilities` entry `interimApprover` uses capability ordinal 12
and reports this setting.

When assignment is blocked, authorized agent administrators can open
**Configure Expense Agent** from the error. Other users receive the same
validation message without navigation. The action doesn't enable the setting.

Assignments are allowed while a report is Released or Pending Approval.
`submitAndAssignInterimApprover` releases the report, assigns the selected
interim approver, and then submits in one transaction. Submission routes
directly to the interim approver or their active alternate.
Disabling the setting preserves existing approvals and alternate coverage.
Resubmitting a report while the setting is disabled clears stale interim
assignments.

## Approval action outcomes

Use these additive bound actions when the caller needs the approval result:

- `Microsoft.NAV.approvedExpenseReportWithOutcome`, with `approverExpenseUserNo`.
- `Microsoft.NAV.approvedExpenseReportWithPolicyOverrideAndOutcome`, with
  `approverExpenseUserNo` and `skipPolicyValidation`.

Before calling either action, query `expenseCapabilities` and check that
`ApprovalsWithOutcome` is present with `isEnabled: true`. This capability
always reports true when the outcome actions are supported, independently
of the **Allow Interim Approvers** setting. If it's absent or false, use the
existing actions without an outcome; don't infer completion from a later 404.

`InterimApprover` remains tied to **Allow Interim Approvers** and controls
new interim assignments, not whether outcome actions are available. Compare
capability names case-insensitively because they're stored as BC Code values.

POST the action under `expenseReports({reportId})` using the existing
`microsoft/expense/beta` API. The existing actions without an outcome remain
unchanged. The new actions use the same approval permissions, active-approver
checks, and policy validation. Only the explicit override can skip policy
validation.

The AL action returns JSON text as an OData scalar with HTTP 200. Read the
response's `value` string and parse it as JSON:

```json
{
  "reportId": "00000000-0000-0000-0000-000000000001",
  "bcStatus": "Interim_x0020_Approved",
  "approvalComplete": false,
  "nextApproverExpenseUserNo": "APPROVER-002"
}
```

Full approval returns `bcStatus: "Approved"`, `approvalComplete: true`, and
`nextApproverExpenseUserNo: null`. The outcome is captured from the updated
report in the action, not from a later GET. It identifies the active next
approver, including alternate coverage.

An interim-approved report is still awaiting approval. Keep it pending in
the caller's public model, notify the returned next approver, and send a
completion email only when `approvalComplete` is true. Callers must deduplicate
notifications for the same approval attempt.

The acting approver's report navigation can stop returning the report after
either a handoff or full approval. Don't interpret a 404 as an approval
outcome or broaden that view's filter. Errors from approval are propagated
instead of returning a success-shaped outcome.

An unexpected post-approval status raises an internal error. BC retains the
diagnostic status in telemetry rather than exposing it as a client error.
Approval may already be committed when this error occurs; don't assume
failure means the report is unchanged or retry without reconciling its state.

`Expense Reports API Test` covers the OData scalar response, handoff through
the approver view, final and single-stage approval, active final alternates,
policy override, and rejection of inactive approvers. These tests require
the existing Business Central test environment.

# Entra user consumption API

The `expenseCapabilities` collection always includes `CONSUMPTIONV2`
(capability ordinal 19) with `isEnabled: true`. It advertises support for the
V2 consumption reporting and principal-specific quota actions, not pipeline
activation or available quota.

POST `userConsumptions({expenseUserId})/Microsoft.NAV.logEntraUserAIConsumption`
to report usage through the V2 consumption pipeline. Once V2 API support is
available, callers report through both V1 and V2. Only the active pipeline
records usage; the other reporting actions intentionally skip it.

All reporting actions validate their parameters before checking the active pipeline.
When V2 is inactive, the Entra reporting action returns the supplied consumption GUID
without inserting a companion, incrementing trial usage, or reporting to the
platform. When V2 is active, the older actions return an empty GUID without
those side effects.

The action accepts `consumptionId`, `consumptionSessionId`, `interactionId`,
`correlationId`, `consumptionUsagePayload`, `consumptionEntraPrincipalId`,
`consumptionEntraPrincipalDisplayName`, `metadata`, and `description`, plus
the existing `consumptionSourceType`, `consumptionSourceSystemId`, and
`consumptionSourceOperationName` fields. The usage payload is JSON text.
Leave both principal fields empty to request platform identity lookup, or
provide both. The capability is always Expense Agent, and the task ID is zero.

For explicit principal attribution, the caller is trusted to supply the
token-derived Entra identity. The expense user's stored Entra ID can be empty
and isn't authoritative for the request. A mismatch is logged but doesn't
reject the call.

The server stores the caller's nonempty `consumptionId` as the environment
consumption companion record's SystemId and returns that GUID. The companion's
unique ID field also contains the formatted consumption ID. The source fields
describe the consumed work, but don't identify retries. The source ID can be
empty. When the platform persists the consumption, it uses the same GUID as
the consumption log entry's SystemId.

New V1 and V2 companion records store the current company name when inserted,
including trial entries. Existing companion records aren't backfilled.

Consumption companions are kept for billing history, deduplication, and trial
accounting. The table isn't registered for retention-policy cleanup.

Reuse `consumptionId` when retrying the same usage. If that SystemId already
exists, the action returns the same GUID without incrementing trial usage or
reporting to the platform again. Different consumption IDs create separate
companion records, even when the source fields are identical or empty.

The server determines trial status for new companion entries.
New companion entries also inherit trial status from any existing counted trial
entry with the same source type and nonempty source ID, even after trial quota
runs out. Paid-only sources, policy evaluations from the older consumption
actions, and empty source IDs don't confer trial status.
This action counts the first trial companion entry for each source type and
nonempty source ID against the existing 50-record limit, regardless of operation.
Further trial companion entries for the same source don't increment the trial.
Earlier paid companions and older-action policy evaluations don't count against
the trial, so they don't prevent counting the first trial entry.
For trial usage with an empty source ID, each new consumption ID increments
the count. New usage is handed to the platform with the stored trial flag,
including trial usage.
The older consumption actions retain their existing trial behavior, including
the `PE:` exclusion.

For a new consumption in the active pipeline, a normal return confirms platform
handoff, not persistence or billing. Inactive-pipeline and duplicate no-ops
don't perform a new handoff.

## Check consumption quota

POST `userConsumptions({expenseUserId})/Microsoft.NAV.canConsumeForEntraUser`
with a nonempty `consumptionEntraPrincipalId` to check whether the specified
Entra principal can consume quota. The action returns a Boolean.

The check uses the existing Expense Agent feature trial first. When no feature
trial quota remains, it calls the principal-specific Copilot Quota API, which
evaluates V2 quota for that principal when V2 is active, or V1 quota otherwise.
Checking availability doesn't consume trial quota or report usage.

The existing parameterless `canConsume` action is unchanged and doesn't pass an
explicit Entra principal.

# Billing overview

The billing overview resolves each companion's details from the V2
**AI Consumption Log Entry**, matched by SystemId, or the V1
**User AI Consumption Data**, matched by unique ID. Each lookup requires read
permission on its consumption table. Missing or unreadable consumption details
remain blank, and the page doesn't grant access to either consumption ledger.

The Created at column shows the companion's creation date and time, independently
of consumption ledger access. Entries are sorted newest first by default.

The Copilot Credits column shows V1 Copilot Credits or V2 AI Credits. V2 credits
remain blank until the reporting state is **Completed**.
The obsolete Copilot Studio feature columns are hidden and have empty sources.
The Actions column has no V2 equivalent and remains blank for V2 entries.
The company and source displays use the company stored on the companion,
including for cross-company records. They don't depend on a consumption ledger
record or permission to read that ledger. The source remains blank for older
companions without a stored company.
Select **View full description** to read the description from the resolved
consumption record. Descriptions aren't loaded while browsing the list.

The companion's legacy consumption FlowFields are obsolete. The overview loads
display values per row instead of calculating those FlowFields.

# Trip time zones

The `expenseCapabilities` entry `perDiemTimeZones` is always
enabled when the backend supports trip time zones. If it's absent, don't send the
fields below.

`travelRequests`, `expenses` and `expenseReportLines` accept `startTimeZone` and
`endTimeZone` next to their start and end date-times (`actualStartDateAndTime` /
`actualEndDateAndTime`, or `startingDateAndTime` / `endingDateAndTime`).
`postedExpenseReportLines` returns them read-only.

- Send the date-times in UTC (ISO 8601), as before.
- Send the time zones as Windows time zone IDs, for example `Romance Standard Time`.
  Convert IANA names first, for example with
  `TimeZoneInfo.TryConvertIanaIdToWindowsId`. Send exact IDs; an unknown ID is
  rejected.
- Send the time zones in the same request as the date-times, so the per diem is
  calculated once.
- A blank `endTimeZone` means the start time zone. A blank `startTimeZone` means UTC.

Per diem days are the local calendar days in the trip's time zones, independently
of the time zone of the session that calculates them. BC copies the time zones from
a travel request to its per diem expense report line and on posting.

In the client, the time zones are shown by display name and default to the user's
time zone when the start or end date-time is first entered on the page. API calls
get no default.

`Expense Trip Time Zone Test` covers the per diem calculation, and `Expense
Capabilities API Test` covers the capability.

# Reserved codeunit IDs

Do not use codeunit IDs 6913-6921 or 6977 in the Expense Agent apps. They belong to the
deprecated `Expense Agent (<country>)` apps in `src/Apps/<country>/ExpenseAgent_<country>`,
which are no longer built but can still be installed on tenants. Reusing one of these IDs
makes installs, upgrades and hotfixes fail with "The application object of type 'CodeUnit'
with the ID '<id>' is defined in multiple apps". The compiler does not catch this, so
`EA Reserved Codeunit IDs Test` fails when any codeunit that is not obsolete uses one of these IDs.
