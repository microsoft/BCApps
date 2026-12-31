// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Agents;
using System.Agents.TaskPane;

codeunit 3327 "PA Work Item Upload" implements "PA Source"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    var
        SelectFileLbl: Label 'Select file';
        PdfFileFilterLbl: Label 'PDF Files (*.pdf)|*.pdf';

    procedure GetDocuments(Context: Codeunit "PA Get Documents Context")
    var
        FileName: Text;
        Content: InStream;
    begin
        Context.GetUpload(FileName, Content);
        Context.AddPdf(FileName, Content);
    end;

    procedure OpenOriginal(WorkItem: Codeunit "PA Work Item")
    var
        Presentation: Codeunit "PA Work Item Presentation";
    begin
        Presentation.OpenSourcePdf(WorkItem);
    end;

    internal procedure UploadInvoiceWithAgent(): Boolean
    var
        WorkItemId: Guid;
    begin
        exit(UploadInvoiceWithAgent(WorkItemId));
    end;

    internal procedure UploadInvoiceWithAgent(var WorkItemId: Guid): Boolean
    var
        PayablesAgent: Codeunit "Payables Agent Metadata";
        PAAgentAccess: Codeunit "PA Agent Access";
        PASetupUpdate: Codeunit "PA Setup Update";
        WorkItemIntake: Codeunit "PA Work Item Intake";
        PATelemetry: Codeunit "PA Telemetry";
        PATrialGuide: Page "PA Trial Guide";
        FileName: Text;
        InStream: InStream;
        AlreadyActivated: Boolean;
        AgentExistInEnvironment: Boolean;
    begin
        Clear(WorkItemId);
        if not PAAgentAccess.CanShowAgentActions() then
            exit(false);
        if not UploadIntoStream(SelectFileLbl, '', PdfFileFilterLbl, FileName, InStream) then
            exit(false);

        AgentExistInEnvironment := PayablesAgent.PayablesAgentExistsAcrossAllCompanies();
        PASetupUpdate.EnsureActivated(AlreadyActivated);
        WorkItemId := WorkItemIntake.ReceivePdf(FileName, InStream);
        PATelemetry.LogInvoiceUploaded();

        if not AgentExistInEnvironment then begin
            Commit();
            PATrialGuide.RunModal();
        end;

        ShowTaskPane();
        exit(true);
    end;

    local procedure ShowTaskPane()
    var
        Agent: Record Agent;
        PASetup: Codeunit "PA Setup";
        TaskPane: Codeunit "Task Pane";
    begin
        if not PASetup.TryFindAgent(Agent) then
            exit;

        // An archived agent is not resolvable in the task pane, so its card remains the audit entry point.
        if Agent.Substate = Agent.Substate::Archived then begin
            Agent.SetRecFilter();
            Page.Run(Page::"Agent Card", Agent);
            exit;
        end;

        TaskPane.ShowAgent(Agent."User Security ID");
    end;
}
