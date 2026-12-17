#if CLEAN30
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Foundation.AuditCodes;
using Microsoft.Foundation.ExtendedText;
using Microsoft.Foundation.NoSeries;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;

// [FEATURE] [Purchases] [Delivery Reminder]
codeunit 148860 "Delivery Reminder Code Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin
    end;

    var
        DRTestLibrary: Codeunit "DR Test Library";
        Assert: Codeunit Assert;
        LibraryUTUtility: Codeunit "Library UT Utility";
        LibraryRandom: Codeunit "Library - Random";
        LibraryReportDataset: Codeunit "Library - Report Dataset";
        HandleReadLines: Boolean;
        HandledReadLinesResult: Boolean;
        AfterReadLinesCount: Integer;
        SameValueMsg: Label 'Value must be same';
        TrueValueMsg: Label 'Value must be True';
        FalseValueMsg: Label 'Value must be False';
        VendorBlockedErr: Label 'You cannot create this type of document when Vendor %1 is blocked with type %2', Comment = '%1 = Vendor number, %2 = Blocked type';
        VendorPrivacyBlockedErr: Label 'You cannot create this type of document when Vendor %1 is blocked for privacy.', Comment = '%1 = Vendor number';
        ReminderDescriptionLbl: Label 'Reminder %1', Comment = '%1 = Reminder number';
        SubscriberTextLbl: Label 'Subscriber extended text', Locked = true;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure SetupRequiresLevelForReminderTerm()
    var
        ReminderTerm: Record "Purch. Deliv. Rem. Term";
        ReminderLevel: Record "Purch. Deliv. Rem. Level";
        Management: Codeunit "Delivery Reminders Mgt.";
        IsSetupComplete: Boolean;
    begin
        // [SCENARIO] A reminder term without a level does not complete setup.
        DRTestLibrary.Initialize();

        // [GIVEN] Both number series are configured and a reminder term has no level.
        CreateCompletedReminderSetup(ReminderTerm, ReminderLevel);
        ReminderLevel.DeleteAll();

        // [WHEN] Check setup before saving a matching level.
        IsSetupComplete := Management.IsSetupComplete();

        // [THEN] A term without a level does not complete setup.
        Assert.IsFalse(IsSetupComplete, FalseValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure SetupRejectsUnmatchedReminderLevel()
    var
        ReminderTerm: Record "Purch. Deliv. Rem. Term";
        ReminderLevel: Record "Purch. Deliv. Rem. Level";
        Management: Codeunit "Delivery Reminders Mgt.";
        LibraryUtility: Codeunit "Library - Utility";
        IsSetupComplete: Boolean;
    begin
        // [SCENARIO] A reminder level must belong to a saved term to complete setup.
        DRTestLibrary.Initialize();

        // [GIVEN] Both number series, a reminder term and a level referencing a different, nonexistent term.
        CreateCompletedReminderSetup(ReminderTerm, ReminderLevel);
        ReminderLevel.DeleteAll();
        ReminderLevel."Reminder Terms Code" := LibraryUtility.GenerateGUID();
        ReminderLevel.Insert();

        // [WHEN] Check setup with the unmatched level.
        IsSetupComplete := Management.IsSetupComplete();

        // [THEN] The unrelated level does not complete setup.
        Assert.IsFalse(IsSetupComplete, FalseValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure SetupAcceptsMatchingReminderTermAndLevel()
    var
        ReminderTerm: Record "Purch. Deliv. Rem. Term";
        ReminderLevel: Record "Purch. Deliv. Rem. Level";
        Management: Codeunit "Delivery Reminders Mgt.";
        IsSetupComplete: Boolean;
    begin
        // [SCENARIO] Both number series and a saved matching term and level complete setup.
        DRTestLibrary.Initialize();

        // [GIVEN] Both number series and a reminder level belonging to a saved term.
        CreateCompletedReminderSetup(ReminderTerm, ReminderLevel);

        // [WHEN] Check setup with the matching term and level.
        IsSetupComplete := Management.IsSetupComplete();

        // [THEN] Setup is complete with the saved matching term and level.
        Assert.IsTrue(IsSetupComplete, TrueValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure SetupRequiresTermForReminderLevel()
    var
        ReminderTerm: Record "Purch. Deliv. Rem. Term";
        ReminderLevel: Record "Purch. Deliv. Rem. Level";
        Management: Codeunit "Delivery Reminders Mgt.";
        IsSetupComplete: Boolean;
    begin
        // [SCENARIO] A reminder level without its term does not complete setup.
        DRTestLibrary.Initialize();

        // [GIVEN] Both number series and a reminder level whose term has been removed.
        CreateCompletedReminderSetup(ReminderTerm, ReminderLevel);
        ReminderTerm.DeleteAll();

        // [WHEN] Check setup with the orphaned level.
        IsSetupComplete := Management.IsSetupComplete();

        // [THEN] A level without its term does not complete setup.
        Assert.IsFalse(IsSetupComplete, FalseValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure SetupRequiresBothReminderNumberSeries()
    var
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        ReminderTerm: Record "Purch. Deliv. Rem. Term";
        ReminderLevel: Record "Purch. Deliv. Rem. Level";
        Management: Codeunit "Delivery Reminders Mgt.";
        NoSeriesCode: Code[20];
    begin
        // [SCENARIO] A matching reminder term and level are insufficient until both number series are saved.
        DRTestLibrary.Initialize();

        // [GIVEN] A complete setup with a saved term, level and both number series.
        CreateCompletedReminderSetup(ReminderTerm, ReminderLevel);
        PurchasesPayablesSetup.Get();
        NoSeriesCode := PurchasesPayablesSetup."Delivery Reminder Nos. DR";

        // [WHEN] Save setup without the unissued reminder number series.
        PurchasesPayablesSetup."Delivery Reminder Nos. DR" := '';
        PurchasesPayablesSetup.Modify(true);

        // [THEN] Setup is incomplete.
        Assert.IsFalse(Management.IsSetupComplete(), FalseValueMsg);

        // [WHEN] Restore that series but save setup without the issued reminder number series.
        PurchasesPayablesSetup."Delivery Reminder Nos. DR" := NoSeriesCode;
        PurchasesPayablesSetup."Issued Del. Reminder Nos. DR" := '';
        PurchasesPayablesSetup.Modify(true);

        // [THEN] Setup is still incomplete.
        Assert.IsFalse(Management.IsSetupComplete(), FalseValueMsg);

        // [WHEN] Populate the missing number series without saving.
        PurchasesPayablesSetup."Issued Del. Reminder Nos. DR" := NoSeriesCode;

        // [THEN] The persisted setup is still incomplete.
        Assert.IsFalse(Management.IsSetupComplete(), FalseValueMsg);

        // [WHEN] Save both number series again.
        PurchasesPayablesSetup.Modify(true);

        // [THEN] The saved setup is complete.
        Assert.IsTrue(Management.IsSetupComplete(), TrueValueMsg);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure OnRunIssDeliveryRemindPrinted()
    var
        IssuedDelivReminderHeader: Record "Iss. Purch. Deliv. Rem. Header";
        OldNoPrinted: Integer;
    begin
        // [SCENARIO] Recording an issued reminder print increments its print count.
        DRTestLibrary.Initialize();

        // [GIVEN] An issued reminder with a known print count.
        CreateIssuedDelivReminderHeader(IssuedDelivReminderHeader);
        OldNoPrinted := IssuedDelivReminderHeader."No. Printed";

        // [WHEN] Record that the issued reminder was printed.
        // The print-count codeunit commits internally, so this test cannot use AutoRollback.
        CODEUNIT.Run(CODEUNIT::"Purch. Deliv. Rem. Printed", IssuedDelivReminderHeader);

        // [THEN] The print count increases by one.
        Assert.AreEqual(OldNoPrinted + 1, IssuedDelivReminderHeader."No. Printed", SameValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure IssueRequiresDeliveryReminderSourceCode()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        DeliveryReminderLine: Record "Purch. Deliv. Rem. Line";
        IssuedDeliveryReminderHeader: Record "Iss. Purch. Deliv. Rem. Header";
        DeliveryReminderLedgerEntry: Record "Purch. Del. Rem. Ledger Entry";
        SourceCodeSetup: Record "Source Code Setup";
        IssueDeliveryReminder: Codeunit "Issue Purch. Deliv. Rem.";
    begin
        // [SCENARIO] Issuing requires a configured source code before creating the issued document.
        DRTestLibrary.Initialize();

        // [GIVEN] A delivery reminder with a nonzero item quantity and the required header and order fields.
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        DeliveryReminderHeader."Vendor No." := LibraryUTUtility.GetNewCode();
        DeliveryReminderHeader."Posting Date" := WorkDate();
        DeliveryReminderHeader."Document Date" := WorkDate();
        DeliveryReminderHeader.Modify();
        CreateDeliveryReminderLine(DeliveryReminderLine, DeliveryReminderHeader."No.", 1);
        DeliveryReminderLine.Type := DeliveryReminderLine.Type::Item;
        DeliveryReminderLine."No." := LibraryUTUtility.GetNewCode();
        DeliveryReminderLine."Order No." := LibraryUTUtility.GetNewCode();
        DeliveryReminderLine."Order Line No." := 1;
        DeliveryReminderLine.Quantity := 1;
        DeliveryReminderLine.Modify();

        // [GIVEN] The delivery reminder source code is blank.
        SourceCodeSetup.Get();
        SourceCodeSetup."Delivery Reminder DR" := '';
        SourceCodeSetup.Modify();
        IssueDeliveryReminder.Set(DeliveryReminderHeader, false, 0D);

        // [WHEN] Issue the delivery reminder.
        asserterror IssueDeliveryReminder.Run();

        // [THEN] The missing source code is reported and no issued header or ledger entry is created.
        Assert.ExpectedTestFieldError(SourceCodeSetup.FieldCaption("Delivery Reminder DR"), '');
        IssuedDeliveryReminderHeader.SetRange("Pre-Assigned No.", DeliveryReminderHeader."No.");
        Assert.RecordIsEmpty(IssuedDeliveryReminderHeader);
        DeliveryReminderLedgerEntry.SetRange("Reminder No.", DeliveryReminderHeader."No.");
        Assert.RecordIsEmpty(DeliveryReminderLedgerEntry);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure RejectFullyBlockedVendor()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        Vendor: Record Vendor;
    begin
        // [SCENARIO] A fully blocked vendor cannot be assigned to a delivery reminder.
        DRTestLibrary.Initialize();

        // [GIVEN] A delivery reminder and a vendor blocked for all transactions.
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        CreateVendor(Vendor, Vendor.Blocked::All);

        // [WHEN] Assign the vendor to the reminder.
        asserterror DeliveryReminderHeader.Validate("Vendor No.", Vendor."No.");

        // [THEN] The standard vendor-blocked error identifies the vendor and block type.
        Assert.ExpectedError(StrSubstNo(VendorBlockedErr, Vendor."No.", Vendor.Blocked));
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure RejectPrivacyBlockedVendor()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        Vendor: Record Vendor;
    begin
        // [SCENARIO] A privacy-blocked vendor cannot be assigned to a delivery reminder.
        DRTestLibrary.Initialize();

        // [GIVEN] A delivery reminder and a privacy-blocked vendor.
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        CreateVendor(Vendor, Vendor.Blocked::All);
        Vendor."Privacy Blocked" := true;
        Vendor.Modify();

        // [WHEN] Assign the vendor to the reminder.
        asserterror DeliveryReminderHeader.Validate("Vendor No.", Vendor."No.");

        // [THEN] The standard privacy-blocked error identifies the vendor.
        Assert.ExpectedError(StrSubstNo(VendorPrivacyBlockedErr, Vendor."No."));
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure AllowPaymentBlockedVendor()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        Vendor: Record Vendor;
    begin
        // [SCENARIO] A payment-only block does not prevent requesting an outstanding delivery.
        DRTestLibrary.Initialize();

        // [GIVEN] A delivery reminder and a vendor blocked only for payments.
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        CreateVendor(Vendor, Vendor.Blocked::Payment);

        // [WHEN] Assign the vendor to the reminder.
        DeliveryReminderHeader.Validate("Vendor No.", Vendor."No.");

        // [THEN] The vendor details are copied to the reminder.
        Assert.AreEqual(Vendor.Name, DeliveryReminderHeader.Name, SameValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure InitRecordPreservesPostingDate()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        PostingDate: Date;
    begin
        // [SCENARIO] Explicit initialization applies reminder defaults without changing a supplied posting date.
        DRTestLibrary.Initialize();

        // [GIVEN] A numbered reminder with a posting date and an old document date.
        DeliveryReminderHeader."No." := LibraryUTUtility.GetNewCode();
        DeliveryReminderHeader."No. Series" := CreateDeliveryReminderNoSeries();
        PostingDate := CalcDate('<-1D>', WorkDate());
        DeliveryReminderHeader."Posting Date" := PostingDate;
        DeliveryReminderHeader."Document Date" := PostingDate;

        // [WHEN] Initialize the reminder defaults explicitly.
        DeliveryReminderHeader.InitRecord();

        // [THEN] Dates, description, and issuing series follow the same defaults as insertion.
        Assert.AreEqual(PostingDate, DeliveryReminderHeader."Posting Date", SameValueMsg);
        Assert.AreEqual(WorkDate(), DeliveryReminderHeader."Document Date", SameValueMsg);
        Assert.AreEqual(StrSubstNo(ReminderDescriptionLbl, DeliveryReminderHeader."No."), DeliveryReminderHeader."Posting Description", SameValueMsg);
        Assert.AreEqual(DeliveryReminderHeader."No. Series", DeliveryReminderHeader."Issuing No. Series", SameValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure InsertInitializesReminderAfterNumbering()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        NoSeriesCode: Code[20];
    begin
        // [SCENARIO] Insertion assigns a reminder number before applying the defaults.
        DRTestLibrary.Initialize();

        // [GIVEN] An automatic reminder number series and a header without dates or a number.
        NoSeriesCode := CreateDeliveryReminderNoSeries();

        // [WHEN] Insert the reminder with table triggers.
        DeliveryReminderHeader.Insert(true);

        // [THEN] Initialization uses the assigned number and defaults blank dates to the work date.
        DeliveryReminderHeader.TestField("No.");
        Assert.AreEqual(WorkDate(), DeliveryReminderHeader."Posting Date", SameValueMsg);
        Assert.AreEqual(WorkDate(), DeliveryReminderHeader."Document Date", SameValueMsg);
        Assert.AreEqual(StrSubstNo(ReminderDescriptionLbl, DeliveryReminderHeader."No."), DeliveryReminderHeader."Posting Description", SameValueMsg);
        Assert.AreEqual(NoSeriesCode, DeliveryReminderHeader."Issuing No. Series", SameValueMsg);
    end;

    [Test]
    [HandlerFunctions('DeliveryReminderTestReportHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure DeliveryRemindPrintOnPrintDocumentComfort()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        PrintDocumentComfort: Codeunit "DR Print Document";
    begin
        // [SCENARIO] Printing an unissued delivery reminder outputs that reminder in its configured test report.
        DRTestLibrary.Initialize();

        // [GIVEN] An unissued delivery reminder and the initialized report selections.
        CreateDeliveryReminderHeader(DeliveryReminderHeader);

        // [WHEN] Print the delivery reminder.
        PrintDocumentComfort.PrintDeliveryReminder(DeliveryReminderHeader);

        // [THEN] The report dataset contains the unissued reminder being printed.
        LibraryReportDataset.LoadDataSetFile();
        LibraryReportDataset.AssertElementWithValueExists('Delivery_Reminder_Header_No_', DeliveryReminderHeader."No.");
    end;

    [Test]
    [HandlerFunctions('IssuedDeliveryReminderReportHandler')]
    [TransactionModel(TransactionModel::AutoCommit)]
    [Scope('OnPrem')]
    procedure IssuedDeliveryRemindPrintOnPrintDocumentComfort()
    var
        IssuedDelivReminderHeader: Record "Iss. Purch. Deliv. Rem. Header";
        PrintDocumentComfort: Codeunit "DR Print Document";
    begin
        // [SCENARIO] Printing an issued delivery reminder outputs that reminder without a request page.
        DRTestLibrary.Initialize();

        // [GIVEN] An issued delivery reminder and the initialized report selections.
        CreateIssuedDelivReminderHeader(IssuedDelivReminderHeader);
        Commit(); // The report commits its print counter.

        // [WHEN] Print the issued reminder without showing the request page.
        PrintDocumentComfort.IssuedDeliveryRemindPrint(IssuedDelivReminderHeader, false);

        // [THEN] The report dataset contains the issued reminder being printed.
        LibraryReportDataset.LoadDataSetFile();
        LibraryReportDataset.AssertElementWithValueExists('Issued_Deliv__Reminder_Header_No_', IssuedDelivReminderHeader."No.");
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure DelifRemindVendOnFormatAdressComfort()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        FormatAdressComfort: Codeunit "DR Format Address";
        AddrArray: array[8] of Text[100];
    begin
        // [SCENARIO] Formatting an unissued reminder address includes the vendor name.
        DRTestLibrary.Initialize();

        // [GIVEN] An unissued reminder with a name and otherwise blank address details.
        CreateDeliveryReminderHeader(DeliveryReminderHeader);

        // [WHEN] Format the reminder's vendor address.
        FormatAdressComfort.DelifRemindVend(AddrArray, DeliveryReminderHeader);

        // [THEN] The first address line contains the reminder's name.
        Assert.AreEqual(AddrArray[1], DeliveryReminderHeader.Name, SameValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure IssDelivRemindVendOnFormatAdressComfort()
    var
        IssuedDelivReminderHeader: Record "Iss. Purch. Deliv. Rem. Header";
        FormatAdressComfort: Codeunit "DR Format Address";
        AddrArray: array[8] of Text[100];
    begin
        // [SCENARIO] Formatting an issued reminder address includes the vendor name.
        DRTestLibrary.Initialize();

        // [GIVEN] An issued reminder with a name and otherwise blank address details.
        CreateIssuedDelivReminderHeader(IssuedDelivReminderHeader);

        // [WHEN] Format the issued reminder's vendor address.
        FormatAdressComfort.IssDelivRemindVend(AddrArray, IssuedDelivReminderHeader);

        // [THEN] The first address line contains the issued reminder's name.
        Assert.AreEqual(AddrArray[1], IssuedDelivReminderHeader.Name, SameValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure MakeUpdateFalseOnDelivRemExtTextTransfer()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        DeliveryReminderLine: Record "Purch. Deliv. Rem. Line";
        DelivRemExtTextTransfer: Codeunit "DR Ext. Text Transfer";
    begin
        // [SCENARIO] Checking extended text does not require an update when no attached lines are removed.
        DRTestLibrary.Initialize();

        // [GIVEN] A delivery reminder line without attached extended-text lines.
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        CreateDeliveryReminderLine(DeliveryReminderLine, DeliveryReminderHeader."No.", 1);

        // [WHEN] Check the line for extended text.
        DelivRemExtTextTransfer.ReminderCheckIfAnyExtText(DeliveryReminderLine, false);

        // [THEN] No document update is required.
        Assert.IsFalse(DelivRemExtTextTransfer.MakeUpdate(), FalseValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure MakeUpdateTrueOnDelivRemExtTextTransfer()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        DeliveryReminderLine: Record "Purch. Deliv. Rem. Line";
        DeliveryReminderLine2: Record "Purch. Deliv. Rem. Line";
        DelivRemExtTextTransfer: Codeunit "DR Ext. Text Transfer";
    begin
        // [SCENARIO] Removing an attached extended-text line requires a document update.
        DRTestLibrary.Initialize();

        // [GIVEN] A delivery reminder line with an attached line.
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        CreateDeliveryReminderLine(DeliveryReminderLine, DeliveryReminderHeader."No.", 1);
        CreateDeliveryReminderLine(DeliveryReminderLine2, DeliveryReminderHeader."No.", 2);
        DeliveryReminderLine2."Attached to Line No." := DeliveryReminderLine."Line No.";
        DeliveryReminderLine2.Modify();

        // [WHEN] Check extended text, removing the existing attached line.
        DelivRemExtTextTransfer.ReminderCheckIfAnyExtText(DeliveryReminderLine, false);

        // [THEN] A document update is required.
        Assert.IsTrue(DelivRemExtTextTransfer.MakeUpdate(), TrueValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ReminderCheckIfAnyExtTextWithTypeItemDelivRemExtTextTransfer()
    var
        DeliveryReminderLine: Record "Purch. Deliv. Rem. Line";
    begin
        // [SCENARIO] An unconditional extended-text check finds configured text for an item line.
        DRTestLibrary.Initialize();

        // [GIVEN] An item reminder line with matching extended-text header and text lines.
        // [WHEN] The shared helper checks extended text unconditionally.
        // [THEN] The helper verifies that the configured item text is found.
        ReminderCheckIfAnyExtTextOnDelivRemExtTextTransfer(DeliveryReminderLine.Type::Item, LibraryUTUtility.GetNewCode(), true);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ReminderCheckIfAnyExtTextWithTypeBlankDelivRemExtTextTransfer()
    var
        DeliveryReminderLine: Record "Purch. Deliv. Rem. Line";
    begin
        // [SCENARIO] A blank-type reminder line supports automatic extended-text lookup.
        DRTestLibrary.Initialize();

        // [GIVEN] A blank-type reminder line with matching extended-text header and text lines.
        // [WHEN] The shared helper checks extended text without forcing the lookup.
        // [THEN] The helper verifies that the configured text is found automatically.
        ReminderCheckIfAnyExtTextOnDelivRemExtTextTransfer(DeliveryReminderLine.Type::" ", '', false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ReminderCheckIfAnyExtTextWithTypeGLAccountDelivRemExtTextTransfer()
    var
        DeliveryReminderLine: Record "Purch. Deliv. Rem. Line";
    begin
        // [SCENARIO] A G/L account reminder line finds extended text when automatic extended texts are enabled.
        DRTestLibrary.Initialize();

        // [GIVEN] A G/L account with automatic extended texts and a reminder line with matching text.
        // [WHEN] The shared helper checks extended text without forcing the lookup.
        // [THEN] The helper verifies that the account's configured text is found automatically.
        ReminderCheckIfAnyExtTextOnDelivRemExtTextTransfer(DeliveryReminderLine.Type::"Account (G/L)", CreateGLAccount(), false);
    end;

    local procedure ReminderCheckIfAnyExtTextOnDelivRemExtTextTransfer(Type: Option; No: Code[20]; AutoCheckExtendedTextHeader: Boolean)
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        DeliveryReminderLine: Record "Purch. Deliv. Rem. Line";
        ExtendedTextHeader: Record "Extended Text Header";
        ExtendedTextLine: Record "Extended Text Line";
        DelivRemExtTextTransfer: Codeunit "DR Ext. Text Transfer";
    begin
        // [GIVEN] A reminder line of the requested type and matching text valid for all languages.
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        UpdateDeliveryReminderHeader(DeliveryReminderHeader, 'ENU');
        CreateDeliveryReminderLine(DeliveryReminderLine, DeliveryReminderHeader."No.", 1);
        UpdateDeliveryReminderLine(DeliveryReminderLine, Type, No);
        CreateExtendedTextHeader(ExtendedTextHeader, "Extended Text Table Name".FromInteger(DeliveryReminderLine.Type), DeliveryReminderLine."No.", 'ENU');
        UpdateExtendedTextHeader(ExtendedTextHeader, true);

        CreateExtendedTextLine(ExtendedTextLine, ExtendedTextHeader."Table Name", ExtendedTextHeader."No.", ExtendedTextHeader."Language Code", ExtendedTextHeader."Text No.");

        // [WHEN] Check extended text using the scenario's automatic or unconditional lookup.
        // [THEN] Matching extended text is available for the reminder line.
        Assert.IsTrue(DelivRemExtTextTransfer.ReminderCheckIfAnyExtText(DeliveryReminderLine, AutoCheckExtendedTextHeader), TrueValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ReadLinesWithoutReminderLanguageCodeOnDelivRemExtTextTransfer()
    begin
        // [SCENARIO] A reminder without a language does not use language-specific extended text.
        DRTestLibrary.Initialize();

        // [GIVEN] A reminder without a language and an English-only extended-text header.
        // [WHEN] The shared helper checks the reminder line's extended text.
        // [THEN] The helper verifies that the language-specific header is not selected.
        ReadLinesOnDelivRemExtTextTransfer('', 'ENU');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ReadLinesWithReminderLanguageCodeOnDelivRemExtTextTransfer()
    begin
        // [SCENARIO] A language-specific reminder does not use blank-language text unless it is valid for all languages.
        DRTestLibrary.Initialize();

        // [GIVEN] An English reminder and a blank-language header not marked for all languages.
        // [WHEN] The shared helper checks the reminder line's extended text.
        // [THEN] The helper verifies that the blank-language header is not selected.
        ReadLinesOnDelivRemExtTextTransfer('ENU', '');
    end;

    local procedure ReadLinesOnDelivRemExtTextTransfer(ReminderLanguageCode: Code[10]; ExtendedTextLanguageCode: Code[10])
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        DeliveryReminderLine: Record "Purch. Deliv. Rem. Line";
        ExtendedTextHeader: Record "Extended Text Header";
        DelivRemExtTextTransfer: Codeunit "DR Ext. Text Transfer";
    begin
        // [GIVEN] A reminder and an extended-text header with the requested languages and no all-language fallback.
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        UpdateDeliveryReminderHeader(DeliveryReminderHeader, ReminderLanguageCode);
        CreateDeliveryReminderLine(DeliveryReminderLine, DeliveryReminderHeader."No.", 1);
        UpdateDeliveryReminderLine(DeliveryReminderLine, DeliveryReminderLine.Type::" ", LibraryUTUtility.GetNewCode());
        CreateExtendedTextHeader(ExtendedTextHeader, "Extended Text table Name".FromInteger(DeliveryReminderLine.Type), DeliveryReminderLine."No.", ExtendedTextLanguageCode);
        UpdateExtendedTextHeader(ExtendedTextHeader, false);

        // [WHEN] Check extended text for the reminder's language.
        // [THEN] No usable extended text is returned.
        Assert.IsFalse(DelivRemExtTextTransfer.ReminderCheckIfAnyExtText(DeliveryReminderLine, true), FalseValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure DelivReminInsertExtendedTextOnDelivRemExtTextTransfer()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        DeliveryReminderLine: Record "Purch. Deliv. Rem. Line";
        ExtendedTextHeader: Record "Extended Text Header";
        ExtendedTextLine: Record "Extended Text Line";
        DelivRemExtTextTransfer: Codeunit "DR Ext. Text Transfer";
        ReadLinesSubscriber: Codeunit "Delivery Reminder Code Tests";
    begin
        // [SCENARIO] Loading and inserting item extended text raises the after-event and creates an attached reminder line.
        DRTestLibrary.Initialize();

        // [GIVEN] An English item reminder line with matching extended text and an after-event observer.
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        UpdateDeliveryReminderHeader(DeliveryReminderHeader, 'ENU');
        CreateDeliveryReminderLine(DeliveryReminderLine, DeliveryReminderHeader."No.", 1);
        UpdateDeliveryReminderLine(DeliveryReminderLine, DeliveryReminderLine.Type::Item, LibraryUTUtility.GetNewCode());
        CreateExtendedTextHeader(ExtendedTextHeader, "Extended Text Table Name".FromInteger(DeliveryReminderLine.Type), DeliveryReminderLine."No.", 'ENU');
        UpdateExtendedTextHeader(ExtendedTextHeader, true);
        CreateExtendedTextLine(ExtendedTextLine, ExtendedTextHeader."Table Name", ExtendedTextHeader."No.", ExtendedTextHeader."Language Code", ExtendedTextHeader."Text No.");
        ExtendedTextLine.Text := 'Extended Text Line Text';
        ExtendedTextLine.Modify();
        BindSubscription(ReadLinesSubscriber);

        // [WHEN] Load the configured extended text.
        DelivRemExtTextTransfer.ReminderCheckIfAnyExtText(DeliveryReminderLine, true);

        // [THEN] The after-event is raised once.
        Assert.AreEqual(1, ReadLinesSubscriber.GetAfterReadLinesCount(), 'Default text loading must raise the after-event once.');
        UnbindSubscription(ReadLinesSubscriber);

        // [WHEN] Insert the loaded extended text into the reminder.
        DelivRemExtTextTransfer.DelivReminInsertExtendedText(DeliveryReminderLine);

        // [THEN] An attached reminder line contains the configured text.
        DeliveryReminderLine.SetRange("Document No.", DeliveryReminderHeader."No.");
        DeliveryReminderLine.SetRange("Attached to Line No.", DeliveryReminderLine."Line No.");
        DeliveryReminderLine.FindFirst();
        DeliveryReminderLine.TestField(Description, ExtendedTextLine.Text);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ReadLinesRaisesAfterEventWhenHandledOrNoHeaderExists()
    var
        ExtendedTextHeader: Record "Extended Text Header";
        DelivRemExtTextTransfer: Codeunit "DR Ext. Text Transfer";
        ReadLinesSubscriber: Codeunit "Delivery Reminder Code Tests";
    begin
        // [SCENARIO] The after-event runs once for handled results and when the default lookup finds no header.
        DRTestLibrary.Initialize();

        // [GIVEN] No matching text header and a subscriber that handles the lookup with a true result.
        ExtendedTextHeader.SetRange("No.", LibraryUTUtility.GetNewCode());
        ReadLinesSubscriber.SetReadLinesOverride(true, true);
        BindSubscription(ReadLinesSubscriber);

        // [WHEN] Read lines using the subscriber's handled true result.
        // [THEN] The result is preserved and the after-event receives the subscriber's text once.
        Assert.IsTrue(DelivRemExtTextTransfer.ReadLines(ExtendedTextHeader, WorkDate(), ''), 'The handled true result must be preserved.');
        Assert.AreEqual(1, ReadLinesSubscriber.GetAfterReadLinesCount(), 'A handled true result must raise the after-event once.');

        // [GIVEN] The subscriber instead handles the lookup with a false result.
        ReadLinesSubscriber.SetReadLinesOverride(true, false);

        // [WHEN] Read lines using the subscriber's handled false result.
        // [THEN] False is preserved and the after-event still receives the subscriber's text once.
        Assert.IsFalse(DelivRemExtTextTransfer.ReadLines(ExtendedTextHeader, WorkDate(), ''), 'The handled false result must be preserved.');
        Assert.AreEqual(1, ReadLinesSubscriber.GetAfterReadLinesCount(), 'A handled false result must raise the after-event once.');

        // [GIVEN] The subscriber no longer handles the lookup and no matching header exists.
        ReadLinesSubscriber.SetReadLinesOverride(false, false);

        // [WHEN] Read lines using the default lookup.
        // [THEN] No text is found and the after-event is still raised once.
        Assert.IsFalse(DelivRemExtTextTransfer.ReadLines(ExtendedTextHeader, WorkDate(), ''), 'A missing header must still return false.');
        Assert.AreEqual(1, ReadLinesSubscriber.GetAfterReadLinesCount(), 'A missing header must raise the after-event once.');
        UnbindSubscription(ReadLinesSubscriber);
    end;

    internal procedure SetReadLinesOverride(OverrideDefault: Boolean; OverrideResult: Boolean)
    begin
        HandleReadLines := OverrideDefault;
        HandledReadLinesResult := OverrideResult;
        AfterReadLinesCount := 0;
    end;

    internal procedure GetAfterReadLinesCount(): Integer
    begin
        exit(AfterReadLinesCount);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"DR Ext. Text Transfer", 'OnBeforeReadLines', '', false, false)]
    local procedure OverrideReadLines(var ExtendedTextHeader: Record "Extended Text Header"; DocDate: Date; LanguageCode: Code[10]; var IsHandled: Boolean; var Result: Boolean; var TempExtendedTextLine: Record "Extended Text Line" temporary)
    begin
        if not HandleReadLines then
            exit;

        IsHandled := true;
        Result := HandledReadLinesResult;
        TempExtendedTextLine.DeleteAll();
        TempExtendedTextLine.Init();
        TempExtendedTextLine."Line No." := 10000;
        TempExtendedTextLine.Text := SubscriberTextLbl;
        TempExtendedTextLine.Insert();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"DR Ext. Text Transfer", 'OnAfterReadLines', '', false, false)]
    local procedure ObserveAfterReadLines(var TempExtendedTextLine: Record "Extended Text Line" temporary; var ExtendedTextHeader: Record "Extended Text Header"; LanguageCode: Code[10])
    begin
        AfterReadLinesCount += 1;
        if HandleReadLines then begin
            Assert.AreEqual(1, TempExtendedTextLine.Count(), 'The after-event must receive the subscriber-provided text.');
            TempExtendedTextLine.FindFirst();
            TempExtendedTextLine.TestField(Text, SubscriberTextLbl);
        end;
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure RemindPromisedReceiptDate()
    var
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        PurchaseLine: Record "Purchase Line";
        DeliveryReminderTerm: Record "Purch. Deliv. Rem. Term";
        DeliveryReminderLevel: Record "Purch. Deliv. Rem. Level";
        CreateDeliveryReminder: Codeunit "Create Purch. Deliv. Rem.";
    begin
        // [SCENARIO] A purchase line is not eligible for a reminder before its promised receipt date.
        DRTestLibrary.Initialize();

        // [GIVEN] An outstanding item purchase order line with a promised receipt date one day after the work date.
        UpdatePurchasesPayablesSetup(PurchasesPayablesSetup."Default Del. Rem. Date DR"::"Promised Receipt Date");

        CreatePurchaseOrderLine(PurchaseLine);
        PurchaseLine.Validate("Promised Receipt Date", CalcDate('<1D>', WorkDate()));
        PurchaseLine.Modify(true);

        // [WHEN] Evaluate reminder eligibility on the work date.
        // [THEN] The purchase line is not eligible.
        Assert.IsFalse(CreateDeliveryReminder.Remind(PurchaseLine, DeliveryReminderTerm, DeliveryReminderLevel, WorkDate()), FalseValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure RemindExpectedReceiptDate()
    var
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        PurchaseLine: Record "Purchase Line";
        DeliveryReminderTerm: Record "Purch. Deliv. Rem. Term";
        DeliveryReminderLevel: Record "Purch. Deliv. Rem. Level";
        CreateDeliveryReminder: Codeunit "Create Purch. Deliv. Rem.";
    begin
        // [SCENARIO] A purchase line is not eligible for a reminder before its expected receipt date.
        DRTestLibrary.Initialize();

        // [GIVEN] An outstanding item purchase order line with an expected receipt date one day after the work date.
        UpdatePurchasesPayablesSetup(PurchasesPayablesSetup."Default Del. Rem. Date DR"::"Expected Receipt Date");

        CreatePurchaseOrderLine(PurchaseLine);
        PurchaseLine.Validate("Expected Receipt Date", CalcDate('<1D>', WorkDate()));
        PurchaseLine.Modify(true);

        // [WHEN] Evaluate reminder eligibility on the work date.
        // [THEN] The purchase line is not eligible.
        Assert.IsFalse(CreateDeliveryReminder.Remind(PurchaseLine, DeliveryReminderTerm, DeliveryReminderLevel, WorkDate()), FalseValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure RemindWithoutDate()
    var
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        PurchaseLine: Record "Purchase Line";
        DeliveryReminderTerm: Record "Purch. Deliv. Rem. Term";
        DeliveryReminderLevel: Record "Purch. Deliv. Rem. Level";
        CreateDeliveryReminder: Codeunit "Create Purch. Deliv. Rem.";
    begin
        // [SCENARIO] A purchase line without the configured receipt date is not eligible for a reminder.
        DRTestLibrary.Initialize();

        // [GIVEN] An outstanding item purchase order line without the expected receipt date used for reminders.
        UpdatePurchasesPayablesSetup(PurchasesPayablesSetup."Default Del. Rem. Date DR"::"Expected Receipt Date");
        CreatePurchaseOrderLine(PurchaseLine);
        // Date validation recalculates a receipt date, so clear it directly for this missing-date scenario.
        PurchaseLine."Expected Receipt Date" := 0D;
        PurchaseLine.Modify(true);

        // [WHEN] Evaluate reminder eligibility on the work date.
        // [THEN] The undated purchase line is not eligible.
        Assert.IsFalse(CreateDeliveryReminder.Remind(PurchaseLine, DeliveryReminderTerm, DeliveryReminderLevel, WorkDate()), FalseValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure RemindWithoutOutstandingQty()
    var
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        PurchaseLine: Record "Purchase Line";
        DeliveryReminderTerm: Record "Purch. Deliv. Rem. Term";
        DeliveryReminderLevel: Record "Purch. Deliv. Rem. Level";
        CreateDeliveryReminder: Codeunit "Create Purch. Deliv. Rem.";
    begin
        // [SCENARIO] A purchase line with no outstanding quantity is not eligible for a reminder.
        DRTestLibrary.Initialize();

        // [GIVEN] An item purchase order line with a promised receipt date on the work date and zero quantity.
        UpdatePurchasesPayablesSetup(PurchasesPayablesSetup."Default Del. Rem. Date DR"::"Promised Receipt Date");

        CreatePurchaseOrderLine(PurchaseLine);
        PurchaseLine.Validate("Promised Receipt Date", WorkDate());
        PurchaseLine.Validate(Quantity, 0);
        PurchaseLine.Modify(true);

        // [WHEN] Evaluate reminder eligibility one day after the promised receipt date.
        // [THEN] The purchase line is not eligible because nothing remains outstanding.
        Assert.IsFalse(CreateDeliveryReminder.Remind(PurchaseLine, DeliveryReminderTerm, DeliveryReminderLevel, CalcDate('<1D>', WorkDate())), FalseValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure RemindMaxNoOfDeliveryReminder()
    var
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        PurchaseLine: Record "Purchase Line";
        DeliveryReminderTerm: Record "Purch. Deliv. Rem. Term";
        DeliveryReminderLevel: Record "Purch. Deliv. Rem. Level";
        DeliveryReminderLedgerEntry: Record "Purch. Del. Rem. Ledger Entry";
        CreateDeliveryReminder: Codeunit "Create Purch. Deliv. Rem.";
    begin
        // [SCENARIO] A purchase line cannot receive more delivery reminders than its terms allow.
        DRTestLibrary.Initialize();

        // [GIVEN] An outstanding item purchase order line with an expected receipt date on the work date.
        UpdatePurchasesPayablesSetup(PurchasesPayablesSetup."Default Del. Rem. Date DR"::"Expected Receipt Date");

        CreatePurchaseOrderLine(PurchaseLine);
        PurchaseLine.Validate("Expected Receipt Date", WorkDate());
        PurchaseLine.Modify(true);

        // [GIVEN] The terms allow one reminder, and the line already has a level-one reminder ledger entry.
        DeliveryReminderTerm."Max. No. of Delivery Reminders" := 1;
        DeliveryReminderTerm.Insert();

        DeliveryReminderLedgerEntry."Entry No." := SelectDeliveryReminderLedgerEntryNo();
        DeliveryReminderLedgerEntry."Posting Date" := WorkDate();
        DeliveryReminderLedgerEntry."Document Date" := WorkDate();
        DeliveryReminderLedgerEntry."Order No." := PurchaseLine."Document No.";
        DeliveryReminderLedgerEntry."Order Line No." := PurchaseLine."Line No.";
        DeliveryReminderLedgerEntry."Reminder Level" := 1;
        DeliveryReminderLedgerEntry.Insert();

        // [WHEN] Evaluate reminder eligibility one day after the expected receipt date.
        // [THEN] The line is not eligible for a second reminder.
        Assert.IsFalse(CreateDeliveryReminder.Remind(PurchaseLine, DeliveryReminderTerm, DeliveryReminderLevel, CalcDate('<1D>', WorkDate())), FalseValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ValidateVendorItemNoLength()
    var
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        PurchaseLine: Record "Purchase Line";
        DeliveryReminderTerm: Record "Purch. Deliv. Rem. Term";
        DeliveryReminderLevel: Record "Purch. Deliv. Rem. Level";
        CreateDeliveryReminder: Codeunit "Create Purch. Deliv. Rem.";
    begin
        // [SCENARIO 442903] Reminder eligibility accepts a vendor item number longer than 20 characters.
        DRTestLibrary.Initialize();

        // [GIVEN] An item purchase order line with a future promised receipt date and a vendor item number up to 50 characters.
        UpdatePurchasesPayablesSetup(PurchasesPayablesSetup."Default Del. Rem. Date DR"::"Promised Receipt Date");

        CreatePurchaseOrderLine(PurchaseLine);
        PurchaseLine.Validate("Promised Receipt Date", CalcDate('<1D>', WorkDate()));
        PurchaseLine.Validate("Vendor Item No.", CopyStr(LibraryRandom.RandText(50), 1, MaxStrLen(PurchaseLine."Vendor Item No.")));
        PurchaseLine.Modify(true);

        // [WHEN] Evaluate reminder eligibility with the long vendor item number.
        // [THEN] The eligibility check succeeds without an error and returns false before the promised receipt date.
        Assert.IsFalse(CreateDeliveryReminder.Remind(PurchaseLine, DeliveryReminderTerm, DeliveryReminderLevel, WorkDate()), FalseValueMsg);
    end;

    local procedure CreateCompletedReminderSetup(var ReminderTerm: Record "Purch. Deliv. Rem. Term"; var ReminderLevel: Record "Purch. Deliv. Rem. Level")
    var
        LibraryUtility: Codeunit "Library - Utility";
    begin
        ReminderLevel.DeleteAll();
        ReminderTerm.DeleteAll();
        CreateDeliveryReminderNoSeries();
        ReminderTerm.Init();
        ReminderTerm.Code := LibraryUtility.GenerateGUID();
        ReminderTerm.Insert(true);
        ReminderLevel.Init();
        ReminderLevel."Reminder Terms Code" := ReminderTerm.Code;
        ReminderLevel."No." := 1;
        ReminderLevel.Insert(true);
    end;

    local procedure CreatePurchaseOrderLine(var PurchaseLine: Record "Purchase Line")
    var
        PurchaseHeader: Record "Purchase Header";
        LibraryPurchase: Codeunit "Library - Purchase";
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, '');
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, '', 1);
    end;

    local procedure CreateIssuedDelivReminderHeader(var IssuedDelivReminderHeader: Record "Iss. Purch. Deliv. Rem. Header")
    begin
        IssuedDelivReminderHeader."No." := LibraryUTUtility.GetNewCode();
        IssuedDelivReminderHeader.Name := LibraryUTUtility.GetNewCode();
        IssuedDelivReminderHeader.Insert();
    end;

    local procedure CreateDeliveryReminderNoSeries(): Code[20]
    var
        NoSeries: Record "No. Series";
        NoSeriesLine: Record "No. Series Line";
        PurchSetup: Record "Purchases & Payables Setup";
        LibraryUtility: Codeunit "Library - Utility";
        StartingNo: Code[20];
    begin
        LibraryUtility.CreateNoSeries(NoSeries, true, false, false);
        StartingNo := LibraryUTUtility.GetNewCode();
        LibraryUtility.CreateNoSeriesLine(NoSeriesLine, NoSeries.Code, StartingNo, StartingNo);
        PurchSetup.Get();
        PurchSetup."Delivery Reminder Nos. DR" := NoSeries.Code;
        PurchSetup."Issued Del. Reminder Nos. DR" := NoSeries.Code;
        PurchSetup.Modify();
        exit(NoSeries.Code);
    end;

    local procedure CreateVendor(var Vendor: Record Vendor; Blocked: Enum "Vendor Blocked")
    var
        LibraryPurchase: Codeunit "Library - Purchase";
    begin
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate(Blocked, Blocked);
        Vendor.Modify(true);
    end;

    local procedure CreateDeliveryReminderHeader(var DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header")
    begin
        DeliveryReminderHeader."No." := LibraryUTUtility.GetNewCode();
        DeliveryReminderHeader.Name := LibraryUTUtility.GetNewCode();
        DeliveryReminderHeader.Insert();
    end;

    local procedure CreateDeliveryReminderLine(var DeliveryReminderLine: Record "Purch. Deliv. Rem. Line"; DocumentNo: Code[20]; LineNo: Integer)
    begin
        DeliveryReminderLine."Document No." := DocumentNo;
        DeliveryReminderLine."Line No." := LineNo;
        DeliveryReminderLine.Insert();
    end;

    local procedure CreateExtendedTextHeader(var ExtendedTextHeader: Record "Extended Text Header"; TableName: Enum "Extended Text Table Name"; No: Code[20]; LanguageCode: Code[10])
    begin
        ExtendedTextHeader."Table Name" := TableName;
        ExtendedTextHeader."No." := No;
        ExtendedTextHeader."Language Code" := LanguageCode;
        ExtendedTextHeader."Text No." := 1;
        ExtendedTextHeader.Insert();
    end;

    local procedure CreateExtendedTextLine(var ExtendedTextLine: Record "Extended Text Line"; TableName: Enum "Extended Text Table Name"; No: Code[20]; LanguageCode: Code[10]; TextNo: Integer)
    begin
        ExtendedTextLine."Table Name" := TableName;
        ExtendedTextLine."No." := No;
        ExtendedTextLine."Language Code" := LanguageCode;
        ExtendedTextLine."Text No." := TextNo;
        ExtendedTextLine.Insert();
    end;

    local procedure CreateGLAccount(): Code[20]
    var
        GLAccount: Record "G/L Account";
        LibraryERM: Codeunit "Library - ERM";
    begin
        LibraryERM.CreateGLAccount(GLAccount);
        GLAccount.Validate("Automatic Ext. Texts", true);
        GLAccount.Modify(true);
        exit(GLAccount."No.");
    end;

    local procedure UpdateExtendedTextHeader(var ExtendedTextHeader: Record "Extended Text Header"; AllLanguageCodes: Boolean)
    begin
        ExtendedTextHeader."Delivery Reminder DR" := true;
        ExtendedTextHeader."All Language Codes" := AllLanguageCodes;
        ExtendedTextHeader.Modify();
    end;

    local procedure UpdateDeliveryReminderHeader(var DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header"; LanguageCode: Code[10])
    begin
        DeliveryReminderHeader."Document Date" := WorkDate();
        DeliveryReminderHeader."Language Code" := LanguageCode;
        DeliveryReminderHeader.Modify();
    end;

    local procedure UpdateDeliveryReminderLine(var DeliveryReminderLine: Record "Purch. Deliv. Rem. Line"; Type: Option; No: Code[20])
    begin
        DeliveryReminderLine.Type := Type;
        DeliveryReminderLine."No." := No;
        DeliveryReminderLine.Modify();
    end;

    local procedure UpdatePurchasesPayablesSetup(DefaultDelRemDateField: Enum "Purch. Deliv. Rem. Date Type")
    var
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
    begin
        PurchasesPayablesSetup.Get();
        PurchasesPayablesSetup."Default Del. Rem. Date DR" := DefaultDelRemDateField;
        PurchasesPayablesSetup.Modify();
    end;

    local procedure SelectDeliveryReminderLedgerEntryNo(): Integer
    var
        DeliveryReminderLedgerEntry: Record "Purch. Del. Rem. Ledger Entry";
    begin
        if DeliveryReminderLedgerEntry.FindLast() then
            exit(DeliveryReminderLedgerEntry."Entry No." + 1);
        exit(1);
    end;

    [ReportHandler]
    [Scope('OnPrem')]
    procedure IssuedDeliveryReminderReportHandler(var IssuedDeliveryReminder: Report "Issued Purch. Deliv. Reminder")
    begin
        IssuedDeliveryReminder.SaveAsXml(LibraryReportDataset.GetFileName());
    end;

    [ReportHandler]
    [Scope('OnPrem')]
    procedure DeliveryReminderTestReportHandler(var DeliveryReminderTest: Report "Purch. Deliv. Rem. - Test")
    begin
        DeliveryReminderTest.SaveAsXml(LibraryReportDataset.GetFileName());
    end;
}
#endif
