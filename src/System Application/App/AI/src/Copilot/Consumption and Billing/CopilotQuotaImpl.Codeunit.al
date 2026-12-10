// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

using System;
using System.Security.AccessControl;

codeunit 7786 "Copilot Quota Impl."
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata User = r;

    var
        CopilotCapabilityImpl: Codeunit "Copilot Capability Impl";
        InvalidUsageTypeErr: Label 'The value "%1" is not a valid Copilot Quota Usage Type.', Comment = '%1=a value such as "AI response" or "5"';
        NotAnAgentErr: Label 'The user with security ID %1 is not an agent.', Comment = '%1 = the user security ID';
        CapabilityNotRegisteredTelemetryMsg: Label 'Capability "%1" is not registered in the system but is logging usage.', Locked = true;
        LoggingUsageTelemetryMsg: Label 'Capability "%1" is logging %2 usage of type %3, excluded from billing: %4.', Locked = true;
#if not CLEAN30
        UnableToRetrieveQuotaDetailsLbl: Label 'Unable to retrieve quota details for tenant', Locked = true;
#endif
        IsTenantAllowedToConsumeQuotaLbl: Label 'Is tenant allowed to consume quota: %1', Locked = true, Comment = '%1 = true/false';
        UnableToRetrieveAIConsumptionQuotaLbl: Label 'Unable to retrieve the AI consumption quota', Locked = true;
        IsAllowedToConsumeAIConsumptionQuotaLbl: Label 'AI consumption V2 is active. Is consumption allowed: %1, no billable user: %2', Locked = true, Comment = '%1 = true/false, %2 = true/false';
        AICreditLimitUnavailableLbl: Label 'AI consumption V2 is active and allows consumption without billing, but no AI credit limit is available. No quota used percentage is reported.', Locked = true;

    trigger OnRun()
    var
        Results: Dictionary of [Text, Text];
        CanConsumeQuota: Boolean;
        HasSetupBilling: Boolean;
        HasQuotaUsedPercentage: Boolean;
        QuotaUsedPercentage: Decimal;
    begin
        if not GetQuotaNotificationState(CanConsumeQuota, HasSetupBilling, QuotaUsedPercentage, HasQuotaUsedPercentage) then
            exit;

        Results.Add('CanConsume', Format(CanConsumeQuota));
        Results.Add('HasSetupBilling', Format(HasSetupBilling));
        if HasQuotaUsedPercentage then
            Results.Add('QuotaUsedPercentage', Format(QuotaUsedPercentage));

        Page.SetBackgroundTaskResult(Results);
    end;

    procedure IsV2ConsumptionActive(): Boolean
    var
        ALCopilotFunctions: DotNet ALCopilotFunctions;
        AIConsumptionQuotaResult: DotNet ALAIConsumptionQuotaResult;
    begin
        AIConsumptionQuotaResult := ALCopilotFunctions.GetAIConsumptionQuota();
        exit(AIConsumptionQuotaResult.IsActive());
    end;

    procedure CanConsume(): Boolean
    var
        ALCopilotFunctions: DotNet ALCopilotFunctions;
        AIConsumptionQuotaResult: DotNet ALAIConsumptionQuotaResult;
    begin
        AIConsumptionQuotaResult := ALCopilotFunctions.GetAIConsumptionQuota();
        exit(EvaluateCanConsume(AIConsumptionQuotaResult));
    end;

    [NonDebuggable]
    procedure CanConsume(ConsumptionEntraPrincipalId: Guid): Boolean
    var
        ALCopilotFunctions: DotNet ALCopilotFunctions;
        AIConsumptionQuotaResult: DotNet ALAIConsumptionQuotaResult;
    begin
        AIConsumptionQuotaResult := ALCopilotFunctions.GetAIConsumptionQuota(ConsumptionEntraPrincipalId);
        exit(EvaluateCanConsume(AIConsumptionQuotaResult));
    end;

    procedure CanAgentConsume(AgentUserSecurityId: Guid): Boolean
    var
        User: Record User;
        ALCopilotFunctions: DotNet ALCopilotFunctions;
        AIConsumptionQuotaResult: DotNet ALAIConsumptionQuotaResult;
    begin
        if not User.Get(AgentUserSecurityId) then
            Error(NotAnAgentErr, AgentUserSecurityId);
        if User."License Type" <> User."License Type"::Agent then
            Error(NotAnAgentErr, AgentUserSecurityId);

        AIConsumptionQuotaResult := ALCopilotFunctions.GetAgentAIConsumptionQuota(AgentUserSecurityId);
        exit(EvaluateCanConsume(AIConsumptionQuotaResult));
    end;

    /// <summary>
    /// Gets the quota state that drives the Copilot credits capacity notifications.
    /// The V2 quota is evaluated first. The V1 quota is used only when V2 isn't active.
    /// </summary>
    /// <returns>False if the quota state could not be retrieved.</returns>
    procedure GetQuotaNotificationState(var CanConsumeQuota: Boolean; var HasSetupBilling: Boolean; var QuotaUsedPercentage: Decimal; var HasQuotaUsedPercentage: Boolean): Boolean
    var
        ALCopilotFunctions: DotNet ALCopilotFunctions;
        AIConsumptionQuotaResult: DotNet ALAIConsumptionQuotaResult;
