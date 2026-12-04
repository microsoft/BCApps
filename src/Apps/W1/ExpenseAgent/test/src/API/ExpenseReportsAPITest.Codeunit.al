// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;
using Microsoft.HumanResources.Employee;
using System.TestLibraries.Environment;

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
        LibraryERM: Codeunit "Library - ERM";
        LibraryGraphMgt: Codeunit "Library - Graph Mgt";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        IsInitialized: Boolean;
        ApproverViewsServiceNameTok: Label 'approverViews', Locked = true;
        ExpenseReportsServiceNameTok: Label 'expenseReports', Locked = true;
        ActiveApproverFilterLbl: Label '$filter=activeApproverExpenseUserNo eq ''%1''', Comment = '%1 = Expense User No.', Locked = true;
        ApproveWithOutcomeActionTok: Label 'Microsoft.NAV.approvedExpenseReportWithOutcome', Locked = true;
        ApproveWithOverrideAndOutcomeActionTok: Label 'Microsoft.NAV.approvedExpenseReportWithPolicyOverrideAndOutcome', Locked = true;
        ActorNotActiveApproverErr: Label 'This expense report is awaiting approval from %1. Only that approver can approve or reject it.', Comment = '%1 = Expense User No. of the active approver';
        PolicyEvaluationNotCurrentCodeTok: Label 'PolicyEvaluationNotCurrent', Locked = true;
        ReimbursementCurrencyMismatchLbl: Label 'Expense report %1 has Reimbursement Currency Code ''%2''.', Comment = '%1 = Expense report No., %2 = Actual Reimbursement Currency Code', Locked = true;
        ReimbursementCurrencyFactorMismatchLbl: Label 'The Reimbursement Currency Factor must come from the exchange rate of the reimbursement currency.', Locked = true;
        ExpenseUserAndCurrencyTok: Label '%1 / %2', Comment = '%1 = Expense User No., %2 = Reimbursement Currency Code', Locked = true;
        ExpenseUserAndCurrencyMismatchLbl: Label 'The report must keep the requested expense user together with that user''s reimbursement currency.', Locked = true;

    [Test]
    procedure ApproverViewReturnsOnlyActivePendingReports()
    var
        Submitter: Record "Expense User";
        Approver: Record "Expense User";
        OtherApprover: Record "Expense User";
        ApprovalSetup: Record "Expense Approval Setup";
        ExpenseReportHeader: Record "Expense Report Header";
        ReportStatus: Enum "Expense Report Status";
        ExpectedReportIds: List of [Guid];
        StatusOrdinal: Integer;
    begin
        // [SCENARIO] Report navigation uses the active approver, not the submitter's configured approver.
        Initialize();

        // [GIVEN] The submitter's configured approver differs from the active approver on reports in every status.
        LibraryExpense.CreateExpenseUser(Submitter);
        CreateApprover(Approver);
        CreateApprover(OtherApprover);
        LibraryExpense.CreateExpenseApprovalSetup(ApprovalSetup, Submitter."No.", OtherApprover."No.");

        foreach StatusOrdinal in ReportStatus.Ordinals() do begin
            ReportStatus := Enum::"Expense Report Status".FromInteger(StatusOrdinal);
            CreateReport(ExpenseReportHeader, Submitter."No.", Approver."No.", ReportStatus);
            if ReportStatus in [ReportStatus::"Pending Approval", ReportStatus::"Interim Approved"] then
                ExpectedReportIds.Add(ExpenseReportHeader.SystemId);
        end;
        CreateReport(ExpenseReportHeader, Submitter."No.", OtherApprover."No.", ReportStatus::"Pending Approval");
        CreateReport(ExpenseReportHeader, Submitter."No.", OtherApprover."No.", ReportStatus::"Interim Approved");
        CreateReport(ExpenseReportHeader, Submitter."No.", '', ReportStatus::"Pending Approval");
        Commit();

        // [WHEN] The active approver's reports are expanded through the API.
        // [THEN] Only its Pending Approval and Interim Approved reports are returned.
        AssertExpandedReports(Approver, ExpectedReportIds);
    end;

    [Test]
    procedure ApproverViewWithoutAssignedReportsReturnsEmpty()
    var
        Submitter: Record "Expense User";
        Approver: Record "Expense User";
        OtherApprover: Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpectedReportIds: List of [Guid];
    begin
        // [SCENARIO] An approver without assigned reports receives an empty collection.
        Initialize();

        // [GIVEN] A pending report is assigned to another approver.
        LibraryExpense.CreateExpenseUser(Submitter);
        CreateApprover(Approver);
        CreateApprover(OtherApprover);
        CreateReport(ExpenseReportHeader, Submitter."No.", OtherApprover."No.", ExpenseReportHeader.Status::"Pending Approval");
        Commit();

        // [WHEN] The unassigned approver's reports are expanded through the API.
        // [THEN] The expanded report collection is empty.
        AssertExpandedReports(Approver, ExpectedReportIds);
    end;

    [Test]
    procedure InterimApprovalMovesReportBetweenApproverViews()
    var
        Submitter: Record "Expense User";
        InterimApprover: Record "Expense User";
        FinalApprover: Record "Expense User";
        ApprovalSetup: Record "Expense Approval Setup";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportApprovalMgmt: Codeunit "Expense Report Approval Mgmt";
        ExpectedReportIds: List of [Guid];
        EmptyReportIds: List of [Guid];
    begin
        // [SCENARIO] Interim approval moves the report from the interim approver's API view to the final approver's.
        Initialize();

        // [GIVEN] A pending report has an interim approver and a different final approver.
        LibraryExpense.CreateExpenseUser(Submitter);
        CreateApprover(InterimApprover);
        CreateApprover(FinalApprover);
        LibraryExpense.CreateExpenseApprovalSetup(ApprovalSetup, Submitter."No.", FinalApprover."No.");
        CreateReport(ExpenseReportHeader, Submitter."No.", InterimApprover."No.", ExpenseReportHeader.Status::"Pending Approval");
        ExpenseReportHeader."Interim Approver No." := InterimApprover."No.";
        ExpenseReportHeader."Final Approver No." := FinalApprover."No.";
        ExpenseReportHeader.Modify();
        ExpectedReportIds.Add(ExpenseReportHeader.SystemId);
        Commit();

        // [GIVEN] The report is visible only in the interim approver's expanded report collection.
        AssertExpandedReports(InterimApprover, ExpectedReportIds);
        AssertExpandedReports(FinalApprover, EmptyReportIds);

        // [WHEN] The interim approver approves the report.
        ExpenseReportApprovalMgmt.Approve(ExpenseReportHeader, InterimApprover."No.");

        // [THEN] The report is Interim Approved and assigned to the final approver.
        ExpenseReportHeader.TestField(Status, ExpenseReportHeader.Status::"Interim Approved");
        ExpenseReportHeader.TestField("Approver Expense User No.", FinalApprover."No.");
        Commit();

        // [THEN] API expansion returns the report only for the final approver.
        AssertExpandedReports(InterimApprover, EmptyReportIds);
        AssertExpandedReports(FinalApprover, ExpectedReportIds);
    end;

    [Test]
    procedure ReportsAPIFiltersByActiveApproverWithoutStatusRestriction()
    var
        Submitter: Record "Expense User";
        Approver: Record "Expense User";
        OtherApprover: Record "Expense User";
        ApprovalSetup: Record "Expense Approval Setup";
        ExpenseReportHeader: Record "Expense Report Header";
        Response: JsonObject;
        Reports: JsonToken;
        ExpectedReportIds: List of [Guid];
        TargetURL: Text;
        ResponseText: Text;
    begin
        // [SCENARIO] A direct active-approver filter exposes the API property without the navigation's status restriction.
        Initialize();

        // [GIVEN] Open and pending reports share an active approver who differs from the configured approver.
        LibraryExpense.CreateExpenseUser(Submitter);
        CreateApprover(Approver);
        CreateApprover(OtherApprover);
        LibraryExpense.CreateExpenseApprovalSetup(ApprovalSetup, Submitter."No.", OtherApprover."No.");
        CreateReport(ExpenseReportHeader, Submitter."No.", Approver."No.", ExpenseReportHeader.Status::"Pending Approval");
        ExpectedReportIds.Add(ExpenseReportHeader.SystemId);
        CreateReport(ExpenseReportHeader, Submitter."No.", Approver."No.", ExpenseReportHeader.Status::Open);
        ExpectedReportIds.Add(ExpenseReportHeader.SystemId);
        CreateReport(ExpenseReportHeader, Submitter."No.", OtherApprover."No.", ExpenseReportHeader.Status::"Pending Approval");
        Commit();

        // [WHEN] The report collection is filtered directly by activeApproverExpenseUserNo.
        TargetURL := LibraryGraphMgt.CreateTargetURL('', Page::"Expense Reports API", ExpenseReportsServiceNameTok);
        TargetURL := LibraryGraphMgt.AppendQueryParameterToTargetURL(
            TargetURL, StrSubstNo(ActiveApproverFilterLbl, Approver."No."));
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);

        // [THEN] Both matching reports expose the active approver, regardless of report status.
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'The report response must be valid JSON.');
        Assert.IsTrue(Response.Get('value', Reports), 'The report response must contain a collection.');
        AssertReports(Reports.AsArray(), ExpectedReportIds, Approver."No.");
    end;

    [Test]
    procedure OnPremisesExpenseAppUrlUsesDashboard()
    var
        EAHttpClient: Codeunit "EA Http Client";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        ExpenseAppBaseUrl: Text;
    begin
        // [SCENARIO] On-premises app navigation opens the dashboard without a report-specific path.
        Initialize();

        // [GIVEN] An on-premises environment.
        EnvironmentInfoTestLibrary.SetAppId('NAV');
        BindSubscription(EnvironmentInfoTestLibrary);

        // [WHEN] The dashboard URL is generated.
        ExpenseAppBaseUrl := EAHttpClient.GetExpenseAppBaseUrl();

        // [THEN] The URL opens the app dashboard, not an individual report.
        Assert.AreEqual('http://localhost:5173/', ExpenseAppBaseUrl, 'The on-premises dashboard URL must be preserved.');
        UnbindSubscription(EnvironmentInfoTestLibrary);
    end;

    [Test]
    procedure ApproveActionReturnsInterimHandoffOutcome()
    var
        Submitter: Record "Expense User";
        InterimApprover: Record "Expense User";
        FinalApprover: Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        Outcome: JsonObject;
        ExpectedReportIds: List of [Guid];
        EmptyReportIds: List of [Guid];
        ReportURL: Text;
    begin
        // [SCENARIO] The action returns the handoff outcome even though the report leaves the acting approver's view.
        Initialize();

        // [GIVEN] A submitted report in the interim approver's view.
        CreateApprovalReport(Submitter, InterimApprover, FinalApprover, ExpenseReportHeader, true);
        ReportURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(InterimApprover.SystemId), Page::"Approver View API", ApproverViewsServiceNameTok, ExpenseReportsServiceNameTok);
        ReportURL := LibraryGraphMgt.AppendPathToTargetURL(
            ReportURL, '(' + LibraryGraphMgt.StripBrackets(Format(ExpenseReportHeader.SystemId)) + ')');

        // [WHEN] The interim approver approves through the approver-view navigation.
        Outcome := InvokeApprovalOutcome(ReportURL, InterimApprover."No.", ApproveWithOutcomeActionTok, false);

        // [THEN] The response identifies the pending final stage without another report read.
        AssertApprovalOutcome(Outcome, ExpenseReportHeader.SystemId, 'Interim_x0020_Approved', false, FinalApprover."No.");
        ExpectedReportIds.Add(ExpenseReportHeader.SystemId);
        AssertExpandedReports(InterimApprover, EmptyReportIds);
        AssertExpandedReports(FinalApprover, ExpectedReportIds);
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

    [Test]
    procedure PostReportWithoutCurrencyDefaultsReimbursementCurrencyFromEmployee()
    var
        ExpenseUser: Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        RequestBody: JsonObject;
        EmployeeCurrencyCode: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 661332] An expense report created through the API without a reimbursement currency uses the employee's currency.
        Initialize();

        // [GIVEN] An expense user whose employee is reimbursed in a foreign currency with exchange rate 1.15.
        EmployeeCurrencyCode := CreateCurrencyWithHistoricExchangeRate(1.15);
        CreateExpenseUserWithEmployeeCurrency(ExpenseUser, EmployeeCurrencyCode);
        RequestBody.Add('expenseUserNumber', ExpenseUser."No.");

        // [WHEN] An expense report is created through the API with only the expense user number.
        PostExpenseReport(ExpenseReportHeader, ExpenseUser."No.", RequestBody);

        // [THEN] The reimbursement currency and its exchange rate are taken from the employee.
        Assert.AreEqual(
            EmployeeCurrencyCode, ExpenseReportHeader."Reimbursement Currency Code",
            StrSubstNo(ReimbursementCurrencyMismatchLbl, ExpenseReportHeader."No.", ExpenseReportHeader."Reimbursement Currency Code"));
        Assert.AreEqual(1.15, ExpenseReportHeader."Reimbursement Currency Factor", ReimbursementCurrencyFactorMismatchLbl);
        RestoreApprovalSetup();
    end;

    [Test]
    procedure PostReportWithCurrencyKeepsRequestedReimbursementCurrency()
    var
        ExpenseUser: Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        RequestBody: JsonObject;
        RequestedCurrencyCode: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 661332] An expense report created through the API keeps the reimbursement currency the client sends.
        Initialize();

        // [GIVEN] An expense user whose employee is reimbursed in a foreign currency with exchange rate 1.15.
        CreateExpenseUserWithEmployeeCurrency(ExpenseUser, CreateCurrencyWithHistoricExchangeRate(1.15));

        // [GIVEN] Another currency with exchange rate 0.87 requested by the client.
        RequestedCurrencyCode := CreateCurrencyWithHistoricExchangeRate(0.87);
        RequestBody.Add('expenseUserNumber', ExpenseUser."No.");
        RequestBody.Add('reimbursementCurrencyCode', RequestedCurrencyCode);

        // [WHEN] An expense report is created through the API with the expense user number and the requested currency.
        PostExpenseReport(ExpenseReportHeader, ExpenseUser."No.", RequestBody);

        // [THEN] The requested reimbursement currency and its exchange rate are kept.
        Assert.AreEqual(
            RequestedCurrencyCode, ExpenseReportHeader."Reimbursement Currency Code",
            StrSubstNo(ReimbursementCurrencyMismatchLbl, ExpenseReportHeader."No.", ExpenseReportHeader."Reimbursement Currency Code"));
        Assert.AreEqual(0.87, ExpenseReportHeader."Reimbursement Currency Factor", ReimbursementCurrencyFactorMismatchLbl);
        RestoreApprovalSetup();
    end;

    [Test]
    procedure PatchReportUserNumberKeepsUserAndReimbursementCurrencyAligned()
    var
        FirstExpenseUser: Record "Expense User";
        SecondExpenseUser: Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        RequestBody: JsonObject;
        FirstCurrencyCode: Code[10];
        SecondCurrencyCode: Code[10];
        RequestText: Text;
        ResponseText: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 661332] Changing only the expense user number of a report through the API keeps the user and its reimbursement currency together.
        Initialize();

        // [GIVEN] An open report without lines for a first expense user reimbursed in a currency with exchange rate 1.15.
        FirstCurrencyCode := CreateCurrencyWithHistoricExchangeRate(1.15);
        CreateExpenseUserWithEmployeeCurrency(FirstExpenseUser, FirstCurrencyCode);
        LibraryExpense.CreateExpenseReport(ExpenseReportHeader, FirstExpenseUser."No.", FirstCurrencyCode, '');

        // [GIVEN] A second expense user reimbursed in a currency with exchange rate 0.87.
        SecondCurrencyCode := CreateCurrencyWithHistoricExchangeRate(0.87);
        CreateExpenseUserWithEmployeeCurrency(SecondExpenseUser, SecondCurrencyCode);
        RequestBody.Add('expenseUserNumber', SecondExpenseUser."No.");
        RequestBody.WriteTo(RequestText);
        Commit();

        // [WHEN] Only the expense user number is changed to the second user through the API.
        LibraryGraphMgt.PatchToWebServiceAndCheckResponseCode(GetReportURL(ExpenseReportHeader.SystemId), RequestText, ResponseText, 200);

        // [THEN] The report belongs to the second user and uses the second user's reimbursement currency.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        Assert.AreEqual(
            StrSubstNo(ExpenseUserAndCurrencyTok, SecondExpenseUser."No.", SecondCurrencyCode),
            StrSubstNo(ExpenseUserAndCurrencyTok, ExpenseReportHeader."Expense User No.", ExpenseReportHeader."Reimbursement Currency Code"),
            ExpenseUserAndCurrencyMismatchLbl);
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

    local procedure AssertExpandedReports(Approver: Record "Expense User"; ExpectedReportIds: List of [Guid])
    var
        Response: JsonObject;
        Reports: JsonToken;
        TargetURL: Text;
        ResponseText: Text;
    begin
        TargetURL := LibraryGraphMgt.CreateTargetURL(
            Format(Approver.SystemId), Page::"Approver View API", ApproverViewsServiceNameTok);
        TargetURL := LibraryGraphMgt.AppendQueryParameterToTargetURL(TargetURL, '$expand=expenseReports');
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);

        Assert.IsTrue(Response.ReadFrom(ResponseText), 'The approver response must be valid JSON.');
        Assert.IsTrue(Response.Get('expenseReports', Reports), 'The approver response must contain expanded expense reports.');
        AssertReports(Reports.AsArray(), ExpectedReportIds, Approver."No.");
    end;

    local procedure AssertReports(Reports: JsonArray; ExpectedReportIds: List of [Guid]; ExpectedApproverNo: Code[20])
    var
        ReportToken: JsonToken;
        ReportObject: JsonObject;
        IdToken: JsonToken;
        ApproverToken: JsonToken;
        ActualReportIds: List of [Guid];
        ReportSystemId: Guid;
    begin
        Assert.AreEqual(ExpectedReportIds.Count(), Reports.Count(), 'The API must return exactly the expected reports.');
        foreach ReportToken in Reports do begin
            ReportObject := ReportToken.AsObject();
            Assert.IsTrue(ReportObject.Get('id', IdToken), 'Each report must expose its identity.');
            Evaluate(ReportSystemId, IdToken.AsValue().AsText());
            Assert.IsTrue(ExpectedReportIds.Contains(ReportSystemId), 'The API must not return an unexpected report.');
            Assert.IsFalse(ActualReportIds.Contains(ReportSystemId), 'The API must not return duplicate reports.');
            ActualReportIds.Add(ReportSystemId);
            Assert.IsTrue(ReportObject.Get('activeApproverExpenseUserNo', ApproverToken), 'Each report must expose its active approver.');
            Assert.AreEqual(ExpectedApproverNo, ApproverToken.AsValue().AsText(), 'Each report must identify the expected active approver.');
        end;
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

    local procedure CreateCurrencyWithHistoricExchangeRate(ExchangeRateAmount: Decimal): Code[10]
    begin
        exit(LibraryERM.CreateCurrencyWithExchangeRate(DMY2Date(1, 1, 2000), ExchangeRateAmount, ExchangeRateAmount));
    end;

    local procedure CreateExpenseUserWithEmployeeCurrency(var ExpenseUser: Record "Expense User"; CurrencyCode: Code[10])
    var
        Employee: Record Employee;
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."Enable Approval Workflow" := false;
        ExpenseAgentSetup.Modify();
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        Employee.Get(ExpenseUser."Employee No.");
        Employee.Validate("Currency Code", CurrencyCode);
        Employee.Modify(true);
    end;

    local procedure PostExpenseReport(var ExpenseReportHeader: Record "Expense Report Header"; ExpenseUserNo: Code[20]; RequestBody: JsonObject)
    var
        RequestText: Text;
        ResponseText: Text;
    begin
        RequestBody.WriteTo(RequestText);
        Commit();
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(
            LibraryGraphMgt.CreateTargetURL('', Page::"Expense Reports API", ExpenseReportsServiceNameTok), RequestText, ResponseText, 201);
        ExpenseReportHeader.SetRange("Expense User No.", ExpenseUserNo);
        ExpenseReportHeader.FindFirst();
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
