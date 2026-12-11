// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.MCP;

using System.AI;
using System.Privacy;

codeunit 8379 "MCP Config Prereq Not Met" implements "MCP Config Warning"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    var
        AzureOpenAITxt: Label 'Azure OpenAI', Locked = true;
        AzureOpenAIDisabledWarningLbl: Label 'Page Tools are enabled, but Azure OpenAI access has been disallowed. Some page tools require this access to work.';
        AzureOpenAIDisabledFixLbl: Label 'Allow data movement on the Copilot & agent capabilities page, or disable Page Tools for this configuration.';

    procedure CheckForWarnings(ConfigId: Guid; var MCPConfigWarning: Record "MCP Config Warning"; var EntryNo: Integer)
    var
        MCPConfiguration: Record "MCP Configuration";
        PrivacyNotice: Codeunit "Privacy Notice";
    begin
        MCPConfiguration.GetBySystemId(ConfigId);
        if not MCPConfiguration.EnablePageTools then
            exit;

        if PrivacyNotice.GetPrivacyNoticeApprovalState(AzureOpenAITxt, false) <> Enum::"Privacy Notice Approval State"::Disagreed then
            exit;

        MCPConfigWarning.Init();
        MCPConfigWarning."Entry No." := EntryNo;
        MCPConfigWarning."Config Id" := ConfigId;
        MCPConfigWarning."Warning Type" := MCPConfigWarning."Warning Type"::"Prerequisite Not Met";
        MCPConfigWarning.Insert();
        EntryNo += 1;
    end;

    procedure WarningMessage(MCPConfigWarning: Record "MCP Config Warning"): Text
    begin
        exit(AzureOpenAIDisabledWarningLbl);
    end;

    procedure RecommendedAction(MCPConfigWarning: Record "MCP Config Warning"): Text
    begin
        exit(AzureOpenAIDisabledFixLbl);
    end;

    procedure ApplyRecommendedAction(var MCPConfigWarning: Record "MCP Config Warning")
    begin
        Page.Run(Page::"Copilot AI Capabilities");
    end;
}
