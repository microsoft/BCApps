// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;
using System.AI;

codeunit 6969 "Expense Consumption Handler"
{
    Access = Internal;
    Permissions = tabledata "Expense Agent Env. Consumption" = i;

    var
        ExpenseAuditSubscribers: Codeunit "Expense Audit Subscribers";
        QuotaProvider: Interface "Expense Agent Quota";
        IsQuotaProviderSet: Boolean;
        LogQuotaStartedTelemetryMsg: Label 'Started logging AI quota usage for Expense Agent. Trying to log %1 %2. Copilot Quota already exists: %3. Expense Agent Consumption already exists: %4. Trial available: %5.', Locked = true;
        PolicyEvaluationTrialSkippedTelemetryMsg: Label 'Skipped incrementing the Expense Agent feature trial for a policy evaluation operation.', Locked = true;
        UniqueIdTooLongTelemetryErr: Label 'Unique ID is for Expense Agent charge is too long. This leads to truncation, which in turn can lead to missing charging/billing.', Locked = true;
        PolicyEvaluationPrefixTok: Label 'PE:', Locked = true;

    internal procedure ValidateConsumptionJson(AiConsumptionRequestJson: JsonObject): Boolean
    var
        V1Json: JsonObject;
        TempToken: JsonToken;
        Usage: Integer;
        CopilotQuotaUsageType: Enum "Copilot Quota Usage Type";
    begin
        if not AiConsumptionRequestJson.Get('model', TempToken) or not TempToken.IsObject() then
            exit(false);
        if not AiConsumptionRequestJson.Get('v1', TempToken) or not TempToken.IsObject() then
            exit(false);
        V1Json := TempToken.AsObject();
        if not V1Json.Get('usage', TempToken) or not TempToken.IsValue() then
            exit(false);
        if TempToken.AsValue().IsNull() then
            exit(false);
        if not Evaluate(Usage, TempToken.AsValue().AsText()) then
            exit(false);
        if Usage < 0 then
            exit(false);
        if not V1Json.Get('usageType', TempToken) or not TempToken.IsValue() then
            exit(false);
        if TempToken.AsValue().IsNull() then
            exit(false);
        if not Evaluate(CopilotQuotaUsageType, TempToken.AsValue().AsText()) then
            exit(false);

        exit(true);
    end;

    internal procedure LogAIConsumption(
        Usage: Integer;
        CopilotQuotaUsageType: Enum "Copilot Quota Usage Type";
        ActionsSummary: Text[1024];
        ActionsDescription: Text;
        ConsumptionSourceType: Enum "Expense Agent Cons. Source";
        ConsumptionSourceSystemId: Guid;
        Operation: Code[50];
        ExpenseUserNo: Code[20]): Guid
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        UniqueId: Text[1024];
        IsTrial: Boolean;
    begin
        InitializeQuotaProvider();
        if QuotaProvider.IsV2ConsumptionActive() then
            exit;

        UniqueId := MakeUniqueId(ConsumptionSourceType, ConsumptionSourceSystemId, Operation);
        IsTrial := TrialQuotaAvailable();

        Session.LogMessage('0000W42', StrSubstNo(LogQuotaStartedTelemetryMsg, Usage, CopilotQuotaUsageType, QuotaProvider.IsConsumptionLogged(UniqueId), ExpenseAgentEnvConsumption.Get(UniqueId), IsTrial),
            Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', ExpenseAuditSubscribers.TelemetryCategory());

        GetOrCreateConsumption(ExpenseAgentEnvConsumption, UniqueId, ConsumptionSourceType, ConsumptionSourceSystemId, Operation, ExpenseUserNo, IsTrial);
        IsTrial := ExpenseAgentEnvConsumption."Is Feature Trial";

        // Increment the trial count if this is a trial consumption.
        // Notice platform allows over-reporting trials, so the tenant can use a little
        // more credit without issues (we don't need to use locks or similar)
        if IsTrial then
            IncrementTrial(ExpenseAgentEnvConsumption.SystemId, Operation)
        else
            QuotaProvider.LogPaidConsumption(Usage, CopilotQuotaUsageType, ActionsSummary, ActionsDescription, UniqueId);

        exit(ExpenseAgentEnvConsumption.SystemId);
    end;

    internal procedure LogAIConsumption(
        AiConsumptionRequestJson: JsonObject;
        ActionsSummary: Text;
        ConsumptionSourceType: Enum "Expense Agent Cons. Source";
        ConsumptionSourceSystemId: Guid;
        Operation: Code[50];
        ExpenseUserNo: Code[20]): Guid
    var
        V1Json: JsonObject;
        Usage: Integer;
        CopilotQuotaUsageType: Enum "Copilot Quota Usage Type";
    begin
        V1Json := AiConsumptionRequestJson.GetObject('v1');
        Usage := V1Json.GetInteger('usage', false);
        Evaluate(CopilotQuotaUsageType, V1Json.GetText('usageType', false));

        exit(LogAIConsumption(Usage, CopilotQuotaUsageType,
            Truncate(ActionsSummary), ActionsSummary, ConsumptionSourceType, ConsumptionSourceSystemId, Operation, ExpenseUserNo));
    end;

    internal procedure LogEntraUserAIConsumption(
        ConsumptionId: Guid;
        ConsumptionSessionId: Guid;
        InteractionId: Guid;
        CorrelationId: Guid;
        ConsumptionUsagePayload: Text;
        ConsumptionEntraPrincipalId: Guid;
        ConsumptionEntraPrincipalDisplayName: Text;
        Metadata: Text;
        Description: Text;
        ConsumptionSourceType: Enum "Expense Agent Cons. Source";
        ConsumptionSourceSystemId: Guid;
        Operation: Code[50];
        ExpenseUserNo: Code[20]): Guid
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        IsTrial: Boolean;
    begin
        InitializeQuotaProvider();
        if not QuotaProvider.IsV2ConsumptionActive() then
            exit(ConsumptionId);

        ExpenseAgentEnvConsumption.ReadIsolation := IsolationLevel::UpdLock;
        if ExpenseAgentEnvConsumption.GetBySystemId(ConsumptionId) then
            exit(ConsumptionId);

        IsTrial := TrialQuotaAvailable();
        if not IsTrial then
            IsTrial := HasCountedTrialForSource(ConsumptionSourceType, ConsumptionSourceSystemId, ConsumptionId);

        ExpenseAgentEnvConsumption.Init();
        ExpenseAgentEnvConsumption.SystemId := ConsumptionId;
        ExpenseAgentEnvConsumption."Consumption Unique ID" := Format(ConsumptionId, 0, 9);
        ExpenseAgentEnvConsumption."Expense User No." := ExpenseUserNo;
        ExpenseAgentEnvConsumption."Consumption Source Type" := ConsumptionSourceType;
        ExpenseAgentEnvConsumption."Consumption Source System ID" := ConsumptionSourceSystemId;
        ExpenseAgentEnvConsumption."Consumption Source Operation" := Operation;
        ExpenseAgentEnvConsumption."Consumption Company Name" :=
            CopyStr(CompanyName(), 1, MaxStrLen(ExpenseAgentEnvConsumption."Consumption Company Name"));
        ExpenseAgentEnvConsumption."Is Feature Trial" := IsTrial;
        if not ExpenseAgentEnvConsumption.Insert(false, true) then begin
            // A concurrent request may have inserted this consumption after the lookup.
            ExpenseAgentEnvConsumption.GetBySystemId(ConsumptionId);
            exit(ConsumptionId);
        end;

        if ExpenseAgentEnvConsumption."Is Feature Trial" then
            IncrementTrialForSource(ExpenseAgentEnvConsumption);

        QuotaProvider.LogEntraUserAIConsumption(
            ExpenseAgentEnvConsumption.SystemId, ConsumptionSessionId, InteractionId, CorrelationId, ConsumptionUsagePayload,
            ConsumptionEntraPrincipalId, ConsumptionEntraPrincipalDisplayName, Metadata, Description,
            ExpenseAgentEnvConsumption."Is Feature Trial");

        exit(ExpenseAgentEnvConsumption.SystemId);
    end;

    local procedure GetOrCreateConsumption(
        var ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        UniqueId: Text[1024];
        ConsumptionSourceType: Enum "Expense Agent Cons. Source";
        ConsumptionSourceSystemId: Guid;
        Operation: Code[50];
        ExpenseUserNo: Code[20];
        IsTrial: Boolean)
    begin
        ExpenseAgentEnvConsumption.ReadIsolation := IsolationLevel::UpdLock;
        if ExpenseAgentEnvConsumption.Get(UniqueId) then
            exit;

        ExpenseAgentEnvConsumption.Init();
        ExpenseAgentEnvConsumption."Consumption Unique ID" := UniqueId;
        ExpenseAgentEnvConsumption."Expense User No." := ExpenseUserNo;
        ExpenseAgentEnvConsumption."Consumption Source Type" := ConsumptionSourceType;
        ExpenseAgentEnvConsumption."Consumption Source System ID" := ConsumptionSourceSystemId;
        ExpenseAgentEnvConsumption."Consumption Source Operation" := Operation;
        ExpenseAgentEnvConsumption."Consumption Company Name" :=
            CopyStr(CompanyName(), 1, MaxStrLen(ExpenseAgentEnvConsumption."Consumption Company Name"));
        ExpenseAgentEnvConsumption."Is Feature Trial" := IsTrial;
        ExpenseAgentEnvConsumption.Insert();
    end;

    local procedure Truncate(TextToTruncate: Text): Text[1024]
    begin
        if StrLen(TextToTruncate) > 1024 then
            exit(CopyStr(TextToTruncate, 1, 1024 - 3) + '...')
        else
            exit(CopyStr(TextToTruncate, 1, 1024));
    end;

    internal procedure GetRemainingFeatureTrialQuota(): Integer
    begin
        InitializeQuotaProvider();
        if not QuotaProvider.IsTrialStarted() then
            exit(TrialQuota());

        exit(QuotaProvider.GetRemainingTrialQuota());
    end;

    local procedure TrialQuotaAvailable(): Boolean
    begin
        InitializeQuotaProvider();
        exit(QuotaProvider.TrialQuotaAvailable());
    end;

    local procedure IncrementTrial(ConsumptionId: Guid; Operation: Code[50])
    var
        OperationText: Text;
    begin
        // We only count expense processing. If the trial is still active, policy evals are for free.

        OperationText := Operation; // Code types do not support startswith
        if OperationText.StartsWith(PolicyEvaluationPrefixTok) then begin
            Session.LogMessage('0000W43', PolicyEvaluationTrialSkippedTelemetryMsg,
                Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', ExpenseAuditSubscribers.TelemetryCategory());
            exit;
        end;

        QuotaProvider.ReportTrialConsumption(ConsumptionId, TrialQuota());
    end;

    local procedure IncrementTrialForSource(ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption")
    begin
        if HasCountedTrialForSource(
            ExpenseAgentEnvConsumption."Consumption Source Type", ExpenseAgentEnvConsumption."Consumption Source System ID", ExpenseAgentEnvConsumption.SystemId)
        then
            exit;

        QuotaProvider.ReportTrialConsumption(ExpenseAgentEnvConsumption.SystemId, TrialQuota());
    end;

    /// <summary>
    /// Checks whether another companion has already counted the source against the trial.
    /// Paid companions and policy evaluations of the older consumption actions never count against the trial.
    /// </summary>
    local procedure HasCountedTrialForSource(ConsumptionSourceType: Enum "Expense Agent Cons. Source"; ConsumptionSourceSystemId: Guid; ExcludedSystemId: Guid): Boolean
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
    begin
        if IsNullGuid(ConsumptionSourceSystemId) then
            exit(false);

        ExpenseAgentEnvConsumption.SetRange("Consumption Source Type", ConsumptionSourceType);
        ExpenseAgentEnvConsumption.SetRange("Consumption Source System ID", ConsumptionSourceSystemId);
        ExpenseAgentEnvConsumption.SetRange("Is Feature Trial", true);
        ExpenseAgentEnvConsumption.SetFilter(SystemId, '<>%1', ExcludedSystemId);
        ExpenseAgentEnvConsumption.SetLoadFields("Consumption Unique ID", "Consumption Source Operation");
        if ExpenseAgentEnvConsumption.FindSet() then
            repeat
                if not IsOlderPolicyEvaluation(ExpenseAgentEnvConsumption) then
                    exit(true);
            until ExpenseAgentEnvConsumption.Next() = 0;

        exit(false);
    end;

    local procedure IsOlderPolicyEvaluation(ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption"): Boolean
    var
        OperationText: Text;
    begin
        // Companions of the Entra consumption action use the formatted consumption ID as their unique ID.
        if ExpenseAgentEnvConsumption."Consumption Unique ID" = Format(ExpenseAgentEnvConsumption.SystemId, 0, 9) then
            exit(false);

        OperationText := ExpenseAgentEnvConsumption."Consumption Source Operation";
        exit(OperationText.StartsWith(PolicyEvaluationPrefixTok));
    end;

    internal procedure TrialQuota(): Integer
    begin
        exit(50);
    end;

    internal procedure CanConsume(): Boolean
    begin
        if TrialQuotaAvailable() then
            exit(true);

        exit(QuotaProvider.CanConsumePaidQuota());
    end;

    internal procedure CanConsume(ConsumptionEntraPrincipalId: Guid): Boolean
    begin
        if TrialQuotaAvailable() then
            exit(true);

        exit(QuotaProvider.CanConsumePaidQuota(ConsumptionEntraPrincipalId));
    end;

    internal procedure SetQuotaProvider(NewQuotaProvider: Interface "Expense Agent Quota")
    begin
        QuotaProvider := NewQuotaProvider;
        IsQuotaProviderSet := true;
    end;

    local procedure InitializeQuotaProvider()
    var
        ExpenseAgentQuotaImpl: Codeunit "Expense Agent Quota Impl.";
    begin
        if not IsQuotaProviderSet then
            SetQuotaProvider(ExpenseAgentQuotaImpl);
    end;

    local procedure MakeUniqueId(ConsumptionSourceType: Enum "Expense Agent Cons. Source"; ConsumptionSourceSystemId: Guid; Operation: Code[50]) UniqueId: Text[1024]
    var
        TempUniqueId: Text;
    begin
        TempUniqueId := StrSubstNo('%1-%2-%3-%4',
            Format(Enum::"Copilot Capability"::"Expense Agent", 0, 9),
            Format(ConsumptionSourceType, 0, 9),
            Format(ConsumptionSourceSystemId, 0, 9),
            Format(Operation, 0, 9));

        TempUniqueId := UpperCase(TempUniqueId);
        if StrLen(TempUniqueId) > MaxStrLen(UniqueId) then
            Session.LogMessage('0000ROV', UniqueIdTooLongTelemetryErr,
                Verbosity::Error, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', ExpenseAuditSubscribers.TelemetryCategory());

        exit(CopyStr(TempUniqueId, 1, MaxStrLen(UniqueId)));
    end;
}