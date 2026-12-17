codeunit 134979 "Reminder Automation Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    local procedure Initialize()
    var
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
        CreateRemindersSetup: Record "Create Reminders Setup";
        IssueReminderSetup: Record "Issue Reminders Setup";
        SendRemindersSetup: Record "Send Reminders Setup";
        ReminderActionGroup: Record "Reminder Action Group";
    begin
        LibraryVariableStorage.Clear();
        ReminderActionGroup.DeleteAll(true);
        CreateRemindersSetup.DeleteAll(true);
        IssueReminderSetup.DeleteAll(true);
        SendRemindersSetup.DeleteAll(true);

        if IsInitialized then
            exit;

        if not SalesReceivablesSetup.Get() then
            SalesReceivablesSetup.Insert();

        SalesReceivablesSetup."Posting Date Check on Posting" := false;
        SalesReceivablesSetup.Modify();
        Commit();
        IsInitialized := true;
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,CreateRemindersSetupModalPageHandler')]
    [Test]
    procedure TestSetupCreateReminder()
    var
        ReminderAutomationCard: TestPage "Reminder Automation Card";
        ReminderActionCode: Code[50];
    begin
        // [GIVEN] System with no reminders
        Initialize();

        // [WHEN] User creates a reminder automation group with a create action        
        ReminderActionCode := CreateReminderAutomationWithCreateAction(ReminderAutomationCard);

        // [THEN] The UI is updated correctly
        ReminderAutomationCard.ReminderActionsPart.First();
        Assert.AreEqual(Format(Enum::"Reminder Action"::"Create Reminder"), ReminderAutomationCard.ReminderActionsPart.ActionType.Value(), 'Wrong reminder action type created');
        Assert.AreEqual(ReminderActionCode, ReminderAutomationCard.ReminderActionsPart.Code.Value(), 'Wrong code was set');

        // [THEN] The reminder automation group is created with correct tables
        VerifySetupRecordForCreateAction(ReminderAutomationCard.Code.Value());
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,CreateRemindersSetupModalPageHandler')]
    [Test]
    procedure TestDeleteCreateReminderSetup()
    var
        ReminderAction: Record "Reminder Action";
        CreateRemindersSetup: Record "Create Reminders Setup";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
    begin
        Initialize();

        // [GIVEN] A reminder automation group with a create action        
        CreateReminderAutomationWithCreateAction(ReminderAutomationCard);
        VerifySetupRecordForCreateAction(ReminderAutomationCard.Code.Value());

        // [WHEN] User deletes the reminder automation group
        ReminderAutomationCard.ReminderActionsPart.First();
        ReminderAutomationCard.ReminderActionsPart.Delete.Invoke();

        // [THEN] The reminder action is deleted
        ReminderAction.SetRange("Reminder Action Group Code", ReminderAutomationCard.Code.Value());
        Assert.IsTrue(ReminderAction.IsEmpty(), 'The reminder action was not deleted');
        Assert.IsTrue(CreateRemindersSetup.IsEmpty(), 'The setup record was not deleted');
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,CreateRemindersSetupModalPageHandler,SelectRemTermsAutomationHandler')]
    [Test]
    procedure TestCreateReminderAutomationCreatesEntries()
    var
        Customer: Record Customer;
        ReminderTerms: Record "Reminder Terms";
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
        ReminderAutomationJob: Codeunit "Reminders Automation Job";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
        NumberOfOverdueEntries: Integer;
        ExpectedReminderLevel: Integer;
    begin
        Initialize();

        // [GIVEN] A customer with overdue entries
        CreateReminderTermsWithLevels(ReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));
        NumberOfOverdueEntries := Any.IntegerInRange(2, 5);
        CreateCustomerWithOverdueEntries(Customer, ReminderTerms, NumberOfOverdueEntries);

        // [GIVEN] A reminder automation group with a create action        
        CreateReminderAutomationWithCreateAction(ReminderAutomationCard, ReminderTerms);
        ReminderActionGroup.Get(ReminderAutomationCard.Code.Value());

        // [WHEN] User runs the reminder automation
        JobQueueEntry := CreateTestJobQueueEntry(ReminderActionGroup);
        ReminderAutomationJob.Run(JobQueueEntry);

        // [THEN] The reminder automation creates draft reminders
        VerifyJobWasSuccesfull(ReminderActionGroup);
        ExpectedReminderLevel := 0;
        VerifyDraftRemindersCreatedForCustomer(Customer, ExpectedReminderLevel, NumberOfOverdueEntries);
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,CreateRemindersSetupModalPageHandler,SelectRemTermsAutomationHandler')]
    [Test]
    procedure TestCreateReminderAutomationDoesNotCreateEntries()
    var
        Customer: Record Customer;
        ReminderTerms: Record "Reminder Terms";
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
        ReminderHeader: Record "Reminder Header";
        ReminderAutomationJob: Codeunit "Reminders Automation Job";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
        NumberOfOverdueEntries: Integer;
    begin
        Initialize();

        // [GIVEN] A customer with all entries paid
        NumberOfOverdueEntries := Any.IntegerInRange(2, 5);
        CreateReminderTermsWithLevels(ReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));
        CreateCustomerWithPaidOverdueEntries(Customer, ReminderTerms, NumberOfOverdueEntries);

        // [GIVEN] A reminder automation group with a create action        
        CreateReminderAutomationWithCreateAction(ReminderAutomationCard, ReminderTerms);
        ReminderActionGroup.Get(ReminderAutomationCard.Code.Value());

        // [WHEN] User runs the reminder automation
        JobQueueEntry := CreateTestJobQueueEntry(ReminderActionGroup);
        ReminderAutomationJob.Run(JobQueueEntry);

        // [THEN] The reminder automation will not create any entries
        VerifyJobWasSuccesfull(ReminderActionGroup);
        ReminderHeader.SetRange("Customer No.", Customer."No.");
        Assert.IsTrue(ReminderHeader.IsEmpty(), 'The reminder automation created reminders for a customer with no overdue entries');
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,CreateRemindersSetupModalPageHandler,SelectRemTermsAutomationHandler')]
    [Test]
    procedure TestCreateReminderAutomationExcludesEntriesFromOtherPaymentTerms()
    var
        Customer: Record Customer;
        ReminderTerms: Record "Reminder Terms";
        CustomerReminderTerms: Record "Reminder Terms";
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
        ReminderHeader: Record "Reminder Header";
        ReminderAutomationJob: Codeunit "Reminders Automation Job";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
        NumberOfOverdueEntries: Integer;
    begin
        Initialize();

        // [GIVEN] A customer with overdue entries
        NumberOfOverdueEntries := Any.IntegerInRange(2, 5);
        CreateReminderTermsWithLevels(CustomerReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));
        CreateCustomerWithOverdueEntries(Customer, CustomerReminderTerms, NumberOfOverdueEntries);

        // [GIVEN] A reminder automation group with a create action that does not apply to the customer
        CreateReminderTermsWithLevels(ReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));
        CreateReminderAutomationWithCreateAction(ReminderAutomationCard, ReminderTerms);
        ReminderActionGroup.Get(ReminderAutomationCard.Code.Value());

        // [WHEN] User runs the reminder automation
        JobQueueEntry := CreateTestJobQueueEntry(ReminderActionGroup);
        ReminderAutomationJob.Run(JobQueueEntry);

        // [THEN] The reminder automation will not create any entries
        VerifyJobWasSuccesfull(ReminderActionGroup);
        ReminderHeader.SetRange("Customer No.", Customer."No.");
        Assert.IsTrue(ReminderHeader.IsEmpty(), 'The reminder automation created reminders for a customer with no overdue entries');
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,CreateRemindersSetupModalPageHandler,SelectRemTermsAutomationHandler')]
    [Test]
    procedure TestCreateReminderAutomationRunTwice()
    var
        Customer: Record Customer;
        ReminderTerms: Record "Reminder Terms";
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
        ReminderAutomationJob: Codeunit "Reminders Automation Job";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
        NumberOfOverdueEntries: Integer;
        ExpectedReminderLevel: Integer;
        LastLogID: Integer;
    begin
        Initialize();

        // [GIVEN] A customer with overdue entries
        CreateReminderTermsWithLevels(ReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));
        NumberOfOverdueEntries := Any.IntegerInRange(2, 5);
        CreateCustomerWithOverdueEntries(Customer, ReminderTerms, NumberOfOverdueEntries);

        // [GIVEN] A reminder automation group with a create action        
        CreateReminderAutomationWithCreateAction(ReminderAutomationCard, ReminderTerms);
        ReminderActionGroup.Get(ReminderAutomationCard.Code.Value());

        // [GIVEN] User runs the reminder automation
        JobQueueEntry := CreateTestJobQueueEntry(ReminderActionGroup);
        ReminderAutomationJob.Run(JobQueueEntry);

        // [THEN] The reminder automation creates draft reminders
        LastLogID := VerifyJobWasSuccesfull(ReminderActionGroup);
        ExpectedReminderLevel := 0;
        VerifyDraftRemindersCreatedForCustomer(Customer, ExpectedReminderLevel, NumberOfOverdueEntries);

        // [WHEN] User runs the reminder automation again
        if JobQueueEntry.Find() then
            JobQueueEntry.Delete();

        JobQueueEntry := CreateTestJobQueueEntry(ReminderActionGroup);
        ReminderAutomationJob.Run(JobQueueEntry);

        // [THEN] The reminder automation updates the draft reminders
        VerifyJobWasSuccesfull(ReminderActionGroup, LastLogID);
        VerifyDraftRemindersCreatedForCustomer(Customer, ExpectedReminderLevel, NumberOfOverdueEntries);
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,CreateRemindersSetupModalPageHandler,SelectRemTermsAutomationHandler')]
    [Test]
    procedure TestCreateReminderAutomationCreatesEntriesForMultipleCustomers()
    var
        FirstCustomer: Record Customer;
        SecondCustomer: Record Customer;
        ReminderTerms: Record "Reminder Terms";
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
        ReminderAutomationJob: Codeunit "Reminders Automation Job";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
        NumberOfOverdueEntries: Integer;
        ExpectedReminderLevel: Integer;
    begin
        Initialize();

        // [GIVEN] A customer with overdue entries
        CreateReminderTermsWithLevels(ReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));
        NumberOfOverdueEntries := Any.IntegerInRange(2, 5);
        CreateCustomerWithOverdueEntries(FirstCustomer, ReminderTerms, NumberOfOverdueEntries);
        CreateCustomerWithOverdueEntries(SecondCustomer, ReminderTerms, NumberOfOverdueEntries);

        // [GIVEN] A reminder automation group with a create action        
        CreateReminderAutomationWithCreateAction(ReminderAutomationCard, ReminderTerms);
        ReminderActionGroup.Get(ReminderAutomationCard.Code.Value());

        // [WHEN] User runs the reminder automation
        JobQueueEntry := CreateTestJobQueueEntry(ReminderActionGroup);
        ReminderAutomationJob.Run(JobQueueEntry);

        // [THEN] The reminder automation creates draft reminders
        VerifyJobWasSuccesfull(ReminderActionGroup);
        ExpectedReminderLevel := 0;
        VerifyDraftRemindersCreatedForCustomer(FirstCustomer, ExpectedReminderLevel, NumberOfOverdueEntries);
        VerifyDraftRemindersCreatedForCustomer(SecondCustomer, ExpectedReminderLevel, NumberOfOverdueEntries);
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,CreateRemindersSetupModalPageHandler,SelectRemTermsAutomationHandler')]
    [Test]
    procedure TestCreateRemindersAutomationIsAbleToCreateMissingRemindersAfterBeingStoppedByError()
    var
        FirstCustomer: Record Customer;
        SecondCustomer: Record Customer;
        ReminderHeader: Record "Reminder Header";
        ReminderTerms: Record "Reminder Terms";
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
        ReminderAutomationJob: Codeunit "Reminders Automation Job";
        ReminderAutomationMock: Codeunit "Reminder Automation Mock";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
        NumberOfOverdueEntries: Integer;
        ExpectedReminderLevel: Integer;
    begin
        Initialize();

        // [GIVEN] A customer with overdue entries
        CreateReminderTermsWithLevels(ReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));
        NumberOfOverdueEntries := Any.IntegerInRange(2, 5);
        CreateCustomerWithOverdueEntries(FirstCustomer, ReminderTerms, NumberOfOverdueEntries);
        CreateCustomerWithOverdueEntries(SecondCustomer, ReminderTerms, NumberOfOverdueEntries);

        // [GIVEN] A reminder automation group with a create action        
        CreateReminderAutomationWithCreateAction(ReminderAutomationCard, ReminderTerms);
        ReminderActionGroup.Get(ReminderAutomationCard.Code.Value());

        // [WHEN] An error is thrown after creating the reminders is done for first customer
        ReminderAutomationMock.SetBlockCreateAutomation(true);
        ReminderAutomationMock.SetErrorForLastRecordUpdated(FirstCustomer.RecordId);
        BindSubscription(ReminderAutomationMock);
        JobQueueEntry := CreateTestJobQueueEntry(ReminderActionGroup);

        // Test cannot use the isolated events because it runs in a single transaction so we must assert error
        Commit();
        asserterror ReminderAutomationJob.Run(JobQueueEntry);
        ClearLastError();
        UnbindSubscription(ReminderAutomationMock);

        // [THEN] The reminder automation creates draft reminders only for the first customer
        ExpectedReminderLevel := 0;
        VerifyDraftRemindersCreatedForCustomer(FirstCustomer, ExpectedReminderLevel, NumberOfOverdueEntries);
        ReminderHeader.SetRange("Customer No.", SecondCustomer."No.");
        Assert.IsTrue(ReminderHeader.IsEmpty(), 'The reminder automation created reminders for the second customer');

        // [WHEN] We run the job again
        ReminderAutomationJob.Run(JobQueueEntry);

        // [THEN] The reminder automation creates draft reminders only for the second customer, first customer reminder is not affected
        VerifyDraftRemindersCreatedForCustomer(FirstCustomer, ExpectedReminderLevel, NumberOfOverdueEntries);
        VerifyDraftRemindersCreatedForCustomer(SecondCustomer, ExpectedReminderLevel, NumberOfOverdueEntries);
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,IssueRemindersSetupModalPageHandler')]
    [Test]
    procedure TestSetupIssueReminder()
    var
        ReminderTerms: Record "Reminder Terms";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
        ReminderActionCode: Code[50];
    begin
        // [GIVEN] System with no reminders
        Initialize();

        // [WHEN] User creates a reminder automation group with a issue action        
        ReminderActionCode := CreateReminderAutomationWithIssueAction(ReminderAutomationCard, ReminderTerms);

        // [THEN] The UI is updated correctly
        ReminderAutomationCard.ReminderActionsPart.First();
        Assert.AreEqual(Format(Enum::"Reminder Action"::"Issue Reminder"), ReminderAutomationCard.ReminderActionsPart.ActionType.Value(), 'Wrong reminder action type created');
        Assert.AreEqual(ReminderActionCode, ReminderAutomationCard.ReminderActionsPart.Code.Value(), 'Wrong code was set');

        // [THEN] The reminder automation group is created with correct tables
        VerifySetupRecordForIssueAction(ReminderAutomationCard.Code.Value());
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,IssueRemindersSetupModalPageHandler')]
    [Test]
    procedure TestDeleteIssueReminderSetup()
    var
        ReminderTerms: Record "Reminder Terms";
        ReminderAction: Record "Reminder Action";
        IssueRemindersSetup: Record "Issue Reminders Setup";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
    begin
        Initialize();

        // [GIVEN] A reminder automation group with a create action        
        CreateReminderAutomationWithIssueAction(ReminderAutomationCard, ReminderTerms);
        VerifySetupRecordForIssueAction(ReminderAutomationCard.Code.Value());

        // [WHEN] User deletes the reminder automation group
        ReminderAutomationCard.ReminderActionsPart.First();
        ReminderAutomationCard.ReminderActionsPart.Delete.Invoke();

        // [THEN] The reminder action is deleted
        ReminderAction.SetRange("Reminder Action Group Code", ReminderAutomationCard.Code.Value());
        Assert.IsTrue(ReminderAction.IsEmpty(), 'The reminder action was not deleted');
        Assert.IsTrue(IssueRemindersSetup.IsEmpty(), 'The setup record was not deleted');
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,CreateRemindersSetupModalPageHandler,IssueRemindersSetupModalPageHandler,SelectRemTermsAutomationHandler')]
    [Test]
    procedure TestIssueReminderAutomation()
    var
        Customer: Record Customer;
        ReminderTerms: Record "Reminder Terms";
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
        ReminderAutomationJob: Codeunit "Reminders Automation Job";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
        NumberOfOverdueEntries: Integer;
        ExpectedReminderLevel: Integer;
    begin
        Initialize();

        // [GIVEN] A customer with overdue entries
        CreateReminderTermsWithLevels(ReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));
        NumberOfOverdueEntries := Any.IntegerInRange(2, 5);
        CreateCustomerWithOverdueEntries(Customer, ReminderTerms, NumberOfOverdueEntries);

        // [GIVEN] A reminder automation group with a create and issue action        
        CreateReminderAutomationGroupViaUI(ReminderAutomationCard, ReminderTerms);
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Create Reminder");
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Issue Reminder");

        ReminderActionGroup.Get(ReminderAutomationCard.Code.Value());

        // [WHEN] User runs the reminder automation
        JobQueueEntry := CreateTestJobQueueEntry(ReminderActionGroup);
        ReminderAutomationJob.Run(JobQueueEntry);

        // [THEN] The reminder automation creates Issued reminders
        VerifyJobWasSuccesfull(ReminderActionGroup);
        ExpectedReminderLevel := 0;
        VerifyIssuedRemindersCreatedForCustomer(Customer, ExpectedReminderLevel, NumberOfOverdueEntries);
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,CreateRemindersSetupModalPageHandler,IssueRemindersSetupModalPageHandler,SelectRemTermsAutomationHandler')]
    [Test]
    procedure TestIssueReminderAutomationMultipleCustomers()
    var
        FirstCustomer: Record Customer;
        SecondCustomer: Record Customer;
        ReminderTerms: Record "Reminder Terms";
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
        ReminderAutomationJob: Codeunit "Reminders Automation Job";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
        NumberOfOverdueEntries: Integer;
        ExpectedReminderLevel: Integer;
    begin
        Initialize();

        // [GIVEN] A customer with overdue entries
        CreateReminderTermsWithLevels(ReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));
        NumberOfOverdueEntries := Any.IntegerInRange(2, 5);
        CreateCustomerWithOverdueEntries(FirstCustomer, ReminderTerms, NumberOfOverdueEntries);
        CreateCustomerWithOverdueEntries(SecondCustomer, ReminderTerms, NumberOfOverdueEntries);

        // [GIVEN] A reminder automation group with a create and issue action        
        CreateReminderAutomationGroupViaUI(ReminderAutomationCard, ReminderTerms);
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Create Reminder");
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Issue Reminder");

        ReminderActionGroup.Get(ReminderAutomationCard.Code.Value());

        // [WHEN] User runs the reminder automation
        JobQueueEntry := CreateTestJobQueueEntry(ReminderActionGroup);
        ReminderAutomationJob.Run(JobQueueEntry);

        // [THEN] The reminder automation creates Issued reminders
        VerifyJobWasSuccesfull(ReminderActionGroup);
        ExpectedReminderLevel := 0;
        VerifyIssuedRemindersCreatedForCustomer(FirstCustomer, ExpectedReminderLevel, NumberOfOverdueEntries);
        VerifyIssuedRemindersCreatedForCustomer(SecondCustomer, ExpectedReminderLevel, NumberOfOverdueEntries);
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,CreateRemindersSetupModalPageHandler,IssueRemindersSetupModalPageHandler,SelectRemTermsAutomationHandler')]
    [Test]
    procedure TestIssueReminderAutomationExcludesEntriesFromOtherPaymentTerms()
    var
        Customer: Record Customer;
        ReminderTerms: Record "Reminder Terms";
        CustomerReminderTerms: Record "Reminder Terms";
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
        IssuedReminderHeader: Record "Issued Reminder Header";
        ReminderAutomationJob: Codeunit "Reminders Automation Job";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
        NumberOfOverdueEntries: Integer;
    begin
        Initialize();

        // [GIVEN] A customer with overdue entries
        NumberOfOverdueEntries := Any.IntegerInRange(2, 5);
        CreateReminderTermsWithLevels(CustomerReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));
        CreateCustomerWithOverdueEntries(Customer, CustomerReminderTerms, NumberOfOverdueEntries);

        // [GIVEN] A reminder automation group with a create action that applies to the customer
        CreateReminderTermsWithLevels(ReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));
        CreateReminderAutomationWithCreateAction(ReminderAutomationCard, CustomerReminderTerms);
        ReminderAutomationCard.Close();

        // [GIVEN] A reminder automation group with an issue action that does not apply to the customer
        CreateReminderAutomationWithIssueAction(ReminderAutomationCard, ReminderTerms);
        ReminderActionGroup.Get(ReminderAutomationCard.Code.Value());

        // [WHEN] User runs the issue reminder automation
        JobQueueEntry := CreateTestJobQueueEntry(ReminderActionGroup);
        ReminderAutomationJob.Run(JobQueueEntry);

        // [THEN] The reminder automation will not create any entries
        VerifyJobWasSuccesfull(ReminderActionGroup);
        IssuedReminderHeader.SetRange("Customer No.", Customer."No.");
        Assert.IsTrue(IssuedReminderHeader.IsEmpty(), 'The reminder automation created issued reminders for a customer outside of the reminder terms filter.');
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,CreateRemindersSetupModalPageHandler,IssueRemindersSetupModalPageHandler,SelectRemTermsAutomationHandler')]
    [Test]
    procedure TestIssueReminderAutomationRunTwice()
    var
        Customer: Record Customer;
        CustomerReminderTerms: Record "Reminder Terms";
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
        ReminderAutomationJob: Codeunit "Reminders Automation Job";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
        NumberOfOverdueEntries: Integer;
    begin
        Initialize();

        // [GIVEN] A customer with overdue entries
        NumberOfOverdueEntries := Any.IntegerInRange(2, 5);
        CreateReminderTermsWithLevels(CustomerReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));
        CreateCustomerWithOverdueEntries(Customer, CustomerReminderTerms, NumberOfOverdueEntries);

        // [GIVEN] A reminder automation group with a create action that applies to the customer
        CreateReminderAutomationWithCreateAction(ReminderAutomationCard, CustomerReminderTerms);
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Issue Reminder");

        // [GIVEN] A reminder automation group with an issue action that applies to the customer
        ReminderActionGroup.Get(ReminderAutomationCard.Code.Value());

        // [GIVEN] User runs the issue reminder automation
        JobQueueEntry := CreateTestJobQueueEntry(ReminderActionGroup);
        ReminderAutomationJob.Run(JobQueueEntry);

        // [THEN] The reminder automation creates issued reminders
        VerifyIssuedRemindersCreatedForCustomer(Customer, 0, NumberOfOverdueEntries);

        // [WHEN] User runs the issue reminder automation again
        if JobQueueEntry.Find() then
            JobQueueEntry.Delete();

        JobQueueEntry := CreateTestJobQueueEntry(ReminderActionGroup);
        ReminderAutomationJob.Run(JobQueueEntry);

        // [THEN] The reminder automation will not create any additional entries and issued entries will stay the same
        VerifyIssuedRemindersCreatedForCustomer(Customer, 0, NumberOfOverdueEntries);
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,SendRemindersSetupModalPageHandler')]
    [Test]
    procedure TestSetupEmailReminder()
    var
        DummyReminderTerms: Record "Reminder Terms";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
        ReminderActionCode: Code[50];
    begin
        // [GIVEN] System with no reminders
        Initialize();

        // [WHEN] User creates a reminder automation group with a send action        
        CreateReminderAutomationGroupViaUI(ReminderAutomationCard, DummyReminderTerms);
        ReminderActionCode := CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Send Reminder");

        // [THEN] The UI is updated correctly
        ReminderAutomationCard.ReminderActionsPart.First();
        Assert.AreEqual(Format(Enum::"Reminder Action"::"Send Reminder"), ReminderAutomationCard.ReminderActionsPart.ActionType.Value(), 'Wrong reminder action type created');
        Assert.AreEqual(ReminderActionCode, ReminderAutomationCard.ReminderActionsPart.Code.Value(), 'Wrong code was set');

        // [THEN] The reminder automation group is created with correct tables
        VerifySetupRecordForSendAction(ReminderAutomationCard.Code.Value());
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,SendRemindersSetupModalPageHandler')]
    [Test]
    procedure TestDeleteSendReminderSetup()
    var
        DummyReminderTerms: Record "Reminder Terms";
        ReminderAction: Record "Reminder Action";
        SendRemindersSetup: Record "Send Reminders Setup";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
    begin
        Initialize();

        // [GIVEN] A reminder automation group with a Send action        
        CreateReminderAutomationGroupViaUI(ReminderAutomationCard, DummyReminderTerms);
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Send Reminder");
        VerifySetupRecordForSendAction(ReminderAutomationCard.Code.Value());

        // [WHEN] User deletes the reminder automation group
        ReminderAutomationCard.ReminderActionsPart.First();
        ReminderAutomationCard.ReminderActionsPart.Delete.Invoke();

        // [THEN] The reminder action is deleted
        ReminderAction.SetRange("Reminder Action Group Code", ReminderAutomationCard.Code.Value());
        Assert.IsTrue(ReminderAction.IsEmpty(), 'The reminder action was not deleted');
        Assert.IsTrue(SendRemindersSetup.IsEmpty(), 'The setup record was not deleted');
    end;


    [HandlerFunctions('NewReminderActionModalPageHandler,CreateRemindersSetupModalPageHandler,IssueRemindersSetupModalPageHandler,SendRemindersSetupModalPageHandler,SelectRemTermsAutomationHandler')]
    [Test]
    procedure TestSendReminderAutomation()
    var
        Customer: Record Customer;
        ReminderTerms: Record "Reminder Terms";
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
        SendEmailMock: Codeunit "Send Email Mock";
        ReminderAutomationJob: Codeunit "Reminders Automation Job";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
        NumberOfOverdueEntries: Integer;
        NumberOfSentEmails: Integer;
    begin
        Initialize();

        // [GIVEN] A customer with overdue entries
        CreateReminderTermsWithLevels(ReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));
        NumberOfOverdueEntries := Any.IntegerInRange(2, 5);
        CreateCustomerWithOverdueEntries(Customer, ReminderTerms, NumberOfOverdueEntries);

        // [GIVEN] A reminder automation group with a create and issue action        
        CreateReminderAutomationGroupViaUI(ReminderAutomationCard, ReminderTerms);
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Create Reminder");
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Issue Reminder");
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Send Reminder");

        ReminderActionGroup.Get(ReminderAutomationCard.Code.Value());

        // [WHEN] User runs the reminder automation
        BindSubscription(SendEmailMock);
        SendEmailMock.AddSupportedScenario(Enum::"Email Scenario"::Reminder);
        JobQueueEntry := CreateTestJobQueueEntry(ReminderActionGroup);
        ReminderAutomationJob.Run(JobQueueEntry);
        UnbindSubscription(SendEmailMock);

        // [THEN] The reminder automation sends the issued reminders
        VerifyJobWasSuccesfull(ReminderActionGroup);
        NumberOfSentEmails := 1;
        VerifyRemindersSentForCustomer(Customer, NumberOfSentEmails, SendEmailMock);
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,CreateRemindersSetupModalPageHandler,IssueRemindersSetupModalPageHandler,SendRemindersSetupModalPageHandler,SelectRemTermsAutomationHandler')]
    [Test]
    procedure TestSendReminderAutomationMultipleCustomers()
    var
        FirstCustomer: Record Customer;
        SecondCustomer: Record Customer;
        ReminderTerms: Record "Reminder Terms";
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
        SendEmailMock: Codeunit "Send Email Mock";
        ReminderAutomationJob: Codeunit "Reminders Automation Job";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
        NumberOfOverdueEntries: Integer;
        TotalNumberOfSentEmails: Integer;
    begin
        Initialize();

        // [GIVEN] A customer with overdue entries
        CreateReminderTermsWithLevels(ReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));
        NumberOfOverdueEntries := Any.IntegerInRange(2, 5);
        CreateCustomerWithOverdueEntries(FirstCustomer, ReminderTerms, NumberOfOverdueEntries);
        CreateCustomerWithOverdueEntries(SecondCustomer, ReminderTerms, NumberOfOverdueEntries);

        // [GIVEN] A reminder automation group with a create and issue action        
        CreateReminderAutomationGroupViaUI(ReminderAutomationCard, ReminderTerms);
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Create Reminder");
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Issue Reminder");
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Send Reminder");

        ReminderActionGroup.Get(ReminderAutomationCard.Code.Value());

        // [WHEN] User runs the reminder automation
        BindSubscription(SendEmailMock);
        SendEmailMock.AddSupportedScenario(Enum::"Email Scenario"::Reminder);
        JobQueueEntry := CreateTestJobQueueEntry(ReminderActionGroup);
        ReminderAutomationJob.Run(JobQueueEntry);
        UnbindSubscription(SendEmailMock);

        // [THEN] The reminder automation sends the issued reminders
        VerifyJobWasSuccesfull(ReminderActionGroup);
        TotalNumberOfSentEmails := 2;
        VerifyRemindersSentForCustomer(FirstCustomer, TotalNumberOfSentEmails, SendEmailMock);
        VerifyRemindersSentForCustomer(SecondCustomer, TotalNumberOfSentEmails, SendEmailMock);
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,CreateRemindersSetupModalPageHandler,IssueRemindersSetupModalPageHandler,SelectRemTermsAutomationHandler')]
    [Test]
    procedure TestSendReminderAutomationExcludesEntriesFromOtherPaymentTerms()
    var
        Customer: Record Customer;
        ReminderTerms: Record "Reminder Terms";
        CustomerReminderTerms: Record "Reminder Terms";
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
        IssuedReminderHeader: Record "Issued Reminder Header";
        ReminderAutomationJob: Codeunit "Reminders Automation Job";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
        NumberOfOverdueEntries: Integer;
    begin
        Initialize();

        // [GIVEN] A customer with overdue entries
        NumberOfOverdueEntries := Any.IntegerInRange(2, 5);
        CreateReminderTermsWithLevels(CustomerReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));
        CreateCustomerWithOverdueEntries(Customer, CustomerReminderTerms, NumberOfOverdueEntries);

        // [GIVEN] A reminder automation group with a create action that applies to the customer
        CreateReminderTermsWithLevels(ReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));
        CreateReminderAutomationWithCreateAction(ReminderAutomationCard, CustomerReminderTerms);
        ReminderAutomationCard.Close();

        // [GIVEN] A reminder automation group with an issue action that does not apply to the customer
        CreateReminderAutomationWithIssueAction(ReminderAutomationCard, ReminderTerms);
        ReminderActionGroup.Get(ReminderAutomationCard.Code.Value());

        // [WHEN] User runs the issue reminder automation
        JobQueueEntry := CreateTestJobQueueEntry(ReminderActionGroup);
        ReminderAutomationJob.Run(JobQueueEntry);

        // [THEN] The reminder automation will not create any entries
        VerifyJobWasSuccesfull(ReminderActionGroup);
        IssuedReminderHeader.SetRange("Customer No.", Customer."No.");
        Assert.IsTrue(IssuedReminderHeader.IsEmpty(), 'The reminder automation created issued reminders for a customer outside of the reminder terms filter.');
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,CreateRemindersSetupModalPageHandler,IssueRemindersSetupModalPageHandler,SendRemindersSetupModalPageHandler,SelectRemTermsAutomationHandler')]
    [Test]
    procedure TestSendReminderAutomationRunTwice()
    var
        Customer: Record Customer;
        CustomerReminderTerms: Record "Reminder Terms";
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
        TempEmaiiItemSent: Record "Email Item" temporary;
        ReminderAutomationJob: Codeunit "Reminders Automation Job";
        SendEmailMock: Codeunit "Send Email Mock";
        SecondRunSendEmailMock: Codeunit "Send Email Mock";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
        NumberOfOverdueEntries: Integer;
        TotalNumberOfSentEmails: Integer;
    begin
        Initialize();

        // [GIVEN] A customer with overdue entries
        NumberOfOverdueEntries := Any.IntegerInRange(2, 5);
        CreateReminderTermsWithLevels(CustomerReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));
        CreateCustomerWithOverdueEntries(Customer, CustomerReminderTerms, NumberOfOverdueEntries);

        // [GIVEN] A reminder automation group with a create and issue action        
        CreateReminderAutomationGroupViaUI(ReminderAutomationCard, CustomerReminderTerms);
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Create Reminder");
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Issue Reminder");
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Send Reminder");

        // [GIVEN] A reminder automation group with an issue action that applies to the customer
        ReminderActionGroup.Get(ReminderAutomationCard.Code.Value());

        // [GIVEN] User runs the issue reminder automation
        BindSubscription(SendEmailMock);
        SendEmailMock.AddSupportedScenario(Enum::"Email Scenario"::Reminder);
        JobQueueEntry := CreateTestJobQueueEntry(ReminderActionGroup);
        ReminderAutomationJob.Run(JobQueueEntry);
        UnbindSubscription(SendEmailMock);

        // [THEN] The reminder automation creates issued reminders
        TotalNumberOfSentEmails := 1;
        VerifyRemindersSentForCustomer(Customer, TotalNumberOfSentEmails, SendEmailMock);

        // [WHEN] User runs the issue reminder automation again
        if JobQueueEntry.Find() then
            JobQueueEntry.Delete();

        BindSubscription(SecondRunSendEmailMock);
        JobQueueEntry := CreateTestJobQueueEntry(ReminderActionGroup);
        ReminderAutomationJob.Run(JobQueueEntry);
        UnbindSubscription(SecondRunSendEmailMock);

        // [THEN] The reminder automation will not create any additional entries and issued entries will stay the same
        VerifyRemindersSentForCustomer(Customer, TotalNumberOfSentEmails, SendEmailMock);
        SecondRunSendEmailMock.GetEmailsSent(TempEmaiiItemSent);
        Assert.AreEqual(0, TempEmaiiItemSent.Count(), 'No emails should be sent on the second run');
    end;

    [Test]
    procedure TestSendReminderByEmailWithAttachment()
    var
        Customer: Record Customer;
        ReminderTerms: Record "Reminder Terms";
        ReminderHeader: Record "Reminder Header";
        IssuedReminderHeader: Record "Issued Reminder Header";
        SendEmailMock: Codeunit "Send Email Mock";
        LanguageCode: Code[10];
    begin
        // [FEATURE] [Issued Reminders]
        // [SCENARIO 539690] Set file name from "File Name" on "Reminder Attachment Text"
        Initialize();

        // [GIVEN] Create reminder term with levels
        CreateReminderTermsWithLevels(ReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));

        // [GIVEN] Create reminder attachment text, file name = XXX, language code = Y
        LanguageCode := LibraryERM.GetAnyLanguageDifferentFromCurrent();
        CreateReminderAttachmentText(ReminderTerms, LanguageCode);

        // [GIVEN] Create a customer X with overdue entries
        CreateCustomerWithOverdueEntries(Customer, ReminderTerms, Any.IntegerInRange(2, 5));

        // [GIVEN] Set language code Y for customer X
        Customer."Language Code" := LanguageCode;
        Customer.Modify();

        // [GIVEN] Create and issue reminder for customer X 
        CreateAndIssueReminder(ReminderHeader, Customer."No.");

        // [WHEN] Run action "Send by mail" on issued reminder
        IssuedReminderHeader.SetRange("Pre-Assigned No.", ReminderHeader."No.");
        IssuedReminderHeader.FindFirst();
        BindSubscription(SendEmailMock);
        SendEmailMock.AddSupportedScenario(Enum::"Email Scenario"::Reminder);
        IssuedReminderHeader.PrintRecords(false, true, false);
        UnbindSubscription(SendEmailMock);

        // [THEN] The issued reminder has been sent on mail with file name XXX
        VerifyReminderMailWithAttachmentSentForCustomer(Customer, 1, SendEmailMock);
    end;

    [Test]
    [HandlerFunctions('NewReminderActionModalPageHandler,CreateRemindersSetupModalPageHandlerWithFilterSaveCheck,CreateReminderSetupPageCustomerFilterHandler')]
    procedure CustomerFilterAppliedInTheCreateReminderSetupPageShouldBeSaved()
    var
        ReminderAutomationCard: TestPage "Reminder Automation Card";
    begin
        // [SCENARIO 562688] Filters should be saved in the Create Reminders Setup page in Reminder Automation.
        Initialize();

        // [WHEN] Create a Remainders Automation.
        CreateReminderAutomationWithCreateAction(ReminderAutomationCard);

        // [THEN] Verify through the "CreateRemindersSetupModalPageHandlerWithFilterSaveCheck" that all filters applied in the "Customer Filter" of the Create Reminder Setup page are saved.
        ReminderAutomationCard.Close();
    end;

    [Test]
    [HandlerFunctions('CreateReminderFilterPageHandler')]
    procedure RemovingOneOverdueEntriesFilterKeepsOtherFilters()
    var
        CreateRemindersSetup: Record "Create Reminders Setup";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        CustomerNo: Code[20];
        DocumentNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659632] Removing one Overdue Entries filter keeps the other filters
        Initialize();

        // [GIVEN] Create Reminders Setup with Overdue Entries filters "Customer No." = "C" and "Document No." = "D"
        CreateRemindersSetupRecord(CreateRemindersSetup);
        CustomerNo := LibraryUtility.GenerateGUID();
        DocumentNo := LibraryUtility.GenerateGUID();
        EnqueueFilterSelection(CustLedgerEntry.FieldNo("Customer No."), CustomerNo, true);
        CreateRemindersSetup.SetCustomerLedgerEntriesSelectionFilter();
        EnqueueFilterSelection(CustLedgerEntry.FieldNo("Document No."), DocumentNo, true);
        CreateRemindersSetup.SetCustomerLedgerEntriesSelectionFilter();

        // [WHEN] Only the "Document No." filter is removed
        EnqueueFilterSelection(CustLedgerEntry.FieldNo("Document No."), '', true);
        CreateRemindersSetup.SetCustomerLedgerEntriesSelectionFilter();

        // [THEN] The "Customer No." filter is kept and the "Document No." filter is removed
        VerifyOverdueEntriesFilters(CreateRemindersSetup, CustomerNo, '');
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('CreateReminderFilterPageHandler')]
    procedure AddingOverdueEntriesFilterAfterRemovalKeepsAllFilters()
    var
        CreateRemindersSetup: Record "Create Reminders Setup";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        CustomerNo: Code[20];
        DocumentNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659632] A filter can be added again after one Overdue Entries filter was removed
        Initialize();

        // [GIVEN] Create Reminders Setup with Overdue Entries filters "Customer No." = "C" and "Document No." = "D"
        CreateRemindersSetupRecord(CreateRemindersSetup);
        CustomerNo := LibraryUtility.GenerateGUID();
        DocumentNo := LibraryUtility.GenerateGUID();
        EnqueueFilterSelection(CustLedgerEntry.FieldNo("Customer No."), CustomerNo, true);
        CreateRemindersSetup.SetCustomerLedgerEntriesSelectionFilter();
        EnqueueFilterSelection(CustLedgerEntry.FieldNo("Document No."), DocumentNo, true);
        CreateRemindersSetup.SetCustomerLedgerEntriesSelectionFilter();

        // [GIVEN] The "Document No." filter was removed
        EnqueueFilterSelection(CustLedgerEntry.FieldNo("Document No."), '', true);
        CreateRemindersSetup.SetCustomerLedgerEntriesSelectionFilter();

        // [WHEN] The "Document No." filter is added again
        EnqueueFilterSelection(CustLedgerEntry.FieldNo("Document No."), DocumentNo, true);
        CreateRemindersSetup.SetCustomerLedgerEntriesSelectionFilter();

        // [THEN] Both filters are stored
        VerifyOverdueEntriesFilters(CreateRemindersSetup, CustomerNo, DocumentNo);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('CreateReminderFilterPageHandler')]
    procedure RemovingOneApplyFeeEntriesFilterKeepsOtherFilters()
    var
        CreateRemindersSetup: Record "Create Reminders Setup";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        CustomerNo: Code[20];
        DocumentNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659632] Removing one Apply Fee Entries filter keeps the other filters
        Initialize();

        // [GIVEN] Create Reminders Setup with Apply Fee Entries filters "Customer No." = "C" and "Document No." = "D"
        CreateRemindersSetupRecord(CreateRemindersSetup);
        CustomerNo := LibraryUtility.GenerateGUID();
        DocumentNo := LibraryUtility.GenerateGUID();
        EnqueueFilterSelection(CustLedgerEntry.FieldNo("Customer No."), CustomerNo, true);
        CreateRemindersSetup.SetFeeCustomerLedgerEntriesSelectionFilter();
        EnqueueFilterSelection(CustLedgerEntry.FieldNo("Document No."), DocumentNo, true);
        CreateRemindersSetup.SetFeeCustomerLedgerEntriesSelectionFilter();

        // [WHEN] Only the "Document No." filter is removed
        EnqueueFilterSelection(CustLedgerEntry.FieldNo("Document No."), '', true);
        CreateRemindersSetup.SetFeeCustomerLedgerEntriesSelectionFilter();

        // [THEN] The "Customer No." filter is kept and the "Document No." filter is removed
        VerifyApplyFeeEntriesFilters(CreateRemindersSetup, CustomerNo, '');
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('CreateReminderFilterPageHandler')]
    procedure AddingApplyFeeEntriesFilterAfterRemovalKeepsAllFilters()
    var
        CreateRemindersSetup: Record "Create Reminders Setup";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        CustomerNo: Code[20];
        DocumentNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659632] A filter can be added again after one Apply Fee Entries filter was removed
        Initialize();

        // [GIVEN] Create Reminders Setup with Apply Fee Entries filters "Customer No." = "C" and "Document No." = "D"
        CreateRemindersSetupRecord(CreateRemindersSetup);
        CustomerNo := LibraryUtility.GenerateGUID();
        DocumentNo := LibraryUtility.GenerateGUID();
        EnqueueFilterSelection(CustLedgerEntry.FieldNo("Customer No."), CustomerNo, true);
        CreateRemindersSetup.SetFeeCustomerLedgerEntriesSelectionFilter();
        EnqueueFilterSelection(CustLedgerEntry.FieldNo("Document No."), DocumentNo, true);
        CreateRemindersSetup.SetFeeCustomerLedgerEntriesSelectionFilter();

        // [GIVEN] The "Document No." filter was removed
        EnqueueFilterSelection(CustLedgerEntry.FieldNo("Document No."), '', true);
        CreateRemindersSetup.SetFeeCustomerLedgerEntriesSelectionFilter();

        // [WHEN] The "Document No." filter is added again
        EnqueueFilterSelection(CustLedgerEntry.FieldNo("Document No."), DocumentNo, true);
        CreateRemindersSetup.SetFeeCustomerLedgerEntriesSelectionFilter();

        // [THEN] Both filters are stored
        VerifyApplyFeeEntriesFilters(CreateRemindersSetup, CustomerNo, DocumentNo);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('CreateReminderFilterPageHandler')]
    procedure CancellingCustomerFilterDialogKeepsStoredFilter()
    var
        CreateRemindersSetup: Record "Create Reminders Setup";
        Customer: Record Customer;
        StoredFilter: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659632] Cancelling the Customer Filter dialog keeps the stored filter when the setup is saved afterwards
        Initialize();

        // [GIVEN] Create Reminders Setup with a Customer Filter on "No."
        CreateRemindersSetupRecord(CreateRemindersSetup);
        EnqueueFilterSelection(Customer.FieldNo("No."), LibraryUtility.GenerateGUID(), true);
        CreateRemindersSetup.SetCustomerSelectionFilter();
        StoredFilter := CreateRemindersSetup.GetCustomerSelectionFilter();

        // [WHEN] The Customer Filter dialog is cancelled, then another field of the setup is changed and saved
        EnqueueFilterSelection(Customer.FieldNo("Customer Posting Group"), LibraryUtility.GenerateGUID(), false);
        CreateRemindersSetup.SetCustomerSelectionFilter();
        CreateRemindersSetup.Validate("Only Overdue Amount Entries", true);
        CreateRemindersSetup.Modify(true);

        // [THEN] The stored Customer Filter is unchanged
        CreateRemindersSetup.Get(CreateRemindersSetup.Code, CreateRemindersSetup."Action Group Code");
        Assert.AreEqual(StoredFilter, CreateRemindersSetup.GetCustomerSelectionFilter(), CustomerFilterChangedOnCancelErr);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerFalse,ReminderLevelCommunicationPageHandler,LanguagesPageHandler')]
    procedure AddTextforLanguageInReminderLevelCommunication()
    var
        ReminderTerms: Record "Reminder Terms";
        ReminderLevel: Record "Reminder Level";
        ReminderTermSetupPage: TestPage "Reminder Terms Setup";
    begin
        // [SCENARIO 568005] Adding text for language in Reminder Level Communication.
        Initialize();

        // [GIVEN] Create Reminder Term with levels
        LibraryErm.CreateReminderTerms(ReminderTerms);
        LibraryErm.CreateReminderLevel(ReminderLevel, ReminderTerms.Code);

        // [WHEN] Open Reminder Term Setup page and add text for language
        ReminderTermSetupPage.OpenEdit();
        ReminderTermSetupPage.GoToRecord(ReminderTerms);
        ReminderTermSetupPage.ReminderLevelSetup.First();

        // [THEN] Varify that the text for language is added in Reminder Level Communication.
        ReminderTermSetupPage.ReminderLevelSetup.CustomerCommunications.Invoke();
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('ModalEmailEditorHandler,CancelMailSendingStrMenuHandler')]
    procedure SendIssuedReminderByEmailAndEntryCreatedInEmailRelatedRecords()
    var
        Customer: Record Customer;
        IssuedReminderHeader: Record "Issued Reminder Header";
        ReminderTerms: Record "Reminder Terms";
        ReminderHeader: Record "Reminder Header";
        LanguageCode: Code[10];
        FileName: Text;
    begin
        // [SCENARIO 591799] Issued reminder emails are not logged in sent e-mail history of a customer
        Initialize();

        // [WHEN] A connector is installed and an account is added
        InstallConnectorAndAddAccount();

        // [GIVEN] Create reminder term with levels
        CreateReminderTermsWithLevels(ReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));

        // [GIVEN] Create reminder attachment text, file name = XXX, language code = Y
        LanguageCode := LibraryERM.GetAnyLanguageDifferentFromCurrent();
        CreateReminderAttachmentText(ReminderTerms, LanguageCode);

        // [GIVEN] Create a customer X with overdue entries
        CreateCustomerWithOverdueEntries(Customer, ReminderTerms, Any.IntegerInRange(2, 5));

        // [GIVEN] Set language code Y for customer X
        Customer."Language Code" := LanguageCode;
        Customer.Modify();
        FileName := LibraryVariableStorage.DequeueText();
        LibraryVariableStorage.Enqueue(Customer."No.");
        LibraryVariableStorage.Enqueue(FileName);

        // [GIVEN] Create and issue reminder for customer X 
        CreateAndIssueReminder(ReminderHeader, Customer."No.");

        // [WHEN] Run action "Send by mail" on issued reminder
        IssuedReminderHeader.SetRange("Pre-Assigned No.", ReminderHeader."No.");
        IssuedReminderHeader.FindFirst();
        CustomReportSelectionPrint(IssuedReminderHeader, Enum::"Report Selection Usage"::Reminder, 1);

        // [THEN] Verified in ModalEmailEditorHandler page
        LibraryVariableStorage.Clear();
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('ConfirmHandler,MessageHandler')]
    procedure ReminderTermTransferTextNewLanguage()
    var
        Language: Record Language;
        ReminderTerms: Record "Reminder Terms";
        ReminderAttachText: Record "Reminder Attachment Text Line";
        ReminderLevel: Record "Reminder Level";
        ReminderTermList: TestPage "Reminder Terms List";
        LanguageCode: Code[10];
    begin
        // [SCENARIO 609485] When using Transfer Texts from the old reminder term text to the new customer communications the used language is not considered
        Initialize();

        // [GIVEN] Create reminder term with levels
        CreateReminderTerm(ReminderTerms);

        // [GIVEN] Set Global Language
        SetLanguageInUserPersonalization(1031);
        GlobalLanguage(1031);
        Language.SetRange("Windows Language ID", 1031);
        if Language.FindFirst() then
            LanguageCode := Language.Code;

        // [GIVEN] Page Reminder Term Invoke Action Transfer Texts 
        ReminderTermList.OpenEdit();
        ReminderTermList.TransferOldTexts.Invoke();

        // [VERIFY] Language on the new Reminder Text is same as Global Language
        ReminderLevel.SetRange("Reminder Terms Code", ReminderTerms.Code);
        if ReminderLevel.FindFirst() then begin
            ReminderAttachText.SetRange(id, ReminderLevel."Reminder Attachment Text");
            if ReminderAttachText.FindFirst() then
                assert.AreEqual(ReminderAttachText."Language Code", LanguageCode, 'Not Match');
        end;

        // Tear Down
        SetLanguageInUserPersonalization(1033);
        GlobalLanguage(1033);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler,MessageHandler')]
    procedure ReminderTermTransferTextBeginningandEndingNewLanguage()
    var
        CompanyInfo: Record "Company Information";
        Language: Record Language;
        ReminderAttachText: Record "Reminder Attachment Text Line";
        ReminderLevel: Record "Reminder Level";
        ReminderTerms: Record "Reminder Terms";
        ReminderTermList: TestPage "Reminder Terms List";
        LanguageCode: Code[10];
    begin
        // [SCENARIO 609485] When using Transfer Texts from the old reminder term text to the new customer communications the used language is not considered
        Initialize();

        // [GIVEN] Set Region and Global Language to Dutch (Netherlands)
        // Save old company region so we can restore it in tear down
        CompanyInfo.Get();
        CompanyInfo.Validate("Country/Region Code", 'NL');
        CompanyInfo.Modify(true);

        // [GIVEN] Set Global Language
        SetLanguageInUserPersonalization(1043);
        GlobalLanguage(1043);
        Language.SetRange("Windows Language ID", 1043);
        if Language.FindFirst() then
            LanguageCode := Language.Code;

        // [GIVEN] Create reminder term with levels
        CreateReminderTerm(ReminderTerms);

        // [WHEN] Page Reminder Term Invoke Action Transfer Texts 
        ReminderTermList.OpenEdit();
        ReminderTermList.TransferOldTexts.Invoke();

        // [VERIFY] Create Reminder Attachment Text with Language Code Dutch (Netherlands)
        ReminderLevel.SetRange("Reminder Terms Code", ReminderTerms.Code);
        ReminderLevel.FindFirst();
        Assert.IsTrue(ReminderLevel.FindFirst(), ReminderLevelNotFoundErr);

        // [VERIFY] Language on the new Reminder Text is same as Global Language
        ReminderAttachText.SetRange(Id, ReminderLevel."Reminder Attachment Text");
        ReminderAttachText.FindFirst();
        Assert.AreEqual(ReminderAttachText."Language Code", LanguageCode, LanguageDoesNotMatchErr);

        // Restore old company region
        SetLanguageInUserPersonalization(1033);
        GlobalLanguage(1033);
    end;

    [Test]
    [HandlerFunctions('NewReminderActionModalPageHandler,IssueRemindersSetupModalPageHandlerWithFilterSaveCheck,IssueReminderSetupPageReminderFilterHandler')]
    procedure ReminderFilterAppliedInTheIssueRemindersSetupPageShouldBeSaved()
    var
        ReminderTerms: Record "Reminder Terms";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
    begin
        // [SCENARIO 613705] Filters should be saved and updated correctly in the Issue Reminders Setup page in Reminder Automation.
        Initialize();

        // [WHEN] Create a Reminder Automation with an Issue action.
        CreateReminderAutomationGroupViaUI(ReminderAutomationCard, ReminderTerms);
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Issue Reminder");

        // [THEN] Verify through the "IssueRemindersSetupModalPageHandlerWithFilterSaveCheck" that all filters applied in the "Reminder Filter" of the Issue Reminders Setup page are saved and can be updated.
        ReminderAutomationCard.Close();
    end;

    [Test]
    [HandlerFunctions('NewReminderActionModalPageHandler,SendRemindersSetupModalPageHandlerWithFilterSaveCheck,SendReminderSetupPageReminderFilterHandler')]
    procedure ReminderFilterAppliedInTheSendRemindersSetupPageShouldBeSaved()
    var
        ReminderTerms: Record "Reminder Terms";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
    begin
        // [SCENARIO 613705] Filters should be saved and updated correctly in the Send Reminders Setup page in Reminder Automation.
        Initialize();

        // [WHEN] Create a Reminder Automation with a Send action.
        CreateReminderAutomationGroupViaUI(ReminderAutomationCard, ReminderTerms);
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Send Reminder");

        // [THEN] Verify through the "SendRemindersSetupModalPageHandlerWithFilterSaveCheck" that all filters applied in the "Reminder Filter" of the Send Reminders Setup page are saved and can be updated.
        ReminderAutomationCard.Close();
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,CreateRemindersSetupModalPageHandler,IssueRemindersSetupModalPageHandler,SendRemindersSetupModalPageHandler,SelectRemTermsAutomationHandler')]
    [Test]
    procedure TestSendReminderAutomationWithInvoiceAttachmentsNoDuplicates()
    var
        Customer: Record Customer;
        CustomerReminderTerms: Record "Reminder Terms";
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
        TempEmailItemSent: Record "Email Item" temporary;
        ReminderAutomationJob: Codeunit "Reminders Automation Job";
        SendEmailMock: Codeunit "Send Email Mock";
        TempBlobList: Codeunit "Temp Blob List";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
        NumberOfOverdueEntries: Integer;
        TotalNumberOfSentEmails: Integer;
        AttachmentNames: List of [Text];
    begin
        Initialize();

        // [GIVEN] A customer with overdue entries
        NumberOfOverdueEntries := Any.IntegerInRange(2, 5);
        CreateReminderTermsWithLevels(CustomerReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));
        CreateCustomerWithOverdueEntries(Customer, CustomerReminderTerms, NumberOfOverdueEntries);

        // [GIVEN] A reminder automation group with a create and issue action        
        CreateReminderAutomationGroupViaUI(ReminderAutomationCard, CustomerReminderTerms);
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Create Reminder");
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Issue Reminder");
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Send Reminder");

        // [GIVEN] A reminder automation group with an issue action that applies to the customer
        ReminderActionGroup.Get(ReminderAutomationCard.Code.Value());

        // [GIVEN] User runs the issue reminder automation
        BindSubscription(SendEmailMock);
        SendEmailMock.AddSupportedScenario(Enum::"Email Scenario"::Reminder);
        JobQueueEntry := CreateTestJobQueueEntry(ReminderActionGroup);
        ReminderAutomationJob.Run(JobQueueEntry);
        UnbindSubscription(SendEmailMock);

        // [THEN] The reminder automation creates issued reminders
        TotalNumberOfSentEmails := 1;
        VerifyRemindersSentForCustomer(Customer, TotalNumberOfSentEmails, SendEmailMock);


        // [THEN] The reminder automation sends the issued reminders with invoice attachments without duplicates
        SendEmailMock.GetEmailsSent(TempEmailItemSent);
        Assert.IsTrue(TempEmailItemSent.HasAttachments(), NoAttachmentsErr);
        TempEmailItemSent.GetAttachments(TempBlobList, AttachmentNames);
        Assert.AreEqual(1, TempBlobList.Count(), NoOfAttachmentsSameErr);
    end;

    [HandlerFunctions('NewReminderActionModalPageHandler,CreateRemindersSetupModalPageHandler,IssueRemindersSetupModalPageHandler,SendRemindersSetupLogInteractionModalPageHandler,SelectRemTermsAutomationHandler')]
    [Test]
    procedure TestReminderAutomationLogsInteractionWithIssuedReminderNumber()
    var
        Contact: Record Contact;
        Customer: Record Customer;
        InteractionLogEntry: Record "Interaction Log Entry";
        IssuedReminderHeader: Record "Issued Reminder Header";
        JobQueueEntry: Record "Job Queue Entry";
        ReminderActionGroup: Record "Reminder Action Group";
        ReminderTerms: Record "Reminder Terms";
        SendEmailMock: Codeunit "Send Email Mock";
        ReminderAutomationJob: Codeunit "Reminders Automation Job";
        ReminderAutomationCard: TestPage "Reminder Automation Card";
        NumberOfOverdueEntries: Integer;
    begin
        // [FEATURE] [Reminder Automation] [Interaction] [AI test]
        // [SCENARIO 639904] When Reminder Automation issues and sends reminders with Log Interaction enabled,
        // the Contact History Description references the Issued Reminder number, not the original unissued reminder number.
        Initialize();

        // [GIVEN] An interaction template is set up for the "Sales Rmdr." document type
        SetupSalesRmdrInteractionTemplate();

        // [GIVEN] A customer that is linked to a contact and has reminder terms with overdue entries
        CreateReminderTermsWithLevels(ReminderTerms, GetDefaultDueDatePeriodForReminderLevel(), Any.IntegerInRange(2, 5));
        NumberOfOverdueEntries := Any.IntegerInRange(2, 5);
        CreateCustomerWithContactAndOverdueEntries(Customer, Contact, ReminderTerms, NumberOfOverdueEntries);

        // [GIVEN] A reminder automation group with create, issue and send (log interaction) actions
        CreateReminderAutomationGroupViaUI(ReminderAutomationCard, ReminderTerms);
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Create Reminder");
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Issue Reminder");
        CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Send Reminder");
        ReminderActionGroup.Get(ReminderAutomationCard.Code.Value());

        // [WHEN] The reminder automation runs (create + issue + send by email with log interaction)
        BindSubscription(SendEmailMock);
        SendEmailMock.AddSupportedScenario(Enum::"Email Scenario"::Reminder);
        JobQueueEntry := CreateTestJobQueueEntry(ReminderActionGroup);
        ReminderAutomationJob.Run(JobQueueEntry);
        UnbindSubscription(SendEmailMock);

        // [THEN] The job completed and an issued reminder was created with a number different from its pre-assigned (original) number
        VerifyJobWasSuccesfull(ReminderActionGroup);
        IssuedReminderHeader.SetRange("Customer No.", Customer."No.");
        Assert.IsTrue(IssuedReminderHeader.FindFirst(), NoIssuedReminderCreatedErr);
        Assert.AreNotEqual(
          IssuedReminderHeader."Pre-Assigned No.", IssuedReminderHeader."No.",
          IssuedReminderNoMustDifferErr);

        // [THEN] An interaction log entry is created for the issued reminder and linked to the customer's contact
        InteractionLogEntry.SetRange("Document Type", InteractionLogEntry."Document Type"::"Sales Rmdr.");
        InteractionLogEntry.SetRange("Document No.", IssuedReminderHeader."No.");
        Assert.IsTrue(InteractionLogEntry.FindLast(), NoInteractionLogEntryCreatedErr);
        InteractionLogEntry.TestField("Contact No.", Contact."No.");

        // [THEN] The Description references the Issued Reminder number, not the original (pre-assigned) reminder number
        Assert.AreEqual(
          StrSubstNo(ReminderPostingDescriptionLbl, IssuedReminderHeader."No."), InteractionLogEntry.Description,
          InteractionDescriptionMustReferenceIssuedNoErr);
        Assert.AreNotEqual(
          StrSubstNo(ReminderPostingDescriptionLbl, IssuedReminderHeader."Pre-Assigned No."), InteractionLogEntry.Description,
          InteractionDescriptionMustNotReferenceOriginalNoErr);

        NotificationLifecycleMgt.RecallAllNotifications();
    end;

    [ModalPageHandler()]
    procedure IssueRemindersSetupModalPageHandlerWithFilterSaveCheck(var IssueRemindersSetupPage: TestPage "Issue Reminders Setup")
    var
        IssueRemindersSetup: Record "Issue Reminders Setup";
        ReminderHeader: Record "Reminder Header";
        Customer: Record Customer;
    begin
        IssueRemindersSetup.SetRange(Code, IssueRemindersSetupPage.Code.Value);
        IssueRemindersSetup.FindFirst();

        // Create a customer and reminder header for testing
        LibrarySales.CreateCustomer(Customer);
        ReminderHeader."No." := LibraryUtility.GenerateGUID();
        ReminderHeader."Customer No." := Customer."No.";
        ReminderHeader."Currency Code" := 'USD';
        ReminderHeader.City := 'Seattle';
        ReminderHeader.Insert();

        // Set initial filters on City and Currency Code
        LibraryVariableStorage.Enqueue('');
        LibraryVariableStorage.Enqueue(ReminderHeader.City);
        LibraryVariableStorage.Enqueue(ReminderHeader."Currency Code");
        IssueRemindersSetupPage.ReminderFilter.AssistEdit();
        Assert.IsTrue(IssueRemindersSetup.GetReminderSelectionDisplayText() <> '', FiltersAreNotSavedErr);

        // Now change the filter by removing City and Currency Code filters and adding a No. filter
        LibraryVariableStorage.Enqueue(ReminderHeader."No.");
        LibraryVariableStorage.Enqueue('');
        LibraryVariableStorage.Enqueue('');
        IssueRemindersSetupPage.ReminderFilter.AssistEdit();
        Assert.IsTrue(IssueRemindersSetup.GetReminderSelectionDisplayText() <> '', FiltersAreNotSavedErr);
    end;

    [ModalPageHandler()]
    procedure SendRemindersSetupModalPageHandlerWithFilterSaveCheck(var SendRemindersSetupPage: TestPage "Send Reminders Setup")
    var
        SendRemindersSetup: Record "Send Reminders Setup";
        IssuedReminderHeader: Record "Issued Reminder Header";
        Customer: Record Customer;
    begin
        SendRemindersSetup.SetRange(Code, SendRemindersSetupPage.Code.Value);
        SendRemindersSetup.FindFirst();

        // Create a customer and issued reminder header for testing
        LibrarySales.CreateCustomer(Customer);
        IssuedReminderHeader."No." := LibraryUtility.GenerateGUID();
        IssuedReminderHeader."Customer No." := Customer."No.";
        IssuedReminderHeader."Currency Code" := 'USD';
        IssuedReminderHeader.City := 'Seattle';
        IssuedReminderHeader.Insert();

        // Set initial filters on City and Currency Code
        LibraryVariableStorage.Enqueue('');
        LibraryVariableStorage.Enqueue(IssuedReminderHeader.City);
        LibraryVariableStorage.Enqueue(IssuedReminderHeader."Currency Code");
        SendRemindersSetupPage.ReminderFilter.AssistEdit();
        Assert.IsTrue(SendRemindersSetup.GetReminderSelectionDisplayText() <> '', FiltersAreNotSavedErr);

        // Now change the filter by removing City and Currency Code filters and adding a No. filter
        LibraryVariableStorage.Enqueue(IssuedReminderHeader."No.");
        LibraryVariableStorage.Enqueue('');
        LibraryVariableStorage.Enqueue('');
        SendRemindersSetupPage.ReminderFilter.AssistEdit();
        Assert.IsTrue(SendRemindersSetup.GetReminderSelectionDisplayText() <> '', FiltersAreNotSavedErr);
    end;

    [FilterPageHandler]
    procedure IssueReminderSetupPageReminderFilterHandler(var ReminderHeaderRecordRef: RecordRef): Boolean
    var
        ReminderHeader: Record "Reminder Header";
        NoFilter: Text;
        CityFilter: Text;
        CurrencyCodeFilter: Text;
    begin
        ReminderHeaderRecordRef.GetTable(ReminderHeader);

        // Get filters from variable storage
        NoFilter := LibraryVariableStorage.DequeueText();
        CityFilter := LibraryVariableStorage.DequeueText();
        CurrencyCodeFilter := LibraryVariableStorage.DequeueText();

        // Apply filters
        if NoFilter <> '' then
            ReminderHeader.SetFilter("No.", NoFilter);
        if CityFilter <> '' then
            ReminderHeader.SetFilter(City, CityFilter);
        if CurrencyCodeFilter <> '' then
            ReminderHeader.SetFilter("Currency Code", CurrencyCodeFilter);

        ReminderHeaderRecordRef.SetView(ReminderHeader.GetView());
        exit(true);
    end;

    [FilterPageHandler]
    procedure SendReminderSetupPageReminderFilterHandler(var IssuedReminderHeaderRecordRef: RecordRef): Boolean
    var
        IssuedReminderHeader: Record "Issued Reminder Header";
        NoFilter: Text;
        CityFilter: Text;
        CurrencyCodeFilter: Text;
    begin
        IssuedReminderHeaderRecordRef.GetTable(IssuedReminderHeader);

        // Get filters from variable storage
        NoFilter := LibraryVariableStorage.DequeueText();
        CityFilter := LibraryVariableStorage.DequeueText();
        CurrencyCodeFilter := LibraryVariableStorage.DequeueText();

        // Apply filters
        if NoFilter <> '' then
            IssuedReminderHeader.SetFilter("No.", NoFilter);
        if CityFilter <> '' then
            IssuedReminderHeader.SetFilter(City, CityFilter);
        if CurrencyCodeFilter <> '' then
            IssuedReminderHeader.SetFilter("Currency Code", CurrencyCodeFilter);

        IssuedReminderHeaderRecordRef.SetView(IssuedReminderHeader.GetView());
        exit(true);
    end;

    local procedure CreateReminderTerm(var ReminderTerms: Record "Reminder Terms")
    var
        ReminderLevel: Record "Reminder Level";
        ReminderText: Record "Reminder Text";
    begin
        LibraryERM.CreateReminderTerms(ReminderTerms);
        LibraryERM.CreateReminderLevel(ReminderLevel, ReminderTerms.Code);
        ReminderLevel.Validate("Calculate Interest", true);
        ReminderLevel.Modify(true);

        LibraryERM.CreateReminderText(
          ReminderText, ReminderTerms.Code, ReminderLevel."No.",
          ReminderText.Position::Beginning, LibraryUtility.GenerateGUID());
    end;

    local procedure CreateRemindersSetupRecord(var CreateRemindersSetup: Record "Create Reminders Setup")
    begin
        CreateRemindersSetup.Code := LibraryUtility.GenerateGUID();
        CreateRemindersSetup.Insert();
    end;

    local procedure EnqueueFilterSelection(FilterFieldNo: Integer; FilterValue: Text; ConfirmDialog: Boolean)
    begin
        LibraryVariableStorage.Enqueue(FilterFieldNo);
        LibraryVariableStorage.Enqueue(FilterValue);
        LibraryVariableStorage.Enqueue(ConfirmDialog);
    end;

    local procedure VerifyOverdueEntriesFilters(var CreateRemindersSetup: Record "Create Reminders Setup"; CustomerNoFilter: Text; DocumentNoFilter: Text)
    begin
        CreateRemindersSetup.Get(CreateRemindersSetup.Code, CreateRemindersSetup."Action Group Code");
        VerifyEntriesFilters(
          CreateRemindersSetup.GetCustomerLedgerEntriesSelectionViewFilter(), CreateRemindersSetup.GetCustomerLedgerEntriesSelectionFilter(),
          OverdueEntriesFilterNotKeptErr, CustomerNoFilter, DocumentNoFilter);
    end;

    local procedure VerifyApplyFeeEntriesFilters(var CreateRemindersSetup: Record "Create Reminders Setup"; CustomerNoFilter: Text; DocumentNoFilter: Text)
    begin
        CreateRemindersSetup.Get(CreateRemindersSetup.Code, CreateRemindersSetup."Action Group Code");
        VerifyEntriesFilters(
          CreateRemindersSetup.GetFeeCustomerLedgerEntriesSelectionViewFilter(), CreateRemindersSetup.GetFeeCustomerLegerEntriesSelectionFilter(),
          ApplyFeeEntriesFilterNotKeptErr, CustomerNoFilter, DocumentNoFilter);
    end;

    local procedure VerifyEntriesFilters(ViewFilter: Text; StoredFilter: Text; ErrorMessage: Text; CustomerNoFilter: Text; DocumentNoFilter: Text)
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
    begin
        CustLedgerEntry.SetView(ViewFilter);
        Assert.AreEqual(CustomerNoFilter, CustLedgerEntry.GetFilter("Customer No."), StrSubstNo(ErrorMessage, StoredFilter));
        Assert.AreEqual(DocumentNoFilter, CustLedgerEntry.GetFilter("Document No."), StrSubstNo(ErrorMessage, StoredFilter));
    end;

    local procedure SetLanguageInUserPersonalization(ID: Integer)
    var
        UserPersonalization: Record "User Personalization";
    begin
        UserPersonalization.Get(UserSecurityId());
        UserPersonalization."Language ID" := ID;
        UserPersonalization.Modify();
    end;

    [ConfirmHandler]
    [Scope('OnPrem')]
    procedure ConfirmHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure MessageHandler(Message: Text[1024])
    begin
    end;

    local procedure CreateReminderAttachmentText(ReminderTerms: Record "Reminder Terms"; LanguageCode: Code[10])
    var
        ReminderLevel: Record "Reminder Level";
        ReminderAttachmentText: Record "Reminder Attachment Text";
    begin
        ReminderLevel.SetRange("Reminder Terms Code", ReminderTerms.Code);
        ReminderLevel.FindFirst();
        LibraryERM.CreateReminderAttachmentText(ReminderAttachmentText, ReminderLevel, LanguageCode);
        ReminderAttachmentText.Validate("File Name", CopyStr(LibraryRandom.RandText(20), 1, MaxStrLen(ReminderAttachmentText."File Name")));
        ReminderAttachmentText.Modify(true);

        LibraryVariableStorage.Enqueue(ReminderAttachmentText."File Name" + '.pdf');
    end;

    local procedure CreateAndIssueReminder(var ReminderHeader: Record "Reminder Header"; CustomerNo: Code[20])
    var
        SuggestReminderLines: Report "Suggest Reminder Lines";
    begin
        LibraryERM.CreateReminderHeader(ReminderHeader);
        ReminderHeader.Validate("Customer No.", CustomerNo);
        ReminderHeader.Modify(true);

        ReminderHeader.SetRange("No.", ReminderHeader."No.");
        SuggestReminderLines.SetTableView(ReminderHeader);
        SuggestReminderLines.UseRequestPage(false);
        SuggestReminderLines.Run();

        ReminderHeader.SetRecFilter();
        Report.RunModal(Report::"Issue Reminders", false, true, ReminderHeader);
    end;

    local procedure GetDefaultDueDatePeriodForReminderLevel(): Integer
    begin
        exit(14);
    end;

    local procedure VerifyDraftRemindersCreatedForCustomer(var Customer: Record Customer; ExpectedLevel: Integer; ExpectedNumberOfLines: Integer)
    var
        ReminderHeader: Record "Reminder Header";
        ReminderLines: Record "Reminder Line";
    begin
        ReminderHeader.SetRange("Customer No.", Customer."No.");
        Assert.IsFalse(ReminderHeader.IsEmpty(), 'No reminders were created for the customer');
        Assert.AreEqual(ExpectedLevel, ReminderHeader."Reminder Level", 'Wrong reminder level created');
        ReminderHeader.FindFirst();

        ReminderLines.SetRange("Reminder No.", ReminderHeader."No.");
        Assert.AreEqual(ExpectedNumberOfLines, ReminderLines.Count, 'Wrong number of reminder lines created');
        ReminderLines.CalcSums(Amount, "Remaining Amount");
        Assert.AreNotEqual(0, ReminderLines."Remaining Amount", 'The reminder lines were created with wrong Remaining Amount.');
    end;

    local procedure VerifyIssuedRemindersCreatedForCustomer(var Customer: Record Customer; ExpectedLevel: Integer; ExpectedNumberOfLines: Integer)
    var
        IssuedReminderHeader: Record "Issued Reminder Header";
        IssuedReminderLines: Record "Issued Reminder Line";
    begin
        IssuedReminderHeader.SetRange("Customer No.", Customer."No.");
        Assert.IsFalse(IssuedReminderHeader.IsEmpty(), 'No issued reminders were created for the customer');
        Assert.AreEqual(ExpectedLevel, IssuedReminderHeader."Reminder Level", 'Wrong issued reminder level created');
        IssuedReminderHeader.FindFirst();

        IssuedReminderLines.SetRange("Reminder No.", IssuedReminderHeader."No.");
        Assert.AreEqual(ExpectedNumberOfLines, IssuedReminderLines.Count, 'Wrong number of issued reminder lines created');
        IssuedReminderLines.CalcSums(Amount, "Remaining Amount");
        Assert.AreNotEqual(0, IssuedReminderLines."Remaining Amount", 'The issues reminder lines were created with wrong Remaining Amount.');
    end;

    local procedure VerifyRemindersSentForCustomer(var Customer: Record Customer; TotalNumberOfRemindersSent: Integer; SendEmailMock: Codeunit "Send Email Mock")
    var
        IssuedReminderHeader: Record "Issued Reminder Header";
        TempEmailItemSent: Record "Email Item" temporary;
        BlankDate: Date;
        IssuedReminderEmailCount: Integer;
    begin
        Clear(BlankDate);
        IssuedReminderHeader.SetRange("Customer No.", Customer."No.");
        Assert.IsFalse(IssuedReminderHeader.IsEmpty(), 'No issued reminders exist for the customer');
        IssuedReminderHeader.FindFirst();
        IssuedReminderEmailCount := 1;
        Assert.AreNotEqual(IssuedReminderHeader."Last Email Sent Date Time", BlankDate, 'The email sent date was not updated');
        Assert.AreEqual(true, IssuedReminderHeader."Sent For Current Level", 'The sent flag for current level was not updated');
        Assert.AreEqual(IssuedReminderHeader."Reminder Level", IssuedReminderHeader."Email Sent Level", 'The email sent level was not updated');
        Assert.AreEqual(IssuedReminderEmailCount, IssuedReminderHeader."Last Level Email Sent Count", 'The number of emails sent was not updated');
        Assert.AreEqual(IssuedReminderEmailCount, IssuedReminderHeader."Total Email Sent Count", 'The total number of emails sent was not updated');

        SendEmailMock.GetEmailsSent(TempEmailItemSent);
        Assert.AreEqual(TempEmailItemSent.Count(), TotalNumberOfRemindersSent, 'The number of emails sent was not correct');
        TempEmailItemSent.SetRange("Send to", Customer."E-Mail");
        Assert.IsTrue(TempEmailItemSent.FindFirst(), 'The email was not sent to the customer');
        Assert.IsTrue(TempEmailItemSent.HasAttachments(), 'The email has no attachments');
    end;

    local procedure VerifyReminderMailWithAttachmentSentForCustomer(var Customer: Record Customer; TotalNumberOfRemindersSent: Integer; SendEmailMock: Codeunit "Send Email Mock")
    var
        TempEmailItemSent: Record "Email Item" temporary;
        TempBlobList: Codeunit "Temp Blob List";
        AttachmentNames: List of [Text];
        AttachmentName: Text;
    begin
        SendEmailMock.GetEmailsSent(TempEmailItemSent);
        Assert.AreEqual(TempEmailItemSent.Count(), TotalNumberOfRemindersSent, 'The number of emails sent was not correct');
        TempEmailItemSent.SetRange("Send to", Customer."E-Mail");
        Assert.IsTrue(TempEmailItemSent.FindFirst(), 'The email was not sent to the customer');
        Assert.IsTrue(TempEmailItemSent.HasAttachments(), 'The email has no attachments');

        TempEmailItemSent.GetAttachments(TempBlobList, AttachmentNames);
        AttachmentNames.Get(1, AttachmentName);
        Assert.AreEqual(AttachmentName, LibraryVariableStorage.DequeueText(), 'The file name is not correct.');
    end;

    local procedure IncludeReminderTermsInFilter(var ReminderAutomationCard: TestPage "Reminder Automation Card"; var ReminderTerms: Record "Reminder Terms")
    begin
        LibraryVariableStorage.Enqueue(ReminderTerms.Code);
        ReminderAutomationCard.ReminderTerms.AssistEdit();
    end;

    local procedure CreateReminderAutomationWithCreateAction(var ReminderAutomationCard: TestPage "Reminder Automation Card"): Code[50]
    var
        DummyReminderTerms: Record "Reminder Terms";
    begin
        exit(CreateReminderAutomationWithCreateAction(ReminderAutomationCard, DummyReminderTerms));
    end;

    local procedure CreateReminderAutomationWithCreateAction(var ReminderAutomationCard: TestPage "Reminder Automation Card"; var ReminderTerms: Record "Reminder Terms"): Code[50]
    begin
        CreateReminderAutomationGroupViaUI(ReminderAutomationCard, ReminderTerms);
        exit(CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Create Reminder"))
    end;

    local procedure CreateReminderAutomationWithIssueAction(var ReminderAutomationCard: TestPage "Reminder Automation Card"; var ReminderTerms: Record "Reminder Terms"): Code[50]
    begin
        CreateReminderAutomationGroupViaUI(ReminderAutomationCard, ReminderTerms);
        exit(CreateReminderAction(ReminderAutomationCard, Enum::"Reminder Action"::"Issue Reminder"))
    end;

    local procedure CreateReminderAction(var ReminderAutomationCard: TestPage "Reminder Automation Card"; ReminderActonEnum: Enum "Reminder Action"): Code[50]
    var
        ReminderActionCode: Code[50];
    begin
        ReminderActionCode := LibraryUtility.GenerateGUID();
        LibraryVariableStorage.Enqueue(ReminderActionCode);
        LibraryVariableStorage.Enqueue(ReminderActonEnum);
        ReminderAutomationCard.ReminderActionsPart.New.Invoke();

        exit(ReminderActionCode);
    end;

    local procedure VerifySetupRecordForCreateAction(ReminderAutomationGroupCode: Text)
    var
        ReminderActionGroup: Record "Reminder Action Group";
        ReminderAction: Record "Reminder Action";
        CreateRemindersSetup: Record "Create Reminders Setup";
        ReminderActionInterface: Interface "Reminder Action";
        SetupRecordTableID: Integer;
        SetupRecordSystemID: Guid;
    begin
        // [THEN] The reminder action is created with the correct setup record
        Assert.IsTrue(ReminderActionGroup.Get(ReminderAutomationGroupCode), 'Could not find the Reminder Automation Group');
        ReminderAction.SetRange("Reminder Action Group Code", ReminderActionGroup.Code);
        Assert.AreEqual(1, ReminderAction.Count, 'Wrong number of reminder actions created');
        Assert.IsTrue(ReminderAction.FindFirst(), 'Could not find the reminder action');
        Assert.AreEqual(Enum::"Reminder Action"::"Create Reminder", ReminderAction.Type, 'Wrong reminder action created');

        // [THEN] The interface returns the correct values
        ReminderActionInterface := ReminderAction.GetReminderActionInterface();
        ReminderActionInterface.GetSetupRecord(SetupRecordTableID, SetupRecordSystemID);
        Assert.AreEqual(Database::"Create Reminders Setup", SetupRecordTableID, 'Wrong setup record returned from interface');
        Assert.AreEqual(ReminderAction.SystemId, ReminderActionInterface.GetReminderActionSystemId(), 'Wrong system ID returned from interface');

        Assert.IsTrue(CreateRemindersSetup.GetBySystemId(SetupRecordSystemID), 'Could not find the setup record');
    end;

    local procedure VerifySetupRecordForIssueAction(ReminderAutomationGroupCode: Text)
    var
        ReminderActionGroup: Record "Reminder Action Group";
        ReminderAction: Record "Reminder Action";
        IssueRemindersSetup: Record "Issue Reminders Setup";
        ReminderActionInterface: Interface "Reminder Action";
        SetupRecordTableID: Integer;
        SetupRecordSystemID: Guid;
    begin
        // [THEN] The reminder action is created with the correct setup record
        Assert.IsTrue(ReminderActionGroup.Get(ReminderAutomationGroupCode), 'Could not find the Reminder Automation Group');
        ReminderAction.SetRange("Reminder Action Group Code", ReminderActionGroup.Code);
        Assert.AreEqual(1, ReminderAction.Count, 'Wrong number of reminder actions created');
        Assert.IsTrue(ReminderAction.FindFirst(), 'Could not find the reminder action');
        Assert.AreEqual(Enum::"Reminder Action"::"Issue Reminder", ReminderAction.Type, 'Wrong reminder action created');

        // [THEN] The interface returns the correct values
        ReminderActionInterface := ReminderAction.GetReminderActionInterface();
        ReminderActionInterface.GetSetupRecord(SetupRecordTableID, SetupRecordSystemID);
        Assert.AreEqual(Database::"Issue Reminders Setup", SetupRecordTableID, 'Wrong setup record returned from interface');
        Assert.AreEqual(ReminderAction.SystemId, ReminderActionInterface.GetReminderActionSystemId(), 'Wrong system ID returned from interface');

        Assert.IsTrue(IssueRemindersSetup.GetBySystemId(SetupRecordSystemID), 'Could not find the setup record');
    end;

    local procedure VerifySetupRecordForSendAction(ReminderAutomationGroupCode: Text)
    var
        ReminderActionGroup: Record "Reminder Action Group";
        ReminderAction: Record "Reminder Action";
        SendRemindersSetup: Record "Send Reminders Setup";
        ReminderActionInterface: Interface "Reminder Action";
        SetupRecordTableID: Integer;
        SetupRecordSystemID: Guid;
    begin
        // [THEN] The reminder action is created with the correct setup record
        Assert.IsTrue(ReminderActionGroup.Get(ReminderAutomationGroupCode), 'Could not find the Reminder Automation Group');
        ReminderAction.SetRange("Reminder Action Group Code", ReminderActionGroup.Code);
        Assert.AreEqual(1, ReminderAction.Count, 'Wrong number of reminder actions created');
        Assert.IsTrue(ReminderAction.FindFirst(), 'Could not find the reminder action');
        Assert.AreEqual(Enum::"Reminder Action"::"Send Reminder", ReminderAction.Type, 'Wrong reminder action created');

        // [THEN] The interface returns the correct values
        ReminderActionInterface := ReminderAction.GetReminderActionInterface();
        ReminderActionInterface.GetSetupRecord(SetupRecordTableID, SetupRecordSystemID);
        Assert.AreEqual(Database::"Send Reminders Setup", SetupRecordTableID, 'Wrong setup record returned from interface');
        Assert.AreEqual(ReminderAction.SystemId, ReminderActionInterface.GetReminderActionSystemId(), 'Wrong system ID returned from interface');

        Assert.IsTrue(SendRemindersSetup.GetBySystemId(SetupRecordSystemID), 'Could not find the setup record');
    end;

    local procedure CreateCustomerWithPaidOverdueEntries(var Customer: Record Customer; var ReminderTerms: Record "Reminder Terms"; NumberOfEntries: Integer)
    var
        GenJournalLine: Record "Gen. Journal Line";
        CustLedgerEntry: Record "Cust. Ledger Entry";
    begin
        CreateCustomerWithOverdueEntries(Customer, ReminderTerms, NumberOfEntries);
        CustLedgerEntry.SetRange("Customer No.", Customer."No.");
        CustLedgerEntry.SetRange(Open, true);
        CustLedgerEntry.SetAutoCalcFields("Remaining Amount");
        CustLedgerEntry.FindSet();
        repeat
            LibrarySales.CreatePaymentAndApplytoInvoice(GenJournalLine, Customer."No.", CustLedgerEntry."Document No.", -CustLedgerEntry."Remaining Amount");
        until CustLedgerEntry.Next() = 0;
    end;

    local procedure CreateCustomerWithOverdueEntries(var Customer: Record Customer; var ReminderTerms: Record "Reminder Terms"; NumberOfEntries: Integer)
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ReminderLevel: Record "Reminder Level";
        Item: Record Item;
        PostingDate: Date;
        I: Integer;
    begin
        ReminderLevel.SetRange("Reminder Terms Code", ReminderTerms.Code);
        ReminderLevel.FindFirst();

        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("Reminder Terms Code", ReminderTerms.Code);
        Customer.Modify(true);

        PostingDate := WorkDate() + (WorkDate() - CalcDate(ReminderLevel."Due Date Calculation", WorkDate()));
        PostingDate := CalcDate('<-5M>', PostingDate);

        for I := 1 to NumberOfEntries do begin
            LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, Customer."No.");
            SalesHeader.SetHideValidationDialog(true);
            SalesHeader.Validate("Posting Date", PostingDate);
            SalesHeader.Validate("Due Date", PostingDate);
            SalesHeader.Validate("Document Date", PostingDate);
            SalesHeader.Modify(true);
            LibraryInventory.CreateItemWithUnitPriceAndUnitCost(
              Item, Any.DecimalInRange(1, 100, 2), Any.DecimalInRange(1, 100, 2));
            LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", Any.IntegerInRange(1, 10));
            LibrarySales.PostSalesDocument(SalesHeader, true, true);
        end;
    end;

    local procedure CreateReminderAutomationGroupViaUI(var ReminderAutomationCard: TestPage "Reminder Automation Card"; var ReminderTerms: Record "Reminder Terms")
    begin
        ReminderAutomationCard.OpenNew();
        ReminderAutomationCard.Code.SetValue(LibraryUtility.GenerateGUID());
        if ReminderTerms.Code <> '' then
            IncludeReminderTermsInFilter(ReminderAutomationCard, ReminderTerms);
    end;

    [ModalPageHandler()]
    procedure NewReminderActionModalPageHandler(var NewReminderAction: TestPage "New Reminder Action")
    var
        NewActionCode: Code[50];
        ActionID: Text;
    begin
        NewActionCode := CopyStr(LibraryVariableStorage.DequeueText(), 1, MaxStrLen(NewActionCode));
        NewReminderAction.ActionId.SetValue(NewActionCode);

        ActionID := LibraryVariableStorage.DequeueText();
        Assert.IsTrue(NewReminderAction.FindFirstField(Name, ActionID), 'Could not find the reminder automation action with ID ' + ActionID);

        NewReminderAction.OK().Invoke();
    end;

    [Test]
    procedure TestWeeklyScheduleIsTransferredToJobQueueEntry()
    var
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueDispatcher: Codeunit "Job Queue Dispatcher";
        StartDateTime: DateTime;
    begin
        // [SCENARIO 665402] Cadence, start date and start time are transferred to the job queue entry
        Initialize();

        // [GIVEN] A weekly reminder automation group starting in the future at 14:00
        StartDateTime := CreateDateTime(Today() + 3, 140000T);
        CreateReminderActionGroupWithSchedule(ReminderActionGroup, ReminderActionGroup.Schedule::Weekly, StartDateTime);

        // [WHEN] The job queue entry is created
        ReminderActionGroup.CreateUniqueJobQueue(ReminderActionGroup, JobQueueEntry);

        // [THEN] The job queue entry recurs weekly at the start time
        Assert.IsTrue(JobQueueEntry."Recurring Job", 'The job queue entry must be recurring');
        VerifyNextRunDateFormula(JobQueueEntry, '<1W>');
        Assert.AreEqual(140000T, JobQueueEntry."Starting Time", 'Wrong starting time');
        Assert.AreEqual(0, JobQueueEntry."No. of Minutes between Runs", 'No. of Minutes between Runs must not be set');

        // [THEN] The first run is at the start date and time, and the next run one week later at the same time
        Assert.AreEqual(StartDateTime, JobQueueDispatcher.CalcInitialRunTime(JobQueueEntry, CurrentDateTime()), 'Wrong first run time');
        Assert.AreEqual(CreateDateTime(Today() + 10, 140000T), JobQueueDispatcher.CalcNextRunTimeForRecurringJob(JobQueueEntry, StartDateTime), 'Wrong next run time');
    end;

    [Test]
    procedure TestMonthlyScheduleIsTransferredToJobQueueEntry()
    var
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
        StartDateTime: DateTime;
    begin
        // [SCENARIO 665402] Monthly cadence is transferred to the job queue entry
        Initialize();

        // [GIVEN] A monthly reminder automation group
        StartDateTime := CreateDateTime(Today() + 1, 093000T);
        CreateReminderActionGroupWithSchedule(ReminderActionGroup, ReminderActionGroup.Schedule::Monthly, StartDateTime);

        // [WHEN] The job queue entry is created
        ReminderActionGroup.CreateUniqueJobQueue(ReminderActionGroup, JobQueueEntry);

        // [THEN] The job queue entry recurs monthly at the start time
        Assert.IsTrue(JobQueueEntry."Recurring Job", 'The job queue entry must be recurring');
        VerifyNextRunDateFormula(JobQueueEntry, '<1M>');
        Assert.AreEqual(093000T, JobQueueEntry."Starting Time", 'Wrong starting time');
        Assert.AreEqual(StartDateTime, JobQueueEntry."Earliest Start Date/Time", 'Wrong earliest start date/time');
    end;

    [Test]
    procedure TestCustomScheduleIsTransferredToJobQueueEntry()
    var
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
    begin
        // [SCENARIO 665402] Custom schedule formula is transferred to the job queue entry
        Initialize();

        // [GIVEN] A reminder automation group with a custom schedule of 2 weeks
        CreateReminderActionGroupWithSchedule(ReminderActionGroup, ReminderActionGroup.Schedule::"Custom schedule", CreateDateTime(Today() + 1, 080000T));
        Evaluate(ReminderActionGroup."Next Run Date Formula", '<2W>');
        ReminderActionGroup.Modify();

        // [WHEN] The job queue entry is created
        ReminderActionGroup.CreateUniqueJobQueue(ReminderActionGroup, JobQueueEntry);

        // [THEN] The job queue entry uses the custom formula
        Assert.IsTrue(JobQueueEntry."Recurring Job", 'The job queue entry must be recurring');
        VerifyNextRunDateFormula(JobQueueEntry, '<2W>');
        Assert.AreEqual(080000T, JobQueueEntry."Starting Time", 'Wrong starting time');
    end;

    [Test]
    procedure TestCustomScheduleWithoutFormulaFails()
    var
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
    begin
        // [SCENARIO 665402] A custom schedule without a formula cannot be scheduled
        Initialize();

        // [GIVEN] A reminder automation group with a custom schedule and no formula
        CreateReminderActionGroupWithSchedule(ReminderActionGroup, ReminderActionGroup.Schedule::"Custom schedule", CreateDateTime(Today() + 1, 080000T));

        // [WHEN] The job queue entry is created
        asserterror ReminderActionGroup.CreateUniqueJobQueue(ReminderActionGroup, JobQueueEntry);

        // [THEN] An error is raised
        Assert.ExpectedError(ReminderActionGroup.FieldCaption("Next Run Date Formula"));
    end;

    [Test]
    procedure TestChangingScheduleToManualMakesJobQueueEntryNonRecurring()
    var
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
    begin
        // [SCENARIO 665402] Switching cadence to manual removes the recurrence from the existing job queue entry
        Initialize();

        // [GIVEN] A weekly reminder automation group with a job queue entry
        CreateReminderActionGroupWithSchedule(ReminderActionGroup, ReminderActionGroup.Schedule::Weekly, CreateDateTime(Today() + 1, 140000T));
        ReminderActionGroup.CreateUniqueJobQueue(ReminderActionGroup, JobQueueEntry);

        // [WHEN] The cadence is changed to manual and the job queue entry is updated
        ReminderActionGroup.Schedule := ReminderActionGroup.Schedule::Manual;
        ReminderActionGroup.Modify();
        Clear(JobQueueEntry);
        ReminderActionGroup.CreateUniqueJobQueue(ReminderActionGroup, JobQueueEntry);

        // [THEN] The job queue entry is not recurring
        Assert.IsFalse(JobQueueEntry."Recurring Job", 'The job queue entry must not be recurring');
        Assert.AreEqual('', Format(JobQueueEntry."Next Run Date Formula"), 'Next run date formula must be cleared');
        Assert.AreEqual(0T, JobQueueEntry."Starting Time", 'Starting time must be cleared');
        Assert.AreEqual(0, JobQueueEntry."No. of Minutes between Runs", 'No. of Minutes between Runs must not be set');
    end;

    [Test]
    procedure TestOverdueRunBeforeStartingTimeWaitsForStartingTime()
    var
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueDispatcher: Codeunit "Job Queue Dispatcher";
    begin
        // [SCENARIO 665402] An overdue run is not queued before the starting time, which the dispatcher would reject and reschedule in a loop
        Initialize();

        // [GIVEN] A weekly reminder automation group that started yesterday at 14:00
        CreateReminderActionGroupWithSchedule(ReminderActionGroup, ReminderActionGroup.Schedule::Weekly, CreateDateTime(Today() - 1, 140000T));
        ReminderActionGroup.CreateUniqueJobQueue(ReminderActionGroup, JobQueueEntry);

        // [WHEN] The run time is calculated today at 09:00 (initial scheduling or dispatcher reschedule)
        // [THEN] The run waits until today at 14:00 instead of being due immediately
        Assert.AreEqual(
            CreateDateTime(Today(), 140000T), JobQueueDispatcher.CalcInitialRunTime(JobQueueEntry, CreateDateTime(Today(), 090000T)), 'Overdue run must wait for the starting time');
    end;

    [Test]
    procedure TestOverdueRunAfterStartingTimeRunsImmediately()
    var
        ReminderActionGroup: Record "Reminder Action Group";
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueDispatcher: Codeunit "Job Queue Dispatcher";
    begin
        // [SCENARIO 665402] An overdue run after the starting time runs immediately
        Initialize();

        // [GIVEN] A weekly reminder automation group that started yesterday at 14:00
        CreateReminderActionGroupWithSchedule(ReminderActionGroup, ReminderActionGroup.Schedule::Weekly, CreateDateTime(Today() - 1, 140000T));
        ReminderActionGroup.CreateUniqueJobQueue(ReminderActionGroup, JobQueueEntry);

        // [WHEN] The run time is calculated today at 15:00
        // [THEN] The run is due immediately
        Assert.AreEqual(
            CreateDateTime(Today(), 150000T), JobQueueDispatcher.CalcInitialRunTime(JobQueueEntry, CreateDateTime(Today(), 150000T)), 'Overdue run within the start time window must run immediately');
    end;

    local procedure VerifyNextRunDateFormula(JobQueueEntry: Record "Job Queue Entry"; ExpectedFormulaText: Text)
    var
        ExpectedFormula: DateFormula;
    begin
        Evaluate(ExpectedFormula, ExpectedFormulaText);
        Assert.AreEqual(Format(ExpectedFormula), Format(JobQueueEntry."Next Run Date Formula"), 'Wrong next run date formula');
    end;

    local procedure CreateReminderActionGroupWithSchedule(var ReminderActionGroup: Record "Reminder Action Group"; Schedule: Enum "Reminder Action Schedule"; StartDateTime: DateTime)
    begin
        ReminderActionGroup.Init();
        ReminderActionGroup.Code := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(ReminderActionGroup.Code));
        ReminderActionGroup.Schedule := Schedule;
        ReminderActionGroup."Start DateTime" := StartDateTime;
        ReminderActionGroup.Insert();
    end;
    local procedure CreateTestJobQueueEntry(var ReminderActionGroup: Record "Reminder Action Group"): Record "Job Queue Entry"
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        ReminderActionGroup.CreateUniqueJobQueue(ReminderActionGroup, JobQueueEntry);
        exit(JobQueueEntry);
    end;

    local procedure VerifyJobWasSuccesfull(var ReminderActionGroup: Record "Reminder Action Group"): Integer
    begin
        exit(VerifyJobWasSuccesfull(ReminderActionGroup, 0));
    end;

    local procedure VerifyJobWasSuccesfull(var ReminderActionGroup: Record "Reminder Action Group"; MinimumID: Integer): Integer
    var
        ReminderActionGroupLog: Record "Reminder Action Group Log";
    begin
        ReminderActionGroupLog.SetFilter("Run Id", '>%1', MinimumID);
        ReminderActionGroupLog.SetRange("Reminder Action Group ID", ReminderActionGroup.Code);
        Assert.IsTrue(ReminderActionGroupLog.FindLast(), 'The job was not successful');
        Assert.AreEqual(ReminderActionGroupLog.Status, ReminderActionGroupLog.Status::Completed, 'The job was not successful');
        exit(ReminderActionGroupLog."Run Id");
    end;

    local procedure CreateReminderTermsWithLevels(var ReminderTerms: Record "Reminder Terms"; DueDateCalculationDays: Integer; NumberOfLevels: Integer)
    var
        ReminderLevel: Record "Reminder Level";
        I: Integer;
    begin
        LibraryErm.CreateReminderTerms(ReminderTerms);
        for I := 1 to NumberOfLevels do begin
            Clear(ReminderLevel);
            LibraryErm.CreateReminderLevel(ReminderLevel, ReminderTerms.Code);
            Evaluate(ReminderLevel."Due Date Calculation", '<' + Format(DueDateCalculationDays, 0, 9) + 'D>');
            ReminderLevel.Modify(true);
        end;
    end;

    local procedure InstallConnectorAndAddAccount()
    var
        TempAccount: Record "Email Account" temporary;
        ConnectorMock: Codeunit "Connector Mock";
        EmailScenarioMock: Codeunit "Email Scenario Mock";
    begin
        ConnectorMock.Initialize();
        ConnectorMock.AddAccount(TempAccount);
        EmailScenarioMock.DeleteAllMappings();
        EmailScenarioMock.AddMapping(Enum::"Email Scenario"::Default, TempAccount."Account Id", TempAccount.Connector);
    end;

    local procedure CustomReportSelectionPrint(Document: Variant; ReportUsage: Enum "Report Selection Usage"; CustomerNoFieldNo: Integer)
    var
        ReportSelections: Record "Report Selections";
        TempReportSelections: Record "Report Selections" temporary;
        RecRef: RecordRef;
        FieldRef: FieldRef;
        CustomerNo: Code[20];
    begin
        RecRef.GetTable(Document);
        FieldRef := RecRef.Field(CustomerNoFieldNo);
        CustomerNo := CopyStr(Format(FieldRef.Value), 1, MaxStrLen(CustomerNo));

        RecRef.SetRecFilter();
        RecRef.SetTable(Document);

        ReportSelections.FindEmailAttachmentUsageForCust(ReportUsage, CustomerNo, TempReportSelections);
        ReportSelections.SendEmailToCust(ReportUsage.AsInteger(), Document, '', '', true, CustomerNo);
    end;

    local procedure CreateCustomerWithContactAndOverdueEntries(var Customer: Record Customer; var Contact: Record Contact; var ReminderTerms: Record "Reminder Terms"; NumberOfEntries: Integer)
    var
        Item: Record Item;
        ReminderLevel: Record "Reminder Level";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        PostingDate: Date;
        I: Integer;
    begin
        ReminderLevel.SetRange("Reminder Terms Code", ReminderTerms.Code);
        ReminderLevel.FindFirst();

        // Create a customer that is linked to a contact through a business relation, so the logged interaction is tied to the contact
        LibraryMarketing.CreateContactWithCustomer(Contact, Customer);
        Customer.Validate("Reminder Terms Code", ReminderTerms.Code);
        Customer.Modify(true);

        PostingDate := WorkDate() + (WorkDate() - CalcDate(ReminderLevel."Due Date Calculation", WorkDate()));
        PostingDate := CalcDate('<-5M>', PostingDate);

        for I := 1 to NumberOfEntries do begin
            LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, Customer."No.");
            SalesHeader.SetHideValidationDialog(true);
            SalesHeader.Validate("Posting Date", PostingDate);
            SalesHeader.Validate("Due Date", PostingDate);
            SalesHeader.Validate("Document Date", PostingDate);
            SalesHeader.Modify(true);
            LibraryInventory.CreateItemWithUnitPriceAndUnitCost(
              Item, Any.DecimalInRange(1, 100, 2), Any.DecimalInRange(1, 100, 2));
            LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", Any.IntegerInRange(1, 10));
            LibrarySales.PostSalesDocument(SalesHeader, true, true);
        end;
    end;

    local procedure SetupSalesRmdrInteractionTemplate()
    var
        InteractionTemplateSetup: Record "Interaction Template Setup";
        InteractionTemplate: Record "Interaction Template";
    begin
        if not InteractionTemplateSetup.Get() then begin
            InteractionTemplateSetup.Init();
            InteractionTemplateSetup.Insert();
        end;
        LibraryMarketing.CreateInteractionTemplate(InteractionTemplate);
        InteractionTemplateSetup.Validate("Sales Rmdr.", InteractionTemplate.Code);
        InteractionTemplateSetup.Modify(true);
    end;

    [StrMenuHandler]
    [Scope('OnPrem')]
    procedure CancelMailSendingStrMenuHandler(Options: Text; var Choice: Integer; Instruction: Text)
    begin
        Choice := 1; //Save as Draft //Discard email	
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure ModalEmailEditorHandler(var EmailEditor: TestPage "Email Editor")
    var
        Customer: Record Customer;
        EmailRelatedRecord: Record "Email Related Record";
    begin
        Customer.Get(LibraryVariableStorage.DequeueText());
        EmailRelatedRecord.SetRange("Table Id", Database::Customer);
        EmailRelatedRecord.SetRange("System Id", Customer.SystemId);
        Assert.IsTrue(EmailRelatedRecord.FindFirst(), EmailRelatedRecordNotFoundErr);
    end;

    [ModalPageHandler()]
    procedure CreateRemindersSetupModalPageHandler(var CreateRemindersSetup: TestPage "Create Reminders Setup")
    begin
        CreateRemindersSetup.OK().Invoke();
    end;

    [ModalPageHandler()]
    procedure IssueRemindersSetupModalPageHandler(var IssueRemindersSetup: TestPage "Issue Reminders Setup")
    begin
        IssueRemindersSetup.OK().Invoke();
    end;

    [ModalPageHandler()]
    procedure SendRemindersSetupModalPageHandler(var SendRemindersSetup: TestPage "Send Reminders Setup")
    begin
        SendRemindersSetup.SendByEmail.SetValue(true);
        SendRemindersSetup.Print.SetValue(false);
        SendRemindersSetup.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure SelectRemTermsAutomationHandler(var SelectRemTermsAutomation: TestPage "Select Rem. Terms Automation")
    begin
        SelectRemTermsAutomation.FindFirstField(Code, LibraryVariableStorage.DequeueText());
        SelectRemTermsAutomation.Selected.SetValue(true);
        SelectRemTermsAutomation.OK().Invoke();
    end;

    [ModalPageHandler()]
    procedure CreateRemindersSetupModalPageHandlerWithFilterSaveCheck(var CreateRemindersSetupPage: TestPage "Create Reminders Setup")
    var
        CreateReminderSetup: Record "Create Reminders Setup";
        Customer: Record Customer;
    begin
        LibrarySales.CreateCustomer(Customer);
        CreateReminderSetup.SetRange(Code, CreateRemindersSetupPage.Code.Value);
        CreateReminderSetup.FindFirst();

        LibraryVariableStorage.Enqueue(Customer."No.");
        LibraryVariableStorage.Enqueue(Customer."Customer Posting Group");
        CreateRemindersSetupPage.CustomerFilter.AssistEdit();
        Assert.IsTrue(CreateReminderSetup.GetCustomerSelectionDisplayText() <> '', FiltersAreNotSavedErr);

        // Now remove the "Customer Posting Group" filter in customer filter and check.
        LibraryVariableStorage.Enqueue(Customer."No.");
        LibraryVariableStorage.Enqueue('');
        CreateRemindersSetupPage.CustomerFilter.AssistEdit();
        Assert.IsTrue(CreateReminderSetup.GetCustomerSelectionDisplayText() <> '', FiltersAreNotSavedErr);
    end;

    [ModalPageHandler()]
    procedure SendRemindersSetupLogInteractionModalPageHandler(var SendRemindersSetup: TestPage "Send Reminders Setup")
    begin
        SendRemindersSetup.SendByEmail.SetValue(true);
        SendRemindersSetup.Print.SetValue(false);
        SendRemindersSetup.LogInteraction.SetValue(true);
        SendRemindersSetup.OK().Invoke();
    end;

    [FilterPageHandler]
    procedure CreateReminderSetupPageCustomerFilterHandler(var CustomerRecordRef: RecordRef): Boolean
    var
        Customer: Record Customer;
    begin
        CustomerRecordRef.GetTable(Customer);
        Customer.SetFilter("No.", LibraryVariableStorage.DequeueText());
        Customer.SetFilter("Customer Posting Group", LibraryVariableStorage.DequeueText());
        CustomerRecordRef.SetView(Customer.GetView());
        exit(true);
    end;

    [FilterPageHandler]
    procedure CreateReminderFilterPageHandler(var FilterRecordRef: RecordRef): Boolean
    var
        FilterFieldRef: FieldRef;
    begin
        FilterFieldRef := FilterRecordRef.Field(LibraryVariableStorage.DequeueInteger());
        FilterFieldRef.SetFilter(LibraryVariableStorage.DequeueText());
        exit(LibraryVariableStorage.DequeueBoolean());
    end;

    [ConfirmHandler]
    procedure ConfirmHandlerFalse(QuestionText: Text[1024]; var Relpy: Boolean)
    begin
        Relpy := false;
    end;

    [PageHandler]
    procedure ReminderLevelCommunicationPageHandler(var ReminderLevelCommunication: TestPage "Reminder Level Communication")
    begin
        ReminderLevelCommunication."Add New Language".Invoke();
    end;

    [ModalPageHandler]
    procedure LanguagesPageHandler(var Languages: TestPage "Languages")
    begin
        Languages.Filter.SetFilter("Code", 'ENG');
        Languages.OK().Invoke();
    end;

    var
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibraryUtility: Codeunit "Library - Utility";
        LibrarySales: Codeunit "Library - Sales";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryErm: Codeunit "Library - ERM";
        LibraryRandom: Codeunit "Library - Random";
        LibraryMarketing: Codeunit "Library - Marketing";
        NotificationLifecycleMgt: Codeunit "Notification Lifecycle Mgt.";
        Assert: Codeunit Assert;
        Any: Codeunit Any;
        IsInitialized: Boolean;
        ReminderPostingDescriptionLbl: Label 'Reminder %1', Comment = '%1 = Reminder No.';
        FiltersAreNotSavedErr: Label 'Filters are not saved';
        OverdueEntriesFilterNotKeptErr: Label 'Overdue Entries Filter must contain only the filters that were not removed. Stored filter: %1', Comment = '%1 = stored filter parameters';
        ApplyFeeEntriesFilterNotKeptErr: Label 'Apply Fee Entries Filter must contain only the filters that were not removed. Stored filter: %1', Comment = '%1 = stored filter parameters';
        CustomerFilterChangedOnCancelErr: Label 'Customer Filter must not change when the filter dialog is cancelled.';
        EmailRelatedRecordNotFoundErr: Label 'Email related record not found';
        ReminderLevelNotFoundErr: Label 'No Reminder Level found for the created Reminder Terms';
        LanguageDoesNotMatchErr: Label 'Attachment language does not match global language';
        NoAttachmentsErr: Label 'The email has no attachments.';
        NoOfAttachmentsSameErr: Label 'The number of attachments must be the same.';
        NoIssuedReminderCreatedErr: Label 'No issued reminder was created for the customer.';
        IssuedReminderNoMustDifferErr: Label 'The issued reminder number must differ from the pre-assigned (original) reminder number.';
        NoInteractionLogEntryCreatedErr: Label 'No interaction log entry was created for the issued reminder.';
        InteractionDescriptionMustReferenceIssuedNoErr: Label 'Interaction Description must reference the issued reminder number.';
        InteractionDescriptionMustNotReferenceOriginalNoErr: Label 'Interaction Description must not reference the original unissued reminder number.';
}