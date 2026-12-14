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
    /// Gets credits consumed by the agent task in the selected monetization generation.
    /// </summary>
    /// <remarks>
    /// When the new AI consumption model is active for the tenant, the AI credits are read from the AI consumption log.
    /// AI credits are calculated after the consumption is reported, so the value for a task that ran in the last few minutes can still increase.
    /// </remarks>
    /// <param name="TaskId">The ID of the agent task to get consumed credits for.</param>
    /// <returns>Completed credits in the selected generation. Use GetTaskConsumption to inspect pending pricing.</returns>
    procedure GetCopilotCreditsConsumed(TaskId: BigInteger): Decimal
    var
        Credits: Decimal;
        PricingPending: Boolean;
    begin
        GetTaskConsumption(TaskId, Credits, PricingPending);
        exit(Credits);
    end;

    /// <summary>
    /// Gets credits in the selected generation and indicates incomplete V2 pricing.
    /// </summary>
    procedure GetTaskConsumption(TaskId: BigInteger; var Credits: Decimal; var PricingPending: Boolean)
    var
        CopilotQuota: Codeunit "Copilot Quota";
        ConsumptionUnavailableMsg: Label 'AI consumption could not be read for task %1.', Locked = true, Comment = '%1 = agent task ID';
    begin
        Credits := 0;
        PricingPending := false;
        if TaskId = 0 then
            exit;

        if CopilotQuota.IsNewMonetizationEnabled() then begin
            if not TryGetAIConsumption(TaskId, '', Credits, PricingPending) then
                Session.LogMessage('AGENTAI0001', StrSubstNo(ConsumptionUnavailableMsg, TaskId), Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'category', 'AgentConsumption');
            exit;
        end;

        Credits := GetLegacyCopilotCreditsConsumed(TaskId);
    end;

    /// <summary>
    /// Gets historical V1 credits without combining them with V2 AI credits.
    /// </summary>
    procedure GetLegacyCopilotCreditsConsumed(TaskId: BigInteger): Decimal
    var
        AgentUtilities: Codeunit "Agent Utilities";
    begin
        if TaskId = 0 then
            exit(0);
        exit(AgentUtilities.GetConsumedCopilotCredits(TaskId));
    end;

    /// <summary>
    /// Reads completed V2 task credits and indicates incomplete pricing.
    /// Returns false if the caller cannot read consumption; callers must retain existing accounting in that case.
    /// No entries yet is treated as incomplete pricing, not finalized zero consumption.
    /// Totals follow the shared SDK's ledger-read authorization and support an explicit company.
    /// </summary>
    procedure TryGetAIConsumption(TaskId: BigInteger; TaskCompany: Text[30]; var Credits: Decimal; var PricingPending: Boolean): Boolean
    var
        HasEntries: Boolean;
    begin
        exit(TryGetAIConsumption(TaskId, TaskCompany, Credits, PricingPending, HasEntries));
    end;

    /// <summary>
    /// Reads V2 task consumption and distinguishes a missing ledger from completed zero-cost entries.
    /// </summary>
    procedure TryGetAIConsumption(TaskId: BigInteger; TaskCompany: Text[30]; var Credits: Decimal; var PricingPending: Boolean; var HasEntries: Boolean): Boolean
    var
        Consumption: Codeunit "Agent AI Consumption";
        CopilotQuota: Codeunit "Copilot Quota";
        DisabledErr: Label 'The new AI monetization integration is not enabled.';
    begin
        if not CopilotQuota.IsNewMonetizationEnabled() then
            Error(DisabledErr);
        exit(Consumption.TryGetTaskCredits(TaskId, TaskCompany, Credits, PricingPending, HasEntries));
    end;

    /// <summary>
    /// Opens the agent consumption overview page for the specified agent.
    /// </summary>
    /// <param name="AgentUserSecurityId">The agent user security ID.</param>
    procedure OpenAgentConsumptionOverview(AgentUserSecurityId: Guid)
    var
        AgentTaskConsumption: Record "Agent Task Consumption";
        CopilotQuota: Codeunit "Copilot Quota";
        Overview: Page "Agent AI Consumption Overview";
    begin
        if CopilotQuota.IsNewMonetizationEnabled() then begin
            Overview.SetContext('', AgentUserSecurityId);
            Overview.Run();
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
    begin
        OpenAgentTaskConsumptionOverview(Format(TaskId, 0, 9));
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
        Overview: Page "Agent AI Consumption Overview";
        AgentUserId: Guid;
    begin
        if CopilotQuota.IsNewMonetizationEnabled() then begin
            Overview.SetContext(TaskIDFilter, AgentUserId);
            Overview.Run();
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

}