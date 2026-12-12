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

codeunit 148860 "Delivery Reminder Code Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
    end;

    var
        DRTestLibrary: Codeunit "DR Test Library";
        Assert: Codeunit Assert;
        LibraryUTUtility: Codeunit "Library UT Utility";
        LibraryRandom: Codeunit "Library - Random";
        SameValueMsg: Label 'Value must be same';
        TrueValueMsg: Label 'Value must be True';
        FalseValueMsg: Label 'Value must be False';
        VendorBlockedErr: Label 'You cannot create this type of document when Vendor %1 is blocked with type %2', Comment = '%1 = Vendor number, %2 = Blocked type';
        VendorPrivacyBlockedErr: Label 'You cannot create this type of document when Vendor %1 is blocked for privacy.', Comment = '%1 = Vendor number';
        ReminderDescriptionLbl: Label 'Reminder %1', Comment = '%1 = Reminder number';

    [Test]
    [Scope('OnPrem')]
    procedure OnRunIssDeliveryRemindPrinted()
    var
        IssuedDelivReminderHeader: Record "Iss. Purch. Deliv. Rem. Header";
        OldNoPrinted: Integer;
    begin
        DRTestLibrary.Initialize();
        CreateIssuedDelivReminderHeader(IssuedDelivReminderHeader);
        OldNoPrinted := IssuedDelivReminderHeader."No. Printed";

        // The print-count codeunit commits internally, so this test cannot use AutoRollback.
        CODEUNIT.Run(CODEUNIT::"Purch. Deliv. Rem. Printed", IssuedDelivReminderHeader);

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
        DRTestLibrary.Initialize();
        CreateDeliveryReminderHeader(DeliveryReminderHeader);

        PrintDocumentComfort.PrintDeliveryReminder(DeliveryReminderHeader);

        // The test runner verifies that the registered report handler was invoked.
    end;

    [Test]
    [HandlerFunctions('IssuedDeliveryReminderReportHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure IssuedDeliveryRemindPrintOnPrintDocumentComfort()
    var
        IssuedDelivReminderHeader: Record "Iss. Purch. Deliv. Rem. Header";
        PrintDocumentComfort: Codeunit "DR Print Document";
    begin
        DRTestLibrary.Initialize();
        CreateIssuedDelivReminderHeader(IssuedDelivReminderHeader);

        PrintDocumentComfort.IssuedDeliveryRemindPrint(IssuedDelivReminderHeader, false);

        // The test runner verifies that the registered report handler was invoked.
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
        DRTestLibrary.Initialize();
        CreateDeliveryReminderHeader(DeliveryReminderHeader);

        FormatAdressComfort.DelifRemindVend(AddrArray, DeliveryReminderHeader);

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
        DRTestLibrary.Initialize();
        CreateIssuedDelivReminderHeader(IssuedDelivReminderHeader);

        FormatAdressComfort.IssDelivRemindVend(AddrArray, IssuedDelivReminderHeader);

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
        DRTestLibrary.Initialize();
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        CreateDeliveryReminderLine(DeliveryReminderLine, DeliveryReminderHeader."No.", 1);

        DelivRemExtTextTransfer.ReminderCheckIfAnyExtText(DeliveryReminderLine, false);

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
        DRTestLibrary.Initialize();
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        CreateDeliveryReminderLine(DeliveryReminderLine, DeliveryReminderHeader."No.", 1);
        CreateDeliveryReminderLine(DeliveryReminderLine2, DeliveryReminderHeader."No.", 2);
        DeliveryReminderLine2."Attached to Line No." := DeliveryReminderLine."Line No.";
        DeliveryReminderLine2.Modify();

        DelivRemExtTextTransfer.ReminderCheckIfAnyExtText(DeliveryReminderLine, false);

        Assert.IsTrue(DelivRemExtTextTransfer.MakeUpdate(), TrueValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ReminderCheckIfAnyExtTextWithTypeItemDelivRemExtTextTransfer()
    var
        DeliveryReminderLine: Record "Purch. Deliv. Rem. Line";
    begin
        DRTestLibrary.Initialize();
        ReminderCheckIfAnyExtTextOnDelivRemExtTextTransfer(DeliveryReminderLine.Type::Item, LibraryUTUtility.GetNewCode(), true);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ReminderCheckIfAnyExtTextWithTypeBlankDelivRemExtTextTransfer()
    var
        DeliveryReminderLine: Record "Purch. Deliv. Rem. Line";
    begin
        DRTestLibrary.Initialize();
        ReminderCheckIfAnyExtTextOnDelivRemExtTextTransfer(DeliveryReminderLine.Type::" ", '', false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ReminderCheckIfAnyExtTextWithTypeGLAccountDelivRemExtTextTransfer()
    var
        DeliveryReminderLine: Record "Purch. Deliv. Rem. Line";
    begin
        DRTestLibrary.Initialize();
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
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        UpdateDeliveryReminderHeader(DeliveryReminderHeader, 'ENU');
        CreateDeliveryReminderLine(DeliveryReminderLine, DeliveryReminderHeader."No.", 1);
        UpdateDeliveryReminderLine(DeliveryReminderLine, Type, No);
        CreateExtendedTextHeader(ExtendedTextHeader, "Extended Text Table Name".FromInteger(DeliveryReminderLine.Type), DeliveryReminderLine."No.", 'ENU');
        UpdateExtendedTextHeader(ExtendedTextHeader, true);

        CreateExtendedTextLine(ExtendedTextLine, ExtendedTextHeader."Table Name", ExtendedTextHeader."No.", ExtendedTextHeader."Language Code", ExtendedTextHeader."Text No.");

        Assert.IsTrue(DelivRemExtTextTransfer.ReminderCheckIfAnyExtText(DeliveryReminderLine, AutoCheckExtendedTextHeader), TrueValueMsg);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ReadLinesWithoutReminderLanguageCodeOnDelivRemExtTextTransfer()
    begin
        DRTestLibrary.Initialize();
        ReadLinesOnDelivRemExtTextTransfer('', 'ENU');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ReadLinesWithReminderLanguageCodeOnDelivRemExtTextTransfer()
    begin
        DRTestLibrary.Initialize();
        ReadLinesOnDelivRemExtTextTransfer('ENU', '');
    end;

    local procedure ReadLinesOnDelivRemExtTextTransfer(ReminderLanguageCode: Code[10]; ExtendedTextLanguageCode: Code[10])
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        DeliveryReminderLine: Record "Purch. Deliv. Rem. Line";
        ExtendedTextHeader: Record "Extended Text Header";
        DelivRemExtTextTransfer: Codeunit "DR Ext. Text Transfer";
    begin
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        UpdateDeliveryReminderHeader(DeliveryReminderHeader, ReminderLanguageCode);
        CreateDeliveryReminderLine(DeliveryReminderLine, DeliveryReminderHeader."No.", 1);
        UpdateDeliveryReminderLine(DeliveryReminderLine, DeliveryReminderLine.Type::" ", LibraryUTUtility.GetNewCode());
        CreateExtendedTextHeader(ExtendedTextHeader, "Extended Text table Name".FromInteger(DeliveryReminderLine.Type), DeliveryReminderLine."No.", ExtendedTextLanguageCode);
        UpdateExtendedTextHeader(ExtendedTextHeader, false);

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
    begin
        DRTestLibrary.Initialize();
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        UpdateDeliveryReminderHeader(DeliveryReminderHeader, 'ENU');
        CreateDeliveryReminderLine(DeliveryReminderLine, DeliveryReminderHeader."No.", 1);
        UpdateDeliveryReminderLine(DeliveryReminderLine, DeliveryReminderLine.Type::Item, LibraryUTUtility.GetNewCode());
        CreateExtendedTextHeader(ExtendedTextHeader, "Extended Text Table Name".FromInteger(DeliveryReminderLine.Type), DeliveryReminderLine."No.", 'ENU');
        UpdateExtendedTextHeader(ExtendedTextHeader, true);
        CreateExtendedTextLine(ExtendedTextLine, ExtendedTextHeader."Table Name", ExtendedTextHeader."No.", ExtendedTextHeader."Language Code", ExtendedTextHeader."Text No.");
        ExtendedTextLine.Text := 'Extended Text Line Text';
        ExtendedTextLine.Modify();
        DelivRemExtTextTransfer.ReminderCheckIfAnyExtText(DeliveryReminderLine, true);

        DelivRemExtTextTransfer.DelivReminInsertExtendedText(DeliveryReminderLine);

        DeliveryReminderLine.SetRange("Document No.", DeliveryReminderHeader."No.");
        DeliveryReminderLine.SetRange("Attached to Line No.", DeliveryReminderLine."Line No.");
        DeliveryReminderLine.FindFirst();
        DeliveryReminderLine.TestField(Description, ExtendedTextLine.Text);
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
        DRTestLibrary.Initialize();

        UpdatePurchasesPayablesSetup(PurchasesPayablesSetup."Default Del. Rem. Date DR"::"Promised Receipt Date");

        PurchaseLine."Promised Receipt Date" := CalcDate('<1D>', WorkDate());
        PurchaseLine.Insert();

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
        DRTestLibrary.Initialize();

        UpdatePurchasesPayablesSetup(PurchasesPayablesSetup."Default Del. Rem. Date DR"::"Expected Receipt Date");

        PurchaseLine."Expected Receipt Date" := CalcDate('<1D>', WorkDate());
        PurchaseLine.Insert();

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
        DRTestLibrary.Initialize();

        UpdatePurchasesPayablesSetup(PurchasesPayablesSetup."Default Del. Rem. Date DR"::"Expected Receipt Date");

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
        DRTestLibrary.Initialize();

        UpdatePurchasesPayablesSetup(PurchasesPayablesSetup."Default Del. Rem. Date DR"::"Promised Receipt Date");

        PurchaseLine."Promised Receipt Date" := WorkDate();
        PurchaseLine."Outstanding Quantity" := 0;
        PurchaseLine.Insert();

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
        DRTestLibrary.Initialize();

        UpdatePurchasesPayablesSetup(PurchasesPayablesSetup."Default Del. Rem. Date DR"::"Expected Receipt Date");

        PurchaseLine."Document No." := LibraryUTUtility.GetNewCode();
        PurchaseLine."Line No." := 1;
        PurchaseLine."Expected Receipt Date" := WorkDate();
        PurchaseLine."Outstanding Quantity" := 1;
        PurchaseLine.Insert();

        DeliveryReminderTerm."Max. No. of Delivery Reminders" := 1;
        DeliveryReminderTerm.Insert();

        DeliveryReminderLedgerEntry."Entry No." := SelectDeliveryReminderLedgerEntryNo();
        DeliveryReminderLedgerEntry."Posting Date" := WorkDate();
        DeliveryReminderLedgerEntry."Document Date" := WorkDate();
        DeliveryReminderLedgerEntry."Order No." := PurchaseLine."Document No.";
        DeliveryReminderLedgerEntry."Order Line No." := PurchaseLine."Line No.";
        DeliveryReminderLedgerEntry."Reminder Level" := 1;
        DeliveryReminderLedgerEntry.Insert();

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
        DRTestLibrary.Initialize();
        // [SCENARIO 442903] Reminder eligibility accepts a vendor item number longer than 20 characters.

        // [GIVEN] A purchase line with a promised receipt date after the work date.
        UpdatePurchasesPayablesSetup(PurchasesPayablesSetup."Default Del. Rem. Date DR"::"Promised Receipt Date");

        PurchaseLine."Promised Receipt Date" := CalcDate('<1D>', WorkDate());
        // [WHEN] A vendor item number up to 50 characters is assigned.
        PurchaseLine."Vendor Item No." := CopyStr(LibraryRandom.RandText(50), 1, MaxStrLen(PurchaseLine."Vendor Item No."));
        PurchaseLine.Insert();

        // [THEN] The eligibility check succeeds without an error and returns false before the promised receipt date.
        Assert.IsFalse(CreateDeliveryReminder.Remind(PurchaseLine, DeliveryReminderTerm, DeliveryReminderLevel, WorkDate()), FalseValueMsg);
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
    begin
        Vendor.Init();
        Vendor."No." := LibraryUTUtility.GetNewCode();
        Vendor.Name := LibraryUTUtility.GetNewCode();
        Vendor.Blocked := Blocked;
        Vendor.Insert();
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
    begin
        GLAccount."No." := LibraryUTUtility.GetNewCode();
        GLAccount.Insert();
        GLAccount."Automatic Ext. Texts" := true;
        GLAccount.Modify();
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
    end;

    [ReportHandler]
    [Scope('OnPrem')]
    procedure DeliveryReminderTestReportHandler(var DeliveryReminderTest: Report "Purch. Deliv. Rem. - Test")
    begin
    end;
}
#endif
