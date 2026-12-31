codeunit 139758 "Master Data Mgt. Synch. Tests"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin
        // [FEATURE] [Master Data Management] [Synch]
    end;

    var
        Assert: Codeunit Assert;
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibrarySales: Codeunit "Library - Sales";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryRandom: Codeunit "Library - Random";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        LibraryUtility: Codeunit "Library - Utility";
        InitializeHandled: Boolean;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure ErrorByDefaultWhenSynchTransferDataOverwritesLocalChange()
    var
        SourceCustomer: Record Customer;
        DestinationCustomer: Record Customer;
        MasterDataMgtCoupling: Record "Master Data Mgt. Coupling";
        SourceRecordRef: RecordRef;
        DestinationRecordRef: RecordRef;
        SourceFieldRef: FieldRef;
        DestinationFieldRef: FieldRef;
        NeedsConversion: Boolean;
        IsValueFound: Boolean;
        NewValue: Variant;
    begin
        Initialize();

        // [GIVEN] two coupled customers
        LibrarySales.CreateCustomer(SourceCustomer);
        SourceCustomer.Name := CopyStr(LibraryRandom.RandText(20), 1, MaxStrlen(SourceCustomer.Name));
        SourceCustomer.Modify();
        LibrarySales.CreateCustomer(DestinationCustomer);
        DestinationCustomer.Name := SourceCustomer.Name;
        DestinationCustomer.Modify();
        MasterDataMgtCoupling."Integration System ID" := SourceCustomer.SystemId;
        MasterDataMgtCoupling."Local System ID" := DestinationCustomer.SystemId;
        MasterDataMgtCoupling."Table ID" := Database::Customer;
        MasterDataMgtCoupling."Last Synch. Modified On" := DestinationCustomer.SystemModifiedAt;
        MasterDataMgtCoupling.Insert();

        // [WHEN] Destination customer is modified since last synch
        Sleep(100);
        DestinationCustomer.Name := CopyStr(LibraryRandom.RandText(10), 1, MaxStrlen(DestinationCustomer.Name));
        DestinationCustomer.Modify();
        Sleep(100);
        SourceRecordRef.Open(Database::Customer);
        SourceRecordRef.GetTable(SourceCustomer);
        SourceFieldRef := SourceRecordRef.Field(SourceCustomer.FieldNo(SourceCustomer.Name));
        DestinationRecordRef.Open(Database::Customer);
        DestinationRecordRef.GetTable(DestinationCustomer);
        DestinationFieldRef := DestinationRecordRef.Field(DestinationCustomer.FieldNo(DestinationCustomer.Name));

        // [THEN] Data synchronization throws an error if it tries to overwrite the change that was done since last synch
        asserterror LibraryMasterDataMgt.HandleOnTransferFieldData(SourceFieldRef, DestinationFieldRef, NewValue, IsValueFound, NeedsConversion);
        Assert.ExpectedError('overwrite local changes');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure SynchTransferDataOverwritesLocalChangeIfUserSetsItUp()
    var
        SourceCustomer: Record Customer;
        DestinationCustomer: Record Customer;
        MasterDataMgtCoupling: Record "Master Data Mgt. Coupling";
        IntegrationTableMapping: Record "Integration Table Mapping";
        IntegrationFieldMapping: Record "Integration Field Mapping";
        SourceRecordRef: RecordRef;
        DestinationRecordRef: RecordRef;
        SourceFieldRef: FieldRef;
        DestinationFieldRef: FieldRef;
        NeedsConversion: Boolean;
        IsValueFound: Boolean;
        NewValue: Variant;
    begin
        Initialize();

        // [GIVEN] The user set up the Customer.Name field mapping to overwrite local changes
        IntegrationTableMapping.SetRange("Table ID", Database::Customer);
        IntegrationTableMapping.SetRange("Integration Table ID", Database::Customer);
        IntegrationTableMapping.SetRange(Type, IntegrationTableMapping.Type::"Master Data Management");
        IntegrationTableMapping.FindFirst();
        IntegrationFieldMapping.SetRange("Integration Table Mapping Name", IntegrationTableMapping.Name);
        IntegrationFieldMapping.SetRange("Field No.", SourceCustomer.FieldNo(SourceCustomer.Name));
        IntegrationFieldMapping.FindFirst();
        IntegrationFieldMapping."Overwrite Local Change" := true;
        IntegrationFieldMapping.Modify();

        // [GIVEN] two coupled customers
        LibrarySales.CreateCustomer(SourceCustomer);
        SourceCustomer.Name := CopyStr(LibraryRandom.RandText(20), 1, MaxStrlen(SourceCustomer.Name));
        SourceCustomer.Modify();
        LibrarySales.CreateCustomer(DestinationCustomer);
        DestinationCustomer.Name := SourceCustomer.Name;
        DestinationCustomer.Modify();
        MasterDataMgtCoupling."Integration System ID" := SourceCustomer.SystemId;
        MasterDataMgtCoupling."Local System ID" := DestinationCustomer.SystemId;
        MasterDataMgtCoupling."Table ID" := Database::Customer;
        MasterDataMgtCoupling."Last Synch. Modified On" := DestinationCustomer.SystemModifiedAt;
        MasterDataMgtCoupling.Insert();

        // [WHEN] Destination customer is modified since last synch
        Sleep(100);
        DestinationCustomer.Name := CopyStr(LibraryRandom.RandText(10), 1, MaxStrlen(DestinationCustomer.Name));
        DestinationCustomer.Modify();
        Sleep(100);
        SourceRecordRef.Open(Database::Customer);
        SourceRecordRef.GetTable(SourceCustomer);
        SourceFieldRef := SourceRecordRef.Field(SourceCustomer.FieldNo(SourceCustomer.Name));
        DestinationRecordRef.Open(Database::Customer);
        DestinationRecordRef.GetTable(DestinationCustomer);
        DestinationFieldRef := DestinationRecordRef.Field(DestinationCustomer.FieldNo(DestinationCustomer.Name));

        // [THEN] Data synchronization succeeds and overwrites the change that was done since last synch
        LibraryMasterDataMgt.HandleOnTransferFieldData(SourceFieldRef, DestinationFieldRef, NewValue, IsValueFound, NeedsConversion);
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure SynchronizingBlankPrimaryContactNoRetainsDestinationValue()
    var
        SourceCustomer: Record Customer;
        DestinationCustomer: Record Customer;
        MasterDataMgtCoupling: Record "Master Data Mgt. Coupling";
        SourceFieldRef: FieldRef;
        DestinationFieldRef: FieldRef;
        SourceRecordRef: RecordRef;
        DestinationRecordRef: RecordRef;
        NeedsConversion: Boolean;
        IsValueFound: Boolean;
        NewValue: Variant;
        PrimaryContactNo: Code[20];
    begin
        Initialize();

        // [GIVEN] two coupled customers
        LibrarySales.CreateCustomer(SourceCustomer);
        SourceCustomer.Name := CopyStr(LibraryRandom.RandText(20), 1, MaxStrlen(SourceCustomer.Name));
        SourceCustomer.Modify();
        LibrarySales.CreateCustomer(DestinationCustomer);
        DestinationCustomer.Name := SourceCustomer.Name;
        PrimaryContactNo := CopyStr(LibraryRandom.RandText(20), 1, MaxStrlen(DestinationCustomer."Primary Contact No."));
        DestinationCustomer."Primary Contact No." := PrimaryContactNo;
        DestinationCustomer.Modify();
        MasterDataMgtCoupling."Integration System ID" := SourceCustomer.SystemId;
        MasterDataMgtCoupling."Local System ID" := DestinationCustomer.SystemId;
        MasterDataMgtCoupling."Table ID" := Database::Customer;
        MasterDataMgtCoupling."Last Synch. Modified On" := DestinationCustomer.SystemModifiedAt;
        MasterDataMgtCoupling.Insert();

        // [WHEN] Synch is trying to transfer a blank value into Primary Contact No.
        SourceRecordRef.Open(Database::Customer);
        SourceRecordRef.GetTable(SourceCustomer);
        SourceFieldRef := SourceRecordRef.Field(SourceCustomer.FieldNo(SourceCustomer."Primary Contact No."));
        DestinationRecordRef.Open(Database::Customer);
        DestinationRecordRef.GetTable(DestinationCustomer);
        DestinationFieldRef := DestinationRecordRef.Field(DestinationCustomer.FieldNo(DestinationCustomer."Primary Contact No."));
        LibraryMasterDataMgt.HandleOnTransferFieldData(SourceFieldRef, DestinationFieldRef, NewValue, IsValueFound, NeedsConversion);

        // [THEN] Data synchronization retains the original value of Primary Contact No.
        Assert.AreEqual(PrimaryContactNo, NewValue, '');
        Assert.AreEqual(true, IsValueFound, '');
        Assert.AreEqual(false, NeedsConversion, '');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure SynchronizingBlankedDateAndDateTimeClearsDestination()
    var
        SourceRecord: Record "MDM Test Table A";
        DestinationRecord: Record "MDM Test Table A";
        MasterDataMgtCoupling: Record "Master Data Mgt. Coupling";
        SourceRecordRef: RecordRef;
        DestinationRecordRef: RecordRef;
        SourceFieldRef: FieldRef;
        DestinationFieldRef: FieldRef;
        NeedsConversion: Boolean;
        IsValueFound: Boolean;
        NewValue: Variant;
        TransferredDate: Date;
        TransferredDateTime: DateTime;
    begin
        // [FEATURE] [AI test 0.4]
        Initialize();

        // [GIVEN] a coupled pair whose source Date/DateTime are blank and destination Date/DateTime are set
        SourceRecord."Primary Key" := CopyStr(LibraryRandom.RandText(20), 1, MaxStrLen(SourceRecord."Primary Key"));
        SourceRecord.Insert(); // Test Date / Test DateTime left blank (0D / 0DT)
        DestinationRecord."Primary Key" := CopyStr(LibraryRandom.RandText(20), 1, MaxStrLen(DestinationRecord."Primary Key"));
        DestinationRecord."Test Date" := Today();
        DestinationRecord."Test DateTime" := CurrentDateTime();
        DestinationRecord.Insert();
        MasterDataMgtCoupling."Integration System ID" := SourceRecord.SystemId;
        MasterDataMgtCoupling."Local System ID" := DestinationRecord.SystemId;
        MasterDataMgtCoupling."Table ID" := Database::"MDM Test Table A";
        MasterDataMgtCoupling."Last Synch. Modified On" := DestinationRecord.SystemModifiedAt;
        MasterDataMgtCoupling.Insert();

        SourceRecordRef.Open(Database::"MDM Test Table A");
        SourceRecordRef.GetTable(SourceRecord);
        DestinationRecordRef.Open(Database::"MDM Test Table A");
        DestinationRecordRef.GetTable(DestinationRecord);

        // [WHEN] synch transfers the blanked Date [THEN] the blank is transferred (bug 648540: BaseApp skips it)
        SourceFieldRef := SourceRecordRef.Field(SourceRecord.FieldNo("Test Date"));
        DestinationFieldRef := DestinationRecordRef.Field(DestinationRecord.FieldNo("Test Date"));
        LibraryMasterDataMgt.HandleOnTransferFieldData(SourceFieldRef, DestinationFieldRef, NewValue, IsValueFound, NeedsConversion);
        Assert.AreEqual(true, IsValueFound, 'The blanked Date must be transferred, not skipped');
        Assert.AreEqual(false, NeedsConversion, '');
        TransferredDate := NewValue;
        Assert.AreEqual(0D, TransferredDate, 'The destination Date must be cleared to match the source');

        // [WHEN] synch transfers the blanked DateTime [THEN] the blank is transferred
        Clear(NewValue);
        IsValueFound := false;
        SourceFieldRef := SourceRecordRef.Field(SourceRecord.FieldNo("Test DateTime"));
        DestinationFieldRef := DestinationRecordRef.Field(DestinationRecord.FieldNo("Test DateTime"));
        LibraryMasterDataMgt.HandleOnTransferFieldData(SourceFieldRef, DestinationFieldRef, NewValue, IsValueFound, NeedsConversion);
        Assert.AreEqual(true, IsValueFound, 'The blanked DateTime must be transferred, not skipped');
        Assert.AreEqual(false, NeedsConversion, '');
        TransferredDateTime := NewValue;
        Assert.AreEqual(0DT, TransferredDateTime, 'The destination DateTime must be cleared to match the source');

        MasterDataMgtCoupling.Delete();
        SourceRecord.Delete();
        DestinationRecord.Delete();
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure DeletionConflictErrorIdentifiesSourceRecord()
    var
        IntegrationTableMapping: Record "Integration Table Mapping";
        SourceCustomer: Record Customer;
        SourceRecordRef: RecordRef;
        DeletionConflictHandled: Boolean;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] An unresolved deletion conflict fails with an error that names the specific source record, not just its table (bug 647736).
        Initialize();

        // [GIVEN] a mapping whose Deletion-Conflict Resolution is None (the default); Initialize() has enabled MDM
        IntegrationTableMapping.Init();
        IntegrationTableMapping.Type := IntegrationTableMapping.Type::"Master Data Management";
        IntegrationTableMapping."Table ID" := Database::Customer;
        IntegrationTableMapping."Integration Table ID" := Database::Customer;
        LibrarySales.CreateCustomer(SourceCustomer);
        SourceRecordRef.GetTable(SourceCustomer);

        // [WHEN] the deletion-conflict subscriber runs and cannot resolve the conflict
        // [THEN] the error identifies the specific source record (its number), not just the table
        asserterror LibraryMasterDataMgt.HandleOnDeletionConflictDetected(IntegrationTableMapping, SourceRecordRef, DeletionConflictHandled);
        Assert.ExpectedError(SourceCustomer."No.");
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure SynchronizingPrimaryKeyChange()
    var
        SourceCustomer: Record Customer;
        DestinationCustomer: Record Customer;
        MasterDataMgtCoupling: Record "Master Data Mgt. Coupling";
        IntegrationTableMapping: Record "Integration Table Mapping";
        MasterDataMgtSynchTests: COdeunit "Master Data Mgt. Synch. Tests";
        SourceNoFieldRef: FieldRef;
        SourceNameFieldRef: FieldRef;
        DestinationNoFieldRef: FieldRef;
        DestinationNameFieldRef: FieldRef;
        SourceRecordRef: RecordRef;
        DestinationRecordRef: RecordRef;
        NewNo: Code[10];
        NewName: Text[100];
    begin
        Initialize();

        // [GIVEN] two coupled customers
        LibrarySales.CreateCustomer(SourceCustomer);
        SourceCustomer.Name := CopyStr(LibraryRandom.RandText(20), 1, MaxStrlen(SourceCustomer.Name));
        SourceCustomer.Modify();
        LibrarySales.CreateCustomer(DestinationCustomer);
        DestinationCustomer.Name := SourceCustomer.Name;
        DestinationCustomer.Modify();
        MasterDataMgtCoupling."Integration System ID" := SourceCustomer.SystemId;
        MasterDataMgtCoupling."Local System ID" := DestinationCustomer.SystemId;
        MasterDataMgtCoupling."Table ID" := Database::Customer;
        MasterDataMgtCoupling."Last Synch. Modified On" := DestinationCustomer.SystemModifiedAt;
        MasterDataMgtCoupling.Insert();

        // [WHEN] Synch is trying to do a change of primary key and another field
        SourceRecordRef.Open(Database::Customer);
        SourceRecordRef.GetTable(SourceCustomer);
        SourceNoFieldRef := SourceRecordRef.Field(SourceCustomer.FieldNo(SourceCustomer."No."));
        SourceNameFieldRef := SourceRecordRef.Field(SourceCustomer.FieldNo(SourceCustomer.Name));
        NewNo := CopyStr(LibraryRandom.RandText(10), 1, MaxStrlen(NewNo));
        NewName := CopyStr(LibraryRandom.RandText(20), 1, MaxStrlen(NewName));
        SourceNoFieldRef.Value(NewNo);
        SourceNameFieldRef.Value(NewName);
        DestinationRecordRef.Open(Database::Customer);
        DestinationRecordRef.GetTable(DestinationCustomer);
        DestinationNoFieldRef := DestinationRecordRef.Field(DestinationCustomer.FieldNo(DestinationCustomer."No."));
        DestinationNoFieldRef.Value(NewNo);
        DestinationNameFieldRef := DestinationRecordRef.Field(DestinationCustomer.FieldNo(DestinationCustomer.Name));
        DestinationNameFieldRef.Value(NewName);
        IntegrationTableMapping.SetRange(Type, IntegrationTableMapping.Type::"Master Data Management");
        IntegrationTableMapping.SetRange("Table ID", Database::Customer);
        IntegrationTableMapping.SetRange("Integration Table ID", Database::Customer);
        IntegrationTableMapping.FindFirst();
        BindSubscription(MasterDataMgtSynchTests);
        LibraryMasterDataMgt.RenameIfNeededOnBeforeModifyRecord(IntegrationTableMapping, SourceRecordRef, DestinationRecordRef);
        UnbindSubscription(MasterDataMgtSynchTests);

        // [THEN] Data synchronization renamed DestinationRecordRef and kept the non-primary key field change in DestinationRecordRef so that Modify can finish the synch.
        DestinationCustomer.GetBySystemId(DestinationCustomer.SystemId);
        Assert.AreEqual(NewNo, DestinationCustomer."No.", '');
        Assert.AreNotEqual(NewName, DestinationCustomer.Name, '');
        Assert.AreEqual(NewNo, DestinationRecordRef.Field(DestinationCustomer.FieldNo("No.")).Value(), '');
        Assert.AreEqual(NewName, DestinationRecordRef.Field(DestinationCustomer.FieldNo(Name)).Value(), '');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure WasSourceModifiedAfterLastSynch()
    var
        SourceCustomer: Record Customer;
        DestinationCustomer: Record Customer;
        MasterDataMgtCoupling: Record "Master Data Mgt. Coupling";
        IntegrationTableMapping: Record "Integration Table Mapping";
        MasterDataMgtSynchTests: Codeunit "Master Data Mgt. Synch. Tests";
        SourceRecordRef: RecordRef;
        SourceWasChanged: Boolean;
        IsHandled: Boolean;
    begin
        Initialize();

        // [GIVEN] two coupled customers
        LibrarySales.CreateCustomer(SourceCustomer);
        LibrarySales.CreateCustomer(DestinationCustomer);
        MasterDataMgtCoupling."Integration System ID" := SourceCustomer.SystemId;
        MasterDataMgtCoupling."Local System ID" := DestinationCustomer.SystemId;
        MasterDataMgtCoupling."Table ID" := Database::Customer;
        MasterDataMgtCoupling."Last Synch. Modified On" := DestinationCustomer.SystemModifiedAt;
        MasterDataMgtCoupling."Last Synch. Int. Modified On" := SourceCustomer.SystemModifiedAt;
        MasterDataMgtCoupling.Insert();

        // [WHEN] Source record changed since last synch
        Sleep(100);
        SourceCustomer.Name := CopyStr(LibraryRandom.RandText(20), 1, MaxStrlen(SourceCustomer.Name));
        SourceCustomer.Modify();
        SourceCustomer.GetBySystemId(SourceCustomer.SystemId);

        // [THEN] Synch engine should detect that the source record modified
        IntegrationTableMapping.SetRange(Type, IntegrationTableMapping.Type::"Master Data Management");
        IntegrationTableMapping.SetRange("Table ID", Database::Customer);
        IntegrationTableMapping.SetRange("Integration Table ID", Database::Customer);
        IntegrationTableMapping.FindFirst();
        SourceRecordRef.Open(Database::Customer);
        SourceRecordRef.GetTable(SourceCustomer);
        BindSubscription(MasterDataMgtSynchTests);
        LibraryMasterDataMgt.HandleOnWasModifiedAfterLastSynch(TableConnectionType::ExternalSQL, IntegrationTableMapping, SourceRecordRef, SourceWasChanged, IsHandled);
        UnbindSubscription(MasterDataMgtSynchTests);
        Assert.AreEqual(true, SourceWasChanged, '');
        Assert.AreEqual(true, IsHandled, '');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure FindAndSynchRecordIDFromIntegrationSystemId()
    var
        SourceCustomer: Record Customer;
        DestinationCustomer: Record Customer;
        IntegrationTableMapping: Record "Integration Table Mapping";
        IntegrationFieldMapping: Record "Integration Field Mapping";
        MasterDataMgtSynchTests: Codeunit "Master Data Mgt. Synch. Tests";
        DestinationCustomerRecordId: RecordId;
        IsHandled: Boolean;
    begin
        Initialize();

        // [GIVEN] a customer
        LibrarySales.CreateCustomer(SourceCustomer);

        // [WHEN] No. field synch is disabled, because in the test we mock integration record as a local record and want to avoid primary key constraint violation
        // [WHEN] Synch. Only Coupled records is false because we want the synch to create a new customer based on SourceCustomer
        IntegrationTableMapping.SetRange(Type, IntegrationTableMapping.Type::"Master Data Management");
        IntegrationTableMapping.SetRange("Table ID", Database::Customer);
        IntegrationTableMapping.SetRange("Integration Table ID", Database::Customer);
        IntegrationTableMapping.SetRange("Delete After Synchronization", false);
        IntegrationTableMapping.FindFirst();
        IntegrationTableMapping."Synch. Only Coupled Records" := false;
        IntegrationTableMapping.Modify();
        IntegrationFieldMapping.SetRange("Integration Table Mapping Name", IntegrationTableMapping.Name);
        IntegrationFieldMapping.SetRange("Field No.", SourceCustomer.FieldNo("No."));
        IntegrationFieldMapping.FindFirst();
        IntegrationFieldMapping.Status := IntegrationFieldMapping.Status::Disabled;
        IntegrationFieldMapping.Modify();

        // [WHEN] Source record changed since last synch
        Sleep(100);
        SourceCustomer.Name := CopyStr(LibraryRandom.RandText(20), 1, MaxStrlen(SourceCustomer.Name));
        SourceCustomer.Modify();
        SourceCustomer.GetBySystemId(SourceCustomer.SystemId);

        // [WHEN] The subscriber that synchronizes the record based on SystemId is called
        BindSubscription(MasterDataMgtSynchTests);
        LibraryMasterDataMgt.HandleOnFindAndSynchRecordIDFromIntegrationSystemId(SourceCustomer.SystemId, Database::Customer, DestinationCustomerRecordId, IsHandled);
        UnbindSubscription(MasterDataMgtSynchTests);

        // [THEN] Synch engine should modify the destination record accordingly
        Assert.AreEqual(true, IsHandled, '');
        DestinationCustomer.Get(DestinationCustomerRecordId);
        Assert.AreEqual(SourceCustomer.Name, DestinationCustomer.Name, '');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure SynchMediaField()
    var
        SourceCustomer: Record Customer;
        DestinationCustomer: Record Customer;
        IntegrationTableMapping: Record "Integration Table Mapping";
        IntegrationFieldMapping: Record "Integration Field Mapping";
        TenantMedia: Record "Tenant Media";
        MasterDataMgtSynchTests: Codeunit "Master Data Mgt. Synch. Tests";
        DestinationCustomerRecordId: RecordId;
        SourceCustomerRecRef, DestinationCustomerRecRef : RecordRef;
        MediaOutStream: OutStream;
        MediaInStream: InStream;
        IsHandled: Boolean;
        InStreamText: Text;
        DestinationImageMediaId: Guid;
    begin
        // [SCENARIO 572457] Synchronizing media fields
        Initialize();

        // [GIVEN] a customer
        LibrarySales.CreateCustomer(SourceCustomer);

        // [WHEN] No. field synch is disabled, because in the test we mock integration record as a local record and want to avoid primary key constraint violation
        // [WHEN] Synch. Only Coupled records is false because we want the synch to create a new customer based on SourceCustomer
        IntegrationTableMapping.SetRange(Type, IntegrationTableMapping.Type::"Master Data Management");
        IntegrationTableMapping.SetRange("Table ID", Database::Customer);
        IntegrationTableMapping.SetRange("Integration Table ID", Database::Customer);
        IntegrationTableMapping.SetRange("Delete After Synchronization", false);
        IntegrationTableMapping.FindFirst();
        IntegrationTableMapping."Synch. Only Coupled Records" := false;
        IntegrationTableMapping.Modify();
        IntegrationFieldMapping.SetRange("Integration Table Mapping Name", IntegrationTableMapping.Name);
        IntegrationFieldMapping.SetRange("Field No.", SourceCustomer.FieldNo("No."));
        IntegrationFieldMapping.FindFirst();
        IntegrationFieldMapping.Status := IntegrationFieldMapping.Status::Disabled;
        IntegrationFieldMapping.Modify();

        // [WHEN] Source record changed since last synch and gotten an image for the first time
        Sleep(100);
        TenantMedia."Company Name" := CopyStr(CompanyName(), 1, MaxStrLen(TenantMedia."Company Name"));
        TenantMedia.Content.CreateOutStream(MediaOutStream);
        MediaOutStream.WriteText('1');
        TenantMedia.ID := CreateGuid();
        TenantMedia.Insert();
        SourceCustomer.Name := CopyStr(LibraryRandom.RandText(20), 1, MaxStrlen(SourceCustomer.Name));
        SourceCustomer.Modify();
        SourceCustomerRecRef.GetTable(SourceCustomer);
        SourceCustomerRecRef.Field(SourceCustomer.FieldNo(Image)).Value(TenantMedia.ID);
        SourceCustomerRecRef.Modify();
        SourceCustomer.GetBySystemId(SourceCustomer.SystemId);

        // [WHEN] The subscriber that synchronizes the record based on SystemId is called
        BindSubscription(MasterDataMgtSynchTests);
        LibraryMasterDataMgt.HandleOnFindAndSynchRecordIDFromIntegrationSystemId(SourceCustomer.SystemId, Database::Customer, DestinationCustomerRecordId, IsHandled);
        UnbindSubscription(MasterDataMgtSynchTests);

        // [THEN] Synch engine should modify the destination record accordingly, including the image field as well
        DestinationCustomer.Get(DestinationCustomerRecordId);
        DestinationCustomerRecRef.GetTable(DestinationCustomer);
        Assert.AreEqual(SourceCustomer.Name, DestinationCustomer.Name, '');
        DestinationImageMediaId := DestinationCustomerRecRef.Field(DestinationCustomer.FieldNo(Image)).Value();
        TenantMedia.Get(DestinationImageMediaId);
        TenantMedia.CalcFields(Content);
        TenantMedia.Content.CreateInStream(MediaInStream);
        MediaInStream.ReadText(InStreamText);
        Assert.AreEqual('1', InStreamText, '');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure FindingIfJobNeedsToBeRun()
    var
        SourceCustomer: Record Customer;
        IntegrationTableMapping: Record "Integration Table Mapping";
        JobQueueEntry: Record "Job Queue Entry";
        MasterDataMgtSynchTests: Codeunit "Master Data Mgt. Synch. Tests";
        NeedsToRun: Boolean;
    begin
        Initialize();

        // [GIVEN] a customer
        LibrarySales.CreateCustomer(SourceCustomer);

        // [WHEN] Job Queue Entry for scheduled Customer synch job asks if it need to run
        IntegrationTableMapping.SetRange(Type, IntegrationTableMapping.Type::"Master Data Management");
        IntegrationTableMapping.SetRange("Table ID", Database::Customer);
        IntegrationTableMapping.SetRange("Integration Table ID", Database::Customer);
        IntegrationTableMapping.SetRange("Delete After Synchronization", false);
        IntegrationTableMapping.FindFirst();
        JobQueueEntry.SetRange("Recurring Job", true);
        JobQueueEntry.SetRange("Record ID to Process", IntegrationTableMapping.RecordId());
        JobQueueEntry.FindFirst();
        BindSubscription(MasterDataMgtSynchTests);
        LibraryMasterDataMgt.HandleOnFindingIfJobNeedsToBeRun(JobQueueEntry, NeedsToRun);
        UnbindSubscription(MasterDataMgtSynchTests);

        // [THEN] The answer is yes, because there are integration customers within the filter
        Assert.AreEqual(true, NeedsToRun, '');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure AfterJobQueueEntryRun()
    var
        IntegrationTableMapping: Record "Integration Table Mapping";
        JobQueueEntry: Record "Job Queue Entry";
        MasterDataMgtSynchTests: Codeunit "Master Data Mgt. Synch. Tests";
    begin
        Initialize();

        // [GIVEN] Job Queue Entry for scheduled Customer synch job completes the run
        IntegrationTableMapping.SetRange(Type, IntegrationTableMapping.Type::"Master Data Management");
        IntegrationTableMapping.SetRange("Table ID", Database::Customer);
        IntegrationTableMapping.SetRange("Integration Table ID", Database::Customer);
        IntegrationTableMapping.SetRange("Delete After Synchronization", false);
        IntegrationTableMapping.FindFirst();
        JobQueueEntry.SetRange("Recurring Job", true);
        JobQueueEntry.SetRange("Record ID to Process", IntegrationTableMapping.RecordId());
        JobQueueEntry.FindFirst();
        BindSubscription(MasterDataMgtSynchTests);
        LibraryMasterDataMgt.HandleOnAfterJobQueueEntryRun(JobQueueEntry);
        UnbindSubscription(MasterDataMgtSynchTests);

        // [THEN] The status is set to ready, because in this particular situation, jobs haven't been idle
        Assert.AreEqual(JobQueueEntry.Status::Ready, JobQueueEntry.Status, '');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure ConsecutiveFailuresMarkCouplingAsSkipped()
    var
        SourceCustomer: Record Customer;
        DestinationCustomer: Record Customer;
        MasterDataMgtCoupling: Record "Master Data Mgt. Coupling";
        IntegrationRecordManagement: Codeunit "Integration Record Management";
        MasterDataMgtSynchTests: Codeunit "Master Data Mgt. Synch. Tests";
        SourceRecordRef: RecordRef;
        JobId: Guid;
        I: Integer;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] After three consecutive failures the coupling is automatically marked as Skipped so the platform stops retrying it.
        Initialize();

        // [GIVEN] A coupling between two customers with no failures yet
        CreateCoupledCustomers(SourceCustomer, DestinationCustomer, MasterDataMgtCoupling);

        // [WHEN] MarkLastSynchAsFailure is invoked three times for the same source record
        SourceRecordRef.GetTable(SourceCustomer);
        JobId := CreateGuid();
        BindSubscription(MasterDataMgtSynchTests);
        for I := 1 to 3 do
            IntegrationRecordManagement.MarkLastSynchAsFailure(TableConnectionType::ExternalSQL, SourceRecordRef, false, JobId);
        UnbindSubscription(MasterDataMgtSynchTests);

        // [THEN] The coupling is marked as Skipped and the consecutive-failure counter equals the threshold
        MasterDataMgtCoupling.Get(MasterDataMgtCoupling."Integration System ID", MasterDataMgtCoupling."Local System ID");
        Assert.AreEqual(3, MasterDataMgtCoupling."Consecutive Failure Count", 'Counter should equal the threshold after 3 failures');
        Assert.IsTrue(MasterDataMgtCoupling.Skipped, 'Coupling should be marked Skipped after 3 failures');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure TwoFailuresDoNotMarkCouplingAsSkipped()
    var
        SourceCustomer: Record Customer;
        DestinationCustomer: Record Customer;
        MasterDataMgtCoupling: Record "Master Data Mgt. Coupling";
        IntegrationRecordManagement: Codeunit "Integration Record Management";
        MasterDataMgtSynchTests: Codeunit "Master Data Mgt. Synch. Tests";
        SourceRecordRef: RecordRef;
        JobId: Guid;
        I: Integer;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] Two consecutive failures are below the threshold so the coupling stays active and is not marked as Skipped.
        Initialize();

        // [GIVEN] A coupling between two customers with no failures yet
        CreateCoupledCustomers(SourceCustomer, DestinationCustomer, MasterDataMgtCoupling);

        // [WHEN] MarkLastSynchAsFailure is invoked twice for the same source record
        SourceRecordRef.GetTable(SourceCustomer);
        JobId := CreateGuid();
        BindSubscription(MasterDataMgtSynchTests);
        for I := 1 to 2 do
            IntegrationRecordManagement.MarkLastSynchAsFailure(TableConnectionType::ExternalSQL, SourceRecordRef, false, JobId);
        UnbindSubscription(MasterDataMgtSynchTests);

        // [THEN] The coupling has counter 2 and is still not Skipped
        MasterDataMgtCoupling.Get(MasterDataMgtCoupling."Integration System ID", MasterDataMgtCoupling."Local System ID");
        Assert.AreEqual(2, MasterDataMgtCoupling."Consecutive Failure Count", 'Counter should equal 2 after 2 failures');
        Assert.IsFalse(MasterDataMgtCoupling.Skipped, 'Coupling should not be Skipped before threshold is reached');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure IsIntegrationRecordSkippedReturnsTrueWhenSkipped()
    var
        SourceCustomer: Record Customer;
        DestinationCustomer: Record Customer;
        MasterDataMgtCoupling: Record "Master Data Mgt. Coupling";
        IntegrationRecordManagement: Codeunit "Integration Record Management";
        MasterDataMgtSynchTests: Codeunit "Master Data Mgt. Synch. Tests";
        SourceRecordRef: RecordRef;
        IsSkipped: Boolean;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] When a coupling is Skipped the platform query IsIntegrationRecordSkipped returns true so no further error rows are inserted.
        Initialize();

        // [GIVEN] A coupling that has already been escalated to Skipped
        CreateCoupledCustomers(SourceCustomer, DestinationCustomer, MasterDataMgtCoupling);
        MasterDataMgtCoupling.Skipped := true;
        MasterDataMgtCoupling."Consecutive Failure Count" := 3;
        MasterDataMgtCoupling.Modify();

        // [WHEN] The platform asks whether the source record is currently skipped
        SourceRecordRef.GetTable(SourceCustomer);
        BindSubscription(MasterDataMgtSynchTests);
        IsSkipped := IntegrationRecordManagement.IsIntegrationRecordSkipped(TableConnectionType::ExternalSQL, SourceRecordRef, false);
        UnbindSubscription(MasterDataMgtSynchTests);

        // [THEN] The platform receives true and will skip the record on the next synch run
        Assert.IsTrue(IsSkipped, 'IsIntegrationRecordSkipped should return true for a Skipped coupling');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure SuccessfulSynchResetsCounterAndSkippedFlag()
    var
        SourceCustomer: Record Customer;
        DestinationCustomer: Record Customer;
        MasterDataMgtCoupling: Record "Master Data Mgt. Coupling";
        IntegrationTableMapping: Record "Integration Table Mapping";
        IntegrationRecordManagement: Codeunit "Integration Record Management";
        MasterDataMgtSynchTests: Codeunit "Master Data Mgt. Synch. Tests";
        JobId: Guid;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] A successful synchronization clears the consecutive-failure counter and the Skipped flag so the coupling rejoins regular synch.
        Initialize();

        // [GIVEN] A coupling currently marked as Skipped with a non-zero counter
        CreateCoupledCustomers(SourceCustomer, DestinationCustomer, MasterDataMgtCoupling);
        MasterDataMgtCoupling.Skipped := true;
        MasterDataMgtCoupling."Consecutive Failure Count" := 2;
        MasterDataMgtCoupling.Modify();

        // [WHEN] A successful synch is reported via UpdateIntegrationTableTimestamp for that record
        IntegrationTableMapping.SetRange(Type, IntegrationTableMapping.Type::"Master Data Management");
        IntegrationTableMapping.SetRange("Table ID", Database::Customer);
        IntegrationTableMapping.FindFirst();
        JobId := CreateGuid();
        BindSubscription(MasterDataMgtSynchTests);
        IntegrationRecordManagement.UpdateIntegrationTableTimestamp(
            TableConnectionType::ExternalSQL, MasterDataMgtCoupling."Integration System ID",
            CurrentDateTime(), Database::Customer, CurrentDateTime(), JobId, IntegrationTableMapping.Direction::FromIntegrationTable);
        UnbindSubscription(MasterDataMgtSynchTests);

        // [THEN] Both the counter and the Skipped flag are cleared
        MasterDataMgtCoupling.Get(MasterDataMgtCoupling."Integration System ID", MasterDataMgtCoupling."Local System ID");
        Assert.AreEqual(0, MasterDataMgtCoupling."Consecutive Failure Count", 'Counter should be cleared on success');
        Assert.IsFalse(MasterDataMgtCoupling.Skipped, 'Skipped flag should be cleared on success');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure RunFullSynchronizationResetsCountersAndSkippedFlags()
    var
        SourceCustomerA: Record Customer;
        DestinationCustomerA: Record Customer;
        SourceCustomerB: Record Customer;
        DestinationCustomerB: Record Customer;
        MasterDataMgtCouplingA: Record "Master Data Mgt. Coupling";
        MasterDataMgtCouplingB: Record "Master Data Mgt. Coupling";
        IntegrationTableMapping: Record "Integration Table Mapping";
        MasterDataMgtSynchTests: Codeunit "Master Data Mgt. Synch. Tests";
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] Run Full Synchronization re-includes Skipped couplings and clears their counters; couplings with sub-threshold counters that were not Skipped are left alone.
        Initialize();

        // [GIVEN] Coupling A is Skipped with counter 3 and coupling B has counter 2 but is not Skipped
        CreateCoupledCustomers(SourceCustomerA, DestinationCustomerA, MasterDataMgtCouplingA);
        MasterDataMgtCouplingA.Skipped := true;
        MasterDataMgtCouplingA."Consecutive Failure Count" := 3;
        MasterDataMgtCouplingA.Modify();
        CreateCoupledCustomers(SourceCustomerB, DestinationCustomerB, MasterDataMgtCouplingB);
        MasterDataMgtCouplingB.Skipped := false;
        MasterDataMgtCouplingB."Consecutive Failure Count" := 2;
        MasterDataMgtCouplingB.Modify();

        // [WHEN] The user triggers Run Full Synchronization on the Customer mapping
        IntegrationTableMapping.SetRange(Type, IntegrationTableMapping.Type::"Master Data Management");
        IntegrationTableMapping.SetRange("Table ID", Database::Customer);
        IntegrationTableMapping.SetRange("Delete After Synchronization", false);
        IntegrationTableMapping.FindFirst();
        BindSubscription(MasterDataMgtSynchTests);
        IntegrationTableMapping.SynchronizeNow(true, false);
        UnbindSubscription(MasterDataMgtSynchTests);

        // [THEN] Coupling A is no longer Skipped and its counter is reset
        MasterDataMgtCouplingA.Get(MasterDataMgtCouplingA."Integration System ID", MasterDataMgtCouplingA."Local System ID");
        Assert.IsFalse(MasterDataMgtCouplingA.Skipped, 'Skipped coupling should be re-included by Run Full Synchronization');
        Assert.AreEqual(0, MasterDataMgtCouplingA."Consecutive Failure Count", 'Counter on previously Skipped coupling should be reset');

        // [THEN] Coupling B is untouched - counters on non-Skipped rows are intentionally not reset
        MasterDataMgtCouplingB.Get(MasterDataMgtCouplingB."Integration System ID", MasterDataMgtCouplingB."Local System ID");
        Assert.IsFalse(MasterDataMgtCouplingB.Skipped, 'Coupling B should remain not Skipped');
        Assert.AreEqual(2, MasterDataMgtCouplingB."Consecutive Failure Count", 'Counter on non-Skipped coupling should be left alone');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure ValidatingLocalSystemIdResetsCounter()
    var
        SourceCustomer: Record Customer;
        DestinationCustomer: Record Customer;
        NewDestinationCustomer: Record Customer;
        MasterDataMgtCoupling: Record "Master Data Mgt. Coupling";
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] Recoupling a record by validating Local System ID resets the consecutive-failure counter and the Skipped flag.
        Initialize();

        // [GIVEN] A coupling currently Skipped with a non-zero counter
        CreateCoupledCustomers(SourceCustomer, DestinationCustomer, MasterDataMgtCoupling);
        MasterDataMgtCoupling.Skipped := true;
        MasterDataMgtCoupling."Consecutive Failure Count" := 2;
        MasterDataMgtCoupling.Modify();

        // [WHEN] The Local System ID is revalidated (triggers OnValidate which clears the counters)
        LibrarySales.CreateCustomer(NewDestinationCustomer);
        MasterDataMgtCoupling.Validate("Local System ID", NewDestinationCustomer.SystemId);

        // [THEN] The counter and Skipped flag are reset in-memory by the OnValidate trigger
        Assert.AreEqual(0, MasterDataMgtCoupling."Consecutive Failure Count", 'Counter should be cleared on recoupling');
        Assert.IsFalse(MasterDataMgtCoupling.Skipped, 'Skipped flag should be cleared on recoupling');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure DuplicateMdmSynchErrorsAreNotDeletedAnymore()
    var
        IntegrationTableMapping: Record "Integration Table Mapping";
        IntegrationSynchJob: Record "Integration Synch. Job";
        IntegrationSynchJobErrorsFirst: Record "Integration Synch. Job Errors";
        IntegrationSynchJobErrorsSecond: Record "Integration Synch. Job Errors";
        SourceCustomer: Record Customer;
        SourceRecordId: RecordID;
        DuplicateErrorMessage: Text[250];
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] The legacy duplicate-error cleanup subscriber has been removed so two error rows for the same source record and message both remain after Insert. The escalation-to-Skipped mechanism is what now bounds the log size.
        Initialize();

        // [GIVEN] An MDM integration synch job and a source record to error against
        IntegrationTableMapping.SetRange(Type, IntegrationTableMapping.Type::"Master Data Management");
        IntegrationTableMapping.SetRange("Table ID", Database::Customer);
        IntegrationTableMapping.SetRange("Delete After Synchronization", false);
        IntegrationTableMapping.FindFirst();
        IntegrationSynchJob.Init();
        IntegrationSynchJob.ID := CreateGuid();
        IntegrationSynchJob."Integration Table Mapping Name" := IntegrationTableMapping.Name;
        IntegrationSynchJob."Start Date/Time" := CurrentDateTime();
        IntegrationSynchJob.Insert();
        LibrarySales.CreateCustomer(SourceCustomer);
        SourceRecordId := SourceCustomer.RecordId();
        DuplicateErrorMessage := CopyStr(LibraryRandom.RandText(50), 1, MaxStrLen(DuplicateErrorMessage));

        // [WHEN] Two error rows with the same source record and message are inserted
        IntegrationSynchJobErrorsFirst.Init();
        IntegrationSynchJobErrorsFirst."Integration Synch. Job ID" := IntegrationSynchJob.ID;
        IntegrationSynchJobErrorsFirst."Source Record ID" := SourceRecordId;
        IntegrationSynchJobErrorsFirst.Message := DuplicateErrorMessage;
        IntegrationSynchJobErrorsFirst."Date/Time" := CurrentDateTime();
        IntegrationSynchJobErrorsFirst.Insert(true);
        IntegrationSynchJobErrorsSecond.Init();
        IntegrationSynchJobErrorsSecond."Integration Synch. Job ID" := IntegrationSynchJob.ID;
        IntegrationSynchJobErrorsSecond."Source Record ID" := SourceRecordId;
        IntegrationSynchJobErrorsSecond.Message := DuplicateErrorMessage;
        IntegrationSynchJobErrorsSecond."Date/Time" := CurrentDateTime();
        IntegrationSynchJobErrorsSecond.Insert(true);

        // [THEN] Both rows still exist - the older one was not silently deleted
        Assert.IsTrue(IntegrationSynchJobErrorsFirst.Get(IntegrationSynchJobErrorsFirst."No."), 'The first error row should still exist; the legacy cleanup subscriber must be gone');
        Assert.IsTrue(IntegrationSynchJobErrorsSecond.Get(IntegrationSynchJobErrorsSecond."No."), 'The newly inserted error row should exist');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure LocalDataSourceFetchesSourceRecordByCouplingSystemId()
    var
        SourceCustomer: Record Customer;
        MasterDataMgtCoupling: Record "Master Data Mgt. Coupling";
        IntegrationRecordRef: RecordRef;
        Found: Boolean;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] The local data source (IMDM Data Source.GetBySystemId) fetches the source record for a coupling.
        Initialize();
        LibraryMasterDataMgt.SetSourceCompanyToCurrent();

        // [GIVEN] a source customer coupled by its SystemId
        LibrarySales.CreateCustomer(SourceCustomer);
        MasterDataMgtCoupling.Init();
        MasterDataMgtCoupling."Integration System ID" := SourceCustomer.SystemId;
        MasterDataMgtCoupling."Local System ID" := CreateGuid();
        MasterDataMgtCoupling."Table ID" := Database::Customer;
        MasterDataMgtCoupling.Insert();

        // [WHEN] the coupling-based GetIntegrationRecordRef is invoked
        Found := LibraryMasterDataMgt.GetIntegrationRecordRefByCoupling(Database::Customer, MasterDataMgtCoupling, IntegrationRecordRef);

        // [THEN] the local data source returns the source customer
        Assert.IsTrue(Found, 'GetBySystemId should find the source record');
        Assert.AreEqual(SourceCustomer.SystemId, IntegrationRecordRef.Field(IntegrationRecordRef.SystemIdNo()).Value(), 'Wrong record fetched by GetBySystemId');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure LocalDataSourceFetchesSourceRecordById()
    var
        SourceCustomer: Record Customer;
        IntegrationTableMapping: Record "Integration Table Mapping";
        IntegrationRecordRef: RecordRef;
        Found: Boolean;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] The local data source (IMDM Data Source.GetById) fetches the source record by its SystemId.
        Initialize();
        LibraryMasterDataMgt.SetSourceCompanyToCurrent();

        // [GIVEN] a source customer
        LibrarySales.CreateCustomer(SourceCustomer);
        GetCustomerMapping(IntegrationTableMapping);

        // [WHEN] GetIntegrationRecordRef by id (GUID) is invoked
        Found := LibraryMasterDataMgt.GetIntegrationRecordRefById(IntegrationTableMapping, SourceCustomer.SystemId, IntegrationRecordRef);

        // [THEN] the local data source returns the source customer
        Assert.IsTrue(Found, 'GetById should find the source record');
        Assert.AreEqual(SourceCustomer.SystemId, IntegrationRecordRef.Field(IntegrationRecordRef.SystemIdNo()).Value(), 'Wrong record fetched by GetById');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure LocalDataSourceFetchesSourceRecordsByUidFilter()
    var
        SourceCustomer: Record Customer;
        IntegrationTableMapping: Record "Integration Table Mapping";
        SourceRecordRef: RecordRef;
        Found: Boolean;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] The local data source (IMDM Data Source.GetByUidFilter) returns records matching a UID (SystemId) filter.
        Initialize();
        LibraryMasterDataMgt.SetSourceCompanyToCurrent();

        // [GIVEN] a source customer
        LibrarySales.CreateCustomer(SourceCustomer);
        GetCustomerMapping(IntegrationTableMapping);

        // [WHEN] GetByUidFilter is invoked with the customer's SystemId as the filter
        Found := LibraryMasterDataMgt.DataSourceGetByUidFilter(IntegrationTableMapping, Format(SourceCustomer.SystemId), SourceRecordRef);

        // [THEN] the local data source returns the source customer
        Assert.IsTrue(Found, 'GetByUidFilter should find the source record');
        Assert.AreEqual(SourceCustomer.SystemId, SourceRecordRef.Field(SourceRecordRef.SystemIdNo()).Value(), 'Wrong record fetched by GetByUidFilter');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure LocalDataSourceReturnsModifiedSet()
    var
        SourceCustomer: Record Customer;
        IntegrationTableMapping: Record "Integration Table Mapping";
        SourceRecordRef: RecordRef;
        Found: Boolean;
        FoundOurs: Boolean;
        RecSystemId: Guid;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] The local data source (IMDM Data Source.GetModifiedSet) returns the source records for the mapping.
        Initialize();
        LibraryMasterDataMgt.SetSourceCompanyToCurrent();

        // [GIVEN] a source customer
        LibrarySales.CreateCustomer(SourceCustomer);
        GetCustomerMapping(IntegrationTableMapping);

        // [WHEN] GetModifiedSet is invoked
        Found := LibraryMasterDataMgt.DataSourceGetModifiedSet(IntegrationTableMapping, '', SourceRecordRef);

        // [THEN] the created source customer is in the returned set
        Assert.IsTrue(Found, 'GetModifiedSet should return source records');
        if SourceRecordRef.FindSet() then
            repeat
                RecSystemId := SourceRecordRef.Field(SourceRecordRef.SystemIdNo()).Value();
                if RecSystemId = SourceCustomer.SystemId then
                    FoundOurs := true;
            until (SourceRecordRef.Next() = 0) or FoundOurs;
        Assert.IsTrue(FoundOurs, 'The created source customer should be in the modified set');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure ReadFailsWhenSourceEnvironmentNameIsSet()
    var
        SourceCustomer: Record Customer;
        MasterDataManagementSetup: Record "Master Data Management Setup";
        MasterDataMgtCoupling: Record "Master Data Mgt. Coupling";
        IntegrationRecordRef: RecordRef;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] Setting Source Environment Name routes reads to the cross-environment source, which fails until a connection is configured.
        Initialize();

        // [GIVEN] a coupled source customer and a source environment name set on the setup
        LibrarySales.CreateCustomer(SourceCustomer);
        MasterDataManagementSetup.Get();
        MasterDataManagementSetup."Source Environment Name" := 'CONTOSOENV';
        MasterDataManagementSetup.Modify(false);
        MasterDataMgtCoupling.Init();
        MasterDataMgtCoupling."Integration System ID" := SourceCustomer.SystemId;
        MasterDataMgtCoupling."Local System ID" := CreateGuid();
        MasterDataMgtCoupling."Table ID" := Database::Customer;
        MasterDataMgtCoupling.Insert();

        // [WHEN] a read that resolves the data source is invoked
        asserterror LibraryMasterDataMgt.GetIntegrationRecordRefByCoupling(Database::Customer, MasterDataMgtCoupling, IntegrationRecordRef);

        // [THEN] it fails because the cross-environment connection to the source is not configured yet
        Assert.ExpectedError('The cross-environment connection to the source is not configured yet');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure FindMappingByIntegrationRecordIdRespectsIntegrationTableFilter()
    var
        IntegrationTableMapping: Record "Integration Table Mapping";
        CustomerInFilter: Record Customer;
        CustomerOutsideFilter: Record Customer;
        MasterDataMgtCoupling: Record "Master Data Mgt. Coupling";
        CustomerRecRef: RecordRef;
    begin
        // [SCENARIO] FindMappingByIntegrationRecordId matches a mapping only when the source record is within the
        //            mapping's integration table filter - GetBySystemId is a key lookup that ignores the filter.
        Initialize();
        LibraryMasterDataMgt.SetSourceCompanyToCurrent();

        // [GIVEN] two source customers, and the Customer mapping's integration table filter includes only the first
        LibrarySales.CreateCustomer(CustomerInFilter);
        LibrarySales.CreateCustomer(CustomerOutsideFilter);
        GetCustomerMapping(IntegrationTableMapping);
        CustomerRecRef.Open(Database::Customer);
        CustomerRecRef.Field(CustomerInFilter.FieldNo("No.")).SetRange(CustomerInFilter."No.");
        IntegrationTableMapping.SetIntegrationTableFilter(CustomerRecRef.GetView());
        CustomerRecRef.Close();
        IntegrationTableMapping.Modify();

        // [WHEN] resolving the mapping for the in-filter record [THEN] it matches
        Clear(MasterDataMgtCoupling);
        MasterDataMgtCoupling."Integration System ID" := CustomerInFilter.SystemId;
        Assert.IsTrue(LibraryMasterDataMgt.FindMappingByIntegrationRecordId(IntegrationTableMapping, MasterDataMgtCoupling), 'A source record within the integration table filter should match its mapping.');

        // [WHEN] resolving the mapping for the out-of-filter record [THEN] it does not match (the filter is enforced)
        Clear(IntegrationTableMapping);
        Clear(MasterDataMgtCoupling);
        MasterDataMgtCoupling."Integration System ID" := CustomerOutsideFilter.SystemId;
        Assert.IsFalse(LibraryMasterDataMgt.FindMappingByIntegrationRecordId(IntegrationTableMapping, MasterDataMgtCoupling), 'A source record outside the integration table filter must not match the mapping.');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure ScheduledSynchRejectsChangedSystemTable()
    var
        IntegrationTableMapping: Record "Integration Table Mapping";
        JobQueueEntry: Record "Job Queue Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A job rejects a mapping whose local table was changed to a system table after setup.
        Initialize();

        // [GIVEN] Job "J" references an existing normal-table mapping "M".
        GetCustomerMapping(IntegrationTableMapping);
        JobQueueEntry."Record ID to Process" := IntegrationTableMapping.RecordId();

        // [GIVEN] The local table in "M" is changed without running setup validation.
        IntegrationTableMapping."Table ID" := Database::"Table Metadata";
        IntegrationTableMapping.Modify();

        // [WHEN] "J" reloads and executes "M".
        asserterror Codeunit.Run(Codeunit::"Integration Synch. Job Runner", JobQueueEntry);

        // [THEN] Synchronization rejects the system table before processing records.
        Assert.ExpectedError('System tables cannot be synchronized.');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure MatchBasedCouplingCouplesMatchWithinLocalTableFilter()
    var
        IntegrationTableMapping: Record "Integration Table Mapping";
        SourceRecord: Record "MDM Test Table B";
        LocalRecord: Record "MDM Test Table A";
    begin
        // [FEATURE] [Match-Based Coupling]
        // [SCENARIO] An uncoupled source record is coupled to the single local record that matches it within the Local Table Filter.
        Initialize();
        LibraryMasterDataMgt.SetSourceCompanyToCurrent();

        // [GIVEN] A source record and a local record that matches it, and a Local Table Filter that includes the local record
        CreateMatchingSourceRecord(SourceRecord);
        CreateMatchingLocalRecord(LocalRecord, SourceRecord, false);
        CreateMatchBasedCouplingMapping(IntegrationTableMapping, SourceRecord, GetLocalTableFilter(), true);

        // [WHEN] Match-based coupling runs
        RunMatchBasedCoupling(IntegrationTableMapping);

        // [THEN] The records are coupled and no record creation is scheduled
        VerifyCoupled(SourceRecord.SystemId, LocalRecord.SystemId);
        VerifyCouplingJobCounters(IntegrationTableMapping, 1, 0);
        VerifyCreateNewNotScheduled(IntegrationTableMapping);
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure ScheduledSynchRejectsChangedSystemIntegrationTable()
    var
        IntegrationTableMapping: Record "Integration Table Mapping";
        JobQueueEntry: Record "Job Queue Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A job rejects a mapping whose integration table was changed to a system table after setup.
        Initialize();

        // [GIVEN] Job "J" references an existing normal-table mapping "M".
        GetCustomerMapping(IntegrationTableMapping);
        JobQueueEntry."Record ID to Process" := IntegrationTableMapping.RecordId();

        // [GIVEN] The integration table in "M" is changed without running setup validation.
        IntegrationTableMapping."Integration Table ID" := Database::"Table Metadata";
        IntegrationTableMapping.Modify();

        // [WHEN] "J" reloads and executes "M".
        asserterror Codeunit.Run(Codeunit::"Integration Synch. Job Runner", JobQueueEntry);

        // [THEN] Synchronization rejects the system table before processing records.
        Assert.ExpectedError('System tables cannot be synchronized.');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure MatchBasedCouplingPrefersMatchWithinLocalTableFilter()
    var
        IntegrationTableMapping: Record "Integration Table Mapping";
        SourceRecord: Record "MDM Test Table B";
        ExcludedLocalRecord: Record "MDM Test Table A";
        IncludedLocalRecord: Record "MDM Test Table A";
    begin
        // [FEATURE] [Match-Based Coupling]
        // [SCENARIO] When one matching local record is inside the Local Table Filter and another is outside, the record inside the filter is coupled.
        Initialize();
        LibraryMasterDataMgt.SetSourceCompanyToCurrent();

        // [GIVEN] Two local records that match the source record, one excluded and one included by the Local Table Filter
        CreateMatchingSourceRecord(SourceRecord);
        CreateMatchingLocalRecord(ExcludedLocalRecord, SourceRecord, true);
        CreateMatchingLocalRecord(IncludedLocalRecord, SourceRecord, false);
        CreateMatchBasedCouplingMapping(IntegrationTableMapping, SourceRecord, GetLocalTableFilter(), true);

        // [WHEN] Match-based coupling runs
        RunMatchBasedCoupling(IntegrationTableMapping);

        // [THEN] The source record is coupled to the local record within the filter
        VerifyCoupled(SourceRecord.SystemId, IncludedLocalRecord.SystemId);
        VerifyCouplingJobCounters(IntegrationTableMapping, 1, 0);
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure ManualSynchRejectsChangedSystemTable()
    var
        IntegrationTableMapping: Record "Integration Table Mapping";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Single-record synchronization rejects a local system table before looking up the source.
        Initialize();

        // [GIVEN] The local table in existing mapping "M" is changed without running setup validation.
        GetCustomerMapping(IntegrationTableMapping);
        IntegrationTableMapping."Table ID" := Database::"Table Metadata";
        IntegrationTableMapping.Modify();

        // [WHEN] A single-record synchronization is requested for "M".
        asserterror LibraryMasterDataMgt.SynchRecord(IntegrationTableMapping, CreateGuid());

        // [THEN] Synchronization rejects the system table even when the source record does not exist.
        Assert.ExpectedError('System tables cannot be synchronized.');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure MatchBasedCouplingSkipsMatchExcludedByLocalTableFilter()
    var
        IntegrationTableMapping: Record "Integration Table Mapping";
        IntegrationSynchJobErrors: Record "Integration Synch. Job Errors";
        SourceRecord: Record "MDM Test Table B";
        LocalRecord: Record "MDM Test Table A";
    begin
        // [FEATURE] [Match-Based Coupling]
        // [SCENARIO 656175] When the only matching local record is excluded by the Local Table Filter, match-based coupling
        //                   neither couples it nor creates a duplicate, and logs an error that explains why.
        Initialize();
        LibraryMasterDataMgt.SetSourceCompanyToCurrent();

        // [GIVEN] A source record and a matching local record that the Local Table Filter excludes
        CreateMatchingSourceRecord(SourceRecord);
        CreateMatchingLocalRecord(LocalRecord, SourceRecord, true);
        // [GIVEN] Create New in Case of No Match is selected
        CreateMatchBasedCouplingMapping(IntegrationTableMapping, SourceRecord, GetLocalTableFilter(), true);

        // [WHEN] Match-based coupling runs
        RunMatchBasedCoupling(IntegrationTableMapping);

        // [THEN] The records are not coupled and no record creation is scheduled
        VerifyNotCoupled(SourceRecord.SystemId);
        VerifyCreateNewNotScheduled(IntegrationTableMapping);

        // [THEN] One failure is logged for the source record, pointing to the excluded local record
        VerifyCouplingJobCounters(IntegrationTableMapping, 0, 1);
        FindCouplingJobErrors(IntegrationTableMapping, IntegrationSynchJobErrors);
        Assert.RecordCount(IntegrationSynchJobErrors, 1);
        IntegrationSynchJobErrors.FindFirst();
        Assert.AreEqual(SourceRecord.RecordId(), IntegrationSynchJobErrors."Source Record ID", 'The error must point to the source record.');
        Assert.AreEqual(LocalRecord.RecordId(), IntegrationSynchJobErrors."Destination Record ID", 'The error must point to the excluded local record.');
        Assert.ExpectedMessage('Local Table Filter', IntegrationSynchJobErrors.Message);
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler,SynchronizationScheduledNotificationHandler')]
    procedure MatchBasedCouplingCreatesNewWhenNoMatchExists()
    var
        IntegrationTableMapping: Record "Integration Table Mapping";
        CreateNewIntegrationTableMapping: Record "Integration Table Mapping";
        SourceRecord: Record "MDM Test Table B";
    begin
        // [FEATURE] [Match-Based Coupling]
        // [SCENARIO] When no local record matches, inside or outside the Local Table Filter, and Create New in Case of No Match
        //            is selected, a synchronization job is scheduled to create the record.
        Initialize();
        LibraryMasterDataMgt.SetSourceCompanyToCurrent();

        // [GIVEN] A source record with no matching local record, a Local Table Filter, and Create New in Case of No Match is selected
        CreateMatchingSourceRecord(SourceRecord);
        CreateMatchBasedCouplingMapping(IntegrationTableMapping, SourceRecord, GetLocalTableFilter(), true);

        // [WHEN] Match-based coupling runs
        RunMatchBasedCoupling(IntegrationTableMapping);

        // [THEN] The source record is not coupled, and no failure is logged
        VerifyNotCoupled(SourceRecord.SystemId);
        VerifyCouplingJobCounters(IntegrationTableMapping, 0, 0);

        // [THEN] A synchronization of the uncoupled source record is scheduled to create it
        FilterCreateNewMappings(IntegrationTableMapping, CreateNewIntegrationTableMapping);
        Assert.RecordCount(CreateNewIntegrationTableMapping, 1);
        CreateNewIntegrationTableMapping.FindFirst();
        Assert.IsFalse(CreateNewIntegrationTableMapping."Synch. Only Coupled Records", 'The create-new synchronization must include uncoupled records.');
        Assert.AreEqual(IntegrationTableMapping.Direction::FromIntegrationTable, CreateNewIntegrationTableMapping.Direction, 'The create-new synchronization must run from the source company.');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler,SynchronizationScheduledNotificationHandler')]
    procedure MatchBasedCouplingKeepsEarlierPriorityCriteriaWhenLookingOutsideLocalTableFilter()
    var
        IntegrationTableMapping: Record "Integration Table Mapping";
        CreateNewIntegrationTableMapping: Record "Integration Table Mapping";
        SourceCustomer: Record Customer;
        UnrelatedLocalVendor: Record Vendor;
        LocalVendorFilter: Record Vendor;
        SourceCustomerFilter: Record Customer;
        SharedCity: Text;
    begin
        // [FEATURE] [Match-Based Coupling]
        // [SCENARIO] Matching criteria accumulate over the match priorities. The lookup outside the Local Table Filter must keep
        //            the criteria of earlier priorities, so that a record matching only a later priority is not reported as an excluded match.
        Initialize();
        LibraryMasterDataMgt.SetSourceCompanyToCurrent();

        // [GIVEN] A source customer, and an unrelated local vendor with a different name but the same city
        SharedCity := CopyStr(DelChr(Format(CreateGuid()), '=', '{}-'), 1, MaxStrLen(SourceCustomer.City));
        CreateCustomerWithName(SourceCustomer, GetUniqueMatchName());
        SourceCustomer.City := CopyStr(SharedCity, 1, MaxStrLen(SourceCustomer.City));
        SourceCustomer.Modify();
        CreateVendorWithName(UnrelatedLocalVendor, GetUniqueMatchName());
        UnrelatedLocalVendor.City := CopyStr(SharedCity, 1, MaxStrLen(UnrelatedLocalVendor.City));
        UnrelatedLocalVendor.Modify();

        // [GIVEN] Matching on Name first and on City second, a Local Table Filter, and Create New in Case of No Match is selected
        SourceCustomerFilter.SetRange("No.", SourceCustomer."No.");
        LocalVendorFilter.SetRange(Blocked, LocalVendorFilter.Blocked::" ");
        InsertMatchBasedCouplingMapping(
            IntegrationTableMapping, Database::Vendor, UnrelatedLocalVendor.FieldNo(Name), Database::Customer, SourceCustomer.FieldNo(Name),
            SourceCustomerFilter.GetView(), LocalVendorFilter.GetView(), true);
        InsertMatchingFieldMapping(IntegrationTableMapping.Name, UnrelatedLocalVendor.FieldNo(City), SourceCustomer.FieldNo(City), 1);

        // [WHEN] Match-based coupling runs
        RunMatchBasedCoupling(IntegrationTableMapping);

        // [THEN] The source customer is not coupled, no failure is logged, and a synchronization is scheduled to create it
        VerifyNotCoupled(SourceCustomer.SystemId);
        VerifyCouplingJobCounters(IntegrationTableMapping, 0, 0);
        FilterCreateNewMappings(IntegrationTableMapping, CreateNewIntegrationTableMapping);
        Assert.RecordCount(CreateNewIntegrationTableMapping, 1);
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure ManualSynchRejectsChangedSystemIntegrationTable()
    var
        IntegrationTableMapping: Record "Integration Table Mapping";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Single-record synchronization rejects an integration system table before looking up the source.
        Initialize();

        // [GIVEN] The integration table in existing mapping "M" is changed without running setup validation.
        GetCustomerMapping(IntegrationTableMapping);
        IntegrationTableMapping."Integration Table ID" := Database::"Table Metadata";
        IntegrationTableMapping.Modify();

        // [WHEN] A single-record synchronization is requested for "M".
        asserterror LibraryMasterDataMgt.SynchRecord(IntegrationTableMapping, CreateGuid());

        // [THEN] Synchronization rejects the system table even when the source record does not exist.
        Assert.ExpectedError('System tables cannot be synchronized.');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure MatchBasedCouplingLogsErrorWhenNoMatchAndCreateNewIsNotSelected()
    var
        IntegrationTableMapping: Record "Integration Table Mapping";
        IntegrationSynchJobErrors: Record "Integration Synch. Job Errors";
        SourceRecord: Record "MDM Test Table B";
    begin
        // [FEATURE] [Match-Based Coupling]
        // [SCENARIO] When no local record matches and Create New in Case of No Match is not selected, a failure is logged.
        Initialize();
        LibraryMasterDataMgt.SetSourceCompanyToCurrent();

        // [GIVEN] A source record with no matching local record, and Create New in Case of No Match is not selected
        CreateMatchingSourceRecord(SourceRecord);
        CreateMatchBasedCouplingMapping(IntegrationTableMapping, SourceRecord, '', false);

        // [WHEN] Match-based coupling runs
        RunMatchBasedCoupling(IntegrationTableMapping);

        // [THEN] The source record is not coupled, no record creation is scheduled, and a failure is logged
        VerifyNotCoupled(SourceRecord.SystemId);
        VerifyCreateNewNotScheduled(IntegrationTableMapping);
        VerifyCouplingJobCounters(IntegrationTableMapping, 0, 1);
        FindCouplingJobErrors(IntegrationTableMapping, IntegrationSynchJobErrors);
        Assert.RecordCount(IntegrationSynchJobErrors, 1);
        IntegrationSynchJobErrors.FindFirst();
        Assert.ExpectedMessage('no unique uncoupled matching entity was found', IntegrationSynchJobErrors.Message);
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure MatchBasedCouplingIgnoresCaseOnTextFields()
    var
        IntegrationTableMapping: Record "Integration Table Mapping";
        SourceCustomer: Record Customer;
        LocalVendor: Record Vendor;
        MatchName: Text;
    begin
        // [FEATURE] [Match-Based Coupling]
        // [SCENARIO] Text matching criteria are case-insensitive unless Case-Sensitive Matching is selected.
        Initialize();
        LibraryMasterDataMgt.SetSourceCompanyToCurrent();

        // [GIVEN] A source customer and a local vendor whose names differ only in casing, matched by name
        MatchName := GetUniqueMatchName();
        CreateCustomerWithName(SourceCustomer, UpperCase(MatchName));
        CreateVendorWithName(LocalVendor, LowerCase(MatchName));
        CreateNameMatchBasedCouplingMapping(IntegrationTableMapping, SourceCustomer);

        // [WHEN] Match-based coupling runs
        RunMatchBasedCoupling(IntegrationTableMapping);

        // [THEN] The records are coupled
        VerifyCoupled(SourceCustomer.SystemId, LocalVendor.SystemId);
        VerifyCouplingJobCounters(IntegrationTableMapping, 1, 0);
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure MatchBasedCouplingMatchesWildcardCharactersInTextLiterally()
    var
        IntegrationTableMapping: Record "Integration Table Mapping";
        SourceCustomer: Record Customer;
        LocalVendor: Record Vendor;
        MatchName: Text;
    begin
        // [FEATURE] [Match-Based Coupling]
        // [SCENARIO] Wildcard characters in a text matching value are matched literally and do not broaden the match.
        Initialize();
        LibraryMasterDataMgt.SetSourceCompanyToCurrent();

        // [GIVEN] A source customer whose name ends with wildcard characters, and a local vendor whose name the wildcards would match
        MatchName := GetUniqueMatchName();
        CreateCustomerWithName(SourceCustomer, MatchName + '?*');
        CreateVendorWithName(LocalVendor, MatchName + ' LTD');
        CreateNameMatchBasedCouplingMapping(IntegrationTableMapping, SourceCustomer);

        // [WHEN] Match-based coupling runs
        RunMatchBasedCoupling(IntegrationTableMapping);

        // [THEN] The vendor is not coupled, because its name is not the same as the customer's name
        VerifyNotCoupled(SourceCustomer.SystemId);
        VerifyCouplingJobCounters(IntegrationTableMapping, 0, 1);
    end;

    [Test]
    [HandlerFunctions('SynchronizationEnabledMessageHandler')]
    procedure MatchBasedCouplingCouplesExactTextMatchContainingWildcardCharacters()
    var
        IntegrationTableMapping: Record "Integration Table Mapping";
        SourceCustomer: Record Customer;
        ExactLocalVendor: Record Vendor;
        WildcardLocalVendor: Record Vendor;
        MatchName: Text;
    begin
        // [FEATURE] [Match-Based Coupling]
        // [SCENARIO] A text matching value with wildcard characters is coupled to the record with the same value (ignoring case),
        //            even when the wildcards would also match other records.
        Initialize();
        LibraryMasterDataMgt.SetSourceCompanyToCurrent();

        // [GIVEN] A source customer whose name contains wildcard characters
        MatchName := GetUniqueMatchName();
        CreateCustomerWithName(SourceCustomer, UpperCase(MatchName) + '?*');
        // [GIVEN] A local vendor with the same name in a different casing, and one that only the wildcards would match
        CreateVendorWithName(ExactLocalVendor, LowerCase(MatchName) + '?*');
        CreateVendorWithName(WildcardLocalVendor, MatchName + 'X LTD');
        CreateNameMatchBasedCouplingMapping(IntegrationTableMapping, SourceCustomer);

        // [WHEN] Match-based coupling runs
        RunMatchBasedCoupling(IntegrationTableMapping);

        // [THEN] The source customer is coupled to the vendor with the same name
        VerifyCoupled(SourceCustomer.SystemId, ExactLocalVendor.SystemId);
        VerifyCouplingJobCounters(IntegrationTableMapping, 1, 0);
    end;

    local procedure CreateMatchingSourceRecord(var SourceRecord: Record "MDM Test Table B")
    begin
        SourceRecord.Init();
        SourceRecord."Primary Key" := LibraryUtility.GenerateGUID();
        SourceRecord.Insert();
    end;

    // the local record matches the source record through TableB Reference; a Test Date puts it outside the Local Table Filter
    local procedure CreateMatchingLocalRecord(var LocalRecord: Record "MDM Test Table A"; SourceRecord: Record "MDM Test Table B"; ExcludedByLocalTableFilter: Boolean)
    begin
        LocalRecord.Init();
        LocalRecord."Primary Key" := LibraryUtility.GenerateGUID();
        LocalRecord."TableB Reference" := SourceRecord."Primary Key";
        if ExcludedByLocalTableFilter then
            LocalRecord."Test Date" := WorkDate();
        LocalRecord.Insert();
    end;

    local procedure CreateMatchBasedCouplingMapping(var IntegrationTableMapping: Record "Integration Table Mapping"; SourceRecord: Record "MDM Test Table B"; LocalTableFilter: Text; CreateNewInCaseOfNoMatch: Boolean)
    var
        LocalRecord: Record "MDM Test Table A";
        SourceRecordFilter: Record "MDM Test Table B";
    begin
        // limit the coupling to the record under test, so that leftovers from other tests do not interfere
        SourceRecordFilter.SetRange("Primary Key", SourceRecord."Primary Key");
        InsertMatchBasedCouplingMapping(
            IntegrationTableMapping, Database::"MDM Test Table A", LocalRecord.FieldNo("TableB Reference"), Database::"MDM Test Table B", SourceRecord.FieldNo("Primary Key"),
            SourceRecordFilter.GetView(), LocalTableFilter, CreateNewInCaseOfNoMatch);
    end;

    // couples local vendors to source customers by name, to cover matching on text fields
    local procedure CreateNameMatchBasedCouplingMapping(var IntegrationTableMapping: Record "Integration Table Mapping"; SourceCustomer: Record Customer)
    var
        LocalVendor: Record Vendor;
        SourceCustomerFilter: Record Customer;
    begin
        SourceCustomerFilter.SetRange("No.", SourceCustomer."No.");
        InsertMatchBasedCouplingMapping(
            IntegrationTableMapping, Database::Vendor, LocalVendor.FieldNo(Name), Database::Customer, SourceCustomer.FieldNo(Name),
            SourceCustomerFilter.GetView(), '', false);
    end;

    local procedure InsertMatchBasedCouplingMapping(var IntegrationTableMapping: Record "Integration Table Mapping"; LocalTableId: Integer; LocalFieldNo: Integer; SourceTableId: Integer; SourceFieldNo: Integer; SourceTableFilter: Text; LocalTableFilter: Text; CreateNewInCaseOfNoMatch: Boolean)
    var
        SourceRecordRef: RecordRef;
    begin
        SourceRecordRef.Open(SourceTableId);
        IntegrationTableMapping.Init();
        IntegrationTableMapping.Name := CopyStr('MDMMATCH' + LibraryUtility.GenerateGUID(), 1, MaxStrLen(IntegrationTableMapping.Name));
        IntegrationTableMapping.Type := IntegrationTableMapping.Type::"Master Data Management";
        IntegrationTableMapping."Table ID" := LocalTableId;
        IntegrationTableMapping."Integration Table ID" := SourceTableId;
        IntegrationTableMapping."Integration Table UID Fld. No." := SourceRecordRef.SystemIdNo();
        IntegrationTableMapping."Int. Tbl. Modified On Fld. No." := SourceRecordRef.SystemModifiedAtNo();
        IntegrationTableMapping.Direction := IntegrationTableMapping.Direction::FromIntegrationTable;
        IntegrationTableMapping."Create New in Case of No Match" := CreateNewInCaseOfNoMatch;
        IntegrationTableMapping."Synch. After Bulk Coupling" := false;
        IntegrationTableMapping."Delete After Synchronization" := false;
        IntegrationTableMapping.SetIntegrationTableFilter(SourceTableFilter);
        IntegrationTableMapping.SetTableFilter(LocalTableFilter);
        IntegrationTableMapping.Insert();

        InsertMatchingFieldMapping(IntegrationTableMapping.Name, LocalFieldNo, SourceFieldNo, 0);
    end;

    local procedure InsertMatchingFieldMapping(IntegrationTableMappingName: Code[20]; LocalFieldNo: Integer; SourceFieldNo: Integer; MatchPriority: Integer)
    var
        IntegrationFieldMapping: Record "Integration Field Mapping";
    begin
        IntegrationFieldMapping.Init();
        IntegrationFieldMapping."Integration Table Mapping Name" := IntegrationTableMappingName;
        IntegrationFieldMapping."Field No." := LocalFieldNo;
        IntegrationFieldMapping."Integration Table Field No." := SourceFieldNo;
        IntegrationFieldMapping.Direction := IntegrationFieldMapping.Direction::FromIntegrationTable;
        IntegrationFieldMapping.Status := IntegrationFieldMapping.Status::Enabled;
        IntegrationFieldMapping."Use For Match-Based Coupling" := true;
        IntegrationFieldMapping."Match Priority" := MatchPriority;
        IntegrationFieldMapping.Insert(true);
    end;

    local procedure CreateCustomerWithName(var Customer: Record Customer; Name: Text)
    begin
        LibrarySales.CreateCustomer(Customer);
        Customer.Name := CopyStr(Name, 1, MaxStrLen(Customer.Name));
        Customer.Modify();
    end;

    local procedure CreateVendorWithName(var Vendor: Record Vendor; Name: Text)
    begin
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Name := CopyStr(Name, 1, MaxStrLen(Vendor.Name));
        Vendor.Modify();
    end;

    local procedure GetUniqueMatchName(): Text
    begin
        exit('MDM MATCH ' + DelChr(Format(CreateGuid()), '=', '{}-'));
    end;

    local procedure GetLocalTableFilter(): Text
    var
        LocalRecord: Record "MDM Test Table A";
    begin
        LocalRecord.SetRange("Test Date", 0D);
        exit(LocalRecord.GetView());
    end;

    local procedure RunMatchBasedCoupling(var IntegrationTableMapping: Record "Integration Table Mapping")
    var
        LibraryJobQueue: Codeunit "Library - Job Queue";
    begin
        // keep scheduled follow-up jobs from running in the background
        BindSubscription(LibraryJobQueue);
        Codeunit.Run(Codeunit::"Master Data Mgt. Table Couple", IntegrationTableMapping);
        UnbindSubscription(LibraryJobQueue);
    end;

    local procedure FindCouplingJob(var IntegrationTableMapping: Record "Integration Table Mapping"; var IntegrationSynchJob: Record "Integration Synch. Job")
    begin
        IntegrationSynchJob.SetRange("Integration Table Mapping Name", IntegrationTableMapping.Name);
        IntegrationSynchJob.SetRange(Type, IntegrationSynchJob.Type::Coupling);
        IntegrationSynchJob.FindLast();
    end;

    local procedure FindCouplingJobErrors(var IntegrationTableMapping: Record "Integration Table Mapping"; var IntegrationSynchJobErrors: Record "Integration Synch. Job Errors")
    var
        IntegrationSynchJob: Record "Integration Synch. Job";
    begin
        FindCouplingJob(IntegrationTableMapping, IntegrationSynchJob);
        IntegrationSynchJobErrors.SetRange("Integration Synch. Job ID", IntegrationSynchJob.ID);
    end;

    local procedure VerifyCouplingJobCounters(var IntegrationTableMapping: Record "Integration Table Mapping"; ExpectedCoupled: Integer; ExpectedFailed: Integer)
    var
        IntegrationSynchJob: Record "Integration Synch. Job";
    begin
        FindCouplingJob(IntegrationTableMapping, IntegrationSynchJob);
        Assert.AreEqual(ExpectedCoupled, IntegrationSynchJob.Coupled, 'Unexpected number of coupled records.');
        Assert.AreEqual(ExpectedFailed, IntegrationSynchJob.Failed, 'Unexpected number of failed records.');
    end;

    local procedure VerifyCoupled(SourceSystemId: Guid; LocalSystemId: Guid)
    var
        MasterDataMgtCoupling: Record "Master Data Mgt. Coupling";
    begin
        MasterDataMgtCoupling.SetRange("Integration System ID", SourceSystemId);
        Assert.RecordCount(MasterDataMgtCoupling, 1);
        MasterDataMgtCoupling.FindFirst();
        Assert.AreEqual(LocalSystemId, MasterDataMgtCoupling."Local System ID", 'The source record is coupled to the wrong local record.');
    end;

    local procedure VerifyNotCoupled(SourceSystemId: Guid)
    var
        MasterDataMgtCoupling: Record "Master Data Mgt. Coupling";
    begin
        MasterDataMgtCoupling.SetRange("Integration System ID", SourceSystemId);
        Assert.RecordIsEmpty(MasterDataMgtCoupling);
    end;

    local procedure VerifyCreateNewNotScheduled(var IntegrationTableMapping: Record "Integration Table Mapping")
    var
        CreateNewIntegrationTableMapping: Record "Integration Table Mapping";
    begin
        FilterCreateNewMappings(IntegrationTableMapping, CreateNewIntegrationTableMapping);
        Assert.RecordIsEmpty(CreateNewIntegrationTableMapping);
    end;

    local procedure FilterCreateNewMappings(var IntegrationTableMapping: Record "Integration Table Mapping"; var CreateNewIntegrationTableMapping: Record "Integration Table Mapping")
    begin
        // the create-new synchronization runs on a generated mapping whose parent is the coupled mapping