#if not CLEAN30
        ALCopilotQuotaDetails: DotNet ALCopilotQuotaDetails;
#endif
    begin
        CanConsumeQuota := false;
        HasSetupBilling := false;
        QuotaUsedPercentage := 0;
        HasQuotaUsedPercentage := false;

        AIConsumptionQuotaResult := ALCopilotFunctions.GetAIConsumptionQuota();
        if IsNull(AIConsumptionQuotaResult) then begin
            Session.LogMessage('0000WV2', UnableToRetrieveAIConsumptionQuotaLbl, Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'category', CopilotCapabilityImpl.GetCopilotCategory());
            exit(false);
        end;

        if AIConsumptionQuotaResult.IsActive() then begin
            CanConsumeQuota := AIConsumptionQuotaResult.CanConsume();
            HasSetupBilling := AIConsumptionQuotaResult.HasBillingPolicy();
            // The credit limit and the consumed credits are -1 when unknown or not applicable, for example beyond the monthly trial.
            if AIConsumptionQuotaResult.AICreditLimit() > 0 then
                if AIConsumptionQuotaResult.ConsumedAICredits() >= 0 then begin
                    QuotaUsedPercentage := AIConsumptionQuotaResult.ConsumedAICredits() / AIConsumptionQuotaResult.AICreditLimit() * 100;
                    HasQuotaUsedPercentage := true;
                end;
            if not HasQuotaUsedPercentage then
                if CanConsumeQuota and not HasSetupBilling then
                    Session.LogMessage('0000WV3', AICreditLimitUnavailableLbl, Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'category', CopilotCapabilityImpl.GetCopilotCategory());
            exit(true);
        end;

#if not CLEAN30
        ALCopilotQuotaDetails := ALCopilotFunctions.GetCopilotQuotaDetails();
        if IsNull(ALCopilotQuotaDetails) then
            exit(false);

        CanConsumeQuota := ALCopilotQuotaDetails.CanConsume();
        HasSetupBilling := ALCopilotQuotaDetails.HasSetupBilling();
        QuotaUsedPercentage := ALCopilotQuotaDetails.QuotaUsedPercentage();
        HasQuotaUsedPercentage := true;
        exit(true);
#else
        exit(false);
#endif
    end;

    local procedure EvaluateCanConsume(AIConsumptionQuotaResult: DotNet ALAIConsumptionQuotaResult): Boolean
    var
#if not CLEAN30
        ALCopilotFunctions: DotNet ALCopilotFunctions;
        ALCopilotQuotaDetails: DotNet ALCopilotQuotaDetails;
