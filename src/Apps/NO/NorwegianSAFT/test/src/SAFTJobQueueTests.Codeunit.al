codeunit 148105 "SAF-T Job Queue Tests"
{
    EventSubscriberInstance = Manual;
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [SAF-T] [Job Queue]
    end;

    var
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibraryERM: Codeunit "Library - ERM";
        LibraryRandom: Codeunit "Library - Random";
        SAFTTestHelper: Codeunit "SAF-T Test Helper";
        Assert: Codeunit Assert;
        SAFTMappingType: Enum "SAF-T Mapping Type";
        IsInitialized: Boolean;
        SetStartDateTimeAsCurrentQst: Label 'The Earliest Start Date/Time field is not filled in. Do you want to proceed and start the export immediately?';
        RestartExportLineQst: Label 'One or more export lines are in progress or completed.\Do you want to restart the export for this line?';
        FieldValueIsNotSpecifiedErr: Label '%1 is not specified', Comment = '%1 = Field Caption';

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure BackgroundTasksCreatesAccordingToMaxNoOfJobsOfExportSetup()
    var
        SAFTExportHeader: Record "SAF-T Export Header";
        SAFTExportLine: Record "SAF-T Export Line";
        SAFTMappingRange: Record "SAF-T Mapping Range";
        SAFTJobQueueTests: Codeunit "SAF-T Job Queue Tests";
        CurrDate: Date;
        NullGuid: Guid;
        MaxNoOfJobs: Integer;
    begin
        // [SCENARIO 309923] The background tasks creates according to "Max No. Of Jobs" and "Split Month" when run SAF-T Export with "Parallel Processing" option enabled

        Initialize();
        BindSubscription(SAFTJobQueueTests);

        // [GIVEN] SAF-T Mapping Range in year 2022 fully setup
        SetupSAFT(SAFTMappingRange, SAFTMappingType::"Four Digit Standard Account");
        MaxNoOfJobs := LibraryRandom.RandIntInRange(3, 5);
        MatchGLAccountsFourDigit(SAFTMappingRange.Code);

        // [GIVEN] SAF-T Export with "Parallel Processing" and "Split Month" option enabled and "Max. No Of Jobs" = 8
        CreateSAFTExportHeader(SAFTExportHeader, SAFTMappingRange.Code, MaxNoOfJobs);

        // [GIVEN] Posted G/L Entries in each month of year 2022, in total 12 months
        CurrDate := SAFTExportHeader."Starting Date";
        while CurrDate <= SAFTExportHeader."Ending Date" do begin
            SAFTTestHelper.PostRandomAmountForNumberOfMasterDataRecords(CurrDate, 1);
            CurrDate := CalcDate('<1M>', CurrDate);
        end;

        // [WHEN] Run SAF-T Export
        LibraryVariableStorage.Enqueue(SetStartDateTimeAsCurrentQst);
        SAFTTestHelper.RunSAFTExport(SAFTExportHeader);

        // [THEN] 8 background tasks were started at the same moment
        SAFTExportLine.SetRange(ID, SAFTExportHeader.ID);
        SAFTExportLine.SetFilter("Task ID", '<>%1', NullGuid);
        Assert.RecordCount(SAFTExportLine, MaxNoOfJobs);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler,CurrencyErrorLogPageHandler')]
    procedure RestartShowsErrorWhenCurrencyISOCodeWasCleared()
    var
        SAFTExportHeader: Record "SAF-T Export Header";
        SAFTExportLine: Record "SAF-T Export Line";
        SAFTMappingRange: Record "SAF-T Mapping Range";
        Currency: Record Currency;
        SAFTJobQueueTests: Codeunit "SAF-T Job Queue Tests";
        SAFTExportMgt: Codeunit "SAF-T Export Mgt.";
        OriginalTaskID: Guid;
    begin
        // [SCENARIO] Restart shows currency validation errors before scheduling and succeeds after the ISO code is restored.
        Initialize();
        BindSubscription(SAFTJobQueueTests);
        SetupSAFT(SAFTMappingRange, SAFTMappingType::"Four Digit Standard Account");
        MatchGLAccountsFourDigit(SAFTMappingRange.Code);
        LibraryERM.CreateCurrency(Currency);
        Currency.Validate("ISO Code", 'EUR');
        Currency.Modify(true);
        CreateSAFTExportHeader(SAFTExportHeader, SAFTMappingRange.Code, 1);
        SAFTExportHeader."Earliest Start Date/Time" := CurrentDateTime();
        SAFTExportHeader.Modify();
        SAFTTestHelper.RunSAFTExport(SAFTExportHeader);

        SAFTExportLine.SetRange(ID, SAFTExportHeader.ID);
#pragma warning disable AA0210
        SAFTExportLine.SetRange("Master Data", true);
#pragma warning restore AA0210
        SAFTExportLine.FindFirst();
        SAFTExportLine.TestField("Task ID");
        OriginalTaskID := SAFTExportLine."Task ID";
        SAFTExportLine.Validate(Status, SAFTExportLine.Status::Failed);
        SAFTExportLine.Modify(true);
        Currency.Validate("ISO Code", '');
        Currency.Modify(true);

        LibraryVariableStorage.Enqueue(RestartExportLineQst);
        LibraryVariableStorage.Enqueue(StrSubstNo(FieldValueIsNotSpecifiedErr, Currency.FieldCaption("ISO Code")));
        SAFTExportMgt.RestartTaskOnExportLine(SAFTExportLine);

        SAFTExportLine.Find();
        SAFTExportLine.TestField(Status, SAFTExportLine.Status::Failed);
        SAFTExportLine.TestField("Task ID", OriginalTaskID);
        LibraryVariableStorage.AssertEmpty();

        Currency.Validate("ISO Code", 'EUR');
        Currency.Modify(true);
        LibraryVariableStorage.Enqueue(RestartExportLineQst);
        SAFTExportMgt.RestartTaskOnExportLine(SAFTExportLine);

#pragma warning disable AA0210
        SAFTExportLine.SetRange(Status);
#pragma warning restore AA0210
        SAFTExportLine.Find();
        SAFTExportLine.TestField(Status, SAFTExportLine.Status::"In Progress");
        Assert.AreNotEqual(OriginalTaskID, SAFTExportLine."Task ID", 'Restart must schedule a new task after the ISO code is restored.');
        LibraryVariableStorage.AssertEmpty();
    end;

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(CODEUNIT::"SAF-T Job Queue Tests");
        if IsInitialized then
            exit;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(CODEUNIT::"SAF-T Job Queue Tests");

        IsInitialized := true;
        LibraryTestInitialize.OnAfterTestSuiteInitialize(CODEUNIT::"SAF-T Job Queue Tests");
    end;

    local procedure SetupSAFT(var SAFTMappingRange: Record "SAF-T Mapping Range"; MappingType: Enum "SAF-T Mapping Type"): Code[20]
    var
        SAFTMappingHelper: Codeunit "SAF-T Mapping Helper";
    begin
        SAFTTestHelper.SetupMasterData(LibraryRandom.RandInt(5));
        SAFTMappingHelper.MapRestSourceCodesToAssortedJournals();
        SAFTTestHelper.InsertSAFTMappingRangeFullySetup(
            SAFTMappingRange, MappingType,
            CalcDate('<-CY>', WorkDate()), CalcDate('<CY>', WorkDate()));
        exit(SAFTMappingRange.Code);
    end;

    local procedure MatchGLAccountsFourDigit(MappingRangeCode: Code[20])
    var
        SAFTMapping: Record "SAF-T Mapping";
        SAFTGLAccountMapping: Record "SAF-T G/L Account Mapping";
    begin
        SAFTGLAccountMapping.SetRange("Mapping Range Code", MappingRangeCode);
        SAFTGLAccountMapping.FindSet();
        SAFTMapping.FindSet();
        repeat
            SAFTGLAccountMapping.Validate("Category No.", SAFTMapping."Category No.");
            SAFTGLAccountMapping.Validate("No.", SAFTMapping."No.");
            SAFTGLAccountMapping.Modify(true);
            SAFTMapping.Next();
        until SAFTGLAccountMapping.Next() = 0;
    end;

    local procedure CreateSAFTExportHeader(var SAFTExportHeader: Record "SAF-T Export Header"; MappingRangeCode: Code[20]; MaxNoOfJobs: Integer)
    begin
        SAFTTestHelper.CreateSAFTExportHeader(SAFTExportHeader, MappingRangeCode);
        SAFTExportHeader."Parallel Processing" := true;
        SAFTExportHeader."Max No. Of Jobs" := MaxNoOfJobs;
        SAFTExportHeader."Parallel Processing" := true;
        SAFTExportHeader.Modify();
    end;

    [ConfirmHandler]
    procedure ConfirmYesHandler(Question: Text; var Reply: Boolean)
    begin
        Assert.ExpectedMessage(LibraryVariableStorage.DequeueText(), Question);
        Reply := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"SAF-T Export Mgt.", 'OnBeforeScheduleTask', '', false, false)]
    local procedure OnBeforeScheduleTask(var DoNotScheduleTask: Boolean; var TaskID: Guid)
    begin
        DoNotScheduleTask := true;
        TaskID := CreateGuid();
    end;

    [PageHandler]
    procedure CurrencyErrorLogPageHandler(var ErrorMessages: TestPage "Error Messages")
    begin
        ErrorMessages.Description.AssertEquals(LibraryVariableStorage.DequeueText());
        Assert.IsFalse(ErrorMessages.Next(), 'Only the missing currency ISO code error is expected.');
    end;

}
