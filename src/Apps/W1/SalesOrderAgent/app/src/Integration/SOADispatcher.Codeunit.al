// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

#pragma warning disable AS0007
namespace Microsoft.Agent.SalesOrderAgent;

using System.Agents;
using System.AI;
using System.Azure.Identity;
using System.Environment;
using System.Telemetry;
using System.Utilities;

codeunit 4586 "SOA Dispatcher"
{
    Access = Internal;
    TableNo = "SOA Setup";
    InherentEntitlements = X;
    InherentPermissions = X;

    var
        SOAImpl: Codeunit "SOA Impl";
        SOASetupCU: Codeunit "SOA Setup";
        FeatureTelemetry: Codeunit "Feature Telemetry";
        TelemetryAgentNotEnabledLbl: Label 'Sales order agent is not enabled', Locked = true;
        TelemetryAgentCapabilityNotEnabledLbl: Label 'Sales order agent capability is not enabled', Locked = true;
        TelemetryAgentEmailMonitoringNotEnabledLbl: Label 'Sales order agent email monitoring is not enabled', Locked = true;
        TelemetryRetrieveEmailsSuccessLbl: Label 'Emails retrieved successfully', Locked = true;
        TelemetryRetrieveEmailsFailedLbl: Label 'Emails failed to be retrieved', Locked = true;
        TelemetrySendEmailRepliesSuccessLbl: Label 'Email replies sent successfully', Locked = true;
        TelemetrySendEmailRepliesFailedLbl: Label 'Email replies failed to be sent', Locked = true;
        TelemetryUnattendedCheckFailedLbl: Label 'Failed to check whether the sales order agent is unattended', Locked = true;

    trigger OnRun()
    begin
        RunSOAgent(Rec);
    end;

    procedure RunSOAgent(Setup: Record "SOA Setup")
    var
        SOATask: Record "SOA Task";
        SOAEmailSetup: Codeunit "SOA Email Setup";
        CopilotQuota: Codeunit "Copilot Quota";
        SOASendReplies: Codeunit "SOA Send Replies";
        QuotaCanConsume: Boolean;
        RetrievalSuccess: Boolean;
        ReplySuccess: Boolean;
        TaskSuccess: Boolean;
        TelemetryDimensions: Dictionary of [Text, Text];
        LastSync: DateTime;
    begin
        // Runs first so that the check below removes the scheduled tasks of an agent it deactivates.
        DeactivateAgentIfUnattended(Setup);

        // An agent that is deactivated or archived must not keep scheduled tasks alive.
        if SOAImpl.RemoveScheduledTasksIfAgentNotActive(Setup) then
            exit;

        if not SOASetupCU.CheckSOASetupStillValid(Setup) then
            exit;

        TelemetryDimensions.Add('SOASetupId', Format(Setup.ID));

        if not CanRunTask(Setup) then
            exit;

        AddTask(SOATask);

        if not SOASetupCU.CheckSOASetupStillValid(Setup) then
            exit;

        QuotaCanConsume := CopilotQuota.CanConsume();
        if QuotaCanConsume then begin
            // Retrieve emails
            LastSync := CurrentDateTime();
            RetrievalSuccess := Codeunit.Run(Codeunit::"SOA Retrieve Emails", Setup);
            if RetrievalSuccess then
                FeatureTelemetry.LogUsage('0000NIU', SOASetupCU.GetFeatureName(), TelemetryRetrieveEmailsSuccessLbl, TelemetryDimensions)
            else
                FeatureTelemetry.LogError('0000NIV', SOASetupCU.GetFeatureName(), 'Retrieve emails', TelemetryRetrieveEmailsFailedLbl, GetLastErrorCallStack(), TelemetryDimensions);
        end;

        // Send emails
        if not SOASetupCU.CheckSOASetupStillValid(Setup) then
            exit;

        ReplySuccess := SOASendReplies.Run(Setup);
        if ReplySuccess then
            FeatureTelemetry.LogUsage('0000NIW', SOASetupCU.GetFeatureName(), TelemetrySendEmailRepliesSuccessLbl, TelemetryDimensions)
        else
            FeatureTelemetry.LogError('0000NIX', SOASetupCU.GetFeatureName(), 'Send email replies', TelemetrySendEmailRepliesFailedLbl, GetLastErrorCallStack(), TelemetryDimensions);

        TaskSuccess := (RetrievalSuccess or not QuotaCanConsume) and ReplySuccess;

        // Reschedule
        if not SOASetupCU.CheckSOASetupStillValid(Setup) then
            exit;

        SOAImpl.ScheduleSOAgent(Setup);
        Commit();


        if RetrievalSuccess then
            UpdateLastSync(Setup, LastSync);

        if TaskSuccess then
            UpdateTaskSucceeded(SOATask, SOASendReplies.GetAllSentSuccessfully());

        // Remove processed emails that are outside limit
        SOAEmailSetup.RemoveProcessedEmailsOutsideLast24hrs();
        // Remove processed tasks older than 24 hours
        SOAImpl.RemoveTaskLogsOlderThan24hrs();
    end;

    local procedure CanRunTask(var Setup: Record "SOA Setup"): Boolean
    var
        Agent: Codeunit Agent;
        AzureOpenAI: Codeunit "Azure OpenAI";
        TelemetryDimensions: Dictionary of [Text, Text];
    begin
        TelemetryDimensions.Add('SOASetupId', Format(Setup.ID));

        if not AzureOpenAI.IsEnabled(Enum::"Copilot Capability"::"Sales Order Agent", true) then begin
            FeatureTelemetry.LogError('0000NF5', SOASetupCU.GetFeatureName(), 'Sales order agent capability check', TelemetryAgentCapabilityNotEnabledLbl, GetLastErrorCallStack(), TelemetryDimensions);
            exit(false);
        end;

        // Check if the agent is enabled
        if not Agent.IsActive(Setup."User Security ID") then begin
            FeatureTelemetry.LogError('0000NDL', SOASetupCU.GetFeatureName(), 'Agent enable check', TelemetryAgentNotEnabledLbl, GetLastErrorCallStack(), TelemetryDimensions);
            exit(false);
        end;

        if not Setup."Email Monitoring" then begin
            FeatureTelemetry.LogError('0000NGL', SOASetupCU.GetFeatureName(), 'Email monitoring check', TelemetryAgentEmailMonitoringNotEnabledLbl, GetLastErrorCallStack(), TelemetryDimensions);
            exit(false);
        end;

        exit(true);
    end;

    local procedure DeactivateAgentIfUnattended(var Setup: Record "SOA Setup")
    var
        TelemetryDimensions: Dictionary of [Text, Text];
    begin
        // The outcome only changes over days, so skip the queries on most runs.
        // Nested because AL evaluates both operands of "and", and a new agent has no check time yet.
        if Setup."Last Unattended Check At" <> 0DT then
            if CurrentDateTime() - Setup."Last Unattended Check At" < 24 * 60 * 60 * 1000 then
                exit;

        // Recorded before the check, so that a persistent error is retried and logged only once per interval.
        // The commit also closes any open write transaction, which Codeunit.Run with a return value does not allow.
        if not Setup.Get(Setup.ID) then
            exit;
        Setup."Last Unattended Check At" := CurrentDateTime();
        Setup.Modify();
        Commit();

        // Isolated, so that a failure, for example missing permissions to deactivate the agent, does not stop the agent from processing emails.
        if not Codeunit.Run(Codeunit::"SOA Unattended Check", Setup) then begin
            TelemetryDimensions.Add('SOASetupId', Format(Setup.ID));
            FeatureTelemetry.LogError('0000V9B', SOASetupCU.GetFeatureName(), 'Deactivate unattended agent', TelemetryUnattendedCheckFailedLbl, GetLastErrorCallStack(), TelemetryDimensions);
        end;

        // The check can change the setup, or fail after changing it in memory, so continue with the stored version.
        if Setup.Get(Setup.ID) then;
    end;

    local procedure UpdateLastSync(var Setup: Record "SOA Setup"; DT: DateTime)
    begin
        Setup.Get(Setup.ID);
        Setup."Last Sync At" := DT;
        Setup.Modify();
        Commit();
    end;

    local procedure AddTask(var SOATask: Record "SOA Task")
    var
        AzureAdMgt: Codeunit "Azure AD Mgt.";
        EnvironmentInformation: Codeunit "Environment Information";
        UrlHelper: Codeunit "Url Helper";
    begin
        Clear(SOATask);
        SOATask.Status := SOATask.Status::"In Progress";
        if EnvironmentInformation.IsSaaSInfrastructure() then
            SOATask."Access Token Retrieved" := not AzureAdMgt.GetAccessTokenAsSecretText(UrlHelper.GetGraphUrl(), '', false).IsEmpty()
        else
            SOATask."Access Token Retrieved" := true;
        SOATask.Insert();
        Commit();
    end;

    local procedure UpdateTaskSucceeded(var SOATask: Record "SOA Task"; SendRepliesSuccessful: Boolean)
    begin
        SOATask."Send Replies Successful" := SendRepliesSuccessful;
        SOATask.Status := SOATask.Status::Succeeded;
        SOATask.Modify();
        Commit();
    end;
}