#endif
        CanConsumeQuota: Boolean;
    begin
        if IsNull(AIConsumptionQuotaResult) then begin
            Session.LogMessage('0000WV0', UnableToRetrieveAIConsumptionQuotaLbl, Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'category', CopilotCapabilityImpl.GetCopilotCategory());
            exit(false);
        end;

        if AIConsumptionQuotaResult.IsActive() then begin
            CanConsumeQuota := AIConsumptionQuotaResult.CanConsume();
            Session.LogMessage('0000WV1', StrSubstNo(IsAllowedToConsumeAIConsumptionQuotaLbl, Format(CanConsumeQuota), Format(AIConsumptionQuotaResult.NoBillableUser())), Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'category', CopilotCapabilityImpl.GetCopilotCategory());
            exit(SelectQuotaDecision(false, CanConsumeQuota, true));
        end;

#if not CLEAN30
        ALCopilotQuotaDetails := ALCopilotFunctions.GetCopilotQuotaDetails();

        if IsNull(ALCopilotQuotaDetails) then begin
            Session.LogMessage('0000P7N', UnableToRetrieveQuotaDetailsLbl, Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'category', CopilotCapabilityImpl.GetCopilotCategory());
            exit(false);
        end;

        CanConsumeQuota := ALCopilotQuotaDetails.CanConsume();
#endif
        Session.LogMessage('0000P7O', StrSubstNo(IsTenantAllowedToConsumeQuotaLbl, Format(CanConsumeQuota)), Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'category', CopilotCapabilityImpl.GetCopilotCategory());

        exit(SelectQuotaDecision(CanConsumeQuota, false, false));
    end;

    internal procedure SelectQuotaDecision(V1CanConsume: Boolean; V2CanConsume: Boolean; V2IsActive: Boolean): Boolean
    begin
#if CLEAN30
        V1CanConsume := false;
#endif
        if V2IsActive then
            exit(V2CanConsume);
        exit(V1CanConsume);
    end;

#if not CLEAN30
    [Obsolete('Use LogAgentUserAIConsumption instead.', '30.0')]
    procedure LogQuotaUsage(CopilotCapability: Enum "Copilot Capability"; Usage: Integer; CopilotQuotaUsageType: Enum "Copilot Quota Usage Type"; CallerModuleInfo: ModuleInfo)
    var
        ALCopilotFunctions: DotNet ALCopilotFunctions;
        AlCopilotCapability: DotNet ALCopilotCapability;
        AlCopilotUsageType: DotNet ALCopilotUsageType;
    begin
        if not CopilotCapabilityImpl.IsCapabilityRegistered(CopilotCapability, CallerModuleInfo) then
            Session.LogMessage('0000OSL', StrSubstNo(CapabilityNotRegisteredTelemetryMsg, CopilotCapability), Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CopilotCapabilityImpl.GetCopilotCategory());

        Session.LogMessage('0000OSM', StrSubstNo(LoggingUsageTelemetryMsg, CopilotCapability, Usage, CopilotQuotaUsageType, false), Verbosity::Verbose, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CopilotCapabilityImpl.GetCopilotCategory());

        ALCopilotCapability := ALCopilotCapability.ALCopilotCapability(
            CallerModuleInfo.Publisher(), CallerModuleInfo.Id(), Format(CallerModuleInfo.AppVersion()), CopilotCapabilityImpl.CapabilityToEnumName(CopilotCapability));

        UsageTypeToDotnetUsageType(CopilotQuotaUsageType, AlCopilotUsageType);

        ALCopilotFunctions.LogCopilotQuotaUsage(AlCopilotCapability, Usage, AlCopilotUsageType);
    end;
