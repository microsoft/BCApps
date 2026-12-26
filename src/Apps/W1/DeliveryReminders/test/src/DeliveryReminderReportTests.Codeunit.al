#if CLEAN30
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;

// [FEATURE] [Purchases] [Delivery Reminder] [Reports]
codeunit 148862 "Delivery Reminder Report Tests"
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
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryReportDataset: Codeunit "Library - Report Dataset";
        ReminderNo: Code[20];
        RecordNotFoundErr: Label '%1 %2 does not exist.', Comment = '%1 = Table caption, %2 = Record number';
        FieldValueErr: Label '%1 must be %2.', Comment = '%1 = Field caption, %2 = Expected field value';
        ZeroQuantityErr: Label '%1 has to be 0.', Comment = '%1 = Quantity field caption';
        ValueSpecifiedErr: Label '%1 must be specified.', Comment = '%1 = Field caption';
        AllowedRangeErr: Label '%1 is not within your allowed range of posting dates.', Comment = '%1 = Posting date field caption';
        DelivRemindersCreatedMsg: Label '%1 Delivery Reminders had been created.', Comment = '%1 = Number of reminders created';

    [Test]
    [HandlerFunctions('NoDeliveryRemindersCreatedMessageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure CreateReminderSkipsOrderWithoutVendor()
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        // [SCENARIO] The creation report skips an order without a vendor instead of looking up a blank vendor number.
        DRTestLibrary.Initialize();

        // [GIVEN] A purchase order without a vendor.
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Order;
        PurchaseHeader."No." := LibraryUTUtility.GetNewCode();
        PurchaseHeader.Insert();
        PurchaseHeader.SetRecFilter();

        // [WHEN] Run reminder creation for the order.
        Report.Run(Report::"Create Purch. Deliv. Rem.", false, false, PurchaseHeader);

        // [THEN] The message handler verifies successful completion with zero reminders created.
    end;

    [Test]
    [HandlerFunctions('NoDeliveryRemindersCreatedMessageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure CreateReminderSkipsVendorWithoutTerms()
    var
        PurchaseHeader: Record "Purchase Header";
        Vendor: Record Vendor;
    begin
        // [SCENARIO] The creation report skips a vendor without reminder terms instead of looking up a blank terms code.
        DRTestLibrary.Initialize();

        // [GIVEN] A purchase order whose vendor has no delivery reminder terms.
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate("Delivery Reminder Terms DR", '');
        Vendor.Modify(true);
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Order;
        PurchaseHeader."No." := LibraryUTUtility.GetNewCode();
        PurchaseHeader."Buy-from Vendor No." := Vendor."No.";
        PurchaseHeader.Insert();
        PurchaseHeader.SetRecFilter();

        // [WHEN] Run reminder creation for the order.
        Report.Run(Report::"Create Purch. Deliv. Rem.", false, false, PurchaseHeader);

        // [THEN] The message handler verifies successful completion with zero reminders created.
    end;

    [Test]
    [HandlerFunctions('DeliveryReminderTestRequestPageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure DeliveryReminderTestOnAfterGetRecordDeliveryReminderHeaderWarning()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
    begin
        // [SCENARIO] The test report warns when mandatory delivery reminder header fields are missing.
        DRTestLibrary.Initialize();

        // [GIVEN] A delivery reminder header without a vendor, posting date or document date.
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        ReminderNo := DeliveryReminderHeader."No.";  // Assign Global variable for Request Page Handler.

        // [WHEN] Run the delivery reminder test report.
        REPORT.Run(REPORT::"Purch. Deliv. Rem. - Test");

        // [THEN] The dataset contains warnings for all three missing fields.
        LibraryReportDataset.LoadDataSetFile();
        LibraryReportDataset.AssertElementWithValueExists('ErrorText_Number_', StrSubstNo(ValueSpecifiedErr, DeliveryReminderHeader.FieldCaption("Vendor No.")));
        LibraryReportDataset.AssertElementWithValueExists('ErrorText_Number_', StrSubstNo(ValueSpecifiedErr, DeliveryReminderHeader.FieldCaption("Posting Date")));
        LibraryReportDataset.AssertElementWithValueExists('ErrorText_Number_', StrSubstNo(ValueSpecifiedErr, DeliveryReminderHeader.FieldCaption("Document Date")));
    end;

    [Test]
    [HandlerFunctions('DeliveryReminderTestRequestPageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure DeliveryReminderTestOnAfterGetRecordDeliveryReminderHeaderVendorWarning()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        Vendor: Record Vendor;
    begin
        // [SCENARIO] The test report warns when the delivery reminder vendor does not exist.
        DRTestLibrary.Initialize();

        // [GIVEN] A delivery reminder header referencing a nonexistent vendor.
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        DeliveryReminderHeader."Vendor No." := LibraryUTUtility.GetNewCode();
        DeliveryReminderHeader.Modify();
        ReminderNo := DeliveryReminderHeader."No.";  // Assign Global variable for Request Page Handler.

        // [WHEN] Run the delivery reminder test report.
        REPORT.Run(REPORT::"Purch. Deliv. Rem. - Test");

        // [THEN] The dataset contains a warning identifying the nonexistent vendor.
        LibraryReportDataset.LoadDataSetFile();
        LibraryReportDataset.AssertElementWithValueExists('ErrorText_Number_',
          StrSubstNo(RecordNotFoundErr, Vendor.TableCaption(), DeliveryReminderHeader."Vendor No."));
    end;

    [Test]
    [HandlerFunctions('DeliveryReminderTestRequestPageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure DeliveryReminderTestOnAfterGetRecordDeliveryReminderHeaderCurrencyWarning()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        Vendor: Record Vendor;
    begin
        // [SCENARIO] The test report warns when the reminder currency differs from the vendor currency.
        DRTestLibrary.Initialize();

        // [GIVEN] A vendor using local currency and a delivery reminder header using EUR.
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate("Currency Code", '');
        Vendor.Modify(true);

        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        DeliveryReminderHeader."Vendor No." := Vendor."No.";
        DeliveryReminderHeader."Currency Code" := 'EUR';
        DeliveryReminderHeader.Modify();
        ReminderNo := DeliveryReminderHeader."No.";  // Assign Global variable for Request Page Handler.

        // [WHEN] Run the delivery reminder test report.
        REPORT.Run(REPORT::"Purch. Deliv. Rem. - Test");

        // [THEN] The dataset contains a warning specifying the expected vendor currency.
        LibraryReportDataset.LoadDataSetFile();
        LibraryReportDataset.AssertElementWithValueExists('ErrorText_Number_',
          StrSubstNo(FieldValueErr, DeliveryReminderHeader.FieldCaption("Currency Code"), Vendor."Currency Code"));
    end;

    [Test]
    [HandlerFunctions('DeliveryReminderTestRequestPageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure DeliveryReminderTestOnAfterGetRecordDeliveryReminderHeaderAllowPostingFromWarning()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        // [SCENARIO] The test report warns when the reminder posting date precedes the allowed posting period.
        DRTestLibrary.Initialize();

        // [GIVEN] A reminder dated on the work date and an allowed posting period starting one day later.
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."Allow Posting From" := CalcDate('<1D>', WorkDate());
        GeneralLedgerSetup.Modify();

        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        DeliveryReminderHeader."Posting Date" := WorkDate();
        DeliveryReminderHeader.Modify();
        ReminderNo := DeliveryReminderHeader."No.";  // Assign Global variable for Request Page Handler.

        // [WHEN] Run the delivery reminder test report.
        REPORT.Run(REPORT::"Purch. Deliv. Rem. - Test");

        // [THEN] The dataset contains a warning that the posting date is outside the allowed period.
        LibraryReportDataset.LoadDataSetFile();
        LibraryReportDataset.AssertElementWithValueExists('ErrorText_Number_',
          StrSubstNo(AllowedRangeErr, DeliveryReminderHeader.FieldCaption("Posting Date")));
    end;

    [Test]
    [HandlerFunctions('DeliveryReminderTestRequestPageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure DeliveryReminderTestOnAfterGetRecordDeliveryReminderHeaderAllowPostingToWarning()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        // [SCENARIO] The test report warns when the reminder posting date follows the allowed posting period.
        DRTestLibrary.Initialize();

        // [GIVEN] An allowed posting period ending on the work date and a reminder dated one day later.
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."Allow Posting To" := WorkDate();
        GeneralLedgerSetup.Modify();

        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        DeliveryReminderHeader."Posting Date" := CalcDate('<1D>', GeneralLedgerSetup."Allow Posting To");
        DeliveryReminderHeader.Modify();
        ReminderNo := DeliveryReminderHeader."No.";  // Assign Global variable for Request Page Handler.

        // [WHEN] Run the delivery reminder test report.
        REPORT.Run(REPORT::"Purch. Deliv. Rem. - Test");

        // [THEN] The dataset contains a warning that the posting date is outside the allowed period.
        LibraryReportDataset.LoadDataSetFile();
        LibraryReportDataset.AssertElementWithValueExists('ErrorText_Number_',
          StrSubstNo(AllowedRangeErr, DeliveryReminderHeader.FieldCaption("Posting Date")));
    end;

    [Test]
    [HandlerFunctions('DeliveryReminderTestRequestPageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure DeliveryReminderTestOnAfterGetRecordDeliveryReminderLineQuantityWarning()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        DeliveryReminderLine: Record "Purch. Deliv. Rem. Line";
        DeliveryReminderLine2: Record "Purch. Deliv. Rem. Line";
    begin
        // [SCENARIO] The test report warns when a blank-type delivery reminder line has a nonzero quantity.
        DRTestLibrary.Initialize();

        // [GIVEN] A reminder containing a blank-type line with quantity one and an item line.
        CreateDeliveryReminderHeader(DeliveryReminderHeader);

        CreateDeliveryReminderLine(DeliveryReminderLine, DeliveryReminderHeader."No.", 1);
        DeliveryReminderLine.Type := DeliveryReminderLine.Type::" ";
        DeliveryReminderLine.Quantity := 1;
        DeliveryReminderLine.Modify();

        CreateDeliveryReminderLine(DeliveryReminderLine2, DeliveryReminderHeader."No.", 2);  // Line required for Generating warning.
        DeliveryReminderLine2.Type := DeliveryReminderLine2.Type::Item;
        DeliveryReminderLine2.Modify();
        ReminderNo := DeliveryReminderHeader."No.";  // Assign Global variable for Request Page Handler.

        // [WHEN] Run the delivery reminder test report.
        REPORT.Run(REPORT::"Purch. Deliv. Rem. - Test");

        // [THEN] The dataset contains a warning that the blank-type line quantity must be zero.
        LibraryReportDataset.LoadDataSetFile();
        LibraryReportDataset.AssertElementWithValueExists('ErrorText_Number__Control97',
          StrSubstNo(ZeroQuantityErr, DeliveryReminderLine.FieldCaption(Quantity)));
    end;

    [Test]
    [HandlerFunctions('DeliveryReminderTestRequestPageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure DeliveryReminderTestOnAfterGetRecordDeliveryReminderLinePurchaseOrderWarning()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        DeliveryReminderLine: Record "Purch. Deliv. Rem. Line";
    begin
        // [SCENARIO] The test report warns when a delivery reminder item line has no valid purchase order line.
        DRTestLibrary.Initialize();

        // [GIVEN] A delivery reminder item line referencing a nonexistent purchase order line.
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        CreateDeliveryReminderLine(DeliveryReminderLine, DeliveryReminderHeader."No.", 1);
        DeliveryReminderLine.Type := DeliveryReminderLine.Type::Item;
        DeliveryReminderLine."Order No." := LibraryUTUtility.GetNewCode();
        DeliveryReminderLine."Order Line No." := 1;
        DeliveryReminderLine."No." := LibraryUTUtility.GetNewCode();
        DeliveryReminderLine.Description := 'Description';
        DeliveryReminderLine.Modify();
        ReminderNo := DeliveryReminderHeader."No.";  // Assign Global variable for Request Page Handler.

        // [WHEN] Run the delivery reminder test report.
        REPORT.Run(REPORT::"Purch. Deliv. Rem. - Test");

        // [THEN] The dataset identifies the reminder and contains a warning about the invalid purchase order line.
        LibraryReportDataset.LoadDataSetFile();
        LibraryReportDataset.AssertElementWithValueExists('Delivery_Reminder_Header_No_', DeliveryReminderHeader."No.");
        LibraryReportDataset.AssertElementWithValueExists('ErrorText_Number__Control97', 'Delivery Reminder Line has no valid Purch. Order Line');
    end;

    [Test]
    [HandlerFunctions('DeliveryReminderSelectionRequestPageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure TestReportAcceptsRepeatedPurchaseOrderReferences()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        DeliveryReminderLine: Record "Purch. Deliv. Rem. Line";
    begin
        // [SCENARIO] Two reminder lines may reference the same existing purchase order line without a warning.
        DRTestLibrary.Initialize();

        // [GIVEN] A real item purchase order and two reminder lines referencing its line.
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, '');
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, '', 1);
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        CreateReminderLineForPurchaseLine(DeliveryReminderLine, DeliveryReminderHeader."No.", 1, PurchaseLine);
        CreateReminderLineForPurchaseLine(DeliveryReminderLine, DeliveryReminderHeader."No.", 2, PurchaseLine);
        DeliveryReminderHeader.SetRecFilter();

        // [WHEN] Generate the test report for the reminder.
        Report.Run(Report::"Purch. Deliv. Rem. - Test", true, false, DeliveryReminderHeader);

        // [THEN] Both reminder lines are present without an invalid purchase order line warning.
        LibraryReportDataset.LoadDataSetFile();
        LibraryReportDataset.AssertElementWithValueExists('Delivery_Reminder_Line_Line_No_', 1);
        LibraryReportDataset.AssertElementWithValueExists('Delivery_Reminder_Line_Line_No_', 2);
        LibraryReportDataset.AssertElementWithValueNotExist(
            'ErrorText_Number__Control97', 'Delivery Reminder Line has no valid Purch. Order Line');
    end;

    [Test]
    [HandlerFunctions('DeliveryReminderSelectionRequestPageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure TestReportChecksPurchaseReferencesForEachReminder()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchaseQuoteHeader: Record "Purchase Header";
        PurchaseQuoteLine: Record "Purchase Line";
        FirstReminderHeader: Record "Purch. Deliv. Rem. Header";
        SecondReminderHeader: Record "Purch. Deliv. Rem. Header";
        DeliveryReminderLine: Record "Purch. Deliv. Rem. Line";
        LibraryUtility: Codeunit "Library - Utility";
        ReminderNoPrefix: Code[10];
    begin
        // [SCENARIO] Each reminder has its own existence checks, and a purchase quote line cannot satisfy an order reference.
        DRTestLibrary.Initialize();

        // [GIVEN] A real item order and a quote with a distinct document number.
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, '');
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, '', 1);
        LibraryPurchase.CreatePurchHeaderWithDocNo(
            PurchaseQuoteHeader, PurchaseQuoteHeader."Document Type"::Quote,
            PurchaseHeader."Buy-from Vendor No.", LibraryUtility.GenerateGUID());
        LibraryPurchase.CreatePurchaseLine(PurchaseQuoteLine, PurchaseQuoteHeader, PurchaseQuoteLine.Type::Item, PurchaseLine."No.", 1);

        // [GIVEN] Ordered reminders sharing line number one: the first references the order, the second only the quote.
        ReminderNoPrefix := LibraryUtility.GenerateGUID();
        FirstReminderHeader."No." := ReminderNoPrefix + '1';
        FirstReminderHeader.Insert();
        SecondReminderHeader."No." := ReminderNoPrefix + '2';
        SecondReminderHeader.Insert();
        CreateReminderLineForPurchaseLine(DeliveryReminderLine, FirstReminderHeader."No.", 1, PurchaseLine);
        CreateReminderLineForPurchaseLine(DeliveryReminderLine, SecondReminderHeader."No.", 1, PurchaseQuoteLine);
        FirstReminderHeader.SetFilter("No.", '%1|%2', FirstReminderHeader."No.", SecondReminderHeader."No.");

        // [WHEN] Generate one test report over both reminders.
        Report.Run(Report::"Purch. Deliv. Rem. - Test", true, false, FirstReminderHeader);

        // [THEN] Both reminders are included, and the second still warns about its missing purchase order line.
        LibraryReportDataset.LoadDataSetFile();
        LibraryReportDataset.AssertElementWithValueExists('Delivery_Reminder_Header_No_', FirstReminderHeader."No.");
        LibraryReportDataset.AssertElementWithValueExists('Delivery_Reminder_Header_No_', SecondReminderHeader."No.");
        LibraryReportDataset.AssertElementWithValueExists(
            'ErrorText_Number__Control97', 'Delivery Reminder Line has no valid Purch. Order Line');
    end;

    [Test]
    [HandlerFunctions('IssuedDeliveryReminderRequestPageHandler')]
    [Scope('OnPrem')]
    procedure IssuedDeliveryReminder()
    var
        IssuedDelivReminderHeader: Record "Iss. Purch. Deliv. Rem. Header";
        IssuedDelivReminderLine: Record "Iss. Purch. Deliv. Rem. Line";
        IssuedDelivReminderLine2: Record "Iss. Purch. Deliv. Rem. Line";
    begin
        // [SCENARIO] The issued reminder report includes header details and both blank-type and item lines.
        DRTestLibrary.Initialize();

        // [GIVEN] An issued reminder with a blank-type line and an item line with distinct descriptions.
        CreateIssuedDelivReminderHeader(IssuedDelivReminderHeader);

        CreateIssuedDelivReminderLine(IssuedDelivReminderLine, IssuedDelivReminderHeader."No.", 1);
        IssuedDelivReminderLine.Type := IssuedDelivReminderLine.Type::" ";
        IssuedDelivReminderLine.Description := 'ReminderLine1Description';
        IssuedDelivReminderLine.Modify();

        CreateIssuedDelivReminderLine(IssuedDelivReminderLine2, IssuedDelivReminderHeader."No.", 2);
        IssuedDelivReminderLine2.Type := IssuedDelivReminderLine.Type::Item;
        IssuedDelivReminderLine2."No." := LibraryUTUtility.GetNewCode();
        IssuedDelivReminderLine2.Description := 'ReminderLine2Description';
        IssuedDelivReminderLine2.Modify();

        Commit();  // commit required due to Function OnRun on Codeunit 11803 -Iss. Delivery Remind. printed.
        ReminderNo := IssuedDelivReminderHeader."No.";  // Assign Global variable for Request Page Handler.

        // [WHEN] Run the issued delivery reminder report.
        REPORT.Run(REPORT::"Issued Purch. Deliv. Reminder");

        // [THEN] The dataset contains the header number, both line descriptions and the item number.
        LibraryReportDataset.LoadDataSetFile();
        LibraryReportDataset.AssertElementWithValueExists('Issued_Deliv__Reminder_Header_No_', IssuedDelivReminderHeader."No.");
        LibraryReportDataset.AssertElementWithValueExists('Issued_Deliv__Reminder_Line_Description', IssuedDelivReminderLine.Description);
        LibraryReportDataset.AssertElementWithValueExists('Issued_Deliv__Reminder_Line__No__', IssuedDelivReminderLine2."No.");
        LibraryReportDataset.AssertElementWithValueExists('Issued_Deliv__Reminder_Line_Description', IssuedDelivReminderLine2.Description);
    end;

    [Test]
    [HandlerFunctions('IssueDeliveryReminderRequestPageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure IssueDeliveryReminderOnPreReportError()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
    begin
        // [SCENARIO] Issuing a reminder requires a posting date when replacing the posting date is requested.
        DRTestLibrary.Initialize();

        // [GIVEN] A delivery reminder header.
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        ReminderNo := DeliveryReminderHeader."No.";  // Assign Global variable for Request Page Handler.

        // [WHEN] Run the issue report with Replace Posting Date selected and no replacement posting date.
        asserterror REPORT.Run(REPORT::"Issue Purch. Deliv. Rem.");

        // [THEN] An error requests the posting date.
        Assert.ExpectedError('Please enter the posting date.');
    end;

    [Test]
    [HandlerFunctions('IssueDeliveryReminderPrintDocRequestPageHandler,IssuedDeliveryReminderReportHandler')]
    [Scope('OnPrem')]
    procedure IssueDeliveryReminderPrintDocOnRequestPage()
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        DeliveryReminderLine: Record "Purch. Deliv. Rem. Line";
        IssuedDelivReminderHeader: Record "Iss. Purch. Deliv. Rem. Header";
        IssuedDelivReminderLine: Record "Iss. Purch. Deliv. Rem. Line";
    begin
        // [SCENARIO] Issuing a reminder with printing selected creates the issued document and invokes its report.
        DRTestLibrary.Initialize();

        // [GIVEN] A delivery reminder header with posting dates, a vendor and an item line with quantity one.
        CreateDeliveryReminderHeader(DeliveryReminderHeader);
        DeliveryReminderHeader."Vendor No." := LibraryUTUtility.GetNewCode();
        DeliveryReminderHeader."Posting Date" := WorkDate();
        DeliveryReminderHeader."Document Date" := WorkDate();
        DeliveryReminderHeader.Modify();
        ReminderNo := DeliveryReminderHeader."No.";  // Assign Global variable for Request Page Handler.

        CreateDeliveryReminderLine(DeliveryReminderLine, DeliveryReminderHeader."No.", 1);
        DeliveryReminderLine."Order No." := LibraryUTUtility.GetNewCode();
        DeliveryReminderLine."Order Line No." := 1;
        DeliveryReminderLine.Type := DeliveryReminderLine.Type::Item;
        DeliveryReminderLine."No." := LibraryUTUtility.GetNewCode();
        DeliveryReminderLine.Quantity := 1;
        DeliveryReminderLine.Modify();

        Commit();  // commit required due to Function OnPostReport on Report 11803 - Issue Delivery Reminder.

        // [WHEN] Run the issue delivery reminder report with Print selected.
        REPORT.Run(REPORT::"Issue Purch. Deliv. Rem.");

        // [THEN] The print report handler is invoked and the issued header and item line match the reminder.
        IssuedDelivReminderHeader.SetRange("Vendor No.", DeliveryReminderHeader."Vendor No.");
        IssuedDelivReminderHeader.FindFirst();
        IssuedDelivReminderHeader.TestField("Pre-Assigned No.", DeliveryReminderHeader."No.");

        IssuedDelivReminderLine.Get(IssuedDelivReminderHeader."No.", DeliveryReminderLine."Line No.");
        IssuedDelivReminderLine.TestField(Type, IssuedDelivReminderLine.Type::Item);
        IssuedDelivReminderLine.TestField("No.", DeliveryReminderLine."No.");
    end;

    local procedure CreateIssuedDelivReminderHeader(var IssuedDelivReminderHeader: Record "Iss. Purch. Deliv. Rem. Header")
    begin
        IssuedDelivReminderHeader."No." := LibraryUTUtility.GetNewCode();
        IssuedDelivReminderHeader.Insert();
    end;

    local procedure CreateIssuedDelivReminderLine(var IssuedDelivReminderLine: Record "Iss. Purch. Deliv. Rem. Line"; DocumentNo: Code[20]; LineNo: Integer)
    begin
        IssuedDelivReminderLine."Document No." := DocumentNo;
        IssuedDelivReminderLine."Line No." := LineNo;
        IssuedDelivReminderLine.Insert();
    end;

    local procedure CreateDeliveryReminderHeader(var DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header")
    begin
        DeliveryReminderHeader."No." := LibraryUTUtility.GetNewCode();
        DeliveryReminderHeader.Insert();
    end;

    local procedure CreateReminderLineForPurchaseLine(var DeliveryReminderLine: Record "Purch. Deliv. Rem. Line"; DocumentNo: Code[20]; LineNo: Integer; PurchaseLine: Record "Purchase Line")
    begin
        DeliveryReminderLine.Init();
        CreateDeliveryReminderLine(DeliveryReminderLine, DocumentNo, LineNo);
        DeliveryReminderLine.Type := DeliveryReminderLine.Type::Item;
        DeliveryReminderLine."No." := PurchaseLine."No.";
        DeliveryReminderLine.Description := PurchaseLine.Description;
        DeliveryReminderLine."Order No." := PurchaseLine."Document No.";
        DeliveryReminderLine."Order Line No." := PurchaseLine."Line No.";
        DeliveryReminderLine.Modify();
    end;

    local procedure CreateDeliveryReminderLine(var DeliveryReminderLine: Record "Purch. Deliv. Rem. Line"; DocumentNo: Code[20]; LineNo: Integer)
    begin
        DeliveryReminderLine."Document No." := DocumentNo;
        DeliveryReminderLine."Line No." := LineNo;
        DeliveryReminderLine.Insert();
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure NoDeliveryRemindersCreatedMessageHandler(MessageText: Text[1024])
    begin
        Assert.ExpectedMessage(StrSubstNo(DelivRemindersCreatedMsg, 0), MessageText);
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure IssuedDeliveryReminderRequestPageHandler(var IssuedReminder: TestRequestPage "Issued Purch. Deliv. Reminder")
    begin
        IssuedReminder."Issued Deliv. Reminder Header".SetFilter("No.", ReminderNo);
        IssuedReminder.SaveAsXml(LibraryReportDataset.GetParametersFileName(), LibraryReportDataset.GetFileName());
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure DeliveryReminderSelectionRequestPageHandler(var DeliveryReminderTest: TestRequestPage "Purch. Deliv. Rem. - Test")
    begin
        DeliveryReminderTest.SaveAsXml(LibraryReportDataset.GetParametersFileName(), LibraryReportDataset.GetFileName());
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure DeliveryReminderTestRequestPageHandler(var DeliveryReminderTest: TestRequestPage "Purch. Deliv. Rem. - Test")
    begin
        DeliveryReminderTest."Delivery Reminder Header".SetFilter("No.", ReminderNo);
        DeliveryReminderTest.SaveAsXml(LibraryReportDataset.GetParametersFileName(), LibraryReportDataset.GetFileName());
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure IssueDeliveryReminderRequestPageHandler(var IssueDeliveryReminder: TestRequestPage "Issue Purch. Deliv. Rem.")
    begin
        IssueDeliveryReminder."Delivery Reminder Header".SetFilter("No.", ReminderNo);
        IssueDeliveryReminder.ReplacePostingDate.SetValue(true);
        IssueDeliveryReminder.OK().Invoke();
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure IssueDeliveryReminderPrintDocRequestPageHandler(var IssueDeliveryReminder: TestRequestPage "Issue Purch. Deliv. Rem.")
    begin
        IssueDeliveryReminder."Delivery Reminder Header".SetFilter("No.", ReminderNo);
        IssueDeliveryReminder.PrintDoc.SetValue(true);
        IssueDeliveryReminder.OK().Invoke();
    end;

    [ReportHandler]
    [Scope('OnPrem')]
    procedure IssuedDeliveryReminderReportHandler(var IssuedReminder: Report "Issued Purch. Deliv. Reminder")
    begin
    end;
}
#endif
