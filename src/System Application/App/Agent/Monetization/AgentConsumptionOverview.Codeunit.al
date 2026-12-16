// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Agents;

using System.Agents.Troubleshooting;
using System.AI;
using System.Environment.Consumption;

codeunit 4333 "Agent Consumption Overview"
{
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "AI Consumption Log Entry" = r;

    /// <summary>
    /// Gets the total Copilot credits consumed by the agent task.
    /// </summary>
    /// <remarks>
    /// When the new AI consumption model is active for the tenant, credits are read only from retained consumption summaries, not legacy consumption.
    /// AI credits are calculated after the consumption is reported, so the value for a task that ran in the last few minutes can still increase.
    /// Totals can decrease as consumption history expires; they are not lifetime totals.
    /// Task totals are tenant-wide and independent of the current user's agent access.
    /// V2 totals return zero when the caller cannot read AI Consumption Log Entry. Otherwise, a nonzero task ID must exist.
    /// </remarks>
    /// <param name="TaskId">The ID of the agent task to get consumed credits for.</param>
    /// <returns>The total Copilot credits consumed by the agent task.</returns>
    procedure GetCopilotCreditsConsumed(TaskId: BigInteger): Decimal
    var
        AIConsumptionLogEntry: Record "AI Consumption Log Entry";
        AgentUtilities: Codeunit "Agent Utilities";
        CopilotQuota: Codeunit "Copilot Quota";
    begin
        if TaskId = 0 then
            exit(0);

        if CopilotQuota.IsV2ConsumptionActive() then
            if not AIConsumptionLogEntry.ReadPermission() then
                exit(0);

        exit(AgentUtilities.GetConsumedCopilotCredits(TaskId));
    end;

    /// <summary>
    /// Opens the agent consumption overview page for the specified agent.
    /// </summary>
    /// <param name="AgentUserSecurityId">The agent user security ID.</param>
    procedure OpenAgentConsumptionOverview(AgentUserSecurityId: Guid)
    var
        AgentTaskConsumption: Record "Agent Task Consumption";
        CopilotQuota: Codeunit "Copilot Quota";
    begin
        AgentTaskConsumption.SetRange("Agent User Security ID", AgentUserSecurityId);
        if CopilotQuota.IsV2ConsumptionActive() then begin
            RunAgentAIConsumption(AgentTaskConsumption);
            exit;
        end;

        Page.Run(Page::"Agent Consumption Overview", AgentTaskConsumption);
    end;

    /// <summary>
    /// Opens the agent consumption overview page for the specified agent task.
    /// </summary>
    /// <param name="TaskId">The ID of the agent task.</param>
    procedure OpenAgentTaskConsumptionOverview(TaskId: BigInteger)
    var
        AgentTaskConsumption: Record "Agent Task Consumption";
        CopilotQuota: Codeunit "Copilot Quota";
    begin
        AgentTaskConsumption.SetRange("Task ID", TaskId);
        if CopilotQuota.IsV2ConsumptionActive() then begin
            RunAgentAIConsumption(AgentTaskConsumption);
            exit;
        end;

        Page.Run(Page::"Agent Consumption Overview", AgentTaskConsumption);
    end;

    /// <summary>
    /// Opens the agent consumption overview page for the agent tasks matching the specified filter.
    /// </summary>
    /// <param name="TaskIDFilter">The filter for the agent task IDs.</param>
    procedure OpenAgentTaskConsumptionOverview(TaskIDFilter: Text)
    var
        AgentTaskConsumption: Record "Agent Task Consumption";
        CopilotQuota: Codeunit "Copilot Quota";
        AgentConsumptionOverview: Page "Agent Consumption Overview";
    begin
        AgentTaskConsumption.SetFilter("Task ID", TaskIDFilter);
        if CopilotQuota.IsV2ConsumptionActive() then begin
            RunAgentAIConsumption(AgentTaskConsumption);
            exit;
        end;

        AgentConsumptionOverview.SetTableView(AgentTaskConsumption);
        AgentConsumptionOverview.Run();
    end;

    /// <summary>
    /// Opens the agent AI consumption page with the filters of the specified agent task consumption record.
    /// </summary>
    /// <param name="AgentTaskConsumption">The agent task consumption record with the filters to apply.</param>
    internal procedure RedirectToAgentAIConsumption(var AgentTaskConsumption: Record "Agent Task Consumption")
    begin
        RunAgentAIConsumption(AgentTaskConsumption);
    end;

    local procedure RunAgentAIConsumption(var AgentTaskConsumption: Record "Agent Task Consumption")
    var
        AgentAIConsumption: Page "Agent AI Consumption";
    begin
        AgentAIConsumption.SetTableView(AgentTaskConsumption);
        AgentAIConsumption.Run();
    end;

    [EventSubscriber(ObjectType::Page, Page::"AI Consumption", 'OnDrillDownAgentTask', '', false, false)]
    local procedure OpenAgentTaskOnDrillDownAgentTask(AgentTaskId: BigInteger)
    var
        AgentTaskLogEntry: Record "Agent Task Log Entry";
    begin
        AgentTaskLogEntry.SetRange("Task ID", AgentTaskId);
        Page.Run(Page::"Agent Task Log Entry List", AgentTaskLogEntry);
    end;

    [EventSubscriber(ObjectType::Page, Page::"AI Consumption", 'OnOpenAgentConsumption', '', false, false)]
    local procedure OpenAgentConsumptionOnOpenAgentConsumption()
    var
        AgentTaskConsumption: Record "Agent Task Consumption";
        CopilotQuota: Codeunit "Copilot Quota";
    begin
        if CopilotQuota.IsV2ConsumptionActive() then begin
            RunAgentAIConsumption(AgentTaskConsumption);
            exit;
        end;

        Page.Run(Page::"Agent Consumption Overview", AgentTaskConsumption);
    end;
}