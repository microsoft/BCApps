// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Agents;
using System.Utilities;

codeunit 133319 "PADev Agent Viewer"
{
    Access = Internal;

    var
        BaseUrlKeyTok: Label 'Agent Viewer Base URL', Locked = true;
        TaskLinkTok: Label '%1/#task?agent=%2&task=%3', Locked = true;
        MissingBaseUrlErr: Label 'Set Agent Viewer Base URL on the Payables Agent Development Worksheet first.';
        InvalidBaseUrlErr: Label 'Enter an absolute HTTP or HTTPS base URL without a query or fragment.';
        MissingAgentErr: Label 'The agent for task %1 is no longer available. This run was recorded before agent IDs were saved.', Comment = '%1 = agent task ID';

    procedure GetBaseUrl(): Text
    var
        BaseUrl: Text;
    begin
        if IsolatedStorage.Get(BaseUrlKeyTok, DataScope::User, BaseUrl) then
            exit(BaseUrl);
        exit('');
    end;

    procedure SetBaseUrl(BaseUrl: Text): Text
    var
        Uri: Codeunit Uri;
    begin
        BaseUrl := BaseUrl.Trim();
        if BaseUrl = '' then begin
            if IsolatedStorage.Contains(BaseUrlKeyTok, DataScope::User) then
                IsolatedStorage.Delete(BaseUrlKeyTok, DataScope::User);
            exit('');
        end;

        if not Uri.IsWellFormedUriString(BaseUrl, Enum::UriKind::Absolute) then
            Error(InvalidBaseUrlErr);
        Uri.Init(BaseUrl);
        if not (Uri.IsHttpUrl() or Uri.IsSecureHttpUrl()) or (Uri.GetQuery() <> '') or (Uri.GetFragment() <> '') then
            Error(InvalidBaseUrlErr);
        BaseUrl := Uri.GetAbsoluteUri().TrimEnd('/');
        IsolatedStorage.Set(BaseUrlKeyTok, BaseUrl, DataScope::User);
        exit(BaseUrl);
    end;

    procedure OpenTaskLogs(ScenarioRun: Record "PADev Scenario Run")
    var
        AgentTask: Record "Agent Task";
        AgentId: Guid;
        BaseUrl: Text;
    begin
        BaseUrl := GetBaseUrl();
        if BaseUrl = '' then
            Error(MissingBaseUrlErr);
        AgentId := ScenarioRun."Agent User Security ID";
        if IsNullGuid(AgentId) then
            if AgentTask.Get(ScenarioRun."Agent Task ID") then
                if AgentTask."Company Name" = CompanyName() then
                    AgentId := AgentTask."Agent User Security ID";
        if IsNullGuid(AgentId) then
            Error(MissingAgentErr, ScenarioRun."Agent Task ID");
        Hyperlink(StrSubstNo(TaskLinkTok, BaseUrl, LowerCase(DelChr(Format(AgentId), '=', '{}')), Format(ScenarioRun."Agent Task ID", 0, 9)));
    end;
}
