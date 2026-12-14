namespace Microsoft.Test.Finance.GeneralLedger.Review;

using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Finance.GeneralLedger.Review;
using System.TestLibraries.Security.AccessControl;

codeunit 139935 "Review G/L Entries Perm. Tests"
{
    // Each test creates its data with the full permissions of the test user, then narrows the session with Permissions Mock.
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        LibraryERM: Codeunit "Library - ERM";
        LibraryUtility: Codeunit "Library - Utility";
        PermissionsMock: Codeunit "Permissions Mock";
        BasicTok: Label 'D365 BASIC', Locked = true;
        BusFullAccessTok: Label 'D365 BUS FULL ACCESS', Locked = true;
        GLAccountReadTok: Label 'Review GL Test Acc.', Locked = true;
        GLEntryReadPermissionErr: Label 'TableData %1 %2 Read', Locked = true;
        MustNotReadGLEntryErr: Label 'The test user must not have direct read permission on G/L Entry.', Locked = true;
        MustReadGLEntryErr: Label 'The test user must have direct read permission on G/L Entry.', Locked = true;
        AmountToReviewNotSavedErr: Label 'Amount to Review was not saved on the G/L entry.', Locked = true;

    [Test]
    procedure UserWithoutGLEntryReadCannotOpenReviewGLEntries()
    var
        GLEntry: Record "G/L Entry";
        ReviewGLEntries: TestPage "Review G/L Entries";
    begin
        // [FEATURE] [Review G/L Entries] [Permissions]
        // [SCENARIO] A user without direct read permission on G/L Entry cannot read G/L entries through the Review G/L Entries page
        // [GIVEN] A G/L entry on a G/L account that allows review
        CreateReviewableGLEntry(GLEntry);

        // [GIVEN] A user without direct read permission on G/L Entry, but with direct read on G/L Account so the page caption can be computed
        PermissionsMock.Set(BasicTok);
        PermissionsMock.Assign(GLAccountReadTok);
        Assert.IsFalse(GLEntry.ReadPermission(), MustNotReadGLEntryErr);

        // [WHEN] The user opens the Review G/L Entries page
        asserterror ReviewGLEntries.OpenView();

        // [THEN] Reading G/L Entry is refused
        Assert.ExpectedError(StrSubstNo(GLEntryReadPermissionErr, Database::"G/L Entry", GLEntry.TableName()));
    end;

    [Test]
    procedure ReviewerCanSetAmountToReviewOnReviewGLEntries()
    var
        GLEntry: Record "G/L Entry";
        ReviewGLEntries: TestPage "Review G/L Entries";
        AmountToReview: Decimal;
    begin
        // [FEATURE] [Review G/L Entries] [Permissions]
        // [SCENARIO] A reviewer with direct read on G/L Entry can open Review G/L Entries and set Amount to Review
        // [GIVEN] A G/L entry with Amount = 100 on a G/L account that allows review
        CreateReviewableGLEntry(GLEntry);
        AmountToReview := 40;

        // [GIVEN] A reviewer with D365 BUS FULL ACCESS, which includes the Review G/L Entries permissions
        PermissionsMock.Set(BusFullAccessTok);
        Assert.IsTrue(GLEntry.ReadPermission(), MustReadGLEntryErr);

        // [WHEN] The reviewer opens Review G/L Entries on the entry and sets Amount to Review = 40
        ReviewGLEntries.OpenEdit();
        ReviewGLEntries.GoToRecord(GLEntry);
        ReviewGLEntries."Amount to Review".SetValue(AmountToReview);
        ReviewGLEntries.Close();

        // [THEN] Amount to Review is saved on the G/L entry
        GLEntry.Get(GLEntry."Entry No.");
        Assert.AreEqual(AmountToReview, GLEntry."Amount to Review", AmountToReviewNotSavedErr);
    end;

    local procedure CreateReviewableGLEntry(var GLEntry: Record "G/L Entry")
    var
        GLAccount: Record "G/L Account";
        GLEntryReviewSetup: Record "G/L Entry Review Setup";
    begin
        if GLEntryReviewSetup.IsEmpty() then
            GLEntryReviewSetup.Insert();

        LibraryERM.CreateGLAccount(GLAccount);
        GLAccount."Review Policy" := "Review Policy Type"::"Allow Review";
        GLAccount.Modify();

        GLEntry.Init();
        GLEntry."Entry No." := LibraryUtility.GetNewRecNo(GLEntry, GLEntry.FieldNo("Entry No."));
        GLEntry."G/L Account No." := GLAccount."No.";
        GLEntry."Posting Date" := WorkDate();
        GLEntry.Amount := 100;
        GLEntry."Debit Amount" := 100;
        GLEntry.Insert();
    end;
}
