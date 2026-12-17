// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Reporting;

using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Vendor;
using System.TestLibraries.Utilities;

codeunit 148011 "IRS 1099 Vendor Tests"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;

    var
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryERM: Codeunit "Library - ERM";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryIRS1099Document: Codeunit "Library IRS 1099 Document";
        LibraryIRS1099FormBox: Codeunit "Library IRS 1099 Form Box";
        LibraryIRSReportingPeriod: Codeunit "Library IRS Reporting Period";
        LibraryJournals: Codeunit "Library - Journals";

        LibraryRandom: Codeunit "Library - Random";
        Assert: Codeunit Assert;
        LibraryInventory: Codeunit "Library - Inventory";
        IsInitialized: Boolean;
        IRSReportingAmountCannotBeMoreThanAmountErr: Label 'IRS Reporting Amount cannot be more than Amount';
        IRSReportingAmountPositiveErr: Label 'IRS 1099 Reporting Amount must be positive';
        IRSReportingAmountNegativeErr: Label 'IRS 1099 Reporting Amount must be negative';
        LiableInvoiceReportingAmountErr: Label 'Posting must report only the liable invoice line, including tax.';
        PropagatedInvoiceReportingAmountErr: Label 'Propagation must preserve the liable-line invoice reporting amount.';
        ManualInvoiceReportingAmountErr: Label 'Propagation must preserve the manually reduced invoice reporting amount.';
        ZeroReportingStateErr: Label 'An intentional zero must disable reporting before propagation.';
        ZeroInvoiceReportingAmountErr: Label 'Propagation must preserve an intentional zero invoice reporting amount.';
        ManualCrMemoReportingAmountErr: Label 'Propagation must preserve the manually adjusted positive credit memo reporting amount.';
        ReportingStatePreservedErr: Label 'Propagation must preserve whether the configured entry is subject to reporting.';
        LiablePostedInvoiceLineErr: Label 'The liable posted invoice line must remain liable.';
        NonLiablePostedInvoiceLineErr: Label 'The non-liable posted invoice line must remain non-liable.';
        PostedInvoiceTotalErr: Label 'The invoice total must include both posted lines and their tax.';

    trigger OnRun()
    begin
        // [FEATURE] [1099]
    end;

    [Test]
    [HandlerFunctions('IRS1099SuggestVendorsByVATBusPostGroupRequestPageHandler')]
    procedure SuggestVendorsForFormBoxSetupSunshine()
    var
        VATBusinessPostingGroup: Record "VAT Business Posting Group";
        VendorNo: array[2] of Code[20];
        i: Integer;
    begin
        // [SCENARIO 495389] Stan can suggest vendors by filters for the form box setup

        Initialize();
        // [GIVEN] Two vendors with different business groups - "X" and "Y"
        for i := 1 to ArrayLen(VendorNo) do begin
            LibraryERM.CreateVATBusinessPostingGroup(VATBusinessPostingGroup);
            VendorNo[i] := LibraryPurchase.CreateVendorWithVATBusPostingGroup(VATBusinessPostingGroup.Code);
        end;
        LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(WorkDate());
        LibraryVariableStorage.Enqueue(VATBusinessPostingGroup.Code);
        Commit();
        // [WHEN] Suggest vendors with "X" business group
        LibraryIRS1099FormBox.SuggestVendorsForFormBoxSetup(WorkDate(), WorkDate());
        // [THEN] Verify that only one vendor with "X" business group is suggested
        LibraryIRS1099FormBox.VerifyFormBoxSetupCountForVendors(WorkDate(), WorkDate(), 1);

        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('IRS1099SuggestVendorsByVATBusPostGroupRequestPageHandler')]
    procedure SuggestVendorsForFormBoxSetupAddToExisting()
    var
        VATBusinessPostingGroup: Record "VAT Business Posting Group";
        Vendor: Record Vendor;
        VendorNo: array[2] of Code[20];
        i: Integer;
    begin
        // [SCENARIO 495389] Stan can suggest vendors for the form box setup where there are existing setup added manually

        Initialize();
        // [GIVEN] Two vendors with different business groups - "X" and "Y"
        for i := 1 to ArrayLen(VendorNo) do begin
            LibraryERM.CreateVATBusinessPostingGroup(VATBusinessPostingGroup);
            VendorNo[i] := LibraryPurchase.CreateVendorWithVATBusPostingGroup(VATBusinessPostingGroup.Code);
        end;
#pragma warning disable AA0210
#pragma warning disable AA0175
        Vendor.SetRange("VAT Bus. Posting Group", VATBusinessPostingGroup.Code);
        Vendor.FindFirst();