#pragma warning disable AA0210
        CreateNewIntegrationTableMapping.SetRange("Parent Name", IntegrationTableMapping.Name);
#pragma warning restore AA0210
    end;

    local procedure GetCustomerMapping(var IntegrationTableMapping: Record "Integration Table Mapping")
    begin
        IntegrationTableMapping.SetRange(Type, IntegrationTableMapping.Type::"Master Data Management");
        IntegrationTableMapping.SetRange("Table ID", Database::Customer);
        IntegrationTableMapping.SetRange("Integration Table ID", Database::Customer);
        IntegrationTableMapping.SetRange("Delete After Synchronization", false);
        IntegrationTableMapping.FindFirst();
    end;

    local procedure CreateCoupledCustomers(var SourceCustomer: Record Customer; var DestinationCustomer: Record Customer; var MasterDataMgtCoupling: Record "Master Data Mgt. Coupling")
    begin
        LibrarySales.CreateCustomer(SourceCustomer);
        LibrarySales.CreateCustomer(DestinationCustomer);
        MasterDataMgtCoupling.Init();
        MasterDataMgtCoupling."Integration System ID" := SourceCustomer.SystemId;
        MasterDataMgtCoupling."Local System ID" := DestinationCustomer.SystemId;
        MasterDataMgtCoupling."Table ID" := Database::Customer;
        MasterDataMgtCoupling."Last Synch. Modified On" := DestinationCustomer.SystemModifiedAt;
        MasterDataMgtCoupling.Insert();
    end;

    local procedure EnableSetup()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        MasterDataMgtSynchTests: Codeunit "Master Data Mgt. Synch. Tests";
    begin
        MasterDataManagementSetup.Init();
        MasterDataManagementSetup."Company Name" := CopyStr(LibraryRandom.RandText(30), 1, MaxStrLen(MasterDataManagementSetup."Company Name"));
        MasterDataManagementSetup.Validate("Is Enabled", true);
        BindSubscription(MasterDataMgtSynchTests);
        MasterDataManagementSetup.Insert(true);
        UnbindSubscription(MasterDataMgtSynchTests);
    end;

    local procedure Initialize()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        IntegrationTableMapping: Record "Integration Table Mapping";
        MasterDataMgtCoupling: Record "Master Data Mgt. Coupling";
        MasterDataMgtSubscriber: Record "Master Data Mgt. Subscriber";
        MasterDataMgtSynchTests: Codeunit "Master Data Mgt. Synch. Tests";
    begin
        OnBeforeInitialize(InitializeHandled);
        if InitializeHandled then
            exit;

        LibrarySetupStorage.Restore();

        BindSubscription(MasterDataMgtSynchTests);
        IntegrationTableMapping.SetRange(Type, IntegrationTableMapping.Type::"Master Data Management");
        if IntegrationTableMapping.FindSet() then
            repeat
                IntegrationTableMapping.Delete(true);
            until IntegrationTableMapping.Next() = 0;
        MasterDataMgtCoupling.DeleteAll();
        MasterDataManagementSetup.DeleteAll();
        MasterDataMgtSubscriber.DeleteAll();
        Commit();

        EnableSetup();
        UnbindSubscription(MasterDataMgtSynchTests);
        OnAfterInitialize(InitializeHandled);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Master Data Management", 'OnHandleOnAfterDeleteIntegrationTableMapping', '', false, false)]
    local procedure OnHandleOnAfterDeleteIntegrationTableMapping(var IntegrationTableMapping: Record "Integration Table Mapping"; RunTrigger: Boolean; var IsHandled: Boolean)
    begin
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Master Data Management", 'OnHandleRecreateJobQueueEntryFromIntegrationTableMapping', '', false, false)]
    local procedure OnHandleRecreateJobQueueEntryFromIntegrationTableMapping(var JobQueueEntry: Record "Job Queue Entry"; var IntegrationTableMapping: Record "Integration Table Mapping"; var IsHandled: Boolean)
    begin
        JobQueueEntry.SetRange("Object Type to Run", JobQueueEntry."Object Type to Run"::Codeunit);
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Integration Synch. Job Runner");
        JobQueueEntry.SetRange("Record ID to Process", IntegrationTableMapping.RecordId());
        if not JobQueueEntry.IsEmpty() then
            IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Master Data Management", 'OnSetIntegrationTableFilter', '', false, false)]
    local procedure HandleOnSetIntegrationTableFilter(IntegrationTableMapping: Record "Integration Table Mapping"; var RecRef: RecordRef; var IsHandled: Boolean)
    begin
        RecRef.Open(IntegrationTableMapping."Integration Table ID");
        IntegrationTableMapping.SetIntRecordRefFilter(RecRef);
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Master Data Management", 'OnUpdateChildContactsParentCompany', '', false, false)]
    local procedure HandleOnUpdateChildContactsParentCompany(var SourceRecordRef: RecordRef; var IsHandled: Boolean)
    begin
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Master Data Management", 'OnGetIntegrationRecordSystemId', '', false, false)]
    local procedure HandleOnGetIntegrationRecordSystemId(var SourceRecordRef: RecordRef; var IntegrationTableUid: Guid; var IsHandled: Boolean)
    var
        IntegrationTableUidFieldRef: FieldRef;
    begin
        IntegrationTableUidFieldRef := SourceRecordRef.Field(SourceRecordRef.SystemIdNo());
        IntegrationTableUid := IntegrationTableUidFieldRef.Value();
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Master Data Management", 'OnGetIntegrationSystemIdFromRecRef', '', false, false)]
    local procedure HandleOnGetIntegrationSystemIdFromRecRef(IntegrationRecordRef: RecordRef; var IntegrationRecordSystemId: Guid; var IsHandled: Boolean)
    var
        IntegrationSystemIDFieldRef: FieldRef;
    begin
        IntegrationSystemIDFieldRef := IntegrationRecordRef.Field(IntegrationRecordRef.SystemIdNo());
        IntegrationRecordSystemId := IntegrationSystemIDFieldRef.Value;
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Master Data Management", 'OnAddSubsidiarySubscriptionToMasterCompany', '', false, false)]
    local procedure HandleOnAddSubsidiarySubscriptionToMasterCompany(MasterCompanyName: Text[30]; SubsidiaryCompanyName: Text[30]; var IsHandled: Boolean)
    var
        MasterDataMgtSubscriber: Record "Master Data Mgt. Subscriber";
    begin
        MasterDataMgtSubscriber.Init();
        MasterDataMgtSubscriber."Company Name" := SubsidiaryCompanyName;
        if MasterDataMgtSubscriber.Insert() then;
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Master Data Management", 'OnRemoveSubsidiarySubscriptionFromMasterCompany', '', false, false)]
    local procedure HandleOnRemoveSubsidiarySubscriptionFromMasterCompany(MasterCompanyName: Text[30]; SubsidiaryCompanyName: Text[30]; var IsHandled: Boolean)
    var
        MasterDataMgtSubscriber: Record "Master Data Mgt. Subscriber";
    begin
        MasterDataMgtSubscriber.SetRange("Company Name", SubsidiaryCompanyName);
        MasterDataMgtSubscriber.DeleteAll();
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Master Data Management", 'OnGetIntegrationRecordRefBySystemId', '', false, false)]
    local procedure HandleOnGetIntegrationRecordRefBySystemId(IntegrationTableMapping: Record "Integration Table Mapping"; var SourceRecordRef: RecordRef; IntRecSystemId: Guid; var IsHandled: Boolean)
    begin
        if TryOpen(SourceRecordRef, IntegrationTableMapping."Table ID") then;
        SourceRecordRef.GetBySystemId(IntRecSystemId);
        IsHandled := true;
    end;

    [TryFunction]
    local procedure TryOpen(var RecRef: RecordRef; TableId: Integer)
    begin
        RecRef.open(TableId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Master Data Management", 'OnGetIntegrationRecordRef', '', false, false)]
    local procedure HandleOnGetIntegrationRecordRef(IntegrationTableMapping: Record "Integration Table Mapping"; var SourceRecordRef: RecordRef; var IsHandled: Boolean)
    begin
        IsHandled := true;
    end;

    [ConfirmHandler]
    internal procedure ConfirmHandlerYes(Question: Text; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [ConfirmHandler]
    internal procedure ConfirmHandlerNo(Question: Text; var Reply: Boolean)
    begin
        Reply := false;
    end;

    [MessageHandler]
    procedure SynchronizationEnabledMessageHandler(Message: Text)
    begin
        if StrPos(Message, 'is enabled') <> 0 then
            exit;
        if StrPos(Message, 'default setup') <> 0 then
            exit;
        Assert.Fail(StrSubstNo('Unexpected message: %1', Message));
    end;

    [SendNotificationHandler]
    procedure SynchronizationScheduledNotificationHandler(var Notification: Notification): Boolean
    begin
        exit(true);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeInitialize(var InitializeHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterInitialize(var InitializeHandled: Boolean)
    begin
    end;
}
