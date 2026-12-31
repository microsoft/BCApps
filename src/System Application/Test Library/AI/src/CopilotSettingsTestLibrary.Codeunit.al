// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.TestLibraries.AI;

using System.AI;

codeunit 132934 "Copilot Settings Test Library"
{
    Permissions = tabledata "Copilot Settings" = rimd;

    var
        CopilotSettings: Record "Copilot Settings";

    procedure FindFirst(): Boolean
    begin
        CopilotSettings.SetAutoCalcFields("App Publisher");
        exit(CopilotSettings.FindFirst());
    end;

    procedure GetCapability(): Enum "Copilot Capability"
    begin
        exit(CopilotSettings."Capability");
    end;

    /// <summary>
    /// Gets the display name for a Copilot capability and app.
    /// </summary>
    /// <param name="Capability">The Copilot capability.</param>
    /// <param name="AppId">The application ID that registered the capability.</param>
    /// <returns>The display name of the Copilot capability.</returns>
    procedure GetCapabilityDisplayName(Capability: Enum "Copilot Capability"; AppId: Guid): Text
    var
        TempCopilotSettings: Record "Copilot Settings" temporary;
    begin
        TempCopilotSettings.Capability := Capability;
        TempCopilotSettings."App Id" := AppId;
        exit(TempCopilotSettings.GetCapabilityDisplayName());
    end;

    procedure GetAppId(): Guid
    begin
        exit(CopilotSettings."App ID");
    end;

    procedure RegisterSystemCapabilities()
    var
        CopilotCapabilityInstall: Codeunit "Copilot Capability Install";
    begin
        CopilotCapabilityInstall.RegisterCapabilities();
    end;

    procedure FindCapability(Capability: Enum "Copilot Capability"): Boolean
    begin
        CopilotSettings.Reset();
        CopilotSettings.SetRange(Capability, Capability);
        exit(CopilotSettings.FindFirst());
    end;

    procedure Get(Capability: Enum "Copilot Capability"; AppId: Guid)
    begin
        CopilotSettings.Reset();
        CopilotSettings.Get(Capability, AppId);
    end;

    procedure SetAvailability(Availability: Enum "Copilot Availability")
    begin
        CopilotSettings.Availability := Availability;
        CopilotSettings.Modify();
    end;

    procedure GetAvailability(): Enum "Copilot Availability"
    begin
        exit(CopilotSettings."Availability");
    end;

    procedure GetStatus(): Enum "Copilot Status"
    begin
        exit(CopilotSettings."Status");
    end;

    procedure GetLearnMoreUrl(): Text
    begin
        exit(CopilotSettings."Learn More URL");
    end;

    procedure GetPublisher(): Text
    begin
        exit(CopilotSettings."App Publisher");
    end;

    procedure GetBillingType(): Enum "Copilot Billing Type"
    begin
        exit(CopilotSettings."Billing Type");
    end;

    procedure IsEmpty(): Boolean
    begin
        exit(CopilotSettings.IsEmpty());
    end;

    procedure Reset()
    begin
        CopilotSettings.Reset();
    end;

    procedure DeleteAll()
    begin
        CopilotSettings.DeleteAll();
    end;
}