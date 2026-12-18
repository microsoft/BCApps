# Payables Agent Purchase Invoices View and Avatar Tip Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a **Created by Payables Agent** view and a dismissible tip notification to the **Purchase Invoices** page. Both appear only when the Payables Agent is active.

**Architecture:** A FlowField on `Purchase Header` marks invoices whose `SystemCreatedBy` is the stored agent user. The page extension declares the view and binds `Visible` to a new `PA Agent Access`.`IsAgentActive()` check. A new codeunit holds the notification: its message, the two actions, and the **My Notifications** registration. The page extension calls it from `OnOpenPage`.

**Tech Stack:** AL (Business Central runtime 30.0); Payables Agent app (`App\BCApps\src\Apps\W1\PayablesAgent\app`); Payables Agent Unit Tests app (`...\PayablesAgent\test`).

**Spec:** `App\BCApps\docs\superpowers\specs\2026-12-18-pa-purchase-invoices-view-notification-design.md`

## Global Constraints

- Code, this plan, and the spec live in the BCApps submodule (`C:\depot\Agents\App\BCApps`) on branch `features/659523-PurchInvListWithPAView`. Commit there with `git -C C:\depot\Agents\App\BCApps ...`.
- Namespace `Microsoft.Agent.PayablesAgent` (app) and `System.Test.Agents.PayablesAgent` (tests). Every new codeunit is `Access = Internal; InherentEntitlements = X; InherentPermissions = X;`.
- Object IDs: tableextension **3310**, codeunit **3337**, field **3303**, test codeunit **133736**. All are free in the app or test ID ranges.
- Notification GUID: `961d8152-2fa3-4c77-a110-35a919440325`.
- The exact copy below is fixed by the spec. Change no word of it:
  - View caption: `Created by Payables Agent`
  - Field caption: `Created by Payables Agent`. Tooltip: `Specifies whether the Payables Agent created the invoice.`
  - Notification message: `Find invoices from the Payables Agent with the Created by Payables Agent view. To always show the agent avatar, choose View layout options, then select Created/Modified by.`
  - Action captions: `Preview agent avatars`, `Don't show again`
  - My Notifications name: `Payables Agent invoice view tip`. Description: `Show a tip on the Purchase Invoices page about how to find invoices created by the Payables Agent.`
- Labels containing "Payables Agent" get `Comment = 'Payables Agent is a term, and should not be translated.'`, following the app's existing labels. The notification message also notes that **View layout options** and **Created/Modified by** are Web Client UI names, so translators use the client's translations.
- Build, publish, and run tests with the **bc-al-mcp** skill (`al_build`, `al_publish`, `al_run_tests`) against the app and test projects above. If the build regenerates `Translations\*.g.xlf`, commit it with the task.

## Review Focus

1. **The agent capability is active, but no agent exists yet:** a reasonable person expects no view and no notification. `CanShowAgentActions()` returns true in this case, so `IsAgentActive()` must not reuse it as-is. Test in Task 2.
2. **The user never opened My Notifications and then clicks "Don't show again":** the tip must stop. No `My Notifications` row exists yet, so the action must insert a disabled row. Test in Task 3.
3. **No setup record (agent never configured):** every invoice must show `Created by Payables Agent = false`. An empty setup must not match anything. Test in Task 1.
4. **The page is opened inside the agent's own session:** the agent must never receive the tip. `IsAgentActive()` keeps the agent-session gate from `CanShowAgentActions()`. A unit test cannot open an agent session, so the reviewer checks that the gate is present.
5. **The user opens Purchase Invoices again after dismissing the tip:** no notification. Test in Task 3 (`ShouldShow` after `DisableNotification`).

---

### Task 1: "Created by Payables Agent" FlowField

**Files:**
- Create: `App\BCApps\src\Apps\W1\PayablesAgent\app\Flows\Intake\PAPurchaseHeader.TableExt.al`
- Create: `App\BCApps\src\Apps\W1\PayablesAgent\test\src\PAInvoiceViewTipTests.Codeunit.al`

