// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Agents;

using System.AI;
using System.Environment.Consumption;

codeunit 4333 "Agent Consumption Overview"
{
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "Agent Task" = r,
                  tabledata "AI Consumption Log Entry" = r;

    /// <summary>
    /// Gets the total Copilot credits consumed by the agent task.
    /// </summary>
    /// <remarks>
    /// When the new AI consumption model is active for the tenant, the AI credits are read from the AI consumption log.
    /// AI credits are calculated after the consumption is reported, so the value for a task that ran in the last few minutes can still increase.
    /// </remarks>
    /// <param name="TaskId">The ID of the agent task to get consumed credits for.</param>
    /// <returns>The total Copilot credits consumed by the agent task.</returns>
    procedure GetCopilotCreditsConsumed(TaskId: BigInteger): Decimal
    var
        AgentUtilities: Codeunit "Agent Utilities";
        CopilotQuota: Codeunit "Copilot Quota";
    begin
        if TaskId = 0 then
            exit(0);

        if CopilotQuota.IsV2ConsumptionActive() then
            exit(GetAICreditsConsumed(TaskId));

        exit(AgentUtilities.GetConsumedCopilotCredits(TaskId));
    end;

    /// <summary>
    /// Opens the agent consumption overview page for the specified agent.
    /// </summary>
    /// <param name="AgentUserSecurityId">The agent user security ID.</param>
    procedure OpenAgentConsumptionOverview(AgentUserSecurityId: Guid)
    var
        AgentTaskConsumption: Record "Agent Task Consumption";
        AIConsumptionLogEntry: Record "AI Consumption Log Entry";
        CopilotQuota: Codeunit "Copilot Quota";
    begin
        if CopilotQuota.IsV2ConsumptionActive() then begin
            AIConsumptionLogEntry.SetRange("Executing User Security Id", AgentUserSecurityId);
            RunAgentAIConsumption(AIConsumptionLogEntry);
            exit;
        end;

        AgentTaskConsumption.SetRange("Agent User Security ID", AgentUserSecurityId);
        Page.Run(Page::"Agent Consumption Overview", AgentTaskConsumption);
    end;

    /// <summary>
    /// Opens the agent consumption overview page for the specified agent task.
    /// </summary>
    /// <param name="TaskId">The ID of the agent task.</param>
    procedure OpenAgentTaskConsumptionOverview(TaskId: BigInteger)
    var
        AgentTaskConsumption: Record "Agent Task Consumption";
        AIConsumptionLogEntry: Record "AI Consumption Log Entry";
        CopilotQuota: Codeunit "Copilot Quota";
    begin
        if CopilotQuota.IsV2ConsumptionActive() then begin
            AIConsumptionLogEntry.SetRange("Agent Task Id", TaskId);
            RunAgentAIConsumption(AIConsumptionLogEntry);
            exit;
        end;

        AgentTaskConsumption.SetRange("Task ID", TaskId);
        Page.Run(Page::"Agent Consumption Overview", AgentTaskConsumption);
    end;

    /// <summary>
    /// Opens the agent consumption overview page for the agent tasks matching the specified filter.
    /// </summary>
    /// <param name="TaskIDFilter">The filter for the agent task IDs.</param>
    procedure OpenAgentTaskConsumptionOverview(TaskIDFilter: Text)
    var
        AgentTaskConsumption: Record "Agent Task Consumption";
        AIConsumptionLogEntry: Record "AI Consumption Log Entry";
        CopilotQuota: Codeunit "Copilot Quota";
        AgentConsumptionOverview: Page "Agent Consumption Overview";
    begin
        if CopilotQuota.IsV2ConsumptionActive() then begin
            AIConsumptionLogEntry.SetFilter("Agent Task Id", TaskIDFilter);
            RunAgentAIConsumption(AIConsumptionLogEntry);
            exit;
        end;

        AgentTaskConsumption.SetFilter("Task ID", TaskIDFilter);
        AgentConsumptionOverview.SetTableView(AgentTaskConsumption);
        AgentConsumptionOverview.Run();
    end;

    /// <summary>
    /// Opens the agent AI consumption page with the filters of the specified agent task consumption record.
    /// </summary>
    /// <param name="AgentTaskConsumption">The agent task consumption record with the filters to apply.</param>
    internal procedure RedirectToAgentAIConsumption(var AgentTaskConsumption: Record "Agent Task Consumption")
    var
        AIConsumptionLogEntry: Record "AI Consumption Log Entry";
    begin
        AIConsumptionLogEntry.SetFilter("Executing User Security Id", AgentTaskConsumption.GetFilter("Agent User Security ID"));
        AIConsumptionLogEntry.SetFilter("Agent Task Id", AgentTaskConsumption.GetFilter("Task ID"));
        AIConsumptionLogEntry.SetFilter("Consumption DateTime", AgentTaskConsumption.GetFilter("Consumption Timestamp"));
        AIConsumptionLogEntry.SetFilter("Company Name", AgentTaskConsumption.GetFilter("Company Name"));
        RunAgentAIConsumption(AIConsumptionLogEntry);
    end;

    local procedure RunAgentAIConsumption(var AIConsumptionLogEntry: Record "AI Consumption Log Entry")
    var
        AgentAIConsumption: Page "Agent AI Consumption";
    begin
        AgentAIConsumption.SetTableView(AIConsumptionLogEntry);
        AgentAIConsumption.Run();
    end;

    local procedure GetAICreditsConsumed(TaskId: BigInteger): Decimal
    var
        AIConsumptionLogEntry: Record "AI Consumption Log Entry";
    begin
        // As in the old consumption model, the task total does not depend on the company or on the agents the user can access,
        // so totals across companies and users, such as the AI evaluation credit limits, include every task.
        if not AIConsumptionLogEntry.ReadPermission() then
            exit(0);

        AIConsumptionLogEntry.SetRange("Reporting State", AIConsumptionLogEntry."Reporting State"::Completed);
        AIConsumptionLogEntry.SetRange("Agent Task Id", TaskId);
        AIConsumptionLogEntry.CalcSums("AI Credits");
        exit(AIConsumptionLogEntry."AI Credits");
    end;
}