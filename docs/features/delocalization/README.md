# Delocalizing Base Application features into first-party apps

Delocalization transfers ownership of country-specific Base Application functionality to a first-party app. It is a staged compatibility and data-migration change, not just a move of AL files.

This article describes patterns used by Sales FR, Payment Management FR, FA Reports FR, Reports GB, and Reverse Charge VAT GB. They are implementation examples, not a universal release schedule: feature keys, version checks, cleanup symbols, and schema-retention dates must be chosen for each feature.

## Lifecycle

| Phase | Base Application | First-party app |
|---|---|---|
| Introduce replacements | Retains legacy behavior and stored data; marks replaced APIs and UI obsolete. | Provides app-owned fields, tables, UI, reports, and business logic. |
| Optional coexistence | Remains the active implementation while the feature is disabled. | Uses Feature Management to migrate data and switch behavior when enabled. This phase is not required for every extraction. |
| Mandatory activation | Legacy executable code and feature-switch plumbing are compiled out. Stored legacy data can remain available. | Install/upgrade logic migrates companies that did not opt in earlier. App behavior no longer depends on the transitional feature key. |
| Schema cleanup | Obsolete stored fields and tables are eventually removed from the source under schema cleanup symbols. | No longer reads the retired schema; migration code referencing it must also be retired. |

During coexistence, each business flow must have one effective implementation. Installing the app must not cause legacy and replacement subscribers to both post, validate, or calculate the same thing.

## Keep the lifecycle mechanisms separate

| Mechanism | Controls | Does not establish |
|---|---|---|
| Feature key | Runtime activation and the effective behavior during coexistence. | Whether AL code or SQL schema exists. |
| `CLEANxx` | Compile-time removal of transitional executable code, UI, and feature plumbing. | The runtime activation version or the schema-removal date. |
| `ObsoleteState`, `ObsoleteReason`, `ObsoleteTag` | AL compatibility metadata and the explanation of the replacement. `Pending` warns consumers; `Removed` makes the object unavailable for normal AL use. | Successful migration or physical schema deletion. |
| `CLEANSCHEMAxx` | Compile-time removal of retained obsolete schema declarations. | Permission to remove source data before all supported upgrade paths have migrated it. |
| Upgrade tag | Completion of a particular migration or initialization step, usually per company. | Whether the feature key is enabled. |

**Do not infer a runtime release from a cleanup symbol.** Sales FR uses `CLEAN30` for transitional-code cleanup, checks app major version 31 for its forced install/upgrade migration, and retains its legacy customer field until `CLEANSCHEMA33`.

### Obsolete code before removing the source schema

Retain legacy field identities while introducing app-owned replacements with distinct identities. For example, Sales FR copies Customer field 10805, `"SIREN No."`, into app field 10806, `"SIREN No. FR"`. Moving a declaration to an app does not by itself transfer stored data or its ownership.

The [legacy Customer field](../../../src/Layers/FR/BaseApp/Sales/Customer/Customer.Table.al) illustrates the separation:

```al
#if not CLEANSCHEMA33
        field(10805; "SIREN No."; Code[9])
        {
            Caption = 'SIREN No.';
            ObsoleteReason = 'Moved to Sales FR app.';
#if CLEAN30
            ObsoleteState = Removed;
            ObsoleteTag = '33.0';
#else
            ObsoleteState = Pending;
            ObsoleteTag = '30.0';
#endif
        }
#endif
```

Legacy controls, procedures, and transitional event subscribers can disappear under `CLEAN30` while the field declaration remains for migration. Once a field is `Removed`, migration may need numeric field IDs instead of typed AL references.

Guard dependencies as well as consumers: imports, variables, labels, and helper objects used only by legacy code should have compatible cleanup guards. Otherwise clean builds can introduce unused-import or missing-symbol diagnostics even when normal builds work.

## Package the replacement as an app

The replacement normally has its own app and test projects under `src\Apps\<country>\<feature>`. Its manifest declares its identity, dependencies, supported runtime/application versions, and object ranges. App permission sets and permission-set extensions give existing roles access to the replacement objects.

Keep the dependency direction from the app to the Base Application. Use suitable extension points for integration rather than making Base Application business logic depend on app implementation objects. During coexistence, compatibility events or bridges may themselves be transitional.