**Interfaces:**
- Produces: `tableextension 3310 "PA Purchase Header" extends "Purchase Header"` with `field(3303; "Created by Payables Agent"; Boolean)`, a FlowField with `Editable = false`. Task 4's view filters on it.
- Produces: `codeunit 133736 "PA Invoice View Tip Tests"` (`Subtype = Test; TestType = UnitTest; TestPermissions = Disabled; Access = Internal;`). Tasks 2 and 3 add tests to it.

- [ ] **Step 1: Write the failing tests**

In `PAInvoiceViewTipTests.Codeunit.al`, add a local helper `CreateInvoice(var PurchaseHeader: Record "Purchase Header")`. It inserts a Purchase Header with `"Document Type"::Invoice` and a unique `"No."`, without a library. It is created by the test user, so `SystemCreatedBy = UserSecurityId()`. Add a local helper `SetStoredAgentUser(UserSecurityId: Guid)`. It deletes all `"Payables Agent Setup"` rows and inserts one row with `"User Security Id" := UserSecurityId`.

```al
[Test]
procedure CreatedByPayablesAgentIsTrueWhenCreatorIsAgentUser()
// GIVEN SetStoredAgentUser(UserSecurityId()); CreateInvoice(PurchaseHeader)
// WHEN PurchaseHeader.CalcFields("Created by Payables Agent")
// THEN Assert.IsTrue(PurchaseHeader."Created by Payables Agent", 'Invoice created by the agent user must be flagged')

[Test]
procedure CreatedByPayablesAgentIsFalseWhenCreatorIsOtherUser()
// GIVEN SetStoredAgentUser(CreateGuid()); CreateInvoice(PurchaseHeader)
// THEN Assert.IsFalse(... , 'Invoice created by another user must not be flagged')

[Test]
procedure CreatedByPayablesAgentIsFalseWhenNoSetup()
// GIVEN PayablesAgentSetup.DeleteAll(); CreateInvoice(PurchaseHeader)
// THEN Assert.IsFalse(... , 'Without a stored agent no invoice is flagged')
```

- [ ] **Step 2: Build the test app and verify it fails**

Run `al_build` on the test project.
Expected: compile error `'Created by Payables Agent' does not exist` (or similar).

- [ ] **Step 3: Create the table extension**

Field 3303 `"Created by Payables Agent"`: `FieldClass = FlowField`, `Editable = false`, with the caption and tooltip from Global Constraints.
`CalcFormula = exist("Payables Agent Setup" where("User Security Id" = field(SystemCreatedBy)));`

- [ ] **Step 4: Build, publish, run, and verify the tests pass**

Build and publish the app, then the test app. Run `al_run_tests` for codeunit 133736.
Expected: 3 tests pass.

- [ ] **Step 5: Commit**

```powershell
git -C C:\depot\Agents\App\BCApps add src/Apps/W1/PayablesAgent/app/Flows/Intake/PAPurchaseHeader.TableExt.al src/Apps/W1/PayablesAgent/test/src/PAInvoiceViewTipTests.Codeunit.al
git -C C:\depot\Agents\App\BCApps commit -m "Add Created by Payables Agent FlowField on Purchase Header"
```

---

### Task 2: `IsAgentActive()` check

**Files:**
- Modify: `App\BCApps\src\Apps\W1\PayablesAgent\app\Shared\Security\PAAgentAccess.Codeunit.al` (next to `CanShowAgentActions`, about line 63)
- Test: `App\BCApps\src\Apps\W1\PayablesAgent\test\src\PAInvoiceViewTipTests.Codeunit.al`

**Interfaces:**
- Produces: `internal procedure IsAgentActive(): Boolean` in `codeunit 3350 "PA Agent Access"`. Task 4 calls it.

- [ ] **Step 1: Write the failing test**

```al
[Test]
procedure IsAgentActiveIsFalseWhenNoAgentStored()
// GIVEN PayablesAgentSetup.DeleteAll()
// THEN Assert.IsFalse(PAAgentAccess.IsAgentActive(), 'No stored agent means the agent is not active')
```

- [ ] **Step 2: Build the test app and verify it fails**

Expected: compile error `'IsAgentActive' is not found`.

- [ ] **Step 3: Implement `IsAgentActive(): Boolean`**

