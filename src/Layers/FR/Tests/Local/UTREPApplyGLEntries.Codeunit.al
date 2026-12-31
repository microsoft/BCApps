codeunit 144006 "UT REP Apply GL Entries"
{
    // Test for feature APPLGLENTR - Apply GL Entries.

    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
    end;

    var
        LibraryReportDataset: Codeunit "Library - Report Dataset";
        LibraryReportValidation: Codeunit "Library - Report Validation";
        LibraryUTUtility: Codeunit "Library UT Utility";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibraryRandom: Codeunit "Library - Random";
        Assert: Codeunit Assert;
        CapitalLetterTxt: Label 'AAA';
        SmallLetterTxt: Label 'aaa';
        ReqParametersTxt: Label '<?xml version="1.0" standalone="yes"?><ReportParameters name="G/L Account Statement" id="10842"><Options><Field name="EvaluationDate">%1</Field><Field name="ApplicationStatus">%2</Field><Field name="ReviewStatus">0</Field></Options><DataItems><DataItem name="G/L Account">VERSION(1) SORTING(Field1) WHERE(Field1=1(%3))</DataItem></DataItems></ReportParameters>', Locked = true;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure GLAccountStatementIgnoresLegacyApplicationStatus()
    var
        GLAccount: Record "G/L Account";
        AppliedGLEntry: Record "G/L Entry";
        NotAppliedGLEntry: Record "G/L Entry";
        ApplicationStatus: Option All,Applied,"Not Applied";
    begin
        // [SCENARIO 664233] Report "G/L Account Statement" ignores a legacy saved Application Status value.
        Initialize();

        // [GIVEN] Fully applied G/L Entry "E1" and not applied G/L Entry "E2".
        GLAccount.Get(CreateGLAccount());
        CreateGLEntry(AppliedGLEntry, GLAccount."No.", CapitalLetterTxt, WorkDate());
        CreateGLEntry(NotAppliedGLEntry, GLAccount."No.", '', WorkDate());

        // [WHEN] Run report "G/L Account Statement" with legacy Application Status = Applied.
        RunGLAccountStatementWithApplicationStatus(GLAccount, ApplicationStatus::Applied);

        // [THEN] Both "E1" and "E2" are printed.
        LibraryReportDataset.AssertElementWithValueExists('EntryNo_GLEntry', AppliedGLEntry."Entry No.");
        LibraryReportDataset.AssertElementWithValueExists('EntryNo_GLEntry', NotAppliedGLEntry."Entry No.");

        // [WHEN] Run report "G/L Account Statement" with legacy Application Status = Not Applied.
        RunGLAccountStatementWithApplicationStatus(GLAccount, ApplicationStatus::"Not Applied");

        // [THEN] Both "E1" and "E2" are printed.
        LibraryReportDataset.AssertElementWithValueExists('EntryNo_GLEntry', AppliedGLEntry."Entry No.");
        LibraryReportDataset.AssertElementWithValueExists('EntryNo_GLEntry', NotAppliedGLEntry."Entry No.");
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('GLAccountStatementToExcelRequestPageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure GLAccountStatementSaveToExcel()
    var
        GLEntry: Record "G/L Entry";
    begin
        // [SCENARIO 332702] Run report "G/L Account Statement" with saving results to Excel file.
        Initialize();
        LibraryReportValidation.SetFileName(LibraryUtility.GenerateGUID());

        // [GIVEN] G/L Entry.
        CreateGLEntry(GLEntry, CreateGLAccount(), SmallLetterTxt, WorkDate());

        // [WHEN] Run report "Withdraw recapitulation", save report output to Excel file.
        GLEntry.SetRecFilter();
        REPORT.Run(REPORT::"G/L Account Statement", true, false, GLEntry);

        // [THEN] Report output is saved to Excel file.
        LibraryReportValidation.OpenExcelFile();
        LibraryReportValidation.VerifyCellValue(1, 9, '1'); // page number
        Assert.AreNotEqual(0, LibraryReportValidation.FindColumnNoFromColumnCaption('G/L balance justification'), '');
    end;

    local procedure Initialize()
    begin
        LibraryVariableStorage.Clear();
    end;

    local procedure CreateGLAccount(): Code[20]
    var
        GLAccount: Record "G/L Account";
    begin
        GLAccount."No." := LibraryUTUtility.GetNewCode();
        GLAccount.Insert();
        exit(GLAccount."No.");
    end;

    local procedure CreateGLEntry(var GLEntry: Record "G/L Entry"; GLAccountNo: Code[20]; Letter: Text[3]; PostingDate: Date)
    var
        GLEntry2: Record "G/L Entry";
    begin
        GLEntry2.FindLast();
        GLEntry."Entry No." := GLEntry2."Entry No." + 1;
        GLEntry."G/L Account No." := GLAccountNo;
        GLEntry."Debit Amount" := LibraryRandom.RandDec(10, 2);
        GLEntry."Posting Date" := PostingDate;
        GLEntry.Letter := Letter;
        GLEntry."Letter Date" := GLEntry."Posting Date";
        GLEntry.Insert();
    end;

    local procedure RunGLAccountStatementWithApplicationStatus(var GLAccount: Record "G/L Account"; ApplicationStatus: Integer)
    begin
        // Evaluation date after Letter Date, so the removed lettering logic would have skipped an entry for either status.
        GLAccount.SetRecFilter();
        LibraryReportDataset.RunReportAndLoad(
          Report::"G/L Account Statement", GLAccount,
          StrSubstNo(ReqParametersTxt, Format(WorkDate() + 1, 0, 9), ApplicationStatus, GLAccount."No."));
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure GLAccountStatementToExcelRequestPageHandler(var GLAccountStatement: TestRequestPage "G/L Account Statement")
    begin
        GLAccountStatement.SaveAsExcel(LibraryReportValidation.GetFileName());
    end;
}

