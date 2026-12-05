# Delivery Reminders

Optional worldwide application for creating and issuing purchase delivery reminders.
Application ID: `afb77181-fe15-4f8d-b142-771be8cda4aa`.

## Allocation

The application uses object range **11800–11849**. The test application uses
**148850–148899**, within the required 130000–149999 test range.
Legacy DACH object and field IDs are unchanged.
The application and test application IDs are stable.

## Activation and lifecycle

- Outside AT, DE, and CH, installation initializes the company and enables the app.
- Before `CLEAN30`, DACH companies must opt in using the platform feature key
  **`DeliveryReminders`**. Localization is determined using the application family
  and, while retained, the presence of the legacy table metadata. The company
  information address is not used.
- Installation/upgrade checks the key's raw **All Users** setting. An already
  opted-in company runs its data update through Feature Management, which also
  completes that company's feature status. A disabled company is not migrated.
- Successful initialization refreshes the current company's experience/application
  areas. Feature Management refreshes them after its status becomes Complete, so
  RoleCenter visibility does not switch before activation is ready.
- Runtime readiness additionally requires the facade's completed feature state and
  the per-company tag **`MS-DeliveryReminders-Data-20261205`**. The DACH BaseApp
  bridge uses the same tag as a durable one-way write fence. Legacy data must never
  become writable again because of a stale feature cache or app uninstallation.
- With `CLEAN30`, replacement is mandatory: install/upgrade always migrates and
  initializes, without an additional version-31 runtime gate.
- Legacy schema reads are compiled only under `not CLEANSCHEMA33`. The legacy
  schema must remain available until all upgrading companies have migrated.

### Required platform configuration

`Feature Key` is a platform-provided virtual table. This repository does not
register new keys by inserting records or through `Feature Key Buffer` (which is
temporary). Platform feature configuration must provision:

| Property | Required value |
| --- | --- |
| ID | `DeliveryReminders` |
| Initial Enabled | `None` |
| Is One Way | `true` |
| Data Update Required | `true` |
| Localization rollout | AT, DE, CH |

The `Feature To Update` enum extension registers the AL implementation, **not the
platform key**. A missing key disables the DACH replacement; it is never treated
as implicitly enabled.

### Environment-update installation

The app remains available worldwide. Its project registration sets
`installOnEnvironmentUpdateCountries` to **AT, DE, and CH**, leaving the worldwide
`installOnEnvironmentUpdate` default `false`. The build metadata provider resolves
the country list into its existing `InstallOnEnvironmentUpdate` boolean for the
requested country; update installers consuming that metadata need no new field.
Other countries keep optional installation. Do not set the worldwide boolean to
`true` or restrict `supportedCountries` to DACH.

## Migration

The shared migration runs in a single transaction without commits. It first locks
the current global Company row, before checking eligibility or the completion tag.
Legacy writers acquire the same row before checking the durable migration tag.
It then locks and
copies the nine legacy tables by matching normal field IDs, retaining primary
keys and SystemIds. Platform-managed audit fields receive normal insertion audit
values. Existing destination records and non-default extension setup fields are
never overwritten on retry.

Report selections are copied to distinct new usage values; standard legacy report
IDs are translated and custom report IDs are retained. Customer/vendor custom
report selections, custom layout content, tenant layouts, and company/user layout
selections are copied without changing legacy configuration. BaseApp layout app IDs
are translated to this app only for the two replaced standard reports. Custom
layout copies use stable SystemId-derived codes. Missing report defaults and the
`DELREM` source code are initialized only when unset. The completion tag is written
last, including for companies without documents.

Custom reports and extensions compiled against the legacy table identities must
be adapted to the new app. Retaining a custom report selection does not make an
old-table report compatible with the new records.

Record Links/Notes are copied to the new table-specific RecordIds for all nine
tables. Links for other companies are excluded; current-company and company-neutral
links retain their company, note BLOB, URLs, author, timestamps, type, and notification
fields. New link SystemIds use the stable application GUID prefix plus the original
global Link ID, so retries neither duplicate links nor overwrite app-owned note
edits. The original links are retained. Legacy Record Link insert/modify/delete
subscribers take the same Company fence and reject changes once the tag exists.

Permissions included in user roles grant only this app's objects and data.
Elevated access to shared setup/reporting data is isolated in lifecycle codeunits.

## Validation

The app and tests are registered in the global build groups and all country/W1
AL-Go settings. `Delivery Reminders Lifecycle` covers activation, report/setup
migration, retry preservation, SystemId preservation, and failed initialization.
DACH source-table cases require a DACH source schema; activation tests require the
platform key above. Copied functional tests and `DR Test Library` compile under
`CLEAN30` and do not modify tenant-wide feature keys.

No AL build, publishing, or container tests were run during extraction.