Use the same gates and order as `CanShowAgentActions()`, with one change: when `PASetup.TryGetStoredAgent(Agent)` fails, exit `false` instead of `AllowCreateNewAgent()`. To avoid duplication, extract the shared gates (agent session, agents feature, capability) into a local procedure that both procedures call. `CanShowAgentActions()` must behave exactly as before.

- [ ] **Step 4: Build, publish, run codeunit 133736, and verify all tests pass**

Expected: 4 tests pass.

- [ ] **Step 5: Commit**

```powershell
git -C C:\depot\Agents\App\BCApps add src/Apps/W1/PayablesAgent/app/Shared/Security/PAAgentAccess.Codeunit.al src/Apps/W1/PayablesAgent/test/src/PAInvoiceViewTipTests.Codeunit.al
git -C C:\depot\Agents\App\BCApps commit -m "Add PA Agent Access IsAgentActive check"
```

---

### Task 3: Tip notification codeunit

**Files:**
- Create: `App\BCApps\src\Apps\W1\PayablesAgent\app\Flows\Intake\PAInvoiceViewTip.Codeunit.al`
- Test: `App\BCApps\src\Apps\W1\PayablesAgent\test\src\PAInvoiceViewTipTests.Codeunit.al`

**Interfaces:**
- Produces in `codeunit 3337 "PA Invoice View Tip"`:
  - `internal procedure GetNotificationId(): Guid` returns the GUID from Global Constraints.
  - `internal procedure ShouldShow(IsAgentActive: Boolean): Boolean` returns `IsAgentActive and MyNotifications.IsEnabled(GetNotificationId())`.
  - `internal procedure SendIfNeeded(IsAgentActive: Boolean)`: if `ShouldShow`, it builds the notification (Id, Message, `Scope = LocalScope`) with the two actions and calls `Send()`. Task 4 calls it.
  - `internal procedure PreviewAgentAvatars(TipNotification: Notification)`: `Hyperlink(GetUrl(ClientType::Web, CompanyName(), ObjectType::Page, Page::"Purchase Invoices") + '&layout=listuser')`.
  - `internal procedure DisableNotification(TipNotification: Notification)`: if the `My Notifications` row exists, `Disable`; otherwise `InsertDefault(..., false)`. Follow `SOAAwarenessNotifications.Codeunit.al`.
  - A `[EventSubscriber(ObjectType::Page, Page::"My Notifications", OnInitializingNotificationWithDefaultState, '', false, false)]` subscriber that calls `InsertDefault(GetNotificationId(), name, description, true)`.

- [ ] **Step 1: Write the failing tests**

Each test starts by deleting the current user's `My Notifications` row for `GetNotificationId()`.

```al
[Test]
procedure TipIsHiddenWhenAgentInactive()
// THEN Assert.IsFalse(PAInvoiceViewTip.ShouldShow(false), ...)

[Test]
procedure TipIsShownWhenAgentActiveAndNotDismissed()
// THEN Assert.IsTrue(PAInvoiceViewTip.ShouldShow(true), ...)

[Test]
procedure DontShowAgainHidesTipWithoutMyNotificationsRow()
// GIVEN no My Notifications row
// WHEN PAInvoiceViewTip.DisableNotification(TipNotification)
// THEN Assert.IsFalse(PAInvoiceViewTip.ShouldShow(true), ...); Assert.IsFalse(MyNotifications.IsEnabled(PAInvoiceViewTip.GetNotificationId()), ...)

[Test]
procedure DontShowAgainHidesTipWithEnabledMyNotificationsRow()
// GIVEN MyNotifications.InsertDefault(PAInvoiceViewTip.GetNotificationId(), '', '', true)
// WHEN DisableNotification(TipNotification)
// THEN Assert.IsFalse(PAInvoiceViewTip.ShouldShow(true), ...)

[Test]
[HandlerFunctions('TipSentHandler')]
procedure SendIfNeededSendsTipWithExactMessage()
// WHEN PAInvoiceViewTip.SendIfNeeded(true)
// THEN handler ran (LibraryVariableStorage.DequeueBoolean() = true); LibraryVariableStorage.AssertEmpty()

[SendNotificationHandler]
procedure TipSentHandler(var Notification: Notification): Boolean
// Assert.AreEqual(PAInvoiceViewTip.GetNotificationId(), Notification.Id, ...)
// Assert.AreEqual('Find invoices from the Payables Agent with the Created by Payables Agent view. To always show the agent avatar, choose View layout options, then select Created/Modified by.', Notification.Message, ...)
// LibraryVariableStorage.Enqueue(true)
```

