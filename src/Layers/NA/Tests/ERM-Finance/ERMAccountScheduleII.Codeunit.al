codeunit 134994 "ERM Account Schedule II"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin
        // [FEATURE] [Account Schedule]
    end;

    var
        Assert: Codeunit Assert;
        LibraryDimension: Codeunit "Library - Dimension";
        LibraryERM: Codeunit "Library - ERM";
        LibraryReportDataset: Codeunit "Library - Report Dataset";
        LibraryReportValidation: Codeunit "Library - Report Validation";
        LibraryRandom: Codeunit "Library - Random";
        AccScheduleExportErr: Label 'Account Schedule has not been exported.';
        PreviewColumnDefMissingErr: Label 'Specify a column definition in the Column Definition (for Preview) field before you preview this row definition.';
        PreviewRowDefMissingErr: Label 'Specify a row definition in the Row Definition (for Preview) field before you preview this column definition.';
        CopySuccessMsg: Label 'The new rows definition has been created successfully.';
        CopyColumnLayoutSuccessMsg: Label 'The new column layout has been created.';
        DimensionValueErr: Label 'Dimension Value record does not exist.';
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryJournals: Codeunit "Library - Journals";
        LibraryCostAccounting: Codeunit "Library - Cost Accounting";
        LibraryCashFlow: Codeunit "Library - Cash Flow";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        CodeCoverageMgt: Codeunit "Code Coverage Mgt.";
        DimFilterErr: Label 'Wrong Dimension filter.';
        DimFilterStrTok: Label '%1 FILTER';
        DimFilterStringTok: Label 'Dimension 1 Filter: %1, Dimension 2 Filter: %2, Dimension 3 Filter: %3, Dimension 4 Filter: %4';
        CopySourceNameMissingErr: Label 'You must specify a valid name for the source rows definition to copy from.';
        MultipleSourcesErr: Label 'You can only copy one rows definition at a time.';
        SystemGeneratedAccSchedQst: Label 'This report definition may be automatically updated by the system, so any changes you make may be lost. Do you want to make a copy?';
        TargetExistsErr: Label 'The new rows definition already exists.';
        TargetNameMissingErr: Label 'You must specify a name for the new rows definition.';
        InvalidRowErr: Label 'Row %1 with is visible with the value %2.';
        RowNotFoundErr: Label 'Row %1 is not visible.';
        WrongValueErr: Label 'Wrong value of the field %1 in table %2.', Comment = '%1 = Field name, %2 = Table name';
        MissingSheetDataErr: Label 'Sheet %1 is either missing or does not contain the correct data.', Comment = '%1 = Sheet number';
        TextValueDuplicateErr: Label 'Text value %1 should appear exactly once in Excel export, but found %2 occurrences', Comment = '%1 = Text value, %2 = Occurrence count';
        AuditLogWrittenTooEarlyErr: Label 'The audit log entry for financial report %1 must not be written before the report has finished processing.', Comment = '%1 = Financial report name';
        SheetNameTok: Label 'Sheet%1', Locked = true;
        SheetNotListedErr: Label 'The sheet selection page must list sheet %1 of the workbook.', Comment = '%1 = Sheet number';
        LastRunByCurrentUserErr: Label 'The Your Last Run value must be calculated for the user in the User Security ID Filter flow filter.';
        FinancialReportCalculationCountErr: Label 'Visibility-only marking must not repeat financial calculations.';
        FinancialReportCellValueErr: Label 'The financial report cell value is incorrect.';
        FinancialReportCellErrorErr: Label 'The financial report cell error state is incorrect.';
        FinancialReportHiddenRowErr: Label 'A hidden financial report row is visible.';
        FinancialReportPerformanceMsg: Label 'Financial report performance fixture interaction.', Locked = true;
        FinancialReportVisibilityWorkErr: Label 'Unexpected number of financial report calculations during visibility selection.';
        FinancialReportDisplayWorkErr: Label 'Unexpected number of financial report calculations during display.';
        FinancialReportLedgerWorkErr: Label 'Eligible financial report rows must share their ledger aggregates.';
        ObservedFinancialReportName: Code[10];
        FinancialReportVisibilityPhase: Boolean;
        FinancialReportVisibilityCalculations: Integer;
        FinancialReportDisplayCalculations: Integer;
        FinancialReportDisplayErrorObserved: Boolean;
        ObservedFinancialReportEntryNo: BigInteger;
        FinancialReportEntryFilterEnabled: Boolean;
        FinancialReportUnbindAfterFilter: Boolean;
        IsInitialized: Boolean;

    [Test]
    [HandlerFunctions('RHAccountSchedule')]
    [Scope('OnPrem')]
    procedure AccountScheduleReport25MaxColumns()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayoutName: Record "Column Layout Name";
        ColumnLayout: Record "Column Layout";
        RowCount: Integer;
        MaxColumnCount: Integer;
    begin
        // Test Account Schedule Report with max number of columns.
        // It compares column layout setup and report result; use this test to verify setup changing.
        // 1.Setup: Create new Account Schedule with lines and Column Layout with max number of columns.
        Initialize();
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        RowCount := LibraryRandom.RandInt(100);
        CreateLines(AccScheduleName, Format(LibraryRandom.RandInt(10)), AccScheduleLine."Totaling Type"::Formula, RowCount);
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        MaxColumnCount := 5;
        CreateColumns(ColumnLayoutName, Format(LibraryRandom.RandDec(9999, 2), 12, 0), MaxColumnCount);

        // 2.Exercise: Run the 25th Report.
        RunAccountScheduleReport(AccScheduleName.Name, ColumnLayoutName.Name);

        // 3.Verify: Verify that names of columns are the same as they are in the Column Layout set.
        LibraryReportDataset.LoadDataSetFile();
        ColumnLayout.SetRange("Column Layout Name", ColumnLayoutName.Name);
        ColumnLayout.FindSet();
        repeat
            LibraryReportDataset.AssertElementWithValueExists('Header', ColumnLayout."Column Header");
        until ColumnLayout.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('RHAccountSchedule')]
    [Scope('OnPrem')]
    procedure AccountScheduleReport25WithoutColumns()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayoutName: Record "Column Layout Name";
        RowCount: Integer;
    begin
        // Test Account Schedule Report with 0 columns.
        // This report could be saved.
        // 1.Setup: Create new Account Schedule with lines and Column Layout without any columns.
        Initialize();
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        RowCount := LibraryRandom.RandInt(100);
        CreateLines(AccScheduleName, Format(LibraryRandom.RandInt(10)), AccScheduleLine."Totaling Type"::Formula, RowCount);
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);

        // 2.Exercise: Run the 25th Report.
        RunAccountScheduleReport(AccScheduleName.Name, ColumnLayoutName.Name);

        // 3.Verify: Verify that the report was saved successfully.
        LibraryReportDataset.LoadDataSetFile();
        AccScheduleLine.SetRange("Schedule Name", AccScheduleName.Name);
        AccScheduleLine.FindFirst();
        LibraryReportDataset.AssertElementWithValueExists('AccScheduleName_Name', AccScheduleLine."Schedule Name");
    end;

    [Test]
    [HandlerFunctions('RHAccountSchedule')]
    [Scope('OnPrem')]
    procedure AccountScheduleReport25VerifyHeader()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayoutName: Record "Column Layout Name";
        RowCount: Integer;
        ColumnCount: Integer;
    begin
        // Test that report header is correct.
        // It searches settings of report header in the Excel document (Account Schedule Name and Column Layout Name).
        // 1.Setup: Create new Account Schedule with lines and Column Layout with columns.
        Initialize();
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        RowCount := LibraryRandom.RandInt(10);
        CreateLines(AccScheduleName, Format(LibraryRandom.RandInt(10)), AccScheduleLine."Totaling Type"::Formula, RowCount);
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        ColumnCount := LibraryRandom.RandInt(4);
        CreateColumns(ColumnLayoutName, Format(LibraryRandom.RandDec(9999, 2), 12, 0), ColumnCount);

        // 2.Exercise: Run the 25th Report.
        RunAccountScheduleReport(AccScheduleName.Name, ColumnLayoutName.Name);

        // 3.Verify: Verify report header.
        LibraryReportDataset.LoadDataSetFile();
        LibraryReportDataset.AssertElementWithValueExists('AccScheduleName_Name', AccScheduleName.Name);
        LibraryReportDataset.AssertElementWithValueExists('ColumnLayoutName', ColumnLayoutName.Name);
    end;

    [Test]
    [HandlerFunctions('AccountScheduleHandler,LookUpDimensionValueListHandler')]
    [Scope('OnPrem')]
    procedure AccountScheduleReportDimensionFilterFromGLSetup()
    var
        AccScheduleName: Record "Acc. Schedule Name";
    begin
        // Setup
        Initialize();
        LibraryERM.CreateAccScheduleName(AccScheduleName);

        LibraryVariableStorage.Enqueue(AccScheduleName.Name);
        LibraryVariableStorage.Enqueue(LibraryERM.GetGlobalDimensionCode(1));

        // 2.Exercise: Run the 25th Report.
        Commit();
        REPORT.Run(REPORT::"Account Schedule");
    end;

    [Test]
    [HandlerFunctions('AccountScheduleHandler,LookUpDimensionValueListHandler')]
    [Scope('OnPrem')]
    procedure AccountScheduleReportDimensionFilterFromAnalysisView()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AnalysisView: Record "Analysis View";
        Dimension: Record Dimension;
        DimensionValue: Record "Dimension Value";
    begin
        // Setup
        Initialize();

        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateAnalysisView(AnalysisView);
        LibraryDimension.CreateDimension(Dimension);
        LibraryDimension.CreateDimensionValue(DimensionValue, Dimension.Code);

        AnalysisView.Validate("Dimension 1 Code", Dimension.Code);
        AnalysisView.Modify(true);
        AccScheduleName.Validate("Analysis View Name", AnalysisView.Code);
        AccScheduleName.Modify(true);

        LibraryVariableStorage.Enqueue(AccScheduleName.Name);
        LibraryVariableStorage.Enqueue(Dimension.Code);
        // 2.Exercise: Run the 25th Report.
        Commit();
        REPORT.Run(REPORT::"Account Schedule");
    end;

    [Test]
    [HandlerFunctions('RHAccountSchedule')]
    [Scope('OnPrem')]
    procedure AccountScheduleReportGrouping()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayoutName: Record "Column Layout Name";
        ColumnLayout: Record "Column Layout";
    begin
        Initialize();

        // Setup
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        CreateColumnLayoutLine(ColumnLayout, ColumnLayoutName.Name, ColumnLayout."Column Type"::Formula, ColumnLayoutName.Name);
        CreateColumnLayoutLine(ColumnLayout, ColumnLayoutName.Name, ColumnLayout."Column Type"::Formula, ColumnLayoutName.Name);

        // 2.Exercise: Run the 25th Report.
        Commit();
        RunAccountScheduleReport(AccScheduleName.Name, ColumnLayoutName.Name);

        // Verify
        LibraryReportDataset.LoadDataSetFile();
        ColumnLayout.SetRange("Column Layout Name", ColumnLayoutName.Name);
        if ColumnLayout.FindSet() then
            repeat
                LibraryReportDataset.AssertElementWithValueExists('Header', ColumnLayout."Column Header");
            until ColumnLayout.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('RPHAccountScheduleVerifyData')]
    [Scope('OnPrem')]
    procedure AccountScheduleReportVerifyRequestPage()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        ColumnLayoutName: Record "Column Layout Name";
    begin
        // Verify request page has data after setfilter and open page
        Initialize();

        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);

        LibraryVariableStorage.Enqueue(AccScheduleName.Name);
        LibraryVariableStorage.Enqueue(ColumnLayoutName.Name);

        // Run the 25th Report
        RunAccountScheduleReport(AccScheduleName.Name, ColumnLayoutName.Name);

        // Verify is done in Request Page Handler RPHAccountScheduleVerifyData
        // check that request page has correct data
    end;

    [Test]
    [Scope('OnPrem')]
    procedure AccountScheduleIndentation()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        AccountSchedule: TestPage "Account Schedule";
        AccScheduleNames: TestPage "Account Schedule Names";
    begin
        // [SCENARIO] Account schedule lines can be indented (individually) to provide a nicer layout.
        Initialize();

        // [GIVEN] An account schedule with one line
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name, AccScheduleLine."Totaling Type"::"Posting Accounts", '');
        Assert.AreEqual(0, AccScheduleLine.Indentation, '');

        // [WHEN] User clicks Indent / Outdent,
        // [THEN] Indentation value on the line increases/decreases by 1 and cannot become negative
        AccScheduleNames.OpenView();
        AccScheduleNames.GoToKey(AccScheduleName.Name);
        AccountSchedule.Trap();
        AccScheduleNames.EditAccountSchedule.Invoke();

        AccountSchedule.Indent.Invoke();
        AccScheduleLine.Find();
        Assert.AreEqual(1, AccScheduleLine.Indentation, '');

        AccountSchedule.Outdent.Invoke();
        AccScheduleLine.Find();
        Assert.AreEqual(0, AccScheduleLine.Indentation, '');

        AccountSchedule.Outdent.Invoke();
        AccScheduleLine.Find();
        Assert.AreEqual(0, AccScheduleLine.Indentation, '');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure AccountScheduleNoIndentationAnyValue()
    var
        ColumnLayout: Record "Column Layout";
    begin
        ColumnLayout.Init();
        VerifyAccSchedColumnIndentationCalc(0, ColumnLayout."Show Indented Lines"::All, false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure AccountScheduleNoIndentationUnindentedOnly()
    var
        ColumnLayout: Record "Column Layout";
    begin
        ColumnLayout.Init();
        VerifyAccSchedColumnIndentationCalc(0, ColumnLayout."Show Indented Lines"::"Non-Indented Only", false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure AccountScheduleNoIndentationIndentedOnly()
    var
        ColumnLayout: Record "Column Layout";
    begin
        ColumnLayout.Init();
        VerifyAccSchedColumnIndentationCalc(0, ColumnLayout."Show Indented Lines"::"Indented Only", true);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure AccountScheduleIndentationAnyValue()
    var
        ColumnLayout: Record "Column Layout";
    begin
        ColumnLayout.Init();
        VerifyAccSchedColumnIndentationCalc(1, ColumnLayout."Show Indented Lines"::All, false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure AccountScheduleIndentationUnindentedOnly()
    var
        ColumnLayout: Record "Column Layout";
    begin
        ColumnLayout.Init();
        VerifyAccSchedColumnIndentationCalc(1, ColumnLayout."Show Indented Lines"::"Non-Indented Only", true);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure AccountScheduleIndentationIndentedOnly()
    var
        ColumnLayout: Record "Column Layout";
    begin
        ColumnLayout.Init();
        VerifyAccSchedColumnIndentationCalc(1, ColumnLayout."Show Indented Lines"::"Indented Only", false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure LineOptionShowYes()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Code[10];
        ColumnLayoutName: Code[10];
        LineDescription: array[4] of Text;
    begin
        // [FEATURE] [Report]
        // [SCENARIO 382369] Report 25 "Account Schedule" prints all lines when line option "Show" = "Yes"
        Initialize();

        // [GIVEN] G/L Account "GLNull" with zero Net Change value
        // [GIVEN] G/L Account "GLPos" with positive NetChange value
        // [GIVEN] G/L Account "GLNeg" with negative NetChange value
        // [GIVEN] Account schedule with four lines:
        // [GIVEN] Line1: "Description" = "1", "Totaling Type" = "Total Accounts", "Totaling" = "", "Show" = "Yes",
        // [GIVEN] Line2: "Description" = "2", "Totaling Type" = "Total Accounts", "Totaling" = "GLNull", "Show" = "Yes"
        // [GIVEN] Line3: "Description" = "3", "Totaling Type" = "Total Accounts", "Totaling" = "GLPos", "Show" = "Yes"
        // [GIVEN] Line4: "Description" = "4", "Totaling Type" = "Total Accounts", "Totaling" = "GLNeg", "Show" = "Yes"
        // [GIVEN] Column layout with one line with "Column Type" = "Net Change"
        CreateAccScheduleWithFourLines(AccScheduleName, ColumnLayoutName, LineDescription, AccScheduleLine.Show::Yes);

        // [WHEN] Print Account Schedule (Report 25)
        RunAccountScheduleReportSaveAsExcel(AccScheduleName, ColumnLayoutName);

        // [THEN] There are four lines (all) have been printed
        LibraryReportValidation.VerifyCellValue(23, 1, LineDescription[1]);
        LibraryReportValidation.VerifyCellValue(25, 1, LineDescription[2]);
        LibraryReportValidation.VerifyCellValue(27, 1, LineDescription[3]);
        LibraryReportValidation.VerifyCellValue(29, 1, LineDescription[4]);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure LineOptionShowNo()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Code[10];
        ColumnLayoutName: Code[10];
        LineDescription: array[4] of Text;
    begin
        // [FEATURE] [Report]
        // [SCENARIO 382369] Report 25 "Account Schedule" doesn't print lines when line option "Show" = "No"
        Initialize();

        // [GIVEN] G/L Account "GLNull" with zero Net Change value
        // [GIVEN] G/L Account "GLPos" with positive NetChange value
        // [GIVEN] G/L Account "GLNeg" with negative NetChange value
        // [GIVEN] Account schedule with four lines:
        // [GIVEN] Line1: "Description" = "1", "Totaling Type" = "Total Accounts", "Totaling" = "", "Show" = "No",
        // [GIVEN] Line2: "Description" = "2", "Totaling Type" = "Total Accounts", "Totaling" = "GLNull", "Show" = "No"
        // [GIVEN] Line3: "Description" = "3", "Totaling Type" = "Total Accounts", "Totaling" = "GLPos", "Show" = "No"
        // [GIVEN] Line4: "Description" = "4", "Totaling Type" = "Total Accounts", "Totaling" = "GLNeg", "Show" = "No"
        // [GIVEN] Column layout with one line with "Column Type" = "Net Change"
        CreateAccScheduleWithFourLines(AccScheduleName, ColumnLayoutName, LineDescription, AccScheduleLine.Show::No);

        // [WHEN] Print Account Schedule (Report 25)
        RunAccountScheduleReportSaveAsExcel(AccScheduleName, ColumnLayoutName);

        // [THEN] There are no lines have been printed
        LibraryReportValidation.VerifyEmptyCellByRef('A', 20, 1);
        LibraryReportValidation.VerifyEmptyCellByRef('A', 22, 1);
        LibraryReportValidation.VerifyEmptyCellByRef('A', 24, 1);
        LibraryReportValidation.VerifyEmptyCellByRef('A', 26, 1);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure LineOptionShowIfAnyColumnNotZero()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Code[10];
        ColumnLayoutName: Code[10];
        LineDescription: array[4] of Text;
    begin
        // [FEATURE] [Report]
        // [SCENARIO 382369] Report 25 "Account Schedule" prints only lines with non-zero amount when line option "Show" = "If Any Column Not Zero"
        Initialize();

        // [GIVEN] G/L Account "GLNull" with zero Net Change value
        // [GIVEN] G/L Account "GLPos" with positive NetChange value
        // [GIVEN] G/L Account "GLNeg" with negative NetChange value
        // [GIVEN] Account schedule with four lines:
        // [GIVEN] Line1: "Description" = "1", "Totaling Type" = "Total Accounts", "Totaling" = "", "Show" = "If Any Column Not Zero",
        // [GIVEN] Line2: "Description" = "2", "Totaling Type" = "Total Accounts", "Totaling" = "GLNull", "Show" = "If Any Column Not Zero"
        // [GIVEN] Line3: "Description" = "3", "Totaling Type" = "Total Accounts", "Totaling" = "GLPos", "Show" = "If Any Column Not Zero"
        // [GIVEN] Line4: "Description" = "4", "Totaling Type" = "Total Accounts", "Totaling" = "GLNeg", "Show" = "If Any Column Not Zero"
        // [GIVEN] Column layout with one line with "Column Type" = "Net Change"
        CreateAccScheduleWithFourLines(AccScheduleName, ColumnLayoutName, LineDescription, AccScheduleLine.Show::"If Any Column Not Zero");

        // [WHEN] Print Account Schedule (Report 25)
        RunAccountScheduleReportSaveAsExcel(AccScheduleName, ColumnLayoutName);

        // [THEN] There are only two lines (3rd, 4th) have been printed
        LibraryReportValidation.VerifyCellValue(23, 1, LineDescription[3]);
        LibraryReportValidation.VerifyCellValue(25, 1, LineDescription[4]);
        LibraryReportValidation.VerifyEmptyCellByRef('A', 27, 1);
        LibraryReportValidation.VerifyEmptyCellByRef('A', 29, 1);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure LineOptionShowWhenNegativeBalance()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Code[10];
        ColumnLayoutName: Code[10];
        LineDescription: array[4] of Text;
    begin
        // [FEATURE] [Report]
        // [SCENARIO 382369] Report 25 "Account Schedule" prints only lines with negative amount when line option "Show" = "When Negative Balance"
        Initialize();

        // [GIVEN] G/L Account "GLNull" with zero Net Change value
        // [GIVEN] G/L Account "GLPos" with positive NetChange value
        // [GIVEN] G/L Account "GLNeg" with negative NetChange value
        // [GIVEN] Account schedule with four lines:
        // [GIVEN] Line1: "Description" = "1", "Totaling Type" = "Total Accounts", "Totaling" = "", "Show" = "When Negative Balance",
        // [GIVEN] Line2: "Description" = "2", "Totaling Type" = "Total Accounts", "Totaling" = "GLNull", "Show" = "When Negative Balance"
        // [GIVEN] Line3: "Description" = "3", "Totaling Type" = "Total Accounts", "Totaling" = "GLPos", "Show" = "When Negative Balance"
        // [GIVEN] Line4: "Description" = "4", "Totaling Type" = "Total Accounts", "Totaling" = "GLNeg", "Show" = "When Negative Balance"
        // [GIVEN] Column layout with one line with "Column Type" = "Net Change"
        CreateAccScheduleWithFourLines(AccScheduleName, ColumnLayoutName, LineDescription, AccScheduleLine.Show::"When Negative Balance");

        // [WHEN] Print Account Schedule (Report 25)
        RunAccountScheduleReportSaveAsExcel(AccScheduleName, ColumnLayoutName);

        // [THEN] There is only one line (4th) has been printed
        LibraryReportValidation.VerifyCellValue(23, 1, LineDescription[4]);
        LibraryReportValidation.VerifyEmptyCellByRef('A', 25, 1);
        LibraryReportValidation.VerifyEmptyCellByRef('A', 27, 1);
        LibraryReportValidation.VerifyEmptyCellByRef('A', 29, 1);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure LineOptionShowWhenPositiveBalance()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Code[10];
        ColumnLayoutName: Code[10];
        LineDescription: array[4] of Text;
    begin
        // [FEATURE] [Report]
        // [SCENARIO 382369] Report 25 "Account Schedule" prints only lines with positive amount when line option "Show" = "When Positive Balance"
        Initialize();

        // [GIVEN] G/L Account "GLNull" with zero Net Change value
        // [GIVEN] G/L Account "GLPos" with positive NetChange value
        // [GIVEN] G/L Account "GLNeg" with negative NetChange value
        // [GIVEN] Account schedule with four lines:
        // [GIVEN] Line1: "Description" = "1", "Totaling Type" = "Total Accounts", "Totaling" = "", "Show" = "When Positive Balance",
        // [GIVEN] Line2: "Description" = "2", "Totaling Type" = "Total Accounts", "Totaling" = "GLNull", "Show" = "When Positive Balance"
        // [GIVEN] Line3: "Description" = "3", "Totaling Type" = "Total Accounts", "Totaling" = "GLPos", "Show" = "When Positive Balance"
        // [GIVEN] Line4: "Description" = "4", "Totaling Type" = "Total Accounts", "Totaling" = "GLNeg", "Show" = "When Positive Balance"
        // [GIVEN] Column layout with one line with "Column Type" = "Net Change"
        CreateAccScheduleWithFourLines(AccScheduleName, ColumnLayoutName, LineDescription, AccScheduleLine.Show::"When Positive Balance");

        // [WHEN] Print Account Schedule (Report 25)
        RunAccountScheduleReportSaveAsExcel(AccScheduleName, ColumnLayoutName);

        // [THEN] There is only one line (3rd) has been printed
        LibraryReportValidation.VerifyCellValue(23, 1, LineDescription[3]);
        LibraryReportValidation.VerifyEmptyCellByRef('A', 25, 1);
        LibraryReportValidation.VerifyEmptyCellByRef('A', 27, 1);
        LibraryReportValidation.VerifyEmptyCellByRef('A', 29, 1);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CreateNewExcelTemplate()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        FinReportExcelTemplate: Record "Fin. Report Excel Template";
        TempExcelBufferExpected: Record "Excel Buffer" temporary;
        TempExcelBufferActual: Record "Excel Buffer" temporary;
        TempBlob: Codeunit "Temp Blob";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
        FinReportExcelTemplates: TestPage "Fin. Report Excel Templates";
        OutStream: OutStream;
        InStream: InStream;
        TemplateCode: Code[20];
        TemplateDesc: Text[100];
    begin
        // [SCENARIO] Creating a new financial report with the default template
        Initialize();

        // [GIVEN] A financial report
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        // [GIVEN] The default exported excel file
        AccScheduleOverview.Trap();
        OpenAccountScheduleOverviewPage(AccScheduleName.Name);
        TempBlob.CreateOutStream(OutStream);
        RunExportAccScheduleToExcelToStream(AccScheduleOverview, OutStream);
        TempBlob.CreateInStream(InStream);
        TempExcelBufferExpected.OpenBookStream(InStream, AccScheduleName.Name);
        TempExcelBufferExpected.ReadSheet();

        // [WHEN] User selects new on the excel templates page and specifies a code and description
        TemplateCode := LibraryUtility.GenerateGUID();
        TemplateDesc := LibraryUtility.GenerateGUID();
        FinReportExcelTemplates.Trap();
        AccScheduleOverview.ExcelTemplates.Invoke();
        FinReportExcelTemplates.New();
        FinReportExcelTemplates.Code.SetValue(TemplateCode);
        FinReportExcelTemplates.Description.SetValue(TemplateDesc);
        FinReportExcelTemplates.New();
        FinReportExcelTemplates.Close();

        // [THEN] A new financial report excel template should be created with the specified values
        Assert.IsTrue(FinReportExcelTemplate.Get(AccScheduleName.Name, TemplateCode), 'Financial report excel template should be created');
        Assert.AreEqual(TemplateDesc, FinReportExcelTemplate.Description, 'Financial report excel template description should be set');

        // [THEN] The new template should also match the default exported file
        FinReportExcelTemplate.CalcFields(Template);
        FinReportExcelTemplate.Template.CreateInStream(InStream);
        TempExcelBufferActual.OpenBookStream(InStream, AccScheduleName.Name);
        TempExcelBufferActual.ReadSheet();
        if TempExcelBufferExpected.FindSet() then
            repeat
                Assert.IsTrue(TempExcelBufferActual.Get(TempExcelBufferExpected."Row No.", TempExcelBufferExpected."Column No."), 'New template should have the same cells as the default');
                Assert.AreEqual(TempExcelBufferExpected."Cell Value as Text", TempExcelBufferActual."Cell Value as Text", 'New template cell value should match the default');
            until TempExcelBufferExpected.Next() = 0;
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportToExcelWithCustomTemplate()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        FinReportExcelTemplate: Record "Fin. Report Excel Template";
        ExcelBufferExpected: Record "Excel Buffer" temporary;
        ExcelBufferActual: Record "Excel Buffer" temporary;
        TempNameValueBuffer: Record "Name/Value Buffer" temporary;
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
        FileMgt: Codeunit "File Management";
        TempBlobExpected: Codeunit "Temp Blob";
        TempBlobActual: Codeunit "Temp Blob";
        OutStream: OutStream;
        InStreamExpected: InStream;
        InStreamActual: InStream;
        CustomTemplateFileName: Text;
        CustomSheetName: Text;
    begin
        // [SCENARIO] An custom template is imported and set as the default
        Initialize();

        // [GIVEN] A financial report
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        // [GIVEN] A custom template file
        AccScheduleOverview.Trap();
        OpenAccountScheduleOverviewPage(AccScheduleName.Name);
        TempBlobExpected.CreateOutStream(OutStream);
        RunExportAccScheduleToExcelToStream(AccScheduleOverview, OutStream);
        TempBlobExpected.CreateInStream(InStreamExpected);
        CustomTemplateFileName := FileMgt.InStreamExportToServerFile(InStreamExpected, '');
        // [GIVEN] A new sheet and cell value on the custom template
        ExcelBufferExpected.OpenBookForUpdate(CustomTemplateFileName);
        ExcelBufferExpected.SelectOrAddSheet(LibraryUtility.GenerateRandomText(10));
        ExcelBufferExpected.EnterCell(ExcelBufferExpected, 1, 1, LibraryUtility.GenerateRandomText(100), true, true, true);
        ExcelBufferExpected.WriteAllToCurrentSheet(ExcelBufferExpected);
        ExcelBufferExpected.CloseBook();
        // [GIVEN] The custom template is imported and set as the default
        FinReportExcelTemplate.Init();
        FinReportExcelTemplate."Financial Report Name" := AccScheduleName.Name;
        FinReportExcelTemplate.Code := LibraryUtility.GenerateGUID();
        FinReportExcelTemplate.Description := LibraryUtility.GenerateGUID();
        Clear(TempBlobExpected);
        FileMgt.BLOBImportFromServerFile(TempBlobExpected, CustomTemplateFileName);
        TempBlobExpected.CreateInStream(InStreamExpected);
        FinReportExcelTemplate.Template.CreateOutStream(OutStream);
        CopyStream(OutStream, InStreamExpected);
        FinReportExcelTemplate.Insert();

        // [WHEN] The custom template is set as the default
        AccScheduleOverview.ExcelTemplateCode.SetValue(FinReportExcelTemplate.Code);
        if AccScheduleOverview.First() then;
        // [WHEN] Export to Excel
        TempBlobActual.CreateOutStream(OutStream);
        RunExportAccScheduleToExcelToStream(AccScheduleOverview, OutStream);
        TempBlobActual.CreateInStream(InStreamActual);
        ExcelBufferActual.OpenBookStream(InStreamActual, CustomSheetName);

        // [THEN] The exported file should match the custom template
        FileMgt.BLOBImportFromServerFile(TempBlobExpected, CustomTemplateFileName);
        TempBlobExpected.CreateInStream(InStreamExpected);
        ExcelBufferExpected.GetSheetsNameListFromStream(InStreamExpected, TempNameValueBuffer);
        ExcelBufferExpected.OpenBookStream(InStreamExpected, CustomSheetName);

        TempNameValueBuffer.FindSet();
        repeat
            ExcelBufferExpected.OpenBookStream(InStreamExpected, TempNameValueBuffer.Value);
            ExcelBufferExpected.ReadSheet();

            ExcelBufferActual.OpenBookStream(InStreamActual, TempNameValueBuffer.Value);
            ExcelBufferActual.ReadSheet();

            if ExcelBufferExpected.FindSet() then
                repeat
                    Assert.IsTrue(ExcelBufferActual.Get(ExcelBufferExpected."Row No.", ExcelBufferExpected."Column No."), 'New template should have the same cells as the default');
                    Assert.AreEqual(ExcelBufferExpected."Cell Value as Text", ExcelBufferActual."Cell Value as Text", 'New template cell value should match the default');
                until ExcelBufferExpected.Next() = 0;
        until TempNameValueBuffer.Next() = 0;
    end;

    local procedure VerifyAccSchedColumnIndentationCalc(Indentation: Integer; ShowIndentation: Option; ExpectZero: Boolean)
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Record "Acc. Schedule Name";
        ColumnLayoutName: Record "Column Layout Name";
        ColumnLayout: Record "Column Layout";
        AccSchedManagement: Codeunit AccSchedManagement;
        Result: Decimal;
        ExpectedResult: Decimal;
    begin
        Initialize();
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name, AccScheduleLine."Totaling Type"::"Posting Accounts", '');
        ExpectedResult := 1000;
        AccScheduleLine."Totaling Type" := AccScheduleLine."Totaling Type"::Formula;
        AccScheduleLine.SetRange("Date Filter", WorkDate());
        AccScheduleLine.Totaling := Format(ExpectedResult);
        AccScheduleLine.Indentation := Indentation;
        AccScheduleLine.Modify();
        LibraryERM.CreateColumnLayout(ColumnLayout, ColumnLayoutName.Name);
        ColumnLayout."Show Indented Lines" := ShowIndentation;
        ColumnLayout.Modify();
        Result := AccSchedManagement.CalcCell(AccScheduleLine, ColumnLayout, false);
        if ExpectZero then
            ExpectedResult := 0;
        Assert.AreEqual(ExpectedResult, Result, '')
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ExportAccScheduleToExcelWithDimFilter()
    var
        DimensionValue: array[4] of Record "Dimension Value";
        AccScheduleName: Record "Acc. Schedule Name";
    begin
        // [FEATURE] [Excel]
        // [SCENARIO 208312] Account Schedule must be exported to excel values with filters of dimensions
        Initialize();

        // [GIVEN] 4 Dimensions with Dimension Values:
        // [GIVEN] First - "DIM1" with "DIMVALUE1"
        LibraryDimension.CreateDimWithDimValue(DimensionValue[1]);

        // [GIVEN] First - "DIM2" with "DIMVALUE2"
        LibraryDimension.CreateDimWithDimValue(DimensionValue[2]);

        // [GIVEN] First - "DIM3" with "DIMVALUE3"
        LibraryDimension.CreateDimWithDimValue(DimensionValue[3]);

        // [GIVEN] First - "DIM4" with "DIMVALUE4"
        LibraryDimension.CreateDimWithDimValue(DimensionValue[4]);

        // [GIVEN] Account Schedule with Analysis View with dimensions: "DIM1", "DIM2", "DIM3" and "DIM4"
        CreateAccScheduleNameWithViewAndDimensions(AccScheduleName, DimensionValue);
        LibraryReportValidation.SetFileName(AccScheduleName.Name);

        // [WHEN] Run export Account Schedule to Excel - Report 29 (Export Acc. Sched. to Excel)
        RunExportAccScheduleToExcel(AccScheduleName, DimensionValue);

        // [THEN] Excel file contains values of dimensions filters
        VerifyDimensionsAndValueInExcel(DimensionValue);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ExportAccScheduleToExcelWithAnalysisViewWithoutDim()
    var
        DimensionValue: array[4] of Record "Dimension Value";
        AccScheduleName: Record "Acc. Schedule Name";
    begin
        // [FEATURE] [Excel]
        // [SCENARIO 208852] Account Schedule must be exported to excel if Dimensions of Analysis View are not specified and Dimensions filtes are blank
        Initialize();

        // [GIVEN] Account Schedule with Analysis View without dimensions
        CreateAccScheduleNameWithViewAndDimensions(AccScheduleName, DimensionValue);
        LibraryReportValidation.SetFileName(AccScheduleName.Name);

        // [WHEN] Run export Account Schedule to Excel - Report 29 (Export Acc. Sched. to Excel)
        RunExportAccScheduleToExcel(AccScheduleName, DimensionValue);

        // [THEN] Excel file exported
        Assert.IsTrue(FILE.Exists(LibraryReportValidation.GetFileName()), AccScheduleExportErr);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ExportAccScheduleToExcelWithDimFilterWithoutAnalysisView()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        DimFilterValue: array[4] of Code[20];
    begin
        // [FEATURE] [Excel]
        // [SCENARIO 211157] Account Schedule must be exported to excel values with filters of dimensions if "Analisys View Name" is blank
        Initialize();

        // [GIVEN] Account Schedule with "Analysis View Name" = ''
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        AccScheduleName."Analysis View Name" := '';
        AccScheduleName.Modify();

        // [GIVEN] 4 Dimensions Code with Dimensions Value
        DimFilterValue[1] := LibraryUtility.GenerateGUID();
        DimFilterValue[2] := LibraryUtility.GenerateGUID();
        DimFilterValue[3] := LibraryUtility.GenerateGUID();
        DimFilterValue[4] := LibraryUtility.GenerateGUID();
        LibraryReportValidation.SetFileName(AccScheduleName.Name);

        // [WHEN] Run export Account Schedule to Excel - Report 29 (Export Acc. Sched. to Excel) with Dimensions Filter
        RunExportAccScheduleWithDimFilter(AccScheduleName, DimFilterValue);

        // [THEN] Excel file contans values of dimensions filter
        LibraryReportValidation.OpenExcelFile();
        LibraryReportValidation.VerifyCellValue(13, 1,
          StrSubstNo(DimFilterStringTok, DimFilterValue[1], DimFilterValue[2], DimFilterValue[3], DimFilterValue[4]));
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ExportAccScheduleToExcelWithoutAnalysisViewWithoutGlobalDimensions()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        DimensionValue: array[4] of Record "Dimension Value";
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        // [FEATURE] [Excel]
        // [SCENARIO 217970] Account Schedule must be exported to excel values without filters of dimensions if "Analisys View Name" is blank and Global Dimensions are blank
        Initialize();

        // [GIVEN] Global Dimensions 1 and 2 are blank
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup.Validate("Global Dimension 1 Code", '');
        GeneralLedgerSetup.Validate("Global Dimension 2 Code", '');
        GeneralLedgerSetup.Modify();

        // [GIVEN] Account Schedule with "Analysis View Name" = ''
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        AccScheduleName."Analysis View Name" := '';
        AccScheduleName.Modify();
        LibraryReportValidation.SetFileName(AccScheduleName.Name);

        // [WHEN] Run export Account Schedule to Excel - Report 29 (Export Acc. Sched. to Excel)
        RunExportAccScheduleToExcel(AccScheduleName, DimensionValue);

        // [THEN] Excel file exported without error
        Assert.IsTrue(FILE.Exists(LibraryReportValidation.GetFileName()), AccScheduleExportErr);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ExportAccScheduleToExcelWithAdditionalFilters()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AnalysisView: Record "Analysis View";
        AccScheduleLine: Record "Acc. Schedule Line";
        CostCenter: Record "Cost Center";
        CostObject: Record "Cost Object";
        CashFlowForecast: Record "Cash Flow Forecast";
    begin
        // [FEATURE] [Excel]
        // [SCENARIO 311088] Account Schedule must be exported to excel values with addtional filters
        Initialize();

        // [GIVEN] Cost Center "Center"
        LibraryCostAccounting.CreateCostCenter(CostCenter);
        // [GIVEN] Cost Object "Object"
        LibraryCostAccounting.CreateCostObject(CostObject);
        // [GIVEN] Cashflow Forecast "CashFlow"
        LibraryCashFlow.CreateCashFlowCard(CashFlowForecast);

        // [GIVEN] Account Schedule Line has filters for "Center", "Object" and "CashFlow"
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateAnalysisView(AnalysisView);
        AccScheduleName.Validate("Analysis View Name", AnalysisView.Code);
        AccScheduleName.Modify(true);
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        AccScheduleLine.SetFilter("Schedule Name", AccScheduleName.Name);
        AccScheduleLine.SetFilter("Cost Center Filter", CostCenter.Code);
        AccScheduleLine.SetFilter("Cost Object Filter", CostObject.Code);
        AccScheduleLine.SetFilter("Cash Flow Forecast Filter", CashFlowForecast."No.");

        // [WHEN] Run export Account Schedule to Excel - Report 29 (Export Acc. Sched. to Excel)
        LibraryReportValidation.SetFileName(AccScheduleName.Name);
        RunExportAccSchedule(AccScheduleLine, AccScheduleName);

        // [THEN] Excel file contains filers for "Center", "Object" and "CashFlow"
        LibraryReportValidation.OpenExcelFile();
        LibraryReportValidation.VerifyCellValue(2, 1, AccScheduleLine.FieldCaption("Cost Center Filter"));
        LibraryReportValidation.VerifyCellValue(2, 2, CostCenter.Code);
        LibraryReportValidation.VerifyCellValue(3, 1, AccScheduleLine.FieldCaption("Cost Object Filter"));
        LibraryReportValidation.VerifyCellValue(3, 2, CostObject.Code);
        LibraryReportValidation.VerifyCellValue(4, 1, AccScheduleLine.FieldCaption("Cash Flow Forecast Filter"));
        LibraryReportValidation.VerifyCellValue(4, 2, CashFlowForecast."No.");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportAccScheduleWithIntroClosingParagraph()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        FinancialReport: Record "Financial Report";
        ColumnLayoutName: Code[10];
        IntroductoryParagraph, ClosingParagraph : Text[100];
    begin
        // [FEATURE] [Excel]
        // [SCENARIO] Financial Report must print introductory and closing paragraphs when defined
        Initialize();

        // [GIVEN] Financial Report with introductory and closing paragraphs
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        FinancialReport.Get(AccScheduleName.Name);
        IntroductoryParagraph := LibraryRandom.RandText(100);
        ClosingParagraph := LibraryRandom.RandText(100);
        FinancialReport.SetIntroductionParagraph(IntroductoryParagraph);
        FinancialReport.SetClosingParagraph(ClosingParagraph);
        FinancialReport.Modify();

        // [WHEN] Print Account Schedule (Report 25)
        LibraryReportValidation.SetFileName(AccScheduleName.Name);
        RunAccountScheduleReportSaveAsExcel(AccScheduleName.Name, ColumnLayoutName);

        // [THEN] Introductory and closing paragraphs are printed
        LibraryReportValidation.OpenExcelFile();
        LibraryReportValidation.VerifyCellValue(16, 1, IntroductoryParagraph);
        LibraryReportValidation.VerifyCellValue(25, 1, ClosingParagraph);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ExportAccScheduleToExcelWithIntroClosingParagraph()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Record "Acc. Schedule Name";
        FinancialReport: Record "Financial Report";
        IntroductoryParagraph, ClosingParagraph : Text[100];
    begin
        // [FEATURE] [Excel]
        // [SCENARIO] Financial Report export to excel must contain introductory and closing paragraphs when defined
        Initialize();

        // [GIVEN] Financial Report with introductory and closing paragraphs
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        FinancialReport.Get(AccScheduleName.Name);
        IntroductoryParagraph := LibraryRandom.RandText(100);
        ClosingParagraph := LibraryRandom.RandText(100);
        FinancialReport.SetIntroductionParagraph(IntroductoryParagraph);
        FinancialReport.SetClosingParagraph(ClosingParagraph);
        FinancialReport.Modify();

        // [WHEN] Print Account Schedule (Report 25)
        LibraryReportValidation.SetFileName(AccScheduleName.Name);
        AccScheduleLine.SetRange("Schedule Name", AccScheduleName.Name);
        AccScheduleLine.SetRange("Date Filter", CalcDate('<-CY>', WorkDate()), CalcDate('<CY>', WorkDate()));
        RunExportAccSchedule(AccScheduleLine, AccScheduleName);

        // [THEN] Introductory and closing paragraphs are printed
        LibraryReportValidation.OpenExcelFile();
        LibraryReportValidation.VerifyCellValue(3, 1, IntroductoryParagraph);
        LibraryReportValidation.VerifyCellValue(9, 1, ClosingParagraph);
    end;

    [Test]
    procedure ExportAccScheduleToExcelWithDimPerspective()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayoutName: Record "Column Layout Name";
        ColumnLayout: Record "Column Layout";
        FinancialReport: Record "Financial Report";
        GenJournalLine: Record "Gen. Journal Line";
        GLAccount: Record "G/L Account";
        DimPerspectiveName: Record "Dimension Perspective Name";
        DimPerspectiveLine: Record "Dimension Perspective Line";
        DimensionValue: array[2] of Record "Dimension Value";
        ExpectedCellValue: Decimal;
        i: Integer;
    begin
        // [FEATURE] [Excel]
        // [SCENARIO] Financial Report export to excel must create and filter by the Dimension Perspective
        Initialize();

        // [GIVEN] Dimension Perspective for two global dimension 1 values
        DimPerspectiveName.Init();
        DimPerspectiveName.Name := LibraryUtility.GenerateRandomCode(DimPerspectiveName.FieldNo(Name), Database::"Dimension Perspective Name");
        DimPerspectiveName."Perspective Type" := DimPerspectiveName."Perspective Type"::Custom;
        DimPerspectiveName.Insert();

        // [GIVEN] A G/L Account with transactions under each dimension value
        LibraryERM.CreateGLAccount(GLAccount);
        for i := 1 to 2 do begin
            LibraryDimension.CreateDimensionValue(DimensionValue[i], LibraryERM.GetGlobalDimensionCode(1));
            LibraryJournals.CreateGenJournalLineWithBatch(
                GenJournalLine, GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"G/L Account",
                GLAccount."No.", LibraryRandom.RandDec(10, 2));
            GenJournalLine.Validate("Shortcut Dimension 1 Code", DimensionValue[i].Code);
            GenJournalLine.Modify(true);
            LibraryERM.PostGeneralJnlLine(GenJournalLine);

            DimPerspectiveLine.Init();
            DimPerspectiveLine.Name := DimPerspectiveName.Name;
            DimPerspectiveLine."Line No." := i * 10000;
            DimPerspectiveLine."Perspective Header" := DimensionValue[i].Code;
            DimPerspectiveLine."Dimension 1 Totaling" := DimensionValue[i].Code;
            DimPerspectiveLine.Insert();
        end;

        // [GIVEN] Financial Report using said Dimension Perspective
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithGLAcc(AccScheduleLine, AccScheduleName.Name, GenJournalLine."Account No.", AccScheduleLine.Show::Yes);
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        CreateColumnLayoutLine(ColumnLayout, ColumnLayoutName.Name, ColumnLayout."Column Type"::"Net Change", '');
        FinancialReport.Get(AccScheduleLine."Schedule Name");
        FinancialReport."Financial Report Column Group" := ColumnLayout."Column Layout Name";
        FinancialReport.DimPerspective := DimPerspectiveName.Name;
        FinancialReport.Modify();

        // [WHEN] The report is exported to Excel
        AccScheduleLine.SetRange("Schedule Name", AccScheduleName.Name);
        AccScheduleLine.SetRange("Date Filter", CalcDate('<-CY>', WorkDate()), CalcDate('<CY>', WorkDate()));
        LibraryReportValidation.SetFileName(AccScheduleName.Name);
        RunExportAccSchedule(AccScheduleLine, AccScheduleName);

        // [THEN] The Excel contains 3 worksheets, one for unfiltered data and one for each dimension value filter
        LibraryReportValidation.OpenExcelFile();
        Assert.AreEqual(3, LibraryReportValidation.CountWorksheets(), 'There should be 3 worksheets, 1 for unfiltered data, 1 for each dimension value filter.');

        // [THEN] The first worksheet contains the unfiltered data
        GLAccount.CalcFields("Net Change");
        ExpectedCellValue := GLAccount."Net Change";
        LibraryReportValidation.VerifyCellValue(7, 3, Format(ExpectedCellValue, 0, 9));

        // [THEN] The following worksheets contain the filtered data for each dimension value
        for i := 1 to 2 do begin
            GLAccount.SetRange("Global Dimension 1 Filter", DimensionValue[i].Code);
            GLAccount.CalcFields("Net Change");
            Assert.IsTrue(LibraryReportValidation.CheckIfValueExistsOnSpecifiedWorksheet(i + 1, Format(GLAccount."Net Change")), StrSubstNo(MissingSheetDataErr, i + 1));
        end;
    end;

    [Test]
    [HandlerFunctions('CopyAccountScheduleWithNewNameRequestPageHandler,CopyAccountScheduleSuccessMessageHandler')]
    [Scope('OnPrem')]
    procedure StanCanCopyExistingAccountScheduleWithNewName()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        NewAccountScheduleName: Code[10];
    begin
        Initialize();

        // Setup
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithGLAcc(AccScheduleLine, AccScheduleName.Name, LibraryERM.CreateGLAccountNo(), AccScheduleLine.Show::Yes);
        NewAccountScheduleName := LibraryUtility.GenerateGUID();

        // Exercise
        Commit();
        LibraryVariableStorage.Enqueue(NewAccountScheduleName);
        CopyAccountSchedule(AccScheduleName.Name);

        // Verify
        AssertAccountScheduleCopyEqualsAccountSchedule(NewAccountScheduleName, AccScheduleName.Name);
        AssertAccountScheduleLineCopyEqualsAccountScheduleLine(NewAccountScheduleName, AccScheduleName.Name);

        // Teardown
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('CopyAccountScheduleMissingNewNameRequestPageHandler')]
    [Scope('OnPrem')]
    procedure StanCannotCopyExistingAccountScheduleWithoutSpecifyingNewName()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
    begin
        Initialize();

        // Setup
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithGLAcc(AccScheduleLine, AccScheduleName.Name, LibraryERM.CreateGLAccountNo(), AccScheduleLine.Show::Yes);

        // Exercise
        Commit();
        asserterror CopyAccountSchedule(AccScheduleName.Name);

        // Verify
        Assert.ExpectedError(TargetNameMissingErr);
    end;

    [Test]
    [HandlerFunctions('CopyAccountScheduleWithNewNameRequestPageHandler')]
    [Scope('OnPrem')]
    procedure StanCannotCopyExistingAccountScheduleWithExistingName()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
    begin
        Initialize();

        // Setup
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithGLAcc(AccScheduleLine, AccScheduleName.Name, LibraryERM.CreateGLAccountNo(), AccScheduleLine.Show::Yes);

        // Exercise
        Commit();
        LibraryVariableStorage.Enqueue(AccScheduleName.Name);
        asserterror CopyAccountSchedule(AccScheduleName.Name);

        // Verify
        Assert.ExpectedError(TargetExistsErr);

        // Teardown
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('CopyAccountScheduleWithNewNameRequestPageHandler')]
    [Scope('OnPrem')]
    procedure StanCannotCopyAccountScheduleWithoutSpecifyingSource()
    var
        MissingAccountScheduleName: Code[10];
        NewAccountScheduleName: Code[10];
    begin
        Initialize();

        // Setup
        MissingAccountScheduleName := LibraryUtility.GenerateGUID();
        NewAccountScheduleName := LibraryUtility.GenerateGUID();

        // Exercise
        Commit();
        LibraryVariableStorage.Enqueue(NewAccountScheduleName);
        asserterror CopyAccountSchedule(MissingAccountScheduleName);

        // Verify
        Assert.ExpectedError(CopySourceNameMissingErr);

        // Teardown
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('CopyAccountScheduleWithNewNameRequestPageHandler')]
    [Scope('OnPrem')]
    procedure StanCannotCopyMultipleExistingAccountSchedulesIntoOne()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleName2: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleLine2: Record "Acc. Schedule Line";
    begin
        Initialize();

        // Setup
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithGLAcc(AccScheduleLine, AccScheduleName.Name, LibraryERM.CreateGLAccountNo(), AccScheduleLine.Show::Yes);

        LibraryERM.CreateAccScheduleName(AccScheduleName2);
        CreateAccScheduleLineWithGLAcc(AccScheduleLine2, AccScheduleName2.Name, LibraryERM.CreateGLAccountNo(), AccScheduleLine2.Show::Yes);

        // Exercise
        Commit();
        asserterror CopyMultipleAccountSchedule(AccScheduleName.Name, AccScheduleName2.Name);

        // Verify
        Assert.ExpectedError(MultipleSourcesErr);

        // Teardown
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('EditSystemAccountScheduleConfirmHandlerNo,OpenOriginalAccountSchedulePageHandler')]
    [Scope('OnPrem')]
    procedure StanSkipsCreatingCopyOfSystemAccountSchedule()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        GeneralLedgerSetup: Record "General Ledger Setup";
        AccountScheduleNames: TestPage "Account Schedule Names";
        OriginalCount: Integer;
    begin
        Initialize();

        // Setup
        OriginalCount := AccScheduleName.Count();
        GeneralLedgerSetup.Get();

        // Excecise
        Commit();
        LibraryVariableStorage.Enqueue(GeneralLedgerSetup."Fin. Rep. for Balance Sheet");

        AccountScheduleNames.OpenEdit();
        AccountScheduleNames.FILTER.SetFilter(Name, GeneralLedgerSetup."Fin. Rep. for Balance Sheet");
        AccountScheduleNames.EditAccountSchedule.Invoke();

        // Verify
        Assert.RecordCount(AccScheduleName, OriginalCount);
    end;

    [Test]
    [HandlerFunctions('MakeCopyOfSystemAccountScheduleConfirmHandlerYes,CopyAccountScheduleWithNewNameRequestPageHandler,CopyAccountScheduleSuccessMessageHandler,MakeCopyAccountSchedulePageHandler')]
    [Scope('OnPrem')]
    procedure StanConfirmsCreatingCopyOfSystemAccountSchedule()
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        AccountScheduleNames: TestPage "Account Schedule Names";
        NewAccountScheduleName: Code[10];
    begin
        Initialize();

        // Setup
        GeneralLedgerSetup.Get();
        NewAccountScheduleName := LibraryUtility.GenerateGUID();

        // Excecise
        Commit();

        LibraryVariableStorage.Enqueue(NewAccountScheduleName); // Once for the Copy Account Schedule request page handler
        LibraryVariableStorage.Enqueue(NewAccountScheduleName); // Another for the Account Schedule page handler

        AccountScheduleNames.OpenEdit();
        AccountScheduleNames.FILTER.SetFilter(Name, GeneralLedgerSetup."Fin. Rep. for Balance Sheet");
        AccountScheduleNames.EditAccountSchedule.Invoke();

        // Verify
        AssertAccountScheduleCopyEqualsAccountSchedule(
          NewAccountScheduleName, GeneralLedgerSetup."Fin. Rep. for Balance Sheet");
        AssertAccountScheduleLineCopyEqualsAccountScheduleLine(
          NewAccountScheduleName, GeneralLedgerSetup."Fin. Rep. for Balance Sheet");

        // Teardown
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('MakeCopyOfSystemAccountScheduleConfirmHandlerYes,CopyAccountScheduleWithNewNameRequestPageHandler,CopyAccountScheduleSuccessMessageHandler,ShowNothingAccountSchedulePageHandler')]
    [Scope('OnPrem')]
    procedure StanEditsCreatedCopyOfSystemAccountScheduleWithoutImpactOnSystemAccountSchedule()
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        AccountScheduleNames: TestPage "Account Schedule Names";
        NewAccountScheduleName: Code[10];
    begin
        Initialize();

        // Setup
        GeneralLedgerSetup.Get();
        NewAccountScheduleName := LibraryUtility.GenerateGUID();

        // Excecise
        Commit();

        LibraryVariableStorage.Enqueue(NewAccountScheduleName); // Once for the Copy Account Schedule request page handler
        LibraryVariableStorage.Enqueue(NewAccountScheduleName); // Another for the Account Schedule page handler

        AccountScheduleNames.OpenEdit();
        AccountScheduleNames.FILTER.SetFilter(Name, GeneralLedgerSetup."Fin. Rep. for Balance Sheet");
        AccountScheduleNames.EditAccountSchedule.Invoke();

        // Verify
        AssertAccountScheduleCopyEqualsAccountSchedule(
          NewAccountScheduleName, GeneralLedgerSetup."Fin. Rep. for Balance Sheet");
        AssertAccountScheduleLineCopyEqualsAccountScheduleLineExceptShow(
          NewAccountScheduleName, GeneralLedgerSetup."Fin. Rep. for Balance Sheet");

        // Teardown
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure AccScheduleCaptionIncludesNameAndDescription()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleMgt: Codeunit AccSchedManagement;
    begin
        // [SCENARIO] Account Schedule caption will include name and description if possible
        Initialize();

        // [GIVEN] Account schedule with only name
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        AccScheduleName.Description := '';
        AccScheduleName.Modify();

        // [THEN] Caption includes name only
        Assert.AreEqual(
            AccScheduleName.Name,
            AccScheduleMgt.GetAccountScheduleCaption(AccScheduleName.Name),
            'Caption should include name only when description is empty.');

        // [GIVEN] Account schedule with name and description
        AccScheduleName.Description := CopyStr(LibraryRandom.RandText(MaxStrLen(AccScheduleName.Description)), 1, MaxStrLen(AccScheduleName.Description));
        AccScheduleName.Modify();

        // [THEN] Caption includes name and description
        Assert.AreEqual(
            StrSubstNo('%1 (%2)', AccScheduleName.Description, AccScheduleName.Name),
            AccScheduleMgt.GetAccountScheduleCaption(AccScheduleName.Name),
            'Caption should include name and description when description has a value.');
    end;

    [Test]
    [HandlerFunctions('RHAccountSchedule')]
    [Scope('OnPrem')]
    procedure TotalingDimensionValuesCanBeUsedAsFiltersInAccountScheduleWithAnalysisViewReport()
    var
        FinancialReport: Record "Financial Report";
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        AnalysisView: Record "Analysis View";
        ColumnLayoutName: Record "Column Layout Name";
        ColumnLayout: Record "Column Layout";
        DimensionValue: array[4] of Record "Dimension Value";
        TotalingDimensionValue: array[4] of Record "Dimension Value";
        GenJournalLine: Record "Gen. Journal Line";
        DimSetID: Integer;
        i: Integer;
    begin
        // [FEATURE] [Dimension] [Analysis View]
        // [SCENARIO 297118] Totaling dimension values of dimensions set up in Analysis View can be used as filters in Account Schedule report.
        Initialize();

        // [GIVEN] Four custom dimensions.
        // [GIVEN] Each dimension has a standard value and a totaling value.
        for i := 1 to ArrayLen(DimensionValue) do begin
            LibraryDimension.CreateDimWithDimValue(DimensionValue[i]);
            DimSetID := LibraryDimension.CreateDimSet(DimSetID, DimensionValue[i]."Dimension Code", DimensionValue[i].Code);

            LibraryDimension.CreateDimensionValue(TotalingDimensionValue[i], DimensionValue[i]."Dimension Code");
            TotalingDimensionValue[i].Validate("Dimension Value Type", TotalingDimensionValue[i]."Dimension Value Type"::"End-Total");
            TotalingDimensionValue[i].Validate(Totaling, DimensionValue[i].Code);
            TotalingDimensionValue[i].Modify(true);
        end;

        // [GIVEN] Create gen. journal line with dimension set ID that includes all four dimensions.
        // [GIVEN] Post the gen. journal for "X" LCY to g/l account "A".
        LibraryJournals.CreateGenJournalLineWithBatch(
          GenJournalLine, GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"G/L Account",
          LibraryERM.CreateGLAccountNo(), LibraryRandom.RandDec(10, 2));
        GenJournalLine.Validate("Dimension Set ID", DimSetID);
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // [GIVEN] Account schedule WITH an analysis view.
        // [GIVEN] Set up g/l account no. "A" on the account schedule line.
        CreateAccScheduleNameWithViewAndDimensions(AccScheduleName, DimensionValue);
        CreateAccScheduleLineWithGLAcc(AccScheduleLine, AccScheduleName.Name, GenJournalLine."Account No.", AccScheduleLine.Show::Yes);
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        CreateColumnLayoutLine(ColumnLayout, ColumnLayoutName.Name, ColumnLayout."Column Type"::"Net Change", '');
        FinancialReport.Get(AccScheduleName.Name);
        FinancialReport."Financial Report Column Group" := ColumnLayout."Column Layout Name";
        FinancialReport.Modify();

        // [GIVEN] Update the analysis view.
        AnalysisView.Get(AccScheduleName."Analysis View Name");
        LibraryERM.UpdateAnalysisView(AnalysisView);

        // [WHEN] Run Account Schedule report, use the totaling dimension values as filters.
        RunAccountScheduleReportWithDims(AccScheduleName.Name, ColumnLayoutName.Name, TotalingDimensionValue);

        // [THEN] The report shows the account schedule line with amount = "X".
        LibraryReportDataset.LoadDataSetFile();
        LibraryReportDataset.AssertElementWithValueExists('Acc__Schedule_Line_Description', AccScheduleLine.Description);
        LibraryReportDataset.MoveToRow(LibraryReportDataset.FindRow('Acc__Schedule_Line_Line_No', AccScheduleLine."Line No.") + 1);
        LibraryReportDataset.AssertCurrentRowValueEquals('ColumnValuesAsText', Format(GenJournalLine.Amount));
    end;

    [Test]
    [HandlerFunctions('RHAccountSchedule')]
    [Scope('OnPrem')]
    procedure TotalingDimensionValuesCanBeUsedAsFiltersInAccountScheduleWithoutAnalysisViewReport()
    var
        FinancialReport: Record "Financial Report";
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayoutName: Record "Column Layout Name";
        ColumnLayout: Record "Column Layout";
        DimensionValue: array[4] of Record "Dimension Value";
        TotalingDimensionValue: array[4] of Record "Dimension Value";
        GenJournalLine: Record "Gen. Journal Line";
        DimSetID: Integer;
        i: Integer;
    begin
        // [FEATURE] [Dimension]
        // [SCENARIO 297118] Totaling dimension values of global dimensions can be used as filters in Account Schedule report.
        Initialize();

        // [GIVEN] Create a new standard value to each of two global dimensions.
        // [GIVEN] Create a a new totaling value to each of two global dimensions.
        for i := 1 to 2 do begin
            LibraryDimension.CreateDimensionValue(DimensionValue[i], LibraryERM.GetGlobalDimensionCode(i));
            DimSetID := LibraryDimension.CreateDimSet(DimSetID, DimensionValue[i]."Dimension Code", DimensionValue[i].Code);
            LibraryDimension.CreateDimensionValue(TotalingDimensionValue[i], LibraryERM.GetGlobalDimensionCode(i));
            TotalingDimensionValue[i].Validate("Dimension Value Type", TotalingDimensionValue[i]."Dimension Value Type"::"End-Total");
            TotalingDimensionValue[i].Validate(Totaling, DimensionValue[i].Code);
            TotalingDimensionValue[i].Modify(true);
        end;

        // [GIVEN] Create gen. journal line with dimension set ID that includes both global dimensions.
        // [GIVEN] Post the gen. journal for "X" LCY to g/l account "A".
        LibraryJournals.CreateGenJournalLineWithBatch(
          GenJournalLine, GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"G/L Account",
          LibraryERM.CreateGLAccountNo(), LibraryRandom.RandDec(10, 2));
        GenJournalLine.Validate("Dimension Set ID", DimSetID);
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // [GIVEN] Account schedule WITHOUT an analysis view.
        // [GIVEN] Set up g/l account no. "A" on the account schedule line.
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithGLAcc(AccScheduleLine, AccScheduleName.Name, GenJournalLine."Account No.", AccScheduleLine.Show::Yes);
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        CreateColumnLayoutLine(ColumnLayout, ColumnLayoutName.Name, ColumnLayout."Column Type"::"Net Change", '');
        FinancialReport.Get(AccScheduleLine."Schedule Name");
        FinancialReport."Financial Report Column Group" := ColumnLayout."Column Layout Name";
        FinancialReport.Modify();

        // [WHEN] Run Account Schedule report, use the totaling global dimension values as filters.
        RunAccountScheduleReportWithDims(AccScheduleName.Name, ColumnLayoutName.Name, TotalingDimensionValue);

        // [THEN] The report shows the account schedule line with amount = "X".
        LibraryReportDataset.LoadDataSetFile();
        LibraryReportDataset.AssertElementWithValueExists('Acc__Schedule_Line_Description', AccScheduleLine.Description);
        LibraryReportDataset.MoveToRow(LibraryReportDataset.FindRow('Acc__Schedule_Line_Line_No', AccScheduleLine."Line No.") + 1);
        LibraryReportDataset.AssertCurrentRowValueEquals('ColumnValuesAsText', Format(GenJournalLine.Amount));
    end;

    [Test]
    [HandlerFunctions('AccScheduleLineRowFormulaMessageHandler')]
    [Scope('OnPrem')]
    procedure AccountScheduleVarianceDrillDownPrintsColumnLayoutFormula()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayoutName: Record "Column Layout Name";
        ColumnLayout: Record "Column Layout";
        AccSchedManagement: Codeunit AccSchedManagement;
        PeriodType: Option Day,Week,Month,Quarter,Year,"Accounting Period";
    begin
        // [FEATURE] [UI]
        // [SCENARIO 316821] Variance drill down shows column layout formula when both account schedule and column layout contains formula.
        Initialize();

        // [GIVEN] Account schedule with formula totaling type and column layout with formula column type.
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLine(
          AccScheduleLine,
          AccScheduleName.Name,
          AccScheduleLine."Totaling Type"::Formula,
          Format(LibraryRandom.RandInt(1000)));
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        CreateColumnLayoutLine(
          ColumnLayout,
          ColumnLayoutName.Name,
          ColumnLayout."Column Type"::Formula,
          Format(LibraryRandom.RandInt(1000)));
        LibraryVariableStorage.Enqueue(ColumnLayout.Formula);

        // [WHEN] Invoke drill down on Acc. Schedule Line from Acc. Schedule Overview page (AccScheduleLineRowFormulaMessageHandler handler).
        AccSchedManagement.DrillDownFromOverviewPage(ColumnLayout, AccScheduleLine, PeriodType::Year);

        // [THEN] The message prints formula from column layout.
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure FieldShowSetupForAlwaysValueCorrectlyInColumnLayout()
    var
        ColumnLayoutName: Record "Column Layout Name";
        ColumnLayout: Record "Column Layout";
        ColumnLayoutNames: TestPage "Column Layout Names";
        ColumnLayoutPage: TestPage "Column Layout";
    begin
        // [FEATURE] [UI]
        // [SCENARIO 350308] Change field Show in Column Layout to Always
        // [GIVEN] Created Column Layout Name
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);

        // [WHEN] Opened page ColumnLayoutPage and set Show = "When Negative"
        ColumnLayoutNames.OpenView();
        ColumnLayoutNames.GoToKey(ColumnLayoutName.Name);
        ColumnLayoutPage.Trap();
        ColumnLayoutNames.EditColumnLayoutSetup.Invoke();
        ColumnLayoutPage.Show.SetValue(ColumnLayout.Show::"When Negative");

        // [WHEN] Set Show = Always
        ColumnLayoutPage.Show.SetValue(ColumnLayout.Show::Always);

        // [THEN] Show validated correctly and equal to Always
        ColumnLayoutPage.Show.AssertEquals(ColumnLayout.Show::Always);
    end;

    [Test]
    [HandlerFunctions('AccountScheduleSetSkipEmptyLinesRequestHandler')]
    [Scope('OnPrem')]
    procedure AccountScheduleReportForEmptyTotalingSkipEmptyLinesYes()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: Record "Column Layout";
    begin
        // [FEATURE] [Report]
        // [SCENARIO 316070] Account Schedule report prints lines with empty Totaling and Show=Yes when SkipEmptyLines = true
        Initialize();

        // [GIVEN] Account Schedule Name
        CreateColumnLayout(ColumnLayout);
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        // [GIVEN] Line 10000 with empty Totaling and Show=Yes
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        AccScheduleLine.TestField(Totaling, '');
        AccScheduleLine.TestField(Show, "Acc. Schedule Line Show"::Yes);

        Commit();
        AccScheduleName.SetRecFilter();

        // [WHEN] Run Account Schedule report with "Show Zero Amount Lines" = yes
        LibraryVariableStorage.Enqueue(AccScheduleName.Name);
        LibraryVariableStorage.Enqueue(ColumnLayout."Column Layout Name");
        RunAccountScheduleReportAndLoad(AccScheduleName);

        // [THEN] LineSkipped = false for line 10000
        LibraryReportDataset.MoveToRow(LibraryReportDataset.FindRow('Acc__Schedule_Line_Line_No', AccScheduleLine."Line No.") + 1);
        LibraryReportDataset.AssertCurrentRowValueEquals('LineSkipped', false);
    end;

    [Test]
    [HandlerFunctions('AccountScheduleSetPrintCurrSymbolRequestHandler')]
    [Scope('OnPrem')]
    procedure AccountScheduleReportCurrencySymbol()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: Record "Column Layout";
        LocalCurrencySymbol: Text[10];
        AccountNo: Code[20];
        Amount: Decimal;
    begin
        // [FEATURE] [Report]
        // [SCENARIO 365423] Account Schedule report prints currency symbol for the amounts if "Show Currency Symbol" = yes
        Initialize();

        // [GIVEN] GLSetup with local currency symbol '$' specified
        LocalCurrencySymbol := UpdateGLSetupLocalCurrencySymbol();

        // [GIVEN] Create G/L Account account "A" and post entry with amount 100
        Amount := LibraryRandom.RandDec(100, 2);
        AccountNo := CreateGLAccountWithNetChange(Amount);

        // [GIVEN] Create account schedule line for account "A"
        CreateColumnLayout(ColumnLayout);
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        AccScheduleLine.Validate(Totaling, AccountNo);
        AccScheduleLine.Modify();

        // [WHEN] Run Account Schedule report with "Show Currency Symbol" = yes
        Commit();
        AccScheduleName.SetRecFilter();
        LibraryVariableStorage.Enqueue(AccScheduleName.Name);
        LibraryVariableStorage.Enqueue(ColumnLayout."Column Layout Name");
        LibraryVariableStorage.Enqueue(false); // Use additionan currency amounts
        RunAccountScheduleReportAndLoad(AccScheduleName);

        // [THEN] The report prints "$100"
        LibraryReportDataset.MoveToRow(LibraryReportDataset.FindRow('Acc__Schedule_Line_Line_No', AccScheduleLine."Line No.") + 1);
        LibraryReportDataset.AssertCurrentRowValueEquals('ColumnValuesAsText', StrSubstNo('%1%2', LocalCurrencySymbol, Amount));
    end;

    [Test]
    [HandlerFunctions('AccountScheduleSetPrintCurrSymbolRequestHandler')]
    [Scope('OnPrem')]
    procedure AccountScheduleReportAdditionalCurrencySymbol()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: Record "Column Layout";
        Currency: Record Currency;
        GLAccount: Record "G/L Account";
        ExchRate: Decimal;
    begin
        // [FEATURE] [Report]
        // [SCENARIO 365423] Account Schedule report prints currency symbol for the amounts if "Show Currency Symbol" = yes and "Show Amounts in Add. Reporting Currency" = yes
        Initialize();

        // [GIVEN] Additional currency "USD" with symbol "$" specified for GLSetup
        ExchRate := LibraryRandom.RandDecInRange(2, 10, 2);
        Currency.Get(LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), ExchRate, ExchRate));
        Currency.Validate(Symbol, '$');
        Currency.Modify();
        UpdateGLSetupAddReportingCurrency(Currency.Code);

        // [GIVEN] Create G/L Account account "A" and post entry with Add. Currency Amount = 100
        GLAccount.Get(CreateGLAccountWithNetChange(LibraryRandom.RandDec(100, 2)));
        GLAccount.CalcFields("Additional-Currency Net Change");

        // [GIVEN] Create account schedule line for account "A"
        CreateColumnLayout(ColumnLayout);
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        AccScheduleLine.Validate(Totaling, GLAccount."No.");
        AccScheduleLine.Modify();

        // [WHEN] Run Account Schedule report with "Show Currency Symbol" = yes and "Show Amounts in Add. Reporting Currency" = yes
        Commit();
        AccScheduleName.SetRecFilter();
        LibraryVariableStorage.Enqueue(AccScheduleName.Name);
        LibraryVariableStorage.Enqueue(ColumnLayout."Column Layout Name");
        LibraryVariableStorage.Enqueue(true); // Use additionan currency amounts
        RunAccountScheduleReportAndLoad(AccScheduleName);

        // [THEN] The report prints "$100"
        LibraryReportDataset.MoveToRow(LibraryReportDataset.FindRow('Acc__Schedule_Line_Line_No', AccScheduleLine."Line No.") + 1);
        LibraryReportDataset.AssertCurrentRowValueEquals('ColumnValuesAsText', StrSubstNo('%1%2', Currency.Symbol, GLAccount."Additional-Currency Net Change"));
    end;

    [Test]
    [HandlerFunctions('AccountScheduleSetPrintZeroAmountRequestHandler')]
    [Scope('OnPrem')]
    procedure AccountScheduleReportCurrencySymbol_ZeroAmount_EmptyTotaling()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: Record "Column Layout";
    begin
        // [FEATURE] [Report]
        // [SCENARIO 365423] Account Schedule report does not Show Currency Symbol for empty Totaling line if "Show Currency Symbol" = yes and "Show Empty Amount Type" = Blank
        Initialize();

        // [GIVEN] Create account schedule line 1 with empty Totaling
        CreateColumnLayout(ColumnLayout);
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        AccScheduleLine.TestField(Totaling, '');

        // [WHEN] Run Account Schedule report with "Show Currency Symbol" = yes and "Show Empty Amount Type" = Blank
        Commit();
        AccScheduleName.SetRecFilter();
        LibraryVariableStorage.Enqueue(AccScheduleName.Name);
        LibraryVariableStorage.Enqueue(ColumnLayout."Column Layout Name");
        LibraryVariableStorage.Enqueue("Show Empty Amount Type"::Blank);
        RunAccountScheduleReportAndLoad(AccScheduleName);

        // [THEN] The report prints empty value
        LibraryReportDataset.MoveToRow(LibraryReportDataset.FindRow('Acc__Schedule_Line_Line_No', AccScheduleLine."Line No.") + 1);
        LibraryReportDataset.AssertCurrentRowValueEquals('ColumnValuesAsText', '');
    end;

    [Test]
    [HandlerFunctions('AccountScheduleSetPrintZeroAmountRequestHandler')]
    [Scope('OnPrem')]
    procedure AccountScheduleReportCurrencySymbol_ZeroAmount_ShowEmptyAmountTypeBlank()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: Record "Column Layout";
        AccountNo: Code[20];
    begin
        // [FEATURE] [Report]
        // [SCENARIO 365423] Account Schedule report does not Show Currency Symbol for zero cell value line if "Show Currency Symbol" = yes and "Show Empty Amount Type" = Blank
        Initialize();

        // [GIVEN] Create account schedule line for account "A" with zero balance
        CreateColumnLayout(ColumnLayout);
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        AccountNo := LibraryERM.CreateGLAccountNo();
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        AccScheduleLine.Validate(Totaling, AccountNo);
        AccScheduleLine.Modify();

        // [WHEN] Run Account Schedule report with "Show Currency Symbol" = yes and "Show Empty Amount Type" = Blank
        Commit();
        AccScheduleName.SetRecFilter();
        LibraryVariableStorage.Enqueue(AccScheduleName.Name);
        LibraryVariableStorage.Enqueue(ColumnLayout."Column Layout Name");
        LibraryVariableStorage.Enqueue("Show Empty Amount Type"::Blank);
        RunAccountScheduleReportAndLoad(AccScheduleName);

        // [THEN] The report prints empty value for line 2
        LibraryReportDataset.MoveToRow(LibraryReportDataset.FindRow('Acc__Schedule_Line_Line_No', AccScheduleLine."Line No.") + 1);
        LibraryReportDataset.AssertCurrentRowValueEquals('ColumnValuesAsText', '');
    end;

    [Test]
    [HandlerFunctions('AccountScheduleSetPrintZeroAmountRequestHandler')]
    [Scope('OnPrem')]
    procedure AccountScheduleReportCurrencySymbol_ZeroAmount_ShowEmptyAmountTypeDash()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: Record "Column Layout";
        AccountNo: Code[20];
    begin
        // [FEATURE] [Report]
        // [SCENARIO 365423] Account Schedule report does not Show Currency Symbol for zero cell value line if "Show Currency Symbol" = yes and "Show Empty Amount Type" = Dash
        Initialize();

        // [GIVEN] Create account schedule line for account "A" with zero balance
        CreateColumnLayout(ColumnLayout);
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        AccountNo := LibraryERM.CreateGLAccountNo();
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        AccScheduleLine.Validate(Totaling, AccountNo);
        AccScheduleLine.Modify();

        // [WHEN] Run Account Schedule report with "Show Currency Symbol" = yes and "Show Empty Amount Type" = Dash
        Commit();
        AccScheduleName.SetRecFilter();
        LibraryVariableStorage.Enqueue(AccScheduleName.Name);
        LibraryVariableStorage.Enqueue(ColumnLayout."Column Layout Name");
        LibraryVariableStorage.Enqueue("Show Empty Amount Type"::Dash);
        RunAccountScheduleReportAndLoad(AccScheduleName);

        // [THEN] The report prints dash for line 2
        LibraryReportDataset.MoveToRow(LibraryReportDataset.FindRow('Acc__Schedule_Line_Line_No', AccScheduleLine."Line No.") + 1);
        LibraryReportDataset.AssertCurrentRowValueEquals('ColumnValuesAsText', '-');
    end;

    [Test]
    [HandlerFunctions('AccountScheduleSetPrintZeroAmountRequestHandler')]
    [Scope('OnPrem')]
    procedure AccountScheduleReportCurrencySymbol_ZeroAmount_ShowEmptyAmountTypeZero_EmptyTotaling()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: Record "Column Layout";
    begin
        // [FEATURE] [Report]
        // [SCENARIO 365423] Account Schedule report does not Show Currency Symbol for empty line if "Show Currency Symbol" = yes and "Show Empty Amount Type" = Zero
        Initialize();

        // [GIVEN] Create account schedule line 1 with empty Totaling
        CreateColumnLayout(ColumnLayout);
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        AccScheduleLine.TestField(Totaling, '');

        // [WHEN] Run Account Schedule report with "Show Currency Symbol" = yes and "Show Empty Amount Type" = Zero
        Commit();
        AccScheduleName.SetRecFilter();
        LibraryVariableStorage.Enqueue(AccScheduleName.Name);
        LibraryVariableStorage.Enqueue(ColumnLayout."Column Layout Name");
        LibraryVariableStorage.Enqueue("Show Empty Amount Type"::Zero);
        RunAccountScheduleReportAndLoad(AccScheduleName);

        // [THEN] The report prints empty value for line 1
        LibraryReportDataset.MoveToRow(LibraryReportDataset.FindRow('Acc__Schedule_Line_Line_No', AccScheduleLine."Line No.") + 1);
        LibraryReportDataset.AssertCurrentRowValueEquals('ColumnValuesAsText', '');
    end;

    [Test]
    [HandlerFunctions('AccountScheduleSetPrintZeroAmountRequestHandler')]
    [Scope('OnPrem')]
    procedure AccountScheduleReportCurrencySymbol_ZeroAmount_ShowEmptyAmountTypeZero_CellValueZero()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: Record "Column Layout";
        LocalCurrencySymbol: Text[10];
        MatrixMgt: Codeunit "Matrix Management";
        AccountNo: Code[20];
        ZeroDecimal: Decimal;
    begin
        // [FEATURE] [Report]
        // [SCENARIO 365423] Account Schedule report prints currency symbol for zero cell value line if "Show Currency Symbol" = yes and "Show Empty Amount Type" = Zero
        Initialize();

        // [GIVEN] GLSetup with local currency symbol '$' specified
        LocalCurrencySymbol := UpdateGLSetupLocalCurrencySymbol();

        // [GIVEN] Create account schedule line for account "A" with zero balance
        CreateColumnLayout(ColumnLayout);
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        AccountNo := LibraryERM.CreateGLAccountNo();
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        AccScheduleLine.Validate(Totaling, AccountNo);
        AccScheduleLine.Modify();

        // [WHEN] Run Account Schedule report with "Show Currency Symbol" = yes
        Commit();
        AccScheduleName.SetRecFilter();
        LibraryVariableStorage.Enqueue(AccScheduleName.Name);
        LibraryVariableStorage.Enqueue(ColumnLayout."Column Layout Name");
        LibraryVariableStorage.Enqueue("Show Empty Amount Type"::Zero);
        RunAccountScheduleReportAndLoad(AccScheduleName);

        // [THEN] The report prints "$0"
        LibraryReportDataset.Reset();
        LibraryReportDataset.MoveToRow(LibraryReportDataset.FindRow('Acc__Schedule_Line_Line_No', AccScheduleLine."Line No.") + 1);
        LibraryReportDataset.AssertCurrentRowValueEquals(
            'ColumnValuesAsText',
            StrSubstNo(
                '%1%2',
                LocalCurrencySymbol,
                Format(ZeroDecimal, 0, MatrixMgt.FormatRoundingFactor("Analysis Rounding Factor"::None, false))));
    end;

    [Test]
    [HandlerFunctions('AccountScheduleSetPrintCurrSymbolRequestHandler')]
    [Scope('OnPrem')]
    procedure AccountScheduleReportCurrencySymbolLineAmountFormula()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: Record "Column Layout";
        LocalCurrencySymbol: Text[10];
        AccountNo: array[2] of Code[20];
        Amount: array[2] of Decimal;
        i: Integer;
    begin
        // [FEATURE] [Report]
        // [SCENARIO 365423] Account Schedule report shows Currency Symbol for line simple formula which calculates amount
        Initialize();

        // [GIVEN] GLSetup with local currency symbol '$' specified
        LocalCurrencySymbol := UpdateGLSetupLocalCurrencySymbol();

        // [GIVEN] Create G/L Account accounts "A" and post entry with amount 100, "B" with amount 200
        for i := 1 to 2 do begin
            Amount[i] := LibraryRandom.RandDec(100, 2);
            AccountNo[i] := CreateGLAccountWithNetChange(Amount[i]);
        end;
        // [GIVEN] Create account schedule lines for account "A" and "B"
        CreateColumnLayout(ColumnLayout);
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        for i := 1 to 2 do begin
            LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
            AccScheduleLine."Row No." := Format(i);
            AccScheduleLine.Validate(Totaling, AccountNo[i]);
            AccScheduleLine.Modify();
        end;
        // [GIVEN] Create account schedule line with formula
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        AccScheduleLine.Validate("Totaling Type", "Acc. Schedule Line Totaling Type"::Formula);
        AccScheduleLine.Validate(Totaling, '-1-2');
        AccScheduleLine.Modify();

        // [WHEN] Run Account Schedule report with "Show Currency Symbol" = yes
        Commit();
        AccScheduleName.SetRecFilter();
        LibraryVariableStorage.Enqueue(AccScheduleName.Name);
        LibraryVariableStorage.Enqueue(ColumnLayout."Column Layout Name");
        LibraryVariableStorage.Enqueue(false); // Use additionan currency amounts
        RunAccountScheduleReportAndLoad(AccScheduleName);

        // [THEN] The report prints "-$300" without currency symbol
        LibraryReportDataset.AssertElementWithValueExists(
            'ColumnValuesAsText',
            StrSubstNo(
                '%1%2',
                    LocalCurrencySymbol,
                    Format(-Amount[1] - Amount[2])));
    end;

    [Test]
    [HandlerFunctions('AccountScheduleSetPrintCurrSymbolRequestHandler')]
    [Scope('OnPrem')]
    procedure AccountScheduleReportSkipCurrencySymbolLineFormula()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: Record "Column Layout";
        AccountNo: array[2] of Code[20];
        Amount: array[2] of Decimal;
        i: Integer;
    begin
        // [FEATURE] [Report]
        // [SCENARIO 365423] Account Schedule report does not show Currency Symbol for line formula with "Hide Currency Symbol" = Yes
        Initialize();

        // [GIVEN] GLSetup with local currency symbol '$' specified
        UpdateGLSetupLocalCurrencySymbol();

        // [GIVEN] Create G/L Account accounts "A" and post entry with amount 100, "B" with amount 200
        for i := 1 to 2 do begin
            Amount[i] := LibraryRandom.RandDec(100, 2);
            AccountNo[i] := CreateGLAccountWithNetChange(Amount[i]);
        end;
        // [GIVEN] Create account schedule lines for account "A" and "B"
        CreateColumnLayout(ColumnLayout);
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        for i := 1 to 2 do begin
            LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
            AccScheduleLine."Row No." := Format(i);
            AccScheduleLine.Validate(Totaling, AccountNo[i]);
            AccScheduleLine.Modify();
        end;
        // [GIVEN] Create account schedule line with formula 1/2 and "Hide Currency Symbol" = Yes
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        AccScheduleLine.Validate("Totaling Type", "Acc. Schedule Line Totaling Type"::Formula);
        AccScheduleLine.Validate(Totaling, '1/2');
        AccScheduleLine.Validate("Hide Currency Symbol", true);
        AccScheduleLine.Modify();

        // [WHEN] Run Account Schedule report with "Show Currency Symbol" = yes
        Commit();
        AccScheduleName.SetRecFilter();
        LibraryVariableStorage.Enqueue(AccScheduleName.Name);
        LibraryVariableStorage.Enqueue(ColumnLayout."Column Layout Name");
        LibraryVariableStorage.Enqueue(false); // Use additionan currency amounts
        RunAccountScheduleReportAndLoad(AccScheduleName);

        // [THEN] The report prints "0.5" without currency symbol
        LibraryReportDataset.AssertElementWithValueExists('ColumnValuesAsText', Format(Round(Amount[1] / Amount[2])));
    end;

    [Test]
    [HandlerFunctions('AccountScheduleSkipEmptyLinesShowEmptyAmountTypeRequestHandler')]
    [Scope('OnPrem')]
    procedure AccountScheduleReportSkipEmptyLinesYes_ShowEmptyAmountTypeZero()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: Record "Column Layout";
    begin
        // [FEATURE] [Report]
        // [SCENARIO 316070] Account Schedule report does not print line with zero balance when SkipEmptyLines = true and "Show Empty Amount Type" = Zero
        Initialize();

        // [GIVEN] Create account schedule line for account "A" wit zero balance
        CreateColumnLayout(ColumnLayout);
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        AccScheduleLine.Validate(Totaling, LibraryERM.CreateGLAccountNo());
        AccScheduleLine.Modify();

        // [WHEN] Run Account Schedule report with "Show Zero Amount Lines" = yes and "Show Empty Amount Type" = Zero
        Commit();
        AccScheduleName.SetRecFilter();
        LibraryVariableStorage.Enqueue(AccScheduleName.Name);
        LibraryVariableStorage.Enqueue(ColumnLayout."Column Layout Name");
        LibraryVariableStorage.Enqueue("Show Empty Amount Type"::Zero);
        RunAccountScheduleReportAndLoad(AccScheduleName);

        // [THEN] LineSkipped = true for line 10000
        LibraryReportDataset.MoveToRow(LibraryReportDataset.FindRow('Acc__Schedule_Line_Line_No', AccScheduleLine."Line No.") + 1);
        LibraryReportDataset.AssertCurrentRowValueEquals('LineSkipped', true);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure AccountScheduleResetColumnLayoutOnAccountScheduleChange()
    var
        AccScheduleName: array[2] of Record "Acc. Schedule Name";
        FinancialReport: array[2] of Record "Financial Report";
        ColumnLayoutName: Record "Column Layout Name";
        ColumnHeader: Text[30];
        FinancialReports: Testpage "Financial Reports";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
        AccountSchedule1CurrentColumnName: Text;
    begin
        // [FEATURE] [Report]
        // [SCENARIO 423715] Account Schedule Overview not show Column Layout from previous opened Account Schedule
        Initialize();

        // [GIVEN] Column Layout "CL"
        ColumnHeader := LibraryUtility.GenerateGUID();
        ColumnLayoutName.Get(CreateColumnLayoutWithName(ColumnHeader[1]));

        // [GIVEN] Account Schedule "AS1" with empty Default Column Layout, Account Schedule "AS2" with "Default Column Layout" = "CL"
        LibraryERM.CreateAccScheduleName(AccScheduleName[1]);
        LibraryERM.CreateAccScheduleName(AccScheduleName[2]);
        FinancialReport[1].Get(AccScheduleName[1].Name);
        FinancialReport[2].Get(AccScheduleName[2].Name);
        FinancialReport[2].Validate("Financial Report Column Group", ColumnLayoutName.Name);
        FinancialReport[2].Modify();

        // [GIVEN] Account Schedule Overview page is opened for "AS1"
        FinancialReports.OpenEdit();
        FinancialReports.Filter.SetFilter(Name, AccScheduleName[1].Name);
        AccScheduleOverview.Trap();
        FinancialReports.Overview.Invoke();

        // [GIVEN] As "AS1" has empty "Default Column Layout", Current Column Name = "Default" (w1)
        AccountSchedule1CurrentColumnName := AccScheduleOverview.CurrentColumnName.Value();
        AccScheduleOverview.Close();

        // [WHEN] Account Schedule Overview page is opened for "AS2"
        FinancialReports.Filter.SetFilter(Name, AccScheduleName[2].Name);
        AccScheduleOverview.Trap();
        FinancialReports.Overview.Invoke();

        // [THEN] As "AS2" has empty "Default Column Layout", Current Column Name = "CL" (w1)
        AccScheduleOverview.CurrentColumnName.AssertEquals(ColumnLayoutName.Name);
        AccScheduleOverview.Close();

        // [WHEN] Account Schedule Overview page is reopened for "AS1"
        FinancialReports.Filter.SetFilter(Name, AccScheduleName[1].Name);
        AccScheduleOverview.Trap();
        FinancialReports.Overview.Invoke();

        // [GIVEN] Current Column Name has not changed and is equal to previous value = "Default" (w1)
        AccScheduleOverview.CurrentColumnName.AssertEquals(AccountSchedule1CurrentColumnName);
        AccScheduleOverview.Close();
    end;

    [Test]
    [HandlerFunctions('CopyColumnLayoutWithNewNameRequestPageHandler,CopyColumnLayoutSuccessMessageHandler')]
    [Scope('OnPrem')]
    procedure CopyColumnLayoutWithNewName()
    var
        ColumnLayoutName: Record "Column Layout Name";
        ColumnLayout: Record "Column Layout";
        NewColumnLayoutName: Code[10];
        i: Integer;
    begin
        // [FEATURE] [Copy Column Layout]
        // [SCENARIO 427289] User is able to copy column layout name with related column layouts from "Column Layout Names" page
        Initialize();

        // [GIVEN] Column layout name "CLM"
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        // [GIVEN] 5 column layouts
        for i := 1 to LibraryRandom.RandIntInRange(5, 10) do
            CreateSimpleColumnLayout(ColumnLayout, ColumnLayoutName.Name);

        // [WHEN] Run "Copy Column Layout"
        NewColumnLayoutName := LibraryUtility.GenerateGUID();
        LibraryVariableStorage.Enqueue(NewColumnLayoutName);
        CopyColumnLayout(ColumnLayoutName.Name);

        // Verify
        VerifyColumnLayoutNameCopied(NewColumnLayoutName, ColumnLayoutName.Name);
    end;

    [Test]
    [HandlerFunctions('CopyColumnLayoutWithNewNameRequestPageHandler,CopyColumnLayoutSuccessMessageHandler')]
    [Scope('OnPrem')]
    procedure CopyColumnLayoutFromColumnLayoutPage()
    var
        ColumnLayoutName: Record "Column Layout Name";
        ColumnLayout: Record "Column Layout";
        NewColumnLayoutName: Code[10];
        i: Integer;
    begin
        // [FEATURE] [Copy Column Layout]
        // [SCENARIO 427289] User is able to copy column layout name with related column layouts from "Column Layout" page
        Initialize();

        // [GIVEN] Column layout name "CLM"
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        // [GIVEN] 5 column layouts
        for i := 1 to LibraryRandom.RandIntInRange(5, 10) do
            CreateSimpleColumnLayout(ColumnLayout, ColumnLayoutName.Name);

        // [WHEN] Run "Copy Column Layout"
        NewColumnLayoutName := LibraryUtility.GenerateGUID();
        LibraryVariableStorage.Enqueue(NewColumnLayoutName);
        CopyColumnLayoutFromColumnLayoutPage(ColumnLayoutName.Name);

        // Verify
        VerifyColumnLayoutNameCopied(NewColumnLayoutName, ColumnLayoutName.Name);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ColumnLayoutCaptionIncludesNameAndDescription()
    var
        ColumnLayoutName: Record "Column Layout Name";
        AccScheduleMgt: Codeunit AccSchedManagement;
    begin
        // [SCENARIO] Column Layout caption will include name and description if possible
        Initialize();

        // [GIVEN] Column layout with only name
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        ColumnLayoutName.Description := '';
        ColumnLayoutName.Modify();

        // [THEN] Caption includes name only
        Assert.AreEqual(
            ColumnLayoutName.Name,
            AccScheduleMgt.GetColumnLayoutCaption(ColumnLayoutName.Name),
            'Caption should include name only when description is empty.');

        // [GIVEN] Column layout with name and description
        ColumnLayoutName.Description := CopyStr(LibraryRandom.RandText(MaxStrLen(ColumnLayoutName.Description)), 1, MaxStrLen(ColumnLayoutName.Description));
        ColumnLayoutName.Modify();

        // [THEN] Caption includes name and description
        Assert.AreEqual(
            StrSubstNo('%1 (%2)', ColumnLayoutName.Description, ColumnLayoutName.Name),
            AccScheduleMgt.GetColumnLayoutCaption(ColumnLayoutName.Name),
            'Caption should include name and description when description has a value.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure AccountScheduleResetColumnLayoutOnAccountScheduleChangeAccScheduleOverviewPage()
    var
        AccScheduleName: array[2] of Record "Acc. Schedule Name";
        FinancialReport: array[2] of Record "Financial Report";
        ColumnLayoutName: Record "Column Layout Name";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
        FinancialReports: TestPage "Financial Reports";
        AccountScheduleCurrentColumnName: Text;
    begin
        // [SCENARIO 430774] Account Schedule Overview switch to Account Schedule with no Default Column Layout should assign 'Default" Column Layout
        Initialize();

        // [GIVEN] Column Layout "CL"
        ColumnLayoutName.GET(CreateColumnLayoutWithName(LibraryUtility.GenerateGUID()));

        // [GIVEN] Account Schedule "AS1" with with "Default Column Layout" = "CL", Account Schedule "AS2" with empty Default Column Layout
        LibraryERM.CreateAccScheduleName(AccScheduleName[1]);

        LibraryERM.CreateAccScheduleName(AccScheduleName[2]);
        FinancialReport[1].Get(AccScheduleName[1].Name);
        FinancialReport[2].Get(AccScheduleName[2].Name);

        FinancialReport[1].Validate("Financial Report Column Group", ColumnLayoutName.Name);
        AccScheduleName[1].Modify();


        // [GIVEN] Account Schedule Overview page is opened for "AS2"
        FinancialReports.OpenEdit();
        FinancialReports.FILTER.SetFilter(Name, AccScheduleName[2].Name);
        AccScheduleOverview.Trap();
        FinancialReports.Overview.Invoke();

        // [GIVEN] As "AS" has empty "Default Column Layout", Current Column Name = "Default" (w1)
        AccountScheduleCurrentColumnName := AccScheduleOverview.CurrentColumnName.Value();
        AccScheduleOverview.Close();

        // [WHEN] Account Schedule Overview page is opened for "AS1"
        FinancialReports.FILTER.SetFilter(Name, AccScheduleName[1].Name);
        AccScheduleOverview.Trap();
        FinancialReports.Overview.Invoke();

        // [WHEN] Set "Account Schedule Name" = "AS2"
        AccScheduleOverview.CurrentSchedName.SetValue(AccScheduleName[2].Name);

        // [THEN] Current Column Name = "Default" (w1)
        AccScheduleOverview.CurrentSchedName.AssertEquals(AccScheduleName[2].Name);
        AccScheduleOverview.CurrentColumnName.AssertEquals(AccountScheduleCurrentColumnName);
        AccScheduleOverview.Close();
    end;

    [Test]
    [HandlerFunctions('AccountScheduleSetPrintCurrSymbolRequestHandler')]
    [Scope('OnPrem')]
    procedure AccountScheduleReportCurrencySymbolColumnFormula()
    var
        FinancialReport: Record "Financial Report";
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: Record "Column Layout";
        LocalCurrencySymbol: Text[10];
        AccountNo: Code[20];
        Amount: Decimal;
    begin
        // [FEATURE] [Report]
        // [SCENARIO 365423] Account Schedule report shows Currency Symbol for column formula
        // Clear
        Initialize();
        // [GIVEN] GLSetup with local currency symbol '$' specified
        LocalCurrencySymbol := UpdateGLSetupLocalCurrencySymbol();
        // [GIVEN] Create G/L Account account "A" and post entry with amount 100
        Amount := LibraryRandom.RandDec(100, 2);
        AccountNo := CreateGLAccountWithNetChange(Amount);
        // [GIVEN] Create financial report for account "A"
        // Note that the CreateAccScheduleName procedure creates a Financial Report
        // with the same name as sets the Account Schedule Name as a Row Group
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        FinancialReport.Get(AccScheduleName.Name);
        AccScheduleLine.Validate(Totaling, AccountNo);
        AccScheduleLine.Modify();
        // [GIVEN] Create column "C1" with Net Change type
        CreateColumnLayout(ColumnLayout);
        ColumnLayout."Column No." := 'C1';
        ColumnLayout.Modify();
        // [GIVEN] Create column "C2" with formula -C1
        LibraryERM.CreateColumnLayout(ColumnLayout, ColumnLayout."Column Layout Name");
        ColumnLayout."Column Type" := "Column Layout Type"::Formula;
        ColumnLayout."Column No." := 'C2';
        ColumnLayout.Formula := '-C1';
        ColumnLayout.Modify();
        FinancialReport."Financial Report Column Group" := ColumnLayout."Column Layout Name";
        FinancialReport.Modify();
        // [WHEN] Run Account Schedule report with "Show Currency Symbol" = yes
        Commit();
        AccScheduleName.SetRecFilter();
        LibraryVariableStorage.Enqueue(AccScheduleName.Name);
        LibraryVariableStorage.Enqueue(ColumnLayout."Column Layout Name");
        LibraryVariableStorage.Enqueue(false); // Use additional currency amounts
        RunAccountScheduleReportAndLoad(AccScheduleName);
        // [THEN] The report prints "$-100" without currency symbol
        LibraryReportDataset.AssertElementWithValueExists(
            'ColumnValuesAsText',
            StrSubstNo(
                '%1%2',
                    LocalCurrencySymbol,
                    Format(-Amount)));
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('AccountScheduleSetPrintCurrSymbolRequestHandler')]
    procedure VerifyBudgetValuefromCashFlowEntry()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: Record "Column Layout";
        FinancialReport: Record "Financial Report";
        AccScheduleName: Record "Acc. Schedule Name";
        Amount: Decimal;
        LocalCurrencySymbol: Text;
        AccountNo: Code[20];
    begin
        // [SCENARIO 439186] Account Schedule , does not give the budget values when it is designed through Cash Flow ledger entries
        Initialize();
        // [GIVEN] GLSetup with local currency symbol '$' specified
        LocalCurrencySymbol := UpdateGLSetupLocalCurrencySymbol();
        // [GIVEN] Create G/L Account account "A" and post entry with amount 100
        Amount := LibraryRandom.RandDec(100, 2);
        AccountNo := CreateGLAccountWithNetChange(Amount);
        // [GIVEN] Create financial report for account "A"
        // Note that the CreateAccScheduleName procedure creates a Financial Report
        // with the same name as sets the Account Schedule Name as a Row Group
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        FinancialReport.Get(AccScheduleName.Name);
        AccScheduleLine.Validate(Totaling, AccountNo);
        AccScheduleLine.Modify();
        // [GIVEN] Create column "C1" with Net Change type
        CreateColumnLayout(ColumnLayout);
        ColumnLayout."Column No." := 'C1';
        ColumnLayout.Modify();
        // [GIVEN] Create column "C2" with formula -C1
        LibraryERM.CreateColumnLayout(ColumnLayout, ColumnLayout."Column Layout Name");
        ColumnLayout."Column Type" := "Column Layout Type"::Formula;
        ColumnLayout."Column No." := 'C2';
        ColumnLayout.Formula := '-C1';
        ColumnLayout.Modify();
        FinancialReport."Financial Report Column Group" := ColumnLayout."Column Layout Name";
        FinancialReport.Modify();
        // [WHEN] Run Account Schedule report with "Show Currency Symbol" = yes
        Commit();
        AccScheduleName.SetRecFilter();
        LibraryVariableStorage.Enqueue(AccScheduleName.Name);
        LibraryVariableStorage.Enqueue(ColumnLayout."Column Layout Name");
        LibraryVariableStorage.Enqueue(false); // Use additional currency amounts
        RunAccountScheduleReportAndLoad(AccScheduleName);
        // [THEN] The report prints "$-100" without currency symbol

    end;

    [Test]
    [HandlerFunctions('AccountScheduleSetPrintCurrSymbolRequestHandler')]
    [Scope('OnPrem')]
    procedure AccountScheduleReportSkipCurrencySymbolColumnFormula()
    var
        FinancialReport: Record "Financial Report";
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: Record "Column Layout";
        LocalCurrencySymbol: Text[10];
        AccountNo: Code[20];
        Amount: Decimal;
    begin
        // [FEATURE] [Report]
        // [SCENARIO 365423] Account Schedule report shows Currency Symbol for simple column formula does not show Currency Symbol for column formula and "Hide Currency Symbol" = Yes
        Initialize();
        // [GIVEN] GLSetup with local currency symbol '$' specified
        LocalCurrencySymbol := UpdateGLSetupLocalCurrencySymbol();
        // [GIVEN] Create G/L Account account "A" and post entry with amount 100
        Amount := LibraryRandom.RandDec(100, 2);
        AccountNo := CreateGLAccountWithNetChange(Amount);
        // [GIVEN] Create account schedule line for account "A"
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        FinancialReport.Get(AccScheduleName.Name);
        AccScheduleLine.Validate(Totaling, AccountNo);
        AccScheduleLine.Modify();
        // [GIVEN] Create column "C1" with Net Change type
        CreateColumnLayout(ColumnLayout);
        ColumnLayout."Column No." := 'C1';
        ColumnLayout.Modify();
        // [GIVEN] Create column "C2" with formula -C1
        LibraryERM.CreateColumnLayout(ColumnLayout, ColumnLayout."Column Layout Name");
        ColumnLayout."Column Type" := "Column Layout Type"::Formula;
        ColumnLayout."Column No." := 'C2';
        ColumnLayout.Formula := '-C1';
        ColumnLayout.Modify();
        FinancialReport."Financial Report Column Group" := ColumnLayout."Column Layout Name";
        FinancialReport.Modify();
        // [WHEN] Run Account Schedule report with "Show Currency Symbol" = yes
        Commit();
        AccScheduleName.SetRecFilter();
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        FinancialReport.Get(AccScheduleName.Name);
        AccScheduleLine.Validate(Totaling, AccountNo);
        AccScheduleLine.Modify();
        // [GIVEN] Create column "C1" with Net Change type
        CreateColumnLayout(ColumnLayout);
        ColumnLayout."Column No." := 'C1';
        ColumnLayout.Modify();
        // [GIVEN] Create column "C2" with formula C1 / 100 * 18 and "Hide Currency Symbol" = Yes
        LibraryERM.CreateColumnLayout(ColumnLayout, ColumnLayout."Column Layout Name");

        ColumnLayout."Column Type" := "Column Layout Type"::Formula;
        ColumnLayout."Column No." := 'C2';
        ColumnLayout.Formula := 'C1 / 100 * 18';
        ColumnLayout.Validate("Hide Currency Symbol", true);
        ColumnLayout.Modify();
        FinancialReport."Financial Report Column Group" := ColumnLayout."Column Layout Name";
        FinancialReport.Modify();
        // [WHEN] Run Account Schedule report with "Show Currency Symbol" = yes
        Commit();
        AccScheduleName.SetRecFilter();
        LibraryVariableStorage.Enqueue(AccScheduleName.Name);
        LibraryVariableStorage.Enqueue(ColumnLayout."Column Layout Name");
        LibraryVariableStorage.Enqueue(false); // Use additional currency amounts
        RunAccountScheduleReportAndLoad(AccScheduleName);

        // [THEN] The report prints "18" without currency symbol
        LibraryReportDataset.AssertElementWithValueExists(
            'ColumnValuesAsText', Format(Round(Amount * 0.18)));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CanRunFinancialReportEditRowDefinition_WithoutFinancialReportingSetupInGeneralLedgerSetup()
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        FinancialReports: TestPage "Financial Reports";
        AccountSchedule: TestPage "Account Schedule";
    begin
        // [FEATURE] [Financial Report]
        // [SCENARIO 452575] Financial Report Edit Row Definition should run without General Ledger Setup Financial Reporting definition
        Initialize();

        // [GIVEN] Clear "General Ledger Setup" of Financial Reporting Codes definition
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup.Validate("Fin. Rep. for Balance Sheet", '');
        GeneralLedgerSetup.Validate("Fin. Rep. for Income Stmt.", '');
        GeneralLedgerSetup.Validate("Fin. Rep. for Cash Flow Stmt", '');
        GeneralLedgerSetup.Validate("Fin. Rep. for Retained Earn.", '');
        GeneralLedgerSetup.Modify(true);

        // [GIVEN] Create "Account Schedule" with at least one line in definition
        // CreateAccScheduleName first creates "Account Schedule" and then creates "Financial Report" with "Account Schedule" as Row Definition ("Financial Report Row Group").
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);

        // [GIVEN] Open "Financial Reports" page
        FinancialReports.OpenView();

        // [GIVEN] Position to created "Financial Report"
        FinancialReports.GoToKey(AccScheduleName.Name);

        // [WHEN] Run "Edit Row Definition" action
        AccountSchedule.Trap();
        FinancialReports.EditRowGroup.Invoke();

        // [THEN] "Account Schedule" page for "Financial Report Row Group" is opened
        Assert.AreEqual(FinancialReports."Financial Report Row Group".Value(), AccountSchedule.Filter.GetFilter("Schedule Name"), StrSubstNo(WrongValueErr, AccScheduleName.FieldCaption(Name), AccScheduleName.TableCaption()));
        AccountSchedule.Close();
    end;

    [Test]
    [HandlerFunctions('AccScheduleOverviewWithDisabledLinePageHandler')]
    [Scope('OnPrem')]
    procedure AccScheduleOverviewExcludeLinesWithShowAllLinesDisabledPositiveBalance()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Code[10];
        ColumnLayoutName: Code[10];
        LineDescription: array[4] of Text;
    begin
        // [SCENARIO] Acc. Schedule Overview only shows lines with the value range specified by the row definition, when show all lines is disabled
        Initialize();

        // [GIVEN] 4 GL accounts with balances
        // [GIVEN] 4 account schedule lines with "Show" = "When Positive Balance", assigned one GL account each
        // [GIVEN] Only line 3 has a positive balance
        CreateAccScheduleWithFourLines(AccScheduleName, ColumnLayoutName, LineDescription, AccScheduleLine.Show::"When Positive Balance");
        LibraryVariableStorage.Enqueue(LineDescription[1]);
        LibraryVariableStorage.Enqueue(LineDescription[2]);
        LibraryVariableStorage.Enqueue(LineDescription[4]);

        // [WHEN] Acc. Schedule Overview page is opened
        OpenAccountScheduleOverviewPage(AccScheduleName);

        // [THEN] Lines 1, 2, 4 are hidden
        // Handled in AccScheduleOverviewWithDisabledLinePageHandler
    end;

    [Test]
    [HandlerFunctions('AccScheduleOverviewWithDisabledLinePageHandler')]
    [Scope('OnPrem')]
    procedure AccScheduleOverviewExcludeLinesWithShowAllLinesDisabledNegativeBalance()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Code[10];
        ColumnLayoutName: Code[10];
        LineDescription: array[4] of Text;
    begin
        // [SCENARIO] Acc. Schedule Overview only shows lines with the value range specified by the row definition, when show all lines is disabled
        Initialize();

        // [GIVEN] 4 GL accounts with balances
        // [GIVEN] 4 account schedule lines with "Show" = "When Negative Balance", assigned one GL account each
        // [GIVEN] Only line 4 has a negative balance
        CreateAccScheduleWithFourLines(AccScheduleName, ColumnLayoutName, LineDescription, AccScheduleLine.Show::"When Negative Balance");
        LibraryVariableStorage.Enqueue(LineDescription[1]);
        LibraryVariableStorage.Enqueue(LineDescription[2]);
        LibraryVariableStorage.Enqueue(LineDescription[3]);

        // [WHEN] Acc. Schedule Overview page is opened
        OpenAccountScheduleOverviewPage(AccScheduleName);

        // [THEN] Lines 1, 2, 3 are hidden
        // Handled in AccScheduleOverviewWithDisabledLinePageHandler
    end;

    [Test]
    [HandlerFunctions('AccScheduleOverviewWithDisabledLinePageHandler')]
    [Scope('OnPrem')]
    procedure AccScheduleOverviewExcludeLinesWithShowAllLinesDisabledNotZero()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Code[10];
        ColumnLayoutName: Code[10];
        LineDescription: array[4] of Text;
    begin
        // [SCENARIO] Acc. Schedule Overview only shows lines with the value range specified by the row definition, when show all lines is disabled
        Initialize();

        // [GIVEN] 4 GL accounts with balances
        // [GIVEN] 4 account schedule lines with "Show" = "If Any Column Not Zero", assigned one GL account each
        // [GIVEN] Only line 3 and 4 has a non-zero balance
        CreateAccScheduleWithFourLines(AccScheduleName, ColumnLayoutName, LineDescription, AccScheduleLine.Show::"If Any Column Not Zero");
        LibraryVariableStorage.Enqueue(LineDescription[1]);
        LibraryVariableStorage.Enqueue(LineDescription[2]);

        // [WHEN] Acc. Schedule Overview page is opened
        OpenAccountScheduleOverviewPage(AccScheduleName);

        // [THEN] Lines 1, 2 are hidden
        // Handled in AccScheduleOverviewWithDisabledLinePageHandler
    end;

    [Test]
    [HandlerFunctions('AccScheduleOverviewWithShowAllEnabledPageHandler')]
    [Scope('OnPrem')]
    procedure AccScheduleOverviewIncludeLinesWithShowAllLinesEnabled()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
    begin
        // [SCENARIO] Acc. Schedule Overview shows all lines when Show All Lines is enabled
        Initialize();

        // [GIVEN] Account Schedule was created
        LibraryERM.CreateAccScheduleName(AccScheduleName);

        // [GIVEN] Account Schedule Lines for each show option value, but no balance
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        AccScheduleLine.Validate("Row No.", LibraryUtility.GenerateGUID());
        AccScheduleLine.Validate(Show, AccScheduleLine.Show::Yes);
        AccScheduleLine.Modify(true);
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        AccScheduleLine.Validate("Row No.", LibraryUtility.GenerateGUID());
        AccScheduleLine.Validate(Show, AccScheduleLine.Show::No);
        AccScheduleLine.Modify(true);
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        AccScheduleLine.Validate("Row No.", LibraryUtility.GenerateGUID());
        AccScheduleLine.Validate(Show, AccScheduleLine.Show::"If Any Column Not Zero");
        AccScheduleLine.Modify(true);
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        AccScheduleLine.Validate("Row No.", LibraryUtility.GenerateGUID());
        AccScheduleLine.Validate(Show, AccScheduleLine.Show::"When Positive Balance");
        AccScheduleLine.Modify(true);
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name);
        AccScheduleLine.Validate("Row No.", LibraryUtility.GenerateGUID());
        AccScheduleLine.Validate(Show, AccScheduleLine.Show::"When Negative Balance");
        AccScheduleLine.Modify(true);

        // [WHEN] Acc. Schedule Overview page is opened with Show All Lines enabled
        OpenAccountScheduleOverviewPage(AccScheduleName.Name);

        // [THEN] All lines are visible
        // Handled in AccScheduleOverviewWithShowAllEnabledPageHandler
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VerifyFinancialReportEmptyCellForNoEntry()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Record "Acc. Schedule Name";
        ColumnLayout: Record "Column Layout";
        ColumnLayoutName: Record "Column Layout Name";
        FinancialReport: Record "Financial Report";
        GLAccount: array[5] of Record "G/L Account";
        i: Integer;
        GLAccountNo: Code[20];
    begin
        // [SCENARIO 599027] verify exported Excel file G/L Account That Has No Entry shows empty cell.
        Initialize();

        // [GIVEN] Create 5 G/L Accounts and post entries to 4 of them.
        for i := 1 to 5 do begin
            GLAccountNo := LibraryERM.CreateGLAccountWithSalesSetup();
            GLAccount[i].Get(GLAccountNo);
            GLAccount[i].Validate("Income/Balance", GLAccount[i]."Income/Balance"::"Balance Sheet");
            GLAccount[i].Modify(true);
            if i <= 4 then
                CreateAndPostGLEntry(GLAccount[i]."No.", LibraryRandom.RandDecInRange(1000, 10000, 2));
        end;

        // [GIVEN] Create Row Definition "RowDef" with created G/L Accounts
        LibraryERM.CreateAccScheduleName(AccScheduleName);

        // Create Account Schedule Lines for each G/L Account
        for i := 1 to 5 do
            CreateAccScheduleLineWithGLAcc(AccScheduleLine, AccScheduleName.Name, GLAccount[i]."No.", AccScheduleLine.Show::"If Any Column Not Zero");

        // [GIVEN] Create Column Definition "ColumnDef" with Balance column
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        CreateColumnLayoutLine(ColumnLayout, ColumnLayoutName.Name, ColumnLayout."Column Type"::"Balance at Date", '');
        ColumnLayout.Validate("Column Header", 'Balance');
        ColumnLayout.Modify(true);

        // [GIVEN] Link Row and Column definitions to Financial Report
        FinancialReport.Get(AccScheduleName.Name);
        FinancialReport.Validate("Financial Report Row Group", AccScheduleName.Name);
        FinancialReport.Validate("Financial Report Column Group", ColumnLayoutName.Name);
        FinancialReport.Modify(true);

        // [WHEN] View Financial Report
        LibraryVariableStorage.Enqueue(FinancialReport.Name);
        for i := 1 to 5 do
            LibraryVariableStorage.Enqueue(GLAccount[i]."No.");

        // [WHEN] Run Financial Report created and Excel export available.
        LibraryReportValidation.SetFileName(AccScheduleName.Name);
        AccScheduleLine.Reset();
        AccScheduleLine.SetRange("Schedule Name", AccScheduleName.Name);
        AccScheduleLine.SetRange("Date Filter", CalcDate('<-CY>', WorkDate()), CalcDate('<CY>', WorkDate()));
        RunExportAccSchedule(AccScheduleLine, AccScheduleName);

        // [THEN] Verify exported Excel file GL Account That Has No Entry shows empty cell.
        LibraryReportValidation.OpenExcelFile();
        LibraryReportValidation.VerifyCellValue(11, 1, '');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure OpenGLAccountWhereUsedInAccScheduleLine()
    var
        GLAccount: Record "G/L Account";
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        TempGLAccWhereUsed: Record "G/L Account Where-Used" temporary;
        FinReportMgt: Codeunit "Financial Report Mgt.";
    begin
        // [SCENARIO] Where-used for G/L Account will correctly find usage in Acc. Schedule Line
        Initialize();

        // [GIVEN] G/L Account that's used in an Acc. Schedule Line
        LibraryERM.CreateGLAccount(GLAccount);
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithGLAcc(
            AccScheduleLine, AccScheduleName.Name, GLAccount."No.", AccScheduleLine.Show::Yes);

        // [WHEN] Finding where-used for the G/L Account
        // [THEN] The usage in the Acc. Schedule Line is found and points to the correct record
        Assert.IsTrue(FinReportMgt.FindGLAccountWhereUsedInAccScheduleLine(GLAccount."No.", TempGLAccWhereUsed), 'Where-used should be found in Acc. Schedule Line');
        Assert.AreEqual(1, TempGLAccWhereUsed.Count(), 'There should be one where-used entry.');
        Assert.AreEqual(AccScheduleLine."Schedule Name", TempGLAccWhereUsed."Key 1", 'Where-used entry should contain the schedule name as key 1.');
        Assert.AreEqual(Format(AccScheduleLine."Line No."), TempGLAccWhereUsed."Key 2", 'Where-used entry should contain the line no. as key 2.');
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('GLAccountWhereUsedListAccScheduleHandler')]
    procedure OpenGLAccountWhereUsedToAccScheduleLine()
    var
        GLAccount: Record "G/L Account";
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ChartOfAccounts: TestPage "Chart of Accounts";
    begin
        // [SCENARIO] Where-used for G/L Account will correctly show Acc. Schedule Lines totaling on the G/L Account
        Initialize();

        // [GIVEN] G/L Account that's used in an Acc. Schedule Line
        LibraryERM.CreateGLAccount(GLAccount);
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithGLAcc(
            AccScheduleLine, AccScheduleName.Name, GLAccount."No.", AccScheduleLine.Show::Yes);

        LibraryVariableStorage.Enqueue(AccScheduleLine."Schedule Name");
        LibraryVariableStorage.Enqueue(AccScheduleLine."Row No.");
        LibraryVariableStorage.Enqueue(GLAccount."No.");

        // [WHEN] Opening where-used for the G/L Account
        ChartOfAccounts.OpenView();
        ChartOfAccounts.GoToRecord(GLAccount);
        ChartOfAccounts."Where-Used List".Invoke();

        // [THEN] The Acc. Schedule Line is shown and opens to the record when show detail is selected
        // GLAccountWhereUsedListAccScheduleHandler
    end;

    [ModalPageHandler]
    procedure GLAccountWhereUsedListAccScheduleHandler(var GLAccWhereUsedList: TestPage "G/L Account Where-Used List")
    var
        AccountSchedule: TestPage "Account Schedule";
    begin
        AccountSchedule.Trap();
        GLAccWhereUsedList.ShowDetails.Invoke();
        Assert.AreEqual(LibraryVariableStorage.DequeueText(), AccountSchedule.CurrentSchedName.Value(), 'Schedule Name on Account Schedule page should match.');
        Assert.AreEqual(LibraryVariableStorage.DequeueText(), AccountSchedule."Row No.".Value(), 'Row No. on Account Schedule page should match.');
        Assert.AreEqual(LibraryVariableStorage.DequeueText(), AccountSchedule.Totaling.Value(), 'Totaling on Account Schedule page should match the GL Acc. No.');
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('GLAccountWhereUsedListColumnLayoutHandler')]
    procedure OpenGLAccountWhereUsedToColumnLayout()
    var
        GLAccount: Record "G/L Account";
        ColumnLayoutName: Record "Column Layout Name";
        ColumnLayout: Record "Column Layout";
        ChartOfAccounts: TestPage "Chart of Accounts";
        GLAccWhereUsedList: TestPage "G/L Account Where-Used List";
    begin
        // [SCENARIO] Where-used for G/L Account will correctly show Column Layouts totaling on the G/L Account
        Initialize();

        // [GIVEN] G/L Account that's used in a Column Layout
        LibraryERM.CreateGLAccount(GLAccount);
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        CreateColumnLayoutLine(ColumnLayout, ColumnLayoutName.Name, ColumnLayout."Column Type"::"Net Change", '');
        ColumnLayout.Validate("G/L Account Totaling", GLAccount."No.");
        ColumnLayout.Modify();

        LibraryVariableStorage.Enqueue(ColumnLayout."Column Layout Name");
        LibraryVariableStorage.Enqueue(ColumnLayout."Column No.");
        LibraryVariableStorage.Enqueue(GLAccount."No.");

        // [WHEN] Opening where-used for the G/L Account
        ChartOfAccounts.OpenView();
        ChartOfAccounts.GoToRecord(GLAccount);
        GLAccWhereUsedList.Trap();
        ChartOfAccounts."Where-Used List".Invoke();

        // [THEN] The Column Layout is shown and opens to the record when show detail is selected
        // GLAccountWhereUsedListModalPageHandler
    end;

    [ModalPageHandler]
    procedure GLAccountWhereUsedListColumnLayoutHandler(var GLAccWhereUsedList: TestPage "G/L Account Where-Used List")
    var
        ColumnLayoutPage: TestPage "Column Layout";
    begin
        ColumnLayoutPage.Trap();
        GLAccWhereUsedList.ShowDetails.Invoke();
        Assert.AreEqual(LibraryVariableStorage.DequeueText(), ColumnLayoutPage.CurrentColumnName.Value(), 'Column Layout Name on Column Layout page should match.');
        Assert.AreEqual(LibraryVariableStorage.DequeueText(), ColumnLayoutPage."Column No.".Value(), 'Column No. on Column Layout page should match.');
        Assert.AreEqual(LibraryVariableStorage.DequeueText(), ColumnLayoutPage.GLAccountTotaling.Value(), 'G/L Account Totaling on Column Layout page should match the GL Acc. No.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ChangeDateFilterWithDynamicColumnHeading()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        FinancialReport: Record "Financial Report";
        ColumnLayoutName: Record "Column Layout Name";
        ColumnLayout: array[3] of Record "Column Layout";
        FilterDateFormula: array[2] of DateFormula;
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
        FinancialReports: TestPage "Financial Reports";
        FilterDate: array[4] of Date;
    begin
        // [SCENARIO] Changing the period on financial report should update the dynamic column headings
        Initialize();

        FilterDate[1] := 20251101D;
        FilterDate[2] := 20251130D;
        FilterDate[3] := 20251201D;
        FilterDate[4] := 20251231D;
        Evaluate(FilterDateFormula[1], '<1M>');
        Evaluate(FilterDateFormula[2], '<2M>');

        // [GIVEN] Financial report with 3 columns, current, next month, and month after next
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        LibraryERM.CreateColumnLayout(ColumnLayout[1], ColumnLayoutName.Name);
        ColumnLayout[1]."Include Date In Header" := ColumnLayout[1]."Include Date In Header"::Month;
        ColumnLayout[1].Modify();
        LibraryERM.CreateColumnLayout(ColumnLayout[2], ColumnLayoutName.Name);
        ColumnLayout[2]."Include Date In Header" := ColumnLayout[2]."Include Date In Header"::Month;
        ColumnLayout[2]."Comparison Date Formula" := FilterDateFormula[1];
        ColumnLayout[2].Modify();
        LibraryERM.CreateColumnLayout(ColumnLayout[3], ColumnLayoutName.Name);
        ColumnLayout[3]."Include Date In Header" := ColumnLayout[3]."Include Date In Header"::Month;
        ColumnLayout[3]."Comparison Date Formula" := FilterDateFormula[2];
        ColumnLayout[3].Modify();

        LibraryERM.CreateAccScheduleName(AccScheduleName);
        FinancialReport.Get(AccScheduleName.Name);
        FinancialReport.Validate("Financial Report Column Group", ColumnLayoutName.Name);
        FinancialReport.Modify();

        FinancialReports.OpenEdit();
        FinancialReports.Filter.SetFilter(Name, AccScheduleName.Name);
        AccScheduleOverview.Trap();
        FinancialReports.Overview.Invoke();

        // [WHEN] Period type is set to month and filtered to the first period
        AccScheduleOverview.PeriodTypeDefault.SetValue(Enum::"Financial Report Period Type"::Month);
        AccScheduleOverview.DateFilter.SetValue(StrSubstNo('%1..%2', Format(FilterDate[1], 0, 9), Format(FilterDate[2], 0, 9)));

        // [THEN] Column headings should show current month, +1 month, and +2 month
        Assert.AreEqual(Format(FilterDate[2], 0, '<Month Text>'), AccScheduleOverview.ColumnValues1.Caption, 'Heading for current period is incorrect.');
        Assert.AreEqual(Format(CalcDate(FilterDateFormula[1], FilterDate[2]), 0, '<Month Text>'), AccScheduleOverview.ColumnValues2.Caption, 'Heading for 1M comparison period is incorrect.');
        Assert.AreEqual(Format(CalcDate(FilterDateFormula[2], FilterDate[2]), 0, '<Month Text>'), AccScheduleOverview.ColumnValues3.Caption, 'Heading for 2M comparison period is incorrect.');

        // [WHEN] Next Period is selected
        AccScheduleOverview.NextPeriod.Invoke();

        // [THEN] Column headings should update to show the +1 month, +2 month, and +3 month
        Assert.AreEqual(Format(FilterDate[4], 0, '<Month Text>'), AccScheduleOverview.ColumnValues1.Caption, 'Heading for current period is incorrect after Next Period.');
        Assert.AreEqual(Format(CalcDate(FilterDateFormula[1], FilterDate[4]), 0, '<Month Text>'), AccScheduleOverview.ColumnValues2.Caption, 'Heading for 1M comparison period is incorrect after Next Period.');
        Assert.AreEqual(Format(CalcDate(FilterDateFormula[2], FilterDate[4]), 0, '<Month Text>'), AccScheduleOverview.ColumnValues3.Caption, 'Heading for 2M comparison period is incorrect after Next Period.');
    end;

    [Test]
    [HandlerFunctions('RenameDefinitionConfirmHandler')]
    procedure RenameReportDefinitionFromCard()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        FinancialReport: Record "Financial Report";
        GLSetup: Record "General Ledger Setup";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
        FinancialReports: TestPage "Financial Reports";
        NewFinancialReportName: Code[10];
    begin
        // [SCENARIO] Renaming a report definition from the card page correctly renames the record and update G/L setup
        Initialize();

        // [GIVEN] A report definition linked to G/L setup
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        FinancialReport.Get(AccScheduleName.Name);
        GLSetup.Get();
        GLSetup.Validate("Fin. Rep. for Income Stmt.", FinancialReport.Name);
        GLSetup.Modify();

        // [WHEN] The report definition is renamed from the card page
        FinancialReports.OpenEdit();
        FinancialReports.Filter.SetFilter(Name, AccScheduleName.Name);
        AccScheduleOverview.Trap();
        FinancialReports.Overview.Invoke();

        NewFinancialReportName := CopyStr(LibraryRandom.RandText(MaxStrLen(NewFinancialReportName)), 1, MaxStrLen(NewFinancialReportName));
        AccScheduleOverview.FinancialReportName.SetValue(NewFinancialReportName);
        AccScheduleOverview.Close();

        // [THEN] The report definition is renamed and G/L setup is updated
        Assert.IsTrue(FinancialReport.Get(NewFinancialReportName), 'financial report was not renamed');
        GLSetup.Get();
        Assert.AreEqual(FinancialReport.Name, GLSetup."Fin. Rep. for Income Stmt.", 'GL setup was not updated with the new financial report name');
    end;

    [Test]
    [HandlerFunctions('RenameDefinitionConfirmHandler')]
    procedure RenameRowDefinitionFromCard()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        GLSetup: Record "General Ledger Setup";
        FinRepUseFilters: Record "Financial Report User Filters";
        AccScheduleNames: TestPage "Account Schedule Names";
        AccSchedule: TestPage "Account Schedule";
        NewAccScheduleName: Code[10];
    begin
        // [SCENARIO] Renaming an row definition from the card page correctly renames the record and updates G/L setup and user filters
        Initialize();

        // [GIVEN] A row definition linked to G/L setup and a user filter
        LibraryERM.CreateAccScheduleName(AccScheduleName);

        FinRepUseFilters.Init();
        FinRepUseFilters."User ID" := UserId();
        FinRepUseFilters."Financial Report Name" := AccScheduleName.Name;
        FinRepUseFilters."Row Definition" := AccScheduleName.Name;
        FinRepUseFilters.Insert();

        GLSetup.Get();
        GLSetup.Validate("Fin. Rep. Bal. Sheet Row", AccScheduleName.Name);
        GLSetup.Modify();

        // [WHEN] The row definition is renamed from the card page
        AccScheduleNames.OpenEdit();
        AccScheduleNames.Filter.SetFilter(Name, AccScheduleName.Name);
        AccSchedule.Trap();
        AccScheduleNames.EditAccountSchedule.Invoke();
        NewAccScheduleName := CopyStr(LibraryRandom.RandText(MaxStrLen(NewAccScheduleName)), 1, MaxStrLen(NewAccScheduleName));
        AccSchedule.CurrentSchedName.SetValue(NewAccScheduleName);
        AccSchedule.Close();

        // [THEN] The row definition is renamed, G/L setup and user filters are updated
        Assert.IsTrue(AccScheduleName.Get(NewAccScheduleName), 'account schedule was not renamed');
        GLSetup.Get();
        Assert.AreEqual(AccScheduleName.Name, GLSetup."Fin. Rep. Bal. Sheet Row", 'GL setup was not updated with the new account schedule name');
        FinRepUseFilters.Find();
        Assert.AreEqual(AccScheduleName.Name, FinRepUseFilters."Row Definition", 'User filter was not updated with the new account schedule name');
    end;

    [Test]
    [HandlerFunctions('RenameDefinitionConfirmHandler')]
    procedure RenameColumnDefinitionFromCard()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        ColumnLayoutName: Record "Column Layout Name";
        GLSetup: Record "General Ledger Setup";
        FinRepUseFilters: Record "Financial Report User Filters";
        ColumnLayoutNames: TestPage "Column Layout Names";
        ColumnLayout: TestPage "Column Layout";
        NewColumnLayoutName: Code[10];
    begin
        // [SCENARIO] Renaming a column definition from the card page correctly renames the record and updates G/L setup and user filters
        Initialize();

        // [GIVEN] A column definition linked to G/L setup and a user filter
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);

        FinRepUseFilters.Init();
        FinRepUseFilters."User ID" := UserId();
        FinRepUseFilters."Financial Report Name" := AccScheduleName.Name;
        FinRepUseFilters."Column Definition" := ColumnLayoutName.Name;
        FinRepUseFilters.Insert();

        GLSetup.Get();
        GLSetup.Validate("Fin. Rep. Net Change Column", ColumnLayoutName.Name);
        GLSetup.Modify();

        // [WHEN] The column definition is renamed from the card page
        ColumnLayoutNames.OpenEdit();
        ColumnLayoutNames.Filter.SetFilter(Name, ColumnLayoutName.Name);
        ColumnLayout.Trap();
        ColumnLayoutNames.EditColumnLayoutSetup.Invoke();

        NewColumnLayoutName := CopyStr(LibraryRandom.RandText(MaxStrLen(NewColumnLayoutName)), 1, MaxStrLen(NewColumnLayoutName));
        ColumnLayout.CurrentColumnName.SetValue(NewColumnLayoutName);
        ColumnLayout.Close();

        // [THEN] The column definition is renamed, G/L setup and user filters are updated
        Assert.IsTrue(ColumnLayoutName.Get(NewColumnLayoutName), 'column layout was not renamed');
        GLSetup.Get();
        Assert.AreEqual(ColumnLayoutName.Name, GLSetup."Fin. Rep. Net Change Column", 'GL setup was not updated with the new column layout name');
        FinRepUseFilters.Find();
        Assert.AreEqual(ColumnLayoutName.Name, FinRepUseFilters."Column Definition", 'User filter was not updated with the new column layout name');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure FinRepAuditLogOnView()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        FinancialReportAuditLog: Record "Financial Report Audit Log";
        FinancialReports: Testpage "Financial Reports";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
    begin
        // [SCENARIO] When a financial report is viewed, an audit log entry is created
        Initialize();

        // [GIVEN] A financial report
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        FinancialReports.OpenEdit();
        FinancialReports.Filter.SetFilter(Name, AccScheduleName.Name);
        AccScheduleOverview.Trap();
        // [WHEN] The financial report is viewed
        FinancialReports.Overview.Invoke();
        AccScheduleOverview.Close();

        // [THEN] An audit log entry is created for the action
        FinancialReportAuditLog.SetRange("Report Name", AccScheduleName.Name);
        FinancialReportAuditLog.SetRange(User, UserId);
        FinancialReportAuditLog.SetRange(Format, FinancialReportAuditLog.Format::View);
        Assert.AreEqual(1, FinancialReportAuditLog.Count(), 'Audit log entry was not created after viewing the financial report.');
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('RHAccountSchedule')]
    procedure FinRepAuditLogOnPDF()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        ColumnLayoutName: Record "Column Layout Name";
        FinancialReportAuditLog: Record "Financial Report Audit Log";
    begin
        // [SCENARIO] When a financial report is exported to PDF, an audit log entry is created
        Initialize();

        // [GIVEN] A financial report
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        // [WHEN] The financial report is exported to PDF
        RunAccountScheduleReport(AccScheduleName.Name, ColumnLayoutName.Name);

        // [THEN] An audit log entry is created for the action
        FinancialReportAuditLog.SetRange("Report Name", AccScheduleName.Name);
        FinancialReportAuditLog.SetRange(User, UserId);
        FinancialReportAuditLog.SetRange(Format, FinancialReportAuditLog.Format::PDF);
        Assert.AreEqual(1, FinancialReportAuditLog.Count(), 'Audit log entry was not created after export the financial report to PDF.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure FinRepAuditLogOnExcel()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        FinancialReportAuditLog: Record "Financial Report Audit Log";
    begin
        // [SCENARIO] When a financial report is exported to Excel, an audit log entry is created
        Initialize();

        // [GIVEN] A financial report
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        // [WHEN] The financial report is exported to Excel
        AccScheduleLine.SetRange("Schedule Name", AccScheduleName.Name);
        AccScheduleLine.SetRange("Date Filter", CalcDate('<-CY>', WorkDate()), CalcDate('<CY>', WorkDate()));
        RunExportAccSchedule(AccScheduleLine, AccScheduleName);

        // [THEN] An audit log entry is created for the action
        FinancialReportAuditLog.SetRange("Report Name", AccScheduleName.Name);
        FinancialReportAuditLog.SetRange(User, UserId);
        FinancialReportAuditLog.SetRange(Format, FinancialReportAuditLog.Format::Excel);
        Assert.AreEqual(1, FinancialReportAuditLog.Count(), 'Audit log entry was not created after export the financial report to PDF.');
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('NameValueLookupModalPageHandler')]
    procedure FinRepAuditLogOnExcelDoesNotBlockModalPage()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        FinancialReportAuditLog: Record "Financial Report Audit Log";
        ERMAccountScheduleII: Codeunit "ERM Account Schedule II";
    begin
        // [SCENARIO 641100] Export Acc. Sched. to Excel does not hold a write transaction open while the report processes its data item
        Initialize();

        // [GIVEN] A financial report "FR"
        LibraryERM.CreateAccScheduleName(AccScheduleName);

        // [GIVEN] A subscriber that opens a modal page while the report processes its data item, like the sheet selection does when updating an existing workbook with several sheets
        // [GIVEN] The workbook contains the sheets "Sheet1" and "Sheet2"
        LibraryVariableStorage.Enqueue(GetSheetName(1));
        LibraryVariableStorage.Enqueue(GetSheetName(2));
        BindSubscription(ERMAccountScheduleII);

        // [WHEN] The financial report is exported to Excel
        AccScheduleLine.SetRange("Schedule Name", AccScheduleName.Name);
        AccScheduleLine.SetRange("Date Filter", CalcDate('<-CY>', WorkDate()), CalcDate('<CY>', WorkDate()));
        RunExportAccSchedule(AccScheduleLine, AccScheduleName);
        UnbindSubscription(ERMAccountScheduleII);

        // [THEN] The sheet selection page was shown exactly once, listing "Sheet1" and "Sheet2", without a write transaction being open
        // NameValueLookupModalPageHandler
        LibraryVariableStorage.AssertEmpty();

        // [THEN] An audit log entry is created for the action
        FinancialReportAuditLog.SetRange("Report Name", AccScheduleName.Name);
        FinancialReportAuditLog.SetRange(User, UserId);
        FinancialReportAuditLog.SetRange(Format, FinancialReportAuditLog.Format::Excel);
        Assert.AreEqual(1, FinancialReportAuditLog.Count(), 'Audit log entry was not created after export the financial report to Excel.');
    end;

    procedure FinancialReportWithBlockedStatus()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        FinancialReport: Record "Financial Report";
        FinRepStatus: Record "Financial Report Status";
        FinancialReports: TestPage "Financial Reports";
    begin
        // [SCENARIO] Financial reports with blocked status are only visible to users with write permission on status table
        Initialize();

        // [GIVEN] Financial report status that is blocked
        FinRepStatus := CreateFinancialReportStatus(true);
        // [GIVEN] Financial report with the blocked status
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        FinancialReport.Get(AccScheduleName.Name);
        FinancialReport.Validate(Status, FinRepStatus.Code);
        FinancialReport.Modify(true);
        Commit();

        // [WHEN] Viewing financial reports as user with write permission on status
        LibraryLowerPermissions.SetO365Full();
        FinancialReports.OpenView();
        FinancialReports.Filter.SetFilter(Name, AccScheduleName.Name);
        // [THEN] The blocked financial report is visible
        Assert.IsTrue(FinancialReports.First(), 'Blocked financial reports are visible to users with write permission on status.');
        Assert.AreEqual(FinRepStatus.Code, FinancialReports.Status.Value(), 'Financial report status code is incorrect.');
        FinancialReports.Close();

        // [WHEN] Viewing financial reports as user without write permission on status
        LibraryLowerPermissions.SetRead();
        Clear(FinancialReports);
        FinancialReports.OpenView();
        FinancialReports.Filter.SetFilter(Name, AccScheduleName.Name);
        // [THEN] The blocked financial report is not visible
        Assert.IsFalse(FinancialReports.First(), 'Blocked financial reports are not visible to users without write permission on status.');
    end;

    [Test]
    procedure RowDefinitionWithBlockedStatus()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        FinRepStatus: Record "Financial Report Status";
        AccScheduleNames: TestPage "Account Schedule Names";
    begin
        // [SCENARIO] Row definitions with blocked status are only visible to users with write permission on status table
        // Unfortunately it's not possible to test the visibility of row blocked group nor the field styling on the financial report card page.
        Initialize();

        // [GIVEN] Financial report status that is blocked
        FinRepStatus := CreateFinancialReportStatus(true);
        // [GIVEN] Account schedule name with the blocked status
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        AccScheduleName.Validate(Status, FinRepStatus.Code);
        AccScheduleName.Modify(true);
        Commit();

        // [WHEN] Viewing account schedule names as user with write permission on status
        LibraryLowerPermissions.SetO365Full();
        AccScheduleNames.OpenView();
        AccScheduleNames.Filter.SetFilter(Name, AccScheduleName.Name);
        // [THEN] The blocked row definition is visible
        Assert.IsTrue(AccScheduleNames.First(), 'Blocked row definitions are visible to users with write permission on status.');
        Assert.AreEqual(FinRepStatus.Code, AccScheduleNames.Status.Value(), 'Row definition status code is incorrect.');
        AccScheduleNames.Close();

        // [WHEN] Viewing account schedule names as user without write permission on status
        LibraryLowerPermissions.SetRead();
        Clear(AccScheduleNames);
        AccScheduleNames.OpenView();
        // [THEN] The blocked row definition is not visible
        AccScheduleNames.Filter.SetFilter(Name, AccScheduleName.Name);
        Assert.IsFalse(AccScheduleNames.First(), 'Blocked row definitions are not visible to users without write permission on status.');
    end;

    [Test]
    procedure ColumnDefinitionWithBlockedStatus()
    var
        ColumnLayoutName: Record "Column Layout Name";
        FinRepStatus: Record "Financial Report Status";
        ColumnLayoutNames: TestPage "Column Layout Names";
    begin
        // [SCENARIO] Column definitions with blocked status are only visible to users with write
        Initialize();

        // [GIVEN] Financial report status that is blocked
        FinRepStatus := CreateFinancialReportStatus(true);
        // [GIVEN] Column layout name with the blocked status
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        ColumnLayoutName.Validate(Status, FinRepStatus.Code);
        ColumnLayoutName.Modify(true);
        Commit();

        // [WHEN] Viewing column layout names as user with write permission on status
        LibraryLowerPermissions.SetO365Full();
        ColumnLayoutNames.OpenView();
        ColumnLayoutNames.Filter.SetFilter(Name, ColumnLayoutName.Name);
        // [THEN] The blocked column definition is visible
        Assert.IsTrue(ColumnLayoutNames.First(), 'Blocked column definitions are visible to users with write permission on status.');
        Assert.AreEqual(FinRepStatus.Code, ColumnLayoutNames.Status.Value(), 'Column definition status code is incorrect.');
        ColumnLayoutNames.Close();

        // [WHEN] Viewing column layout names as user without write permission on status
        LibraryLowerPermissions.SetRead();
        Clear(ColumnLayoutNames);
        ColumnLayoutNames.OpenView();
        ColumnLayoutNames.Filter.SetFilter(Name, ColumnLayoutName.Name);
        // [THEN] The blocked column definition is not visible
        Assert.IsFalse(ColumnLayoutNames.First(), 'Blocked column definitions are not visible to users without write permission on status.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportAccScheduleToExcelWithDimFilterPostedGLEntries()
    var
        GLAccount: Record "G/L Account";
        GenJournalLine: Record "Gen. Journal Line";
        DimensionValue: array[4] of Record "Dimension Value";
        AccScheduleName: Record "Acc. Schedule Name";
    begin
        // [SCENARIO 637755] Account Schedule must be exported to excel values with filters of dimensions
        Initialize();

        // [GIVEN] 4 Dimensions with Dimension Values:
        // [GIVEN] First - "DIM1" with "DIMVALUE1"
        LibraryDimension.CreateDimensionValue(DimensionValue[1], LibraryERM.GetGlobalDimensionCode(1));

        // [GIVEN] Second - "DIM2" with "DIMVALUE2"
        LibraryDimension.CreateDimWithDimValue(DimensionValue[2]);

        // [GIVEN] Third - "DIM3" with "DIMVALUE3"
        LibraryDimension.CreateDimWithDimValue(DimensionValue[3]);

        // [GIVEN] Fourth - "DIM4" with "DIMVALUE4"
        LibraryDimension.CreateDimWithDimValue(DimensionValue[4]);

        // [GIVEN] G/L Account with posted entries and the dimension value assigned
        LibraryERM.CreateGLAccount(GLAccount);
        LibraryJournals.CreateGenJournalLineWithBatch(
            GenJournalLine,
            GenJournalLine."Document Type"::" ",
            GenJournalLine."Account Type"::"G/L Account",
            GLAccount."No.",
            LibraryRandom.RandDecInRange(1000, 5000, 2));
        GenJournalLine.Validate("Shortcut Dimension 1 Code", DimensionValue[1].Code);
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // [GIVEN] Account Schedule with Analysis View with dimensions: "DIM1", "DIM2", "DIM3" and "DIM4"
        CreateAccScheduleNameWithViewAndDimensions(AccScheduleName, DimensionValue);
        LibraryReportValidation.SetFileName(AccScheduleName.Name);

        // [WHEN] Run export Account Schedule to Excel - Report 29 (Export Acc. Sched. to Excel)
        RunExportAccScheduleToExcel(AccScheduleName, DimensionValue);

        // [THEN] Excel file contains values of dimensions filters
        VerifyDimensionsAndValueInExcel(DimensionValue);

        // [THEN] Verify that the Currency appears only once in the export
        VerifyTextValueAppearsOnce('Currency');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ExportAccScheduleToExcelWithEmptyLCYCode()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        DimensionValue: array[4] of Record "Dimension Value";
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        // [FEATURE] [Excel]
        // [SCENARIO 650415] Account Schedule can be exported to Excel when the LCY Code is blank
        Initialize();

        // [GIVEN] LCY Code is blank
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."LCY Code" := '';
        GeneralLedgerSetup.Modify();

        // [GIVEN] An Account Schedule
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryReportValidation.SetFileName(AccScheduleName.Name);

        // [WHEN] Export Account Schedule to Excel
        RunExportAccScheduleToExcel(AccScheduleName, DimensionValue);

        // [THEN] Excel file is exported without error
        Assert.IsTrue(FILE.Exists(LibraryReportValidation.GetFileName()), AccScheduleExportErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PreviewColumnDefRequiresPreviewRowDef()
    var
        ColumnLayoutName: Record "Column Layout Name";
        ColumnLayoutNames: TestPage "Column Layout Names";
        ColumnLayoutPage: TestPage "Column Layout";
    begin
        // [FEATURE] [AI test 0.4]
        // [FEATURE] [UI]
        // [SCENARIO] Previewing a column definition without a row definition for preview is blocked with an actionable error.
        Initialize();

        // [GIVEN] A column definition with no row definition for preview
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        ColumnLayoutNames.OpenEdit();
        ColumnLayoutNames.GoToKey(ColumnLayoutName.Name);
        ColumnLayoutPage.Trap();
        ColumnLayoutNames.EditColumnLayoutSetup.Invoke();

        // [WHEN] The column definition is previewed
        // [THEN] A specific error asks the user to specify a row definition for preview
        asserterror ColumnLayoutPage.Preview.Invoke();
        Assert.ExpectedError(PreviewRowDefMissingErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PreviewColumnDefWithRowDef()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayoutName: Record "Column Layout Name";
        ColumnLayout: Record "Column Layout";
        ColumnLayoutNames: TestPage "Column Layout Names";
        ColumnLayoutPage: TestPage "Column Layout";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
    begin
        // [FEATURE] [AI test 0.4]
        // [FEATURE] [UI]
        // [SCENARIO] Previewing a column definition opens a view-only financial report using the column definition itself and the row definition specified for preview.
        Initialize();

        // [GIVEN] A row definition with a line, and a column definition with a net change column
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithGLAcc(AccScheduleLine, AccScheduleName.Name, LibraryERM.CreateGLAccountNo(), AccScheduleLine.Show::Yes);
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        CreateColumnLayoutLine(ColumnLayout, ColumnLayoutName.Name, ColumnLayout."Column Type"::"Net Change", '');

        ColumnLayoutNames.OpenEdit();
        ColumnLayoutNames.GoToKey(ColumnLayoutName.Name);
        ColumnLayoutPage.Trap();
        ColumnLayoutNames.EditColumnLayoutSetup.Invoke();

        // [WHEN] A row definition for preview is set
        ColumnLayoutPage.PreviewRowDef.SetValue(AccScheduleName.Name);

        // [THEN] The row definition for preview is saved
        ColumnLayoutName.Get(ColumnLayoutName.Name);
        Assert.AreEqual(AccScheduleName.Name, ColumnLayoutName."Preview Row Def.", 'Preview row definition was not saved.');

        // [WHEN] The column definition is previewed
        AccScheduleOverview.Trap();
        ColumnLayoutPage.Preview.Invoke();

        // [THEN] The financial report is opened with the current column definition and the row definition specified for preview
        AccScheduleOverview.CurrentSchedName.AssertEquals(AccScheduleName.Name);
        AccScheduleOverview.CurrentColumnName.AssertEquals(ColumnLayoutName.Name);

        // [THEN] It is shown as a view-only preview: preview caption and hidden financial report header fields
        Assert.IsTrue(StrPos(AccScheduleOverview.Caption(), 'Preview:') > 0, 'The preview caption is not shown.');
        Assert.IsFalse(AccScheduleOverview.FinancialReportName.Visible(), 'Financial report header fields should be hidden in preview.');

        // [THEN] The row definition content is rendered
        AccScheduleOverview.First();
        AccScheduleOverview.Description.AssertEquals(AccScheduleLine.Description);

        AccScheduleOverview.Close();
        ColumnLayoutPage.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PreviewRowDefRequiresPreviewColumnDef()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleNames: TestPage "Account Schedule Names";
        AccountSchedule: TestPage "Account Schedule";
    begin
        // [FEATURE] [AI test 0.4]
        // [FEATURE] [UI]
        // [SCENARIO] Previewing a row definition without a column definition for preview is blocked with an actionable error.
        Initialize();

        // [GIVEN] A row definition with no column definition for preview
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        AccScheduleNames.OpenEdit();
        AccScheduleNames.GoToKey(AccScheduleName.Name);
        AccountSchedule.Trap();
        AccScheduleNames.EditAccountSchedule.Invoke();

        // [WHEN] The row definition is previewed
        // [THEN] A specific error asks the user to specify a column definition for preview
        asserterror AccountSchedule.Preview.Invoke();
        Assert.ExpectedError(PreviewColumnDefMissingErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PreviewRowDefWithColumnDef()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayoutName: Record "Column Layout Name";
        ColumnLayout: Record "Column Layout";
        AccScheduleNames: TestPage "Account Schedule Names";
        AccountSchedule: TestPage "Account Schedule";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
    begin
        // [FEATURE] [AI test 0.4]
        // [FEATURE] [UI]
        // [SCENARIO] Previewing a row definition opens a view-only financial report using the row definition itself and the column definition specified for preview.
        Initialize();

        // [GIVEN] A row definition with a line, and a column definition with a net change column
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithGLAcc(AccScheduleLine, AccScheduleName.Name, LibraryERM.CreateGLAccountNo(), AccScheduleLine.Show::Yes);
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        CreateColumnLayoutLine(ColumnLayout, ColumnLayoutName.Name, ColumnLayout."Column Type"::"Net Change", '');

        AccScheduleNames.OpenEdit();
        AccScheduleNames.GoToKey(AccScheduleName.Name);
        AccountSchedule.Trap();
        AccScheduleNames.EditAccountSchedule.Invoke();

        // [WHEN] A column definition for preview is set
        AccountSchedule.PreviewColumnDef.SetValue(ColumnLayoutName.Name);

        // [THEN] The column definition for preview is saved
        AccScheduleName.Get(AccScheduleName.Name);
        Assert.AreEqual(ColumnLayoutName.Name, AccScheduleName."Preview Column Def.", 'Preview column definition was not saved.');

        // [WHEN] The row definition is previewed
        AccScheduleOverview.Trap();
        AccountSchedule.Preview.Invoke();

        // [THEN] The financial report is opened with the current row definition and the column definition specified for preview
        AccScheduleOverview.CurrentSchedName.AssertEquals(AccScheduleName.Name);
        AccScheduleOverview.CurrentColumnName.AssertEquals(ColumnLayoutName.Name);

        // [THEN] It is shown as a view-only preview: preview caption and hidden financial report header fields
        Assert.IsTrue(StrPos(AccScheduleOverview.Caption(), 'Preview:') > 0, 'The preview caption is not shown.');
        Assert.IsFalse(AccScheduleOverview.FinancialReportName.Visible(), 'Financial report header fields should be hidden in preview.');

        // [THEN] The row definition content is rendered
        AccScheduleOverview.First();
        AccScheduleOverview.Description.AssertEquals(AccScheduleLine.Description);

        AccScheduleOverview.Close();
        AccountSchedule.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DeletingColumnDefClearsPreviewColumnDef()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        ColumnLayoutName: Record "Column Layout Name";
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] Deleting a column definition clears the preview column reference on row definitions that point to it.
        Initialize();

        // [GIVEN] A row definition that uses a column definition for preview
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        AccScheduleName."Preview Column Def." := ColumnLayoutName.Name;
        AccScheduleName.Modify();

        // [WHEN] The column definition is deleted
        ColumnLayoutName.Delete(true);

        // [THEN] The preview column reference on the row definition is cleared
        AccScheduleName.Get(AccScheduleName.Name);
        Assert.AreEqual('', AccScheduleName."Preview Column Def.", 'Preview column definition reference was not cleared.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DeletingRowDefClearsPreviewRowDef()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        ColumnLayoutName: Record "Column Layout Name";
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] Deleting a row definition clears the preview row reference on column definitions that point to it.
        Initialize();

        // [GIVEN] A column definition that uses a row definition for preview
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        ColumnLayoutName."Preview Row Def." := AccScheduleName.Name;
        ColumnLayoutName.Modify();

        // [WHEN] The row definition is deleted
        AccScheduleName.Delete(true);

        // [THEN] The preview row reference on the column definition is cleared
        ColumnLayoutName.Get(ColumnLayoutName.Name);
        Assert.AreEqual('', ColumnLayoutName."Preview Row Def.", 'Preview row definition reference was not cleared.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure NewRowDefinitionLineInheritsTypeFromPreviousLine()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleNames: TestPage "Account Schedule Names";
        AccountSchedule: TestPage "Account Schedule";
    begin
        // [FEATURE] [UI]
        // [SCENARIO 625586] A new row definition line defaults its type fields from the line above.
        Initialize();

        // [GIVEN] A row definition open on the Account Schedule page
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        AccScheduleNames.OpenEdit();
        AccScheduleNames.GoToKey(AccScheduleName.Name);
        AccountSchedule.Trap();
        AccScheduleNames.EditAccountSchedule.Invoke();

        // [GIVEN] A first line with non-default Row Type, Totaling Type and Amount Type
        AccountSchedule.New();
        AccountSchedule."Totaling Type".SetValue("Acc. Schedule Line Totaling Type"::Formula);
        AccountSchedule."Row Type".SetValue(AccScheduleLine."Row Type"::"Beginning Balance");
        AccountSchedule."Amount Type".SetValue("Account Schedule Amount Type"::"Debit Amount");

        // [WHEN] A new line is added below
        AccountSchedule.New();

        // [THEN] The new line inherits the type fields from the previous line
        AccountSchedule."Totaling Type".AssertEquals("Acc. Schedule Line Totaling Type"::Formula);
        AccountSchedule."Row Type".AssertEquals(AccScheduleLine."Row Type"::"Beginning Balance");
        AccountSchedule."Amount Type".AssertEquals("Account Schedule Amount Type"::"Debit Amount");
        AccountSchedule.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure NewColumnDefinitionLineInheritsTypeFromPreviousLine()
    var
        ColumnLayoutName: Record "Column Layout Name";
        ColumnLayoutNames: TestPage "Column Layout Names";
        ColumnLayoutPage: TestPage "Column Layout";
    begin
        // [FEATURE] [UI]
        // [SCENARIO 625586] A new column definition line defaults its type fields from the line above.
        Initialize();

        // [GIVEN] A column definition open on the Column Layout page
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        ColumnLayoutNames.OpenEdit();
        ColumnLayoutNames.GoToKey(ColumnLayoutName.Name);
        ColumnLayoutPage.Trap();
        ColumnLayoutNames.EditColumnLayoutSetup.Invoke();

        // [GIVEN] A first line with non-default Column Type and Amount Type
        ColumnLayoutPage.New();
        ColumnLayoutPage."Column Type".SetValue("Column Layout Type"::"Net Change");
        ColumnLayoutPage."Amount Type".SetValue("Account Schedule Amount Type"::"Debit Amount");

        // [WHEN] A new line is added below
        ColumnLayoutPage.New();

        // [THEN] The new line inherits the type fields from the previous line
        ColumnLayoutPage."Column Type".AssertEquals("Column Layout Type"::"Net Change");
        ColumnLayoutPage."Amount Type".AssertEquals("Account Schedule Amount Type"::"Debit Amount");
        ColumnLayoutPage.Close();
    end;

    [Test]
    procedure CellCacheReusesFormulaAcrossMarkedOnlyChanges()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccSchedManagement: Codeunit AccSchedManagement;
        CalculationsBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] Visibility marking does not discard calculated formula dependencies.
        Initialize();

        // [GIVEN] A dimension-filtered report "R" with a hidden helper row and two periods.
        CreateFinancialReportPerformanceFixture(AccScheduleLine, ColumnLayout);
        CalculationsBefore := StartFinancialReportCalculationCoverage('OnBeforeCalcGLAcc');
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout[1], 300, false, false);

        // [WHEN] Only the current row is marked for display and then all rows are reconsidered.
        AccScheduleLine.Mark(true);
        AccScheduleLine.MarkedOnly(true);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout[1], 300, false, false);
        AccScheduleLine.MarkedOnly(false);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout[1], 300, false, false);
        CodeCoverageMgt.StopApplicationCoverage();

        // [THEN] Each of the two account rows was calculated only once.
        VerifyFinancialReportCalculationCount('OnBeforeCalcGLAcc', CalculationsBefore, 2);
    end;

    [Test]
    procedure CellCacheRetainsDivisionErrorAcrossMarkedOnlyChanges()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccSchedManagement: Codeunit AccSchedManagement;
        CalculationsBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] A reused formula cell retains its division error when marking changes.
        Initialize();

        // [GIVEN] A formula "F" divides the hidden helper row by zero.
        CreateFinancialReportPerformanceFixture(AccScheduleLine, ColumnLayout);
        AccScheduleLine.Validate(Totaling, 'A/0');
        AccScheduleLine.Modify(true);
        CalculationsBefore := StartFinancialReportCalculationCoverage('OnBeforeCalcGLAcc');
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout[1], 0, true, false);

        // [WHEN] Visibility marking is enabled and disabled.
        AccScheduleLine.Mark(true);
        AccScheduleLine.MarkedOnly(true);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout[1], 0, true, false);
        AccScheduleLine.MarkedOnly(false);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout[1], 0, true, false);
        CodeCoverageMgt.StopApplicationCoverage();

        // [THEN] The helper row was calculated once and every result retained the error.
        VerifyFinancialReportCalculationCount('OnBeforeCalcGLAcc', CalculationsBefore, 1);
    end;

    [Test]
    procedure CellCacheRetainsPeriodErrorAcrossMarkedOnlyChanges()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccSchedManagement: Codeunit AccSchedManagement;
        CalculationsBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] A reused cell retains its period error when marking changes.
        Initialize();

        // [GIVEN] A formula "F" has an invalid calculation period.
        CreateFinancialReportPerformanceFixture(AccScheduleLine, ColumnLayout);
        AccScheduleLine.SetRange("Date Filter", 0D);
        CalculationsBefore := StartFinancialReportCalculationCoverage('OnAfterCalcCellValue');
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout[1], 0, false, true);

        // [WHEN] Visibility marking is enabled and disabled.
        AccScheduleLine.Mark(true);
        AccScheduleLine.MarkedOnly(true);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout[1], 0, false, true);
        AccScheduleLine.MarkedOnly(false);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout[1], 0, false, true);
        CodeCoverageMgt.StopApplicationCoverage();

        // [THEN] The two account cells and their formula were calculated only once.
        VerifyFinancialReportCalculationCount('OnAfterCalcCellValue', CalculationsBefore, 3);
    end;

    [Test]
    procedure FinancialReportOverviewReusesVisibilityCalculations()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccScheduleOverviewPage: Page "Acc. Schedule Overview";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
        CalculationsBefore: Integer;
        StartedAt: DateTime;
        ElapsedMilliseconds: BigInteger;
        SqlStatementsBefore: BigInteger;
        SqlRowsBefore: BigInteger;
        TelemetryDimensions: Dictionary of [Text, Text];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] Display reuses both periods calculated for conditional row visibility.
        Initialize();

        // [GIVEN] A report "R" has conditional rows and a hidden formula dependency.
        CreateFinancialReportPerformanceFixture(AccScheduleLine, ColumnLayout);
        AccScheduleOverviewPage.SetFinancialReportName(AccScheduleLine."Schedule Name");
        CalculationsBefore := StartFinancialReportCalculationCoverage('OnBeforeCalcGLAcc');
        StartedAt := CurrentDateTime();
        SqlStatementsBefore := SessionInformation.SqlStatementsExecuted();
        SqlRowsBefore := SessionInformation.SqlRowsRead();

        // [WHEN] The standard on-screen financial report is opened.
        AccScheduleOverview.Trap();
        AccScheduleOverviewPage.Run();

        // [THEN] Only the conditional account row and formula row are displayed with both periods.
        VerifyFinancialReportOverviewValues(AccScheduleOverview);
        AccScheduleOverview.Close();
        ElapsedMilliseconds := CurrentDateTime() - StartedAt;
        TelemetryDimensions.Add('ElapsedMilliseconds', Format(ElapsedMilliseconds, 0, 9));
        TelemetryDimensions.Add('SqlStatementsExecuted', Format(SessionInformation.SqlStatementsExecuted() - SqlStatementsBefore, 0, 9));
        TelemetryDimensions.Add('SqlRowsRead', Format(SessionInformation.SqlRowsRead() - SqlRowsBefore, 0, 9));
        Session.LogMessage('FINREP658644', FinancialReportPerformanceMsg, Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::All, TelemetryDimensions);
        CodeCoverageMgt.StopApplicationCoverage();
        VerifyFinancialReportCalculationCount('OnBeforeCalcGLAcc', CalculationsBefore, 4);
    end;

    [Test]
    procedure CellCacheInvalidatesFinancialFilters()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccSchedManagement: Codeunit AccSchedManagement;
        AlternateDimensionValueCode: Code[20];
        CalculationsBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] Date and dimension changes invalidate cached financial values.
        Initialize();

        // [GIVEN] A report "R" has different values by date and dimension.
        AlternateDimensionValueCode := CreateFinancialReportPerformanceFixture(AccScheduleLine, ColumnLayout);
        CalculationsBefore := StartFinancialReportCalculationCoverage('OnBeforeCalcGLAcc');
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout[1], 300, false, false);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout[1], 300, false, false);

        // [WHEN] The date and then the dimension filter change.
        AccScheduleLine.SetRange("Date Filter", WorkDate() - 1);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout[1], 30, false, false);
        AccScheduleLine.SetRange("Date Filter", WorkDate());
        AccScheduleLine.SetRange("Dimension 1 Filter", AlternateDimensionValueCode);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout[1], 3000, false, false);
        CodeCoverageMgt.StopApplicationCoverage();

        // [THEN] Each changed context recalculates both account rows, but the unchanged context does not.
        VerifyFinancialReportCalculationCount('OnBeforeCalcGLAcc', CalculationsBefore, 6);
    end;

    [Test]
    procedure CellCacheInvalidatesRowAndColumnDefinitions()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        OtherAccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        OtherColumnLayout: Record "Column Layout";
        AccSchedManagement: Codeunit AccSchedManagement;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] Different definitions do not reuse another definition's cells with the same keys.
        Initialize();

        // [GIVEN] A report "R" has a calculated cell.
        CreateFinancialReportPerformanceFixture(AccScheduleLine, ColumnLayout);
        AccScheduleLine.SetRange("Schedule Name");
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout[1], 300, false, false);

        // [WHEN] Another column definition uses the same line number for a different period.
        CreateFinancialReportPerformanceComparisonColumn(OtherColumnLayout, ColumnLayout[1]);

        // [THEN] The new column definition returns its own amount.
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, OtherColumnLayout, 30, false, false);

        // [WHEN] Another row definition uses the same line number for a different formula.
        CreateFinancialReportPerformanceLiteralRow(OtherAccScheduleLine, AccScheduleLine);

        // [THEN] The new row definition returns its own amount.
        VerifyFinancialReportCell(AccSchedManagement, OtherAccScheduleLine, OtherColumnLayout, 1000, false, false);
    end;

    [Test]
    procedure CellCacheInvalidatesEffectiveCurrency()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccSchedManagement: Codeunit AccSchedManagement;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] Explicit and column-selected additional currency values do not reuse LCY cells.
        Initialize();

        // [GIVEN] A report "R" has different LCY and additional-currency amounts.
        CreateFinancialReportPerformanceFixture(AccScheduleLine, ColumnLayout);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout[1], 300, false, false);

        // [WHEN] Additional currency is requested and then LCY is requested again.
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout[1], 600, false, false, true);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout[1], 300, false, false);

        // [WHEN] The column selects additional currency and then returns to LCY.
        ColumnLayout[1]."Show in ACY" := true;
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout[1], 600, false, false);
        ColumnLayout[1]."Show in ACY" := false;

        // [THEN] The original LCY value is returned rather than a cached additional-currency amount.
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout[1], 300, false, false);
    end;

    [Test]
    procedure FinancialReportVisibilityStopsAtFirstMatchingColumn()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        FinancialReportObserver: Codeunit "ERM Account Schedule II";
        AccScheduleOverviewPage: Page "Acc. Schedule Overview";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] A qualifying first column defers later calculations until display.
        Initialize();
        CreateFinancialReportPerformanceFixture(AccScheduleLine, ColumnLayout);
        FinancialReportObserver.SetFinancialReportCalculationObservation(AccScheduleLine."Schedule Name");
        BindSubscription(FinancialReportObserver);
        AccScheduleOverviewPage.SetFinancialReportName(AccScheduleLine."Schedule Name");

        AccScheduleOverview.Trap();
        AccScheduleOverviewPage.Run();

        VerifyFinancialReportOverviewValues(AccScheduleOverview);
        AccScheduleOverview.Close();
        UnbindSubscription(FinancialReportObserver);
        FinancialReportObserver.VerifyFinancialReportCalculationPhases(2, 2);
    end;

    [Test]
    procedure FinancialReportVisibilityChecksLaterMatchingColumn()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        FinancialReportObserver: Codeunit "ERM Account Schedule II";
        AccScheduleOverviewPage: Page "Acc. Schedule Overview";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] A zero first column does not prevent a later column from showing a row.
        Initialize();
        CreateFinancialReportPerformanceFixture(AccScheduleLine, ColumnLayout);
        SetFinancialReportPerformanceComparisonDate(ColumnLayout[1], '<-2D>');
        FinancialReportObserver.SetFinancialReportCalculationObservation(AccScheduleLine."Schedule Name");
        BindSubscription(FinancialReportObserver);
        AccScheduleOverviewPage.SetFinancialReportName(AccScheduleLine."Schedule Name");

        AccScheduleOverview.Trap();
        AccScheduleOverviewPage.Run();

        VerifyFinancialReportOverviewValues(AccScheduleOverview, 0, 20, 0, 30);
        AccScheduleOverview.Close();
        UnbindSubscription(FinancialReportObserver);
        FinancialReportObserver.VerifyFinancialReportCalculationPhases(4, 0);
    end;

    [Test]
    procedure FinancialReportVisibilityChecksEveryNonmatchingColumn()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        FinancialReportObserver: Codeunit "ERM Account Schedule II";
        AccScheduleOverviewPage: Page "Acc. Schedule Overview";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] Conditional rows with no qualifying column remain hidden.
        Initialize();
        CreateFinancialReportPerformanceFixture(AccScheduleLine, ColumnLayout);
        SetFinancialReportPerformanceComparisonDate(ColumnLayout[1], '<-2D>');
        SetFinancialReportPerformanceComparisonDate(ColumnLayout[2], '<-3D>');
        FinancialReportObserver.SetFinancialReportCalculationObservation(AccScheduleLine."Schedule Name");
        BindSubscription(FinancialReportObserver);
        AccScheduleOverviewPage.SetFinancialReportName(AccScheduleLine."Schedule Name");

        AccScheduleOverview.Trap();
        AccScheduleOverviewPage.Run();

        Assert.IsFalse(AccScheduleOverview.First(), FinancialReportHiddenRowErr);
        AccScheduleOverview.Close();
        UnbindSubscription(FinancialReportObserver);
        FinancialReportObserver.VerifyFinancialReportCalculationPhases(4, 0);
    end;

    [Test]
    procedure FinancialReportVisibilityUsesRoundedColumnValues()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        FinancialReportObserver: Codeunit "ERM Account Schedule II";
        AccScheduleOverviewPage: Page "Acc. Schedule Overview";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] A first-column amount rounded to zero does not establish visibility.
        Initialize();
        CreateFinancialReportPerformanceFixture(AccScheduleLine, ColumnLayout);
        ColumnLayout[1].Validate("Rounding Factor", ColumnLayout[1]."Rounding Factor"::"1000000");
        ColumnLayout[1].Modify(true);
        FinancialReportObserver.SetFinancialReportCalculationObservation(AccScheduleLine."Schedule Name");
        BindSubscription(FinancialReportObserver);
        AccScheduleOverviewPage.SetFinancialReportName(AccScheduleLine."Schedule Name");

        AccScheduleOverview.Trap();
        AccScheduleOverviewPage.Run();

        VerifyFinancialReportOverviewValues(AccScheduleOverview, 0, 20, 0, 30);
        AccScheduleOverview.Close();
        UnbindSubscription(FinancialReportObserver);
        FinancialReportObserver.VerifyFinancialReportCalculationPhases(4, 0);
    end;

    [Test]
    procedure FinancialReportVisibilityPreservesLaterColumnAdjustment()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        FinancialReportColumnEvents: Codeunit "Financial Report Column Events";
        FinancialReportObserver: Codeunit "ERM Account Schedule II";
        AccScheduleOverviewPage: Page "Acc. Schedule Overview";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] A later column event can clear an earlier qualifying value.
        Initialize();
        CreateFinancialReportPerformanceFixture(AccScheduleLine, ColumnLayout);
        FinancialReportColumnEvents.SetColumnAdjustments(ColumnLayout[1]."Column Layout Name", 0, 0);
        FinancialReportObserver.SetFinancialReportCalculationObservation(AccScheduleLine."Schedule Name");
        BindSubscription(FinancialReportColumnEvents);
        BindSubscription(FinancialReportObserver);
        AccScheduleOverviewPage.SetFinancialReportName(AccScheduleLine."Schedule Name");

        AccScheduleOverview.Trap();
        AccScheduleOverviewPage.Run();

        Assert.IsFalse(AccScheduleOverview.First(), FinancialReportHiddenRowErr);
        AccScheduleOverview.Close();
        UnbindSubscription(FinancialReportObserver);
        UnbindSubscription(FinancialReportColumnEvents);
        FinancialReportObserver.VerifyFinancialReportCalculationPhases(4, 0);
    end;

    [Test]
    procedure FinancialReportVisibilityDisplaysEventAdjustedValues()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        FinancialReportColumnEvents: Codeunit "Financial Report Column Events";
        FinancialReportObserver: Codeunit "ERM Account Schedule II";
        AccScheduleOverviewPage: Page "Acc. Schedule Overview";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] Visibility and rendering retain values adjusted by a later column event.
        Initialize();
        CreateFinancialReportPerformanceFixture(AccScheduleLine, ColumnLayout);
        FinancialReportColumnEvents.SetColumnAdjustments(ColumnLayout[1]."Column Layout Name", 0, 42);
        FinancialReportObserver.SetFinancialReportCalculationObservation(AccScheduleLine."Schedule Name");
        BindSubscription(FinancialReportColumnEvents);
        BindSubscription(FinancialReportObserver);
        AccScheduleOverviewPage.SetFinancialReportName(AccScheduleLine."Schedule Name");

        AccScheduleOverview.Trap();
        AccScheduleOverviewPage.Run();

        VerifyFinancialReportOverviewValues(AccScheduleOverview, 0, 42, 0, 42);
        AccScheduleOverview.Close();
        UnbindSubscription(FinancialReportObserver);
        UnbindSubscription(FinancialReportColumnEvents);
        FinancialReportObserver.VerifyFinancialReportCalculationPhases(4, 0);
    end;

    [Test]
    procedure FinancialReportVisibilityCalculatesDeferredCellErrors()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        FinancialReportObserver: Codeunit "ERM Account Schedule II";
        AccScheduleOverviewPage: Page "Acc. Schedule Overview";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] Rendering a deferred division-error cell retains its unfavorable error style.
        Initialize();
        CreateFinancialReportPerformanceFixture(AccScheduleLine, ColumnLayout);
        ColumnLayout[1].Validate("Column No.", 'C1');
        ColumnLayout[1].Modify(true);
        ColumnLayout[2].Validate("Column Type", ColumnLayout[2]."Column Type"::Formula);
        Clear(ColumnLayout[2]."Comparison Date Formula");
        ColumnLayout[2].Validate(Formula, 'C1/0');
        ColumnLayout[2].Modify(true);
        FinancialReportObserver.SetFinancialReportCalculationObservation(AccScheduleLine."Schedule Name");
        BindSubscription(FinancialReportObserver);
        AccScheduleOverviewPage.SetFinancialReportName(AccScheduleLine."Schedule Name");

        AccScheduleOverview.Trap();
        AccScheduleOverviewPage.Run();

        VerifyFinancialReportOverviewValues(AccScheduleOverview, 200, 0, 300, 0);
        AccScheduleOverview.Close();
        UnbindSubscription(FinancialReportObserver);
        FinancialReportObserver.VerifyFinancialReportDeferredError();
    end;

    [Test]
    procedure FinancialReportVisibilityReconsidersHiddenRowsAfterFilterChange()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccScheduleOverviewPage: Page "Acc. Schedule Overview";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] A date-filter change reconsiders previously hidden conditional rows.
        Initialize();
        CreateFinancialReportPerformanceFixture(AccScheduleLine, ColumnLayout);
        SetFinancialReportPerformanceComparisonDate(ColumnLayout[1], '<-2D>');
        SetFinancialReportPerformanceComparisonDate(ColumnLayout[2], '<-3D>');
        AccScheduleOverviewPage.SetFinancialReportName(AccScheduleLine."Schedule Name");
        AccScheduleOverview.Trap();
        AccScheduleOverviewPage.Run();
        Assert.IsFalse(AccScheduleOverview.First(), FinancialReportHiddenRowErr);

        AccScheduleOverview.DateFilter.SetValue(Format(WorkDate() + 2));

        VerifyFinancialReportOverviewValues(AccScheduleOverview);
        AccScheduleOverview.Close();
    end;

    [Test]
    procedure FinancialReportVisibilityPreservesOppositeSign()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccScheduleOverviewPage: Page "Acc. Schedule Overview";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] Opposite-sign presentation does not reverse positive-balance visibility.
        Initialize();
        CreateFinancialReportPerformanceFixture(AccScheduleLine, ColumnLayout);
        AccScheduleLine.SetRange("Row No.", 'B');
        AccScheduleLine.FindFirst();
        AccScheduleLine.Validate("Show Opposite Sign", true);
        AccScheduleLine.Validate(Show, AccScheduleLine.Show::"When Positive Balance");
        AccScheduleLine.Modify(true);
        AccScheduleLine.SetRange("Row No.");
        AccScheduleOverviewPage.SetFinancialReportName(AccScheduleLine."Schedule Name");

        AccScheduleOverview.Trap();
        AccScheduleOverviewPage.Run();

        VerifyFinancialReportOverviewValues(AccScheduleOverview, -200, -20, 300, 30);
        AccScheduleOverview.Close();
    end;

    [Test]
    procedure GroupedLedgerTotalsReuseAccountSelections()
    var
        AccScheduleLine: array[3] of Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        CodeCoverage: Record "Code Coverage";
        AccSchedManagement: Codeunit AccSchedManagement;
        LedgerReadsBefore: Integer;
        GroupedReadsBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] Different and overlapping account operands share one ledger context.
        Initialize();

        // [GIVEN] Rows "A", "B", and "C" select two accounts separately and together.
        CreateFinancialReportPerformanceGroupedRows(AccScheduleLine, ColumnLayout);
        LedgerReadsBefore := StartFinancialReportCalculationCoverage('GLEntry.CalcSums*Amount');
        GroupedReadsBefore := GetFinancialReportCalculationCount('TotalsQuery.Open');

        // [WHEN] All three rows are calculated for the same period and dimension.
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[1], ColumnLayout[1], 100, false, false);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[2], ColumnLayout[1], 200, false, false);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[3], ColumnLayout[1], 300, false, false);
        CodeCoverageMgt.StopApplicationCoverage();

        // [THEN] Financial values are unchanged without a separate legacy aggregate for each row.
        Assert.AreEqual(
            0,
            CodeCoverageMgt.GetNoOfHitsCoverageForObject(
                CodeCoverage."Object Type"::Codeunit, Codeunit::AccSchedManagement, 'GLEntry.CalcSums*Amount') - LedgerReadsBefore,
            FinancialReportLedgerWorkErr);
        VerifyFinancialReportLedgerWork('TotalsQuery.Open', GroupedReadsBefore, 1);
    end;

    [Test]
    procedure GroupedLedgerTotalsSeparateComparisonPeriods()
    var
        AccScheduleLine: array[3] of Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        CodeCoverage: Record "Code Coverage";
        AccSchedManagement: Codeunit AccSchedManagement;
        LedgerReadsBefore: Integer;
        GroupedReadsBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] A comparison period uses its own shared totals, not the current-period totals.
        Initialize();

        // [GIVEN] Rows "A", "B", and "C" have distinct amounts in two daily periods.
        CreateFinancialReportPerformanceGroupedRows(AccScheduleLine, ColumnLayout);
        LedgerReadsBefore := StartFinancialReportCalculationCoverage('GLEntry.CalcSums*Amount');
        GroupedReadsBefore := GetFinancialReportCalculationCount('TotalsQuery.Open');

        // [WHEN] Both periods are calculated through one calculation instance.
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[1], ColumnLayout[1], 100, false, false);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[2], ColumnLayout[1], 200, false, false);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[3], ColumnLayout[1], 300, false, false);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[1], ColumnLayout[2], 10, false, false);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[2], ColumnLayout[2], 20, false, false);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[3], ColumnLayout[2], 30, false, false);
        CodeCoverageMgt.StopApplicationCoverage();

        // [THEN] Both contexts retain their values without per-row legacy aggregates.
        Assert.AreEqual(
            0,
            CodeCoverageMgt.GetNoOfHitsCoverageForObject(
                CodeCoverage."Object Type"::Codeunit, Codeunit::AccSchedManagement, 'GLEntry.CalcSums*Amount') - LedgerReadsBefore,
            FinancialReportLedgerWorkErr);
        VerifyFinancialReportLedgerWork('TotalsQuery.Open', GroupedReadsBefore, 2);
    end;

    [Test]
    procedure GroupedLedgerTotalsPreserveAccountFilterAndBalanceSemantics()
    var
        AccScheduleLine: array[3] of Record "Acc. Schedule Line";
        EmptyAccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccSchedManagement: Codeunit AccSchedManagement;
        LegacyAccSchedManagement: Codeunit AccSchedManagement;
        FinancialReportObserver: Codeunit "ERM Account Schedule II";
        AccountFilter: Text[250];
        GroupedReadsBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] Ranges, wildcards, absent totals and operand-level balance checks match legacy results.
        Initialize();

        // [GIVEN] Account "A" has a negative balance and account "B" has a positive balance.
        CreateFinancialReportPerformanceGroupedRows(AccScheduleLine, ColumnLayout);
        CreateFinancialReportPerformanceEntry(
            AccScheduleLine[1].Totaling, AccScheduleLine[1].GetRangeMin("Dimension 1 Filter"), WorkDate(), -150);
        CreateFinancialReportPerformanceAccountRow(
            EmptyAccScheduleLine, AccScheduleLine[1], LibraryERM.CreateGLAccountNo());
        AccountFilter := StrSubstNo('%1*|%2*', AccScheduleLine[1].Totaling, AccScheduleLine[2].Totaling);
        AccScheduleLine[3].Totaling := GetFinancialReportAccountRange(AccScheduleLine[1].Totaling, AccScheduleLine[2].Totaling);
        AccScheduleLine[3].Show := AccScheduleLine[3].Show::"When Positive Balance";
        AccScheduleLine[1].Totaling := AccountFilter;
        AccScheduleLine[1].Show := AccScheduleLine[1].Show::"When Positive Balance";
        AccScheduleLine[2].Totaling := AccountFilter;
        AccScheduleLine[2].Show := AccScheduleLine[2].Show::"When Negative Balance";
        GroupedReadsBefore := StartFinancialReportCalculationCoverage('TotalsQuery.Open');

        // [WHEN] Aggregate operands and individually enumerated wildcard accounts are calculated.
        VerifyFinancialReportLedgerParity(AccSchedManagement, LegacyAccSchedManagement, FinancialReportObserver, AccScheduleLine[3], ColumnLayout[1], 150);
        VerifyFinancialReportLedgerParity(AccSchedManagement, LegacyAccSchedManagement, FinancialReportObserver, AccScheduleLine[1], ColumnLayout[1], 200);
        VerifyFinancialReportLedgerParity(AccSchedManagement, LegacyAccSchedManagement, FinancialReportObserver, AccScheduleLine[2], ColumnLayout[1], -50);
        VerifyFinancialReportLedgerParity(AccSchedManagement, LegacyAccSchedManagement, FinancialReportObserver, EmptyAccScheduleLine, ColumnLayout[1], 0);
        CodeCoverageMgt.StopApplicationCoverage();

        // [THEN] All account selections share one grouped read without changing balance-test granularity.
        VerifyFinancialReportLedgerWork('TotalsQuery.Open', GroupedReadsBefore, 1);
    end;

    [Test]
    procedure GroupedLedgerTotalsPreserveDimensionAndBusinessUnitIntersections()
    var
        AccScheduleLine: array[3] of Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccSchedManagement: Codeunit AccSchedManagement;
        LegacyAccSchedManagement: Codeunit AccSchedManagement;
        FinancialReportObserver: Codeunit "ERM Account Schedule II";
        GroupedReadsBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] Page, row and column intersections remain distinct grouped contexts.
        Initialize();

        // [GIVEN] Entries differ by both dimensions and business unit, with intersecting report filters.
        CreateFinancialReportPerformanceContextFixture(AccScheduleLine, ColumnLayout);
        GroupedReadsBefore := StartFinancialReportCalculationCoverage('TotalsQuery.Open');

        // [WHEN] Rows share one context, then select another dimension and another business unit.
        VerifyFinancialReportLedgerParity(AccSchedManagement, LegacyAccSchedManagement, FinancialReportObserver, AccScheduleLine[2], ColumnLayout[1], 60);
        VerifyFinancialReportLedgerParity(AccSchedManagement, LegacyAccSchedManagement, FinancialReportObserver, AccScheduleLine[3], ColumnLayout[1], 100);
        VerifyFinancialReportLedgerParity(AccSchedManagement, LegacyAccSchedManagement, FinancialReportObserver, AccScheduleLine[1], ColumnLayout[1], 160);
        VerifyFinancialReportLedgerParity(AccSchedManagement, LegacyAccSchedManagement, FinancialReportObserver, AccScheduleLine[3], ColumnLayout[2], 80);
        CodeCoverageMgt.StopApplicationCoverage();

        // [THEN] Exactly the three effective contexts are retrieved.
        VerifyFinancialReportLedgerWork('TotalsQuery.Open', GroupedReadsBefore, 3);
    end;

    [Test]
    procedure GroupedLedgerTotalsRefreshAndIsolateCalculationInstances()
    var
        AccScheduleLine: array[3] of Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccSchedManagement: Codeunit AccSchedManagement;
        OtherAccSchedManagement: Codeunit AccSchedManagement;
        GroupedReadsBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] Independent calculations and explicit refresh never reuse stale grouped totals.
        Initialize();

        // [GIVEN] One calculation has cached the original totals.
        CreateFinancialReportPerformanceGroupedRows(AccScheduleLine, ColumnLayout);
        GroupedReadsBefore := StartFinancialReportCalculationCoverage('TotalsQuery.Open');
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[3], ColumnLayout[1], 300, false, false);

        // [WHEN] New entries are added and an independent calculation starts.
        CreateFinancialReportPerformanceEntry(
            AccScheduleLine[1].Totaling, AccScheduleLine[1].GetRangeMin("Dimension 1 Filter"), WorkDate(), 50);
        VerifyFinancialReportCell(OtherAccSchedManagement, AccScheduleLine[3], ColumnLayout[1], 350, false, false);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[3], ColumnLayout[1], 300, false, false);

        // [WHEN] The original calculation explicitly recalculates.
        AccSchedManagement.ForceRecalculate(true);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[3], ColumnLayout[1], 350, false, false);
        AccSchedManagement.ForceRecalculate(false);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[3], ColumnLayout[1], 350, false, false);
        CodeCoverageMgt.StopApplicationCoverage();

        // [THEN] The independent instance and refresh each load their own current totals.
        VerifyFinancialReportLedgerWork('TotalsQuery.Open', GroupedReadsBefore, 3);
    end;

    [Test]
    procedure GroupedLedgerTotalsPreserveClosingDateBoundary()
    var
        AccScheduleLine: array[3] of Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccSchedManagement: Codeunit AccSchedManagement;
        LegacyAccSchedManagement: Codeunit AccSchedManagement;
        FinancialReportObserver: Codeunit "ERM Account Schedule II";
        ClosingPeriodEnd: Date;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] Beginning balances include the closing date and keep comparison-period boundaries.
        Initialize();

        // [GIVEN] Account "A" has a normal entry, a closing entry and a next-period entry.
        CreateFinancialReportPerformanceGroupedRows(AccScheduleLine, ColumnLayout);
        ClosingPeriodEnd := DMY2Date(31, 12, Date2DMY(WorkDate(), 3) - 2);
        CreateFinancialReportPerformanceEntry(
            AccScheduleLine[1].Totaling, AccScheduleLine[1].GetRangeMin("Dimension 1 Filter"), ClosingPeriodEnd, 50);
        CreateFinancialReportPerformanceEntry(
            AccScheduleLine[1].Totaling, AccScheduleLine[1].GetRangeMin("Dimension 1 Filter"), ClosingDate(ClosingPeriodEnd), 70);
        CreateFinancialReportPerformanceEntry(
            AccScheduleLine[1].Totaling, AccScheduleLine[1].GetRangeMin("Dimension 1 Filter"), ClosingPeriodEnd + 1, 90);
        AccScheduleLine[1].SetRange("Date Filter", ClosingPeriodEnd + 1);
        AccScheduleLine[1]."Row Type" := AccScheduleLine[1]."Row Type"::"Beginning Balance";

        // [WHEN] The current and comparison beginning balances are calculated.
        VerifyFinancialReportLedgerParity(AccSchedManagement, LegacyAccSchedManagement, FinancialReportObserver, AccScheduleLine[1], ColumnLayout[1], 120);
        VerifyFinancialReportLedgerParity(AccSchedManagement, LegacyAccSchedManagement, FinancialReportObserver, AccScheduleLine[1], ColumnLayout[2], 0);
    end;

    [Test]
    procedure GroupedLedgerTotalsRetainBudgetPath()
    var
        AccScheduleLine: array[3] of Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccSchedManagement: Codeunit AccSchedManagement;
        GroupedReadsBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] Budget cells use their existing source rather than grouped posted entries.
        Initialize();

        // [GIVEN] A budget differs from the posted ledger totals.
        CreateFinancialReportPerformanceGroupedRows(AccScheduleLine, ColumnLayout);
        CreateFinancialReportPerformanceBudget(AccScheduleLine[1], ColumnLayout[1]);
        GroupedReadsBefore := StartFinancialReportCalculationCoverage('TotalsQuery.Open');

        // [WHEN] The budget cell is calculated.
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[1], ColumnLayout[1], 777, false, false);
        CodeCoverageMgt.StopApplicationCoverage();

        // [THEN] No grouped posted-ledger query is used.
        VerifyFinancialReportLedgerWork('TotalsQuery.Open', GroupedReadsBefore, 0);
    end;

    [Test]
    procedure GroupedLedgerTotalsRetainAnalysisViewPath()
    var
        AccScheduleLine: array[3] of Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccSchedManagement: Codeunit AccSchedManagement;
        GroupedReadsBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] Analysis View cells use their existing aggregates.
        Initialize();

        // [GIVEN] An Analysis View contains an amount different from the posted ledger.
        CreateFinancialReportPerformanceGroupedRows(AccScheduleLine, ColumnLayout);
        CreateFinancialReportPerformanceAnalysisView(AccScheduleLine[1]);
        GroupedReadsBefore := StartFinancialReportCalculationCoverage('TotalsQuery.Open');

        // [WHEN] The Analysis View cell is calculated.
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[1], ColumnLayout[1], 888, false, false);
        CodeCoverageMgt.StopApplicationCoverage();

        // [THEN] No grouped posted-ledger query is used.
        VerifyFinancialReportLedgerWork('TotalsQuery.Open', GroupedReadsBefore, 0);
    end;

    [Test]
    procedure GroupedLedgerTotalsRetainCurrencyAndAmountPaths()
    var
        AccScheduleLine: array[3] of Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccSchedManagement: Codeunit AccSchedManagement;
        GroupedReadsBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] ACY, debit and credit cells retain their source amounts and legacy retrieval.
        Initialize();

        // [GIVEN] The report includes both debit and credit entries.
        CreateFinancialReportPerformanceGroupedRows(AccScheduleLine, ColumnLayout);
        CreateFinancialReportPerformanceEntry(
            AccScheduleLine[1].Totaling, AccScheduleLine[1].GetRangeMin("Dimension 1 Filter"), WorkDate(), -40);
        GroupedReadsBefore := StartFinancialReportCalculationCoverage('TotalsQuery.Open');
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[3], ColumnLayout[1], 260, false, false);

        // [WHEN] The cell uses ACY and then debit and credit amounts.
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[3], ColumnLayout[1], 520, false, false, true);
        ColumnLayout[1]."Amount Type" := ColumnLayout[1]."Amount Type"::"Debit Amount";
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[3], ColumnLayout[1], 300, false, false);
        ColumnLayout[1]."Amount Type" := ColumnLayout[1]."Amount Type"::"Credit Amount";
        AccSchedManagement.ForceRecalculate(true);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[3], ColumnLayout[1], 40, false, false);
        AccSchedManagement.ForceRecalculate(false);
        CodeCoverageMgt.StopApplicationCoverage();

        // [THEN] Only the original LCY net-amount request used grouped retrieval.
        VerifyFinancialReportLedgerWork('TotalsQuery.Open', GroupedReadsBefore, 1);
    end;

    [Test]
    procedure GroupedLedgerTotalsFallBackForExtraFilter()
    var
        AccScheduleLine: array[3] of Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccSchedManagement: Codeunit AccSchedManagement;
        OtherAccSchedManagement: Codeunit AccSchedManagement;
        FinancialReportObserver: Codeunit "ERM Account Schedule II";
        GroupedReadsBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] An extra filter in another group cannot reuse unrestricted grouped totals.
        Initialize();

        // [GIVEN] Unrestricted totals have already been loaded.
        CreateFinancialReportPerformanceGroupedRows(AccScheduleLine, ColumnLayout);
        GroupedReadsBefore := StartFinancialReportCalculationCoverage('TotalsQuery.Open');
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[1], ColumnLayout[1], 100, false, false);
        FinancialReportObserver.SetFinancialReportLedgerEntryFilter(
            AccScheduleLine[1]."Schedule Name", GetFinancialReportPerformanceEntryNo(AccScheduleLine[1]));
        BindSubscription(FinancialReportObserver);

        // [WHEN] An extension restricts entries to account "A" in filter group 17.
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[3], ColumnLayout[1], 100, false, false);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[2], ColumnLayout[1], 0, false, false);
        UnbindSubscription(FinancialReportObserver);

        // [THEN] A separate unrestricted calculation remains independent of the fallback results.
        VerifyFinancialReportCell(OtherAccSchedManagement, AccScheduleLine[3], ColumnLayout[1], 300, false, false);
        CodeCoverageMgt.StopApplicationCoverage();
        VerifyFinancialReportLedgerWork('TotalsQuery.Open', GroupedReadsBefore, 2);
    end;

    [Test]
    procedure GroupedLedgerTotalsKeepDirectAggregateCallsFresh()
    var
        AccScheduleLine: array[3] of Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        GLAccount: Record "G/L Account";
        AccSchedManagement: Codeunit AccSchedManagement;
        GroupedReadsBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] Public direct aggregate calls remain fresh outside the explicit cell-cache lifecycle.
        Initialize();

        // [GIVEN] Cell calculation has populated grouped totals.
        CreateFinancialReportPerformanceGroupedRows(AccScheduleLine, ColumnLayout);
        GroupedReadsBefore := StartFinancialReportCalculationCoverage('TotalsQuery.Open');
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[1], ColumnLayout[1], 100, false, false);
        GLAccount.Get(AccScheduleLine[1].Totaling);
        GLAccount.SetRange("Date Filter", WorkDate());
        Assert.AreEqual(100, AccSchedManagement.CalcGLAcc(GLAccount, AccScheduleLine[1], ColumnLayout[1], false), FinancialReportCellValueErr);

        // [WHEN] A new entry is added before another direct aggregate call.
        CreateFinancialReportPerformanceEntry(
            AccScheduleLine[1].Totaling, AccScheduleLine[1].GetRangeMin("Dimension 1 Filter"), WorkDate(), 50);

        // [THEN] Direct aggregation observes new data without implicitly refreshing cached cells.
        Assert.AreEqual(150, AccSchedManagement.CalcGLAcc(GLAccount, AccScheduleLine[1], ColumnLayout[1], false), FinancialReportCellValueErr);
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[1], ColumnLayout[1], 100, false, false);
        CodeCoverageMgt.StopApplicationCoverage();
        VerifyFinancialReportLedgerWork('TotalsQuery.Open', GroupedReadsBefore, 1);
    end;

    [Test]
    procedure GroupedLedgerTotalsPreserveZeroAndHiddenFormula()
    var
        AccScheduleLine: array[3] of Record "Acc. Schedule Line";
        FormulaAccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccSchedManagement: Codeunit AccSchedManagement;
        LegacyAccSchedManagement: Codeunit AccSchedManagement;
        FinancialReportObserver: Codeunit "ERM Account Schedule II";
        GroupedReadsBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] A zero-total hidden dependency remains part of formula calculation.
        Initialize();

        // [GIVEN] Hidden row "A" has offsetting entries and formula "F" references "A" and "B".
        CreateFinancialReportPerformanceGroupedRows(AccScheduleLine, ColumnLayout);
        CreateFinancialReportPerformanceEntry(
            AccScheduleLine[1].Totaling, AccScheduleLine[1].GetRangeMin("Dimension 1 Filter"), WorkDate(), -100);
        FormulaAccScheduleLine.Copy(AccScheduleLine[1]);
        FormulaAccScheduleLine.SetRange("Row No.", 'F');
        FormulaAccScheduleLine.FindFirst();
        FormulaAccScheduleLine.SetRange("Row No.");
        GroupedReadsBefore := StartFinancialReportCalculationCoverage('TotalsQuery.Open');

        // [WHEN] The zero dependency and the formula are evaluated.
        VerifyFinancialReportLedgerParity(AccSchedManagement, LegacyAccSchedManagement, FinancialReportObserver, AccScheduleLine[1], ColumnLayout[1], 0);
        VerifyFinancialReportLedgerParity(AccSchedManagement, LegacyAccSchedManagement, FinancialReportObserver, FormulaAccScheduleLine, ColumnLayout[1], 200);
        CodeCoverageMgt.StopApplicationCoverage();

        // [THEN] One complete total set supplies both the zero row and its formula.
        VerifyFinancialReportLedgerWork('TotalsQuery.Open', GroupedReadsBefore, 1);
    end;

    [Test]
    procedure FinancialReportGroupedLedgerPerformance()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccScheduleOverviewPage: Page "Acc. Schedule Overview";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
        StartedAt: DateTime;
        EndedAt: DateTime;
        ElapsedMilliseconds: BigInteger;
        SqlStatementsBefore: BigInteger;
        SqlRowsBefore: BigInteger;
        TelemetryDimensions: Dictionary of [Text, Text];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] A complete two-period interaction over 64 accounts retains every displayed value.
        Initialize();

        // [GIVEN] A report has 64 accounts, conditional rows and a hidden formula dependency.
        CreateFinancialReportPerformanceLargeFixture(AccScheduleLine, ColumnLayout);
        AccScheduleOverviewPage.SetFinancialReportName(AccScheduleLine."Schedule Name");
        StartedAt := CurrentDateTime();
        SqlStatementsBefore := SessionInformation.SqlStatementsExecuted();
        SqlRowsBefore := SessionInformation.SqlRowsRead();

        // [WHEN] The standard financial report is opened and every displayed row is read.
        AccScheduleOverview.Trap();
        AccScheduleOverviewPage.Run();
        VerifyFinancialReportOverviewLargeValues(AccScheduleOverview);
        AccScheduleOverview.Close();
        EndedAt := CurrentDateTime();
        ElapsedMilliseconds := EndedAt - StartedAt;

        // [THEN] Record the complete interaction without fixture setup or elapsed-time assertions.
        TelemetryDimensions.Add('StartedAt', Format(StartedAt, 0, 9));
        TelemetryDimensions.Add('EndedAt', Format(EndedAt, 0, 9));
        TelemetryDimensions.Add('ElapsedMilliseconds', Format(ElapsedMilliseconds, 0, 9));
        TelemetryDimensions.Add('SqlStatementsExecuted', Format(SessionInformation.SqlStatementsExecuted() - SqlStatementsBefore, 0, 9));
        TelemetryDimensions.Add('SqlRowsRead', Format(SessionInformation.SqlRowsRead() - SqlRowsBefore, 0, 9));
        Session.LogMessage('FINREP658644L', FinancialReportPerformanceMsg, Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::All, TelemetryDimensions);
    end;

    [Test]
    procedure GroupedLedgerTotalsBoundExpandedBuffer()
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccScheduleOverviewPage: Page "Acc. Schedule Overview";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
        BufferRowsBefore: Integer;
        GroupedReadsBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] Buffer growth is limited to one account total per effective period.
        Initialize();

        // [GIVEN] A report uses 64 accounts in two periods.
        CreateFinancialReportPerformanceLargeFixture(AccScheduleLine, ColumnLayout);
        AccScheduleOverviewPage.SetFinancialReportName(AccScheduleLine."Schedule Name");
        BufferRowsBefore := StartFinancialReportCalculationCoverage('TempGLAccountTotals.Insert');
        GroupedReadsBefore := GetFinancialReportCalculationCount('TotalsQuery.Open');

        // [WHEN] The complete report is displayed.
        AccScheduleOverview.Trap();
        AccScheduleOverviewPage.Run();
        VerifyFinancialReportOverviewLargeValues(AccScheduleOverview);
        AccScheduleOverview.Close();
        CodeCoverageMgt.StopApplicationCoverage();

        // [THEN] Two grouped reads populate exactly 128 account totals, not a row-by-cell buffer.
        VerifyFinancialReportLedgerWork('TotalsQuery.Open', GroupedReadsBefore, 2);
        VerifyFinancialReportLedgerWork('TempGLAccountTotals.Insert', BufferRowsBefore, 128);
    end;

    [Test]
    procedure GroupedLedgerTotalsRetainSelfUnbindingFilter()
    var
        AccScheduleLine: array[3] of Record "Acc. Schedule Line";
        ColumnLayout: array[2] of Record "Column Layout";
        AccSchedManagement: Codeunit AccSchedManagement;
        FinancialReportObserver: Codeunit "ERM Account Schedule II";
        GroupedReadsBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658644] A one-shot subscriber cannot make its own filter disappear from eligibility checks.
        Initialize();

        // [GIVEN] Unrestricted totals are loaded before a one-shot entry filter is bound.
        CreateFinancialReportPerformanceGroupedRows(AccScheduleLine, ColumnLayout);
        GroupedReadsBefore := StartFinancialReportCalculationCoverage('TotalsQuery.Open');
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[1], ColumnLayout[1], 100, false, false);
        FinancialReportObserver.SetFinancialReportLedgerEntryFilterOnce(
            AccScheduleLine[1]."Schedule Name", GetFinancialReportPerformanceEntryNo(AccScheduleLine[1]));
        BindSubscription(FinancialReportObserver);

        // [WHEN] The subscriber restricts the overlapping row to account "A" and unbinds itself.
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[3], ColumnLayout[1], 100, false, false);

        // [THEN] The following row is unrestricted again and reuses the original complete totals.
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine[2], ColumnLayout[1], 200, false, false);
        CodeCoverageMgt.StopApplicationCoverage();
        VerifyFinancialReportLedgerWork('TotalsQuery.Open', GroupedReadsBefore, 1);
    end;

    local procedure Initialize()
    var
        FinancialReportMgt: Codeunit "Financial Report Mgt.";
    begin
        LibraryVariableStorage.Clear();
        Clear(LibraryReportValidation);
        LibrarySetupStorage.Restore();
        CodeCoverageMgt.StopApplicationCoverage();

        if IsInitialized then
            exit;

        FinancialReportMgt.Initialize();
        IsInitialized := true;
        Commit();
        LibrarySetupStorage.Save(DATABASE::"General Ledger Setup");
    end;

    local procedure CreateAccScheduleWithFourLines(var AccountScheduleName: Code[10]; var ColLayoutName: Code[10]; var LineDescription: array[4] of Text; ShowOption: Enum "Acc. Schedule Line Show")
    var
        AccScheduleName: Record "Acc. Schedule Name";
        ColumnLayoutName: Record "Column Layout Name";
        ColumnLayout: Record "Column Layout";
        AccScheduleLine: Record "Acc. Schedule Line";
        GLAccountNo: array[4] of Code[20];
        i: Integer;
    begin
        GLAccountNo[1] := '';
        GLAccountNo[2] := LibraryERM.CreateGLAccountNo();
        GLAccountNo[3] := CreateGLAccountWithNetChange(LibraryRandom.RandDecInRange(1000, 2000, 2));
        GLAccountNo[4] := CreateGLAccountWithNetChange(-LibraryRandom.RandDecInRange(1000, 2000, 2));

        LibraryERM.CreateAccScheduleName(AccScheduleName);
        for i := 1 to ArrayLen(GLAccountNo) do begin
            CreateAccScheduleLineWithGLAcc(AccScheduleLine, AccScheduleName.Name, GLAccountNo[i], ShowOption);
            LineDescription[i] := AccScheduleLine.Description;
        end;

        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        CreateColumnLayoutLine(ColumnLayout, ColumnLayoutName.Name, ColumnLayout."Column Type"::"Net Change", '');

        AccountScheduleName := AccScheduleName.Name;
        ColLayoutName := ColumnLayoutName.Name;
    end;

    local procedure CreateAccScheduleLineWithGLAcc(var AccScheduleLine: Record "Acc. Schedule Line"; AccScheduleName: Code[10]; GLAccountNo: Code[20]; ShowValue: Enum "Acc. Schedule Line Show")
    begin
        CreateAccScheduleLine(AccScheduleLine, AccScheduleName, AccScheduleLine."Totaling Type"::"Posting Accounts", GLAccountNo);
        AccScheduleLine.Validate(Show, ShowValue);
        AccScheduleLine.Modify(true);
    end;

    local procedure CreateAccScheduleNameWithViewAndDimensions(var AccScheduleName: Record "Acc. Schedule Name"; DimensionValue: array[4] of Record "Dimension Value")
    var
        AnalysisView: Record "Analysis View";
    begin
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        LibraryERM.CreateAnalysisView(AnalysisView);
        AnalysisView.Validate("Dimension 1 Code", DimensionValue[1]."Dimension Code");
        AnalysisView.Validate("Dimension 2 Code", DimensionValue[2]."Dimension Code");
        AnalysisView.Validate("Dimension 3 Code", DimensionValue[3]."Dimension Code");
        AnalysisView.Validate("Dimension 4 Code", DimensionValue[4]."Dimension Code");
        AnalysisView.Modify(true);
        AccScheduleName.Validate("Analysis View Name", AnalysisView.Code);
        AccScheduleName.Modify(true);
    end;

    local procedure CreateAccScheduleLine(var AccScheduleLine: Record "Acc. Schedule Line"; AccScheduleName: Code[10]; NewTotalingTypeValue: Enum "Acc. Schedule Line Totaling Type"; NewTotalingValue: Text[250])
    begin
        LibraryERM.CreateAccScheduleLine(AccScheduleLine, AccScheduleName);
        AccScheduleLine.Validate("Row No.", LibraryUtility.GenerateGUID());
        AccScheduleLine.Validate(Description, LibraryUtility.GenerateGUID());
        AccScheduleLine.Validate("Totaling Type", NewTotalingTypeValue);
        AccScheduleLine.Validate(Totaling, NewTotalingValue);
        AccScheduleLine.Modify(true);
    end;

    local procedure CreateColumnLayout(var ColumnLayout: Record "Column Layout")
    var
        ColumnLayoutName: Record "Column Layout Name";
    begin
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        LibraryERM.CreateColumnLayout(ColumnLayout, ColumnLayoutName.Name);
    end;

    local procedure CreateColumnLayoutLine(var ColumnLayout: Record "Column Layout"; ColumnLayoutName: Code[10]; NewColumnTypeValue: Enum "Column Layout Type"; NewFormulaValue: Code[80])
    begin
        LibraryERM.CreateColumnLayout(ColumnLayout, ColumnLayoutName);
        ColumnLayout.Validate("Column No.", LibraryUtility.GenerateGUID());
        ColumnLayout.Validate("Column Header", LibraryUtility.GenerateGUID());
        ColumnLayout.Validate("Column Type", NewColumnTypeValue);
        ColumnLayout.Validate(Formula, NewFormulaValue);
        ColumnLayout.Modify(true);
    end;

    local procedure CreateColumns(ColumnLayoutName: Record "Column Layout Name"; Formula: Code[80]; NumberOfColumns: Integer)
    var
        ColumnLayout: Record "Column Layout";
        Counter: Integer;
    begin
        for Counter := 1 to NumberOfColumns do
            CreateColumnLayoutLine(ColumnLayout, ColumnLayoutName.Name, ColumnLayout."Column Type"::Formula, Formula);
    end;

    local procedure CreateSimpleColumnLayout(var ColumnLayout: Record "Column Layout"; ColumnLayoutName: Code[10])
    begin
        LibraryERM.CreateColumnLayout(ColumnLayout, ColumnLayoutName);
        ColumnLayout.Validate("Column No.", LibraryUtility.GenerateGUID());
        ColumnLayout.Validate("Column Header", LibraryUtility.GenerateGUID());
        ColumnLayout.Validate("Column Type", "Column Layout Type"::"Net Change");
        ColumnLayout.Modify(true);
    end;

    local procedure CreateFinancialReportPerformanceAccountRow(var AccScheduleLine: Record "Acc. Schedule Line"; var SourceAccScheduleLine: Record "Acc. Schedule Line"; AccountFilter: Text[250])
    begin
        CreateAccScheduleLine(
            AccScheduleLine, SourceAccScheduleLine."Schedule Name", SourceAccScheduleLine."Totaling Type"::"Posting Accounts", AccountFilter);
        AccScheduleLine.CopyFilters(SourceAccScheduleLine);
    end;

    local procedure CreateFinancialReportPerformanceAnalysisView(var AccScheduleLine: Record "Acc. Schedule Line")
    var
        AccScheduleName: Record "Acc. Schedule Name";
        AnalysisView: Record "Analysis View";
        AnalysisViewEntry: Record "Analysis View Entry";
    begin
        LibraryERM.CreateAnalysisView(AnalysisView);
        AnalysisView.Validate("Dimension 1 Code", LibraryERM.GetGlobalDimensionCode(1));
        AnalysisView.Modify(true);
        AccScheduleName.Get(AccScheduleLine."Schedule Name");
        AccScheduleName.Validate("Analysis View Name", AnalysisView.Code);
        AccScheduleName.Modify(true);
        AnalysisViewEntry.Init();
        AnalysisViewEntry."Account Source" := AnalysisViewEntry."Account Source"::"G/L Account";
        AnalysisViewEntry.Validate("Analysis View Code", AnalysisView.Code);
        AnalysisViewEntry.Validate("Account No.", AccScheduleLine.Totaling);
        AnalysisViewEntry."Dimension 1 Value Code" := AccScheduleLine.GetRangeMin("Dimension 1 Filter");
        AnalysisViewEntry."Posting Date" := WorkDate();
        AnalysisViewEntry."Entry No." := 1;
        AnalysisViewEntry.Amount := 888;
        AnalysisViewEntry.Insert();
    end;

    local procedure CreateFinancialReportPerformanceBudget(var AccScheduleLine: Record "Acc. Schedule Line"; var ColumnLayout: Record "Column Layout")
    var
        GLBudgetName: Record "G/L Budget Name";
        GLBudgetEntry: Record "G/L Budget Entry";
    begin
        LibraryERM.CreateGLBudgetName(GLBudgetName);
        LibraryERM.CreateGLBudgetEntry(GLBudgetEntry, WorkDate(), AccScheduleLine.Totaling, GLBudgetName.Name);
        GLBudgetEntry.Validate("Global Dimension 1 Code", AccScheduleLine.GetRangeMin("Dimension 1 Filter"));
        GLBudgetEntry.Validate(Amount, 777);
        GLBudgetEntry.Modify(true);
        AccScheduleLine.SetRange("G/L Budget Filter", GLBudgetName.Name);
        ColumnLayout."Ledger Entry Type" := ColumnLayout."Ledger Entry Type"::"Budget Entries";
    end;

    local procedure CreateFinancialReportPerformanceComparisonColumn(var ColumnLayout: Record "Column Layout"; SourceColumnLayout: Record "Column Layout")
    var
        ColumnLayoutName: Record "Column Layout Name";
        ComparisonDateFormula: DateFormula;
    begin
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        ColumnLayout := SourceColumnLayout;
        ColumnLayout."Column Layout Name" := ColumnLayoutName.Name;
        Evaluate(ComparisonDateFormula, '<-1D>');
        ColumnLayout.Validate("Comparison Date Formula", ComparisonDateFormula);
        ColumnLayout.Insert(true);
    end;

    local procedure CreateFinancialReportPerformanceContextEntry(GLAccountNo: Code[20]; Dimension1ValueCode: Code[20]; Dimension2ValueCode: Code[20]; BusinessUnitCode: Code[20]; Amount: Decimal)
    var
        GLEntry: Record "G/L Entry";
    begin
        GLEntry.Get(CreateFinancialReportPerformanceEntry(GLAccountNo, Dimension1ValueCode, WorkDate(), Amount));
        GLEntry.Validate("Global Dimension 2 Code", Dimension2ValueCode);
        GLEntry.Validate("Business Unit Code", BusinessUnitCode);
        GLEntry.Modify();
    end;

    local procedure CreateFinancialReportPerformanceContextFixture(var AccScheduleLine: array[3] of Record "Acc. Schedule Line"; var ColumnLayout: array[2] of Record "Column Layout")
    var
        BusinessUnit: array[2] of Record "Business Unit";
        Dimension2Value: array[2] of Record "Dimension Value";
        AlternateDimension1Code: Code[20];
        SelectedDimension1Code: Code[20];
        RowIndex: Integer;
        ColumnIndex: Integer;
    begin
        CreateFinancialReportPerformanceGroupedRows(AccScheduleLine, ColumnLayout);
        SelectedDimension1Code := AccScheduleLine[1].GetRangeMin("Dimension 1 Filter");
        AlternateDimension1Code := CreateFinancialReportPerformanceFixtureDimension();
        LibraryDimension.CreateDimensionValue(Dimension2Value[1], LibraryERM.GetGlobalDimensionCode(2));
        LibraryDimension.CreateDimensionValue(Dimension2Value[2], LibraryERM.GetGlobalDimensionCode(2));
        LibraryERM.CreateBusinessUnit(BusinessUnit[1]);
        LibraryERM.CreateBusinessUnit(BusinessUnit[2]);
        CreateFinancialReportPerformanceContextEntry(AccScheduleLine[1].Totaling, SelectedDimension1Code, Dimension2Value[1].Code, BusinessUnit[1].Code, 40);
        CreateFinancialReportPerformanceContextEntry(AccScheduleLine[1].Totaling, SelectedDimension1Code, Dimension2Value[1].Code, BusinessUnit[2].Code, 80);
        CreateFinancialReportPerformanceContextEntry(AccScheduleLine[1].Totaling, AlternateDimension1Code, Dimension2Value[1].Code, BusinessUnit[1].Code, 160);
        CreateFinancialReportPerformanceContextEntry(AccScheduleLine[2].Totaling, SelectedDimension1Code, Dimension2Value[1].Code, BusinessUnit[1].Code, 60);
        CreateFinancialReportPerformanceContextEntry(AccScheduleLine[2].Totaling, SelectedDimension1Code, Dimension2Value[2].Code, BusinessUnit[1].Code, 120);
        for RowIndex := 1 to ArrayLen(AccScheduleLine) do begin
            AccScheduleLine[RowIndex]."Dimension 1 Totaling" := SelectedDimension1Code;
            AccScheduleLine[RowIndex]."Dimension 2 Totaling" := Dimension2Value[1].Code;
            AccScheduleLine[RowIndex].Modify();
            AccScheduleLine[RowIndex].SetFilter("Dimension 1 Filter", '%1|%2', SelectedDimension1Code, AlternateDimension1Code);
            AccScheduleLine[RowIndex].SetFilter("Dimension 2 Filter", '%1|%2', Dimension2Value[1].Code, Dimension2Value[2].Code);
            AccScheduleLine[RowIndex].SetFilter("Business Unit Filter", '%1|%2', BusinessUnit[1].Code, BusinessUnit[2].Code);
        end;
        AccScheduleLine[1]."Dimension 1 Totaling" := AlternateDimension1Code;
        AccScheduleLine[1].Modify();
        for ColumnIndex := 1 to ArrayLen(ColumnLayout) do begin
            Clear(ColumnLayout[ColumnIndex]."Comparison Date Formula");
            ColumnLayout[ColumnIndex]."Dimension 1 Totaling" := StrSubstNo('%1|%2', SelectedDimension1Code, AlternateDimension1Code);
            ColumnLayout[ColumnIndex]."Dimension 2 Totaling" := StrSubstNo('%1|%2', Dimension2Value[1].Code, Dimension2Value[2].Code);
            ColumnLayout[ColumnIndex]."Business Unit Totaling" := BusinessUnit[ColumnIndex].Code;
            ColumnLayout[ColumnIndex].Modify();
        end;
    end;

    local procedure CreateFinancialReportPerformanceEntry(GLAccountNo: Code[20]; DimensionValueCode: Code[20]; PostingDate: Date; Amount: Decimal): BigInteger
    var
        GLEntry: Record "G/L Entry";
    begin
        GLEntry.Init();
        GLEntry."Entry No." := LibraryUtility.GetNewRecNo(GLEntry, GLEntry.FieldNo("Entry No."));
        GLEntry.Validate("G/L Account No.", GLAccountNo);
        GLEntry.Validate("Global Dimension 1 Code", DimensionValueCode);
        GLEntry."Posting Date" := PostingDate;
        GLEntry.Amount := Amount;
        GLEntry."Debit Amount" := (Abs(Amount) + Amount) / 2;
        GLEntry."Credit Amount" := (Abs(Amount) - Amount) / 2;
        GLEntry."Additional-Currency Amount" := Amount * 2;
        GLEntry."Add.-Currency Debit Amount" := GLEntry."Debit Amount" * 2;
        GLEntry."Add.-Currency Credit Amount" := GLEntry."Credit Amount" * 2;
        GLEntry.Insert();
        exit(GLEntry."Entry No.");
    end;

    local procedure CreateFinancialReportPerformanceFixture(var AccScheduleLine: Record "Acc. Schedule Line"; var ColumnLayout: array[2] of Record "Column Layout"): Code[20]
    var
        AccScheduleName: Record "Acc. Schedule Name";
        ColumnLayoutName: Record "Column Layout Name";
        DimensionValue: array[2] of Record "Dimension Value";
        FinancialReport: Record "Financial Report";
        GLAccountNo: array[2] of Code[20];
        ComparisonDateFormula: DateFormula;
    begin
        LibraryDimension.CreateDimensionValue(DimensionValue[1], LibraryERM.GetGlobalDimensionCode(1));
        LibraryDimension.CreateDimensionValue(DimensionValue[2], LibraryERM.GetGlobalDimensionCode(1));
        GLAccountNo[1] := LibraryERM.CreateGLAccountNo();
        GLAccountNo[2] := LibraryERM.CreateGLAccountNo();
        CreateFinancialReportPerformanceEntry(GLAccountNo[1], DimensionValue[1].Code, WorkDate(), 100);
        CreateFinancialReportPerformanceEntry(GLAccountNo[2], DimensionValue[1].Code, WorkDate(), 200);
        CreateFinancialReportPerformanceEntry(GLAccountNo[1], DimensionValue[1].Code, WorkDate() - 1, 10);
        CreateFinancialReportPerformanceEntry(GLAccountNo[2], DimensionValue[1].Code, WorkDate() - 1, 20);
        CreateFinancialReportPerformanceEntry(GLAccountNo[1], DimensionValue[2].Code, WorkDate(), 1000);
        CreateFinancialReportPerformanceEntry(GLAccountNo[2], DimensionValue[2].Code, WorkDate(), 2000);

        LibraryERM.CreateAccScheduleName(AccScheduleName);
        CreateAccScheduleLineWithGLAcc(AccScheduleLine, AccScheduleName.Name, GLAccountNo[1], AccScheduleLine.Show::No);
        AccScheduleLine.Validate("Row No.", 'A');
        AccScheduleLine.Validate(Description, 'A');
        AccScheduleLine.Modify(true);
        CreateAccScheduleLineWithGLAcc(AccScheduleLine, AccScheduleName.Name, GLAccountNo[2], AccScheduleLine.Show::"If Any Column Not Zero");
        AccScheduleLine.Validate("Row No.", 'B');
        AccScheduleLine.Validate(Description, 'B');
        AccScheduleLine.Modify(true);
        CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name, AccScheduleLine."Totaling Type"::Formula, 'A+B');
        AccScheduleLine.Validate("Row No.", 'F');
        AccScheduleLine.Validate(Description, 'F');
        AccScheduleLine.Validate(Show, AccScheduleLine.Show::"If Any Column Not Zero");
        AccScheduleLine.Modify(true);
        AccScheduleLine.SetRange("Schedule Name", AccScheduleName.Name);
        AccScheduleLine.SetRange("Date Filter", WorkDate());
        AccScheduleLine.SetRange("Dimension 1 Filter", DimensionValue[1].Code);

        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        CreateColumnLayoutLine(ColumnLayout[1], ColumnLayoutName.Name, ColumnLayout[1]."Column Type"::"Net Change", '');
        CreateColumnLayoutLine(ColumnLayout[2], ColumnLayoutName.Name, ColumnLayout[2]."Column Type"::"Net Change", '');
        Evaluate(ComparisonDateFormula, '<-1D>');
        ColumnLayout[2].Validate("Comparison Date Formula", ComparisonDateFormula);
        ColumnLayout[2].Modify(true);

        FinancialReport.Get(AccScheduleName.Name);
        FinancialReport.Validate("Financial Report Column Group", ColumnLayoutName.Name);
        FinancialReport.DateFilter := Format(WorkDate());
        FinancialReport.Dim1Filter := DimensionValue[1].Code;
        Clear(FinancialReport.StartDateFilterFormula);
        Clear(FinancialReport.EndDateFilterFormula);
        FinancialReport.DateFilterPeriodFormula := '';
        FinancialReport.Modify(true);
        exit(DimensionValue[2].Code);
    end;

    local procedure CreateFinancialReportPerformanceFixtureDimension(): Code[20]
    var
        DimensionValue: Record "Dimension Value";
    begin
        LibraryDimension.CreateDimensionValue(DimensionValue, LibraryERM.GetGlobalDimensionCode(1));
        exit(DimensionValue.Code);
    end;

    local procedure CreateFinancialReportPerformanceGroupedRows(var AccScheduleLine: array[3] of Record "Acc. Schedule Line"; var ColumnLayout: array[2] of Record "Column Layout")
    var
        SourceAccScheduleLine: Record "Acc. Schedule Line";
    begin
        CreateFinancialReportPerformanceFixture(SourceAccScheduleLine, ColumnLayout);
        AccScheduleLine[1].CopyFilters(SourceAccScheduleLine);
        AccScheduleLine[1].FindFirst();
        AccScheduleLine[2].Copy(AccScheduleLine[1]);
        AccScheduleLine[2].Next();
        CreateAccScheduleLine(
            AccScheduleLine[3], SourceAccScheduleLine."Schedule Name", SourceAccScheduleLine."Totaling Type"::"Posting Accounts",
            StrSubstNo('%1|%2', AccScheduleLine[1].Totaling, AccScheduleLine[2].Totaling));
        AccScheduleLine[3].CopyFilters(SourceAccScheduleLine);
    end;

    local procedure CreateFinancialReportPerformanceLargeFixture(var AccScheduleLine: Record "Acc. Schedule Line"; var ColumnLayout: array[2] of Record "Column Layout")
    var
        GLAccountNo: Code[20];
        DimensionValueCode: Code[20];
        AccountIndex: Integer;
    begin
        CreateFinancialReportPerformanceFixture(AccScheduleLine, ColumnLayout);
        DimensionValueCode := AccScheduleLine.GetRangeMin("Dimension 1 Filter");
        for AccountIndex := 3 to 64 do begin
            GLAccountNo := LibraryERM.CreateGLAccountNo();
            CreateFinancialReportPerformanceEntry(GLAccountNo, DimensionValueCode, WorkDate(), AccountIndex * 100);
            CreateFinancialReportPerformanceEntry(GLAccountNo, DimensionValueCode, WorkDate() - 1, AccountIndex * 10);
            CreateAccScheduleLineWithGLAcc(
                AccScheduleLine, AccScheduleLine."Schedule Name", GLAccountNo, AccScheduleLine.Show::"If Any Column Not Zero");
            AccScheduleLine.Description := Format(AccountIndex);
            AccScheduleLine.Modify();
        end;
        AccScheduleLine.SetRange("Date Filter", WorkDate());
        AccScheduleLine.SetRange("Dimension 1 Filter", DimensionValueCode);
    end;

    local procedure CreateFinancialReportPerformanceLiteralRow(var AccScheduleLine: Record "Acc. Schedule Line"; var SourceAccScheduleLine: Record "Acc. Schedule Line")
    var
        AccScheduleName: Record "Acc. Schedule Name";
    begin
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        AccScheduleLine := SourceAccScheduleLine;
        AccScheduleLine."Schedule Name" := AccScheduleName.Name;
        AccScheduleLine.Validate(Totaling, '1000');
        AccScheduleLine.Insert(true);
        AccScheduleLine.CopyFilters(SourceAccScheduleLine);
    end;

    local procedure CreateLines(AccScheduleName: Record "Acc. Schedule Name"; Totaling: Text[250]; TotalingType: Enum "Acc. Schedule Line Totaling Type"; NumberOfRows: Integer)
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        Counter: Integer;
    begin
        for Counter := 1 to NumberOfRows do
            CreateAccScheduleLine(AccScheduleLine, AccScheduleName.Name, TotalingType, Totaling);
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

    local procedure CopyAccountSchedule(SourceAccountScheduleName: Code[10])
    var
        AccountScheduleNames: TestPage "Account Schedule Names";
    begin
        AccountScheduleNames.OpenView();
        AccountScheduleNames.FILTER.SetFilter(Name, SourceAccountScheduleName);
        AccountScheduleNames.CopyAccountSchedule.Invoke();
    end;

    local procedure CopyMultipleAccountSchedule(SourceAccountScheduleName1: Code[10]; SourceAccountScheduleName2: Code[10])
    var
        AccScheduleName: Record "Acc. Schedule Name";
    begin
        AccScheduleName.SetFilter(Name, StrSubstNo('%1 | %2', SourceAccountScheduleName1, SourceAccountScheduleName2));
        REPORT.RunModal(REPORT::"Copy Account Schedule", true, true, AccScheduleName);
    end;

    local procedure CopyColumnLayout(SourceColumnLayoutName: Code[10])
    var
        ColumnLayoutNames: TestPage "Column Layout Names";
    begin
        Commit();
        ColumnLayoutNames.OpenView();
        ColumnLayoutNames.Filter.SetFilter(Name, SourceColumnLayoutName);
        ColumnLayoutNames.CopyColumnLayout.Invoke();
    end;

    local procedure CopyColumnLayoutFromColumnLayoutPage(SourceColumnLayoutName: Code[10])
    var
        ColumnLayoutNames: TestPage "Column Layout Names";
    begin
        Commit();
        ColumnLayoutNames.OpenView();
        ColumnLayoutNames.GoToKey(SourceColumnLayoutName);
        ColumnLayoutNames.CopyColumnLayout.Invoke();
    end;

    local procedure RunAccountScheduleReport(ScheduleName: Code[10]; ColumnLayoutName: Code[10])
    var
        AccountSchedule: Report "Account Schedule";
    begin
        Clear(AccountSchedule);
        AccountSchedule.SetFinancialReportName(ScheduleName);
        AccountSchedule.SetColumnLayoutName(ColumnLayoutName);
        AccountSchedule.SetFilters(Format(WorkDate()), '', '', '', '', '', '', '');
        Commit();
        AccountSchedule.Run();
    end;

    local procedure RunAccountScheduleReportWithDims(ScheduleName: Code[10]; ColumnLayoutName: Code[10]; DimensionValue: array[4] of Record "Dimension Value")
    var
        AccountSchedule: Report "Account Schedule";
    begin
        Clear(AccountSchedule);
        AccountSchedule.SetFinancialReportName(ScheduleName);
        AccountSchedule.SetColumnLayoutName(ColumnLayoutName);
        AccountSchedule.SetFilters(
          Format(WorkDate()), '', '', '', DimensionValue[1].Code, DimensionValue[2].Code, DimensionValue[3].Code, DimensionValue[4].Code);
        Commit();
        AccountSchedule.Run();
    end;

    local procedure RunAccountScheduleReportSaveAsExcel(ScheduleName: Code[10]; ColumnLayoutName: Code[10])
    var
        AccountSchedule: Report "Account Schedule";
    begin
        Clear(AccountSchedule);
        AccountSchedule.SetFinancialReportName(ScheduleName);
        AccountSchedule.SetColumnLayoutName(ColumnLayoutName);
        AccountSchedule.SetFilters(Format(WorkDate()), '', '', '', '', '', '', '');
        AccountSchedule.SaveAsExcel(LibraryReportValidation.GetFileName());
    end;

    local procedure RunExportAccScheduleToExcel(AccScheduleName: Record "Acc. Schedule Name"; DimensionValue: array[4] of Record "Dimension Value")
    var
        AccScheduleLine: Record "Acc. Schedule Line";
    begin
        AccScheduleLine.SetRange("Schedule Name", AccScheduleName.Name);
        AccScheduleLine.SetRange("Date Filter", CalcDate('<-CY>', WorkDate()), CalcDate('<CY>', WorkDate()));
        AccScheduleLine.SetRange("Dimension 1 Filter", DimensionValue[1].Code);
        AccScheduleLine.SetRange("Dimension 2 Filter", DimensionValue[2].Code);
        AccScheduleLine.SetRange("Dimension 3 Filter", DimensionValue[3].Code);
        AccScheduleLine.SetRange("Dimension 4 Filter", DimensionValue[4].Code);
        RunExportAccSchedule(AccScheduleLine, AccScheduleName);
    end;

    local procedure RunExportAccSchedule(var AccScheduleLine: Record "Acc. Schedule Line"; AccScheduleName: Record "Acc. Schedule Name")
    var
        FinancialReport: Record "Financial Report";
        ExportAccSchedToExcel: Report "Export Acc. Sched. to Excel";
    begin
        FinancialReport.Get(AccScheduleName.Name);
        ExportAccSchedToExcel.SetFileNameSilent(LibraryReportValidation.GetFileName());
        ExportAccSchedToExcel.SetOptions(AccScheduleLine, FinancialReport."Financial Report Column Group", false, FinancialReport.Name, FinancialReport.DimPerspective);
        ExportAccSchedToExcel.SetTestMode(true);
        ExportAccSchedToExcel.UseRequestPage(false);
        ExportAccSchedToExcel.Run();
    end;

    [Scope('OnPrem')]
    procedure RunExportAccScheduleWithDimFilter(AccScheduleName: Record "Acc. Schedule Name"; DimFilterValue: array[4] of Code[20])
    var
        AccountSchedule: Report "Account Schedule";
    begin
        Clear(AccountSchedule);
        AccountSchedule.SetFinancialReportName(AccScheduleName.Name);
        AccountSchedule.SetFilters(Format(WorkDate()), '', '', '', DimFilterValue[1], DimFilterValue[2], DimFilterValue[3], DimFilterValue[4]);
        AccountSchedule.SaveAsExcel(LibraryReportValidation.GetFileName());
    end;

    local procedure RunAccountScheduleReportAndLoad(AccScheduleName: Record "Acc. Schedule Name")
    var
        RequestPageXMLDocument: XMLDocument;
        FinancialReportXMLNode: XMLNode;
        NewFinancialReportXMLElement: XmlElement;
        RequestPageXML: Text;
    begin
        RequestPageXML := REPORT.RunRequestPage(REPORT::"Account Schedule", RequestPageXML);
        XmlDocument.ReadFrom(RequestPageXML, RequestPageXMLDocument);
        NewFinancialReportXMLElement := XMLElement.Create('Field');
        NewFinancialReportXMLElement.SetAttribute('name', 'FinancialReportName');
        NewFinancialReportXMLElement.Add(XmlText.Create(AccScheduleName.Name));
        RequestPageXMLDocument.AsXmlNode().SelectSingleNode('//Field[@name=''FinancialReportName'']', FinancialReportXMLNode);
        FinancialReportXMLNode.ReplaceWith(NewFinancialReportXMLElement);
        RequestPageXMLDocument.WriteTo(RequestPageXML);
        LibraryReportDataset.RunReportAndLoad(REPORT::"Account Schedule", AccScheduleName, RequestPageXML);
    end;

    local procedure RunExportAccScheduleToExcelToStream(AccScheduleOverview: TestPage "Acc. Schedule Overview"; var OutStream: OutStream)
    var
        FinancialReport: Record "Financial Report";
        AccScheduleLine: Record "Acc. Schedule Line";
        FinReportExcelTemplate: Record "Fin. Report Excel Template";
        ExportAccSchedToExcel: Report "Export Acc. Sched. to Excel";
    begin
        FinancialReport.Get(AccScheduleOverview.FinancialReportName.Value);
        AccScheduleLine.SetRange("Schedule Name", AccScheduleOverview.CurrentSchedName.Value);
        AccScheduleLine.SetFilter("Date Filter", AccScheduleOverview.DateFilter.Value); // Mirror the filter from the overview page
        ExportAccSchedToExcel.SetOptions(AccScheduleLine, FinancialReport."Financial Report Column Group", FinancialReport.UseAmountsInAddCurrency, FinancialReport.Name);
        if AccScheduleOverview.ExcelTemplateCode.Value <> '' then begin
            FinReportExcelTemplate.Get(FinancialReport.Name, AccScheduleOverview.ExcelTemplateCode.Value);
            ExportAccSchedToExcel.SetUseExistingTemplate(FinReportExcelTemplate);
        end;
        ExportAccSchedToExcel.SetSaveToStream(true);
        ExportAccSchedToExcel.UseRequestPage(false);
        ExportAccSchedToExcel.RunModal();
        ExportAccSchedToExcel.GetSavedStream(OutStream);
    end;

    local procedure UpdateGLSetupAddReportingCurrency(CurrencyCode: Code[10])
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."Additional Reporting Currency" := CurrencyCode;
        GeneralLedgerSetup.Modify();
    end;

    local procedure UpdateGLSetupLocalCurrencySymbol(): Text[10]
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."Local Currency Symbol" := '$';
        GeneralLedgerSetup.Modify();
        exit(GeneralLedgerSetup."Local Currency Symbol");
    end;

    local procedure VerifyDimensionsAndValueInExcel(DimensionValue: array[4] of Record "Dimension Value")
    begin
        LibraryReportValidation.OpenExcelFile();
        VerifyDimFilterAndDimValue(DimensionValue[1], 3);
        VerifyDimFilterAndDimValue(DimensionValue[2], 4);
        VerifyDimFilterAndDimValue(DimensionValue[3], 5);
        VerifyDimFilterAndDimValue(DimensionValue[4], 6);
    end;

    local procedure VerifyDimFilterAndDimValue(DimensionValue: Record "Dimension Value"; RowId: Integer)
    begin
        Assert.AreEqual(
          StrSubstNo(DimFilterStrTok, DimensionValue."Dimension Code"),
          UpperCase(LibraryReportValidation.GetValueFromSpecifiedCellOnWorksheet(1, RowId, 1)), DimFilterErr);
        LibraryReportValidation.VerifyCellValue(RowId, 2, DimensionValue.Code);
    end;

    local procedure AssertAccountScheduleCopyEqualsAccountSchedule(AccountScheduleCopy: Code[10]; AccountScheduleSource: Code[10])
    var
        FromAccScheduleName: Record "Acc. Schedule Name";
        ToAccScheduleName: Record "Acc. Schedule Name";
    begin
        FromAccScheduleName.Get(AccountScheduleSource);
        ToAccScheduleName.Get(AccountScheduleCopy);

        ToAccScheduleName.TestField(Description, FromAccScheduleName.Description);
        ToAccScheduleName.TestField("Analysis View Name", FromAccScheduleName."Analysis View Name");
    end;

    local procedure AssertAccountScheduleLineCopyEqualsAccountScheduleLine(AccountScheduleCopy: Code[10]; AccountScheduleSource: Code[10])
    var
        FromAccScheduleLine: Record "Acc. Schedule Line";
        ToAccScheduleLine: Record "Acc. Schedule Line";
    begin
        AssertAccountScheduleLineCopyCountEqualsAccountScheduleLineCount(
          ToAccScheduleLine, FromAccScheduleLine, AccountScheduleCopy, AccountScheduleSource);
        AssertAccountScheduleLineCopyValuesEqualAccountScheduleLineValues(ToAccScheduleLine, FromAccScheduleLine);
    end;

    local procedure AssertAccountScheduleLineCopyEqualsAccountScheduleLineExceptShow(AccountScheduleCopy: Code[10]; AccountScheduleSource: Code[10])
    var
        FromAccScheduleLine: Record "Acc. Schedule Line";
        ToAccScheduleLine: Record "Acc. Schedule Line";
    begin
        AssertAccountScheduleLineCopyCountEqualsAccountScheduleLineCount(
          ToAccScheduleLine, FromAccScheduleLine, AccountScheduleCopy, AccountScheduleSource);
        AssertAccountScheduleLineCopyValuesEqualAccountScheduleLineValuesExceptShow(ToAccScheduleLine, FromAccScheduleLine);
    end;

    local procedure AssertAccountScheduleLineCopyCountEqualsAccountScheduleLineCount(var ToAccScheduleLine: Record "Acc. Schedule Line"; var FromAccScheduleLine: Record "Acc. Schedule Line"; AccountScheduleCopy: Code[10]; AccountScheduleSource: Code[10])
    begin
        FromAccScheduleLine.SetRange("Schedule Name", AccountScheduleSource);
        ToAccScheduleLine.SetRange("Schedule Name", AccountScheduleCopy);

        Assert.RecordCount(ToAccScheduleLine, FromAccScheduleLine.Count);
    end;

    local procedure AssertAccountScheduleLineCopyValuesEqualAccountScheduleLineValues(var ToAccScheduleLine: Record "Acc. Schedule Line"; var FromAccScheduleLine: Record "Acc. Schedule Line")
    begin
        FromAccScheduleLine.FindSet();
        ToAccScheduleLine.FindSet();

        repeat
            AssertAccountScheduleLineValuesAreEqual(ToAccScheduleLine, FromAccScheduleLine);
            ToAccScheduleLine.TestField(Show, FromAccScheduleLine.Show);
        until (ToAccScheduleLine.Next() = 0) and (FromAccScheduleLine.Next() = 0);
    end;

    local procedure AssertAccountScheduleLineCopyValuesEqualAccountScheduleLineValuesExceptShow(var ToAccScheduleLine: Record "Acc. Schedule Line"; var FromAccScheduleLine: Record "Acc. Schedule Line")
    var
        FirstLineIsChecked: Boolean;
    begin
        FromAccScheduleLine.FindSet();
        ToAccScheduleLine.FindSet();

        repeat
            AssertAccountScheduleLineValuesAreEqual(ToAccScheduleLine, FromAccScheduleLine);
            if FirstLineIsChecked then
                ToAccScheduleLine.TestField(Show, FromAccScheduleLine.Show)
            else begin
                ToAccScheduleLine.TestField(Show, ToAccScheduleLine.Show::No);
                Assert.AreNotEqual(FromAccScheduleLine.Show, ToAccScheduleLine.Show, 'The value of Show was not edited in the copy.');
                FirstLineIsChecked := true;
            end;
        until (ToAccScheduleLine.Next() = 0) and (FromAccScheduleLine.Next() = 0);
    end;

    local procedure AssertAccountScheduleLineValuesAreEqual(var ToAccScheduleLine: Record "Acc. Schedule Line"; var FromAccScheduleLine: Record "Acc. Schedule Line")
    begin
        ToAccScheduleLine.TestField("Line No.", FromAccScheduleLine."Line No.");
        ToAccScheduleLine.TestField("Row No.", FromAccScheduleLine."Row No.");
        ToAccScheduleLine.TestField(Description, FromAccScheduleLine.Description);
        ToAccScheduleLine.TestField(Totaling, FromAccScheduleLine.Totaling);
        ToAccScheduleLine.TestField("Totaling Type", FromAccScheduleLine."Totaling Type");
    end;

    local procedure VerifyColumnLayoutNameCopied(ColumnLayoutCopy: Code[10]; ColumnLayoutSource: Code[10])
    var
        FromColumnLayoutName: Record "Column Layout Name";
        ToColumnLayoutName: Record "Column Layout Name";
        FromColumnLayout: Record "Column Layout";
        ToColumnLayout: Record "Column Layout";
    begin
        FromColumnLayoutName.Get(ColumnLayoutSource);
        ToColumnLayoutName.Get(ColumnLayoutCopy);

        ToColumnLayoutName.TestField(Description, FromColumnLayoutName.Description);
        ToColumnLayoutName.TestField("Analysis View Name", FromColumnLayoutName."Analysis View Name");

        FromColumnLayout.SetRange("Column Layout Name", ColumnLayoutSource);
        FromColumnLayout.FindSet();
        repeat
            ToColumnLayout.Get(ColumnLayoutCopy, FromColumnLayout."Line No.");
            ToColumnLayout.TestField("Column No.", FromColumnLayout."Column No.");
            ToColumnLayout.TestField("Column Header", FromColumnLayout."Column Header");
            ToColumnLayout.TestField("Column Type", FromColumnLayout."Column Type");
        until FromColumnLayout.Next() = 0;
    end;

    local procedure GetFinancialReportAccountRange(FirstAccountNo: Code[20]; SecondAccountNo: Code[20]): Text[250]
    var
        GLAccount: Record "G/L Account";
        RangeStart: Code[20];
    begin
        GLAccount.SetFilter("No.", '%1|%2', FirstAccountNo, SecondAccountNo);
        GLAccount.FindFirst();
        RangeStart := GLAccount."No.";
        GLAccount.FindLast();
        exit(StrSubstNo('%1..%2', RangeStart, GLAccount."No."));
    end;

    local procedure GetFinancialReportCalculationCount(CodeLine: Text): Integer
    var
        CodeCoverage: Record "Code Coverage";
    begin
        exit(CodeCoverageMgt.GetNoOfHitsCoverageForObject(CodeCoverage."Object Type"::Codeunit, Codeunit::AccSchedManagement, CodeLine));
    end;

    local procedure GetFinancialReportPerformanceEntryNo(var AccScheduleLine: Record "Acc. Schedule Line"): BigInteger
    var
        GLEntry: Record "G/L Entry";
    begin
        GLEntry.SetRange("G/L Account No.", AccScheduleLine.Totaling);
        GLEntry.SetRange("Posting Date", WorkDate());
        AccScheduleLine.CopyFilter("Dimension 1 Filter", GLEntry."Global Dimension 1 Code");
        GLEntry.FindFirst();
        exit(GLEntry."Entry No.");
    end;

    procedure SetFinancialReportCalculationObservation(FinancialReportName: Code[10])
    begin
        ObservedFinancialReportName := FinancialReportName;
        FinancialReportVisibilityPhase := false;
        FinancialReportVisibilityCalculations := 0;
        FinancialReportDisplayCalculations := 0;
        FinancialReportDisplayErrorObserved := false;
        FinancialReportEntryFilterEnabled := false;
    end;

    procedure SetFinancialReportLedgerEntryFilter(FinancialReportName: Code[10]; EntryNo: BigInteger)
    begin
        ObservedFinancialReportName := FinancialReportName;
        ObservedFinancialReportEntryNo := EntryNo;
        FinancialReportEntryFilterEnabled := true;
        FinancialReportUnbindAfterFilter := false;
    end;

    procedure SetFinancialReportLedgerEntryFilterOnce(FinancialReportName: Code[10]; EntryNo: BigInteger)
    begin
        SetFinancialReportLedgerEntryFilter(FinancialReportName, EntryNo);
        FinancialReportUnbindAfterFilter := true;
    end;

    local procedure SetFinancialReportPerformanceComparisonDate(var ColumnLayout: Record "Column Layout"; Formula: Text)
    var
        ComparisonDateFormula: DateFormula;
    begin
        Evaluate(ComparisonDateFormula, Formula);
        ColumnLayout.Validate("Comparison Date Formula", ComparisonDateFormula);
        ColumnLayout.Modify(true);
    end;

    local procedure StartFinancialReportCalculationCoverage(CodeLine: Text): Integer
    var
        CodeCoverage: Record "Code Coverage";
    begin
        CodeCoverageMgt.StartApplicationCoverage();
        exit(CodeCoverageMgt.GetNoOfHitsCoverageForObject(CodeCoverage."Object Type"::Codeunit, Codeunit::AccSchedManagement, CodeLine));
    end;

    local procedure VerifyFinancialReportCalculationCount(CodeLine: Text; CalculationsBefore: Integer; ExpectedCount: Integer)
    var
        CodeCoverage: Record "Code Coverage";
    begin
        Assert.AreEqual(
            ExpectedCount,
            CodeCoverageMgt.GetNoOfHitsCoverageForObject(CodeCoverage."Object Type"::Codeunit, Codeunit::AccSchedManagement, CodeLine) - CalculationsBefore,
            FinancialReportCalculationCountErr);
    end;

    procedure VerifyFinancialReportCalculationPhases(ExpectedVisibility: Integer; ExpectedDisplay: Integer)
    begin
        Assert.AreEqual(ExpectedVisibility, FinancialReportVisibilityCalculations, FinancialReportVisibilityWorkErr);
        Assert.AreEqual(ExpectedDisplay, FinancialReportDisplayCalculations, FinancialReportDisplayWorkErr);
    end;

    local procedure VerifyFinancialReportCell(var AccSchedManagement: Codeunit AccSchedManagement; var AccScheduleLine: Record "Acc. Schedule Line"; var ColumnLayout: Record "Column Layout"; ExpectedAmount: Decimal; ExpectedDivisionError: Boolean; ExpectedPeriodError: Boolean)
    begin
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout, ExpectedAmount, ExpectedDivisionError, ExpectedPeriodError, false);
    end;

    local procedure VerifyFinancialReportCell(var AccSchedManagement: Codeunit AccSchedManagement; var AccScheduleLine: Record "Acc. Schedule Line"; var ColumnLayout: Record "Column Layout"; ExpectedAmount: Decimal; ExpectedDivisionError: Boolean; ExpectedPeriodError: Boolean; CalcAddCurr: Boolean)
    begin
        Assert.AreEqual(ExpectedAmount, AccSchedManagement.CalcCell(AccScheduleLine, ColumnLayout, CalcAddCurr), FinancialReportCellValueErr);
        Assert.AreEqual(ExpectedDivisionError, AccSchedManagement.GetDivisionError(), FinancialReportCellErrorErr);
        Assert.AreEqual(ExpectedPeriodError, AccSchedManagement.GetPeriodError(), FinancialReportCellErrorErr);
    end;

    procedure VerifyFinancialReportDeferredError()
    begin
        Assert.IsTrue(FinancialReportDisplayErrorObserved, FinancialReportCellErrorErr);
    end;

    local procedure VerifyFinancialReportLedgerParity(var AccSchedManagement: Codeunit AccSchedManagement; var LegacyAccSchedManagement: Codeunit AccSchedManagement; var FinancialReportObserver: Codeunit "ERM Account Schedule II"; var AccScheduleLine: Record "Acc. Schedule Line"; var ColumnLayout: Record "Column Layout"; ExpectedAmount: Decimal)
    begin
        VerifyFinancialReportCell(AccSchedManagement, AccScheduleLine, ColumnLayout, ExpectedAmount, false, false);
        FinancialReportObserver.SetFinancialReportLedgerEntryFilter(AccScheduleLine."Schedule Name", 0);
        BindSubscription(FinancialReportObserver);
        VerifyFinancialReportCell(LegacyAccSchedManagement, AccScheduleLine, ColumnLayout, ExpectedAmount, false, false);
        UnbindSubscription(FinancialReportObserver);
    end;

    local procedure VerifyFinancialReportLedgerWork(CodeLine: Text; ReadsBefore: Integer; ExpectedReads: Integer)
    begin
        Assert.AreEqual(ExpectedReads, GetFinancialReportCalculationCount(CodeLine) - ReadsBefore, FinancialReportLedgerWorkErr);
    end;

    local procedure VerifyFinancialReportOverviewLargeValues(var AccScheduleOverview: TestPage "Acc. Schedule Overview")
    var
        AccountIndex: Integer;
    begin
        Assert.IsTrue(AccScheduleOverview.First(), RowNotFoundErr);
        AccScheduleOverview.Description.AssertEquals('B');
        AccScheduleOverview.ColumnValues1.AssertEquals(200);
        AccScheduleOverview.ColumnValues2.AssertEquals(20);
        Assert.IsTrue(AccScheduleOverview.Next(), RowNotFoundErr);
        AccScheduleOverview.Description.AssertEquals('F');
        AccScheduleOverview.ColumnValues1.AssertEquals(300);
        AccScheduleOverview.ColumnValues2.AssertEquals(30);
        for AccountIndex := 3 to 64 do begin
            Assert.IsTrue(AccScheduleOverview.Next(), RowNotFoundErr);
            AccScheduleOverview.Description.AssertEquals(Format(AccountIndex));
            AccScheduleOverview.ColumnValues1.AssertEquals(AccountIndex * 100);
            AccScheduleOverview.ColumnValues2.AssertEquals(AccountIndex * 10);
        end;
        Assert.IsFalse(AccScheduleOverview.Next(), FinancialReportHiddenRowErr);
    end;

    local procedure VerifyFinancialReportOverviewValues(var AccScheduleOverview: TestPage "Acc. Schedule Overview")
    begin
        VerifyFinancialReportOverviewValues(AccScheduleOverview, 200, 20, 300, 30);
    end;

    local procedure VerifyFinancialReportOverviewValues(var AccScheduleOverview: TestPage "Acc. Schedule Overview"; FirstRowFirstColumn: Decimal; FirstRowSecondColumn: Decimal; SecondRowFirstColumn: Decimal; SecondRowSecondColumn: Decimal)
    begin
        Assert.IsTrue(AccScheduleOverview.First(), RowNotFoundErr);
        AccScheduleOverview.Description.AssertEquals('B');
        AccScheduleOverview.ColumnValues1.AssertEquals(FirstRowFirstColumn);
        AccScheduleOverview.ColumnValues2.AssertEquals(FirstRowSecondColumn);
        Assert.IsTrue(AccScheduleOverview.Next(), RowNotFoundErr);
        AccScheduleOverview.Description.AssertEquals('F');
        AccScheduleOverview.ColumnValues1.AssertEquals(SecondRowFirstColumn);
        AccScheduleOverview.ColumnValues2.AssertEquals(SecondRowSecondColumn);
        Assert.IsFalse(AccScheduleOverview.Next(), FinancialReportHiddenRowErr);
    end;

    local procedure CreateColumnLayoutWithName(ColumnHeader: Text[30]): Code[10]
    var
        ColumnLayoutName: Record "Column Layout Name";
        ColumnLayout: Record "Column Layout";
    begin
        LibraryERM.CreateColumnLayoutName(ColumnLayoutName);
        LibraryERM.CreateColumnLayout(ColumnLayout, ColumnLayoutName.Name);
        ColumnLayout.Validate("Column No.", LibraryUtility.GenerateGUID());
        ColumnLayout.Validate("Column Header", ColumnHeader);
        ColumnLayout.Modify(true);
        exit(ColumnLayoutName.Name);
    end;

    local procedure OpenAccountScheduleOverviewPage(Name: Code[10])
    var
        FinancialReports: TestPage "Financial Reports";
    begin
        FinancialReports.OpenEdit();
        FinancialReports.FILTER.SetFilter(Name, Name);
        FinancialReports.Overview.Invoke();
    end;

    local procedure CreateAndPostGLEntry(GLAccountNo: Code[20]; Amount: Decimal)
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        LibraryJournals.CreateGenJournalLineWithBatch(
            GenJournalLine, GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"G/L Account", GLAccountNo, Amount);
        GenJournalLine.Validate("Posting Date", WorkDate());
        GenJournalLine.Modify(true);

        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure CreateFinancialReportStatus(IsBlocked: Boolean) FinRepStatus: Record "Financial Report Status";
    begin
        FinRepStatus.Init();
        FinRepStatus.Validate(Code, LibraryUtility.GenerateRandomCode(FinRepStatus.FieldNo(Code), Database::"Financial Report Status"));
        FinRepStatus.Validate(Blocked, IsBlocked);
        FinRepStatus.Insert(true);
    end;

    local procedure VerifyTextValueAppearsOnce(TextValue: Text[20])
    var
        RowNo: Integer;
        ColumnNo: Integer;
        ValueFound: Boolean;
        CellValue: Text[250];
        OccurrenceCount: Integer;
    begin
        OccurrenceCount := 0;
        for RowNo := 1 to 200 do
            for ColumnNo := 1 to 20 do begin
                CellValue := LibraryReportValidation.GetValueAt(ValueFound, RowNo, ColumnNo);
                if ValueFound and (StrPos(CellValue, TextValue) > 0) then
                    OccurrenceCount += 1;
            end;
        Assert.AreEqual(1, OccurrenceCount, StrSubstNo(TextValueDuplicateErr, TextValue, OccurrenceCount));
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure RHAccountSchedule(var AccountSchedule: TestRequestPage "Account Schedule")
    begin
        AccountSchedule.SaveAsXml(LibraryReportDataset.GetParametersFileName(), LibraryReportDataset.GetFileName());
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure AccountScheduleHandler(var AccountSchedule: TestRequestPage "Account Schedule")
    var
        AccScheduleName: Variant;
    begin
        LibraryVariableStorage.Dequeue(AccScheduleName);
        AccountSchedule.AccSchedNam.SetValue(AccScheduleName);
        AccountSchedule.FinancialReport.SetValue(AccountSchedule.AccSchedNam);
        AccountSchedule.Dim1Filter.Lookup();
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure LookUpDimensionValueListHandler(var DimensionValueList: TestPage "Dimension Value List")
    var
        DimensionValue: Record "Dimension Value";
        DimensionFilter: Variant;
    begin
        LibraryVariableStorage.Dequeue(DimensionFilter);
        DimensionValue.SetRange("Dimension Code", DimensionFilter);
        DimensionValue.FindFirst();
        Assert.IsTrue(DimensionValueList.GotoRecord(DimensionValue), DimensionValueErr);
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure RPHAccountScheduleVerifyData(var AccountSchedule: TestRequestPage "Account Schedule")
    var
        AccSchedNam: Variant;
        ColumnLayoutNames: Variant;
    begin
        LibraryVariableStorage.Dequeue(AccSchedNam);
        LibraryVariableStorage.Dequeue(ColumnLayoutNames);
        AccountSchedule.AccSchedNam.AssertEquals(AccSchedNam);
        AccountSchedule.ColumnLayoutNames.AssertEquals(ColumnLayoutNames);
        AccountSchedule.StartDate.SetValue(WorkDate());
        AccountSchedule.EndDate.SetValue(WorkDate());
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure CopyAccountScheduleWithNewNameRequestPageHandler(var CopyAccountSchedule: TestRequestPage "Copy Account Schedule")
    var
        AccScheduleName: Record "Acc. Schedule Name";
        NewAccountScheduleName: Code[10];
    begin
        NewAccountScheduleName := CopyStr(LibraryVariableStorage.DequeueText(), 1, MaxStrLen(AccScheduleName.Name));

        CopyAccountSchedule.NewAccountScheduleName.SetValue(NewAccountScheduleName);
        CopyAccountSchedule.OK().Invoke();
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure CopyColumnLayoutWithNewNameRequestPageHandler(var CopyColumnLayout: TestRequestPage "Copy Column Layout")
    var
        ColumnLayoutName: Record "Column Layout Name";
        NewAccountScheduleName: Code[10];
    begin
        NewAccountScheduleName := CopyStr(LibraryVariableStorage.DequeueText(), 1, MaxStrLen(ColumnLayoutName.Name));

        CopyColumnLayout.NewColumnLayout.SetValue(NewAccountScheduleName);
        CopyColumnLayout.OK().Invoke();
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure CopyAccountScheduleMissingNewNameRequestPageHandler(var CopyAccountSchedule: TestRequestPage "Copy Account Schedule")
    begin
        CopyAccountSchedule.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure OpenOriginalAccountSchedulePageHandler(var AccountSchedule: TestPage "Account Schedule")
    var
        AccScheduleName: Record "Acc. Schedule Name";
    begin
        Assert.AreEqual(CopyStr(LibraryVariableStorage.DequeueText(), 1, MaxStrLen(AccScheduleName.Name)), AccountSchedule.Filter.GetFilter("Schedule Name"), StrSubstNo(WrongValueErr, AccScheduleName.FieldCaption(Name), AccScheduleName.TableCaption()));
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure MakeCopyAccountSchedulePageHandler(var AccountSchedule: TestPage "Account Schedule")
    var
        AccScheduleName: Record "Acc. Schedule Name";
    begin
        Assert.AreEqual(CopyStr(LibraryVariableStorage.DequeueText(), 1, MaxStrLen(AccScheduleName.Name)), AccountSchedule.Filter.GetFilter("Schedule Name"), StrSubstNo(WrongValueErr, AccScheduleName.FieldCaption(Name), AccScheduleName.TableCaption()));
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure ShowNothingAccountSchedulePageHandler(var AccountSchedule: TestPage "Account Schedule")
    var
        AccScheduleLine: Record "Acc. Schedule Line";
        AccScheduleName: Record "Acc. Schedule Name";
    begin
        Assert.AreEqual(CopyStr(LibraryVariableStorage.DequeueText(), 1, MaxStrLen(AccScheduleName.Name)), AccountSchedule.Filter.GetFilter("Schedule Name"), StrSubstNo(WrongValueErr, AccScheduleName.FieldCaption(Name), AccScheduleName.TableCaption()));
        AccountSchedule.Show.SetValue(AccScheduleLine.Show::No);
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure AccScheduleOverviewPageHandler(var AccScheduleOverview: TestPage "Acc. Schedule Overview")
    var
        RowNo: Variant;
        CurrentColumnName: Variant;
    begin
        LibraryVariableStorage.Dequeue(CurrentColumnName);
        LibraryVariableStorage.Dequeue(RowNo);
        AccScheduleOverview.CurrentColumnName.SetValue(CurrentColumnName);
        AccScheduleOverview.UseAmtsInAddCurr.SetValue(true);
        AccScheduleOverview."Row No.".AssertEquals(RowNo);
        AccScheduleOverview.ColumnValues1.AssertEquals(LibraryVariableStorage.DequeueDecimal());
        AccScheduleOverview.UseAmtsInAddCurr.SetValue(false);
        AccScheduleOverview.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure AccScheduleOverviewWithDisabledLinePageHandler(var AccScheduleOverview: TestPage "Acc. Schedule Overview")
    var
        UnexpectedLineDescription: Variant;
    begin
        while LibraryVariableStorage.Length() > 0 do begin
            LibraryVariableStorage.Dequeue(UnexpectedLineDescription);
            AccScheduleOverview.First();
            repeat
                Assert.AreNotEqual(UnexpectedLineDescription, AccScheduleOverview.Description.Value, StrSubstNo(InvalidRowErr, AccScheduleOverview.Description.Value, AccScheduleOverview.ColumnValues1.Value));
            until not AccScheduleOverview.Next();
        end;
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure AccScheduleOverviewWithShowAllEnabledPageHandler(var AccScheduleOverview: TestPage "Acc. Schedule Overview")
    var
        AccScheduleLine: Record "Acc. Schedule Line";
    begin
        AccScheduleOverview.ShowLinesWithShowNo.SetValue(true);
        AccScheduleOverview.First();
        AccScheduleLine.SetRange("Schedule Name", AccScheduleOverview.CurrentSchedName.Value);
        AccScheduleLine.FindSet();
        repeat
            Assert.IsTrue(AccScheduleOverview.GoToRecord(AccScheduleLine), RowNotFoundErr);
        until AccScheduleLine.Next() = 0;
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure AccountScheduleSetSkipEmptyLinesRequestHandler(var AccountSchedule: TestRequestPage "Account Schedule")
    begin
        AccountSchedule.AccSchedNam.SetValue(LibraryVariableStorage.DequeueText());
        AccountSchedule.FinancialReport.SetValue(AccountSchedule.AccSchedNam);
        AccountSchedule.ColumnLayoutNames.SetValue(LibraryVariableStorage.DequeueText());
        AccountSchedule.StartDate.SetValue(WorkDate());
        AccountSchedule.EndDate.SetValue(WorkDate());
        AccountSchedule.SkipEmptyLines.SetValue(true);
        LibraryVariableStorage.AssertEmpty();
        AccountSchedule.OK().Invoke();
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure AccountScheduleSkipEmptyLinesShowEmptyAmountTypeRequestHandler(var AccountSchedule: TestRequestPage "Account Schedule")
    begin
        AccountSchedule.AccSchedNam.SetValue(LibraryVariableStorage.DequeueText());
        AccountSchedule.FinancialReport.SetValue(AccountSchedule.AccSchedNam);
        AccountSchedule.ColumnLayoutNames.SetValue(LibraryVariableStorage.DequeueText());
        AccountSchedule.ShowEmptyAmountTypeCtrl.SetValue(LibraryVariableStorage.DequeueInteger());
        AccountSchedule.StartDate.SetValue(WorkDate());
        AccountSchedule.EndDate.SetValue(WorkDate());
        AccountSchedule.SkipEmptyLines.SetValue(true);
        LibraryVariableStorage.AssertEmpty();
        AccountSchedule.OK().Invoke();
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure AccountScheduleSetPrintCurrSymbolRequestHandler(var AccountSchedule: TestRequestPage "Account Schedule")
    begin
        AccountSchedule.AccSchedNam.SetValue(LibraryVariableStorage.DequeueText());
        AccountSchedule.FinancialReport.SetValue(AccountSchedule.AccSchedNam);
        AccountSchedule.ColumnLayoutNames.SetValue(LibraryVariableStorage.DequeueText());
        AccountSchedule.UseAmtsInAddCurr.SetValue(LibraryVariableStorage.DequeueBoolean());
        AccountSchedule.StartDate.SetValue(WorkDate());
        AccountSchedule.EndDate.SetValue(WorkDate());
        AccountSchedule.ShowCurrencySymbolCtrl.SetValue(true);
        LibraryVariableStorage.AssertEmpty();
        AccountSchedule.OK().Invoke();
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure AccountScheduleSetPrintZeroAmountRequestHandler(var AccountSchedule: TestRequestPage "Account Schedule")
    begin
        AccountSchedule.AccSchedNam.SetValue(LibraryVariableStorage.DequeueText());
        AccountSchedule.FinancialReport.SetValue(AccountSchedule.AccSchedNam);
        AccountSchedule.ColumnLayoutNames.SetValue(LibraryVariableStorage.DequeueText());
        AccountSchedule.ShowEmptyAmountTypeCtrl.SetValue(LibraryVariableStorage.DequeueInteger());
        AccountSchedule.StartDate.SetValue(WorkDate());
        AccountSchedule.EndDate.SetValue(WorkDate());
        AccountSchedule.ShowCurrencySymbolCtrl.SetValue(true);
        LibraryVariableStorage.AssertEmpty();
        AccountSchedule.OK().Invoke();
    end;

    [ConfirmHandler]
    [Scope('OnPrem')]
    procedure EditSystemAccountScheduleConfirmHandlerNo(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.ExpectedMessage(SystemGeneratedAccSchedQst, Question);
        Reply := false;
    end;

    [ConfirmHandler]
    [Scope('OnPrem')]
    procedure MakeCopyOfSystemAccountScheduleConfirmHandlerYes(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.ExpectedMessage(SystemGeneratedAccSchedQst, Question);
        Reply := true;
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure AccScheduleLineRowFormulaMessageHandler(Message: Text[1024])
    begin
        Assert.ExpectedMessage(LibraryVariableStorage.DequeueText(), Message);
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure CopyAccountScheduleSuccessMessageHandler(Message: Text[1024])
    begin
        Assert.ExpectedMessage(CopySuccessMsg, Message);
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure CopyColumnLayoutSuccessMessageHandler(Message: Text[1024])
    begin
        Assert.ExpectedMessage(CopyColumnLayoutSuccessMsg, Message);
    end;

    [ConfirmHandler]
    procedure RenameDefinitionConfirmHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [ModalPageHandler]
    procedure NameValueLookupModalPageHandler(var NameValueLookup: TestPage "Name/Value Lookup")
    begin
        Assert.IsTrue(NameValueLookup.First(), StrSubstNo(SheetNotListedErr, 1));
        NameValueLookup.Name.AssertEquals(LibraryVariableStorage.DequeueText());
        Assert.IsTrue(NameValueLookup.Next(), StrSubstNo(SheetNotListedErr, 2));
        NameValueLookup.Name.AssertEquals(LibraryVariableStorage.DequeueText());
        NameValueLookup.OK().Invoke();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::AccSchedManagement, 'OnAfterSetGLAccGLEntryFilters', '', false, false)]
    local procedure FilterFinancialReportLedgerEntries(var GLAccount: Record "G/L Account"; var GLEntry: Record "G/L Entry"; var AccSchedLine: Record "Acc. Schedule Line"; var ColumnLayout: Record "Column Layout"; UseBusUnitFilter: Boolean; UseDimFilter: Boolean)
    var
        OriginalFilterGroup: Integer;
    begin
        if not FinancialReportEntryFilterEnabled then
            exit;
        if AccSchedLine."Schedule Name" <> ObservedFinancialReportName then
            exit;
        OriginalFilterGroup := GLEntry.FilterGroup();
        GLEntry.FilterGroup(17);
        if ObservedFinancialReportEntryNo = 0 then
            GLEntry.SetFilter("Entry No.", '<>0')
        else
            GLEntry.SetRange("Entry No.", ObservedFinancialReportEntryNo);
        GLEntry.FilterGroup(OriginalFilterGroup);
        if FinancialReportUnbindAfterFilter then begin
            FinancialReportUnbindAfterFilter := false;
            UnbindSubscription(this);
        end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::AccSchedManagement, 'OnBeforeCalcCell', '', false, false)]
    local procedure ObserveFinancialReportCalculationPhase(var AccSchedLine: Record "Acc. Schedule Line"; var ColumnLayout: Record "Column Layout"; CalcAddCurr: Boolean; var Result: Decimal; var IsHandled: Boolean; var Recalculate: Boolean)
    begin
        if AccSchedLine."Schedule Name" = ObservedFinancialReportName then
            FinancialReportVisibilityPhase := not AccSchedLine.MarkedOnly();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::AccSchedManagement, 'OnBeforeCalcGLAcc', '', false, false)]
    local procedure ObserveFinancialReportLeafCalculation(var GLAcc: Record "G/L Account"; var AccSchedLine: Record "Acc. Schedule Line"; var ColumnLayout: Record "Column Layout"; CalcAddCurr: Boolean; var ColValue: Decimal; var IsHandled: Boolean)
    begin
        if AccSchedLine."Schedule Name" <> ObservedFinancialReportName then
            exit;

        if FinancialReportVisibilityPhase then
            FinancialReportVisibilityCalculations += 1
        else
            FinancialReportDisplayCalculations += 1;
    end;

    [EventSubscriber(ObjectType::Page, Page::"Acc. Schedule Overview", 'OnGetStyleOnBeforeAssignColumnStyle', '', false, false)]
    local procedure ObserveFinancialReportDeferredCellError(AccScheduleLine: Record "Acc. Schedule Line"; ColumnNo: Integer; RowLineNo: Integer; ColumnLineNo: Integer; var ColumnStyle: Text; ColumnValues: array[15] of Decimal)
    begin
        if (AccScheduleLine."Schedule Name" = ObservedFinancialReportName) and
           (not FinancialReportVisibilityPhase) and (ColumnNo = 2) and (ColumnStyle = 'Unfavorable')
        then
            FinancialReportDisplayErrorObserved := true;
    end;

    [EventSubscriber(ObjectType::Report, Report::"Export Acc. Sched. to Excel", 'OnIntegerOnAfterGetRecordOnAfterAccSchedLineSetFilter', '', false, false)]
    local procedure RunModalPageOnAfterAccSchedLineSetFilter(var AccScheduleLine: Record "Acc. Schedule Line")
    var
        FinancialReportAuditLog: Record "Financial Report Audit Log";
        TempNameValueBuffer: Record "Name/Value Buffer" temporary;
        FinancialReportName: Code[10];
    begin
        FinancialReportName := AccScheduleLine.GetRangeMin("Schedule Name");

        InsertNameValueBufferLine(TempNameValueBuffer, 1);
        InsertNameValueBufferLine(TempNameValueBuffer, 2);
        TempNameValueBuffer.FindFirst();
        Page.RunModal(Page::"Name/Value Lookup", TempNameValueBuffer);

        FinancialReportAuditLog.SetRange("Report Name", FinancialReportName);
        FinancialReportAuditLog.SetRange(User, UserId);
        FinancialReportAuditLog.SetRange(Format, FinancialReportAuditLog.Format::Excel);
        Assert.AreEqual(0, FinancialReportAuditLog.Count(), StrSubstNo(AuditLogWrittenTooEarlyErr, FinancialReportName));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure FinRepLastRunByCurrentUserUsesUserSecurityIdFilter()
    var
        AccScheduleName: Record "Acc. Schedule Name";
        FinancialReport: Record "Financial Report";
        FinancialReportAuditLog: Record "Financial Report Audit Log";
        FinancialReports: TestPage "Financial Reports";
        AccScheduleOverview: TestPage "Acc. Schedule Overview";
    begin
        // [SCENARIO 649981] The "Your Last Run" flow field is calculated for the user in the "User Security ID Filter" flow filter
        Initialize();

        // [GIVEN] A financial report that the current user has viewed
        LibraryERM.CreateAccScheduleName(AccScheduleName);
        FinancialReports.OpenEdit();
        FinancialReports.Filter.SetFilter(Name, AccScheduleName.Name);
        AccScheduleOverview.Trap();
        FinancialReports.Overview.Invoke();
        AccScheduleOverview.Close();
        FinancialReports.Close();

        FinancialReportAuditLog.SetRange("Report Name", AccScheduleName.Name);
        FinancialReportAuditLog.SetRange(SystemCreatedBy, UserSecurityId());
        FinancialReportAuditLog.FindLast();

        // [WHEN] The flow field is calculated with the current user in the flow filter
        FinancialReport.Get(AccScheduleName.Name);
        FinancialReport.SetRange("User Security ID Filter", UserSecurityId());
        FinancialReport.CalcFields("Last Run by Current User");

        // [THEN] It returns the date-time of the audit log entry written for the current user
        Assert.AreEqual(
          FinancialReportAuditLog.SystemCreatedAt, FinancialReport."Last Run by Current User", LastRunByCurrentUserErr);

        // [WHEN] The flow field is calculated for another user
        FinancialReport.SetRange("User Security ID Filter", CreateGuid());
        FinancialReport.CalcFields("Last Run by Current User");

        // [THEN] It is blank, because that user has not run the report
        Assert.AreEqual(0DT, FinancialReport."Last Run by Current User", LastRunByCurrentUserErr);

        // [THEN] The Financial Reports page opens and shows the value for the current user
        FinancialReports.OpenView();
        FinancialReports.Filter.SetFilter(Name, AccScheduleName.Name);
        Assert.AreNotEqual('', FinancialReports."Last Run by User".Value(), LastRunByCurrentUserErr);
        FinancialReports.Close();
    end;

    local procedure InsertNameValueBufferLine(var TempNameValueBuffer: Record "Name/Value Buffer" temporary; LineNo: Integer)
    begin
        TempNameValueBuffer.Init();
        TempNameValueBuffer.ID := LineNo;
        TempNameValueBuffer.Name := GetSheetName(LineNo);
        TempNameValueBuffer.Value := TempNameValueBuffer.Name;
        TempNameValueBuffer.Insert();
    end;

    local procedure GetSheetName(LineNo: Integer): Text[250]
    begin
        exit(CopyStr(StrSubstNo(SheetNameTok, LineNo), 1, 250));
    end;
}