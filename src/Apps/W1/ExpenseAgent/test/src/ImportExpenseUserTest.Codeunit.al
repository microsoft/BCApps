// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;
using Microsoft.HumanResources.Employee;
using System.Security.AccessControl;
using System.TestLibraries.Utilities;

codeunit 148316 "Import Expense User Test"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Assert";
        LibraryExpense: Codeunit "Library - Expense";
        LibraryRandom: Codeunit "Library - Random";
        LibraryTemplates: Codeunit "Library - Templates";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        NoEligibleExpenseUsersErr: Label 'There are no selected expense users eligible for employee creation.';
        EmployeesCreatedMsg: Label 'Employee creation completed for %1 expense user(s).', Comment = '%1 = number of processed expense users';
        NoAuthenticationEmailErr: Label 'Your Business Central user account is not linked to an authentication email';
        AlreadyExpenseUserErr: Label 'You are already set up as expense user %1.', Comment = '%1 = Expense User No.';
        AuthEmailTooLongErr: Label 'The authentication email of your Business Central user account is longer than %1 characters, so it cannot be used as the email of an Expense User.', Comment = '%1 = maximum length of the Expense User email';

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure AddExistingEmployeesCreatesExpenseUsersForActiveEmployees()
    var
        Employee: Record Employee;
        ExpenseUser: Record "Expense User";
        ImportExpenseUser: Codeunit "Import Expense User";
        InitialCount: Integer;
    begin
        // [SCENARIO 605142] AddExistingEmployees creates one Expense User per active Employee that is not yet linked.
        Initialize();

        // [GIVEN] No Expense Users and no active employees.
        DeleteAllActiveEmployees();
        LibraryExpense.CleanUpBeforeTesting();
        InitialCount := ExpenseUser.Count();

        // [GIVEN] Two active employees.
        CreateActiveEmployeeWithCompanyEmail(Employee);
        CreateActiveEmployeeWithCompanyEmail(Employee);

        // [WHEN] AddExistingEmployees is called without confirmation.
        LibraryVariableStorage.Enqueue('Number of expense users created');
        ImportExpenseUser.AddExistingEmployees(false);

        // [THEN] Two new Expense Users were created.
        Assert.AreEqual(InitialCount + 2, ExpenseUser.Count(), 'AddExistingEmployees should create one Expense User per active Employee.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure AddExistingEmployeesSkipsEmployeesAlreadyLinkedToExpenseUsers()
    var
        Employee: Record Employee;
        ExpenseUser: Record "Expense User";
        ImportExpenseUser: Codeunit "Import Expense User";
        InitialCount: Integer;
    begin
        // [SCENARIO 605142] AddExistingEmployees does not create a duplicate Expense User for an already-linked Employee.
        Initialize();

        // [GIVEN] An active Employee already linked to an Expense User.
        DeleteAllActiveEmployees();
        LibraryExpense.CleanUpBeforeTesting();
        CreateActiveEmployeeWithCompanyEmail(Employee);

        ExpenseUser.Init();
        ExpenseUser.Validate("No.", LibraryUtility.GenerateRandomCode(ExpenseUser.FieldNo("No."), Database::"Expense User"));
        ExpenseUser.Validate("Employee No.", Employee."No.");
        ExpenseUser.Insert(true);

        InitialCount := ExpenseUser.Count();

        // [WHEN] AddExistingEmployees is called.
        LibraryVariableStorage.Enqueue('Number of expense users created');
        ImportExpenseUser.AddExistingEmployees(false);

        // [THEN] No additional Expense User is created.
        Assert.AreEqual(InitialCount, ExpenseUser.Count(), 'Already-linked Employee must not get a second Expense User.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure AddExistingEmployeesUsesPersonalEmailWhenCompanyEmailIsEmpty()
    var
        Employee: Record Employee;
        ExpenseUser: Record "Expense User";
        ImportExpenseUser: Codeunit "Import Expense User";
        EmployeeNo: Code[20];
        PersonalEmail: Text[80];
    begin
        // [SCENARIO 605142] AddExistingEmployees uses the personal "E-Mail" when the Employee has no "Company E-Mail".
        Initialize();

        // [GIVEN] Exactly one active Employee in the system, with personal E-Mail and no Company E-Mail.
        DeleteAllActiveEmployees();
        LibraryExpense.CleanUpBeforeTesting();

        EmployeeNo := LibraryUtility.GenerateRandomCode(Employee.FieldNo("No."), Database::Employee);
        LibraryExpense.CreateEmployee(EmployeeNo);
        Employee.Get(EmployeeNo);
        PersonalEmail := CopyStr(LibraryUtility.GenerateRandomEmail(), 1, MaxStrLen(Employee."E-Mail"));
        Employee."E-Mail" := PersonalEmail;
        Employee."Company E-Mail" := '';
        Employee.Status := Employee.Status::Active;
        Employee.Modify();

        // [WHEN] AddExistingEmployees is called.
        LibraryVariableStorage.Enqueue('Number of expense users created');
        ImportExpenseUser.AddExistingEmployees(false);

        // [THEN] Exactly one Expense User exists, with the personal E-Mail.
        Assert.AreEqual(1, ExpenseUser.Count(), 'Exactly one Expense User should be created.');
        ExpenseUser.FindFirst();
        Assert.AreEqual(PersonalEmail, ExpenseUser."E-mail", 'Personal E-Mail should be used when Company E-Mail is empty.');
    end;

    [Test]
    procedure DeletingEmployeeDeletesLinkedExpenseUser()
    var
        Employee: Record Employee;
        ExpenseUser: Record "Expense User";
        InitialCount: Integer;
    begin
        // [SCENARIO 605142] When an Employee is deleted, the linked Expense User is deleted by the OnBeforeDelete subscriber.
        Initialize();

        // [GIVEN] An Employee linked to an Expense User.
        LibraryExpense.CleanUpBeforeTesting();
        InitialCount := ExpenseUser.Count();
        CreateActiveEmployeeWithCompanyEmail(Employee);

        ExpenseUser.Init();
        ExpenseUser.Validate("No.", LibraryUtility.GenerateRandomCode(ExpenseUser.FieldNo("No."), Database::"Expense User"));
        ExpenseUser.Validate("Employee No.", Employee."No.");
        ExpenseUser.Insert(true);
        Assert.AreEqual(InitialCount + 1, ExpenseUser.Count(), 'Setup: Expense User should have been created.');

        // [WHEN] The Employee is deleted.
        Employee.Delete(true);

        // [THEN] The linked Expense User is also deleted.
        Assert.AreEqual(InitialCount, ExpenseUser.Count(), 'Linked Expense User should be deleted with the Employee.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure AddExistingEmployeesAssignsDefaultApproverFromSetup()
    var
        Employee: Record Employee;
        ExpenseUser: Record "Expense User";
        ApproverExpenseUser: Record "Expense User";
        ExpenseApprovalSetup: Record "Expense Approval Setup";
        ImportExpenseUser: Codeunit "Import Expense User";
    begin
        // [SCENARIO 633650] When a Default Approver is configured, AddExistingEmployees creates an Expense Approval Setup pointing to that approver for every new Expense User.
        Initialize();

        // [GIVEN] No active employees, an approver Expense User and Expense Agent Setup with that user as Default Approver.
        DeleteAllActiveEmployees();
        LibraryExpense.CleanUpBeforeTesting();
        CreateApproverExpenseUser(ApproverExpenseUser);
        SetDefaultApproverNoOnSetup(ApproverExpenseUser."No.");

        // [GIVEN] Two active employees that are not yet linked to Expense Users.
        CreateActiveEmployeeWithCompanyEmail(Employee);
        CreateActiveEmployeeWithCompanyEmail(Employee);

        // [WHEN] AddExistingEmployees is called.
        LibraryVariableStorage.Enqueue('Number of expense users created');
        ImportExpenseUser.AddExistingEmployees(false);

        // [THEN] Each newly created Expense User has an Expense Approval Setup pointing to the Default Approver.
        ExpenseUser.SetFilter("No.", '<>%1', ApproverExpenseUser."No.");
        Assert.AreEqual(2, ExpenseUser.Count(), 'Two Expense Users should have been created for the active employees.');
        ExpenseUser.FindSet();
        repeat
            Assert.IsTrue(ExpenseApprovalSetup.Get(ExpenseUser."No."), 'Expense Approval Setup should have been created for ' + ExpenseUser."No.");
            Assert.AreEqual(ApproverExpenseUser."No.", ExpenseApprovalSetup."Approver No.", 'Approver No. on Expense Approval Setup should match the Default Approver.');
        until ExpenseUser.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure AddExistingEmployeesCreatesNoApprovalSetupWhenNoDefaultApprover()
    var
        Employee: Record Employee;
        ExpenseUser: Record "Expense User";
        ExpenseApprovalSetup: Record "Expense Approval Setup";
        ImportExpenseUser: Codeunit "Import Expense User";
    begin
        // [SCENARIO 633650] When no Default Approver is configured, AddExistingEmployees does not create any Expense Approval Setup rows.
        Initialize();

        // [GIVEN] No active employees, no Default Approver and no Expense Approval Setup rows.
        DeleteAllActiveEmployees();
        LibraryExpense.CleanUpBeforeTesting();
        SetDefaultApproverNoOnSetup('');
        ExpenseApprovalSetup.DeleteAll();

        // [GIVEN] One active employee.
        CreateActiveEmployeeWithCompanyEmail(Employee);

        // [WHEN] AddExistingEmployees is called.
        LibraryVariableStorage.Enqueue('Number of expense users created');
        ImportExpenseUser.AddExistingEmployees(false);

        // [THEN] One Expense User is created and no Expense Approval Setup row exists.
        Assert.AreEqual(1, ExpenseUser.Count(), 'Exactly one Expense User should have been created.');
        Assert.RecordIsEmpty(ExpenseApprovalSetup);
    end;

    [Test]
    procedure DeletingExpenseUserDeletesItsApprovalSetup()
    var
        ExpenseUser: Record "Expense User";
        ApproverExpenseUser: Record "Expense User";
        ExpenseApprovalSetup: Record "Expense Approval Setup";
        ExpenseUserNo: Code[20];
    begin
        // [SCENARIO 633650] Deleting an Expense User also deletes its Expense Approval Setup row.
        Initialize();

        // [GIVEN] An approver Expense User configured as Default Approver.
        CreateApproverExpenseUser(ApproverExpenseUser);
        SetDefaultApproverNoOnSetup(ApproverExpenseUser."No.");

        // [GIVEN] An Expense User which gets an Expense Approval Setup auto-created on insert.
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        ExpenseUserNo := ExpenseUser."No.";
        Assert.IsTrue(ExpenseApprovalSetup.Get(ExpenseUserNo), 'Expense Approval Setup should be auto-created on Expense User insert.');

        // [WHEN] The Expense User is deleted.
        ExpenseUser.Delete(true);

        // [THEN] The linked Expense Approval Setup row is also gone.
        Assert.IsFalse(ExpenseApprovalSetup.Get(ExpenseUserNo), 'Expense Approval Setup should be deleted together with the Expense User.');
    end;

    [Test]
    procedure SettingDefaultApproverFromBlankCreatesApprovalSetupForUsersWithoutApprover()
    var
        ExpenseUser: Record "Expense User";
        ApproverExpenseUser: Record "Expense User";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseApprovalSetup: Record "Expense Approval Setup";
    begin
        // [SCENARIO 633650] Setting the Default Approver while previously blank creates an Expense Approval Setup for every Expense User that has no approver.
        Initialize();

        // [GIVEN] An Expense User created with no Default Approver, so no approval setup exists.
        SetDefaultApproverNoOnSetup('');
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        Assert.IsFalse(ExpenseApprovalSetup.Get(ExpenseUser."No."), 'Precondition: no Expense Approval Setup should exist for the Expense User yet.');

        // [GIVEN] An approver Expense User.
        CreateApproverExpenseUser(ApproverExpenseUser);

        // [WHEN] Default Approver No. is validated from blank to the approver.
        ExpenseAgentSetup.GetRecordOnce();
        ExpenseAgentSetup.Validate("Default Approver No.", ApproverExpenseUser."No.");
        ExpenseAgentSetup.Modify();

        // [THEN] The previously approver-less Expense User has an Expense Approval Setup pointing to the new Default Approver.
        Assert.IsTrue(ExpenseApprovalSetup.Get(ExpenseUser."No."), 'Expense Approval Setup should be created for the Expense User without approver.');
        Assert.AreEqual(ApproverExpenseUser."No.", ExpenseApprovalSetup."Approver No.", 'Approver No. should be the new Default Approver.');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure ChangingDefaultApproverReassignsExistingApprovalSetupsToNewApprover()
    var
        ExpenseUser: Record "Expense User";
        FirstApprover: Record "Expense User";
        SecondApprover: Record "Expense User";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseApprovalSetup: Record "Expense Approval Setup";
    begin
        // [SCENARIO 633650] Changing the Default Approver reassigns existing Expense Approval Setup rows from the old approver to the new approver after user confirmation.
        Initialize();

        // [GIVEN] A first approver configured as Default Approver and an Expense User auto-pointing to it.
        CreateApproverExpenseUser(FirstApprover);
        SetDefaultApproverNoOnSetup(FirstApprover."No.");
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        Assert.IsTrue(ExpenseApprovalSetup.Get(ExpenseUser."No."), 'Precondition: Expense Approval Setup should exist for the Expense User.');
        Assert.AreEqual(FirstApprover."No.", ExpenseApprovalSetup."Approver No.", 'Precondition: Approver No. should be the first approver.');

        // [GIVEN] A second approver Expense User.
        CreateApproverExpenseUser(SecondApprover);

        // [WHEN] Default Approver No. is validated to the second approver and the user confirms.
        ExpenseAgentSetup.GetRecordOnce();
        ExpenseAgentSetup.Validate("Default Approver No.", SecondApprover."No.");
        ExpenseAgentSetup.Modify();

        // [THEN] The Expense Approval Setup for the existing Expense User now points to the second approver.
        ExpenseApprovalSetup.Get(ExpenseUser."No.");
        Assert.AreEqual(SecondApprover."No.", ExpenseApprovalSetup."Approver No.", 'Approver No. should have been reassigned to the new Default Approver.');
    end;

    [Test]
    procedure ImportExpenseUserSkipsDuplicateEmployeeAndContinues()
    var
        Employee: Record Employee;
        ExistingExpenseUser: Record "Expense User";
        DuplicateExpenseUser: Record "Expense User";
        ValidExpenseUser: Record "Expense User";
        ImportExpenseUser: Codeunit "Import Expense User";
    begin
        // [SCENARIO 624708] ImportExpenseUser skips an organization user whose Employee is already linked to another Expense User.
        Initialize();
        LibraryExpense.UpdateCreateEmpForExpenseUsersInAgentSetup(false);

        // [GIVEN] An active Employee "E" linked to an existing Expense User with another email.
        CreateActiveEmployeeWithCompanyEmail(Employee);
        Employee."Company E-Mail" := GenerateUniqueEmail();
        Employee.Modify();
        LibraryExpense.CreateExpenseUser(ExistingExpenseUser);
        ExistingExpenseUser."Employee No." := Employee."No.";
        ExistingExpenseUser.Validate("E-mail", GenerateUniqueEmail());
        ExistingExpenseUser.Modify(true);

        // [WHEN] An Expense User with the company email of "E" is processed first.
        DuplicateExpenseUser.Init();
        DuplicateExpenseUser.Validate("E-mail", Employee."Company E-Mail");
        DuplicateExpenseUser.Validate(Name, 'Duplicate Expense User');
        ImportExpenseUser.UpdateExpenseUser(DuplicateExpenseUser);

        // [THEN] The Expense User is skipped and no second Expense User is linked to "E".
        Assert.AreEqual('', DuplicateExpenseUser."No.", 'Duplicate Employee link must be skipped.');
        ExistingExpenseUser.Reset();
        ExistingExpenseUser.SetRange("Employee No.", Employee."No.");
        Assert.AreEqual(1, ExistingExpenseUser.Count(), 'No duplicate Expense User must be created.');

        // [WHEN] A second Expense User with an email not used by an Employee or Expense User is processed.
        ValidExpenseUser.Init();
        ValidExpenseUser.Validate("E-mail", GenerateUniqueEmail());
        ValidExpenseUser.Validate(Name, 'Valid Expense User');
        ImportExpenseUser.UpdateExpenseUser(ValidExpenseUser);

        // [THEN] Processing continues and creates the second Expense User.
        Assert.AreNotEqual('', ValidExpenseUser."No.", 'Valid Expense User must still be imported after a skipped Expense User.');
    end;

    [Test]
    procedure ImportExpenseUserSkipsEmailUsedByAnotherExpenseUserInDifferentCase()
    var
        ExistingExpenseUser: Record "Expense User";
        ExpenseUser: Record "Expense User";
        ImportExpenseUser: Codeunit "Import Expense User";
        Email: Text[80];
        ExpenseUserCount: Integer;
    begin
        // [SCENARIO 624708] ImportExpenseUser skips an organization user whose email is used by another Expense User in a different case.
        Initialize();
        LibraryExpense.UpdateCreateEmpForExpenseUsersInAgentSetup(false);

        // [GIVEN] An Expense User to import with an email in lower case.
        Email := GenerateUniqueEmail();
        ExpenseUser.Init();
        ExpenseUser.Validate("E-mail", Email);
        ExpenseUser.Validate(Name, 'Expense User');

        // [GIVEN] Another Expense User with the same email in upper case.
        LibraryExpense.CreateExpenseUser(ExistingExpenseUser);
        ExistingExpenseUser.Validate("E-mail", UpperCase(Email));
        ExistingExpenseUser.Modify(true);
        ExpenseUserCount := ExistingExpenseUser.Count();

        // [WHEN] The Expense User is processed.
        ImportExpenseUser.UpdateExpenseUser(ExpenseUser);

        // [THEN] The Expense User is skipped and no Expense User is created.
        Assert.AreEqual('', ExpenseUser."No.", 'An organization user whose email is already used must be skipped.');
        Assert.AreEqual(ExpenseUserCount, ExistingExpenseUser.Count(), 'No Expense User must be created for an email that is already used.');
    end;

    [Test]
    procedure CreateEmployeesFromExpenseUsersErrorsWhenNoEligibleSelectedUsers()
    var
        ExpenseUser: Record "Expense User";
        SelectedExpenseUsers: Record "Expense User";
    begin
        // [SCENARIO 624708] CreateEmployeesFromExpenseUsers throws when selected users are not eligible for employee creation.
        Initialize();
        LibraryExpense.UpdateCreateEmpForExpenseUsersInAgentSetup(true);

        // [GIVEN] Two Expense Users selected, both with blank email so they are ineligible.
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        ExpenseUser.Validate("Employee No.", '');
        ExpenseUser.Validate(Name, CopyStr('User ' + Format(LibraryRandom.RandIntInRange(1, 100000)), 1, MaxStrLen(ExpenseUser.Name)));
        ExpenseUser.Validate("E-mail", '');
        ExpenseUser.Modify(true);

        SelectedExpenseUsers.SetRange("No.", ExpenseUser."No.");

        // [WHEN] Bulk create employee is invoked for the selected users.
        asserterror ExpenseUser.CreateEmployeesFromExpenseUsers(SelectedExpenseUsers);

        // [THEN] The expected eligibility error is shown.
        Assert.ExpectedError(NoEligibleExpenseUsersErr);
    end;

    [Test]
    [HandlerFunctions('MessageHandler,EmployeeTemplateHandler')]
    procedure CreateEmployeesFromExpenseUsersProcessesOnlyEligibleSelectedUsers()
    var
        EligibleExpenseUser: Record "Expense User";
        IneligibleExpenseUser: Record "Expense User";
        SelectedExpenseUsers: Record "Expense User";
        EmployeeTempl: array[2] of Record "Employee Templ.";
        EligibleEmail: Text[80];
    begin
        // [SCENARIO 624708] CreateEmployeesFromExpenseUsers creates employees only for selected eligible users.
        Initialize();
        LibraryExpense.UpdateCreateEmpForExpenseUsersInAgentSetup(true);

        // [GIVEN] Template feature is enabled and the handler will select the second template.
        LibraryTemplates.EnableTemplatesFeature();
        LibraryTemplates.CreateEmployeeTemplateWithData(EmployeeTempl[1]);
        LibraryTemplates.CreateEmployeeTemplateWithData(EmployeeTempl[2]);
        LibraryVariableStorage.Enqueue(EmployeeTempl[2].Code);

        // [GIVEN] One eligible selected Expense User (blank Employee No., non-blank Name and E-mail).
        LibraryExpense.CreateExpenseUser(EligibleExpenseUser);
        EligibleExpenseUser.Validate("Employee No.", '');
        EligibleExpenseUser.Validate(Name, CopyStr('Eligible ' + Format(LibraryRandom.RandIntInRange(1, 100000)), 1, MaxStrLen(EligibleExpenseUser.Name)));
        EligibleEmail := CopyStr(LibraryUtility.GenerateRandomEmail(), 1, MaxStrLen(EligibleExpenseUser."E-mail"));
        EligibleExpenseUser.Validate("E-mail", EligibleEmail);
        EligibleExpenseUser.Modify(true);

        // [GIVEN] One selected but ineligible Expense User (blank Employee No., blank E-mail).
        LibraryExpense.CreateExpenseUser(IneligibleExpenseUser);
        IneligibleExpenseUser.Validate("Employee No.", '');
        IneligibleExpenseUser.Validate(Name, CopyStr('Ineligible ' + Format(LibraryRandom.RandIntInRange(1, 100000)), 1, MaxStrLen(IneligibleExpenseUser.Name)));
        IneligibleExpenseUser.Validate("E-mail", '');
        IneligibleExpenseUser.Modify(true);

        SelectedExpenseUsers.SetFilter("No.", '%1|%2', EligibleExpenseUser."No.", IneligibleExpenseUser."No.");

        // [WHEN] Bulk create employee is invoked.
        LibraryVariableStorage.Enqueue(StrSubstNo(EmployeesCreatedMsg, 1));
        EligibleExpenseUser.CreateEmployeesFromExpenseUsers(SelectedExpenseUsers);

        // [THEN] Only the eligible user got linked to an employee.
        EligibleExpenseUser.Get(EligibleExpenseUser."No.");
        Assert.AreNotEqual('', EligibleExpenseUser."Employee No.", 'Eligible expense user must be linked to an employee.');

        IneligibleExpenseUser.Get(IneligibleExpenseUser."No.");
        Assert.AreEqual('', IneligibleExpenseUser."Employee No.", 'Ineligible expense user must remain without an employee link.');
    end;

    [Test]
    procedure AddCurrentUserCreatesExpenseUserAndEmployee()
    var
        Employee: Record Employee;
        ExpenseUser: Record "Expense User";
        UserEmail: Text[80];
    begin
        // [SCENARIO 651134] Add myself creates an expense user and an employee from the current user's name and authentication email.
        Initialize();

        // [GIVEN] Create Employees for Expense Users is turned on and no employee template has to be selected.
        LibraryExpense.UpdateCreateEmpForExpenseUsersInAgentSetup(true);
        DeleteAllEmployeeTemplates();

        // [GIVEN] The current user has the full name "Jane Mary Doe" and an authentication email that no employee uses.
        UserEmail := GenerateEmail();
        SetCurrentUserNameAndEmail('Jane Mary Doe', UserEmail);

        // [WHEN] The current user adds themselves.
        ExpenseUser.AddCurrentUser(ExpenseUser);

        // [THEN] The expense user has the name and email of the current user.
        ExpenseUser.Get(ExpenseUser."No.");
        ExpenseUser.TestField(Name, 'Jane Mary Doe');
        ExpenseUser.TestField("E-mail", UserEmail);

        // [THEN] A new employee with the same name and company email is linked to the expense user.
        Employee.Get(ExpenseUser."Employee No.");
        Employee.TestField("First Name", 'Jane');
        Employee.TestField("Last Name", 'Doe');
        Employee.TestField("Company E-Mail", UserEmail);
    end;

    [Test]
    [HandlerFunctions('EmployeeTemplateHandler')]
    procedure AddCurrentUserCreatesEmployeeFromSelectedTemplate()
    var
        ExpenseUser: Record "Expense User";
        EmployeeTempl: array[2] of Record "Employee Templ.";
    begin
        // [SCENARIO 651134] Add myself lets the user select the employee template when several templates exist.
        Initialize();
        LibraryExpense.UpdateCreateEmpForExpenseUsersInAgentSetup(true);

        // [GIVEN] Two employee templates, and the second one is selected.
        LibraryTemplates.EnableTemplatesFeature();
        DeleteAllEmployeeTemplates();
        LibraryTemplates.CreateEmployeeTemplateWithData(EmployeeTempl[1]);
        LibraryTemplates.CreateEmployeeTemplateWithData(EmployeeTempl[2]);
        LibraryVariableStorage.Enqueue(EmployeeTempl[2].Code);

        // [GIVEN] The current user has an authentication email that no employee uses.
        SetCurrentUserNameAndEmail('Current User', GenerateEmail());

        // [WHEN] The current user adds themselves.
        ExpenseUser.AddCurrentUser(ExpenseUser);

        // [THEN] The template selection opens, and the created employee is linked to the expense user.
        ExpenseUser.Get(ExpenseUser."No.");
        Assert.AreNotEqual('', ExpenseUser."Employee No.", 'An employee must be created and linked to the expense user.');
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure AddCurrentUserLinksEmployeeWithSameEmail()
    var
        Employee: Record Employee;
        ExpenseUser: Record "Expense User";
        EmployeeCount: Integer;
    begin
        // [SCENARIO 651134] Add myself links the employee whose company email matches the current user's authentication email instead of creating one.
        Initialize();
        LibraryExpense.UpdateCreateEmpForExpenseUsersInAgentSetup(true);

        // [GIVEN] An employee "E" whose company email is the current user's authentication email.
        CreateActiveEmployeeWithCompanyEmail(Employee);
        Employee."Company E-Mail" := GenerateEmail();
        Employee.Modify();
        SetCurrentUserNameAndEmail('Current User', Employee."Company E-Mail");
        EmployeeCount := Employee.Count();

        // [WHEN] The current user adds themselves and confirms that the name is taken from "E".
        ExpenseUser.AddCurrentUser(ExpenseUser);

        // [THEN] The expense user is linked to "E", and no employee is created.
        ExpenseUser.Get(ExpenseUser."No.");
        ExpenseUser.TestField("Employee No.", Employee."No.");
        Assert.AreEqual(EmployeeCount, Employee.Count(), 'No employee must be created when one with the same email exists.');
    end;

    [Test]
    procedure AddCurrentUserDoesNotCreateEmployeeWhenTurnedOff()
    var
        Employee: Record Employee;
        ExpenseUser: Record "Expense User";
        EmployeeCount: Integer;
    begin
        // [SCENARIO 651134] Add myself does not create an employee when Create Employees for Expense Users is turned off.
        Initialize();

        // [GIVEN] Create Employees for Expense Users is turned off and no employee uses the current user's authentication email.
        LibraryExpense.UpdateCreateEmpForExpenseUsersInAgentSetup(false);
        SetCurrentUserNameAndEmail('Current User', GenerateEmail());
        EmployeeCount := Employee.Count();

        // [WHEN] The current user adds themselves.
        ExpenseUser.AddCurrentUser(ExpenseUser);

        // [THEN] The expense user is created without an employee, and no employee is created.
        ExpenseUser.Get(ExpenseUser."No.");
        ExpenseUser.TestField("Employee No.", '');
        Assert.AreEqual(EmployeeCount, Employee.Count(), 'No employee must be created when Create Employees for Expense Users is turned off.');
    end;

    [Test]
    procedure AddCurrentUserFailsWhenAlreadyExpenseUser()
    var
        ExistingExpenseUser: Record "Expense User";
        ExpenseUser: Record "Expense User";
        UserEmail: Text[80];
    begin
        // [SCENARIO 651134] Add myself fails when an expense user exists with the current user's email in a different case.
        Initialize();

        // [GIVEN] An expense user "X" whose email is the current user's authentication email in upper case.
        UserEmail := GenerateEmail();
        SetCurrentUserNameAndEmail('Current User', UserEmail);
        LibraryExpense.CreateExpenseUser(ExistingExpenseUser);
        ExistingExpenseUser.Validate("E-mail", UpperCase(UserEmail));
        ExistingExpenseUser.Modify(true);

        // [WHEN] The current user adds themselves.
        asserterror ExpenseUser.AddCurrentUser(ExpenseUser);

        // [THEN] An error states that the current user is already expense user "X".
        Assert.ExpectedError(StrSubstNo(AlreadyExpenseUserErr, ExistingExpenseUser."No."));
    end;

    [Test]
    procedure AddMyselfIsDisabledWhenAlreadyExpenseUser()
    var
        ExpenseUser: Record "Expense User";
        ExpenseUsers: TestPage "Expense Users";
        UserEmail: Text[80];
    begin
        // [SCENARIO 651134] The Add myself action is enabled only while the current user has no expense user.
        Initialize();

        // [GIVEN] An expense user "X" with another email than the current user's authentication email.
        UserEmail := GenerateEmail();
        SetCurrentUserNameAndEmail('Current User', UserEmail);
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        ExpenseUser.Validate("E-mail", GenerateEmail());
        ExpenseUser.Modify(true);

        // [WHEN] The Expense Users page is opened.
        // [THEN] Add myself is enabled.
        ExpenseUsers.OpenView();
        Assert.IsTrue(ExpenseUsers.AddMyself.Enabled(), 'Add myself must be enabled when the current user has no expense user.');
        ExpenseUsers.Close();

        // [WHEN] The email of "X" is changed to the current user's authentication email in upper case, and the page is opened again.
        ExpenseUser.Validate("E-mail", UpperCase(UserEmail));
        ExpenseUser.Modify(true);
        ExpenseUsers.OpenView();

        // [THEN] Add myself is disabled.
        Assert.IsFalse(ExpenseUsers.AddMyself.Enabled(), 'Add myself must be disabled when the current user already has an expense user.');
        ExpenseUsers.Close();
    end;

    [Test]
    procedure AddCurrentUserFailsWithoutAuthenticationEmail()
    var
        ExpenseUser: Record "Expense User";
    begin
        // [SCENARIO 651134] Add myself fails when the current user has no authentication email.
        Initialize();

        // [GIVEN] The current user has no authentication email.
        SetCurrentUserNameAndEmail('Current User', '');

        // [WHEN] The current user adds themselves.
        asserterror ExpenseUser.AddCurrentUser(ExpenseUser);

        // [THEN] An error asks to set the authentication email.
        Assert.ExpectedError(NoAuthenticationEmailErr);
    end;

    [Test]
    procedure AddCurrentUserFailsWhenAuthenticationEmailIsTooLong()
    var
        ExpenseUser: Record "Expense User";
        LongEmail: Text[250];
    begin
        // [SCENARIO 651134] Add myself fails instead of saving a shortened email when the authentication email is longer than the expense user email.
        Initialize();

        // [GIVEN] The current user has an authentication email that is longer than the expense user email field.
        LongEmail := CopyStr(PadStr('', MaxStrLen(ExpenseUser."E-mail"), 'a') + GenerateEmail(), 1, MaxStrLen(LongEmail));
        SetCurrentUserNameAndEmail('Current User', LongEmail);

        // [WHEN] The current user adds themselves.
        asserterror ExpenseUser.AddCurrentUser(ExpenseUser);

        // [THEN] An error states that the authentication email is too long.
        Assert.ExpectedError(StrSubstNo(AuthEmailTooLongErr, MaxStrLen(ExpenseUser."E-mail")));
    end;

    local procedure SetCurrentUserNameAndEmail(FullName: Text[80]; AuthenticationEmail: Text[250])
    var
        User: Record User;
    begin
        User.Get(UserSecurityId());
        User."Full Name" := FullName;
        User."Authentication Email" := AuthenticationEmail;
        User.Modify();
    end;

    local procedure GenerateEmail(): Text[80]
    begin
        // Random emails from Library - Utility repeat across tests, and employees from earlier tests in this codeunit are kept.
        exit(CopyStr(DelChr(LowerCase(Format(CreateGuid())), '=', '{}-') + '@test.local', 1, 80));
    end;

    local procedure DeleteAllEmployeeTemplates()
    var
        EmployeeTempl: Record "Employee Templ.";
    begin
        EmployeeTempl.DeleteAll();
    end;

    local procedure CreateApproverExpenseUser(var ApproverExpenseUser: Record "Expense User")
    begin
        LibraryExpense.CreateExpenseUser(ApproverExpenseUser);
        ApproverExpenseUser."Can Approve" := true;
        ApproverExpenseUser."Unlimited Approval" := true;
        ApproverExpenseUser."Entra Id" := CreateGuid();
        ApproverExpenseUser.Modify(false);
    end;

    local procedure SetDefaultApproverNoOnSetup(DefaultApproverNo: Code[20])
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        ExpenseAgentSetup.GetRecordOnce();
        ExpenseAgentSetup."Default Approver No." := DefaultApproverNo;
        ExpenseAgentSetup.Modify();
    end;

    local procedure CreateActiveEmployeeWithCompanyEmail(var Employee: Record Employee)
    var
        EmployeeNo: Code[20];
    begin
        EmployeeNo := LibraryUtility.GenerateRandomCode(Employee.FieldNo("No."), Database::Employee);
        LibraryExpense.CreateEmployee(EmployeeNo);
        Employee.Get(EmployeeNo);
        Employee."First Name" := CopyStr('First' + Format(LibraryRandom.RandIntInRange(1, 100000)), 1, MaxStrLen(Employee."First Name"));
        Employee."Last Name" := CopyStr('Last' + Format(LibraryRandom.RandIntInRange(1, 100000)), 1, MaxStrLen(Employee."Last Name"));
        Employee."Company E-Mail" := CopyStr(LibraryUtility.GenerateRandomEmail(), 1, MaxStrLen(Employee."Company E-Mail"));
        Employee.Status := Employee.Status::Active;
        Employee.Modify();
    end;

    local procedure DeleteAllActiveEmployees()
    var
        Employee: Record Employee;
    begin
        Employee.SetRange(Status, Employee.Status::Active);
        if Employee.FindSet() then
            Employee.DeleteAll(true);
    end;

    local procedure GenerateUniqueEmail(): Text[80]
    begin
        // Random emails from Library - Utility repeat across tests, and employees from earlier tests in this codeunit are kept.
        exit(CopyStr(DelChr(LowerCase(Format(CreateGuid())), '=', '{}-') + '@test.local', 1, 80));
    end;

    local procedure Initialize()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseApprovalSetup: Record "Expense Approval Setup";
    begin
        if ExpenseAgentSetup.Get() and (ExpenseAgentSetup."Default Approver No." <> '') then begin
            ExpenseAgentSetup."Default Approver No." := '';
            ExpenseAgentSetup.Modify();
        end;
        ExpenseApprovalSetup.DeleteAll();
        LibraryExpense.CleanUpBeforeTesting();
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
    end;

    [MessageHandler]
    procedure MessageHandler(Msg: Text[1024])
    begin
        Assert.ExpectedMessage(LibraryVariableStorage.DequeueText(), Msg);
    end;

    [ConfirmHandler]
    procedure ConfirmHandlerYes(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [ModalPageHandler]
    procedure EmployeeTemplateHandler(var EmployeeTemplateList: Page "Select Employee Templ. List"; var Reply: Action)
    var
        EmployeeTemplate: Record "Employee Templ.";
    begin
        EmployeeTemplate.Get(LibraryVariableStorage.DequeueText());
        EmployeeTemplateList.SetRecord(EmployeeTemplate);
        Reply := Action::LookupOK;
    end;
}
