# VAT Report Type Alignment and Staged Migration

> Status: 30.0 compatibility stage; breaking schema cutover deferred to CLEANSCHEMA33; build and runtime validation pending
> Last updated: 2026-12-15

## 1. Summary

Stage alignment of field 1, `"VAT Report Type"`, in DACH table 746 `"VAT Reports Configuration"` with the W1 Enum definition. Preserve the published Option contract in 30.0 and throughout the three-release compatibility window. Change the field type and migrate its keys only when the `CLEANSCHEMA33` schema-cleanup variant is activated.

The implementation also relocates the AU BAS Report enum value into the AU-local range. These are separate country migrations; neither makes numeric value `3` a global Service Declaration alias.

| Meaning | Legacy representation | Cutover representation |
|---|---|---|
| DACH Service Declaration configuration | Option ordinal `3` | Enum `"VAT Report Configuration"` value `5010` |
| AU BAS Report | Enum value `3`, `"BAS Report"` | Enum value `11600`, `"BAS Report AU"` |
| W1 Service Declaration | Enum value `5010`, `"Service Declaration"` | Unchanged |
| Common report types | Values `0`, `1`, and `2` | Unchanged |

The current-release check-in preserves the existing field type and numeric contracts. The future 33.0 schema cutover is intentionally breaking: migration preserves existing data, but extensions that continue filtering for or writing the old numeric values must be adapted before then.

## 2. Analysis

### 2.1 Original field mismatch

W1 field 1 uses Enum 740 `"VAT Report Configuration"`. Its base values are:

| Ordinal | Member |
|---|---|
| `0` | EC Sales List |
| `1` | VAT Return |
| `2` | Intrastat Report |

The original DACH field is an Option with those three members followed by `"Service Declaration"`. Its persisted ordinal is therefore `3`.

The shared Service Declaration app extends Enum 740 through enumextension 5022 `"Serv. Decl. VAT Rep. Conf"`, defining `"Service Declaration"` at `5010`. The value is **5010, not 5050**.

Changing the field type alone does not translate existing keys. Because the primary key is `("VAT Report Type", "VAT Report Version")`, an existing DACH key `(3, Version)` would not be found by a new lookup for `(5010, Version)`.

`AssignmentCompatibility = true` does not provide semantic value migration.

### 2.2 Where DACH value 3 is used

There is no separate DACH-specific Service Declaration implementation in the inspected sources. The shared app uses symbolic expressions that bind to the destination field's definition:

