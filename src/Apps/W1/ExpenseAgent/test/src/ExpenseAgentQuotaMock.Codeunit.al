// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;
using System.AI;

codeunit 148332 "Expense Agent Quota Mock" implements "Expense Agent Quota"
{
    Access = Internal;

    var
        TrialConsumptionIds: List of [Guid];
        PaidConsumptionIds: List of [Text];
        RemainingTrialQuota: Integer;
        PaidQuotaAvailable: Boolean;
        PaidQuotaCheckCount: Integer;
        TrialReportCount: Integer;
        PaidReportCount: Integer;
        LastTrialConsumptionId: Guid;
        LastTrialQuota: Integer;
        V2ReportCount: Integer;
        LastV2ConsumptionId: Guid;
        LastV2SessionId: Guid;
        LastV2InteractionId: Guid;
        LastV2PrincipalId: Guid;
        LastV2DisplayName: Text;
        LastV2Payload: Text;
        LastV2Trial: Boolean;
        LastQuotaPrincipalId: Guid;
        FailNextV2Record: Boolean;
        FailNextTrialReport: Boolean;
        ReportingFailedErr: Label 'Mock consumption reporting failed.', Locked = true;

    procedure IsTrialStarted(): Boolean
    begin
        exit(TrialConsumptionIds.Count() > 0);
    end;

    procedure GetRemainingTrialQuota(): Integer
    begin
        exit(RemainingTrialQuota);
    end;

    procedure TrialQuotaAvailable(): Boolean
    begin
        exit(RemainingTrialQuota > 0);
    end;

    procedure CanConsumePaidQuota(): Boolean
    begin
        PaidQuotaCheckCount += 1;
        exit(PaidQuotaAvailable);
    end;

    procedure IsConsumptionLogged(UniqueId: Text[1024]): Boolean
    begin
        exit(PaidConsumptionIds.Contains(UniqueId));
    end;

    procedure CanConsumePaidQuota(ConsumptionEntraPrincipalId: Guid): Boolean
    begin
        LastQuotaPrincipalId := ConsumptionEntraPrincipalId;
        PaidQuotaCheckCount += 1;
        exit(PaidQuotaAvailable);
    end;

    procedure ReportTrialConsumption(ConsumptionId: Guid; Quota: Integer)
    begin
        TrialReportCount += 1;
        LastTrialConsumptionId := ConsumptionId;
        LastTrialQuota := Quota;
        if FailNextTrialReport then begin
            FailNextTrialReport := false;
            Error(ReportingFailedErr);
        end;
        if not TrialConsumptionIds.Contains(ConsumptionId) then begin
            TrialConsumptionIds.Add(ConsumptionId);
            RemainingTrialQuota -= 1;
        end;
    end;

    procedure RecordConsumption(ConsumptionId: Guid; ConsumptionSessionId: Guid; InteractionId: Guid; ConsumptionUsagePayload: Text; ConsumptionEntraPrincipalId: Guid; ConsumptionEntraPrincipalDisplayName: Text; Description: Text; IsFeatureTrial: Boolean)
    begin
        V2ReportCount += 1;
        LastV2ConsumptionId := ConsumptionId;
        LastV2SessionId := ConsumptionSessionId;
        LastV2InteractionId := InteractionId;
        LastV2PrincipalId := ConsumptionEntraPrincipalId;
        LastV2DisplayName := ConsumptionEntraPrincipalDisplayName;
        LastV2Payload := ConsumptionUsagePayload;
        LastV2Trial := IsFeatureTrial;
        if FailNextV2Record then begin
            FailNextV2Record := false;
            Error(ReportingFailedErr);
        end;
    end;

    internal procedure FailNextReporting(TrialReporting: Boolean)
    begin
        if TrialReporting then
            FailNextTrialReport := true
        else
            FailNextV2Record := true;
    end;

    internal procedure GetV2ReportCount(): Integer
    begin
        exit(V2ReportCount);
    end;

    internal procedure GetLastV2ConsumptionId(): Guid
    begin
        exit(LastV2ConsumptionId);
    end;

    internal procedure GetLastV2Record(var ConsumptionId: Guid; var SessionId: Guid; var InteractionId: Guid; var PrincipalId: Guid; var DisplayName: Text; var Payload: Text; var IsTrial: Boolean)
    begin
        ConsumptionId := LastV2ConsumptionId;
        SessionId := LastV2SessionId;
        InteractionId := LastV2InteractionId;
        PrincipalId := LastV2PrincipalId;
        DisplayName := LastV2DisplayName;
        Payload := LastV2Payload;
        IsTrial := LastV2Trial;
    end;

    internal procedure GetLastQuotaPrincipalId(): Guid
    begin
        exit(LastQuotaPrincipalId);
    end;

    procedure LogPaidConsumption(Usage: Integer; CopilotQuotaUsageType: Enum "Copilot Quota Usage Type"; ActionsSummary: Text[1024]; ActionsDescription: Text; UniqueId: Text[1024])
    begin
        PaidReportCount += 1;
        if not PaidConsumptionIds.Contains(UniqueId) then
            PaidConsumptionIds.Add(UniqueId);
    end;

    internal procedure SetTrialQuota(Quota: Integer)
    begin
        RemainingTrialQuota := Quota;
    end;

    internal procedure SetPaidQuotaAvailable(IsAvailable: Boolean)
    begin
        PaidQuotaAvailable := IsAvailable;
    end;

    internal procedure GetPaidQuotaCheckCount(): Integer
    begin
        exit(PaidQuotaCheckCount);
    end;

    internal procedure GetTrialReportCount(): Integer
    begin
        exit(TrialReportCount);
    end;

    internal procedure GetPaidReportCount(): Integer
    begin
        exit(PaidReportCount);
    end;

    internal procedure GetLastTrialConsumptionId(): Guid
    begin
        exit(LastTrialConsumptionId);
    end;

    internal procedure GetLastTrialQuota(): Integer
    begin
        exit(LastTrialQuota);
    end;
}