#pragma warning restore AA0210
#pragma warning restore AA0175
        LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(WorkDate());
        // [GIVEN] Add vendor form box setup for the first vendor manually
        LibraryIRS1099FormBox.AssignFormBoxForVendorInPeriod(VendorNo[1], WorkDate(), WorkDate(), '', '');
        LibraryVariableStorage.Enqueue(VATBusinessPostingGroup.Code);
        Commit();
        // [WHEN] Suggest all vendors to the form box setup
        LibraryIRS1099FormBox.SuggestVendorsForFormBoxSetup(WorkDate(), WorkDate());
        // [THEN] Two vendor form box setup records exist
        LibraryIRS1099FormBox.VerifyFormBoxSetupCountForVendors(WorkDate(), WorkDate(), 2);
    end;

    [Test]
    [HandlerFunctions('IRS1099PropagateVendSetupRequestPageHandler')]
    procedure PropagateVendorFormBoxSetupToVendorLedgerEntriesSunshine()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        PurchInvHeader: Record "Purch. Inv. Header";
        VendorNo: Code[20];
        FormNo: Code[20];
        FormBoxNo: Code[20];
        PeriodNo: Code[20];
    begin
        // [SCENARIO 495389] Stan can propagate vendor form box setup to vendor ledger entries

        Initialize();
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(WorkDate());
        VendorNo := LibraryPurchase.CreateVendorNo();
        // [GIVEN] Vendor ledger entry and posted purchase invoice for vendor "X"
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendorNo);
        LibraryPurchase.CreatePurchaseLineWithUnitCost(PurchaseLine, PurchaseHeader, LibraryInventory.CreateItemNo(), 1, 1);
        LibraryERM.FindVendorLedgerEntry(
            VendorLedgerEntry, VendorLedgerEntry."Document Type"::Invoice,
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        PurchInvHeader.Get(VendorLedgerEntry."Document No.");

        // [GIVEN] Open purchase invoice for vendor "X"
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendorNo);

        // [GIVEN] Vendor form box setup with MISC-01 code is assigned to vendor "X"
        FormNo :=
            LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(WorkDate(), WorkDate());
        FormBoxNo :=
            LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(WorkDate(), WorkDate(), FormNo);
        LibraryIRS1099FormBox.AssignFormBoxForVendorInPeriod(VendorNo, WorkDate(), WorkDate(), FormNo, FormBoxNo);
        Commit();
        LibraryVariableStorage.Enqueue(PeriodNo);
        // [WHEN] Propagate vendor form box setup to vendor ledger entries and purchase documents
        LibraryIRS1099FormBox.PropagateVendorFormBoxSetupToVendorLedgerEntries(WorkDate(), WorkDate(), VendorNo, FormNo, FormBoxNo);
        // [THEN] Vendor ledger entry has MISC-01
        VendorLedgerEntry.Find();
        VendorLedgerEntry.CalcFields(Amount);
        VendorLedgerEntry.TestField("IRS 1099 Reporting Period", PeriodNo);
        VendorLedgerEntry.TestField("IRS 1099 Form No.", FormNo);
        VendorLedgerEntry.TestField("IRS 1099 Form Box No.", FormBoxNo);
        VendorLedgerEntry.TestField("IRS 1099 Reporting Amount", VendorLedgerEntry.Amount);
        VendorLedgerEntry.TestField("IRS 1099 Subject For Reporting", true);
        // [THEN] Posted purchase invoice has MISC-01
        // Bug 560895: IRS 1099 Form Box No. is not propagated to posted purchase documents
        PurchInvHeader.Find();
        PurchInvHeader.TestField("IRS 1099 Reporting Period", PeriodNo);
        PurchInvHeader.TestField("IRS 1099 Form No.", FormNo);
        PurchInvHeader.TestField("IRS 1099 Form Box No.", FormBoxNo);
        // [THEN] Open purchase invoice has MISC-01
        PurchaseHeader.Find();
        PurchaseHeader.TestField("IRS 1099 Reporting Period", PeriodNo);
        PurchaseHeader.TestField("IRS 1099 Form No.", FormNo);
        PurchaseHeader.TestField("IRS 1099 Form Box No.", FormBoxNo);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure ChangeIRSDataInVendorLedgerEntry()
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        VendorLedgerEntriesPage: TestPage "Vendor Ledger Entries";
        VendNo, NewPeriodNo, FormNo, NewFormNo, FormBoxNo, NewFormBoxNo : Code[20];
        IRSAmount: Decimal;
        NewDate: Date;
    begin
        // [SCENARIO 495389] Stan can change the IRS data in the posted vendor ledger entry

        Initialize();
        LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(WorkDate());
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(WorkDate());
        FormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(WorkDate(), FormNo);
        IRSAmount := 300;
        // [GIVEN] Vendor Ledger Entry with IRS 1099 Code = MISC-01 and IRS Amount = 300
        LibraryIRS1099Document.MockVendLedgEntryWithIRSData(
            VendorLedgerEntry, WorkDate(), WorkDate(), FormNo, FormBoxNo, IRSAmount);

        NewDate := CalcDate('<1Y>', WorkDate());
        NewPeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(NewDate);
        NewFormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(NewDate);
        NewFormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(NewDate, NewFormNo);
        // [GIVEN] The entry belongs to a vendor set up in both periods and uses the new setup period
        VendNo := LibraryIRS1099FormBox.CreateVendorNoWithFormBox(WorkDate(), FormNo, FormBoxNo);
        LibraryIRS1099FormBox.AssignFormBoxForVendorInPeriod(VendNo, NewDate, NewDate, NewFormNo, NewFormBoxNo);
        VendorLedgerEntry."Vendor No." := VendNo;
        VendorLedgerEntry.Validate("IRS 1099 Reporting Period", NewPeriodNo);
        VendorLedgerEntry.Modify();

        IRSAmount := Round(IRSAmount / 3);
        // [GIVEN] Vendor Ledger Entries page opened and filtered by Entry No.
        VendorLedgerEntriesPage.OpenEdit();
        VendorLedgerEntriesPage.Filter.SetFilter("Entry No.", Format(VendorLedgerEntry."Entry No."));
        // [WHEN] IRS 1099 Code is changed to MISC-2 and IRS Amount is changed to 100
        VendorLedgerEntriesPage."IRS 1099 Form No.".SetValue(NewFormNo);
        VendorLedgerEntriesPage."IRS 1099 Form Box No.".SetValue(NewFormBoxNo);
        VendorLedgerEntriesPage."IRS 1099 Reporting Amount".SetValue(IRSAmount);
        VendorLedgerEntriesPage.Close();
        // [THEN] IRS 1099 Code in the Vendor Ledger Entry is MISC-2 and IRS Amount is 100
        VendorLedgerEntry.Find();
        VendorLedgerEntry.TestField("IRS 1099 Subject For Reporting", true);
        VendorLedgerEntry.TestField("IRS 1099 Reporting Period", NewPeriodNo);
        VendorLedgerEntry.TestField("IRS 1099 Form No.", NewFormNo);
        VendorLedgerEntry.TestField("IRS 1099 Form Box No.", NewFormBoxNo);
        VendorLedgerEntry.TestField("IRS 1099 Reporting Amount", IRSAmount);

    end;

    [Test]
    procedure SetIRSAmountMoreThanAmountInVendLedgEntry()
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        VendorLedgerEntriesPage: TestPage "Vendor Ledger Entries";
        FormNo, FormBoxNo : Code[20];
        IRSAmount: Decimal;
    begin
        // [SCENARIO 495389] Stan cannot set the IRS Reporting Amount more than amount in Vendor Ledger Entry

        Initialize();
        LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(WorkDate());
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(WorkDate());
        FormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(WorkDate(), FormNo);
        IRSAmount := -LibraryRandom.RandDec(100, 2);
        // [GIVEN] Vendor Ledger Entry with IRS 1099 Code = MISC-01 and Amount = -100
        LibraryIRS1099Document.MockVendLedgEntryWithIRSData(
            VendorLedgerEntry, WorkDate(), WorkDate(), FormNo, FormBoxNo, IRSAmount);
        IRSAmount := -IRSAmount * 3;
        // [GIVEN] Vendor Ledger Entries page opened and filtered by Entry No.
        VendorLedgerEntriesPage.OpenEdit();
        VendorLedgerEntriesPage.Filter.SetFilter("Entry No.", Format(VendorLedgerEntry."Entry No."));
        // [WHEN]  IRS Amount is changed to -300
        asserterror VendorLedgerEntriesPage."IRS 1099 Reporting Amount".SetValue(IRSAmount);
        // [THEN] An error message "IRS Reporting Amount cannot be more than -300" is thrown
        Assert.ExpectedError(IRSReportingAmountCannotBeMoreThanAmountErr);

    end;

    [Test]
    procedure SetPositiveIRSAmountInInvVendLedgEntry()
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        VendorLedgerEntriesPage: TestPage "Vendor Ledger Entries";
        FormNo, FormBoxNo : Code[20];
        IRSAmount: Decimal;
    begin
        // [SCENARIO 495389] Stan cannot set the positive IRS Reporting Amount in the invoice Vendor Ledger Entry

        Initialize();
        LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(WorkDate());
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(WorkDate());
        FormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(WorkDate(), FormNo);
        IRSAmount := -LibraryRandom.RandDec(100, 2);
        // [GIVEN] Vendor Ledger Entry with IRS 1099 Code = MISC-01 and Amount = -100
        LibraryIRS1099Document.MockInvVendLedgEntryWithIRSData(
            VendorLedgerEntry, WorkDate(), WorkDate(), FormNo, FormBoxNo, IRSAmount);
        IRSAmount := -IRSAmount;
        // [GIVEN] Vendor Ledger Entries page opened and filtered by Entry No.
        VendorLedgerEntriesPage.OpenEdit();
        VendorLedgerEntriesPage.Filter.SetFilter("Entry No.", Format(VendorLedgerEntry."Entry No."));
        // [WHEN]  IRS Amount is changed to 100
        asserterror VendorLedgerEntriesPage."IRS 1099 Reporting Amount".SetValue(IRSAmount);
        // [THEN] An error message "IRS Reporting Amount must be negative" is thrown
        Assert.ExpectedError(IRSReportingAmountNegativeErr);
    end;

    [Test]
    procedure SetNegativeIRSAmountInInvVendLedgEntry()
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        VendorLedgerEntriesPage: TestPage "Vendor Ledger Entries";
        FormNo, FormBoxNo : Code[20];
        IRSAmount: Decimal;
    begin
        // [SCENARIO 495389] Stan cannot set the negative IRS Reporting Amount in the credit memo Vendor Ledger Entry

        Initialize();
        LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(WorkDate());
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(WorkDate());
        FormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(WorkDate(), FormNo);
        IRSAmount := LibraryRandom.RandDec(100, 2);
        // [GIVEN] Vendor Ledger Entry with IRS 1099 Code = MISC-01 and Amount = 100
        LibraryIRS1099Document.MockCrMemoVendLedgEntryWithIRSData(
            VendorLedgerEntry, WorkDate(), WorkDate(), FormNo, FormBoxNo, IRSAmount);
        IRSAmount := -IRSAmount;
        // [GIVEN] Vendor Ledger Entries page opened and filtered by Entry No.
        VendorLedgerEntriesPage.OpenEdit();
        VendorLedgerEntriesPage.Filter.SetFilter("Entry No.", Format(VendorLedgerEntry."Entry No."));
        // [WHEN]  IRS Amount is changed to -100
        asserterror VendorLedgerEntriesPage."IRS 1099 Reporting Amount".SetValue(IRSAmount);
        // [THEN] An error message "IRS Reporting Amount must be positive" is thrown
        Assert.ExpectedError(IRSReportingAmountPositiveErr);
    end;

    [Test]
    [HandlerFunctions('IRS1099PropagateVendSetupRequestPageHandler')]
    procedure PropagateAllSelectedVendorsFromVendorFormBoxSetupToVendorLedgerEntries()
    var
        VendorNo: array[3] of Code[20];
        FormNo: Code[20];
        FormBoxNo: Code[20];
        PeriodNo: Code[20];
    begin
        // [SCENARIO 495389] Stan can propagate all the selected vendors from vendor form box setup to vendor ledger entries
        Initialize();

        // [GIVEN] Create period
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(WorkDate());

        // [GIVEN] Vendor form box setup with MISC-01 code is assigned to vendor "X"
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(WorkDate(), WorkDate());
        FormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(WorkDate(), WorkDate(), FormNo);

        // [GIVEN] Post purchase invoice and enqueu Period No.
        PostPurchaseInvoiceForMultipleVendors(VendorNo, FormNo, FormBoxNo);
        LibraryVariableStorage.Enqueue(PeriodNo);

        // [WHEN] Propagate vendor form box setup to vendor ledger entries
        LibraryIRS1099FormBox.PropagateVendorFormBoxSetupToVendorLedgerEntries(WorkDate(), WorkDate(), PeriodNo, VendorNo[1] + '|' + VendorNo[3]);

        // [THEN] Vendor ledger entry has IRS 1099 fields filled on Vendor Ledger Entry of selected Vendors
        VerifyIRS1099FieldsOnVendorLedgerEntry(PeriodNo, FormNo, FormBoxNo, VendorNo[1] + '|' + VendorNo[3]);
    end;

    [Test]
    procedure VendorFormBoxSetupAsOfWorkDateReturnsAssignedSetup()
    var
        VendorNo, PeriodNo, FormNo, FormBoxNo : Code[20];
        ActualPeriodNo, ActualFormNo, ActualFormBoxNo : Code[20];
    begin
        // [FEATURE] [1099] [AI test 1.0]
        // [SCENARIO] The vendor's reporting period, form number and form box number are returned for the current work date.
        Initialize();

        // [GIVEN] Reporting period P includes the work date and has form F with form box B.
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(WorkDate());
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(WorkDate());
        FormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(WorkDate(), FormNo);

        // [GIVEN] Vendor V has setup for form F and form box B in period P.
        VendorNo := LibraryIRS1099FormBox.CreateVendorNoWithFormBoxForNonPosting(WorkDate(), FormNo, FormBoxNo);

        // [WHEN] The reporting period, form number and form box number are requested for vendor V.
        LibraryIRS1099FormBox.GetVendorIRS1099FormBoxSetupAsOfWorkdate(ActualPeriodNo, ActualFormNo, ActualFormBoxNo, VendorNo);

        // [THEN] The returned values are period P, form F and form box B.
        VerifyVendorFormBoxSetupValues(PeriodNo, FormNo, FormBoxNo, ActualPeriodNo, ActualFormNo, ActualFormBoxNo);
    end;

    [Test]
    procedure VendorFormBoxSetupAsOfWorkDateClearsMissingSetup()
    var
        VendorNo, PeriodNo, FormNo, FormBoxNo : Code[20];
    begin
        // [FEATURE] [1099] [AI test 1.0]
        // [SCENARIO] Requesting IRS setup for a vendor without setup returns empty reporting period, form number and form box number.
        Initialize();

        // [GIVEN] Reporting period P includes the work date, but vendor V has no IRS form box setup.
        LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(WorkDate());
        VendorNo := LibraryIRS1099FormBox.CreateVendorNoForNonPosting();

        // [GIVEN] The reporting period, form number and form box number variables already contain nonempty values.
        PeriodNo := 'PREVIOUS';
        FormNo := 'PREVIOUS';
        FormBoxNo := 'PREVIOUS';

        // [WHEN] The reporting period, form number and form box number are requested for vendor V.
        LibraryIRS1099FormBox.GetVendorIRS1099FormBoxSetupAsOfWorkdate(PeriodNo, FormNo, FormBoxNo, VendorNo);

        // [THEN] The returned reporting period, form number and form box number are all empty.
        VerifyVendorFormBoxSetupValues('', '', '', PeriodNo, FormNo, FormBoxNo);
    end;

    [Test]
    [HandlerFunctions('VendorFormBoxSetupPageHandler')]
    procedure ShowVendorFormBoxSetupAsOfWorkDateOpensSetup()
    var
        VendorNo, PeriodNo, FormNo, FormBoxNo : Code[20];
    begin
        // [FEATURE] [1099] [AI test 1.0]
        // [SCENARIO] Opening IRS setup for vendor V2 shows V2's record rather than another vendor's record.
        Initialize();

        // [GIVEN] Reporting period P includes the work date and has form F with form box B.
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(WorkDate());
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(WorkDate());
        FormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(WorkDate(), FormNo);

        // [GIVEN] Vendors V1 and V2 each have setup for form F and form box B in period P.
        LibraryIRS1099FormBox.CreateVendorNoWithFormBoxForNonPosting(WorkDate(), FormNo, FormBoxNo);
        VendorNo := LibraryIRS1099FormBox.CreateVendorNoWithFormBoxForNonPosting(WorkDate(), FormNo, FormBoxNo);

        // [WHEN] IRS form box setup is opened for vendor V2.
        LibraryIRS1099FormBox.ShowVendor1099FormBoxSetupAsOfWorkDate(VendorNo);

        // [THEN] The IRS setup page shows vendor V2, period P, form F and form box B.
        VerifyVendorFormBoxSetupPage(VendorNo, PeriodNo, FormNo, FormBoxNo);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure VendorListShowsFormBoxOnlyForVendorWithSetup()
    var
        VendorList: TestPage "Vendor List";
        VendorNoWithSetup, VendorNoWithoutSetup, PeriodNo, FormNo, FormBoxNo : Code[20];
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 562547] Vendor List displays IRS fields only for vendors that have form box setup, not for all vendors

        Initialize();

        // [GIVEN] Reporting period, form "F" and form box "FB" are created
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(WorkDate());
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(WorkDate());
        FormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(WorkDate(), FormNo);
        // [GIVEN] Vendor "V1" with form box setup for form "F" and form box "FB"
        VendorNoWithSetup := LibraryPurchase.CreateVendorNo();
        LibraryIRS1099FormBox.AssignFormBoxForVendorInPeriod(VendorNoWithSetup, WorkDate(), WorkDate(), FormNo, FormBoxNo);
        // [GIVEN] Vendor "V2" without any form box setup
        VendorNoWithoutSetup := LibraryPurchase.CreateVendorNo();

        // [WHEN] Open Vendor List page and navigate to vendor "V1" first, then to vendor "V2"
        VendorList.OpenView();
        VendorList.Filter.SetFilter("No.", VendorNoWithSetup);
        VendorList.First();

        // [THEN] IRS fields show correct values for vendor "V1"
        VendorList.IRSReportingPeriodNoField.AssertEquals(PeriodNo);
        VendorList.IRS1099FormNoField.AssertEquals(FormNo);
        VendorList.IRS1099FormBoxNoField.AssertEquals(FormBoxNo);

        // [WHEN] Navigate to vendor "V2" without form box setup
        VendorList.Filter.SetFilter("No.", VendorNoWithoutSetup);
        VendorList.First();

        // [THEN] IRS fields are empty for vendor "V2" (not showing values from vendor "V1")
        VendorList.IRSReportingPeriodNoField.AssertEquals('');
        VendorList.IRS1099FormNoField.AssertEquals('');
        VendorList.IRS1099FormBoxNoField.AssertEquals('');
        VendorList.Close();
    end;

    [Test]
    [HandlerFunctions('NoDataFoundMessageHandler')]
    procedure IRS1099VendorOverviewRefreshesDataWithPeriodNo()
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        IRS1099VendorOverviewPage: TestPage "IRS 1099 Vendor Overview";
        PeriodNo, FormNo, FormBoxNo, VendNo : Code[20];
        IRSAmount: Decimal;
    begin
        // [SCENARIO 615776] The IRS 1099 Vendor Overview page correctly sets the period number before calling GetVendorFormBoxAmount

        Initialize();
        // [GIVEN] IRS Reporting Period with forms and form boxes
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(WorkDate());
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(WorkDate());
        FormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(WorkDate(), FormNo);
        // [GIVEN] Vendor with Form Box setup and vendor ledger entry with IRS data
        VendNo := LibraryIRS1099FormBox.CreateVendorNoWithFormBox(WorkDate(), FormNo, FormBoxNo);
        IRSAmount := -LibraryRandom.RandDec(100, 2);
        LibraryIRS1099Document.MockInvVendLedgEntryWithIRSData(VendorLedgerEntry, WorkDate(), WorkDate(), FormNo, FormBoxNo, IRSAmount);
        VendorLedgerEntry."Vendor No." := VendNo;
        VendorLedgerEntry.Modify();

        // [WHEN] Open the overview and select the reporting period
        IRS1099VendorOverviewPage.OpenView();
        IRS1099VendorOverviewPage.IRSReportingPeriodNoField.SetValue(PeriodNo);

        // [THEN] The unpaid invoice produces the no-data message for the selected period
        IRS1099VendorOverviewPage.Close();
    end;

    [Test]
    procedure VendorOverviewShowsDataForSelectedPeriodOnly()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        IRS1099VendorOverviewPage: TestPage "IRS 1099 Vendor Overview";
        PeriodNo1, PeriodNo2, FormNo1, FormNo2, FormBoxNo1, FormBoxNo2, VendorNo1, VendorNo2 : Code[20];
        PostingDate1, PostingDate2 : Date;
        ExpectedAmount1, ExpectedAmount2 : Decimal;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 619930] When switching between reporting periods in IRS 1099 Vendor Overview, only data from the selected period is displayed
        Initialize();

        // [GIVEN] Two IRS Reporting Periods "P1" and "P2" for different years
        PostingDate1 := CalcDate('<-1Y>', LibraryIRSReportingPeriod.GetPostingDate());
        PostingDate2 := CalcDate('<1Y>', PostingDate1);
        LibraryERM.SetAllowPostingFromTo(PostingDate1, PostingDate2);
        PeriodNo1 := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(PostingDate1);
        PeriodNo2 := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(PostingDate2);

        // [GIVEN] Form "F1", form box "FB1" and vendor "V1" setup for the first period
        FormNo1 := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(PostingDate1);
        FormBoxNo1 := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(PostingDate1, FormNo1);
        VendorNo1 := LibraryIRS1099FormBox.CreateVendorNoWithFormBox(PostingDate1, FormNo1, FormBoxNo1);

        // [GIVEN] Invoice posted and paid for vendor "V1" in the first period
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendorNo1);
        PurchaseHeader.Validate("Posting Date", PostingDate1);
        LibraryPurchase.CreatePurchaseLineWithUnitCost(
            PurchaseLine, PurchaseHeader, LibraryInventory.CreateItemNo(),
            LibraryRandom.RandInt(10), LibraryRandom.RandDecInRange(100, 200, 2));
        LibraryERM.FindVendorLedgerEntry(
            VendorLedgerEntry, VendorLedgerEntry."Document Type"::Invoice,
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        VendorLedgerEntry.CalcFields(Amount);
        ExpectedAmount1 := -VendorLedgerEntry.Amount;
        LibraryIRS1099Document.PostPaymentAppliedToInvoice(PostingDate1, VendorNo1, VendorLedgerEntry."Document No.", -VendorLedgerEntry.Amount);

        // [GIVEN] Form "F2", form box "FB2" and vendor "V2" setup for the second period
        FormNo2 := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(PostingDate2);
        FormBoxNo2 := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(PostingDate2, FormNo2);
        VendorNo2 := LibraryIRS1099FormBox.CreateVendorNoWithFormBox(PostingDate2, FormNo2, FormBoxNo2);

        // [GIVEN] Invoice posted and paid for vendor "V2" in the second period
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendorNo2);
        PurchaseHeader.Validate("Posting Date", PostingDate2);
        LibraryPurchase.CreatePurchaseLineWithUnitCost(
            PurchaseLine, PurchaseHeader, LibraryInventory.CreateItemNo(),
            LibraryRandom.RandInt(10), LibraryRandom.RandDecInRange(300, 400, 2));
        LibraryERM.FindVendorLedgerEntry(
            VendorLedgerEntry, VendorLedgerEntry."Document Type"::Invoice,
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        VendorLedgerEntry.CalcFields(Amount);
        ExpectedAmount2 := -VendorLedgerEntry.Amount;
        LibraryIRS1099Document.PostPaymentAppliedToInvoice(PostingDate2, VendorNo2, VendorLedgerEntry."Document No.", -VendorLedgerEntry.Amount);

        // [GIVEN] User opens IRS 1099 Vendor Overview page and sets the reporting period to "P1"
        IRS1099VendorOverviewPage.OpenView();
        IRS1099VendorOverviewPage.IRSReportingPeriodNoField.SetValue(PeriodNo1);

        // [THEN] The page shows data from the first period for vendor "V1"
        Assert.IsTrue(IRS1099VendorOverviewPage.First(), 'Expected data for the first period');
        IRS1099VendorOverviewPage."Vendor No.".AssertEquals(VendorNo1);
        IRS1099VendorOverviewPage."Form No.".AssertEquals(FormNo1);
        IRS1099VendorOverviewPage."Form Box No.".AssertEquals(FormBoxNo1);
        IRS1099VendorOverviewPage.Amount.AssertEquals(ExpectedAmount1);

        // [WHEN] User changes the IRS Reporting Period No. to the second period "P2"
        IRS1099VendorOverviewPage.IRSReportingPeriodNoField.SetValue(PeriodNo2);

        // [THEN] The page shows only data from the second period for vendor "V2"
        Assert.IsTrue(IRS1099VendorOverviewPage.First(), 'Expected data for the second period');
        IRS1099VendorOverviewPage."Vendor No.".AssertEquals(VendorNo2);
        IRS1099VendorOverviewPage."Form No.".AssertEquals(FormNo2);
        IRS1099VendorOverviewPage."Form Box No.".AssertEquals(FormBoxNo2);
        IRS1099VendorOverviewPage.Amount.AssertEquals(ExpectedAmount2);

        // [THEN] There is only one record (no data from the first period)
        Assert.IsFalse(IRS1099VendorOverviewPage.Next(), 'Expected only one record from the second period');

        IRS1099VendorOverviewPage.Close();
    end;

    [Test]
    procedure NonReportableVendorViaJournalLeavesIRS1099FieldsBlank()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        PeriodNo, VendNo : Code[20];
        PostingDate: Date;
    begin
        // [FEATURE] [1099] [AI test]
        // [SCENARIO 642635] Posting a journal line for a vendor without a 1099 Form Box No. must not stamp IRS 1099 data on the vendor ledger entry
        Initialize();
        PostingDate := WorkDate();

        // [GIVEN] An IRS Reporting Period
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(PostingDate);

        // [GIVEN] A vendor without any IRS 1099 Form Box setup (non-1099 vendor)
        VendNo := LibraryPurchase.CreateVendorNo();

        // [GIVEN] A journal line carrying a non-zero IRS 1099 Reporting Amount but no Form No./Form Box No.
        // [WHEN] The journal line is posted
        CreateAndPostGenJnlLineWithIRSData(GenJournalLine, VendNo, PostingDate, PeriodNo, '', '', -LibraryRandom.RandDec(100, 2));

        // [THEN] The resulting vendor ledger entry has no IRS 1099 data, consistent with the purchase-invoice path
        LibraryERM.FindVendorLedgerEntry(VendorLedgerEntry, VendorLedgerEntry."Document Type"::Payment, GenJournalLine."Document No.");
        VendorLedgerEntry.TestField("IRS 1099 Subject For Reporting", false);
        VendorLedgerEntry.TestField("IRS 1099 Reporting Period", '');
        VendorLedgerEntry.TestField("IRS 1099 Form No.", '');
        VendorLedgerEntry.TestField("IRS 1099 Form Box No.", '');
        VendorLedgerEntry.TestField("IRS 1099 Reporting Amount", 0);
    end;

    [Test]
    procedure ReportableVendorViaJournalStampsIRS1099Fields()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        FormNo, FormBoxNo, PeriodNo, VendNo : Code[20];
        PostingDate: Date;
        IRSReportingAmount: Decimal;
    begin
        // [FEATURE] [1099] [AI test]
        // [SCENARIO 642635] Posting a journal line for a vendor with a 1099 Form Box No. still stamps IRS 1099 data on the vendor ledger entry
        Initialize();
        PostingDate := WorkDate();

        // [GIVEN] An IRS Reporting Period with a form and form box
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(PostingDate);
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(PostingDate);
        FormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(PostingDate, FormNo);

        // [GIVEN] A vendor with the Form Box setup (1099 vendor)
        VendNo := LibraryIRS1099FormBox.CreateVendorNoWithFormBox(PostingDate, FormNo, FormBoxNo);
        IRSReportingAmount := -LibraryRandom.RandDec(100, 2);

        // [WHEN] A journal line with IRS 1099 data is posted
        CreateAndPostGenJnlLineWithIRSData(GenJournalLine, VendNo, PostingDate, PeriodNo, FormNo, FormBoxNo, IRSReportingAmount);

        // [THEN] The vendor ledger entry is stamped with the IRS 1099 data
        LibraryERM.FindVendorLedgerEntry(VendorLedgerEntry, VendorLedgerEntry."Document Type"::Payment, GenJournalLine."Document No.");
        VendorLedgerEntry.TestField("IRS 1099 Subject For Reporting", true);
        VendorLedgerEntry.TestField("IRS 1099 Reporting Period", PeriodNo);
        VendorLedgerEntry.TestField("IRS 1099 Form No.", FormNo);
        VendorLedgerEntry.TestField("IRS 1099 Form Box No.", FormBoxNo);
        VendorLedgerEntry.TestField("IRS 1099 Reporting Amount", IRSReportingAmount);
    end;

    [Test]
    [HandlerFunctions('IRS1099PropagateLedgerOnlyRequestPageHandler')]
    procedure PropagateVendorSetupPreservesMixedLiabilityInvoiceAmount()
    var
        PurchaseHeader: Record "Purchase Header";
        LiablePurchaseLine: Record "Purchase Line";
        NonLiablePurchaseLine: Record "Purchase Line";
        LiablePurchaseInvoiceLine: Record "Purch. Inv. Line";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        ExpectedReportingAmount: Decimal;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662604] Propagating vendor setup preserves the reporting amount from only the liable invoice line.
        Initialize();

        // [GIVEN] Invoice "I" for configured vendor "V" has one liable line and one non-liable line.
        CreateIRS1099PurchaseDocument(PurchaseHeader, LiablePurchaseLine, PurchaseHeader."Document Type"::Invoice);
        LibraryPurchase.CreatePurchaseLineWithUnitCost(
            NonLiablePurchaseLine, PurchaseHeader, LibraryInventory.CreateItemNo(), 200, 1);
        NonLiablePurchaseLine.Validate("1099 Liable", false);
        NonLiablePurchaseLine.Modify(true);
        LibraryERM.FindVendorLedgerEntry(
            VendorLedgerEntry, VendorLedgerEntry."Document Type"::Invoice,
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        LiablePurchaseInvoiceLine.Get(VendorLedgerEntry."Document No.", LiablePurchaseLine."Line No.");
        ExpectedReportingAmount := -LiablePurchaseInvoiceLine."Amount Including VAT";
        VerifyIRS1099ReportingAmount(
            VendorLedgerEntry, ExpectedReportingAmount, true, LiableInvoiceReportingAmountErr);
        VerifyMixedLiabilityPostedInvoice(VendorLedgerEntry, LiablePurchaseLine."Line No.", NonLiablePurchaseLine."Line No.");
        Commit();
        LibraryVariableStorage.Enqueue(VendorLedgerEntry."IRS 1099 Reporting Period");

        // [WHEN] Setup is propagated to ledger entries without updating purchase documents.
        LibraryIRS1099FormBox.PropagateVendorFormBoxSetupToVendorLedgerEntries(
            WorkDate(), WorkDate(), VendorLedgerEntry."Vendor No.",
            VendorLedgerEntry."IRS 1099 Form No.", VendorLedgerEntry."IRS 1099 Form Box No.");

        // [THEN] The liable-line amount and both posted liability flags are unchanged.
        VerifyIRS1099ReportingAmount(
            VendorLedgerEntry, ExpectedReportingAmount, true,
            PropagatedInvoiceReportingAmountErr);
        VerifyMixedLiabilityPostedInvoice(VendorLedgerEntry, LiablePurchaseLine."Line No.", NonLiablePurchaseLine."Line No.");
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('IRS1099PropagateLedgerOnlyRequestPageHandler')]
    procedure PropagateVendorSetupPreservesManualInvoiceReportingAmount()
    var
        PurchaseHeader: Record "Purchase Header";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        ExpectedReportingAmount: Decimal;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662604] Propagating vendor setup preserves a manually reduced invoice reporting amount.
        Initialize();

        // [GIVEN] Posted invoice "I" for configured vendor "V" has a manually reduced reporting amount.
        CreateIRS1099PurchaseDocument(PurchaseHeader, PurchaseHeader."Document Type"::Invoice);
        LibraryERM.FindVendorLedgerEntry(
            VendorLedgerEntry, VendorLedgerEntry."Document Type"::Invoice,
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        ExpectedReportingAmount := -40;
        SetVendorLedgerEntryReportingAmount(VendorLedgerEntry, ExpectedReportingAmount);
        Commit();
        LibraryVariableStorage.Enqueue(VendorLedgerEntry."IRS 1099 Reporting Period");

        // [WHEN] Setup is propagated to ledger entries without updating purchase documents.
        LibraryIRS1099FormBox.PropagateVendorFormBoxSetupToVendorLedgerEntries(
            WorkDate(), WorkDate(), VendorLedgerEntry."Vendor No.",
            VendorLedgerEntry."IRS 1099 Form No.", VendorLedgerEntry."IRS 1099 Form Box No.");

        // [THEN] The exact manual amount is preserved instead of recalculating it from the invoice.
        VerifyIRS1099ReportingAmount(
            VendorLedgerEntry, ExpectedReportingAmount, true,
            ManualInvoiceReportingAmountErr);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('IRS1099PropagateLedgerOnlyRequestPageHandler')]
    procedure PropagateVendorSetupPreservesZeroInvoiceReportingAmount()
    var
        PurchaseHeader: Record "Purchase Header";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662604] Propagating vendor setup preserves an intentional zero amount and the non-reporting state.
        Initialize();

        // [GIVEN] Posted invoice "I" for configured vendor "V" has its reporting amount intentionally set to zero.
        CreateIRS1099PurchaseDocument(PurchaseHeader, PurchaseHeader."Document Type"::Invoice);
        LibraryERM.FindVendorLedgerEntry(
            VendorLedgerEntry, VendorLedgerEntry."Document Type"::Invoice,
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        SetVendorLedgerEntryReportingAmount(VendorLedgerEntry, 0);
        VerifyIRS1099ReportingAmount(
            VendorLedgerEntry, 0, false, ZeroReportingStateErr);
        Commit();
        LibraryVariableStorage.Enqueue(VendorLedgerEntry."IRS 1099 Reporting Period");

        // [WHEN] Setup is propagated to ledger entries without updating purchase documents.
        LibraryIRS1099FormBox.PropagateVendorFormBoxSetupToVendorLedgerEntries(
            WorkDate(), WorkDate(), VendorLedgerEntry."Vendor No.",
            VendorLedgerEntry."IRS 1099 Form No.", VendorLedgerEntry."IRS 1099 Form Box No.");

        // [THEN] The amount stays zero and the entry remains excluded from reporting.
        VerifyIRS1099ReportingAmount(
            VendorLedgerEntry, 0, false,
            ZeroInvoiceReportingAmountErr);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('IRS1099PropagateLedgerOnlyRequestPageHandler')]
    procedure PropagateVendorSetupPreservesManualCreditMemoReportingAmount()
    var
        PurchaseHeader: Record "Purchase Header";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        ExpectedReportingAmount: Decimal;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662604] Propagating vendor setup preserves a manually adjusted positive credit memo reporting amount.
        Initialize();

        // [GIVEN] Posted credit memo "CM" for configured vendor "V" has a manually adjusted positive reporting amount.
        CreateIRS1099PurchaseDocument(PurchaseHeader, PurchaseHeader."Document Type"::"Credit Memo");
        LibraryERM.FindVendorLedgerEntry(
            VendorLedgerEntry, VendorLedgerEntry."Document Type"::"Credit Memo",
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        ExpectedReportingAmount := 40;
        SetVendorLedgerEntryReportingAmount(VendorLedgerEntry, ExpectedReportingAmount);
        Commit();
        LibraryVariableStorage.Enqueue(VendorLedgerEntry."IRS 1099 Reporting Period");

        // [WHEN] Setup is propagated to ledger entries without updating purchase documents.
        LibraryIRS1099FormBox.PropagateVendorFormBoxSetupToVendorLedgerEntries(
            WorkDate(), WorkDate(), VendorLedgerEntry."Vendor No.",
            VendorLedgerEntry."IRS 1099 Form No.", VendorLedgerEntry."IRS 1099 Form Box No.");

        // [THEN] The exact positive manual amount is preserved instead of the full credit memo amount.
        VerifyIRS1099ReportingAmount(
            VendorLedgerEntry, ExpectedReportingAmount, true,
            ManualCrMemoReportingAmountErr);
        LibraryVariableStorage.AssertEmpty();
    end;

    local procedure Initialize()
    begin
        LibraryVariableStorage.Clear();
        LibrarySetupStorage.Restore();
        LibraryIRSReportingPeriod.RemoveAllReportingPeriodsWithRelatedData();
        if not IsInitialized then
            LibrarySetupStorage.SaveGeneralLedgerSetup();
        LibraryERM.SetAllowPostingFromTo(WorkDate(), CalcDate('<1Y>', WorkDate()));
        LibraryTestInitialize.OnTestInitialize(Codeunit::"IRS 1099 Vendor Tests");
        if IsInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"IRS 1099 Vendor Tests");

        IsInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"IRS 1099 Vendor Tests");
    end;

    local procedure CreateAndPostGenJnlLineWithIRSData(var GenJournalLine: Record "Gen. Journal Line"; VendNo: Code[20]; PostingDate: Date; PeriodNo: Code[20]; FormNo: Code[20]; FormBoxNo: Code[20]; IRSReportingAmount: Decimal)
    begin
        LibraryJournals.CreateGenJournalLineWithBatch(
            GenJournalLine, GenJournalLine."Document Type"::Payment, GenJournalLine."Account Type"::Vendor, VendNo, LibraryRandom.RandDec(100, 2));
        GenJournalLine.Validate("Posting Date", PostingDate);
        GenJournalLine."IRS 1099 Reporting Period" := PeriodNo;
        GenJournalLine."IRS 1099 Form No." := FormNo;
        GenJournalLine."IRS 1099 Form Box No." := FormBoxNo;
        GenJournalLine."IRS 1099 Reporting Amount" := IRSReportingAmount;
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure CreateIRS1099PurchaseDocument(var PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line"; DocumentType: Enum "Purchase Document Type")
    var
        VendorNo: Code[20];
        FormNo: Code[20];
        FormBoxNo: Code[20];
    begin
        LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(WorkDate());
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(WorkDate());
        FormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(WorkDate(), FormNo);
        VendorNo := LibraryIRS1099FormBox.CreateVendorNoWithFormBox(WorkDate(), FormNo, FormBoxNo);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, DocumentType, VendorNo);
        LibraryPurchase.CreatePurchaseLineWithUnitCost(
            PurchaseLine, PurchaseHeader, LibraryInventory.CreateItemNo(), 100, 1);
        PurchaseLine.Validate("1099 Liable", true);
        PurchaseLine.Modify(true);
    end;

    local procedure CreateIRS1099PurchaseDocument(var PurchaseHeader: Record "Purchase Header"; DocumentType: Enum "Purchase Document Type")
    var
        PurchaseLine: Record "Purchase Line";
    begin
        CreateIRS1099PurchaseDocument(PurchaseHeader, PurchaseLine, DocumentType);
    end;

    local procedure PostPurchaseInvoiceForMultipleVendors(var VendorNo: array[3] of Code[20]; FormNo: Code[20]; FormBoxNo: Code[20])
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        i: Integer;
    begin
        for i := 1 to ArrayLen(VendorNo) do begin
            VendorNo[i] := LibraryPurchase.CreateVendorNo();
            LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendorNo[i]);
            LibraryPurchase.CreatePurchaseLineWithUnitCost(PurchaseLine, PurchaseHeader, LibraryInventory.CreateItemNo(), 1, 1);
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
            LibraryIRS1099FormBox.AssignFormBoxForVendorInPeriod(VendorNo[i], WorkDate(), WorkDate(), FormNo, FormBoxNo);
            Commit();
        end;
    end;

    local procedure SetVendorLedgerEntryReportingAmount(var VendorLedgerEntry: Record "Vendor Ledger Entry"; ReportingAmount: Decimal)
    begin
        VendorLedgerEntry.Validate("IRS 1099 Reporting Amount", ReportingAmount);
        VendorLedgerEntry.Modify(true);
    end;

    local procedure VerifyIRS1099FieldsOnVendorLedgerEntry(PeriodNo: Code[20]; FormNo: Code[20]; FormBoxNo: Code[20]; VendorNoFilter: Text)
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        VendorLedgerEntry.SetFilter("Vendor No.", VendorNoFilter);
        VendorLedgerEntry.FindSet();
        repeat
            VendorLedgerEntry.CalcFields(Amount);
            VendorLedgerEntry.TestField("IRS 1099 Reporting Period", PeriodNo);
            VendorLedgerEntry.TestField("IRS 1099 Form No.", FormNo);
            VendorLedgerEntry.TestField("IRS 1099 Form Box No.", FormBoxNo);
            VendorLedgerEntry.TestField("IRS 1099 Reporting Amount", VendorLedgerEntry.Amount);
            VendorLedgerEntry.TestField("IRS 1099 Subject For Reporting", true);
        until VendorLedgerEntry.Next() = 0;
    end;

    local procedure VerifyIRS1099ReportingAmount(var VendorLedgerEntry: Record "Vendor Ledger Entry"; ExpectedReportingAmount: Decimal; ExpectedSubjectForReporting: Boolean; AmountErrorMessage: Text)
    begin
        VendorLedgerEntry.Find();
        Assert.AreEqual(ExpectedReportingAmount, VendorLedgerEntry."IRS 1099 Reporting Amount", AmountErrorMessage);
        Assert.AreEqual(
            ExpectedSubjectForReporting, VendorLedgerEntry."IRS 1099 Subject For Reporting",
            ReportingStatePreservedErr);
    end;

    local procedure VerifyMixedLiabilityPostedInvoice(var VendorLedgerEntry: Record "Vendor Ledger Entry"; LiableLineNo: Integer; NonLiableLineNo: Integer)
    var
        LiablePurchaseInvoiceLine: Record "Purch. Inv. Line";
        NonLiablePurchaseInvoiceLine: Record "Purch. Inv. Line";
    begin
        LiablePurchaseInvoiceLine.Get(VendorLedgerEntry."Document No.", LiableLineNo);
        NonLiablePurchaseInvoiceLine.Get(VendorLedgerEntry."Document No.", NonLiableLineNo);
        Assert.AreEqual(true, LiablePurchaseInvoiceLine."1099 Liable", LiablePostedInvoiceLineErr);
        Assert.AreEqual(false, NonLiablePurchaseInvoiceLine."1099 Liable", NonLiablePostedInvoiceLineErr);
        VendorLedgerEntry.CalcFields(Amount);
        Assert.AreEqual(
            -(LiablePurchaseInvoiceLine."Amount Including VAT" + NonLiablePurchaseInvoiceLine."Amount Including VAT"),
            VendorLedgerEntry.Amount, PostedInvoiceTotalErr);
    end;

    local procedure VerifyVendorFormBoxSetupPage(ExpectedVendorNo: Code[20]; ExpectedPeriodNo: Code[20]; ExpectedFormNo: Code[20]; ExpectedFormBoxNo: Code[20])
    begin
        Assert.AreEqual(ExpectedVendorNo, LibraryVariableStorage.DequeueText(), 'The setup page must open on the requested vendor.');
        Assert.AreEqual(ExpectedPeriodNo, LibraryVariableStorage.DequeueText(), 'The setup page must show the current reporting period.');
        Assert.AreEqual(ExpectedFormNo, LibraryVariableStorage.DequeueText(), 'The setup page must show the assigned form.');
        Assert.AreEqual(ExpectedFormBoxNo, LibraryVariableStorage.DequeueText(), 'The setup page must show the assigned form box.');
    end;

    local procedure VerifyVendorFormBoxSetupValues(ExpectedPeriodNo: Code[20]; ExpectedFormNo: Code[20]; ExpectedFormBoxNo: Code[20]; ActualPeriodNo: Code[20]; ActualFormNo: Code[20]; ActualFormBoxNo: Code[20])
    begin
        Assert.AreEqual(ExpectedPeriodNo, ActualPeriodNo, 'The returned reporting period must match the expected period.');
        Assert.AreEqual(ExpectedFormNo, ActualFormNo, 'The returned form number must match the expected form.');
        Assert.AreEqual(ExpectedFormBoxNo, ActualFormBoxNo, 'The returned form box number must match the expected form box.');
    end;

    [RequestPageHandler]
    procedure IRS1099SuggestVendorsByVATBusPostGroupRequestPageHandler(var IRS1099SuggestVendors: TestRequestPage "IRS 1099 Suggest Vendors")
    begin
        IRS1099SuggestVendors.Vendor.SetFilter("VAT Bus. Posting Group", LibraryVariableStorage.DequeueText());
        IRS1099SuggestVendors.OK().Invoke();
    end;

    [RequestPageHandler]
    procedure IRS1099PropagateVendSetupRequestPageHandler(var IRS1099PropagateVendSetup: TestRequestPage "IRS 1099 Propagate Vend. Setup")
    var
        IRSReportingPeriod: Record "IRS Reporting Period";
    begin
        IRSReportingPeriod.Get(LibraryVariableStorage.DequeueText());
        IRS1099PropagateVendSetup.StartingDateControl.SetValue(IRSReportingPeriod."Starting Date");
        IRS1099PropagateVendSetup.EndingDateControl.SetValue(IRSReportingPeriod."Ending Date");
        IRS1099PropagateVendSetup.PurchaseDocumentsControl.SetValue(true);
        IRS1099PropagateVendSetup.VendorLedgerEntriesControl.SetValue(true);
        IRS1099PropagateVendSetup.OK().Invoke();
    end;

    [RequestPageHandler]
    procedure IRS1099PropagateLedgerOnlyRequestPageHandler(var IRS1099PropagateVendSetup: TestRequestPage "IRS 1099 Propagate Vend. Setup")
    var
        IRSReportingPeriod: Record "IRS Reporting Period";
    begin
        IRSReportingPeriod.Get(LibraryVariableStorage.DequeueText());
        IRS1099PropagateVendSetup.StartingDateControl.SetValue(IRSReportingPeriod."Starting Date");
        IRS1099PropagateVendSetup.EndingDateControl.SetValue(IRSReportingPeriod."Ending Date");
        IRS1099PropagateVendSetup.PurchaseDocumentsControl.SetValue(false);
        IRS1099PropagateVendSetup.VendorLedgerEntriesControl.SetValue(true);
        IRS1099PropagateVendSetup.OK().Invoke();
    end;

    [MessageHandler]
    procedure NoDataFoundMessageHandler(Message: Text[1024])
    begin
    end;

    [PageHandler]
    procedure VendorFormBoxSetupPageHandler(var VendorFormBoxSetup: TestPage "IRS 1099 Vendor Form Box Setup")
    begin
        LibraryVariableStorage.Enqueue(VendorFormBoxSetup."Vendor No.".Value);
        LibraryVariableStorage.Enqueue(VendorFormBoxSetup."Period No.".Value);
        LibraryVariableStorage.Enqueue(VendorFormBoxSetup."Form No.".Value);
        LibraryVariableStorage.Enqueue(VendorFormBoxSetup."Form Box No.".Value);
        VendorFormBoxSetup.Close();
    end;
}