// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.TestLibraries.AI;

using System.AI;
using System.AI.Troubleshooting;

codeunit 132932 "Copilot Test Library"
{

    Permissions = tabledata "Copilot Settings" = rm;

    var
        CopilotCapability: Codeunit "Copilot Capability";

    procedure RegisterCopilotCapability(Capability: Enum "Copilot Capability")
    begin
        CopilotCapability.RegisterCapability(Capability, '');
    end;

    procedure RegisterCopilotCapability(Capability: Enum "Copilot Capability"; var CurrentModule: Guid)
    var
        ModuleInfo: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(ModuleInfo);
        CurrentModule := ModuleInfo.Id();

        CopilotCapability.RegisterCapability(Capability, '');
    end;

    procedure RegisterCopilotCapabilityWithAppId(Capability: Enum "Copilot Capability"; AppId: Guid)
    var
        CopilotSettings: Record "Copilot Settings";
        ModuleInfo: ModuleInfo;
    begin
        if CopilotSettings.Get(Capability, AppId) then
            if CopilotSettings.Status = CopilotSettings.Status::Active then
                exit
            else begin
                CopilotSettings.Status := CopilotSettings.Status::Active;
                CopilotSettings.Modify();
                exit;
            end;

        RegisterCopilotCapability(Capability);

        NavApp.GetCurrentModuleInfo(ModuleInfo);
        if CopilotSettings.Get(Capability, ModuleInfo.Id) then begin
            CopilotSettings.Rename(Capability, AppId);
            Commit();
        end;
    end;

    procedure UnregisterCopilotCapability(Capability: Enum "Copilot Capability")
    begin
        CopilotCapability.UnregisterCapability(Capability);
    end;

    procedure SetCopilotStatus(Capability: Enum "Copilot Capability"; PackageId: Guid; Status: Enum "Copilot Status")
    var
        CopilotSettings: Record "Copilot Settings";
    begin
        CopilotSettings.Get(Capability, PackageId);
        CopilotSettings.Status := Status;
        CopilotSettings.Modify();
    end;

    /// <summary>Formats a saved troubleshooting report as readable conversation text.</summary>
    /// <param name="ReportJson">The saved troubleshooting report in JSON format.</param>
    /// <returns>The formatted conversation, or a message explaining why it could not be displayed.</returns>
    procedure FormatTroubleshootingConversation(ReportJson: Text): Text
    var
        ReportFormatter: Codeunit "Troubleshooting Formatter";
    begin
        exit(ReportFormatter.FormatConversation(ReportJson));
    end;

}