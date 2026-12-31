// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Agents;

// Yields loaded work items; presentation alone owns sortable page rows and formatting.
codeunit 3342 "PA Work Item Collection"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "Agent Task" = R, tabledata "PA Waiting Item" = R;

    var
        AgentTaskCandidates: Record "Agent Task";
        UnlinkedWorkItems: Record "Payables Agent Work Item";
        WaitingItems: Record "PA Waiting Item";
        AgentTaskCursor: Option NotStarted,Reading,Exhausted;
        UnlinkedCursor: Option NotStarted,Reading,Exhausted;
        WaitingCursor: Option NotStarted,Reading,Exhausted;
        Opened: Boolean;
        AgentSessionScope: Boolean;
        ShowIntake: Boolean;
        HasStateFilter: Boolean;
        ScopeState: Enum "PA Work Item State";
        CollectionNotOpenErr: Label 'Open the work item collection before enumerating it.';

    internal procedure OpenAll()
    var
        Version: Codeunit "PA V1V2 Flag";
    begin
        Opened := false;
        Clear(AgentTaskCandidates);
        Clear(UnlinkedWorkItems);
        Clear(WaitingItems);
        AgentTaskCursor := AgentTaskCursor::NotStarted;
        UnlinkedCursor := UnlinkedCursor::NotStarted;
        WaitingCursor := WaitingCursor::NotStarted;
        HasStateFilter := false;
        Clear(ScopeState);
        AgentSessionScope := InitializeTaskCandidates(AgentTaskCandidates);
        ShowIntake := not AgentSessionScope and Version.IsV2Active();
        UnlinkedWorkItems.ReadIsolation := IsolationLevel::ReadCommitted;
        UnlinkedWorkItems.SetRange("Agent Task ID", 0);
        if ShowIntake then
            UnlinkedWorkItems.SetFilter("Admission Status", '%1|%2', "PA Work Item Admission Status"::Received, "PA Work Item Admission Status"::Rejected)
        else
            UnlinkedWorkItems.SetRange("Admission Status", "PA Work Item Admission Status"::Rejected);
        UnlinkedWorkItems.SetLoadFields(SystemId);
        WaitingItems.ReadIsolation := IsolationLevel::ReadCommitted;
        WaitingItems.SetFilter("Preparation State", '%1|%2', "PA Preparation State"::New, "PA Preparation State"::NeedsAttention);
        Opened := true;
    end;

    internal procedure OpenByState(State: Enum "PA Work Item State")
    begin
        OpenAll();
        HasStateFilter := true;
        ScopeState := State;
        case State of
            "PA Work Item State"::"Pending Processing":
                WaitingItems.SetRange("Preparation State", "PA Preparation State"::New);
            "PA Work Item State"::"Needs Attention":
                WaitingItems.SetRange("Preparation State", "PA Preparation State"::NeedsAttention);
            else
                ShowIntake := false;
        end;
        if ShowIntake then begin
            UnlinkedWorkItems.SetRange("Admission Status", "PA Work Item Admission Status"::Received);
            UnlinkedWorkItems.SetRange("Admission Blocked", State = "PA Work Item State"::"Needs Attention");
        end else
            UnlinkedWorkItems.SetRange("Admission Status", "PA Work Item Admission Status"::Rejected);
    end;

    internal procedure Next(var WorkItem: Codeunit "PA Work Item"): Boolean
    begin
        if NextAccepted(WorkItem) then
            exit(true);
        exit(NextUnlinked(WorkItem));
    end;

    local procedure NextAccepted(var WorkItem: Codeunit "PA Work Item"): Boolean
    begin
        Clear(WorkItem);
        RequireOpen();
        if HasStateFilter and (ScopeState = "PA Work Item State"::Rejected) then
            exit(false);
        while MoveNextTask() do
            if WorkItem.LoadByAgentTaskId(AgentTaskCandidates.ID) then begin
                if not HasStateFilter then
                    exit(true);
                if WorkItem.GetState() = ScopeState then
                    exit(true);
            end;
        Clear(WorkItem);
        exit(false);
    end;

    local procedure NextUnlinked(var WorkItem: Codeunit "PA Work Item"): Boolean
    begin
        Clear(WorkItem);
        RequireOpen();
        if AgentSessionScope or (HasStateFilter and not ShowIntake and (ScopeState <> "PA Work Item State"::Rejected)) then
            exit(false);
        while MoveNextUnlinkedWorkItem() do
            if WorkItem.Load(UnlinkedWorkItems.SystemId) then
                if (WorkItem.GetAgentTaskId() = 0) and (not HasStateFilter or (WorkItem.GetState() = ScopeState)) then
                    exit(true);
        Clear(WorkItem);
        exit(false);
    end;

    internal procedure NextWaiting(var Waiting: Record "PA Waiting Item"): Boolean
    begin
        RequireOpen();
        if not ShowIntake or (WaitingCursor = WaitingCursor::Exhausted) then
            exit(false);
        if WaitingCursor = WaitingCursor::NotStarted then begin
            if not WaitingItems.FindSet() then
                WaitingCursor := WaitingCursor::Exhausted
            else
                WaitingCursor := WaitingCursor::Reading;
        end else
            if WaitingItems.Next() = 0 then
                WaitingCursor := WaitingCursor::Exhausted;
        if WaitingCursor = WaitingCursor::Exhausted then
            exit(false);
        Waiting := WaitingItems;
        exit(true);
    end;

    internal procedure WaitingState(Waiting: Record "PA Waiting Item"): Enum "PA Work Item State"
    begin
        if Waiting."Preparation State" = "PA Preparation State"::NeedsAttention then
            exit("PA Work Item State"::"Needs Attention");
        exit("PA Work Item State"::"Pending Processing");
    end;

    internal procedure GetCountsByState(var Counts: Dictionary of [Enum "PA Work Item State", Integer])
    var
        Candidates: Record "Agent Task";
        Unlinked: Record "Payables Agent Work Item";
        Waiting: Record "PA Waiting Item";
        WorkItem: Codeunit "PA Work Item";
        Version: Codeunit "PA V1V2 Flag";
        AgentScope: Boolean;
        State: Enum "PA Work Item State";
        Ordinal: Integer;
    begin
        Clear(Counts);
        foreach Ordinal in Enum::"PA Work Item State".Ordinals() do
            Counts.Add(Enum::"PA Work Item State".FromInteger(Ordinal), 0);

        AgentScope := InitializeTaskCandidates(Candidates);
        if Candidates.FindSet() then
            repeat
                if WorkItem.LoadByAgentTaskId(Candidates.ID) then begin
                    State := WorkItem.GetState();
                    Counts.Set(State, Counts.Get(State) + 1);
                end;
            until Candidates.Next() = 0;
        if AgentScope then
            exit;

        // Count taskless rows in SQL without loading each historical rejection or its original.
        Unlinked.ReadIsolation := IsolationLevel::ReadCommitted;
        Unlinked.SetRange("Agent Task ID", 0);
        Unlinked.SetRange("Admission Status", "PA Work Item Admission Status"::Rejected);
        Counts.Set("PA Work Item State"::Rejected, Unlinked.Count());
        if not Version.IsV2Active() then
            exit;
        Waiting.ReadIsolation := IsolationLevel::ReadCommitted;
        Unlinked.SetRange("Admission Status", "PA Work Item Admission Status"::Received);
        Unlinked.SetRange("Admission Blocked", false);
        Waiting.SetRange("Preparation State", "PA Preparation State"::New);
        State := "PA Work Item State"::"Pending Processing";
        Counts.Set(State, Counts.Get(State) + Unlinked.Count() + Waiting.Count());
        Unlinked.SetRange("Admission Blocked", true);
        Waiting.SetRange("Preparation State", "PA Preparation State"::NeedsAttention);
        State := "PA Work Item State"::"Needs Attention";
        Counts.Set(State, Counts.Get(State) + Unlinked.Count() + Waiting.Count());
    end;

    local procedure MoveNextTask(): Boolean
    begin
        case AgentTaskCursor of
            AgentTaskCursor::NotStarted:
                if AgentTaskCandidates.FindSet() then begin
                    AgentTaskCursor := AgentTaskCursor::Reading;
                    exit(true);
                end;
            AgentTaskCursor::Reading:
                if AgentTaskCandidates.Next() <> 0 then
                    exit(true);
        end;
        AgentTaskCursor := AgentTaskCursor::Exhausted;
        exit(false);
    end;

    local procedure MoveNextUnlinkedWorkItem(): Boolean
    begin
        case UnlinkedCursor of
            UnlinkedCursor::NotStarted:
                if UnlinkedWorkItems.FindSet() then begin
                    UnlinkedCursor := UnlinkedCursor::Reading;
                    exit(true);
                end;
            UnlinkedCursor::Reading:
                if UnlinkedWorkItems.Next() <> 0 then
                    exit(true);
        end;
        UnlinkedCursor := UnlinkedCursor::Exhausted;
        exit(false);
    end;

    local procedure InitializeTaskCandidates(var Candidates: Record "Agent Task"): Boolean
    var
        AgentAccess: Codeunit "PA Agent Access";
        AgentSession: Codeunit "Agent Session";
        Provider: Enum "Agent Metadata Provider";
        AgentTaskId: BigInteger;
    begin
        Clear(Candidates);
        Candidates.ReadIsolation := IsolationLevel::ReadCommitted;
        Candidates.SetRange("Company Name", CompanyName());
        Candidates.SetLoadFields(ID);
        if AgentAccess.TryGetAgentViewTaskId(AgentTaskId) then begin
            Candidates.SetRange(ID, AgentTaskId);
            exit(true);
        end;
        if AgentSession.IsAgentSession(Provider) then begin
            Candidates.SetRange(ID, 0);
            exit(true);
        end;
        exit(false);
    end;

    local procedure RequireOpen()
    begin
        if not Opened then
            Error(CollectionNotOpenErr);
    end;
}
