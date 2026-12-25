// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

using System;
using System.Environment;
using System.Privacy;

codeunit 7760 "Copilot Capability Install"
{
    Subtype = Install;
    InherentEntitlements = X;
    InherentPermissions = X;

    trigger OnInstallAppPerDatabase()
    begin
        RegisterCapabilities();
    end;

    var
        ChatLearnMoreLbl: Label 'https://go.microsoft.com/fwlink/?linkid=2255821', Locked = true;
        AnalyzeListLearnMoreLbl: Label 'https://go.microsoft.com/fwlink/?linkid=2252783', Locked = true;
        SummarizeLearnMoreLbl: Label 'https://go.microsoft.com/fwlink/?linkid=2284702', Locked = true;
        AutofillLearnMoreLbl: Label 'https://go.microsoft.com/fwlink/?linkid=2298223', Locked = true;

    internal procedure RegisterCapabilities()
    var
        CopilotSettings: Record "Copilot Settings";
        EnvironmentInformation: Codeunit "Environment Information";
        ALCopilotFunctions: DotNet ALCopilotFunctions;
        CurrentModuleInfo: ModuleInfo;
    begin
        if not EnvironmentInformation.IsSaaSInfrastructure() then
            exit;

        RegisterSaaSCapability(Enum::"Copilot Capability"::"Analyze List", Enum::"Copilot Availability"::"Generally Available", Enum::"Copilot Billing Type"::"Not Billed", AnalyzeListLearnMoreLbl);
        RegisterSaaSCapability(Enum::"Copilot Capability"::Autofill, Enum::"Copilot Availability"::Preview, Enum::"Copilot Billing Type"::"Not Billed", AutofillLearnMoreLbl);
        if ALCopilotFunctions.IsMicrosoftCopilotGAEnabled() then begin
            NavApp.GetCurrentModuleInfo(CurrentModuleInfo);
            if not CopilotSettings.Get(Enum::"Copilot Capability"::Chat, CurrentModuleInfo.Id()) then
                RegisterSaaSCapability(Enum::"Copilot Capability"::Chat, Enum::"Copilot Availability"::"Generally Available", Enum::"Copilot Billing Type"::"Not Billed", ChatLearnMoreLbl)
            else
                if CopilotSettings.Availability <> Enum::"Copilot Availability"::"Generally Available" then begin
                    // ModifyCapability would reactivate disabled capabilities when availability changes.
                    CopilotSettings.SetRange(Capability, Enum::"Copilot Capability"::Chat);
                    CopilotSettings.SetRange("App Id", CurrentModuleInfo.Id());
                    CopilotSettings.SetFilter(Availability, '<>%1', Enum::"Copilot Availability"::"Generally Available");
                    CopilotSettings.ModifyAll(Availability, Enum::"Copilot Availability"::"Generally Available");
                end;
        end else
            RegisterSaaSCapability(Enum::"Copilot Capability"::Chat, Enum::"Copilot Availability"::Preview, Enum::"Copilot Billing Type"::"Not Billed", ChatLearnMoreLbl);

        RegisterSaaSCapability(Enum::"Copilot Capability"::Summarize, Enum::"Copilot Availability"::Preview, Enum::"Copilot Billing Type"::"Not Billed", SummarizeLearnMoreLbl);
    end;

    local procedure RegisterSaaSCapability(Capability: Enum "Copilot Capability"; Availability: Enum "Copilot Availability"; BillingType: Enum "Copilot Billing Type"; LearnMoreUrl: Text[2048])
    var
        CopilotCapability: Codeunit "Copilot Capability";
        EnvironmentInformation: Codeunit "Environment Information";
    begin
        if EnvironmentInformation.IsSaaSInfrastructure() then
            if not CopilotCapability.IsCapabilityRegistered(Capability) then
                CopilotCapability.RegisterCapability(Capability, Availability, BillingType, LearnMoreUrl);
    end;

    [EventSubscriber(ObjectType::Page, Page::"Copilot AI Capabilities", 'OnRegisterCopilotCapability', '', false, false)]
    local procedure OnRegisterCopilotCapability()
    begin
        RegisterCapabilities();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copilot Capability", 'OnGetRequiredPrivacyNotices', '', false, false)]
    local procedure OnGetRequiredPrivacyNotices(CopilotCapability: Enum "Copilot Capability"; AppId: Guid; var RequiredPrivacyNotices: List of [Code[50]])
    var
        SystemPrivacyNoticeReg: Codeunit "System Privacy Notice Reg.";
        ModuleInfo: ModuleInfo;
        BizChatEnabled: Boolean;
        BizChatStatusKnown: Boolean;
    begin
        NavApp.GetCurrentModuleInfo(ModuleInfo);

        if AppId <> ModuleInfo.Id then
            exit;

        if CopilotCapability <> Enum::"Copilot Capability"::Chat then
            exit;

        BizChatStatusKnown := TryGetBizChatEnabled(BizChatEnabled);

        if (not BizChatStatusKnown) or BizChatEnabled then begin
            if not RequiredPrivacyNotices.Contains(SystemPrivacyNoticeReg.GetMicrosoftCopilotID()) then
                RequiredPrivacyNotices.Add(SystemPrivacyNoticeReg.GetMicrosoftCopilotID());
        end else
            if not RequiredPrivacyNotices.Contains(SystemPrivacyNoticeReg.GetMicrosoftLearnID()) then
                RequiredPrivacyNotices.Add(SystemPrivacyNoticeReg.GetMicrosoftLearnID());
    end;

    [TryFunction]
    local procedure TryGetBizChatEnabled(var BizChatEnabled: Boolean)
    var
        ALCopilotFunctions: DotNet ALCopilotFunctions;
    begin
        BizChatEnabled := ALCopilotFunctions.IsBizChatEnabled();
    end;
}