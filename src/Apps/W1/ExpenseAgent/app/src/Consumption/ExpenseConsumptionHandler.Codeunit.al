// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;
using System.AI;

codeunit 6969 "Expense Consumption Handler"
{
    Access = Internal;
    Permissions = tabledata "Expense Agent Env. Consumption" = im;

    var
        ExpenseAuditSubscribers: Codeunit "Expense Audit Subscribers";
        QuotaProvider: Interface "Expense Agent Quota";
        IsQuotaProviderSet: Boolean;
        LogQuotaStartedTelemetryMsg: Label 'Started logging AI quota usage for Expense Agent. Trying to log %1 %2. Copilot Quota already exists: %3. Expense Agent Consumption already exists: %4. Trial available: %5.', Locked = true;
        PolicyEvaluationTrialSkippedTelemetryMsg: Label 'Skipped incrementing the Expense Agent feature trial for a policy evaluation operation.', Locked = true;
        UniqueIdTooLongTelemetryErr: Label 'Unique ID is for Expense Agent charge is too long. This leads to truncation, which in turn can lead to missing charging/billing.', Locked = true;
        ConsumptionVersionErr: Label 'This consumption was submitted through a different reporting version. Retry the original action.';

    internal procedure ValidateConsumptionJson(AiConsumptionRequestJson: JsonObject): Boolean
    var
        ModelJson: JsonObject;
        TempToken: JsonToken;
        SerializedValue: Text;
        UsageDimensions: List of [Text];
    begin
        UsageDimensions := AiConsumptionRequestJson.Keys();
        if UsageDimensions.Count() <> 1 then
            exit(false);
        if not AiConsumptionRequestJson.Get('model', TempToken) or not TempToken.IsObject() then
            exit(false);
        ModelJson := TempToken.AsObject();
        if not ModelJson.Get('modelResolvedName', TempToken) or not TempToken.IsValue() then
            exit(false);
        TempToken.WriteTo(SerializedValue);
        if not SerializedValue.StartsWith('"') then
            exit(false);
        if TempToken.AsValue().AsText().Trim() = '' then
            exit(false);

        exit(IsValidTokenCount(ModelJson, 'inputTokenCount') and
             IsValidTokenCount(ModelJson, 'outputTokenCount') and
             IsValidTokenCount(ModelJson, 'promptCacheReadTokenCount') and
             IsValidTokenCount(ModelJson, 'promptCacheCreationTokenCount'));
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
        UniqueId := MakeUniqueId(ConsumptionSourceType, ConsumptionSourceSystemId, Operation);
        IsTrial := TrialQuotaAvailable();

        Session.LogMessage('0000W42', StrSubstNo(LogQuotaStartedTelemetryMsg, Usage, CopilotQuotaUsageType, QuotaProvider.IsConsumptionLogged(UniqueId), ExpenseAgentEnvConsumption.Get(UniqueId), IsTrial),
            Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', ExpenseAuditSubscribers.TelemetryCategory());

        // LogAgentUserAiConsumption is idempotent, and so should be inserting in the companion table
        ExpenseAgentEnvConsumption.ReadIsolation := IsolationLevel::UpdLock;
        if not ExpenseAgentEnvConsumption.Get(UniqueId) then begin
            ExpenseAgentEnvConsumption.Init();
            ExpenseAgentEnvConsumption."Consumption Unique ID" := UniqueId;
            ExpenseAgentEnvConsumption."Expense User No." := ExpenseUserNo;
            ExpenseAgentEnvConsumption."Consumption Source Type" := ConsumptionSourceType;
            ExpenseAgentEnvConsumption."Consumption Source System ID" := ConsumptionSourceSystemId;
            ExpenseAgentEnvConsumption."Consumption Source Operation" := Operation;
            ExpenseAgentEnvConsumption."Is Feature Trial" := IsTrial;
            ExpenseAgentEnvConsumption.Insert();
        end else begin
            if ExpenseAgentEnvConsumption."V2 Consumption" then
                Error(ConsumptionVersionErr);
            IsTrial := ExpenseAgentEnvConsumption."Is Feature Trial";
        end;

        // Increment the trial count if this is a trial consumption.
        // Notice platform allows over-reporting trials, so the tenant can use a little
        // more credit without issues (we don't need to use locks or similar)
        if IsTrial then
            IncrementTrial(ExpenseAgentEnvConsumption.SystemId, Operation)
        else
            QuotaProvider.LogPaidConsumption(Usage, CopilotQuotaUsageType, ActionsSummary, ActionsDescription, UniqueId);

        exit(ExpenseAgentEnvConsumption.SystemId);
    end;

    [NonDebuggable]
    internal procedure LogAIConsumptionV2(
        AiConsumptionRequestJson: JsonObject;
        ActionsSummary: Text;
        ConsumptionSourceType: Enum "Expense Agent Cons. Source";
        ConsumptionSourceSystemId: Guid;
        Operation: Code[50];
        ExpenseUserNo: Code[20];
        AgentConversationSessionId: Guid;
        AgentTurnInteractionId: Guid;
        ExpenseUserEntraId: Guid;
        ExpenseUserDisplayName: Text): Guid
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ModelJson: JsonObject;
        ConsumptionUsageJson: JsonObject;
        ConsumptionUsagePayload: Text;
        UniqueId: Text[1024];
    begin
        ModelJson := AiConsumptionRequestJson.GetObject('model');
        if (ModelJson.GetBigInteger('inputTokenCount') = 0) and
           (ModelJson.GetBigInteger('outputTokenCount') = 0) and
           (ModelJson.GetBigInteger('promptCacheReadTokenCount') = 0) and
           (ModelJson.GetBigInteger('promptCacheCreationTokenCount') = 0)
        then
            exit;

        InitializeQuotaProvider();
        UniqueId := MakeUniqueId(ConsumptionSourceType, ConsumptionSourceSystemId, Operation);
        ExpenseAgentEnvConsumption.ReadIsolation := IsolationLevel::UpdLock;
        if not ExpenseAgentEnvConsumption.Get(UniqueId) then begin
            ExpenseAgentEnvConsumption.Init();
            ExpenseAgentEnvConsumption."Consumption Unique ID" := UniqueId;
            ExpenseAgentEnvConsumption."Expense User No." := ExpenseUserNo;
            ExpenseAgentEnvConsumption."Consumption Source Type" := ConsumptionSourceType;
            ExpenseAgentEnvConsumption."Consumption Source System ID" := ConsumptionSourceSystemId;
            ExpenseAgentEnvConsumption."Consumption Source Operation" := Operation;
            ExpenseAgentEnvConsumption."Is Feature Trial" := QuotaProvider.TrialQuotaAvailable();
            ExpenseAgentEnvConsumption."Source Company Name" := CopyStr(CompanyName(), 1, MaxStrLen(ExpenseAgentEnvConsumption."Source Company Name"));
            ExpenseAgentEnvConsumption."V2 Consumption" := true;
            ExpenseAgentEnvConsumption.Insert();
        end else
            if not ExpenseAgentEnvConsumption."V2 Consumption" then
                Error(ConsumptionVersionErr);

        if ExpenseAgentEnvConsumption."V2 Handoff Completed" then
            exit(ExpenseAgentEnvConsumption.SystemId);

        // The platform uses a separate transaction. Persist the retry ID and trial classification first.
        Commit();
        ConsumptionUsageJson.Add('model', ModelJson);
        ConsumptionUsageJson.WriteTo(ConsumptionUsagePayload);
        QuotaProvider.RecordConsumption(ExpenseAgentEnvConsumption.SystemId, AgentConversationSessionId,
            AgentTurnInteractionId, ConsumptionUsagePayload, ExpenseUserEntraId, ExpenseUserDisplayName,
            ActionsSummary, ExpenseAgentEnvConsumption."Is Feature Trial");

        if ExpenseAgentEnvConsumption."Is Feature Trial" and (Operation = 'PROCESS') then
            QuotaProvider.ReportTrialConsumption(ExpenseAgentEnvConsumption.SystemId, TrialQuota());

        ExpenseAgentEnvConsumption.GetBySystemId(ExpenseAgentEnvConsumption.SystemId);
        ExpenseAgentEnvConsumption."V2 Handoff Completed" := true;
        ExpenseAgentEnvConsumption.Modify();
        exit(ExpenseAgentEnvConsumption.SystemId);
    end;

    local procedure IsValidTokenCount(ModelJson: JsonObject; FieldName: Text): Boolean
    var
        Token: JsonToken;
        SerializedValue: Text;
        TokenCount: BigInteger;
    begin
        if not ModelJson.Get(FieldName, Token) or not Token.IsValue() then
            exit(false);
        Token.WriteTo(SerializedValue);
        if not Evaluate(TokenCount, SerializedValue, 9) then
            exit(false);
        exit(TokenCount >= 0);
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
        if OperationText.StartsWith('PE:') then begin
            Session.LogMessage('0000W43', PolicyEvaluationTrialSkippedTelemetryMsg,
                Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', ExpenseAuditSubscribers.TelemetryCategory());
            exit;
        end;

        QuotaProvider.ReportTrialConsumption(ConsumptionId, TrialQuota());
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

    [NonDebuggable]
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