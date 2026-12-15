# Business Skills

Provides tenant-wide business skill authoring, lifecycle management, content history,
native pages, and SKILL.md, zip and XML import/export in
`System.AI.BusinessSkills`.

## Public entry points

| Object | Purpose |
|---|---|
| `Business Skill` | Stored SecretText content reads, owning-app content/metadata updates, lifecycle, and availability |
| `Business Skill Builder` | One-shot app-owned creation; captures the calling extension's App ID |
| `Business Skill Group` | Skill groups and group membership; captures the calling extension's App ID |
| `Business Skill Access` | Read, group-management, content-editing and global-state access-policy queries |

`Business Skill Impl.` owns lifecycle and content validation, encoding, and length
helpers. History capture, restoration, and version-deletion guards live in
`Business Skill Content History`. History is recorded and displayed only for manual
skills. Page deletion and the public `Delete` facade remove manual history in the same
transaction as the skill, then raise `OnAfterDeleteSkill`; raw
`Record.Delete/DeleteAll` calls bypass this cleanup and the events. Both implementations are internal;
consumers must not duplicate validation or history writes. Related objects are grouped
under `src/History`, `src/ImportExport` and `src/Groups`.
The platform `Business Skill` virtual table and `Business Skill Status` enum
remain in System; persistent skill storage is not an application table.
`Bus Skill Content Version` is the module's tenant-wide history table.

### Builder naming

Initialize the builder with `Initialize(SkillCode, Name, Content)`.
Use `SetName`, `SetDescription`, `SetContent`, `SetContentLocked`,
`SetContentVersion`, `SetActive` and `AddToGroup` before `Create`. `AddToGroup` takes the
code of an existing group and can be called more than once.
Creation defaults to inactive, app-owned with locked content, and version `v1.0`.
The internal `SetManual(true)` supports native authoring and approved friend apps;
it defaults to unlocked content and empty ownership. Explicitly locking manual
content fails. Content parameters use `SecretText`.

For new manual creation, pass a blank code; the platform generates the saved
code. App-owned creation uses a supplied code; the platform stamps the calling
app's manifest App ID. Duplicate owner/code pairs fail. `Create` returns the
numeric skill ID, not the skill code.
Clear the builder variable before initializing it for another skill.

The public builder is creation-only. Upsert helpers remain internal. The numeric
`CreateOrUpdate(0)` overload creates a new skill and returns its generated ID;
nonzero IDs must already exist and match the builder's identity.
Native page updates preserve the page's SystemId/SystemRowVersion baseline.
Do not replace a page update with a fresh-read upsert.

Use `Business Skill.SetNewContentAndUpdateVersion(SkillCode, Content, ContentVersion)`
for content-only updates owned by the calling app. Changed app-owned content
requires an explicit nonblank version different from the stored label;
version-only changes fail. Version labels are free text, not ordered versions.
Identical content and version are a no-op. The internal manual overload takes
numeric ID, content, expected SystemId and expected SystemRowVersion, and
automatically advances the content version when instructions change. Identical
manual content preserves revision and history. Content updates do not implicitly
activate a skill.

Use `Business Skill.UpdateMetadata(SkillCode, Name, Description)` to
maintain the calling app's existing skill, including inactive or content-locked
skills. It preserves identity, content, version, history, status and lock state;
identical metadata is a no-op. An empty description clears it. Missing or
foreign-owned codes fail, and active skills still require a nonblank name.
Normal TableData and management permissions apply. This is not a replacement
for revision-aware native page updates.

`Business Skill.GetContent` loads stored content and returns SecretText.
Internal `GetContentFromBuffer` reads already-loaded or unsaved content without
reloading it, including temporary search-result snapshots.
Read APIs do not grant additional table permissions.
`Activate` and `Deactivate` have no return value; errors propagate normally.

