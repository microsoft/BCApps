// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;
using Microsoft.HumanResources.Employee;
using System.Security.AccessControl;
using System.Security.User;
using System.TestLibraries.Environment;
using System.TestLibraries.Utilities;

// Requires Windows Authentication: Codeunit "Library - Document Approvals" filters User by Windows SID,
// which is empty under UserPassword auth and binds the wrong User Setup.
codeunit 148304 "WF Demo Exp. Report Approvals"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Approval] [Expense Report]
    end;

    var
        Assert: Codeunit Assert;
        LibraryExpense: Codeunit "Library - Expense";
        LibraryRandom: Codeunit "Library - Random";
        LibraryWorkflow: Codeunit "Library - Workflow";
        LibraryJobQueue: Codeunit "Library - Job Queue";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibraryDocumentApprovals: Codeunit "Library - Document Approvals";
        ExpenseReportApprovalMgmt: Codeunit "Expense Report Approval Mgmt";
        IsInitialized: Boolean;
        InvalidApprovalStatusErr: Label 'Status must be Released or Rejected for Expense Report No. %1.', Comment = '%1 - Expense Report No.';
        ReOpenMustBeDisabledErr: Label 'Reopen action must be disabled.';
        ReOpenMustBeEnabledErr: Label 'Reopen action must be Enabled.';
        SubmitMustBeDisabledErr: Label 'Submit action must be disabled.';
        SubmitMustBeEnabledErr: Label 'Submit action must be enabled.';
        ReleaseMustBeDisabledErr: Label 'Release action must be disabled.';
        ReleaseMustBeEnabledErr: Label 'Release action must be enabled.';
        ValueMustBeEqualErr: Label '%1 must be equal to %2 in the %3.', Comment = '%1 = Field Caption , %2 = Expected Value, %3 = Table Caption';
        OnlyBCUserCanApproveErr: Label 'Expense user %2 cannot be an approver because no user in Business Central has %1 as their Microsoft 365 authentication email. Make sure a Business Central user exists whose Microsoft 365 authentication email matches the expense user''s email.', Comment = '%1 - Email, %2 - Expense User No.';
        CannotDisableApprovalWorkflowErr: Label 'You cannot disable approval workflow because there are expense reports pending approval. Please complete or cancel the approval process for those expense reports before disabling this feature.';
        CannotDisableApprovalsErr: Label 'You cannot disable approvals because there are expense reports pending approval. Please complete or cancel the approval process for those expense reports before disabling this feature.';
        ApprovalsNotEnabledErr: Label 'The expense report cannot be submitted for approval because %1 is turned off in %2. Turn on %1 to submit expense reports for approval.', Comment = '%1 = Enable Approvals field caption, %2 = Expense Agent Setup table caption';
        ApproveActionMustBeVisibleErr: Label 'Approve action must be visible for the assigned approver.';
        RejectActionMustBeVisibleErr: Label 'Reject action must be visible for the assigned approver.';
        ApproveActionMustNotBeVisibleErr: Label 'Approve action must not be visible when the user is not the assigned approver.';
        MissingExpenseUserMessagePartTxt: Label 'Please configure your user';

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure ApproveExpenseReport()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO 580546] Verify that the user can approve an Expense Report when submitted for approval.
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [WHEN] Submit Expense Report for Approval.
        SubmitExpenseReportForApproval(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Pending Approval.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Pending Approval");

        // [THEN] Verify the unlimited owner is assigned as the approver of their own report.
        VerifyApproverInExpenseReport(ExpenseReportHeader, ExpenseUser[1]."No.", ExpenseUser[1]."User Id For Approvals");

        // [WHEN] Approve Expense Report.
        ApproveExpenseReport(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Approved.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Approved");
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure ReopenApprovedExpenseReport()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO 580546] Verify that the user can reopen an Approved Expense Report.
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [WHEN] Submit Expense Report for Approval.
        SubmitExpenseReportForApproval(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Pending Approval.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Pending Approval");

        // [WHEN] Approve Expense Report.
        ApproveExpenseReport(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Approved.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Approved");

        // [WHEN] Reopen Approved Expense Report.
        ReopenApprovedExpenseReport(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Pending Approval.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Pending Approval");
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure RejectExpenseReport()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO 580546] Verify that the user can reject an Expense Report when submitted for approval.
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [WHEN] Submit Expense Report for Approval.
        SubmitExpenseReportForApproval(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Pending Approval.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Pending Approval");

        // [WHEN] Reject Expense Report.
        RejectExpenseReport(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Rejected.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Rejected");
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure ReopenSubmittedExpenseReport()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO 580546] Verify that the user can reopen a Expense Report.
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [WHEN] Submit Expense Report for Approval.
        SubmitExpenseReportForApproval(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Pending Approval.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Pending Approval");

        // [WHEN] Reopen Expense Report.
        ReopenSubmittedExpenseReport(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Reopened.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::Open);
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure ReSubmitExpenseReportWhenExpenseReportIsRejected()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO 580546] Verify that the user can resubmit an Expense Report when rejected.
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [WHEN] Submit Expense Report for Approval.
        SubmitExpenseReportForApproval(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Pending Approval.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Pending Approval");

        // [WHEN] Reject Expense Report.
        RejectExpenseReport(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Rejected.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Rejected");

        // [WHEN] Submit Expense Report for Approval.
        ExpenseReportApprovalMgmt.Submit(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Pending Approval.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Pending Approval");
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure ReOpenSubmitExpenseReportWhenExpenseReportIsRejected()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO 580546] Verify that the user can reopen an Expense Report when rejected.
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [WHEN] Submit Expense Report for Approval.
        SubmitExpenseReportForApproval(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Pending Approval.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Pending Approval");

        // [WHEN] Reject Expense Report.
        RejectExpenseReport(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Rejected.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Rejected");

        // [WHEN] Reopen Submitted Expense Report.
        ReopenSubmittedExpenseReport(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Open.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::Open);
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure ApproveCannotBeExecutedWhenExpenseReportIsRejected()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO 580546] Verify that the Approve action cannot be executed when Expense Report is rejected.
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [WHEN] Submit Expense Report for Approval.
        SubmitExpenseReportForApproval(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Pending Approval.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Pending Approval");

        // [WHEN] Reject Expense Report.
        RejectExpenseReport(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Rejected.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Rejected");

        // [WHEN] Approve Expense Report.
        asserterror ExpenseReportApprovalMgmt.Approve(ExpenseReportHeader);

        // [THEN] Verify Approve action cannot be executed when Expense Report is rejected.
        Assert.ExpectedTestFieldError(ExpenseReportHeader.FieldCaption(Status), Format(ExpenseReportHeader.Status::"Pending Approval"));
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler')]
    procedure ApproveCannotBeExecutedWhenExpenseReportIsNotSubmitted()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO 580546] Verify that the Approve action cannot be executed when Expense Report is not submitted.
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [WHEN] Approve Expense Report.
        asserterror ExpenseReportApprovalMgmt.Approve(ExpenseReportHeader);

        // [THEN] Verify Approve action cannot be executed when Expense Report is not submitted.
        Assert.ExpectedTestFieldError(ExpenseReportHeader.FieldCaption(Status), Format(ExpenseReportHeader.Status::"Pending Approval"));
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler')]
    procedure RejectCannotBeExecutedWhenExpenseReportIsNotSubmitted()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO 580546] Verify that the Reject action cannot be executed when Expense Report is not submitted.
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [WHEN] Reject Expense Report.
        asserterror ExpenseReportApprovalMgmt.Reject(ExpenseReportHeader);

        // [THEN] Verify Reject action cannot be executed when Expense Report is not submitted.
        Assert.ExpectedTestFieldError(ExpenseReportHeader.FieldCaption(Status), Format(ExpenseReportHeader.Status::"Pending Approval"));
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure ReopenSubmittedCanBeExecutedWhenExpenseReportIsApproved()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO 580546] Verify that the Reopen action can be executed when Expense Report is approved.
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [WHEN] Submit Expense Report for Approval.
        SubmitExpenseReportForApproval(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Pending Approval.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Pending Approval");

        // [WHEN] Approve Expense Report.
        ApproveExpenseReport(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Approved.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Approved");

        // [WHEN] Reopen Submitted Expense Report.
        ExpenseReportApprovalMgmt.ReopenSubmitted(ExpenseReportHeader);

        // [THEN] Verify Reopen action can be executed when Expense Report is approved.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::Open);
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure SubmitCannotBeExecutedWhenExpenseReportIsApproved()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO 580546] Verify that the Submit action cannot be executed when Expense Report is approved.
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [WHEN] Submit Expense Report for Approval.
        SubmitExpenseReportForApproval(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Pending Approval.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Pending Approval");

        // [WHEN] Approve Expense Report.
        ApproveExpenseReport(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Approved.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Approved");

        // [WHEN] Submit Expense Report.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        asserterror ExpenseReportApprovalMgmt.Submit(ExpenseReportHeader);

        // [THEN] Verify Submit action cannot be executed when Expense Report is approved.
        Assert.ExpectedError(StrSubstNo(InvalidApprovalStatusErr, ExpenseReportHeader."No."));
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure RejectCannotBeExecutedWhenExpenseReportIsApproved()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO 580546] Verify that the Reject action cannot be executed when Expense Report is approved.
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [WHEN] Submit Expense Report for Approval.
        SubmitExpenseReportForApproval(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Pending Approval.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Pending Approval");

        // [WHEN] Approve Expense Report.
        ApproveExpenseReport(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Approved.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Approved");

        // [WHEN] Reject Expense Report.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        asserterror ExpenseReportApprovalMgmt.Reject(ExpenseReportHeader);

        // [THEN] Verify Reject action cannot be executed when Expense Report is approved.
        Assert.ExpectedTestFieldError(ExpenseReportHeader.FieldCaption(Status), Format(ExpenseReportHeader.Status::"Pending Approval"));
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure ActionMustBeDisabledAndEnabledWhenSubmitExpenseReport()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportPage: TestPage "Expense Report";
    begin
        // [SCENARIO 580546] Verify that the actions are enabled/disabled correctly when Expense Report is submitted for approval.
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [WHEN] Open Expense Report Page.
        ExpenseReportPage.OpenView();
        ExpenseReportPage.GotoRecord(ExpenseReportHeader);

        // [THEN] Verify ReopenSubmitted action is disabled.
        Assert.IsFalse(ExpenseReportPage.ReopenSubmitted.Enabled(), ReOpenMustBeDisabledErr);

        // [WHEN] Submit Expense Report for Approval.
        ExpenseReportPage.Submit.Invoke();

        // [THEN] Verify Expense Report status is set to Pending Approval.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Pending Approval");

        // [THEN] "Reopen" is enabled.
        Assert.IsTrue(ExpenseReportPage.ReopenSubmitted.Enabled(), ReOpenMustBeEnabledErr);

        // [THEN] "Submit" is disabled.
        Assert.IsFalse(ExpenseReportPage.Submit.Enabled(), SubmitMustBeDisabledErr);
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure ActionMustBeDisabledAndEnabledWhenReOpenSubmitExpenseReport()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportPage: TestPage "Expense Report";
    begin
        // [SCENARIO 580546] Verify that the actions are enabled/disabled correctly when Expense Report is ReOpen Submit for approval.
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [GIVEN] Open Expense Report Page.
        ExpenseReportPage.OpenView();
        ExpenseReportPage.GotoRecord(ExpenseReportHeader);

        // [WHEN] Submit Expense Report for Approval.
        ExpenseReportPage.Submit.Invoke();

        // [THEN] "Submit" is disabled.
        Assert.IsFalse(ExpenseReportPage.Submit.Enabled(), SubmitMustBeDisabledErr);

        // [WHEN] ReopenSubmitted Expense Report.
        ExpenseReportPage.ReopenSubmitted.Invoke();

        // [THEN] Verify Expense Report status is set to Open.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::Open);

        // [WHEN] Release Expense Report.
        ExpenseReportPage.Release.Invoke();

        // [THEN] Action "Submit" is enabled.
        Assert.IsTrue(ExpenseReportPage.Submit.Enabled(), SubmitMustBeEnabledErr);

        // [THEN] Action "Reopen" is disabled.
        Assert.IsFalse(ExpenseReportPage.ReopenSubmitted.Enabled(), ReOpenMustBeDisabledErr);
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure ReleaseActionIsDisabledWhenExpReportIsSubmittedForApproval()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportPage: TestPage "Expense Report";
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 629915] Release action is disabled when Expense Report is submitted for approval
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [GIVEN] Open Expense Report Page.
        ExpenseReportPage.OpenView();
        ExpenseReportPage.GotoRecord(ExpenseReportHeader);

        // [WHEN] Submit Expense Report for Approval.
        ExpenseReportPage.Submit.Invoke();

        // [THEN] Verify Expense Report status is set to Pending Approval.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Pending Approval");

        // [THEN] Release action is disabled.
        Assert.IsFalse(ExpenseReportPage.Release.Enabled(), ReleaseMustBeDisabledErr);
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure ReleaseActionIsDisabledWhenExpReportIsApproved()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportPage: TestPage "Expense Report";
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 629915] Release action is disabled when Expense Report is approved
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [GIVEN] Submit Expense Report for Approval.
        SubmitExpenseReportForApproval(ExpenseReportHeader);

        // [GIVEN] Approve Expense Report.
        ApproveExpenseReport(ExpenseReportHeader);

        // [WHEN] Open Expense Report Page.
        ExpenseReportPage.OpenView();
        ExpenseReportPage.GotoRecord(ExpenseReportHeader);

        // [THEN] Release action is disabled.
        Assert.IsFalse(ExpenseReportPage.Release.Enabled(), ReleaseMustBeDisabledErr);
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure ReleaseActionIsEnabledWhenExpReportIsOpen()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportPage: TestPage "Expense Report";
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 629915] Release action is enabled when Expense Report is reopened to Open status
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [GIVEN] Open Expense Report Page.
        ExpenseReportPage.OpenView();
        ExpenseReportPage.GotoRecord(ExpenseReportHeader);

        // [GIVEN] Submit Expense Report for Approval.
        ExpenseReportPage.Submit.Invoke();

        // [WHEN] Reopen Submitted Expense Report.
        ExpenseReportPage.ReopenSubmitted.Invoke();

        // [THEN] Verify Expense Report status is set to Open.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::Open);

        // [THEN] Release action is enabled.
        Assert.IsTrue(ExpenseReportPage.Release.Enabled(), ReleaseMustBeEnabledErr);
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure ReleaseActionIsDisabledOnManagerPageWhenPendingApproval()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        ManagerExpenseReportPage: TestPage "Manager Expense Report";
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 629915] Release action is disabled on Manager Expense Report page when status is Pending Approval
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [GIVEN] Submit Expense Report for Approval.
        SubmitExpenseReportForApproval(ExpenseReportHeader);

        // [WHEN] Open Manager Expense Report Page.
        ManagerExpenseReportPage.OpenView();
        ManagerExpenseReportPage.GotoRecord(ExpenseReportHeader);

        // [THEN] Release action is disabled.
        Assert.IsFalse(ManagerExpenseReportPage.Release.Enabled(), ReleaseMustBeDisabledErr);
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure ReleaseActionIsDisabledOnManagerPageWhenApproved()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        ManagerExpenseReportPage: TestPage "Manager Expense Report";
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 629915] Release action is disabled on Manager Expense Report page when status is Approved
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [GIVEN] Submit Expense Report for Approval.
        SubmitExpenseReportForApproval(ExpenseReportHeader);

        // [GIVEN] Approve Expense Report.
        ApproveExpenseReport(ExpenseReportHeader);

        // [WHEN] Open Manager Expense Report Page.
        ManagerExpenseReportPage.OpenView();
        ManagerExpenseReportPage.GotoRecord(ExpenseReportHeader);

        // [THEN] Release action is disabled.
        Assert.IsFalse(ManagerExpenseReportPage.Release.Enabled(), ReleaseMustBeDisabledErr);
    end;

    [Test]
    procedure UserIdForApprovalMustBeUpdatedWhenCanApproveEnabledAndBCUserExists()
    var
        ExpenseUser: Record "Expense User";
        UserName: Code[50];
        UserEmail: Text[80];
    begin
        // [SCENARIO 623831] Verify that the User ID for Approval is updated when Can Approve is enabled and BC user with same email exists.
        Initialize();

        // [GIVEN] Create a BC user with email.
        UserName := CopyStr(LibraryRandom.RandText(50), 1, 50);
        UserEmail := UserName + '@' + 'example.com';

        // [GIVEN] Create a user with Email.
        CreateUserWithEmail(UserName, UserEmail);

        // [WHEN] Create an expense user with same email and Can Approve enabled.
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        ExpenseUser.Validate("E-mail", UserEmail);
        ExpenseUser.Validate("Can Approve", true);
        ExpenseUser.Modify(true);

        // [THEN] Verify that the user ID for approvals is set to the BC user name.
        Assert.AreEqual(
            UserName,
            ExpenseUser."User Id For Approvals",
            StrSubstNo(ValueMustBeEqualErr, ExpenseUser.FieldCaption("User Id For Approvals"), UserName, ExpenseUser.TableCaption()));
    end;

    [Test]
    procedure SystemMustThrowAnErrorWhenCanApproveEnabledAndNoBCUserExists()
    var
        ExpenseUser: Record "Expense User";
        UserEmail: Text[80];
    begin
        // [SCENARIO 623831] Verify that the system throws an error when Can Approve is enabled and no BC user with same email exists.
        Initialize();

        // [GIVEN] Create a user with Email.
        UserEmail := CopyStr(LibraryRandom.RandText(50), 1, 50) + '@' + 'example.com';

        // [WHEN] Create an expense user with same email and Can Approve enabled.
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        ExpenseUser.Validate("E-mail", UserEmail);
        asserterror ExpenseUser.Validate("Can Approve", true);

        // [THEN] Verify that the system throws an error.
        Assert.ExpectedError(StrSubstNo(OnlyBCUserCanApproveErr, UserEmail, ExpenseUser."No."));
    end;

    [Test]
    procedure SystemMustThrowAnErrorWhenEmailChangesToNoBCUserAndCanApproveEnabled()
    var
        ExpenseUser: Record "Expense User";
        UserName: Code[50];
        UserEmail: Text[80];
    begin
        // [SCENARIO 623831] Verify that the system throws an error when email changes to no BC user and Can Approve is enabled.
        Initialize();

        // [GIVEN] Create a BC user with email.
        UserName := CopyStr(LibraryRandom.RandText(50), 1, 50);
        UserEmail := UserName + '@' + 'example.com';

        // [GIVEN] Create a user with Email.
        CreateUserWithEmail(UserName, UserEmail);

        // [WHEN] Create an expense user with same email and Can Approve enabled.
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        ExpenseUser.Validate("E-mail", UserEmail);
        ExpenseUser.Validate("Can Approve", true);
        ExpenseUser.Modify(true);

        // [THEN] Verify that the user ID for approvals is set to the BC user name.
        Assert.AreEqual(
            UserName,
            ExpenseUser."User Id For Approvals",
            StrSubstNo(ValueMustBeEqualErr, ExpenseUser.FieldCaption("User Id For Approvals"), UserName, ExpenseUser.TableCaption()));

        // [WHEN] Change email to another email with no BC user and Can Approve enabled.
        UserEmail := CopyStr(LibraryRandom.RandText(50), 1, 50) + '@' + 'example.com';
        asserterror ExpenseUser.Validate("E-mail", UserEmail);

        // [THEN] Verify that the system throws an error.
        Assert.ExpectedError(StrSubstNo(OnlyBCUserCanApproveErr, UserEmail, ExpenseUser."No."));
    end;

    [Test]
    procedure SystemMustThrowAnErrorWhenCanApproveEnabledAndEmailIsBlank()
    var
        ExpenseUser: Record "Expense User";
    begin
        // [SCENARIO 623831] Verify that the system throws an error when Can Approve is enabled and email is blank.
        Initialize();

        // [WHEN] Create an expense user with blank email and Can Approve enabled.
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        asserterror ExpenseUser.Validate("Can Approve", true);

        // [THEN] Verify that the system throws an error.
        Assert.ExpectedTestFieldError(ExpenseUser.FieldCaption("E-mail"), '');
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure ExpenseReportIsPostedWhenExpenseReportIsApproved()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        PostedExpenseReportHeader: Record "Posted Expense Report Header";
        ExpenseReportPost: Codeunit "Expense Report-Post";
    begin
        // [SCENARIO 580546] Verify that the Expense Report is posted when Expense Report is approved.
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [GIVEN] Submit Expense Report for Approval.
        SubmitExpenseReportForApproval(ExpenseReportHeader);

        // [WHEN] Approve Expense Report.
        ApproveExpenseReport(ExpenseReportHeader);

        // [THEN] Verify Expense Report status is set to Approved.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Approved");

        // [WHEN] Post Expense Report.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        ExpenseReportPost.PostExpenseReport(ExpenseReportHeader);

        // [THEN] Verify Expense Report is posted.
        PostedExpenseReportHeader.SetRange("Expense User No.", ExpenseReportHeader."Expense User No.");
        Assert.RecordIsNotEmpty(PostedExpenseReportHeader);
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure CannotDisableApprovalWorkflow_WhenPendingApprovalExists()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseReportHeader: Record "Expense Report Header";
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
    begin
        // [SCENARIO 621999] Approval workflow cannot be disabled if there are expense reports pending approval.
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] Create User Setups and chain of approvers.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);

        // [GIVEN] Create and Release Expense Report.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [GIVEN] Submit Expense Report for Approval.
        SubmitExpenseReportForApproval(ExpenseReportHeader);

        // [WHEN] Try to disable approval workflow.
        ExpenseAgentSetup.GetRecordOnce();
        asserterror ExpenseAgentSetup.Validate("Enable Approval Workflow", false);

        // [THEN] Verify that an error is thrown when trying to disable approval workflow.
        Assert.ExpectedError(CannotDisableApprovalWorkflowErr);
    end;

    [Test]
    procedure CanDisableApprovalWorkflow_WhenNoPendingApproval()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        // [SCENARIO 621999] Verify Approval workflow can be disabled if no expense reports are pending approval.
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [WHEN] Try to disable approval workflow.
        ExpenseAgentSetup.GetRecordOnce();
        ExpenseAgentSetup.Validate("Enable Approval Workflow", false);
        ExpenseAgentSetup.Modify(true);

        // [THEN] Verify that approval workflow is disabled successfully.
        Assert.IsFalse(
            ExpenseAgentSetup."Enable Approval Workflow",
            StrSubstNo(ValueMustBeEqualErr, ExpenseAgentSetup.FieldCaption("Enable Approval Workflow"), false, ExpenseAgentSetup.TableCaption()));
    end;

    [Test]
    procedure EnableApprovalsIsTurnedOnByDefault()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        // [SCENARIO 649594] Approvals are turned on by default.
        Initialize();

        // [WHEN] A new Expense Agent Setup record is initialized.
        ExpenseAgentSetup.Init();

        // [THEN] Enable Approvals is turned on.
        Assert.IsTrue(
            ExpenseAgentSetup."Enable Approvals",
            StrSubstNo(ValueMustBeEqualErr, ExpenseAgentSetup.FieldCaption("Enable Approvals"), true, ExpenseAgentSetup.TableCaption()));
    end;

    [Test]
    procedure ApprovalsCannotBeTurnedOffWhileApprovalSettingsAreOn()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        // [SCENARIO 649594] Approvals cannot be turned off while the approval workflow is still on, but can be once the approval settings are off.
        Initialize();

        // [GIVEN] The approval workflow is turned on.
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."Enable Approval Workflow" := true;
        ExpenseAgentSetup.Modify();

        // [WHEN] Approvals are turned off.
        asserterror ExpenseAgentSetup.Validate("Enable Approvals", false);

        // [THEN] An error asks to turn off the approval workflow first.
        Assert.ExpectedTestFieldError(ExpenseAgentSetup.FieldCaption("Enable Approval Workflow"), Format(false));

        // [WHEN] The approval settings are turned off and approvals are turned off again.
        ExpenseAgentSetup."Enable Approval Workflow" := false;
        ExpenseAgentSetup."Enable Approval Notif." := false;
        ExpenseAgentSetup."Allow Interim Approvers" := false;
        ExpenseAgentSetup."Allow Change Interim Approver" := false;
        ExpenseAgentSetup.Validate("Enable Approvals", false);

        // [THEN] Approvals are turned off.
        ExpenseAgentSetup.TestField("Enable Approvals", false);
    end;

    [Test]
    procedure ApprovalWorkflowCannotBeTurnedOnWhenApprovalsAreOff()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        // [SCENARIO 649594] The approval workflow cannot be turned on while approvals are turned off.
        Initialize();

        // [GIVEN] Approvals are turned off.
        LibraryExpense.UpdateEnableApprovalsInAgentSetup(false);

        // [WHEN] The approval workflow is turned on.
        ExpenseAgentSetup.Get();
        asserterror ExpenseAgentSetup.Validate("Enable Approval Workflow", true);

        // [THEN] An error states that Enable Approvals must be turned on.
        Assert.ExpectedTestFieldError(ExpenseAgentSetup.FieldCaption("Enable Approvals"), Format(true));
    end;

    [Test]
    procedure InterimApproversCannotBeAllowedWhenApprovalsAreOff()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        // [SCENARIO 649594] Interim approvers cannot be allowed while approvals are turned off.
        Initialize();

        // [GIVEN] Approvals are turned off.
        LibraryExpense.UpdateEnableApprovalsInAgentSetup(false);

        // [WHEN] Interim approvers are allowed.
        ExpenseAgentSetup.Get();
        asserterror ExpenseAgentSetup.Validate("Allow Interim Approvers", true);

        // [THEN] An error states that Enable Approvals must be turned on.
        Assert.ExpectedTestFieldError(ExpenseAgentSetup.FieldCaption("Enable Approvals"), Format(true));
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure ApprovalsCannotBeTurnedOffWhenPendingApprovalExists()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseReportHeader: Record "Expense Report Header";
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
    begin
        // [SCENARIO 649594] Approvals cannot be turned off while an expense report is pending approval.
        Initialize();

        // [GIVEN] Enable Approval Workflow.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] An expense report submitted for approval.
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);
        SubmitExpenseReportForApproval(ExpenseReportHeader);

        // [WHEN] Approvals are turned off.
        ExpenseAgentSetup.GetRecordOnce();
        asserterror ExpenseAgentSetup.Validate("Enable Approvals", false);

        // [THEN] An error states that an expense report is pending approval.
        Assert.ExpectedError(CannotDisableApprovalsErr);
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure ReleasedExpenseReportIsPostedWhenApprovalsAreOff()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        PostedExpenseReportHeader: Record "Posted Expense Report Header";
        ExpenseReportPost: Codeunit "Expense Report-Post";
    begin
        // [SCENARIO 649594] A released expense report is posted without approval when approvals are turned off.
        Initialize();

        // [GIVEN] Approval workflow is turned on, which requires approval before posting, and a released expense report.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [GIVEN] Approvals are turned off.
        TurnOffApprovalsKeepingApprovalWorkflow();

        // [WHEN] Post Expense Report.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        ExpenseReportPost.PostExpenseReport(ExpenseReportHeader);

        // [THEN] The expense report is posted without being approved.
        PostedExpenseReportHeader.SetRange("Expense User No.", ExpenseReportHeader."Expense User No.");
        Assert.RecordIsNotEmpty(PostedExpenseReportHeader);
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler')]
    procedure SubmitFailsWhenApprovalsAreOff()
    var
        CurrentUserSetup: Record "User Setup";
        FinalApproverUserSetup: Record "User Setup";
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        // [SCENARIO 649594] An expense report cannot be submitted for approval when approvals are turned off.
        Initialize();

        // [GIVEN] Approval workflow is turned on and a released expense report.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);
        CreateUserSetupsAndChainOfApprovers(CurrentUserSetup, FinalApproverUserSetup, ExpenseUser);
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [GIVEN] Approvals are turned off.
        TurnOffApprovalsKeepingApprovalWorkflow();

        // [WHEN] The expense report is submitted.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        asserterror ExpenseReportHeader.PerformManualPendingApproval(ExpenseUser[1]."No.");

        // [THEN] An error states that approvals are turned off.
        Assert.ExpectedError(StrSubstNo(ApprovalsNotEnabledErr, ExpenseAgentSetup.FieldCaption("Enable Approvals"), ExpenseAgentSetup.TableCaption()));
    end;

    [Test]
    procedure ApprovalFieldsOnExpenseUserAreDisabledWhenApprovalsAreOff()
    var
        ExpenseUser: Record "Expense User";
        ExpenseUserPage: TestPage "Expense User";
    begin
        // [SCENARIO 649594] The approval fields on the expense user are disabled when approvals are turned off.
        Initialize();

        // [GIVEN] An expense user who can approve.
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        ExpenseUser."Can Approve" := true;
        ExpenseUser.Modify();

        // [WHEN] The expense user is opened while approvals are turned on.
        ExpenseUserPage.OpenEdit();
        ExpenseUserPage.GoToRecord(ExpenseUser);

        // [THEN] The approval fields and actions are available.
        Assert.IsTrue(ExpenseUserPage."Can Approve".Editable(), 'Can Approve must be editable when approvals are turned on.');
        Assert.IsTrue(ExpenseUserPage.ApproverName.Enabled(), 'The approver must be enabled when approvals are turned on.');
        Assert.IsTrue(ExpenseUserPage.ApprovalSetup.Enabled(), 'The approval setup action must be enabled when approvals are turned on.');
        Assert.IsTrue(ExpenseUserPage."Alternate Approvers".Enabled(), 'The alternate approvers action must be enabled when approvals are turned on.');
        ExpenseUserPage.Close();

        // [GIVEN] Approvals are turned off.
        LibraryExpense.UpdateEnableApprovalsInAgentSetup(false);

        // [WHEN] The expense user is opened.
        ExpenseUserPage.OpenEdit();
        ExpenseUserPage.GoToRecord(ExpenseUser);

        // [THEN] The approval fields and actions are disabled.
        Assert.IsFalse(ExpenseUserPage."Can Approve".Editable(), 'Can Approve must not be editable when approvals are turned off.');
        Assert.IsFalse(ExpenseUserPage.ApproverName.Enabled(), 'The approver must be disabled when approvals are turned off.');
        Assert.IsFalse(ExpenseUserPage.ApprovalSetup.Enabled(), 'The approval setup action must be disabled when approvals are turned off.');
        Assert.IsFalse(ExpenseUserPage."Alternate Approvers".Enabled(), 'The alternate approvers action must be disabled when approvals are turned off.');
        ExpenseUserPage.Close();
    end;

    [Test]
    procedure ApprovalSettingsOnSetupPageAreDisabledWhenApprovalsAreOff()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseAgentSetupPage: TestPage "Expense Agent Setup";
    begin
        // [SCENARIO 649594] The approval settings on the Expense Management Setup page are disabled when approvals are turned off.
        Initialize();

        // [GIVEN] The setup page is opened while approvals, the workflow, and interim approver settings are turned on.
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."Enable Approvals" := true;
        ExpenseAgentSetup."Enable Approval Workflow" := true;
        ExpenseAgentSetup."Enable Approval Notif." := false;
        ExpenseAgentSetup."Allow Change Interim Approver" := true;
        ExpenseAgentSetup."Allow Interim Approvers" := true;
        ExpenseAgentSetup.Modify();
        ExpenseAgentSetupPage.OpenEdit();
        Assert.IsTrue(ExpenseAgentSetupPage."Enable Approval Workflow".Enabled(), 'The approval workflow must be enabled when approvals are turned on.');
        Assert.IsTrue(ExpenseAgentSetupPage.DefaultApprover.Enabled(), 'The default approver must be enabled when approvals are turned on.');
        Assert.IsTrue(ExpenseAgentSetupPage."Allow Interim Approvers".Visible(), 'Interim approvers must be visible on setup.');

        // [WHEN] The prerequisites and then approvals are turned off on the page.
        ExpenseAgentSetupPage."Enable Approval Workflow".SetValue(false);
        ExpenseAgentSetupPage."Allow Change Interim Approver".SetValue(false);
        ExpenseAgentSetupPage."Allow Interim Approvers".SetValue(false);
        ExpenseAgentSetupPage."Enable Approvals".SetValue(false);

        // [THEN] The approval settings are disabled.
        Assert.IsFalse(ExpenseAgentSetupPage."Enable Approval Workflow".Enabled(), 'The approval workflow must be disabled when approvals are turned off.');
        Assert.IsFalse(ExpenseAgentSetupPage.DefaultApprover.Enabled(), 'The default approver must be disabled when approvals are turned off.');
        Assert.IsFalse(ExpenseAgentSetupPage."Allow Interim Approvers".Enabled(), 'Interim approvers must be disabled when approvals are turned off.');
        Assert.IsFalse(ExpenseAgentSetupPage."Allow Change Interim Approver".Enabled(), 'Changing the interim approver must be disabled when interim approvers are turned off.');
        ExpenseAgentSetupPage.Close();

        ExpenseAgentSetup.Get();
        ExpenseAgentSetup.TestField("Enable Approvals", false);
        ExpenseAgentSetup.TestField("Enable Approval Workflow", false);
        ExpenseAgentSetup.TestField("Enable Approval Notif.", false);
        ExpenseAgentSetup.TestField("Allow Interim Approvers", false);
        ExpenseAgentSetup.TestField("Allow Change Interim Approver", false);
    end;

    [Test]
    procedure MissingExpenseUserThrowsActionableErrorForApproval()
    var
        ExpenseUser: Record "Expense User";
    begin
        // [SCENARIO 645040] Resolving the current expense user for approval raises an actionable error when no Expense User is configured.
        Initialize();

        // [GIVEN] Approval workflow is enabled.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [WHEN] Resolving the current expense user for approval.
        asserterror ExpenseReportApprovalMgmt.GetCurrentExpenseUserForApproval(ExpenseUser);

        // [THEN] The actionable missing-Expense-User error is raised for the current user.
        Assert.ExpectedError(MissingExpenseUserMessagePartTxt);
    end;

    [Test]
    procedure CurrentExpenseUserIsReturnedWhenPresentForApproval()
    var
        ExpenseUser: Record "Expense User";
        UserSetup: Record "User Setup";
    begin
        // [SCENARIO 645040] Resolving the current expense user for approval returns the configured record.
        Initialize();

        // [GIVEN] Approval workflow is enabled.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [GIVEN] The current user has a User Setup record.
        LibraryDocumentApprovals.CreateOrFindUserSetup(UserSetup, CopyStr(UserId(), 1, 50));
        Clear(UserSetup);

        // [GIVEN] The current user has an Expense User record.
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        ExpenseUser.Validate("User Id For Approvals", CopyStr(UserId(), 1, MaxStrLen(ExpenseUser."User Id For Approvals")));
        ExpenseUser.Modify(true);
        Clear(ExpenseUser);

        // [WHEN] Resolving the current expense user for approval.
        ExpenseReportApprovalMgmt.GetCurrentExpenseUserForApproval(ExpenseUser);

        // [THEN] The current user's Expense User record is returned without error.
        ExpenseUser.TestField("User Id For Approvals", CopyStr(UserId(), 1, MaxStrLen(ExpenseUser."User Id For Approvals")));
    end;

    [Test]
    procedure ManagerExpenseReportSurfacesMissingExpenseUserError()
    var
        ManagerExpenseReportPage: TestPage "Manager Expense Report";
    begin
        // [SCENARIO 645040] Opening Manager Expense Report raises the actionable error when approval workflow is enabled and no Expense User is configured.
        Initialize();

        // [GIVEN] Approval workflow is enabled.
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [WHEN] Opening the Manager Expense Report page.
        asserterror ManagerExpenseReportPage.OpenView();

        // [THEN] The actionable missing-Expense-User error is raised for the current user.
        Assert.ExpectedError(MissingExpenseUserMessagePartTxt);
    end;

    // [Test] // Disabled - will be re-enabled in work item 629484
    procedure ExpenseApprovalSetup_MissingEntraId_ThrowsError()
    var
        ExpenseUser: Record "Expense User";
        ApprovalSetup: Record "Expense Approval Setup";
    begin
        // [SCENARIO 624749] Verify Creating Expense Approval Setup for user without Entra Id throws error.
        Initialize();

        // [GIVEN] Enable SaaS feature.
        EnableSaaS(true);

        // [GIVEN] Create Expense User without Entra Id.
        LibraryExpense.CreateExpenseUser(ExpenseUser);

        // [WHEN] Try to create Expense Approval Setup.
        ApprovalSetup.Init();
        asserterror ApprovalSetup.Validate("Expense User No.", ExpenseUser."No.");

        // [THEN] Verify that an error is thrown when trying to create Expense Approval Setup for user without Entra Id.
        Assert.ExpectedError(ExpenseUser.FieldCaption("Entra Id"));
    end;

    [Test]
    procedure CannotEnableApprovalWorkflow_WhenAgentIsEnabled()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        // [SCENARIO 621999] Verify that approval workflow cannot be enabled if agent is enabled.
        Initialize();

        // [GIVEN] Set "Enable Agent" to true in "Expense Agent Setup".
        ExpenseAgentSetup.GetRecordOnce();
        ExpenseAgentSetup."Enable Agent" := true;
        ExpenseAgentSetup.Modify(true);

        // [WHEN] Enable Approval Workflow.
        asserterror LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(true);

        // [THEN] Verify that an error is thrown when trying to enable approval workflow.
        Assert.ExpectedTestFieldError(ExpenseAgentSetup.FieldCaption("Enable Agent"), Format(false));
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure ApproveExpenseReportFromExpenseReportCardInAgentMode()
    var
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportPage: TestPage "Expense Report";
    begin
        // [SCENARIO 642008] Assigned approver can approve an expense report from the Expense Report card page in agent mode.
        Initialize();

        // [GIVEN] Enable Agent.
        EnableAgent(true);

        // [GIVEN] Setup where the current user is the assigned approver.
        CreateSetupWhereCurrentUserIsApprover(ExpenseUser);

        // [GIVEN] Create and Release Expense Report for the submitter.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [GIVEN] Submit Expense Report for Approval.
        ExpenseReportHeader.PerformManualPendingApproval(ExpenseUser[1]."No.");

        // [GIVEN] Expense Report is pending approval with the current user as approver.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Pending Approval");
        VerifyApproverInExpenseReport(ExpenseReportHeader, ExpenseUser[2]."No.", CopyStr(UserId(), 1, 50));

        // [WHEN] Open the Expense Report card page and invoke Approve.
        ExpenseReportPage.OpenView();
        ExpenseReportPage.GotoRecord(ExpenseReportHeader);
        Assert.IsTrue(ExpenseReportPage.Approve.Visible(), ApproveActionMustBeVisibleErr);
        ExpenseReportPage.Approve.Invoke();
        ExpenseReportPage.Close();

        // [THEN] Expense Report status is set to Approved.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Approved");
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler,ConfirmHandler')]
    procedure RejectExpenseReportFromExpenseReportCardInAgentMode()
    var
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportPage: TestPage "Expense Report";
    begin
        // [SCENARIO 642008] Assigned approver can reject an expense report from the Expense Report card page in agent mode.
        Initialize();

        // [GIVEN] Enable Agent.
        EnableAgent(true);

        // [GIVEN] Setup where the current user is the assigned approver.
        CreateSetupWhereCurrentUserIsApprover(ExpenseUser);

        // [GIVEN] Create and Release Expense Report for the submitter.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);

        // [GIVEN] Submit Expense Report for Approval.
        ExpenseReportHeader.PerformManualPendingApproval(ExpenseUser[1]."No.");

        // [GIVEN] Expense Report is pending approval with the current user as approver.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Pending Approval");
        VerifyApproverInExpenseReport(ExpenseReportHeader, ExpenseUser[2]."No.", CopyStr(UserId(), 1, 50));

        // [WHEN] Open the Expense Report card page and invoke Reject.
        ExpenseReportPage.OpenView();
        ExpenseReportPage.GotoRecord(ExpenseReportHeader);
        Assert.IsTrue(ExpenseReportPage.Reject.Visible(), RejectActionMustBeVisibleErr);
        ExpenseReportPage.Reject.Invoke();
        ExpenseReportPage.Close();

        // [THEN] Expense Report status is set to Rejected.
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Rejected");
    end;

    [Test]
    [HandlerFunctions('ExpensesModalPageHandler')]
    procedure ApproveActionNotVisibleWhenAgentDisabledOnExpenseReportCard()
    var
        ExpenseUser: array[2] of Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportPage: TestPage "Expense Report";
    begin
        // [SCENARIO 642008] Approve/Reject actions are not visible on the Expense Report card page when Agent is not enabled.
        Initialize();

        // [GIVEN] Enable Agent to set up the approver and submit the report.
        EnableAgent(true);

        // [GIVEN] Setup where the current user is the assigned approver.
        CreateSetupWhereCurrentUserIsApprover(ExpenseUser);

        // [GIVEN] Create, Release and Submit Expense Report for Approval.
        CreateAndReleaseExpenseReport(ExpenseUser, ExpenseReportHeader);
        ExpenseReportHeader.PerformManualPendingApproval(ExpenseUser[1]."No.");
        VerifyExpenseReportDocumentStatus(ExpenseReportHeader, ExpenseReportHeader.Status::"Pending Approval");

        // [GIVEN] Disable Agent.
        EnableAgent(false);

        // [WHEN] Open the Expense Report card page.
        ExpenseReportPage.OpenView();
        ExpenseReportPage.GotoRecord(ExpenseReportHeader);

        // [THEN] Approve action is not visible.
        Assert.IsFalse(ExpenseReportPage.Approve.Visible(), ApproveActionMustNotBeVisibleErr);
    end;

    local procedure Initialize()
    var
        UserSetup: Record "User Setup";
        User: Record User;
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"WF Demo Exp. Report Approvals");
        LibraryVariableStorage.Clear();
        EnableSaaS(false);
        LibraryERMCountryData.CreateVATData();
        LibraryERMCountryData.UpdateGeneralPostingSetup();
        LibraryERMCountryData.UpdateVATPostingSetup();
        LibraryERMCountryData.UpdateJournalTemplMandatory(false);
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        LibraryExpense.InitializeExpenseSourceCode();
        LibraryExpense.UpdateUseRulesInAgentSetup(true);
        ResetApprovalAndAgentSetup();
        LibraryExpense.CleanUpBeforeTesting();
        LibraryExpense.CleanTransactionalData();
        LibraryWorkflow.DisableAllWorkflows();
        UserSetup.DeleteAll();
        // Remove test-created users to stay within the CI license user cap; keep the current session user.
        User.SetFilter("User Security ID", '<>%1', UserSecurityId());
        User.DeleteAll();
        if IsInitialized then
            exit;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"WF Demo Exp. Report Approvals");
        IsInitialized := true;
        BindSubscription(LibraryJobQueue);
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"WF Demo Exp. Report Approvals");
    end;

    local procedure CreateExpense(var Expense: Record Expense; ExpenseUser: Record "Expense User"; Refundable: Boolean; CurrencyCode: Code[10]; Amount: Decimal)
    var
        ExpenseCategory: Record "Expense Category";
    begin
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        LibraryExpense.CreateExpense(Expense, ExpenseUser."No.", ExpenseCategory.Code, '', '', Refundable, CurrencyCode, Amount);
        UpdateExpenseAccountInEmployeePostingGroup(ExpenseUser, ExpenseCategory.Code, ExpenseUser."No.");
    end;

    local procedure CreateAndReleaseExpenseReport(ExpenseUser: array[2] of Record "Expense User"; var ExpenseReportHeader: Record "Expense Report Header")
    var
        Expense: Record Expense;
        CreateExpenseReport: Codeunit "Create Expense Report";
        ReleaseExpenseDocument: Codeunit "Release Expense Document";
        ReleaseExpenseReportDocument: Codeunit "Release Exp. Report Document";
    begin
        CreateExpense(Expense, ExpenseUser[1], true, '', LibraryRandom.RandIntInRange(5000, 10000));
        ReleaseExpenseDocument.PerformManualCheckAndRelease(Expense);

        LibraryExpense.CreateExpenseReport(ExpenseReportHeader, ExpenseUser[1]."No.", Expense."Currency Code", Expense."VAT Bus. Posting Group");
        CreateExpenseReport.AddExpensesToReport(ExpenseReportHeader);
        ReleaseExpenseReportDocument.PerformManualCheckAndRelease(ExpenseReportHeader);
    end;

    local procedure SubmitExpenseReportForApproval(var ExpenseReportHeader: Record "Expense Report Header")
    var
        ExpenseReportPage: TestPage "Expense Report";
    begin
        ExpenseReportPage.OpenView();
        ExpenseReportPage.GotoRecord(ExpenseReportHeader);
        ExpenseReportPage.Submit.Invoke();
        ExpenseReportPage.Close();
    end;

    local procedure ApproveExpenseReport(var ExpenseReportHeader: Record "Expense Report Header")
    var
        ManagerExpenseReportPage: TestPage "Manager Expense Report";
    begin
        ManagerExpenseReportPage.OpenView();
        ManagerExpenseReportPage.GotoRecord(ExpenseReportHeader);
        ManagerExpenseReportPage.Approve.Invoke();
        ManagerExpenseReportPage.Close();
    end;

    local procedure ReopenApprovedExpenseReport(var ExpenseReportHeader: Record "Expense Report Header")
    var
        ManagerExpenseReportPage: TestPage "Manager Expense Report";
    begin
        ManagerExpenseReportPage.OpenView();
        ManagerExpenseReportPage.GotoRecord(ExpenseReportHeader);
        ManagerExpenseReportPage.ReopenApproved.Invoke();
        ManagerExpenseReportPage.Close();
    end;

    local procedure RejectExpenseReport(var ExpenseReportHeader: Record "Expense Report Header")
    var
        ManagerExpenseReportPage: TestPage "Manager Expense Report";
    begin
        ManagerExpenseReportPage.OpenView();
        ManagerExpenseReportPage.GotoRecord(ExpenseReportHeader);
        ManagerExpenseReportPage.Reject.Invoke();
        ManagerExpenseReportPage.Close();
    end;

    local procedure ReopenSubmittedExpenseReport(var ExpenseReportHeader: Record "Expense Report Header")
    var
        ExpenseReportPage: TestPage "Expense Report";
    begin
        ExpenseReportPage.OpenView();
        ExpenseReportPage.GotoRecord(ExpenseReportHeader);
        ExpenseReportPage.ReopenSubmitted.Invoke();
        ExpenseReportPage.Close();
    end;

    local procedure VerifyExpenseReportDocumentStatus(ExpenseReportHeader: Record "Expense Report Header"; Status: Enum "Expense Report Status")
    begin
        ExpenseReportHeader.SetRecFilter();
        ExpenseReportHeader.FindFirst();
        ExpenseReportHeader.TestField(Status, Status);
    end;

    local procedure CreateUserSetupsAndChainOfApprovers(var CurrentUserSetup: Record "User Setup"; var FinalApproverUserSetup: Record "User Setup"; var ExpenseUser: array[2] of Record "Expense User")
    var
        ExpenseApprovalSetup: Record "Expense Approval Setup";
        UserEmail: Text[80];
    begin
        LibraryDocumentApprovals.CreateOrFindUserSetup(CurrentUserSetup, CopyStr(UserId, 1, 50));

        UserEmail := GenerateUniqueEmail();
        CreateAndUpdateUserWithEmail(CurrentUserSetup."User ID", UserEmail);

        LibraryExpense.CreateExpenseUser(ExpenseUser[1]);
        ExpenseUser[1].Validate("E-mail", UserEmail);
        ExpenseUser[1].Validate("Can Approve", true);
        ExpenseUser[1].Validate("Entra Id", CreateGuid());
        ExpenseUser[1].Validate("Unlimited Approval", true);
        ExpenseUser[1].Modify();

        LibraryDocumentApprovals.CreateMockupUserSetup(FinalApproverUserSetup);

        UserEmail := FinalApproverUserSetup."User ID" + '@' + 'example.com';
        CreateAndUpdateUserWithEmail(FinalApproverUserSetup."User ID", UserEmail);

        LibraryExpense.CreateExpenseUser(ExpenseUser[2]);
        ExpenseUser[2].Validate("E-mail", UserEmail);
        ExpenseUser[2].Validate("Can Approve", true);
        ExpenseUser[2].Validate("Entra Id", CreateGuid());
        ExpenseUser[2].Validate("Unlimited Approval", true);
        ExpenseUser[2].Modify();

        LibraryExpense.CreateExpenseApprovalSetup(ExpenseApprovalSetup, ExpenseUser[1]."No.", ExpenseUser[2]."No.");
    end;

    local procedure CreateSetupWhereCurrentUserIsApprover(var ExpenseUser: array[2] of Record "Expense User")
    var
        CurrentUserSetup: Record "User Setup";
        SubmitterUserSetup: Record "User Setup";
        ExpenseApprovalSetup: Record "Expense Approval Setup";
        UserEmail: Text[80];
    begin
        // [1] Submitter / report owner - a different user than the current one.
        LibraryDocumentApprovals.CreateMockupUserSetup(SubmitterUserSetup);
        UserEmail := SubmitterUserSetup."User ID" + '@' + 'example.com';
        CreateAndUpdateUserWithEmail(SubmitterUserSetup."User ID", UserEmail);

        LibraryExpense.CreateExpenseUser(ExpenseUser[1]);
        ExpenseUser[1].Validate("E-mail", UserEmail);
        ExpenseUser[1].Validate("Entra Id", CreateGuid());
        ExpenseUser[1].Modify();

        // [2] Approver - the current user.
        LibraryDocumentApprovals.CreateOrFindUserSetup(CurrentUserSetup, CopyStr(UserId, 1, 50));
        UserEmail := GenerateUniqueEmail();
        CreateAndUpdateUserWithEmail(CopyStr(UserId(), 1, 50), UserEmail);

        LibraryExpense.CreateExpenseUser(ExpenseUser[2]);
        ExpenseUser[2].Validate("E-mail", UserEmail);
        ExpenseUser[2].Validate("Can Approve", true);
        ExpenseUser[2].Validate("Entra Id", CreateGuid());
        ExpenseUser[2]."User Id For Approvals" := CopyStr(UserId(), 1, 50);
        ExpenseUser[2].Validate("Unlimited Approval", true);
        ExpenseUser[2].Modify();

        // Submitter's approver is the current user.
        LibraryExpense.CreateExpenseApprovalSetup(ExpenseApprovalSetup, ExpenseUser[1]."No.", ExpenseUser[2]."No.");
    end;

    local procedure EnableAgent(Enable: Boolean)
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        ExpenseAgentSetup.GetRecordOnce();
        ExpenseAgentSetup."Enable Agent" := Enable;
        ExpenseAgentSetup.Modify(true);
    end;

    local procedure ResetApprovalAndAgentSetup()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        ExpenseAgentSetup.GetRecordOnce();
        ExpenseAgentSetup."Enable Approval Workflow" := false;
        ExpenseAgentSetup."Enable Agent" := false;
        ExpenseAgentSetup.Modify();
    end;

    local procedure TurnOffApprovalsKeepingApprovalWorkflow()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        // Assigned directly: validating is not allowed while the approval workflow is on.
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."Enable Approvals" := false;
        ExpenseAgentSetup.Modify();
    end;

    local procedure CreateAndUpdateUserWithEmail(UserName: Code[50]; UserEmail: Text[80])
    var
        User: Record User;
    begin
        User.SetRange("User Name", UserName);
        if User.FindFirst() then begin
            User."Authentication Email" := UserEmail;
            User.Modify();
        end else
            CreateUserWithEmail(UserName, UserEmail);
    end;

    local procedure CreateUserWithEmail(UserName: Code[50]; UserEmail: Text[80])
    var
        User: Record User;
    begin
        User.Init();
        User."User Security ID" := CreateGuid();
        User."User Name" := UserName;
        User."Authentication Email" := UserEmail;
        User.Insert(true);
    end;

    local procedure GenerateUniqueEmail(): Text[80]
    begin
        // A globally unique authentication email. LibraryUtility.GenerateRandomEmail() is deterministic per test
        // (the framework resets the random seed each test), which causes duplicate authentication email collisions
        // across tests when the session user record is reused.
        exit(CopyStr(DelChr(LowerCase(Format(CreateGuid())), '=', '{}-') + '@test.local', 1, 80));
    end;

    local procedure VerifyApproverInExpenseReport(var ExpenseReportHeader: Record "Expense Report Header"; ApproverExpenseUserNo: Code[20]; ApproverExpenseUserID: Code[50])
    begin
        ExpenseReportHeader.SetRecFilter();
        ExpenseReportHeader.FindFirst();
        ExpenseReportHeader.TestField("Approver Expense User No.", ApproverExpenseUserNo);
        ExpenseReportHeader.TestField("Approver Expense User ID", ApproverExpenseUserID);
    end;

    local procedure UpdateExpenseAccountInEmployeePostingGroup(var ExpenseUser: Record "Expense User"; CategoryCode: Code[20]; ExpenseUserNo: Code[20])
    var
        ExpenseCategory: Record "Expense Category";
        Employee: Record Employee;
    begin
        ExpenseCategory.Get(CategoryCode);
        ExpenseUser.Get(ExpenseUserNo);
        Employee.Get(ExpenseUser."Employee No.");

        LibraryExpense.UpdateExpenseAccountInEmployeePostingGroup(Employee."Employee Posting Group");
    end;

    local procedure EnableSaaS(IsSaaS: Boolean)
    var
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
    begin
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(IsSaaS);
    end;

    [ModalPageHandler]
    procedure ExpensesModalPageHandler(var Expenses: TestPage Expenses)
    begin
        Expenses.OK().Invoke();
    end;

    [ConfirmHandler]
    procedure ConfirmHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;
}