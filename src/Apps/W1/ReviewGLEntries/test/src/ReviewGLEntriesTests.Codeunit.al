codeunit 139759 "Review G/L Entries Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin

    end;

    var
        Assert: Codeunit Assert;
        LibraryERM: Codeunit "Library - ERM";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryRandom: Codeunit "Library - Random";
        ReviewGLEntry: Codeunit "Review G/L Entry";
        IsInitialized: Boolean;
        EntryNotReviewedErr: Label 'G/L Entry %1 should be reviewed', Comment = '%1 = Entry No.';

    [Test]
    procedure ZeroEntries()
    var
        GLEntry: record "G/L Entry";
    begin
        // We expect it to fail because G/L Entry is uninitalized and empty.
        GLEntry.SetRange("Entry No.", -1);
        asserterror
        ReviewGLEntry.ReviewEntries(GLEntry);
        Assert.ExpectedError('No entries were selected');
    end;

    [Test]
    procedure ReviewEntriesWithNoReviewPolicy()
    var
        GLAccount: record "G/L Account";
        GLEntry: record "G/L Entry";
    begin
        CreateGeneralLedgerEntriesForGLAccount(GLAccount, "Review Policy Type"::None, false, false);
        GLEntry.SetRange("G/L Account No.", GLAccount."No.");
        asserterror
        ReviewGLEntry.ReviewEntries(GLEntry);
        Assert.ExpectedError(StrSubstNo('G/L Entries for G/L Account %1 %2 were not marked as reviewed since the G/L Account has Review Policy None', GLAccount."No.", GLAccount.Name));
    end;

    [Test]
    procedure ReviewEntriesWithAllowReview()
    var
        GLAccount: record "G/L Account";
        GLEntry: record "G/L Entry";
    begin
        CreateGeneralLedgerEntriesForGLAccount(GLAccount, "Review Policy Type"::"Allow Review", false, false);
        GLEntry.SetRange("G/L Account No.", GLAccount."No.");
        ReviewGLEntry.ReviewEntries(GLEntry);
    end;

    [Test]
    procedure ReviewEntriesWithAllowReviewAndNonEmptyAmountToReview()
    var
        GLAccount: record "G/L Account";
        GLEntry: record "G/L Entry";
    begin
        CreateGeneralLedgerEntriesForGLAccount(GLAccount, "Review Policy Type"::"Allow Review", false, true);
        GLEntry.SetRange("G/L Account No.", GLAccount."No.");
        ReviewGLEntry.ReviewEntries(GLEntry);
    end;

    [Test]
    procedure ReviewEntriesWithAllowReviewAndMatchBalance()
    var
        GLAccount: record "G/L Account";
        GLEntry: record "G/L Entry";
    begin
        CreateGeneralLedgerEntriesForGLAccount(GLAccount, "Review Policy Type"::"Allow Review and Match Balance", false, false);
        GLEntry.SetRange("G/L Account No.", GLAccount."No.");
        ReviewGLEntry.ReviewEntries(GLEntry);
        VerifyReviewedEntriesLog(GLEntry);
    end;

    local procedure VerifyReviewedEntriesLog(var GLEntry: record "G/L Entry")
    var
        GLEntryReviewLog: record "G/L Entry Review Log";
    begin
        Assert.IsTrue(GLEntry.FindSet(), '');
        repeat
            GLEntryReviewLog.SetRange("G/L Entry No.", GLEntry."Entry No.");
            GLEntryReviewLog.FindFirst();
            if GLEntry."Amount to Review" = 0 then
                Assert.AreEqual(GLEntry.Amount, GLEntryReviewLog."Reviewed Amount", 'Reviewed Amount does not match for G/L Entry')
            else
                Assert.AreEqual(GLEntry."Amount to Review", GLEntryReviewLog."Reviewed Amount", 'Reviewed Amount does not match for G/L Entry');
        until GLEntry.Next() = 0;
    end;

    [Test]
    procedure ReviewEntriesWithAllowReviewAndMatchBalanceWhereBalanceNotMatch()
    var
        GLAccount: record "G/L Account";
        GLEntry: record "G/L Entry";
    begin
        CreateGeneralLedgerEntriesForGLAccount(GLAccount, "Review Policy Type"::"Allow Review and Match Balance", true, false);
        GLEntry.SetRange("G/L Account No.", GLAccount."No.");
        asserterror
        ReviewGLEntry.ReviewEntries(GLEntry);
        Assert.ExpectedError(StrSubstNo('Selected G/L Entries for G/L Account %1 %2 were not marked as reviewed because credit and debit do not match and the review policy on the account enforces that', GLAccount."No.", GLAccount.Name));
    end;

    [Test]
    procedure ReviewEntriesWithAllowReviewAndMatchBalanceAndAmount()
    var
        GLAccount: record "G/L Account";
        GLEntry: record "G/L Entry";
    begin
        CreateGeneralLedgerEntriesForGLAccount(GLAccount, "Review Policy Type"::"Allow Review and Match Balance", false, false);
        GLEntry.SetRange("G/L Account No.", GLAccount."No.");
        InsertAmountToReview(GLAccount."No.", false);
        ReviewGLEntry.ReviewEntries(GLEntry);
    end;

    [Test]
    procedure ReviewEntriesWithAllowReviewAndMatchBalanceAndAmountNonEmptyAmountToReview()
    var
        GLAccount: record "G/L Account";
        GLEntry: record "G/L Entry";
    begin
        CreateGeneralLedgerEntriesForGLAccount(GLAccount, "Review Policy Type"::"Allow Review and Match Balance", false, true);
        GLEntry.SetRange("G/L Account No.", GLAccount."No.");
        ReviewGLEntry.ReviewEntries(GLEntry);
    end;

    [Test]
    procedure ReviewEntriesWithAllowReviewAndMatchBalanceAndAmountNotMatch()
    var
        GLAccount: record "G/L Account";
        GLEntry: record "G/L Entry";
    begin
        CreateGeneralLedgerEntriesForGLAccount(GLAccount, "Review Policy Type"::"Allow Review and Match Balance", false, false);
        GLEntry.SetRange("G/L Account No.", GLAccount."No.");
        InsertAmountToReview(GLAccount."No.", true);
        asserterror ReviewGLEntry.ReviewEntries(GLEntry);

        Assert.ExpectedError(StrSubstNo('Selected G/L Entries for G/L Account %1 %2 were not marked as reviewed because credit and debit do not match and the review policy on the account enforces that', GLAccount."No.", GLAccount.Name));
    end;

    [Test]
    procedure ReviewEntriesWithAllowReviewAndMatchBalanceAndAmountErrorOnInput()
    var
        GLAccount: record "G/L Account";
        GLEntry: record "G/L Entry";
        ReviewGLEntries: TestPage "Review G/L Entries";
    begin
        CreateGeneralLedgerEntriesForGLAccount(GLAccount, "Review Policy Type"::"Allow Review and Match Balance", false, false);
        GLEntry.SetRange("G/L Account No.", GLAccount."No.");
        GLEntry.FindFirst();
        ReviewGLEntries.OpenEdit();
        ReviewGLEntries.GoToRecord(GLEntry);
        if GLEntry."Credit Amount" <> 0 then
            asserterror ReviewGLEntries."Amount to Review".SetValue(GLEntry."Credit Amount" * 0.1)
        else
            asserterror ReviewGLEntries."Amount to Review".SetValue(GLEntry."Debit Amount" * -0.1);

        Assert.ExpectedError('Amount to Review must not be larger than Remaining Amount');
    end;

    [Test]
    procedure ReviewMarkedEntriesProcessesAllEntries()
    var
        GLAccount: Record "G/L Account";
        GLEntry: Record "G/L Entry";
        GLEntryReviewLog: Record "G/L Entry Review Log";
        EntryCount: Integer;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] Reviewing entries via marked recordset processes all entries
        Initialize();

        // [GIVEN] G/L Account "A" with Allow Review policy and G/L Entries
        CreateGeneralLedgerEntriesForGLAccount(GLAccount, "Review Policy Type"::"Allow Review", false, false);

        // [GIVEN] Entries selected via marks simulating Ctrl+A page selection
        GLEntry.SetRange("G/L Account No.", GLAccount."No.");
        GLEntry.FindSet();
        repeat
            GLEntry.Mark(true);
        until GLEntry.Next() = 0;
        EntryCount := GLEntry.Count();
        GLEntry.MarkedOnly(true);

        // [WHEN] Review entries using marked recordset
        ReviewGLEntry.ReviewEntries(GLEntry);

        // [THEN] Review log contains one entry per G/L Entry
        GLEntryReviewLog.SetRange("G/L Account No.", GLAccount."No.");
        Assert.AreEqual(EntryCount, GLEntryReviewLog.Count(), 'Review log count must equal entry count');

        // [THEN] Every entry has Reviewed = true
        VerifyAllEntriesReviewed(GLAccount."No.", EntryCount);
    end;

    [Test]
    procedure UnreviewMarkedEntriesProcessesAllEntries()
    var
        GLAccount: Record "G/L Account";
        GLEntry: Record "G/L Entry";
        GLEntryReviewLog: Record "G/L Entry Review Log";
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] Unreviewing entries via marked recordset processes all entries
        Initialize();

        // [GIVEN] G/L Account "A" with reviewed G/L Entries
        CreateGeneralLedgerEntriesForGLAccount(GLAccount, "Review Policy Type"::"Allow Review", false, false);
        GLEntry.SetRange("G/L Account No.", GLAccount."No.");
        ReviewGLEntry.ReviewEntries(GLEntry);

        // [GIVEN] Entries selected via marks simulating Ctrl+A page selection
        GLEntry.FindSet();
        repeat
            GLEntry.Mark(true);
        until GLEntry.Next() = 0;
        GLEntry.MarkedOnly(true);

        // [WHEN] Unreview entries using marked recordset
        ReviewGLEntry.UnreviewEntries(GLEntry);

        // [THEN] All review log entries are removed
        GLEntryReviewLog.SetRange("G/L Account No.", GLAccount."No.");
        Assert.AreEqual(0, GLEntryReviewLog.Count(), 'All review log entries should be removed');
    end;

    [Test]
    procedure SkipGLEntryByReviewStatusReviewed()
    var
        GLAccount: Record "G/L Account";
        ReviewedGLEntry: Record "G/L Entry";
        NotReviewedGLEntry: Record "G/L Entry";
        ReviewStatus: Option All,Reviewed,"Not Reviewed";
    begin
        // [SCENARIO 664233] Review Status filter "Reviewed" skips only G/L entries that are not reviewed.
        Initialize();

        // [GIVEN] Reviewed G/L Entry "E1" and not reviewed G/L Entry "E2".
        CreateReviewedAndNotReviewedGLEntries(GLAccount, ReviewedGLEntry, NotReviewedGLEntry);

        // [WHEN] OnSkipGLEntryByReviewStatus is raised with Review Status = Reviewed.
        // [THEN] "E1" is not skipped and "E2" is skipped.
        Assert.IsFalse(RaiseSkipGLEntryByReviewStatus(ReviewedGLEntry, ReviewStatus::Reviewed, 0D), 'Reviewed entry must not be skipped.');
        Assert.IsTrue(RaiseSkipGLEntryByReviewStatus(NotReviewedGLEntry, ReviewStatus::Reviewed, 0D), 'Not reviewed entry must be skipped.');
        Assert.IsFalse(RaiseSkipGLEntryByReviewStatus(ReviewedGLEntry, ReviewStatus::Reviewed, Today()), 'Reviewed entry must not be skipped.');
        Assert.IsTrue(RaiseSkipGLEntryByReviewStatus(NotReviewedGLEntry, ReviewStatus::Reviewed, Today()), 'Not reviewed entry must be skipped.');
    end;

    [Test]
    procedure SkipGLEntryByReviewStatusNotReviewed()
    var
        GLAccount: Record "G/L Account";
        ReviewedGLEntry: Record "G/L Entry";
        NotReviewedGLEntry: Record "G/L Entry";
        ReviewStatus: Option All,Reviewed,"Not Reviewed";
    begin
        // [SCENARIO 664233] Review Status filter "Not Reviewed" skips only G/L entries that are reviewed.
        Initialize();

        // [GIVEN] Reviewed G/L Entry "E1" and not reviewed G/L Entry "E2".
        CreateReviewedAndNotReviewedGLEntries(GLAccount, ReviewedGLEntry, NotReviewedGLEntry);

        // [WHEN] OnSkipGLEntryByReviewStatus is raised with Review Status = Not Reviewed.
        // [THEN] "E1" is skipped and "E2" is not skipped.
        Assert.IsTrue(RaiseSkipGLEntryByReviewStatus(ReviewedGLEntry, ReviewStatus::"Not Reviewed", 0D), 'Reviewed entry must be skipped.');
        Assert.IsFalse(RaiseSkipGLEntryByReviewStatus(NotReviewedGLEntry, ReviewStatus::"Not Reviewed", 0D), 'Not reviewed entry must not be skipped.');
        Assert.IsTrue(RaiseSkipGLEntryByReviewStatus(ReviewedGLEntry, ReviewStatus::"Not Reviewed", Today()), 'Reviewed entry must be skipped.');
        Assert.IsFalse(RaiseSkipGLEntryByReviewStatus(NotReviewedGLEntry, ReviewStatus::"Not Reviewed", Today()), 'Not reviewed entry must not be skipped.');
    end;

    local procedure CreateReviewedAndNotReviewedGLEntries(var GLAccount: Record "G/L Account"; var ReviewedGLEntry: Record "G/L Entry"; var NotReviewedGLEntry: Record "G/L Entry")
    var
        Amount: Decimal;
    begin
        LibraryERM.CreateGLAccount(GLAccount);
        GLAccount."Review Policy" := "Review Policy Type"::"Allow Review";
        GLAccount.Modify();
        Amount := LibraryRandom.RandDec(100, 2);
        ReviewedGLEntry.Get(InsertGLEntry(GLAccount."No.", Amount, 0, 0));
        NotReviewedGLEntry.Get(InsertGLEntry(GLAccount."No.", 0, Amount, 0));

        ReviewedGLEntry.SetRecFilter();
        ReviewGLEntry.ReviewEntries(ReviewedGLEntry);
        ReviewedGLEntry.Reset();
    end;

    local procedure RaiseSkipGLEntryByReviewStatus(var GLEntry: Record "G/L Entry"; ReviewStatus: Option All,Reviewed,"Not Reviewed"; EvaluationDate: Date) Skip: Boolean
    begin
        GLEntry.OnSkipGLEntryByReviewStatus(GLEntry, ReviewStatus, EvaluationDate, Skip);
    end;

    local procedure CreateGeneralLedgerEntriesForGLAccount(var GLAccount: record "G/L Account"; ReviewPolicy: enum "Review Policy Type"; RandomAmount: boolean; NonEmptyAmountToReview: boolean)
    var
        Count: Integer;
        CreditAmount, DebitAmount : Decimal;
    begin
        LibraryERM.CreateGLAccount(GLAccount);
        Commit();
        GLAccount."Review Policy" := ReviewPolicy;
        GLAccount.Modify();
        Commit();
        for Count := 1 to 10 do
            if RandomAmount then begin
                DebitAmount := LibraryRandom.RandDecInRange(100, 200, 2);
                CreditAmount := DebitAmount + 2;
                if NonEmptyAmountToReview then
                    InsertGLEntry(GLAccount."No.", DebitAmount, CreditAmount, 1)
                else
                    InsertGLEntry(GLAccount."No.", DebitAmount, CreditAmount, 0)
            end else
                if NonEmptyAmountToReview then begin
                    InsertGLEntry(GLAccount."No.", 0.5, Count + 0.5, Count);
                    InsertGLEntry(GLAccount."No.", Count, 0, 0)
                end else begin
                    InsertGLEntry(GLAccount."No.", 0, Count, 0);
                    InsertGLEntry(GLAccount."No.", Count, 0, 0)
                end;
        Commit();
    end;

    local procedure InsertGLEntry(GLAccNo: Code[20]; DebitAmount: Decimal; CreditAmount: Decimal; AmountToReview: Decimal): Integer
    var
        GLEntry: Record "G/L Entry";
    begin
        GLEntry.Init();
        GLEntry."Entry No." := LibraryUtility.GetNewRecNo(GLEntry, GLEntry.FieldNo("Entry No."));
        GLEntry."G/L Account No." := GLAccNo;
        GLEntry."Posting Date" := WorkDate();
        GLEntry."Debit Amount" := DebitAmount;
        GLEntry."Credit Amount" := CreditAmount;
        GLEntry."Amount to Review" := AmountToReview;
        GLEntry.Insert();
        exit(GLEntry."Entry No.");
    end;

    local procedure InsertAmountToReview(GLAccNo: Code[20]; NotMatch: Boolean)
    var
        GLEntry: Record "G/L Entry";
    begin
        GLEntry.SetRange("G/L Account No.", GLAccNo);
        if GLEntry.FindSet() then
            repeat
                if NotMatch then begin
                    if GLEntry."Debit Amount" <> 0 then
                        GLEntry."Amount to Review" := GLEntry."Debit Amount" * 0.1
                    else
                        GLEntry."Amount to Review" := GLEntry."Credit Amount" * -0.2;
                end else
                    if GLEntry."Debit Amount" <> 0 then
                        GLEntry."Amount to Review" := GLEntry."Debit Amount" * 0.1
                    else
                        GLEntry."Amount to Review" := GLEntry."Credit Amount" * -0.1;

                GLEntry.Modify();
            until GLEntry.Next() = 0;
    end;

    local procedure Initialize()
    begin
        if IsInitialized then
            exit;
        IsInitialized := true;
    end;

    local procedure VerifyAllEntriesReviewed(GLAccountNo: Code[20]; ExpectedCount: Integer)
    var
        GLEntry: Record "G/L Entry";
        ActualCount: Integer;
    begin
        GLEntry.SetRange("G/L Account No.", GLAccountNo);
        GLEntry.FindSet();
        repeat
            GLEntry.CalcFields(Reviewed);
            Assert.IsTrue(GLEntry.Reviewed, StrSubstNo(EntryNotReviewedErr, GLEntry."Entry No."));
            ActualCount += 1;
        until GLEntry.Next() = 0;
        Assert.AreEqual(ExpectedCount, ActualCount, 'Total reviewed entry count mismatch');
    end;
}