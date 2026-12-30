codeunit 135005 "ERM Financial Report Schedules"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        GLSetup: Record "General Ledger Setup";
        Assert: Codeunit Assert;
        ConnectorMock: Codeunit "Connector Mock";
        LibraryDimension: Codeunit "Library - Dimension";
        LibraryERM: Codeunit "Library - ERM";
        LibraryReportDataset: Codeunit "Library - Report Dataset";
        LibraryReportValidation: Codeunit "Library - Report Validation";
        LibraryRandom: Codeunit "Library - Random";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryJournals: Codeunit "Library - Journals";
        FileMgt: Codeunit "File Management";
        IsInitialized: Boolean;
        ExcelContentTypeTxt: Label 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', Locked = true;
        PDFContentTypeTxt: Label 'application/pdf', Locked = true;
        AllAmountsAreInTxt: Label 'All amounts are in %1.', Locked = true;
        UseAmtsInAddCurrErr: Label 'The request page must use the additional reporting currency setting of the financial report.';

    trigger OnRun()
    begin
        // [FEATURE] [ERM]
        IsInitialized := false;
    end;

    [Test]
    procedure StartEndDateFilterFormula()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Record "Acc. Schedule Name";
        FinancialReport: Record "Financial Report";
        AccSchedOverview: TestPage "Acc. Schedule Overview";
    begin
        // [SCENARIO] Setting the start and end date filter formulas will dynamically set the date filter on the financial report
        Initialize();
        LibraryERM.CreateAccScheduleName(AccScheduleName);

        // [GIVEN] A financial report with a start and end date filter formula
        FinancialReport.Get(AccScheduleName.Name);
        Evaluate(FinancialReport.StartDateFilterFormula, '-CY');
        Evaluate(FinancialReport.EndDateFilterFormula, 'CY');
        FinancialReport.Modify();

        // [WHEN] The financial report is opened
        AccSchedOverview.Trap();
        OpenAccountScheduleOverviewPage(AccScheduleName.Name);

        // [THEN] The date filter is set based on the formulas
        AccScheduleLine.SetFilter("Date Filter", AccSchedOverview.DateFilter.Value());
        Assert.AreEqual(CalcDate('<-CY>', WorkDate()), AccScheduleLine.GetRangeMin("Date Filter"), 'The date filter starting range is not correct');
        Assert.AreEqual(CalcDate('<CY>', WorkDate()), AccScheduleLine.GetRangeMax("Date Filter"), 'The date filter ending range is not correct');
    end;

    [Test]
    procedure DateFilterPeriodFormula()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Record "Acc. Schedule Name";
        FinancialReport: Record "Financial Report";
        AccSchedOverview: TestPage "Acc. Schedule Overview";
    begin
        // [SCENARIO] Setting the date filter period formula will dynamically set the date filter on the financial report
        Initialize();
        LibraryERM.CreateAccScheduleName(AccScheduleName);

        // [GIVEN] A financial report with a date filter period formula
        FinancialReport.Get(AccScheduleName.Name);
        FinancialReport.DateFilterPeriodFormula := 'FY[1..LP]'; // Current fiscal year first period to last period
        FinancialReport.DateFilterPeriodFormulaLID := 1033; // en-US
        FinancialReport.Modify();

        // [WHEN] The financial report is opened
        AccSchedOverview.Trap();
        OpenAccountScheduleOverviewPage(AccScheduleName.Name);

        // [THEN] The date filter is set based on the formula
        AccScheduleLine.SetFilter("Date Filter", AccSchedOverview.DateFilter.Value());
        Assert.AreEqual(CalcDate('<-CY>', WorkDate()), AccScheduleLine.GetRangeMin("Date Filter"), 'The date filter starting range is not correct');
        Assert.AreEqual(CalcDate('<CY>', WorkDate()), AccScheduleLine.GetRangeMax("Date Filter"), 'The date filter ending range is not correct');
    end;

    [Test]
    procedure StartEndDateFilterFormulaOverride()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Record "Acc. Schedule Name";
        FinancialReport: Record "Financial Report";
        AccSchedOverview: TestPage "Acc. Schedule Overview";
    begin
        // [SCENARIO] Setting the start and end date filter formulas on the page will clear the period formula
        Initialize();
        LibraryERM.CreateAccScheduleName(AccScheduleName);

        // [GIVEN] A financial report with a period formula
        FinancialReport.Get(AccScheduleName.Name);
        FinancialReport.DateFilterPeriodFormula := 'FY[1..LP]';
        FinancialReport.DateFilterPeriodFormulaLID := 1033;
        FinancialReport.Modify();

        // [WHEN] The start and end date filter formulas are set on the page
        AccSchedOverview.Trap();
        OpenAccountScheduleOverviewPage(AccScheduleName.Name);
        AccSchedOverview.StartDateFilterFormula.SetValue('CM+1D');
        AccSchedOverview.EndDateFilterFormula.SetValue('CM+1M');

        // [THEN] The date filter is updated based on the new formulas, and the period formula is cleared
        AccScheduleLine.SetFilter("Date Filter", AccSchedOverview.DateFilter.Value());
        Assert.AreEqual(CalcDate('<CM+1D>', WorkDate()), AccScheduleLine.GetRangeMin("Date Filter"), 'The date filter starting range is not correct');
        Assert.AreEqual(CalcDate('<CM+1M>', WorkDate()), AccScheduleLine.GetRangeMax("Date Filter"), 'The date filter ending range is not correct');
        AccSchedOverview.Close();
        FinancialReport.Find();
        Assert.AreEqual('', FinancialReport.DateFilterPeriodFormula, 'The date filter period formula should be empty');
        Assert.AreEqual(0, FinancialReport.DateFilterPeriodFormulaLID, 'The date filter period formula language ID should be 0');
    end;

    [Test]
    procedure DateFilterPeriodFormulaOverride()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Record "Acc. Schedule Name";
        FinancialReport: Record "Financial Report";
        AccSchedOverview: TestPage "Acc. Schedule Overview";
        LastLangId: Integer;
    begin
        // [SCENARIO] Setting the period formula on the page will clear the start and end date filter formulas
        Initialize();
        LibraryERM.CreateAccScheduleName(AccScheduleName);

        // [GIVEN] A financial report with start and end date filter formulas
        FinancialReport.Get(AccScheduleName.Name);
        Evaluate(FinancialReport.StartDateFilterFormula, '-CY');
        Evaluate(FinancialReport.EndDateFilterFormula, 'CY');
        FinancialReport.Modify();

        // [WHEN] The period formula is set on the page
        AccSchedOverview.Trap();
        OpenAccountScheduleOverviewPage(AccScheduleName.Name);
        LastLangId := GlobalLanguage();
        GlobalLanguage(1033);
        AccSchedOverview.DateFilterPeriodFormula.SetValue('1P');
        GlobalLanguage(LastLangId);

        // [THEN] The date filter is updated based on the new formula, and the start and end date filter formulas are cleared
        AccScheduleLine.SetFilter("Date Filter", AccSchedOverview.DateFilter.Value());
        Assert.AreEqual(CalcDate('<CM+1D>', WorkDate()), AccScheduleLine.GetRangeMin("Date Filter"), 'The date filter starting range is not correct');
        Assert.AreEqual(CalcDate('<1M+CM>', WorkDate()), AccScheduleLine.GetRangeMax("Date Filter"), 'The date filter ending range is not correct');
        AccSchedOverview.Close();
        FinancialReport.Find();
        Assert.AreEqual('', Format(FinancialReport.StartDateFilterFormula), 'The start date filter formula should be empty');
        Assert.AreEqual('', Format(FinancialReport.EndDateFilterFormula), 'The end date filter formula should be empty');
    end;

    [Test]
    procedure ExportScheduleToEmailAndInbox()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        TempEmailAccount: Record "Email Account";
        FinancialReportSchedule: Record "Financial Report Schedule";
        FinancialReportExportLog: Record "Financial Report Export Log";
        ReportInbox: Record "Report Inbox";
        User: Record User;
        EmailMessage: Codeunit "Email Message";
        EmailScenario: Codeunit "Email Scenario";
        FinancialReportExportJob: Codeunit "Financial Report Export Job";
        NewUserId: Code[50];
        UserEmail: Text[100];
        Recipients: List of [Text];
        AttachmentTypes: List of [Text];
    begin
        // [SCENARIO] Exporting a financial report schedule will send an email and create inbox entries
        Initialize();
        ClearSchedules();
        ClearScheduleJobQueueEntry();

        ConnectorMock.Initialize();
        ConnectorMock.AddAccount(TempEmailAccount, Enum::"Email Connector"::"Test Email Connector");
        EmailScenario.SetEmailAccount(Enum::"Email Scenario"::"Financial Report", TempEmailAccount);

        NewUserId := LibraryUtility.GenerateRandomCode(User.FieldNo("User Name"), Database::User);
        UserEmail := 'user@cronus.com';
        CreateUserSetupWithEmail(NewUserId, UserEmail);

        // [GIVEN] A financial report
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithAmount(AccScheduleName.Name);

        // [GIVEN] A financial report schedule with a recipient
        FinancialReportSchedule := CreateSchedule(AccScheduleName.Name, true, true, true);
        FinancialReportSchedule."Email Subject" := 'Custom subject test!';
        FinancialReportSchedule.Modify();
        CreateUserRecipient(NewUserId, AccScheduleName.Name, FinancialReportSchedule.Code);

        Commit();

        // [WHEN] The financial report schedule export job is run
        FinancialReportExportJob.Run();

        // [THEN] An export log entry is created
        FinancialReportExportLog.SetRange("Financial Report Schedule Code", FinancialReportSchedule.Code);
        Assert.IsTrue(FinancialReportExportLog.FindFirst(), 'The financial report export log entry was not created');

        // [THEN] An email containing both attachments is sent to the recipient
        EmailMessage.Get(ConnectorMock.GetEmailMessageID());
        EmailMessage.GetRecipients(Enum::"Email Recipient Type"::"To", Recipients);
        Assert.AreEqual(1, Recipients.Count(), 'There should be 1 recipient');
        Assert.AreEqual(UserEmail, Recipients.Get(1), 'Recipient email does not match');
        Assert.AreEqual(FinancialReportSchedule."Email Subject", EmailMessage.GetSubject(), 'The custom email subject does not match');

        AttachmentTypes.Add(ExcelContentTypeTxt);
        AttachmentTypes.Add(PDFContentTypeTxt);

        Assert.IsTrue(EmailMessage.Attachments_First(), 'There should be the first attachment');
        AttachmentTypes.Remove(EmailMessage.Attachments_GetContentType());
        Assert.AreEqual(1, EmailMessage.Attachments_Next(), 'There should be the second and last attachment');
        AttachmentTypes.Remove(EmailMessage.Attachments_GetContentType());
        Assert.AreEqual(0, AttachmentTypes.Count(), 'Not all attachment types were found');

        // [THEN] An inbox entry is created for the PDF and Excel reports
        ReportInbox.SetRange("User ID", NewUserId);
        ReportInbox.SetRange("Report ID", Report::"Account Schedule");
        Assert.IsTrue(ReportInbox.FindFirst(), 'The PDF report inbox entry was not created');
        ReportInbox.SetRange("Report ID", Report::"Export Acc. Sched. to Excel");
        Assert.IsFalse(ReportInbox.IsEmpty(), 'The Excel report inbox entry was not created');
    end;

    [Test]
    procedure ExportScheduleToEmailUsesDefaultSubjectWhenBlank()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        TempEmailAccount: Record "Email Account";
        FinancialReportSchedule: Record "Financial Report Schedule";
        FinancialReport: Record "Financial Report";
        User: Record User;
        EmailMessage: Codeunit "Email Message";
        EmailScenario: Codeunit "Email Scenario";
        FinancialReportExportJob: Codeunit "Financial Report Export Job";
        NewUserId: Code[50];
        UserEmail: Text[100];
        ExpectedSubject: Text;
    begin
        // [SCENARIO] When the schedule has no custom Email Subject, the export email falls back to the default subject.
        Initialize();
        ClearSchedules();
        ClearScheduleJobQueueEntry();

        ConnectorMock.Initialize();
        ConnectorMock.AddAccount(TempEmailAccount, Enum::"Email Connector"::"Test Email Connector");
        EmailScenario.SetEmailAccount(Enum::"Email Scenario"::"Financial Report", TempEmailAccount);

        NewUserId := LibraryUtility.GenerateRandomCode(User.FieldNo("User Name"), Database::User);
        UserEmail := 'user@cronus.com';
        CreateUserSetupWithEmail(NewUserId, UserEmail);

        // [GIVEN] A financial report with an amount line
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithAmount(AccScheduleName.Name);

        // [GIVEN] A financial report schedule with a recipient and no custom email subject
        FinancialReportSchedule := CreateSchedule(AccScheduleName.Name, true, true, true);
        CreateUserRecipient(NewUserId, AccScheduleName.Name, FinancialReportSchedule.Code);

        Commit();

        // [WHEN] The financial report schedule export job is run
        FinancialReportExportJob.Run();

        // [THEN] The email uses the default subject built from the report and schedule descriptions, not a custom one
        FinancialReport.Get(FinancialReportSchedule."Financial Report Name");
        ExpectedSubject := 'Financial Report: ' +
            (FinancialReport.Description = '' ? Format(FinancialReport.Name) : FinancialReport.Description) + ' - ' +
            (FinancialReportSchedule.Description = '' ? Format(FinancialReportSchedule.Code) : FinancialReportSchedule.Description);
        EmailMessage.Get(ConnectorMock.GetEmailMessageID());
        Assert.AreEqual(ExpectedSubject, EmailMessage.GetSubject(), 'The default email subject should be used when Email Subject is blank.');
    end;

    [Test]
    [HandlerFunctions('AccountScheduleRequestPageHandler')]
    procedure StoreScheduleFilter()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Record "Acc. Schedule Name";
        DimensionValue: Record "Dimension Value";
        FinancialReportSchedule: Record "Financial Report Schedule";
    begin
        // [SCENARIO] Editing filters on the financial report schedule page will store the filters
        Initialize();
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        GLSetup.Get();
        LibraryDimension.CreateDimensionValue(DimensionValue, GLSetup."Global Dimension 1 Code");

        // [GIVEN] A financial report schedule
        FinancialReportSchedule := CreateSchedule(AccScheduleName.Name, false, false, false);

        // [WHEN] The alternating shading and dimension 1 filter are set on the request page
        LibraryVariableStorage.Enqueue(DimensionValue.Code);
        EditScheduleFilters(FinancialReportSchedule);

        // [THEN] The filters are stored on the schedule
        AccScheduleLine.SetView(FinancialReportSchedule.GetReportFilters());
        Assert.AreEqual(DimensionValue.Code, AccScheduleLine.GetFilter("Dimension 1 Filter"), 'The dimension 1 filter was not stored');
    end;

    [Test]
    procedure ExportDefaultFilteredPDFReport()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Record "Acc. Schedule Name";
        DimensionValue: Record "Dimension Value";
        FinancialReport: Record "Financial Report";
        FinancialReportSchedule: Record "Financial Report Schedule";
        EmailMessage: Codeunit "Email Message";
        FinancialReportExportJob: Codeunit "Financial Report Export Job";
        FinReportExportPDFHandler: Codeunit "Fin. Report Export Handler";
        UserNames: List of [Text[50]];
    begin
        // [SCENARIO] Exporting a financial report schedule will use the default filters if no filters are set on the schedule
        Initialize();
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithAmount(AccScheduleName.Name);
        GLSetup.Get();
        LibraryDimension.CreateDimensionValue(DimensionValue, GLSetup."Global Dimension 1 Code");
        FinancialReport.Get(AccScheduleName.Name);
        UserNames.Add(UserId());

        // [GIVEN] A financial report with a dimension 1 filter 
        FinancialReport.Dim1Filter := DimensionValue.Code;
        FinancialReport.Modify();

        // [GIVEN] A financial report schedule with no filters
        FinancialReportSchedule := CreateSchedule(AccScheduleName.Name, false, true, false);

        // [WHEN] The financial report schedule is exported
        BindSubscription(FinReportExportPDFHandler);
        FinancialReportExportJob.ExportPdf(FinancialReportSchedule, FinancialReport, '', CreateGuid(), UserNames, EmailMessage);
        UnbindSubscription(FinReportExportPDFHandler);

        // [THEN] The report is filtered based on the default filters
        LibraryReportDataSet.LoadFromInStream(FinReportExportPDFHandler.GetStream());
        AccScheduleLine.SetRange("Dimension 1 Filter", DimensionValue.Code);
        Assert.IsTrue(LibraryReportDataset.FindRow('AccSchedLineFilter', AccScheduleLine.GetFilters()) >= 0, 'The report was not filtered based on the schedule');
    end;

    [Test]
    [HandlerFunctions('AccountScheduleRequestPageHandler')]
    procedure ExportScheduleFilteredPDFReport()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Record "Acc. Schedule Name";
        DimensionValueA: Record "Dimension Value";
        DimensionValueB: Record "Dimension Value";
        FinancialReport: Record "Financial Report";
        FinancialReportSchedule: Record "Financial Report Schedule";
        EmailMessage: Codeunit "Email Message";
        FinancialReportExportJob: Codeunit "Financial Report Export Job";
        FinReportExportHandler: Codeunit "Fin. Report Export Handler";
        UserNames: List of [Text[50]];
    begin
        // [SCENARIO] Exporting a financial report schedule will filter the report based on the schedule, overriding the default filters
        Initialize();
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithAmount(AccScheduleName.Name);
        GLSetup.Get();
        LibraryDimension.CreateDimensionValue(DimensionValueA, GLSetup."Global Dimension 1 Code");
        LibraryDimension.CreateDimensionValue(DimensionValueB, GLSetup."Global Dimension 1 Code");
        FinancialReport.Get(AccScheduleName.Name);
        UserNames.Add(UserId());

        // [GIVEN] A financial report with a dimension 1 filter
        FinancialReport.Dim1Filter := DimensionValueA.Code;
        FinancialReport.Modify();

        // [GIVEN] A financial report schedule with a different dimension 1 filter
        FinancialReportSchedule := CreateSchedule(AccScheduleName.Name, false, true, false);
        LibraryVariableStorage.Enqueue(DimensionValueB.Code);
        EditScheduleFilters(FinancialReportSchedule);

        // [WHEN] The financial report schedule is exported
        BindSubscription(FinReportExportHandler);
        FinancialReportExportJob.ExportPdf(FinancialReportSchedule, FinancialReport, '', CreateGuid(), UserNames, EmailMessage);

        // [THEN] The report is filtered based on the schedule
        LibraryReportDataSet.LoadFromInStream(FinReportExportHandler.GetStream());
        AccScheduleLine.SetRange("Dimension 1 Filter", DimensionValueB.Code);
        Assert.IsTrue(LibraryReportDataset.FindRow('AccSchedLineFilter', AccScheduleLine.GetFilters()) >= 0, 'The report was not filtered based on the schedule');
    end;

    [Test]
    [HandlerFunctions('AccountScheduleRequestPageHandler')]
    procedure ExportScheduleFilteredExcelReport()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        DimensionValueA: Record "Dimension Value";
        DimensionValueB: Record "Dimension Value";
        FinancialReport: Record "Financial Report";
        FinancialReportSchedule: Record "Financial Report Schedule";
        EmailMessage: Codeunit "Email Message";
        FinancialReportExportJob: Codeunit "Financial Report Export Job";
        FinReportExportHandler: Codeunit "Fin. Report Export Handler";
        TempBlob: Codeunit "Temp Blob";
        UserNames: List of [Text[50]];
    begin

        Initialize();
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithAmount(AccScheduleName.Name);
        GLSetup.Get();
        LibraryDimension.CreateDimensionValue(DimensionValueA, GLSetup."Global Dimension 1 Code");
        LibraryDimension.CreateDimensionValue(DimensionValueB, GLSetup."Global Dimension 1 Code");
        FinancialReport.Get(AccScheduleName.Name);
        UserNames.Add(UserId());

        // [GIVEN] A financial report with a dimension 1 filter
        FinancialReport.Dim1Filter := DimensionValueA.Code;
        FinancialReport.Modify();

        // [GIVEN] A financial report schedule with a different dimension 1 filter
        FinancialReportSchedule := CreateSchedule(AccScheduleName.Name, true, false, false);
        LibraryVariableStorage.Enqueue(DimensionValueB.Code);
        EditScheduleFilters(FinancialReportSchedule);

        BindSubscription(FinReportExportHandler);
        FinancialReportExportJob.ExportExcel(FinancialReportSchedule, FinancialReport, '', CreateGuid(), UserNames, EmailMessage);

        FinReportExportHandler.GetBlob(TempBlob);
        LibraryReportValidation.SetFileName(AccScheduleName.Name);
        FileMgt.DeleteServerFile(LibraryReportValidation.GetFileName());
        FileMgt.BLOBExportToServerFile(TempBlob, LibraryReportValidation.GetFileName());
        LibraryReportValidation.VerifyCellValue(3, 2, DimensionValueB.Code);
    end;

    [Test]
    [HandlerFunctions('AccountScheduleRequestPageHandler')]
    procedure StorePackageScheduleFilter()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Record "Acc. Schedule Name";
        DimensionValue: Record "Dimension Value";
        FinReportPackageSchedule: Record "Fin. Report Package Schedule";
        FinReportPackageReport: Record "Fin. Report Package Report";
    begin
        // [SCENARIO] Filters on financial report package reports are saved correctly
        Initialize();

        // [GIVEN] A financial report package with a report
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        GLSetup.Get();
        LibraryDimension.CreateDimensionValue(DimensionValue, GLSetup."Global Dimension 1 Code");
        FinReportPackageSchedule := CreatePackageSchedule(false);
        FinReportPackageReport := CreatePackageReport(FinReportPackageSchedule."Package Code", AccScheduleName.Name);

        // [WHEN] The dimension 1 filter is set as a custom filter
        LibraryVariableStorage.Enqueue(DimensionValue.Code);
        EditPackageReportFilters(FinReportPackageReport);

        // [THEN] The filter is stored on the record
        AccScheduleLine.SetView(FinReportPackageReport.GetReportFilters());
        Assert.AreEqual(DimensionValue.Code, AccScheduleLine.GetFilter("Dimension 1 Filter"), 'The dimension 1 filter was not stored');
    end;

    [Test]
    procedure ExportPackageScheduleToEmailAndInbox()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        EmailAccount: Record "Email Account";
        FinReportPackageSchedule: Record "Fin. Report Package Schedule";
        FinRepPackageExportLog: Record "Fin. Rep. Package Export Log";
        ReportInbox: Record "Report Inbox";
        User: Record User;
        EmailMessage: Codeunit "Email Message";
        EmailScenario: Codeunit "Email Scenario";
        FinancialReportExportJob: Codeunit "Financial Report Export Job";
        NewUserId: Code[50];
        UserEmail: Text[100];
        Recipients: List of [Text];
    begin
        // [SCENARIO] Exporting a financial report package schedule will send an email and create inbox entries
        Initialize();
        ClearPackageSchedules();
        ClearScheduleJobQueueEntry();

        ConnectorMock.Initialize();
        ConnectorMock.AddAccount(EmailAccount, Enum::"Email Connector"::"Test Email Connector");
        EmailScenario.SetEmailAccount(Enum::"Email Scenario"::"Financial Report", EmailAccount);

        NewUserId := LibraryUtility.GenerateRandomCode(User.FieldNo("User Name"), Database::User);
        UserEmail := 'user@cronus.com';
        CreateUserSetupWithEmail(NewUserId, UserEmail);

        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithAmount(AccScheduleName.Name);

        // [GIVEN] A financial report package, with report, schedule, and recipient
        FinReportPackageSchedule := CreatePackageSchedule(true);
        CreatePackageReport(FinReportPackageSchedule."Package Code", AccScheduleName.Name);
        CreatePackageScheduleRecipient(NewUserId, FinReportPackageSchedule."Package Code", FinReportPackageSchedule."Schedule Code");
        Commit();

        // [WHEN] The financial report package schedule is exported
        FinancialReportExportJob.Run();

        // [THEN] An export log entry is created
        FinRepPackageExportLog.SetRange("Package Code", FinReportPackageSchedule."Package Code");
        FinRepPackageExportLog.SetRange("Schedule Code", FinReportPackageSchedule."Schedule Code");
        Assert.IsTrue(FinRepPackageExportLog.FindFirst(), 'The financial report package export log entry was not created');

        // [THEN] An email to the recipient is created 
        EmailMessage.Get(ConnectorMock.GetEmailMessageID());
        EmailMessage.GetRecipients(Enum::"Email Recipient Type"::"To", Recipients);
        Assert.AreEqual(1, Recipients.Count(), 'There should be 1 recipient');
        Assert.AreEqual(UserEmail, Recipients.Get(1), 'Recipient email does not match');

        // [THEN] The email contains the report as PDF
        Assert.IsTrue(EmailMessage.Attachments_First(), 'There should be one attachment');
        Assert.AreEqual(PDFContentTypeTxt, EmailMessage.Attachments_GetContentType(), 'The first attachment content type is not correct');

        // [THEN] An inbox entry contains that same report
        ReportInbox.SetRange("User ID", NewUserId);
        ReportInbox.SetRange("Report ID", Report::"Account Schedule");
        Assert.IsTrue(ReportInbox.FindFirst(), 'The report inbox entry was not created');
    end;

    [Test]
    procedure MultiReportPackage()
    var
        AccScheduleLine: array[3] of Record "Acc. Schedule Line";
        AccScheduleName: array[3] of Record "Acc. Schedule Name";
        FinancialReportPackage: Record "Financial Report Package";
        FinReportPackageReport: array[3] of Record "Fin. Report Package Report";
        FinRepPackageSchedule: Record "Fin. Report Package Schedule";
        GLAccount: Record "G/L Account";
        ERMFinRepPackageHandler: Codeunit "ERM Fin. Rep. Package Handler";
        FinancialReportPackages: TestPage "Financial Report Packages";
        PackageTempBlobs: Dictionary of [Integer, Codeunit "Temp Blob"];
        InStr: InStream;
        i: Integer;
    begin
        // [SCENARIO] When exporting a financial report package with multiple reports, the 2nd report and beyond are appended
        Initialize();
        FinRepPackageSchedule := CreatePackageSchedule(false);
        FinancialReportPackage.Get(FinRepPackageSchedule."Package Code");

        // [GIVEN] 3 financial reports, all included in one package
        for i := 1 to 3 do begin
            LibraryERM.CreateAccScheduleName(AccScheduleName[i]);
            AccScheduleLine[i] := CreateAccScheduleLineWithAmount(AccScheduleName[i].Name);
            FinReportPackageReport[i] := CreatePackageReport(FinRepPackageSchedule."Package Code", AccScheduleName[i].Name);
        end;

        // [WHEN] The package is printed
        BindSubscription(ERMFinRepPackageHandler);
        FinancialReportPackages.OpenEdit();
        FinancialReportPackages.GoToRecord(FinancialReportPackage);
        FinancialReportPackages.Print.Invoke();
        UnbindSubscription(ERMFinRepPackageHandler);

        // [THEN] Each report in the package contains the correct data based on each financial report
        GLAccount.SetAutoCalcFields(Balance);
        ERMFinRepPackageHandler.GetPackageTempBlobs(PackageTempBlobs);
        for i := 1 to 3 do begin
            GLAccount.Get(AccScheduleLine[i].Totaling);
            PackageTempBlobs.Get(FinReportPackageReport[i]."Line No.").CreateInStream(InStr);
            Clear(LibraryReportDataset);
            LibraryReportDataset.LoadFromInStream(InStr);
            LibraryReportDataset.AssertElementWithValueExists('ColumnValuesAsText', Format(GLAccount.Balance));
        end;
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PrintPackageUsesPackageCodeAsFileName()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        FinancialReportPackage: Record "Financial Report Package";
        FinRepPackageSchedule: Record "Fin. Report Package Schedule";
        FinReportExportHandler: Codeunit "Fin. Report Export Handler";
        FinancialReportPackages: TestPage "Financial Report Packages";
    begin
        // [SCENARIO] Printing a financial report package uses the package code as the PDF file name
        Initialize();

        // [GIVEN] A financial report package with a report
        FinRepPackageSchedule := CreatePackageSchedule(false);
        FinancialReportPackage.Get(FinRepPackageSchedule."Package Code");
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithAmount(AccScheduleName.Name);
        CreatePackageReport(FinRepPackageSchedule."Package Code", AccScheduleName.Name);
        Commit();

        // [WHEN] The package is printed
        BindSubscription(FinReportExportHandler);
        FinancialReportPackages.OpenEdit();
        FinancialReportPackages.GoToRecord(FinancialReportPackage);
        FinancialReportPackages.Print.Invoke();
        UnbindSubscription(FinReportExportHandler);

        // [THEN] The downloaded PDF file name is based on the package code
        Assert.AreEqual(
            FinancialReportPackage.Code + '.pdf',
            FinReportExportHandler.GetOutputFileName(),
            'The financial report package file name is not correct');
    end;

    [Test]
    [HandlerFunctions('AccountScheduleAddCurrencyRequestPageHandler')]
    procedure PrintFromOverviewUsesOverviewAddReportingCurrency()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccSchedOverview: TestPage "Acc. Schedule Overview";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653861] Print from the financial report overview uses the overview's additional reporting currency setting
        Initialize();

        // [GIVEN] An additional reporting currency and a financial report "F"
        LibraryERM.SetAddReportingCurrency(LibraryERM.CreateCurrencyWithRandomExchRates());
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        Commit();

        // [GIVEN] The overview of "F" shows amounts in the additional reporting currency
        AccSchedOverview.Trap();
        OpenAccountScheduleOverviewPage(AccScheduleName.Name);
        AccSchedOverview.UseAmtsInAddCurr.SetValue(true);
        Commit();

        // [WHEN] Print is invoked from the overview
        LibraryVariableStorage.Enqueue(true);
        AccSchedOverview.Print.Invoke();

        // [THEN] The request page of report "Account Schedule" shows amounts in the additional reporting currency
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('AccountScheduleAddCurrencyRequestPageHandler')]
    procedure PrintFromOverviewWithoutAddReportingCurrency()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccSchedOverview: TestPage "Acc. Schedule Overview";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653861] Print from the financial report overview keeps local currency when the overview does not use the additional reporting currency
        Initialize();

        // [GIVEN] An additional reporting currency and a financial report "F"
        LibraryERM.SetAddReportingCurrency(LibraryERM.CreateCurrencyWithRandomExchRates());
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        Commit();

        // [GIVEN] The overview of "F" shows amounts in local currency
        AccSchedOverview.Trap();
        OpenAccountScheduleOverviewPage(AccScheduleName.Name);
        AccSchedOverview.UseAmtsInAddCurr.SetValue(false);
        Commit();

        // [WHEN] Print is invoked from the overview
        LibraryVariableStorage.Enqueue(false);
        AccSchedOverview.Print.Invoke();

        // [THEN] The request page of report "Account Schedule" shows amounts in local currency
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('AccountScheduleAddCurrencyRequestPageHandler')]
    procedure PrintFinancialReportUsesDefinitionAddReportingCurrency()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        FinancialReport: Record "Financial Report";
        FinancialReportMgt: Codeunit "Financial Report Mgt.";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653861] Print of a financial report uses the additional reporting currency setting saved on the report definition
        Initialize();

        // [GIVEN] An additional reporting currency and a financial report "F" saved with "Show Amounts in Add. Reporting Currency"
        LibraryERM.SetAddReportingCurrency(LibraryERM.CreateCurrencyWithRandomExchRates());
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        FinancialReport.Get(AccScheduleName.Name);
        FinancialReport.UseAmountsInAddCurrency := true;
        FinancialReport.Modify();
        Commit();

        // [WHEN] "F" is printed
        LibraryVariableStorage.Enqueue(true);
        FinancialReportMgt.Print(FinancialReport);

        // [THEN] The request page of report "Account Schedule" shows amounts in the additional reporting currency
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure ExportDefaultFilteredPDFReportUsesAddReportingCurrency()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        FinancialReport: Record "Financial Report";
        FinancialReportSchedule: Record "Financial Report Schedule";
        EmailMessage: Codeunit "Email Message";
        FinancialReportExportJob: Codeunit "Financial Report Export Job";
        FinReportExportHandler: Codeunit "Fin. Report Export Handler";
        AdditionalCurrencyCode: Code[10];
        UserNames: List of [Text[50]];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653861] A scheduled PDF export without custom filters uses the additional reporting currency setting of the financial report
        Initialize();

        // [GIVEN] A financial report "F" with an amount line, saved with "Show Amounts in Add. Reporting Currency"
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithAmount(AccScheduleName.Name);
        FinancialReport.Get(AccScheduleName.Name);
        FinancialReport.UseAmountsInAddCurrency := true;
        FinancialReport.Modify();
        UserNames.Add(CopyStr(UserId(), 1, 50));

        // [GIVEN] An additional reporting currency "C"
        AdditionalCurrencyCode := LibraryERM.CreateCurrencyWithRandomExchRates();
        LibraryERM.SetAddReportingCurrency(AdditionalCurrencyCode);

        // [GIVEN] A PDF schedule for "F" with no custom filters
        FinancialReportSchedule := CreateSchedule(AccScheduleName.Name, false, true, false);

        // [WHEN] The schedule is exported to PDF
        BindSubscription(FinReportExportHandler);
        FinancialReportExportJob.ExportPdf(FinancialReportSchedule, FinancialReport, '', CreateGuid(), UserNames, EmailMessage);
        UnbindSubscription(FinReportExportHandler);

        // [THEN] The report states that all amounts are in "C"
        LibraryReportDataset.LoadFromInStream(FinReportExportHandler.GetStream());
        LibraryReportDataset.AssertElementWithValueExists('HeaderText', StrSubstNo(AllAmountsAreInTxt, AdditionalCurrencyCode));
    end;

    [Test]
    procedure ExportPDFDimPerspectivePagesUseAddReportingCurrency()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        DimensionValue: Record "Dimension Value";
        DimPerspectiveLine: Record "Dimension Perspective Line";
        DimPerspectiveName: Record "Dimension Perspective Name";
        FinancialReport: Record "Financial Report";
        AccountSchedule: Report "Account Schedule";
        ERMFinReportSheetHandler: Codeunit "ERM Fin. Report Sheet Handler";
        FinancialReportMgt: Codeunit "Financial Report Mgt.";
        TempBlob: Codeunit "Temp Blob";
        SheetTempBlobs: Dictionary of [Integer, Codeunit "Temp Blob"];
        AdditionalCurrencyCode: Code[10];
        InStr: InStream;
        OutStr: OutStream;
        LineNo: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653861] Pages added for a dimension perspective use the additional reporting currency setting of the financial report
        Initialize();

        // [GIVEN] An additional reporting currency "C"
        AdditionalCurrencyCode := LibraryERM.CreateCurrencyWithRandomExchRates();
        LibraryERM.SetAddReportingCurrency(AdditionalCurrencyCode);

        // [GIVEN] A dimension perspective "P" with two lines
        DimPerspectiveName.Init();
        DimPerspectiveName.Name := LibraryUtility.GenerateRandomCode(DimPerspectiveName.FieldNo(Name), Database::"Dimension Perspective Name");
        DimPerspectiveName."Perspective Type" := DimPerspectiveName."Perspective Type"::Custom;
        DimPerspectiveName.Insert();
        for LineNo := 1 to 2 do begin
            LibraryDimension.CreateDimensionValue(DimensionValue, LibraryERM.GetGlobalDimensionCode(1));
            DimPerspectiveLine.Init();
            DimPerspectiveLine.Name := DimPerspectiveName.Name;
            DimPerspectiveLine."Line No." := LineNo * 10000;
            DimPerspectiveLine."Perspective Header" := DimensionValue.Code;
            DimPerspectiveLine."Dimension 1 Totaling" := DimensionValue.Code;
            DimPerspectiveLine.Insert();
        end;

        // [GIVEN] A financial report "F" with an amount line, perspective "P" and "Show Amounts in Add. Reporting Currency"
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithAmount(AccScheduleName.Name);
        FinancialReport.Get(AccScheduleName.Name);
        FinancialReport.DimPerspective := DimPerspectiveName.Name;
        FinancialReport.UseAmountsInAddCurrency := true;
        FinancialReport.Modify();

        // [WHEN] "F" is saved as PDF with its default settings, as a scheduled export does
        FinancialReportMgt.SetAccScheduleFilter(FinancialReport, AccountSchedule);
        AccountSchedule.SetRunForExport();
        BindSubscription(ERMFinReportSheetHandler);
        TempBlob.CreateOutStream(OutStr);
        AccountSchedule.SaveAs('', ReportFormat::Pdf, OutStr);
        UnbindSubscription(ERMFinReportSheetHandler);

        // [THEN] Each page added for a line of "P" states that all amounts are in "C"
        ERMFinReportSheetHandler.GetSheetTempBlobs(SheetTempBlobs);
        Assert.AreEqual(2, SheetTempBlobs.Count(), 'A page must be added for each dimension perspective line.');
        for LineNo := 1 to 2 do begin
            SheetTempBlobs.Get(LineNo * 10000).CreateInStream(InStr);
            Clear(LibraryReportDataset);
            LibraryReportDataset.LoadFromInStream(InStr);
            LibraryReportDataset.AssertElementWithValueExists('HeaderText', StrSubstNo(AllAmountsAreInTxt, AdditionalCurrencyCode));
        end;
    end;

    [Test]
    [HandlerFunctions('AccountScheduleCheckAndSetAddCurrencyRequestPageHandler')]
    procedure PrintFromOverviewOverridesSavedAddReportingCurrency()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        ObjectOptions: Record "Object Options";
        AccSchedOverview: TestPage "Acc. Schedule Overview";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653861] Print from the overview uses local currency when the request page was last run with the additional reporting currency
        Initialize();

        // [GIVEN] An additional reporting currency and a financial report "F" with an amount line
        LibraryERM.SetAddReportingCurrency(LibraryERM.CreateCurrencyWithRandomExchRates());
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithAmount(AccScheduleName.Name);
        Commit();

        // [GIVEN] The request page of report "Account Schedule" was last run with the additional reporting currency
        AccSchedOverview.Trap();
        OpenAccountScheduleOverviewPage(AccScheduleName.Name);
        AccSchedOverview.UseAmtsInAddCurr.SetValue(true);
        Commit();
        LibraryVariableStorage.Enqueue(true);
        LibraryVariableStorage.Enqueue(true);
        AccSchedOverview.Print.Invoke();
        ObjectOptions.SetRange("Object Type", ObjectOptions."Object Type"::Report);
        ObjectOptions.SetRange("Object ID", Report::"Account Schedule");
        Assert.RecordIsNotEmpty(ObjectOptions);

        // [WHEN] The overview of "F" is switched to local currency and Print is invoked
        AccSchedOverview.UseAmtsInAddCurr.SetValue(false);
        Commit();
        LibraryVariableStorage.Enqueue(false);
        LibraryVariableStorage.Enqueue(false);
        AccSchedOverview.Print.Invoke();

        // [THEN] The request page shows amounts in local currency (verified in the handler)
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('AccountScheduleCheckAndSetAddCurrencyRequestPageHandler')]
    procedure PrintFromOverviewKeepsRequestPageCurrencyChange()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccSchedOverview: TestPage "Acc. Schedule Overview";
        AdditionalCurrencyCode: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653861] A currency change made on the request page after Print from the overview is used for the printed report
        Initialize();

        // [GIVEN] An additional reporting currency "C" and a financial report "F" with an amount line
        AdditionalCurrencyCode := LibraryERM.CreateCurrencyWithRandomExchRates();
        LibraryERM.SetAddReportingCurrency(AdditionalCurrencyCode);
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithAmount(AccScheduleName.Name);
        Commit();

        // [GIVEN] The overview of "F" shows amounts in local currency
        AccSchedOverview.Trap();
        OpenAccountScheduleOverviewPage(AccScheduleName.Name);
        AccSchedOverview.UseAmtsInAddCurr.SetValue(false);
        Commit();

        // [WHEN] Print is invoked and "Show Amounts in Add. Reporting Currency" is turned on in the request page
        LibraryVariableStorage.Enqueue(false);
        LibraryVariableStorage.Enqueue(true);
        AccSchedOverview.Print.Invoke();

        // [THEN] The printed report states that all amounts are in "C"
        LibraryReportDataset.LoadDataSetFile();
        LibraryReportDataset.AssertElementWithValueExists('HeaderText', StrSubstNo(AllAmountsAreInTxt, AdditionalCurrencyCode));
        LibraryVariableStorage.AssertEmpty();
    end;

    [RequestPageHandler]
    procedure AccountScheduleAddCurrencyRequestPageHandler(var RequestPage: TestRequestPage "Account Schedule")
    begin
        Assert.AreEqual(LibraryVariableStorage.DequeueBoolean(), RequestPage.UseAmtsInAddCurr.AsBoolean(), UseAmtsInAddCurrErr);
        RequestPage.Cancel().Invoke();
    end;

    [RequestPageHandler]
    procedure AccountScheduleCheckAndSetAddCurrencyRequestPageHandler(var RequestPage: TestRequestPage "Account Schedule")
    begin
        Assert.AreEqual(LibraryVariableStorage.DequeueBoolean(), RequestPage.UseAmtsInAddCurr.AsBoolean(), UseAmtsInAddCurrErr);
        RequestPage.UseAmtsInAddCurr.SetValue(LibraryVariableStorage.DequeueBoolean());
        RequestPage.SaveAsXml(LibraryReportDataset.GetParametersFileName(), LibraryReportDataset.GetFileName());
    end;

    [RequestPageHandler]
    procedure AccountScheduleRequestPageHandler(var RequestPage: TestRequestPage "Account Schedule")
    begin
        RequestPage.Dim1Filter.SetValue(LibraryVariableStorage.DequeueText());
        RequestPage.OK().Invoke();
    end;

    local procedure Initialize()
    var
        ObjectOptions: Record "Object Options";
        FinancialReportMgt: Codeunit "Financial Report Mgt.";
    begin
        Clear(LibraryReportValidation);
        Clear(LibraryReportDataset);
        ObjectOptions.SetRange("Object Type", ObjectOptions."Object Type"::Report);
        ObjectOptions.SetRange("Object ID", Report::"Account Schedule");
        ObjectOptions.DeleteAll();
        Commit();
        if IsInitialized then
            exit;

        FinancialReportMgt.Initialize();
        IsInitialized := true;
        Commit();
    end;

    local procedure OpenAccountScheduleOverviewPage(Name: Code[10])
    var
        FinancialReports: TestPage "Financial Reports";
    begin
        FinancialReports.OpenEdit();
        FinancialReports.FILTER.SetFilter(Name, Name);
        FinancialReports.Overview.Invoke();
    end;

    local procedure CreateGLAccountWithNetChange(NetChange: Decimal) GLAccountNo: Code[20]
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        GLAccountNo := LibraryERM.CreateGLAccountNo();
        LibraryJournals.CreateGenJournalLineWithBatch(
              GenJournalLine, GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"G/L Account", GLAccountNo, NetChange);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure CreateAccScheduleLineWithAmount(Name: Code[10]) AccScheduleLine: Record "Acc. Schedule Line";
    begin
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, Name);
        AccScheduleLine."Totaling Type" := AccScheduleLine."Totaling Type"::"Posting Accounts";
        AccScheduleLine.Totaling := CreateGLAccountWithNetChange(LibraryRandom.RandDecInRange(1000, 2000, 2));
        AccScheduleLine.Modify();
    end;

    local procedure ClearSchedules()
    var
        FinancialReportSchedule: Record "Financial Report Schedule";
    begin
        FinancialReportSchedule.DeleteAll(true);
    end;

    local procedure ClearScheduleJobQueueEntry()
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        JobQueueEntry.SetRange("Object Type to Run", JobQueueEntry."Object Type to Run"::Codeunit);
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Financial Report Export Job");
        JobQueueEntry.DeleteAll();
    end;

    local procedure CreateSchedule(Name: Text[10]; ExportExcel: Boolean; ExportPDF: Boolean; SendEmail: Boolean) FinancialReportSchedule: Record "Financial Report Schedule";
    begin
        FinancialReportSchedule.Init();
        FinancialReportSchedule."Financial Report Name" := Name;
        FinancialReportSchedule.Code := LibraryUtility.GenerateGUID();
        FinancialReportSchedule."Export to Excel" := ExportExcel;
        FinancialReportSchedule."Export to PDF" := ExportPDF;
        FinancialReportSchedule."Send Email" := SendEmail;
        FinancialReportSchedule."Next Run Date/Time" := CurrentDateTime();
        FinancialReportSchedule.Insert(true);
    end;

    local procedure CreateUserSetupWithEmail(NewUserId: Code[50]; Email: Text[100])
    var
        User: Record User;
        UserSetup: Record "User Setup";
    begin
        User.SetRange("User Name", NewUserId);
        if not User.FindFirst() then begin
            User.Init();
            User."User Security ID" := CreateGuid();
            User."User Name" := NewUserId;
            User.Insert();
        end else
            if User.State = User.State::Disabled then begin
                User."State" := User.State::Enabled;
                User.Modify();
            end;

        if not UserSetup.Get(NewUserId) then begin
            UserSetup.Init();
            UserSetup."User ID" := NewUserId;
            UserSetup.Insert();
        end;
        UserSetup."E-Mail" := Email;
        UserSetup.Modify();
    end;

    local procedure CreateUserRecipient(NewUserId: Code[50]; Name: Text[10]; ScheduleCode: Code[20]) FinancialReportRecipient: Record "Financial Report Recipient";
    begin
        FinancialReportRecipient.Init();
        FinancialReportRecipient."Financial Report Name" := Name;
        FinancialReportRecipient."Financial Report Schedule Code" := ScheduleCode;
        FinancialReportRecipient.Validate("User ID", NewUserId);
        FinancialReportRecipient.Insert(true);
    end;

    local procedure EditScheduleFilters(var FinancialReportSchedule: Record "Financial Report Schedule")
    var
        FinancialReportSchedules: TestPage "Financial Report Schedules";
    begin
        Commit();
        FinancialReportSchedules.OpenEdit();
        FinancialReportSchedules.GoToRecord(FinancialReportSchedule);
        FinancialReportSchedules.CustomFilters.Invoke();
        FinancialReportSchedule.Find();
    end;

    local procedure ClearPackageSchedules()
    var
        FinReportPackageSchedule: Record "Fin. Report Package Schedule";
    begin
        FinReportPackageSchedule.DeleteAll(true);
    end;

    local procedure CreatePackageSchedule(SendEmail: Boolean) FinReportPackageSchedule: Record "Fin. Report Package Schedule"
    var
        FinancialReportPackage: Record "Financial Report Package";
    begin
        FinancialReportPackage.Init();
        FinancialReportPackage.Code := LibraryUtility.GenerateGUID();
        FinancialReportPackage.Insert(true);

        FinReportPackageSchedule.Init();
        FinReportPackageSchedule."Package Code" := FinancialReportPackage.Code;
        FinReportPackageSchedule."Schedule Code" := LibraryUtility.GenerateGUID();
        FinReportPackageSchedule."Send Email" := SendEmail;
        FinReportPackageSchedule."Next Run Date/Time" := CurrentDateTime();
        FinReportPackageSchedule.Insert(true);
    end;

    local procedure CreatePackageReport(PackageCode: Code[20]; ReportName: Text[10]) FinReportPackageReport: Record "Fin. Report Package Report"
    begin
        FinReportPackageReport.SetRange("Package Code", PackageCode);
        if not FinReportPackageReport.FindLast() then
            FinReportPackageReport."Package Code" := PackageCode;
        FinReportPackageReport.Init();
        FinReportPackageReport."Line No." += 10000;
        FinReportPackageReport."Financial Report Name" := ReportName;
        FinReportPackageReport.Insert(true);
    end;

    local procedure EditPackageReportFilters(var FinReportPackageReport: Record "Fin. Report Package Report")
    var
        FinReportPackageReports: TestPage "Fin. Report Package Reports";
    begin
        Commit();
        FinReportPackageReports.OpenEdit();
        FinReportPackageReports.GoToRecord(FinReportPackageReport);
        FinReportPackageReports."Custom Filters".SetValue(true);
        FinReportPackageReport.Find();
    end;

    local procedure CreatePackageScheduleRecipient(NewUserId: Code[50]; PackageCode: Code[20]; ScheduleCode: Code[20]) FinReportPackageRecipient: Record "Fin. Report Package Recipient";
    begin
        FinReportPackageRecipient.Init();
        FinReportPackageRecipient."Package Code" := PackageCode;
        FinReportPackageRecipient."Schedule Code" := ScheduleCode;
        FinReportPackageRecipient.Validate("User ID", NewUserId);
        FinReportPackageRecipient.Insert(true);
    end;
}