System Application and the standalone module grant `Business IQ`
(`b7e3a1d0-4f8c-4e2a-9c6b-1d3e5f7a9b0c`, publisher `Microsoft`)
internal access for manual API creation/update and buffered search-result reads.
AL friendship is app-wide, not restricted to these methods; consumers should use
these facade methods rather than implementation objects. It does not grant
TableData permissions or bypass native authorization. External tests use
`Library - Business Skill` rather than receiving additional friendship.

The builder terminology maps to the existing platform fields: Skill Code to
`Skill ID`, Name to `Title`, Content to `Skill Text`, Content Locked to
`Read-Only`, and Content Version to `Version`. Table-field renames and calculated
Manual are a separate change. The history table uses `Content` and `Content Version`,
retaining its field IDs and types; its numeric `Skill ID` remains the relationship key.
Native storage fields and the NST contract are unchanged.

## Skill groups

`Business Skill Group` (table) and `Business Skill Group Member` are tenant-wide tables.
A group has a code, name, description and owning app; membership links a group code to a
numeric skill ID, and a skill can be in several groups. Skills without membership belong to
the virtual General group, which has no rows. The code `GENERAL` is reserved for it:
creating a group, adding a skill to a group, and inserting or renaming a group row with that
code fail. Importing a skill into GENERAL (a `general` folder or the code in its metadata) imports
it without a group, so it stays in General.

The `Business Skill Group` codeunit provides `Create`, `Update`, `Rename`, `Delete`, `Exists`,
`AddSkill`, `RemoveSkill`, `HasSkill`, `GetGroups` and `GetSkills`.

Group codes use `A-Z`, `0-9`, hyphens and underscores, at most 20 characters (for example
`SALES-ORDER-AGENT` or `FIN_EU`). Creating or renaming a group with another code fails; import
converts other characters in folder and metadata names to hyphens. The group folder of an export is
the code in lower case. `Rename`
keeps the memberships and raises `OnAfterRenameSkillGroup(SkillGroup, OldGroupCode, CallerAppId)`
so extensions can move their own data keyed by the code.

- A group created by an app belongs to that app. While the app is installed, only that
  app can update or delete the group. Groups created on the pages or by import have no owner
  and need the permission to manage business skills.
- An app can add its own skills to any group and change the skills of its own groups. Other
  membership changes need the permission to manage business skills.
- Adding a skill twice or removing a skill that is not in the group does nothing.
- Deleting a group removes its membership. Deleting a skill through the module removes its
  membership, and copying a skill adds the copy to the groups of its source.

Page 4160 **Business Skills** lists the readable skills with their status and the names of
their readable groups (General for skills without a group), and opens page 4161
**Business Skill Card** to create and edit skills. The card shows the skill's groups in a
read-only multi-line **Groups** field. Its **Skill Groups** action opens
page 4166 **Business Skill Group List**, which lists the readable groups with a status
summary and offers **View All Skills** (back to page 4160), **General**, **New Group**,
group activation and export. As a lookup, page 4166 shows only the groups the user can manage.

Both lists are filled from temporary buffers (tables 4164 **Business Skill List Buffer** and
4165 **Bus. Skill Group List Buffer**) because the platform skill table cannot declare field
groups. Their tiles show Publisher, Name, status (for a group, with its skill count),
Description and Logo. The publisher is the owning app's publisher, or the creating user's
name for manual items. Logos are optional and set with the **Upload Logo** and **Remove Logo**
actions on the skill or group card (the logo is shown in the General tab), or through `Business Skill.SetLogo`/`RemoveLogo` and
`Business Skill Group.SetLogo`/`RemoveLogo`. Only the owning app can change the logo of an
app-owned item; manual items need edit (skill) or manage (group) access. Skill logos are
stored per tenant in table 4166 **Business Skill Logo** and deleted with the skill.

`Business Skill.OpenSkillAccess(UserSecurityId)` opens the skill access configuration for a
user or agent. It raises `OnOpenSkillAccess(UserSecurityId; var Handled)` so an extension
that stores per-user skill selections can show its own page; unhandled, it opens page 4160.