Register delivery and tests in the repository build metadata. Country availability and installation policy are separate decisions: for example, the Sales FR entry in [projects.json](../../../build/projects.json) specifies FR support and does not install the app automatically on environment update. A feature key alone does not ensure the replacement app is installed.

## Optional activation through Feature Management

A feature-managed extraction typically contains:

1. A stable feature-key identifier and a small helper calling `"Feature Management Facade".IsEnabled(...)`.
2. An enum extension of `"Feature To Update"` that selects the migration implementation.
3. A codeunit implementing `"Feature Data Update"`.
4. Transitional UI and event-routing code using the same effective feature state.

The data-update implementation uses `IsDataUpdateRequired()` to identify affected records, `ReviewData()` to show `"Data Upgrade Overview"`, `UpdateData(...)` to run migration, and `AfterUpdate(...)` to finish bookkeeping. `GetTaskDescription()` supplies the user-facing task description.

The [Sales FR feature implementation](../../../src/Apps/FR/SalesFR/app/src/Codeunits/FeatureSalesFR.Codeunit.al) and [enum extension](../../../src/Apps/FR/SalesFR/app/src/EnumExtensions/FeatureSalesFR.EnumExt.al) show this contract. Its [Customer Card extension](../../../src/Apps/FR/SalesFR/app/src/PageExtensions/CustomerCard.PageExt.al) shows mutually exclusive legacy/new controls; cleanup removes the visibility switch and leaves the replacement control.

If the app is optional, activation also needs to account for installation. The Base Application's [Sales FR feature-management bridge](../../../src/Layers/FR/BaseApp/System/FeatureKey/SalesFRFeatureMgt.Codeunit.al) checks installation and, in an interactive session, offers to install the published app. Do not equate an enabled feature key with a usable replacement implementation.

## Share migration between activation and upgrade

Use one migration implementation for the opt-in data update and the eventual forced upgrade. Decide which parts must also run when installing into an existing company or initializing a new company.

The essential contract is:

1. Determine whether this company is eligible: feature activation, an already-enabled feature, or the mandatory activation version.
2. Check the completion tag for the migration step.
3. Copy the complete data set and update any associated configuration.
4. Set the completion tag only after that step succeeds.

**Enabling a feature is not evidence that data was copied.** A completion tag set too early can suppress the future migration of records created while legacy behavior was still active. The [Sales FR data-update handler](../../../src/Apps/FR/SalesFR/app/src/Codeunits/FeatureSalesFR.Codeunit.al) deliberately records completion after the data update, rather than merely when the feature becomes enabled.

### Choose the copy mechanism for its execution context

`DataTransfer` requires install/upgrade scope. A Feature Management data update does not automatically provide that scope.

The [Sales FR helper](../../../src/Apps/FR/SalesFR/app/src/Codeunits/SalesFRHelperProcedures.Codeunit.al) shares the field mapping but uses `RecordRef` during optional activation and `DataTransfer` in its clean install/upgrade path. The latter uses `UpdateAuditFields := false` to avoid changing audit fields during the copy.

Other migration considerations:

- Map old and new table/field IDs explicitly; identical captions do not imply identical storage.
- Use typed default values when filtering Boolean, Decimal, or other non-text fields.
- Define the overwrite policy. Payment Management FR preserves destination records already copied on a previous attempt by checking their primary keys before insertion.
- Make retries safe, including after partially completed work. Do not assume a completion tag alone makes the copy implementation retry-safe.
- Keep migration reads of removed legacy fields within the supported schema-retention window, and retire those reads when the corresponding schema is cleaned.

See [Payment Data Migration FR](../../../src/Apps/FR/PaymentManagementFR/app/src/Codeunits/PaymentDataMigrationFR.Codeunit.al) for shared table/field mappings and retry-safe table copying.

### Keep completion per company and per step

Do not mark other companies complete after migrating only the current company. Payment Management FR leaves their Feature Management data-update status pending until their own migration runs.

Use a new tag for a newly introduced migration step if existing companies can already have the original feature-migration tag. Payment Management FR separately tags journal fields, a VAT buffer, direct-debit fields, and stored object-ID remapping.

Registering tags through `"Upgrade Tag".OnGetPerCompanyUpgradeTags` also needs care: a new company may legitimately skip copying nonexistent legacy data, but it can still require initialization. Sales FR therefore does not pre-register its report-layout initialization tag; it initializes layouts before recording completion.

