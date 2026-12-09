// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;

codeunit 148329 "Expense Reports API Test"
{
    Subtype = Test;
    TestHttpRequestPolicy = AllowAllOutboundRequests;
    TestType = IntegrationTest;
    RequiredTestIsolation = Disabled;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Expense Report] [API]
    end;

    var
        Assert: Codeunit Assert;
        LibraryExpense: Codeunit "Library - Expense";
        LibraryGraphMgt: Codeunit "Library - Graph Mgt";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        APITestAuthHelper: Codeunit "Expense API Test Auth Helper";
        IsInitialized: Boolean;
        ExpenseReportsServiceNameTok: Label 'expenseReports', Locked = true;
        ApproveWithOutcomeActionTok: Label 'Microsoft.NAV.approvedExpenseReportWithOutcome', Locked = true;
        ApproveWithOverrideAndOutcomeActionTok: Label 'Microsoft.NAV.approvedExpenseReportWithPolicyOverrideAndOutcome', Locked = true;
        ActorNotActiveApproverErr: Label 'This expense report is awaiting approval from %1. Only that approver can approve or reject it.', Comment = '%1 = Expense User No. of the active approver';
        PolicyEvaluationNotCurrentCodeTok: Label 'PolicyEvaluationNotCurrent', Locked = true;

    [Test]
    procedure ApproveActionReturnsInterimHandoffOutcome()
    var
        Submitter: Record "Expense User";
        InterimApprover: Record "Expense User";
        FinalApprover: Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        Outcome: JsonObject;
    begin
        // [SCENARIO] The action returns the interim handoff outcome without relying on report-view routing.
        Initialize();

        // [GIVEN] A submitted report awaiting its interim approver.
        CreateApprovalReport(Submitter, InterimApprover, FinalApprover, ExpenseReportHeader, true);

        // [WHEN] The interim approver approves through the report API.
        Outcome := InvokeApprovalOutcome(GetReportURL(ExpenseReportHeader.SystemId), InterimApprover."No.", ApproveWithOutcomeActionTok, false);

        // [THEN] The response identifies the pending final stage without another report read.
        AssertApprovalOutcome(Outcome, ExpenseReportHeader.SystemId, 'Interim_x0020_Approved', false, FinalApprover."No.");
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        ExpenseReportHeader.TestField(Status, ExpenseReportHeader.Status::"Interim Approved");
        ExpenseReportHeader.TestField("Approver Expense User No.", FinalApprover."No.");
        RestoreApprovalSetup();
    end;

    [Test]
    procedure ApproveActionReturnsFinalApprovalOutcome()
    var
        Submitter: Record "Expense User";
        InterimApprover: Record "Expense User";
        FinalApprover: Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        Outcome: JsonObject;
    begin
        // [SCENARIO] Approval of the final stage reports completion and no next approver.
        Initialize();

        // [GIVEN] An interim-approved report awaiting its final approver.
        CreateApprovalReport(Submitter, InterimApprover, FinalApprover, ExpenseReportHeader, true);
        ExpenseReportHeader.PerformManualApproved(InterimApprover."No.", true);

        // [WHEN] The final approver approves through the outcome-returning action.
        Outcome := InvokeApprovalOutcome(GetReportURL(ExpenseReportHeader.SystemId), FinalApprover."No.", ApproveWithOutcomeActionTok, false);

        // [THEN] The response distinguishes full approval from an interim handoff.
        AssertApprovalOutcome(Outcome, ExpenseReportHeader.SystemId, 'Approved', true, '');
        RestoreApprovalSetup();
    end;

    [Test]
    procedure ApproveActionWithoutInterimReturnsCompletion()
    var
        Submitter: Record "Expense User";
        InterimApprover: Record "Expense User";
        FinalApprover: Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        Outcome: JsonObject;
    begin
        // [SCENARIO] A report without an interim stage completes in one approval action.
        Initialize();

        // [GIVEN] A submitted report without an interim approver.
        CreateApprovalReport(Submitter, InterimApprover, FinalApprover, ExpenseReportHeader, false);

        // [WHEN] The final approver approves through the outcome-returning action.
        Outcome := InvokeApprovalOutcome(GetReportURL(ExpenseReportHeader.SystemId), FinalApprover."No.", ApproveWithOutcomeActionTok, false);

        // [THEN] Approval is complete and no next approver is returned.
        AssertApprovalOutcome(Outcome, ExpenseReportHeader.SystemId, 'Approved', true, '');
        RestoreApprovalSetup();
    end;

    [Test]
    procedure ApproveActionReturnsActiveFinalAlternate()
    var
        Submitter: Record "Expense User";
        InterimApprover: Record "Expense User";
        FinalApprover: Record "Expense User";
        FinalAlternate: Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportApprovalMgmt: Codeunit "Expense Report Approval Mgmt";
        Outcome: JsonObject;
    begin
        // [SCENARIO] The outcome identifies the active final alternate, not the configured primary approver.
        Initialize();

        // [GIVEN] A submitted report with an interim approver and a final alternate.
        CreateApprovalReport(Submitter, InterimApprover, FinalApprover, ExpenseReportHeader, true);
        CreateApprover(FinalAlternate);
        ExpenseReportApprovalMgmt.AssignAlternateApprover(ExpenseReportHeader, FinalAlternate."No.", Submitter."No.");
        ExpenseReportHeader.TestField("Primary Final Approver No.", FinalApprover."No.");

        // [WHEN] The interim approver approves through the outcome-returning action.
        Outcome := InvokeApprovalOutcome(GetReportURL(ExpenseReportHeader.SystemId), InterimApprover."No.", ApproveWithOutcomeActionTok, false);

        // [THEN] The outcome routes the report to the active final alternate.
        AssertApprovalOutcome(Outcome, ExpenseReportHeader.SystemId, 'Interim_x0020_Approved', false, FinalAlternate."No.");
        RestoreApprovalSetup();
    end;

    [Test]
    procedure PolicyOverrideActionReturnsBothApprovalOutcomes()
    var
        Submitter: Record "Expense User";
        InterimApprover: Record "Expense User";
        FinalApprover: Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        InterimOutcome: JsonObject;
        FinalOutcome: JsonObject;
    begin
        // [SCENARIO] The policy-override action returns the same handoff and completion contract.
        Initialize();

        // [GIVEN] A submitted report with interim and final approval stages.
        CreateApprovalReport(Submitter, InterimApprover, FinalApprover, ExpenseReportHeader, true);

        // [WHEN] The interim approver approves with an explicit policy override.
        InterimOutcome := InvokeApprovalOutcome(
            GetReportURL(ExpenseReportHeader.SystemId), InterimApprover."No.", ApproveWithOverrideAndOutcomeActionTok, true);

        // [WHEN] The final approver approves with an explicit policy override.
        FinalOutcome := InvokeApprovalOutcome(
            GetReportURL(ExpenseReportHeader.SystemId), FinalApprover."No.", ApproveWithOverrideAndOutcomeActionTok, true);

        // [THEN] The original handoff response remains a snapshot after the final stage completes.
        AssertApprovalOutcome(InterimOutcome, ExpenseReportHeader.SystemId, 'Interim_x0020_Approved', false, FinalApprover."No.");
        AssertApprovalOutcome(FinalOutcome, ExpenseReportHeader.SystemId, 'Approved', true, '');
        RestoreApprovalSetup();
    end;

    [Test]
    procedure OutcomeActionsPreservePolicyValidation()
    var
        Submitter: Record "Expense User";
        InterimApprover: Record "Expense User";
        FinalApprover: Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseReportLine: Record "Expense Report Line";
        ExpensePolicy: Record "Expense Policy";
        Outcome: JsonObject;
    begin
        // [SCENARIO] Only an explicit policy override permits approval with unevaluated policies.
        Initialize();

        // [GIVEN] A submitted report with a policy that has not been evaluated.
        CreateApprovalReport(Submitter, InterimApprover, FinalApprover, ExpenseReportHeader, false);
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."Evaluate Policies" := true;
        ExpenseAgentSetup.Modify();
        ExpenseReportLine.SetRange("Document No.", ExpenseReportHeader."No.");
        ExpenseReportLine.FindFirst();
        LibraryExpense.CreateExpensePolicy(ExpensePolicy, ExpenseReportLine."Expense Category", 'Approval outcome validation policy');
        Assert.AreEqual(Enum::"Expense Policy Status"::"Not Evaluated", ExpenseReportLine.GetPolicyStatus(), 'The report must require policy evaluation before approval.');

        // [WHEN] Approval is requested without the policy-override parameter.
        asserterror InvokeApprovalOutcome(GetReportURL(ExpenseReportHeader.SystemId), FinalApprover."No.", ApproveWithOutcomeActionTok, false);

        // [THEN] Approval is rejected because policy evaluation is not current.
        Assert.ExpectedError(PolicyEvaluationNotCurrentCodeTok);

        // [WHEN] The policy-override action is called with the override disabled.
        asserterror InvokeApprovalOutcome(GetReportURL(ExpenseReportHeader.SystemId), FinalApprover."No.", ApproveWithOverrideAndOutcomeActionTok, false);

        // [THEN] Approval is rejected and the report remains pending.
        Assert.ExpectedError(PolicyEvaluationNotCurrentCodeTok);
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        ExpenseReportHeader.TestField(Status, ExpenseReportHeader.Status::"Pending Approval");

        // [WHEN] The same report is approved with an explicit policy override.
        Outcome := InvokeApprovalOutcome(GetReportURL(ExpenseReportHeader.SystemId), FinalApprover."No.", ApproveWithOverrideAndOutcomeActionTok, true);

        // [THEN] Approval completes.
        AssertApprovalOutcome(Outcome, ExpenseReportHeader.SystemId, 'Approved', true, '');
        RestoreApprovalSetup();
    end;

    [Test]
    procedure OutcomeActionsRejectInactiveApprovers()
    var
        Submitter: Record "Expense User";
        InterimApprover: Record "Expense User";
        FinalApprover: Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO] An outcome action does not bypass the active-approver check.
        Initialize();

        // [GIVEN] A submitted report awaiting its interim approver.
        CreateApprovalReport(Submitter, InterimApprover, FinalApprover, ExpenseReportHeader, true);

        // [WHEN] The inactive final approver calls the standard outcome action.
        asserterror InvokeApprovalOutcome(GetReportURL(ExpenseReportHeader.SystemId), FinalApprover."No.", ApproveWithOutcomeActionTok, false);

        // [THEN] The action rejects the inactive approver.
        Assert.ExpectedError(StrSubstNo(ActorNotActiveApproverErr, InterimApprover."No."));

        // [WHEN] The inactive final approver calls the policy-override outcome action.
        asserterror InvokeApprovalOutcome(GetReportURL(ExpenseReportHeader.SystemId), FinalApprover."No.", ApproveWithOverrideAndOutcomeActionTok, true);

        // [THEN] The override also rejects the inactive approver.
        Assert.ExpectedError(StrSubstNo(ActorNotActiveApproverErr, InterimApprover."No."));

        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        ExpenseReportHeader.TestField(Status, ExpenseReportHeader.Status::"Pending Approval");
        ExpenseReportHeader.TestField("Approver Expense User No.", InterimApprover."No.");
        RestoreApprovalSetup();
    end;

    local procedure InvokeApprovalOutcome(ReportURL: Text; ApproverExpenseUserNo: Code[20]; ActionName: Text; SkipPolicyValidation: Boolean) Outcome: JsonObject
    var
        RequestBody: JsonObject;
        Response: JsonObject;
        Value: JsonToken;
        RequestText: Text;
        ResponseText: Text;
    begin
        RequestBody.Add('approverExpenseUserNo', ApproverExpenseUserNo);
        if ActionName = ApproveWithOverrideAndOutcomeActionTok then
            RequestBody.Add('skipPolicyValidation', SkipPolicyValidation);
        RequestBody.WriteTo(RequestText);
        Commit();

        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(
            LibraryGraphMgt.AppendPathToTargetURL(ReportURL, '/' + ActionName), RequestText, ResponseText, 200);
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'The action response must be valid JSON.');
        Assert.IsTrue(Response.Get('value', Value), 'The action response must contain its scalar value.');
        Assert.IsTrue(Outcome.ReadFrom(Value.AsValue().AsText()), 'The action value must contain the JSON approval outcome.');
    end;

    local procedure AssertApprovalOutcome(Outcome: JsonObject; ExpectedReportId: Guid; ExpectedStatus: Text; ExpectedComplete: Boolean; ExpectedNextApprover: Code[20])
    var
        Value: JsonToken;
        PropertyNames: List of [Text];
        ReportId: Guid;
    begin
        PropertyNames := Outcome.Keys();
        Assert.AreEqual(4, PropertyNames.Count(), 'The approval outcome must contain exactly four properties.');
        Assert.IsTrue(Outcome.Get('reportId', Value), 'The outcome must identify the report.');
        Evaluate(ReportId, Value.AsValue().AsText());
        Assert.AreEqual(ExpectedReportId, ReportId, 'The outcome must identify the approved report.');
        Assert.IsTrue(Outcome.Get('bcStatus', Value), 'The outcome must contain the BC status.');
        Assert.AreEqual(ExpectedStatus, Value.AsValue().AsText(), 'The outcome must preserve the exact BC status.');
        Assert.IsTrue(Outcome.Get('approvalComplete', Value), 'The outcome must indicate whether approval is complete.');
        Assert.AreEqual(ExpectedComplete, Value.AsValue().AsBoolean(), 'Interim approval must not be reported as complete.');
        Assert.IsTrue(Outcome.Get('nextApproverExpenseUserNo', Value), 'The outcome must contain the next-approver property.');
        if ExpectedComplete then
            Assert.IsTrue(Value.AsValue().IsNull(), 'A completed approval must not identify a next approver.')
        else
            Assert.AreEqual(ExpectedNextApprover, Value.AsValue().AsText(), 'The outcome must identify the active next approver.');
    end;

    local procedure GetReportURL(ReportSystemId: Guid): Text
    begin
        exit(LibraryGraphMgt.CreateTargetURL(Format(ReportSystemId), Page::"Expense Reports API", ExpenseReportsServiceNameTok));
    end;

    local procedure CreateApprovalReport(var Submitter: Record "Expense User"; var InterimApprover: Record "Expense User"; var FinalApprover: Record "Expense User"; var ExpenseReportHeader: Record "Expense Report Header"; IncludeInterim: Boolean)
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ApprovalSetup: Record "Expense Approval Setup";
        ExpenseCategory: Record "Expense Category";
        ExpensePaymentMethod: Record "Expense Payment Method";
        ExpenseReportLine: Record "Expense Report Line";
        ActiveApproverNo: Code[20];
    begin
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."Enable Agent" := true;
        ExpenseAgentSetup."Enable Approval Workflow" := false;
        ExpenseAgentSetup."Use Rules" := false;
        ExpenseAgentSetup."Evaluate Policies" := false;
        ExpenseAgentSetup.Modify();
        LibraryExpense.CreateExpenseUser(Submitter);
        CreateApprover(InterimApprover);
        CreateApprover(FinalApprover);
        LibraryExpense.CreateExpenseApprovalSetup(ApprovalSetup, Submitter."No.", FinalApprover."No.");
        ActiveApproverNo := FinalApprover."No.";
        if IncludeInterim then
            ActiveApproverNo := InterimApprover."No.";
        CreateReport(ExpenseReportHeader, Submitter."No.", ActiveApproverNo, ExpenseReportHeader.Status::Open);
        LibraryExpense.CreateExpenseCategory(
            ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        LibraryExpense.FindExpensePaymentMethod(ExpensePaymentMethod, ExpensePaymentMethod."Reimbursement Type"::"Employee Paid");
        LibraryExpense.CreateExpenseReportLine(
            ExpenseReportLine, ExpenseReportHeader, Submitter."No.", ExpenseCategory.Code, ExpensePaymentMethod.Code, true, '', 100);
        ExpenseReportHeader.Status := ExpenseReportHeader.Status::"Pending Approval";
        ExpenseReportHeader."Final Approver No." := FinalApprover."No.";
        if IncludeInterim then
            ExpenseReportHeader."Interim Approver No." := InterimApprover."No.";
        ExpenseReportHeader.Modify();
    end;

    local procedure RestoreApprovalSetup()
    begin
        LibrarySetupStorage.Restore();
        Commit();
    end;

    local procedure CreateReport(var ExpenseReportHeader: Record "Expense Report Header"; SubmitterNo: Code[20]; ApproverNo: Code[20]; ReportStatus: Enum "Expense Report Status")
    begin
        Clear(ExpenseReportHeader);
        LibraryExpense.CreateExpenseReport(ExpenseReportHeader, SubmitterNo, '', '');
        ExpenseReportHeader.Status := ReportStatus;
        ExpenseReportHeader."Approver Expense User No." := ApproverNo;
        ExpenseReportHeader.Modify();
    end;

    local procedure CreateApprover(var ExpenseUser: Record "Expense User")
    begin
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        ExpenseUser."Can Approve" := true;
        ExpenseUser."Unlimited Approval" := true;
        ExpenseUser."User Id For Approvals" := CopyStr(UserId(), 1, MaxStrLen(ExpenseUser."User Id For Approvals"));
        ExpenseUser.Modify();
    end;

    local procedure Initialize()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Expense Reports API Test");
        LibrarySetupStorage.Restore();
        if IsInitialized then
            exit;

        BindSubscription(APITestAuthHelper);
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Expense Reports API Test");
        if not ExpenseAgentSetup.Get() then begin
            ExpenseAgentSetup.Init();
            ExpenseAgentSetup.Insert();
        end;
        LibraryERMCountryData.UpdateGeneralLedgerSetup();
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        LibrarySetupStorage.Save(Database::"Expense Agent Setup");
        IsInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Expense Reports API Test");
    end;
}
