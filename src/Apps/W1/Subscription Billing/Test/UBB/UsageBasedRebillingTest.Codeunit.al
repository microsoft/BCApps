namespace Microsoft.SubscriptionBilling;

using Microsoft.Inventory.Item;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using System.IO;

#pragma warning disable AA0210
codeunit 139694 "Usage Based Rebilling Test"
{
    Access = Internal;
    Subtype = Test;
    TestType = Uncategorized;
    TestPermissions = Disabled;

    [Test]
    procedure UsageDataBillingMetadataIsCreatedAndDeletedWithUsageBasedBilling()
    var
        UsageDataBillingMetadata: Record "Usage Data Billing Metadata";
        UsageDataImport: Record "Usage Data Import";
    begin
        // [SCENARIO] When Usage Data Billing is created, a matching Metadata record is created. When the Usage Data Billing is deleted (before invoicing), the Metadata record is deleted as well.
        // [GIVEN] Set up the initial state
        ResetAll();
        Initialize(); // Initialize necessary data and configurations
        SetupServiceObjectAndContracts(SubscriptionStartingDate);
        CreateInitialImport(UsageDataImport); // Create initial usage data import record

        // [WHEN] Process the usage data import -> Create Usage Data Billing
        ProcessData(UsageDataImport, "Processing Step"::"Create Usage Data Billing");

        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataBilling.FindLast();

        // [THEN] Check if metadata is created
        TestUsageDataBillingMetadataForRebilling(UsageDataBillingMetadata, UsageDataBilling, false);

        // [WHEN] Delete Usage Data billing
        Assert.IsFalse(UsageDataBilling.IsInvoiced(), 'Should not be invoiced');
        UsageDataBilling.Delete(true);

        // [THEN] Metadata should be deleted as well
        UsageDataBillingMetadata.Reset();
        UsageDataBillingMetadata.SetRange("Usage Data Billing Entry No.", UsageDataBilling."Entry No.");
        Assert.RecordIsEmpty(UsageDataBillingMetadata);
    end;

    [Test]
    procedure RebillingIsSet()
    var
        UsageDataBillingMetadata: Record "Usage Data Billing Metadata";
        InitialUsageDataImport: Record "Usage Data Import";
        RebillingUsageDataImport: Record "Usage Data Import";
    begin
        // [SCENARIO] When a rebilling import is processed for a period that was already invoiced, the resulting Usage Data Billing and its Metadata are marked as rebilling records.
        // [GIVEN] Set up the initial state
        ResetAll(); // Reset all data to ensure a clean state
        Initialize(); // Initialize necessary data and configurations
        SetupServiceObjectAndContracts(SubscriptionStartingDate);
        CreateInitialImport(InitialUsageDataImport); // Create initial usage data import record

        // [WHEN] Process the initial usage data import
        ProcessData(InitialUsageDataImport, "Processing Step"::"Create Usage Data Billing"); // Process the data to create usage data billing
        TestUsageDataForRebilling(UsageDataBilling, InitialUsageDataImport."Entry No.", false);
        TestUsageDataBillingMetadataForRebilling(UsageDataBillingMetadata, UsageDataBilling, false);

        // [GIVEN] Close the initial import and mark it as invoiced
        InitialUsageDataImport.SetStatus("Processing Status"::Closed);
        UsageDataBillingMetadata.Invoiced := true;
        UsageDataBillingMetadata.Modify();

        // [WHEN] Create and process the rebilling import
        CreateRebillingImport(RebillingUsageDataImport); // Create rebilling usage data import record
        ProcessData(RebillingUsageDataImport, "Processing Step"::"Create Usage Data Billing"); // Process the data to create usage data billing
        TestUsageDataForRebilling(UsageDataBilling, RebillingUsageDataImport."Entry No.", true);

        // [THEN] Assert the expected outcomes for rebilling metadata
        TestUsageDataBillingMetadataForRebilling(UsageDataBillingMetadata, UsageDataBilling, true);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    procedure ServiceCommitmentNextBillingDateIsSetToRebillingDate()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ServiceCommitment: Record "Subscription Line";
        UsageDataGenericImport: Record "Usage Data Generic Import";
        InitialUsageDataImport: Record "Usage Data Import";
        RebillingUsageDataImport: Record "Usage Data Import";
    begin
        // [SCENARIO] When a rebilling import is processed, the Subscription Line's Next Billing Date is reset to the rebilling period start date, allowing the contract to be re-invoiced from that date onwards.
        // [GIVEN] Set up the initial state
        ResetAll(); // Reset all data to ensure a clean state
        Initialize(); // Initialize necessary data and configurations
        SetupServiceObjectAndContracts(SubscriptionStartingDate);

        // [GIVEN] Setup and post first billing
        PostDocument := true;
        CreateInitialImport(InitialUsageDataImport); // Create initial usage data import record
        ProcessData(InitialUsageDataImport, "Processing Step"::"Process Usage Data Billing"); // Process the data to create usage data billing

        // [THEN] Verify setup
        UsageDataGenericImport.SetCurrentKey("Billing Period Start Date");
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", InitialUsageDataImport."Entry No.");
        Assert.AreEqual(1, UsageDataGenericImport.Count(), 'Expected one line to be imported in the first import, but found a different count.');
        UsageDataGenericImport.FindFirst(); // initial import
        TestAndCompareBillingPeriodStartAndEndDate(CalcDate('<-CY>', WorkDate()), CalcDate('<CY>', WorkDate())
                                                    , UsageDataGenericImport."Billing Period Start Date", UsageDataGenericImport."Billing Period End Date");

        // [WHEN] Post the rebilling usage data import
        RebillingUsageDataImport.CollectCustomerContractsAndCreateInvoices(InitialUsageDataImport);

        // [THEN] Check invoice and usage data billing line
        SalesInvoiceHeader.SetRange("Sell-to Customer No.", Customer."No.");
        SalesInvoiceHeader.FindFirst();
        SalesInvoiceHeader.TestField("Recurring Billing", true);
        UsageDataBilling.Reset();
        UsageDataBilling.FilterOnDocumentTypeAndDocumentNo("Service Partner"::Customer, UsageDataBilling."Document Type"::"Posted Invoice", SalesInvoiceHeader."No.");
        Assert.AreEqual(1, UsageDataBilling.Count(), 'Expected one usage data billing to be invoiced, but found a different count.');
        UsageDataBilling.FindFirst();

        // [THEN] Check Subscription Line
        ServiceCommitment.Get(UsageDataBilling."Subscription Line Entry No.");
        Assert.AreEqual(CalcDate('<CY+1D>', WorkDate()), ServiceCommitment."Next Billing Date", 'Expected Next Billing Date to be the day after the end of the year, but it was different.');

        // [GIVEN] Setup and prepare follow-up billing
        PostDocument := false;
        CreateRebillingImportWithFollowupLine(RebillingUsageDataImport); // Create rebilling usage data import record with follow-up line
        ProcessData(RebillingUsageDataImport, "Processing Step"::"Process Usage Data Billing"); // Process the data to create usage data billing

        // [THEN] Verify setup
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", RebillingUsageDataImport."Entry No.");
        Assert.AreEqual(2, UsageDataGenericImport.Count(), 'Expected two lines to be imported in rebilling and follow-up import, but found a different count.');
        UsageDataGenericImport.FindSet(); // rebilling of initial import
        TestAndCompareBillingPeriodStartAndEndDate(WorkDate(), CalcDate('<CY>', WorkDate())
                                            , UsageDataGenericImport."Billing Period Start Date", UsageDataGenericImport."Billing Period End Date");
        UsageDataGenericImport.Next(); // follow-up billing of next year
        TestAndCompareBillingPeriodStartAndEndDate(CalcDate('<CY+1D>', WorkDate()), CalcDate('<CY+1Y>', WorkDate())
                                    , UsageDataGenericImport."Billing Period Start Date", UsageDataGenericImport."Billing Period End Date");

        // [THEN] Check Subscription Line
        ServiceCommitment.Get(ServiceCommitment."Entry No.");
        Assert.AreEqual(WorkDate(), ServiceCommitment."Next Billing Date", 'Expected Service Commitment Next Billing Date to be reset to the rebilling date, but it was different.');

        // [WHEN] Create sales invoice
        RebillingUsageDataImport.CollectCustomerContractsAndCreateInvoices(RebillingUsageDataImport);

        // [THEN] Check usage data billing line
        UsageDataBilling.Reset();
        UsageDataBilling.SetCurrentKey("Charge Start Date");
        UsageDataBilling.SetRange("Usage Data Import Entry No.", RebillingUsageDataImport."Entry No.");
        UsageDataBilling.SetRange(Partner, "Service Partner"::Customer);
        UsageDataBilling.FindFirst();
        TestAndCompareBillingPeriodStartAndEndDate(WorkDate(), CalcDate('<CY>', WorkDate())
                            , UsageDataBilling."Charge Start Date", UsageDataBilling."Charge End Date");
        Assert.AreEqual(2, UsageDataBilling.Count(), 'Expected two usage data billing lines to be created, but found a different count.');

        UsageDataBilling.FindFirst();
        // [THEN] Check Subscription Line
        ServiceCommitment.Get(UsageDataBilling."Subscription Line Entry No.");
        Assert.AreEqual(CalcDate('<CY+1Y+1D>', WorkDate()), ServiceCommitment."Next Billing Date", 'Expected Next Billing Date to be the day after the end of the year, but it was different.');
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    procedure OneBillingLineIsCreatedForEveryRebillingUsageDataLine()
    var
        BillingLine: Record "Billing Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ServiceCommitment: Record "Subscription Line";
        UsageDataGenericImport: Record "Usage Data Generic Import";
        InitialUsageDataImport: Record "Usage Data Import";
        RebillingUsageDataImport: Record "Usage Data Import";
        BillingFromDate: Date;
        BillingToDate: Date;
    begin
        // [SCENARIO] When a rebilling import contains multiple usage data lines (e.g. a rebilling line and a follow-up line), exactly one Billing Line is created for each Usage Data Billing line with the correct billing period dates.
        // [GIVEN] Set up the initial state
        ResetAll(); // Reset all data to ensure a clean state
        Initialize(); // Initialize necessary data and configurations
        SetupServiceObjectAndContracts(SubscriptionStartingDate);

        // [GIVEN] Setup and post first billing
        PostDocument := true;
        CreateInitialImport(InitialUsageDataImport); // Create initial usage data import record
        ProcessData(InitialUsageDataImport, "Processing Step"::"Process Usage Data Billing"); // Process the data to create usage data billing

        // [THEN] Verify setup
        UsageDataGenericImport.SetCurrentKey("Billing Period Start Date");
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", InitialUsageDataImport."Entry No.");
        Assert.AreEqual(1, UsageDataGenericImport.Count(), 'Expected one line to be imported in the first import, but found a different count.');
        UsageDataGenericImport.FindFirst(); // initial import
        TestAndCompareBillingPeriodStartAndEndDate(CalcDate('<-CY>', WorkDate()), CalcDate('<CY>', WorkDate())
            , UsageDataGenericImport."Billing Period Start Date", UsageDataGenericImport."Billing Period End Date");
        // [WHEN] Post the rebilling usage data import
        RebillingUsageDataImport.CollectCustomerContractsAndCreateInvoices(RebillingUsageDataImport);

        // [THEN] Check invoice and usage data billing line
        SalesInvoiceHeader.SetRange("Sell-to Customer No.", Customer."No.");
        SalesInvoiceHeader.FindFirst();
        SalesInvoiceHeader.TestField("Recurring Billing", true);
        UsageDataBilling.FilterOnDocumentTypeAndDocumentNo("Service Partner"::Customer, UsageDataBilling."Document Type"::"Posted Invoice", SalesInvoiceHeader."No.");
        Assert.AreEqual(1, UsageDataBilling.Count(), 'Expected one usage data billing to be invoiced, but found a different count.');
        UsageDataBilling.FindFirst();

        // [THEN] Check Subscription Line
        ServiceCommitment.Get(UsageDataBilling."Subscription Line Entry No.");
        Assert.AreEqual(CalcDate('<CY+1D>', WorkDate()), ServiceCommitment."Next Billing Date", 'Expected Next Billing Date to be the day after the end of the year, but it was different.');

        // [GIVEN] Setup and prepare follow-up billing
        PostDocument := false;
        CreateRebillingImportWithFollowupLine(RebillingUsageDataImport); // Create rebilling usage data import record with follow-up line
        ProcessData(RebillingUsageDataImport, "Processing Step"::"Process Usage Data Billing"); // Process the data to create usage data billing

        // [THEN] Verify setup
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", RebillingUsageDataImport."Entry No.");
        Assert.AreEqual(2, UsageDataGenericImport.Count(), 'Expected two lines to be imported in rebilling and follow-up import, but found a different count.');
        UsageDataGenericImport.FindSet(); // rebilling of initial import
        TestAndCompareBillingPeriodStartAndEndDate(WorkDate(), CalcDate('<CY>', WorkDate())
                        , UsageDataGenericImport."Billing Period Start Date", UsageDataGenericImport."Billing Period End Date");
        UsageDataGenericImport.Next(); // follow-up billing of next year
        TestAndCompareBillingPeriodStartAndEndDate(CalcDate('<CY+1D>', WorkDate()), CalcDate('<CY+1Y>', WorkDate())
                        , UsageDataGenericImport."Billing Period Start Date", UsageDataGenericImport."Billing Period End Date");

        // [WHEN] Create sales invoice
        RebillingUsageDataImport.CollectCustomerContractsAndCreateInvoices(RebillingUsageDataImport);

        // [THEN] Check usage data billing line
        UsageDataBilling.Reset();
        UsageDataBilling.SetRange("Usage Data Import Entry No.", RebillingUsageDataImport."Entry No.");
        UsageDataBilling.SetRange(Partner, "Service Partner"::Customer);
        Assert.AreEqual(2, UsageDataBilling.Count(), 'Expected two usage data billing lines to be created, but found a different count.');
        UsageDataBilling.FindFirst();

        // [THEN] Check Subscription Line
        ServiceCommitment.Get(UsageDataBilling."Subscription Line Entry No.");
        Assert.AreEqual(CalcDate('<CY+1Y+1D>', WorkDate()), ServiceCommitment."Next Billing Date", 'Expected Next Billing Date to be the day after the end of the year, but it was different.');

        BillingLine.SetCurrentKey("Billing from");
        BillingLine.SetRange("Subscription Header No.", ServiceObject."No.");
        BillingLine.FindFirst();
        BillingFromDate := UsageDataBilling."Charge Start Date";
        BillingToDate := CalcDate('<CY>', WorkDate());
        TestAndCompareBillingPeriodStartAndEndDate(BillingFromDate, BillingToDate
                    , BillingLine."Billing from", BillingLine."Billing to");
        Assert.AreEqual(2, BillingLine.Count(), 'Expected two billing lines to be created, but found a different count.');
    end;

    [Test]
    procedure SubscriptionQuantityIsIncreasedOnceOnRebillingWithCustomerAndVendorLine()
    var
        RebillingUsageDataBilling: Record "Usage Data Billing";
        UsageDataBillingMetadata: Record "Usage Data Billing Metadata";
        InitialUsageDataImport: Record "Usage Data Import";
        RebillingUsageDataImport: Record "Usage Data Import";
        QuantityBeforeRebilling: Decimal;
    begin
        // [SCENARIO] A rebilling import billed through a customer and a vendor Subscription Line adds the rebilled quantity to the Subscription exactly once.
        // [GIVEN] A Subscription with a customer and a vendor Subscription Line (Usage Quantity), whose initial usage data was processed and invoiced
        ResetAll();
        Initialize();
        SetupServiceObjectAndContracts(SubscriptionStartingDate);
        CreateInitialImport(InitialUsageDataImport);
        ProcessData(InitialUsageDataImport, "Processing Step"::"Process Usage Data Billing");
        InitialUsageDataImport.SetStatus("Processing Status"::Closed);
        UsageDataBilling.Reset();
        UsageDataBilling.SetRange("Usage Data Import Entry No.", InitialUsageDataImport."Entry No.");
        UsageDataBilling.FindSet();
        repeat
            UsageDataBillingMetadata.SetRange("Usage Data Billing Entry No.", UsageDataBilling."Entry No.");
            UsageDataBillingMetadata.ModifyAll(Invoiced, true, false);
        until UsageDataBilling.Next() = 0;
        ServiceObject.Get(ServiceObject."No.");
        QuantityBeforeRebilling := ServiceObject.Quantity;

        // [WHEN] A rebilling import with quantity 10 is processed
        CreateRebillingImport(RebillingUsageDataImport);
        ProcessData(RebillingUsageDataImport, "Processing Step"::"Process Usage Data Billing");

        // [THEN] The rebilling import is billed through both the customer and the vendor Subscription Line
        RebillingUsageDataBilling.SetRange("Usage Data Import Entry No.", RebillingUsageDataImport."Entry No.");
        RebillingUsageDataBilling.SetRange(Rebilling, true);
        RebillingUsageDataBilling.SetRange(Partner, "Service Partner"::Customer);
        Assert.RecordIsNotEmpty(RebillingUsageDataBilling);
        RebillingUsageDataBilling.SetRange(Partner, "Service Partner"::Vendor);
        Assert.RecordIsNotEmpty(RebillingUsageDataBilling);

        // [THEN] The Subscription quantity is increased by the rebilled quantity only once
        ServiceObject.Get(ServiceObject."No.");
        Assert.AreEqual(QuantityBeforeRebilling + 10, ServiceObject.Quantity, 'The rebilled quantity must be added to the Subscription quantity exactly once.');
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocumentPageHandler,GetVendorContractLinesPageHandler,MessageHandler')]
    procedure GetVendorContractLinesCreatesPurchaseLinePerOpenUsageDataPeriodAfterRebilling()
    var
        PurchaseHeader: Record "Purchase Header";
        RebillingUsageDataImport: Record "Usage Data Import";
    begin
        // [SCENARIO] Get Vendor Subscription Contract Lines on a purchase invoice creates one purchase line for the rebilling period and one for the follow-up period, as creating the vendor invoice from the usage data does.
        // [GIVEN] A vendor Subscription Line whose initial usage data is invoiced, and a processed rebilling import with a rebilling line and a follow-up line
        SetupVendorRebillingWithFollowupLine(RebillingUsageDataImport);

        // [WHEN] Get Vendor Subscription Contract Lines is invoked on a new purchase invoice and the vendor Subscription Line is selected with the default Billing to Date
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");
        PurchaseHeader.RunGetVendorContractLines();

        // [THEN] The purchase invoice has one line per open usage data period, and each vendor usage data billing is linked to its own line
        TestPurchaseLinesPerVendorUsageDataBilling(PurchaseHeader, RebillingUsageDataImport);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocumentPageHandler,MessageHandler')]
    procedure CreateVendorInvoiceFromUsageDataCreatesPurchaseLinePerOpenUsageDataPeriodAfterRebilling()
    var
        PurchaseHeader: Record "Purchase Header";
        UsageDataBillingForInvoice: Record "Usage Data Billing";
        RebillingUsageDataImport: Record "Usage Data Import";
    begin
        // [SCENARIO] Creating the vendor invoice from a rebilling import with a follow-up line creates one purchase line for the rebilling period and one for the follow-up period.
        // [GIVEN] A vendor Subscription Line whose initial usage data is invoiced, and a processed rebilling import with a rebilling line and a follow-up line
        SetupVendorRebillingWithFollowupLine(RebillingUsageDataImport);

        // [WHEN] The vendor invoice is created from the rebilling import
        RebillingUsageDataImport.CollectVendorContractsAndCreateInvoices(RebillingUsageDataImport);

        // [THEN] The purchase invoice has one line per open usage data period, and each vendor usage data billing is linked to its own line
        UsageDataBillingForInvoice.SetRange("Usage Data Import Entry No.", RebillingUsageDataImport."Entry No.");
        UsageDataBillingForInvoice.SetRange(Partner, "Service Partner"::Vendor);
        UsageDataBillingForInvoice.FindFirst();
        PurchaseHeader.Get(PurchaseHeader."Document Type"::Invoice, UsageDataBillingForInvoice."Document No.");
        TestPurchaseLinesPerVendorUsageDataBilling(PurchaseHeader, RebillingUsageDataImport);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocumentPageHandler,GetVendorContractLinesWithBillingToDatePageHandler,MessageHandler')]
    procedure GetVendorContractLinesBillsUsageDataOnlyUpToEnteredBillingToDate()
    var
        PurchaseHeader: Record "Purchase Header";
        RebillingUsageDataImport: Record "Usage Data Import";
    begin
        // [SCENARIO] Get Vendor Subscription Contract Lines proposes the end of the last open usage data period, and an earlier Billing to Date leaves the later usage data open.
        // [GIVEN] A vendor Subscription Line whose initial usage data is invoiced, and a processed rebilling import with a rebilling line and a follow-up line
        SetupVendorRebillingWithFollowupLine(RebillingUsageDataImport);

        // [WHEN] Get Vendor Subscription Contract Lines is invoked on a new purchase invoice and the end of the rebilling period is entered as Billing to Date
        ProposedBillingToDate := 0D;
        EnteredBillingToDate := CalcDate('<CY>', WorkDate());
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");
        PurchaseHeader.RunGetVendorContractLines();

        // [THEN] The end of the follow-up period was proposed
        Assert.AreEqual(CalcDate('<CY+1Y>', WorkDate()), ProposedBillingToDate, 'Billing to Date must default to the end of the last open usage data period.');

        // [THEN] Only the rebilling period is invoiced, the follow-up usage data stays open and is billed next
        TestOnlyRebillingPeriodIsInvoiced(PurchaseHeader, RebillingUsageDataImport);
        Assert.AreEqual(CalcDate('<CY+1D>', WorkDate()), GetNextBillingDate(RebillingUsageDataImport, "Service Partner"::Vendor), 'Next Billing Date must be the start of the open follow-up period.');
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocumentPageHandler,GetVendorContractLinesPageHandler,MessageHandler')]
    procedure GetVendorContractLinesBillsOpenUsageDataBeforeNextBillingDate()
    var
        PurchaseHeader: Record "Purchase Header";
        SubscriptionLine: Record "Subscription Line";
        VendorUsageDataBilling: Record "Usage Data Billing";
        RebillingUsageDataImport: Record "Usage Data Import";
    begin
        // [SCENARIO] With the proposed Billing to Date, Get Vendor Subscription Contract Lines also bills open usage data that starts before Next Billing Date.
        // [GIVEN] A vendor Subscription Line with an open rebilling and an open follow-up period, whose Next Billing Date is the start of the follow-up period
        SetupVendorRebillingWithFollowupLine(RebillingUsageDataImport);
        FindUsageDataBilling(VendorUsageDataBilling, RebillingUsageDataImport, "Service Partner"::Vendor);
        SubscriptionLine.Get(VendorUsageDataBilling."Subscription Line Entry No.");
        SubscriptionLine."Next Billing Date" := CalcDate('<CY+1D>', WorkDate());
        SubscriptionLine.Modify(false);

        // [WHEN] Get Vendor Subscription Contract Lines is invoked on a new purchase invoice and the vendor Subscription Line is selected with the default Billing to Date
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");
        PurchaseHeader.RunGetVendorContractLines();

        // [THEN] The purchase invoice has one line per open usage data period
        TestPurchaseLinesPerVendorUsageDataBilling(PurchaseHeader, RebillingUsageDataImport);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocumentPageHandler,GetVendorContractLinesWithBillingToDatePageHandler,MessageHandler')]
    procedure GetVendorContractLinesBillsOpenUsageDataBeforeNextBillingDateUpToEnteredBillingToDate()
    var
        PurchaseHeader: Record "Purchase Header";
        RebillingUsageDataImport: Record "Usage Data Import";
    begin
        // [SCENARIO] Open usage data that starts before Next Billing Date is billed when its end is entered as Billing to Date, and the later usage data stays open.
        // [GIVEN] A vendor Subscription Line with an open rebilling and an open follow-up period, whose Next Billing Date is the start of the follow-up period
        SetupVendorRebillingWithFollowupLine(RebillingUsageDataImport);
        SetNextBillingDate(RebillingUsageDataImport, CalcDate('<CY+1D>', WorkDate()));

        // [WHEN] Get Vendor Subscription Contract Lines is invoked on a new purchase invoice and the end of the rebilling period is entered as Billing to Date
        EnteredBillingToDate := CalcDate('<CY>', WorkDate());
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");
        PurchaseHeader.RunGetVendorContractLines();

        // [THEN] Only the rebilling period is invoiced, the follow-up usage data stays open and is billed next
        TestOnlyRebillingPeriodIsInvoiced(PurchaseHeader, RebillingUsageDataImport);
        Assert.AreEqual(CalcDate('<CY+1D>', WorkDate()), GetNextBillingDate(RebillingUsageDataImport, "Service Partner"::Vendor), 'Next Billing Date must be the start of the open follow-up period.');
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocumentPageHandler,GetVendorContractLinesWithBillingToDatePageHandler,MessageHandler')]
    procedure GetVendorContractLinesBillsAllOpenUsageDataWhenLastPeriodEndIsEntered()
    var
        PurchaseHeader: Record "Purchase Header";
        RebillingUsageDataImport: Record "Usage Data Import";
    begin
        // [SCENARIO] Entering the proposed Billing to Date bills the same open usage data periods as leaving the proposal unchanged.
        // [GIVEN] A vendor Subscription Line with an open rebilling and an open follow-up period, whose Next Billing Date is the start of the follow-up period
        SetupVendorRebillingWithFollowupLine(RebillingUsageDataImport);
        SetNextBillingDate(RebillingUsageDataImport, CalcDate('<CY+1D>', WorkDate()));

        // [WHEN] Get Vendor Subscription Contract Lines is invoked on a new purchase invoice and the end of the follow-up period is entered as Billing to Date
        EnteredBillingToDate := CalcDate('<CY+1Y>', WorkDate());
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");
        PurchaseHeader.RunGetVendorContractLines();

        // [THEN] The purchase invoice has one line per open usage data period
        TestPurchaseLinesPerVendorUsageDataBilling(PurchaseHeader, RebillingUsageDataImport);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocumentPageHandler,GetVendorContractLinesWithBillingToDatePageHandler,MessageHandler')]
    procedure GetVendorContractLinesDoesNotBillPeriodWithoutUsageDataBeforeNextBillingDate()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        RebillingUsageDataImport: Record "Usage Data Import";
        NextBillingDate: Date;
    begin
        // [SCENARIO] With an entered Billing to Date, a period between older open usage data and Next Billing Date that has no open usage data is not billed again.
        // [GIVEN] A vendor Subscription Line with an open rebilling, one year without open usage data, and an open follow-up period that starts on Next Billing Date
        SetupVendorRebillingWithFollowupLine(RebillingUsageDataImport);
        NextBillingDate := MoveFollowupPeriodByOneYear(RebillingUsageDataImport);

        // [WHEN] Get Vendor Subscription Contract Lines is invoked on a new purchase invoice and the end of the follow-up period is entered as Billing to Date
        EnteredBillingToDate := CalcDate('<CY>', NextBillingDate);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");
        PurchaseHeader.RunGetVendorContractLines();

        // [THEN] No purchase line is created for the year without open usage data
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange("Recurring Billing from", CalcDate('<CY+1D>', WorkDate()), NextBillingDate - 1);
        Assert.RecordIsEmpty(PurchaseLine);

        // [THEN] The follow-up period is billed
        PurchaseLine.SetRange("Recurring Billing from", NextBillingDate);
        Assert.RecordCount(PurchaseLine, 1);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocumentPageHandler,GetVendorContractLinesWithBillingToDatePageHandler,MessageHandler')]
    procedure GetVendorContractLinesKeepsNextBillingDateWhenBillingToDateIsBeforeOpenUsageData()
    var
        PurchaseHeader: Record "Purchase Header";
        RebillingUsageDataImport: Record "Usage Data Import";
        NextBillingDate: Date;
    begin
        // [SCENARIO] A Billing to Date before all open usage data bills nothing and does not change Next Billing Date.
        // [GIVEN] A vendor Subscription Line with an open rebilling and an open follow-up period, whose Next Billing Date is the start of the follow-up period
        SetupVendorRebillingWithFollowupLine(RebillingUsageDataImport);
        NextBillingDate := CalcDate('<CY+1D>', WorkDate());
        SetNextBillingDate(RebillingUsageDataImport, NextBillingDate);

        // [WHEN] Get Vendor Subscription Contract Lines is invoked on a new purchase invoice and a date before the rebilling period is entered as Billing to Date
        EnteredBillingToDate := WorkDate() - 1;
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");
        PurchaseHeader.RunGetVendorContractLines();

        // [THEN] Next Billing Date is unchanged
        Assert.AreEqual(NextBillingDate, GetNextBillingDate(RebillingUsageDataImport, "Service Partner"::Vendor), 'Next Billing Date must not change when nothing is billed.');
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocumentPageHandler,GetVendorContractLinesWithBillingToDatePageHandler,MessageHandler')]
    procedure GetVendorContractLinesBillsSeveralOpenUsageDataPeriodsBeforeNextBillingDate()
    var
        PurchaseHeader: Record "Purchase Header";
        RebillingUsageDataImport: Record "Usage Data Import";
    begin
        // [SCENARIO] With an entered Billing to Date, every open usage data period that adjoins Next Billing Date without a gap is billed.
        // [GIVEN] A vendor Subscription Line with two consecutive open usage data periods, both before Next Billing Date
        SetupVendorRebillingWithFollowupLine(RebillingUsageDataImport);
        SetNextBillingDate(RebillingUsageDataImport, CalcDate('<CY+1Y+1D>', WorkDate()));

        // [WHEN] Get Vendor Subscription Contract Lines is invoked on a new purchase invoice and the end of the second period is entered as Billing to Date
        EnteredBillingToDate := CalcDate('<CY+1Y>', WorkDate());
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");
        PurchaseHeader.RunGetVendorContractLines();

        // [THEN] The purchase invoice has one line per open usage data period
        TestPurchaseLinesPerVendorUsageDataBilling(PurchaseHeader, RebillingUsageDataImport);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocumentPageHandler,GetTwoVendorContractLinesPageHandler,MessageHandler')]
    procedure GetVendorContractLinesUsesBillingToDateOfEachSelectedLine()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        RegularSubscription: Record "Subscription Header";
        RebillingUsageDataImport: Record "Usage Data Import";
        RegularVendorContract: Record "Vendor Subscription Contract";
    begin
        // [SCENARIO] When several Subscription Lines are selected in Get Vendor Subscription Contract Lines, each one is billed up to its own Billing to Date.
        // [GIVEN] A usage based vendor Subscription Line with a rebilling and a follow-up period, and a monthly Subscription Line without usage data in another contract of the same vendor
        SetupVendorRebillingWithFollowupLine(RebillingUsageDataImport);
        ContractTestLibrary.CreateVendorContractAndCreateContractLinesForItems(RegularVendorContract, RegularSubscription, Vendor."No.");

        // [WHEN] The usage based line is selected with the end of the rebilling period as Billing to Date, and the monthly line with its default
        EnteredBillingToDate := CalcDate('<CY>', WorkDate());
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");
        PurchaseHeader.RunGetVendorContractLines();

        // [THEN] The usage based line is invoiced for the rebilling period only
        TestOnlyRebillingPeriodIsInvoiced(PurchaseHeader, RebillingUsageDataImport);

        // [THEN] The monthly line is invoiced for one month
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange(Type, PurchaseLine.Type::Item);
        PurchaseLine.SetRange("Recurring Billing to", CalcDate('<1M-1D>', WorkDate()));
        Assert.AreEqual(1, PurchaseLine.Count(), 'The monthly Subscription Line must be billed up to its own Billing to Date.');
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocumentPageHandler,MessageHandler')]
    procedure DeletingPurchaseInvoiceResetsNextBillingDateToRebillingPeriod()
    var
        BillingLine: Record "Billing Line";
        BillingTemplate: Record "Billing Template";
        PurchaseHeader: Record "Purchase Header";
        VendorUsageDataBilling: Record "Usage Data Billing";
        RebillingUsageDataImport: Record "Usage Data Import";
        BillingProposal: Codeunit "Billing Proposal";
    begin
        // [SCENARIO] Deleting a purchase invoice with a rebilling and a follow-up period sets Next Billing Date back to the rebilling period, so that the next billing proposal includes it.
        // [GIVEN] A purchase invoice created from a rebilling import with a rebilling line and a follow-up line
        SetupVendorRebillingWithFollowupLine(RebillingUsageDataImport);
        RebillingUsageDataImport.CollectVendorContractsAndCreateInvoices(RebillingUsageDataImport);
        FindUsageDataBilling(VendorUsageDataBilling, RebillingUsageDataImport, "Service Partner"::Vendor);
        PurchaseHeader.Get(PurchaseHeader."Document Type"::Invoice, VendorUsageDataBilling."Document No.");

        // [WHEN] The purchase invoice is deleted
        PurchaseHeader.Delete(true);

        // [THEN] Next Billing Date is the start of the rebilling period
        Assert.AreEqual(WorkDate(), GetNextBillingDate(RebillingUsageDataImport, "Service Partner"::Vendor), 'Next Billing Date must be reset to the start of the rebilling period.');

        // [THEN] A billing proposal with a billing date in the rebilling period contains that period
        ContractTestLibrary.CreateDefaultRecurringBillingTemplateForServicePartner(BillingTemplate, "Service Partner"::Vendor);
        ContractTestLibrary.BillingProposalCreateBillingProposal(BillingProposal, BillingTemplate.Code, WorkDate(), 0D);
        BillingLine.SetRange("Subscription Line Entry No.", VendorUsageDataBilling."Subscription Line Entry No.");
        BillingLine.SetRange("Billing from", WorkDate());
        Assert.AreEqual(1, BillingLine.Count(), 'The billing proposal must contain the rebilling period.');
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    procedure DeletingSalesInvoiceResetsNextBillingDateToRebillingPeriod()
    var
        SalesHeader: Record "Sales Header";
        CustomerUsageDataBilling: Record "Usage Data Billing";
        InitialUsageDataImport: Record "Usage Data Import";
        RebillingUsageDataImport: Record "Usage Data Import";
    begin
        // [SCENARIO] Deleting a sales invoice with a rebilling and a follow-up period sets Next Billing Date back to the rebilling period.
        // [GIVEN] A customer Subscription Line whose initial usage data is invoiced
        ResetAll();
        Initialize();
        SetupServiceObjectAndContracts(SubscriptionStartingDate);
        CreateInitialImport(InitialUsageDataImport);
        ProcessData(InitialUsageDataImport, "Processing Step"::"Process Usage Data Billing");
        PostDocument := true;
        InitialUsageDataImport.CollectCustomerContractsAndCreateInvoices(InitialUsageDataImport);

        // [GIVEN] A sales invoice created from a rebilling import with a rebilling line and a follow-up line
        CreateRebillingImportWithFollowupLine(RebillingUsageDataImport);
        ProcessData(RebillingUsageDataImport, "Processing Step"::"Process Usage Data Billing");
        PostDocument := false;
        RebillingUsageDataImport.CollectCustomerContractsAndCreateInvoices(RebillingUsageDataImport);
        FindUsageDataBilling(CustomerUsageDataBilling, RebillingUsageDataImport, "Service Partner"::Customer);
        SalesHeader.Get(SalesHeader."Document Type"::Invoice, CustomerUsageDataBilling."Document No.");

        // [WHEN] The sales invoice is deleted
        SalesHeader.Delete(true);

        // [THEN] Next Billing Date is the start of the rebilling period
        Assert.AreEqual(WorkDate(), GetNextBillingDate(RebillingUsageDataImport, "Service Partner"::Customer), 'Next Billing Date must be reset to the start of the rebilling period.');
    end;

    local procedure SetNextBillingDate(UsageDataImport: Record "Usage Data Import"; NewNextBillingDate: Date)
    var
        SubscriptionLine: Record "Subscription Line";
        VendorUsageDataBilling: Record "Usage Data Billing";
    begin
        FindUsageDataBilling(VendorUsageDataBilling, UsageDataImport, "Service Partner"::Vendor);
        SubscriptionLine.Get(VendorUsageDataBilling."Subscription Line Entry No.");
        SubscriptionLine."Next Billing Date" := NewNextBillingDate;
        SubscriptionLine.Modify(false);
    end;

    local procedure MoveFollowupPeriodByOneYear(UsageDataImport: Record "Usage Data Import") NewStartDate: Date
    var
        VendorUsageDataBilling: Record "Usage Data Billing";
    begin
        FindUsageDataBilling(VendorUsageDataBilling, UsageDataImport, "Service Partner"::Vendor);
        VendorUsageDataBilling.SetRange("Charge Start Date", CalcDate('<CY+1D>', WorkDate()));
        VendorUsageDataBilling.FindFirst();
        NewStartDate := CalcDate('<CY+1Y+1D>', WorkDate());
        VendorUsageDataBilling."Charge Start Date" := NewStartDate;
        VendorUsageDataBilling."Charge End Date" := CalcDate('<CY>', NewStartDate);
        VendorUsageDataBilling.Modify(false);
        SetNextBillingDate(UsageDataImport, NewStartDate);
    end;

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Usage Based Rebilling Test");

        if Initialized then
            exit;

        SubscriptionStartingDate := CalcDate('<-CY>', WorkDate());
        SubscriptionEndingDate := CalcDate('<CY>', WorkDate());

        UBBTestLibrary.CreateUsageDataSupplier(UsageDataSupplier, Enum::"Usage Data Supplier Type"::Generic, true, Enum::"Vendor Invoice Per"::Import);
        UBBTestLibrary.CreateGenericImportSettings(GenericImportSettings, UsageDataSupplier."No.", true, true);

        SetupDataExchangeDefinition();
        UBBTestLibrary.ConnectDataExchDefinitionToUsageDataGenericSettings(DataExchDef.Code, GenericImportSettings);
        SetupUsageDataCustomerAndSubscription();

        Initialized := true;
    end;

    local procedure CreateInitialImport(var UsageDataImport: Record "Usage Data Import")
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
        BillingPeriodEndingDate: Date;
        BillingPeriodStartingDate: Date;
    begin
        BillingPeriodStartingDate := CalcDate('<-CY>', WorkDate());
        BillingPeriodEndingDate := CalcDate('<CY>', WorkDate());

        UBBTestLibrary.CreateUsageDataImport(UsageDataImport, UsageDataSupplier."No.");
        RRef.GetTable(UsageDataGenericImport);
        UsageDataBlob.InsertFromUsageDataImport(UsageDataImport);
        UBBTestLibrary.CreateUsageDataCSVFileBasedOnRecordAndImportToUsageDataBlob(
            UsageDataBlob,
            RRef,
            GetCustomerId(),
            GetSubscriptionId(),
            ServiceObject."No.",
            ServiceCommitmentGlobal."Entry No.",
            BillingPeriodStartingDate,
            BillingPeriodEndingDate,
            SubscriptionStartingDate,
            SubscriptionEndingDate,
            10);
    end;

    local procedure CreateRebillingImport(var UsageDataImport: Record "Usage Data Import")
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
        BillingPeriodEndingDate: Date;
        BillingPeriodStartingDate: Date;
    begin
        BillingPeriodStartingDate := WorkDate();
        BillingPeriodEndingDate := CalcDate('<CY>', WorkDate());

        UBBTestLibrary.CreateUsageDataImport(UsageDataImport, UsageDataSupplier."No.");
        RRef.GetTable(UsageDataGenericImport);
        UsageDataBlob.InsertFromUsageDataImport(UsageDataImport);
        UBBTestLibrary.CreateUsageDataCSVFileBasedOnRecordAndImportToUsageDataBlob(
            UsageDataBlob,
            RRef,
            GetCustomerId(),
            GetSubscriptionId(),
            ServiceObject."No.",
            ServiceCommitmentGlobal."Entry No.",
            BillingPeriodStartingDate,
            BillingPeriodEndingDate,
            SubscriptionStartingDate,
            SubscriptionEndingDate,
            10);
    end;

    local procedure CreateRebillingImportWithFollowupLine(var UsageDataImport: Record "Usage Data Import")
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
        BillingPeriodEndingDate: Date;
        BillingPeriodStartingDate: Date;
        FieldCount: Integer;
        OutStr: OutStream;
    begin
        UBBTestLibrary.CreateUsageDataImport(UsageDataImport, UsageDataSupplier."No.");
        RRef.GetTable(UsageDataGenericImport);
        UsageDataBlob.InsertFromUsageDataImport(UsageDataImport);

        UsageDataBlob.Data.CreateOutStream(OutStr, TextEncoding::UTF8);
        FieldCount := RRef.FieldCount();
        UBBTestLibrary.CreateOutStreamHeaders(UsageDataBlob, OutStr, RRef, FieldCount);

        BillingPeriodStartingDate := WorkDate();
        BillingPeriodEndingDate := CalcDate('<CY>', WorkDate());
        UBBTestLibrary.CreateOutStreamData(
            UsageDataBlob,
            OutStr,
            RRef,
            FieldCount,
            GetCustomerId(),
            GetSubscriptionId(),
            ServiceObject."No.",
            ServiceCommitmentGlobal."Entry No.",
            BillingPeriodStartingDate,
            BillingPeriodEndingDate,
            SubscriptionStartingDate,
            SubscriptionEndingDate,
            10);

        BillingPeriodStartingDate := CalcDate('<CY+1D>', WorkDate());
        BillingPeriodEndingDate := CalcDate('<CY+1Y>', WorkDate());
        UBBTestLibrary.CreateOutStreamData(
            UsageDataBlob,
            OutStr,
            RRef,
            FieldCount,
            GetCustomerId(),
            GetSubscriptionId(),
            ServiceObject."No.",
            ServiceCommitmentGlobal."Entry No.",
            BillingPeriodStartingDate,
            BillingPeriodEndingDate,
            SubscriptionStartingDate,
            SubscriptionEndingDate,
            10);

        UsageDataBlob.ComputeHashValue();
        UsageDataBlob."Import Status" := Enum::"Processing Status"::Ok;
        UsageDataBlob.Modify(false);
    end;

    local procedure SetupDataExchangeDefinition()
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
        UsageDataGenericImportRRef: RecordRef;
    begin
        UsageDataGenericImportRRef.GetTable(UsageDataGenericImport);
        UBBTestLibrary.CreateDataExchDefinition(DataExchDef, FileType::"Variable Text", Enum::"Data Exchange Definition Type"::"Generic Import", FileEncoding::"UTF-8", ColumnSeparator::Semicolon, '', 1);
        UBBTestLibrary.CreateDataExchDefinitionLine(DataExchLineDef, DataExchDef.Code, UsageDataGenericImportRRef);
        UBBTestLibrary.CreateDataExchColumnDefinition(DataExchColumnDef, DataExchDef.Code, DataExchLineDef.Code, UsageDataGenericImportRRef);
        UBBTestLibrary.CreateDataExchangeMapping(DataExchMapping, DataExchDef.Code, DataExchLineDef.Code, UsageDataGenericImportRRef);
        UBBTestLibrary.CreateDataExchangeFieldMapping(DataExchFieldMapping, DataExchDef.Code, DataExchLineDef.Code, UsageDataGenericImportRRef);
    end;

    local procedure SetupServiceObjectAndContracts(ServiceAndCalculationStartDate: Date)
    begin
        ContractTestLibrary.CreateCustomerInLCY(Customer);
        CreateServiceObjectWithServiceCommitments(Customer."No.", ServiceAndCalculationStartDate);
        CreateCustomerContractAndAssignServiceCommitments();
        CreateVendorContractAndAssignServiceCommitments();
    end;

    local procedure SetupUsageDataCustomerAndSubscription()
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
        GenericUsageDataImport: Codeunit "Import And Process Usage Data";
    begin
        UsageDataGenericImport."Customer ID" := GetCustomerId();
        UsageDataGenericImport."Supp. Subscription ID" := GetSubscriptionId();
        GenericUsageDataImport.CreateUsageDataCustomer(UsageDataGenericImport."Customer ID", UsageDataSupplierReference, UsageDataSupplier."No.");
        GenericUsageDataImport.CreateUsageDataSubscription(UsageDataGenericImport."Supp. Subscription ID", UsageDataGenericImport."Customer ID",
                                    UsageDataGenericImport."Product ID", UsageDataGenericImport."Product Name", UsageDataGenericImport."Unit",
                                    UsageDataGenericImport.Quantity, UsageDataGenericImport."Supp. Subscription Start Date", UsageDataGenericImport."Supp. Subscription End Date",
                                    UsageDataSupplierReference, UsageDataSupplier."No.");
    end;

    local procedure ResetAll()
    var
        BillingLine: Record "Billing Line";
    begin
        ClearAll();
        BillingLine.DeleteAll(false);
    end;

    local procedure CreateServiceObjectWithServiceCommitments(CustomerNo: Code[20]; ServiceAndCalculationStartDate: Date)
    begin
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item");
        ContractTestLibrary.UpdateItemUnitCostAndPrice(Item, LibraryRandom.RandDec(1000, 2), LibraryRandom.RandDec(1000, 2), false);

        SetupItemWithMultipleServiceCommitmentPackages();
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, Item."No.");
        ServiceObject.InsertServiceCommitmentsFromStandardServCommPackages(ServiceAndCalculationStartDate);

        ServiceObject."End-User Customer No." := CustomerNo;
        ServiceObject.Modify(false);

        // Update Subscription Lines
        ServiceCommitmentGlobal.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitmentGlobal.FindSet();
        repeat
            ServiceCommitmentGlobal."Usage Based Billing" := true;
            ServiceCommitmentGlobal."Usage Based Pricing" := "Usage Based Pricing"::"Usage Quantity";
            ServiceCommitmentGlobal.Validate("Subscription Line Start Date", ServiceAndCalculationStartDate);
            ServiceCommitmentGlobal.Validate("Subscription Line End Date", 0D);

            UsageDataSupplierReference.FilterUsageDataSupplierReference(UsageDataSupplier."No.", GetSubscriptionId(), Enum::"Usage Data Reference Type"::Subscription);
            if UsageDataSupplierReference.FindFirst() then
                ServiceCommitmentGlobal."Supplier Reference Entry No." := UsageDataSupplierReference."Entry No.";
            ServiceCommitmentGlobal.Modify(false);
        until ServiceCommitmentGlobal.Next() = 0;
    end;

    local procedure CreateCustomerContractAndAssignServiceCommitments()
    var
        TempServiceCommitment: Record "Subscription Line" temporary;
    begin
        ContractTestLibrary.CreateCustomerContract(CustomerContract, Customer."No.");
        ContractTestLibrary.FillTempServiceCommitment(TempServiceCommitment, ServiceObject, CustomerContract);
        CustomerContract.CreateCustomerContractLinesFromServiceCommitments(TempServiceCommitment);
        CustomerContractLine.SetRange("Subscription Contract No.", CustomerContract."No.");
        CustomerContractLine.FindLast();
        ContractTestLibrary.SetGeneralPostingSetup(Customer."Gen. Bus. Posting Group", Item."Gen. Prod. Posting Group", false, Enum::"Service Partner"::Customer);
    end;

    local procedure CreateVendorContractAndAssignServiceCommitments()
    var
        TempServiceCommitment: Record "Subscription Line" temporary;
    begin
        ContractTestLibrary.CreateVendorInLCY(Vendor);
        ContractTestLibrary.CreateVendorContract(VendorContract, Vendor."No.");
        ContractTestLibrary.FillTempServiceCommitmentForVendor(TempServiceCommitment, ServiceObject, VendorContract);
        VendorContract.CreateVendorContractLinesFromServiceCommitments(TempServiceCommitment);
        VendorContractLine.SetRange("Subscription Contract No.", VendorContract."No.");
        VendorContractLine.FindLast();
        ContractTestLibrary.SetGeneralPostingSetup(Vendor."Gen. Bus. Posting Group", Item."Gen. Prod. Posting Group", false, Enum::"Service Partner"::Vendor);
    end;

    [MessageHandler]
    procedure MessageHandler(Message: Text[1024])
    begin
    end;

    [ModalPageHandler]
    procedure CreateCustomerBillingDocumentPageHandler(var CreateCustomerBillingDocument: TestPage "Create Usage B. Cust. B. Docs")
    begin
        CreateCustomerBillingDocument.BillingDate.SetValue(WorkDate());
        CreateCustomerBillingDocument.PostDocument.SetValue(PostDocument);
        CreateCustomerBillingDocument.OK().Invoke()
    end;

    [ModalPageHandler]
    procedure CreateVendorBillingDocumentPageHandler(var CreateVendorBillingDocument: TestPage "Create Usage B. Vend. B. Docs")
    begin
        CreateVendorBillingDocument.BillingDate.SetValue(WorkDate());
        CreateVendorBillingDocument.OK().Invoke()
    end;

    [ModalPageHandler]
    procedure GetVendorContractLinesPageHandler(var GetVendorContractLines: TestPage "Get Vendor Contract Lines")
    begin
        GetVendorContractLines.Expand(true);
        GetVendorContractLines.Next(); // Skip grouping line
        GetVendorContractLines.Selected.SetValue(true);
        GetVendorContractLines.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure GetVendorContractLinesWithBillingToDatePageHandler(var GetVendorContractLines: TestPage "Get Vendor Contract Lines")
    begin
        GetVendorContractLines.Expand(true);
        GetVendorContractLines.Next(); // Skip grouping line
        ProposedBillingToDate := GetVendorContractLines."Billing to Date".AsDate();
        GetVendorContractLines."Billing to Date".SetValue(EnteredBillingToDate);
        GetVendorContractLines.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure GetTwoVendorContractLinesPageHandler(var GetVendorContractLines: TestPage "Get Vendor Contract Lines")
    begin
        GetVendorContractLines.First();
        GetVendorContractLines.Expand(true);
        GetVendorContractLines.Next(); // Skip grouping line of the first contract
        GetVendorContractLines."Billing to Date".SetValue(EnteredBillingToDate);
        GetVendorContractLines.Next();
        GetVendorContractLines.Expand(true);
        GetVendorContractLines.Next(); // Skip grouping line of the second contract
        GetVendorContractLines.Selected.SetValue(true);
        GetVendorContractLines.OK().Invoke();
    end;

    procedure SetupItemWithMultipleServiceCommitmentPackages()
    begin
        //Billing rhythm should be the same as in Usage data billing which is in the UBB Library set to 1D always (WorkDate()) Ref: CreateOutStreamData
        ContractTestLibrary.CreateServiceCommitmentTemplate(ServiceCommitmentTemplate);
        Evaluate(ServiceCommitmentTemplate."Billing Base Period", '1Y');
        ServiceCommitmentTemplate."Calculation Base %" := LibraryRandom.RandDec(100, 2);
        ServiceCommitmentTemplate."Invoicing via" := Enum::"Invoicing Via"::Contract;
        ServiceCommitmentTemplate."Calculation Base Type" := "Calculation Base Type"::"Item Price";
        ServiceCommitmentTemplate.Modify(false);
        //Standard Subscription Package with two Subscription Package Lines
        //1. for Customer
        //2. for Vendor
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage, ServiceCommPackageLine);
        ServiceCommPackageLine.Partner := Enum::"Service Partner"::Customer;
        Evaluate(ServiceCommPackageLine."Extension Term", '<1Y>');
        Evaluate(ServiceCommPackageLine."Notice Period", '<1M>');
        Evaluate(ServiceCommPackageLine."Initial Term", '<1Y>');
        Evaluate(ServiceCommPackageLine."Billing Rhythm", '<1Y>');
        ServiceCommPackageLine.Modify(false);

        ContractTestLibrary.CreateServiceCommitmentPackageLine(ServiceCommitmentPackage.Code, ServiceCommitmentTemplate.Code, ServiceCommPackageLine);
        ServiceCommPackageLine.Partner := Enum::"Service Partner"::Vendor;
        Evaluate(ServiceCommPackageLine."Extension Term", '<1Y>');
        Evaluate(ServiceCommPackageLine."Notice Period", '<1M>');
        Evaluate(ServiceCommPackageLine."Initial Term", '<1Y>');
        Evaluate(ServiceCommPackageLine."Billing Rhythm", '<1Y>');
        ServiceCommPackageLine.Modify(false);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, ServiceCommitmentPackage.Code);
        ItemServCommitmentPackage.Get(Item."No.", ServiceCommitmentPackage.Code);
        ItemServCommitmentPackage.Standard := true;
        ItemServCommitmentPackage.Modify(false);

        //Additional Subscription Package
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage, ServiceCommPackageLine);
        ServiceCommPackageLine.Partner := Enum::"Service Partner"::Customer;
        Evaluate(ServiceCommPackageLine."Extension Term", '<1Y>');
        Evaluate(ServiceCommPackageLine."Notice Period", '<1M>');
        Evaluate(ServiceCommPackageLine."Initial Term", '<1Y>');
        Evaluate(ServiceCommPackageLine."Billing Rhythm", '<1Y>');
        ServiceCommPackageLine.Modify(false);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, ServiceCommitmentPackage.Code);
    end;

    local procedure GetCustomerId(): Text[80]
    begin
        exit(PrefixLbl + 'CUST_000001');
    end;

    local procedure GetSubscriptionId(): Text[80]
    begin
        exit(PrefixLbl + 'SUB_000001');
    end;

    local procedure ProcessData(var UsageDataImportToProcess: Record "Usage Data Import"; UpToProcessingStep: Enum "Processing Step")
    begin
        UsageDataImportToProcess.SetRange("Entry No.", UsageDataImportToProcess."Entry No.");
        if UpToProcessingStep.AsInteger() >= "Processing Step"::"Create Imported Lines".AsInteger() then
            UsageDataImportToProcess.ProcessUsageDataImport(UsageDataImportToProcess, "Processing Step"::"Create Imported Lines");
        if UpToProcessingStep.AsInteger() >= "Processing Step"::"Process Imported Lines".AsInteger() then
            UsageDataImportToProcess.ProcessUsageDataImport(UsageDataImportToProcess, "Processing Step"::"Process Imported Lines");
        if UpToProcessingStep.AsInteger() >= "Processing Step"::"Create Usage Data Billing".AsInteger() then
            UsageDataImportToProcess.ProcessUsageDataImport(UsageDataImportToProcess, "Processing Step"::"Create Usage Data Billing");
        if UpToProcessingStep.AsInteger() >= "Processing Step"::"Process Usage Data Billing".AsInteger() then
            UsageDataImportToProcess.ProcessUsageDataImport(UsageDataImportToProcess, "Processing Step"::"Process Usage Data Billing");
    end;

    local procedure TestUsageDataBillingMetadataForRebilling(var UsageDataBillingMetadata: Record "Usage Data Billing Metadata"; UsageDataBilling2: Record "Usage Data Billing"; TestTrue: Boolean)
    begin
        UsageDataBillingMetadata.SetRange("Usage Data Billing Entry No.", UsageDataBilling2."Entry No.");
        UsageDataBillingMetadata.FindFirst(); // Find the first matching metadata record
        if not TestTrue then
            Assert.IsFalse(UsageDataBillingMetadata.Rebilling, 'Expected UsageDataBillingMetadata.Rebilling to be false for initial import, but it was true.') // Verify that the rebilling flag is false
        else
            Assert.IsTrue(UsageDataBillingMetadata.Rebilling, 'Expected UsageDataBillingMetadata.Rebilling to be true for rebilling import, but it was false.'); // Verify that the rebilling flag is true
    end;

    local procedure TestUsageDataForRebilling(var UsageDataBilling2: Record "Usage Data Billing"; UsageDataImportEntryNo: Integer; TestTrue: Boolean)
    begin
        UsageDataBilling2.SetRange("Usage Data Import Entry No.", UsageDataImportEntryNo);
        UsageDataBilling2.FindLast();
        if not TestTrue then
            Assert.IsFalse(UsageDataBilling2.Rebilling, 'Expected initial import to not be rebilling, but it was.'); // Verify that the initial import is not rebilling
    end;

    local procedure TestAndCompareBillingPeriodStartAndEndDate(ExpectedBillingPeriodStartDate: Date; ExpectedBillingPeriodEndDate: Date; BillingPeriodStartDate: Date; BillingPeriodEndDate: Date)
    begin
        Assert.AreEqual(ExpectedBillingPeriodStartDate, BillingPeriodStartDate, 'Billing Period Start Date does not match the expected value.');
        Assert.AreEqual(ExpectedBillingPeriodEndDate, BillingPeriodEndDate, 'Billing Period End Date does not match the expected value.');
    end;

    local procedure SetupVendorRebillingWithFollowupLine(var RebillingUsageDataImport: Record "Usage Data Import")
    var
        InitialUsageDataImport: Record "Usage Data Import";
    begin
        ResetAll();
        Initialize();
        SetupServiceObjectAndContracts(SubscriptionStartingDate);
        CreateInitialImport(InitialUsageDataImport);
        ProcessData(InitialUsageDataImport, "Processing Step"::"Process Usage Data Billing");
        InitialUsageDataImport.CollectVendorContractsAndCreateInvoices(InitialUsageDataImport);
        PostVendorInvoiceForUsageDataImport(InitialUsageDataImport);

        CreateRebillingImportWithFollowupLine(RebillingUsageDataImport);
        ProcessData(RebillingUsageDataImport, "Processing Step"::"Process Usage Data Billing");
    end;

    local procedure PostVendorInvoiceForUsageDataImport(UsageDataImport: Record "Usage Data Import")
    var
        PurchaseHeader: Record "Purchase Header";
        VendorUsageDataBilling: Record "Usage Data Billing";
    begin
        VendorUsageDataBilling.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        VendorUsageDataBilling.SetRange(Partner, "Service Partner"::Vendor);
        VendorUsageDataBilling.SetRange("Document Type", "Usage Based Billing Doc. Type"::Invoice);
        VendorUsageDataBilling.FindFirst();
        PurchaseHeader.Get(PurchaseHeader."Document Type"::Invoice, VendorUsageDataBilling."Document No.");
        PurchaseHeader.Validate("Vendor Invoice No.", LibraryUtility.GenerateGUID());
        PurchaseHeader.Modify(false);
        ContractTestLibrary.ResetPostingNoSeriesDateUsage();
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
    end;

    local procedure TestPurchaseLinesPerVendorUsageDataBilling(PurchaseHeader: Record "Purchase Header"; UsageDataImport: Record "Usage Data Import")
    var
        PurchaseLine: Record "Purchase Line";
        VendorUsageDataBilling: Record "Usage Data Billing";
    begin
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange(Type, PurchaseLine.Type::Item);
        Assert.AreEqual(2, PurchaseLine.Count(), 'Expected one purchase line for the rebilling period and one for the follow-up period, but found a different count.');

        VendorUsageDataBilling.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        VendorUsageDataBilling.SetRange(Partner, "Service Partner"::Vendor);
        Assert.AreEqual(2, VendorUsageDataBilling.Count(), 'Expected two vendor usage data billings for the rebilling import, but found a different count.');
        VendorUsageDataBilling.FindSet();
        repeat
            VendorUsageDataBilling.TestField("Document Type", "Usage Based Billing Doc. Type"::Invoice);
            VendorUsageDataBilling.TestField("Document No.", PurchaseHeader."No.");
            PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", VendorUsageDataBilling."Document Line No.");
            Assert.AreEqual(VendorUsageDataBilling."Charge Start Date", PurchaseLine."Recurring Billing from", 'The purchase line must start with the charge period of its usage data billing.');
            Assert.AreEqual(VendorUsageDataBilling."Charge End Date", PurchaseLine."Recurring Billing to", 'The purchase line must end with the charge period of its usage data billing.');
            Assert.AreEqual(VendorUsageDataBilling.Quantity, PurchaseLine.Quantity, 'The purchase line must carry the quantity of its usage data billing.');
            Assert.AreEqual(VendorUsageDataBilling."Cost Amount", PurchaseLine."Line Amount", 'The purchase line must carry the cost amount of its usage data billing.');
        until VendorUsageDataBilling.Next() = 0;
    end;

    local procedure TestOnlyRebillingPeriodIsInvoiced(PurchaseHeader: Record "Purchase Header"; UsageDataImport: Record "Usage Data Import")
    var
        PurchaseLine: Record "Purchase Line";
        VendorUsageDataBilling: Record "Usage Data Billing";
    begin
        FindUsageDataBilling(VendorUsageDataBilling, UsageDataImport, "Service Partner"::Vendor);
        VendorUsageDataBilling.SetRange("Charge Start Date", WorkDate());
        VendorUsageDataBilling.FindFirst();
        VendorUsageDataBilling.TestField("Document Type", "Usage Based Billing Doc. Type"::Invoice);
        VendorUsageDataBilling.TestField("Document No.", PurchaseHeader."No.");
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", VendorUsageDataBilling."Document Line No.");
        Assert.AreEqual(VendorUsageDataBilling."Charge Start Date", PurchaseLine."Recurring Billing from", 'The purchase line must start with the rebilling period.');
        Assert.AreEqual(VendorUsageDataBilling."Charge End Date", PurchaseLine."Recurring Billing to", 'The purchase line must end with the rebilling period.');
        Assert.AreEqual(VendorUsageDataBilling."Cost Amount", PurchaseLine."Line Amount", 'The purchase line must carry the cost amount of the rebilling period.');

        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange("Recurring Billing to", CalcDate('<CY+1D>', WorkDate()), DMY2Date(31, 12, 9999));
        Assert.RecordIsEmpty(PurchaseLine);

        VendorUsageDataBilling.SetRange("Charge Start Date", CalcDate('<CY+1D>', WorkDate()));
        VendorUsageDataBilling.FindFirst();
        VendorUsageDataBilling.TestField("Document Type", "Usage Based Billing Doc. Type"::None);
        VendorUsageDataBilling.TestField("Document No.", '');
    end;

    local procedure FindUsageDataBilling(var FoundUsageDataBilling: Record "Usage Data Billing"; UsageDataImport: Record "Usage Data Import"; ServicePartner: Enum "Service Partner")
    begin
        FoundUsageDataBilling.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        FoundUsageDataBilling.SetRange(Partner, ServicePartner);
        FoundUsageDataBilling.FindFirst();
    end;

    local procedure GetNextBillingDate(UsageDataImport: Record "Usage Data Import"; ServicePartner: Enum "Service Partner"): Date
    var
        SubscriptionLine: Record "Subscription Line";
        UsageDataBillingForImport: Record "Usage Data Billing";
    begin
        FindUsageDataBilling(UsageDataBillingForImport, UsageDataImport, ServicePartner);
        SubscriptionLine.Get(UsageDataBillingForImport."Subscription Line Entry No.");
        exit(SubscriptionLine."Next Billing Date");
    end;

    var
        Customer: Record Customer;
        CustomerContract: Record "Customer Subscription Contract";
        CustomerContractLine: Record "Cust. Sub. Contract Line";
        DataExchColumnDef: Record "Data Exch. Column Def";
        DataExchDef: Record "Data Exch. Def";
        DataExchFieldMapping: Record "Data Exch. Field Mapping";
        DataExchLineDef: Record "Data Exch. Line Def";
        DataExchMapping: Record "Data Exch. Mapping";
        GenericImportSettings: Record "Generic Import Settings";
        Item: Record Item;
        ItemServCommitmentPackage: Record "Item Subscription Package";
        ServiceCommPackageLine: Record "Subscription Package Line";
        ServiceCommitmentGlobal: Record "Subscription Line";
        ServiceCommitmentPackage: Record "Subscription Package";
        ServiceCommitmentTemplate: Record "Sub. Package Line Template";
        ServiceObject: Record "Subscription Header";
        UsageDataBilling: Record "Usage Data Billing";
        UsageDataBlob: Record "Usage Data Blob";
        UsageDataSupplier: Record "Usage Data Supplier";
        UsageDataSupplierReference: Record "Usage Data Supplier Reference";
        Vendor: Record Vendor;
        VendorContract: Record "Vendor Subscription Contract";
        VendorContractLine: Record "Vend. Sub. Contract Line";
        Assert: Codeunit Assert;
        ContractTestLibrary: Codeunit "Contract Test Library";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryRandom: Codeunit "Library - Random";
        LibraryUtility: Codeunit "Library - Utility";
        UBBTestLibrary: Codeunit "Usage Based B. Test Library";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        RRef: RecordRef;
        Initialized: Boolean;
        PostDocument: Boolean;
        EnteredBillingToDate: Date;
        ProposedBillingToDate: Date;
        SubscriptionEndingDate: Date;
        SubscriptionStartingDate: Date;
        PrefixLbl: Label 'ZZZ', Locked = true;
        ColumnSeparator: Option " ",Tab,Semicolon,Comma,Space,Custom;
        FileEncoding: Option "MS-DOS","UTF-8","UTF-16",WINDOWS;
        FileType: Option Xml,"Variable Text","Fixed Text",Json;
}
#pragma warning restore AA0210
