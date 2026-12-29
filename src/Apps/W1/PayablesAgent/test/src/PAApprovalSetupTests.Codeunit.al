// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Agents.PayablesAgent;

using Microsoft.Agent.PayablesAgent;
using Microsoft.Purchases.Document;
using System.Agents;
using System.Automation;
using System.Security.AccessControl;
using System.Security.User;
using System.TestLibraries.Utilities;

codeunit 133736 "PA Approval Setup Tests"
{
    Subtype = Test;
    TestType = UnitTest;
    TestPermissions = Disabled;
    Access = Internal;

    var
        Assert: Codeunit Assert;
        Fixtures: Codeunit "PA Test Fixtures";
        LibraryDocumentApprovals: Codeunit "Library - Document Approvals";
        LibraryJobQueue: Codeunit "Library - Job Queue";
        LibraryPermissions: Codeunit "Library - Permissions";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibraryWorkflow: Codeunit "Library - Workflow";
        PAApprovalSafety: Codeunit "PA Approval Safety";
        PASetupUpdate: Codeunit "PA Setup Update";
        RecalledNotifications: Codeunit "Library - Variable Storage";
        WorkflowSetup: Codeunit "Workflow Setup";
        MissingSetupMsg: Label 'Add the agent to Approval User Setup with an approver. Otherwise its approval requests will fail.';
        UnsafeSenderErr: Label 'The agent could approve its own invoice. Remove its purchase approval limit, unlimited purchase approval, and purchaser code in Approval User Setup.';

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure V1ActivationDoesNotWarn()
    var
        Workflow: Record Workflow;
        Parameters: Codeunit "PA Setup Update Parameters";
    begin
        // [SCENARIO] V1 activation does not introduce an approval warning even with an invoice workflow.
        Initialize();

        // [GIVEN] V1 and an invoice workflow with no approval setup for the proposed sender.
        Fixtures.PrepareEvaluationVersion(1);
        LibraryWorkflow.CreateEnabledWorkflow(Workflow, WorkflowSetup.PurchaseInvoiceApprovalWorkflowCode());
        PrepareActivation(Parameters);

        // [WHEN] The administrator activates V1 without a notification handler.
        PASetupUpdate.Update(Parameters);

        // [THEN] The proposal was saved without sending a notification.
        VerifyProposalApplied();
    end;

#if not CLEAN30
    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('CaptureWarning,CaptureRecall')]
    procedure CountsApplicableWorkflows()
    var
        DisabledInvoice: Record Workflow;
        OrderWorkflow: Record Workflow;
        SalesWorkflow: Record Workflow;
        CreditWorkflow: Record Workflow;
        Workflows: Record Workflow;
        SenderSetup: Record "User Setup";
        Sender: Code[50];
        WarningId: Text;
        WorkflowCount: Integer;
    begin
        // [SCENARIO] Only the credit memo workflow requires approval setup when invoice approval is disabled.
        Initialize();

        // [GIVEN] Sender "S" has no setup. Only purchase orders and sales invoices require approval.
        Sender := CreateUser();
        LibraryWorkflow.CopyWorkflowTemplate(DisabledInvoice, WorkflowSetup.PurchaseInvoiceApprovalWorkflowCode());
        LibraryWorkflow.CreateEnabledWorkflow(OrderWorkflow, WorkflowSetup.PurchaseOrderApprovalWorkflowCode());
        LibraryWorkflow.CreateEnabledWorkflow(SalesWorkflow, WorkflowSetup.SalesInvoiceApprovalWorkflowCode());

        // [WHEN] Setup collects workflows and checks the sender.
        WorkflowCount := PAApprovalSafety.CollectWorkflows(Workflows);
        PAApprovalSafety.ShowWarnings(Sender);

        // [THEN] There is no applicable workflow and no warning.
        VerifyWorkflowCount(Workflows, WorkflowCount, 0);
        LibraryVariableStorage.AssertEmpty();

        // [GIVEN] Only credit memo approval is enabled.
        LibraryWorkflow.DisableAllWorkflows();
        LibraryWorkflow.CreateEnabledWorkflow(CreditWorkflow, WorkflowSetup.PurchaseCreditMemoApprovalWorkflowCode());

        // [WHEN] Setup refreshes the same workflow view.
        WorkflowCount := PAApprovalSafety.CollectWorkflows(Workflows);
        PAApprovalSafety.ShowWarnings(Sender);

        // [THEN] The credit memo workflow alone is marked and missing setup is reported.
        VerifyWorkflowCount(Workflows, WorkflowCount, 1);
        VerifyMarkedWorkflow(Workflows, CreditWorkflow.Code);
        WarningId := VerifyWarning(MissingSetupMsg);

        // [WHEN] Sender "S" gets a safe setup with a separate approver.
        CreateSafeSetup(SenderSetup, Sender, CreateApprover());
        PAApprovalSafety.ShowWarnings(Sender);

        // [THEN] The original warning is recalled without a replacement.
        VerifyRecall(WarningId);

        // [WHEN] Credit memo approval is disabled and the drilldown is refreshed.
        LibraryWorkflow.DisableAllWorkflows();
        WorkflowCount := PAApprovalSafety.CollectWorkflows(Workflows);

        // [THEN] No marks from the previous collection remain visible.
        VerifyWorkflowCount(Workflows, WorkflowCount, 0);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure CountsDistinctCodes()
    var
        PurchaseHeader: Record "Purchase Header";
        InvoiceWorkflow: Record Workflow;
        CreditWorkflow: Record Workflow;
        BothWorkflow: Record Workflow;
        OrderWorkflow: Record Workflow;
        Workflows: Record Workflow;
        WorkflowCount: Integer;
    begin
        // [SCENARIO] Discovery ignores vendor criteria and counts a workflow covering both document types once.
        Initialize();

        // [GIVEN] An invoice workflow for vendor "V", a credit memo workflow and an unrelated order workflow.
        PurchaseHeader.SetRange("Document Type", PurchaseHeader."Document Type"::Invoice);
        PurchaseHeader.SetRange("Buy-from Vendor No.", LibraryPurchase.CreateVendorNo());
        CreateFilteredWorkflow(InvoiceWorkflow, PurchaseHeader, '');
        LibraryWorkflow.CreateEnabledWorkflow(CreditWorkflow, WorkflowSetup.PurchaseCreditMemoApprovalWorkflowCode());
        LibraryWorkflow.CreateEnabledWorkflow(OrderWorkflow, WorkflowSetup.PurchaseOrderApprovalWorkflowCode());

        // [GIVEN] A single workflow explicitly matches both invoices and credit memos.
        PurchaseHeader.Reset();
        PurchaseHeader.SetRange("Buy-from Vendor No.", LibraryPurchase.CreateVendorNo());
        PurchaseHeader.SetFilter("Document Type", '%1|%2', PurchaseHeader."Document Type"::Invoice, PurchaseHeader."Document Type"::"Credit Memo");
        // Validate the combined rule separately: BaseApp rejects overlapping entry points at activation.
        Workflows.SetFilter(Code, '%1|%2|%3', InvoiceWorkflow.Code, CreditWorkflow.Code, OrderWorkflow.Code);
        Workflows.ModifyAll(Enabled, false);
        CreateFilteredWorkflow(BothWorkflow, PurchaseHeader, '');
        Workflows.ModifyAll(Enabled, true);

        // [WHEN] The workflow list is collected for drilldown.
        WorkflowCount := PAApprovalSafety.CollectWorkflows(Workflows);

        // [THEN] Exactly the three applicable codes are marked on the returned record.
        VerifyWorkflowCount(Workflows, WorkflowCount, 3);
        VerifyMarkedWorkflow(Workflows, InvoiceWorkflow.Code);
        VerifyMarkedWorkflow(Workflows, CreditWorkflow.Code);
        VerifyMarkedWorkflow(Workflows, BothWorkflow.Code);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure CountsWorkflowWithoutDocumentTypeFilterOnce()
    var
        PurchaseHeader: Record "Purchase Header";
        Workflow: Record Workflow;
        Workflows: Record Workflow;
        WorkflowCount: Integer;
    begin
        // [SCENARIO] An open-document condition without a document type includes both supported types.
        Initialize();

        // [GIVEN] A send event with only an Open status filter.
        CreateFilteredWorkflow(Workflow, PurchaseHeader, '');

        // [WHEN] Setup discovers approval workflows.
        WorkflowCount := PAApprovalSafety.CollectWorkflows(Workflows);

        // [THEN] Both types share a single drilldown row.
        VerifyWorkflowCount(Workflows, WorkflowCount, 1);
        VerifyMarkedWorkflow(Workflows, Workflow.Code);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('CaptureActivationWarning,CaptureRecall')]
    procedure WarnsBeforeActivation()
    var
        AdministratorSetup: Record "User Setup";
        SenderSetup: Record "User Setup";
        Workflow: Record Workflow;
        Parameters: Codeunit "PA Setup Update Parameters";
        PATrial: Codeunit "PA Trial";
        TrialEligibleBeforeActivation: Boolean;
        Sender: Code[50];
        WarningId: Text;
    begin
        // [SCENARIO] Missing sender setup warns before the activation write, even when the administrator has setup.
        Initialize();

        // [GIVEN] Administrator "A" has safe setup but sender "S" does not.
        LibraryWorkflow.CreateEnabledWorkflow(Workflow, WorkflowSetup.PurchaseInvoiceApprovalWorkflowCode());
        PrepareCurrentUser(AdministratorSetup);
        Sender := PrepareActivation(Parameters);
        TrialEligibleBeforeActivation := PATrial.IsEligibleToStart();

        // [WHEN] The administrator applies the activation proposal.
        PASetupUpdate.Update(Parameters);

        // [THEN] The warning preceded the write but did not block it.
        WarningId := VerifyWarning(MissingSetupMsg);
        Assert.AreEqual(Format("PA Email Review Policy"::Always), LibraryVariableStorage.DequeueText(), 'The proposal was already stored when the warning was sent.');
        Assert.AreEqual(TrialEligibleBeforeActivation, LibraryVariableStorage.DequeueBoolean(), 'The trial changed before the approval warning.');
        VerifyProposalApplied();

        // [WHEN] Sender "S" gets a safe approval setup and the administrator applies the same proposal.
        CreateSafeSetup(SenderSetup, Sender, AdministratorSetup."Approver ID");
        PASetupUpdate.Update(Parameters);

        // [THEN] The warning is recalled and not sent again.
        VerifyRecall(WarningId);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('CaptureWarning,CaptureRecall')]
    procedure RejectsUnsafeSender()
    var
        SenderSetup: Record "User Setup";
        Workflow: Record Workflow;
        WarningId: Text;
    begin
        // [SCENARIO] Each purchase approval capability independently prevents automatic processing.
        Initialize();

        // [GIVEN] Sender "S" has only the purchaser code created by the approval library.
        LibraryWorkflow.CreateEnabledWorkflow(Workflow, WorkflowSetup.PurchaseInvoiceApprovalWorkflowCode());
        LibraryDocumentApprovals.CreateUserSetup(SenderSetup, CreateUser(), CreateApprover());

        // [WHEN] Setup checks automatic processing with the purchaser code.
        PAApprovalSafety.ShowWarnings(SenderSetup."User ID");
        VerifyUnsafeSender(SenderSetup."User ID");

        // [THEN] A purchaser code alone is unsafe.
        WarningId := VerifyWarning(UnsafeSenderErr);

        // [GIVEN] Sender "S" instead has only a purchase limit of one.
        SenderSetup.Validate("Salespers./Purch. Code", '');
        LibraryDocumentApprovals.UpdateApprovalLimits(SenderSetup, false, false, false, 0, 1, 0);

        // [WHEN] Setup shows warnings and checks automatic processing.
        PAApprovalSafety.ShowWarnings(SenderSetup."User ID");
        VerifyUnsafeSender(SenderSetup."User ID");

        // [THEN] Even the smallest positive limit warns and blocks the choice.
        Assert.AreEqual(WarningId, VerifyWarning(UnsafeSenderErr), 'The same warning must keep its notification ID.');

        // [GIVEN] Sender "S" instead has unlimited purchase approval and a zero limit.
        LibraryDocumentApprovals.UpdateApprovalLimits(SenderSetup, false, true, false, 0, 0, 0);

        // [WHEN] Setup checks the changed risk.
        PAApprovalSafety.ShowWarnings(SenderSetup."User ID");
        VerifyUnsafeSender(SenderSetup."User ID");

        // [THEN] Unlimited approval is unsafe and the warning retains its ID.
        Assert.AreEqual(WarningId, VerifyWarning(UnsafeSenderErr), 'The same warning must keep its notification ID.');

        // [WHEN] All three risks are cleared.
        LibraryDocumentApprovals.UpdateApprovalLimits(SenderSetup, false, false, false, 0, 0, 0);
        PAApprovalSafety.ShowWarnings(SenderSetup."User ID");
        PAApprovalSafety.CheckAutomatic(SenderSetup."User ID");

        // [THEN] Automatic processing is allowed and the unsafe warning is gone.
        Assert.IsFalse(PAApprovalSafety.IsUnsafe(SenderSetup."User ID"), 'A cleared sender must be safe.');
        VerifyRecall(WarningId);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure RechecksAtSend()
    var
        SenderSetup: Record "User Setup";
    begin
        // [SCENARIO] The post-identity send guard re-reads a sender that was safe at review time.
        Initialize();

        // [GIVEN] Sender "S" can route to a different approver "A".
        CreateSafeSetup(SenderSetup, CreateUser(), CreateApprover());
        PAApprovalSafety.CheckAutomatic(SenderSetup."User ID");
        PAApprovalSafety.CheckSender(SenderSetup."User ID", '');
        PAApprovalSafety.CheckSender(SenderSetup."User ID", SenderSetup."Approver ID");

        // [GIVEN] A purchase limit is added after the initial check.
        LibraryDocumentApprovals.UpdateApprovalLimits(SenderSetup, false, false, false, 0, 1, 0);

        // [WHEN] The send guard checks the sender again before the approver is known.
        asserterror PAApprovalSafety.CheckSender(SenderSetup."User ID", '');

        // [THEN] The changed setup blocks the send without an approval entry.
        VerifySenderRejected(SenderSetup."User ID", UnsafeSenderErr);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure RejectsDirectSelfRoute()
    var
        SenderSetup: Record "User Setup";
        Workflow: Record Workflow;
        WorkflowStep: Record "Workflow Step";
        WorkflowStepArgument: Record "Workflow Step Argument";
    begin
        // [SCENARIO] A specific approver response must not route a safe sender back to itself.
        Initialize();

        // [GIVEN] Sender "S" has a different default approver but the workflow explicitly selects "S".
        CreateSafeSetup(SenderSetup, CreateUser(), CreateApprover());
        PAApprovalSafety.CheckAutomatic(SenderSetup."User ID");
        CreateSpecificApproverWorkflow(Workflow, SenderSetup."User ID");
        LibraryWorkflow.FindWorkflowStepForCreateApprovalRequests(WorkflowStep, Workflow.Code);
        WorkflowStepArgument.Get(WorkflowStep.Argument);

        // [WHEN] The post-identity guard checks the approver from the workflow response.
        asserterror PAApprovalSafety.CheckSender(SenderSetup."User ID", WorkflowStepArgument."Approver User ID");

        // [THEN] The guard rejects the route before BaseApp could insert an approved entry.
        VerifySenderRejected(SenderSetup."User ID", 'approve');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure HumanWithPurchaseLimitCanSend()
    var
        PurchaseHeader: Record "Purchase Header";
        SenderSetup: Record "User Setup";
        Workflow: Record Workflow;
        ApprovalsMgmt: Codeunit "Approvals Mgmt.";
    begin
        // [SCENARIO] A human with the same purchase limit can send an invoice through the native workflow.
        Initialize();

        // [GIVEN] The current user has a limit of one and invoice "I" routes to a separate approver "A".
        BindSubscription(LibraryJobQueue);
        PrepareCurrentUser(SenderSetup);
        LibraryDocumentApprovals.UpdateApprovalLimits(SenderSetup, false, false, false, 0, 1, 0);
        LibraryPurchase.CreatePurchaseInvoice(PurchaseHeader);
        CreateSpecificApproverWorkflow(Workflow, SenderSetup."Approver ID");

        // [WHEN] The human uses the same check and send events as the purchase invoice action.
        Assert.IsTrue(ApprovalsMgmt.CheckPurchaseApprovalPossible(PurchaseHeader), 'The human approval request was blocked.');
        ApprovalsMgmt.OnSendPurchaseDocForApproval(PurchaseHeader);
        UnbindSubscription(LibraryJobQueue);

        // [THEN] Invoice "I" is pending approval with one open request from the human to "A".
        VerifyHumanApproval(PurchaseHeader, SenderSetup);
    end;