Opening a group opens page 4164 **Business Skill Group Card** in this order:
`General` (code, name, description and logo, all editable on the card), `Skills`
(page 4167 **Business Skill List Part**), then `Scopes`. Changing the code of an existing
group renames it. Extensions can add company/user scope controls to `Scopes` and configuration
actions under `ScopeActions` (caption **Scopes**). The group card uses a temporary
`Business Skill Group` record and writes through the group API. Its public `SetGroup(Code)`
opens an existing group; blank opens General without storing a group row. After a rename
the temporary record keeps its original key, so extensions must read the code through
`GetGroupCode()` instead of `Rec.Code`. Native app
ownership restricts definition edits, not the extension's scope controls.

The group card's skill part has the same actions as page 4160. Opening a skill
uses the existing skill card. **New** assigns the new skill to the current group.
**Add Existing Skill** shares an existing readable skill; **Remove from Group** only
deletes that membership. These membership actions are unavailable in virtual General.
Removing the last membership returns a skill to General without changing its status.

Activation is global, never membership-local. A shared skill prompts before changing
status, explaining that all groups are affected and that **Remove from Group** is the
group-only alternative. Cancel leaves the selection unchanged. The same confirmation
helper is used by the group list, skill part and skill card. Already-matching statuses
are skipped. Group status summarizes readable members: Active, Inactive, Partly active,
or No skills, with counts.

### Access-policy hooks

Codeunit 4172 **Business Skill Access** exposes `CanReadGroup(GroupCode)`,
`CanReadSkill(SkillId)`, `CanManageGroup(GroupCode)`, `CanEditSkill(SkillId)` and
`CanChangeSkillState(SkillId, HasGroupContext, GroupCode)`. Each has a synchronous
`OnCan...` event with identical inputs plus `var Allowed: Boolean`. Blank group code
means General; skill ID 0 in `CanEditSkill` means a new, unsaved card.
Subscribers restrict access with `Allowed := Allowed and <policy>`.
Read defaults to allowed; management additionally requires native management permission.
Content locks and installed-app ownership cannot be overridden by these queries.

Lists filter unreadable rows; the skill card, current-content facade, buffered facade,
exports and historical-content reads reject unreadable skills. Internal write-validation
and history-deduplication reads are separate, so an owning app can maintain its skills
without requiring user-facing read scope. Raw table access and privileged friend-app
implementation calls are not a security boundary.

The skill card preserves group context for state authorization. Content editing is queried
separately, allowing a subscriber to require management of **every** containing group,
while global activation from a group requires management of that group and actual
membership. The all-skills view has no group context. Existing `OnBeforeChangeSkill`
and `OnBeforeChangeSkillGroup` events remain the transactional write-veto points for
API calls as well as native pages. Scope storage and access-policy decisions belong
to the subscribing extension, not this module.

## Extension events

`Business Skill` publishes synchronous integration events. Without subscribers,
behavior is unchanged; subscriber errors propagate to the caller and roll back the
caller's transaction.

| Event | Timing |
|---|---|
| `OnBeforeChangeSkill(Skill: Record "Business Skill"; ChangeType: Enum "Business Skill Change Type"; CallerAppId: Guid)` | After module validation, before the write |
| `OnAfterCreateSkill(SkillId: BigInteger; CallerAppId: Guid)` | After normal creation, history and builder group assignments, before returning or committing; also used by copy. Imports use their final import hook instead |
| `OnAfterImportSkill(SkillId: BigInteger; SkillSystemId: Guid; Metadata: JsonObject; Groups: JsonArray)` | After each imported or updated skill is written, before that file's import commits |
| `OnExportSkillMetadata(SkillId: BigInteger; SkillSystemId: Guid; var Metadata: JsonObject)` | Per exported skill, while writing SKILL.md front matter or XML |
| `OnAfterDeleteSkill(SkillId: BigInteger; SkillSystemId: Guid)` | After the skill, its manual history and its group membership are deleted, in the same transaction |

