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

    [Test]
    [HandlerFunctions('GLAccountStatementRequestPageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure GLAccountStatementIncludesEntriesRegardlessOfLetter()
    var
        GLEntry: Record "G/L Entry";
        GLEntry2: Record "G/L Entry";
    begin
        // [SCENARIO 664233] Report "G/L Account Statement" no longer filters G/L entries by application (lettering) status.
        Initialize();

        // [GIVEN] G/L Entry "E1" with an applied (capital) letter and G/L Entry "E2" with a partially applied (small) letter.
        CreateGLEntry(GLEntry, CreateGLAccount(), CapitalLetterTxt, WorkDate());
        CreateGLEntry(GLEntry2, GLEntry."G/L Account No.", SmallLetterTxt, WorkDate());

        // [WHEN] Run report "G/L Account Statement" for the G/L account.
        LibraryVariableStorage.Enqueue(GLEntry."G/L Account No.");
        LibraryVariableStorage.Enqueue(WorkDate());
        REPORT.Run(REPORT::"G/L Account Statement");

        // [THEN] Both "E1" and "E2" are printed.
        LibraryReportDataset.LoadDataSetFile();
        LibraryReportDataset.AssertElementWithValueExists('EntryNo_GLEntry', GLEntry."Entry No.");
        LibraryReportDataset.AssertElementWithValueExists('EntryNo_GLEntry', GLEntry2."Entry No.");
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

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure GLAccountStatementRequestPageHandler(var GLAccountStatement: TestRequestPage "G/L Account Statement")
    var
        EvaluationDate: Variant;
        No: Variant;
    begin
        LibraryVariableStorage.Dequeue(No);
        LibraryVariableStorage.Dequeue(EvaluationDate);
        GLAccountStatement."G/L Account".SetFilter("No.", No);
        GLAccountStatement.EvaluationDate.SetValue(EvaluationDate);
        GLAccountStatement.SaveAsXml(LibraryReportDataset.GetParametersFileName(), LibraryReportDataset.GetFileName());
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure GLAccountStatementToExcelRequestPageHandler(var GLAccountStatement: TestRequestPage "G/L Account Statement")
    begin
        GLAccountStatement.SaveAsExcel(LibraryReportValidation.GetFileName());
    end;
}