#endif

    local procedure Initialize()
    var
        StoredSetup: Record "Payables Agent Setup";
    begin
        LibraryVariableStorage.Clear();
        RecalledNotifications.Clear();
        LibraryWorkflow.DisableAllWorkflows();
        StoredSetup.GetOrCreateSetup();
#if not CLEAN30
        Fixtures.PrepareEvaluationVersion(2);
#endif
    end;

    local procedure CreateUser(): Code[50]
    var
        User: Record User;
    begin
        LibraryPermissions.CreateUser(User, '', false);
        exit(User."User Name");
    end;

    local procedure CreateApprover(): Code[50]
    var
        ApproverSetup: Record "User Setup";
    begin
        LibraryDocumentApprovals.CreateUserSetup(ApproverSetup, CreateUser(), '');
        exit(ApproverSetup."User ID");
    end;

    local procedure CreateSafeSetup(var UserSetup: Record "User Setup"; Sender: Code[50]; Approver: Code[50])
    begin
        LibraryDocumentApprovals.CreateUserSetup(UserSetup, Sender, Approver);
        UserSetup.Validate("Salespers./Purch. Code", '');
        UserSetup.Modify(true);
    end;

    local procedure PrepareCurrentUser(var UserSetup: Record "User Setup")
    begin
        UserSetup.SetRange("User ID", UserId());
        UserSetup.DeleteAll();
        UserSetup.Reset();
        CreateSafeSetup(UserSetup, CopyStr(UserId(), 1, MaxStrLen(UserSetup."User ID")), CreateApprover());
    end;

    local procedure PrepareActivation(var Parameters: Codeunit "PA Setup Update Parameters") Sender: Code[50]
    var
        AgentRecord: Record Agent;
        TempAgentSetupBuffer: Record "Agent Setup Buffer" temporary;
        StoredSetup: Record "Payables Agent Setup";
        SenderSetup: Record "User Setup";
        Agent: Codeunit Agent;
        PAAgentAccess: Codeunit "PA Agent Access";
        PASetup: Codeunit "PA Setup";
        EmptyAccountId: Guid;
    begin
        // Update calls the access-granting step even when framework configuration is skipped.
        Assert.AreEqual(0, PAAgentAccess.GetUsersThatHaveCreatedPostedPurchInvoice().Count(),
            'Run activation tests in a company with no recent invoice creators eligible for agent access.');
        StoredSetup.GetOrCreateSetup();
        StoredSetup."Email Review Policy" := "PA Email Review Policy"::Always;
        StoredSetup.Modify();
        Fixtures.LoadConfiguration(Parameters, false);
        Fixtures.SetEmailMonitoring(Parameters, false, EmptyAccountId, "PA Email Review Policy"::Never);
        Parameters.GetAgentSetupBuffer(TempAgentSetupBuffer);
        TempAgentSetupBuffer.Validate("User Name", CreateUser());
        Parameters.SetAgentSetupBuffer(TempAgentSetupBuffer);
        Parameters.ActivateAgent();

        // Only the proposal is applied. Do not create an agent, impersonate a sender or change access.
        Sender := TempAgentSetupBuffer."User Name";
        if PASetup.TryFindAgent(AgentRecord) then
            Sender := Agent.GetUserName(AgentRecord."User Security ID");
        SenderSetup.SetRange("User ID", Sender);
        SenderSetup.DeleteAll();
    end;

    local procedure CreateFilteredWorkflow(var Workflow: Record Workflow; PurchaseHeader: Record "Purchase Header"; SpecificApprover: Code[50])
    var
        WorkflowStepArgument: Record "Workflow Step Argument";
        WorkflowEventHandling: Codeunit "Workflow Event Handling";
        DueDateFormula: DateFormula;
    begin
        LibraryWorkflow.CreateWorkflow(Workflow);
        WorkflowSetup.InitWorkflowStepArgument(
            WorkflowStepArgument, "Workflow Approver Type"::Approver, "Workflow Approver Limit Type"::"Direct Approver", 0, '', DueDateFormula, false);
        WorkflowSetup.InsertDocApprovalWorkflowSteps(
            Workflow, PurchaseConditions(PurchaseHeader, "Purchase Document Status"::Open),
            WorkflowEventHandling.RunWorkflowOnSendPurchaseDocForApprovalCode(),
            PurchaseConditions(PurchaseHeader, "Purchase Document Status"::"Pending Approval"),
            WorkflowEventHandling.RunWorkflowOnCancelPurchaseApprovalRequestCode(), WorkflowStepArgument, false);
        if SpecificApprover <> '' then
            LibraryWorkflow.SetWorkflowSpecificApprover(Workflow.Code, SpecificApprover);
        LibraryWorkflow.EnableWorkflow(Workflow);
    end;

    local procedure PurchaseConditions(PurchaseHeader: Record "Purchase Header"; Status: Enum "Purchase Document Status"): Text
    var
        PurchaseLine: Record "Purchase Line";
        ConditionsXmlTok: Label '<?xml version="1.0" encoding="utf-8" standalone="yes"?><ReportParameters><DataItems><DataItem name="Purchase Header">%1</DataItem><DataItem name="Purchase Line">%2</DataItem></DataItems></ReportParameters>', Locked = true;
    begin
        PurchaseHeader.SetRange(Status, Status);
        exit(StrSubstNo(ConditionsXmlTok, WorkflowSetup.Encode(PurchaseHeader.GetView(false)), WorkflowSetup.Encode(PurchaseLine.GetView(false))));
    end;

    local procedure CreateSpecificApproverWorkflow(var Workflow: Record Workflow; Approver: Code[50])
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        PurchaseHeader.SetRange("Document Type", PurchaseHeader."Document Type"::Invoice);
        CreateFilteredWorkflow(Workflow, PurchaseHeader, Approver);
    end;

    local procedure VerifyWorkflowCount(var Workflows: Record Workflow; ActualCount: Integer; ExpectedCount: Integer)
    begin
        Assert.AreEqual(ExpectedCount, ActualCount, 'Incorrect number of applicable workflows.');
        Assert.IsTrue(Workflows.MarkedOnly(), 'The drilldown must show only marked workflows.');
        Assert.AreEqual(ExpectedCount, Workflows.Count(), 'The drilldown and workflow count differ.');
    end;

    local procedure VerifyMarkedWorkflow(var Workflows: Record Workflow; WorkflowCode: Code[20])
    begin
        Workflows.SetRange(Code, WorkflowCode);
        Assert.IsTrue(Workflows.FindFirst(), StrSubstNo('Workflow %1 is missing from the drilldown.', WorkflowCode));
        Assert.IsTrue(Workflows.Mark(), 'The workflow is not marked.');
        Workflows.SetRange(Code);
    end;

    local procedure VerifyProposalApplied()
    var
        PASetup: Codeunit "PA Setup";
    begin
        PASetup.LoadStoredOrDefaults();
        Assert.AreEqual("PA Email Review Policy"::Never, PASetup.GetEmailReviewPolicy(), 'Activation did not apply the proposal.');
    end;

    local procedure VerifyWarning(ExpectedMessage: Text) WarningId: Text
    var
        EmptyId: Guid;
    begin
        Assert.AreEqual(ExpectedMessage, LibraryVariableStorage.DequeueText(), 'Unexpected approval warning.');
        Assert.AreEqual(Format(NotificationScope::LocalScope), LibraryVariableStorage.DequeueText(), 'The warning must be local.');
        WarningId := LibraryVariableStorage.DequeueText();
        Assert.AreNotEqual(Format(EmptyId), WarningId, 'The warning needs a stable notification ID.');
        RecalledNotifications.Clear();
    end;

    local procedure VerifyRecall(WarningId: Text)
    var
        RecalledIds: List of [Text];
    begin
        while RecalledNotifications.Length() > 0 do
            RecalledIds.Add(RecalledNotifications.DequeueText());
        Assert.IsTrue(RecalledIds.Contains(WarningId), 'The original approval warning was not recalled after correcting setup.');
        RecalledNotifications.AssertEmpty();
    end;

    local procedure VerifyUnsafeSender(Sender: Code[50])
    begin
        Assert.IsTrue(PAApprovalSafety.IsUnsafe(Sender), 'The sender must be reported as unsafe.');
        Assert.IsFalse(TryCheckAutomatic(Sender), 'Automatic processing must be refused for an unsafe sender.');
        Assert.ExpectedError(UnsafeSenderErr);
        Assert.ExpectedErrorCode('Dialog');
    end;

    // ASSERTERROR would roll back the sender fixture needed for the next setup change.
    [TryFunction]
    local procedure TryCheckAutomatic(Sender: Code[50])
    begin
        PAApprovalSafety.CheckAutomatic(Sender);
    end;

    local procedure VerifySenderRejected(Sender: Code[50]; ExpectedError: Text)
    var
        ApprovalEntry: Record "Approval Entry";
    begin
        Assert.ExpectedError(ExpectedError);
        Assert.ExpectedErrorCode('Dialog');
        ApprovalEntry.SetRange("Sender ID", Sender);
        Assert.IsTrue(ApprovalEntry.IsEmpty(), 'The rejected sender must not have an approval entry.');
    end;

    local procedure VerifyHumanApproval(PurchaseHeader: Record "Purchase Header"; SenderSetup: Record "User Setup")
    var
        ApprovalEntry: Record "Approval Entry";
    begin
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        Assert.AreEqual(PurchaseHeader.Status::"Pending Approval", PurchaseHeader.Status, 'The invoice must be pending approval.');
        ApprovalEntry.SetRange("Record ID to Approve", PurchaseHeader.RecordId());
        Assert.AreEqual(1, ApprovalEntry.Count(), 'There must be exactly one approval entry for this invoice.');
        ApprovalEntry.FindFirst();
        Assert.AreEqual(SenderSetup."User ID", ApprovalEntry."Sender ID", 'The human must remain the sender.');
        Assert.AreEqual(SenderSetup."Approver ID", ApprovalEntry."Approver ID", 'The workflow approver was changed.');
        Assert.AreEqual(ApprovalEntry.Status::Open, ApprovalEntry.Status, 'The human request must be open.');
    end;

    local procedure StoreWarning(var Warning: Notification)
    begin
        LibraryVariableStorage.Enqueue(Warning.Message);
        LibraryVariableStorage.Enqueue(Format(Warning.Scope));
        LibraryVariableStorage.Enqueue(Format(Warning.Id));
    end;

    [SendNotificationHandler]
    procedure CaptureWarning(var Warning: Notification): Boolean
    begin
        StoreWarning(Warning);
        exit(true);
    end;

    [SendNotificationHandler]
    procedure CaptureActivationWarning(var Warning: Notification): Boolean
    var
        PASetup: Codeunit "PA Setup";
        PATrial: Codeunit "PA Trial";
    begin
        StoreWarning(Warning);
        PASetup.LoadStoredOrDefaults();
        LibraryVariableStorage.Enqueue(Format(PASetup.GetEmailReviewPolicy()));
        LibraryVariableStorage.Enqueue(PATrial.IsEligibleToStart());
        exit(true);
    end;

    [RecallNotificationHandler]
    procedure CaptureRecall(var Warning: Notification): Boolean
    begin
        RecalledNotifications.Enqueue(Format(Warning.Id));
        exit(true);
    end;
}
