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
