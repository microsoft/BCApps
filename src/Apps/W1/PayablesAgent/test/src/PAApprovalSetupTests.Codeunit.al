// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Agents.PayablesAgent;

using Microsoft.Agent.PayablesAgent;
using Microsoft.CRM.Duplicates;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;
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
        V2OnlyErr: Label 'This page is only available for Payables Agent V2.';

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

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure V1CannotOpenCompanySetup()
    var
        CompanySetup: Record "Payables Agent Company Setup";
        CompanyPage: TestPage "Payables Agent Company Setup";
    begin
        Fixtures.PrepareEvaluationVersion(1);
        CompanySetup.DeleteAll();
        asserterror CompanyPage.OpenEdit();
        Assert.ExpectedError(V2OnlyErr);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure V1CannotOpenVendorSetup()
    var
        VendorPage: TestPage "Payables Agent Vendor Setup";
    begin
        Fixtures.PrepareEvaluationVersion(1);
        asserterror VendorPage.OpenEdit();
        Assert.ExpectedError(V2OnlyErr);
    end;

#if not CLEAN30
    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('CaptureRecall')]
    procedure CompanyDefaultsAndIndependentSave()
    var
        CompanySetup: Record "Payables Agent Company Setup";
        StoredSetup: Record "Payables Agent Setup";
        CompanyPage: TestPage "Payables Agent Company Setup";
        OriginalVersion: BigInteger;
    begin
        Initialize();
        StoredSetup.GetOrCreateSetup();
        OriginalVersion := StoredSetup.SystemRowVersion;
        CompanySetup.DeleteAll();
        CompanySetup.GetOrDefault();
        Assert.AreEqual("PA Review Experience"::Review, CompanySetup."Review Experience", 'Missing setup must default to review.');
        Assert.AreEqual(0, CompanySetup."Amount Threshold", 'Default threshold.');
        CompanyPage.OpenView();
        Assert.IsFalse(CompanyPage.AmountThreshold.Enabled(), 'Review has no threshold.');
        CompanyPage.Close();
        Assert.IsTrue(CompanySetup.IsEmpty(), 'Reading defaults must not create a setup.');

        CompanyPage.OpenEdit();
        CompanyPage.ReviewExperience.SetValue("PA Review Experience"::"Continue automatically");
        Assert.IsTrue(CompanyPage.AmountThreshold.Enabled(), 'Automatic review supports a threshold.');
        CompanyPage.AmountThreshold.SetValue(5000);
        CompanyPage.Close();
        CompanySetup.Get(0);
        Assert.AreEqual("PA Review Experience"::"Continue automatically", CompanySetup."Review Experience", 'Company experience not saved.');
        Assert.AreEqual(5000, CompanySetup."Amount Threshold", 'Company cap not saved.');
        StoredSetup.GetOrCreateSetup();
        Assert.AreEqual(OriginalVersion, StoredSetup.SystemRowVersion, 'Saving setup must not change agent or mailbox settings.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('CaptureRecall')]
    procedure VendorDefaultsAndThresholdEditability()
    var
        Vendor: Record Vendor;
        VendorSetup: Record "Payables Agent Vendor Setup";
        VendorPage: TestPage "Payables Agent Vendor Setup";
    begin
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        VendorPage.OpenEdit();
        VendorPage.New();
        VendorPage.VendorNo.SetValue(Vendor."No.");
        VendorPage.ReviewExperience.AssertEquals("PA Vendor Review Experience"::Unset);
        Assert.IsFalse(VendorPage.AmountThreshold.Enabled(), 'Unset inherits both company values.');
        VendorPage.ReviewExperience.SetValue("PA Vendor Review Experience"::"Continue automatically");
        Assert.IsTrue(VendorPage.AmountThreshold.Enabled(), 'Automatic vendor threshold must be editable.');
        VendorPage.AmountThreshold.SetValue(5000);
        VendorPage.ReviewExperience.SetValue("PA Vendor Review Experience"::Review);
        Assert.IsFalse(VendorPage.AmountThreshold.Enabled(), 'Review must disable the threshold.');
        VendorPage.Close();
        VendorSetup.Get(Vendor."No.");
        VendorSetup.CalcFields("Vendor Name");
        Assert.AreEqual(Vendor.Name, VendorSetup."Vendor Name", 'Vendor lookup is incorrect.');
        Assert.AreEqual(0, VendorSetup."Amount Threshold", 'Review must clear the vendor cap.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ClearVendorThresholdPreservesRow()
    var
        CompanySetup: Record "Payables Agent Company Setup";
        VendorSetup: Record "Payables Agent Vendor Setup";
        OriginalId: Guid;
    begin
        Initialize();
        CompanySetup.DeleteAll();
        CompanySetup.Validate("Review Experience", "PA Review Experience"::"Continue automatically");
        CompanySetup.Validate("Amount Threshold", 5000);
        CompanySetup.Insert(true);
        VendorSetup.Validate("Vendor No.", LibraryPurchase.CreateVendorNo());
        VendorSetup.Validate("Review Experience", "PA Vendor Review Experience"::"Continue automatically");
        VendorSetup.Validate("Amount Threshold", 1000);
        VendorSetup.Insert(true);
        OriginalId := VendorSetup.SystemId;
        VendorSetup.Validate("Review Experience", "PA Vendor Review Experience"::Unset);
        VendorSetup.Modify(true);
        CompanySetup.Validate("Amount Threshold", 7000);
        CompanySetup.Modify(true);
        VendorSetup.GetBySystemId(OriginalId);
        Assert.AreEqual("PA Vendor Review Experience"::Unset, VendorSetup."Review Experience", 'A blank row must stay blank.');
        Assert.AreEqual(0, VendorSetup."Amount Threshold", 'Clearing the override must discard its cap.');
        VendorSetup.Validate("Review Experience", "PA Vendor Review Experience"::"Continue automatically");
        Assert.AreEqual(0, VendorSetup."Amount Threshold", 'Do not restore the old cap or copy the company cap.');
        CompanySetup.Get(0);
        Assert.AreEqual(7000, CompanySetup."Amount Threshold", 'Vendor edits must not change company settings.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure VendorRequiresNumber()
    var
        VendorSetup: Record "Payables Agent Vendor Setup";
    begin
        Initialize();
        asserterror VendorSetup.Insert(true);
        Assert.ExpectedError(VendorSetup.FieldCaption("Vendor No."));
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure RejectUnknownVendor()
    var
        VendorSetup: Record "Payables Agent Vendor Setup";
    begin
        Initialize();
        asserterror VendorSetup.Validate("Vendor No.", 'PA-NOT-A-VENDOR');
        Assert.ExpectedError('PA-NOT-A-VENDOR');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DuplicateVendorRejected()
    var
        VendorSetup: Record "Payables Agent Vendor Setup";
    begin
        Initialize();
        VendorSetup.Validate("Vendor No.", LibraryPurchase.CreateVendorNo());
        VendorSetup.Insert(true);
        Assert.IsFalse(VendorSetup.Insert(true), 'One setup per vendor is allowed.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure VendorThresholdRequiresAutomatic()
    var
        VendorSetup: Record "Payables Agent Vendor Setup";
    begin
        Initialize();
        asserterror VendorSetup.Validate("Amount Threshold", 1);
        Assert.ExpectedError(VendorSetup.FieldCaption("Review Experience"));
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure VendorThresholdCannotBeNegative()
    var
        VendorSetup: Record "Payables Agent Vendor Setup";
    begin
        Initialize();
        VendorSetup.Validate("Review Experience", "PA Vendor Review Experience"::"Continue automatically");
        asserterror VendorSetup.Validate("Amount Threshold", -1);
        Assert.ExpectedError(VendorSetup.FieldCaption("Amount Threshold"));
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure UnsafeAutomaticChoices()
    var
        SenderSetup: Record "User Setup";
        CompanySetup: Record "Payables Agent Company Setup";
        VendorSetup: Record "Payables Agent Vendor Setup";
    begin
        Initialize();
        SenderSetup."User ID" := PAApprovalSafety.GetSender('');
        if SenderSetup.Get(SenderSetup."User ID") then
            SenderSetup.Delete();
        SenderSetup."Purchase Amount Approval Limit" := 1;
        SenderSetup.Insert();
        VerifyAutomaticRejected();
        SenderSetup."Purchase Amount Approval Limit" := 0;
        SenderSetup."Unlimited Purchase Approval" := true;
        SenderSetup.Modify();
        VerifyAutomaticRejected();
        SenderSetup."Unlimited Purchase Approval" := false;
        SenderSetup."Salespers./Purch. Code" := 'PA';
        SenderSetup.Modify();
        VerifyAutomaticRejected();
        CompanySetup.Validate("Review Experience", "PA Review Experience"::Review);
        VendorSetup.Validate("Review Experience", "PA Vendor Review Experience"::Review);
        VendorSetup.Validate("Review Experience", "PA Vendor Review Experience"::Unset);
    end;

    local procedure VerifyAutomaticRejected()
    begin
        Assert.IsFalse(TrySetAutomatic(false), 'Unsafe company choice accepted.');
        Assert.ExpectedError(UnsafeSenderErr);
        Assert.IsFalse(TrySetAutomatic(true), 'Unsafe vendor choice accepted.');
        Assert.ExpectedError(UnsafeSenderErr);
    end;

    [TryFunction]
    local procedure TrySetAutomatic(ForVendor: Boolean)
    var
        CompanySetup: Record "Payables Agent Company Setup";
        VendorSetup: Record "Payables Agent Vendor Setup";
    begin
        if ForVendor then
            VendorSetup.Validate("Review Experience", "PA Vendor Review Experience"::"Continue automatically")
        else
            CompanySetup.Validate("Review Experience", "PA Review Experience"::"Continue automatically");
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ResetClearsGenericSetup()
    var
        CompanySetup: Record "Payables Agent Company Setup";
        VendorSetup: Record "Payables Agent Vendor Setup";
        Setup: Codeunit "PA Setup";
    begin
        Initialize();
        CompanySetup.DeleteAll();
        CompanySetup.Insert(true);
        VendorSetup.Validate("Vendor No.", LibraryPurchase.CreateVendorNo());
        VendorSetup.Insert(true);
        Setup.DeleteSetup(CopyStr(CompanyName(), 1, 30));
        Assert.IsTrue(CompanySetup.IsEmpty(), 'Company setup not reset.');
        Assert.IsTrue(VendorSetup.IsEmpty(), 'Vendor setup not reset.');
    end;
#endif

#if not CLEAN30
    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('CaptureRecall,VendorFromCompany,CompanyFromVendor')]
    procedure StandaloneSetupNavigation()
    var
        CompanyPage: TestPage "Payables Agent Company Setup";
        VendorPage: TestPage "Payables Agent Vendor Setup";
    begin
        Initialize();
        CompanyPage.OpenEdit();
        Assert.IsTrue(CompanyPage.ConfigureAgent.Visible(), 'An administrator must be able to configure this agent.');
        CompanyPage.VendorSetup.Drilldown();
        CompanyPage.Close();
        VendorPage.OpenEdit();
        Assert.IsTrue(VendorPage.ConfigureAgent.Visible(), 'Missing Configure Payables Agent.');
        VendorPage.CompanySetup.Invoke();
        VendorPage.Close();
    end;

    [ModalPageHandler]
    procedure VendorFromCompany(var VendorPage: TestPage "Payables Agent Vendor Setup")
    begin
        Assert.IsFalse(VendorPage.CompanySetup.Visible(), 'Do not reopen the parent.');
        Assert.IsFalse(VendorPage.ConfigureAgent.Visible(), 'Nested pages must return to the caller.');
    end;

    [ModalPageHandler]
    procedure CompanyFromVendor(var CompanyPage: TestPage "Payables Agent Company Setup")
    begin
        Assert.IsFalse(CompanyPage.VendorSetup.Visible(), 'Do not reopen the parent.');
        Assert.IsFalse(CompanyPage.ConfigureAgent.Visible(), 'Nested pages must return to the caller.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('CaptureRecall,CaptureWarning,CheckWorkflowList')]
    procedure CreditWorkflowDrilldown()
    var
        CreditWorkflow: Record Workflow;
        OrderWorkflow: Record Workflow;
        UserSetup: Record "User Setup";
        CompanyPage: TestPage "Payables Agent Company Setup";
    begin
        Initialize();
        if UserSetup.Get(PAApprovalSafety.GetSender('')) then
            UserSetup.Delete();
        LibraryWorkflow.CreateEnabledWorkflow(CreditWorkflow, WorkflowSetup.PurchaseCreditMemoApprovalWorkflowCode());
        LibraryWorkflow.CreateEnabledWorkflow(OrderWorkflow, WorkflowSetup.PurchaseOrderApprovalWorkflowCode());
        CompanyPage.OpenEdit();
        VerifyWarning(MissingSetupMsg);
        LibraryVariableStorage.Enqueue(CreditWorkflow.Description);
        CompanyPage.ApprovalWorkflows.Drilldown();
        CompanyPage.Close();
    end;

    [ModalPageHandler]
    procedure CheckWorkflowList(var WorkflowList: TestPage Workflows)
    var
        ExpectedDescription: Text;
    begin
        ExpectedDescription := LibraryVariableStorage.DequeueText();
        Assert.IsTrue(WorkflowList.First(), 'Missing workflow category.');
        Assert.IsTrue(WorkflowList.Next(), 'Missing credit workflow.');
        WorkflowList.Description.AssertEquals(ExpectedDescription);
        Assert.IsFalse(WorkflowList.Next(), 'The purchase order workflow must not be shown.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('CaptureRecall,CheckInvoiceWizard')]
    procedure NoWorkflowOpensInvoiceGuide()
    var
        CompanyPage: TestPage "Payables Agent Company Setup";
    begin
        Initialize();
        CompanyPage.OpenEdit();
        CompanyPage.ApprovalWorkflows.Drilldown();
        CompanyPage.Close();
    end;

    [ModalPageHandler]
    procedure CheckInvoiceWizard(var Wizard: TestPage "Approval Workflow Setup Wizard")
    begin
        Wizard.Next.Invoke();
        Wizard."Purchase Invoice Approval".AssertEquals(true);
    end;
#endif

#if not CLEAN30
    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure RenumberVendor()
    var
        Vendor: Record Vendor;
        Setup: Record "Payables Agent Vendor Setup";
        OldNo: Code[20];
        SetupId: Guid;
    begin
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        OldNo := Vendor."No.";
        SetupId := CreateVendorSetup(OldNo, "PA Vendor Review Experience"::"Continue automatically", 5000);
        Vendor.Rename('PA-' + CopyStr(Format(CreateGuid(), 0, 4), 1, 15));
        Assert.IsFalse(Setup.Get(OldNo), 'Renaming must remove the old key.');
        Setup.Get(Vendor."No.");
        Assert.AreEqual(SetupId, Setup.SystemId, 'Renaming must not recreate setup.');
        Setup.CalcFields("Vendor Name");
        Assert.AreEqual(Vendor.Name, Setup."Vendor Name", 'Vendor name must follow rename.');
        VerifyVendorPair(Vendor."No.", "PA Vendor Review Experience"::"Continue automatically", 5000);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DeleteVendorAndReuseNumber()
    var
        Vendor: Record Vendor;
        Replacement: Record Vendor;
        Setup: Record "Payables Agent Vendor Setup";
        OtherNo: Code[20];
    begin
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        OtherNo := LibraryPurchase.CreateVendorNo();
        CreateVendorSetup(Vendor."No.", "PA Vendor Review Experience"::"Continue automatically", 5000);
        CreateVendorSetup(OtherNo, "PA Vendor Review Experience"::Review, 0);
        Fixtures.PrepareEvaluationVersion(1);
        Vendor.Delete(true);
        Assert.IsFalse(Setup.Get(Vendor."No."), 'Vendor setup survived deletion.');
        LibraryPurchase.CreateVendor(Replacement);
        Replacement.Rename(Vendor."No.");
        Assert.IsFalse(Setup.Get(Replacement."No."), 'A new vendor inherited old settings.');
        VerifyVendorPair(OtherNo, "PA Vendor Review Experience"::Review, 0);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TemporaryVendorDeleteDoesNotRemoveSetup()
    var
        Vendor: Record Vendor;
        TempVendor: Record Vendor temporary;
    begin
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        TempVendor := Vendor;
        TempVendor.Insert();
        CreateVendorSetup(Vendor."No.", "PA Vendor Review Experience"::Review, 0);
        TempVendor.Delete(true);
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Delete(true);
        VerifyVendorPair(TempVendor."No.", "PA Vendor Review Experience"::Review, 0);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('ConfirmMerge')]
    procedure MergeNeitherHasSetup()
    begin
        MergeVendors(false, false, false, false, false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('ConfirmMerge')]
    procedure MergeCurrentOnly()
    begin
        MergeVendors(true, false, false, false, false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('ConfirmMerge')]
    procedure MergeDuplicateOnly()
    begin
        MergeVendors(false, true, false, false, false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('ConfirmMerge,ResolveVendorConflict')]
    procedure MergeBothRetainsCurrent()
    begin
        MergeVendors(true, true, false, false, false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('ConfirmMerge,ResolveVendorConflict')]
    procedure MergeBothOverridePair()
    begin
        MergeVendors(true, true, true, true, false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('ConfirmMerge,ResolveVendorConflict')]
    procedure MergeCannotCopyThresholdOntoReview()
    begin
        MergeVendors(true, true, false, true, false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('ConfirmMerge,ResolveVendorConflict')]
    procedure MergeCannotCopyThresholdOntoBlank()
    var
        TempConflict: Record "Merge Duplicates Conflict" temporary;
        Setup: Record "Payables Agent Vendor Setup";
    begin
        Initialize();
        Setup.GetBySystemId(CreateVendorSetup(LibraryPurchase.CreateVendorNo(), "PA Vendor Review Experience"::Unset, 0));
        TempConflict.Current := Setup.RecordId();
        Setup.GetBySystemId(CreateVendorSetup(LibraryPurchase.CreateVendorNo(), "PA Vendor Review Experience"::"Continue automatically", 5000));
        TempConflict.Duplicate := Setup.RecordId();
        TempConflict.Validate("Table ID", Database::"Payables Agent Vendor Setup");
        TempConflict."Field ID" := Setup.FieldNo("Vendor No.");
        LibraryVariableStorage.Enqueue(false);
        LibraryVariableStorage.Enqueue(true);
        asserterror TempConflict.Merge();
        Assert.ExpectedError(Setup.FieldCaption("Review Experience"));
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('ConfirmMerge,ResolveVendorConflict')]
    procedure MergeCannotSelectUnsafeAutomatic()
    begin
        MergeVendors(true, true, true, true, true);
    end;

    local procedure MergeVendors(CurrentSetup: Boolean; DuplicateSetup: Boolean; OverrideExperience: Boolean; OverrideThreshold: Boolean; Unsafe: Boolean)
    var
        Vendor: Record Vendor;
        CompanySetup: Record "Payables Agent Company Setup";
        Setup: Record "Payables Agent Vendor Setup";
        SenderSetup: Record "User Setup";
        TempMerge: Record "Merge Duplicates Buffer" temporary;
        TempLines: Record "Merge Duplicates Line Buffer" temporary;
        TempConflicts: Record "Merge Duplicates Conflict" temporary;
        OriginalCompanyVersion: BigInteger;
    begin
        Initialize();
        CompanySetup.GetOrDefault();
        OriginalCompanyVersion := CompanySetup.SystemRowVersion;
        TempMerge."Table ID" := Database::Vendor;
        TempMerge.Current := LibraryPurchase.CreateVendorNo();
        TempMerge.Duplicate := LibraryPurchase.CreateVendorNo();
        if CurrentSetup then
            CreateVendorSetup(TempMerge.Current, "PA Vendor Review Experience"::Review, 0);
        if DuplicateSetup then
            CreateVendorSetup(TempMerge.Duplicate, "PA Vendor Review Experience"::"Continue automatically", 5000);
        TempMerge.Insert();
        TempMerge.Validate(Duplicate, TempMerge.Duplicate);
        Assert.AreEqual(CurrentSetup and DuplicateSetup, TempMerge.FindConflicts(), 'Unexpected conflict state.');
        if CurrentSetup and DuplicateSetup then begin
            Assert.IsFalse(TempMerge.Merge(), 'An unresolved conflict must prevent the merge.');
            VerifyVendorPair(TempMerge.Current, "PA Vendor Review Experience"::Review, 0);
            VerifyVendorPair(TempMerge.Duplicate, "PA Vendor Review Experience"::"Continue automatically", 5000);
            TempMerge.GetLines(TempLines, TempConflicts);
            TempConflicts.SetRange("Table ID", Database::"Payables Agent Vendor Setup");
            TempConflicts.FindFirst();
            LibraryVariableStorage.Enqueue(OverrideExperience);
            LibraryVariableStorage.Enqueue(OverrideThreshold);
            if Unsafe then begin
                SenderSetup."User ID" := PAApprovalSafety.GetSender('');
                if SenderSetup.Get(SenderSetup."User ID") then
                    SenderSetup.Delete();
                SenderSetup."Purchase Amount Approval Limit" := 1;
                SenderSetup.Insert();
                asserterror TempConflicts.Merge();
                Assert.ExpectedError(UnsafeSenderErr);
                exit;
            end;
            if OverrideThreshold and not OverrideExperience then begin
                asserterror TempConflicts.Merge();
                Assert.ExpectedError(Setup.FieldCaption("Review Experience"));
                exit;
            end;
            Assert.IsTrue(TempConflicts.Merge(), 'Conflict must be resolved through Remove Duplicate.');
        end;
        Assert.IsTrue(TempMerge.Merge(), 'Standard vendor merge failed.');
        Vendor.Get(TempMerge.Current);
        Assert.IsFalse(Vendor.Get(TempMerge.Duplicate), 'Duplicate vendor survived.');
        Assert.IsFalse(Setup.Get(TempMerge.Duplicate), 'Duplicate setup survived.');
        if CurrentSetup and not OverrideExperience then
            VerifyVendorPair(TempMerge.Current, "PA Vendor Review Experience"::Review, 0)
        else
            if DuplicateSetup then
                VerifyVendorPair(TempMerge.Current, "PA Vendor Review Experience"::"Continue automatically", 5000)
            else
                Assert.IsFalse(Setup.Get(TempMerge.Current), 'Merge introduced a setup.');
        CompanySetup.GetOrDefault();
        Assert.AreEqual(OriginalCompanyVersion, CompanySetup.SystemRowVersion, 'Merge must not change company settings.');
    end;

    local procedure CreateVendorSetup(VendorNo: Code[20]; Experience: Enum "PA Vendor Review Experience"; Threshold: Decimal): Guid
    var
        Setup: Record "Payables Agent Vendor Setup";
    begin
        Setup.Validate("Vendor No.", VendorNo);
        Setup.Validate("Review Experience", Experience);
        Setup.Validate("Amount Threshold", Threshold);
        Setup.Insert(true);
        exit(Setup.SystemId);
    end;

    local procedure VerifyVendorPair(VendorNo: Code[20]; Experience: Enum "PA Vendor Review Experience"; Threshold: Decimal)
    var
        Setup: Record "Payables Agent Vendor Setup";
    begin
        Setup.Get(VendorNo);
        Assert.AreEqual(Experience, Setup."Review Experience", 'Wrong review experience after a vendor change.');
        Assert.AreEqual(Threshold, Setup."Amount Threshold", 'Wrong threshold after a vendor change.');
    end;

    [ConfirmHandler]
    procedure ConfirmMerge(Question: Text; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [ModalPageHandler]
    procedure ResolveVendorConflict(var MergePage: TestPage "Merge Duplicate")
    var
        Setup: Record "Payables Agent Vendor Setup";
    begin
        if LibraryVariableStorage.DequeueBoolean() then begin
            MergePage.Fields.FindFirstField(ID, Setup.FieldNo("Review Experience"));
            MergePage.Fields.Override.SetValue(true);
        end;
        if LibraryVariableStorage.DequeueBoolean() then begin
            MergePage.Fields.FindFirstField(ID, Setup.FieldNo("Amount Threshold"));
            MergePage.Fields.Override.SetValue(true);
        end;
        MergePage."Remove Duplicate".Invoke();
    end;
#endif

#if not CLEAN30
    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('CaptureRecall,SaveCompanyFromDialog,VendorFromCompany')]
    procedure CancelConfigurationKeepsSeparateSetup()
    var
        AgentSetup: Record "Payables Agent Setup";
        CompanySetup: Record "Payables Agent Company Setup";
        Configuration: TestPage "Payables Agent Setup";
        InitialVersion: BigInteger;
    begin
        Initialize();
        CompanySetup.DeleteAll();
        AgentSetup.GetOrCreateSetup();
        AgentSetup."Email Review Policy" := "PA Email Review Policy"::Always;
        AgentSetup.Modify();
        AgentSetup.GetOrCreateSetup();
        InitialVersion := AgentSetup.SystemRowVersion;

        Configuration.OpenEdit();
        Configuration.ReviewEmailPolicy.SetValue("PA Email Review Policy"::Never);
        Configuration.CompanySetup.Drilldown();
        Configuration.ReviewEmailPolicy.AssertEquals("PA Email Review Policy"::Never);
        Configuration.VendorSetup.Drilldown();
        Configuration.ReviewEmailPolicy.AssertEquals("PA Email Review Policy"::Never);
        Configuration.Cancel().Invoke();

        AgentSetup.GetOrCreateSetup();
        Assert.AreEqual(InitialVersion, AgentSetup.SystemRowVersion, 'Cancel changed the parent configuration.');
        CompanySetup.Get(0);
        CompanySetup.TestField("Review Experience", "PA Review Experience"::"Continue automatically");
        CompanySetup.TestField("Amount Threshold", 5000);
    end;

    [ModalPageHandler]
    procedure SaveCompanyFromDialog(var CompanyPage: TestPage "Payables Agent Company Setup")
    begin
        Assert.IsFalse(CompanyPage.ConfigureAgent.Visible(), 'Configuration is already open.');
        CompanyPage.ReviewExperience.SetValue("PA Review Experience"::"Continue automatically");
        CompanyPage.AmountThreshold.SetValue(5000);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure V1ConfigurationHidesSetupLinks()
    var
        Configuration: TestPage "Payables Agent Setup";
    begin
        Initialize();
        Fixtures.PrepareEvaluationVersion(1);
        Configuration.OpenEdit();
        Assert.IsFalse(Configuration.CompanySetup.Visible(), 'Company settings are V2 only.');
        Assert.IsFalse(Configuration.VendorSetup.Visible(), 'Vendor settings are V2 only.');
        Configuration.Cancel().Invoke();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('CaptureRecall')]
    procedure ReopeningSetupRechecksVersion()
    var
        CompanyPage: TestPage "Payables Agent Company Setup";
        VendorPage: TestPage "Payables Agent Vendor Setup";
    begin
        Initialize();
        CompanyPage.OpenView();
        CompanyPage.Close();
        VendorPage.OpenView();
        VendorPage.Close();
        Fixtures.PrepareEvaluationVersion(1);
        Assert.IsFalse(TryOpenCompany(), 'V1 inherited the previous V2 page state.');
        Assert.ExpectedError(V2OnlyErr);
        Assert.IsFalse(TryOpenVendor(), 'V1 inherited the previous V2 page state.');
        Assert.ExpectedError(V2OnlyErr);
        Fixtures.PrepareEvaluationVersion(2);
        CompanyPage.OpenView();
        CompanyPage.Close();
        VendorPage.OpenView();
        VendorPage.Close();
    end;

    [TryFunction]
    local procedure TryOpenCompany()
    var
        CompanyPage: TestPage "Payables Agent Company Setup";
    begin
        CompanyPage.OpenView();
        CompanyPage.Close();
    end;

    [TryFunction]
    local procedure TryOpenVendor()
    var
        VendorPage: TestPage "Payables Agent Vendor Setup";
    begin
        VendorPage.OpenView();
        VendorPage.Close();
    end;
#endif

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure AutomaticInvoiceDiscountOnInvoice()
    begin
        VerifyNetAmount("Purchase Document Type"::Invoice, false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure AutomaticInvoiceDiscountOnCreditMemo()
    begin
        VerifyNetAmount("Purchase Document Type"::"Credit Memo", false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ForeignInvoiceWithVATAndDiscount()
    begin
        VerifyNetAmount("Purchase Document Type"::Invoice, true);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ForeignCreditMemoWithVATAndDiscount()
    begin
        VerifyNetAmount("Purchase Document Type"::"Credit Memo", true);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ItemChargeFactsDoNotRepairPostingGroup()
    var
        Header: Record "Purchase Header";
        Line: Record "Purchase Line";
        LibraryInventory: Codeunit "Library - Inventory";
        Facts: Page "PA Approval Facts";
        LineVersion: BigInteger;
    begin
        LibraryPurchase.CreatePurchHeader(Header, Header."Document Type"::Invoice, LibraryPurchase.CreateVendorNo());
        LibraryPurchase.CreatePurchaseLine(Line, Header, Line.Type::"Charge (Item)", LibraryInventory.CreateItemChargeNo(), 1);
        Line.Validate("Direct Unit Cost", 100);
        Line."Gen. Prod. Posting Group" := '';
        Line.Modify();
        Line.Get(Line.RecordId());
        LineVersion := Line.SystemRowVersion;
        Assert.AreEqual(100, Facts.GetNetAmountLCY(Header), 'The charge must be included in the net amount.');
        Line.Get(Line.RecordId());
        Assert.AreEqual(LineVersion, Line.SystemRowVersion, 'Reading facts must not repair a charge line.');
        Assert.AreEqual('', Line."Gen. Prod. Posting Group", 'The posting group changed.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure InvoiceRoundingFollowsDiscount()
    var
        Header: Record "Purchase Header";
        ReferenceHeader: Record "Purchase Header";
        VendorPostingGroup: Record "Vendor Posting Group";
        PurchSetup: Record "Purchases & Payables Setup";
        VATSetup: Record "VAT Posting Setup";
        Discount: Record "Vendor Invoice Disc.";
        GLAccount: Record "G/L Account";
        LibraryERM: Codeunit "Library - ERM";
        ApprovalsMgmt: Codeunit "Approvals Mgmt.";
        Facts: Page "PA Approval Facts";
        VendorNo: Code[20];
        AccountNo: Code[20];
        NetAmount: Decimal;
        ExpectedLCY: Decimal;
    begin
        PurchSetup.Get();
        PurchSetup."Calc. Inv. Discount" := false;
        PurchSetup."Invoice Rounding" := true;
        PurchSetup.Modify();
        LibraryERM.SetInvRoundingPrecisionLCY(1);
        LibraryERM.CreateVATPostingSetupWithAccounts(VATSetup, VATSetup."VAT Calculation Type"::"Normal VAT", 0);
        VendorNo := LibraryPurchase.CreateVendorWithVATBusPostingGroup(VATSetup."VAT Bus. Posting Group");
        AccountNo := LibraryERM.CreateGLAccountWithVATPostingSetup(VATSetup, GLAccount."Gen. Posting Type"::Purchase);
        CreateRoundingDocument(Header, VendorNo, AccountNo);
        CreateRoundingDocument(ReferenceHeader, VendorNo, AccountNo);
        VendorPostingGroup.Get(Header."Vendor Posting Group");
        VendorPostingGroup."Invoice Rounding Account" := AccountNo;
        VendorPostingGroup.Modify();
        Discount.Code := Header."Invoice Disc. Code";
        Discount."Discount %" := 10;
        Discount.Insert(true);
        PurchSetup."Calc. Inv. Discount" := true;
        PurchSetup.Modify();
        ApprovalsMgmt.CalcPurchaseDocAmount(ReferenceHeader, NetAmount, ExpectedLCY);
        Assert.AreEqual(95, ExpectedLCY, 'The discounted 94.94 must round to 95.');
        Assert.AreEqual(ExpectedLCY, Facts.GetNetAmountLCY(Header), 'Rounding must not use the original 105.49.');
    end;

    local procedure CreateRoundingDocument(var Header: Record "Purchase Header"; VendorNo: Code[20]; AccountNo: Code[20])
    var
        Line: Record "Purchase Line";
    begin
        LibraryPurchase.CreatePurchHeader(Header, Header."Document Type"::Invoice, VendorNo);
        LibraryPurchase.CreatePurchaseLine(Line, Header, Line.Type::"G/L Account", AccountNo, 1);
        Line.Validate("Allow Invoice Disc.", true);
        Line.Validate("Direct Unit Cost", 105.49);
        Line.Modify(true);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure RunRoleOnlyGrantsReadOnSetup()
    begin
        VerifyRoleReadOnly(Database::"Payables Agent Company Setup");
        VerifyRoleReadOnly(Database::"Payables Agent Vendor Setup");
    end;

    local procedure VerifyRoleReadOnly(TableId: Integer)
    var
        Permission: Record "Expanded Permission";
    begin
        Permission.SetRange("Role ID", 'PAYABLES AGENT - RUN');
        Permission.SetRange("Object Type", Permission."Object Type"::"Table Data");
        Permission.SetRange("Object ID", TableId);
        Permission.FindFirst();
        Permission.TestField("Read Permission", Permission."Read Permission"::Yes);
        Permission.TestField("Insert Permission", Permission."Insert Permission"::" ");
        Permission.TestField("Modify Permission", Permission."Modify Permission"::" ");
        Permission.TestField("Delete Permission", Permission."Delete Permission"::" ");
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ApprovalFactsRequireRuntimeTask()
    var
        Facts: TestPage "PA Approval Facts";
    begin
        asserterror Facts.OpenView();
        Assert.ExpectedError('Open approval facts from the current Payables Agent task.');
    end;

    local procedure VerifyNetAmount(DocumentType: Enum "Purchase Document Type"; ForeignCurrency: Boolean)
    var
        Header: Record "Purchase Header";
        ReferenceHeader: Record "Purchase Header";
        Line: Record "Purchase Line";
        PurchSetup: Record "Purchases & Payables Setup";
        VATSetup: Record "VAT Posting Setup";
        Discount: Record "Vendor Invoice Disc.";
        GLAccount: Record "G/L Account";
        LibraryERM: Codeunit "Library - ERM";
        ApprovalsMgmt: Codeunit "Approvals Mgmt.";
        Facts: Page "PA Approval Facts";
        VendorNo: Code[20];
        AccountNo: Code[20];
        CurrencyCode: Code[10];
        NetAmount: Decimal;
        ExpectedLCY: Decimal;
        ActualLCY: Decimal;
        HeaderVersion: BigInteger;
        LineVersion: BigInteger;
        SecondLineVersion: BigInteger;
    begin
        PurchSetup.Get();
        PurchSetup."Calc. Inv. Discount" := false;
        PurchSetup.Modify();
        LibraryERM.CreateVATPostingSetupWithAccounts(VATSetup, VATSetup."VAT Calculation Type"::"Normal VAT", 25);
        VendorNo := LibraryPurchase.CreateVendorWithVATBusPostingGroup(VATSetup."VAT Bus. Posting Group");
        AccountNo := LibraryERM.CreateGLAccountWithVATPostingSetup(VATSetup, GLAccount."Gen. Posting Type"::Purchase);
        if ForeignCurrency then
            CurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 2, 2);
        CreateDiscountDocument(Header, DocumentType, VendorNo, AccountNo, CurrencyCode);
        CreateDiscountDocument(ReferenceHeader, DocumentType, VendorNo, AccountNo, CurrencyCode);
        Discount.Code := Header."Invoice Disc. Code";
        Discount."Currency Code" := CurrencyCode;
        Discount."Discount %" := 4;
        Discount.Insert(true);
        PurchSetup."Calc. Inv. Discount" := true;
        PurchSetup.Modify();

        Header.Get(DocumentType, Header."No.");
        HeaderVersion := Header.SystemRowVersion;
        Line.SetRange("Document Type", DocumentType);
        Line.SetRange("Document No.", Header."No.");
        Line.FindFirst();
        Assert.AreEqual(0, Line."Inv. Discount Amount", 'The invoice discount must still be pending.');
        Assert.AreNotEqual(0, Line."VAT %", 'The amount comparison must exclude VAT.');
        LineVersion := Line.SystemRowVersion;
        Line.FindLast();
        SecondLineVersion := Line.SystemRowVersion;

        ActualLCY := Facts.GetNetAmountLCY(Header);
        Header.Get(DocumentType, Header."No.");
        Assert.AreEqual(HeaderVersion, Header.SystemRowVersion, 'Reading the net amount changed the header.');
        Assert.AreEqual(2, Line.Count(), 'Reading the net amount changed the lines.');
        Line.FindFirst();
        Assert.AreEqual(LineVersion, Line.SystemRowVersion, 'The discountable line changed.');
        Assert.AreEqual(0, Line."Inv. Discount Amount", 'The calculated discount was persisted.');
        Line.FindLast();
        Assert.AreEqual(SecondLineVersion, Line.SystemRowVersion, 'The non-discountable line changed.');
        // The reference implementation writes, so run it only on the equivalent document.
        ApprovalsMgmt.CalcPurchaseDocAmount(ReferenceHeader, NetAmount, ExpectedLCY);
        Assert.AreEqual(4900, Abs(NetAmount), 'The reference document must have a 200 discount on 5100.');
        if ForeignCurrency then
            Assert.AreNotEqual(NetAmount, ExpectedLCY, 'The currency rate must change the amount.');
        Assert.AreEqual(ExpectedLCY, ActualLCY, 'Facts must match the signed approval amount in local currency.');
    end;

    local procedure CreateDiscountDocument(var Header: Record "Purchase Header"; DocumentType: Enum "Purchase Document Type"; VendorNo: Code[20]; AccountNo: Code[20]; CurrencyCode: Code[10])
    var
        Line: Record "Purchase Line";
    begin
        LibraryPurchase.CreatePurchHeader(Header, DocumentType, VendorNo);
        Header.Validate("Prices Including VAT", false);
        Header.Validate("Currency Code", CurrencyCode);
        Header.Modify(true);
        LibraryPurchase.CreatePurchaseLine(Line, Header, Line.Type::"G/L Account", AccountNo, 1);
        Line.Validate("Allow Invoice Disc.", true);
        Line.Validate("Direct Unit Cost", 5000);
        Line.Modify(true);
        LibraryPurchase.CreatePurchaseLine(Line, Header, Line.Type::"G/L Account", AccountNo, 1);
        Line.Validate("Allow Invoice Disc.", false);
        Line.Validate("Direct Unit Cost", 100);
        Line.Modify(true);
    end;

    local procedure Initialize()
    var
        StoredSetup: Record "Payables Agent Setup";
        SenderSetup: Record "User Setup";
    begin
        LibraryVariableStorage.Clear();
        RecalledNotifications.Clear();
        LibraryWorkflow.DisableAllWorkflows();
        StoredSetup.GetOrCreateSetup();
#if not CLEAN30
        Fixtures.PrepareEvaluationVersion(2);
        if SenderSetup.Get(PAApprovalSafety.GetSender('')) then begin
            SenderSetup."Purchase Amount Approval Limit" := 0;
            SenderSetup."Unlimited Purchase Approval" := false;
            SenderSetup."Salespers./Purch. Code" := '';
            SenderSetup.Modify();
        end;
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
