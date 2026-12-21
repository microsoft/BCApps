// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;
using Microsoft.Foundation.Attachment;
using Microsoft.HumanResources.Employee;
using System.TestLibraries.Environment;
using System.Utilities;

codeunit 148377 "Expense API Pages Test"
{
    Subtype = Test;
    TestHttpRequestPolicy = AllowAllOutboundRequests;
    TestType = IntegrationTest;
    RequiredTestIsolation = Disabled;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        LibraryExpense: Codeunit "Library - Expense";
        LibraryERM: Codeunit "Library - ERM";
        LibraryRandom: Codeunit "Library - Random";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryGraphMgt: Codeunit "Library - Graph Mgt";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        IsInitialized: Boolean;
        InitialMerchantNameMandatory: Boolean;
        TestApproverNo: Code[20];
        ExpensesServiceNameTok: Label 'expenses', Locked = true;
        ExpenseReportsServiceNameTok: Label 'expenseReports', Locked = true;
        ExpenseReportLinesServiceNameTok: Label 'expenseReportLines', Locked = true;
        UserConsumptionsServiceNameTok: Label 'userConsumptions', Locked = true;
        ActionReleaseExpenseTok: Label 'Microsoft.NAV.ReleaseExpense', Locked = true;
        ActionReopenExpenseTok: Label 'Microsoft.NAV.ReopenExpense', Locked = true;
        ActionValidateExpenseRuleTok: Label 'Microsoft.NAV.ValidateExpenseRule', Locked = true;
        ActionApplyExpenseRuleTok: Label 'Microsoft.NAV.ApplyExpenseRule', Locked = true;
        ActionReleaseExpenseReportTok: Label 'Microsoft.NAV.ReleaseExpenseReport', Locked = true;
        ActionReopenExpenseReportTok: Label 'Microsoft.NAV.ReopenExpenseReport', Locked = true;
        ActionPendingApprovalTok: Label 'Microsoft.NAV.PendingApprovalExpenseReport', Locked = true;
        ActionApprovedTok: Label 'Microsoft.NAV.ApprovedExpenseReport', Locked = true;
        ActionRejectedTok: Label 'Microsoft.NAV.RejectedExpenseReport', Locked = true;
        ActionRejectAndReopenTok: Label 'Microsoft.NAV.RejectAndReopenExpenseReport', Locked = true;
        ActionAddExpenseToReportTok: Label 'Microsoft.NAV.AddExpenseToReport', Locked = true;
        ActionMoveExpenseReportLineTok: Label 'Microsoft.NAV.MoveExpenseReportLine', Locked = true;
        ActionValidateExpenseReportRuleTok: Label 'Microsoft.NAV.ValidateExpenseReportRule', Locked = true;
        ActionApplyExpenseReportRuleTok: Label 'Microsoft.NAV.ApplyExpenseReportRule', Locked = true;
        ActionLogAIConsumptionV2Tok: Label 'Microsoft.NAV.LogAIConsumptionV2', Locked = true;
        ActionCanConsumeTok: Label 'Microsoft.NAV.canConsume', Locked = true;
        ExpenseUsersServiceNameTok: Label 'expenseUsers', Locked = true;
        OutboxEmailsServiceNameTok: Label 'outboxEmails', Locked = true;
        ApproverViewNavigationTok: Label 'approverView', Locked = true;
        MissingPropertyErr: Label 'The response must expose %1.', Comment = '%1 = Property name', Locked = true;
        NotBooleanErr: Label 'The %1 value must be a Boolean.', Comment = '%1 = Property name', Locked = true;
        NotStringErr: Label 'The %1 value must be a string.', Comment = '%1 = Property name', Locked = true;
        UnexpectedValueErr: Label 'The %1 value is not the expected one.', Comment = '%1 = Property name', Locked = true;
        MerchantScenarioFailedErr: Label 'The merchant name scenario failed: %1', Comment = '%1 = Error details', Locked = true;
        ItemizationTotalMismatchErr: Label 'Itemization total %1 must be equal to expense amount %2.', Comment = '%1 = Itemization total amount, %2 = Expense amount';
        MerchantNameMandatoryOnExpenseErr: Label 'Merchant Name is mandatory on Expense No. %1', Comment = '%1 = Expense No.';
        InvalidConsumptionRequestErr: Label 'AI Consumption Request must be a valid JSON containing all required fields.', Locked = true;

    [Test]
    procedure ExpenseRuleViolationIsCreatedAndClearedForItemizationMismatch()
    var
        Expense: Record Expense;
        ExpenseCategory: Record "Expense Category";
        ExpenseSubcategory: Record "Expense Subcategory";
        ExpenseUser: Record "Expense User";
        ExpenseItemization: Record "Expense Itemization";
        ExpectedViolation: Text;
        Amount: Decimal;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify through the API that an itemization total mismatch raises a rule violation and that correcting the amount clears it.
        Initialize();

        // [GIVEN] An Itemize expense category with a subcategory.
        Amount := LibraryRandom.RandInt(100);
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", "Expense Detail Needed"::Itemize);
        LibraryExpense.CreateExpenseSubCategory(ExpenseSubcategory, ExpenseCategory.Code, true);

        // [GIVEN] An expense with an itemization whose total does not match the expense amount.
        LibraryExpense.CreateExpense(Expense, ExpenseUser."No.", ExpenseCategory.Code, ExpenseSubcategory.Code, '', true, '', Amount);
        LibraryExpense.CreateExpenseItemization(ExpenseItemization, Expense, ExpenseSubcategory."Expense Category Code", ExpenseSubcategory.Code, WorkDate(), Amount - 1, 1);
        ExpectedViolation := GetItemizationMismatchViolation(Expense."No.");

        // [WHEN] The ValidateExpenseRule action is invoked through the API.
        InvokeValidateExpenseRuleViaApi(Expense);

        // [THEN] The expanded expenseRuleViolations contain the itemization mismatch violation.
        Assert.IsTrue(ExpandedRuleViolationsContain(Expense, ExpectedViolation), 'Expected an itemization mismatch rule violation through the API');

        // [WHEN] The itemization amount is corrected and the rule is re-validated through the API.
        ExpenseItemization.Validate("Daily Rate", Amount);
        ExpenseItemization.Modify(true);
        InvokeValidateExpenseRuleViaApi(Expense);

        // [THEN] The expanded expenseRuleViolations no longer contain the itemization mismatch violation.
        Assert.IsFalse(ExpandedRuleViolationsContain(Expense, ExpectedViolation), 'Rule violation should be cleared after correcting the amount');
    end;

    [Test]
    procedure ExpenseRuleViolationIsCreatedAndClearedForMerchantName()
    var
        Expense: Record Expense;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify through the API that a missing mandatory merchant name raises a rule violation and that setting it clears the violation.
        Initialize();

        CreateSimpleExpense(Expense);
        Expense.Validate("Merchant Name", '');
        Expense.Modify(true);
        RunMerchantScenarioWithTemporarySetup(Expense, true);
    end;

    [Test]
    procedure MerchantNameSetupIsRestoredWhenScenarioFails()
    var
        Expense: Record Expense;
        ExpenseAgentSetup: Record "Expense Agent Setup";
        OriginalMerchantNameMandatory: Boolean;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] The merchant name setup is restored if the scenario fails.
        Initialize();
        ExpenseAgentSetup.Get();
        OriginalMerchantNameMandatory := ExpenseAgentSetup."Merchant Name Mandatory";

        asserterror RunMerchantScenarioWithTemporarySetup(Expense, not OriginalMerchantNameMandatory);

        ExpenseAgentSetup.Get();
        Assert.AreEqual(OriginalMerchantNameMandatory, ExpenseAgentSetup."Merchant Name Mandatory", 'The original merchant name setting must be restored after an error.');
    end;

    internal procedure VerifyMerchantNameRuleViolationLifecycle(var Expense: Record Expense)
    var
        ExpectedViolation: Text;
    begin
        Expense.TestField("No.");
        ExpectedViolation := StrSubstNo(MerchantNameMandatoryOnExpenseErr, Expense."No.");

        // [WHEN] The ValidateExpenseRule action is invoked through the API.
        InvokeValidateExpenseRuleViaApi(Expense);

        // [THEN] The expanded expenseRuleViolations contain the merchant name violation.
        Assert.IsTrue(ExpandedRuleViolationsContain(Expense, ExpectedViolation), 'Expected a merchant name rule violation through the API');

        // [WHEN] A merchant name is provided and the rule is re-validated through the API.
        Expense.Validate("Merchant Name", LibraryUtility.GenerateRandomCode(Expense.FieldNo("Merchant Name"), Database::"Expense"));
        Expense.Modify(true);
        InvokeValidateExpenseRuleViaApi(Expense);

        // [THEN] The expanded expenseRuleViolations no longer contain the merchant name violation.
        Assert.IsFalse(ExpandedRuleViolationsContain(Expense, ExpectedViolation), 'Rule violation should be cleared after setting the merchant name');
    end;

    [Test]
    procedure ApproverViewReportsAreNavigableFromExpenseUser()
    var
        Submitter: Record "Expense User";
        FirstApprover: Record "Expense User";
        SecondApprover: Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        FirstApproverReportIds: List of [Guid];
        SecondApproverReportIds: List of [Guid];
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that the approverView navigation of an expense user returns only the pending reports assigned to that approver.
        Initialize();

        // [GIVEN] A submitter and two approvers.
        LibraryExpense.CreateExpenseUser(Submitter);
        CreateApprover(FirstApprover);
        CreateApprover(SecondApprover);

        // [GIVEN] Each approver has a pending report; the first approver also has an open report that must not be returned.
        CreateReportForApprover(ExpenseReportHeader, Submitter."No.", FirstApprover."No.", ExpenseReportHeader.Status::"Pending Approval");
        FirstApproverReportIds.Add(ExpenseReportHeader.SystemId);
        CreateReportForApprover(ExpenseReportHeader, Submitter."No.", FirstApprover."No.", ExpenseReportHeader.Status::Open);
        CreateReportForApprover(ExpenseReportHeader, Submitter."No.", SecondApprover."No.", ExpenseReportHeader.Status::"Pending Approval");
        SecondApproverReportIds.Add(ExpenseReportHeader.SystemId);
        Commit();

        // [WHEN] The reports are read through expenseUsers(<id>)/approverView/expenseReports for each approver.
        // [THEN] Each approver sees only the pending reports assigned to them.
        VerifyApproverViewReports(FirstApprover, FirstApproverReportIds);
        VerifyApproverViewReports(SecondApprover, SecondApproverReportIds);
    end;

    [Test]
    procedure CanConsumeActionReturnsBooleanThroughExpenseUserConsAPI()
    var
        ExpenseUser: Record "Expense User";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        InstallExpenseAgentSetup: Codeunit "Install Expense Agent Setup";
        Response: JsonObject;
        ValueToken: JsonToken;
        ResponseText: Text;
        TargetURL: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that the canConsume action is exposed through the Expense User Cons. API and returns a Boolean.
        Initialize();

        // [GIVEN] Create Expense User and register the Expense Agent Copilot capability, which the quota check requires.
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);
        InstallExpenseAgentSetup.RegisterCapability();
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
        Commit();

        // [WHEN] The canConsume action is called via the API.
        SelectLatestVersion();
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(ExpenseUser.SystemId), Page::"Expense User Cons. API", UserConsumptionsServiceNameTok, ActionCanConsumeTok);
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, '{}', ResponseText, 200);

        // [THEN] The response contains a Boolean value.
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'The canConsume response must be valid JSON.');
        Assert.IsTrue(Response.Get('value', ValueToken), 'The canConsume response must contain a value.');
        AssertBooleanToken(ValueToken, 'canConsume value');
    end;

    [Test]
    procedure OutboxEmailPostedThroughEAOutboxEmailAPIIsQueued()
    var
        EAOutboxEmail: Record "EA Outbox Email";
        EmailId: Guid;
        EmailIdText: Text;
        ResponseText: Text;
        TargetURL: Text;
        JSONBody: Text;
        ToLine: Text[2048];
        Subject: Text[250];
        Body: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that posting to the EA Outbox Email API queues a pending email with its recipient, subject and body.
        Initialize();

        // [GIVEN] A synthetic recipient, subject and body.
        ToLine := CopyStr(LibraryUtility.GenerateGUID() + '@contoso.example', 1, MaxStrLen(ToLine));
        Subject := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(Subject));
        Body := LibraryUtility.GenerateGUID();
        Commit();

        // [WHEN] The email is posted to the outboxEmails collection through the API.
        SelectLatestVersion();
        TargetURL := LibraryGraphMgt.CreateTargetURL('', Page::"EA Outbox Email API", OutboxEmailsServiceNameTok);
        JSONBody := LibraryGraphMgt.AddPropertytoJSON('', 'toLine', ToLine);
        JSONBody := LibraryGraphMgt.AddPropertytoJSON(JSONBody, 'subject', Subject);
        JSONBody := LibraryGraphMgt.AddPropertytoJSON(JSONBody, 'body', Body);
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, JSONBody, ResponseText, 201);

        // [THEN] The queued email is found by the returned id and has the posted recipient, subject and body, and is pending.
        Assert.IsTrue(LibraryGraphMgt.GetPropertyValueFromJSON(ResponseText, 'id', EmailIdText), 'The response must contain the id of the created email');
        Evaluate(EmailId, EmailIdText);
        EAOutboxEmail.GetBySystemId(EmailId);
        Assert.AreEqual(ToLine, EAOutboxEmail.ToLine, 'The queued email should keep the recipient');
        Assert.AreEqual(Subject, EAOutboxEmail.Subject, 'The queued email should keep the subject');
        Assert.AreEqual(Body, EAOutboxEmail.ReadBody(), 'The queued email should keep the body');
        Assert.AreEqual(EAOutboxEmail.Status::Pending, EAOutboxEmail.Status, 'The queued email should be pending');

        // Clean up the queued email so it is not picked up for sending.
        EAOutboxEmail.Delete();
        Commit();
    end;

    [Test]
    procedure TenantFeedbackSettingCollectionExposesFeedbackFlagsThroughAPI()
    var
        Response: JsonObject;
        SettingsToken: JsonToken;
        SettingToken: JsonToken;
        SettingObject: JsonObject;
        PropertyToken: JsonToken;
        Settings: JsonArray;
        ResponseText: Text;
        TargetURL: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that the Tenant Feedback Setting API collection returns the single tenant setting with typed feedback flags.
        Initialize();

        // [WHEN] Fetch the tenant feedback setting collection through the API.
        SelectLatestVersion();
        TargetURL := LibraryGraphMgt.CreateTargetURL('', Page::"Tenant Feedback Setting API", 'tenantFeedbackSettings');
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);

        // [THEN] Exactly one setting is returned with a tenant id and Boolean feedback flags.
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'The tenant feedback setting response must be valid JSON.');
        Assert.IsTrue(Response.Get('value', SettingsToken), 'The response must contain a collection.');
        Settings := SettingsToken.AsArray();
        Assert.AreEqual(1, Settings.Count(), 'The API must return exactly one tenant feedback setting.');
        Settings.Get(0, SettingToken);
        SettingObject := SettingToken.AsObject();
        Assert.IsTrue(SettingObject.Get('tenantId', PropertyToken), 'The setting must expose tenantId.');
        Assert.IsTrue(IsJsonString(PropertyToken), StrSubstNo(NotStringErr, 'tenantId'));
        AssertBooleanProperty(SettingObject, 'copilotFeedbackEnabled');
        AssertBooleanProperty(SettingObject, 'surveyFeedbackEnabled');
        AssertBooleanProperty(SettingObject, 'feedbackAttachmentsEnabled');
        AssertBooleanProperty(SettingObject, 'feedbackReachoutEnabled');
        AssertBooleanProperty(SettingObject, 'userInitiatedFeedbackEnabled');
    end;

    [Test]
    procedure JsonTypeChecksDistinguishStringsAndBooleans()
    var
        Token: JsonToken;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] JSON type checks distinguish Boolean values from strings and other values.
        Token.ReadFrom('true');
        Assert.IsTrue(IsJsonBoolean(Token), 'A Boolean true must be accepted.');
        Assert.IsFalse(IsJsonString(Token), 'A Boolean must not be a string.');
        Token.ReadFrom('false');
        Assert.IsTrue(IsJsonBoolean(Token), 'A Boolean false must be accepted.');
        Token.ReadFrom('"true"');
        Assert.IsFalse(IsJsonBoolean(Token), 'A string must not be a Boolean.');
        Assert.IsTrue(IsJsonString(Token), 'A JSON string must be accepted.');
        Token.ReadFrom('"false"');
        Assert.IsFalse(IsJsonBoolean(Token), 'A string must not be a Boolean.');
        Token.ReadFrom('""');
        Assert.IsTrue(IsJsonString(Token), 'An empty JSON string must be accepted.');
        Token.ReadFrom('null');
        Assert.IsFalse(IsJsonString(Token), 'Null must not be a string.');
        Assert.IsFalse(IsJsonBoolean(Token), 'Null must not be a Boolean.');
        Token.ReadFrom('1');
        Assert.IsFalse(IsJsonString(Token), 'A number must not be a string.');
        Assert.IsFalse(IsJsonBoolean(Token), 'A number must not be a Boolean.');
        Token.ReadFrom('{}');
        Assert.IsFalse(IsJsonString(Token), 'An object must not be a string.');
        Assert.IsFalse(IsJsonBoolean(Token), 'An object must not be a Boolean.');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure PostedExpenseReportExposesAmountsLinesAndItemizationLinksThroughAPI()
    var
        PostedExpenseReportHeader: Record "Posted Expense Report Header";
        PostedExpenseReportLine: Record "Posted Expense Report Line";
        PostedExpRepLineItem: Record "Posted Exp. Rep. Line Item";
        DocumentAttachment: Record "Document Attachment";
        Response: JsonObject;
        LinesToken: JsonToken;
        LineObject: JsonObject;
        ResponseText: Text;
        TargetURL: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that a posted expense report exposes its amounts and expanded lines, and that the itemization points to that line.
        Initialize();

        // [GIVEN] A posted expense report with one line and one itemization.
        CreateAndPostExpenseReport(PostedExpenseReportHeader, PostedExpenseReportLine, PostedExpRepLineItem, DocumentAttachment, false);
        Commit();

        // [WHEN] The posted report is read with expanded postedExpenseReportLines.
        SelectLatestVersion();
        TargetURL := LibraryGraphMgt.CreateTargetURL(Format(PostedExpenseReportHeader.SystemId), Page::"Posted Expense Reports API", 'postedExpenseReports');
        TargetURL := LibraryGraphMgt.AppendQueryParameterToTargetURL(TargetURL, '$expand=postedExpenseReportLines');
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);

        // [THEN] The header exposes its number and amount, and the single expanded line exposes the posted line values.
        PostedExpenseReportHeader.CalcFields("Amount (LCY)");
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'The posted report response must be valid JSON.');
        VerifyTextProperty(Response, 'number', PostedExpenseReportHeader."No.");
        VerifyDecimalProperty(Response, 'amountLCY', PostedExpenseReportHeader."Amount (LCY)");
        Assert.IsTrue(Response.Get('postedExpenseReportLines', LinesToken), 'The posted report must contain the expanded lines.');
        Assert.AreEqual(1, LinesToken.AsArray().Count(), 'The posted report must expose exactly the posted line.');
        LineObject := GetArrayItem(LinesToken.AsArray(), 0);
        VerifyTextProperty(LineObject, 'id', LowerCase(LibraryGraphMgt.StripBrackets(Format(PostedExpenseReportLine.SystemId))));
        VerifyTextProperty(LineObject, 'documentNo', PostedExpenseReportHeader."No.");
        VerifyDecimalProperty(LineObject, 'lineNo', PostedExpenseReportLine."Line No.");
        VerifyDecimalProperty(LineObject, 'amount', PostedExpenseReportLine.Amount);

        // [WHEN] The posted itemization is read through the API.
        TargetURL := LibraryGraphMgt.CreateTargetURL(Format(PostedExpRepLineItem.SystemId), Page::"Posted Exp. Rep. Line Item API", 'postedExpenseReportLineItemizations');
        Clear(ResponseText);
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);

        // [THEN] The itemization points to the posted report and line.
        Clear(Response);
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'The posted itemization response must be valid JSON.');
        VerifyTextProperty(Response, 'expenseReportNo', PostedExpenseReportHeader."No.");
        VerifyDecimalProperty(Response, 'expenseReportLineNo', PostedExpenseReportLine."Line No.");
        VerifyDecimalProperty(Response, 'amount', PostedExpRepLineItem.Amount);
    end;

    [Test]
    procedure ExpenseItemizationsCanBeExpandedThroughExpensesAPI()
    var
        Expense: Record Expense;
        ExpenseSubcategory: Record "Expense Subcategory";
        ExpenseItemization: Record "Expense Itemization";
        ResponseText: Text;
        TargetURL: Text;
        ItemizationsValue: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that $expand=expenseItemizations returns itemizations in the Expenses API.
        Initialize();

        // [GIVEN] Create Expense with an Itemization.
        CreateExpenseWithItemizeRule(Expense, ExpenseSubcategory);
        LibraryExpense.CreateExpenseItemization(ExpenseItemization, Expense, ExpenseSubcategory."Expense Category Code", ExpenseSubcategory.Code, WorkDate(), LibraryRandom.RandInt(50), 1);
        Commit();

        // [WHEN] GET expense with expanded expenseItemizations.
        SelectLatestVersion();
        TargetURL := LibraryGraphMgt.CreateTargetURL(Format(Expense.SystemId), Page::"Expenses API", 'expenses');
        TargetURL := LibraryGraphMgt.AppendQueryParameterToTargetURL(TargetURL, '$expand=expenseItemizations');
        LibraryGraphMgt.GetFromWebService(ResponseText, TargetURL);

        // [THEN] Verify that the response contains expenseItemizations.
        Assert.AreNotEqual('', ResponseText, 'Response JSON should not be blank');
        LibraryGraphMgt.GetPropertyValueFromJSON(ResponseText, 'expenseItemizations', ItemizationsValue);
        Assert.AreNotEqual('', ItemizationsValue, 'Expanded expenseItemizations should not be blank');
        Assert.AreNotEqual(0, StrPos(LowerCase(ItemizationsValue), LowerCase(LibraryGraphMgt.StripBrackets(Format(ExpenseItemization.SystemId)))), 'Expanded expenseItemizations should contain the created itemization');
    end;

    [Test]
    procedure ExpenseParticipantsCanBeExpandedThroughExpensesAPI()
    var
        Expense: Record Expense;
        ExpenseParticipant: Record "Expense Participant";
        ResponseText: Text;
        TargetURL: Text;
        ParticipantsValue: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that $expand=expenseParticipants returns participants in the Expenses API.
        Initialize();

        // [GIVEN] Create Expense with a Participant.
        CreateSimpleExpense(Expense);
        LibraryExpense.CreateExpenseParticipant(ExpenseParticipant, Expense);
        Commit();

        // [WHEN] GET expense with expanded expenseParticipants.
        SelectLatestVersion();
        TargetURL := LibraryGraphMgt.CreateTargetURL(Format(Expense.SystemId), Page::"Expenses API", 'expenses');
        TargetURL := LibraryGraphMgt.AppendQueryParameterToTargetURL(TargetURL, '$expand=expenseParticipants');
        LibraryGraphMgt.GetFromWebService(ResponseText, TargetURL);

        // [THEN] Verify that the response contains expenseParticipants.
        Assert.AreNotEqual('', ResponseText, 'Response JSON should not be blank');
        LibraryGraphMgt.GetPropertyValueFromJSON(ResponseText, 'expenseParticipants', ParticipantsValue);
        Assert.AreNotEqual('', ParticipantsValue, 'Expanded expenseParticipants should not be blank');
        Assert.AreNotEqual(0, StrPos(LowerCase(ParticipantsValue), LowerCase(LibraryGraphMgt.StripBrackets(Format(ExpenseParticipant.SystemId)))), 'Expanded expenseParticipants should contain the created participant');
    end;

    [Test]
    procedure ExpenseSubcategoriesCanBeExpandedThroughCategoriesAPI()
    var
        ExpenseCategory: Record "Expense Category";
        ExpenseSubcategory: Record "Expense Subcategory";
        ResponseText: Text;
        TargetURL: Text;
        SubcategoriesValue: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that $expand=expenseSubcategories returns subcategories in the Categories API.
        Initialize();

        // [GIVEN] Create Expense Category with a Subcategory.
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        LibraryExpense.CreateExpenseSubCategory(ExpenseSubcategory, ExpenseCategory.Code, true);
        Commit();

        // [WHEN] GET category with expanded expenseSubcategories.
        SelectLatestVersion();
        TargetURL := LibraryGraphMgt.CreateTargetURL(Format(ExpenseCategory.SystemId), Page::"Expense Categories API", 'expenseCategories');
        TargetURL := LibraryGraphMgt.AppendQueryParameterToTargetURL(TargetURL, '$expand=expenseSubcategories');
        LibraryGraphMgt.GetFromWebService(ResponseText, TargetURL);

        // [THEN] Verify that the response contains expenseSubcategories.
        Assert.AreNotEqual('', ResponseText, 'Response JSON should not be blank');
        LibraryGraphMgt.GetPropertyValueFromJSON(ResponseText, 'expenseSubcategories', SubcategoriesValue);
        Assert.AreNotEqual('', SubcategoriesValue, 'Expanded expenseSubcategories should not be blank');
        Assert.AreNotEqual(0, StrPos(LowerCase(SubcategoriesValue), LowerCase(LibraryGraphMgt.StripBrackets(Format(ExpenseSubcategory.SystemId)))), 'Expanded expenseSubcategories should contain the created subcategory');
    end;

    [Test]
    procedure ExpensesCanBeExpandedThroughExpenseUsersAPI()
    var
        FirstExpense: Record Expense;
        SecondExpense: Record Expense;
        FirstExpenseUser: Record "Expense User";
        SecondExpenseUser: Record "Expense User";
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that each expense user's expenses collection returns only that user's expenses.
        Initialize();

        // [GIVEN] Two expense users, each with one expense.
        CreateExpenseForUser(FirstExpense, FirstExpenseUser);
        CreateExpenseForUser(SecondExpense, SecondExpenseUser);
        Commit();

        // [WHEN] The expenses are read through expenseUsers(<id>)/expenses and $expand=expenses for each user.
        // [THEN] Each user's collection contains only that user's expense.
        VerifyUserExpenses(FirstExpenseUser, FirstExpense.SystemId);
        VerifyUserExpenses(SecondExpenseUser, SecondExpense.SystemId);
    end;

    [Test]
    procedure ExpenseGroupFieldsAreCorrectWhenRetrievedThroughAPI()
    var
        ExpenseGroup: Record "Expense Group";
        ResponseText: Text;
        TargetURL: Text;
        PropertyValue: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that GET Expense Group by ID returns correct code and description.
        Initialize();

        // [GIVEN] Create Expense Group.
        LibraryExpense.CreateExpenseGroup(ExpenseGroup);
        Commit();

        // [WHEN] GET the expense group by SystemId.
        SelectLatestVersion();
        TargetURL := LibraryGraphMgt.CreateTargetURL(Format(ExpenseGroup.SystemId), Page::"Expense Groups API", 'expenseGroups');
        LibraryGraphMgt.GetFromWebService(ResponseText, TargetURL);

        // [THEN] Verify that the response contains the correct code and description.
        LibraryGraphMgt.GetPropertyValueFromJSON(ResponseText, 'code', PropertyValue);
        Assert.AreEqual(Format(ExpenseGroup.Code), PropertyValue, 'Code should match');
        LibraryGraphMgt.GetPropertyValueFromJSON(ResponseText, 'description', PropertyValue);
        Assert.AreEqual(ExpenseGroup.Description, PropertyValue, 'Description should match');
    end;

    [Test]
    procedure ExpenseFieldsAreCorrectWhenRetrievedThroughAPI()
    var
        Expense: Record Expense;
        Response: JsonObject;
        ResponseText: Text;
        TargetURL: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that GET Expense by ID returns the number, category, amount, date, merchant and status of the expense.
        Initialize();

        // [GIVEN] Create Expense.
        CreateSimpleExpense(Expense);
        Commit();

        // [WHEN] GET the expense by SystemId.
        SelectLatestVersion();
        TargetURL := LibraryGraphMgt.CreateTargetURL(Format(Expense.SystemId), Page::"Expenses API", 'expenses');
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);

        // [THEN] Verify that the response contains the expense values.
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'The expense response must be valid JSON.');
        VerifyTextProperty(Response, 'number', Expense."No.");
        VerifyTextProperty(Response, 'expenseCategory', Expense."Expense Category");
        VerifyDecimalProperty(Response, 'amount', Expense.Amount);
        VerifyTextProperty(Response, 'expenseDate', Format(Expense."Expense Date", 0, 9));
        VerifyTextProperty(Response, 'merchantName', Expense."Merchant Name");
        VerifyTextProperty(Response, 'status', Format(Expense.Status));
    end;

    [Test]
    procedure ExpenseParticipantFieldsAreCorrectWhenRetrievedThroughAPI()
    var
        Expense: Record Expense;
        ExpenseParticipant: Record "Expense Participant";
        ResponseText: Text;
        TargetURL: Text;
        PropertyValue: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that GET Expense Participant by ID returns correct participant name.
        Initialize();

        // [GIVEN] Create Expense with a Participant.
        CreateSimpleExpense(Expense);
        LibraryExpense.CreateExpenseParticipant(ExpenseParticipant, Expense);
        Commit();

        // [WHEN] GET the participant by SystemId.
        SelectLatestVersion();
        TargetURL := LibraryGraphMgt.CreateTargetURL(Format(ExpenseParticipant.SystemId), Page::"Expense Participants API", 'expenseParticipants');
        LibraryGraphMgt.GetFromWebService(ResponseText, TargetURL);

        // [THEN] Verify that the response contains the correct expense number and participant name.
        LibraryGraphMgt.GetPropertyValueFromJSON(ResponseText, 'expenseNo', PropertyValue);
        Assert.AreEqual(Format(Expense."No."), PropertyValue, 'Expense number should match');
        LibraryGraphMgt.GetPropertyValueFromJSON(ResponseText, 'participantName', PropertyValue);
        Assert.AreEqual(ExpenseParticipant."Participant Name", PropertyValue, 'Participant name should match');
    end;

    [Test]
    procedure ExpenseRuleViolationFieldsAreCorrectWhenRetrievedThroughAPI()
    var
        Expense: Record Expense;
        ExpenseRuleViolation: Record "Expense Rule Violation";
        ResponseText: Text;
        TargetURL: Text;
        PropertyValue: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that GET Expense Rule Violation by ID returns correct description.
        Initialize();

        // [GIVEN] Create Expense with a Rule Violation.
        CreateSimpleExpense(Expense);
        CreateExpenseRuleViolation(ExpenseRuleViolation, Expense);
        Commit();

        // [WHEN] GET the rule violation by SystemId.
        SelectLatestVersion();
        TargetURL := LibraryGraphMgt.CreateTargetURL(Format(ExpenseRuleViolation.SystemId), Page::"Expense Rule Violations API", 'expenseRuleViolations');
        LibraryGraphMgt.GetFromWebService(ResponseText, TargetURL);

        // [THEN] Verify that the response contains the correct expense number and description.
        LibraryGraphMgt.GetPropertyValueFromJSON(ResponseText, 'expenseNo', PropertyValue);
        Assert.AreEqual(Format(Expense."No."), PropertyValue, 'Expense number should match');
        LibraryGraphMgt.GetPropertyValueFromJSON(ResponseText, 'description', PropertyValue);
        Assert.AreEqual(ExpenseRuleViolation.Description, PropertyValue, 'Description should match');
    end;

    [Test]
    procedure ExpenseCategoryFieldsAreCorrectWhenRetrievedThroughAPI()
    var
        ExpenseCategory: Record "Expense Category";
        ResponseText: Text;
        TargetURL: Text;
        PropertyValue: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that GET Expense Category by ID returns correct code and description.
        Initialize();

        // [GIVEN] Create Expense Category.
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        Commit();

        // [WHEN] GET the category by SystemId.
        SelectLatestVersion();
        TargetURL := LibraryGraphMgt.CreateTargetURL(Format(ExpenseCategory.SystemId), Page::"Expense Categories API", 'expenseCategories');
        LibraryGraphMgt.GetFromWebService(ResponseText, TargetURL);

        // [THEN] Verify that the response contains the correct code and description.
        LibraryGraphMgt.GetPropertyValueFromJSON(ResponseText, 'code', PropertyValue);
        Assert.AreEqual(Format(ExpenseCategory.Code), PropertyValue, 'Code should match');
        LibraryGraphMgt.GetPropertyValueFromJSON(ResponseText, 'description', PropertyValue);
        Assert.AreEqual(ExpenseCategory.Description, PropertyValue, 'Description should match');
    end;

    [Test]
    procedure ReleaseExpenseActionChangesStatusToReleased()
    var
        Expense: Record Expense;
        ResponseText: Text;
        TargetURL: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that the ReleaseExpense action changes expense status to Released.
        Initialize();

        // [GIVEN] Create an open Expense.
        CreateSimpleExpense(Expense);
        Expense.Get(Expense."No.");

        // [THEN] The expense status is Open.
        Assert.AreEqual(Expense.Status::Open, Expense.Status, 'Precondition failed: expense should be Open before release action');

        // [GIVEN] Commit to save the transaction.
        Commit();

        // [GIVEN] Select the latest version.
        SelectLatestVersion();

        // [WHEN] The ReleaseExpense action is called via the API.
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(Expense.SystemId), Page::"Expenses API", ExpensesServiceNameTok, ActionReleaseExpenseTok);
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, '', ResponseText, 200);

        // [THEN] The expense status is updated to Released.
        Expense.Get(Expense."No.");
        Assert.AreEqual(Expense.Status::Released, Expense.Status, 'Expense status should be Released');
    end;

    [Test]
    procedure ReopenExpenseActionChangesStatusToOpen()
    var
        Expense: Record Expense;
        ResponseText: Text;
        TargetURL: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that the ReopenExpense action changes expense status back to Open.
        Initialize();

        // [GIVEN] Create a released Expense.
        CreateSimpleExpense(Expense);
        Expense.PerformManualRelease();
        Expense.Get(Expense."No.");

        // [THEN] The expense status is Released.
        Assert.AreEqual(Expense.Status::Released, Expense.Status, 'Precondition failed: expense should be Released before reopen action');

        // [GIVEN] Commit to save the transaction.
        Commit();

        // [GIVEN] Select the latest version.
        SelectLatestVersion();

        // [WHEN] The ReopenExpense action is called via the API.
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(Expense.SystemId), Page::"Expenses API", ExpensesServiceNameTok, ActionReopenExpenseTok);
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, '', ResponseText, 200);

        // [THEN] The expense status is updated to Open.
        Expense.Get(Expense."No.");
        Assert.AreEqual(Expense.Status::Open, Expense.Status, 'Expense status should be Open');
    end;

    [Test]
    procedure ValidateExpenseRuleActionSucceeds()
    var
        Expense: Record Expense;
        ResponseText: Text;
        TargetURL: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that the ValidateExpenseRule action can be invoked via the API.
        Initialize();

        // [GIVEN] Create an Expense.
        CreateSimpleExpense(Expense);
        Expense.Get(Expense."No.");

        // [THEN] The expense status is Open.
        Assert.AreEqual(Expense.Status::Open, Expense.Status, 'Precondition failed: expense should be Open before validate rule action');

        // [GIVEN] Commit to save the transaction.
        Commit();

        // [GIVEN] Select the latest version.
        SelectLatestVersion();

        // [WHEN] The ValidateExpenseRule action is called via the API.
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(Expense.SystemId), Page::"Expenses API", ExpensesServiceNameTok, ActionValidateExpenseRuleTok);
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, '', ResponseText, 200);

        // [THEN] The action completes without error (expense still exists).
        Assert.IsTrue(Expense.Get(Expense."No."), 'Expense should still exist after validation');
    end;

    [Test]
    procedure ApplyExpenseRuleActionSucceeds()
    var
        Expense: Record Expense;
        ResponseText: Text;
        TargetURL: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that the ApplyExpenseRule action can be invoked via the API.
        Initialize();

        // [GIVEN] Create an Expense.
        CreateSimpleExpense(Expense);
        Expense.Get(Expense."No.");

        // [THEN] The expense status is Open.
        Assert.AreEqual(Expense.Status::Open, Expense.Status, 'Precondition failed: expense should be Open before apply rule action');

        // [GIVEN] Commit to save the transaction.
        Commit();

        // [GIVEN] Select the latest version.
        SelectLatestVersion();

        // [WHEN] The ApplyExpenseRule action is called via the API.
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(Expense.SystemId), Page::"Expenses API", ExpensesServiceNameTok, ActionApplyExpenseRuleTok);
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, '', ResponseText, 200);

        // [THEN] The action completes without error (expense still exists).
        Assert.IsTrue(Expense.Get(Expense."No."), 'Expense should still exist after applying rule');
    end;

    [Test]
    procedure ReleaseExpenseReportActionChangesStatusToReleased()
    var
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        ResponseText: Text;
        TargetURL: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that the ReleaseExpenseReport action changes report status to Released.
        Initialize();

        // [GIVEN] Create an open Expense Report with a Line.
        CreateExpenseReportHeaderWithLine(ExpenseReportHeader, ExpenseReportLine);
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");

        // [THEN] The expense report status is Open.
        Assert.AreEqual(ExpenseReportHeader.Status::Open, ExpenseReportHeader.Status, 'Precondition failed: report should be Open before release action');

        // [GIVEN] Commit to save the transaction.
        Commit();

        // [GIVEN] Select the latest version.
        SelectLatestVersion();

        // [WHEN] The ReleaseExpenseReport action is called via the API.
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(ExpenseReportHeader.SystemId), Page::"Expense Reports API", ExpenseReportsServiceNameTok, ActionReleaseExpenseReportTok);
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, '', ResponseText, 200);

        // [THEN] The expense report status is updated to Released.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        Assert.AreEqual(ExpenseReportHeader.Status::Released, ExpenseReportHeader.Status, 'Expense report status should be Released');
    end;

    [Test]
    procedure ReopenExpenseReportActionChangesStatusToOpen()
    var
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        ResponseText: Text;
        TargetURL: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that the ReopenExpenseReport action changes report status back to Open.
        Initialize();

        // [GIVEN] Create a released Expense Report.
        CreateExpenseReportHeaderWithLine(ExpenseReportHeader, ExpenseReportLine);
        ExpenseReportHeader.PerformManualRelease();
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");

        // [THEN] The expense report status is Released.
        Assert.AreEqual(ExpenseReportHeader.Status::Released, ExpenseReportHeader.Status, 'Precondition failed: report should be Released before reopen action');

        // [GIVEN] Commit to save the transaction.
        Commit();

        // [GIVEN] Select the latest version.
        SelectLatestVersion();

        // [WHEN] The ReopenExpenseReport action is called via the API.
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(ExpenseReportHeader.SystemId), Page::"Expense Reports API", ExpenseReportsServiceNameTok, ActionReopenExpenseReportTok);
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, '', ResponseText, 200);

        // [THEN] The expense report status is updated to Open.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        Assert.AreEqual(ExpenseReportHeader.Status::Open, ExpenseReportHeader.Status, 'Expense report status should be Open');
    end;

    [Test]
    procedure PendingApprovalExpenseReportActionChangesStatus()
    var
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseUser: Record "Expense User";
        ApproverUser: Record "Expense User";
        ExpenseApprovalSetup: Record "Expense Approval Setup";
        ResponseText: Text;
        TargetURL: Text;
        JSONBody: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that the PendingApprovalExpenseReport action changes report status to Pending Approval.
        Initialize();

        // [GIVEN] Create an Expense Report with a Line for an Expense User.
        CreateExpenseReportWithLineForUser(ExpenseReportHeader, ExpenseReportLine, ExpenseUser);

        // [GIVEN] Create an approver and configure the approval setup.
        GetOrCreateTestApprover(ApproverUser);
        LibraryExpense.CreateExpenseApprovalSetup(ExpenseApprovalSetup, ExpenseUser."No.", ApproverUser."No.");

        // [GIVEN] Release the report.
        ExpenseReportHeader.PerformManualRelease();

        // [GIVEN] Get the released Expense Report.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");

        // [THEN] The expense report status is Released before the action.
        Assert.AreEqual(ExpenseReportHeader.Status::Released, ExpenseReportHeader.Status, 'Precondition failed: report should be Released before pending approval action');

        // [GIVEN] Commit to save the transaction.
        Commit();

        // [GIVEN] Select the latest version.
        SelectLatestVersion();

        // [WHEN] The PendingApprovalExpenseReport action is called via the API.
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(ExpenseReportHeader.SystemId), Page::"Expense Reports API", ExpenseReportsServiceNameTok, ActionPendingApprovalTok);
        JSONBody := LibraryGraphMgt.AddPropertytoJSON('', 'submitterExpenseUserNo', ExpenseUser."No.");
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, JSONBody, ResponseText, 200);

        // [THEN] The expense report status is updated to Pending Approval.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        Assert.AreEqual(ExpenseReportHeader.Status::"Pending Approval", ExpenseReportHeader.Status, 'Expense report status should be Pending Approval');
    end;

    [Test]
    procedure ApprovedExpenseReportActionChangesStatus()
    var
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseUser: Record "Expense User";
        ApproverUser: Record "Expense User";
        ExpenseApprovalSetup: Record "Expense Approval Setup";
        ResponseText: Text;
        TargetURL: Text;
        JSONBody: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that the ApprovedExpenseReport action changes report status to Approved.
        Initialize();

        // [GIVEN] Create an Expense Report with a Line for an Expense User.
        CreateExpenseReportWithLineForUser(ExpenseReportHeader, ExpenseReportLine, ExpenseUser);

        // [GIVEN] Create an approver and configure the approval setup.
        GetOrCreateTestApprover(ApproverUser);
        LibraryExpense.CreateExpenseApprovalSetup(ExpenseApprovalSetup, ExpenseUser."No.", ApproverUser."No.");

        // [GIVEN] Release the report and mark it Pending Approval.
        ExpenseReportHeader.PerformManualRelease();
        ExpenseReportHeader.PerformManualPendingApproval(ExpenseUser."No.");

        // [GIVEN] Get the Expense Report.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");

        // [THEN] The expense report status is Pending Approval before the action.
        Assert.AreEqual(ExpenseReportHeader.Status::"Pending Approval", ExpenseReportHeader.Status, 'Precondition failed: report should be Pending Approval before approved action');

        // [GIVEN] Commit to save the transaction.
        Commit();

        // [GIVEN] Select the latest version.
        SelectLatestVersion();

        // [WHEN] The ApprovedExpenseReport action is called via the API.
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(ExpenseReportHeader.SystemId), Page::"Expense Reports API", ExpenseReportsServiceNameTok, ActionApprovedTok);
        JSONBody := LibraryGraphMgt.AddPropertytoJSON('', 'approverExpenseUserNo', ApproverUser."No.");
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, JSONBody, ResponseText, 200);

        // [THEN] The expense report status is updated to Approved.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        Assert.AreEqual(ExpenseReportHeader.Status::Approved, ExpenseReportHeader.Status, 'Expense report status should be Approved');
    end;

    [Test]
    procedure RejectedExpenseReportActionChangesStatus()
    var
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseUser: Record "Expense User";
        ApproverUser: Record "Expense User";
        ExpenseApprovalSetup: Record "Expense Approval Setup";
        ResponseText: Text;
        TargetURL: Text;
        JSONBody: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that the RejectedExpenseReport action changes report status to Rejected.
        Initialize();

        // [GIVEN] Create an Expense Report with a Line for an Expense User.
        CreateExpenseReportWithLineForUser(ExpenseReportHeader, ExpenseReportLine, ExpenseUser);

        // [GIVEN] Create an approver and configure the approval setup.
        GetOrCreateTestApprover(ApproverUser);
        LibraryExpense.CreateExpenseApprovalSetup(ExpenseApprovalSetup, ExpenseUser."No.", ApproverUser."No.");

        // [GIVEN] Release the report and mark it Pending Approval.
        ExpenseReportHeader.PerformManualRelease();
        ExpenseReportHeader.PerformManualPendingApproval(ExpenseUser."No.");

        // [GIVEN] Get the Expense Report.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");

        // [THEN] The expense report status is Pending Approval before the action.
        Assert.AreEqual(ExpenseReportHeader.Status::"Pending Approval", ExpenseReportHeader.Status, 'Precondition failed: report should be Pending Approval before rejected action');

        // [GIVEN] Commit to save the transaction.
        Commit();

        // [GIVEN] Select the latest version.
        SelectLatestVersion();

        // [WHEN] The RejectedExpenseReport action is called via the API.
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(ExpenseReportHeader.SystemId), Page::"Expense Reports API", ExpenseReportsServiceNameTok, ActionRejectedTok);
        JSONBody := LibraryGraphMgt.AddPropertytoJSON('', 'approverExpenseUserNo', ApproverUser."No.");
        JSONBody := LibraryGraphMgt.AddPropertytoJSON(JSONBody, 'rejectReason', 'Test rejection reason');
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, JSONBody, ResponseText, 200);

        // [THEN] The expense report status is updated to Rejected.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        Assert.AreEqual(ExpenseReportHeader.Status::Rejected, ExpenseReportHeader.Status, 'Expense report status should be Rejected');
    end;

    [Test]
    procedure RejectAndReopenExpenseReportActionChangesStatusToOpen()
    var
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseUser: Record "Expense User";
        ApproverUser: Record "Expense User";
        ExpenseApprovalSetup: Record "Expense Approval Setup";
        ResponseText: Text;
        TargetURL: Text;
        JSONBody: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that the RejectAndReopenExpenseReport action changes report status to Open.
        Initialize();

        // [GIVEN] Create an Expense Report with a Line for an Expense User.
        CreateExpenseReportWithLineForUser(ExpenseReportHeader, ExpenseReportLine, ExpenseUser);

        // [GIVEN] Create an approver and configure the approval setup.
        GetOrCreateTestApprover(ApproverUser);
        LibraryExpense.CreateExpenseApprovalSetup(ExpenseApprovalSetup, ExpenseUser."No.", ApproverUser."No.");

        // [GIVEN] Release the report and mark it Pending Approval.
        ExpenseReportHeader.PerformManualRelease();
        ExpenseReportHeader.PerformManualPendingApproval(ExpenseUser."No.");

        // [GIVEN] Get the Expense Report.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");

        // [THEN] The expense report status is Pending Approval before the action.
        Assert.AreEqual(ExpenseReportHeader.Status::"Pending Approval", ExpenseReportHeader.Status, 'Precondition failed: report should be Pending Approval before reject and reopen action');

        // [GIVEN] Commit to save the transaction.
        Commit();

        // [GIVEN] Select the latest version.
        SelectLatestVersion();

        // [WHEN] The RejectAndReopenExpenseReport action is called via the API.
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(ExpenseReportHeader.SystemId), Page::"Expense Reports API", ExpenseReportsServiceNameTok, ActionRejectAndReopenTok);
        JSONBody := LibraryGraphMgt.AddPropertytoJSON('', 'approverExpenseUserNo', ApproverUser."No.");
        JSONBody := LibraryGraphMgt.AddPropertytoJSON(JSONBody, 'rejectReason', 'Test rejection reason');
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, JSONBody, ResponseText, 200);

        // [THEN] The expense report status is updated to Open.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        Assert.AreEqual(ExpenseReportHeader.Status::Open, ExpenseReportHeader.Status, 'Expense report status should be Open');
    end;

    [Test]
    procedure AddExpenseToReportActionCreatesReportLine()
    var
        Expense: Record Expense;
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseUser: Record "Expense User";
        ExpenseCategory: Record "Expense Category";
        ExpenseSubcategory: Record "Expense Subcategory";
        ResponseText: Text;
        TargetURL: Text;
        JSONBody: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that the AddExpenseToReport action adds an expense as a report line.
        Initialize();

        // [GIVEN] Create an Expense and an open Expense Report.
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        LibraryExpense.CreateExpenseSubCategory(ExpenseSubcategory, ExpenseCategory.Code, true);
        LibraryExpense.CreateExpense(Expense, ExpenseUser."No.", ExpenseCategory.Code, ExpenseSubcategory.Code, '', true, '', LibraryRandom.RandInt(100));
        Expense.PerformManualRelease();
        LibraryExpense.CreateExpenseReport(ExpenseReportHeader, ExpenseUser."No.", '', '');
        Expense.Get(Expense."No.");

        // [THEN] The expense status is Released.
        Assert.AreEqual(Expense.Status::Released, Expense.Status, 'Precondition failed: expense should be Released before add to report action');

        // [GIVEN] Get the open Expense Report.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");

        // [THEN] The expense report status is Open.
        Assert.AreEqual(ExpenseReportHeader.Status::Open, ExpenseReportHeader.Status, 'Precondition failed: report should be Open before add to report action');

        // [GIVEN] Commit to save the transaction.
        Commit();

        // [GIVEN] Select the latest version.
        SelectLatestVersion();

        // [WHEN] The AddExpenseToReport action is called via the API.
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(ExpenseReportHeader.SystemId), Page::"Expense Reports API", ExpenseReportsServiceNameTok, ActionAddExpenseToReportTok);
        JSONBody := LibraryGraphMgt.AddPropertytoJSON('', 'expenseId', LibraryGraphMgt.StripBrackets(Format(Expense.SystemId)));
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, JSONBody, ResponseText, 200);

        // [THEN] A report line is created for the expense.
        ExpenseReportLine.SetRange("Document No.", ExpenseReportHeader."No.");
        Assert.RecordIsNotEmpty(ExpenseReportLine);
    end;

    [Test]
    procedure MoveExpenseReportLineActionMovesLineToTargetReport()
    var
        ExpenseReportHeader: Record "Expense Report Header";
        TargetExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseUser: Record "Expense User";
        ResponseText: Text;
        TargetURL: Text;
        JSONBody: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that the MoveExpenseReportLine action moves a line to a target report.
        Initialize();

        // [GIVEN] Create two Expense Reports, with a line on the first.
        CreateExpenseReportWithLineForUser(ExpenseReportHeader, ExpenseReportLine, ExpenseUser);
        LibraryExpense.CreateExpenseReport(TargetExpenseReportHeader, ExpenseUser."No.", '', '');

        // [GIVEN] Commit to save the transaction.
        Commit();

        // [GIVEN] Select the latest version.
        SelectLatestVersion();

        // [WHEN] The MoveExpenseReportLine action is called via the API.
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(ExpenseReportLine.SystemId), Page::"Expense Report Lines API", ExpenseReportLinesServiceNameTok, ActionMoveExpenseReportLineTok);
        JSONBody := LibraryGraphMgt.AddPropertytoJSON('', 'targetExpenseReportId', LibraryGraphMgt.StripBrackets(Format(TargetExpenseReportHeader.SystemId)));
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, JSONBody, ResponseText, 200);

        // [THEN] The line now belongs to the target report.
        ExpenseReportLine.SetRange("Document No.", TargetExpenseReportHeader."No.");
        Assert.RecordIsNotEmpty(ExpenseReportLine);
    end;

    [Test]
    procedure ValidateExpenseReportRuleActionSucceeds()
    var
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        ResponseText: Text;
        TargetURL: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that the ValidateExpenseReportRule action can be invoked via the API.
        Initialize();

        // [GIVEN] Create an Expense Report with a Line.
        CreateExpenseReportHeaderWithLine(ExpenseReportHeader, ExpenseReportLine);

        // [GIVEN] Commit to save the transaction.
        Commit();

        // [GIVEN] Select the latest version.
        SelectLatestVersion();

        // [WHEN] The ValidateExpenseReportRule action is called via the API.
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(ExpenseReportLine.SystemId), Page::"Expense Report Lines API", ExpenseReportLinesServiceNameTok, ActionValidateExpenseReportRuleTok);
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, '', ResponseText, 200);

        // [THEN] The action completes without error.
        Assert.IsTrue(ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No."), 'Expense report line should still exist after validation');
    end;

    [Test]
    procedure ApplyExpenseReportRuleActionSucceeds()
    var
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        ResponseText: Text;
        TargetURL: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that the ApplyExpenseReportRule action can be invoked via the API.
        Initialize();

        // [GIVEN] Create an Expense Report with a Line.
        CreateExpenseReportHeaderWithLine(ExpenseReportHeader, ExpenseReportLine);

        // [GIVEN] Commit to save the transaction.
        Commit();

        // [GIVEN] Select the latest version.
        SelectLatestVersion();

        // [WHEN] The ApplyExpenseReportRule action is called via the API.
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(ExpenseReportLine.SystemId), Page::"Expense Report Lines API", ExpenseReportLinesServiceNameTok, ActionApplyExpenseReportRuleTok);
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, '', ResponseText, 200);

        // [THEN] The action completes without error.
        Assert.IsTrue(ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No."), 'Expense report line should still exist after applying rule');
    end;

    [Test]
    procedure LogAIConsumptionV2ActionRejectsInvalidRequest()
    var
        ExpenseUser: Record "Expense User";
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ConsumptionSourceSystemId: Guid;
        ResponseText: Text;
        TargetURL: Text;
        JSONBody: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 637260] Verify that the LogAIConsumptionV2 action is exposed via the API and rejects an invalid consumption request before any quota is logged.
        Initialize();

        // [GIVEN] Create Expense User.
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        ConsumptionSourceSystemId := CreateGuid();

        // [GIVEN] Commit to save the transaction.
        Commit();

        // [GIVEN] Select the latest version.
        SelectLatestVersion();

        // [WHEN] The LogAIConsumptionV2 action is called via the API with a consumption request that is not valid JSON.
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(ExpenseUser.SystemId), Page::"Expense User Cons. API", UserConsumptionsServiceNameTok, ActionLogAIConsumptionV2Tok);
        JSONBody := LibraryGraphMgt.AddPropertytoJSON('', 'aiConsumptionRequest', 'not a valid consumption request');
        JSONBody := LibraryGraphMgt.AddPropertytoJSON(JSONBody, 'agentConversationSessionId', LibraryGraphMgt.StripBrackets(Format(CreateGuid())));
        JSONBody := LibraryGraphMgt.AddPropertytoJSON(JSONBody, 'agentTurnInteractionId', LibraryGraphMgt.StripBrackets(Format(CreateGuid())));
        JSONBody := LibraryGraphMgt.AddPropertytoJSON(JSONBody, 'actionsSummary', 'Test action summary');
        JSONBody := LibraryGraphMgt.AddPropertytoJSON(JSONBody, 'expenseUserEntraId', LibraryGraphMgt.StripBrackets(Format(CreateGuid())));
        JSONBody := LibraryGraphMgt.AddPropertytoJSON(JSONBody, 'consumptionSourceType', '1');
        JSONBody := LibraryGraphMgt.AddPropertytoJSON(JSONBody, 'consumptionSourceSystemId', LibraryGraphMgt.StripBrackets(Format(ConsumptionSourceSystemId)));
        JSONBody := LibraryGraphMgt.AddPropertytoJSON(JSONBody, 'consumptionSourceOperationName', 'TestOp');
        asserterror LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, JSONBody, ResponseText, 400);

        // [THEN] The request is rejected with a validation error.
        Assert.ExpectedError('Response code is 400 (BadRequest)');
        Assert.ExpectedError(InvalidConsumptionRequestErr);

        // [THEN] No consumption is recorded for the source.
        ExpenseAgentEnvConsumption.SetRange("Consumption Source System ID", ConsumptionSourceSystemId);
        Assert.RecordIsEmpty(ExpenseAgentEnvConsumption);
    end;

    local procedure GetOrCreateTestApprover(var ApproverUser: Record "Expense User")
    begin
        if ApproverUser.Get(TestApproverNo) then
            exit;

        // API tests commit their fixtures, so reuse one licensed approver across the suite.
        LibraryExpense.CreateExpenseUserWithApprovalIdentity(ApproverUser, true);
        TestApproverNo := ApproverUser."No.";
    end;

    local procedure CreateApprover(var ExpenseUser: Record "Expense User")
    begin
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        ExpenseUser."Can Approve" := true;
        ExpenseUser.Modify();
    end;

    local procedure CreateReportForApprover(var ExpenseReportHeader: Record "Expense Report Header"; SubmitterNo: Code[20]; ApproverNo: Code[20]; ReportStatus: Enum "Expense Report Status")
    begin
        Clear(ExpenseReportHeader);
        LibraryExpense.CreateExpenseReport(ExpenseReportHeader, SubmitterNo, '', '');
        ExpenseReportHeader.Status := ReportStatus;
        ExpenseReportHeader."Approver Expense User No." := ApproverNo;
        ExpenseReportHeader.Modify();
    end;

    local procedure VerifyApproverViewReports(Approver: Record "Expense User"; ExpectedReportIds: List of [Guid])
    var
        Response: JsonObject;
        ReportsToken: JsonToken;
        ReportToken: JsonToken;
        IdToken: JsonToken;
        ReportId: Guid;
        ResponseText: Text;
        TargetURL: Text;
    begin
        SelectLatestVersion();
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(Approver.SystemId), Page::"Expense Users API", ExpenseUsersServiceNameTok, ApproverViewNavigationTok);
        TargetURL := LibraryGraphMgt.AppendPathToTargetURL(TargetURL, '/' + ExpenseReportsServiceNameTok);
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);

        Assert.IsTrue(Response.ReadFrom(ResponseText), 'The approver view response must be valid JSON.');
        Assert.IsTrue(Response.Get('value', ReportsToken), 'The approver view response must contain a collection.');
        Assert.AreEqual(ExpectedReportIds.Count(), ReportsToken.AsArray().Count(), 'The approver view must return exactly the pending reports assigned to the approver.');
        foreach ReportToken in ReportsToken.AsArray() do begin
            Assert.IsTrue(ReportToken.AsObject().Get('id', IdToken), 'Each report must expose its id.');
            Evaluate(ReportId, IdToken.AsValue().AsText());
            Assert.IsTrue(ExpectedReportIds.Contains(ReportId), 'The approver view must not return a report assigned to another approver or not pending.');
        end;
    end;

    local procedure AssertBooleanProperty(ParentObject: JsonObject; PropertyName: Text)
    var
        PropertyToken: JsonToken;
    begin
        Assert.IsTrue(ParentObject.Get(PropertyName, PropertyToken), StrSubstNo(MissingPropertyErr, PropertyName));
        AssertBooleanToken(PropertyToken, PropertyName);
    end;

    local procedure AssertBooleanToken(PropertyToken: JsonToken; PropertyName: Text)
    begin
        Assert.IsTrue(IsJsonBoolean(PropertyToken), StrSubstNo(NotBooleanErr, PropertyName));
    end;

    local procedure IsJsonBoolean(PropertyToken: JsonToken): Boolean
    var
        SerializedValue: Text;
    begin
        PropertyToken.WriteTo(SerializedValue);
        exit(SerializedValue in ['true', 'false']);
    end;

    local procedure IsJsonString(PropertyToken: JsonToken): Boolean
    var
        SerializedValue: Text;
    begin
        PropertyToken.WriteTo(SerializedValue);
        exit(PropertyToken.IsValue() and (CopyStr(SerializedValue, 1, 1) = '"'));
    end;

    local procedure GetArrayItem(Items: JsonArray; Index: Integer): JsonObject
    var
        ItemToken: JsonToken;
    begin
        Items.Get(Index, ItemToken);
        exit(ItemToken.AsObject());
    end;

    local procedure VerifyTextProperty(ParentObject: JsonObject; PropertyName: Text; ExpectedValue: Text)
    var
        PropertyToken: JsonToken;
    begin
        Assert.IsTrue(ParentObject.Get(PropertyName, PropertyToken), StrSubstNo(MissingPropertyErr, PropertyName));
        Assert.AreEqual(ExpectedValue, PropertyToken.AsValue().AsText(), StrSubstNo(UnexpectedValueErr, PropertyName));
    end;

    local procedure VerifyDecimalProperty(ParentObject: JsonObject; PropertyName: Text; ExpectedValue: Decimal)
    var
        PropertyToken: JsonToken;
    begin
        Assert.IsTrue(ParentObject.Get(PropertyName, PropertyToken), StrSubstNo(MissingPropertyErr, PropertyName));
        Assert.AreEqual(ExpectedValue, PropertyToken.AsValue().AsDecimal(), StrSubstNo(UnexpectedValueErr, PropertyName));
    end;

    local procedure VerifyUserExpenses(ExpenseUser: Record "Expense User"; ExpectedExpenseId: Guid)
    var
        NavigationResponse: JsonObject;
        ExpandedResponse: JsonObject;
        ExpensesToken: JsonToken;
        ExpandedExpensesToken: JsonToken;
        ResponseText: Text;
        TargetURL: Text;
    begin
        SelectLatestVersion();
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(ExpenseUser.SystemId), Page::"Expense Users API", ExpenseUsersServiceNameTok, ExpensesServiceNameTok);
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);
        Assert.IsTrue(NavigationResponse.ReadFrom(ResponseText), 'The user expenses response must be valid JSON.');
        Assert.IsTrue(NavigationResponse.Get('value', ExpensesToken), 'The user expenses response must contain a collection.');
        AssertSingleExpenseId(ExpensesToken.AsArray(), ExpectedExpenseId);

        TargetURL := LibraryGraphMgt.CreateTargetURL(Format(ExpenseUser.SystemId), Page::"Expense Users API", ExpenseUsersServiceNameTok);
        TargetURL := LibraryGraphMgt.AppendQueryParameterToTargetURL(TargetURL, '$expand=expenses');
        Clear(ResponseText);
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);
        Assert.IsTrue(ExpandedResponse.ReadFrom(ResponseText), 'The expanded user response must be valid JSON.');
        Assert.IsTrue(ExpandedResponse.Get('expenses', ExpandedExpensesToken), 'The expanded user response must contain expenses.');
        AssertSingleExpenseId(ExpandedExpensesToken.AsArray(), ExpectedExpenseId);
    end;

    local procedure AssertSingleExpenseId(Expenses: JsonArray; ExpectedExpenseId: Guid)
    var
        ExpenseObject: JsonObject;
        IdToken: JsonToken;
        ActualExpenseId: Guid;
    begin
        Assert.AreEqual(1, Expenses.Count(), 'The user must see exactly their own expense.');
        ExpenseObject := GetArrayItem(Expenses, 0);
        Assert.IsTrue(ExpenseObject.Get('id', IdToken), 'The expense must expose its id.');
        Evaluate(ActualExpenseId, IdToken.AsValue().AsText());
        Assert.AreEqual(ExpectedExpenseId, ActualExpenseId, 'The user must see their own expense.');
    end;

    local procedure CreateExpenseReportHeaderWithLine(var ExpenseReportHeader: Record "Expense Report Header"; var ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseUser: Record "Expense User";
    begin
        CreateExpenseReportWithLineForUser(ExpenseReportHeader, ExpenseReportLine, ExpenseUser);
    end;

    local procedure CreateExpenseReportWithLineForUser(var ExpenseReportHeader: Record "Expense Report Header"; var ExpenseReportLine: Record "Expense Report Line"; var ExpenseUser: Record "Expense User")
    var
        ExpenseCategory: Record "Expense Category";
        ExpensePaymentMethod: Record "Expense Payment Method";
    begin
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        LibraryExpense.FindExpensePaymentMethod(ExpensePaymentMethod, ExpensePaymentMethod."Reimbursement Type"::"Employee Paid");
        LibraryExpense.CreateExpenseReport(ExpenseReportHeader, ExpenseUser."No.", '', '');
        LibraryExpense.CreateExpenseReportLine(ExpenseReportLine, ExpenseReportHeader, ExpenseUser."No.", ExpenseCategory.Code, ExpensePaymentMethod.Code, true, '', LibraryRandom.RandInt(100));
    end;

    local procedure Initialize()
    var
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Expense API Pages Test");
        if IsInitialized then begin
            RestoreMerchantNameMandatorySetup();
            exit;
        end;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Expense API Pages Test");
        LibraryExpense.CleanUpBeforeTesting();
        LibraryERMCountryData.CreateVATData();
        LibraryERMCountryData.UpdateGeneralPostingSetup();
        LibraryERMCountryData.CreateGeneralPostingSetupData();
        LibraryERMCountryData.UpdateSalesReceivablesSetup();
        LibraryERMCountryData.UpdatePurchasesPayablesSetup();
        LibraryERMCountryData.UpdateVATPostingSetup();
        LibraryERMCountryData.UpdateJournalTemplMandatory(false);
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        LibraryExpense.InitializeExpenseSourceCode();
        LibraryExpense.UpdateEnableApprovalWorkflowInAgentSetup(false);
        SaveMerchantNameMandatorySetup();
        IsInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Expense API Pages Test");
    end;

    local procedure SaveMerchantNameMandatorySetup()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        ExpenseAgentSetup.Get();
        InitialMerchantNameMandatory := ExpenseAgentSetup."Merchant Name Mandatory";
    end;

    // Tests commit their data, so a failed test must not leave the shared setup changed for later tests.
    local procedure RestoreMerchantNameMandatorySetup()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        ExpenseAgentSetup.Get();
        if ExpenseAgentSetup."Merchant Name Mandatory" = InitialMerchantNameMandatory then
            exit;

        ExpenseAgentSetup.Validate("Merchant Name Mandatory", InitialMerchantNameMandatory);
        ExpenseAgentSetup.Modify(true);
        Commit();
    end;

    local procedure CreateSimpleExpense(var Expense: Record Expense)
    var
        ExpenseCategory: Record "Expense Category";
        ExpenseSubcategory: Record "Expense Subcategory";
        ExpenseUser: Record "Expense User";
    begin
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        LibraryExpense.CreateExpenseSubCategory(ExpenseSubcategory, ExpenseCategory.Code, true);
        LibraryExpense.CreateExpense(Expense, ExpenseUser."No.", ExpenseCategory.Code, ExpenseSubcategory.Code, '', true, '', LibraryRandom.RandInt(100));
    end;

    local procedure CreateExpenseForUser(var Expense: Record Expense; var ExpenseUser: Record "Expense User")
    var
        ExpenseCategory: Record "Expense Category";
        ExpenseSubcategory: Record "Expense Subcategory";
    begin
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        LibraryExpense.CreateExpenseSubCategory(ExpenseSubcategory, ExpenseCategory.Code, true);
        LibraryExpense.CreateExpense(Expense, ExpenseUser."No.", ExpenseCategory.Code, ExpenseSubcategory.Code, '', true, '', LibraryRandom.RandInt(100));
    end;

    local procedure CreateExpenseRuleViolation(var ExpenseRuleViolation: Record "Expense Rule Violation"; var Expense: Record Expense)
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        OriginalMerchantNameMandatory: Boolean;
    begin
        ExpenseAgentSetup.Get();
        OriginalMerchantNameMandatory := ExpenseAgentSetup."Merchant Name Mandatory";
        ExpenseAgentSetup.Validate("Merchant Name Mandatory", true);
        ExpenseAgentSetup.Modify(true);

        Expense.Validate("Merchant Name", '');
        Expense.Modify(true);
        Expense.ApplyRule();

        ExpenseAgentSetup.Validate("Merchant Name Mandatory", OriginalMerchantNameMandatory);
        ExpenseAgentSetup.Modify(true);

        ExpenseRuleViolation.SetRange("Expense No.", Expense."No.");
        ExpenseRuleViolation.FindFirst();
    end;

    local procedure RunMerchantScenarioWithTemporarySetup(var Expense: Record Expense; MerchantNameMandatory: Boolean)
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        OriginalMerchantNameMandatory: Boolean;
        ScenarioSucceeded: Boolean;
        ScenarioError: Text;
    begin
        ExpenseAgentSetup.Get();
        OriginalMerchantNameMandatory := ExpenseAgentSetup."Merchant Name Mandatory";
        ExpenseAgentSetup.Validate("Merchant Name Mandatory", MerchantNameMandatory);
        ExpenseAgentSetup.Modify(true);
        Commit();

        ClearLastError();
        ScenarioSucceeded := Codeunit.Run(Codeunit::"Expense API Merchant Scenario", Expense);
        if not ScenarioSucceeded then
            ScenarioError := GetLastErrorText();

        ExpenseAgentSetup.Get();
        ExpenseAgentSetup.Validate("Merchant Name Mandatory", OriginalMerchantNameMandatory);
        ExpenseAgentSetup.Modify(true);
        Commit();

        if not ScenarioSucceeded then
            Error(MerchantScenarioFailedErr, ScenarioError);
    end;

    local procedure InvokeValidateExpenseRuleViaApi(Expense: Record Expense)
    var
        ResponseText: Text;
        TargetURL: Text;
    begin
        Commit();
        SelectLatestVersion();
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(Expense.SystemId), Page::"Expenses API", ExpensesServiceNameTok, ActionValidateExpenseRuleTok);
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, '', ResponseText, 200);
    end;

    local procedure GetItemizationMismatchViolation(ExpenseNo: Code[20]): Text
    var
        Expense: Record Expense;
        ExpenseItemization: Record "Expense Itemization";
        ItemizationTotal: Decimal;
    begin
        // Read the stored values, because itemizations update the stored expense after the test record was created.
        Expense.Get(ExpenseNo);
        ExpenseItemization.SetRange("Expense No.", ExpenseNo);
        ExpenseItemization.CalcSums(Amount);
        ItemizationTotal := ExpenseItemization.Amount;
        exit(StrSubstNo(ItemizationTotalMismatchErr, ItemizationTotal, Expense.Amount));
    end;

    local procedure ExpandedRuleViolationsContain(Expense: Record Expense; ExpectedDescription: Text): Boolean
    var
        Response: JsonObject;
        ViolationsToken: JsonToken;
        ViolationToken: JsonToken;
        DescriptionToken: JsonToken;
        ResponseText: Text;
        TargetURL: Text;
    begin
        SelectLatestVersion();
        TargetURL := LibraryGraphMgt.CreateTargetURL(Format(Expense.SystemId), Page::"Expenses API", ExpensesServiceNameTok);
        TargetURL := LibraryGraphMgt.AppendQueryParameterToTargetURL(TargetURL, '$expand=expenseRuleViolations');
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);

        Assert.IsTrue(Response.ReadFrom(ResponseText), 'The expense response must be valid JSON.');
        Assert.IsTrue(Response.Get('expenseRuleViolations', ViolationsToken), 'The expense response must contain expanded rule violations.');
        foreach ViolationToken in ViolationsToken.AsArray() do
            if ViolationToken.AsObject().Get('description', DescriptionToken) then
                if DescriptionToken.AsValue().AsText() = ExpectedDescription then
                    exit(true);
        exit(false);
    end;

    local procedure CreateExpenseWithItemizeRule(var Expense: Record Expense; var ExpenseSubcategory: Record "Expense Subcategory")
    var
        ExpenseCategory: Record "Expense Category";
        ExpenseRuleHeader: Record "Expense Rule Header";
        ExpenseRuleCondition: Record "Expense Rule Condition";
        ExpenseUser: Record "Expense User";
    begin
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", "Expense Detail Needed"::Itemize);
        LibraryExpense.CreateExpenseSubCategory(ExpenseSubcategory, ExpenseCategory.Code, true);
        LibraryExpense.CreateExpenseRuleWithCondition(
            ExpenseRuleHeader, ExpenseRuleCondition, ExpenseCategory.Code, '', WorkDate(),
            ExpenseRuleHeader."Justification Required"::" ", '', '',
            ExpenseRuleCondition."Condition Type"::"Max Amount", LibraryRandom.RandInt(100));
        LibraryExpense.CreateExpense(Expense, ExpenseUser."No.", ExpenseCategory.Code, ExpenseSubcategory.Code, '', true, '', LibraryRandom.RandInt(100));
    end;

    local procedure CreateAndPostExpenseReport(var PostedExpenseReportHeader: Record "Posted Expense Report Header"; var PostedExpenseReportLine: Record "Posted Expense Report Line"; var PostedExpRepLineItem: Record "Posted Exp. Rep. Line Item"; var PostedDocumentAttachment: Record "Document Attachment"; AttachToLineBeforePosting: Boolean)
    var
        Employee: Record Employee;
        EmployeePostingGroup: Record "Employee Posting Group";
        ExpenseCategory: Record "Expense Category";
        ExpenseSubcategory: Record "Expense Subcategory";
        ExpensePostingGroup: Record "Expense Posting Group";
        ExpensePaymentMethod: Record "Expense Payment Method";
        ExpenseUser: Record "Expense User";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseReportLineItem: Record "Expense Report Line Item";
        DocumentAttachment: Record "Document Attachment";
        ExpensePostMgt: Codeunit "Expense Report-Post";
        LibraryHumanResource: Codeunit "Library - Human Resource";
        RecRef: RecordRef;
    begin
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        LibraryExpense.CreateExpenseSubCategory(ExpenseSubcategory, ExpenseCategory.Code, true);

        ExpensePostingGroup.Get(ExpenseCategory."Posting Group");
        ExpensePostingGroup.Validate("Refundable Debit Account", LibraryERM.CreateGLAccountNo());
        ExpensePostingGroup.Modify(true);

        Employee.Get(ExpenseUser."Employee No.");
        LibraryHumanResource.CreateEmployeePostingGroup(EmployeePostingGroup);
        LibraryExpense.UpdateExpenseAccountInEmployeePostingGroup(EmployeePostingGroup.Code);
        Employee.Validate("Employee Posting Group", EmployeePostingGroup.Code);
        Employee.Modify(true);

        LibraryExpense.FindExpensePaymentMethod(ExpensePaymentMethod, ExpensePaymentMethod."Reimbursement Type"::"Employee Paid");
        LibraryExpense.CreateExpenseReport(ExpenseReportHeader, ExpenseUser."No.", '', '');
        LibraryExpense.CreateExpenseReportLine(ExpenseReportLine, ExpenseReportHeader, ExpenseUser."No.", ExpenseCategory.Code, ExpensePaymentMethod.Code, true, '', LibraryRandom.RandInt(100));

        // Posting requires the financial itemization total to match the expense report line amount.
        LibraryExpense.CreateExpenseReportLineItemization(
            ExpenseReportLineItem, ExpenseReportLine, ExpenseCategory.Code, ExpenseSubcategory.Code, WorkDate(), ExpenseReportLine.Amount, 1);

        if AttachToLineBeforePosting then begin
            RecRef.GetTable(ExpenseReportLine);
            CreateDocumentAttachment(DocumentAttachment, RecRef, 'attachment.txt');
        end;

        ExpenseReportHeader.PerformManualRelease();
        ExpensePostMgt.PostExpenseReport(ExpenseReportHeader);

        PostedExpenseReportHeader.SetRange("Expense User No.", ExpenseUser."No.");
        PostedExpenseReportHeader.FindFirst();
        PostedExpenseReportLine.SetRange("Document No.", PostedExpenseReportHeader."No.");
        PostedExpenseReportLine.FindFirst();
        PostedExpRepLineItem.SetRange("Expense Report No.", PostedExpenseReportHeader."No.");
        PostedExpRepLineItem.FindFirst();

        if AttachToLineBeforePosting then begin
            PostedDocumentAttachment.SetRange("Table ID", Database::"Posted Expense Report Line");
            PostedDocumentAttachment.SetRange("No.", PostedExpenseReportLine."Document No.");
            PostedDocumentAttachment.SetRange("Line No.", PostedExpenseReportLine."Line No.");
            PostedDocumentAttachment.FindFirst();
        end;
    end;

    local procedure CreateDocumentAttachment(var DocumentAttachment: Record "Document Attachment"; RecRef: RecordRef; FileName: Text)
    var
        TempBlob: Codeunit "Temp Blob";
        OutStr: OutStream;
    begin
        TempBlob.CreateOutStream(OutStr);
        OutStr.WriteText('Test attachment content');
        DocumentAttachment.Init();
        DocumentAttachment.SaveAttachment(RecRef, FileName, TempBlob);
    end;

    [ConfirmHandler]
    procedure ConfirmHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;
}