Examples: [Payment upgrade tags](../../../src/Apps/FR/PaymentManagementFR/app/src/Codeunits/UpgTagPaymentManagementFR.Codeunit.al), [Sales FR upgrade tags](../../../src/Apps/FR/SalesFR/app/src/Codeunits/UpgTagSalesFR.Codeunit.al).

## Mandatory activation and configuration migration

When coexistence ends, upgrade companies that never opted in. Feature-disabled companies must not lose their latest legacy values simply because activation is now mandatory.

The [Sales FR upgrade](../../../src/Apps/FR/SalesFR/app/src/Codeunits/UpgradeSalesFR.Codeunit.al) and [install](../../../src/Apps/FR/SalesFR/app/src/Codeunits/InstallSalesFR.Codeunit.al) paths check the app version and call the shared migration under the same data-upgrade tag. [Payment Management FR](../../../src/Apps/FR/PaymentManagementFR/app/src/Codeunits/UpgradePaymentManagementFR.Codeunit.al) shares eligibility checks with installation and company initialization for its additional migration steps.

Migration is not limited to table contents:

- Stored report/XMLport IDs may still point to Base Application objects. Payment Management FR remaps payment-step references to replacement app objects and gives this operation its own tag.
- Report selections and default layouts may need initialization or migration. The [Sales FR layout helper](../../../src/Apps/FR/SalesFR/app/src/Codeunits/SalesFRReportLayouts.Codeunit.al) preserves existing company/tenant/user choices, records completion separately, and leaves initialization pending if a packaged layout is missing.
- New-company initialization must perform required setup even when no legacy data exists to copy.

## Variations: not every extraction needs every mechanism

| Example | Useful pattern |
|---|---|
| [Sales FR](../../../src/Apps/FR/SalesFR/app) | Optional feature activation, installation guard, shared field migration, forced install/upgrade migration, and separate layout initialization. |
| [Payment Management FR](../../../src/Apps/FR/PaymentManagementFR/app) | A larger extraction with shared per-company migration, separately tagged additions, and stored report/XMLport-ID remapping. |
| [FA Reports FR](../../../src/Apps/FR/FAReportsFR/app/src/Codeunits/SubstituteReport.Codeunit.al) | Temporary feature-controlled report substitution while old and new reports coexist. |
| [Reports GB](../../../src/Apps/GB/ReportsGB/app/src/Codeunits/UpgradeReportsGB.Codeunit.al) | Version-gated install/upgrade initialization of app-provided report layouts. |
| [Reverse Charge VAT GB](../../../src/Apps/GB/ReverseChargeVAT/app/src/Codeunits/UpgradeReverseChargeVAT.Codeunit.al) | A direct, version-gated, tagged upgrade migration rather than the optional feature-data-update pattern. |

Reuse the lifecycle and invariants, not another feature's exact key, cleanup version, object IDs, or activation schedule.

## Implementation and review checklist

- [ ] Identify legacy code, schema, public APIs, UI, stored object references, permissions, and report/layout configuration.
- [ ] Define the optional activation, mandatory activation, executable cleanup, and schema cleanup milestones independently.
- [ ] Introduce app-owned replacements without reusing retained legacy field/table identities.
- [ ] Mark legacy surfaces obsolete with actionable replacement reasons and appropriate tags.
- [ ] Ensure only one implementation is effective in both feature-enabled and feature-disabled scenarios.
- [ ] Handle an absent optional app before allowing activation to disable legacy behavior.
- [ ] Share migration mappings across activation, installation, upgrades, and company initialization where applicable.
- [ ] Set per-company tags only after successful work; give later-added steps separate tags.
- [ ] Define overwrite behavior, preserve intended destination data, and support retries without duplicate records.
- [ ] Migrate configuration and stored object IDs as well as business data.
- [ ] Preserve customer layout choices and initialize required defaults for new companies.
- [ ] Check normal and clean builds, including imports and declarations used only by legacy branches.
- [ ] Cover activation with and without legacy data, forced upgrade after opting out, repeat execution, multiple companies, and installation into an existing company.
- [ ] Cover relevant schema-retention boundaries and ensure no migration reads source data after schema cleanup.