`Business Skill Group` publishes:

| Event | Timing |
|---|---|
| `OnBeforeChangeSkillGroup(SkillGroup: Record "Business Skill Group"; SkillId: BigInteger; ChangeType: Enum "Bus. Skill Group Change Type"; CallerAppId: Guid)` | After module validation, before the write |
| `OnAfterChangeSkillGroup(SkillGroup: Record "Business Skill Group"; SkillId: BigInteger; ChangeType: Enum "Bus. Skill Group Change Type"; CallerAppId: Guid)` | After the write, in the same transaction |

Group change types are `Create`, `Update`, `Delete`, `Add Skill` and `Remove Skill`.
`SkillId` is 0 for changes to the group itself. For `Create` and `Update` the record carries
the new values. Copying a skill raises `Add Skill` for the copy. Membership removed because a
group or skill is deleted raises no membership events.

`OnBeforeChangeSkill` change types:

- `Create` and `Import`: raised by the builder before insert. The record carries the
  pending values and has no skill ID yet. Import is reported for XML and Markdown files.
  A Markdown file that updates an existing skill raises `Update` or `Update Content`.
- `Copy`: raised with the stored source skill before its content is read. The copy then
  raises `Create` for the new target.
- `Update` and `Update Content`: raised for every modification through the module,
  including native pages, metadata and content updates, history restore and builder
  updates. `Update Content` is used when the instructions change. No-op updates raise nothing.
- `Activate`, `Deactivate` and `Delete`: raised with the stored skill before the write.

`CallerAppId` is the App ID that called the public facade or builder entry point. Native
pages, copy targets, imports and other internal paths report the Business Skills module's
own App ID.

`OnAfterImportSkill` receives the complete parsed YAML front matter of a Markdown file,
or the JSON object in the optional XML `Metadata` element. Metadata contributed through
`OnExportSkillMetadata` is written to that element; omit it when no metadata is added.
The keys `name`, `description`, `version`, `content` and `metadata` are reserved for the core fields.

`Groups` elements have the shape `{"code", "name", "description", "manifest"}`, where
`manifest` is the full `.claude-plugin/plugin.json` object of the group folder or `{}`.
An empty array means the General (root) group. On import it lists every group folder the
skill was found in, unless the skill's front matter lists its groups (see below). Before
the event, import creates missing groups (code upper-cased, at most 20 characters) and adds
the skill to each group; the codes in `Groups` are those normalized codes. Export writes each
skill into the folder of every group it belongs to, and skills without groups at the root.

Groups in SKILL.md front matter always win over folders. They are read from
`metadata.businesscentral.groups` (a YAML list or a comma-separated string) or the flat
key `metadata."businesscentral.groups"` (a comma-separated string). When present, the
codes (trimmed, de-duplicated case-insensitively) fully replace the folder groups for that
skill, and an empty value means General. A code that matches the group code of a
`plugin.json` in the same zip takes its name, description and manifest; otherwise the
group is `{"code": <code>, "name": <code>, "description": "", "manifest": {}}`. Export
writes the skill's group codes as `businesscentral.groups: "A,B"` under
`metadata` (omitted for General only), so groups survive files being moved.

Direct table writes, history-version deletion and reads do not raise these events.

## Behavior and boundaries

- Active skills are available in every company. Literal discovery, exact
  identity lookup, `IBusinessSkillDiscovery`, and semantic search remain in
  NAV BusinessIQ (`Microsoft.BusinessSkill`), not this module.
- The platform generates manual Skill IDs and stamps app-owned identities.
  Identity, ownership, and normal TableData checks are unchanged. Inherent
  Execute does not grant TableData access to the virtual table.
- Public deletion captures the calling app before delegating. Installed owners
  may delete only their own inactive skills; manual and orphaned deletion requires
  the existing management permission. Active-skill deletion reports an error with
  an **Open skill** action; it does not automatically deactivate the skill.
  Both native pages reuse the same deletion operation as the facade, including
  manual-history cleanup and rollback if cleanup fails. Raw table deletes remain
  outside that cleanup contract.
