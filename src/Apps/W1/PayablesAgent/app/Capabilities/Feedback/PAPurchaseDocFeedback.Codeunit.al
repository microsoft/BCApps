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

codeunit 3307 "PA Purchase Doc. Feedback"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    var
        PATelemetry: Codeunit "PA Telemetry";
        CheckedDocument: RecordId;
        IsFeedbackAvailable: Boolean;
        FeedbackNotAvailableMsg: Label 'Feedback on Payables Agent is not available for this document.', Comment = 'Payables Agent is a term, and should not be translated.';

    internal procedure IsAvailable(PurchaseHeader: Record "Purchase Header"): Boolean
    var
        AgentAccess: Codeunit "PA Agent Access";
        TenantFeedbackSettings: Codeunit "Tenant Feedback Settings";
        AgentActive, FeedbackEnabled : Boolean;
    begin
        if PurchaseHeader.RecordId() = CheckedDocument then
            exit(IsFeedbackAvailable);
        CheckedDocument := PurchaseHeader.RecordId();
        IsFeedbackAvailable := false;
        if not IsAgentDocument(CheckedDocument) then
            exit(false);
        AgentActive := AgentAccess.IsAgentActive();
        FeedbackEnabled := TenantFeedbackSettings.GetUserInitiatedFeedbackEnabled();
        PATelemetry.LogPurchaseDocumentFeedbackAvailability(CheckedDocument.TableNo(), AgentActive, FeedbackEnabled);
        IsFeedbackAvailable := AgentActive and FeedbackEnabled;
        exit(IsFeedbackAvailable);
    end;

    internal procedure RequestFeedback(PurchaseHeader: Record "Purchase Header")
    var
        WorkItem: Codeunit "PA Work Item";
        TempBlob: Codeunit "Temp Blob";
        Feedback: Codeunit "Microsoft User Feedback";
        Base64Convert: Codeunit "Base64 Convert";
        TenantFeedbackSettings: Codeunit "Tenant Feedback Settings";
        InStream: InStream;
        SourceFileName: Text;
        ContextProperties, ContextFiles : Dictionary of [Text, Text];
    begin
        if not CanRequestFeedback(PurchaseHeader.RecordId()) then begin
            Clear(CheckedDocument);
            Message(FeedbackNotAvailableMsg);
            exit;
        end;
        if TenantFeedbackSettings.GetFeedbackAttachmentsEnabled() then
            if WorkItem.LoadByOutcome(PurchaseHeader.RecordId()) then
                if WorkItem.GetSourcePdf(TempBlob, SourceFileName) then begin
                    TempBlob.CreateInStream(InStream);
                    ContextFiles.Add(SourceFileName, Base64Convert.ToBase64(InStream));
                end;
        PATelemetry.LogPurchaseDocumentFeedbackRequested(PurchaseHeader.RecordId().TableNo(), ContextFiles.Count() > 0);
        Feedback.SetIsAIFeedback(true).RequestFeedback('Payables Agent Purchase Document', 'PayablesAgent', 'Payables Agent', ContextFiles, ContextProperties);
    end;

    local procedure CanRequestFeedback(PurchaseDocument: RecordId): Boolean
    var
        AgentAccess: Codeunit "PA Agent Access";
        TenantFeedbackSettings: Codeunit "Tenant Feedback Settings";
    begin
        if not IsAgentDocument(PurchaseDocument) then
            exit(false);
        if not AgentAccess.IsAgentActive() then
            exit(false);
        exit(TenantFeedbackSettings.GetUserInitiatedFeedbackEnabled());
    end;

    local procedure IsAgentDocument(PurchaseDocument: RecordId): Boolean
    var
        AgentAccess: Codeunit "PA Agent Access";
        WorkItem: Codeunit "PA Work Item";
    begin
        if AgentAccess.IsAgentView() then
            exit(false);
        exit(WorkItem.IsRegisteredOutcome(PurchaseDocument));
    end;
}