#endif

    procedure LogAgentUserAIConsumption(CopilotCapability: Enum "Copilot Capability"; Usage: Integer; CopilotQuotaUsageType: Enum "Copilot Quota Usage Type"; CallerModuleInfo: ModuleInfo; AgentTaskID: BigInteger; ActionsCharged: Text[1024]; Description: Text; UniqueID: Text[1024]; ExcludeFromBilling: Boolean)
    var
        AlCopilotCapability: DotNet ALCopilotCapability;
        ALCopilotFunctions: DotNet ALCopilotFunctions;
        AlCopilotUsageType: DotNet ALCopilotUsageType;
    begin
        if not CopilotCapabilityImpl.IsCapabilityRegistered(CopilotCapability, CallerModuleInfo) then
            Session.LogMessage('0000QIY', StrSubstNo(CapabilityNotRegisteredTelemetryMsg, CopilotCapability), Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CopilotCapabilityImpl.GetCopilotCategory());

        Session.LogMessage('0000QIZ', StrSubstNo(LoggingUsageTelemetryMsg, CopilotCapability, Usage, CopilotQuotaUsageType, ExcludeFromBilling), Verbosity::Verbose, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CopilotCapabilityImpl.GetCopilotCategory());

        ALCopilotCapability := ALCopilotCapability.ALCopilotCapability(
                 CallerModuleInfo.Publisher(), CallerModuleInfo.Id(), Format(CallerModuleInfo.AppVersion()), CopilotCapabilityImpl.CapabilityToEnumName(CopilotCapability));

        UsageTypeToDotnetUsageType(CopilotQuotaUsageType, AlCopilotUsageType);

        ALCopilotFunctions.LogAgentUserAIConsumptionAsync(
            ALCopilotCapability,
            AgentTaskID,
            ActionsCharged,
            Description,
            AlCopilotUsageType,
            Usage,
            UniqueID,
            ExcludeFromBilling
        );
    end;

    [NonDebuggable]
    procedure RecordAIConsumption(CopilotCapability: Enum "Copilot Capability"; ConsumptionId: Guid; ConsumptionSessionId: Guid; InteractionId: Guid; CorrelationId: Guid; ConsumptionUsagePayload: Text; ConsumptionEntraPrincipalId: Guid; ConsumptionEntraPrincipalDisplayName: Text; AgentTaskId: BigInteger; Metadata: Text; Description: Text; IsFeatureTrial: Boolean; CallerModuleInfo: ModuleInfo)
    var
        ALCopilotFunctions: DotNet ALCopilotFunctions;
    begin
        if not CopilotCapabilityImpl.IsCapabilityRegistered(CopilotCapability, CallerModuleInfo) then
            Session.LogMessage('0000QIY', StrSubstNo(CapabilityNotRegisteredTelemetryMsg, CopilotCapability), Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CopilotCapabilityImpl.GetCopilotCategory());

        ALCopilotFunctions.RecordAIConsumption(
            ConsumptionId,
            ConsumptionSessionId,
            InteractionId,
            CorrelationId,
            CopilotCapabilityImpl.CapabilityToEnumName(CopilotCapability),
            CallerModuleInfo.Id(),
            ConsumptionUsagePayload,
            ConsumptionEntraPrincipalId,
            ConsumptionEntraPrincipalDisplayName,
            AgentTaskId,
            Metadata,
            Description,
            IsFeatureTrial);
    end;

    procedure IsAgentUserAIConsumptionLogged(UniqueID: Text[1024]): Boolean
    var
        ALCopilotFunctions: DotNet ALCopilotFunctions;
    begin
        exit(ALCopilotFunctions.IsAgentUserAIConsumptionLogged(UniqueID));
    end;

    local procedure UsageTypeToDotnetUsageType(CopilotQuotaUsageType: Enum "Copilot Quota Usage Type"; var AlCopilotUsageType: DotNet AlCopilotUsageType)
    begin
        case CopilotQuotaUsageType of
            CopilotQuotaUsageType::"Generative AI Answer":
                AlCopilotUsageType := AlCopilotUsageType::GenAIAnswer;
            CopilotQuotaUsageType::"Autonomous Action":
                AlCopilotUsageType := AlCopilotUsageType::AutonomousAction;
            else
                Error(InvalidUsageTypeErr, CopilotQuotaUsageType);
        end;
    end;
}