- Programmatic creation and updates do not record history. Existing programmatic
  history is neither migrated nor purged, but cannot be opened through the history
  page or restored. Copying app-owned content and downloading current content read
  the stored skill BLOB rather than depending on history. Manual copy/import/restore
  retain their version-history behavior.
- Atomic mutation entry points use `CommitBehavior::Ignore`: nested explicit commits
  are suppressed, not performed. A stricter caller `Error` scope still applies.
  Implicit `Codeunit.Run` commits are not covered by this attribute.
- Content uses the existing UTF-8 normalization and version rules. The platform
  authorizes app-owned content/version and lock changes; AL does not reject them
  solely because Read-Only is set. Owner updates while locked and explicit owner
  unlocking require the corresponding platform update. Content updates preserve
  the lock unless explicitly changed. Internal manual updates preserve expected
  SystemId and SystemRowVersion checks.
- Import accepts `.md`, `.zip` and `.xml` files. SKILL.md files follow the Agent Skills
  specification: YAML front matter is required, `name` is 1-64 characters of `a-z`, `0-9`
  and single inner hyphens, and `description` is 1-1024 characters. The body supplies
  the instructions and front matter `metadata.version` the version. Invalid files fail.
- Zip files use the plugin layout: `<group>/.claude-plugin/plugin.json` (optional) and
  `<group>/skills/<skill>/SKILL.md`; skill folders at the zip root, or under a top-level
  `skills/` folder without `plugin.json`, belong to General. Flat `<skill>.md` files with
  skill front matter are imported from anywhere in the zip (for example
  `<group>/skills/<skill>.md`, `<group>/<skill>.md` or `<skill>.md`) with the warning
  "Non-standard layout: expected <name>/SKILL.md". A name that differs from its folder or
  file name and a lowercase `skill.md` are imported with a warning. Markdown files without
  skill front matter and Markdown resources inside a SKILL.md folder are proposed as Skip
  (overridable); front matter that is present but invalid fails the file. Other files are
  listed as not imported; OS metadata is ignored.
- Before importing, a review page lists every file with its proposed group, action and
  reason. Groups from front matter are shown with the reason "From skill metadata
  (overrides folder)"; if they differ from the zip folder, a warning is shown and the
  file is still imported. A title matching an existing skill is proposed as Skip; the user can choose
  Update Existing (manual skills only) or Import as a new skill, and can combine the same
  skill found in several groups into one skill. After import the page shows each file's
  result. Each file is imported and committed separately, so one failing file, including
  a subscriber error, is reported while the others continue; the import cannot run
  inside an outer transaction. New skills are created as inactive manual skills.
- Export covers every skill the user can read, including app-owned skills and groups
  (for example the Sales Order Agent group); read access is checked per skill and only
  readable groups are written. The groups list, the group card, the skills view and the
  skill card export through page 4168 **Business Skill Export** (a standard dialog with a
  **Format** drop-down). Zip formats use the same plugin layout, with one
  `plugin.json` per group and a skill copied into each of its groups; group folders are the group code in
  lower case and skill folder names are the kebab-cased title, with a numeric suffix on clashes. The formats are
  standard folders (`<name>/SKILL.md`, the default), flat files (`skills/<name>.md` at the
  root for General and `<group>/skills/<name>.md` for groups), which import back the same
  way, and XML (see below). A group logo is written to the zip as `<group>/logo.<ext>` and
  referenced from `plugin.json` as `metadata.businesscentral.logo`. A skill logo is written next
  to the skill as `<name>/logo.<ext>` (standard folders) or `<name>.logo.<ext>` (flat files) and
  referenced from the front matter as `businesscentral.logo`, relative to the skill file. Import
  reads both back, and the logo files are not listed as files to import. Version, active state and group codes (`businesscentral.groups`) are
  written as strings under front matter `metadata`; app-owned skills also carry
  `businesscentral.appId` and `businesscentral.skillCode`. The card exports one SKILL.md.
  Importing a file exported from an app-owned skill that still exists proposes Skip;
  the user can choose Import to create a separate manual skill, but cannot update the
  app-owned skill. Imports never create app-owned skills.
  Titles do not round-trip losslessly. A skill whose description exceeds 1024
  characters fails the SKILL.md or zip export with an error naming it, before any file
  is produced.
