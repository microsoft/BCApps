// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Agents.PayablesAgent;

using Microsoft.Agent.PayablesAgent;
using Microsoft.Purchases.Document;
using System.Environment.Configuration;

codeunit 133737 "PA Review Parity Tests"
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
        CreatePurchaseDocument(AgentInvoice, AgentInvoice."Document Type"::Invoice);
        RegisterAsOutcome(CreateWorkItem(), AgentInvoice);
        CreatePurchaseDocument(OtherInvoice, OtherInvoice."Document Type"::Invoice);

        // [THEN] Only the registered invoice is recognized.
        Assert.IsTrue(WorkItem.IsRegisteredOutcome(AgentInvoice.RecordId()), 'The registered outcome is an agent document');
        Assert.IsFalse(WorkItem.IsRegisteredOutcome(OtherInvoice.RecordId()), 'An ordinary invoice is not an agent document');

        // [WHEN] Posting replaces the outcome with the posted document.
        WorkItem.ReplaceOutcomeReferences(AgentInvoice.RecordId(), OtherInvoice.RecordId());

        // [THEN] The unposted invoice is no longer recognized.
        Assert.IsFalse(WorkItem.IsRegisteredOutcome(AgentInvoice.RecordId()), 'A replaced outcome is no longer an agent document');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure FeedbackHiddenOnInvoiceNotCreatedByAgent()
    var
        Invoice: Record "Purchase Header";
        PurchaseInvoice: TestPage "Purchase Invoice";
    begin
        // [SCENARIO] An ordinary purchase invoice never shows the Payables Agent feedback action.
        // [GIVEN] A purchase invoice that is no work item's outcome.
        CreatePurchaseDocument(Invoice, Invoice."Document Type"::Invoice);

        // [WHEN] The user opens it.
        PurchaseInvoice.OpenView();
        PurchaseInvoice.GoToRecord(Invoice);

        // [THEN] Feedback is not offered.
        Assert.IsFalse(PurchaseInvoice.PAProvideFeedback.Visible(), 'Feedback must not show on ordinary purchase invoices');
        PurchaseInvoice.Close();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure FeedbackOnAgentInvoiceNeedsActiveAgentAndFeedbackSetting()
    var
        Invoice: Record "Purchase Header";
        PurchaseInvoice: TestPage "Purchase Invoice";
    begin
        // [SCENARIO] A purchase invoice the agent created offers feedback only while the agent is active and user-initiated feedback is enabled.
        // [GIVEN] A purchase invoice registered as a work item's outcome.
        CreatePurchaseDocument(Invoice, Invoice."Document Type"::Invoice);
        RegisterAsOutcome(CreateWorkItem(), Invoice);

        // [WHEN] The user opens it.
        PurchaseInvoice.OpenView();
        PurchaseInvoice.GoToRecord(Invoice);

        // [THEN] Feedback is offered exactly when the agent is active and the tenant allows user-initiated feedback.
        Assert.AreEqual(ExpectFeedback(), PurchaseInvoice.PAProvideFeedback.Visible(), 'Feedback must follow the agent state and the feedback setting on agent invoices');
        PurchaseInvoice.Close();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure FeedbackOnCreditMemosOnlyWhenCreatedByAgent()
    var
        AgentCreditMemo: Record "Purchase Header";
        OtherCreditMemo: Record "Purchase Header";
        PurchaseCreditMemo: TestPage "Purchase Credit Memo";
    begin
        // [SCENARIO] Credit memos follow the same rule as invoices.
        // [GIVEN] A credit memo the agent created and one it did not.
        CreatePurchaseDocument(AgentCreditMemo, AgentCreditMemo."Document Type"::"Credit Memo");
        RegisterAsOutcome(CreateWorkItem(), AgentCreditMemo);
        CreatePurchaseDocument(OtherCreditMemo, OtherCreditMemo."Document Type"::"Credit Memo");

        // [WHEN] The user opens each of them.
        PurchaseCreditMemo.OpenView();
        PurchaseCreditMemo.GoToRecord(AgentCreditMemo);

        // [THEN] Only the agent's credit memo offers feedback, under the same conditions as invoices.
        Assert.AreEqual(ExpectFeedback(), PurchaseCreditMemo.PAProvideFeedback.Visible(), 'Feedback must follow the agent state and the feedback setting on agent credit memos');
        PurchaseCreditMemo.GoToRecord(OtherCreditMemo);
        Assert.IsFalse(PurchaseCreditMemo.PAProvideFeedback.Visible(), 'Feedback must not show on ordinary credit memos');
        PurchaseCreditMemo.Close();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ReadyForReviewCueOnlyForDraftReview()
    var
        PayablesAgentActivities: TestPage "Payables Agent Activities";
    begin
        // [SCENARIO] Only version 1 has drafts to review; version 2 review requests count under Need attention.
        // [GIVEN] Version 1 is active.
        Fixtures.PrepareEvaluationVersion(1);

        // [THEN] The Ready for review cue is shown.
        PayablesAgentActivities.OpenView();
        Assert.IsTrue(PayablesAgentActivities.ReadyForReview.Visible(), 'Version 1 reviews drafts');
        PayablesAgentActivities.Close();
#if not CLEAN30

        // [WHEN] Version 2 is active.
        Fixtures.PrepareEvaluationVersion(2);

        // [THEN] Only Need attention is shown.
        PayablesAgentActivities.OpenView();
        Assert.IsFalse(PayablesAgentActivities.ReadyForReview.Visible(), 'Version 2 has no drafts to review');
        Assert.IsTrue(PayablesAgentActivities.NeedAttention.Visible(), 'Version 2 review requests need attention');
        PayablesAgentActivities.Close();
#endif
    end;

    local procedure CreatePurchaseDocument(var PurchaseHeader: Record "Purchase Header"; DocumentType: Enum "Purchase Document Type")
    begin
        PurchaseHeader."Document Type" := DocumentType;
        PurchaseHeader."No." := CopyStr(DelChr(Format(CreateGuid()), '=', '{}-'), 1, MaxStrLen(PurchaseHeader."No."));
        PurchaseHeader.Insert();
    end;

    local procedure ExpectFeedback(): Boolean
    var
        AgentAccess: Codeunit "PA Agent Access";
        TenantFeedbackSettings: Codeunit "Tenant Feedback Settings";
    begin
        if not AgentAccess.IsAgentActive() then
            exit(false);
        exit(TenantFeedbackSettings.GetUserInitiatedFeedbackEnabled());
    end;

    local procedure CreateWorkItem(): Guid
    var
        WorkItem: Codeunit "PA Work Item";
    begin
        Assert.IsTrue(Fixtures.ReceiveUpload('invoice.pdf', WorkItem), 'Create a work item without agent execution');
        exit(WorkItem.GetId());
    end;

    local procedure RegisterAsOutcome(WorkItemId: Guid; PurchaseHeader: Record "Purchase Header")
    begin
        Fixtures.SetWorkItemOutcomeForTest(WorkItemId, PurchaseHeader.RecordId());
    end;
}