| Shared app source under `src\Apps\W1\ServiceDeclaration\app\src\` | Behavior against the legacy DACH field |
|---|---|
| `Processing\ServiceDeclarationMgt.Codeunit.al`, `InsertVATReportsConfiguration()` | Inserts configuration report type `3` |
| `Processing\ServiceDeclarationHeader.Table.al`, field 2 `"Config. Code"` | Filters configuration choices to report type `3` |
| `Processing\ServiceDeclarationHeader.Table.al`, `GetServDeclarationConfig()` | Retrieves the configuration with report-type key `3` |

Against the W1 Enum field, the same symbolic expressions resolve to `5010`.

Field 2 `"Config. Code"` is a Code field containing the configuration identifier. It does not itself persist the numeric report type and does not require a numeric-value migration.

These source references establish possible usage, not the contents of any customer database.

### 2.3 Country availability

`build\projects.json` lists Austria (`AT`) and Germany (`DE`) among the shared Service Declaration app's supported countries. Their country project settings include the shared app and tests. Switzerland (`CH`) is not included.

This establishes build configuration, not installation in a particular environment or the existence of a country-specific regulatory implementation.

It is therefore unsafe to assume that all DACH Service Declaration configurations are unused. A CH company or another company without the app can also contain manually created or extension-owned legacy configurations.

### 2.4 Why a global numeric filter was not selected

A proposed transitional relation was:

```al
where("VAT Report Type" = filter(3 | 5010))
```

It was not implemented:

- AU already assigns enum value `3` to BAS Report.
- Changing a TableRelation does not change processing code that uses a single-key `Get()`.
- Numeric filter compatibility across Option and Enum symbols was not established through compilation.
- The coordinated migration makes simultaneous legacy/canonical lookup unnecessary during normal post-upgrade operation.

The existing symbolic Service Declaration TableRelation and lookup remain unchanged. They bind to `3` in the legacy DACH build and `5010` in the cutover build.

### 2.5 Rejected alternative

An additive bridge that retained DACH field 1 as Option was prototyped and then removed. It did not satisfy the requirement to align the actual field type with W1.

The current implementation does not add that bridge to W1 or introduce permanent reflection-based report-type APIs on table 746.

## 3. Staged implementation and rollout plan

### Stage 1: 30.0 preparation and compatible operation through 32.x

- Keep the DACH Option definition and stored Service Declaration value `3`.
- Keep AU's existing `"BAS Report"` member at `3`, marked obsolete Pending with tag `30.0`.
- Route AU first-party consumers through `VAT Report Mediator.GetBASReportType()`. It returns `3` without `CLEANSCHEMA33`, including builds that define `CLEAN30`, `CLEAN31`, or `CLEAN32`.
- Prepare the distinct AU-local member `"BAS Report AU"` at `11600`; its declaration is compiled only with `CLEANSCHEMA33`.
- Publish the deprecation and adapt dependent extensions before production cutover.
- Inventory legacy rows, destination-key collisions, extension-owned storage, and application installation state.

The compatibility window must precede production cutover. Keeping an old enum declaration after moving the records would not preserve old extensions that filter for `3`.

### Stage 2: Coordinated 33.0 schema cutover

Compile and deploy a consistent set of country BaseApp, dependent apps, and tests using the approved cutover symbols.

With `CLEANSCHEMA33`:

- DACH field 1 has the same Enum type, caption, and tooltip as W1.
- DACH existing configuration keys move from `(3, Version)` to `(5010, Version)`.
- AU's legacy member is excluded, the local enumextension is included, and first-party consumers use `11600`.
- AU persisted references move from `3` to `11600`.
- Upgrade routines execute before normal operation resumes and mark completion only after checking that the targeted legacy values no longer remain.

This stage is the planned numeric/API compatibility boundary. Source guards and data migration do not independently authorize the breaking contract change.

### Stage 3: Later cleanup

- Remove transitional source branches only when the supported upgrade and deprecation policies permit it.
- Retain the migration logic for all supported direct-upgrade paths.
- Do not recycle ordinal `3` or reintroduce a global Service Declaration alias.
- Remove obsolete call-site compatibility only after supported consumers have moved.

`CLEANSCHEMA33` is a compile-time schema-cleanup selector, not a per-company feature flag or a runtime migration mechanism. Removing the old branch does not migrate any data by itself. The AU member is deprecated in `30.0` and retained until the current-release-plus-three schema boundary. Repository preprocessor validation permits `CLEAN` only through the current main version and `CLEANSCHEMA` through main version plus three; `CLEAN33` is therefore not the appropriate gate for this 30.0 check-in. No checker-range exception is introduced.

## 4. Implemented behavior

### 4.1 DACH field definition and migration

Sources:

- `src\Layers\DACH\BaseApp\Finance\VAT\Reporting\VATReportsConfiguration.Table.al`
- `src\Layers\DACH\BaseApp\Upgrade\UPGLocalFunctionality.Codeunit.al`

The field definition selects the original Option branch without `CLEANSCHEMA33` and the W1-compatible Enum branch with it. The field number and primary-key structure are unchanged. Defining `CLEAN30` alone neither changes the field type nor runs the data migration.

`UpgradeServiceDeclarationReportType()`:

1. Checks the actual field metadata and exits while it is Option-backed.
2. Requires the Base Application's actual upgrade execution context before checking the tag or accessing migration data. A caller-set Data Upgrade Mgt. flag cannot authorize migration.
3. Skips a completed per-company upgrade tag.
4. Locks the configuration table.
5. If legacy rows exist, requires the Microsoft Service Declaration app to be installed. Otherwise it raises an explicit remediation error.
6. Collects legacy versions and checks all corresponding destination keys before renaming any configuration.
7. Renames the keys without recreating the records.
8. Updates matching Record Links for the current company and links with an empty company.
9. Verifies that legacy report type `3` no longer remains before setting the upgrade tag.

`MigrateServiceDeclarationConfigurations()` is the local migration implementation. The internal `MigrateTemporaryServiceDeclarationConfigurations()` test seam requires both configuration and Record Link buffers to be temporary before calling that implementation. This preserves link-mapping coverage without allowing tests or other callers to migrate persisted data outside the upgrade. The app-installation check and upgrade tag belong to the guarded production entry point.

The application-presence check protects companies with legacy data but no app, including CH cases. The error requires installation where supported or explicit resolution of those configurations; it does not silently delete or reinterpret them.

#### Intentional fail-fast exception at schema cutover

General upgrade guidance favors warning telemetry and continuation for recoverable data inconsistencies. This schema-critical migration deliberately fails instead when the Service Declaration app is missing for existing legacy configurations, a destination key collides, or the completion check still finds legacy rows. At the `CLEANSCHEMA33` cutover, leaving configurations at `3` would make them unavailable to consumers looking up the canonical `5010` keys. Continuing with a warning is therefore not a completed or usable migration.

The failed attempt must not set the completion tag. Install the Service Declaration app where supported or explicitly remediate the legacy configurations before upgrading; resolve destination collisions without overwriting existing configurations or their links, then retry the genuine Base Application upgrade. Unexpected postcondition failures require investigation of the internal telemetry diagnostic and correction before retrying. There is no automatic merge, deletion, background retry, or ordinary-execution repair entry point.

### 4.2 AU enum and consumers

Sources under `src\Layers\AU\BaseApp\Finance\VAT\Reporting\`:

- `VATReportConfiguration.Enum.al`
- `VATReportConfigurationAU.EnumExt.al`
- `VATReportMediator.Codeunit.al`
- `VATReportHeader.Table.al`
- `VATReportList.Page.al`

The new enumextension has object ID `11600` and declares value `11600`, `"BAS Report AU"`, with caption `BAS Report`. The original member is not renumbered in place.

`GetBASReportType()` returns the representation appropriate to the compiled variant. AU configuration selection, report initialization, BAS field checks, number-series selection, and the report list follow that representation.

Demo-data consumers were updated in:

- `src\Layers\AU\DemoTool\CreateVATReportConfigs.Codeunit.al`
- `src\Apps\AU\ContosoCoffeeDemoDatasetAU\app\DemoData\Finance\2.Master Data\CreateVATSetupPostGrpAU.Codeunit.al`

The allocation search found no existing enumextension `11600` or VAT report configuration extension value `11600` in the inspected repository. Formal allocation and release approval remain required.

### 4.3 AU migration coverage

`src\Layers\AU\BaseApp\OtherCapabilities\Upgrade\UpgradeBASReportType.Codeunit.al` introduces upgrade codeunit 11699 `"Upgrade BAS Report Type"` in the `CLEANSCHEMA33` variant. Its namespace imports are guarded with the object, so compatibility builds do not compile unused cutover imports.

The initial ID `104011` was rejected by the new-production-object CI range check. Upgrade codeunits are not exempt from that check. ID `11699` is inside the allowed `1..49999` range and had no existing codeunit declaration in the inspected repository. All call sites reference the object by name and require no change.

| Table | Field | Update |
|---|---|---|
| VAT Reports Configuration | VAT Report Type | Rename the composite primary key |
| VAT Report Header | VAT Report Config. Code | Rename the composite primary key |
| VAT Report Archive | VAT Report Type | Rename the composite primary key |
| VAT Statement Report Line | VAT Report Config. Code | Rename the composite primary key |
| Document Attachment | VAT Report Config. Code | Update the non-key field |

The upgrade locks and preflights the four keyed tables before performing the migrations. A second pass computes and immediately consumes one old/new RecordId mapping at a time to update matching Record Links for the current company and links with an empty company. All link updates finish before any rename can cascade into related tables; no complete-migration mapping lists are retained.

The implementation uses renames rather than delete/reinsert operations, intending to preserve SystemIds and record content, including archive BLOBs and attachment references. Runtime preservation and cascade behavior still require verification.

After migration it explicitly checks all five fields for remaining `3` values. It sets the per-company tag only after these checks succeed.

The production entry point checks `GetCurrentModuleExecutionContext() = ExecutionContext::Upgrade` before checking the tag or accessing migration data. This requires the Base Application itself to be upgrading, not merely another app in the session. `Subtype = Upgrade`, Hybrid Deployment readiness, and the caller-settable Data Upgrade Mgt. flag are not used as authorization boundaries.

VAT Report Header normally rejects renaming. For persisted records, the cutover implementation permits only the legacy BAS `3` to canonical BAS transition with the same report number during the Base Application upgrade. The same key transition is allowed for temporary headers so the shared migration implementation remains testable without granting access to persisted data.

The internal, separately guarded `MigrateTemporaryRecords` test seam requires all six supplied records, including Record Links, to be temporary before any processing. It calls the same local migration implementation, which uses `RecordRef.GetTable` rather than reopening physical tables. It does not set the production upgrade tag or bind the application upgrade flag. Passing even one persisted record is rejected.

### 4.4 Upgrade tags and country propagation

| Country migration | Tag |
|---|---|
| DACH Service Declaration | `MS-DACH-ServiceDeclarationReportType-20261214` |
| AU BAS Report | `MS-AU-BASReportType-20261214` |

Fresh-company tag registration occurs only in the cutover variant. A legacy build must not pre-mark the future migration as completed.

The DACH tag definition was propagated to the overriding CH file:

`src\Layers\CH\BaseApp\Upgrade\UpgradeTagDefCountry.Codeunit.al`

Both country entry points retain the Hybrid Deployment upgrade-readiness guard. There are no explicit commits inside these migration routines. This is not a claim of one atomic transaction across every company or dependent app.

### 4.5 Compatibility diagnostics

The source contains explicit, scoped exceptions for the planned cutover:

| Location | Diagnostics | Reason |
|---|---|---|
| DACH field 1, `CLEANSCHEMA33` only | `AS0069`, `AS0070`, `AS0071` | After the compatibility window, the Option contract is intentionally replaced and ordinal `3` is migrated to `5010` |
| AU Enum declaration, `CLEANSCHEMA33` only | `AS0083` | After the compatibility window, the obsolete BAS member is excluded and data moves to the separate AU-local member |

These future-cutover exceptions are inactive in current-release builds. They do not prove schema synchronization or upgrade correctness and require review as part of the 33.0 compatibility boundary. Legacy BAS list filters and mediator results use ordinal `3` without referencing the deprecated member symbol, so no AL0432 suppression is needed there.

During documentation review, the AU `AS0083` restore directive was corrected to execute after the Enum declaration in the cutover branch. Its previous placement was inside the mutually exclusive legacy branch.

## 5. Regression tests added

Tests were authored but have not been compiled or executed.

| Codeunit / build variant | Test | Intended coverage |
|---|---|---|
| DACH `UT COD VATSTAT`, both variants | `ServiceDeclarationReportTypeUpgradePreservesConfiguration` | Legacy no-op versus cutover migration, payload and SystemId preservation, unchanged common report type |
| DACH `UT COD VATSTAT`, both variants | `ServiceDeclarationReportTypeUpgradeIsRepeatSafe` | Repeated migration preserves the migrated configuration identity and unrelated configuration |
| DACH `UT COD VATSTAT`, both variants | `ServiceDeclarationTemporaryMigrationRejectsPersistentRecords` | Both test-seam parameters are individually checked for temporary-only access |
| DACH `UT COD VATSTAT`, cutover | `ServiceDeclarationUpgradeRejectsOrdinaryExecution` | Ordinary execution is rejected without changing the legacy configuration or upgrade tag |
| DACH `UT COD VATSTAT`, cutover | `ServiceDeclarationUpgradeRejectsCallerSetUpgradeFlag` | A caller-set application upgrade flag cannot authorize migration of persisted configurations |
| DACH `UT COD VATSTAT`, cutover | `ServiceDeclarationReportTypeUpgradePreservesRecordLink` | Temporary configuration identity, Record Link follows the migrated key, no orphaned link on the legacy key |
| DACH `UT COD VATSTAT`, cutover | `ServiceDeclarationReportTypeUpgradeRejectsCollision` | Existing canonical configuration key is not overwritten |
| DACH `UT COD VATSTAT`, legacy | `ServiceDeclarationReportTypeUpgradeDoesNotMarkLegacyBuild` | Option-backed builds do not complete the upgrade tag |
| AU `BAS Reporting`, cutover | `BASReportTypeUpgradePreservesRecordsAndLinks` | Temporary versions of all five tables and Record Links, SystemIds, submitted status, archive BLOB, attachment metadata, and no production tag writes |
| AU `BAS Reporting`, cutover | `BASReportTypeUpgradePreservesConfigurationOnRepeat` | Repeated migration preserves the configuration identity without creating duplicates |
| AU `BAS Reporting`, cutover | `BASReportTypeUpgradeRejectsDestinationCollision` | Statement-line collision is caught during preflight |
| AU `BAS Reporting`, cutover | `BASReportTypeUpgradeRejectsOrdinaryExecution` | Normal execution is rejected; records and tag remain unchanged |
| AU `BAS Reporting`, cutover | `BASReportTypeUpgradeRejectsCallerSetUpgradeFlag` | A caller-set application upgrade flag cannot authorize migration; records and tag remain unchanged |
| AU `BAS Reporting`, cutover | `BASReportTypeTemporaryMigrationRejectsPersistentRecords` | Every record parameter is individually checked for temporary-only access |
| AU `BAS Reporting`, cutover | `BASReportHeaderRejectsCallerSetUpgradeFlag` | The application upgrade flag cannot authorize a persisted legacy-to-canonical header rename |
| AU `BAS Reporting`, cutover | `BASReportHeaderStillRejectsOrdinaryRename` | Normal report renaming remains prohibited |

Existing AU BAS tests were updated to obtain the active report type through the mediator helper.

The temporary-record tests do not establish persisted cascade behavior or production tag completion. Those remain part of the actual historical-database upgrade validation gate.

## 6. Validation results

### Completed source checks

| Check | Result | Scope |
|---|---|---|
| `Invoke-Miapp -SkipSync -SkipResolve` with affected-file filter | Passed; CH tag override updated | Country-copy propagation, not runtime behavior |
| `Invoke-MiSnapApp -Files $files` | Passed; no missing files | Propagation-path completeness |
| `Test-PreprocessorSymbols` on changed AL files | Passed | Cleanup symbol spelling and allowed ranges |
| `Test-ObsoleteTagPreprocessors` on changed AL files | Passed | Obsolete tags are inside preprocessor blocks |
| 30.0 through 33.0 source-contract matrix | Passed | Option and BAS ordinal `3` retained through 32.x; Enum, AU-local member, migration tests, rename exception, and fresh-company tags activate only with `CLEANSCHEMA33` |
| `git -c core.whitespace=cr-at-eol diff $base --check` | Passed | Full PR whitespace against its merge base with origin/main |
| `Test-ObjectIDsInAddedALFilesAreInAllowedRange` | Passed after correcting the AU upgrade codeunit ID | Both added production AL files, using the CI-approved ranges; `104011` rejected and `11699` accepted |
| Session-local source invariant checker | Passed before documentation | Both cleanup variants, exact clean DACH field definition versus W1, AU ordinal isolation, country tag guards, conflict markers |
| AU `AS0083` pragma-balance source check | Passed after the scope correction | Disable/restore balance in both cleanup variants |
| AU upgrade-boundary source check | Passed after entry-point hardening | Module-context gate before tag/data access, all six temporary-only parameters, no physical table reopen or tag writes in the test seam, and unchanged non-`CLEANSCHEMA33` active source |
| Documentation integrity check | Passed | ASCII text, balanced code fences, no trailing whitespace or conflict markers |

The session-local checker was a source-text check, not an AL compiler or runtime test.

These results record earlier implementation checks and have not all been rerun after the current review fixes. The review fixes were source-reviewed and `git diff --check` passed; AL compilation and runtime validation remain outstanding.

Reusable source-check commands from the implementation:

```powershell
$base = git merge-base HEAD origin/main
$files = @(git diff $base --name-only)
Import-Module '.\build\scripts\Miapp\MicroSnapApp.psm1' -DisableNameChecking
Invoke-MiSnapApp -Files $files

