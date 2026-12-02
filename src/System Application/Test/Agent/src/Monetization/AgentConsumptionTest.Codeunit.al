// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.Test.Agents;

using System.Agents;
using System.Environment.Consumption;
using System.TestLibraries.Utilities;

codeunit 133955 "Agent Consumption Test"
{
    Subtype = Test;
    Permissions = tabledata "AI Consumption Log Entry" = i;

    var
        Assert: Codeunit "Library Assert";
        LibraryMockAgent: Codeunit "Library Mock Agent";
        OtherCompanyNameTok: Label 'Other Company', Locked = true;

    [Test]
    [TestPermissions(TestPermissions::Disabled)]
    procedure AgentAIConsumptionShowsOnlyAgentTaskEntriesOfCurrentCompany()
    var
        AgentTask: Record "Agent Task";
        AgentTaskConsumption: Record "Agent Task Consumption";
        AgentConsumptionOverview: Codeunit "Agent Consumption Overview";
        AgentAIConsumption: TestPage "Agent AI Consumption";
        AgentUserSecurityId: Guid;
    begin
        // [SCENARIO] The agent AI consumption page shows only the agent task entries of the current company
        Initialize();

        // [GIVEN] An agent with a task
        AgentUserSecurityId := CreateAgent();
        AgentTask := CreateAgentTask(AgentUserSecurityId);

        // [GIVEN] Two reported entries for the task in the current company, one not yet reported, one in another company and one without a task
        InsertConsumptionEntry(AgentUserSecurityId, AgentTask.ID, CompanyName(), 1.5);
        InsertConsumptionEntry(AgentUserSecurityId, AgentTask.ID, CompanyName(), 2.25);
        InsertConsumptionEntry(AgentUserSecurityId, AgentTask.ID, CompanyName(), 0, "AI Consumption Reporting State"::Pending);
        InsertConsumptionEntry(AgentUserSecurityId, AgentTask.ID, OtherCompanyNameTok, 10);
        InsertConsumptionEntry(AgentUserSecurityId, 0, CompanyName(), 100);

        // [WHEN] The consumption overview of the agent is redirected to the agent AI consumption page
        AgentTaskConsumption.SetRange("Agent User Security ID", AgentUserSecurityId);
        AgentAIConsumption.Trap();
        AgentConsumptionOverview.RedirectToAgentAIConsumption(AgentTaskConsumption);

        // [THEN] Only the two reported task entries of the current company are shown and totaled
        Assert.AreEqual(2, CountShownEntries(AgentAIConsumption), 'Only the reported agent task entries of the current company should be shown.');
        Assert.AreEqual(2, AgentAIConsumption.TotalEntries.AsInteger(), 'The total number of entries is wrong.');
        Assert.AreEqual(3.75, AgentAIConsumption.TotalCopilotCredits.AsDecimal(), 'The total credits should only include the shown entries.');
        AgentAIConsumption.Close();
    end;

    [Test]
    [TestPermissions(TestPermissions::Disabled)]
    procedure AgentAIConsumptionShowsOnlyEntriesOfFilteredTask()
    var
        AgentTask: Record "Agent Task";
        OtherAgentTask: Record "Agent Task";
        AgentTaskConsumption: Record "Agent Task Consumption";
        AgentConsumptionOverview: Codeunit "Agent Consumption Overview";
        AgentAIConsumption: TestPage "Agent AI Consumption";
        AgentUserSecurityId: Guid;
    begin
        // [SCENARIO] The task filter of the consumption overview is applied on the agent AI consumption page
        Initialize();

        // [GIVEN] An agent with two tasks that both consumed credits
        AgentUserSecurityId := CreateAgent();
        AgentTask := CreateAgentTask(AgentUserSecurityId);
        OtherAgentTask := CreateAgentTask(AgentUserSecurityId);
        InsertConsumptionEntry(AgentUserSecurityId, AgentTask.ID, CompanyName(), 1.5);
        InsertConsumptionEntry(AgentUserSecurityId, AgentTask.ID, CompanyName(), 2.25);
        InsertConsumptionEntry(AgentUserSecurityId, OtherAgentTask.ID, CompanyName(), 5);

        // [WHEN] The consumption overview of the first task is redirected to the agent AI consumption page
        AgentTaskConsumption.SetRange("Task ID", AgentTask.ID);
        AgentAIConsumption.Trap();
        AgentConsumptionOverview.RedirectToAgentAIConsumption(AgentTaskConsumption);

        // [THEN] Only the entries of the first task are shown and totaled
        Assert.AreEqual(2, CountShownEntries(AgentAIConsumption), 'Only the entries of the filtered task should be shown.');
        Assert.AreEqual(2, AgentAIConsumption.TotalEntriesTask.AsInteger(), 'The total number of task entries is wrong.');
        Assert.AreEqual(3.75, AgentAIConsumption.TotalTaskCredits.AsDecimal(), 'The total task credits should only include the filtered task.');
        AgentAIConsumption.Close();
    end;

    local procedure Initialize()
    begin
        LibraryMockAgent.DeleteAllAgents();
    end;

    local procedure CreateAgent(): Guid
    var
        AgentRecord: Record Agent;
        MockAgentSetup: Record "Mock Agent Setup";
        Any: Codeunit Any;
    begin
        exit(LibraryMockAgent.GetOrCreateDefaultAgent(
            AgentRecord,
            CopyStr(Any.AlphanumericText(MaxStrLen(AgentRecord."User Name")), 1, MaxStrLen(AgentRecord."User Name")),
            CopyStr(Any.AlphanumericText(MaxStrLen(AgentRecord."Display Name")), 1, MaxStrLen(AgentRecord."Display Name")),
            CopyStr(Any.AlphanumericText(MaxStrLen(MockAgentSetup.Instructions)), 1, MaxStrLen(MockAgentSetup.Instructions))));
    end;

    local procedure CreateAgentTask(AgentUserSecurityId: Guid): Record "Agent Task"
    var
        AgentTask: Record "Agent Task";
        AgentTaskBuilder: Codeunit "Agent Task Builder";
        Any: Codeunit Any;
    begin
        AgentTaskBuilder.Initialize(AgentUserSecurityId, CopyStr(Any.AlphanumericText(MaxStrLen(AgentTask.Title)), 1, MaxStrLen(AgentTask.Title)));
        exit(AgentTaskBuilder.Create(false, false));
    end;

    local procedure InsertConsumptionEntry(AgentUserSecurityId: Guid; AgentTaskId: BigInteger; EntryCompanyName: Text; Credits: Decimal)
    begin
        InsertConsumptionEntry(AgentUserSecurityId, AgentTaskId, EntryCompanyName, Credits, "AI Consumption Reporting State"::Completed);
    end;

    local procedure InsertConsumptionEntry(AgentUserSecurityId: Guid; AgentTaskId: BigInteger; EntryCompanyName: Text; Credits: Decimal; ReportingState: Enum "AI Consumption Reporting State")
    var
        AIConsumptionLogEntry: Record "AI Consumption Log Entry";
    begin
        AIConsumptionLogEntry.SystemId := CreateGuid();
        AIConsumptionLogEntry."Consumption DateTime" := CurrentDateTime();
        AIConsumptionLogEntry."Executing User Security Id" := AgentUserSecurityId;
        AIConsumptionLogEntry."Agent Task Id" := AgentTaskId;
        AIConsumptionLogEntry."Company Name" := CopyStr(EntryCompanyName, 1, MaxStrLen(AIConsumptionLogEntry."Company Name"));
        AIConsumptionLogEntry."AI Credits" := Credits;
        AIConsumptionLogEntry."Reporting State" := ReportingState;
        AIConsumptionLogEntry.Insert(false, true);
    end;

    local procedure CountShownEntries(var AgentAIConsumption: TestPage "Agent AI Consumption") EntriesCount: Integer
    begin
        if not AgentAIConsumption.First() then
            exit(0);

        repeat
            EntriesCount += 1;
        until not AgentAIConsumption.Next();
    end;
}
