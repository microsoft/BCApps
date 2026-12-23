// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

/// <summary>
/// Codeunit that exposes functionality related to Copilot Quota, such as logging quota usage
/// </summary>
codeunit 7785 "Copilot Quota"
{
    Access = Public;
    InherentEntitlements = X;
    InherentPermissions = X;

    var
        CopilotQuotaImpl: Codeunit "Copilot Quota Impl.";

    /// <summary>
    /// Try function to log usage of Copilot quota in the system. This function is only available for Microsoft Copilot features.
    /// </summary>
    /// <param name="CopilotCapability">The Copilot Capability to log usage for.</param>
    /// <param name="Usage">The usage to log.</param>
    /// <param name="CopilotQuotaUsageType">The type of Copilot Quota to log.</param>
    [TryFunction]
    [Scope('OnPrem')]
    procedure TryLogQuotaUsage(CopilotCapability: Enum "Copilot Capability"; Usage: Integer; CopilotQuotaUsageType: Enum "Copilot Quota Usage Type")
    var
        CallerModuleInfo: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModuleInfo);
        CopilotQuotaImpl.LogQuotaUsage(CopilotCapability, Usage, CopilotQuotaUsageType, CallerModuleInfo);
    end;

    /// <summary>
    /// Log usage of Agent functionality. This function is only available for Microsoft Agents.
    /// Function will call the platform to log the usage of the agents. Charging will be handled by the platform afterwards.
    /// </summary>
    /// <param name="CopilotCapability">The Copilot Capability to log usage for.</param>
    /// <param name="Usage">The usage to log.</param>
    /// <param name="CopilotQuotaUsageType">The type of Copilot Quota to log.</param>
    /// <param name="AgentTaskID">The unique identifier of the Agent task.</param>
    /// <param name="ActionsCharged">The actions that were charged for this usage. This should be a short text, for example Quote Operation, Processed E-Document and etc...</param>
    /// <param name="Description">A description of the usage. This text is providing the additional information to ActionsCharged, for example specifying which operation was done on which quote or which e-document was processed.</param>
    /// <param name="UniqueID">A unique identifier for this log entry. Parameter is mandatory. This value is used to avoid double charging. Platform will check if we have the entry already logged and will not double charge. If you want to charge always use CreateGuid() or a strategy that will always issue a charge.</param>
    [Scope('OnPrem')]
    procedure LogAgentUserAIConsumption(CopilotCapability: Enum "Copilot Capability"; Usage: Integer; CopilotQuotaUsageType: Enum "Copilot Quota Usage Type"; AgentTaskID: BigInteger; ActionsCharged: Text[1024]; Description: Text; UniqueID: Text[1024])
    var
        CallerModuleInfo: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModuleInfo);
        CopilotQuotaImpl.LogAgentUserAIConsumption(CopilotCapability, Usage, CopilotQuotaUsageType, CallerModuleInfo, AgentTaskID, ActionsCharged, Description, UniqueID, false);
    end;

    /// <summary>
    /// Log usage of Agent functionality. This function is only available for Microsoft Agents.
    /// Function will call the platform to log the usage of the agents. Charging will be handled by the platform afterwards.
    /// </summary>
    /// <param name="CopilotCapability">The Copilot Capability to log usage for.</param>
    /// <param name="Usage">The usage to log.</param>
    /// <param name="CopilotQuotaUsageType">The type of Copilot Quota to log.</param>
    /// <param name="AgentTaskID">The unique identifier of the Agent task.</param>
    /// <param name="ActionsCharged">The actions that were charged for this usage. This should be a short text, for example Quote Operation, Processed E-Document and etc...</param>
    /// <param name="Description">A description of the usage. This text is providing the additional information to ActionsCharged, for example specifying which operation was done on which quote or which e-document was processed.</param>
    /// <param name="UniqueID">A unique identifier for this log entry. Parameter is mandatory. This value is used to avoid double charging. Platform will check if we have the entry already logged and will not double charge. If you want to charge always use CreateGuid() or a strategy that will always issue a charge.</param>
    /// <param name="ExcludeFromBilling">If true, the usage will be logged but excluded from billing.</param>
    [Scope('OnPrem')]
    procedure LogAgentUserAIConsumption(CopilotCapability: Enum "Copilot Capability"; Usage: Integer; CopilotQuotaUsageType: Enum "Copilot Quota Usage Type"; AgentTaskID: BigInteger; ActionsCharged: Text[1024]; Description: Text; UniqueID: Text[1024]; ExcludeFromBilling: Boolean)
    var
        CallerModuleInfo: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModuleInfo);
        CopilotQuotaImpl.LogAgentUserAIConsumption(CopilotCapability, Usage, CopilotQuotaUsageType, CallerModuleInfo, AgentTaskID, ActionsCharged, Description, UniqueID, ExcludeFromBilling);
    end;

    /// <summary>
    /// Records AI consumption using the V2 consumption pipeline.
    /// </summary>
    /// <param name="CopilotCapability">The capability whose enum name identifies the billing resource.</param>
    /// <param name="ConsumptionId">The idempotency key. Reuse this ID when retrying the same consumption.</param>
    /// <param name="ConsumptionSessionId">The logical consumption session ID, such as an agent conversation ID.</param>
    /// <param name="InteractionId">The interaction ID, such as an agent conversation turn ID.</param>
    /// <param name="CorrelationId">The operation correlation ID.</param>
    /// <param name="ConsumptionUsagePayload">The JSON text containing the structured consumption usage dimensions.</param>
    /// <param name="ConsumptionEntraPrincipalId">The principal to charge. Leave this ID and the display name empty to request identity lookup.</param>
    /// <param name="ConsumptionEntraPrincipalDisplayName">The principal display name. Required when a principal ID is supplied.</param>
    /// <param name="AgentTaskId">The related agent task ID, or zero when not applicable.</param>
    /// <param name="Metadata">Optional consumption metadata, or blank text.</param>
    /// <param name="Description">An optional description of the consumed work, or blank text.</param>
    /// <param name="IsFeatureTrial">Whether this consumption belongs to a feature trial.</param>
    /// <remarks>A normal return confirms handoff to the platform, not persistence or billing. Select the pipeline before reporting.</remarks>
    [Scope('OnPrem')]
    [NonDebuggable]
    procedure LogEntraUserAIConsumption(CopilotCapability: Enum "Copilot Capability"; ConsumptionId: Guid; ConsumptionSessionId: Guid; InteractionId: Guid; CorrelationId: Guid; ConsumptionUsagePayload: Text; ConsumptionEntraPrincipalId: Guid; ConsumptionEntraPrincipalDisplayName: Text; AgentTaskId: BigInteger; Metadata: Text; Description: Text; IsFeatureTrial: Boolean)
    var
        CallerModuleInfo: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModuleInfo);
        CopilotQuotaImpl.LogEntraUserAIConsumption(CopilotCapability, ConsumptionId, ConsumptionSessionId, InteractionId, CorrelationId, ConsumptionUsagePayload, ConsumptionEntraPrincipalId, ConsumptionEntraPrincipalDisplayName, AgentTaskId, Metadata, Description, IsFeatureTrial, CallerModuleInfo);
    end;

    /// <summary>
    /// Checks if the Agent usage with the given UniqueID has already been logged.
    /// </summary>
    /// <param name="UniqueID">A unique identifier for this log entry. Parameter is mandatory. This value is used to avoid double charging. Platform will check if we have the entry already logged and will not double charge. If you want to charge always use CreateGuid() or a strategy that will always issue a charge.</param>
    /// <returns>True if the usage has already been logged, false otherwise.</returns>
    [Scope('OnPrem')]
    procedure IsAgentUserAIConsumptionLogged(UniqueID: Text[1024]): Boolean
    var
        CallerModuleInfo: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModuleInfo);
        exit(CopilotQuotaImpl.IsAgentUserAIConsumptionLogged(UniqueID));
    end;

    /// <summary>
    /// Checks if the V2 AI consumption pipeline is active for the tenant.
    /// </summary>
    /// <returns>True if the V2 AI consumption pipeline is active; otherwise, false.</returns>
    /// <remarks>Use this value to select the consumption pipeline before reporting usage.</remarks>
    procedure IsV2ConsumptionActive(): Boolean
    begin
        exit(CopilotQuotaImpl.IsV2ConsumptionActive());
    end;

    /// <summary>
    /// Checks if the tenant is allowed to consume Copilot quota.
    /// </summary>
    /// <returns>True if allowed, false otherwise.</returns>
    /// <remarks>Checks the V2 quota when the V2 AI consumption pipeline is active; otherwise, checks the V1 quota.</remarks>
    procedure CanConsume(): Boolean
    begin
        exit(CopilotQuotaImpl.CanConsume());
    end;

    /// <summary>
    /// Checks if the tenant is allowed to consume Copilot quota for the specified Entra principal.
    /// </summary>
    /// <param name="ConsumptionEntraPrincipalId">The Entra principal whose V2 quota is evaluated.</param>
    /// <returns>True if allowed, false otherwise.</returns>
    /// <remarks>Checks V2 quota for the supplied principal when V2 is active; otherwise, checks V1 quota.</remarks>
    [Scope('OnPrem')]
    [NonDebuggable]
    procedure CanConsume(ConsumptionEntraPrincipalId: Guid): Boolean
    begin
        exit(CopilotQuotaImpl.CanConsume(ConsumptionEntraPrincipalId));
    end;

    /// <summary>
    /// Checks if the specified agent is allowed to consume AI credits.
    /// </summary>
    /// <param name="AgentUserSecurityId">The user security ID of the agent.</param>
    /// <returns>True if the agent is allowed to consume AI credits; otherwise, false.</returns>
    /// <remarks>
    /// Use this procedure outside of the agent session, for example before creating an agent task.
    /// Checks the V2 quota of the agent when the V2 AI consumption pipeline is active; otherwise, checks the V1 quota of the tenant.
    /// An error is raised if the user security ID does not belong to an agent.
    /// </remarks>
    procedure CanAgentConsume(AgentUserSecurityId: Guid): Boolean
    begin
        exit(CopilotQuotaImpl.CanAgentConsume(AgentUserSecurityId));
    end;
}