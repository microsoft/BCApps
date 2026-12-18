# Payables Agent: Purchase Invoices view and agent-avatar notification

Short design (small change). Date: 2026-12-18.

## Intent

Users of the Payables Agent cannot easily see which purchase invoices the agent created. Business Central can show this in two ways:

- A list view that filters to invoices that the agent created.
- The platform **By** column, which shows the agent's hexagon avatar. The user turns it on with **View layout options** > **Created/Modified by**.

AL cannot turn on the **By** column permanently. A notification tells users about the view and about the column.

## Goals

- Add a **Created by Payables Agent** view to the **Purchase Invoices** page (9308).
- Show a notification that promotes the view and the agent avatar. The notification tells the user the exact steps to turn on the avatar permanently.
- Let the user stop the notification with **Don't show again**. The user can turn it on again in **My Notifications**.
- Show the view and the notification only when the agent is active.

## Non-goals

- Do not turn on **Created/Modified by** automatically. AL has no API for this.
- Do not show the notification when the user selects the view. AL has no event for view selection.
- Do not change posted invoices, credit memos, or other pages.

## Anti-goals

- Users must not think that **Preview agent avatars** turns on the option permanently.
- The view and notification must not appear for tenants or users that cannot use the agent.

## Approaches considered

| Approach | Trade-off | Decision |
| --- | --- | --- |
| A. Detect the view through its sort order, then send the notification | No new field. Detection is not certain. The view cannot filter to agent invoices. | Rejected |
| B. Detect the view through a new agent field, then send the notification | The filter is correct. Detection is not certain. | Rejected |
| **C. Send the notification on page open; add the view separately** | Reliable. Not tied to view selection. | **Chosen by user** |

The view filter uses a FlowField. A stored Boolean field also works, but it needs code at creation time and an upgrade for existing invoices. A FlowField needs neither.

## Design

### Activation condition

Add `PA Agent Access`.`IsAgentActive()`. It uses the same checks as `CanShowAgentActions()`, which controls **New from PDF** in `PAPurchaseInvoiceList.PageExt.al`, with one difference:

- `CanShowAgentActions()` is also true when no agent exists and the user can create one, so the user can start the agent from **New from PDF**.
- `IsAgentActive()` is false when no agent exists. It is true only when the session is not an agent session, the agents feature and the Payables Agent capability are active, the stored agent exists, the agent is not disabled, and the current user can use the agent.

### FlowField on Purchase Header

Add a table extension on `Purchase Header` in the Payables Agent app:

- Field: `Created by Payables Agent`, Boolean, FlowField, not editable.
- `CalcFormula = exist("Payables Agent Setup" where("User Security Id" = field(SystemCreatedBy)))`.
- Tooltip: `Specifies whether the Payables Agent created the invoice.`
- The field does not add a column to the SQL table. Existing invoices need no upgrade.

`DataArchive.Table.al` and `RetentionPolicyLogEntry.Table.al` already use `field(SystemCreatedBy)` in a CalcFormula.

### View

In `PAPurchaseInvoiceList.PageExt.al` (page extension 3309 on page 9308):

```al
views
{
    addlast
    {
        view(PACreatedByAgent)
        {
            Caption = 'Created by Payables Agent';
            Filters = where("Created by Payables Agent" = const(true));
            Visible = IsAgentActive;
        }
    }
}
```

`PlanUserDetails.PageExt.al` uses the same `Visible = <variable>` pattern in a page-extension view. `IsAgentActive` is a global Boolean set from `PA Agent Access`.`IsAgentActive()` in `OnOpenPage`.

### Notification

Send the notification from `OnOpenPage` of the page extension when both conditions are true:

- `IsAgentActive` is true.
- The notification is enabled in **My Notifications**.

Use `NotificationScope::LocalScope` and a fixed notification GUID.

Message:

> Find invoices from the Payables Agent with the **Created by Payables Agent** view. To always show the agent avatar, choose **View layout options**, then select **Created/Modified by**.

Notifications do not render bold. The final label is plain text without `**`.

Actions:

- **Preview agent avatars**: calls `Hyperlink(GetUrl(ClientType::Web, CompanyName(), ObjectType::Page, Page::"Purchase Invoices") + '&layout=listuser')`. The page opens, probably in a new tab, with the **By** column shown. The user's saved setting does not change.
- **Don't show again**: disables the notification for the current user through `My Notifications`.

**My Notifications** entry:

- Name: `Payables Agent invoice view tip`
- Description: `Show a tip on the Purchase Invoices page about how to find invoices created by the Payables Agent.`
- Default: enabled. Register it with `MyNotifications.InsertDefault` in an `OnInitializingNotificationWithDefaultState` subscriber.

## Constraints and risks

- The view shows only invoices whose `SystemCreatedBy` is the agent user. Confirm during the build that the **New from PDF** flow and the e-document flow both create the Purchase Header in the agent session. If a person's session creates the header, the view does not show that invoice.
- If the agent is deleted and created again, the new agent user does not match invoices from the old agent user. This is accepted.
- `layout=listuser` is current Web Client behavior, not a documented AL API. Confirm during the build that it opens the page with the **By** column. The **By** column requires Desktop.
- A notification shows as one line. A long message is cut. Confirm during the build that the message fits.

## Left to the builder

- Object ID for the table extension, from the Payables Agent ID range.
- Notification GUID and the codeunit that holds the notification logic.
- Tests: the field is true for an invoice created by the agent user and false for other invoices; the notification is not sent when the agent is not active or when the user disabled it.
