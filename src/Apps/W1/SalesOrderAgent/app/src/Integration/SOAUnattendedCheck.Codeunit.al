// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

#pragma warning disable AS0007
namespace Microsoft.Agent.SalesOrderAgent;

using System.Agents;
using System.Security.User;
using System.Telemetry;

codeunit 4583 "SOA Unattended Check"
{
    Access = Internal;
    TableNo = "SOA Setup";
    InherentEntitlements = X;
    InherentPermissions = X;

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
        NoRecentUserLogin: Boolean;
    begin
        // Decide only on stored data, so that a caller can't skip a condition by changing the record it passes in.
        if not Setup.Get(Setup.ID) then
            exit;

        if not SOASetupCU.IsAgentActive(Setup."User Security ID") then
            exit;

        InactivityPeriodStart := CreateDateTime(Today() - SOASetupCU.GetUnattendedPeriodDays(), Time());

        // Only interactive (user and device) sessions update the login information of the company.
        NoRecentUserLogin := not UserLoginTimeTracker.AnyUserLoggedInSinceDate(DT2Date(InactivityPeriodStart));
        if not NoRecentUserLogin then begin
            // Without email monitoring, the agent only works on tasks that users create, and costs nothing while idle.
            if not Setup."Email Monitoring" then
                exit;
            if Setup."Activated At" >= InactivityPeriodStart then
                exit;
            if ItemAvailabilityCheckedSince(Setup, InactivityPeriodStart) then
                exit;
        end;

        Agent.Deactivate(Setup."User Security ID");
        Setup.Get(Setup.ID);
        Setup."Auto-Deactivated At" := CurrentDateTime();
        // On reactivation, the setup page counts the waiting emails from "Earliest Sync At" and, if the user agrees to process them,
        // retrieves emails from "Activated At". Aligning both makes the agent process exactly the emails the user was asked about.
        // An earlier "Activated At" also keeps the auto-deactivation notification visible until the agent is activated again.
        if Setup."Earliest Sync At" <> 0DT then
            Setup."Activated At" := Setup."Earliest Sync At"
        else
            Setup."Activated At" := Setup."Auto-Deactivated At";
        Setup.Modify();

        TelemetryDimensions.Add('SOASetupId', Format(Setup.ID));
        TelemetryDimensions.Add('NoRecentUserLogin', Format(NoRecentUserLogin, 0, 9));
        FeatureTelemetry.LogUsage('0000V9A', SOASetupCU.GetFeatureName(), TelemetryAgentDeactivatedUnattendedLbl, TelemetryDimensions);
    end;

    local procedure ItemAvailabilityCheckedSince(Setup: Record "SOA Setup"; FromDateTime: DateTime): Boolean
    var
        AgentTask: Record "Agent Task";
        AgentTaskTimelineStep: Record "Agent Task Timeline Step";
    begin
        // Timeline steps cannot be filtered by agent, and without a task filter the platform reads all steps of the company.
        AgentTask.SetLoadFields(ID);
        AgentTask.SetRange("Agent User Security ID", Setup."User Security ID");
        AgentTask.SetFilter("Last Log Entry Timestamp", '>=%1', FromDateTime);
        AgentTask.Ascending(false);
        if not AgentTask.FindSet() then
            exit(false);

        AgentTaskTimelineStep.SetRange("Primary Page ID", Page::"SOA Multi Items Availability");
        AgentTaskTimelineStep.SetFilter(SystemModifiedAt, '>=%1', FromDateTime);
        repeat
            AgentTaskTimelineStep.SetRange("Task ID", AgentTask.ID);
            if not AgentTaskTimelineStep.IsEmpty() then
                exit(true);
        until AgentTask.Next() = 0;
        exit(false);
    end;
}
