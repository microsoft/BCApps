// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Agents;
using System.Environment;
using System.Security.AccessControl;

codeunit 3303 "PA V2 Readiness"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "PA V2 Readiness Reply" = rd;

    internal procedure Refresh(var TempCompanyReadiness: Record "PA V2 Company Readiness" temporary)
    var
        TempInventory: Record "PA V2 Company Readiness" temporary;
        PayablesAgents: Dictionary of [Guid, Boolean];
        MappedEnabledAgents: Dictionary of [Guid, Boolean];
        SelectedCompany: Text[30];
        SavedView: Text;
    begin
        RequireManageAllAgentsPermission();
        InitializeCompanies(TempInventory);
        LoadPayablesAgents(PayablesAgents, MappedEnabledAgents);
        CountActiveAgents(TempInventory, PayablesAgents, MappedEnabledAgents);
        RequireAllEnabledAgentsMapped(MappedEnabledAgents);
        CountOpenTasks(TempInventory);

        SelectedCompany := TempCompanyReadiness."Company Name";
        SavedView := TempCompanyReadiness.GetView(false);
        TempCompanyReadiness.Copy(TempInventory, true);
        TempCompanyReadiness.SetView(SavedView);
        if not TempCompanyReadiness.Get(SelectedCompany) then
            if TempCompanyReadiness.FindFirst() then;
    end;

    local procedure RequireManageAllAgentsPermission()
    var
        AgentSystemPermissions: Codeunit "Agent System Permissions";
    begin
        if not AgentSystemPermissions.CurrentUserHasCanManageAllAgentsInAllCompaniesPermission() then
            Error(ManageAllAgentsPermissionRequiredErr);
    end;

    local procedure InitializeCompanies(var TempCompanyReadiness: Record "PA V2 Company Readiness" temporary)
    var
        [SecurityFiltering(SecurityFilter::Disallowed)]
        Company: Record Company;
    begin
        if not Company.ReadPermission() then
            Error(SourceNotReadableErr, Company.TableCaption());

        Company.SetLoadFields(Name);
        if Company.FindSet() then
            repeat
                TempCompanyReadiness.Init();
                TempCompanyReadiness."Company Name" := Company.Name;
                TempCompanyReadiness.Insert();
            until Company.Next() = 0;
    end;

    local procedure LoadPayablesAgents(var PayablesAgents: Dictionary of [Guid, Boolean]; var MappedEnabledAgents: Dictionary of [Guid, Boolean])
    var
        [SecurityFiltering(SecurityFilter::Disallowed)]
        User: Record User;
        [SecurityFiltering(SecurityFilter::Disallowed)]
        Agent: Record Agent;
        IsEnabled: Boolean;
    begin
        if not User.ReadPermission() then
            Error(SourceNotReadableErr, User.TableCaption());
        if not Agent.ReadPermission() then
            Error(SourceNotReadableErr, Agent.TableCaption());

        User.SetLoadFields("User Security ID");
        if User.FindSet() then
            repeat
                if Agent.Get(User."User Security ID") then
                    if Agent."Agent Metadata Provider" = "Agent Metadata Provider"::"Payables Agent" then begin
                        IsEnabled := Agent.State = Agent.State::Enabled;
                        PayablesAgents.Add(Agent."User Security ID", IsEnabled);
                        if IsEnabled then
                            MappedEnabledAgents.Add(Agent."User Security ID", false);
                    end;
            until User.Next() = 0;
    end;

    local procedure CountActiveAgents(var TempCompanyReadiness: Record "PA V2 Company Readiness" temporary; PayablesAgents: Dictionary of [Guid, Boolean]; var MappedEnabledAgents: Dictionary of [Guid, Boolean])
    var
        [SecurityFiltering(SecurityFilter::Disallowed)]
        PayablesAgentSetup: Record "Payables Agent Setup";
        IsEnabled: Boolean;
    begin
        if TempCompanyReadiness.FindSet() then
            repeat
                PayablesAgentSetup.Reset();
                if not PayablesAgentSetup.ChangeCompany(TempCompanyReadiness."Company Name") then
                    Error(CompanyNotReadableErr, TempCompanyReadiness."Company Name");
                if not PayablesAgentSetup.ReadPermission() then
                    Error(CompanyNotReadableErr, TempCompanyReadiness."Company Name");

                PayablesAgentSetup.SetLoadFields("User Security Id");
                if PayablesAgentSetup.FindFirst() then
                    if PayablesAgents.Get(PayablesAgentSetup."User Security Id", IsEnabled) and IsEnabled then begin
                        if MappedEnabledAgents.Get(PayablesAgentSetup."User Security Id") then
                            Error(AmbiguousAgentMappingErr, PayablesAgentSetup."User Security Id");
                        TempCompanyReadiness."Active Agents" += 1;
                        TempCompanyReadiness.Modify();
                        MappedEnabledAgents.Set(PayablesAgentSetup."User Security Id", true);
                    end;
            until TempCompanyReadiness.Next() = 0;
    end;

    local procedure RequireAllEnabledAgentsMapped(MappedEnabledAgents: Dictionary of [Guid, Boolean])
    var
        AgentUserSecurityId: Guid;
        IsMapped: Boolean;
    begin
        foreach AgentUserSecurityId in MappedEnabledAgents.Keys() do begin
            MappedEnabledAgents.Get(AgentUserSecurityId, IsMapped);
            if not IsMapped then
                Error(EnabledAgentNotMappedErr, AgentUserSecurityId);
        end;
    end;

    local procedure CountOpenTasks(var TempCompanyReadiness: Record "PA V2 Company Readiness" temporary)
    var
        Reply: Record "PA V2 Readiness Reply";
        TaskInventory: Codeunit "PA V2 Task Inventory";
        RequestId: Guid;
        Deadline: DateTime;
    begin
        RequestId := CreateGuid();
        Deadline := CurrentDateTime() + 120000;
        if TempCompanyReadiness.FindSet() then
            repeat
                if TempCompanyReadiness."Company Name" = CompanyName() then
                    TaskInventory.CountCurrentCompany(TempCompanyReadiness."Open Tasks", TempCompanyReadiness."Awaiting Attention")
                else begin
                    GetCompanyReply(RequestId, TempCompanyReadiness."Company Name", Deadline, Reply);
                    TempCompanyReadiness."Open Tasks" := Reply."Open Tasks";
                    TempCompanyReadiness."Awaiting Attention" := Reply."Awaiting Attention";
                end;
                TempCompanyReadiness.Modify();
            until TempCompanyReadiness.Next() = 0;

        Reply.SetRange("Request ID", RequestId);
        Reply.SetRange("User Security ID", UserSecurityId());
        Reply.DeleteAll();
    end;

    // Agent Task is filtered by the NST session company even for all-company administrators.
    local procedure GetCompanyReply(RequestId: Guid; TargetCompany: Text[30]; Deadline: DateTime; var Reply: Record "PA V2 Readiness Reply")
    var
        Parameters: Record "PA V2 Readiness Reply";
        WorkerSessionId: Integer;
        Remaining: Duration;
    begin
        Remaining := Deadline - CurrentDateTime();
        if Remaining <= 0 then
            Error(CompanyInventoryTimeoutErr, TargetCompany);
        Parameters."Request ID" := RequestId;
        Parameters."User Security ID" := UserSecurityId();
        Parameters."Company Name" := TargetCompany;
        if not Session.StartSession(WorkerSessionId, Codeunit::"PA V2 Task Inventory", TargetCompany, Parameters, Remaining) then
            Error(CompanyInventoryFailedErr, TargetCompany);
        while Session.IsSessionActive(WorkerSessionId) do begin
            if CurrentDateTime() >= Deadline then
                Error(CompanyInventoryTimeoutErr, TargetCompany);
            Sleep(100);
        end;

        Reply.ReadIsolation := IsolationLevel::ReadCommitted;
        if not Reply.Get(RequestId, TargetCompany) then
            Error(CompanyInventoryFailedErr, TargetCompany);
        Reply.TestField("User Security ID", UserSecurityId());
    end;

    var
        ManageAllAgentsPermissionRequiredErr: Label 'You must have permission to manage all agents in all companies to refresh Payables Agent V2 readiness.';
        SourceNotReadableErr: Label 'Payables Agent V2 readiness cannot be refreshed because %1 is not fully readable.', Comment = '%1 = table caption';
        CompanyNotReadableErr: Label 'Payables Agent V2 readiness cannot be refreshed because company %1 is not readable.', Comment = '%1 = company name';
        EnabledAgentNotMappedErr: Label 'Enabled Payables Agent %1 is not mapped to any company setup. Payables Agent V2 readiness cannot be calculated.', Comment = '%1 = agent user security ID';
        AmbiguousAgentMappingErr: Label 'Enabled Payables Agent %1 is linked to more than one company setup. Readiness cannot be calculated.', Comment = '%1 = agent user security ID';
        CompanyInventoryFailedErr: Label 'The task inventory did not complete for company %1. No counts were refreshed.', Comment = '%1 = company name';
        CompanyInventoryTimeoutErr: Label 'The task inventory timed out while checking company %1. No counts were refreshed.', Comment = '%1 = company name';
}
