// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Agents;

codeunit 3304 "PA V2 Task Inventory"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "PA V2 Readiness Reply" = RIMD;
    TableNo = "PA V2 Readiness Reply";

    trigger OnRun()
    var
        OpenTasks: Integer;
        AwaitingAttention: Integer;
    begin
        if Rec.HasFilter then
            Error(FilteredSourceErr);
        RequireRequestKeys(Rec);

        CountCurrentCompany(OpenTasks, AwaitingAttention);
        PurgeAbandonedReplies();

        Rec."Open Tasks" := OpenTasks;
        Rec."Awaiting Attention" := AwaitingAttention;
        Rec.Insert();
    end;

    internal procedure CountCurrentCompany(var OpenTasks: Integer; var AwaitingAttention: Integer)
    var
        [SecurityFiltering(SecurityFilter::Disallowed)]
        AgentTask: Record "Agent Task";
        AgentSystemPermissions: Codeunit "Agent System Permissions";
        AgentProviderCache: Dictionary of [Guid, Boolean];
    begin
        if not AgentSystemPermissions.CurrentUserHasCanManageAllAgentsInAllCompaniesPermission() then
            Error(ManageAllAgentsPermissionRequiredErr);
        if not AgentTask.ReadPermission() then
            Error(SourceNotReadableErr, AgentTask.TableCaption());

        OpenTasks := 0;
        AwaitingAttention := 0;

        AgentTask.Reset();
        AgentTask.SetFilter(Status, '<>%1&<>%2&<>%3', AgentTask.Status::Completed, AgentTask.Status::"Stopped by User", AgentTask.Status::"Stopped by System");
        AgentTask.SetLoadFields(ID, "Agent User Security ID", Status, "Needs Attention");
        if AgentTask.FindSet() then
            repeat
                if IsPayablesAgent(AgentTask."Agent User Security ID", AgentProviderCache) then begin
                    OpenTasks += 1;
                    if AgentTask."Needs Attention" then
                        AwaitingAttention += 1;
                end;
            until AgentTask.Next() = 0;
    end;

    local procedure RequireRequestKeys(ReadinessReply: Record "PA V2 Readiness Reply")
    begin
        if IsNullGuid(ReadinessReply."Request ID") then
            Error(RequestIdRequiredErr);
        if ReadinessReply."Company Name" <> CopyStr(CompanyName(), 1, MaxStrLen(ReadinessReply."Company Name")) then
            Error(CompanyMismatchErr, ReadinessReply."Company Name");
        if ReadinessReply."User Security ID" <> UserSecurityId() then
            Error(UserMismatchErr);
    end;

    local procedure IsPayablesAgent(AgentUserSecurityId: Guid; var AgentProviderCache: Dictionary of [Guid, Boolean]): Boolean
    var
        [SecurityFiltering(SecurityFilter::Disallowed)]
        Agent: Record Agent;
        IsPayablesAgentCached: Boolean;
    begin
        if AgentProviderCache.Get(AgentUserSecurityId, IsPayablesAgentCached) then
            exit(IsPayablesAgentCached);

        if not Agent.ReadPermission() then
            Error(SourceNotReadableErr, Agent.TableCaption());
        if not Agent.Get(AgentUserSecurityId) then
            Error(UnknownAgentErr, AgentUserSecurityId);

        IsPayablesAgentCached := Agent."Agent Metadata Provider" = Agent."Agent Metadata Provider"::"Payables Agent";
        AgentProviderCache.Add(AgentUserSecurityId, IsPayablesAgentCached);
        exit(IsPayablesAgentCached);
    end;

    local procedure PurgeAbandonedReplies()
    var
        ReadinessReply: Record "PA V2 Readiness Reply";
        AbandonedBefore: DateTime;
    begin
        AbandonedBefore := CreateDateTime(CalcDate('<-1D>', Today()), Time());

        ReadinessReply.SetRange("User Security ID", UserSecurityId());
        ReadinessReply.SetRange("Company Name", CopyStr(CompanyName(), 1, MaxStrLen(ReadinessReply."Company Name")));
        ReadinessReply.SetRange(SystemCreatedAt, 0DT, AbandonedBefore);
        ReadinessReply.DeleteAll();
    end;

    var
        ManageAllAgentsPermissionRequiredErr: Label 'You must have permission to manage all agents in all companies to read Payables Agent V2 task inventory.';
        SourceNotReadableErr: Label 'Payables Agent V2 task inventory cannot be counted because %1 is not readable.', Comment = '%1 = table caption';
        UnknownAgentErr: Label 'Agent task owner %1 cannot be found. Payables Agent V2 task inventory cannot be counted.', Comment = '%1 = agent user security ID';
        FilteredSourceErr: Label 'Payables Agent V2 task inventory cannot be counted from a filtered readiness reply.';
        RequestIdRequiredErr: Label 'Payables Agent V2 task inventory requires a request ID.';
        CompanyMismatchErr: Label 'Payables Agent V2 task inventory request is for company %1, which is not the current company.', Comment = '%1 = company name';
        UserMismatchErr: Label 'Payables Agent V2 task inventory request is for a different user than the current user.';
}