- [ ] **Step 2: Build the test app and verify it fails**

Expected: compile error `Codeunit 'PA Invoice View Tip' is missing`.

- [ ] **Step 3: Implement codeunit 3337 per the Interfaces block**

Labels must use the exact copy from Global Constraints. Name the action labels `PreviewAgentAvatarsLbl` and `DontShowAgainLbl`. Wrap the My Notifications name in `CopyStr(..., 1, 128)`, as in the Sales Order Agent.

- [ ] **Step 4: Build, publish, run codeunit 133736, and verify all tests pass**

Expected: 9 tests pass.

- [ ] **Step 5: Commit**

```powershell
git -C C:\depot\Agents\App\BCApps add src/Apps/W1/PayablesAgent/app/Flows/Intake/PAInvoiceViewTip.Codeunit.al src/Apps/W1/PayablesAgent/test/src/PAInvoiceViewTipTests.Codeunit.al
git -C C:\depot\Agents\App\BCApps commit -m "Add Payables Agent invoice view tip notification"
```

---

### Task 4: Wire the view and the notification into Purchase Invoices

**Files:**
- Modify: `App\BCApps\src\Apps\W1\PayablesAgent\app\Flows\Intake\PAPurchaseInvoiceList.PageExt.al`

**Interfaces:**
- Consumes: `PA Agent Access`.`IsAgentActive(): Boolean` (Task 2), `PA Invoice View Tip`.`SendIfNeeded(IsAgentActive: Boolean)` (Task 3), and the field `"Created by Payables Agent"` (Task 1).

- [ ] **Step 1: Add the view and the open-page logic**

- Add the global `IsAgentActive: Boolean`.
- In `OnOpenPage`, after the existing line, set `IsAgentActive := PAAgentAccess.IsAgentActive();`, then call `PAInvoiceViewTip.SendIfNeeded(IsAgentActive)`.
- After `actions`, add `views { addlast { view(PACreatedByAgent) { ... } } }` with the caption from Global Constraints, `Filters = where("Created by Payables Agent" = const(true));` and `Visible = IsAgentActive;`.
- Leave `IsAgentActionVisible` and "New from PDF" unchanged.

- [ ] **Step 2: Build and publish the app; verify no errors or warnings**

Run `al_build` and then `al_publish` on the app project.
Expected: build succeeds with no new diagnostics.
If the compiler rejects a variable in a view's `Visible` property, stop and report it. `PlanUserDetails.PageExt.al` shows that it should compile.

- [ ] **Step 3: Run the unit tests again**

Run `al_run_tests` for codeunit 133736.
Expected: 9 tests pass.

- [ ] **Step 4: Manual check in the local Web Client (Desktop)**

Record the result of each check in the task report.
- With an active Payables Agent, open **Purchase Invoices**:
  - The notification shows the exact message, the message isn't cut off, and both actions are present.
  - The filter pane lists **Created by Payables Agent**.
- Choose **Preview agent avatars**:
  - Record whether a new tab opens.
  - Confirm the list shows the **By** column.
  - Confirm that **View layout options** > **Created/Modified by** stays unchanged in the original tab.
- Choose **Don't show again**, then reopen the page: no notification appears. In **My Notifications**, `Payables Agent invoice view tip` is listed and turned off. Turn it back on, then reopen the page: the notification appears again.
- Process one invoice through **New from PDF** and one through the e-document intake (or use existing ones). Both must appear in the view. If one is missing, check its `SystemCreatedBy`, report which flow creates the header under a non-agent user, and stop.
- Disable the agent, then reopen the page: no view and no notification.

- [ ] **Step 5: Commit**

```powershell
git -C C:\depot\Agents\App\BCApps add src/Apps/W1/PayablesAgent/app/Flows/Intake/PAPurchaseInvoiceList.PageExt.al
git -C C:\depot\Agents\App\BCApps commit -m "Show Created by Payables Agent view and avatar tip on Purchase Invoices"
```
