# AI SDK

## Consumption reporting

`Copilot Quota.LogEntraUserAIConsumption` forwards V2 usage to the platform with the
calling app's ID and the capability's enum name as the resource name. Reuse the
consumption GUID on retries. A normal return confirms handoff, not persistence
or billing. Select the pipeline with `IsV2ConsumptionActive` before reporting;
the recorder doesn't fall back to V1.

`CanConsume(Guid)` evaluates quota for an explicit Entra principal using the
same evaluator as session quota. V2 is authoritative while active; otherwise,
the existing V1 fallback and `CLEAN30` behavior apply.

## Troubleshooting sessions

The **Troubleshooting Sessions** list and card show saved troubleshooting reports from the platform's read-only virtual table. The list shows the newest reports first. Both pages show the owner name if the viewer can read the user record. The list loads readable names together on first use rather than looking up each session owner separately. The card shows the conversation in order as plain text, with **Sources used** under each answer that has references and any saved report limitations at the end. Session Trail events show local capture times, and app guidance shows the app name and publisher when the app can be found, otherwise the app ID. Help URLs and diagnostic IDs appear when saved. The card keeps readable messages if part of the history cannot be displayed. Choose **Download report JSON** to inspect the original report.

The list defaults to `InProgress` or `AwaitingUser`. The platform currently saves reports only as `Concluded`, so choose **Show all sessions** to see them. `Concluded` means the AI returned an answer, not that the user closed the case.

Both pages have inherent execute access and are read-only. No app permission set is required to open the pages. The virtual table enforces owner and company access, including the separate permission for seeing other users' reports. The pages do not grant that permission or access to the User table.