- XML export writes every exported group (`Groups/Group`: code, name, description and
  base64 logo) followed by the skills, each with its readable group codes (`GroupCodes`,
  comma-separated) and base64 logo. XML import creates missing groups, adds each skill to
  its groups and restores logos; a logo is not replaced on an existing group.
- XML import creates new inactive manual identities atomically; XML inside a zip is not
  supported.
  The instruction element is `Content`. The retired `SkillText` element is rejected;
  this is an intentional breaking change to the unreleased format, with no alias.
  Platform NAVDATA omission does not sanitize history or establish BACPAC/SaaS
  export behavior. No history-data migration is provided for this unreleased move.

BusinessIQ retains discovery/search, its HTTP API pages and NST-facing `Business Skill Agent API`
(40224), calling the facades and the internal methods described above. Its NST JSON contract and app identity do
not change. BusinessIQ's HTTP/discovery content property is now `content`, not
`skillText`; its `skillContent` navigation property remains unchanged.
System Application does not depend on BusinessIQ or Base Application.
History sensitivity classification lives in the existing Base Application
classification routine.

Content and discovery JSON use SecretText, with narrow non-debuggable stream,
comparison, validation, and UI/API serialization boundaries. This is debugger
protection, not storage encryption or permission elevation. Generated XMLport
BigText storage still needs a protection solution. The NST-facing content method
retains a protected Text return until the platform supports a secret-aware CLR
invocation result; end-to-end SecretText support is therefore not complete.

## Build and tests

The standalone module does not subscribe to a platform deletion event. Page/facade
manual-history cleanup needs no additional System-symbol friendship. Cleanup for
raw table deletion is not provided.

Compile aggregate System Application, then the independent `Business Skills Test
Library` under `src/Tools/Test Framework/Test Libraries/LibraryBusinessSkill`,
then the core and aggregate tests. Both the library and core test app depend on
aggregate System Application; the standalone product module is compiled
separately, not installed alongside the aggregate.

The fixture library is registered in build projects/groups and country settings.
Its Financials membership includes it in the SaaS extension manifest with
Sandbox-only availability, following Application Test Library. NAV's explicit
BCApps test-build order includes it before the test aggregates. It is not bundled
inside System Application Test Library. The library remains Cloud-targeted;
it uses the internal, record-free `Business Skill Test Impl.` through System
Application's `internalsVisibleTo` entry. The helper retains the fixture's indirect
table permissions and reuses the builders and lifecycle implementation. The
platform skill table remains OnPrem-scoped; no public destructive API is added.

Core and builder tests are 130050-130051; native UI scenarios are isolated in
130052; extension events are covered in 130053. All four are integration test codeunits; the shared fixture is 130055.
Discovery/search tests are BusinessIQ codeunit 140282. Cross-app ownership uses
the separately packaged test library. Runtime tests require current packages
on an explicitly approved test environment: fixture cleanup deletes skills and
history, and HTTP fixtures can commit changes. Compilation alone does not qualify
runtime behavior.

The independent fixture's revision-aware `SetNewContentAndUpdateVersion` updates
manual content through the internal facade, retaining expected identity/revision
checks, automatic version increments, and identical-content no-ops.
Its `DeleteAll` clears skills and history. `InactivateSkill`
and `InactivateAll` use the shared lifecycle implementation and preserve content and history;
the latter skips skills that are already inactive. None of these helpers commits.
