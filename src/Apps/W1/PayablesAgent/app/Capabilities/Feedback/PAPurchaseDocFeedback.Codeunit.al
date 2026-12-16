// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Purchases.Document;
using System.Environment.Configuration;
using System.Feedback;
using System.Text;
using System.Utilities;

// Feedback on the purchase documents the agent created, whichever version created them. One instance per page.
codeunit 3307 "PA Purchase Doc. Feedback"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    var
        CheckedDocument: RecordId;
        IsFeedbackAvailable: Boolean;

    internal procedure IsAvailable(PurchaseHeader: Record "Purchase Header"): Boolean
    begin
        if PurchaseHeader.RecordId() <> CheckedDocument then begin
            CheckedDocument := PurchaseHeader.RecordId();
            IsFeedbackAvailable := CanRequestFeedback(CheckedDocument);
        end;
        exit(IsFeedbackAvailable);
    end;

    internal procedure RequestFeedback(PurchaseHeader: Record "Purchase Header")
    var
        WorkItem: Codeunit "PA Work Item";
        TempBlob: Codeunit "Temp Blob";
        Feedback: Codeunit "Microsoft User Feedback";
        Base64Convert: Codeunit "Base64 Convert";
        InStream: InStream;
        SourceFileName: Text;
        ContextProperties, ContextFiles : Dictionary of [Text, Text];
    begin
        if not IsUserInitiatedFeedbackEnabled() then
            exit;
        if WorkItem.LoadByOutcome(PurchaseHeader.RecordId()) then
            if WorkItem.GetSourcePdf(TempBlob, SourceFileName) then begin
                TempBlob.CreateInStream(InStream);
                ContextFiles.Add(SourceFileName, Base64Convert.ToBase64(InStream));
            end;
        Feedback.SetIsAIFeedback(true).RequestFeedback('Payables Agent Purchase Document', 'PayablesAgent', 'Payables Agent', ContextFiles, ContextProperties);
    end;

    local procedure CanRequestFeedback(PurchaseDocument: RecordId): Boolean
    var
        AgentAccess: Codeunit "PA Agent Access";
        WorkItem: Codeunit "PA Work Item";
    begin
        if AgentAccess.IsAgentView() then
            exit(false);
        if not WorkItem.IsRegisteredOutcome(PurchaseDocument) then
            exit(false);
        exit(IsUserInitiatedFeedbackEnabled());
    end;

    local procedure IsUserInitiatedFeedbackEnabled(): Boolean
    var
        TenantFeedbackSettings: Codeunit "Tenant Feedback Settings";
    begin
        exit(TenantFeedbackSettings.GetUserInitiatedFeedbackEnabled());
    end;
}
