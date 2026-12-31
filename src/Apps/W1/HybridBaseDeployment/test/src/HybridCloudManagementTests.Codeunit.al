codeunit 139656 "Hybrid Cloud Management Tests"
{
    // [FEATURE] [Cloud Migration] [Hybrid Management]
    Subtype = Test;
    TestPermissions = Disabled;
    TestType = UnitTest;

    var
        Assert: Codeunit Assert;
        LibraryHybridManagement: Codeunit "Library - Hybrid Management";
        LibraryUtility: Codeunit "Library - Utility";
        Initialized: Boolean;
        ExtensionRefreshFailureErr: Label 'Some extensions could not be updated and may need to be reinstalled to refresh their data.';
        ExtensionRefreshUnexpectedFailureErr: Label 'Failed to update extensions. You may need to verify and reinstall any missing extensions if needed.';
        CustomerId1Tok: Label 'TEST-1', Locked = true;
        CustomerId2Tok: Label 'TEST-2', Locked = true;
        SourceTableMetadataNotFoundErr: Label 'Source table metadata not found for table ID %1.', Comment = '%1 - Table ID';
        DestinationTableMetadataNotFoundErr: Label 'Destination table metadata not found for table ID %1.', Comment = '%1 - Table ID';
        SubscriptionIdFormatTok: Label '%1_IntelligentCloud', Comment = '%1 - Product ID', Locked = true;
        HybridCompanyMissingErr: Label 'The hybrid company %1 should not be removed when another company is deleted.', Comment = '%1 - Company name';

    local procedure Initialize()
    var
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
        HybridDeploymentSetup: Record "Hybrid Deployment Setup";
        HybridReplicationSummary: Record "Hybrid Replication Summary";
        HybridReplicationDetail: Record "Hybrid Replication Detail";
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
    begin
        if not Initialized then begin
            HybridDeploymentSetup.DeleteAll();
            HybridDeploymentSetup."Handler Codeunit ID" := Codeunit::"Library - Hybrid Management";
            HybridDeploymentSetup.Insert();
            BindSubscription(LibraryHybridManagement);
            HybridDeploymentSetup.Get();

            // Mark system tables as not replicated to avoid permission issues in tests
            IntelligentCloudStatus.SetRange("Table Id", 2000000000, 2000100000);
            if IntelligentCloudStatus.FindSet() then
                IntelligentCloudStatus.DeleteAll();
        end;

        HybridReplicationDetail.DeleteAll();
        HybridReplicationSummary.DeleteAll();
        IntelligentCloudSetup.DeleteAll();
        Initialized := true;
    end;

    [Test]
    procedure TestRedirectToSaaSWizardUrl()
    var
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        RedirectUrl: Text;
    begin
        // [SCENARIO] Verifies the redirect to SAAS wizard url is correct.

        // [GIVEN] The request to navigate to SAAS wizard is executed.

        // [THEN] The url to the SAAS wizard and filter are correct.
        RedirectUrl := HybridCloudManagement.GetSaasWizardRedirectUrl(IntelligentCloudSetup);
        Assert.IsTrue(RedirectUrl.Contains('?page=4000'), 'Redirect Url is incorrect: ' + RedirectUrl);
    end;

    [Test]
    procedure TestParseWebhookNotification()
    var
        HybridReplicationSummary: Record "Hybrid Replication Summary";
        NotificationHandler: Codeunit "Notification Handler";
        NotificationText: Text;
        RunId: Text;
        StartTime: DateTime;
        TriggerType: Text;
        ProductName: Text;
    begin
        Initialize();
        LibraryHybridManagement.ResetSourceProduct(ProductName);

        // [GIVEN] A valid notification payload
        NotificationText := LibraryHybridManagement.GetNotificationPayload(ProductName, RunId, StartTime, TriggerType, HybridReplicationSummary.ReplicationType::Full, ', "Status": "' + Format(HybridReplicationSummary.Status::Completed) + '"');

        // [WHEN] The function to parse that payload is called
        NotificationHandler.ParseReplicationSummary(HybridReplicationSummary, NotificationText);

        // [THEN] The expected values from the payload are set in a HybridReplicationSummary record
        Assert.AreEqual(RunId, HybridReplicationSummary."Run ID", 'Incorrect value parsed for "Run ID".');
        Assert.AreEqual(StartTime, HybridReplicationSummary."Start Time", 'Incorrect value parsed for "Start Time".');
        Assert.AreEqual(HybridReplicationSummary."Trigger Type"::Manual, HybridReplicationSummary."Trigger Type", 'Incorrect value parsed for "Trigger Type".');
        Assert.AreEqual(HybridReplicationSummary.ReplicationType::Full, HybridReplicationSummary.ReplicationType, 'Incorrect value parsed for "Replication Type".');
        Assert.AreEqual(HybridReplicationSummary.Status::Completed, HybridReplicationSummary.Status, 'Incorrect value parsed for "Status".');
        Assert.AreEqual(ProductName, HybridReplicationSummary.Source, 'Incorrect value parsed for "Source".');
    end;

    [Test]
    procedure TestParseWebhookNotificationForFailedRun()
    var
        HybridReplicationSummary: Record "Hybrid Replication Summary";
        NotificationHandler: Codeunit "Notification Handler";
        NotificationText: Text;
        RunId: Text;
        StartTime: DateTime;
        TriggerType: Text;
        ProductName: Text;
        PipelineErrors: Text;
        Status: Text;
    begin
        Initialize();
        PipelineErrors := '[]';
        Status := Format(HybridReplicationSummary.Status::Failed);
        LibraryHybridManagement.SetExpectedStatus(Status, PipelineErrors);
        LibraryHybridManagement.ResetSourceProduct(ProductName);

        // [GIVEN] A valid notification payload
        TriggerType := 'Scheduled';
        NotificationText := LibraryHybridManagement.GetNotificationPayload(ProductName, RunId, StartTime, TriggerType, HybridReplicationSummary.ReplicationType::Normal, ', "Status": "Failed", "Details": "Bad stuff"');

        // [WHEN] The function to parse that payload is called
        NotificationHandler.ParseReplicationSummary(HybridReplicationSummary, NotificationText);

        // [THEN] The expected values from the payload are set in a HybridReplicationSummary record
        Assert.AreEqual(RunId, HybridReplicationSummary."Run ID", 'Incorrect value parsed for "Run ID".');
        Assert.AreEqual(StartTime, HybridReplicationSummary."Start Time", 'Incorrect value parsed for "Start Time".');
        Assert.AreEqual(HybridReplicationSummary."Trigger Type"::Scheduled, HybridReplicationSummary."Trigger Type", 'Incorrect value parsed for "Trigger Type".');
        Assert.AreEqual(HybridReplicationSummary.ReplicationType::Normal, HybridReplicationSummary.ReplicationType, 'Incorrect value parsed for "Replication Type".');
        Assert.AreEqual(HybridReplicationSummary.Status::Failed, HybridReplicationSummary.Status, 'Incorrect value parsed for "Status".');
        Assert.AreEqual(ProductName, HybridReplicationSummary.Source, 'Incorrect value parsed for "Source".');
        Assert.AreEqual('Bad stuff', HybridReplicationSummary.GetDetails(), 'Incorrect value parsed for "Details".');
    end;

    [Test]
    procedure TestParseWebhookNotificationForFailedRunWithPipelineErrors()
    var
        HybridReplicationSummary: Record "Hybrid Replication Summary";
        NotificationHandler: Codeunit "Notification Handler";
        NotificationText: Text;
        RunId: Text;
        StartTime: DateTime;
        TriggerType: Text;
        ProductName: Text;
        Errors: Text;
        Status: Text;
        DetailsText: Text;
    begin
        Initialize();
        Status := Format(HybridReplicationSummary.Status::Failed);
        Errors := '"Failure 1", "Failure 2"';
        LibraryHybridManagement.SetExpectedStatus(Status, Errors);
        LibraryHybridManagement.ResetSourceProduct(ProductName);

        // [GIVEN] A valid notification payload
        TriggerType := 'Scheduled';
        NotificationText := LibraryHybridManagement.GetNotificationPayload(ProductName, RunId, StartTime, TriggerType, HybridReplicationSummary.ReplicationType::Diagnostic, ', "Status": "Failed", "Details": "bad things"');

        // [WHEN] The function to parse that payload is called
        NotificationHandler.ParseReplicationSummary(HybridReplicationSummary, NotificationText);

        // [THEN] The expected values from the payload are set in a HybridReplicationSummary record
        Assert.AreEqual(RunId, HybridReplicationSummary."Run ID", 'Incorrect value parsed for "Run ID".');
        Assert.AreEqual(StartTime, HybridReplicationSummary."Start Time", 'Incorrect value parsed for "Start Time".');
        Assert.AreEqual(HybridReplicationSummary."Trigger Type"::Scheduled, HybridReplicationSummary."Trigger Type", 'Incorrect value parsed for "Trigger Type".');
        Assert.AreEqual(HybridReplicationSummary.Status::Failed, HybridReplicationSummary.Status, 'Incorrect value parsed for "Status".');
        Assert.AreEqual(HybridReplicationSummary.ReplicationType::Diagnostic, HybridReplicationSummary.ReplicationType, 'Incorrect value parsed for "Replication Type".');
        Assert.AreEqual(ProductName, HybridReplicationSummary.Source, 'Incorrect value parsed for "Source".');
        DetailsText := HybridReplicationSummary.GetDetails();
        Assert.IsTrue(DetailsText.Contains('Failure 1\Failure 2'), 'Incorrect value parsed for "Details".');
    end;

    [Test]
    procedure TestParseWebhookNotificationForCompletedRunWithExtensionRefreshErrors()
    var
        HybridReplicationSummary: Record "Hybrid Replication Summary";
        NotificationHandler: Codeunit "Notification Handler";
        NotificationText: Text;
        RunId: Text;
        StartTime: DateTime;
        TriggerType: Text;
        ProductName: Text;
    begin
        Initialize();
        LibraryHybridManagement.ResetSourceProduct(ProductName);

        // [GIVEN] A valid notification payload
        TriggerType := 'Scheduled';
        NotificationText := LibraryHybridManagement.GetNotificationPayload(ProductName, RunId, StartTime, TriggerType, HybridReplicationSummary.ReplicationType::Normal, ', "Status": "Completed", "ExtensionRefreshFailed": { "ErrorCode": "50008", "FailedExtensions": "Late Payment Prediction, Essential Business Headlines"}');

        // [WHEN] The function to parse that payload is called
        NotificationHandler.ParseReplicationSummary(HybridReplicationSummary, NotificationText);

        // [THEN] The expected values from the payload are set in a HybridReplicationSummary record
        Assert.AreEqual(RunId, HybridReplicationSummary."Run ID", 'Incorrect value parsed for "Run ID".');
        Assert.AreEqual(StartTime, HybridReplicationSummary."Start Time", 'Incorrect value parsed for "Start Time".');
        Assert.AreEqual(HybridReplicationSummary."Trigger Type"::Scheduled, HybridReplicationSummary."Trigger Type", 'Incorrect value parsed for "Trigger Type".');
        Assert.AreEqual(HybridReplicationSummary.Status::Completed, HybridReplicationSummary.Status, 'Incorrect value parsed for "Status".');
        Assert.AreEqual(ProductName, HybridReplicationSummary.Source, 'Incorrect value parsed for "Source".');
        Assert.AreEqual(ExtensionRefreshFailureErr + ' Late Payment Prediction, Essential Business Headlines', HybridReplicationSummary.GetDetails(), 'Incorrect value parsed for "Details".');
    end;

    [Test]
    procedure TestParseWebhookNotificationForCompletedRunWithExtensionRefreshUnexpectedErrors()
    var
        HybridReplicationSummary: Record "Hybrid Replication Summary";
        NotificationHandler: Codeunit "Notification Handler";
        NotificationText: Text;
        RunId: Text;
        StartTime: DateTime;
        TriggerType: Text;
        ProductName: Text;
    begin
        Initialize();
        LibraryHybridManagement.ResetSourceProduct(ProductName);

        // [GIVEN] A valid notification payload
        TriggerType := 'Scheduled';
        NotificationText := LibraryHybridManagement.GetNotificationPayload(ProductName, RunId, StartTime, TriggerType, HybridReplicationSummary.ReplicationType::Normal, ', "Status": "Completed", "ExtensionRefreshUnexpectedError": { "ErrorCode": "50009" }');

        // [WHEN] The function to parse that payload is called
        NotificationHandler.ParseReplicationSummary(HybridReplicationSummary, NotificationText);

        // [THEN] The expected values from the payload are set in a HybridReplicationSummary record
        Assert.AreEqual(RunId, HybridReplicationSummary."Run ID", 'Incorrect value parsed for "Run ID".');
        Assert.AreEqual(StartTime, HybridReplicationSummary."Start Time", 'Incorrect value parsed for "Start Time".');
        Assert.AreEqual(HybridReplicationSummary."Trigger Type"::Scheduled, HybridReplicationSummary."Trigger Type", 'Incorrect value parsed for "Trigger Type".');
        Assert.AreEqual(HybridReplicationSummary.Status::Completed, HybridReplicationSummary.Status, 'Incorrect value parsed for "Status".');
        Assert.AreEqual(ProductName, HybridReplicationSummary.Source, 'Incorrect value parsed for "Source".');
        Assert.AreEqual(ExtensionRefreshUnexpectedFailureErr, HybridReplicationSummary.GetDetails(), 'Incorrect value parsed for "Details".');
    end;

    [Test]
    procedure TestGetNextScheduledReplicationLaterToday()
    var
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
        TodayDateTime: DateTime;
        TodayTime: Time;
        NextScheduled: DateTime;
    begin
        // [GIVEN] The intelligent cloud is scheduled for Thursday at 13:01
        Evaluate(TodayTime, '13:00');
        TodayDateTime := CreateDateTime(DMY2Date(09, 08, 2018), TodayTime);
        IntelligentCloudSetup.DeleteAll();
        IntelligentCloudSetup.Init();
        IntelligentCloudSetup.Thursday := true;
        IntelligentCloudSetup."Time to Run" := DT2Time(TodayDateTime) + 60000; // One minute in the future
        IntelligentCloudSetup.Insert();

        // [WHEN] The call to get the next scheduled run is made on Thursday at 13:00
        NextScheduled := IntelligentCloudSetup.GetNextScheduledRunDateTime(TodayDateTime);

        // [THEN] The next scheduled date time is returned as Thursday at 13:01
        Assert.AreEqual(TodayDateTime + 60000, NextScheduled, 'Unexpected next scheduled datetime');
    end;

    [Test]
    procedure TestGetNextScheduledReplicationTomorrow()
    var
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
        TodayDateTime: DateTime;
        TodayTime: Time;
        NextScheduled: DateTime;
    begin
        // [GIVEN] The intelligent cloud is scheduled for Friday at 13:00
        Evaluate(TodayTime, '13:00');
        TodayDateTime := CreateDateTime(DMY2Date(09, 08, 2018), TodayTime);
        IntelligentCloudSetup.DeleteAll();
        IntelligentCloudSetup.Init();
        IntelligentCloudSetup.Recurrence := IntelligentCloudSetup.Recurrence::Weekly;
        IntelligentCloudSetup.Friday := true;
        IntelligentCloudSetup."Time to Run" := DT2Time(TodayDateTime);
        IntelligentCloudSetup.Insert();

        // [WHEN] The call to get the next scheduled run is made on Thursday at 13:00
        NextScheduled := IntelligentCloudSetup.GetNextScheduledRunDateTime(TodayDateTime);

        // [THEN] The next scheduled date time is returned as Friday at 13:00
        Assert.AreEqual(CreateDateTime(DMY2Date(10, 08, 2018), TodayTime), NextScheduled, 'Unexpected next scheduled datetime');
    end;

    [Test]
    procedure TestGetNextScheduledReplicationNextWeek()
    var
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
        TodayDateTime: DateTime;
        TodayTime: Time;
        NextScheduled: DateTime;
    begin
        // [GIVEN] The intelligent cloud is scheduled for Sundays and Tuesdays at 13:00
        Evaluate(TodayTime, '13:00');
        TodayDateTime := CreateDateTime(DMY2Date(12, 08, 2018), TodayTime);
        IntelligentCloudSetup.DeleteAll();
        IntelligentCloudSetup.Init();
        IntelligentCloudSetup.Recurrence := IntelligentCloudSetup.Recurrence::Weekly;
        IntelligentCloudSetup.Tuesday := true;
        IntelligentCloudSetup.Sunday := true;
        IntelligentCloudSetup."Time to Run" := DT2Time(TodayDateTime);
        IntelligentCloudSetup.Insert();

        // [WHEN] The call to get the next scheduled run is made on Sunday at 13:01
        NextScheduled := IntelligentCloudSetup.GetNextScheduledRunDateTime(TodayDateTime + 60000);

        // [THEN] The next scheduled date time is returned as Tuesday at 13:00
        Assert.AreEqual(CreateDateTime(DMY2Date(14, 08, 2018), TodayTime), NextScheduled, 'Unexpected next scheduled datetime');
    end;

    [Test]
    procedure TestGetNextScheduledReplicationBeforeMidnight()
    var
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
        TodayDateTime: DateTime;
        TodayTime: Time;
        NextScheduled: DateTime;
    begin
        // [GIVEN] The intelligent cloud is scheduled for Wednesdays at 23:59
        Evaluate(TodayTime, '23:50');
        TodayDateTime := CreateDateTime(DMY2Date(15, 08, 2018), TodayTime);
        IntelligentCloudSetup.DeleteAll();
        IntelligentCloudSetup.Init();
        IntelligentCloudSetup.Recurrence := IntelligentCloudSetup.Recurrence::Weekly;
        IntelligentCloudSetup.Wednesday := true;
        IntelligentCloudSetup."Time to Run" := DT2Time(TodayDateTime) + (9 * 60 * 1000); // 23:59
        IntelligentCloudSetup.Insert();

        // [WHEN] The call to get the next scheduled run is made on Wednesday at 23:50
        NextScheduled := IntelligentCloudSetup.GetNextScheduledRunDateTime(TodayDateTime);

        // [THEN] The next scheduled date time is returned as Wednesday (today) at 23:59
        Assert.AreEqual(CreateDateTime(DMY2Date(15, 08, 2018), IntelligentCloudSetup."Time to Run"), NextScheduled, 'Unexpected next scheduled datetime');
    end;

    [Test]
    procedure TestGetNextScheduledReplicationAfterMidnight()
    var
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
        TodayDateTime: DateTime;
        TodayTime: Time;
        NextScheduled: DateTime;
    begin
        // [GIVEN] The intelligent cloud is scheduled for Wednesdays at 23:59
        Evaluate(TodayTime, '00:00');
        TodayDateTime := CreateDateTime(DMY2Date(16, 08, 2018), TodayTime);
        IntelligentCloudSetup.DeleteAll();
        IntelligentCloudSetup.Init();
        IntelligentCloudSetup.Recurrence := IntelligentCloudSetup.Recurrence::Weekly;
        IntelligentCloudSetup.Wednesday := true;
        IntelligentCloudSetup."Time to Run" := DT2Time(TodayDateTime - 60000); // 23:59
        IntelligentCloudSetup.Insert();

        // [WHEN] The call to get the next scheduled run is made on Thursday at 00:00
        NextScheduled := IntelligentCloudSetup.GetNextScheduledRunDateTime(TodayDateTime);

        // [THEN] The next scheduled date time is returned as next Wednesday at 23:59
        Assert.AreEqual(CreateDateTime(DMY2Date(22, 08, 2018), IntelligentCloudSetup."Time to Run"), NextScheduled, 'Unexpected next scheduled datetime');
    end;

    [Test]
    procedure TestGetMessageText()
    var
        HybridMessageManagement: Codeunit "Hybrid Message Management";
        Message: Text;
        InnerMessage: Text;
    begin
        InnerMessage := 'Sample inner message';
        Message := HybridMessageManagement.ResolveMessageCode('INIT', InnerMessage);
        Assert.AreNotEqual('', Message, 'Message not resolved for INIT');
        Assert.AreNotEqual(InnerMessage, Message, 'Message not resolved for INIT');

        Message := HybridMessageManagement.ResolveMessageCode('Unknown', InnerMessage);
        Assert.AreEqual(InnerMessage, Message, 'Unresolved code should default to inner message.');
    end;

    [Test]
    procedure TestUpdateReplicationStatusUpdatesStatusForInProgressRecordsWhenSucceeded()
    var
        HybridReplicationSummary: Record "Hybrid Replication Summary";
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        RunId: Text;
        Status: Text;
        Errors: Text;
    begin
        // [SCENARIO 291819] User can refresh the status of replication runs
        Initialize();
        RunId := CreateGuid();

        IntelligentCloudSetup.Insert();

        // [GIVEN] An in-progress record exists in the system
        HybridReplicationSummary.CreateInProgressRecord(RunId, HybridReplicationSummary.ReplicationType::Normal);

        // [GIVEN] The replication run has succeeded meanwhile
        Status := 'Succeeded';
        Errors := '[]';
        LibraryHybridManagement.SetExpectedStatus(Status, Errors);

        // [WHEN] The call to RefreshReplicationStatus is made
        HybridCloudManagement.RefreshReplicationStatus();

        // [THEN] The summary record gets updated with the new status
        HybridReplicationSummary.Get(RunId);
        Assert.AreEqual(HybridReplicationSummary.Status::Completed, HybridReplicationSummary.Status, 'Status not updated.');
    end;

    [Test]
    procedure TestUpdateReplicationStatusUpdatesStatusForInProgressRecordsWhenFailed()
    var
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
        HybridReplicationSummary: Record "Hybrid Replication Summary";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        RunId: Text;
        Status: Text;
        Errors: Text;
    begin
        // [SCENARIO 291819] User can refresh the status of replication runs
        Initialize();
        RunId := CreateGuid();
        IntelligentCloudSetup.Insert();

        // [GIVEN] An in-progress record exists in the system
        HybridReplicationSummary.CreateInProgressRecord(RunId, HybridReplicationSummary.ReplicationType::Normal);

        // [GIVEN] The replication run has failed meanwhile
        Status := 'Failed';
        Errors := '"Small failure 1", "Big failure 2"';
        LibraryHybridManagement.SetExpectedStatus(Status, Errors);

        // [WHEN] The call to RefreshReplicationStatus is made
        HybridCloudManagement.RefreshReplicationStatus();

        // [THEN] The summary record gets updated with the new failed status
        HybridReplicationSummary.Get(RunId);
        Assert.AreEqual(HybridReplicationSummary.Status::Failed, HybridReplicationSummary.Status, 'Status not updated.');
        Assert.AreEqual('Small failure 1\Big failure 2', HybridReplicationSummary.GetDetails(), 'Details should be empty.');
    end;

    [Test]
    procedure CleanupNotificationDisablesMigrationAndInsertsSummary()
    var
        IntelligentCloud: Record "Intelligent Cloud";
        HybridReplicationSummary: Record "Hybrid Replication Summary";
        Product: Text;
        IntelligentCloudExists: Boolean;
    begin
        // [GIVEN] Migration is enabled
        Initialize();
        Product := CopyStr(CreateGuid(), 1, 10);
        LibraryHybridManagement.ResetSourceProduct(Product);

        IntelligentCloudExists := IntelligentCloud.Get();
        IntelligentCloud.Enabled := true;
        if IntelligentCloudExists then
            IntelligentCloud.Modify()
        else
            IntelligentCloud.Insert();

        HybridReplicationSummary.DeleteAll();

        // [WHEN] A cleanup webhook notification arrives
        InsertNotification('IntelligentCloudService_' + Product, '{ "ServiceType": "TenantCleanedUp" }');

        // [THEN] Migration is disabled
        IntelligentCloud.Get();
        Assert.IsFalse(IntelligentCloud.Enabled, 'Intelligent cloud should have been disabled.');

        // [THEN] Replication summary record is inserted to indicate disablement
        HybridReplicationSummary.FindFirst();
        Assert.AreEqual(Product, HybridReplicationSummary.Source, 'Unexpected source');
    end;

    [Test]
    procedure TestValidatePlatformEnabledReportLayouts()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        TableMetadata: Record "Table Metadata";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        TableIDs: List of [Integer];
        TableID: Integer;
    begin
        // [SCENARIO] All four platform-enabled report-layout tables pass replication validation.
        InitializeReplicationValidation();

        // [GIVEN] Each report-layout table has an enabled status row and permits status modifications.
        TableIDs.Add(Database::"Tenant Report Layout");
        TableIDs.Add(Database::"Tenant Report Layout Selection");
        TableIDs.Add(Database::"Tenant Report Layout Override");
        TableIDs.Add(Database::"Tenant Report Layout Cfg");
        foreach TableID in TableIDs do begin
            TableMetadata.Get(TableID);
            if IntelligentCloudStatus.Get(TableMetadata.Name, '') then
                IntelligentCloudStatus.Delete();

            IntelligentCloudStatus.Init();
            IntelligentCloudStatus."Table Id" := TableID;
            IntelligentCloudStatus."Table Name" := TableMetadata.Name;
            IntelligentCloudStatus."Company Name" := '';
            IntelligentCloudStatus."Replicate Data" := true;
            IntelligentCloudStatus.Insert(false);
            IntelligentCloudStatus."Synced Version" := 1;
            IntelligentCloudStatus.Modify(false);
        end;

        // [WHEN] The replication configuration is validated.
        HybridCloudManagement.ValidateCustomMigrationTables();

        // [THEN] Validation succeeds without rejecting any report-layout table.
        foreach TableID in TableIDs do begin
            TableMetadata.Get(TableID);
            IntelligentCloudStatus.Get(TableMetadata.Name, '');
            IntelligentCloudStatus.Delete();
        end;
    end;

    [Test]
    procedure TestProtectedStatusInsertWithoutTriggersRejected()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
    begin
        // [SCENARIO] An enabled protected status row cannot be inserted with table triggers disabled.
        // [GIVEN] A protected table is selected for replication.
        InitializeProtectedSystemTable(IntelligentCloudStatus);
        IntelligentCloudSetup.Get();
        IntelligentCloudSetup."Custom Migration Enabled" := false;
        IntelligentCloudSetup.Modify(false);
        IntelligentCloudStatus.Delete();
        IntelligentCloudStatus."Replicate Data" := true;

        // [WHEN] The enabled row is inserted without running table triggers.
        asserterror IntelligentCloudStatus.Insert(false);

        // [THEN] The protected-table insertion is rejected.
        Assert.ExpectedError('The replication properties of the table Access Control cannot be changed because it is internal.');
    end;

    [Test]
    procedure TestProtectedStatusInsertWithTriggersRejected()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
    begin
        // [SCENARIO] An enabled protected status row cannot be inserted with table triggers enabled.
        // [GIVEN] A protected table is selected for replication.
        InitializeProtectedSystemTable(IntelligentCloudStatus);
        IntelligentCloudStatus.Delete();
        IntelligentCloudStatus."Replicate Data" := true;

        // [WHEN] The enabled row is inserted while running table triggers.
        asserterror IntelligentCloudStatus.Insert(true);

        // [THEN] The protected-table insertion is rejected.
        Assert.ExpectedError('The replication properties of the table Access Control cannot be changed because it is internal.');
    end;

    [Test]
    procedure TestProtectedInsertCheckResumesAfterOverride()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
    begin
        // [SCENARIO] The OnPrem override permits only the fixture insert.
        InitializeProtectedSystemTable(IntelligentCloudStatus);
        IntelligentCloudStatus.Delete();

        // [GIVEN] An enabled protected fixture was inserted through the regular AL record interface.
        LibraryHybridManagement.InsertEnabledProtectedStatus(IntelligentCloudStatus);
        Assert.IsTrue(IntelligentCloudStatus."Replicate Data", 'The recovery fixture must have replication enabled.');
        IntelligentCloudStatus.Delete();
        Commit();

        // [WHEN] Another enabled protected status is inserted without an override.
        asserterror IntelligentCloudStatus.Insert(false);

        // [THEN] Normal insertion validation has resumed.
        Assert.ExpectedError('The replication properties of the table Access Control cannot be changed because it is internal.');
    end;

    [Test]
    procedure TestProtectedInsertCheckResumesAfterFailedOverride()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        CloudMigReplicateDataMgt: Codeunit "Cloud Mig. Replicate Data Mgt.";
    begin
        // [SCENARIO] A failed insertion does not leave the OnPrem override enabled.
        InitializeProtectedSystemTable(IntelligentCloudStatus);
        IntelligentCloudStatus."Replicate Data" := true;

        // [GIVEN] An overridden insert fails because the status key already exists.
        CloudMigReplicateDataMgt.SkipNextIntelligentCloudStatusInsertCheck();
        Assert.IsFalse(IntelligentCloudStatus.Insert(false), 'The override must not bypass the duplicate-key constraint.');

        // [WHEN] The enabled protected row is inserted again without an override.
        asserterror IntelligentCloudStatus.Insert(false);

        // [THEN] The validation error occurs before the duplicate-key error.
        Assert.ExpectedError('The replication properties of the table Access Control cannot be changed because it is internal.');
    end;

    [Test]
    procedure TestExcludedProtectedStatusInsertAllowed()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
    begin
        // [SCENARIO] Protected tables can have persisted status rows when replication is disabled.
        // [GIVEN] A protected table is excluded from replication.
        InitializeProtectedSystemTable(IntelligentCloudStatus);
        IntelligentCloudStatus.Delete();

        // [WHEN] The excluded status row is inserted.
        IntelligentCloudStatus.Insert(false);

        // [THEN] Its status is persisted without enabling replication.
        IntelligentCloudStatus.Get('Access Control', '');
        Assert.IsFalse(IntelligentCloudStatus."Replicate Data", 'An excluded protected status row must remain excluded.');
    end;

    [Test]
    procedure TestTemporaryProtectedStatusInsertAllowed()
    var
        TempIntelligentCloudStatus: Record "Intelligent Cloud Status" temporary;
    begin
        // [SCENARIO] Temporary status rows do not change persistent replication settings.
        // [GIVEN] An enabled protected status row exists only in memory.
        TempIntelligentCloudStatus."Table Id" := Database::"Access Control";
        TempIntelligentCloudStatus."Table Name" := 'Access Control';
        TempIntelligentCloudStatus."Replicate Data" := true;

        // [WHEN] The temporary row is inserted.
        TempIntelligentCloudStatus.Insert(false);

        // [THEN] The temporary row is available without being subject to persistent replication validation.
        Assert.IsTrue(TempIntelligentCloudStatus.Get('Access Control', ''), 'The temporary status row should be available.');
    end;

    [Test]
    procedure TestLegacyRecordLinkStatusInsertAllowed()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        PreviousIntelligentCloudStatus: Record "Intelligent Cloud Status";
        StatusExisted: Boolean;
    begin
        // [SCENARIO] Record Link retains its legacy exception for enabled status insertion.
        InitializeReplicationValidation();

        // [GIVEN] An enabled Record Link status row is ready for insertion.
        StatusExisted := IntelligentCloudStatus.Get('Record Link', '');
        if StatusExisted then begin
            PreviousIntelligentCloudStatus := IntelligentCloudStatus;
            IntelligentCloudStatus.Delete();
        end;
        IntelligentCloudStatus.Init();
        IntelligentCloudStatus."Table Id" := Database::"Record Link";
        IntelligentCloudStatus."Table Name" := 'Record Link';
        IntelligentCloudStatus."Company Name" := '';
        IntelligentCloudStatus."Replicate Data" := true;

        // [WHEN] The enabled status row is inserted.
        IntelligentCloudStatus.Insert(false);

        // [THEN] The legacy table is allowed to remain enabled.
        IntelligentCloudStatus.Get('Record Link', '');
        Assert.IsTrue(IntelligentCloudStatus."Replicate Data", 'Record Link must retain its supported migration exception.');

        IntelligentCloudStatus.Delete();
        if StatusExisted then begin
            IntelligentCloudStatus := PreviousIntelligentCloudStatus;
            IntelligentCloudStatus.Insert(false);
        end;
    end;

    [Test]
    procedure TestExcludedProtectedStatusCanBeReset()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        PreviousIntelligentCloudStatus: Record "Intelligent Cloud Status";
        TempPreviousIntelligentCloudStatus: Record "Intelligent Cloud Status" temporary;
        HybridDeployment: Codeunit "Hybrid Deployment";
    begin
        // [SCENARIO] Resetting replication progress succeeds when excluded protected status rows exist.
        InitializeProtectedSystemTable(IntelligentCloudStatus);

        // [GIVEN] Existing synchronization progress is saved for restoration after the test.
        PreviousIntelligentCloudStatus.SetFilter("Synced Version", '<>0');
        if PreviousIntelligentCloudStatus.FindSet() then
            repeat
                TempPreviousIntelligentCloudStatus := PreviousIntelligentCloudStatus;
                TempPreviousIntelligentCloudStatus.Insert();
            until PreviousIntelligentCloudStatus.Next() = 0;

        // [GIVEN] An excluded protected table has saved replication progress.
        IntelligentCloudStatus."Synced Version" := 42;
        IntelligentCloudStatus.Modify(false);

        // [WHEN] The existing full-reset operation clears synchronization progress.
        HybridDeployment.ResetCloudData();

        // [THEN] The protected table remains excluded and its progress is reset.
        IntelligentCloudStatus.Get('Access Control', '');
        Assert.IsFalse(IntelligentCloudStatus."Replicate Data", 'Resetting progress must not enable an excluded protected table.');
        Assert.AreEqual(0, IntelligentCloudStatus."Synced Version", 'Excluded protected tables must not prevent synchronization progress from being reset.');

        if TempPreviousIntelligentCloudStatus.FindSet() then
            repeat
                PreviousIntelligentCloudStatus.Get(TempPreviousIntelligentCloudStatus."Table Name", TempPreviousIntelligentCloudStatus."Company Name");
                PreviousIntelligentCloudStatus."Synced Version" := TempPreviousIntelligentCloudStatus."Synced Version";
                PreviousIntelligentCloudStatus.Modify(false);
            until TempPreviousIntelligentCloudStatus.Next() = 0;
        Commit();
    end;

    [Test]
    procedure TestWronglyIncludedProtectedTableCanBeExcluded()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        CloudMigReplicateDataMgt: Codeunit "Cloud Mig. Replicate Data Mgt.";
    begin
        // [SCENARIO] A wrongly included protected table can be excluded through the existing API.
        InitializeProtectedSystemTable(IntelligentCloudStatus);

        // [GIVEN] A protected status row was populated with replication enabled.
        IntelligentCloudStatus.Delete();
        LibraryHybridManagement.InsertEnabledProtectedStatus(IntelligentCloudStatus);

        // [WHEN] The existing exclusion procedure is called.
        CloudMigReplicateDataMgt.ExcludeTableFromReplication(Database::"Access Control", '');

        // [THEN] The protected table is excluded without deleting its status row.
        IntelligentCloudStatus.Get('Access Control', '');
        Assert.IsFalse(IntelligentCloudStatus."Replicate Data", 'A wrongly included protected table must be excludable.');
        Commit();
    end;

    [Test]
    procedure TestProtectedStatusReplicationEnableRejected()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
    begin
        // [SCENARIO] A protected table cannot be enabled through a direct status modification.
        // [GIVEN] An excluded protected status row exists in the database.
        InitializeProtectedSystemTable(IntelligentCloudStatus);
        IntelligentCloudStatus."Replicate Data" := true;

        // [WHEN] Replication is enabled without running table triggers.
        asserterror IntelligentCloudStatus.Modify(false);

        // [THEN] The protected-table modification is rejected.
        Assert.ExpectedError('The replication properties of the table Access Control cannot be changed because it is internal.');
    end;

    [Test]
    procedure TestProtectedStatusBulkReplicationEnableRejected()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
    begin
        // [SCENARIO] A protected table cannot be enabled through a bulk status modification.
        // [GIVEN] An excluded protected status row is selected for modification.
        InitializeProtectedSystemTable(IntelligentCloudStatus);
        IntelligentCloudStatus.SetRange("Table Id", Database::"Access Control");

        // [WHEN] Replication is enabled through ModifyAll without running table triggers.
        asserterror IntelligentCloudStatus.ModifyAll("Replicate Data", true, false);

        // [THEN] The protected-table modification is rejected.
        Assert.ExpectedError('The replication properties of the table Access Control cannot be changed because it is internal.');
    end;

    [Test]
    procedure TestReplicationRejectsEnabledProtectedSystemTable()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
    begin
        // [SCENARIO] Replication validation rejects a protected table that is already enabled.
        InitializeReplicationValidation();

        // [GIVEN] A protected table has an enabled status row inserted without an AL modification.
        IntelligentCloudStatus.SetRange("Table Id", Database::"Access Control");
        IntelligentCloudStatus.DeleteAll();
        IntelligentCloudStatus.Reset();
        IntelligentCloudStatus.Init();
        IntelligentCloudStatus."Table Id" := Database::"Access Control";
        IntelligentCloudStatus."Table Name" := 'Access Control';
        LibraryHybridManagement.InsertEnabledProtectedStatus(IntelligentCloudStatus);

        // [WHEN] The replication configuration is validated.
        asserterror HybridCloudManagement.ValidateCustomMigrationTables();

        // [THEN] The enabled protected table is reported and replication is blocked.
        Assert.ExpectedError('The replication properties of the following tables cannot be changed because they are internal. Changing the replication of the sensitive tables is not allowed: Access Control');

        IntelligentCloudStatus.Get('Access Control', '');
        IntelligentCloudStatus."Replicate Data" := false;
        IntelligentCloudStatus.Modify(false);
        Commit();
    end;

    [Test]
    procedure TestValidationReportsEachProtectedStatusWithSameTableId()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        CloudMigReplicateDataMgt: Codeunit "Cloud Mig. Replicate Data Mgt.";
        FirstTableName: Text[250];
        SecondTableName: Text[250];
    begin
        // [SCENARIO] Reusing a table's eligibility result still reports every enabled protected status row.
        InitializeReplicationValidation();
        FirstTableName := Format(CreateGuid());
        SecondTableName := Format(CreateGuid());

        // [GIVEN] Two enabled protected status rows share the same table ID.
        IntelligentCloudStatus."Table Id" := Database::"Access Control";
        IntelligentCloudStatus."Table Name" := FirstTableName;
        LibraryHybridManagement.InsertEnabledProtectedStatus(IntelligentCloudStatus);
        IntelligentCloudStatus.Init();
        IntelligentCloudStatus."Table Id" := Database::"Access Control";
        IntelligentCloudStatus."Table Name" := SecondTableName;
        LibraryHybridManagement.InsertEnabledProtectedStatus(IntelligentCloudStatus);

        // [WHEN] All enabled migration status rows are validated.
        asserterror CloudMigReplicateDataMgt.CheckCanChangeAllIntelligentCloudStatus();

        // [THEN] Both rows are included in the error even though their eligibility result is shared.
        Assert.ExpectedError(FirstTableName);
        Assert.ExpectedError(SecondTableName);

        IntelligentCloudStatus.Get(FirstTableName, '');
        IntelligentCloudStatus.Delete();
        IntelligentCloudStatus.Get(SecondTableName, '');
        IntelligentCloudStatus.Delete();
        Commit();
    end;

    local procedure InitializeReplicationValidation()
    var
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
        ReplicationTableMapping: Record "Replication Table Mapping";
        MigrationSetupMapping: Record "Migration Setup Table Mapping";
    begin
        Initialize();
        ReplicationTableMapping.DeleteAll();
        MigrationSetupMapping.DeleteAll();
        IntelligentCloudSetup."Custom Migration Enabled" := true;
        IntelligentCloudSetup.Insert();
    end;

    local procedure InitializeProtectedSystemTable(var IntelligentCloudStatus: Record "Intelligent Cloud Status")
    begin
        InitializeReplicationValidation();
        IntelligentCloudStatus.SetRange("Table Id", Database::"Access Control");
        IntelligentCloudStatus.DeleteAll();
        IntelligentCloudStatus.Reset();
        IntelligentCloudStatus.Init();
        IntelligentCloudStatus."Table Id" := Database::"Access Control";
        IntelligentCloudStatus."Table Name" := 'Access Control';
        IntelligentCloudStatus.Insert(false);
        Commit();
    end;

    [Test]
    procedure TestStatusTableIdCannotBeChanged()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
    begin
        // [SCENARIO] Excluding a status row does not permit changing the ID assigned to its physical table name.
        Initialize();
        HybridCloudManagement.RefreshIntelligentCloudStatusTable();

        // [GIVEN] A report-layout status row is assigned a different table ID and marked as excluded.
        IntelligentCloudStatus.SetRange("Table Id", Database::"Tenant Report Layout");
        IntelligentCloudStatus.FindFirst();
        IntelligentCloudStatus."Table Id" := Database::Customer;
        IntelligentCloudStatus."Replicate Data" := false;

        // [WHEN] The changed identity is persisted without running table triggers.
        asserterror IntelligentCloudStatus.Modify(false);

        // [THEN] The ID no longer matches the stored name-to-ID correspondence and is rejected.
        Assert.ExpectedError('does not match its stored table ID');
    end;

    [Test]
    procedure TestRefreshRepairsStatusTableIdentity()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        PreviousIntelligentCloudStatus: Record "Intelligent Cloud Status";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
    begin
        // [SCENARIO] Native refresh repairs a mismatched table ID without resetting replication choices or progress.
        Initialize();
        HybridCloudManagement.RefreshIntelligentCloudStatusTable();
        IntelligentCloudStatus.SetRange("Table Id", Database::"Tenant Report Layout");
        IntelligentCloudStatus.FindFirst();
        PreviousIntelligentCloudStatus := IntelligentCloudStatus;

        // [GIVEN] An existing physical report-layout table has the wrong ID recorded in its status row.
        IntelligentCloudStatus.Delete();
        IntelligentCloudStatus."Table Id" := Database::Customer;
        IntelligentCloudStatus."Replicate Data" := false;
        IntelligentCloudStatus."Synced Version" := 42;
        IntelligentCloudStatus.Insert(false);

        // [WHEN] The native refresh used by table selection reconstructs the name-to-ID correspondence.
        HybridCloudManagement.RefreshIntelligentCloudStatusTable();
        SelectLatestVersion(Database::"Intelligent Cloud Status");

        // [THEN] The ID matches the physical table, while the exclusion and saved progress are preserved.
        IntelligentCloudStatus.Get(PreviousIntelligentCloudStatus."Table Name", PreviousIntelligentCloudStatus."Company Name");
        Assert.AreEqual(Database::"Tenant Report Layout", IntelligentCloudStatus."Table Id", 'Refresh must restore the ID belonging to the physical table name.');
        Assert.IsFalse(IntelligentCloudStatus."Replicate Data", 'Repairing the table ID must preserve an existing exclusion.');
        Assert.AreEqual(42, IntelligentCloudStatus."Synced Version", 'Repairing the table ID must preserve synchronization progress.');

        IntelligentCloudStatus."Replicate Data" := PreviousIntelligentCloudStatus."Replicate Data";
        IntelligentCloudStatus."Synced Version" := PreviousIntelligentCloudStatus."Synced Version";
        IntelligentCloudStatus.Modify(false);
        Commit();
    end;

    [Test]
    [HandlerFunctions('OnPremDevelopmentMessageHandler')]
    procedure TestOnPremDevelopmentRefreshesMigrationStatus()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        HybridDeploymentSetup: Record "Hybrid Deployment Setup";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        PreviousHandlerCodeunitId: Integer;
        PreviousReplicateData: Boolean;
        PreviousSyncedVersion: BigInteger;
    begin
        // [SCENARIO] Enabling OnPrem development refreshes missing statuses without overwriting existing state.
        Initialize();

        // [GIVEN] OnPrem development is disabled and a report-layout status row is missing.
        HybridDeploymentSetup.Get();
        PreviousHandlerCodeunitId := HybridDeploymentSetup."Handler Codeunit ID";
        IntelligentCloudStatus.SetRange("Table Id", Database::"Tenant Report Layout");
        IntelligentCloudStatus.DeleteAll();

        // [WHEN] OnPrem development is enabled.
        HybridCloudManagement.EnableDisableOnPremDevelopment();

        // [THEN] The missing status row is populated.
        Assert.IsTrue(IntelligentCloudStatus.FindFirst(), 'Enabling OnPrem development should populate missing migration status records.');

        // [GIVEN] An existing row has a replication choice and synced version, and another row is missing.
        PreviousReplicateData := IntelligentCloudStatus."Replicate Data";
        PreviousSyncedVersion := IntelligentCloudStatus."Synced Version";
        IntelligentCloudStatus."Replicate Data" := false;
        IntelligentCloudStatus."Synced Version" := 42;
        IntelligentCloudStatus.Modify();

        IntelligentCloudStatus.SetRange("Table Id", Database::"Tenant Report Layout Selection");
        IntelligentCloudStatus.DeleteAll();

        // [WHEN] OnPrem development is disabled.
        HybridCloudManagement.EnableDisableOnPremDevelopment();

        // [THEN] Disabling the mode does not populate the missing row.
        Assert.IsTrue(IntelligentCloudStatus.IsEmpty(), 'Disabling OnPrem development should not refresh migration status records.');

        // [WHEN] OnPrem development is enabled again.
        HybridCloudManagement.EnableDisableOnPremDevelopment();

        // [THEN] Missing rows are restored while existing replication state is preserved.
        Assert.IsTrue(IntelligentCloudStatus.FindFirst(), 'Re-enabling OnPrem development should restore missing migration status records.');
        IntelligentCloudStatus.SetRange("Table Id", Database::"Tenant Report Layout");
        IntelligentCloudStatus.FindFirst();
        Assert.IsFalse(IntelligentCloudStatus."Replicate Data", 'Refreshing migration status should preserve existing replication choices.');
        Assert.AreEqual(42, IntelligentCloudStatus."Synced Version", 'Refreshing migration status should preserve the synced version.');

        IntelligentCloudStatus."Replicate Data" := PreviousReplicateData;
        IntelligentCloudStatus."Synced Version" := PreviousSyncedVersion;
        IntelligentCloudStatus.Modify();

        HybridDeploymentSetup.Get();
        HybridDeploymentSetup."Handler Codeunit ID" := PreviousHandlerCodeunitId;
        HybridDeploymentSetup.Modify();
    end;

    [Test]
    procedure TestMigrateRecordLinksNoMappings()
    var
        ReplicationRecordLinkBuffer: Record "Replication Record Link Buffer";
        RecordLink: Record "Record Link";
        RecordLinkMapping: Record "Record Link Mapping";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        RecordLinkCount: Integer;
        ReplicationRecordLinkBufferCount: Integer;
    begin
        // [GIVEN] Setup buffer with sample data
        ReplicationRecordLinkBuffer.DeleteAll();
        RecordLink.DeleteAll();
        RecordLinkMapping.DeleteAll();
        CreateReplicationRecordLinkBuffers();
        CreateRecordLinks();
        RecordLinkCount := RecordLink.Count();
        ReplicationRecordLinkBufferCount := ReplicationRecordLinkBuffer.Count();

        // [WHEN] Call migration
        HybridCloudManagement.MigrateRecordLinks();

        // [THEN] Record link and Record link mapping should be created
        Assert.AreEqual(RecordLinkCount + ReplicationRecordLinkBufferCount, RecordLink.Count(), 'Record links not created');
        Assert.AreEqual(ReplicationRecordLinkBufferCount, RecordLinkMapping.Count(), 'Record link mappings not created');
        RecordLinkMapping.FindSet();
        repeat
            ReplicationRecordLinkBuffer.Get(RecordLinkMapping."Source ID", RecordLinkMapping.Company);
            RecordLink.Get(RecordLinkMapping."Target ID");
            VerifyRecordLink(ReplicationRecordLinkBuffer, RecordLink);
        until RecordLinkMapping.Next() = 0;
    end;

    [Test]
    procedure TestMigrateRecordLinksExistingMappings()
    var
        ReplicationRecordLinkBuffer: Record "Replication Record Link Buffer";
        RecordLink: Record "Record Link";
        RecordLinkMapping: Record "Record Link Mapping";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        RecordLinkCount: Integer;
        ReplicationRecordLinkBufferCount: Integer;
        RecordLinkMappingCount: Integer;
    begin
        // [GIVEN] Setup buffer with sample data
        ReplicationRecordLinkBuffer.DeleteAll();
        RecordLink.DeleteAll();
        RecordLinkMapping.DeleteAll();
        CreateReplicationRecordLinkBuffers();
        CreateRecordLinks();
        ReplicationRecordLinkBuffer.FindLast();
        RecordLink.FindLast();
        CreateRecordLinkMapping(ReplicationRecordLinkBuffer, RecordLink);
        RecordLinkCount := RecordLink.Count();
        ReplicationRecordLinkBufferCount := ReplicationRecordLinkBuffer.Count();
        RecordLinkMappingCount := RecordLinkMapping.Count();

        // [WHEN] Call migration
        HybridCloudManagement.MigrateRecordLinks();

        // [THEN] Record link and Record link mapping should be created
        Assert.AreEqual(RecordLinkCount + ReplicationRecordLinkBufferCount - RecordLinkMappingCount, RecordLink.Count(), 'Record links not created');
        Assert.AreEqual(ReplicationRecordLinkBufferCount, RecordLinkMapping.Count(), 'Record link mappings not created');
        RecordLinkMapping.FindSet();
        repeat
            ReplicationRecordLinkBuffer.Get(RecordLinkMapping."Source ID", RecordLinkMapping.Company);
            RecordLink.Get(RecordLinkMapping."Target ID");
            VerifyRecordLink(ReplicationRecordLinkBuffer, RecordLink);
        until RecordLinkMapping.Next() = 0;
    end;

    [Test]
    procedure TestMigrateRecordLinksDataTransfer()
    var
        ReplicationRecordLinkBuffer: Record "Replication Record Link Buffer";
        RecordLink: Record "Record Link";
        RecordLinkMapping: Record "Record Link Mapping";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        ReplicationRecordLinkBufferCount: Integer;
    begin
        // [GIVEN] Setup buffer with sample data
        LibraryHybridManagement.SetAdlMigrationEnabled(true);
        ReplicationRecordLinkBuffer.DeleteAll();
        RecordLink.DeleteAll();
        RecordLinkMapping.DeleteAll();
        CreateReplicationRecordLinkBuffers();
        ReplicationRecordLinkBufferCount := ReplicationRecordLinkBuffer.Count();

        // [WHEN] Call migration
        HybridCloudManagement.MigrateRecordLinks();

        // [THEN] Record link and Record link mapping should be created
        Assert.AreEqual(ReplicationRecordLinkBufferCount, RecordLink.Count(), 'Record links not created');
        Assert.AreEqual(ReplicationRecordLinkBufferCount, RecordLinkMapping.Count(), 'Record link mappings not created');
        RecordLinkMapping.FindSet();
        repeat
            ReplicationRecordLinkBuffer.Get(RecordLinkMapping."Source ID", RecordLinkMapping.Company);
            RecordLink.Get(RecordLinkMapping."Target ID");
            VerifyRecordLink(ReplicationRecordLinkBuffer, RecordLink);
        until RecordLinkMapping.Next() = 0;
    end;

    [Test]
    procedure TestMigrateRecordLinksCompanyStatus()
    var
        ReplicationRecordLinkBuffer: Record "Replication Record Link Buffer";
        RecordLink: Record "Record Link";
        RecordLinkMapping: Record "Record Link Mapping";
        HybridCompanyStatus: Record "Hybrid Company Status";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
    begin
        // [GIVEN] Setup buffer with sample data
        ReplicationRecordLinkBuffer.DeleteAll();
        RecordLink.DeleteAll();
        RecordLinkMapping.DeleteAll();
        CreateReplicationRecordLinkBuffers();
        CreateRecordLinks();

        // [WHEN] Call migration
        HybridCloudManagement.MigrateRecordLinks();

        // [THEN] Company status is updated
        HybridCompanyStatus.Get();
        Assert.IsTrue(HybridCompanyStatus."Record Link Move Completed", 'Record links migration status not updated');
    end;

    [Test]
    procedure TestMigrationValidation()
    var
        MigrationValidationError: Record "Migration Validation Error";
        Customer: Record Customer;
        HybridCompanyStatus: Record "Hybrid Company Status";
        MigrationValidation: Codeunit "Migration Validation";
    begin
        // [GIVEN] A company migration is being validated
        InitMigrationValidationTests();

        // [WHEN] No customers were migrated, but were expected
        MigrationValidation.RunTests(false);

        // [THEN] The migration will fail, and there will be corresponding validation error entries
        HybridCompanyStatus.Get(CompanyName());
        Assert.IsTrue(HybridCompanyStatus.Validated, 'The company should have been validated.');
        Assert.RecordCount(MigrationValidationError, 1);
        MigrationValidationError.FindFirst();
        Assert.AreEqual('Missing TEST-1', MigrationValidationError."Test Description", 'Incorrect test description');
        Assert.AreEqual(false, MigrationValidationError."Is Warning", 'Incorrect value for Is Warning');
        Assert.IsTrue(GetDidValiationErrorFailTheMigration(), 'The migration should be in a failed state.');

        // Reset
        MigrationValidation.DeleteMigrationValidationEntriesForCompany();

        // [WHEN] Some of the customers were created
        // Create Customer TEST-1
        InitMigrationValidationTest_CustomerTest1();
        MigrationValidation.RunTests(false);

        // [THEN] The migration will fail, and there will be corresponding validation error entries
        Assert.IsTrue(GetDidValiationErrorFailTheMigration(), 'The migration should be in a failed state.');
        Assert.RecordCount(MigrationValidationError, 1);
        MigrationValidationError.FindFirst();
        Assert.AreEqual('Missing TEST-2', MigrationValidationError."Test Description", 'Incorrect test description');
        Assert.AreEqual(false, MigrationValidationError."Is Warning", 'Incorrect value for Is Warning');

        // Reset
        MigrationValidation.DeleteMigrationValidationEntriesForCompany();

        // [WHEN] All the customers were created and correct
        InitMigrationValidationTest_CustomerTest1();
        InitMigrationValidationTest_CustomerTest2();

        // [THEN] No validation progress should be recorded for either Customers.
        // Note: The source table will normally be the staging table, but for testing the Customer table is sufficient
        Assert.IsFalse(CustomerHasNotBeenValidated(CustomerId1Tok), 'Customer 1 should not have validation progress recorded.');
        Assert.IsFalse(CustomerHasNotBeenValidated(CustomerId2Tok), 'Customer 2 should not have validation progress recorded.');

        MigrationValidation.RunTests(false);

        // [THEN] The migration will be successful, and there won't be any validation error entries
        Assert.IsFalse(GetDidValiationErrorFailTheMigration(), 'The migration should be in a failed state.');
        Assert.RecordCount(MigrationValidationError, 0);

        // [THEN] Validation progress will be recorded for both Customers.
        // Note: The source table will normally be the staging table, but for testing the Customer table is sufficient
        Assert.IsTrue(CustomerHasNotBeenValidated(CustomerId1Tok), 'Customer 1 should have validation progress recorded.');
        Assert.IsTrue(CustomerHasNotBeenValidated(CustomerId2Tok), 'Customer 2 should have validation progress recorded.');

        // Reset
        MigrationValidation.DeleteMigrationValidationEntriesForCompany();

        // [WHEN] Some values are unexpected
        Customer.GET(CustomerId1Tok);
        Customer.Name := 'Wrong name';
        Customer."Name 2" := 'Wrong name 2';
        Customer.Modify();

        MigrationValidation.RunTests(false);

        // [TEST] The correct validation error records will be added
        // The migration will be in a failed state because there is an entry that isn't a warning
        Assert.RecordCount(MigrationValidationError, 2);
        Assert.IsTrue(GetDidValiationErrorFailTheMigration(), 'The migration should be in a failed state.');

        MigrationValidationError.FindSet();
        Assert.AreEqual('Name', MigrationValidationError."Test Description", 'Incorrect test description');
        Assert.AreEqual('Test 1', MigrationValidationError.Expected, 'Incorrect Expected value');
        Assert.AreEqual('Wrong name', MigrationValidationError.Actual, 'Incorrect Actual value');
        Assert.AreEqual(false, MigrationValidationError."Is Warning", 'Incorrect value for Is Warning');

        MigrationValidationError.Next();
        Assert.AreEqual('Name 2', MigrationValidationError."Test Description", 'Incorrect test description');
        Assert.AreEqual('Test name 2', MigrationValidationError.Expected, 'Incorrect Expected value');
        Assert.AreEqual('Wrong name 2', MigrationValidationError.Actual, 'Incorrect Actual value');
        Assert.AreEqual(true, MigrationValidationError."Is Warning", 'Incorrect value for Is Warning');

        // Reset
        MigrationValidation.DeleteMigrationValidationEntriesForCompany();

        // [WHEN] Some values are unexpected, but nothing considered major
        Customer.GET(CustomerId1Tok);
        Customer.Name := 'Test 1'; // Back to expected value
        Customer."Name 2" := 'Wrong name 2';
        Customer.Modify();

        // [THEN] The migration should NOT be in a failed state
        MigrationValidation.RunTests(false);
        Assert.RecordCount(MigrationValidationError, 1);
        Assert.IsFalse(GetDidValiationErrorFailTheMigration(), 'The migration should NOT be in a failed state.');
    end;

    [Test]
    procedure TestTenantMediaWarningChecksReadableCount()
    var
        HybridCompanyStatus: Record "Hybrid Company Status";
        TenantMedia: Record "Tenant Media";
        TenantMediaWarning: Codeunit "Tenant Media Warning";
        TenantMediaCount: Integer;
    begin
        Initialize();
        TenantMediaCount := TenantMedia.Count();
        if not HybridCompanyStatus.Get() then
            HybridCompanyStatus.Insert();

        HybridCompanyStatus."Tenant Media Count" := TenantMediaCount + 1;
        HybridCompanyStatus.Modify();
        Assert.IsTrue(TenantMediaWarning.CheckWarning(), 'A decreased media count should produce a warning.');

        HybridCompanyStatus."Tenant Media Count" := TenantMediaCount;
        HybridCompanyStatus.Modify();
        Assert.IsFalse(TenantMediaWarning.CheckWarning(), 'An unchanged media count should not produce a warning.');
    end;

    [Test]
    procedure TestTenantMediaWarningSkipsUnreadableCount()
    var
        HybridCompanyStatus: Record "Hybrid Company Status";
        TenantMedia: Record "Tenant Media";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        TenantMediaWarning: Codeunit "Tenant Media Warning";
        WarningDetected: Boolean;
    begin
        // [SCENARIO 657194] An unavailable media count does not fail the warning check.
        Initialize();
        if not HybridCompanyStatus.Get() then
            HybridCompanyStatus.Insert();
        HybridCompanyStatus."Tenant Media Count" := 1;
        HybridCompanyStatus.Modify();

        LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.PushPermissionSetWithoutDefaults('HBD - Read');
        Assert.IsFalse(TenantMedia.ReadPermission(), 'Tenant Media must be unreadable for this test.');

        WarningDetected := TenantMediaWarning.CheckWarning();

        LibraryLowerPermissions.StopLoggingNAVPermissions();
        Assert.IsFalse(WarningDetected, 'An unavailable media count should not produce a media-loss warning.');
    end;

    [Test]
    procedure TestRunReplicationPreservesUnreadableMediaCount()
    var
        HybridCompanyStatus: Record "Hybrid Company Status";
        HybridReplicationSummary: Record "Hybrid Replication Summary";
        TenantMedia: Record "Tenant Media";
        HybridDeployment: Codeunit "Hybrid Deployment";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        ExpectedRunId: Text;
        RunId: Text;
        ExpectedTenantMediaCount: Integer;
    begin
        // [SCENARIO 657194] Replication can be retried without overwriting an unreadable media count.
        Initialize();
        LibraryHybridManagement.SetExpectedRunId(ExpectedRunId);
        ExpectedTenantMediaCount := TenantMedia.Count() + 1;

        HybridDeployment.RunReplication(RunId, HybridReplicationSummary.ReplicationType::Normal);
        HybridCompanyStatus.Get();
        Assert.AreEqual(ExpectedTenantMediaCount, HybridCompanyStatus."Tenant Media Count", 'A readable media count should be saved before replication.');

        LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.PushPermissionSetWithoutDefaults('HBD Media Count Test');
        Assert.IsFalse(TenantMedia.ReadPermission(), 'Tenant Media must be unreadable for this test.');

        Clear(RunId);
        HybridDeployment.RunReplication(RunId, HybridReplicationSummary.ReplicationType::Normal);

        LibraryLowerPermissions.StopLoggingNAVPermissions();
        Assert.AreEqual(ExpectedRunId, RunId, 'Replication should start when the media count is unavailable.');
        HybridCompanyStatus.Get();
        Assert.AreEqual(ExpectedTenantMediaCount, HybridCompanyStatus."Tenant Media Count", 'An unavailable media count should not overwrite the saved count.');
    end;

    [MessageHandler]
    procedure OnPremDevelopmentMessageHandler(Message: Text[1024])
    begin
        Assert.IsTrue(Message.Contains('Setting for Enable OnPrem Development was set to:'), 'Unexpected OnPrem development message.');
    end;

    local procedure GetDidValiationErrorFailTheMigration(): Boolean
    var
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
        MigrationValidationError: Record "Migration Validation Error";
    begin
        IntelligentCloudSetup.Get();

        MigrationValidationError.SetRange("Migration Type", IntelligentCloudSetup."Product ID");
        MigrationValidationError.SetRange("Company Name", CompanyName());
        MigrationValidationError.SetRange("Is Warning", false);
        MigrationValidationError.SetRange("Errors should fail migration", true);
        exit(not MigrationValidationError.IsEmpty())
    end;

    local procedure CustomerHasNotBeenValidated(CustomerNo: Code[20]): Boolean
    var
        Customer: Record Customer;
        MigrationValidationAssert: Codeunit "Migration Validation Assert";
        MockMigrationValidator: Codeunit "Mock Migration Validator";
    begin
        // The source table will normally be the staging table, but for testing the Customer table is sufficient
        if Customer.Get(CustomerNo) then
            exit(MigrationValidationAssert.IsSourceRowValidated(MockMigrationValidator.GetValidationSuiteId(), Customer));
    end;

    local procedure InitMigrationValidationTests()
    var
        ValidationSuite: Record "Validation Suite";
        MigrationValidationError: Record "Migration Validation Error";
        DataMigrationStatus: Record "Data Migration Status";
        HybridCompany: Record "Hybrid Company";
        HybridCompanyStatus: Record "Hybrid Company Status";
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
        MockMigrationValidator: Codeunit "Mock Migration Validator";
        ValidatorCode: Code[20];
        MigrationType: Text[250];
        ValidatorCodeunitId: Integer;
    begin
        ValidatorCode := MockMigrationValidator.GetValidationSuiteId();
        ValidatorCodeunitId := Codeunit::"Mock Migration Validator";

        if not IntelligentCloudSetup.Get() then begin
            IntelligentCloudSetup."Product ID" := GetDefaultTestMigrationType();
            IntelligentCloudSetup.Insert();
        end;

        MigrationType := IntelligentCloudSetup."Product ID";

        if not DataMigrationStatus.IsEmpty() then
            DataMigrationStatus.DeleteAll();

        if not MigrationValidationError.IsEmpty() then
            MigrationValidationError.DeleteAll();

        if not ValidationSuite.IsEmpty() then
            ValidationSuite.DeleteAll();

        if not ValidationSuite.Get(ValidatorCode) then begin
            ValidationSuite.Validate(Id, ValidatorCode);
            ValidationSuite.Validate("Migration Type", MigrationType);
            ValidationSuite.Validate("Codeunit Id", ValidatorCodeunitId);
            ValidationSuite.Insert();
        end;

        if not HybridCompany.Get(CompanyName()) then begin
            HybridCompany.Name := CopyStr(CompanyName(), 1, MaxStrLen(HybridCompany.Name));
            HybridCompany.Insert();
        end;

        if not HybridCompanyStatus.Get(CompanyName()) then begin
            HybridCompanyStatus.Name := CopyStr(CompanyName(), 1, MaxStrLen(HybridCompanyStatus.Name));
            HybridCompanyStatus.Insert();
        end;

        HybridCompanyStatus.Validated := false;
        HybridCompany.Modify();

        Clear(DataMigrationStatus);
        DataMigrationStatus."Migration Type" := IntelligentCloudSetup."Product ID";
        DataMigrationStatus.Status := DataMigrationStatus.Status::"In Progress";
        DataMigrationStatus.Insert(true);

        MockMigrationValidator.OnPrepareMigrationValidation(MigrationType);
    end;

    local procedure InitMigrationValidationTest_CustomerTest1()
    var
        Customer: Record Customer;
    begin
        if not Customer.Get(CustomerId1Tok) then begin
            Customer."No." := CustomerId1Tok;
            Customer.Name := 'Test 1';
            Customer."Name 2" := 'Test name 2';
            Customer.Insert();
        end;
    end;

    local procedure InitMigrationValidationTest_CustomerTest2()
    var
        Customer: Record Customer;
    begin
        if not Customer.Get(CustomerId2Tok) then begin
            Customer."No." := CustomerId2Tok;
            Customer.Name := 'Test 2';
            Customer."Name 2" := 'Test name 2';
            Customer.Insert();
        end;
    end;

    local procedure GetDefaultTestMigrationType(): Code[20]
    begin
        exit('TEST');
    end;

    local procedure InsertNotification(SubscriptionID: Text[50]; Body: Text)
    var
        WebhookNotification: Record "Webhook Notification";
        NotificationOutStream: OutStream;
    begin
        WebhookNotification.Init();
        WebhookNotification."Subscription ID" := SubscriptionID;
        WebhookNotification.Notification.CreateOutStream(NotificationOutStream);
        NotificationOutStream.WriteText(Body);
        WebhookNotification.Insert();
    end;

    local procedure CreateReplicationRecordLinkBuffers()
    var
        ReplicationRecordLinkBuffer: Record "Replication Record Link Buffer";
        i: Integer;
        OutStream: OutStream;
    begin
        for i := 1 to 10 do begin
            ReplicationRecordLinkBuffer."Link ID" := i;
            ReplicationRecordLinkBuffer.Company := CopyStr(CompanyName(), 1, MaxStrLen(ReplicationRecordLinkBuffer.Company));
            ReplicationRecordLinkBuffer.Description := 'record link buffer description' + Format(i);
            if i mod 2 = 0 then begin
                ReplicationRecordLinkBuffer.Type := ReplicationRecordLinkBuffer.Type::Link;
                ReplicationRecordLinkBuffer.URL1 := 'buffertest' + Format(i) + '.com';
            end else begin
                ReplicationRecordLinkBuffer.Type := ReplicationRecordLinkBuffer.Type::Note;
                ReplicationRecordLinkBuffer.Note.CreateOutStream(OutStream);
                OutStream.Write('buffer note' + Format(i));
            end;
            ReplicationRecordLinkBuffer.Insert();
        end;
    end;

    local procedure CreateRecordLinks()
    var
        RecordLink: Record "Record Link";
        RecordLinkManagement: Codeunit "Record Link Management";
        i: Integer;
    begin
        for i := 1 to 2 do begin
            RecordLink."Link ID" := i;
            RecordLink.Company := CopyStr(CompanyName(), 1, MaxStrLen(RecordLink.Company));
            RecordLink.Description := 'record link description' + Format(i);
            if i mod 2 = 0 then begin
                RecordLink.Type := RecordLink.Type::Link;
                RecordLink.URL1 := 'recordlinktest' + Format(i) + '.com';
            end else begin
                RecordLink.Type := RecordLink.Type::Note;
                RecordLinkManagement.WriteNote(RecordLink, 'recordlinknote' + Format(i));
            end;
            RecordLink.Insert();
        end;
    end;

    local procedure CreateRecordLinkMapping(ReplicationRecordLinkBuffer: Record "Replication Record Link Buffer"; RecordLink: Record "Record Link")
    var
        RecordLinkMapping: Record "Record Link Mapping";
    begin
        RecordLinkMapping."Source ID" := ReplicationRecordLinkBuffer."Link ID";
        RecordLinkMapping."Target ID" := RecordLink."Link ID";
        RecordLinkMapping.Company := ReplicationRecordLinkBuffer.Company;
        RecordLinkMapping.Insert();
    end;

    local procedure VerifyRecordLink(ReplicationRecordLinkBuffer: Record "Replication Record Link Buffer"; RecordLink: Record "Record Link")
    begin
        Assert.AreEqual(ReplicationRecordLinkBuffer."Record ID", RecordLink."Record ID", 'Record ID mismatch');
        Assert.AreEqual(ReplicationRecordLinkBuffer.URL1, RecordLink.URL1, 'URL1 mismatch');
        Assert.AreEqual(ReplicationRecordLinkBuffer.Description, RecordLink.Description, 'Description mismatch');
        Assert.AreEqual(ReplicationRecordLinkBuffer.Type, RecordLink.Type, 'Type mismatch');
        Assert.AreEqual(ReplicationRecordLinkBuffer.Created, RecordLink.Created, 'Created mismatch');
        Assert.AreEqual(ReplicationRecordLinkBuffer."User ID", RecordLink."User ID", 'User ID mismatch');
        Assert.AreEqual(ReplicationRecordLinkBuffer.Company, RecordLink.Company, 'Company mismatch');
        Assert.AreEqual(ReplicationRecordLinkBuffer.Notify, RecordLink.Notify, 'Notify mismatch');
        Assert.AreEqual(ReplicationRecordLinkBuffer."To User ID", RecordLink."To User ID", 'To User ID mismatch');
        Assert.AreEqual(ReadReplicationRecordLinkBufferNote(ReplicationRecordLinkBuffer), ReadRecordLinkNote(RecordLink), 'Note mismatch');
    end;

    local procedure ReadReplicationRecordLinkBufferNote(ReplicationRecordLinkBuffer: Record "Replication Record Link Buffer") Result: Text
    var
        InStream: InStream;
    begin
        ReplicationRecordLinkBuffer.CalcFields(Note);
        ReplicationRecordLinkBuffer.Note.CreateInStream(InStream);
        InStream.Read(Result);
    end;

    local procedure ReadRecordLinkNote(RecordLink: Record "Record Link") Result: Text
    var
        InStream: InStream;
    begin
        RecordLink.CalcFields(Note);
        RecordLink.Note.CreateInStream(InStream);
        InStream.Read(Result);
    end;

    [Test]
    procedure CreateReplicationMappingWithValidTableIDs()
    var
        ReplicationMapping: Record "Replication Table Mapping";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CompanyName: Text;
    begin
        // [SCENARIO] CreateReplicationMapping creates mapping when both source and destination table IDs are valid
        Initialize();

        // [GIVEN] Valid table IDs for Customer table (18)
        CompanyName := 'CRONUS International Ltd.';
        ReplicationMapping.DeleteAll();

        // [WHEN] CreateReplicationMapping is called with valid table IDs
        HybridCloudManagement.CreateReplicationMapping(CompanyName, Database::Customer, Database::Customer);

        // [THEN] The replication mapping record is created successfully
        ReplicationMapping.SetRange("Company Name", CompanyName);
        ReplicationMapping.SetFilter("Table Name", 'Customer');
        Assert.IsTrue(ReplicationMapping.FindFirst(), 'Replication mapping should be created for valid table IDs');
        Assert.IsTrue(ReplicationMapping."Source Sql Table Name".Contains('Customer'), 'Source SQL table name should contain Customer');
        Assert.IsTrue(ReplicationMapping."Destination Sql Table Name".Contains('Customer'), 'Destination SQL table name should contain Customer');
    end;

    [Test]
    procedure CreateReplicationMappingWithInvalidSourceTableID()
    var
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        InvalidTableId: Integer;
    begin
        // [SCENARIO] CreateReplicationMapping throws error when source table ID does not exist in Table Metadata
        Initialize();

        // [GIVEN] An invalid/non-existent source table ID
        InvalidTableId := 99999999;

        // [WHEN] CreateReplicationMapping is called with invalid source table ID
        // [THEN] An error is thrown with the appropriate message
        asserterror HybridCloudManagement.CreateReplicationMapping('TestCompany', InvalidTableId, Database::Customer);
        Assert.ExpectedError(StrSubstNo(SourceTableMetadataNotFoundErr, InvalidTableId));
    end;

    [Test]
    procedure CreateReplicationMappingWithInvalidDestinationTableID()
    var
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        InvalidTableId: Integer;
    begin
        // [SCENARIO] CreateReplicationMapping throws error when destination table ID does not exist in Table Metadata
        Initialize();

        // [GIVEN] A valid source table ID and invalid destination table ID
        InvalidTableId := 99999999;

        // [WHEN] CreateReplicationMapping is called with invalid destination table ID
        // [THEN] An error is thrown with the appropriate message
        asserterror HybridCloudManagement.CreateReplicationMapping('TestCompany', Database::Customer, InvalidTableId);
        Assert.ExpectedError(StrSubstNo(DestinationTableMetadataNotFoundErr, InvalidTableId));
    end;

    [Test]
    procedure CreateMigrationSetupMappingWithValidTableIDs()
    var
        SetupMapping: Record "Migration Setup Table Mapping";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CompanyName: Text;
    begin
        // [SCENARIO] CreateMigrationSetupMapping creates mapping when both source and destination table IDs are valid
        Initialize();

        // [GIVEN] Valid table IDs for Vendor table (23)
        CompanyName := 'CRONUS International Ltd.';
        SetupMapping.DeleteAll();

        // [WHEN] CreateMigrationSetupMapping is called with valid table IDs
        HybridCloudManagement.CreateMigrationSetupMapping(CompanyName, Database::Vendor, Database::Vendor);

        // [THEN] The migration setup mapping record is created successfully
        SetupMapping.SetRange("Company Name", CompanyName);
        SetupMapping.SetFilter("Table Name", 'Vendor');
        Assert.IsTrue(SetupMapping.FindFirst(), 'Migration setup mapping should be created for valid table IDs');
        Assert.IsTrue(SetupMapping."Source Sql Table Name".Contains('Vendor'), 'Source SQL table name should contain Vendor');
        Assert.IsTrue(SetupMapping."Destination Sql Table Name".Contains('Vendor'), 'Destination SQL table name should contain Vendor');
    end;

    [Test]
    procedure CreateMigrationSetupMappingWithInvalidSourceTableID()
    var
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        InvalidTableId: Integer;
    begin
        // [SCENARIO] CreateMigrationSetupMapping throws error when source table ID does not exist in Table Metadata
        Initialize();

        // [GIVEN] An invalid/non-existent source table ID
        InvalidTableId := 99999999;

        // [WHEN] CreateMigrationSetupMapping is called with invalid source table ID
        // [THEN] An error is thrown with the appropriate message
        asserterror HybridCloudManagement.CreateMigrationSetupMapping('TestCompany', InvalidTableId, Database::Vendor);
        Assert.ExpectedError(StrSubstNo(SourceTableMetadataNotFoundErr, InvalidTableId));
    end;

    [Test]
    procedure CreateMigrationSetupMappingWithInvalidDestinationTableID()
    var
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        InvalidTableId: Integer;
    begin
        // [SCENARIO] CreateMigrationSetupMapping throws error when destination table ID does not exist in Table Metadata
        Initialize();

        // [GIVEN] A valid source table ID and invalid destination table ID
        InvalidTableId := 99999999;

        // [WHEN] CreateMigrationSetupMapping is called with invalid destination table ID
        // [THEN] An error is thrown with the appropriate message
        asserterror HybridCloudManagement.CreateMigrationSetupMapping('TestCompany', Database::Vendor, InvalidTableId);
        Assert.ExpectedError(StrSubstNo(DestinationTableMetadataNotFoundErr, InvalidTableId));
    end;

    [Test]
    procedure CreateReplicationMappingWithSpecialCharactersInCompanyName()
    var
        ReplicationMapping: Record "Replication Table Mapping";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CompanyName: Text;
    begin
        // [SCENARIO] CreateReplicationMapping correctly handles company names with special SQL characters (. \ /)
        Initialize();

        // [GIVEN] A company name containing special characters that need SQL escaping
        CompanyName := 'Test.Company/Name\Special';
        ReplicationMapping.DeleteAll();

        // [WHEN] CreateReplicationMapping is called
        HybridCloudManagement.CreateReplicationMapping(CompanyName, Database::Item, Database::Item);

        // [THEN] The mapping is created with special characters replaced by underscores
        ReplicationMapping.SetRange("Company Name", CompanyName);
        Assert.IsTrue(ReplicationMapping.FindFirst(), 'Replication mapping should be created');
        Assert.IsFalse(ReplicationMapping."Source Sql Table Name".Contains('.'), 'Source SQL table name should not contain dot');
        Assert.IsFalse(ReplicationMapping."Source Sql Table Name".Contains('/'), 'Source SQL table name should not contain slash');
        Assert.IsFalse(ReplicationMapping."Source Sql Table Name".Contains('\'), 'Source SQL table name should not contain backslash');
        Assert.IsTrue(ReplicationMapping."Source Sql Table Name".Contains('Test_Company_Name_Special'), 'Company name special chars should be replaced with underscores');
    end;

    [Test]
    procedure CreateReplicationMappingForGLEntry()
    var
        ReplicationMapping: Record "Replication Table Mapping";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CompanyName: Text;
    begin
        // [SCENARIO] CreateReplicationMapping handles G/L Entry table which has special character "/" in its name
        Initialize();

        // [GIVEN] G/L Entry table ID (17) with "/" in its name
        CompanyName := 'CRONUS International Ltd.';
        ReplicationMapping.DeleteAll();

        // [WHEN] CreateReplicationMapping is called for G/L Entry
        HybridCloudManagement.CreateReplicationMapping(CompanyName, Database::"G/L Entry", Database::"G/L Entry");

        // [THEN] The mapping is created with "/" replaced by "_" in SQL table name
        ReplicationMapping.SetRange("Company Name", CompanyName);
        ReplicationMapping.SetFilter("Table Name", 'G/L Entry');
        Assert.IsTrue(ReplicationMapping.FindFirst(), 'Replication mapping should be created for G/L Entry');
        Assert.IsTrue(ReplicationMapping."Source Sql Table Name".Contains('G_L Entry'), 'Source SQL table name should have / replaced with _');
        Assert.IsFalse(ReplicationMapping."Source Sql Table Name".Contains('G/L'), 'Source SQL table name should not contain /');
    end;

    [Test]
    procedure CreateReplicationMappingForGLAccount()
    var
        ReplicationMapping: Record "Replication Table Mapping";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CompanyName: Text;
    begin
        // [SCENARIO] CreateReplicationMapping handles G/L Account table which has special character "/" in its name
        Initialize();

        // [GIVEN] G/L Account table ID (15) with "/" in its name
        CompanyName := 'CRONUS International Ltd.';
        ReplicationMapping.DeleteAll();

        // [WHEN] CreateReplicationMapping is called for G/L Account
        HybridCloudManagement.CreateReplicationMapping(CompanyName, Database::"G/L Account", Database::"G/L Account");

        // [THEN] The mapping is created with "/" replaced by "_" in SQL table name
        ReplicationMapping.SetRange("Company Name", CompanyName);
        ReplicationMapping.SetFilter("Table Name", 'G/L Account');
        Assert.IsTrue(ReplicationMapping.FindFirst(), 'Replication mapping should be created for G/L Account');
        Assert.IsTrue(ReplicationMapping."Source Sql Table Name".Contains('G_L Account'), 'Source SQL table name should have / replaced with _');
    end;

    [Test]
    procedure CreateReplicationMappingForSalesInvoiceHeader()
    var
        ReplicationMapping: Record "Replication Table Mapping";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CompanyName: Text;
    begin
        // [SCENARIO] CreateReplicationMapping handles Sales Invoice Header table
        Initialize();

        // [GIVEN] Sales Invoice Header table ID (112)
        CompanyName := 'CRONUS International Ltd.';
        ReplicationMapping.DeleteAll();

        // [WHEN] CreateReplicationMapping is called for Sales Invoice Header
        HybridCloudManagement.CreateReplicationMapping(CompanyName, Database::"Sales Invoice Header", Database::"Sales Invoice Header");

        // [THEN] The mapping is created successfully
        ReplicationMapping.SetRange("Company Name", CompanyName);
        ReplicationMapping.SetFilter("Table Name", 'Sales Invoice Header');
        Assert.IsTrue(ReplicationMapping.FindFirst(), 'Replication mapping should be created for Sales Invoice Header');
        Assert.IsTrue(ReplicationMapping."Source Sql Table Name".Contains('Sales Invoice Header'), 'Source SQL table name should contain Sales Invoice Header');
    end;

    [Test]
    procedure CreateReplicationMappingForSalesInvoiceLine()
    var
        ReplicationMapping: Record "Replication Table Mapping";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CompanyName: Text;
    begin
        // [SCENARIO] CreateReplicationMapping handles Sales Invoice Line table
        Initialize();

        // [GIVEN] Sales Invoice Line table ID (113)
        CompanyName := 'CRONUS International Ltd.';
        ReplicationMapping.DeleteAll();

        // [WHEN] CreateReplicationMapping is called for Sales Invoice Line
        HybridCloudManagement.CreateReplicationMapping(CompanyName, Database::"Sales Invoice Line", Database::"Sales Invoice Line");

        // [THEN] The mapping is created successfully
        ReplicationMapping.SetRange("Company Name", CompanyName);
        ReplicationMapping.SetFilter("Table Name", 'Sales Invoice Line');
        Assert.IsTrue(ReplicationMapping.FindFirst(), 'Replication mapping should be created for Sales Invoice Line');
        Assert.IsTrue(ReplicationMapping."Source Sql Table Name".Contains('Sales Invoice Line'), 'Source SQL table name should contain Sales Invoice Line');
    end;

    [Test]
    procedure CreateReplicationMappingWithDifferentSourceAndDestinationTables()
    var
        ReplicationMapping: Record "Replication Table Mapping";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CompanyName: Text;
    begin
        // [SCENARIO] CreateReplicationMapping handles mapping from one table to a different table (typical BC14 migration scenario)
        Initialize();

        // [GIVEN] Different source and destination table IDs (e.g., BC14 custom table to standard BC table)
        CompanyName := 'CRONUS International Ltd.';
        ReplicationMapping.DeleteAll();

        // [WHEN] CreateReplicationMapping is called with Customer as source and Vendor as destination (simulating cross-table mapping)
        HybridCloudManagement.CreateReplicationMapping(CompanyName, Database::Customer, Database::Vendor);

        // [THEN] The mapping is created with correct source and destination SQL names
        ReplicationMapping.SetRange("Company Name", CompanyName);
        ReplicationMapping.SetFilter("Table Name", 'Vendor');
        Assert.IsTrue(ReplicationMapping.FindFirst(), 'Replication mapping should be created');
        Assert.IsTrue(ReplicationMapping."Source Sql Table Name".Contains('Customer'), 'Source SQL table name should reference Customer table');
        Assert.IsTrue(ReplicationMapping."Destination Sql Table Name".Contains('Vendor'), 'Destination SQL table name should reference Vendor table');
    end;

    [Test]
    procedure CreateMigrationSetupMappingForGLEntry()
    var
        SetupMapping: Record "Migration Setup Table Mapping";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CompanyName: Text;
    begin
        // [SCENARIO] CreateMigrationSetupMapping handles G/L Entry table which has special character "/" in its name
        Initialize();

        // [GIVEN] G/L Entry table ID (17) with "/" in its name
        CompanyName := 'CRONUS International Ltd.';
        SetupMapping.DeleteAll();

        // [WHEN] CreateMigrationSetupMapping is called for G/L Entry
        HybridCloudManagement.CreateMigrationSetupMapping(CompanyName, Database::"G/L Entry", Database::"G/L Entry");

        // [THEN] The mapping is created with "/" replaced by "_" in SQL table name
        SetupMapping.SetRange("Company Name", CompanyName);
        SetupMapping.SetFilter("Table Name", 'G/L Entry');
        Assert.IsTrue(SetupMapping.FindFirst(), 'Migration setup mapping should be created for G/L Entry');
        Assert.IsTrue(SetupMapping."Source Sql Table Name".Contains('G_L Entry'), 'Source SQL table name should have / replaced with _');
        Assert.IsFalse(SetupMapping."Source Sql Table Name".Contains('G/L'), 'Source SQL table name should not contain /');
    end;

    [Test]
    procedure CreateReplicationMappingMultipleTablesSequentially()
    var
        ReplicationMapping: Record "Replication Table Mapping";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CompanyName: Text;
    begin
        // [SCENARIO] Multiple replication mappings can be created sequentially without conflicts
        Initialize();

        // [GIVEN] Multiple table mappings need to be created for migration
        CompanyName := 'CRONUS International Ltd.';
        ReplicationMapping.DeleteAll();

        // [WHEN] Multiple CreateReplicationMapping calls are made
        HybridCloudManagement.CreateReplicationMapping(CompanyName, Database::Customer, Database::Customer);
        HybridCloudManagement.CreateReplicationMapping(CompanyName, Database::Vendor, Database::Vendor);
        HybridCloudManagement.CreateReplicationMapping(CompanyName, Database::Item, Database::Item);
        HybridCloudManagement.CreateReplicationMapping(CompanyName, Database::"G/L Entry", Database::"G/L Entry");
        HybridCloudManagement.CreateReplicationMapping(CompanyName, Database::"G/L Account", Database::"G/L Account");

        // [THEN] All mappings are created successfully
        ReplicationMapping.SetRange("Company Name", CompanyName);
        Assert.AreEqual(5, ReplicationMapping.Count(), 'All 5 replication mappings should be created');
    end;

    [Test]
    procedure CreateReplicationMappingDuplicateIsIgnored()
    var
        ReplicationMapping: Record "Replication Table Mapping";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CompanyName: Text;
    begin
        // [SCENARIO] Creating duplicate replication mapping does not cause an error and is silently ignored
        Initialize();

        // [GIVEN] A replication mapping already exists
        CompanyName := 'CRONUS International Ltd.';
        ReplicationMapping.DeleteAll();
        HybridCloudManagement.CreateReplicationMapping(CompanyName, Database::Customer, Database::Customer);

        // [WHEN] The same mapping is created again
        HybridCloudManagement.CreateReplicationMapping(CompanyName, Database::Customer, Database::Customer);

        // [THEN] Only one mapping exists (duplicate was ignored)
        ReplicationMapping.SetRange("Company Name", CompanyName);
        ReplicationMapping.SetFilter("Table Name", 'Customer');
        Assert.AreEqual(1, ReplicationMapping.Count(), 'Duplicate mapping should be ignored, only one record should exist');
    end;

    [Test]
    procedure CreateReplicationMappingForVATEntry()
    var
        ReplicationMapping: Record "Replication Table Mapping";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CompanyName: Text;
    begin
        // [SCENARIO] CreateReplicationMapping handles VAT Entry table
        Initialize();

        // [GIVEN] VAT Entry table ID (254)
        CompanyName := 'CRONUS International Ltd.';
        ReplicationMapping.DeleteAll();

        // [WHEN] CreateReplicationMapping is called for VAT Entry
        HybridCloudManagement.CreateReplicationMapping(CompanyName, Database::"VAT Entry", Database::"VAT Entry");

        // [THEN] The mapping is created successfully
        ReplicationMapping.SetRange("Company Name", CompanyName);
        ReplicationMapping.SetFilter("Table Name", 'VAT Entry');
        Assert.IsTrue(ReplicationMapping.FindFirst(), 'Replication mapping should be created for VAT Entry');
    end;

    [Test]
    procedure CreateReplicationMappingForCustLedgerEntry()
    var
        ReplicationMapping: Record "Replication Table Mapping";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CompanyName: Text;
    begin
        // [SCENARIO] CreateReplicationMapping handles Cust. Ledger Entry table with "." in its name
        Initialize();

        // [GIVEN] Cust. Ledger Entry table ID (21) with "." in its name
        CompanyName := 'CRONUS International Ltd.';
        ReplicationMapping.DeleteAll();

        // [WHEN] CreateReplicationMapping is called for Cust. Ledger Entry
        HybridCloudManagement.CreateReplicationMapping(CompanyName, Database::"Cust. Ledger Entry", Database::"Cust. Ledger Entry");

        // [THEN] The mapping is created with "." replaced by "_" in SQL table name
        ReplicationMapping.SetRange("Company Name", CompanyName);
        ReplicationMapping.SetFilter("Table Name", 'Cust. Ledger Entry');
        Assert.IsTrue(ReplicationMapping.FindFirst(), 'Replication mapping should be created for Cust. Ledger Entry');
        Assert.IsTrue(ReplicationMapping."Source Sql Table Name".Contains('Cust_ Ledger Entry'), 'Source SQL table name should have . replaced with _');
        Assert.IsFalse(ReplicationMapping."Source Sql Table Name".Contains('Cust.'), 'Source SQL table name should not contain .');
    end;

    [Test]
    procedure CreateReplicationMappingForVendorLedgerEntry()
    var
        ReplicationMapping: Record "Replication Table Mapping";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CompanyName: Text;
    begin
        // [SCENARIO] CreateReplicationMapping handles Vendor Ledger Entry table
        Initialize();

        // [GIVEN] Vendor Ledger Entry table ID (25)
        CompanyName := 'CRONUS International Ltd.';
        ReplicationMapping.DeleteAll();

        // [WHEN] CreateReplicationMapping is called for Vendor Ledger Entry
        HybridCloudManagement.CreateReplicationMapping(CompanyName, Database::"Vendor Ledger Entry", Database::"Vendor Ledger Entry");

        // [THEN] The mapping is created successfully
        ReplicationMapping.SetRange("Company Name", CompanyName);
        ReplicationMapping.SetFilter("Table Name", 'Vendor Ledger Entry');
        Assert.IsTrue(ReplicationMapping.FindFirst(), 'Replication mapping should be created for Vendor Ledger Entry');
    end;

    [Test]
    procedure TestDeleteCompanyRemovesOnlyItsCloudMigrationRecords()
    var
        Company: Record Company;
        HybridCompany: Record "Hybrid Company";
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        DeletedCompanyName: Text[30];
        TableName: Text[30];
    begin
        // [SCENARIO] Deleting a company removes only the cloud migration records of the deleted company
        Initialize();

        // [GIVEN] All existing companies are hybrid companies
        InsertHybridCompaniesForExistingCompanies();

        // [GIVEN] A per-database table and a table of the current company are included in the cloud migration
        TableName := LibraryUtility.GenerateGUID();
        InsertIntelligentCloudStatus(TableName, '');
        InsertIntelligentCloudStatus(TableName, CompanyName());

        // [GIVEN] A new hybrid company with a table included in the cloud migration
        DeletedCompanyName := CreateHybridCompany();
        InsertIntelligentCloudStatus(TableName, DeletedCompanyName);

        // [WHEN] The new company is deleted
        Company.Get(DeletedCompanyName);
        Company.Delete();

        // [THEN] The cloud migration records of the deleted company are removed
        Assert.IsFalse(HybridCompany.Get(DeletedCompanyName), 'The hybrid company of the deleted company should be removed.');
        Assert.IsFalse(IntelligentCloudStatus.Get(TableName, DeletedCompanyName), 'The intelligent cloud status of the deleted company should be removed.');

        // [THEN] The cloud migration records of the other companies are kept
        VerifyHybridCompaniesExistForAllCompanies();
        Assert.IsTrue(IntelligentCloudStatus.Get(TableName, ''), 'The per-database intelligent cloud status should be kept.');
        Assert.IsTrue(IntelligentCloudStatus.Get(TableName, CompanyName()), 'The intelligent cloud status of the current company should be kept.');
    end;

    [Test]
    procedure TestDeleteCompanyWithMigrationWebhookKeepsOtherHybridCompanies()
    var
        Company: Record Company;
        HybridCompany: Record "Hybrid Company";
        WebhookSubscription: Record "Webhook Subscription";
        DeletedCompanyName: Text[30];
        SubscriptionId: Text[150];
    begin
        // [SCENARIO] Deleting the company that holds the cloud migration webhook subscription keeps the hybrid companies of the other companies
        Initialize();

        // [GIVEN] All existing companies are hybrid companies
        InsertHybridCompaniesForExistingCompanies();

        // [GIVEN] A new hybrid company holds the cloud migration webhook subscription
        DeletedCompanyName := CreateHybridCompany();
        SubscriptionId := InsertWebhookSubscription(DeletedCompanyName);

        // [WHEN] The new company is deleted
        Company.Get(DeletedCompanyName);
        Company.Delete();

        // [THEN] Only the hybrid company of the deleted company is removed
        Assert.IsFalse(HybridCompany.Get(DeletedCompanyName), 'The hybrid company of the deleted company should be removed.');
        VerifyHybridCompaniesExistForAllCompanies();

        // [THEN] The webhook subscription is moved to an existing company
        WebhookSubscription.Get(SubscriptionId, '');
        Assert.IsTrue(Company.Get(WebhookSubscription."Company Name"), 'The webhook subscription should be moved to an existing company.');
    end;

    [Test]
    procedure TestDeleteCompanyMovesWebhookToFirstRemainingCompany()
    var
        Company: Record Company;
        HybridCompany: Record "Hybrid Company";
        WebhookSubscription: Record "Webhook Subscription";
        DeletedCompanyName: Text[30];
        ReplacementCompanyName: Text[30];
        SubscriptionId: Text[150];
    begin
        // [SCENARIO] The first remaining company receives the webhook even when a later company is not a hybrid company
        Initialize();
        InsertHybridCompaniesForExistingCompanies();
        DeletedCompanyName := CreateHybridCompany();
        CreateHybridCompany();

        // [GIVEN] The first remaining company is hybrid and the last remaining company is not
        Company.SetFilter(Name, '<>%1', DeletedCompanyName);
        Company.FindLast();
        HybridCompany.Get(Company.Name);
        HybridCompany.Delete();
        Company.FindFirst();
        ReplacementCompanyName := Company.Name;
        Assert.IsTrue(HybridCompany.Get(ReplacementCompanyName), 'The first remaining company should be a hybrid company.');
        SubscriptionId := InsertWebhookSubscription(DeletedCompanyName);

        // [WHEN] The company holding the webhook is deleted
        Company.Reset();
        Company.Get(DeletedCompanyName);
        Company.Delete();

        // [THEN] The webhook is moved to the first remaining company, regardless of hybrid status
        WebhookSubscription.Get(SubscriptionId, '');
        Assert.AreEqual(ReplacementCompanyName, WebhookSubscription."Company Name", 'The webhook should be moved to the first remaining company.');
        Assert.IsTrue(HybridCompany.Get(ReplacementCompanyName), 'The replacement hybrid company should not be removed.');
    end;

    local procedure InsertHybridCompaniesForExistingCompanies()
    var
        Company: Record Company;
        HybridCompany: Record "Hybrid Company";
    begin
        Company.FindSet();
        repeat
            if not HybridCompany.Get(Company.Name) then
                InsertHybridCompany(Company.Name);
        until Company.Next() = 0;
    end;

    local procedure CreateHybridCompany(): Text[30]
    var
        Company: Record Company;
    begin
        Company.Init();
        Company.Name := LibraryUtility.GenerateGUID();
        Company.Insert();
        InsertHybridCompany(Company.Name);
        exit(Company.Name);
    end;

    local procedure InsertHybridCompany(HybridCompanyName: Text[50])
    var
        HybridCompany: Record "Hybrid Company";
    begin
        HybridCompany.Init();
        HybridCompany.Name := HybridCompanyName;
        HybridCompany."Display Name" := HybridCompanyName;
        HybridCompany.Replicate := true;
        HybridCompany.Insert();
    end;

    local procedure InsertIntelligentCloudStatus(TableName: Text; StatusCompanyName: Text)
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
    begin
        IntelligentCloudStatus.Init();
        IntelligentCloudStatus."Table Name" := CopyStr(TableName, 1, MaxStrLen(IntelligentCloudStatus."Table Name"));
        IntelligentCloudStatus."Company Name" := CopyStr(StatusCompanyName, 1, MaxStrLen(IntelligentCloudStatus."Company Name"));
        IntelligentCloudStatus."Table Id" := Database::Customer;
        IntelligentCloudStatus."Replicate Data" := true;
        IntelligentCloudStatus.Insert();
    end;

    local procedure InsertWebhookSubscription(SubscriptionCompanyName: Text[30]): Text[150]
    var
        WebhookSubscription: Record "Webhook Subscription";
    begin
        WebhookSubscription.Init();
        WebhookSubscription."Subscription ID" := CopyStr(StrSubstNo(SubscriptionIdFormatTok, LibraryUtility.GenerateGUID()), 1, MaxStrLen(WebhookSubscription."Subscription ID"));
        WebhookSubscription.Endpoint := '';
        WebhookSubscription."Company Name" := SubscriptionCompanyName;
        WebhookSubscription.Insert();
        exit(WebhookSubscription."Subscription ID");
    end;

    local procedure VerifyHybridCompaniesExistForAllCompanies()
    var
        Company: Record Company;
        HybridCompany: Record "Hybrid Company";
    begin
        Company.FindSet();
        repeat
            Assert.IsTrue(HybridCompany.Get(Company.Name), StrSubstNo(HybridCompanyMissingErr, Company.Name));
        until Company.Next() = 0;
    end;
}
