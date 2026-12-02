// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

#pragma warning disable AS0007
namespace Microsoft.Agent.SalesOrderAgent;

using System.Agents;
using System.Environment.Consumption;
using System.Security.User;
using System.Telemetry;

codeunit 4583 "SOA Unattended Check"
{
    Access = Internal;
    TableNo = "SOA Setup";
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "User AI Consumption Data" = r;

    trigger OnRun()
    begin
        DeactivateAgentIfUnattended(Rec);
    end;

    var
        TelemetryAgentDeactivatedUnattendedLbl: Label 'Sales order agent deactivated because the company is unattended', Locked = true;

    local procedure DeactivateAgentIfUnattended(var Setup: Record "SOA Setup")
    var
        Agent: Codeunit Agent;
        SOASetupCU: Codeunit "SOA Setup";
        FeatureTelemetry: Codeunit "Feature Telemetry";
        UserLoginTimeTracker: Codeunit "User Login Time Tracker";
        TelemetryDimensions: Dictionary of [Text, Text];
        InactivityPeriodStart: DateTime;
        DeactivatedAt: DateTime;
        NoRecentUserLogin: Boolean;
    begin
        if not SOASetupCU.IsAgentActive(Setup."User Security ID") then
            exit;

        InactivityPeriodStart := CreateDateTime(Today() - SOASetupCU.GetUnattendedPeriodDays(), Time());

        // Only interactive (user and device) sessions update the login information of the company.
        NoRecentUserLogin := not UserLoginTimeTracker.AnyUserLoggedInSinceDate(DT2Date(InactivityPeriodStart));
        if not NoRecentUserLogin then begin
            if Setup."Activated At" >= InactivityPeriodStart then
                exit;
            if ItemAvailabilityCheckedSince(Setup, InactivityPeriodStart) then
                exit;
        end;

        Agent.Deactivate(Setup."User Security ID");
        Setup.Get(Setup.ID);
        // "Activated At" also records deactivations, like a manual deactivation does. Reactivation relies on it to
        // decide from when to process waiting emails. The same value keeps the auto-deactivation notification visible.
        DeactivatedAt := CurrentDateTime();
        Setup."Auto-Deactivated At" := DeactivatedAt;
        Setup."Activated At" := DeactivatedAt;
        Setup.Modify();

        TelemetryDimensions.Add('SOASetupId', Format(Setup.ID));
        TelemetryDimensions.Add('NoRecentUserLogin', Format(NoRecentUserLogin, 0, 9));
        FeatureTelemetry.LogUsage('0000V9A', SOASetupCU.GetFeatureName(), TelemetryAgentDeactivatedUnattendedLbl, TelemetryDimensions);
    end;

    local procedure ItemAvailabilityCheckedSince(Setup: Record "SOA Setup"; FromDateTime: DateTime): Boolean
    var
        UserAIConsumptionData: Record "User AI Consumption Data";
    begin
        // Logged by "SOA Billing" when the agent checks item availability. The unique ID ends with the operation ordinal, which, unlike captions, is language independent.
        UserAIConsumptionData.SetRange("User Id", Setup."User Security ID");
        UserAIConsumptionData.SetFilter("Consumption DateTime", '>=%1', FromDateTime);
        UserAIConsumptionData.SetFilter("Unique Id", StrSubstNo('*-%1', Format("SOA Billing Operation"::"Item Availability".AsInteger(), 0, 9)));
        exit(not UserAIConsumptionData.IsEmpty());
    end;
}
