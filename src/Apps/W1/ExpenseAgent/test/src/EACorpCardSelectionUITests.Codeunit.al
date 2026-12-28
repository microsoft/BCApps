// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;
using Microsoft.Foundation.NoSeries;
using Microsoft.HumanResources.Employee;
using Microsoft.TestLibraries.Foundation.NoSeries;
using System.TestLibraries.Utilities;

// [FEATURE] [Expense Agent] [Corporate Card] [UI]
codeunit 148365 EACorpCardSelectionUITests
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    RequiredTestIsolation = Codeunit;

    var
        Assert: Codeunit Assert;
        CorpCardTestLib: Codeunit EACorpCardTestLib;
        LibraryVariableStorage: Codeunit "Library - Variable Storage";

    [Test]
    procedure AutoCreateDraftIsVisibleOnlyInManualLinkMode()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseAgentSetupPage: TestPage "Expense Agent Setup";
    begin
        // [SCENARIO] Changing create mode refreshes draft fallback visibility without clearing its value.
        Initialize();
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."Corp Card Create Mode" := ExpenseAgentSetup."Corp Card Create Mode"::AutoDraft;
        ExpenseAgentSetup.Modify(true);

        ExpenseAgentSetupPage.OpenEdit();
        Assert.IsFalse(ExpenseAgentSetupPage."Corp Card Auto Create Draft".Visible(), 'Auto Draft mode must hide the draft fallback setting.');

        ExpenseAgentSetupPage."Corp Card Create Mode".SetValue(ExpenseAgentSetup."Corp Card Create Mode"::ManualLink);
        Assert.IsTrue(ExpenseAgentSetupPage."Corp Card Auto Create Draft".Visible(), 'Manual Link mode must show the draft fallback setting.');
        ExpenseAgentSetupPage."Corp Card Auto Create Draft".SetValue(true);

        ExpenseAgentSetupPage."Corp Card Create Mode".SetValue(ExpenseAgentSetup."Corp Card Create Mode"::AutoDraft);
        Assert.IsFalse(ExpenseAgentSetupPage."Corp Card Auto Create Draft".Visible(), 'Switching to Auto Draft must hide the draft fallback setting.');

        ExpenseAgentSetupPage."Corp Card Create Mode".SetValue(ExpenseAgentSetup."Corp Card Create Mode"::ManualLink);
        Assert.IsTrue(ExpenseAgentSetupPage."Corp Card Auto Create Draft".Visible(), 'Switching back to Manual Link must show the draft fallback setting.');
        ExpenseAgentSetupPage."Corp Card Auto Create Draft".AssertEquals(true);
        ExpenseAgentSetupPage.Close();

        ExpenseAgentSetupPage.OpenEdit();
        Assert.IsTrue(ExpenseAgentSetupPage."Corp Card Auto Create Draft".Visible(), 'Opening setup in Manual Link mode must show the draft fallback setting.');
        ExpenseAgentSetupPage.Close();
    end;

    [Test]
    procedure SampleActionIsAvailableForEnabledCsvProvider()
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardProviders: TestPage "EA Corp Card Providers";
        ExpenseAgentSetup: TestPage "Expense Agent Setup";
    begin
        // [SCENARIO] Sample creation is available for an enabled CSV provider.
        // [GIVEN] An enabled CSV corporate card provider.
        Initialize();

        // [WHEN] The CSV provider is shown.
        CorpCardProviders.OpenEdit();
        CorpCardProvider.Get('CORPCARDCSV');
        CorpCardProviders.GoToRecord(CorpCardProvider);

        // [THEN] Sample creation is visible and enabled.
        Assert.IsTrue(CorpCardProviders.CreateSampleScenario.Visible(), 'The CSV provider must expose sample creation.');
        Assert.IsTrue(CorpCardProviders.CreateSampleScenario.Enabled(), 'The enabled CSV provider must allow sample creation.');
        CorpCardProviders.Close();
        ExpenseAgentSetup.OpenView();
        Assert.IsTrue(ExpenseAgentSetup."Create Corp Card CSV Sample Scenario".Visible(), 'Evaluation companies must expose the sample action on setup.');
        ExpenseAgentSetup.Close();
    end;

    [Test]
    procedure SampleActionsAreHiddenInNonEvaluationCompany()
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardProviders: TestPage "EA Corp Card Providers";
        ExpenseAgentSetup: TestPage "Expense Agent Setup";
    begin
        // [SCENARIO] Non-evaluation companies cannot see sample creation on either entry page.
        Initialize();
        CorpCardTestLib.SetEvaluationCompany(false);
        CorpCardProvider.Get('CORPCARDCSV');
        CorpCardProviders.OpenView();
        CorpCardProviders.GoToRecord(CorpCardProvider);

        Assert.IsFalse(CorpCardProviders.CreateSampleScenario.Visible(), 'Sample creation must be hidden for non-evaluation companies, including in sandboxes.');
        CorpCardProviders.Close();
        ExpenseAgentSetup.OpenView();
        Assert.IsFalse(ExpenseAgentSetup."Create Corp Card CSV Sample Scenario".Visible(), 'The setup sample action must be hidden for non-evaluation companies.');
        ExpenseAgentSetup.Close();
    end;

    [Test]
    procedure SampleActionIsAvailableForEnabledXmlProvider()
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardProviders: TestPage "EA Corp Card Providers";
    begin
        // [SCENARIO] Sample creation is available for an enabled XML provider.
        // [GIVEN] An enabled XML corporate card provider.
        Initialize();

        // [WHEN] The XML provider is shown.
        CorpCardProviders.OpenEdit();
        CorpCardProvider.Get('CORPCARDXML');
        CorpCardProviders.GoToRecord(CorpCardProvider);

        // [THEN] Sample creation is visible and enabled.
        Assert.IsTrue(CorpCardProviders.CreateSampleScenario.Visible(), 'The XML provider must expose sample creation.');
        Assert.IsTrue(CorpCardProviders.CreateSampleScenario.Enabled(), 'The enabled XML provider must allow sample creation.');
        CorpCardProviders.Close();
    end;

    [Test]
    procedure DisablingProviderDisablesSampleAction()
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardProviders: TestPage "EA Corp Card Providers";
    begin
        // [SCENARIO] Disabling a provider disables sample creation.
        // [GIVEN] An enabled XML corporate card provider is shown.
        Initialize();
        CorpCardProviders.OpenEdit();
        CorpCardProvider.Get('CORPCARDXML');
        CorpCardProviders.GoToRecord(CorpCardProvider);

        // [WHEN] The XML provider is disabled.
        CorpCardProviders.Enabled.SetValue(false);

        // [THEN] Sample creation is disabled.
        Assert.IsFalse(CorpCardProviders.CreateSampleScenario.Enabled(), 'A disabled provider must not allow sample creation.');
        CorpCardProviders.Close();
    end;

    [Test]
    procedure OpenManualExpenseAllowsCorporateCardSelection()
    var
        CorpCard: Record "EA Corp Card";
        ManualExpense: Record Expense;
        LibraryExpense: Codeunit "Library - Expense";
        ExpenseCard: TestPage Expense;
    begin
        // [SCENARIO] An open manual credit-card expense allows and requires corporate card selection.
        Initialize();

        // [GIVEN] An open manual expense is paid by credit card.
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(ManualExpense, CorpCard);

        // [WHEN] The expense is shown.
        ExpenseCard.OpenEdit();
        ExpenseCard.GoToRecord(ManualExpense);

        // [THEN] Card selection is visible, editable, and mandatory.
        Assert.IsTrue(ExpenseCard.CorporateCard.Visible(), 'The corporate card must be shown for a credit-card expense.');
        Assert.IsTrue(ExpenseCard.CorporateCard.Editable(), 'An open manual expense must allow card selection.');
        Assert.IsTrue(ExpenseCard.CorporateCard.ShowMandatory(), 'Credit-card expenses must indicate that a corporate card is required.');
        ExpenseCard.Close();
    end;

    [Test]
    procedure ReleasedExpenseDisablesCorporateCardSelection()
    var
        CorpCard: Record "EA Corp Card";
        ReleasedExpense: Record Expense;
        LibraryExpense: Codeunit "Library - Expense";
        ExpenseCard: TestPage Expense;
    begin
        // [SCENARIO] A released expense shows its corporate card without allowing selection changes.
        Initialize();

        // [GIVEN] A released expense has a selected corporate card.
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(ReleasedExpense, CorpCard);
        ReleasedExpense.Status := ReleasedExpense.Status::Released;
        ReleasedExpense.Modify();

        // [WHEN] The expense is shown.
        ExpenseCard.OpenEdit();
        ExpenseCard.GoToRecord(ReleasedExpense);

        // [THEN] The selected card remains visible but cannot be changed.
        Assert.IsTrue(ExpenseCard.CorporateCard.Visible(), 'The selected card must remain visible after release.');
        Assert.IsFalse(ExpenseCard.CorporateCard.Editable(), 'A released expense must not allow card selection.');
        ExpenseCard.Close();
    end;

    [Test]
    procedure FeedLinkedExpenseDisablesCorporateCardSelection()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        LinkedExpense: Record Expense;
        LibraryExpense: Codeunit "Library - Expense";
        ExpenseCard: TestPage Expense;
    begin
        // [SCENARIO] A feed-linked expense cannot change its corporate card selection.
        Initialize();

        // [GIVEN] An expense is linked to a transaction for its selected card.
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(LinkedExpense, CorpCard);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        LinkedExpense."Credit Card Feed No." := CorpCardTrans."Entry No.";
        LinkedExpense.Modify();

        // [WHEN] The expense is shown.
        ExpenseCard.OpenEdit();
        ExpenseCard.GoToRecord(LinkedExpense);

        // [THEN] Card selection is disabled.
        Assert.IsFalse(ExpenseCard.CorporateCard.Editable(), 'A feed-linked expense must not allow card selection.');
        ExpenseCard.Close();
    end;

    [Test]
    procedure EmployeePaidExpenseDoesNotRequireCorporateCard()
    var
        CorpCard: Record "EA Corp Card";
        EmployeePaidExpense: Record Expense;
        LibraryExpense: Codeunit "Library - Expense";
        ExpenseCard: TestPage Expense;
    begin
        // [SCENARIO] An employee-paid expense shows the card selector without allowing or requiring selection.
        Initialize();

        // [GIVEN] An expense is paid by the employee rather than by corporate card.
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InitializeExpense(EmployeePaidExpense, CorpCard);
        EmployeePaidExpense."Reimbursement Type" := EmployeePaidExpense."Reimbursement Type"::"Employee Paid";
        EmployeePaidExpense.Insert(true);

        // [WHEN] The expense is shown.
        ExpenseCard.OpenEdit();
        ExpenseCard.GoToRecord(EmployeePaidExpense);

        // [THEN] The selector remains visible but is neither editable nor mandatory.
        Assert.IsTrue(ExpenseCard.CorporateCard.Visible(), 'The card selector must remain visible so it can be enabled after choosing CARD.');
        Assert.IsFalse(ExpenseCard.CorporateCard.Editable(), 'Employee-paid expenses must not allow corporate card selection.');
        Assert.IsFalse(ExpenseCard.CorporateCard.ShowMandatory(), 'Employee-paid expenses must not require a corporate card.');
        ExpenseCard.Close();
    end;

    [Test]
    procedure ManuallyCreatedExpenseAllowsCardSelectionAfterChoosingCardPayment()
    var
        CorpCard: Record "EA Corp Card";
        ExpenseCard: TestPage Expense;
    begin
        // [SCENARIO] Choosing card payment immediately enables corporate card selection on a new expense.
        Initialize();

        // [GIVEN] A newly opened expense uses an employee-paid category and cannot select a card.
        OpenNewEmployeePaidExpense(ExpenseCard, CorpCard);
        Assert.IsTrue(ExpenseCard.CorporateCard.Visible(), 'The card selector must be present on a newly created expense.');
        Assert.IsFalse(ExpenseCard.CorporateCard.Editable(), 'A non-credit-card payment method must not allow card selection.');
        Assert.IsFalse(ExpenseCard.CorporateCard.ShowMandatory(), 'A non-credit-card payment method must not require a corporate card.');

        // [WHEN] The payment method changes to CARD without reopening the expense.
        ExpenseCard."Payment Method Code".SetValue('CARD');

        // [THEN] Card selection is immediately visible, editable, and mandatory.
        Assert.IsTrue(ExpenseCard.CorporateCard.Visible(), 'Choosing CARD must not require reopening the expense to find the selector.');
        Assert.IsTrue(ExpenseCard.CorporateCard.Editable(), 'Choosing CARD must immediately enable card selection.');
        Assert.IsTrue(ExpenseCard.CorporateCard.ShowMandatory(), 'Choosing CARD must immediately indicate that a corporate card is required.');
        ExpenseCard.Close();
    end;

    [Test]
    [HandlerFunctions('SelectExpenseUsersCardHandler')]
    procedure ManuallyCreatedExpenseCardSelectionIsDisplayedAndSaved()
    var
        CorpCard: Record "EA Corp Card";
        Expense: Record Expense;
        CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
        ExpenseCard: TestPage Expense;
    begin
        // [SCENARIO] Selecting a card on a new manual expense displays and saves the expense user's card.
        Initialize();

        // [GIVEN] A new manual expense already uses card payment.
        OpenNewEmployeePaidExpense(ExpenseCard, CorpCard);
        ExpenseCard."Payment Method Code".SetValue('CARD');

        // [WHEN] The expense user's card is selected.
        ExpenseCard.CorporateCard.Lookup();

        // [THEN] The selected card is displayed and retained when the expense is saved, without feed provenance.
        ExpenseCard.CorporateCard.AssertEquals(CorpCardSelectionMgt.GetCardDisplay(CorpCard."Card Id"));
        ExpenseCard.Close();
        Expense.SetRange("Corporate Card Id", CorpCard."Card Id");
        Assert.RecordCount(Expense, 1);
        Expense.FindFirst();
        Expense.TestField("Expense User No.", CorpCard."Expense User No.");
        Expense.TestField("Credit Card Feed No.", 0);
    end;

    [Test]
    procedure ExpenseUsersListCorporateCardsAreFilteredToSelectedUser()
    var
        CorpCard: Record "EA Corp Card";
        UnassignedCorpCard: Record "EA Corp Card";
        ExpenseUser: Record "Expense User";
        ExpenseUsers: TestPage "Expense Users";
        CorporateCards: TestPage "EA Corp Card Cards";
    begin
        Initialize();
        CorpCard.Get('CORPCARD-0001');
        UnassignedCorpCard := CorpCard;
        UnassignedCorpCard."Card Id" := CopyStr(Format(CreateGuid()), 1, MaxStrLen(UnassignedCorpCard."Card Id"));
        UnassignedCorpCard."Expense User No." := '';
        UnassignedCorpCard."Masked Card No." := CorpCard.GetIdentificationDigits();
        UnassignedCorpCard.Insert(true);
        ExpenseUser.Get(CorpCard."Expense User No.");
        ExpenseUsers.OpenView();
        ExpenseUsers.GoToRecord(ExpenseUser);
        CorporateCards.Trap();

        ExpenseUsers.CorporateCards.Invoke();

        Assert.IsTrue(CorporateCards.First(), 'The selected expense user must have corporate cards in the filtered list.');
        Assert.IsFalse(CorporateCards.Editable(), 'The corporate card list must open in view mode.');
        repeat
            CorporateCards."Expense User No.".AssertEquals(ExpenseUser."No.");
        until not CorporateCards.Next();
        CorporateCards.Close();
        ExpenseUsers.Close();
    end;

    [Test]
    procedure ExpenseUsersListWithoutCardsShowsEmptyCorporateCardList()
    var
        ExpenseUser: Record "Expense User";
        LibraryExpense: Codeunit "Library - Expense";
        ExpenseUsers: TestPage "Expense Users";
        CorporateCards: TestPage "EA Corp Card Cards";
    begin
        Initialize();
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        ExpenseUsers.OpenView();
        ExpenseUsers.GoToRecord(ExpenseUser);
        CorporateCards.Trap();

        ExpenseUsers.CorporateCards.Invoke();

        Assert.IsFalse(CorporateCards.First(), 'An expense user without cards must not see cards assigned to other users.');
        Assert.AreNotEqual('', CorporateCards.Filter.GetFilter("Expense User No."), 'The empty list must retain the expense-user filter for card creation.');
        CorporateCards.Close();
        ExpenseUsers.Close();
    end;

    [Test]
    procedure EmployeeCardCorporateCardsAreFilteredToLinkedExpenseUser()
    var
        CorpCard: Record "EA Corp Card";
        ExpenseUser: Record "Expense User";
        Employee: Record Employee;
        EmployeeCard: TestPage "Employee Card";
        CorporateCards: TestPage "EA Corp Card Cards";
    begin
        Initialize();
        CorpCard.Get('CORPCARD-0001');
        ExpenseUser.Get(CorpCard."Expense User No.");
        Employee.Get(ExpenseUser."Employee No.");
        EmployeeCard.OpenView();
        EmployeeCard.GoToRecord(Employee);
        CorporateCards.Trap();

        EmployeeCard.CorporateCards.Invoke();

        Assert.IsTrue(CorporateCards.First(), 'The employee must see cards assigned to their linked expense user.');
        Assert.IsFalse(CorporateCards.Editable(), 'The corporate card list must remain read-only.');
        repeat
            CorporateCards."Expense User No.".AssertEquals(ExpenseUser."No.");
        until not CorporateCards.Next();
        CorporateCards.Close();
        EmployeeCard.Close();
    end;

    [Test]
    procedure EmployeeListCorporateCardsAreFilteredToLinkedExpenseUser()
    var
        CorpCard: Record "EA Corp Card";
        ExpenseUser: Record "Expense User";
        Employee: Record Employee;
        EmployeeList: TestPage "Employee List";
        CorporateCards: TestPage "EA Corp Card Cards";
    begin
        Initialize();
        CorpCard.Get('CORPCARD-0001');
        ExpenseUser.Get(CorpCard."Expense User No.");
        Employee.Get(ExpenseUser."Employee No.");
        EmployeeList.OpenView();
        EmployeeList.GoToRecord(Employee);
        CorporateCards.Trap();

        EmployeeList.CorporateCards.Invoke();

        Assert.IsTrue(CorporateCards.First(), 'The selected employee must see cards assigned to their linked expense user.');
        Assert.IsFalse(CorporateCards.Editable(), 'The corporate card list must remain read-only.');
        repeat
            CorporateCards."Expense User No.".AssertEquals(ExpenseUser."No.");
        until not CorporateCards.Next();
        CorporateCards.Close();
        EmployeeList.Close();
    end;

    [Test]
    procedure EmployeeWithoutExpenseUserReportsMissingSetup()
    var
        Employee: Record Employee;
        LibraryHumanResource: Codeunit "Library - Human Resource";
        EmployeeCard: TestPage "Employee Card";
        EmployeeList: TestPage "Employee List";
    begin
        Initialize();
        LibraryHumanResource.CreateEmployee(Employee);
        Commit();

        EmployeeCard.OpenView();
        EmployeeCard.GoToRecord(Employee);

        asserterror EmployeeCard.CorporateCards.Invoke();

        Assert.ExpectedError('is not set up as an expense user');
        Assert.ExpectedError(Employee."No.");
        EmployeeCard.Close();
        EmployeeList.OpenView();
        EmployeeList.GoToRecord(Employee);

        asserterror EmployeeList.CorporateCards.Invoke();

        Assert.ExpectedError('is not set up as an expense user');
        Assert.ExpectedError(Employee."No.");
        EmployeeList.Close();
    end;

    [Test]
    procedure EmployeeWithExpenseUserWithoutCardsShowsEmptyCardList()
    var
        Employee: Record Employee;
        ExpenseUser: Record "Expense User";
        LibraryExpense: Codeunit "Library - Expense";
        EmployeeList: TestPage "Employee List";
        CorporateCards: TestPage "EA Corp Card Cards";
    begin
        Initialize();
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        Employee.Get(ExpenseUser."Employee No.");
        EmployeeList.OpenView();
        EmployeeList.GoToRecord(Employee);
        CorporateCards.Trap();

        EmployeeList.CorporateCards.Invoke();

        Assert.IsFalse(CorporateCards.First(), 'An employee without cards must not see cards assigned to other expense users.');
        Assert.AreNotEqual('', CorporateCards.Filter.GetFilter("Expense User No."), 'The empty list must retain the linked expense-user filter for card creation.');
        CorporateCards.Close();
        EmployeeList.Close();
    end;

    [Test]
    procedure ExpenseUserCardCorporateCardsAreFilteredToCurrentExpenseUser()
    var
        CorpCard: Record "EA Corp Card";
        UnassignedCorpCard: Record "EA Corp Card";
        ExpenseUser: Record "Expense User";
        ExpenseUserCard: TestPage "Expense User";
        CorporateCards: TestPage "EA Corp Card Cards";
    begin
        // [SCENARIO] The expense user's corporate card list excludes unassigned cards and other users' cards.
        Initialize();

        // [GIVEN] An expense user owns a card and an additional card has no assigned user.
        CorpCard.Get('CORPCARD-0001');
        UnassignedCorpCard := CorpCard;
        UnassignedCorpCard."Card Id" := CopyStr(Format(CreateGuid()), 1, MaxStrLen(UnassignedCorpCard."Card Id"));
        UnassignedCorpCard."Expense User No." := '';
        UnassignedCorpCard."Masked Card No." := CorpCard.GetIdentificationDigits();
        UnassignedCorpCard.Insert(true);
        ExpenseUser.Get(CorpCard."Expense User No.");
        ExpenseUserCard.OpenView();
        ExpenseUserCard.GoToRecord(ExpenseUser);
        CorporateCards.Trap();

        // [WHEN] The user opens their corporate card list.
        ExpenseUserCard.CorporateCards.Invoke();

        // [THEN] The nonempty list contains only cards assigned to that expense user.
        Assert.IsTrue(CorporateCards.First(), 'The expense user must have corporate cards in the filtered list.');
        Assert.IsFalse(CorporateCards.Editable(), 'The corporate card list must open in view mode.');
        repeat
            CorporateCards."Expense User No.".AssertEquals(ExpenseUser."No.");
        until not CorporateCards.Next();
        CorporateCards.Close();
        ExpenseUserCard.Close();
    end;

    [Test]
    procedure CorporateCardListIsReadOnlyAndOpensEditableCard()
    var
        CorpCard: Record "EA Corp Card";
        CorporateCards: TestPage "EA Corp Card Cards";
        CorporateCard: TestPage "EA Corp Card Card";
    begin
        // [SCENARIO] Corporate cards cannot be edited inline, but can be edited on their card page.
        Initialize();

        // [GIVEN] An existing corporate card is selected in the list.
        CorpCard.Get('CORPCARD-0001');
        CorporateCards.OpenEdit();
        CorporateCards.GoToRecord(CorpCard);
        CorporateCard.Trap();

        // [WHEN] The selected card is opened for editing.
        CorporateCards.Edit().Invoke();

        // [THEN] The list remains read-only and the card page allows editing.
        Assert.IsFalse(CorporateCards.Editable(), 'Corporate cards must not be editable inline.');
        Assert.IsTrue(CorporateCard.Editable(), 'Corporate cards must remain editable on the card page.');
        CorporateCard."Card Id".AssertEquals(CorpCard."Card Id");
        CorporateCard.Close();
        CorporateCards.Close();
    end;

    [Test]
    procedure CorporateCardListOpensCardWithLegacyIdentifier()
    var
        CorpCard: Record "EA Corp Card";
        CorporateCards: TestPage "EA Corp Card Cards";
        CorporateCard: TestPage "EA Corp Card Card";
    begin
        // [SCENARIO] The corporate card list opens a card page without shortening legacy identifiers.
        Initialize();

        // [GIVEN] An existing card has an identifier longer than twenty characters and no recorded number series.
        CorpCard.Get('CORPCARD-0001');
        CorpCard.Rename('LEGACY-CORPORATE-CARD-IDENTIFIER');
        CorporateCards.OpenView();
        CorporateCards.GoToRecord(CorpCard);
        CorporateCard.Trap();

        // [WHEN] The selected card is viewed from the list.
        CorporateCards.View().Invoke();

        // [THEN] The card page retains the legacy identifier and does not infer a number series.
        CorporateCard."Card Id".AssertEquals(CorpCard."Card Id");
        CorporateCard."No. Series".AssertEquals('');
        CorporateCard.Close();
        CorporateCards.Close();
    end;

    [Test]
    procedure NewCorporateCardPageStoresAssignedNumberSeries()
    var
        CorpCard: Record "EA Corp Card";
        CorporateCard: TestPage "EA Corp Card Card";
        SeriesCode: Code[20];
    begin
        // [SCENARIO] A card created on the card page records the provider series used for its identifier.
        Initialize();

        // [GIVEN] The CSV provider has an automatic card number series.
        SeriesCode := CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'AUTO0001', 'AUTO9999');
        CorporateCard.OpenNew();
        CorporateCard."Provider Code".SetValue('CORPCARDCSV');
        CorporateCard."Masked Card No.".SetValue('0001');
        CorporateCard.Description.SetValue('Travel card');
        Assert.IsFalse(CorporateCard."No. Series".Editable(), 'The assigned number series must not be editable.');

        // [WHEN] The new card is saved.
        CorporateCard.Close();

        // [THEN] The card has the generated identifier, its original number series, and the entered description.
        CorpCard.Get('AUTO0001');
        CorpCard.TestField("No. Series", SeriesCode);
        CorpCard.TestField(Description, 'Travel card');
    end;

    [Test]
    procedure NewCorporateCardReceivesNumberWhenProviderSelected()
    var
        CorpCard: Record "EA Corp Card";
        NoSeries: Codeunit "No. Series";
        CorporateCard: TestPage "EA Corp Card Card";
        SeriesCode: Code[20];
    begin
        // [SCENARIO] Selecting a provider assigns a card identifier without validating or leaving the primary key field.
        Initialize();

        // [GIVEN] A new card has no provider or identification digits.
        SetDefaultCardProvider('');
        SeriesCode := CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'AUTO0001', 'AUTO9999');
        CorporateCard.OpenNew();
        CorporateCard."Provider Code".AssertEquals('');
        CorporateCard."Card Id".AssertEquals('');

        // [WHEN] Its provider is selected.
        CorporateCard."Provider Code".SetValue('CORPCARDCSV');

        // [THEN] The generated identifier and number series are immediately visible.
        CorporateCard."Card Id".AssertEquals('AUTO0001');
        CorporateCard."No. Series".AssertEquals(SeriesCode);

        // [WHEN] Identification digits are entered and the card is saved.
        CorporateCard."Masked Card No.".SetValue('0001');
        CorporateCard.Close();

        // [THEN] Saving retains the displayed identifier without consuming another number.
        CorpCard.Get('AUTO0001');
        CorpCard.TestField("Provider Code", 'CORPCARDCSV');
        CorpCard.TestField("Masked Card No.", '0001');
        Assert.AreEqual('AUTO0002', NoSeries.PeekNextNo(SeriesCode), 'Saving must not assign a second identifier.');
    end;

    [Test]
    [HandlerFunctions('SelectCardProviderHandler,SelectCardNoSeriesHandler')]
    procedure CorporateCardAssistEditSelectsProviderAndRelatedSeries()
    var
        CorpCard: Record "EA Corp Card";
        LibraryNoSeries: Codeunit "Library - No. Series";
        CorporateCard: TestPage "EA Corp Card Card";
        DefaultSeriesCode: Code[20];
        RelatedSeriesCode: Code[20];
    begin
        // [SCENARIO] AssistEdit on a blank card selects a provider and related number series, skipping occupied identifiers.
        Initialize();

        // [GIVEN] The provider has a related series whose first number already identifies another card.
        SetDefaultCardProvider('');
        DefaultSeriesCode := CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'AUTO0001', 'AUTO9999');
        RelatedSeriesCode := CorpCardTestLib.SetProviderCardNoSeries('CORPCARDXML', 'ALT0001', 'ALT9999');
        LibraryNoSeries.CreateNoSeriesRelationship(DefaultSeriesCode, RelatedSeriesCode);
        CorpCard.Get('CORPCARD-0002');
        CorpCard.Rename('ALT0001');
        LibraryVariableStorage.Enqueue(RelatedSeriesCode);
        CorporateCard.OpenNew();

        // [WHEN] The first field's AssistEdit selects the provider and related series before any digits are entered.
        CorporateCard."Card Id".AssistEdit();

        // [THEN] The selected provider, next available identifier, and related series are shown without inserting an incomplete card.
        CorporateCard."Provider Code".AssertEquals('CORPCARDCSV');
        CorporateCard."Card Id".AssertEquals('ALT0002');
        CorporateCard."No. Series".AssertEquals(RelatedSeriesCode);
        Assert.IsFalse(CorpCard.Get('ALT0002'), 'AssistEdit must not insert the card before identification digits are entered.');

        // [WHEN] The provider is validated again and the card is completed.
        CorporateCard."Provider Code".SetValue('CORPCARDCSV');
        CorporateCard."Masked Card No.".SetValue('0001');
        CorporateCard.Close();

        // [THEN] The assisted identifier is not treated as a manual number or replaced by the default series.
        CorpCard.Get('ALT0002');
        CorpCard.TestField("No. Series", RelatedSeriesCode);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('CancelCardNoSeriesHandler')]
    procedure CorporateCardAssistEditCancellationPreservesNumber()
    var
        CorpCard: Record "EA Corp Card";
        NoSeries: Codeunit "No. Series";
        CorporateCard: TestPage "EA Corp Card Card";
        SeriesCode: Code[20];
    begin
        // [SCENARIO] Cancelling number-series selection preserves the card identifier without consuming another number.
        Initialize();

        // [GIVEN] A saved card has a provider-assigned number.
        SetDefaultCardProvider('');
        SeriesCode := CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'AUTO0001', 'AUTO9999');
        CorporateCard.OpenNew();
        CorporateCard."Provider Code".SetValue('CORPCARDCSV');
        CorporateCard."Card Id".AssertEquals('AUTO0001');
        CorporateCard."No. Series".AssertEquals(SeriesCode);
        CorporateCard."Masked Card No.".SetValue('0001');
        CorporateCard.Close();
        CorpCard.Get('AUTO0001');
        Commit();
        CorporateCard.OpenEdit();
        CorporateCard.GoToRecord(CorpCard);

        // [WHEN] The number-series lookup is cancelled.
        CorporateCard."Card Id".AssistEdit();

        // [THEN] The existing identifier and series remain unchanged.
        CorporateCard."Card Id".AssertEquals('AUTO0001');
        CorporateCard."No. Series".AssertEquals(SeriesCode);
        CorporateCard.Close();
        CorpCard.Get('AUTO0001');
        Assert.AreEqual('AUTO0002', NoSeries.PeekNextNo(SeriesCode), 'Cancelling AssistEdit must not consume a number.');
    end;

    [Test]
    procedure NewCorporateCardProviderChangeUsesCorrectNumberSeries()
    var
        CorpCard: Record "EA Corp Card";
        CorporateCard: TestPage "EA Corp Card Card";
        XmlSeriesCode: Code[20];
    begin
        // [SCENARIO] Changing the provider before saving assigns a number from the newly selected provider's series.
        Initialize();

        // [GIVEN] A new card has an automatically assigned CSV identifier but no identification digits.
        SetDefaultCardProvider('CORPCARDCSV');
        CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'CSV0001', 'CSV9999');
        XmlSeriesCode := CorpCardTestLib.SetProviderCardNoSeries('CORPCARDXML', 'XML0001', 'XML9999');
        CorporateCard.OpenNew();
        CorporateCard."Provider Code".AssertEquals('CORPCARDCSV');
        CorporateCard."Card Id".AssertEquals('CSV0001');

        // [WHEN] The provider is changed before the card is saved.
        CorporateCard."Provider Code".SetValue('CORPCARDXML');

        // [THEN] The identifier and series now belong to the selected provider.
        CorporateCard."Card Id".AssertEquals('XML0001');
        CorporateCard."No. Series".AssertEquals(XmlSeriesCode);
        CorporateCard."Masked Card No.".SetValue('0001');
        CorporateCard.Close();
        CorpCard.Get('XML0001');
        CorpCard.TestField("Provider Code", 'CORPCARDXML');
        CorpCard.TestField("No. Series", XmlSeriesCode);
        Assert.IsFalse(CorpCard.Get('CSV0001'), 'The abandoned CSV identifier must not create an incomplete card.');
    end;

    [Test]
    procedure NewCorporateCardProviderChangeToManualOnlySeries()
    var
        CorpCard: Record "EA Corp Card";
        NoSeries: Record "No. Series";
        CorporateCard: TestPage "EA Corp Card Card";
    begin
        // [SCENARIO] Switching an unsaved card to a manual-only provider clears the generated identifier and allows manual entry.
        Initialize();

        // [GIVEN] A new card has an automatic CSV identifier and the XML provider allows only manual numbering.
        SetDefaultCardProvider('CORPCARDCSV');
        CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'CSV0001', 'CSV9999');
        NoSeries.Get(CorpCardTestLib.SetProviderCardNoSeries('CORPCARDXML', 'XML0001', 'XML9999'));
        NoSeries."Default Nos." := false;
        NoSeries."Manual Nos." := true;
        NoSeries.Modify(true);
        CorporateCard.OpenNew();
        CorporateCard."Provider Code".AssertEquals('CORPCARDCSV');
        CorporateCard."Card Id".AssertEquals('CSV0001');

        // [WHEN] The provider is changed before the card is saved.
        CorporateCard."Provider Code".SetValue('CORPCARDXML');

        // [THEN] The generated identifier and its number series are cleared without requiring automatic numbering.
        CorporateCard."Card Id".AssertEquals('');
        CorporateCard."No. Series".AssertEquals('');

        // [WHEN] A manual identifier and identification digits are entered and the card is saved.
        CorporateCard."Card Id".SetValue('MANUAL-CARD');
        CorporateCard."Masked Card No.".SetValue('0001');
        CorporateCard.Close();

        // [THEN] The manual card belongs to the XML provider without retaining the abandoned automatic identifier.
        CorpCard.Get('MANUAL-CARD');
        CorpCard.TestField("Provider Code", 'CORPCARDXML');
        CorpCard.TestField("No. Series", '');
        Assert.IsFalse(CorpCard.Get('CSV0001'), 'Switching to a manual-only provider must not create a card with the abandoned automatic identifier.');
    end;

    [Test]
    procedure NewCorporateCardAllowsManualOnlyNumberSeries()
    var
        CorpCard: Record "EA Corp Card";
        NoSeries: Record "No. Series";
        CorporateCard: TestPage "EA Corp Card Card";
    begin
        // [SCENARIO] A manual-only provider series leaves the identifier blank for manual entry.
        Initialize();

        // [GIVEN] The provider's series permits only manual numbering.
        SetDefaultCardProvider('CORPCARDCSV');
        NoSeries.Get(CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'AUTO0001', 'AUTO9999'));
        NoSeries."Default Nos." := false;
        NoSeries."Manual Nos." := true;
        NoSeries.Modify(true);
        CorporateCard.OpenNew();

        // [WHEN] A manual identifier longer than twenty characters is entered for the defaulted provider.
        CorporateCard."Provider Code".AssertEquals('CORPCARDCSV');
        CorporateCard."Card Id".AssertEquals('');
        CorporateCard."Card Id".SetValue('MANUALLY-ASSIGNED-CORPORATE-CARD');
        CorporateCard."Masked Card No.".SetValue('0001');
        CorporateCard.Close();

        // [THEN] The manual identifier is saved without claiming automatic number-series assignment.
        CorpCard.Get('MANUALLY-ASSIGNED-CORPORATE-CARD');
        CorpCard.TestField("No. Series", '');
    end;

    [Test]
    procedure NewCorporateCardUsesSetupDefaultProvider()
    var
        CorpCard: Record "EA Corp Card";
        NoSeries: Codeunit "No. Series";
        CorporateCard: TestPage "EA Corp Card Card";
        SeriesCode: Code[20];
    begin
        // [SCENARIO] A new card uses the setup default provider and its number series before any data is entered.
        Initialize();
        SetDefaultCardProvider('CORPCARDXML');
        SeriesCode := CorpCardTestLib.SetProviderCardNoSeries('CORPCARDXML', 'XML0001', 'XML9999');

        CorporateCard.OpenNew();

        CorporateCard."Provider Code".AssertEquals('CORPCARDXML');
        CorporateCard."Card Id".AssertEquals('XML0001');
        CorporateCard."No. Series".AssertEquals(SeriesCode);
        Assert.IsTrue(CorporateCard."Provider Code".Editable(), 'The default provider must remain editable.');
        Assert.IsFalse(CorpCard.Get('XML0001'), 'Defaulting must not insert an incomplete card.');
        CorporateCard."Masked Card No.".SetValue('0001');
        CorporateCard.Close();

        CorpCard.Get('XML0001');
        CorpCard.TestField("Provider Code", 'CORPCARDXML');
        CorpCard.TestField("No. Series", SeriesCode);
        Assert.AreEqual('XML0002', NoSeries.PeekNextNo(SeriesCode), 'Saving must retain the defaulted identifier.');
    end;

    [Test]
    procedure NewCorporateCardUsesDefaultedProviderNumberSeries()
    var
        CorpCard: Record "EA Corp Card";
        CorporateCard: TestPage "EA Corp Card Card";
        SeriesCode: Code[20];
    begin
        // [SCENARIO] A card created with a provider filter is automatically numbered without reentering the provider.
        Initialize();

        // [GIVEN] The card page is filtered to a provider with automatic numbering.
        SetDefaultCardProvider('CORPCARDXML');
        SeriesCode := CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'AUTO0001', 'AUTO9999');
        CorporateCard.OpenEdit();
        CorporateCard.Filter.SetFilter("Provider Code", 'CORPCARDCSV');

        // [WHEN] A new card is started.
        CorporateCard.New();

        // [THEN] Its provider and identifier are defaulted immediately.
        CorporateCard."Provider Code".AssertEquals('CORPCARDCSV');
        CorporateCard."Card Id".AssertEquals('AUTO0001');
        CorporateCard."No. Series".AssertEquals(SeriesCode);
        CorporateCard."Masked Card No.".SetValue('0001');
        CorporateCard.Close();
        CorpCard.Get('AUTO0001');
        CorpCard.TestField("Provider Code", 'CORPCARDCSV');
    end;

    [Test]
    procedure NewCorporateCardFlowPreservesDefaultExpenseUser()
    var
        CorpCard: Record "EA Corp Card";
        ExpenseUser: Record "Expense User";
        ExpenseUserCard: TestPage "Expense User";
        CorporateCards: TestPage "EA Corp Card Cards";
        CorporateCard: TestPage "EA Corp Card Card";
        ExpenseUserFilter: Text;
    begin
        // [SCENARIO] Creating and saving a corporate card preserves the expense user defaulted by the originating list.
        Initialize();

        // [GIVEN] The corporate card list is opened from an expense user.
        CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'AUTO0001', 'AUTO9999');
        CorpCard.Get('CORPCARD-0001');
        ExpenseUser.Get(CorpCard."Expense User No.");
        ExpenseUserCard.OpenView();
        ExpenseUserCard.GoToRecord(ExpenseUser);
        CorporateCards.Trap();
        ExpenseUserCard.CorporateCards.Invoke();

        // [WHEN] A new card is started on the card page with the originating list's expense user filter.
        ExpenseUserFilter := CorporateCards.Filter.GetFilter("Expense User No.");
        Assert.AreNotEqual('', ExpenseUserFilter, 'The originating list must be filtered to an expense user.');
        CorporateCards.Close();
        CorporateCard.OpenEdit();
        CorporateCard.Filter.SetFilter("Expense User No.", ExpenseUserFilter);
        CorporateCard.New();

        // [THEN] Its expense user is defaulted from the originating user.
        CorporateCard."Expense User No.".AssertEquals(ExpenseUser."No.");
        Assert.IsTrue(CorporateCard."Masked Card No.".ShowMandatory(), 'Corporate cards must indicate that identification digits are required.');

        // [WHEN] The new card is completed and saved without overriding its defaulted expense user.
        CorporateCard."Provider Code".SetValue(CorpCard."Provider Code");
        CorporateCard."Card Id".AssertEquals('AUTO0001');
        CorporateCard."Masked Card No.".SetValue('0001');
        CorporateCard.Close();
        ExpenseUserCard.Close();

        // [THEN] The expense user defaulted before saving is retained on the persisted card.
        CorpCard.Get('AUTO0001');
        CorpCard.TestField("Expense User No.", ExpenseUser."No.");
        CorpCard.TestField("Masked Card No.", '0001');
    end;

    [Test]
    procedure ExpenseUserWithoutCardsDoesNotSeeOtherUsersCards()
    var
        ExpenseUser: Record "Expense User";
        LibraryExpense: Codeunit "Library - Expense";
        ExpenseUserCard: TestPage "Expense User";
        CorporateCards: TestPage "EA Corp Card Cards";
    begin
        // [SCENARIO] An expense user without cards sees an empty corporate card list.
        Initialize();

        // [GIVEN] A newly created expense user has no cards.
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        ExpenseUserCard.OpenView();
        ExpenseUserCard.GoToRecord(ExpenseUser);
        CorporateCards.Trap();

        // [WHEN] The user opens their corporate card list.
        ExpenseUserCard.CorporateCards.Invoke();

        // [THEN] Other users' cards are not displayed.
        Assert.IsFalse(CorporateCards.First(), 'An expense user without cards must see an empty list, not other users'' cards.');
        CorporateCards.Close();
        ExpenseUserCard.Close();
    end;

    [Test]
    procedure CardLookupAndExpenseDisplayUseProviderShortNameAndLastFourDigits()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
        CardLookup: TestPage "EA Corp Card Lookup";
    begin
        // [SCENARIO] Card lookup and expense displays share the provider abbreviation and last four digits.
        Initialize();

        // [GIVEN] A card ends in 0001 and its provider abbreviation is AmEx.
        CorpCard.Get('CORPCARD-0001');
        CorpCardProvider.Get(CorpCard."Provider Code");
        CorpCardProvider."Short Name" := 'AmEx';
        CorpCardProvider.Modify();

        // [WHEN] The card is shown in the lookup.
        CardLookup.OpenView();
        CardLookup.GoToRecord(CorpCard);

        // [THEN] Both the lookup and expense display use the same compact card label.
        CardLookup.CorporateCard.AssertEquals('AmEx 0001');
        CardLookup.Close();
        Assert.AreEqual('AmEx 0001', CorpCardSelectionMgt.GetCardDisplay(CorpCard."Card Id"), 'Expense and report displays must use the same compact label as the lookup.');
    end;

    [Test]
    procedure CardLookupDistinguishesCardsWithTheSameIdentificationDigits()
    var
        FirstCard: Record "EA Corp Card";
        SecondCard: Record "EA Corp Card";
        CorporateCard: TestPage "EA Corp Card Card";
        CardLookup: TestPage "EA Corp Card Lookup";
        FirstExpirationDate: Date;
        SecondExpirationDate: Date;
    begin
        // [SCENARIO] Cards with identical identification digits can be distinguished by ID, description, and expiration date.
        Initialize();

        // [GIVEN] Two cards share identification digits but have different IDs, descriptions, and expiration dates.
        FirstExpirationDate := CalcDate('<1Y>', WorkDate());
        SecondExpirationDate := CalcDate('<2Y>', WorkDate());
        FirstCard.Get('CORPCARD-0001');
        CorporateCard.OpenEdit();
        CorporateCard.GoToRecord(FirstCard);
        CorporateCard.Description.SetValue('Travel card');
        CorporateCard."Valid To".SetValue(FirstExpirationDate);
        CorporateCard.Close();
        FirstCard.Get(FirstCard."Card Id");

        SecondCard.Get('CORPCARD-0002');
        SecondCard."Expense User No." := FirstCard."Expense User No.";
        SecondCard."Masked Card No." := FirstCard.GetIdentificationDigits();
        SecondCard.Description := 'Purchasing card';
        SecondCard."Valid To" := SecondExpirationDate;
        SecondCard.Modify(true);

        // [WHEN] The corporate card lookup is opened.
        CardLookup.OpenView();

        // [THEN] Both cards show their distinct IDs, descriptions, and expiration dates.
        Assert.IsTrue(CardLookup."Card Id".Visible(), 'The internal card ID must be visible to distinguish identical card suffixes.');
        Assert.IsTrue(CardLookup.Description.Visible(), 'The card description must be visible in the selector.');
        Assert.IsTrue(CardLookup."Valid To".Visible(), 'The expiration date must be visible in the selector.');
        CardLookup.GoToRecord(FirstCard);
        CardLookup."Card Id".AssertEquals(FirstCard."Card Id");
        CardLookup.Description.AssertEquals('Travel card');
        CardLookup."Valid To".AssertEquals(FirstExpirationDate);
        CardLookup.GoToRecord(SecondCard);
        CardLookup."Card Id".AssertEquals(SecondCard."Card Id");
        CardLookup.Description.AssertEquals('Purchasing card');
        CardLookup."Valid To".AssertEquals(SecondExpirationDate);
        CardLookup.Close();
    end;

    [Test]
    procedure CardPageDisplayUpdatesWhenProviderChanges()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
        CorporateCard: TestPage "EA Corp Card Card";
    begin
        // [SCENARIO] Editing a card's provider refreshes its compact display.
        Initialize();

        // [GIVEN] A card is shown on its card page and another provider has a different abbreviation.
        CorpCard.Get('CORPCARD-0001');
        CorpCardProvider.Get(CorpCard."Provider Code");
        CorpCardProvider."Short Name" := 'VISA';
        CorpCardProvider.Modify();
        CorpCardProvider.Get('CORPCARDXML');
        CorpCardProvider."Short Name" := 'AmEx';
        CorpCardProvider.Modify();
        CorporateCard.OpenEdit();
        CorporateCard.GoToRecord(CorpCard);
        CorporateCard.CorporateCard.AssertEquals('VISA 0001');

        // [WHEN] The card's provider is changed.
        CorporateCard."Provider Code".SetValue(CorpCardProvider.Code);

        // [THEN] The display uses the new provider abbreviation and the unchanged card suffix.
        CorporateCard.CorporateCard.AssertEquals('AmEx 0001');
        CorporateCard.Close();
    end;

    [Test]
    procedure CardPageExpenseUserFullNameRefreshAndClearFlow()
    var
        CorpCard: Record "EA Corp Card";
        OtherCorpCard: Record "EA Corp Card";
        ExpenseUser: Record "Expense User";
        OtherExpenseUser: Record "Expense User";
        CorporateCard: TestPage "EA Corp Card Card";
    begin
        // [SCENARIO] The card page keeps the read-only full name synchronized as the expense user is changed and cleared.
        Initialize();

        // [GIVEN] Two cards belong to expense users with distinct full names.
        CorpCard.Get('CORPCARD-0001');
        OtherCorpCard.Get('CORPCARD-0002');
        ExpenseUser.Get(CorpCard."Expense User No.");
        ExpenseUser.Name := 'First Expense User';
        ExpenseUser.Modify(true);
        OtherExpenseUser.Get(OtherCorpCard."Expense User No.");
        OtherExpenseUser.Name := 'Second Expense User';
        OtherExpenseUser.Modify(true);

        // [WHEN] The first card is shown.
        CorporateCard.OpenEdit();
        CorporateCard.GoToRecord(CorpCard);

        // [THEN] Its expense user's full name is shown as read-only.
        CorporateCard."Expense User Full Name".AssertEquals(ExpenseUser.Name);
        Assert.IsFalse(CorporateCard."Expense User Full Name".Editable(), 'The name must be read-only and derived from the selected expense user.');

        // [WHEN] The card is assigned to the other expense user.
        CorporateCard."Expense User No.".SetValue(OtherExpenseUser."No.");

        // [THEN] The full name is refreshed to match the newly selected user.
        CorporateCard."Expense User Full Name".AssertEquals(OtherExpenseUser.Name);

        // [WHEN] The expense user is cleared.
        CorporateCard."Expense User No.".SetValue('');

        // [THEN] The previous full name is also cleared.
        CorporateCard."Expense User Full Name".AssertEquals('');
        CorporateCard.Close();
    end;

    [Test]
    [HandlerFunctions('SelectExpenseUsersCardHandler')]
    procedure ReportLineCardErrorActionSelectsAndSavesCard()
    var
        ExpenseReportLine: Record "Expense Report Line";
        CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
        CardLookupError: ErrorInfo;
    begin
        // [SCENARIO] The recommended action selects a card for the report line that raised the error.
        Initialize();

        // [GIVEN] A saved manual report line has no selected card.
        CreateManualReportLine(ExpenseReportLine);
        Commit();
        CardLookupError := CorpCardSelectionMgt.GetReportLineCardLookupError(ExpenseReportLine);

        // [WHEN] The error's recovery action selects the expense user's card.
        CorpCardSelectionMgt.LookupReportLineCardFromError(CardLookupError);

        // [THEN] The selected card is saved without creating feed provenance.
        ExpenseReportLine.GetBySystemId(ExpenseReportLine.SystemId);
        ExpenseReportLine.TestField("Corporate Card Id", 'CORPCARD-0001');
        ExpenseReportLine.TestField("Credit Card Feed No.", 0);
    end;

    [Test]
    [HandlerFunctions('CancelCardLookupHandler')]
    procedure ReportLineCardErrorActionCancellationPreservesCard()
    var
        ExpenseReportLine: Record "Expense Report Line";
        CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
        CardLookupError: ErrorInfo;
    begin
        // [SCENARIO] Cancelling the error's lookup leaves the saved card unchanged.
        Initialize();

        // [GIVEN] A manual report line already has a card.
        CreateManualReportLine(ExpenseReportLine);
        ExpenseReportLine.Validate("Corporate Card Id", 'CORPCARD-0001');
        ExpenseReportLine.Modify(true);
        Commit();
        CardLookupError := CorpCardSelectionMgt.GetReportLineCardLookupError(ExpenseReportLine);

        // [WHEN] The recovery action is cancelled.
        CorpCardSelectionMgt.LookupReportLineCardFromError(CardLookupError);

        // [THEN] The previous card is retained.
        ExpenseReportLine.GetBySystemId(ExpenseReportLine.SystemId);
        ExpenseReportLine.TestField("Corporate Card Id", 'CORPCARD-0001');
    end;

    [Test]
    procedure UnsavedReportLineCardErrorHasNoPersistedTarget()
    var
        ExpenseReportLine: Record "Expense Report Line";
        CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
        CardLookupError: ErrorInfo;
    begin
        // [SCENARIO] An unsaved line does not offer recovery against a nonexistent persisted row.
        Initialize();

        // [GIVEN] A new report line has not been inserted.
        ExpenseReportLine."Document No." := 'NEW-REPORT';
        ExpenseReportLine."Line No." := 10000;

        // [WHEN] Its card lookup error is built.
        CardLookupError := CorpCardSelectionMgt.GetReportLineCardLookupError(ExpenseReportLine);

        // [THEN] The error has no persisted target.
        Assert.IsTrue(IsNullGuid(CardLookupError.SystemId), 'An unsaved line must not have a persisted recovery target.');
    end;

    [Test]
    procedure TemporaryReportLineCardErrorHasNoPersistedTarget()
    var
        ExpenseReportLine: Record "Expense Report Line";
        TempExpenseReportLine: Record "Expense Report Line" temporary;
        CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
        CardLookupError: ErrorInfo;
    begin
        // [SCENARIO] A temporary line does not offer recovery against its saved source.
        Initialize();

        // [GIVEN] A temporary copy has the system ID of a saved line.
        CreateManualReportLine(ExpenseReportLine);
        TempExpenseReportLine := ExpenseReportLine;

        // [WHEN] Its card lookup error is built.
        CardLookupError := CorpCardSelectionMgt.GetReportLineCardLookupError(TempExpenseReportLine);

        // [THEN] The error must not target the saved source line.
        Assert.IsTrue(IsNullGuid(CardLookupError.SystemId), 'A temporary line must not offer recovery against its saved source.');
    end;

    [Test]
    procedure ReportLineCorporateCardMandatoryFollowsReimbursementType()
    var
        CreditCardReportLine: Record "Expense Report Line";
        EmployeePaidReportLine: Record "Expense Report Line";
        ExpenseReportSubPage: TestPage "Expense Report SubPage";
    begin
        // [SCENARIO] Navigating between report lines updates whether a corporate card is mandatory.
        Initialize();

        // [GIVEN] A credit-card report line and an employee-paid report line.
        CreateManualReportLine(CreditCardReportLine);
        CreateManualReportLine(EmployeePaidReportLine);
        EmployeePaidReportLine."Reimbursement Type" := EmployeePaidReportLine."Reimbursement Type"::"Employee Paid";
        EmployeePaidReportLine.Modify();

        // [WHEN] The user opens the list and navigates between the two lines.
        ExpenseReportSubPage.OpenEdit();
        ExpenseReportSubPage.GoToRecord(CreditCardReportLine);

        // [THEN] The credit-card line indicates that a corporate card is required.
        Assert.IsTrue(ExpenseReportSubPage.CorporateCard.ShowMandatory(), 'Credit-card report lines must indicate that a corporate card is required.');

        ExpenseReportSubPage.GoToRecord(EmployeePaidReportLine);

        // [THEN] The employee-paid line does not require a corporate card.
        Assert.IsFalse(ExpenseReportSubPage.CorporateCard.ShowMandatory(), 'Employee-paid report lines must not require a corporate card.');
        ExpenseReportSubPage.Close();
    end;

    [Test]
    [HandlerFunctions('SelectExpenseUsersCardHandler')]
    procedure ReportCardDisplayUpdatesAfterSelectionAndListRefresh()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseReportSubPage: TestPage "Expense Report SubPage";
    begin
        // [SCENARIO] A selected card is shown immediately and a refreshed list reloads provider edits.
        Initialize();

        // [GIVEN] A saved report line has no selected card.
        CreateManualReportLine(ExpenseReportLine);
        ExpenseReportLine.Description := 'Card display refresh';
        ExpenseReportLine.Modify();
        CorpCard.Get('CORPCARD-0001');
        CorpCardProvider.Get(CorpCard."Provider Code");
        CorpCardProvider."Short Name" := 'VISA';
        CorpCardProvider.Modify();
        ExpenseReportSubPage.OpenEdit();
        ExpenseReportSubPage.GoToRecord(ExpenseReportLine);
        ExpenseReportSubPage.CorporateCard.AssertEquals('');

        // [WHEN] A card not yet in the report's batch is selected.
        ExpenseReportSubPage.CorporateCard.Lookup();

        // [THEN] The selected card is displayed immediately.
        ExpenseReportSubPage.CorporateCard.AssertEquals('VISA 0001');

        // [WHEN] The provider changes and a new list read is requested.
        CorpCardProvider."Short Name" := 'AMEX';
        CorpCardProvider.Modify();
        ExpenseReportSubPage.Filter.SetFilter(Description, ExpenseReportLine.Description);

        // [THEN] The batch does not retain the old provider display.
        ExpenseReportSubPage.CorporateCard.AssertEquals('AMEX 0001');
        ExpenseReportSubPage.Close();
    end;

    local procedure OpenNewEmployeePaidExpense(var ExpenseCard: TestPage Expense; var CorpCard: Record "EA Corp Card")
    var
        ExpenseCategory: Record "Expense Category";
        LibraryExpense: Codeunit "Library - Expense";
    begin
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        CorpCard.Get('CORPCARD-0001');
        LibraryExpense.CreateExpenseCategory(
            ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        ExpenseCard.OpenNew();
        ExpenseCard."Expense User No.".SetValue(CorpCard."Expense User No.");
        ExpenseCard."Expense Category".SetValue(ExpenseCategory.Code);
    end;

    local procedure CreateManualReportLine(var ExpenseReportLine: Record "Expense Report Line")
    var
        CorpCard: Record "EA Corp Card";
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        CorpCard.Get('CORPCARD-0001');
        ExpenseReportHeader."No." := CopyStr(Format(CreateGuid()), 1, MaxStrLen(ExpenseReportHeader."No."));
        ExpenseReportHeader."Expense User No." := CorpCard."Expense User No.";
        ExpenseReportHeader.Insert();
        Clear(ExpenseReportLine);
        ExpenseReportLine."Document No." := ExpenseReportHeader."No.";
        ExpenseReportLine."Line No." := 10000;
        ExpenseReportLine."Expense User No." := CorpCard."Expense User No.";
        ExpenseReportLine."Reimbursement Type" := ExpenseReportLine."Reimbursement Type"::"Credit Card";
        ExpenseReportLine."Expense Date" := WorkDate();
        ExpenseReportLine.Insert();
    end;

    [ModalPageHandler]
    procedure SelectCardProviderHandler(var CorpCardProviders: TestPage "EA Corp Card Providers")
    var
        CorpCardProvider: Record "EA Corp Card Provider";
    begin
        CorpCardProvider.Get('CORPCARDCSV');
        Assert.IsTrue(CorpCardProviders.GoToRecord(CorpCardProvider), 'The provider must be available in the lookup.');
        CorpCardProviders.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure SelectCardNoSeriesHandler(var NoSeriesPage: TestPage "No. Series")
    var
        NoSeries: Record "No. Series";
    begin
        NoSeries.Get(LibraryVariableStorage.DequeueText());
        Assert.IsTrue(NoSeriesPage.GoToRecord(NoSeries), 'The related series must be available in the lookup.');
        NoSeriesPage.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure CancelCardNoSeriesHandler(var NoSeriesPage: TestPage "No. Series")
    begin
        NoSeriesPage.Cancel().Invoke();
    end;

    [ModalPageHandler]
    procedure CancelCardLookupHandler(var CardLookup: TestPage "EA Corp Card Lookup")
    begin
        CardLookup.Cancel().Invoke();
    end;

    [ModalPageHandler]
    procedure SelectExpenseUsersCardHandler(var CardLookup: TestPage "EA Corp Card Lookup")
    var
        CorpCard: Record "EA Corp Card";
    begin
        CorpCard.Get('CORPCARD-0001');
        Assert.IsTrue(CardLookup.GoToRecord(CorpCard), 'The selected expense user''s card must be available in the lookup.');
        CardLookup.OK().Invoke();
    end;

    [Test]
    procedure ExpensesListShowsReadOnlyCorporateCardFieldsWhenRequired()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        LinkedExpense: Record Expense;
        CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
        LibraryExpense: Codeunit "Library - Expense";
        ExpensesList: TestPage Expenses;
    begin
        // [SCENARIO] When corporate cards are required, the expenses list shows read-only card and feed references.
        Initialize();

        // [GIVEN] Corporate cards are required and an expense is linked to a corporate card transaction.
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup.Validate("Require Corporate Card", true);
        ExpenseAgentSetup.Modify(true);
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(LinkedExpense, CorpCard);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        LinkedExpense."Credit Card Feed No." := CorpCardTrans."Entry No.";
        LinkedExpense.Modify();

        // [WHEN] The linked expense is shown in the expenses list in edit mode.
        ExpensesList.OpenEdit();
        ExpensesList.GoToRecord(LinkedExpense);

        // [THEN] The card display and feed reference are visible, read-only, and match the linked transaction.
        Assert.IsTrue(ExpensesList.CorporateCard.Visible(), 'The corporate card column must be visible when corporate cards are required.');
        Assert.IsTrue(ExpensesList."Credit Card Feed No.".Visible(), 'The feed reference column must be visible when corporate cards are required.');
        Assert.IsFalse(ExpensesList.CorporateCard.Editable(), 'The corporate card column must be read-only.');
        Assert.IsFalse(ExpensesList."Credit Card Feed No.".Editable(), 'The feed reference column must be read-only.');
        ExpensesList.CorporateCard.AssertEquals(CorpCardSelectionMgt.GetCardDisplay(CorpCard."Card Id"));
        ExpensesList."Credit Card Feed No.".AssertEquals(CorpCardTrans."Entry No.");
        ExpensesList.Close();
    end;

    [Test]
    procedure ExpensesListHidesCorporateCardFieldsWhenNotRequired()
    var
        CorpCard: Record "EA Corp Card";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ManualExpense: Record Expense;
        LibraryExpense: Codeunit "Library - Expense";
        ExpensesList: TestPage Expenses;
    begin
        // [SCENARIO] The expenses list hides card and feed references when corporate cards are not required.
        Initialize();

        // [GIVEN] Corporate cards are not required and a manual expense exists.
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup.Validate("Require Corporate Card", false);
        ExpenseAgentSetup.Modify(true);
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(ManualExpense, CorpCard);

        // [WHEN] The manual expense is shown in the expenses list.
        ExpensesList.OpenView();
        ExpensesList.GoToRecord(ManualExpense);

        // [THEN] The corporate card and feed reference columns are hidden.
        Assert.IsFalse(ExpensesList.CorporateCard.Visible(), 'The corporate card column must be hidden when corporate cards are not required.');
        Assert.IsFalse(ExpensesList."Credit Card Feed No.".Visible(), 'The feed reference column must be hidden when corporate cards are not required.');
        ExpensesList.Close();
    end;

    [Test]
    procedure ExpensesListCacheFlowRefreshesProviderDisplay()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        FirstExpense: Record Expense;
        SecondExpense: Record Expense;
        LibraryExpense: Codeunit "Library - Expense";
        ExpensesList: TestPage Expenses;
    begin
        // [SCENARIO] Repeated cards reuse their display within a list read, and a new read refreshes provider edits.
        Initialize();

        // [GIVEN] Two expenses use the same card and the first expense's display has been read.
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup.Validate("Require Corporate Card", true);
        ExpenseAgentSetup.Modify(true);
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        CorpCard.Get('CORPCARD-0001');
        CorpCardProvider.Get(CorpCard."Provider Code");
        CorpCardProvider."Short Name" := 'OLD';
        CorpCardProvider.Modify();
        CorpCardTestLib.InsertExpense(FirstExpense, CorpCard);
        CorpCardTestLib.InsertExpense(SecondExpense, CorpCard);
        ExpensesList.OpenView();
        ExpensesList.GoToRecord(FirstExpense);
        ExpensesList.CorporateCard.AssertEquals('OLD 0001');

        // [WHEN] The provider changes before moving to the second expense in the same list read.
        CorpCardProvider."Short Name" := 'NEW';
        CorpCardProvider.Modify();
        Assert.IsTrue(ExpensesList.Next(), 'The list must contain a second expense using the same card.');

        // [THEN] The second expense reuses the already resolved card display.
        ExpensesList."No.".AssertEquals(SecondExpense."No.");
        ExpensesList.CorporateCard.AssertEquals('OLD 0001');

        // [WHEN] A filter requests a new read of that expense.
        ExpensesList.Filter.SetFilter("No.", SecondExpense."No.");

        // [THEN] The new read discards the old display and shows the updated provider name.
        ExpensesList.CorporateCard.AssertEquals('NEW 0001');
        ExpensesList.Close();
    end;

    [Test]
    procedure ExpensesListCacheUsesCompleteCardIdentifiers()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        FirstExpense: Record Expense;
        SecondExpense: Record Expense;
        LibraryExpense: Codeunit "Library - Expense";
        ExpensesList: TestPage Expenses;
    begin
        // [SCENARIO] Cards whose identifiers share the first twenty characters keep separate cached displays.
        Initialize();

        // [GIVEN] Two expenses use cards with a shared long identifier prefix but different identification digits.
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup.Validate("Require Corporate Card", true);
        ExpenseAgentSetup.Modify(true);
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        CorpCard.Get('CORPCARD-0001');
        CorpCard.Rename('CORPORATE-CARD-PREFIX-FIRST');
        CorpCardProvider.Get(CorpCard."Provider Code");
        CorpCardProvider."Short Name" := 'CSV';
        CorpCardProvider.Modify();
        CorpCardTestLib.InsertExpense(FirstExpense, CorpCard);
        CorpCard.Get('CORPCARD-0002');
        CorpCard.Rename('CORPORATE-CARD-PREFIX-SECOND');
        CorpCardTestLib.InsertExpense(SecondExpense, CorpCard);

        // [WHEN] Both expenses are read in the list.
        ExpensesList.OpenView();
        ExpensesList.GoToRecord(FirstExpense);

        // [THEN] Each expense shows its own card's identification rather than another card sharing the prefix.
        ExpensesList.CorporateCard.AssertEquals('CSV 0001');
        Assert.IsTrue(ExpensesList.Next(), 'The list must contain the second card expense.');
        ExpensesList."No.".AssertEquals(SecondExpense."No.");
        ExpensesList.CorporateCard.AssertEquals('CSV 0002');
        ExpensesList.Close();
    end;

    [Test]
    procedure TransactionListsExpenseUserDisplayAndRefreshFlow()
    var
        FirstCorpCard: Record "EA Corp Card";
        SecondCorpCard: Record "EA Corp Card";
        FirstTransaction: Record "EA Corp Card Trans";
        SecondTransaction: Record "EA Corp Card Trans";
        UnresolvedTransaction: Record "EA Corp Card Trans";
        ExpenseUser: Record "Expense User";
        Transactions: TestPage "EA Corp Card Trans List";
        StatementTransactions: TestPage "EA Corp Card Statement Trans";
    begin
        // [SCENARIO] Both transaction lists distinguish equal-named expense users and retain their numbers when a subsequent read refreshes a changed name.
        Initialize();

        // [GIVEN] Two transactions belong to different users with the same full name, and a third has no resolved card.
        FirstCorpCard.Get('CORPCARD-0001');
        SecondCorpCard.Get('CORPCARD-0002');
        ExpenseUser.Get(FirstCorpCard."Expense User No.");
        ExpenseUser.Name := 'Alex Example';
        ExpenseUser.Modify();
        ExpenseUser.Get(SecondCorpCard."Expense User No.");
        ExpenseUser.Name := 'Alex Example';
        ExpenseUser.Modify();
        CorpCardTestLib.CreateTransaction(FirstTransaction, FirstCorpCard);
        CorpCardTestLib.CreateTransaction(SecondTransaction, SecondCorpCard);
        CorpCardTestLib.CreateTransaction(UnresolvedTransaction, FirstCorpCard);
        UnresolvedTransaction."Card Id" := '';
        UnresolvedTransaction.Modify();

        // [WHEN] The transactions are shown in both lists.
        Transactions.OpenView();
        StatementTransactions.OpenView();

        // [THEN] Each linked user has the correct full name and distinct number; an unresolved card shows neither.
        AssertTransactionExpenseUser(FirstTransaction, Transactions, StatementTransactions, FirstCorpCard."Expense User No.", 'Alex Example');
        AssertTransactionExpenseUser(SecondTransaction, Transactions, StatementTransactions, SecondCorpCard."Expense User No.", 'Alex Example');
        AssertTransactionExpenseUser(UnresolvedTransaction, Transactions, StatementTransactions, '', '');

        // [WHEN] A user's name changes and both lists request a new read.
        ExpenseUser.Get(FirstCorpCard."Expense User No.");
        ExpenseUser.Name := 'Alex Updated';
        ExpenseUser.Modify();
        Transactions.Filter.SetFilter("Card Id", FirstCorpCard."Card Id");
        StatementTransactions.Filter.SetFilter("Card Id", FirstCorpCard."Card Id");

        // [THEN] Both lists show the updated name without changing the user number.
        AssertTransactionExpenseUser(FirstTransaction, Transactions, StatementTransactions, FirstCorpCard."Expense User No.", 'Alex Updated');
        Transactions.Close();
        StatementTransactions.Close();
    end;

    local procedure AssertTransactionExpenseUser(CorpCardTransaction: Record "EA Corp Card Trans"; var Transactions: TestPage "EA Corp Card Trans List"; var StatementTransactions: TestPage "EA Corp Card Statement Trans"; ExpenseUserNo: Code[20]; ExpenseUserFullName: Text[100])
    begin
        Transactions.GoToRecord(CorpCardTransaction);
        Transactions."Expense User No.".AssertEquals(ExpenseUserNo);
        Transactions."Expense User Full Name".AssertEquals(ExpenseUserFullName);
        StatementTransactions.GoToRecord(CorpCardTransaction);
        StatementTransactions."Expense User No.".AssertEquals(ExpenseUserNo);
        StatementTransactions."Expense User Full Name".AssertEquals(ExpenseUserFullName);
    end;

    local procedure Initialize()
    begin
        LibraryVariableStorage.Clear();
        CorpCardTestLib.SetEvaluationCompany(true);
        CorpCardTestLib.InitializeCorpCardData();
    end;

    local procedure SetDefaultCardProvider(ProviderCode: Code[20])
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup.Validate("Corp Card Default Provider", ProviderCode);
        ExpenseAgentSetup.Modify(true);
    end;
}
