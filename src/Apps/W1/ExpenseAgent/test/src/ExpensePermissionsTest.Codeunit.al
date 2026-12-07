// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;
using Microsoft.Finance.SpendRequest;
using Microsoft.Foundation.NoSeries;
using Microsoft.HumanResources.Employee;
using Microsoft.HumanResources.Setup;
using System.Environment.Configuration;
using System.Environment.Consumption;
using System.Security.AccessControl;
using System.Security.User;

// [FEATURE] [Expense Agent] [Permissions]
codeunit 148338 "Expense Permissions Test"
{
    Subtype = Test;
    TestType = UnitTest;
    TestPermissions = Restrictive;
    Permissions = tabledata "AI Consumption Log Entry" = i,
                  tabledata "User AI Consumption Data" = i;

    var
        Assert: Codeunit Assert;
        LibraryExpense: Codeunit "Library - Expense";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        LibraryRandom: Codeunit "Library - Random";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        IsInitialized: Boolean;
        AgentAdminPermissionSetTok: Label 'Agent - Admin', Locked = true;
        BaseApplicationAppIdTok: Label '437dbf0e-84ff-417a-965d-ed2bb9650972', Locked = true;
        EmployeeOnlyPermissionSetTok: Label 'Exp. Emp. Only Test', Locked = true;
        HREditPermissionSetTok: Label 'Exp. HR Edit Test', Locked = true;
        AutomationPermissionSetTok: Label 'Exp. Auto Test', Locked = true;
        D365BasicPermissionSetTok: Label 'D365 BASIC', Locked = true;
        ExpenseAgentPermissionSetTok: Label 'Expense Agent', Locked = true;
        DetailOnlyPermissionSetTok: Label 'Exp. Detail Test', Locked = true;
        HeaderModifyPermissionErr: Label 'TableData %1 %2 IndirectModify', Comment = '%1 = Spend Request table ID, %2 = Spend Request table caption', Locked = true;
        RequestMustBeOpenErr: Label 'The %1 %2 must have the status %3.', Comment = '%1 = document type description, %2 = document number, %3 = Open status';
        ExpenseAgentAppIdTok: Label '66efe10c-8033-403b-a86d-77c0887178ba', Locked = true;
        ExpenseMgmtAdminPermissionSetTok: Label 'Expense Mgmt. Admin', Locked = true;
        SecurityPermissionSetTok: Label 'SECURITY', Locked = true;
        CannotDeleteEmployeeWithExpenseErr: Label 'You cannot delete Employee %1 because they have active expense.', Comment = '%1 = Employee No.';
        CannotDeleteEmployeeWithExpenseReportErr: Label 'You cannot delete Employee %1 because they have active expense report.', Comment = '%1 = Employee No.';
        CannotDeleteEmployeeWithPostedExpenseReportErr: Label 'You cannot delete Employee %1 because they have posted expense report.', Comment = '%1 = Employee No.';

    [Test]
    procedure ExpenseAgentReadsAndValidatesCorporateCards()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
        CorpCardTestLib: Codeunit EACorpCardTestLib;
        CorpCardCanRead: Boolean;
        CorpCardTransCanRead: Boolean;
    begin
        // [SCENARIO] The Expense Agent retains inherited corporate card reads and validates expense and report line card selections.
        Initialize();

        // [GIVEN] An expense and report line reference a corporate card and its feed transaction.
        CorpCardTestLib.InitializeCorpCardData();
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        CorpCardTestLib.InsertExpense(Expense, CorpCard);
        Expense."Credit Card Feed No." := CorpCardTrans."Entry No.";
        Expense.Modify();
        ExpenseReportLine."Expense No." := Expense."No.";
        ExpenseReportLine."Expense User No." := Expense."Expense User No.";
        ExpenseReportLine."Reimbursement Type" := Expense."Reimbursement Type";
        ExpenseReportLine."Expense Date" := Expense."Expense Date";
        ExpenseReportLine."Expense Currency Code" := Expense."Currency Code";
        ExpenseReportLine.Amount := Expense.Amount;
        ExpenseReportLine."Corporate Card Id" := CorpCard."Card Id";
        ExpenseReportLine."Credit Card Feed No." := CorpCardTrans."Entry No.";

        // [GIVEN] The current user has the Expense Agent permission set, including corporate card reads inherited through D365 READ.
        LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.SetExactPermissionSet(ExpenseAgentPermissionSetTok);

        // [WHEN] The agent checks direct read access and validates both corporate card selections.
        CorpCardCanRead := CorpCard.ReadPermission();
        CorpCardTransCanRead := CorpCardTrans.ReadPermission();

        CorpCardSelectionMgt.ValidateExpenseCard(Expense, true);
        CorpCardSelectionMgt.ValidateReportLine(ExpenseReportLine, true);

        RestoreFullPermissions();
        LibraryLowerPermissions.StopLoggingNAVPermissions();

        // [THEN] Both validations succeed, and the agent retains inherited read access to both corporate card tables.
        Assert.IsTrue(CorpCardCanRead, 'The agent must retain inherited corporate card read permission.');
        Assert.IsTrue(CorpCardTransCanRead, 'The agent must retain inherited corporate card transaction read permission.');
    end;

    [Test]
    procedure ExpenseMgmtReadSkipsRestrictedBillingDetails()
    begin
        // [SCENARIO] Billing viewers without ledger access can request details without exposing restricted data.
        // [GIVEN] V1 and V2 entries and the Expense Mgmt. Read role.
        // [WHEN] Billing details and descriptions are requested.
        // [THEN] Both ledgers are skipped without errors or returned billing data.
        VerifyBillingLedgerPermissions('Expense Mgmt. Read', false);
    end;

    [Test]
    procedure ExpenseMgmtAdminSkipsRestrictedBillingDetails()
    begin
        // [SCENARIO] The app's admin role doesn't grant access to restricted platform ledgers.
        // [GIVEN] V1 and V2 entries and the Expense Mgmt. Admin role.
        // [WHEN] Billing details and descriptions are requested.
        // [THEN] Both ledgers are skipped without errors or returned billing data.
        VerifyBillingLedgerPermissions(ExpenseMgmtAdminPermissionSetTok, false);
    end;

    [Test]
    procedure ExpenseAgentSkipsRestrictedBillingDetails()
    begin
        // [SCENARIO] The service role doesn't need access to platform ledgers.
        // [GIVEN] V1 and V2 entries and only the Expense Agent role.
        // [WHEN] Billing details and descriptions are requested.
        // [THEN] Both ledgers are skipped without errors or returned billing data.
        VerifyBillingLedgerPermissions(ExpenseAgentPermissionSetTok, false);
    end;

    [Test]
    procedure BillingDetailsUseReadableLegacyLedger()
    begin
        // [SCENARIO] Missing V2 permission doesn't block readable V1 details and descriptions.
        // [GIVEN] V1 and V2 entries and permission to read only the V1 ledger.
        // [WHEN] Billing details and descriptions are requested.
        // [THEN] V1 data is returned while V2 data stays restricted.
        VerifyBillingLedgerPermissions('Expense Mgmt. Read', true);
    end;

    [Test]
    procedure ExpenseMgmtReadRetainsAppPermissions()
    begin
        // [SCENARIO] The read role retains app-owned reads without granting BaseApp request access.
        VerifyExpenseMgmtPermissions('Expense Mgmt. Read', false, false);
    end;

    [Test]
    procedure ExpenseMgmtEditRetainsAppPermissions()
    begin
        // [SCENARIO] The edit role retains app-owned writes without granting BaseApp request access.
        VerifyExpenseMgmtPermissions('Expense Mgmt. Edit', true, false);
    end;

    [Test]
    procedure ExpenseMgmtAdminRetainsAppPermissions()
    begin
        // [SCENARIO] The admin role retains app-owned writes without granting BaseApp request access.
        VerifyExpenseMgmtPermissions('Expense Mgmt. Admin', true, true);
    end;

    [Test]
    procedure ExpenseMgmtEditCreatesAutomaticallyNumberedCard()
    begin
        // [SCENARIO] The Expense Management edit role can create an automatically numbered corporate card through the card page.
        VerifyAutomaticCardCreationWithRole('Expense Mgmt. Edit');
    end;

    [Test]
    procedure ExpenseMgmtAdminCreatesAutomaticallyNumberedCard()
    begin
        // [SCENARIO] The Expense Management admin role inherits permission to create an automatically numbered corporate card through the card page.
        VerifyAutomaticCardCreationWithRole('Expense Mgmt. Admin');
    end;

    [Test]
    procedure D365BasicCanUpdateTravelRequestDetailsIndirectly()
    begin
        // [SCENARIO 646383] D365 BASIC applies successive detail amount deltas without direct header or detail writes.
        Initialize();
        VerifyTravelRequestDetailUpdateIndirectly(D365BasicPermissionSetTok);
    end;

    [Test]
    procedure ExpenseAgentCanUpdateTravelRequestDetailsIndirectly()
    begin
        // [SCENARIO 646383] Expense Agent applies successive detail amount deltas without direct header or detail writes.
        Initialize();
        VerifyTravelRequestDetailUpdateIndirectly(ExpenseAgentPermissionSetTok);
    end;

    [Test]
    procedure DetailAmountUpdateFailsWithoutHeaderModifyPermission()
    var
        SpendRequest: Record "Spend Request";
        SpendRequestDetail: Record "Spend Request Detail";
        TravelRequestSubform: TestPage "Travel Request Subform";
        SpendRequestCanWrite: Boolean;
        SpendRequestDetailCanWrite: Boolean;
        PermissionErrorCode: Text;
        PermissionErrorText: Text;
    begin
        // [SCENARIO 646383] A caller with only header read and indirect detail modify cannot update the header through an amount change.
        Initialize();

        // [GIVEN] An open request "R" with a committed detail "D" worth 10.
        LibraryExpense.CreateSpendRequest(SpendRequest);
        LibraryExpense.CreateSpendRequestDetail(SpendRequestDetail, SpendRequest."No.", 10);
        VerifyTravelRequestAmounts(SpendRequest, SpendRequestDetail, 10);
        Commit();
        LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.SetExactPermissionSet(DetailOnlyPermissionSetTok);
        SpendRequestCanWrite := SpendRequest.WritePermission();
        SpendRequestDetailCanWrite := SpendRequestDetail.WritePermission();
        TravelRequestSubform.OpenEdit();
        TravelRequestSubform.GoToRecord(SpendRequestDetail);

        // [WHEN] The caller changes the amount through the public page.
        asserterror TravelRequestSubform.Amount.SetValue(20);
        PermissionErrorCode := GetLastErrorCode();
        PermissionErrorText := GetLastErrorText();
        TravelRequestSubform.Close();
        RestoreFullPermissions();
        LibraryLowerPermissions.StopLoggingNAVPermissions();

        // [THEN] The page reports the specific header modify denial and neither record changes.
        VerifyCapturedPageError(PermissionErrorCode, PermissionErrorText,
            StrSubstNo(HeaderModifyPermissionErr, Database::"Spend Request", SpendRequest.TableCaption()));
        Assert.IsFalse(SpendRequestCanWrite, 'The caller must not have direct request write permission.');
        Assert.IsFalse(SpendRequestDetailCanWrite, 'The caller must not have direct detail write permission.');
        VerifyTravelRequestAmounts(SpendRequest, SpendRequestDetail, 10);
    end;

    [Test]
    procedure ReleasedTravelRequestDetailAmountCannotBeUpdatedIndirectly()
    var
        SpendRequest: Record "Spend Request";
        SpendRequestDetail: Record "Spend Request Detail";
        TravelRequestSubform: TestPage "Travel Request Subform";
        ValidationErrorCode: Text;
        ValidationErrorText: Text;
    begin
        // [SCENARIO 646383] Indirect header modification does not bypass the Open status guard.
        Initialize();

        // [GIVEN] A released request "R" with a committed detail "D" worth 10.
        LibraryExpense.CreateSpendRequest(SpendRequest);
        LibraryExpense.CreateSpendRequestDetail(SpendRequestDetail, SpendRequest."No.", 10);
        VerifyTravelRequestAmounts(SpendRequest, SpendRequestDetail, 10);
        LibraryExpense.SetSpendRequestStatus(SpendRequest, SpendRequest.Status::Released);
        Commit();
        LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.SetExactPermissionSet(ExpenseAgentPermissionSetTok);
        TravelRequestSubform.OpenEdit();
        TravelRequestSubform.GoToRecord(SpendRequestDetail);

        // [WHEN] The caller changes the amount through the public page.
        asserterror TravelRequestSubform.Amount.SetValue(20);
        ValidationErrorCode := GetLastErrorCode();
        ValidationErrorText := GetLastErrorText();
        TravelRequestSubform.Close();
        RestoreFullPermissions();
        LibraryLowerPermissions.StopLoggingNAVPermissions();

        // [THEN] The status guard rejects the change and the released request retains both amounts.
        VerifyCapturedPageError(ValidationErrorCode, ValidationErrorText,
            StrSubstNo(RequestMustBeOpenErr, SpendRequest.GetDocumentTypeDescription(), SpendRequest."No.", SpendRequest.Status::Open));
        VerifyTravelRequestAmounts(SpendRequest, SpendRequestDetail, 10);
        SpendRequest.Get(SpendRequest."No.");
        Assert.AreEqual(SpendRequest.Status::Released, SpendRequest.Status, 'The denied amount change must preserve the Released status.');
    end;

    [Test]
    procedure D365BasicCanInsertActivityIndirectly()
    begin
        VerifyPermissionSetCanInsertActivity(D365BasicPermissionSetTok);
    end;

    [Test]
    procedure D365BasicCanGetExpensePolicyStatus()
    var
        ExpenseReportLine: Record "Expense Report Line";
        PolicyStatus: Enum "Expense Policy Status";
    begin
        Initialize();

        ExpenseReportLine.Init();
        ExpenseReportLine."Document No." := CopyStr(Format(CreateGuid()), 1, MaxStrLen(ExpenseReportLine."Document No."));
        ExpenseReportLine."Line No." := 10000;
        ExpenseReportLine.Insert(false);

        LibraryLowerPermissions.SetExactPermissionSet(D365BasicPermissionSetTok);
        PolicyStatus := ExpenseReportLine.GetPolicyStatus();
        RestoreFullPermissions();

        Assert.AreEqual("Expense Policy Status"::"No Policies", PolicyStatus, 'A D365 BASIC user must be able to get the expense policy status.');
    end;

    [Test]
    procedure ExpenseAgentCanInsertActivityIndirectly()
    begin
        VerifyPermissionSetCanInsertActivity(ExpenseAgentPermissionSetTok);
    end;

    [Test]
    procedure ExpenseAgentCanApproveTravelRequestIndirectly()
    var
        SpendRequest: Record "Spend Request";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseUser: Record "Expense User";
        Approver: Record "Expense User";
        TravelRequestApproval: Codeunit "Travel Request Approval";
    begin
        // [SCENARIO] The agent role grants only indirect request modification through the approval codeunit.
        Initialize();
        CreateTravelRequestApprovalScenario(SpendRequest, ExpenseUser, Approver);

        LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.SetExactPermissionSet(ExpenseAgentPermissionSetTok);
        Assert.IsFalse(SpendRequest.WritePermission(), 'The agent must not have direct write permission on Spend Request.');
        TravelRequestApproval.Approve(SpendRequest, Approver."No.");
        RestoreFullPermissions();
        LibraryLowerPermissions.StopLoggingNAVPermissions();

        SpendRequest.Get(SpendRequest."No.");
        Assert.AreEqual(SpendRequest.Status::Approved, SpendRequest.Status, 'The authorized agent must approve the travel request.');
        ExpenseReportHeader.SetRange("Spend Request No.", SpendRequest."No.");
        ExpenseReportHeader.FindFirst();
        Assert.AreEqual(ExpenseUser."No.", ExpenseReportHeader."Expense User No.", 'Approval must create the report for the requested user.');
    end;

    [Test]
    procedure ExpenseAgentCanSubmitTravelRequestIndirectly()
    var
        SpendRequest: Record "Spend Request";
        ExpenseUser: Record "Expense User";
        Approver: Record "Expense User";
        TravelRequestApproval: Codeunit "Travel Request Approval";
    begin
        // [SCENARIO] The agent role releases a submitted request through indirect request modification.
        Initialize();
        CreateTravelRequestApprovalScenario(SpendRequest, ExpenseUser, Approver);
        PrepareTravelRequestForSubmission(SpendRequest);
        LibraryExpense.UpdateEnableAgentInAgentSetup(true);

        LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.SetExactPermissionSet(ExpenseAgentPermissionSetTok);
        Assert.IsFalse(SpendRequest.WritePermission(), 'The agent must not have direct write permission on Spend Request.');
        TravelRequestApproval.Submit(SpendRequest, ExpenseUser."No.");
        RestoreFullPermissions();
        LibraryLowerPermissions.StopLoggingNAVPermissions();

        SpendRequest.Get(SpendRequest."No.");
        Assert.AreEqual(SpendRequest.Status::Released, SpendRequest.Status, 'The authorized agent must release the submitted travel request.');
    end;

    [Test]
    procedure ExpenseAgentCanRejectTravelRequestIndirectly()
    var
        SpendRequest: Record "Spend Request";
        ExpenseUser: Record "Expense User";
        Approver: Record "Expense User";
        TravelRequestApproval: Codeunit "Travel Request Approval";
        RejectReason: Text;
    begin
        // [SCENARIO] The agent role reopens a rejected request through indirect request modification.
        Initialize();
        CreateTravelRequestApprovalScenario(SpendRequest, ExpenseUser, Approver);
        RejectReason := 'Missing travel details.';

        LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.SetExactPermissionSet(ExpenseAgentPermissionSetTok);
        Assert.IsFalse(SpendRequest.WritePermission(), 'The agent must not have direct write permission on Spend Request.');
        TravelRequestApproval.Reject(SpendRequest, Approver."No.", RejectReason);
        RestoreFullPermissions();
        LibraryLowerPermissions.StopLoggingNAVPermissions();

        SpendRequest.Get(SpendRequest."No.");
        Assert.AreEqual(SpendRequest.Status::Open, SpendRequest.Status, 'The authorized agent must reopen the rejected travel request.');
        Assert.AreEqual(RejectReason, SpendRequest."Rejection Reason", 'The rejection reason must be kept on the reopened travel request.');
    end;

    [Test]
    procedure TravelRequestApprovalFailsWithoutExpensePermissions()
    var
        SpendRequest: Record "Spend Request";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseUser: Record "Expense User";
        Approver: Record "Expense User";
        TravelRequestApproval: Codeunit "Travel Request Approval";
        ExpenseUserCanRead: Boolean;
        PermissionErrorCode: Text;
        PermissionErrorText: Text;
    begin
        // [SCENARIO] An employee-only caller cannot approve requests without access to Expense User data.
        Initialize();
        CreateTravelRequestApprovalScenario(SpendRequest, ExpenseUser, Approver);
        // Preserve the fixture for the post-denial checks when asserterror rolls back.
        Commit();

        LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.SetExactPermissionSet(EmployeeOnlyPermissionSetTok);
        ExpenseUserCanRead := ExpenseUser.ReadPermission();
        asserterror TravelRequestApproval.Approve(SpendRequest, Approver."No.");
        // Capture the denial before permission cleanup can change the last-error state.
        PermissionErrorCode := GetLastErrorCode();
        PermissionErrorText := GetLastErrorText();
        RestoreFullPermissions();
        LibraryLowerPermissions.StopLoggingNAVPermissions();

        Assert.AreEqual('DB:ClientReadDenied', PermissionErrorCode, 'Approval must fail because Expense User read access is denied.');
        Assert.ExpectedMessage(ExpenseUser.TableCaption(), PermissionErrorText);
        Assert.IsFalse(ExpenseUserCanRead, 'The caller must not have direct access to Expense User.');
        SpendRequest.Get(SpendRequest."No.");
        Assert.AreEqual(SpendRequest.Status::Released, SpendRequest.Status, 'A denied approval must preserve the request status.');
        ExpenseReportHeader.SetRange("Spend Request No.", SpendRequest."No.");
        Assert.RecordIsEmpty(ExpenseReportHeader);
    end;

    [Test]
    procedure CompanyEmailSyncsWithEmployeeOnlyPermissions()
    begin
        VerifyCompanyEmailSynchronization(EmployeeOnlyPermissionSetTok);
    end;

    [Test]
    procedure CompanyEmailSyncsWithHREditPermissions()
    begin
        VerifyCompanyEmailSynchronization(HREditPermissionSetTok);
    end;

    [Test]
    procedure CompanyEmailSyncsWithAutomationPermissions()
    begin
        VerifyCompanyEmailSynchronization(AutomationPermissionSetTok);
    end;

    [Test]
    procedure EmployeeDetailsSyncWithEmployeeOnlyPermissions()
    var
        Employee: Record Employee;
        ExpenseUser: Record "Expense User";
        FirstName: Text[30];
        MiddleName: Text[30];
        LastName: Text[30];
        JobTitle: Text[30];
        ExpectedFullName: Text[100];
    begin
        Initialize();

        // [SCENARIO] Employee details synchronize when the caller cannot access Expense User.
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        Employee.Get(ExpenseUser."Employee No.");
        FirstName := CopyStr(LibraryRandom.RandText(20), 1, MaxStrLen(Employee."First Name"));
        MiddleName := CopyStr(LibraryRandom.RandText(20), 1, MaxStrLen(Employee."Middle Name"));
        LastName := CopyStr(LibraryRandom.RandText(20), 1, MaxStrLen(Employee."Last Name"));
        JobTitle := CopyStr(LibraryRandom.RandText(20), 1, MaxStrLen(Employee."Job Title"));

        SetCallerPermissions(EmployeeOnlyPermissionSetTok, ExpenseUser);

        Employee.Validate("First Name", FirstName);
        Employee.Validate("Middle Name", MiddleName);
        Employee.Validate("Last Name", LastName);
        // Some localizations map the compatibility name fields during OnModify, after these subscribers run.
        ExpectedFullName := Employee.FullName();
        Employee.Validate("Job Title", JobTitle);
        Employee.Modify(true);

        RestoreFullPermissions();
        ExpenseUser.Get(ExpenseUser."No.");
        Assert.AreEqual(ExpectedFullName, ExpenseUser.Name, 'Employee name must synchronize to Expense User.');
        Assert.AreEqual(JobTitle, ExpenseUser."Job Title", 'Employee job title must synchronize to Expense User.');
    end;

    [Test]
    procedure DeletingEmployeeDeletesExpenseUserWithEmployeeOnlyPermissions()
    var
        Employee: Record Employee;
        ExpenseApprovalSetup: Record "Expense Approval Setup";
        ExpenseUser: Record "Expense User";
        ExpenseUserNo: Code[20];
    begin
        Initialize();

        // [SCENARIO] Deleting an Employee also deletes the linked Expense User when the caller cannot access it.
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        LibraryExpense.CreateExpenseApprovalSetup(ExpenseApprovalSetup, ExpenseUser."No.", '');
        Employee.Get(ExpenseUser."Employee No.");
        ExpenseUserNo := ExpenseUser."No.";

        SetCallerPermissions(EmployeeOnlyPermissionSetTok, ExpenseUser);

        Employee.Delete(true);

        RestoreFullPermissions();
        Assert.IsFalse(ExpenseUser.Get(ExpenseUserNo), 'Expense User must be deleted with its Employee.');
        Assert.IsFalse(
            ExpenseApprovalSetup.Get(ExpenseUserNo),
            'Expense Approval Setup must be deleted with its Expense User.');
    end;

    [Test]
    procedure DeletingEmployeeWithExpenseFailsWithEmployeeOnlyPermissions()
    var
        Employee: Record Employee;
        Expense: Record Expense;
        ExpenseUser: Record "Expense User";
    begin
        Initialize();

        // [SCENARIO] Expense history still prevents Employee deletion for a caller without Expense User access.
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        CreateExpenseForDeletionGuard(Expense, ExpenseUser."No.");
        Employee.Get(ExpenseUser."Employee No.");

        SetCallerPermissions(EmployeeOnlyPermissionSetTok, ExpenseUser);

        asserterror Employee.Delete(true);
        Assert.ExpectedError(StrSubstNo(CannotDeleteEmployeeWithExpenseErr, Employee."No."));

        RestoreFullPermissions();
    end;

    [Test]
    procedure DeletingEmployeeWithExpenseReportFailsWithEmployeeOnlyPermissions()
    var
        Employee: Record Employee;
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseUser: Record "Expense User";
    begin
        Initialize();

        // [SCENARIO] Active expense reports still prevent Employee deletion without Expense User access.
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        CreateExpenseReportForDeletionGuard(ExpenseReportHeader, ExpenseUser."No.");
        Employee.Get(ExpenseUser."Employee No.");

        SetCallerPermissions(EmployeeOnlyPermissionSetTok, ExpenseUser);

        asserterror Employee.Delete(true);
        Assert.ExpectedError(StrSubstNo(CannotDeleteEmployeeWithExpenseReportErr, Employee."No."));

        RestoreFullPermissions();
    end;

    [Test]
    procedure DeletingEmployeeWithPostedExpenseReportFailsWithEmployeeOnlyPermissions()
    var
        Employee: Record Employee;
        ExpenseUser: Record "Expense User";
        PostedExpenseReportHeader: Record "Posted Expense Report Header";
    begin
        Initialize();

        // [SCENARIO] Posted expense reports still prevent Employee deletion without Expense User access.
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        CreatePostedExpenseReportForDeletionGuard(PostedExpenseReportHeader, ExpenseUser."No.");
        Employee.Get(ExpenseUser."Employee No.");

        SetCallerPermissions(EmployeeOnlyPermissionSetTok, ExpenseUser);

        asserterror Employee.Delete(true);
        Assert.ExpectedError(StrSubstNo(CannotDeleteEmployeeWithPostedExpenseReportErr, Employee."No."));

        RestoreFullPermissions();
    end;

    [Test]
    procedure SuperCanActivateWithoutAdditionalPermissionSets()
    var
        AadApplication: Record "AAD Application";
        ExpenseAgentEntraApp: Codeunit "Expense Agent Entra App Mgt.";
    begin
        // [SCENARIO 640454] SUPER can activate without additional Expense Agent administrator permission sets
        Initialize();

        // [GIVEN] Disabled Entra app "EA" without an Expense Agent permission
        PrepareAadApplication(AadApplication, AadApplication.State::Disabled);

        // [GIVEN] SUPER user "U" has none of the additional Expense Agent administrator permission sets
        PrepareCurrentUserPermissionAssignments();
        VerifySuperWithoutAdditionalExpenseAgentPermissionSets();

        // [WHEN] "U" activates "EA"
        ExpenseAgentEntraApp.EnableAadApplicationForCurrentCompany();

        // [THEN] "EA" is enabled with one current-company Expense Agent permission
        VerifyAadApplicationState(AadApplication.State::Enabled);
        VerifyExpenseAgentPermissionCount(AadApplication, GetCurrentCompanyName(), 1);
    end;

    [Test]
    procedure SuperCanDeactivateWithoutAdditionalPermissionSets()
    var
        AadApplication: Record "AAD Application";
        ExpenseAgentEntraApp: Codeunit "Expense Agent Entra App Mgt.";
    begin
        // [SCENARIO 640454] SUPER can deactivate without additional Expense Agent administrator permission sets
        Initialize();

        // [GIVEN] Enabled Entra app "EA" with the current-company Expense Agent permission
        PrepareAadApplication(AadApplication, AadApplication.State::Enabled);
        AssignExpenseAgentPermission(AadApplication, GetCurrentCompanyName());

        // [GIVEN] SUPER user "U" has none of the additional Expense Agent administrator permission sets
        PrepareCurrentUserPermissionAssignments();
        VerifySuperWithoutAdditionalExpenseAgentPermissionSets();

        // [WHEN] "U" deactivates "EA"
        ExpenseAgentEntraApp.DisableAadApplicationForCurrentCompany();

        // [THEN] The current-company Expense Agent permission is removed
        VerifyExpenseAgentPermissionCount(AadApplication, GetCurrentCompanyName(), 0);
    end;

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Expense Permissions Test");
        RestoreFullPermissions();
        LibraryExpense.CleanTransactionalData();
        LibraryExpense.CleanUpBeforeTesting();
        if IsInitialized then
            exit;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Expense Permissions Test");
        EnsureSetupRecordsExist();
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(false);
        IsInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Expense Permissions Test");
    end;

    local procedure PrepareCurrentUserPermissionAssignments()
    begin
        RemoveCurrentUserPermissionSet(AgentAdminPermissionSetTok);
        RemoveCurrentUserPermissionSet(ExpenseMgmtAdminPermissionSetTok);
        RemoveCurrentUserPermissionSet(SecurityPermissionSetTok);
        RemoveCurrentUserPermissionSet(ExpenseAgentPermissionSetTok);
    end;

    local procedure VerifySuperWithoutAdditionalExpenseAgentPermissionSets()
    var
        AccessControl: Record "Access Control";
        AggregatePermissionSet: Record "Aggregate Permission Set";
        UserPermissions: Codeunit "User Permissions";
        BaseApplicationAppId: Guid;
        NullGuid: Guid;
    begin
        Assert.IsTrue(UserPermissions.IsSuper(UserSecurityId()), 'The test user must be SUPER.');

        Evaluate(BaseApplicationAppId, BaseApplicationAppIdTok);
        AggregatePermissionSet.SetRange("App ID", BaseApplicationAppId);
        AggregatePermissionSet.SetRange("Role ID", AgentAdminPermissionSetTok);
        AggregatePermissionSet.FindFirst();
        Assert.IsFalse(
            UserPermissions.HasUserPermissionSetAssigned(
                UserSecurityId(), GetCurrentCompanyName(), AggregatePermissionSet."Role ID", AggregatePermissionSet.Scope, AggregatePermissionSet."App ID"),
            'Agent - Admin must not be assigned.');

        GetExpensePermissionSet(AggregatePermissionSet, ExpenseMgmtAdminPermissionSetTok);
        Assert.IsFalse(
            UserPermissions.HasUserPermissionSetAssigned(
                UserSecurityId(), GetCurrentCompanyName(), AggregatePermissionSet."Role ID", AggregatePermissionSet.Scope, AggregatePermissionSet."App ID"),
            'Expense Mgmt. Admin must not be assigned.');

        Assert.IsFalse(
            UserPermissions.HasUserPermissionSetAssigned(
                UserSecurityId(), GetCurrentCompanyName(), SecurityPermissionSetTok, AccessControl.Scope::System, NullGuid),
            'SECURITY must not be assigned.');

        GetExpenseAgentPermissionSet(AggregatePermissionSet);
        Assert.IsFalse(
            UserPermissions.HasUserPermissionSetAssigned(
                UserSecurityId(), GetCurrentCompanyName(), AggregatePermissionSet."Role ID", AggregatePermissionSet.Scope, AggregatePermissionSet."App ID"),
            'Expense Agent must not be assigned.');
    end;

    local procedure RemoveCurrentUserPermissionSet(PermissionSetId: Code[20])
    var
        AccessControl: Record "Access Control";
    begin
        AccessControl.SetRange("User Security ID", UserSecurityId());
        AccessControl.SetRange("Role ID", PermissionSetId);
        AccessControl.DeleteAll(true);
    end;

    local procedure PrepareAadApplication(var AadApplication: Record "AAD Application"; State: Option)
    var
        AccessControl: Record "Access Control";
        ExpenseAgentEntraApp: Codeunit "Expense Agent Entra App Mgt.";
    begin
        AadApplication.Get(ExpenseAgentEntraApp.GetAadAppId());
        if AadApplication.State <> State then begin
            AadApplication.Validate(State, State);
            AadApplication.Modify(true);
        end;

        AccessControl.SetRange("User Security ID", AadApplication."User ID");
        AccessControl.DeleteAll(true);
    end;

    local procedure AssignExpenseAgentPermission(AadApplication: Record "AAD Application"; CompanyNameValue: Text[30])
    var
        AccessControl: Record "Access Control";
        AggregatePermissionSet: Record "Aggregate Permission Set";
    begin
        GetExpenseAgentPermissionSet(AggregatePermissionSet);
        AccessControl.Init();
        AccessControl."User Security ID" := AadApplication."User ID";
        AccessControl."Role ID" := AggregatePermissionSet."Role ID";
        AccessControl."Company Name" := CompanyNameValue;
        AccessControl.Scope := AggregatePermissionSet.Scope;
        AccessControl."App ID" := AggregatePermissionSet."App ID";
        AccessControl.Insert(true);
    end;

    local procedure GetExpenseAgentPermissionSet(var AggregatePermissionSet: Record "Aggregate Permission Set")
    begin
        GetExpensePermissionSet(AggregatePermissionSet, ExpenseAgentPermissionSetTok);
    end;

    local procedure GetExpensePermissionSet(var AggregatePermissionSet: Record "Aggregate Permission Set"; PermissionSetId: Code[20])
    var
        ExpenseAgentAppId: Guid;
    begin
        Evaluate(ExpenseAgentAppId, ExpenseAgentAppIdTok);
        AggregatePermissionSet.SetRange("App ID", ExpenseAgentAppId);
        AggregatePermissionSet.SetRange("Role ID", PermissionSetId);
        AggregatePermissionSet.FindFirst();
    end;

    local procedure GetCurrentCompanyName(): Text[30]
    begin
        exit(CopyStr(CompanyName(), 1, 30));
    end;

    local procedure VerifyAadApplicationState(ExpectedState: Option)
    var
        AadApplication: Record "AAD Application";
        ExpenseAgentEntraApp: Codeunit "Expense Agent Entra App Mgt.";
    begin
        AadApplication.Get(ExpenseAgentEntraApp.GetAadAppId());
        Assert.AreEqual(ExpectedState, AadApplication.State, 'The Entra application state is incorrect.');
    end;

    local procedure VerifyExpenseAgentPermissionCount(AadApplication: Record "AAD Application"; CompanyNameValue: Text[30]; ExpectedCount: Integer)
    var
        AccessControl: Record "Access Control";
        AggregatePermissionSet: Record "Aggregate Permission Set";
    begin
        AadApplication.Get(AadApplication."Client Id");
        GetExpenseAgentPermissionSet(AggregatePermissionSet);
        AccessControl.SetRange("User Security ID", AadApplication."User ID");
        AccessControl.SetRange("Role ID", AggregatePermissionSet."Role ID");
        AccessControl.SetRange("Company Name", CompanyNameValue);
        AccessControl.SetRange(Scope, AggregatePermissionSet.Scope);
        AccessControl.SetRange("App ID", AggregatePermissionSet."App ID");
        Assert.AreEqual(ExpectedCount, AccessControl.Count(), 'The number of matching Expense Agent permissions is incorrect.');
    end;

    local procedure VerifyBillingLedgerPermissions(PermissionSetId: Code[20]; CanReadLegacy: Boolean)
    var
        V1Companion: Record "Expense Agent Env. Consumption";
        V2Companion: Record "Expense Agent Env. Consumption";
        UserAIConsumptionData: Record "User AI Consumption Data";
        AIConsumptionLogEntry: Record "AI Consumption Log Entry";
        TempUserAIConsumptionData: Record "User AI Consumption Data" temporary;
        DescriptionOutStream: OutStream;
        CanReadV1Directly: Boolean;
        CanReadV2Directly: Boolean;
        V1DetailsFound: Boolean;
        V2DetailsFound: Boolean;
        V1Credits: Decimal;
        V2Credits: Decimal;
        V1Description: Text;
        V2Description: Text;
    begin
        Initialize();

        // [GIVEN] A completed V1 entry and a pending V2 entry linked to their companions.
        CreateBillingPermissionCompanion(V1Companion);
        UserAIConsumptionData."Unique Id" := V1Companion."Consumption Unique ID";
        UserAIConsumptionData."Consumption DateTime" := CurrentDateTime();
        UserAIConsumptionData."Company Name" := V1Companion."Source Company Name";
        UserAIConsumptionData."Copilot Credits" := 2.5;
        UserAIConsumptionData."Processed For Billing" := true;
        UserAIConsumptionData.Description.CreateOutStream(DescriptionOutStream, TextEncoding::UTF8);
        DescriptionOutStream.WriteText('Legacy billing description');
        Clear(DescriptionOutStream);
        UserAIConsumptionData.Insert();

        CreateBillingPermissionCompanion(V2Companion);
        AIConsumptionLogEntry.SystemId := V2Companion.SystemId;
        AIConsumptionLogEntry."Consumption DateTime" := CurrentDateTime();
        AIConsumptionLogEntry."Company Name" := V2Companion."Source Company Name";
        AIConsumptionLogEntry."AI Credits" := 3.5;
        AIConsumptionLogEntry."Reporting State" := Enum::"AI Consumption Reporting State"::Pending;
        AIConsumptionLogEntry.Description.CreateOutStream(DescriptionOutStream, TextEncoding::UTF8);
        DescriptionOutStream.WriteText('V2 billing description');
        Clear(DescriptionOutStream);
        AIConsumptionLogEntry.Insert(false, true);

        LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.SetExactPermissionSet(PermissionSetId);
        if CanReadLegacy then
            LibraryLowerPermissions.AddPermissionSet('Agent - Diagnostics');
        CanReadV1Directly := UserAIConsumptionData.ReadPermission();
        CanReadV2Directly := AIConsumptionLogEntry.ReadPermission();

        // [WHEN] Each companion resolves only the ledgers that the caller can read.
        TempUserAIConsumptionData."Copilot Credits" := 99;
        V2DetailsFound := V2Companion.GetBillingDetails(TempUserAIConsumptionData);
        V2Credits := TempUserAIConsumptionData."Copilot Credits";
        V2Description := V2Companion.GetBillingDescription();
        V1DetailsFound := V1Companion.GetBillingDetails(TempUserAIConsumptionData);
        V1Credits := TempUserAIConsumptionData."Copilot Credits";
        V1Description := V1Companion.GetBillingDescription();

        RestoreFullPermissions();
        LibraryLowerPermissions.StopLoggingNAVPermissions();

        // [THEN] Restricted data stays empty, while readable V1 data is still available.
        Assert.AreEqual(CanReadLegacy, CanReadV1Directly, 'V1 read access must match the assigned permissions.');
        Assert.IsFalse(CanReadV2Directly, 'The caller must not have V2 ledger read permission.');
        Assert.IsFalse(V2DetailsFound, 'An unreadable V2 entry must not expose billing details.');
        Assert.AreEqual(0, V2Credits, 'Restricted billing details must clear previous credits.');
        Assert.AreEqual('', V2Description, 'An unreadable V2 entry must not expose its description.');
        Assert.AreEqual(CanReadLegacy, V1DetailsFound, 'V1 details must depend only on V1 read permission.');
        if CanReadLegacy then begin
            Assert.AreEqual(2.5, V1Credits, 'Readable V1 billing details must remain available.');
            Assert.AreEqual('Legacy billing description', V1Description, 'Readable V1 descriptions must remain available.');
        end else begin
            Assert.AreEqual(0, V1Credits, 'An unreadable V1 entry must not expose credits.');
            Assert.AreEqual('', V1Description, 'An unreadable V1 entry must not expose its description.');
        end;
    end;

    local procedure CreateBillingPermissionCompanion(var ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption")
    begin
        ExpenseAgentEnvConsumption.Init();
        ExpenseAgentEnvConsumption."Consumption Unique ID" := Format(CreateGuid());
        ExpenseAgentEnvConsumption."Source Company Name" := CopyStr(CompanyName(), 1, MaxStrLen(ExpenseAgentEnvConsumption."Source Company Name"));
        ExpenseAgentEnvConsumption.Insert();
    end;

    local procedure VerifyAutomaticCardCreationWithRole(PermissionSetId: Code[20])
    var
        CorpCard: Record "EA Corp Card";
        NoSeriesLine: Record "No. Series Line";
        CorpCardTestLib: Codeunit EACorpCardTestLib;
        CorpCardPage: TestPage "EA Corp Card Card";
        SeriesCode: Code[20];
    begin
        Initialize();

        // [GIVEN] A provider has an automatic card number series, and the caller has only the selected Expense Management role.
        CorpCardTestLib.InitializeCorpCardData();
        SeriesCode := CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'CSV0001', 'CSV9999');
        LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.SetExactPermissionSet(PermissionSetId);

        // [WHEN] A card is created through its page without entering an identifier.
        CorpCardPage.OpenNew();
        CorpCardPage."Provider Code".SetValue('CORPCARDCSV');
        CorpCardPage."Masked Card No.".SetValue('0001');
        CorpCardPage.Close();

        RestoreFullPermissions();
        LibraryLowerPermissions.StopLoggingNAVPermissions();

        // [THEN] The card is saved with the first automatic identifier, and the number series records its use.
        CorpCard.Get('CSV0001');
        CorpCard.TestField("Provider Code", 'CORPCARDCSV');
        CorpCard.TestField("No. Series", SeriesCode);
        NoSeriesLine.SetRange("Series Code", SeriesCode);
        NoSeriesLine.FindFirst();
        NoSeriesLine.TestField("Last No. Used", 'CSV0001');
    end;

    local procedure VerifyExpenseMgmtPermissions(PermissionSetId: Code[20]; CanEdit: Boolean; CanMaintainSetup: Boolean)
    var
        SpendRequest: Record "Spend Request";
        SpendRequestDetail: Record "Spend Request Detail";
        SpendRequestToGLLink: Record "Spend Request To G/L Link";
        ExpenseUser: Record "Expense User";
        ExpenseTeam: Record "Expense Team";
        ExpenseApprovalSetup: Record "Expense Approval Setup";
        ExpenseReportHeader: Record "Expense Report Header";
        SpendRequestCanRead: Boolean;
        SpendRequestDetailCanRead: Boolean;
        SpendRequestToGLLinkCanRead: Boolean;
        SpendRequestCanWrite: Boolean;
        SpendRequestDetailCanWrite: Boolean;
        ExpenseUserCanRead: Boolean;
        ExpenseReportHeaderCanRead: Boolean;
        ExpenseUserCanWrite: Boolean;
        ExpenseTeamCanWrite: Boolean;
        ExpenseApprovalSetupCanWrite: Boolean;
        ExpenseReportHeaderCanWrite: Boolean;
    begin
        Initialize();

        // [GIVEN] Only the selected Expense Management role.
        LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.SetExactPermissionSet(PermissionSetId);

        // [WHEN] The effective table permissions are evaluated.
        SpendRequestCanRead := SpendRequest.ReadPermission();
        SpendRequestDetailCanRead := SpendRequestDetail.ReadPermission();
        SpendRequestToGLLinkCanRead := SpendRequestToGLLink.ReadPermission();
        SpendRequestCanWrite := SpendRequest.WritePermission();
        SpendRequestDetailCanWrite := SpendRequestDetail.WritePermission();
        ExpenseUserCanRead := ExpenseUser.ReadPermission();
        ExpenseReportHeaderCanRead := ExpenseReportHeader.ReadPermission();
        ExpenseUserCanWrite := ExpenseUser.WritePermission();
        ExpenseTeamCanWrite := ExpenseTeam.WritePermission();
        ExpenseApprovalSetupCanWrite := ExpenseApprovalSetup.WritePermission();
        ExpenseReportHeaderCanWrite := ExpenseReportHeader.WritePermission();
        RestoreFullPermissions();
        LibraryLowerPermissions.StopLoggingNAVPermissions();

        // [THEN] BaseApp rights are not added to these roles; app-owned rights follow the role level.
        Assert.IsFalse(SpendRequestCanRead, 'The role must not grant direct BaseApp request access.');
        Assert.IsFalse(SpendRequestDetailCanRead, 'The role must not grant direct BaseApp detail access.');
        Assert.IsFalse(SpendRequestToGLLinkCanRead, 'The role must not grant direct BaseApp ledger-link access.');
        Assert.IsFalse(SpendRequestCanWrite, 'The role must not grant direct BaseApp request writes.');
        Assert.IsFalse(SpendRequestDetailCanWrite, 'The role must not grant direct BaseApp detail writes.');
        Assert.IsTrue(ExpenseUserCanRead, 'The role must retain read access to app-owned expense users.');
        Assert.IsTrue(ExpenseReportHeaderCanRead, 'The role must retain read access to app-owned reports.');
        Assert.AreEqual(CanMaintainSetup, ExpenseUserCanWrite, 'Expense user write access must follow the role level.');
        Assert.AreEqual(CanMaintainSetup, ExpenseTeamCanWrite, 'Expense team write access must follow the role level.');
        Assert.AreEqual(CanMaintainSetup, ExpenseApprovalSetupCanWrite, 'Expense approval setup write access must follow the role level.');
        Assert.AreEqual(CanEdit, ExpenseReportHeaderCanWrite, 'Expense report write access must follow the role level.');
    end;

    local procedure VerifyTravelRequestDetailUpdateIndirectly(PermissionSetId: Code[20])
    var
        SpendRequest: Record "Spend Request";
        SpendRequestDetail: Record "Spend Request Detail";
        TravelRequestSubform: TestPage "Travel Request Subform";
    begin
        // [GIVEN] An open request "R" with a detail "D" worth 10.
        LibraryExpense.CreateSpendRequest(SpendRequest);
        LibraryExpense.CreateSpendRequestDetail(SpendRequestDetail, SpendRequest."No.", 10);

        // [GIVEN] The caller has indirect writes only, not direct access to change either table.
        LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.SetExactPermissionSet(PermissionSetId);
        Assert.IsFalse(SpendRequest.WritePermission(), 'The caller must not have direct request write permission.');
        Assert.IsFalse(SpendRequestDetail.WritePermission(), 'The caller must not have direct detail write permission.');

        // [WHEN] A detail amount is increased through the page with the required object permissions.
        TravelRequestSubform.OpenEdit();
        TravelRequestSubform.GoToRecord(SpendRequestDetail);
        TravelRequestSubform.Amount.SetValue(20);
        TravelRequestSubform.Close();
        RestoreFullPermissions();
        LibraryLowerPermissions.StopLoggingNAVPermissions();

        // [THEN] Both the line change and the base table's header update are persisted.
        VerifyTravelRequestAmounts(SpendRequest, SpendRequestDetail, 20);

        // [GIVEN] The same exact role still has no direct writes after the first update.
        LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.SetExactPermissionSet(PermissionSetId);
        Assert.IsFalse(SpendRequest.WritePermission(), 'The caller must not have direct request write permission.');
        Assert.IsFalse(SpendRequestDetail.WritePermission(), 'The caller must not have direct detail write permission.');

        // [WHEN] The persisted detail amount is increased again from 20 to 30.
        Clear(TravelRequestSubform);
        TravelRequestSubform.OpenEdit();
        TravelRequestSubform.GoToRecord(SpendRequestDetail);
        TravelRequestSubform.Amount.SetValue(30);
        TravelRequestSubform.Close();
        RestoreFullPermissions();
        LibraryLowerPermissions.StopLoggingNAVPermissions();

        // [THEN] The second update applies only its delta, not the entire new amount.
        VerifyTravelRequestAmounts(SpendRequest, SpendRequestDetail, 30);
    end;

    local procedure VerifyTravelRequestAmounts(var SpendRequest: Record "Spend Request"; var SpendRequestDetail: Record "Spend Request Detail"; ExpectedAmount: Decimal)
    begin
        SpendRequestDetail.Get(SpendRequestDetail."Spend Request No.", SpendRequestDetail."Line No.");
        SpendRequest.Get(SpendRequest."No.");
        Assert.AreEqual(ExpectedAmount, SpendRequestDetail."Expected Amount", 'The detail amount must match the page operation.');
        Assert.AreEqual(ExpectedAmount, SpendRequestDetail."Expected Amount (LCY)", 'The LCY detail amount must match the page operation.');
        Assert.AreEqual(ExpectedAmount, SpendRequest."Total Expected Amount", 'The request amount must reflect the detail delta exactly once.');
        Assert.AreEqual(ExpectedAmount, SpendRequest."Total Expected Amount (LCY)", 'The LCY request amount must reflect the detail delta exactly once.');
    end;

    local procedure VerifyCapturedPageError(ErrorCode: Text; ErrorText: Text; ExpectedErrorText: Text)
    begin
        Assert.AreEqual('TestValidation', ErrorCode, 'The amount field must fail through the TestPage validation wrapper.');
        Assert.ExpectedMessage(ExpectedErrorText, ErrorText);
    end;

    local procedure VerifyCompanyEmailSynchronization(PermissionSetId: Code[20])
    var
        Employee: Record Employee;
        ExpenseUser: Record "Expense User";
        NewEmail: Text[80];
    begin
        Initialize();

        // [SCENARIO] Company E-Mail synchronizes when the caller cannot access Expense User.
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        Employee.Get(ExpenseUser."Employee No.");
        NewEmail :=
            CopyStr(
                LowerCase(DelChr(Format(CreateGuid()), '=', '{}-')) + '@example.com',
                1,
                MaxStrLen(Employee."Company E-Mail"));

        SetCallerPermissions(PermissionSetId, ExpenseUser);

        Employee.Validate("Company E-Mail", NewEmail);
        Employee.Modify(true);

        RestoreFullPermissions();
        ExpenseUser.Get(ExpenseUser."No.");
        Assert.AreEqual(NewEmail, ExpenseUser."E-mail", 'Employee Company E-Mail must synchronize to Expense User.');
    end;

    local procedure CreateTravelRequestApprovalScenario(var SpendRequest: Record "Spend Request"; var ExpenseUser: Record "Expense User"; var Approver: Record "Expense User")
    var
        ExpenseApprovalSetup: Record "Expense Approval Setup";
    begin
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        LibraryExpense.CreateExpenseUser(Approver);
        Approver."Can Approve" := true;
        Approver."User Id For Approvals" := CopyStr(UserId(), 1, MaxStrLen(Approver."User Id For Approvals"));
        Approver.Modify(true);
        LibraryExpense.CreateExpenseApprovalSetup(ExpenseApprovalSetup, ExpenseUser."No.", Approver."No.");
        LibraryExpense.CreateSpendRequest(SpendRequest);
        SpendRequest.Validate("Requested By", ExpenseUser."Employee No.");
        SpendRequest.Validate("Requested For", ExpenseUser."No.");
        SpendRequest.Modify(true);
        LibraryExpense.SetSpendRequestStatus(SpendRequest, SpendRequest.Status::Released);
    end;

    local procedure PrepareTravelRequestForSubmission(var SpendRequest: Record "Spend Request")
    begin
        LibraryExpense.SetSpendRequestStatus(SpendRequest, SpendRequest.Status::Open);
        SpendRequest.Validate("Expected Start Date", WorkDate());
        SpendRequest.Validate("Expected End Date", WorkDate() + 7);
        SpendRequest.Validate("Travel Policy Acknowledgment", true);
        SpendRequest.Modify(true);
    end;

    local procedure CreateExpenseForDeletionGuard(var Expense: Record Expense; ExpenseUserNo: Code[20])
    begin
        Expense.Init();
        Expense."No." := CopyStr(LowerCase(DelChr(Format(CreateGuid()), '=', '{}-')), 1, MaxStrLen(Expense."No."));
        Expense."Expense User No." := ExpenseUserNo;
        Expense.Insert(false);
    end;

    local procedure CreateExpenseReportForDeletionGuard(var ExpenseReportHeader: Record "Expense Report Header"; ExpenseUserNo: Code[20])
    begin
        ExpenseReportHeader.Init();
        ExpenseReportHeader."No." :=
            CopyStr(LowerCase(DelChr(Format(CreateGuid()), '=', '{}-')), 1, MaxStrLen(ExpenseReportHeader."No."));
        ExpenseReportHeader."Expense User No." := ExpenseUserNo;
        ExpenseReportHeader.Insert(false);
    end;

    local procedure CreatePostedExpenseReportForDeletionGuard(var PostedExpenseReportHeader: Record "Posted Expense Report Header"; ExpenseUserNo: Code[20])
    begin
        PostedExpenseReportHeader.Init();
        PostedExpenseReportHeader."No." :=
            CopyStr(LowerCase(DelChr(Format(CreateGuid()), '=', '{}-')), 1, MaxStrLen(PostedExpenseReportHeader."No."));
        PostedExpenseReportHeader."Expense User No." := ExpenseUserNo;
        PostedExpenseReportHeader.Insert(false);
    end;

    local procedure VerifyPermissionSetCanInsertActivity(PermissionSetId: Code[20])
    var
        ExpenseUser: Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseActivityLogEntry: Record "Expense Activity Log Entry";
        ExpenseActivityLogMgt: Codeunit "Expense Activity Log Mgt.";
        EntryNo: BigInteger;
    begin
        Initialize();
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        LibraryExpense.CreateExpenseReport(ExpenseReportHeader, ExpenseUser."No.", '', '');

        LibraryLowerPermissions.SetExactPermissionSet(PermissionSetId);
        Assert.IsFalse(
            ExpenseActivityLogEntry.WritePermission(),
            'The caller must not have direct write permission on the activity log.');
        EntryNo := ExpenseActivityLogMgt.LogExpenseReportEvent(
            ExpenseReportHeader,
            Enum::"Expense Activity Event Type"::Created,
            Enum::"Expense Activity Initiator"::User,
            Enum::"Expense Activity Actor Role"::Submitter,
            ExpenseUser."No.",
            '');
        RestoreFullPermissions();

        Assert.IsTrue(EntryNo > 0, 'The activity entry must be inserted through indirect permissions.');
        ExpenseActivityLogEntry.Get(EntryNo);
    end;

    local procedure EnsureSetupRecordsExist()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        HumanResourcesSetup: Record "Human Resources Setup";
    begin
        if not ExpenseAgentSetup.Get() then begin
            ExpenseAgentSetup.Init();
            ExpenseAgentSetup.Insert();
        end;

        if not HumanResourcesSetup.Get() then begin
            HumanResourcesSetup.Init();
            HumanResourcesSetup.Insert();
        end;
    end;

    local procedure SetCallerPermissions(PermissionSetId: Code[20]; ExpenseUser: Record "Expense User")
    begin
        LibraryLowerPermissions.SetExactPermissionSet(PermissionSetId);
        Assert.IsFalse(ExpenseUser.ReadPermission(), 'The caller must not have direct access to Expense User.');
    end;

    local procedure RestoreFullPermissions()
    begin
        LibraryLowerPermissions.SetOutsideO365Scope();
    end;
}
