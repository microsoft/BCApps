// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

using System.Agents;
using System.AI;

codeunit 149047 "Agent Test Consumption"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    procedure GetCopilotCreditsForEnvironment(PeriodStartDate: Date): Decimal
    begin
        exit(GetCopilotCreditsForEnvironment(PeriodStartDate, DT2Date(CurrentDateTime())));
    end;

    procedure GetCopilotCreditsForEnvironment(PeriodStartDate: Date; PeriodEndDate: Date): Decimal
    var
        AgentTestConsumptionLog: Record "Agent Test Consumption Log";
    begin
        AgentTestConsumptionLog.SetFilter(SystemCreatedAt, '>=%1&<=%2', CreateDateTime(PeriodStartDate, 0T), CreateDateTime(PeriodEndDate, 235959.999T));
        exit(SumCopilotCredits(AgentTestConsumptionLog));
    end;

    procedure GetCopilotCreditsForCurrentCompany(PeriodStartDate: Date): Decimal
    begin
        exit(GetCopilotCreditsForCurrentCompany(PeriodStartDate, DT2Date(CurrentDateTime())));
    end;

    procedure GetCopilotCreditsForCurrentCompany(PeriodStartDate: Date; PeriodEndDate: Date): Decimal
    var
        AgentTestConsumptionLog: Record "Agent Test Consumption Log";
    begin
        AgentTestConsumptionLog.SetRange(Company, CompanyName());
        AgentTestConsumptionLog.SetFilter(SystemCreatedAt, '>=%1&<=%2', CreateDateTime(PeriodStartDate, 0T), CreateDateTime(PeriodEndDate, 235959.999T));
        exit(SumCopilotCredits(AgentTestConsumptionLog));
    end;

    procedure GetSuiteCreditsForEnvironment(TestSuiteCode: Code[100]; PeriodStartDate: Date): Decimal
    begin
        exit(GetSuiteCreditsForEnvironment(TestSuiteCode, PeriodStartDate, DT2Date(CurrentDateTime())));
    end;

    procedure GetSuiteCreditsForEnvironment(TestSuiteCode: Code[100]; PeriodStartDate: Date; PeriodEndDate: Date): Decimal
    var
        AgentTestConsumptionLog: Record "Agent Test Consumption Log";
    begin
        AgentTestConsumptionLog.SetRange("Test Suite Code", TestSuiteCode);
        AgentTestConsumptionLog.SetFilter(SystemCreatedAt, '>=%1&<=%2', CreateDateTime(PeriodStartDate, 0T), CreateDateTime(PeriodEndDate, 235959.999T));
        exit(SumCopilotCredits(AgentTestConsumptionLog));
    end;

    procedure GetSuiteCreditsForCurrentCompany(TestSuiteCode: Code[100]; PeriodStartDate: Date): Decimal
    begin
        exit(GetSuiteCreditsForCurrentCompany(TestSuiteCode, PeriodStartDate, DT2Date(CurrentDateTime())));
    end;

    procedure GetSuiteCreditsForCurrentCompany(TestSuiteCode: Code[100]; PeriodStartDate: Date; PeriodEndDate: Date): Decimal
    var
        AgentTestConsumptionLog: Record "Agent Test Consumption Log";
    begin
        AgentTestConsumptionLog.SetRange("Test Suite Code", TestSuiteCode);
        AgentTestConsumptionLog.SetRange(Company, CompanyName());
        AgentTestConsumptionLog.SetFilter(SystemCreatedAt, '>=%1&<=%2', CreateDateTime(PeriodStartDate, 0T), CreateDateTime(PeriodEndDate, 235959.999T));
        exit(SumCopilotCredits(AgentTestConsumptionLog));
    end;

    /// <summary>
    /// When the new AI consumption model is active, AI credits are calculated after the consumption is reported, so the credits
    /// logged when the agent task finished can still be 0. The latest credits are therefore read once for each logged task.
    /// These totals cover retained consumption and can decrease as history expires.
    /// </summary>
    local procedure SumCopilotCredits(var AgentTestConsumptionLog: Record "Agent Test Consumption Log"): Decimal
    var
        AgentConsumptionOverview: Codeunit "Agent Consumption Overview";
        CopilotQuota: Codeunit "Copilot Quota";
        PreviousAgentTaskId: BigInteger;
        CopilotCredits: Decimal;
    begin
        if not CopilotQuota.IsV2ConsumptionActive() then begin
            AgentTestConsumptionLog.CalcSums("Copilot Credits");
            exit(AgentTestConsumptionLog."Copilot Credits");
        end;

        // A task can be logged more than once, and the live credits are the task total, so each task is counted only once.
        AgentTestConsumptionLog.SetCurrentKey("Agent Task ID");
        AgentTestConsumptionLog.SetLoadFields("Agent Task ID");
        PreviousAgentTaskId := 0;
        if AgentTestConsumptionLog.FindSet() then
            repeat
                if AgentTestConsumptionLog."Agent Task ID" <> PreviousAgentTaskId then begin
                    CopilotCredits += AgentConsumptionOverview.GetCopilotCreditsConsumed(AgentTestConsumptionLog."Agent Task ID");
                    PreviousAgentTaskId := AgentTestConsumptionLog."Agent Task ID";
                end;
            until AgentTestConsumptionLog.Next() = 0;

        exit(CopilotCredits);
    end;

}
