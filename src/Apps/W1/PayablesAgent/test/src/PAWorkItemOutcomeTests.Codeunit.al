// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Agents.PayablesAgent;

using Microsoft.Agent.PayablesAgent;
using Microsoft.Purchases.Document;

codeunit 133738 "PA Work Item Outcome Tests"
// [FEATURE] [Payables Agent] [Review]
{
    Subtype = Test;
    TestType = UnitTest;
    TestPermissions = Disabled;
    Access = Internal;

    var
        Assert: Codeunit Assert;
        Fixtures: Codeunit "PA Test Fixtures";

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure AgentDocumentsAreRecognizedUntilPosted()
    var
        AgentInvoice: Record "Purchase Header";
        OtherInvoice: Record "Purchase Header";
        WorkItem: Codeunit "PA Work Item";
    begin
        // [SCENARIO] A purchase document counts as created by the agent while it is a work item's outcome.
        // [GIVEN] An invoice registered as a work item's outcome and an invoice that is not.
        CreatePurchaseInvoice(AgentInvoice);
        RegisterAsOutcome(AgentInvoice);
        CreatePurchaseInvoice(OtherInvoice);

        // [THEN] Only the registered invoice is recognized.
        Assert.IsTrue(WorkItem.IsRegisteredOutcome(AgentInvoice.RecordId()), 'The registered outcome is an agent document');
        Assert.IsFalse(WorkItem.IsRegisteredOutcome(OtherInvoice.RecordId()), 'An ordinary invoice is not an agent document');

        // [WHEN] Posting replaces the outcome with the posted document.
        WorkItem.ReplaceOutcomeReferences(AgentInvoice.RecordId(), OtherInvoice.RecordId());

        // [THEN] The unposted invoice is no longer recognized.
        Assert.IsFalse(WorkItem.IsRegisteredOutcome(AgentInvoice.RecordId()), 'A replaced outcome is no longer an agent document');
    end;

    local procedure CreatePurchaseInvoice(var PurchaseHeader: Record "Purchase Header")
    begin
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Invoice;
        PurchaseHeader."No." := CopyStr(DelChr(Format(CreateGuid()), '=', '{}-'), 1, MaxStrLen(PurchaseHeader."No."));
        PurchaseHeader.Insert();
    end;

    local procedure RegisterAsOutcome(PurchaseHeader: Record "Purchase Header")
    var
        WorkItem: Codeunit "PA Work Item";
    begin
        Assert.IsTrue(Fixtures.ReceiveUpload('invoice.pdf', WorkItem), 'Create a work item without agent execution');
        Fixtures.SetWorkItemOutcomeForTest(WorkItem.GetId(), PurchaseHeader.RecordId());
    end;
}