Import-Module '.\build\scripts\TestPreprocessorSymbols.psm1' -Force
Import-Module '.\build\scripts\TestObsoleteTagPreprocessors.psm1' -Force
$issues = @()
foreach ($file in $files) {
    if ($file.EndsWith('.al')) {
        $issues += @(Test-PreprocessorSymbols -filePath $file -symbolConfigs @(
            @{stem='CLEAN'; lowerBound=26; upperBound=30},
            @{stem='CLEANSCHEMA'; lowerBound=23; upperBound=33}
        ))
        $issues += @(Test-ObsoleteTagPreprocessors -filePath $file)
    }
}
$issues = @($issues | Where-Object { $null -ne $_ })
if ($issues.Count) {
    $issues | Format-List
    throw 'Source preprocessor validation failed.'
}
git -c core.whitespace=cr-at-eol diff $base --check
```

### Not performed

- AL compilation or analyzer execution against actual country symbols.
- Application publication, schema synchronization, or container execution.
- Execution of the new or existing AL tests.
- Runtime upgrades from legacy databases or production data inspection.

No build, runtime, or financial/regulatory acceptance is claimed.

## 7. Remaining release and runtime gates

1. Link the approved work item for the 30.0 compatibility-stage check-in. Review the scheduled 33.0 cutover, AU ID/value allocation, and future compatibility exceptions.
2. Compile legacy and cutover variants for AT, DE, CH, and AU, including dependent apps and tests; verify unchanged W1 behavior.
3. Execute the focused regression tests and relevant existing BAS and Service Declaration suites.
4. Exercise real legacy-to-cutover upgrades, supported skipped-release paths, fresh companies, and repeated upgrades.
5. Verify collision rollback, absence of premature tags, application-absent DACH failures, all affected keys, rename cascades, Record Links, SystemIds, BLOBs, and attachment content.
6. Confirm actual application synchronization/upgrade ordering and installation readiness for the Service Declaration enumextension.
7. Inventory and adapt extension-owned numeric fields, serialized filters, configuration packages, integrations, and RecordId-backed references not covered by the built-in migration.
8. Measure locking, memory usage, and upgrade duration on representative large databases.
9. Agree a recovery procedure using consistent database/application backups. Merely switching off `CLEANSCHEMA33` or deleting an upgrade tag is not an implemented downgrade strategy.

## 8. References

- `src\Layers\W1\BaseApp\Finance\VAT\Reporting\VATReportConfiguration.Enum.al`
- `src\Apps\W1\ServiceDeclaration\app\src\MasterData\ServDeclVATRepConf.EnumExt.al`
- `build\projects.json`, Service Declaration app and test country lists.
- `build\projects\Apps AT\.AL-Go\settings.json`
- `build\projects\Apps DE\.AL-Go\settings.json`
- `build\projects\Apps CH\.AL-Go\settings.json`
- [AppSourceCop AS0070: preserve Option member names](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/analyzers/appsourcecop-as0070)
- [AppSourceCop AS0071: preserve Option member ordinal values](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/analyzers/appsourcecop-as0071)
- [AppSourceCop AS0083: deleting enum values](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/analyzers/appsourcecop-as0083)
- [AssignmentCompatibility property](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/properties/devenv-assignmentcompatibility-property)
