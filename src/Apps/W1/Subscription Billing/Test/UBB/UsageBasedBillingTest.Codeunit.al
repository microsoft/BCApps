namespace Microsoft.SubscriptionBilling;

using Microsoft.Finance.Currency;
using Microsoft.Foundation.NoSeries;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Item.Catalog;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Sales.Receivables;
using Microsoft.Sales.Setup;
using System.IO;
using System.TestLibraries.Utilities;

#pragma warning disable AA0210
codeunit 148153 "Usage Based Billing Test"
{
    Subtype = Test;
    TestType = Uncategorized;
    TestPermissions = Disabled;
    Access = Internal;
    EventSubscriberInstance = Manual;

    var
        BillingLine: Record "Billing Line";
        BillingTemplate: Record "Billing Template";
        Currency: Record Currency;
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
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchSetup: Record "Purchases & Payables Setup";
        SalesSetup: Record "Sales & Receivables Setup";
        SalesCrMemoHeader: Record "Sales Header";
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesLine: Record "Sales Line";
        SubscriptionPackageLine: Record "Subscription Package Line";
        SubscriptionLine: Record "Subscription Line";
        SubscriptionPackage: Record "Subscription Package";
        SubPackageLineTemplate: Record "Sub. Package Line Template";
        SubscriptionHeader: Record "Subscription Header";
        UsageDataBlob: Record "Usage Data Blob";
        UsageDataCustomer: Record "Usage Data Supp. Customer";
        UsageDataImport: Record "Usage Data Import";
        UsageDataSubscription: Record "Usage Data Supp. Subscription";
        UsageDataSupplier: Record "Usage Data Supplier";
        UsageDataSupplierReference: Record "Usage Data Supplier Reference";
        Vendor: Record Vendor;
        VendorContract: Record "Vendor Subscription Contract";
        VendorContractLine: Record "Vend. Sub. Contract Line";
        Assert: Codeunit Assert;
        ContractTestLibrary: Codeunit "Contract Test Library";
        CorrectPostedPurchaseInvoice: Codeunit "Correct Posted Purch. Invoice";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        LibraryERM: Codeunit "Library - ERM";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryItemReference: Codeunit "Library - Item Reference";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryRandom: Codeunit "Library - Random";
        LibrarySales: Codeunit "Library - Sales";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        UsageBasedBTestLibrary: Codeunit "Usage Based B. Test Library";
        UsageBasedDocTypeConverter: Codeunit "Usage Based Doc. Type Conv.";
        RRef: RecordRef;
        IsInitialized: Boolean;
        LimitUsageBasedBillingPeriodToFirstMonth: Boolean;
        PostDocument: Boolean;
        CorrectedDocumentNo: Code[20];
        UnitCostFromElseCaseSubscriber: Decimal;
        UnitCostPassedToElseCaseSubscriber: Decimal;
        i: Integer;
        j: Integer;
        ColumnSeparator: Option " ",Tab,Semicolon,Comma,Space,Custom;
        FileEncoding: Option "MS-DOS","UTF-8","UTF-16",WINDOWS;
        FileType: Option Xml,"Variable Text","Fixed Text",Json;
        BillingLineAmountMismatchLbl: Label 'Billing Line Amount should be equal to the total Usage Data Billing Amount.', Locked = true;
        BillingLineNotLinkedToUsageDataLbl: Label 'Usage Data Billing should be linked to the Billing Line it was billed in.', Locked = true;
        BillingLineStartDateLbl: Label 'Billing Line should start at the earliest Charge Start Date.', Locked = true;
        BillingLineStretchedEndDateLbl: Label 'Billing Line should be stretched to the Charge End Date of the crossing usage entry.', Locked = true;
        BillingLineRhythmEndDateLbl: Label 'Billing Line should end at the billing rhythm period end.', Locked = true;
        ChargePeriodWithoutBillingBasePeriodErr: Label 'The price and unit cost of Subscription Line %1 of Subscription %2 cannot be updated from the usage data, because the charge period from %3 to %4 does not cover any part of a billing base period.', Locked = true;
        CreditMemoAmountMismatchLbl: Label 'The posted credit memo must credit the negative usage amount as a positive amount.', Locked = true;
        CustomerNotCreditedLbl: Label 'The customer ledger entry of the credit memo must reduce the customer balance.', Locked = true;
        FirstBillingLineEndDateLbl: Label 'First Billing Line should end at the first rhythm period end.', Locked = true;
        FirstBillingLineStartDateLbl: Label 'First Billing Line should start at the first Charge Start Date.', Locked = true;
        NextBillingDateLbl: Label 'Next Billing Date should follow the stretched billing period.', Locked = true;
        NoBillingLineForUsageDataLbl: Label 'A Billing Line should be created for the open Usage Data Billing of the following period.', Locked = true;
        SecondBillingLineEndDateLbl: Label 'Second Billing Line should end at the second rhythm period end.', Locked = true;
        SecondBillingLineStartDateLbl: Label 'Second Billing Line should start at the second rhythm period start.', Locked = true;
        VendorNotCreditedLbl: Label 'The vendor ledger entry of the credit memo must reduce the amount owed to the vendor.', Locked = true;
        ZeroUsageAmountQuantitySignLbl: Label 'A zero usage amount must not change the sign of the document line quantity.', Locked = true;

    #region Tests

    [Test]
    [HandlerFunctions('MessageHandler,CreateCustomerBillingDocumentPageHandler')]
    procedure ApplyServiceCommitmentDiscountInContractInvoice()
    var
        UsageDataBilling: Record "Usage Data Billing";
        DiscountPct: Decimal;
    begin
        // [SCENARIO] Check that discount from Subscription Line is applied in the invoice and usage data is updated accordingly

        // [GIVEN] Create Subscription Item
        Initialize();
        CreateSubscriptionItemWithPrices(LibraryRandom.RandDec(1000, 2), LibraryRandom.RandDec(1000, 2));

        // [GIVEN] Setup Subscription with Subscription Lines and usage quantity
        SetupServiceDataForProcessing(Enum::"Usage Based Pricing"::"Usage Quantity", "Calculation Base Type"::"Item Price", Enum::"Invoicing Via"::Contract,
                                       '1Y', '1Y', '1Y', "Service Partner"::Customer, 100, Item."No.");

        // [GIVEN] Add discount to Subscription Line
        DiscountPct := LibraryRandom.RandDec(99, 2);
        SubscriptionLine.Reset();
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        SubscriptionLine.FindSet();
        repeat
            SubscriptionLine.Validate("Discount %", DiscountPct);
            SubscriptionLine.Modify(false);
        until SubscriptionLine.Next() = 0;

        // [WHEN] Create and process simple usage data
        ProcessUsageDataWithSimpleGenericImport(WorkDate(), WorkDate(), WorkDate(), CalcDate('<CM>', WorkDate()), 1);

        // [WHEN] Create contract invoice from usage data - discount should be applied
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);

        // [THEN] Expect that discount is not applied in the Usage data, but in the invoice
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer);
        UsageDataBilling.FindFirst();

        BillingLine.FilterBillingLineOnContractLine(UsageDataBilling.Partner, UsageDataBilling."Subscription Contract No.", UsageDataBilling."Subscription Contract Line No.");
        BillingLine.FindSet();
        repeat
            BillingLine.TestField("Discount %", DiscountPct);
        until BillingLine.Next() = 0;

        // [THEN] Test that prices Subscription Line is not updated
        CheckIfServiceCommitmentRemains(UsageDataBilling);
    end;

    [Test]
    [HandlerFunctions('MessageHandler,CreateCustomerBillingDocsContractPageHandler,ConfirmHandler')]
    procedure CheckIfCreditMemoIsCreatedWhenDiscountInServiceCommitmentIs100Percent()
    var
        UsageDataBilling: Record "Usage Data Billing";
    begin
        //[SCENARIO]: Create service object with two service commitments; One has discount 100%, and the other one is marked as discount; Test that credit memo is created on recurring billing

        ClearAll();
        ContractTestLibrary.InitContractsApp();

        //[GIVEN]: Create service commitment Item
        CreateSubscriptionItemWithPrices(LibraryRandom.RandDec(1000, 2), LibraryRandom.RandDec(1000, 2));

        //[GIVEN]: Setup service object with service commitments and usage quantity
        ContractTestLibrary.CreateServiceCommitmentTemplate(SubPackageLineTemplate);
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(SubPackageLineTemplate.Code, SubscriptionPackage, SubscriptionPackageLine);
        ContractTestLibrary.UpdateServiceCommitmentPackageLine(SubscriptionPackageLine, '1M', 100, '1M', '1M', "Service Partner"::Customer, '');
        SubscriptionPackageLine."Usage Based Billing" := true;
        SubscriptionPackageLine."Usage Based Pricing" := "Usage Based Pricing"::"Usage Quantity";
        SubscriptionPackageLine."Calculation Base Type" := "Calculation Base Type"::"Item Price";
        SubscriptionPackageLine.Modify();
        ContractTestLibrary.CreateServiceCommitmentPackageLine(SubscriptionPackageLine."Subscription Package Code", SubscriptionPackageLine.Template, SubscriptionPackageLine,
                                                                 '1M', '1M', "Service Partner"::Customer);
        SubscriptionPackageLine.Discount := true;
        SubscriptionPackageLine."Calculation Base Type" := "Calculation Base Type"::"Item Price";
        SubscriptionPackageLine.Modify(true);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, SubscriptionPackage.Code);
        ItemServCommitmentPackage.Get(Item."No.", SubscriptionPackage.Code);
        ItemServCommitmentPackage.Standard := true;
        ItemServCommitmentPackage.Modify(false);

        LibrarySales.CreateCustomer(Customer);
        ContractTestLibrary.CreateServiceObjectForItem(SubscriptionHeader, Item."No.");
        SubscriptionHeader.InsertServiceCommitmentsFromStandardServCommPackages(WorkDate());
        SubscriptionHeader."End-User Customer No." := Customer."No.";
        SubscriptionHeader.Validate(Quantity, 1); //mock service object quantity to avoid issues with rounding
        SubscriptionHeader.Modify(false);
        CreateCustomerContractAndAssignServiceCommitments();

        //[GIVEN]: Add discount to service commitment
        SubscriptionLine.Reset();
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        SubscriptionLine.findset();
        repeat
            if SubscriptionLine.Discount = false then
                SubscriptionLine.Validate("Discount Amount", SubscriptionLine.Amount) //Rounding issue; Make sure that the Discount amount is equal to Service Amount
            else
                SubscriptionLine.Validate(Price, LibraryRandom.RandDec(1000, 2));
            SubscriptionLine.Modify();
        until SubscriptionLine.Next() = 0;

        //[WHEN]: Create and process simple usage data
        ProcessUsageDataWithSimpleGenericImport(WorkDate(), WorkDate(), WorkDate(), CalcDate('<CM>', WorkDate()), 1);

        //[WHEN]: Create contract invoice discounts should be applied - therefore credit memo should be created
        ContractTestLibrary.CreateRecurringBillingTemplate(BillingTemplate, '', '', CustomerContract.GetView(), Enum::"Service Partner"::Customer);
        ContractTestLibrary.CreateBillingProposal(BillingTemplate, Enum::"Service Partner"::Customer);
        BillingLine.SetRange("Billing Template Code", BillingTemplate.Code);
        BillingLine.SetRange(Partner, BillingTemplate.Partner);
        Codeunit.Run(Codeunit::"Create Billing Documents", BillingLine);

        //[THEN]: Test that credit memo is created
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer);
        UsageDataBilling.SetRange("Document Type", UsageDataBilling."Document Type"::"Credit Memo");
        Assert.RecordIsNotEmpty(UsageDataBilling);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure ClosingUsageDataImportPreventsProcessing()
    begin
        // [SCENARIO] A closed Usage Data Import is not processed any more

        // [GIVEN] Usage Data Billing created for an import
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Usage Quantity", LibraryRandom.RandDec(10, 2));

        // [WHEN] The import is closed
        UsageDataImport.SetRecFilter();
        UsageDataImport.CloseUsageDataImports(UsageDataImport);

        // [THEN] The import is marked as Closed
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", Enum::"Processing Status"::Closed);

        // [THEN] Processing the import is rejected
        UsageDataImport.SetRecFilter();
        asserterror UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        Assert.ExpectedError(UsageDataImport.FieldCaption("Processing Status"));
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    procedure CreditMemoFromNegativeUsageCreditsCustomer()
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        UsageDataBilling: Record "Usage Data Billing";
        PostedCreditMemoNo: Code[20];
        UsageAmount: Decimal;
    begin
        // [SCENARIO] Customer usage with a negative amount is billed as a contract credit memo that credits the customer

        // [GIVEN] Processed customer usage data with a negative usage amount
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageAmount := NegateUsageDataBillingAmounts("Service Partner"::Customer);

        // [WHEN] The contract billing document is created and posted
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer, UsageDataBilling."Document Type"::"Credit Memo");
        UsageDataBilling.FindFirst();
        SalesHeader.Get(SalesHeader."Document Type"::"Credit Memo", UsageDataBilling."Document No.");
        ContractTestLibrary.ResetPostingNoSeriesDateUsage();
        PostedCreditMemoNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] The posted credit memo carries the usage amount as a positive (credited) amount
        SalesCrMemoLine.SetRange("Document No.", PostedCreditMemoNo);
        SalesCrMemoLine.CalcSums(Amount);
        Assert.AreEqual(-UsageAmount, SalesCrMemoLine.Amount, CreditMemoAmountMismatchLbl);

        // [THEN] The sign is carried by the quantity, the unit price stays positive
        SalesCrMemoLine.SetFilter("Unit Price", '<0');
        Assert.RecordIsEmpty(SalesCrMemoLine);

        // [THEN] The customer ledger entry of the credit memo reduces the customer balance
        CustLedgerEntry.SetRange("Document Type", CustLedgerEntry."Document Type"::"Credit Memo");
        CustLedgerEntry.SetRange("Document No.", PostedCreditMemoNo);
        CustLedgerEntry.FindFirst();
        CustLedgerEntry.CalcFields(Amount);
        Assert.IsTrue(CustLedgerEntry.Amount < 0, CustomerNotCreditedLbl);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateVendorBillingDocumentPageHandler,MessageHandler')]
    procedure CreditMemoFromNegativeUsageCreditsVendor()
    var
        PurchCrMemoLine: Record "Purch. Cr. Memo Line";
        UsageDataBilling: Record "Usage Data Billing";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        PostedCreditMemoNo: Code[20];
        UsageCostAmount: Decimal;
    begin
        // [SCENARIO] Vendor usage with a negative cost amount is billed as a contract credit memo that credits the vendor

        // [GIVEN] Processed vendor usage data with a negative usage cost amount
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageCostAmount := NegateUsageDataBillingAmounts("Service Partner"::Vendor);

        // [WHEN] The contract billing document is created and posted
        UsageDataImport.CollectVendorContractsAndCreateInvoices(UsageDataImport);
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Vendor, UsageDataBilling."Document Type"::"Credit Memo");
        UsageDataBilling.FindFirst();
        PurchaseHeader.Get(PurchaseHeader."Document Type"::"Credit Memo", UsageDataBilling."Document No.");
        PurchaseHeader.Validate("Vendor Cr. Memo No.", LibraryUtility.GenerateGUID());
        PurchaseHeader.Modify(false);
        ContractTestLibrary.ResetPostingNoSeriesDateUsage();
        PostedCreditMemoNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [THEN] The posted credit memo carries the usage cost amount as a positive (credited) amount
        PurchCrMemoLine.SetRange("Document No.", PostedCreditMemoNo);
        PurchCrMemoLine.CalcSums(Amount);
        Assert.AreEqual(-UsageCostAmount, PurchCrMemoLine.Amount, CreditMemoAmountMismatchLbl);

        // [THEN] The sign is carried by the quantity, the direct unit cost stays positive
        PurchCrMemoLine.SetFilter("Direct Unit Cost", '<0');
        Assert.RecordIsEmpty(PurchCrMemoLine);

        // [THEN] The vendor ledger entry of the credit memo reduces the amount owed to the vendor
        VendorLedgerEntry.SetRange("Document Type", VendorLedgerEntry."Document Type"::"Credit Memo");
        VendorLedgerEntry.SetRange("Document No.", PostedCreditMemoNo);
        VendorLedgerEntry.FindFirst();
        VendorLedgerEntry.CalcFields(Amount);
        Assert.IsTrue(VendorLedgerEntry.Amount > 0, VendorNotCreditedLbl);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure CustomerCurrencyMismatchErrorWhenNotAllowed()
    var
        UsageDataBilling: Record "Usage Data Billing";
        UsageDataGenericImport: Record "Usage Data Generic Import";
        ContractType: Record "Subscription Contract Type";
        CustomerCurrencyMismatchErr: Label 'Customer Subscription Contract %1 uses Currency Code %2, while the usage data contains amounts in %3. Please update the currency in the contract or move the Subscription line to a contract with this currency before reprocessing the usage data import.', Locked = true;
    begin
        // [SCENARIO] When customer contract currency differs from usage data and "Allow Diff. Curr. in Usage Data" is false, error status is set

        // [GIVEN] Setup usage data and service objects
        Initialize();
        SetupUsageDataForProcessingToGenericImport(WorkDate(), CalcDate('<CM>', WorkDate()), WorkDate(), CalcDate('<CM>', WorkDate()), LibraryRandom.RandDec(10, 2), true);
        SetupDataExchangeDefinition();
        SetupServiceObjectAndContracts(WorkDate());

        // [GIVEN] Create contract type that does not allow different customer currencies
        ContractTestLibrary.CreateContractType(ContractType);
        ContractType."Allow Diff. Curr. in Cust. UD" := false;
        ContractType.Modify(false);

        // [GIVEN] Set customer contract to use a different currency than the import data
        CustomerContract."Contract Type" := ContractType.Code;
        CustomerContract.Modify(false);

        // [GIVEN] Connect and process imported lines, create Usage Data Billing
        UsageBasedBTestLibrary.ConnectDataExchDefinitionToUsageDataGenericSettings(DataExchDef.Code, GenericImportSettings);
        ProcessUsageDataImport(Enum::"Processing Step"::"Create Imported Lines");
        ProcessUsageDataImport(Enum::"Processing Step"::"Process Imported Lines");

        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindFirst();
        PrepareServiceCommitmentAndUsageDataGenericImportForUsageBilling(UsageDataGenericImport, "Usage Based Pricing"::"Usage Quantity");
        Codeunit.Run(Codeunit::"Import And Process Usage Data", UsageDataImport);

        // [WHEN] Create Usage Data Billing (customer currency check happens here)
        UsageDataImport.SetRecFilter();
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Create Usage Data Billing");

        // [THEN] Customer billing records should have error status due to currency mismatch
        UsageDataBilling.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataBilling.SetRange(Partner, "Service Partner"::Customer);
        UsageDataBilling.FindFirst();
        UsageDataBilling.TestField("Processing Status", Enum::"Processing Status"::Error);
        Assert.AreEqual(
            StrSubstNo(CustomerCurrencyMismatchErr, CustomerContract."No.", CustomerContract."Currency Code", UsageDataBilling."Currency Code"),
            UsageDataBilling.GetReason(),
            'Error reason should match customer currency mismatch message');
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler')]
    procedure CustomerSubscriptionLinePriceFromImportInForeignCurrencyIsConvertedToBillingBasePeriod()
    var
        UsageDataBilling: Record "Usage Data Billing";
        ChargeStartDate: Date;
    begin
        // [SCENARIO] A unit price imported in local currency for a charge period of several billing base periods is stored on a customer subscription line in foreign currency per billing base period, in the currency of the line
        // [GIVEN] A customer subscription line in a foreign currency with a price of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data in local currency with Unit Price from Import, a unit price of 30 for a charge period of exactly three months
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInCurrency(ChargeStartDate, LibraryERM.CreateCurrencyWithRandomExchRates());

        // [WHEN] The usage data is processed
        ProcessUsageDataForChargePeriod(ChargeStartDate, CalcDate('<3M-1D>', ChargeStartDate), 1, 22.5, 30, "Usage Based Pricing"::"Usage Quantity", 7.5, 7.5);

        // [THEN] The customer subscription line gets the amount of the usage data, converted to the currency of the line, per month
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        SubscriptionLine.TestField("Currency Code", Customer."Currency Code");
        FindCustomerUsageDataBilling(UsageDataBilling, UsageDataImport."Entry No.");
        UsageDataBilling.TestField("Currency Code", Customer."Currency Code");
        Assert.AreNotEqual(30, UsageDataBilling.Amount, 'The amount of the usage data must be converted to the currency of the subscription line.');
        Assert.AreNearlyEqual(UsageDataBilling.Amount / 3, SubscriptionLine.Price, 0.000001, 'The imported price must be stored per billing base period in the currency of the line.');
    end;

    [Test]
    procedure CustomerSubscriptionLinePriceFromImportIsConvertedToBillingBasePeriod()
    var
        ChargeStartDate: Date;
    begin
        // [SCENARIO] A unit price imported for a charge period of several billing base periods is stored on the customer subscription line per billing base period
        // [GIVEN] A customer subscription line with a price of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with Unit Price from Import, a unit price of 30 for a charge period of exactly three months
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);

        // [WHEN] The usage data is processed
        ProcessUsageDataForChargePeriod(ChargeStartDate, CalcDate('<3M-1D>', ChargeStartDate), 1, 22.5, 30, "Usage Based Pricing"::"Usage Quantity", 7.5, 7.5);

        // [THEN] The customer subscription line gets the imported price per month
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(10, SubscriptionLine.Price, 'The imported price must be stored per billing base period.');
        Assert.AreEqual(10, SubscriptionLine."Calculation Base Amount", 'The calculation base amount must follow the price per billing base period.');
    end;

    [Test]
    procedure CustomerSubscriptionLinePriceFromImportIsConvertedToBillingBasePeriodForDifferentChargeStartDates()
    var
        VendorSubscriptionLine: Record "Subscription Line";
        ChargeStartDate: Date;
    begin
        // [SCENARIO] Unit prices and unit costs imported for charge periods with different start dates and the same end date are stored on the subscription lines per billing base period
        // [GIVEN] Subscription lines with a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with Unit Price from Import: a quantity of 1 for two months and a quantity of 2 for the second of these months, priced at 10 and with a unit cost of 12 per month
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);
        ImportUsageDataForDifferentChargeStartDates(ChargeStartDate, 12, 10, "Usage Based Pricing"::"Usage Quantity");

        // [WHEN] The usage data is processed
        CreateAndProcessUsageDataBilling();

        // [THEN] The customer subscription line gets the imported price and unit cost per month
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(10, SubscriptionLine.Price, 'The imported price must be stored per billing base period.');
        Assert.AreEqual(12, SubscriptionLine."Unit Cost", 'The imported unit cost must be stored per billing base period.');

        // [THEN] The vendor subscription line gets the imported unit cost per month as its price
        FindVendorSubscriptionLine(VendorSubscriptionLine);
        Assert.AreEqual(12, VendorSubscriptionLine.Price, 'The imported cost must be stored as price per billing base period.');
    end;

    [Test]
    procedure CustomerSubscriptionLinePriceFromImportIsConvertedToBillingBasePeriodLongerThanBillingRhythm()
    var
        ChargeStartDate: Date;
    begin
        // [SCENARIO] A unit price and unit cost imported for a charge period shorter than the billing base period are stored on the customer subscription line per billing base period
        // [GIVEN] A customer subscription line with a price and unit cost of 90 per year (billing base period 1Y, billing rhythm 1M)
        // [GIVEN] Usage data with Unit Price from Import, a unit price and unit cost of 10 for a charge period of exactly one month
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);

        // [WHEN] The usage data is processed
        ImportUsageDataForChargePeriod(ChargeStartDate, CalcDate('<CM>', ChargeStartDate), 1, 10, 10, "Usage Based Pricing"::"Usage Quantity", '<1Y>', '<1M>', 90, 90, 1);
        CreateAndProcessUsageDataBilling();

        // [THEN] The customer subscription line gets the imported price and unit cost per year
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(120, SubscriptionLine.Price, 'The imported price must be stored per billing base period.');
        Assert.AreEqual(120, SubscriptionLine."Unit Cost", 'The imported unit cost must be stored per billing base period.');
    end;

    [Test]
    procedure CustomerSubscriptionLinePriceIsKeptForUsageDataWithDifferentChargeStartDates()
    var
        VendorSubscriptionLine: Record "Subscription Line";
        ChargeStartDate: Date;
    begin
        // [SCENARIO] Processing usage data priced from the customer subscription line does not change the price or unit cost of the subscription lines, if the usage data has charge periods with different start dates and the same end date
        // [GIVEN] Subscription lines with a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data without Unit Price from Import: a quantity of 1 for two months and a quantity of 2 for the second of these months, with a unit cost of 7.50 per month
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);
        ImportUsageDataForDifferentChargeStartDates(ChargeStartDate, 7.5, 0, "Usage Based Pricing"::"Usage Quantity");

        // [WHEN] The usage data is processed
        CreateAndProcessUsageDataBilling();

        // [THEN] The usage data was processed, and the customer subscription line keeps its price and unit cost per month
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(7.5, SubscriptionLine.Price, 'The price of the customer subscription line must not change.');
        Assert.AreEqual(7.5, SubscriptionLine."Unit Cost", 'The unit cost of the customer subscription line must not change.');

        // [THEN] The vendor subscription line keeps its price per month
        FindVendorSubscriptionLine(VendorSubscriptionLine);
        Assert.AreEqual(7.5, VendorSubscriptionLine.Price, 'The price of the vendor subscription line must not change.');
    end;

    [Test]
    procedure CustomerSubscriptionLinePriceIsKeptWhenSeveralUsageDataLinesOnlyDifferByRounding()
    var
        ChargeStartDate: Date;
    begin
        // [SCENARIO] The price of a customer subscription line is not changed when the price derived from several rounded usage data amounts only differs from it by rounding
        // [GIVEN] A customer subscription line with a price of 7.506 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Two usage data lines with a quantity of 1 each for one month, so each amount is rounded up from 7.506 to 7.51
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);

        // [WHEN] The usage data is processed
        ProcessUsageDataForChargePeriod(ChargeStartDate, CalcDate('<CM>', ChargeStartDate), 1, 1, 0, "Usage Based Pricing"::"Usage Quantity", 7.506, 1, 2);

        // [THEN] The usage data was processed, and the customer subscription line keeps its price
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(7.506, SubscriptionLine.Price, 'The price of the subscription line must not change because of rounding.');
    end;

    [Test]
    procedure CustomerSubscriptionLinePriceIsKeptWhenUsageDataCoversSeveralBillingBasePeriods()
    var
        ChargeStartDate: Date;
    begin
        // [SCENARIO] Processing usage data priced from the customer subscription line does not change the price of that line, even if the charge period covers several billing base periods
        // [GIVEN] A customer subscription line with a price of 7.51 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data without Unit Price from Import with a quantity of 142 for a charge period of eleven months and four days
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);

        // [WHEN] The usage data is processed
        ProcessUsageDataForChargePeriod(ChargeStartDate, CalcDate('<11M+3D>', ChargeStartDate), 142, 1, 0, "Usage Based Pricing"::"Usage Quantity", 7.51, 1);

        // [THEN] The usage data was processed, and the customer subscription line keeps its price per month
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(7.51, SubscriptionLine.Price, 'The price of the subscription line must not change.');
        Assert.AreEqual(7.51, SubscriptionLine."Calculation Base Amount", 'The calculation base amount of the subscription line must not change.');
    end;

    [Test]
    procedure CustomerSubscriptionLineUnitCostIsConvertedToBillingBasePeriod()
    var
        ChargeStartDate: Date;
    begin
        // [SCENARIO] A unit cost imported for a charge period of several billing base periods is stored on the customer subscription line per billing base period
        // [GIVEN] A customer subscription line with a unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with a unit cost of 30 for a charge period of exactly three months
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);

        // [WHEN] The usage data is processed
        ProcessUsageDataForChargePeriod(ChargeStartDate, CalcDate('<3M-1D>', ChargeStartDate), 1, 30, 0, "Usage Based Pricing"::"Usage Quantity", 7.5, 7.5);

        // [THEN] The customer subscription line gets the imported unit cost per month
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(10, SubscriptionLine."Unit Cost", 'The imported unit cost must be stored per billing base period.');
        Assert.AreEqual(10, SubscriptionLine."Unit Cost (LCY)", 'The imported unit cost (LCY) must be stored per billing base period.');
    end;

    [Test]
    procedure CustomerSubscriptionLineUnitCostIsConvertedToBillingBasePeriodForNegativeQuantity()
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
        ChargeStartDate: Date;
    begin
        // [SCENARIO] A unit cost imported for a charge period of several billing base periods is stored on the customer subscription line per billing base period, also if the usage data contains a line with a negative quantity
        // [GIVEN] A customer subscription line with a unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Two usage data lines with a unit cost of 30 for a charge period of exactly three months, one with a quantity of 2 and one with a quantity of -1
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);
        ImportUsageDataForChargePeriod(ChargeStartDate, CalcDate('<3M-1D>', ChargeStartDate), 2, 30, 0, "Usage Based Pricing"::"Usage Quantity", '<1M>', '<1Y>', 7.5, 7.5, 2);
        FindUsageDataGenericImport(UsageDataGenericImport, UsageDataImport."Entry No.");
        UsageDataGenericImport.Quantity := -1;
        UsageDataGenericImport."Cost Amount" := -30;
        UsageDataGenericImport.Modify(false);

        // [WHEN] The usage data is processed
        CreateAndProcessUsageDataBilling();

        // [THEN] The customer subscription line gets the imported unit cost per month
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(10, SubscriptionLine."Unit Cost", 'The imported unit cost must be stored per billing base period.');
    end;

    [Test]
    procedure CustomerSubscriptionLineUnitCostIsKeptWhenImportedCostOnlyDiffersByRounding()
    var
        PeriodSubscriptionLine: Record "Subscription Line";
        ChargeEndDate: Date;
        ChargeStartDate: Date;
        PeriodUnitCost: Decimal;
    begin
        // [SCENARIO] The unit cost of a customer subscription line is not changed when the imported cost for the charge period only differs from it by rounding
        // [GIVEN] A customer subscription line with a unit cost of 7.51 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with a quantity of 142 for a charge period of eleven months and four days, with the unit cost of the line for that period
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        ChargeEndDate := CalcDate('<11M+3D>', ChargeStartDate);
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);
        FindCustomerSubscriptionLine(PeriodSubscriptionLine, SubscriptionHeader."No.");
        Evaluate(PeriodSubscriptionLine."Billing Base Period", '<1M>');
        Evaluate(PeriodSubscriptionLine."Billing Rhythm", '<1Y>');
        PeriodSubscriptionLine.Price := 7.51;
        PeriodUnitCost := PeriodSubscriptionLine.UnitPriceForPeriod(ChargeStartDate, ChargeEndDate);

        // [WHEN] The usage data is processed
        ProcessUsageDataForChargePeriod(ChargeStartDate, ChargeEndDate, 142, PeriodUnitCost, 0, "Usage Based Pricing"::"Usage Quantity", 7.51, 7.51);

        // [THEN] The usage data was processed, and the customer subscription line keeps its unit cost per month
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(7.51, SubscriptionLine."Unit Cost", 'The unit cost of the subscription line must not change because of rounding.');
    end;

    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateVendorBillingDocumentPageHandler,MessageHandler')]
    [Test]
    procedure DeleteUsageDataBillingLineWhenRelatedPurchCrMemoLineIsDeleted()
    var
        PurchCrMemoHeader: Record "Purchase Header";
        PurchInvHeader: Record "Purch. Inv. Header";
        UsageDataBilling: Record "Usage Data Billing";
    begin
        // [SCENARIO] Creating a corrective purchase credit memo for a contract with two usage-based service commitments, deleting one line, and posting the memo should only create a new usage data billing line for the credited line.
        // [GIVEN] A vendor contract with two usage-based service commitments, both invoiced
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataImport.CollectVendorContractsAndCreateInvoices(UsageDataImport);
        PostPurchaseDocuments();
        PurchInvHeader.FindLast();
        CorrectPostedPurchaseInvoice.CreateCreditMemoCopyDocument(PurchInvHeader, PurchCrMemoHeader);

        PurchaseLine.Reset();
        PurchaseLine.SetRange("Document Type", PurchCrMemoHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchCrMemoHeader."No.");
        SalesLine.SetRange(Type, "Sales Line Type"::Item);
        PurchaseLine.FindFirst();

        // Delete the first line (simulate user action)
        PurchaseLine.Delete(true);

        // [THEN] Only the credited line should have a new usage data billing line
        // Check usage data billing lines for the contract
        UsageDataBilling.Reset();
        UsageDataBilling.SetRange("Document Type", UsageDataBilling."Document Type"::"Credit Memo");
        UsageDataBilling.SetRange("Document No.", PurchCrMemoHeader."No.");
        UsageDataBilling.SetRange("Document Line No.", PurchaseLine."Line No.");
        Assert.RecordIsEmpty(UsageDataBilling);
    end;

    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    [Test]
    procedure DeleteUsageDataBillingLineWhenRelatedSalesCrMemoLineIsDeleted()
    var
        UsageDataBilling: Record "Usage Data Billing";
    begin
        // [SCENARIO] Creating a corrective credit memo for a contract with two usage-based service commitments, deleting one line, and posting the memo should only create a new usage data billing line for the credited line.
        // [GIVEN] A customer contract with two usage-based service commitments, both invoiced
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        PostDocument := true;
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer, UsageDataBilling."Document Type"::"Posted Invoice");
        UsageDataBilling.FindFirst();

        SalesInvoiceHeader.Get(UsageDataBilling."Document No.");
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, SalesCrMemoHeader);

        SalesLine.Reset();
        SalesLine.SetRange("Document Type", "Sales Document Type"::"Credit Memo");
        SalesLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesLine.SetRange(Type, "Sales Line Type"::Item);
        SalesLine.FindFirst();

        // Delete the first line (simulate user action)
        SalesLine.Delete(true);

        // [THEN] Only the credited line should have a new usage data billing line
        // Check usage data billing lines for the contract
        UsageDataBilling.Reset();
        UsageDataBilling.SetRange("Document Type", UsageDataBilling."Document Type"::"Credit Memo");
        UsageDataBilling.SetRange("Document No.", SalesCrMemoHeader."No.");
        UsageDataBilling.SetRange("Document Line No.", SalesLine."Line No.");
        Assert.RecordIsEmpty(UsageDataBilling);
    end;

    [Test]
    procedure DeriveAmountFromUnitPriceWhenPriceFromImport()
    var
        LocalUsageDataSupplier: Record "Usage Data Supplier";
        UsageDataBilling: Record "Usage Data Billing";
        TestQuantity: Decimal;
        TestUnitPrice: Decimal;
    begin
        // [SCENARIO] When "Unit Price from Import" is enabled and import provides UnitPrice but not Amount, CalculateAmounts derives Amount

        // [GIVEN] A usage data billing record for a customer partner with quantity
        Initialize();
        TestQuantity := LibraryRandom.RandDec(10, 2);
        TestUnitPrice := LibraryRandom.RandDec(100, 2);
        UsageBasedBTestLibrary.CreateUsageDataSupplier(LocalUsageDataSupplier, Enum::"Usage Data Supplier Type"::Generic, true, Enum::"Vendor Invoice Per"::Import);

        UsageDataBilling.Init();
        UsageDataBilling.Partner := "Service Partner"::Customer;
        UsageDataBilling.Quantity := TestQuantity;
        UsageDataBilling."Charge End Date" := WorkDate();
        UsageDataBilling.Insert(true);

        // [WHEN] CalculateAmounts is called with UnitPrice but no Amount
        UsageDataBilling.CalculateAmounts(LocalUsageDataSupplier, '', 0, 0, TestUnitPrice, 0);

        // [THEN] Amount is derived from UnitPrice * Quantity, rounded to currency precision
        Assert.AreEqual(Round(TestUnitPrice * TestQuantity, Currency."Amount Rounding Precision"), UsageDataBilling.Amount, 'Amount should be calculated from UnitPrice * Quantity');
        Assert.AreEqual(Round(TestUnitPrice, Currency."Unit-Amount Rounding Precision"), UsageDataBilling."Unit Price", 'Unit Price should be preserved');
    end;

    [Test]
    procedure DeriveUnitPriceFromAmountWhenPriceFromImport()
    var
        LocalUsageDataSupplier: Record "Usage Data Supplier";
        UsageDataBilling: Record "Usage Data Billing";
        TestAmount: Decimal;
        TestQuantity: Decimal;
    begin
        // [SCENARIO] When "Unit Price from Import" is enabled and import provides Amount but not UnitPrice, CalculateAmounts derives UnitPrice

        // [GIVEN] A usage data billing record for a customer partner with quantity
        Initialize();
        TestQuantity := LibraryRandom.RandDec(10, 2);
        TestAmount := LibraryRandom.RandDec(100, 2);
        UsageBasedBTestLibrary.CreateUsageDataSupplier(LocalUsageDataSupplier, Enum::"Usage Data Supplier Type"::Generic, true, Enum::"Vendor Invoice Per"::Import);

        UsageDataBilling.Init();
        UsageDataBilling.Partner := "Service Partner"::Customer;
        UsageDataBilling.Quantity := TestQuantity;
        UsageDataBilling."Charge End Date" := WorkDate();
        UsageDataBilling.Insert(true);

        // [WHEN] CalculateAmounts is called with Amount but no UnitPrice
        UsageDataBilling.CalculateAmounts(LocalUsageDataSupplier, '', 0, 0, 0, TestAmount);

        // [THEN] UnitPrice is derived from Amount / Quantity, rounded to currency precision
        Assert.AreEqual(Round(TestAmount / TestQuantity, Currency."Unit-Amount Rounding Precision"), UsageDataBilling."Unit Price", 'Unit Price should be calculated from Amount / Quantity');
        Assert.AreEqual(Round(TestAmount, Currency."Amount Rounding Precision"), UsageDataBilling.Amount, 'Amount should be preserved');
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    procedure EnsureUsageDataBillingContainsSubscriptionAndProduct()
    var
        UsageDataBilling: Record "Usage Data Billing";
        UsageDataGenericImport: Record "Usage Data Generic Import";
    begin
        // [SCENARIO] Ensure that Usage Data Billing contains Subscription Line Entry No and Product details after processing usage data import

        // [GIVEN] Create Usage data and process it
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Unit Cost Surcharge", LibraryRandom.RandDec(10, 2));

        // [WHEN] Process Usage Data Import
        PostDocument := false;
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);

        // [THEN] Test that Subscription Line Entry No and Product details are populated in Usage Data Billing
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.");
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindFirst();
        UsageDataBilling.FindSet();
        repeat
            UsageDataBilling.TestField("Subscription Line Entry No.");
            SubscriptionLine.Get(UsageDataBilling."Subscription Line Entry No.");
            UsageDataBilling.TestField("Subscription Line Description", SubscriptionLine.Description);
            UsageDataBilling.TestField("Product ID", UsageDataGenericImport."Product ID");
            UsageDataBilling.TestField("Product Name", UsageDataGenericImport."Product Name");
        until UsageDataBilling.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure ErrorUsageDataBillingIsNotRecalculatedOnProcessing()
    var
        UsageDataBilling: Record "Usage Data Billing";
    begin
        // [SCENARIO] Usage Data Billing marked with Error (currency mismatch) is skipped when processing the Usage Data Billing

        // [GIVEN] Usage Data Billing created for contracts that do not allow a different currency in the usage data
        Initialize();
        CreateUsageDataBillingWithCurrencyMismatch("Usage Based Pricing"::"Usage Quantity", LibraryRandom.RandDec(10, 2));

        // [GIVEN] All created Usage Data Billing lines have Error status and no prices calculated
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.");
        Assert.RecordIsNotEmpty(UsageDataBilling);
        UsageDataBilling.SetFilter("Processing Status", '<>%1', Enum::"Processing Status"::Error);
        Assert.RecordIsEmpty(UsageDataBilling);

        // [WHEN] Process Usage Data Billing
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");

        // [THEN] The lines keep the Error status and the prices are not calculated
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.");
        UsageDataBilling.FindSet();
        repeat
            UsageDataBilling.TestField("Processing Status", Enum::"Processing Status"::Error);
            UsageDataBilling.TestField("Unit Price", 0);
            UsageDataBilling.TestField(Amount, 0);
        until UsageDataBilling.Next() = 0;

        // [THEN] The Usage Data Import is in Error as well
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", Enum::"Processing Status"::Error);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure ErrorUsageDataBillingDoesNotUpdateSubscription()
    var
        CustomerSubscriptionLine: Record "Subscription Line";
        ExpectedQuantity: Decimal;
        ExpectedPrice: Decimal;
        ExpectedUnitCost: Decimal;
    begin
        // [SCENARIO] Usage Data Billing marked with Error (currency mismatch) does not update the Subscription and its Subscription Lines

        // [GIVEN] Usage Data Billing created for contracts that do not allow a different currency in the usage data
        Initialize();
        CreateUsageDataBillingWithCurrencyMismatch("Usage Based Pricing"::"Usage Quantity", LibraryRandom.RandDec(10, 2));

        SubscriptionHeader.Get(SubscriptionHeader."No.");
        ExpectedQuantity := SubscriptionHeader.Quantity;
        FindCustomerSubscriptionLine(CustomerSubscriptionLine, SubscriptionHeader."No.");
        ExpectedPrice := CustomerSubscriptionLine.Price;
        ExpectedUnitCost := CustomerSubscriptionLine."Unit Cost";

        // [WHEN] Process Usage Data Billing
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");

        // [THEN] Neither the Subscription quantity nor the prices in the Subscription Line are updated
        SubscriptionHeader.Get(SubscriptionHeader."No.");
        SubscriptionHeader.TestField(Quantity, ExpectedQuantity);
        CustomerSubscriptionLine.Get(CustomerSubscriptionLine."Entry No.");
        CustomerSubscriptionLine.TestField(Price, ExpectedPrice);
        CustomerSubscriptionLine.TestField("Unit Cost", ExpectedUnitCost);
    end;

    [Test]
    procedure ExistForContractLineDependsOnUsageDataForContractLine()
    var
        CustomerContractLine1: Record "Cust. Sub. Contract Line";
        UsageDataBilling: Record "Usage Data Billing";
        UsageDataExist: Boolean;
    begin
        // [SCENARIO] Action Usage Data should be disabled if there is no Usage Data for Contract Line and should be enabled if there is Usage Data for Contract Line

        // [GIVEN] Create Customer Subscription Contract with line
        Initialize();
        UsageBasedBTestLibrary.MockCustomerContractLine(CustomerContractLine1);

        // [WHEN] Contract line is selected
        UsageDataExist := UsageDataBilling.ExistForContractLine("Service Partner"::Customer, CustomerContractLine1."Subscription Contract No.", CustomerContractLine1."Line No.");

        // [THEN] Action Usage Data should be disabled
        Assert.IsFalse(UsageDataExist, 'Usage Data Action should be disabled');

        // [WHEN] Usage Data is created and Contract line is selected
        UsageBasedBTestLibrary.MockCustomerContractLine(CustomerContractLine1);
        UsageBasedBTestLibrary.MockUsageDataBillingForContractLine(UsageDataBilling, "Service Partner"::Customer, CustomerContractLine1."Subscription Contract No.", CustomerContractLine1."Line No.");
        UsageDataExist := UsageDataBilling.ExistForContractLine("Service Partner"::Customer, CustomerContractLine1."Subscription Contract No.", CustomerContractLine1."Line No.");

        // [THEN] Action Usage Data should be enabled
        Assert.IsTrue(UsageDataExist, 'Usage Data Action should be enabled');
    end;

    [Test]
    procedure ExistForDocumentsDependsOnUsageDataForDocument()
    var
        Item1: Record Item;
        SalesHeader1: Record "Sales Header";
        SalesLine1: Record "Sales Line";
        UsageDataBilling: Record "Usage Data Billing";
        UsageDataExist: Boolean;
    begin
        // [SCENARIO] Action Usage Data should be disabled if there is no Usage Data for Document line and should be enabled if there is Usage Data for Document Line

        // [GIVEN] Create Sales Invoice
        Initialize();
        LibraryInventory.CreateNonInventoryTypeItem(Item1);
        LibrarySales.CreateSalesHeader(SalesHeader1, SalesHeader1."Document Type"::Invoice, '');
        LibrarySales.CreateSalesLine(SalesLine1, SalesHeader1, SalesLine1.Type::Item, Item1."No.", LibraryRandom.RandInt(100));

        // [WHEN] Sales line is selected
        UsageDataExist := UsageDataBilling.ExistForSalesDocuments(SalesLine1."Document Type", SalesLine1."Document No.", SalesLine1."Line No.");

        // [THEN] Action Usage Data should be disabled
        Assert.IsFalse(UsageDataExist, 'Usage Data Action should be disabled');

        // [WHEN] Usage Data is created and Sales line is selected
        UsageBasedBTestLibrary.MockUsageDataBillingForDocuments(UsageDataBilling, SalesLine1."Document Type", SalesLine1."Document No.", SalesLine1."Line No.");
        UsageDataExist := UsageDataBilling.ExistForSalesDocuments(SalesLine1."Document Type", SalesLine1."Document No.", SalesLine1."Line No.");

        // [THEN] Action Usage Data should be enabled
        Assert.IsTrue(UsageDataExist, 'Usage Data Action should be enabled');
    end;

    [Test]
    procedure ExistForRecurringBillingDependsOnBillingUsageData()
    var
        BillingLine1: Record "Billing Line";
        UsageDataBilling: Record "Usage Data Billing";
        UsageDataExist: Boolean;
    begin
        // [SCENARIO] Action Usage Data should be disabled if there is no Usage Data for Billing Line and should be enabled if there is Usage Data for Billing Line

        // [GIVEN] Create Billing Line
        Initialize();
        UsageBasedBTestLibrary.MockBillingLine(BillingLine1);

        // [WHEN] Billing line is selected
        UsageDataExist := UsageDataBilling.ExistForRecurringBilling(BillingLine1."Subscription Header No.", BillingLine1."Subscription Line Entry No.", BillingLine1."Document Type", BillingLine1."Document No.");

        // [THEN] Action Usage Data should be disabled
        Assert.IsFalse(UsageDataExist, 'Usage Data Action should be disabled');

        // [WHEN] Usage Data is created and Billing line is selected
        UsageBasedBTestLibrary.MockBillingLineWithServObjectNo(BillingLine1);
        UsageBasedBTestLibrary.CreateSalesInvoiceAndAssignToBillingLine(BillingLine1);
        UsageBasedBTestLibrary.MockUsageDataForBillingLine(UsageDataBilling, BillingLine1);
        UsageDataExist := UsageDataBilling.ExistForRecurringBilling(BillingLine1."Subscription Header No.", BillingLine1."Subscription Line Entry No.", BillingLine1."Document Type", BillingLine1."Document No.");

        // [THEN] Action Usage Data should be enabled
        Assert.IsTrue(UsageDataExist, 'Usage Data Action should be enabled');
    end;

    [Test]
    procedure ExistForServiceCommitmentsDependsOnServiceCommitmentUsageData()
    var
        SubscriptionLine2: Record "Subscription Line";
        UsageDataBilling: Record "Usage Data Billing";
        UsageDataExist: Boolean;
    begin
        // [SCENARIO] Action Usage Data should be disabled if there is no Usage Data for Subscription Line Line and should be enabled if there is Usage Data for Subscription Line Line

        // [GIVEN] Create Subscription Line
        Initialize();
        UsageBasedBTestLibrary.MockServiceCommitmentLine(SubscriptionLine2);

        // [WHEN] Subscription Line line is selected
        UsageDataExist := UsageDataBilling.ExistForServiceCommitments(SubscriptionLine2.Partner, SubscriptionLine2."Subscription Header No.", SubscriptionLine2."Entry No.");

        // [THEN] Action Usage Data should be disabled
        Assert.IsFalse(UsageDataExist, 'Usage Data Action should be disabled');

        // [WHEN] Usage data is created and Subscription Line line is selected
        UsageBasedBTestLibrary.MockUsageDataBillingForServiceCommitmentLine(UsageDataBilling, SubscriptionLine2.Partner, SubscriptionLine2."Subscription Header No.", SubscriptionLine2."Entry No.");
        UsageDataExist := UsageDataBilling.ExistForServiceCommitments(SubscriptionLine2.Partner, SubscriptionLine2."Subscription Header No.", SubscriptionLine2."Entry No.");

        // [THEN] Action Usage Data should be enabled
        Assert.IsTrue(UsageDataExist, 'Usage Data Action should be enabled');
    end;

    [Test]
    procedure ExpectErrorIfGenericSettingIsNotLinkedToDataExchangeDefinition()
    begin
        // [SCENARIO] Error is expected when generic import setting is not linked to a data exchange definition
        // [GIVEN] Usage data for generic import and an unlinked data exchange definition
        Initialize();
        SetupUsageDataForProcessingToGenericImport();
        SetupDataExchangeDefinition();
        UsageDataImport."Processing Step" := Enum::"Processing Step"::"Create Imported Lines";
        UsageDataImport.Modify(false);

        // [WHEN] Running import and process usage data
        // [THEN] Error is raised because generic setting is not linked
        asserterror Codeunit.Run(Codeunit::"Import And Process Usage Data", UsageDataImport);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure ExpectErrorIfServiceCommitmentIsNotAssignedToContract()
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
    begin
        // [SCENARIO] Error is expected when creating usage data billing if subscription lines are not fully assigned to contracts
        // [GIVEN] Service object with subscription lines where only customer contract is assigned (vendor contract missing)
        Initialize();
        SetupUsageDataForProcessingToGenericImport(WorkDate(), WorkDate(), WorkDate(), WorkDate(), 1, false);
        SetupDataExchangeDefinition();
        ContractTestLibrary.CreateCustomer(Customer);
        CreateSubscriptionItemWithPrices(1, 1);
        SetupItemWithMultipleServiceCommitmentPackages();
        ContractTestLibrary.CreateServiceObjectForItem(SubscriptionHeader, Item."No.");
        SubscriptionHeader.InsertServiceCommitmentsFromStandardServCommPackages(WorkDate());
        SubscriptionHeader."End-User Customer No." := Customer."No.";
        SubscriptionHeader.Modify(false);
        CreateCustomerContractAndAssignServiceCommitments();
        UsageBasedBTestLibrary.ConnectDataExchDefinitionToUsageDataGenericSettings(DataExchDef.Code, GenericImportSettings);

        ProcessUsageDataImport(Enum::"Processing Step"::"Create Imported Lines");
        ProcessUsageDataImport(Enum::"Processing Step"::"Process Imported Lines");

        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindFirst();
        PrepareServiceCommitmentAndUsageDataGenericImportForUsageBilling(UsageDataGenericImport, "Usage Based Pricing"::"Usage Quantity", '1D', '1D');
        Codeunit.Run(Codeunit::"Import And Process Usage Data", UsageDataImport);
        UsageDataImport.SetRecFilter();

        // [WHEN] Creating usage data billing
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Create Usage Data Billing");

        // [THEN] Processing status is Error because not all subscription lines are assigned to contracts
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", Enum::"Processing Status"::Error);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure ExpectErrorOnDeleteCustomerContractLine()
    var
        UsageDataBilling: Record "Usage Data Billing";
    begin
        // [SCENARIO] Error is expected when trying to delete a customer contract line that has usage data billing
        // [GIVEN] Usage data billing linked to a customer contract line
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        UsageDataBilling.SetRange(Partner, "Service Partner"::Customer);
        UsageDataBilling.FindFirst();
        CustomerContractLine.Get(UsageDataBilling."Subscription Contract No.", UsageDataBilling."Subscription Contract Line No.");

        // [WHEN] Deleting the customer contract line
        // [THEN] Error is raised
        asserterror CustomerContractLine.Delete(true);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    procedure ExpectErrorOnDeleteUsageDataImportIfDocumentIsCreated()
    begin
        // [SCENARIO] Error is expected when deleting usage data import after documents have been created
        // [GIVEN] Usage data import with processed billing and created customer contract invoices
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        PostDocument := true;
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);

        // [WHEN] Deleting the usage data import or its billing lines
        // [THEN] Error is raised
        asserterror UsageDataImport.Delete(true);
        asserterror UsageDataImport.DeleteUsageDataBillingLines();
    end;

    [Test]
    procedure ExpectErrorWhenDataExchangeDefinitionIsNotGenericImportForGenericImportSettings()
    var
        DataExchDefType: Enum "Data Exchange Definition Type";
        ListOfOrdinals: List of [Integer];
    begin
        // [SCENARIO] Error for validating Data Exchange Definition for types different than Generic Import
        // [GIVEN] A usage data supplier with generic import settings
        Initialize();
        UsageBasedBTestLibrary.CreateUsageDataSupplier(UsageDataSupplier, Enum::"Usage Data Supplier Type"::Generic, true, Enum::"Vendor Invoice Per"::Import);
        UsageBasedBTestLibrary.CreateGenericImportSettings(GenericImportSettings, UsageDataSupplier."No.", true, true);

        ListOfOrdinals := "Data Exchange Definition Type".Ordinals();
        // [WHEN] Validating data exchange definition for each type
        // [THEN] Only "Generic Import" type succeeds; all others raise an error
        foreach i in ListOfOrdinals do begin
            DataExchDefType := "Data Exchange Definition Type".FromInteger(i);
            UsageBasedBTestLibrary.CreateDataExchDefinition(DataExchDef, FileType::"Variable Text", DataExchDefType, FileEncoding::"UTF-8", ColumnSeparator::Semicolon, '', 1);
            if DataExchDefType = "Data Exchange Definition Type"::"Generic Import" then
                GenericImportSettings.Validate("Data Exchange Definition", DataExchDef.Code)
            else
                asserterror GenericImportSettings.Validate("Data Exchange Definition", DataExchDef.Code);
        end;
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure ExpectErrorWhenServiceCommitmentStartDateIsNotValid()
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
    begin
        // [SCENARIO] Error is expected when subscription line start date does not match usage data
        // [GIVEN] Usage data imported on WorkDate and service object created with start date before WorkDate
        Initialize();
        SetupUsageDataForProcessingToGenericImport();
        SetupDataExchangeDefinition();
        UsageBasedBTestLibrary.ConnectDataExchDefinitionToUsageDataGenericSettings(DataExchDef.Code, GenericImportSettings);
        ProcessUsageDataImport(Enum::"Processing Step"::"Create Imported Lines");

        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindFirst();

        SetupServiceObjectAndContracts(CalcDate('<-1D>', WorkDate())); // Usage data generic import is created on WorkDate

        // [WHEN] Processing imported lines with mismatched start date
        ProcessUsageDataImport(Enum::"Processing Step"::"Process Imported Lines");

        // [THEN] Processing status is Error due to invalid start date
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindFirst();
        UsageDataGenericImport.TestField("Processing Status", Enum::"Processing Status"::Error);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure ExpectNoInvoicesCreateIfUsageDataImportProcessingStatusIsError()
    var
        UsageDataBilling: Record "Usage Data Billing";
    begin
        // [SCENARIO] When usage data import has error processing status
        // expect no invoices to be created

        // [GIVEN] Create usage data and set processing status to error manually
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Usage Quantity", WorkDate(), WorkDate(), WorkDate(), WorkDate(), LibraryRandom.RandDec(10, 2));
        PostDocument := false;
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.Validate("Processing Status", Enum::"Processing Status"::Error);
        UsageDataImport.Modify(false);

        // [WHEN] Try to create Customer Subscription Contract invoices; Error should be caught and no usage data lines should be taken into contract invoice
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);

        // [THEN] Test if Processing Status Error is set in Usage Data Import and that no invoice has been created and assigned in Usage Data Billing
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", Enum::"Processing Status"::Error);
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer, UsageDataBilling."Document Type"::Invoice);
        Assert.RecordIsEmpty(UsageDataBilling);
    end;

    [Test]
    procedure IsUsageDataBillingFoundReturnsLineWithUsageBasedPricingAboveUnitCostSurcharge()
    var
        SubscriptionLine2: Record "Subscription Line";
        UsageDataBillingExtendedValue: Record "Usage Data Billing";
        UsageDataBillingNoneValue: Record "Usage Data Billing";
        FilteredUsageDataBilling: Record "Usage Data Billing";
        BillingFromDate: Date;
        BillingToDate: Date;
    begin
        // [SCENARIO] SetUsageDataBillingFilters uses an open-ended (>=) filter on "Usage Base Pricing", so a Usage Data Billing line carrying a value above the shipped "Unit Cost Surcharge" (added through a test-only enum extension) is still returned by IsUsageDataBillingFound

        // [GIVEN] A Subscription Line
        Initialize();
        ContractTestLibrary.InitContractsApp();
        UsageBasedBTestLibrary.MockServiceCommitmentLine(SubscriptionLine2);
        BillingFromDate := WorkDate();
        BillingToDate := WorkDate();

        // [GIVEN] A Usage Data Billing line for that Subscription Line, Document Type None, within the billing period, with a "Usage Base Pricing" value above "Unit Cost Surcharge" (ordinal 100 from the test enum extension)
        UsageBasedBTestLibrary.MockUsageDataBillingForServiceCommitmentLine(UsageDataBillingExtendedValue, SubscriptionLine2.Partner, SubscriptionLine2."Subscription Header No.", SubscriptionLine2."Entry No.");
        UsageDataBillingExtendedValue."Document Type" := UsageDataBillingExtendedValue."Document Type"::None;
        UsageDataBillingExtendedValue."Charge Start Date" := BillingFromDate;
        UsageDataBillingExtendedValue."Charge End Date" := BillingToDate;
        UsageDataBillingExtendedValue."Usage Base Pricing" := Enum::"Usage Based Pricing"::"Test Above Unit Cost Surcharge";
        UsageDataBillingExtendedValue.Modify(false);

        // [GIVEN] A second Usage Data Billing line for the same Subscription Line but with "Usage Base Pricing" = None (below the filter boundary)
        UsageBasedBTestLibrary.MockUsageDataBillingForServiceCommitmentLine(UsageDataBillingNoneValue, SubscriptionLine2.Partner, SubscriptionLine2."Subscription Header No.", SubscriptionLine2."Entry No.");
        UsageDataBillingNoneValue."Document Type" := UsageDataBillingNoneValue."Document Type"::None;
        UsageDataBillingNoneValue."Charge Start Date" := BillingFromDate;
        UsageDataBillingNoneValue."Charge End Date" := BillingToDate;
        UsageDataBillingNoneValue."Usage Base Pricing" := Enum::"Usage Based Pricing"::None;
        UsageDataBillingNoneValue.Modify(false);

        // [WHEN] Checking whether the Subscription Line finds Usage Data Billing to invoice
        // [THEN] The line carrying the extended value is found (open-ended >= filter)
        Assert.IsTrue(SubscriptionLine2.IsUsageDataBillingFound(FilteredUsageDataBilling, BillingFromDate, BillingToDate), 'Usage Data Billing with a "Usage Base Pricing" value above "Unit Cost Surcharge" should be found by the open-ended filter.');

        // [THEN] Exactly the extended-value line is returned, the "None"-valued line is filtered out
        Assert.RecordCount(FilteredUsageDataBilling, 1);
        FilteredUsageDataBilling.FindFirst();
        FilteredUsageDataBilling.TestField("Usage Base Pricing", Enum::"Usage Based Pricing"::"Test Above Unit Cost Surcharge");
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    procedure NegativeQuantityIsKeptOnSalesLineWhenUsageAmountIsZero()
    var
        UsageDataBilling: Record "Usage Data Billing";
        ReversalQuantity: Decimal;
    begin
        // [SCENARIO] Customer usage that is reversed within the period sums up to a zero amount; the invoice line keeps the negative quantity of the last usage entry

        // [GIVEN] Customer and vendor usage with usage quantity pricing, reversed by a negative usage entry so that quantity and amounts sum up to zero
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Usage Quantity", LibraryRandom.RandIntInRange(1, 10));
        ReversalQuantity := ReverseUsageDataBilling("Service Partner"::Customer);
        ReverseUsageDataBilling("Service Partner"::Vendor);
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);

        // [WHEN] The customer contract billing document is created
        PostDocument := false;
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);

        // [THEN] The sales line keeps the negative quantity of the reversing usage entry and has a zero amount
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer, UsageDataBilling."Document Type"::Invoice);
        UsageDataBilling.FindFirst();
        SalesLine.Get(SalesLine."Document Type"::Invoice, UsageDataBilling."Document No.", UsageDataBilling."Document Line No.");
        Assert.AreEqual(ReversalQuantity, SalesLine.Quantity, ZeroUsageAmountQuantitySignLbl);
        SalesLine.TestField("Line Amount", 0);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateVendorBillingDocumentPageHandler,MessageHandler')]
    procedure NegativeQuantityIsKeptOnPurchaseLineWhenUsageCostAmountIsZero()
    var
        UsageDataBilling: Record "Usage Data Billing";
        ReversalQuantity: Decimal;
    begin
        // [SCENARIO] Vendor usage that is reversed within the period sums up to a zero cost amount; the invoice line keeps the negative quantity of the last usage entry

        // [GIVEN] Customer and vendor usage with usage quantity pricing, reversed by a negative usage entry so that quantity and amounts sum up to zero
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Usage Quantity", LibraryRandom.RandIntInRange(1, 10));
        ReverseUsageDataBilling("Service Partner"::Customer);
        ReversalQuantity := ReverseUsageDataBilling("Service Partner"::Vendor);
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);

        // [WHEN] The vendor contract billing document is created
        PostDocument := false;
        UsageDataImport.CollectVendorContractsAndCreateInvoices(UsageDataImport);

        // [THEN] The purchase line keeps the negative quantity of the reversing usage entry and has a zero amount
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Vendor, UsageDataBilling."Document Type"::Invoice);
        UsageDataBilling.FindFirst();
        PurchaseLine.Get(PurchaseLine."Document Type"::Invoice, UsageDataBilling."Document No.", UsageDataBilling."Document Line No.");
        Assert.AreEqual(ReversalQuantity, PurchaseLine.Quantity, ZeroUsageAmountQuantitySignLbl);
        PurchaseLine.TestField("Line Amount", 0);
    end;

    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    [Test]
    procedure PostingCreditMemoWithoutAppliesToDocNoDoesNotDuplicateUsageDataBilling()
    var
        UsageDataBilling: Record "Usage Data Billing";
        InitialBillingCount: Integer;
    begin
        // [SCENARIO] Posting a usage-based credit memo without "Applies-to Doc. No." must not create additional usage data billing records (PDD-821)
        // [GIVEN] A customer contract with usage-based service commitments, invoiced and with a corrective credit memo
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        PostDocument := true;
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer, UsageDataBilling."Document Type"::"Posted Invoice");
        UsageDataBilling.FindFirst();

        // [GIVEN] Create a corrective credit memo and clear "Applies-to Doc. No." to simulate a standalone credit memo
        SalesInvoiceHeader.Get(UsageDataBilling."Document No.");
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, SalesCrMemoHeader);
        SalesCrMemoHeader.Validate("Applies-to Doc. No.", '');
        SalesCrMemoHeader.Modify(true);

        // [WHEN] Count billing records before posting and then post the credit memo
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer);
        InitialBillingCount := UsageDataBilling.Count();
        LibrarySales.PostSalesDocument(SalesCrMemoHeader, true, true);

        // [THEN] No additional usage data billing records should be created (no duplication)
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer);
        Assert.AreEqual(InitialBillingCount, UsageDataBilling.Count(), 'Posting a credit memo without Applies-to Doc. No. must not create additional usage data billing records.');
        UsageDataBilling.FilterOnDocumentTypeAndDocumentNo("Service Partner"::Customer, Enum::"Usage Based Billing Doc. Type"::None, '');
        UsageDataBilling.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        Assert.RecordIsEmpty(UsageDataBilling);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure ProcessingStatusIsResetToOkWhenNoErrorsRemain()
    var
        StaleErrorLbl: Label 'Error from an earlier processing step.', Locked = true;
    begin
        // [SCENARIO] A stale Error on the Usage Data Import is cleared when Process Usage Data Billing finds no errors

        // [GIVEN] Usage Data Billing without errors
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Usage Quantity", LibraryRandom.RandDec(10, 2));

        // [GIVEN] The import carries an Error and a reason from an earlier processing step
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.SetErrorReason(StaleErrorLbl);
        UsageDataImport.Modify(false);

        // [WHEN] Process Usage Data Billing
        UsageDataImport.SetRecFilter();
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");

        // [THEN] The import is Ok again and the stale reason is gone
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", Enum::"Processing Status"::Ok);
        UsageDataImport.TestField("Reason (Preview)", '');
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure ProcessingStatusIsSetToOkAfterSuccessfulProcessing()
    var
        UsageDataBilling: Record "Usage Data Billing";
    begin
        // [SCENARIO] Usage Data Billing lines that are processed without an error get Processing Status = Ok

        // [GIVEN] Usage Data Billing created for contracts that allow the usage data currency
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Usage Quantity", LibraryRandom.RandDec(10, 2));

        // [GIVEN] The lines are not processed yet
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.");
        UsageDataBilling.SetFilter("Processing Status", '<>%1', Enum::"Processing Status"::None);
        Assert.RecordIsEmpty(UsageDataBilling);

        // [WHEN] Process Usage Data Billing
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");

        // [THEN] Every line is marked as Ok and the import stays Ok
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.");
        UsageDataBilling.FindSet();
        repeat
            UsageDataBilling.TestField("Processing Status", Enum::"Processing Status"::Ok);
        until UsageDataBilling.Next() = 0;

        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", Enum::"Processing Status"::Ok);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure ProcessUsageDataBillingWithZeroQuantitySucceeds()
    begin
        // [SCENARIO] Processing usage data billing with quantity 0 succeeds without error
        // [GIVEN] Usage data billing with zero quantity and zero service object quantity
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Usage Quantity", WorkDate(), WorkDate(), WorkDate(), WorkDate(), 0);
        SubscriptionHeader.Quantity := 0;
        SubscriptionHeader.Modify(false);

        // [WHEN] Processing usage data billing
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");

        // [THEN] Processing should not result in error
        UsageDataImport.Get(UsageDataImport."Entry No.");
        Assert.AreNotEqual(Enum::"Processing Status"::Error, UsageDataImport."Processing Status", 'Processing of usage data billing with quantity 0 should not result in error.');
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure ReopeningUsageDataImportRestoresProcessingStatus()
    begin
        // [SCENARIO] Reopening a closed Usage Data Import restores the status from the imported lines and the usage data billing

        // [GIVEN] A processed and closed Usage Data Import
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Usage Quantity", LibraryRandom.RandDec(10, 2));
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.SetRecFilter();
        UsageDataImport.CloseUsageDataImports(UsageDataImport);
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", Enum::"Processing Status"::Closed);

        // [WHEN] The import is reopened
        UsageDataImport.SetRecFilter();
        UsageDataImport.ReopenUsageDataImports(UsageDataImport);

        // [THEN] The status is Ok again, because no usage data billing line is in error
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", Enum::"Processing Status"::Ok);

        // [THEN] The import can be processed again
        UsageDataImport.SetRecFilter();
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", Enum::"Processing Status"::Ok);
    end;

    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    [Test]
    procedure ResetUsageDataBillingWhenRelatedSalesInvoiceLineIsDeleted()
    var
        UsageDataBilling: Record "Usage Data Billing";
    begin
        // [SCENARIO] When sales invoice with usage data is created if a line is deleted related usage data billing should be reset
        // [GIVEN] A customer contract with usage-based service commitments and a sales invoice created from usage data
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        PostDocument := false;
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer, UsageDataBilling."Document Type"::"Invoice");
        UsageDataBilling.FindFirst();

        SalesLine.Reset();
        SalesLine.SetRange("Document Type", "Sales Document Type"::Invoice);
        SalesLine.SetRange("Document No.", UsageDataBilling."Document No.");
        SalesLine.SetRange(Type, "Sales Line Type"::Item);
        SalesLine.FindFirst();

        // [WHEN] Delete the first line (simulate user action)
        SalesLine.Delete(true);

        // [THEN] Check that invoice data is removed from usage data billing
        UsageDataBilling.Reset();
        UsageDataBilling.Get(UsageDataBilling."Entry No.");
        UsageDataBilling.TestField("Document Type", UsageDataBilling."Document Type"::None);
        UsageDataBilling.TestField("Document No.", '');
        UsageDataBilling.TestField("Document Line No.", 0);
        UsageDataBilling.TestField("Billing Line Entry No.", 0);
    end;

    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateVendorBillingDocumentPageHandler,MessageHandler')]
    [Test]
    procedure ResetUsageDataBillingWhenRelatedPurchLineIsDeleted()
    var
        UsageDataBilling: Record "Usage Data Billing";
    begin
        // [SCENARIO] When purchase invoice with usage data is created if a line is deleted related usage data billing should be reset
        // [GIVEN] A vendor contract with usage-based service commitments and a purchase invoice created from usage data
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataImport.CollectVendorContractsAndCreateInvoices(UsageDataImport);
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Vendor, UsageDataBilling."Document Type"::Invoice);
        UsageDataBilling.FindFirst();

        PurchaseHeader.Get(PurchaseHeader."Document Type"::Invoice, UsageDataBilling."Document No.");

        PurchaseLine.Reset();
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange(Type, "Sales Line Type"::Item);
        PurchaseLine.FindFirst();

        // [WHEN] Delete the first line (simulate user action)
        PurchaseLine.Delete(true);

        // [THEN] Check that invoice data is removed from usage data billing
        UsageDataBilling.Reset();
        UsageDataBilling.Get(UsageDataBilling."Entry No.");
        UsageDataBilling.TestField("Document Type", UsageDataBilling."Document Type"::None);
        UsageDataBilling.TestField("Document No.", '');
        UsageDataBilling.TestField("Document Line No.", 0);
        UsageDataBilling.TestField("Billing Line Entry No.", 0);
    end;

    [Test]
    procedure SubscriptionLinePriceIsKeptForFixedQuantity()
    var
        VendorSubscriptionLine: Record "Subscription Line";
        ChargeStartDate: Date;
    begin
        // [SCENARIO] Processing usage data for subscription lines with fixed quantity pricing does not change their price or unit cost, even if the charge period covers several billing base periods
        // [GIVEN] Customer and vendor subscription lines with fixed quantity pricing, a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with a unit cost of 30 for a charge period of exactly three months
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);

        // [WHEN] The usage data is processed
        ProcessUsageDataForChargePeriod(ChargeStartDate, CalcDate('<3M-1D>', ChargeStartDate), 1, 30, 0, "Usage Based Pricing"::"Fixed Quantity", 7.5, 7.5);

        // [THEN] The subscription lines keep their price and unit cost per month
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(7.5, SubscriptionLine.Price, 'The price of the customer subscription line must not change.');
        Assert.AreEqual(7.5, SubscriptionLine."Unit Cost", 'The unit cost of the customer subscription line must not change.');
        FindVendorSubscriptionLine(VendorSubscriptionLine);
        Assert.AreEqual(7.5, VendorSubscriptionLine.Price, 'The price of the vendor subscription line must not change.');
    end;

    [Test]
    procedure SubscriptionLinePriceIsKeptForFixedQuantityWithNegativeChargePeriod()
    var
        UsageDataBilling: Record "Usage Data Billing";
        VendorSubscriptionLine: Record "Subscription Line";
        ChargeStartDate: Date;
    begin
        // [SCENARIO] Usage data for subscription lines with fixed quantity pricing is processed without error, even if its charge period ends before it starts, because fixed quantity pricing does not use the charge period to update the subscription lines
        // [GIVEN] Customer and vendor subscription lines with fixed quantity pricing, a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with a unit cost of 30 for a charge period that ends five days before it starts
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);

        // [WHEN] The usage data is processed
        ProcessUsageDataForChargePeriod(ChargeStartDate, ChargeStartDate - 5, 1, 30, 0, "Usage Based Pricing"::"Fixed Quantity", 7.5, 7.5);

        // [THEN] The usage data import and all its usage data billings are processed without a reason
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataBilling.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        Assert.RecordCount(UsageDataBilling, 2);
        UsageDataBilling.SetRange("Processing Status", "Processing Status"::Ok);
        UsageDataBilling.SetRange("Reason (Preview)", '');
        Assert.RecordCount(UsageDataBilling, 2);

        // [THEN] The subscription lines keep their price and unit cost per month
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(7.5, SubscriptionLine.Price, 'The price of the customer subscription line must not change.');
        Assert.AreEqual(7.5, SubscriptionLine."Unit Cost", 'The unit cost of the customer subscription line must not change.');
        FindVendorSubscriptionLine(VendorSubscriptionLine);
        Assert.AreEqual(7.5, VendorSubscriptionLine.Price, 'The price of the vendor subscription line must not change.');
    end;

    [Test]
    procedure SubscriptionLinePricesAreConvertedToBillingBasePeriodForUnitCostSurcharge()
    var
        VendorSubscriptionLine: Record "Subscription Line";
        ChargeStartDate: Date;
    begin
        // [SCENARIO] For unit cost surcharge pricing, the unit cost and the surcharged price for a charge period of several billing base periods are stored on the subscription lines per billing base period
        // [GIVEN] A subscription with a quantity of 2, and subscription lines with a unit cost surcharge of 20 %, a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with a quantity of 2 and a unit cost of 30 for a charge period of exactly three months
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);
        SubscriptionHeader.Get(SubscriptionHeader."No.");
        SubscriptionHeader.Quantity := 2;
        SubscriptionHeader.Modify(false);
        ImportUsageDataForChargePeriod(ChargeStartDate, CalcDate('<3M-1D>', ChargeStartDate), 2, 30, 0, "Usage Based Pricing"::"Unit Cost Surcharge", '<1M>', '<1Y>', 7.5, 7.5, 1);
        SubscriptionLine.Reset();
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        SubscriptionLine.ModifyAll("Pricing Unit Cost Surcharge %", 20, false);

        // [WHEN] The usage data is processed
        CreateAndProcessUsageDataBilling();

        // [THEN] The customer subscription line gets the unit cost and the surcharged price per month
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(12, SubscriptionLine.Price, 'The surcharged price must be stored per billing base period.');
        Assert.AreEqual(10, SubscriptionLine."Unit Cost", 'The imported unit cost must be stored per billing base period.');

        // [THEN] The vendor subscription line gets the unit cost per month as its price
        FindVendorSubscriptionLine(VendorSubscriptionLine);
        Assert.AreEqual(10, VendorSubscriptionLine.Price, 'The imported cost must be stored as price per billing base period.');
    end;

    [Test]
    procedure SubscriptionLinePricesAreConvertedToBillingBasePeriodForUnitCostSurchargeWithDifferentChargeStartDates()
    var
        VendorSubscriptionLine: Record "Subscription Line";
        ChargeStartDate: Date;
    begin
        // [SCENARIO] For unit cost surcharge pricing, the unit cost and the surcharged price for charge periods with different start dates and the same end date are stored on the subscription lines per billing base period
        // [GIVEN] A subscription with a quantity of 3, and subscription lines with a unit cost surcharge of 20 %, a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with a quantity of 1 for two months and a quantity of 2 for the second of these months, with a unit cost of 12 per month
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);
        SubscriptionHeader.Get(SubscriptionHeader."No.");
        SubscriptionHeader.Quantity := 3;
        SubscriptionHeader.Modify(false);
        ImportUsageDataForDifferentChargeStartDates(ChargeStartDate, 12, 0, "Usage Based Pricing"::"Unit Cost Surcharge");
        SubscriptionLine.Reset();
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        SubscriptionLine.ModifyAll("Pricing Unit Cost Surcharge %", 20, false);

        // [WHEN] The usage data is processed
        CreateAndProcessUsageDataBilling();

        // [THEN] The customer subscription line gets the unit cost and the surcharged price per month
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(14.4, SubscriptionLine.Price, 'The surcharged price must be stored per billing base period.');
        Assert.AreEqual(12, SubscriptionLine."Unit Cost", 'The imported unit cost must be stored per billing base period.');

        // [THEN] The vendor subscription line gets the unit cost per month as its price
        FindVendorSubscriptionLine(VendorSubscriptionLine);
        Assert.AreEqual(12, VendorSubscriptionLine.Price, 'The imported cost must be stored as price per billing base period.');
    end;

    [Test]
    procedure SubscriptionLinePricesAreDividedBySubscriptionQuantityForUnitCostSurcharge()
    var
        VendorSubscriptionLine: Record "Subscription Line";
        ChargeStartDate: Date;
    begin
        // [SCENARIO] For unit cost surcharge pricing, the imported cost and the surcharged amount are divided by the quantity of the subscription, not by the imported quantity
        // [GIVEN] A subscription with a quantity of 5, and subscription lines with a unit cost surcharge of 20 %, a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with a quantity of 10 and a unit cost of 12 for one month
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);
        SubscriptionHeader.Get(SubscriptionHeader."No.");
        SubscriptionHeader.Quantity := 5;
        SubscriptionHeader.Modify(false);
        ImportUsageDataForChargePeriod(ChargeStartDate, CalcDate('<CM>', ChargeStartDate), 10, 12, 0, "Usage Based Pricing"::"Unit Cost Surcharge", '<1M>', '<1Y>', 7.5, 7.5, 1);
        SubscriptionLine.Reset();
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        SubscriptionLine.ModifyAll("Pricing Unit Cost Surcharge %", 20, false);

        // [WHEN] The usage data is processed
        CreateAndProcessUsageDataBilling();

        // [THEN] The customer subscription line gets the cost of 120 and the surcharged amount of 144 divided by the subscription quantity of 5
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(28.8, SubscriptionLine.Price, 'The surcharged price must be based on the subscription quantity.');
        Assert.AreEqual(24, SubscriptionLine."Unit Cost", 'The unit cost must be based on the subscription quantity.');

        // [THEN] The vendor subscription line gets the cost divided by the subscription quantity as its price
        FindVendorSubscriptionLine(VendorSubscriptionLine);
        Assert.AreEqual(24, VendorSubscriptionLine.Price, 'The price of the vendor subscription line must be based on the subscription quantity.');

        // [THEN] The quantity of the subscription is not changed by the imported quantity
        SubscriptionHeader.Get(SubscriptionHeader."No.");
        Assert.AreEqual(5, SubscriptionHeader.Quantity, 'The quantity of the subscription must not change for unit cost surcharge pricing.');
    end;

    [Test]
    procedure SubscriptionLinePricesAreDividedBySubscriptionQuantityForUnitCostSurchargeWithCostAndWithoutUsageQuantity()
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
        VendorSubscriptionLine: Record "Subscription Line";
        ChargeStartDate: Date;
    begin
        // [SCENARIO] For unit cost surcharge pricing, imported cost amounts without usage quantity are divided by the quantity of the subscription
        // [GIVEN] A subscription with a quantity of 5, and subscription lines with a unit cost surcharge of 20 %, a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with two lines for one month, each with a quantity of 0 and a cost amount of 25
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);
        SubscriptionHeader.Get(SubscriptionHeader."No.");
        SubscriptionHeader.Quantity := 5;
        SubscriptionHeader.Modify(false);
        ImportUsageDataForChargePeriod(ChargeStartDate, CalcDate('<CM>', ChargeStartDate), 0, 12, 0, "Usage Based Pricing"::"Unit Cost Surcharge", '<1M>', '<1Y>', 7.5, 7.5, 2);
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.ModifyAll("Cost Amount", 25, false);
        SubscriptionLine.Reset();
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        SubscriptionLine.ModifyAll("Pricing Unit Cost Surcharge %", 20, false);

        // [WHEN] The usage data is processed
        CreateAndProcessUsageDataBilling();

        // [THEN] The vendor subscription line gets the cost amount of 50 divided by the subscription quantity of 5 as its price
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        FindVendorSubscriptionLine(VendorSubscriptionLine);
        Assert.AreEqual(10, VendorSubscriptionLine.Price, 'The price of the vendor subscription line must be based on the subscription quantity.');

        // [THEN] The customer subscription line keeps its price and unit cost, because the surcharged amount of usage data without quantity is 0
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(7.5, SubscriptionLine.Price, 'The price of the customer subscription line must not change.');
        Assert.AreEqual(7.5, SubscriptionLine."Unit Cost", 'The unit cost of the customer subscription line must not change.');
    end;

    [Test]
    procedure SubscriptionLinePricesAreDividedBySubscriptionQuantityForUnitCostSurchargeWithReversedQuantityInSeveralPeriods()
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
        VendorSubscriptionLine: Record "Subscription Line";
        ChargeStartDate: Date;
    begin
        // [SCENARIO] For unit cost surcharge pricing with imported quantities that add up to 0 over charge periods with different start dates, the subscription quantity is converted to billing base periods with the average billing base periods of the usage data, weighted by the absolute quantity
        // [GIVEN] A subscription with a quantity of 5, and subscription lines with a unit cost surcharge of 20 %, a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with the same charge end date: a quantity of 2 and a cost amount of 40 for two months, a quantity of 3 and a cost amount of 30 for the second month, and a quantity of -5 and a cost amount of -10 for the second month
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);
        SubscriptionHeader.Get(SubscriptionHeader."No.");
        SubscriptionHeader.Quantity := 5;
        SubscriptionHeader.Modify(false);
        ImportUsageDataForChargePeriod(ChargeStartDate, CalcDate('<1M+CM>', ChargeStartDate), 2, 20, 0, "Usage Based Pricing"::"Unit Cost Surcharge", '<1M>', '<1Y>', 7.5, 7.5, 3);
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindSet();
        UsageDataGenericImport.Next();
        UsageDataGenericImport."Billing Period Start Date" := CalcDate('<1M>', ChargeStartDate);
        UsageDataGenericImport.Quantity := 3;
        UsageDataGenericImport.Cost := 10;
        UsageDataGenericImport."Cost Amount" := 30;
        UsageDataGenericImport.Modify(false);
        UsageDataGenericImport.Next();
        UsageDataGenericImport."Billing Period Start Date" := CalcDate('<1M>', ChargeStartDate);
        UsageDataGenericImport.Quantity := -5;
        UsageDataGenericImport.Cost := 2;
        UsageDataGenericImport."Cost Amount" := -10;
        UsageDataGenericImport.Modify(false);
        SubscriptionLine.Reset();
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        SubscriptionLine.ModifyAll("Pricing Unit Cost Surcharge %", 20, false);

        // [WHEN] The usage data is processed
        CreateAndProcessUsageDataBilling();

        // [THEN] The cost of 60 is divided by the subscription quantity of 5 times the average of 1.2 billing base periods: (2 * 2 + 3 * 1 + 5 * 1) / (2 + 3 + 5)
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(10, SubscriptionLine."Unit Cost", 'The unit cost must be based on the subscription quantity in billing base periods.');
        FindVendorSubscriptionLine(VendorSubscriptionLine);
        Assert.AreEqual(10, VendorSubscriptionLine.Price, 'The price of the vendor subscription line must be based on the subscription quantity in billing base periods.');
    end;

    [Test]
    procedure SubscriptionLinePricesAreDividedBySubscriptionQuantityForUnitCostSurchargeWithReversedUsageQuantity()
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
        VendorSubscriptionLine: Record "Subscription Line";
        ChargeStartDate: Date;
    begin
        // [SCENARIO] For unit cost surcharge pricing, the imported cost and the surcharged amount are divided by the quantity of the subscription, also if the imported quantities of a charge period add up to 0
        // [GIVEN] A subscription with a quantity of 5, and subscription lines with a unit cost surcharge of 20 %, a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data for one month with a quantity of 5 and a cost amount of 80, and a quantity of -5 and a cost amount of -30
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);
        SubscriptionHeader.Get(SubscriptionHeader."No.");
        SubscriptionHeader.Quantity := 5;
        SubscriptionHeader.Modify(false);
        ImportUsageDataForChargePeriod(ChargeStartDate, CalcDate('<CM>', ChargeStartDate), 5, 16, 0, "Usage Based Pricing"::"Unit Cost Surcharge", '<1M>', '<1Y>', 7.5, 7.5, 2);
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindLast();
        UsageDataGenericImport.Quantity := -5;
        UsageDataGenericImport.Cost := 6;
        UsageDataGenericImport."Cost Amount" := -30;
        UsageDataGenericImport.Modify(false);
        SubscriptionLine.Reset();
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        SubscriptionLine.ModifyAll("Pricing Unit Cost Surcharge %", 20, false);

        // [WHEN] The usage data is processed
        CreateAndProcessUsageDataBilling();

        // [THEN] The customer subscription line gets the cost of 50 and the surcharged amount of the usage data of 132 divided by the subscription quantity of 5
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(26.4, SubscriptionLine.Price, 'The surcharged price must be based on the subscription quantity.');
        Assert.AreEqual(10, SubscriptionLine."Unit Cost", 'The unit cost must be based on the subscription quantity.');

        // [THEN] The vendor subscription line gets the cost divided by the subscription quantity as its price
        FindVendorSubscriptionLine(VendorSubscriptionLine);
        Assert.AreEqual(10, VendorSubscriptionLine.Price, 'The price of the vendor subscription line must be based on the subscription quantity.');
    end;

    [Test]
    procedure SubscriptionLinePricesAreKeptForUnitCostSurchargeWhenTheyOnlyDifferByRounding()
    var
        VendorSubscriptionLine: Record "Subscription Line";
        ChargeStartDate: Date;
    begin
        // [SCENARIO] For unit cost surcharge pricing, the subscription lines are not changed when the cost per subscription quantity only differs from them by rounding
        // [GIVEN] A subscription with a quantity of 1, and subscription lines without surcharge, with a price and unit cost of 15.006 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with a quantity of 2 and a unit cost of 7.505 for one month, so the rounded cost of 15.01 differs from the lines by less than half the rounding precision
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);
        SubscriptionHeader.Get(SubscriptionHeader."No.");
        SubscriptionHeader.Quantity := 1;
        SubscriptionHeader.Modify(false);
        ImportUsageDataForChargePeriod(ChargeStartDate, CalcDate('<CM>', ChargeStartDate), 2, 7.505, 0, "Usage Based Pricing"::"Unit Cost Surcharge", '<1M>', '<1Y>', 15.006, 15.006, 1);
        SubscriptionLine.Reset();
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        SubscriptionLine.ModifyAll("Pricing Unit Cost Surcharge %", 0, false);

        // [WHEN] The usage data is processed
        CreateAndProcessUsageDataBilling();

        // [THEN] The usage data was processed, and the subscription lines keep their price and unit cost
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(15.006, SubscriptionLine.Price, 'The price of the customer subscription line must not change because of rounding.');
        Assert.AreEqual(15.006, SubscriptionLine."Unit Cost", 'The unit cost of the customer subscription line must not change because of rounding.');
        FindVendorSubscriptionLine(VendorSubscriptionLine);
        Assert.AreEqual(15.006, VendorSubscriptionLine.Price, 'The price of the vendor subscription line must not change because of rounding.');
    end;

    [Test]
    procedure SubscriptionLinePricesAreKeptForUnitCostSurchargeWithoutUsageQuantity()
    var
        VendorSubscriptionLine: Record "Subscription Line";
        ChargeStartDate: Date;
    begin
        // [SCENARIO] For unit cost surcharge pricing, usage data without quantity is processed without changing the subscription lines
        // [GIVEN] A subscription with a quantity of 5, and subscription lines with a unit cost surcharge of 20 %, a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with a quantity of 0 and a unit cost of 12 for one month
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);
        SubscriptionHeader.Get(SubscriptionHeader."No.");
        SubscriptionHeader.Quantity := 5;
        SubscriptionHeader.Modify(false);
        ImportUsageDataForChargePeriod(ChargeStartDate, CalcDate('<CM>', ChargeStartDate), 0, 12, 0, "Usage Based Pricing"::"Unit Cost Surcharge", '<1M>', '<1Y>', 7.5, 7.5, 1);
        SubscriptionLine.Reset();
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        SubscriptionLine.ModifyAll("Pricing Unit Cost Surcharge %", 20, false);

        // [WHEN] The usage data is processed
        CreateAndProcessUsageDataBilling();

        // [THEN] The usage data was processed, and the subscription lines keep their price and unit cost
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(7.5, SubscriptionLine.Price, 'The price of the customer subscription line must not change.');
        Assert.AreEqual(7.5, SubscriptionLine."Unit Cost", 'The unit cost of the customer subscription line must not change.');
        FindVendorSubscriptionLine(VendorSubscriptionLine);
        Assert.AreEqual(7.5, VendorSubscriptionLine.Price, 'The price of the vendor subscription line must not change.');
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler,StrMenuHandlerClearBillingProposal')]
    procedure TestBillingLineInUsageDataNoWhenBillingProposalIsCreated()
    var
        UsageDataBilling: Record "Usage Data Billing";
        BillingProposal: Codeunit "Billing Proposal";
    begin
        //[SCENARIO] Create recurring billing for simple customer contract; Check if Usage Data Billing Line No. has billing line no

        Initialize();
        //[GIVEN]: Setup Usage Data Import and process it
        CreateUsageDataBilling("Usage Based Pricing"::"Usage Quantity", LibraryRandom.RandDec(10, 2));
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");

        //[WHEN]: Create recurring billing proposal for customer contract
        CreateBillingProposalForSimpleCustomerContract();

        //[THEN]: Check if Usage Data Billing Line No. has billing line no
        BillingLine.Reset();
        BillingLine.SetRange(Partner, BillingLine.Partner::Customer);
        BillingLine.FindFirst();
        UsageDataBilling.Reset();
        UsageDataBilling.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataBilling.SetRange(Partner, UsageDataBilling.Partner::Customer);
        UsageDataBilling.FindSet();
        repeat
            UsageDataBilling.TestField("Billing Line Entry No.", BillingLine."Entry No.");
        until UsageDataBilling.Next() = 0;

        LibraryVariableStorage.Enqueue(2); //StrMenuHandlerClearBillingProposal
        BillingProposal.DeleteBillingProposal(BillingTemplate.Code);
        UsageDataBilling.Get(UsageDataBilling."Entry No.");
        UsageDataBilling.TestField("Billing Line Entry No.", 0);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    procedure TestCreateContractInvoiceForMultipleCustomerContracts()
    begin
        // [SCENARIO] Contract invoices can be created for multiple customer contracts from a single usage data import
        // [GIVEN] Usage data billing for multiple customer contracts
        Initialize();
        for i := 1 to 2 do // create usage data for 3 different contracts
            CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));

        // [WHEN] Processing usage data and creating customer contract invoices
        UsageDataImport.Reset();
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.Reset();

        // [THEN] Customer contract invoices are created successfully
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateVendorBillingDocumentPageHandler,MessageHandler')]
    procedure TestCreateContractInvoiceForMultipleVendorContracts()
    begin
        // [SCENARIO] Contract invoices can be created for multiple vendor contracts from a single usage data import
        // [GIVEN] Usage data billing for multiple vendor contracts
        Initialize();
        for i := 1 to 2 do // create usage data for 3 different contracts
            CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));

        // [WHEN] Processing usage data and creating vendor contract invoices
        UsageDataImport.Reset();
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.Reset();

        // [THEN] Vendor contract invoices are created successfully
        UsageDataImport.CollectVendorContractsAndCreateInvoices(UsageDataImport);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    procedure TestCreateContractInvoiceFromUsageDataImport()
    begin
        // [SCENARIO] Contract invoice can be created from usage data import for each usage-based pricing type
        // [GIVEN] Usage data billing for a given pricing type
        // [WHEN] Processing usage data billing and creating customer contract invoices
        // [THEN] Sales documents are created successfully
        CreateContractInvoiceFromUsageDataImportForPricingType("Usage Based Pricing"::"Usage Quantity");
        CreateContractInvoiceFromUsageDataImportForPricingType("Usage Based Pricing"::"Fixed Quantity");
        CreateContractInvoiceFromUsageDataImportForPricingType("Usage Based Pricing"::"Unit Cost Surcharge");
    end;

    [Test]
    [HandlerFunctions('MessageHandler,ExchangeRateSelectionModalPageHandler')]
    procedure TestCreateContractInvoiceWithUsageBasedServiceCommitmentsWithUsageData()
    begin
        Initialize();
        ContractTestLibrary.InitContractsApp();

        // [GIVEN] Usage data billing for a contract
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2)); // MessageHandler, ExchangeRateSelectionModalPageHandler
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");

        // [WHEN] Creating a billing proposal
        ContractTestLibrary.CreateBillingProposal(BillingTemplate, Enum::"Service Partner"::Customer);

        // [THEN] A Billing Line should be created for Usage Based Subscription Lines with usage data
        BillingLine.Reset();
        Assert.AreEqual(false, BillingLine.IsEmpty, 'A new Billing Line should be created for Usage Based Service Commitments with usage data when creating an invoice from the contract');
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure TestCreateInvoicesForMoreThanOneContractPerImportViaRecurringBilling()
    var
        CustomerContract2: Record "Customer Subscription Contract";
        ServiceObject2: Record "Subscription Header";
        UsageDataBilling: Record "Usage Data Billing";
        QuantityOfServiceCommitments: Integer;
    begin
        // [SCENARIO] Billing lines are created for usage-based subscription lines across multiple contracts when invoicing via Recurring Billing
        Initialize();
        ContractTestLibrary.InitContractsApp();

        // [GIVEN] Two customer contracts each with a service object assigned
        ContractTestLibrary.CreateCustomer(Customer);
        ContractTestLibrary.CreateCustomerContract(CustomerContract, Customer."No.");
        ContractTestLibrary.CreateCustomerContract(CustomerContract2, Customer."No.");
        UsageBasedBTestLibrary.CreateUsageDataImport(UsageDataImport, '');
        ContractTestLibrary.AssignServiceObjectForItemToCustomerContract(CustomerContract, SubscriptionHeader, false); // ExchangeRateSelectionModalPageHandler,MessageHandler
        ContractTestLibrary.AssignServiceObjectForItemToCustomerContract(CustomerContract2, ServiceObject2, false); // ExchangeRateSelectionModalPageHandler,MessageHandler

        // [GIVEN] Subscription lines are marked as usage-based with usage data billing records
        SubscriptionLine.SetFilter("Subscription Header No.", '%1|%2', SubscriptionHeader."No.", ServiceObject2."No.");
        SubscriptionLine.ModifyAll("Usage Based Billing", true, "Usage Based Pricing", Enum::"Usage Based Pricing"::"Fixed Quantity");
        QuantityOfServiceCommitments := SubscriptionLine.Count();
        SubscriptionLine.FindSet();
        repeat
            CreateUsageDataBillingDummyDataFromSubscriptionLine(UsageDataBilling, UsageDataImport."Entry No.", SubscriptionLine);
        until SubscriptionLine.Next() = 0;

        // [WHEN] Creating a billing proposal via Recurring Billing
        ContractTestLibrary.CreateRecurringBillingTemplate(BillingTemplate, '<CM>', '', '', Enum::"Service Partner"::Customer);
        ContractTestLibrary.CreateBillingProposal(BillingTemplate, Enum::"Service Partner"::Customer);

        // [THEN] A billing line is created for each usage-based subscription line
        BillingLine.Reset();
        Assert.AreEqual(QuantityOfServiceCommitments, BillingLine.Count(), 'A new Billing Line should be created for each Usage Based Service Commitment and Contract with usage data when creating an invoice via "Usage Data Imports"');
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler,CreateCustomerBillingDocumentPageHandler')]
    procedure TestCreateInvoicesForMoreThanOneContractPerImportViaUsageDataImports()
    var
        CustomerContract2: Record "Customer Subscription Contract";
        ServiceObject2: Record "Subscription Header";
        UsageDataBilling: Record "Usage Data Billing";
        QuantityOfServiceCommitments: Integer;
    begin
        // [SCENARIO] Billing lines are created for usage-based subscription lines across multiple contracts when invoicing via Usage Data Imports
        Initialize();
        ContractTestLibrary.InitContractsApp();

        // [GIVEN] Two customer contracts each with a service object assigned
        ContractTestLibrary.CreateCustomer(Customer);
        ContractTestLibrary.CreateCustomerContract(CustomerContract, Customer."No.");
        ContractTestLibrary.CreateCustomerContract(CustomerContract2, Customer."No.");
        UsageBasedBTestLibrary.CreateUsageDataImport(UsageDataImport, '');
        ContractTestLibrary.AssignServiceObjectForItemToCustomerContract(CustomerContract, SubscriptionHeader, false); // ExchangeRateSelectionModalPageHandler,MessageHandler
        ContractTestLibrary.AssignServiceObjectForItemToCustomerContract(CustomerContract2, ServiceObject2, false); // ExchangeRateSelectionModalPageHandler,MessageHandler

        // [GIVEN] Subscription lines are marked as usage-based with usage data billing records
        SubscriptionLine.SetFilter("Subscription Header No.", '%1|%2', SubscriptionHeader."No.", ServiceObject2."No.");
        SubscriptionLine.ModifyAll("Usage Based Billing", true, "Usage Based Pricing", Enum::"Usage Based Pricing"::"Fixed Quantity");
        QuantityOfServiceCommitments := SubscriptionLine.Count();
        SubscriptionLine.FindSet();
        repeat
            CreateUsageDataBillingDummyDataFromSubscriptionLine(UsageDataBilling, UsageDataImport."Entry No.", SubscriptionLine);
        until SubscriptionLine.Next() = 0;

        // [WHEN] Creating contract invoices via Usage Data Imports
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport); // CreateCustomerBillingDocumentPageHandler

        // [THEN] A billing line is created for each usage-based subscription line
        BillingLine.Reset();
        Assert.AreEqual(QuantityOfServiceCommitments, BillingLine.Count(), 'A new Billing Line should be created for each Usage Based Service Commitment and Contract with usage data when creating an invoice via "Usage Data Imports"');
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure UsageDataBillingRecordsMustMatchGenericImportAfterCreation()
    var
        UsageDataBilling: Record "Usage Data Billing";
        UsageDataGenericImport: Record "Usage Data Generic Import";
        ExpectedSubscriptionLine: Record "Subscription Line";
    begin
        // [SCENARIO] After creating usage data billing, the resulting billing records must reflect
        // exactly the values from the generic import (amounts, dates, currency) and be linked
        // to the correct subscription line and customer contract.
        // [GIVEN] Usage data has been processed for fixed quantity pricing
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));

        // [WHEN] Usage data billing creation step completes
        UsageDataImport.FindLast();

        // [THEN] Import processing status is Ok
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);

        // [THEN] The customer billing record, its source generic import line, and the linked
        // subscription line are fetched and verified to be consistent with each other
        FindCustomerUsageDataBilling(UsageDataBilling, UsageDataImport."Entry No.");
        FindCustomerSubscriptionLine(ExpectedSubscriptionLine, SubscriptionHeader."No.");
        FindUsageDataGenericImport(UsageDataGenericImport, UsageDataImport."Entry No.");
        AssertUsageDataBillingMatchesImport(UsageDataGenericImport, UsageDataBilling, ExpectedSubscriptionLine);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    procedure TestCreateUsageDataBillingDocumentsWhenBillingRequiredInBillingProposal()
    begin
        // [SCENARIO] Usage data billing documents can be created even when billing proposal requires update
        // [GIVEN] Usage data billing with a billing proposal and modified subscription line discount
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        PostDocument := false;
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");

        CreateBillingProposalForSimpleCustomerContract();
        SubscriptionLine.Get(BillingLine."Subscription Line Entry No.");
        SubscriptionLine.Validate("Discount %", LibraryRandom.RandDec(50, 2));
        SubscriptionLine.Modify(true);

        // [WHEN] Collecting customer contracts and creating invoices
        // [THEN] No error occurs despite billing proposal requiring update
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);
    end;

    [Test]
    procedure TestCreateUsageDataGenericImport()
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
    begin
        // [SCENARIO] Usage data generic import records are created from an imported file
        // [GIVEN] Setup data and data exchange definition for processing an imported file
        Initialize();
        SetupUsageDataForProcessingToGenericImport();
        SetupDataExchangeDefinition();
        UsageBasedBTestLibrary.ConnectDataExchDefinitionToUsageDataGenericSettings(DataExchDef.Code, GenericImportSettings);

        // [WHEN] Creating imported lines
        ProcessUsageDataImport(Enum::"Processing Step"::"Create Imported Lines");

        // [THEN] Usage data generic import record is created with None processing status
        Commit();
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindFirst();
        UsageDataGenericImport.TestField("Processing Status", Enum::"Processing Status"::None);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateVendorBillingDocumentPageHandler,MessageHandler')]
    procedure TestCreateVendorContractInvoiceFromUsageDataImport()
    begin
        // [SCENARIO] Vendor contract invoice can be created from usage data import
        // [GIVEN] Usage data billing for usage quantity pricing
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Usage Quantity", LibraryRandom.RandDec(10, 2));
        PostDocument := false;

        // [WHEN] Processing usage data billing and creating vendor contract invoices
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataImport.CollectVendorContractsAndCreateInvoices(UsageDataImport);

        // [THEN] Purchase documents are created
        CheckIfPurchaseDocumentsHaveBeenCreated();
    end;

    [Test]
    [HandlerFunctions('MessageHandler,CreateCustomerBillingDocumentPageHandler')]
    procedure TestDailySubscriptionWithDailyUsageData()
    begin
        // [SCENARIO] Daily subscription line with daily usage data creates correct billing
        TestSubscriptionWithUsageData('1D', WorkDate(), CalcDate('<CM>', WorkDate()), 2, false);
    end;

    [Test]
    [HandlerFunctions('MessageHandler,CreateCustomerBillingDocumentPageHandler')]
    procedure TestDailySubscriptionWithMonthlyUsageData()
    begin
        // [SCENARIO] Daily subscription line with monthly usage data creates correct billing
        TestSubscriptionWithUsageData('1D', CalcDate('<CM>', WorkDate()), CalcDate('<CM>', WorkDate()), 2, false);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure TestDeleteUsageDataBilling()
    var
        UsageDataBilling: Record "Usage Data Billing";
        UsageDataGenericImport: Record "Usage Data Generic Import";
    begin
        // [SCENARIO] Deleting usage data billing lines removes all related records and resets processing status
        // [GIVEN] Usage data billing records for fixed quantity pricing
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));

        // [WHEN] Deleting usage data billing lines
        UsageDataImport.DeleteUsageDataBillingLines();
        Commit(); // retain data after asserterror

        // [THEN] All usage data billing and generic import records are removed, processing status is reset
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.");
        Assert.RecordIsEmpty(UsageDataBilling);
        Clear(UsageDataGenericImport);
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        Assert.RecordIsEmpty(UsageDataGenericImport);

        UsageDataImport.TestField("Processing Status", "Processing Status"::None);
        UsageDataImport.TestField("Processing Step", "Processing Step"::None);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure TestIfLastUsedNoRemainsInSalesOrderNos()
    var
        NoSeriesLine: Record "No. Series Line";
        LastUsedNo: Code[20];
    begin
        // [SCENARIO] Processing usage data billing does not consume sales order numbers
        // [GIVEN] The last used number from the sales order number series
        Initialize();
        SalesSetup.Get();
        NoSeriesLine.SetRange("Series Code", SalesSetup."Order Nos.");
        NoSeriesLine.FindLast();
        LastUsedNo := NoSeriesLine."Last No. Used";

        // [WHEN] Processing usage data billing
        CreateUsageDataBilling("Usage Based Pricing"::"Usage Quantity", LibraryRandom.RandDec(10, 2));
        UsageDataSupplier."Unit Price from Import" := false;
        UsageDataSupplier.Modify(false);
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");

        // [THEN] Sales order number series remains unchanged
        NoSeriesLine.SetRange("Series Code", SalesSetup."Order Nos.");
        NoSeriesLine.FindLast();
        Assert.AreEqual(LastUsedNo, NoSeriesLine."Last No. Used", 'No Series changed after GetSalesPrice()');
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure TestIfRelatedDataIsDeletedOnDeleteUsageDataImport()
    var
        UsageDataBilling: Record "Usage Data Billing";
        UsageDataGenericImport: Record "Usage Data Generic Import";
    begin
        // [SCENARIO] Deleting a usage data import removes all related blobs, generic imports, and billing records
        // [GIVEN] Multiple usage data imports with billing records
        Initialize();
        j := LibraryRandom.RandIntInRange(2, 10);
        for i := 1 to j do
            CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));

        // [WHEN] Deleting each usage data import
        // [THEN] All related data (blobs, generic imports, billing) is removed
        UsageDataImport.Reset();
        UsageDataImport.FindSet();
        repeat
            UsageDataImport.Delete(true);
            // Commit before asserterror to keep data
            Commit();

            UsageDataBlob.Reset();
            UsageDataBlob.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
            Assert.RecordIsEmpty(UsageDataBlob);

            UsageDataGenericImport.Reset();
            UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
            Assert.RecordIsEmpty(UsageDataGenericImport);

            FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.");
            Assert.RecordIsEmpty(UsageDataBilling);
        until UsageDataImport.Next() = 0;
    end;

    [Test]
    procedure TestImportFileToUsageDataBlob()
    begin
        // [SCENARIO] Usage data file can be imported to a usage data blob
        // [GIVEN] Usage data setup for generic import processing
        Initialize();
        SetupUsageDataForProcessingToGenericImport();

        // [THEN] Usage data blob is created with correct import status and data
        UsageDataBlob.TestField("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataBlob.TestField("Import Status", Enum::"Processing Status"::Ok);
        UsageDataBlob.TestField(Data);
        UsageDataBlob.TestField("Data Hash Value");
    end;

    [Test]
    [HandlerFunctions('MessageHandler,CreateCustomerBillingDocumentPageHandler')]
    procedure TestMonthlySubscriptionWithDailyUsageData()
    begin
        // [SCENARIO] Monthly subscription line with daily usage data creates correct billing
        TestSubscriptionWithUsageData('1M', WorkDate(), CalcDate('<CM>', WorkDate()), 2, false);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    procedure TestOnlyProcessDataWithinBillingPeriod()
    var
        BillingDate1: Date;
        BillingDate2: Date;
        TestBillingDate: Date;
    begin
        // [SCENARIO] Only usage data within the billing period is processed; gaps between periods are skipped
        // [GIVEN] Two usage data imports for non-consecutive billing periods
        Initialize();
        BillingDate1 := WorkDate();
        TestBillingDate := CalcDate('<1M>', WorkDate());
        BillingDate2 := CalcDate('<2M>', WorkDate());
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", BillingDate1, CalcDate('<CM>', BillingDate1), BillingDate1, CalcDate('<CM>', BillingDate1), LibraryRandom.RandDec(10, 2));
        PostDocument := true;
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);

        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", BillingDate2, CalcDate('<CM>', BillingDate2), BillingDate2, CalcDate('<CM>', BillingDate2), LibraryRandom.RandDec(10, 2));
        PostDocument := false;
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);

        // [THEN] The month between the two billing periods is not billed
        // Expect that month between BillingDate1 and BillingDate2 is skipped
        BillingLine.Reset();
        BillingLine.SetRange(Partner, "Service Partner"::Customer);
        BillingLine.SetRange("Subscription Line Start Date", CalcDate('<CM>', TestBillingDate));
        Assert.RecordIsEmpty(BillingLine);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure TestPriceCalculationInUsageBasedBasedOnDay()
    var
        UsageDataBilling: Record "Usage Data Billing";
        UsageDataGenericImport: Record "Usage Data Generic Import";
        ProcessUsageDataBilling: Codeunit "Process Usage Data Billing";
        RoundingPrecision: Decimal;
    begin
        // [SCENARIO] Price calculation in usage-based billing with daily billing period uses subscription line price
        // [GIVEN] Service object with daily usage-based subscription lines and a single day of usage data
        Initialize();
        SetupUsageDataForProcessingToGenericImport(WorkDate(), WorkDate(), WorkDate(), WorkDate(), 1, false);
        SetupDataExchangeDefinition();
        ContractTestLibrary.CreateCustomer(Customer);
        CreateSubscriptionItemWithPrices(1, 1);
        SetupItemWithMultipleServiceCommitmentPackages();
        ContractTestLibrary.CreateServiceObjectForItem(SubscriptionHeader, Item."No.");
        SubscriptionHeader.InsertServiceCommitmentsFromStandardServCommPackages(WorkDate());
        SubscriptionHeader."End-User Customer No." := Customer."No.";
        SubscriptionHeader.Modify(false);
        CreateCustomerContractAndAssignServiceCommitments();
        CreateVendorContractAndAssignServiceCommitments();
        UsageBasedBTestLibrary.ConnectDataExchDefinitionToUsageDataGenericSettings(DataExchDef.Code, GenericImportSettings);

        ProcessUsageDataImport(Enum::"Processing Step"::"Create Imported Lines");
        ProcessUsageDataImport(Enum::"Processing Step"::"Process Imported Lines");

        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindFirst();
        PrepareServiceCommitmentAndUsageDataGenericImportForUsageBilling(UsageDataGenericImport, "Usage Based Pricing"::"Usage Quantity", '1D', '1D');
        Codeunit.Run(Codeunit::"Import And Process Usage Data", UsageDataImport);
        UsageDataImport.SetRecFilter();
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Create Usage Data Billing");
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");

        // [THEN] Unit price in usage data billing matches the subscription line price
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.");
        UsageDataBilling.FindFirst();
        ProcessUsageDataBilling.SetRoundingPrecision(RoundingPrecision, UsageDataBilling."Unit Price", Currency);
        Assert.AreEqual(Round(SubscriptionLine.Price, RoundingPrecision), UsageDataBilling."Unit Price", 'Amount was not calculated properly in Usage data.');
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure TestProcessImportedLinesWithZeroQuantity()
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
    begin
        // [SCENARIO] Usage data with quantity 0 can be processed without error during "Process Imported Lines"
        Initialize();

        // [GIVEN] Usage data generic import with Quantity = 0
        SetupUsageDataForProcessingToGenericImport(WorkDate(), CalcDate('<CM>', WorkDate()), WorkDate(), CalcDate('<CM>', WorkDate()), 0);
        SetupDataExchangeDefinition();
        SetupServiceObjectAndContracts(WorkDate());
        UsageBasedBTestLibrary.ConnectDataExchDefinitionToUsageDataGenericSettings(DataExchDef.Code, GenericImportSettings);

        // [WHEN] Create and Process Imported Lines
        ProcessUsageDataImport(Enum::"Processing Step"::"Create Imported Lines");
        ProcessUsageDataImport(Enum::"Processing Step"::"Process Imported Lines");

        // [THEN] No error occurs - processing status should not be error due to zero quantity
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindFirst();
        PrepareServiceCommitmentAndUsageDataGenericImportForUsageBilling(UsageDataGenericImport, "Usage Based Pricing"::"Usage Quantity");
        Codeunit.Run(Codeunit::"Import And Process Usage Data", UsageDataImport);

        // [THEN] Verify the processing was successful
        UsageDataGenericImport.FindFirst();
        Assert.AreEqual(Enum::"Processing Status"::Ok, UsageDataGenericImport."Processing Status", 'Processing of usage data with quantity 0 should succeed.');
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure TestProcessUsageDataBilling()
    begin
        // [SCENARIO] Usage data billing can be processed to update subscription and subscription lines
        // [GIVEN] Usage data billing for fixed quantity pricing
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));

        // [WHEN] Processing usage data billing
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        // [THEN] Subscription and subscription lines are updated
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure TestProcessUsageDataBillingWithDiscount100()
    begin
        // [SCENARIO] Setup simple Customer Subscription Contract with Subscription Line marked as Usage based billing
        // Add 100% discount in Subscription Line
        // Processing of Usage data should proceed without an error

        // [GIVEN]: Setup Usage based Subscription Line and assign it to customer; Add Discount of 100% to the Subscription Lines
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));

        SubscriptionLine.Reset();
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        SubscriptionLine.FindSet();
        repeat
            SubscriptionLine.Validate("Discount %", 100);
            SubscriptionLine.Modify(true);
        until SubscriptionLine.Next() = 0;

        // [WHEN] Expect no error to happen on processing usage data billing
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");

        // [THEN] Test if Processing Status Ok is set in Usage Data Import
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
    end;

    [Test]
    procedure TestProcessUsageDataBillingWithFixedQuantityAndPartialPeriods()
    var
        UsageDataBilling: Record "Usage Data Billing";
        ProcessUsageDataBilling: Codeunit "Process Usage Data Billing";
        CalculatedAmount: Decimal;
        ExpectedResult: Decimal;
        RoundingPrecision: Decimal;
    begin
        // [SCENARIO] Fixed quantity pricing with partial billing periods calculates prorated amounts correctly
        // [GIVEN] A subscription line with monthly billing starting at the beginning of the month
        Initialize();
        CreateSubscriptionItemWithPrices(LibraryRandom.RandDec(100, 2), LibraryRandom.RandDec(100, 2));

        SetupServiceDataForProcessing(Enum::"Usage Based Pricing"::"Fixed Quantity", "Calculation Base Type"::"Item Price", Enum::"Invoicing Via"::Contract,
                                       '1M', '1M', '1M', "Service Partner"::Customer, 100, Item."No.");

        SubscriptionLine.Reset();
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        SubscriptionLine.SetRange(Partner, "Service Partner"::Customer);
        SubscriptionLine.FindFirst();

        SubscriptionLine.Validate("Subscription Line Start Date", CalcDate('<-CM>', WorkDate()));
        SubscriptionLine.Modify(false);
        ExpectedResult := SubscriptionLine.UnitPriceForPeriod(CalcDate('<-CM>', WorkDate()), WorkDate()) * SubscriptionHeader.Quantity;

        // [WHEN] Processing usage data with fixed quantity for a partial period
        ProcessUsageDataWithSimpleGenericImport(CalcDate('<-CM>', WorkDate()), WorkDate(), CalcDate('<-CM>', WorkDate()), WorkDate(), SubscriptionHeader.Quantity, "Usage Based Pricing"::"Fixed Quantity");

        // [THEN] The calculated amount matches the expected prorated amount
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer);
        UsageDataBilling.CalcSums(Amount);
        CalculatedAmount := UsageDataBilling.Amount;
        Assert.RecordIsNotEmpty(UsageDataBilling);

        ProcessUsageDataBilling.SetRoundingPrecision(RoundingPrecision, CalculatedAmount, Currency);
        Assert.AreEqual(Round(ExpectedResult, RoundingPrecision), CalculatedAmount, 'Amount was not calculated properly in Usage data.');
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure TestProcessUsageDataGenericImport()
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
    begin
        // [SCENARIO] Processing usage data generic import creates supplier references for subscription, customer, and product
        // [GIVEN] Usage data imported and service object with contracts
        Initialize();
        SetupUsageDataForProcessingToGenericImport();
        SetupDataExchangeDefinition();
        UsageBasedBTestLibrary.ConnectDataExchDefinitionToUsageDataGenericSettings(DataExchDef.Code, GenericImportSettings);
        ProcessUsageDataImport(Enum::"Processing Step"::"Create Imported Lines");
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindFirst();

        // [WHEN] Processing imported lines with service object and contracts set up
        SetupServiceObjectAndContracts(WorkDate());
        ProcessUsageDataImport(Enum::"Processing Step"::"Process Imported Lines");

        // [THEN] Supplier references for subscription, customer, subscription, and product are created
        CheckIfUsageDataSubscriptionIsCreated(UsageDataGenericImport);
        CheckIfUsageDataCustomerIsCreated(UsageDataGenericImport."Customer ID");
        CheckIfCustomerSupplierReferencesAreIsCreated(UsageDataGenericImport."Customer ID");
        CheckIfSubscriptionSupplierReferencesAreIsCreated(UsageDataGenericImport."Supp. Subscription ID");
        CheckIfProductSupplierReferencesAreIsCreated(UsageDataGenericImport."Product ID");
    end;

    [Test]
    procedure TestProratedAmountForDailyPrices()
    var
        BillingBasePeriod: DateFormula;
        ChargeEndDate: Date;
        ChargeStartDate: Date;
        BaseAmount: Decimal;
        ExpectedResult: Decimal;
        Result: Decimal;
    begin
        // [SCENARIO] Prorated amount for daily prices equals the base amount for a single day
        // [GIVEN] A subscription line with daily billing period and a one-day charge period
        Initialize();
        BaseAmount := 100;
        Evaluate(BillingBasePeriod, '1D');
        ChargeStartDate := CalcDate('<-CY>', WorkDate());
        ChargeEndDate := ChargeStartDate;
        MockServiceCommitment(SubscriptionLine, BillingBasePeriod, BillingBasePeriod, BaseAmount);

        // [WHEN] Calculating unit price for the period
        Result := SubscriptionLine.UnitPriceForPeriod(ChargeStartDate, ChargeEndDate);

        // [THEN] Result equals the base amount
        ExpectedResult := BaseAmount;
        Assert.AreEqual(Result, ExpectedResult, 'Amount was not calculated properly');
    end;

    [Test]
    procedure TestProratedAmountForMonthlyPrices()
    var
        BillingBasePeriod: DateFormula;
        ChargeEndDate: Date;
        ChargeStartDate: Date;
        BaseAmount: Decimal;
        ExpectedResult: Decimal;
        Result: Decimal;
    begin
        // [SCENARIO] Prorated amount for monthly prices scales correctly for full-year and partial-month periods
        // [GIVEN] A subscription line with monthly billing
        Initialize();
        BaseAmount := 100;
        Evaluate(BillingBasePeriod, '1M');

        // [WHEN] Calculating unit price for a full year
        ChargeStartDate := CalcDate('<-CY>', WorkDate());
        ChargeEndDate := CalcDate('<CY>', ChargeStartDate);
        MockServiceCommitment(SubscriptionLine, BillingBasePeriod, BillingBasePeriod, BaseAmount);
        Result := SubscriptionLine.UnitPriceForPeriod(ChargeStartDate, ChargeEndDate);

        // [THEN] Result equals 12 times the monthly base amount
        ExpectedResult := BaseAmount * 12;
        Assert.AreEqual(Result, ExpectedResult, 'Amount was not calculated properly');

        // [WHEN] Calculating unit price for a single month period
        ChargeStartDate := CalcDate('<15D>', ChargeStartDate);
        ChargeEndDate := CalcDate('<1M>', ChargeStartDate);
        MockServiceCommitment(SubscriptionLine, BillingBasePeriod, BillingBasePeriod, BaseAmount);
        Result := SubscriptionLine.UnitPriceForPeriod(ChargeStartDate, ChargeEndDate - 1);

        // [THEN] Result equals the monthly base amount
        Assert.AreEqual(Result, BaseAmount, 'Amount was not calculated properly');
    end;

    [Test]
    procedure TestProratedAmountForMonthlyPriceWithDailyUsageData()
    var
        BillingBasePeriod: DateFormula;
        ChargeEndDate: Date;
        ChargeStartDate: Date;
        BaseAmount: Decimal;
        ExpectedResult: Decimal;
        Result: Decimal;
        NoOfDaysInMonth1: Integer;
    begin
        // [SCENARIO] Prorated amount for monthly price with daily usage data is calculated by dividing the monthly price by days in month
        // [GIVEN] A subscription line with monthly billing and a single day charge period
        Initialize();
        BaseAmount := 100;
        Evaluate(BillingBasePeriod, '1M');
        ChargeStartDate := CalcDate('<-CY>', WorkDate());
        ChargeEndDate := ChargeStartDate;
        MockServiceCommitment(SubscriptionLine, BillingBasePeriod, BillingBasePeriod, BaseAmount);

        // [WHEN] Calculating unit price for a single day
        Result := SubscriptionLine.UnitPriceForPeriod(ChargeStartDate, ChargeEndDate);

        // [THEN] Result equals the monthly amount divided by the number of days in the month
        NoOfDaysInMonth1 := CalcDate('<CM>', ChargeEndDate) - ChargeStartDate + 1;
        ExpectedResult := BaseAmount * 1 / NoOfDaysInMonth1;

        Assert.AreEqual(Result, ExpectedResult, 'Amount was not calculated properly');
    end;

    [Test]
    procedure TestProratedAmountForYearlyPrices()
    var
        BillingBasePeriod: DateFormula;
        ChargeEndDate: Date;
        ChargeStartDate: Date;
        BaseAmount: Decimal;
        ExpectedResult: Decimal;
        Result: Decimal;
    begin
        // [SCENARIO] Prorated amount for yearly prices returns the full amount for a full year and prorates for partial periods
        // [GIVEN] A subscription line with yearly billing (12M and 1Y formats)
        Initialize();
        BaseAmount := 100;
        Evaluate(BillingBasePeriod, '12M');
        ChargeStartDate := CalcDate('<-CY>', WorkDate());
        ChargeEndDate := CalcDate('<CY>', ChargeStartDate);
        MockServiceCommitment(SubscriptionLine, BillingBasePeriod, BillingBasePeriod, BaseAmount);

        // [WHEN] Calculating unit price for a full year with 12M period
        Result := SubscriptionLine.UnitPriceForPeriod(ChargeStartDate, ChargeEndDate);

        // [THEN] Result equals the yearly base amount
        ExpectedResult := BaseAmount;
        Assert.AreEqual(ExpectedResult, Result, 'Amount was not calculated properly');

        // [WHEN] Calculating unit price for a full year with 1Y period
        Evaluate(BillingBasePeriod, '1Y');
        MockServiceCommitment(SubscriptionLine, BillingBasePeriod, BillingBasePeriod, BaseAmount);
        Result := SubscriptionLine.UnitPriceForPeriod(ChargeStartDate, ChargeEndDate);

        // [THEN] Result equals the yearly base amount
        Assert.AreEqual(ExpectedResult, Result, 'Amount was not calculated properly');

        // [WHEN] Calculating unit price for a single day with amount set to number of days in year
        BaseAmount := ChargeEndDate - ChargeStartDate + 1; // Set the Amount to number of days
        ChargeEndDate := ChargeStartDate;
        MockServiceCommitment(SubscriptionLine, BillingBasePeriod, BillingBasePeriod, BaseAmount);
        Result := SubscriptionLine.UnitPriceForPeriod(ChargeStartDate, ChargeEndDate);

        // [THEN] Result equals 1 (daily price)
        Assert.AreEqual(1, Result, 'Amount was not calculated properly');
    end;

    [Test]
    [HandlerFunctions('MessageHandler,ExchangeRateSelectionModalPageHandler')]
    procedure TestSkipUsageBasedServiceCommitmentsWithoutUsageData()
    begin
        Initialize();
        ContractTestLibrary.InitContractsApp();

        // [GIVEN] Setup simple Customer Subscription Contract with Subscription Line marked as Usage based billing
        // Try to create a billing proposal with Billing To Date (crucial)
        ContractTestLibrary.CreateMultipleServiceObjectsWithItemSetup(Customer, SubscriptionHeader, Item, 2);
        ContractTestLibrary.UpdateItemUnitCostAndPrice(Item, LibraryRandom.RandDec(1000, 2), LibraryRandom.RandDec(1000, 2), false);

        ContractTestLibrary.CreateServiceCommitmentTemplateSetup(SubPackageLineTemplate, '<12M>', Enum::"Invoicing Via"::Contract);
        ContractTestLibrary.CreateServiceCommPackageAndAssignItemToServiceCommitmentSetup(SubPackageLineTemplate.Code, SubscriptionPackage, SubscriptionPackageLine, Item, '<12M>');
        SubscriptionPackageLine."Usage Based Billing" := true;
        SubscriptionPackageLine.Modify(false);
        ContractTestLibrary.InsertServiceCommitmentFromServiceCommPackageSetup(SubscriptionPackage, SubscriptionHeader);
        ContractTestLibrary.CreateCustomerContractAndCreateContractLinesForItems(CustomerContract, SubscriptionHeader, Customer."No.");
        CustomerContract.SetRange("No.", CustomerContract."No.");
        CreateRecurringBillingTemplateSetupForCustomerContract('<2M-CM>', '<8M+CM>', CustomerContract.GetView());

        // [WHEN] Creating a billing proposal
        ContractTestLibrary.CreateBillingProposal(BillingTemplate, Enum::"Service Partner"::Customer);

        // [THEN] No Billing Line should be created for Usage Based Subscription Lines without usage data
        BillingLine.Reset();
        Assert.AreEqual(true, BillingLine.IsEmpty, 'No Billing Line should be created for Usage Based Service Commitments without usage data');
    end;

    [Test]
    [HandlerFunctions('MessageHandler,CreateCustomerBillingDocumentPageHandler')]
    procedure TestUsageDataBillingInvoiceQuantityWithZeroQuantityEntry()
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
        NonZeroQuantity: Decimal;
        CustomerId: Text[80];
        SubscriptionId: Text[80];
    begin
        // [SCENARIO] When usage data billing has entries with both non-zero and zero quantities (paused subscription),
        // the sales invoice line should use the last non-zero quantity
        Initialize();
        CreateSubscriptionItemWithPrices(LibraryRandom.RandDec(100, 2), LibraryRandom.RandDec(100, 2));

        // [GIVEN] Setup service data with Usage Quantity pricing
        SetupServiceDataForProcessing(Enum::"Usage Based Pricing"::"Usage Quantity", "Calculation Base Type"::"Item Price", Enum::"Invoicing Via"::Contract,
                                       '1M', '1M', '1Y', "Service Partner"::Customer, 100, Item."No.");

        // [GIVEN] Setup usage data for processing with non-zero quantity for first period
        NonZeroQuantity := LibraryRandom.RandIntInRange(1, 10);
        CustomerId := CopyStr(LibraryRandom.RandText(80), 1, 80);
        SubscriptionId := CopyStr(LibraryRandom.RandText(80), 1, 80);
        UsageBasedBTestLibrary.CreateUsageDataSupplier(UsageDataSupplier, Enum::"Usage Data Supplier Type"::Generic, true, Enum::"Vendor Invoice Per"::Import);
        UsageBasedBTestLibrary.CreateGenericImportSettings(GenericImportSettings, UsageDataSupplier."No.", true, true);
        UsageBasedBTestLibrary.CreateUsageDataImport(UsageDataImport, UsageDataSupplier."No.");
        RRef.GetTable(UsageDataGenericImport);
        UsageDataBlob.InsertFromUsageDataImport(UsageDataImport);
        UsageBasedBTestLibrary.CreateUsageDataCSVFileBasedOnRecordAndImportToUsageDataBlob(
             UsageDataBlob, RRef, CustomerId, SubscriptionId,
             SubscriptionHeader."No.", SubscriptionLine."Entry No.",
             WorkDate(), CalcDate('<CM>', WorkDate()), WorkDate(), CalcDate('<CM>', WorkDate()), NonZeroQuantity);

        // [GIVEN] Create a second CSV blob file with quantity 0 for a second period (paused period)
        UsageDataBlob.InsertFromUsageDataImport(UsageDataImport);
        UsageBasedBTestLibrary.CreateUsageDataCSVFileBasedOnRecordAndImportToUsageDataBlob(
             UsageDataBlob, RRef, CustomerId, SubscriptionId,
             SubscriptionHeader."No.", SubscriptionLine."Entry No.",
             CalcDate('<CM+1D>', WorkDate()), CalcDate('<CM+1M>', WorkDate()),
             CalcDate('<CM+1D>', WorkDate()), CalcDate('<CM+1M>', WorkDate()), 0);

        // [WHEN] Import and process CSV files into usage data generic import records
        SetupDataExchangeDefinition();
        UsageBasedBTestLibrary.ConnectDataExchDefinitionToUsageDataGenericSettings(DataExchDef.Code, GenericImportSettings);
        ProcessUsageDataImport(Enum::"Processing Step"::"Create Imported Lines");
        ProcessUsageDataImport(Enum::"Processing Step"::"Process Imported Lines");

        // [WHEN] Link imported usage data to service commitments via supplier references
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindFirst();
        repeat
            PrepareServiceCommitmentAndUsageDataGenericImportForUsageBilling(UsageDataGenericImport, "Usage Based Pricing"::"Usage Quantity");
        until UsageDataGenericImport.Next() = 0;
        Codeunit.Run(Codeunit::"Import And Process Usage Data", UsageDataImport);

        // [WHEN] Create usage data billing records and generate contract invoices
        UsageDataImport.SetRecFilter();
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Create Usage Data Billing");
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        PostDocument := false;
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);

        // [THEN] Sales line should have the non-zero quantity from the first usage data billing entry
        BillingLine.Reset();
        BillingLine.SetFilter("Document No.", '<>%1', '');
        BillingLine.FindFirst();
        SalesHeader.Get(Enum::"Sales Document Type"::Invoice, BillingLine."Document No.");
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, "Sales Line Type"::Item);
        SalesLine.FindFirst();
        Assert.AreEqual(NonZeroQuantity, SalesLine.Quantity, 'Sales Line quantity should use the last non-zero usage data billing quantity.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler,CreateCustomerBillingDocumentPageHandler')]
    procedure TestUsageDataImportWithMultipleUsageDataGenericImports()
    var
        UsageDataBilling: Record "Usage Data Billing";
        UsageDataGenericImport: Record "Usage Data Generic Import";
        BillingPeriodStartDate: Date;
        SubscriptionStartDate: Date;
        SubscriptionID: Text;
        ExpectedAmount: Decimal;
    begin
        // [SCENARIO] Verify that usage data import with multiple usage data generic imports creates correct billing and invoices

        // [GIVEN] Initialize the contracts and usage-based billing applications
        Initialize();
        ContractTestLibrary.InitContractsApp();

        // [GIVEN] Create a Subscription Item
        CreateSubscriptionItemWithPrices(LibraryRandom.RandDec(1000, 2), LibraryRandom.RandDec(1000, 2));

        // [GIVEN] Setup Subscription with Subscription Lines and usage quantity
        SetupServiceDataForProcessing(Enum::"Usage Based Pricing"::"Usage Quantity", Enum::"Calculation Base Type"::"Item Price", Enum::"Invoicing Via"::Contract,
                                       '1M', '1M', '1M', "Service Partner"::Customer, 100, Item."No.");

        // [WHEN] Create and process simple usage data
        UsageBasedBTestLibrary.CreateUsageDataSupplier(UsageDataSupplier, Enum::"Usage Data Supplier Type"::Generic, false, Enum::"Vendor Invoice Per"::Import);
        UsageBasedBTestLibrary.CreateGenericImportSettings(GenericImportSettings, UsageDataSupplier."No.", true, true);
        UsageBasedBTestLibrary.CreateUsageDataImport(UsageDataImport, UsageDataSupplier."No.");
        BillingPeriodStartDate := CalcDate('<-CM>', WorkDate());
        SubscriptionStartDate := CalcDate('<-CM>', WorkDate());
        SubscriptionID := LibraryRandom.RandText(80);
        for i := 1 to LibraryRandom.RandInt(10) do begin
            UsageBasedBTestLibrary.CreateSimpleUsageDataGenericImport(UsageDataGenericImport, UsageDataImport."Entry No.", SubscriptionHeader."No.", Customer."No.", Item."Unit Cost",
             BillingPeriodStartDate, CalcDate('<CM>', BillingPeriodStartDate), SubscriptionStartDate, CalcDate('<CM>', SubscriptionStartDate), LibraryRandom.RandInt(10));

            UsageDataGenericImport."Supp. Subscription ID" := CopyStr(SubscriptionID, 1, MaxStrLen(UsageDataGenericImport."Supp. Subscription ID"));
            UsageDataGenericImport.Modify();
            BillingPeriodStartDate := CalcDate('<1M>', BillingPeriodStartDate);
            SubscriptionStartDate := CalcDate('<1M>', SubscriptionStartDate);
        end;
        ProcessUsageDataImport(Enum::"Processing Step"::"Process Imported Lines");

        // [WHEN] Prepare Subscription Line and usage data generic import for usage billing
        UsageDataGenericImport.Reset();
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindFirst();
        repeat
            PrepareServiceCommitmentAndUsageDataGenericImportForUsageBilling(UsageDataGenericImport, Enum::"Usage Based Pricing"::"Usage Quantity", '1M', '1M', Calcdate('<-CM>', WorkDate()));
        until UsageDataGenericImport.Next() = 0;
        Codeunit.Run(Codeunit::"Import And Process Usage Data", UsageDataImport);

        // [WHEN] Process usage data import to create and process usage data billing
        UsageDataImport.SetRecFilter();
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Create Usage Data Billing");
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");

        // [WHEN] Create contract invoice from usage data
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);

        // [THEN] Verify that Line Amount in the Invoice equals the sum of all Usage Billing Data Amounts
        UsageDataBilling.Reset();
        UsageDataBilling.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataBilling.SetRange(Partner, "Service Partner"::Customer);
        UsageDataBilling.CalcSums(Amount);
        ExpectedAmount := UsageDataBilling.Amount;
        UsageDataBilling.FindLast();

        SalesLine.SetRange("Document Type", "Sales Document Type"::Invoice);
        SalesLine.SetRange("Document No.", UsageDataBilling."Document No.");
        SalesLine.SetRange("Line No.", UsageDataBilling."Document Line No.");
        SalesLine.FindFirst();
        Assert.AreEqual(ExpectedAmount, SalesLine.Amount, 'Line Amount in the Invoice should be equal to the sum of all Usage Billing Data Amounts');
        Assert.AreEqual(UsageDataBilling.Quantity, SalesLine.Quantity, 'Quantity in the Invoice should be equal to the Quantity of Last Usage Billing Data');

        // [THEN] Verify that each Billing line corresponds to each Usage Data Billing
        BillingLine.Reset();
        BillingLine.SetRange("Document No.", UsageDataBilling."Document No.");
        BillingLine.FindFirst();
        repeat
            UsageDataBilling.SetRange("Document No.", BillingLine."Document No.");
            UsageDataBilling.SetRange("Charge Start Date", BillingLine."Billing from");
            UsageDataBilling.SetRange("Charge End Date", BillingLine."Billing to");
            UsageDataBilling.FindFirst();
            Assert.AreEqual(BillingLine.Amount, UsageDataBilling.Amount, 'Billing Line Amount should be equal to Usage Data Billing Amount');
            Assert.AreEqual(BillingLine."Service Object Quantity", UsageDataBilling.Quantity, 'Billing Line Quantity should be equal to Usage Data Billing Quantity');
        until BillingLine.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateVendorBillingDocumentPageHandler,MessageHandler')]
    procedure TestUpdateUsageBasedAfterDeletePurchaseCreditMemo()
    var
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
        UsageDataBilling: Record "Usage Data Billing";
    begin
        //[SCENARIO]: Check that usage data billing is deleted after deleting purchase credit memo
        Initialize();
        PurchaseInvoiceHeader.DeleteAll(false);
        //[GIVEN] Usage Data import with Usage Data Billing
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);

        //[GIVEN] Create sales invoice from Usage Data Import
        UsageDataImport.CollectVendorContractsAndCreateInvoices(UsageDataImport);
        PostPurchaseDocuments();
        PurchaseInvoiceHeader.FindLast();

        //[GIVEN] Create sales credit memo from sales invoice
        CorrectPostedPurchaseInvoice.CreateCreditMemoCopyDocument(PurchaseInvoiceHeader, PurchaseHeader);

        //[GIVEN] Usage Data Billing for sales credit memo
        UsageDataBilling.FilterOnDocumentTypeAndDocumentNo("Service Partner"::Vendor, Enum::"Usage Based Billing Doc. Type"::"Credit Memo", PurchaseHeader."No.");
        Assert.RecordIsNotEmpty(UsageDataBilling);

        //[WHEN] Delete Purchase Credit Memo
        PurchaseHeader.Delete(true);

        //[THEN] Usage Data billing is deleted
        asserterror UsageDataBilling.Get(UsageDataBilling."Entry No.");
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateVendorBillingDocumentPageHandler,MessageHandler')]
    procedure TestUpdateUsageBasedAfterDeletePurchaseInvoice()
    var
        UsageDataBilling: Record "Usage Data Billing";
    begin
        // [SCENARIO] Deleting a purchase invoice resets usage data billing to no document
        // [GIVEN] Usage data billing with a created vendor contract invoice
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataImport.CollectVendorContractsAndCreateInvoices(UsageDataImport);
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.");
        UsageDataBilling.MarkPurchaseHeaderFromUsageDataBilling(UsageDataBilling, PurchaseHeader);
        PurchaseHeader.FindSet();

        // [WHEN] Deleting the purchase invoice
        PurchaseHeader.Delete(true);

        // [THEN] Usage data billing is reset to no document
        TestIfRelatedUsageDataBillingIsUpdated("Service Partner"::Vendor, Enum::"Usage Based Billing Doc. Type"::None, '', false, 0);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateVendorBillingDocumentPageHandler,MessageHandler')]
    procedure TestUpdateUsageBasedAfterDeletePurchInvHeader()
    var
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
    begin
        // [SCENARIO] Deleting a posted purchase invoice header resets usage data billing
        // [GIVEN] A posted purchase invoice from usage data billing
        Initialize();
        PurchaseInvoiceHeader.DeleteAll(false);

        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataImport.CollectVendorContractsAndCreateInvoices(UsageDataImport);
        PostPurchaseDocuments();

        PurchaseInvoiceHeader.FindLast();
        PurchaseInvoiceHeader."No. Printed" := 1;
        PurchaseInvoiceHeader.Modify(false);

        PurchSetup.Get();
        PurchSetup."Allow Document Deletion Before" := CalcDate('<1D>', WorkDate());
        PurchSetup.Modify(false);

        // [WHEN] Deleting the posted purchase invoice header
        PurchaseInvoiceHeader.Delete(true);

        // [THEN] Usage data billing is reset to no document
        TestIfRelatedUsageDataBillingIsUpdated("Service Partner"::Vendor, Enum::"Usage Based Billing Doc. Type"::None, '', false, 0);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    procedure TestUpdateUsageBasedAfterDeleteSalesCreditMemo()
    var
        UsageDataBilling: Record "Usage Data Billing";
    begin
        //[SCENARIO]: Check that usage data billing is deleted after deleting sales credit memo
        Initialize();

        //[GIVEN] Usage Data Import with Usage Data Billing
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        PostDocument := true;
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);

        //[GIVEN] Create sales invoice from Usage Data Import
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer, UsageDataBilling."Document Type"::"Posted Invoice");
        UsageDataBilling.FindFirst();
        SalesInvoiceHeader.Get(UsageDataBilling."Document No.");

        //[GIVEN] Create sales credit memo from sales invoice
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, SalesCrMemoHeader);

        //[GIVEN] Usage Data Billing for sales credit memo
        UsageDataBilling.FilterOnDocumentTypeAndDocumentNo("Service Partner"::Customer, Enum::"Usage Based Billing Doc. Type"::"Credit Memo", SalesCrMemoHeader."No.");
        UsageDataBilling.FindFirst();

        //[WHEN] Delete sales credit memo
        SalesCrMemoHeader.Delete(true);

        //[THEN] Usage Data Billing is deleted
        asserterror UsageDataBilling.Get(UsageDataBilling."Entry No.");
    end;


    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    procedure TestUpdateUsageBasedAfterDeleteSalesInvoice()
    begin
        // [SCENARIO] Deleting a sales invoice resets usage data billing to no document
        // [GIVEN] Usage data billing with created customer contract invoices
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        PostDocument := false;
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);

        // [WHEN] Deleting each sales invoice
        // [THEN] Usage data billing is reset to no document
        BillingLine.FindSet();
        repeat
            SalesHeader.Get(Enum::"Sales Document Type"::Invoice, BillingLine."Document No.");
            SalesHeader.Delete(true);
            TestIfRelatedUsageDataBillingIsUpdated("Service Partner"::Customer, Enum::"Usage Based Billing Doc. Type"::None, '', false, 0);
        until BillingLine.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    procedure TestUpdateUsageBasedAfterDeleteSalesInvoiceHeader()
    begin
        // [SCENARIO] Deleting a posted sales invoice header resets usage data billing
        // [GIVEN] A posted sales invoice from usage data billing
        Initialize();
        SalesInvoiceHeader.DeleteAll(false);
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        PostDocument := true;
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);
        SalesInvoiceHeader.FindLast();
        SalesInvoiceHeader."No. Printed" := 1;
        SalesInvoiceHeader.Modify(false);

        SalesSetup.Get();
        SalesSetup."Allow Document Deletion Before" := CalcDate('<1D>', WorkDate());
        SalesSetup.Modify(false);

        // [WHEN] Deleting the posted sales invoice header
        SalesInvoiceHeader.Delete(true);

        // [THEN] Usage data billing is reset to no document
        TestIfRelatedUsageDataBillingIsUpdated("Service Partner"::Customer, Enum::"Usage Based Billing Doc. Type"::None, '', false, 0);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateVendorBillingDocumentPageHandler,MessageHandler')]
    procedure TestUpdateUsageBasedAfterInsertPurchaseCreditMemo()
    var
        UsageDataBilling: Record "Usage Data Billing";
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
    begin
        // [SCENARIO] Creating a purchase credit memo from a posted invoice creates additional usage data billing records
        // [GIVEN] A posted purchase invoice from usage data billing
        Initialize();
        PurchaseInvoiceHeader.DeleteAll(false);

        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataImport.CollectVendorContractsAndCreateInvoices(UsageDataImport);
        PostPurchaseDocuments();
        PurchaseInvoiceHeader.FindLast();

        // [WHEN] Creating a credit memo from the posted purchase invoice
        CorrectPostedPurchaseInvoice.CreateCreditMemoCopyDocument(PurchaseInvoiceHeader, PurchaseHeader);

        // [THEN] Additional usage data billing record is created for the credit memo
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Vendor);
        Assert.RecordCount(UsageDataBilling, 2);

        UsageDataBilling.FilterOnDocumentTypeAndDocumentNo(Enum::"Service Partner"::Vendor, Enum::"Usage Based Billing Doc. Type"::"Credit Memo", PurchaseHeader."No.");
        Assert.RecordIsNotEmpty(UsageDataBilling);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    procedure TestUpdateUsageBasedAfterInsertSalesCreditMemo()
    var
        UsageDataBilling: Record "Usage Data Billing";
    begin
        // [SCENARIO] Creating a sales credit memo from a posted invoice creates additional usage data billing records
        // [GIVEN] A posted sales invoice from usage data billing
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        PostDocument := true;
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);

        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer, UsageDataBilling."Document Type"::"Posted Invoice");
        UsageDataBilling.FindFirst();
        SalesInvoiceHeader.Get(UsageDataBilling."Document No.");

        // [WHEN] Creating a credit memo from the posted sales invoice
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, SalesCrMemoHeader);

        // [THEN] Additional usage data billing record is created for the credit memo
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer);
        Assert.RecordCount(UsageDataBilling, 2);

        UsageDataBilling.FilterOnDocumentTypeAndDocumentNo(Enum::"Service Partner"::Customer, Enum::"Usage Based Billing Doc. Type"::"Credit Memo", SalesCrMemoHeader."No.");
        Assert.RecordIsNotEmpty(UsageDataBilling);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateVendorBillingDocumentPageHandler,MessageHandler')]
    procedure TestUpdateUsageBasedAfterPostPurchaseCreditMemo()
    var
        UsageDataBilling: Record "Usage Data Billing";
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
    begin
        // [SCENARIO] Posting a purchase credit memo creates additional usage data billing records for the posted credit memo and a reset entry
        // [GIVEN] A posted purchase invoice and a credit memo created from it
        Initialize();
        PurchaseInvoiceHeader.DeleteAll(false);

        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataImport.CollectVendorContractsAndCreateInvoices(UsageDataImport);
        PostPurchaseDocuments();
        PurchaseInvoiceHeader.FindLast();
        CorrectPostedPurchaseInvoice.CreateCreditMemoCopyDocument(PurchaseInvoiceHeader, PurchaseHeader);
        PurchaseHeader."Vendor Cr. Memo No." := LibraryUtility.GenerateGUID();
        PurchaseHeader.Modify(false);

        // [WHEN] Posting the purchase credit memo
        CorrectedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [THEN] Three usage data billing records exist: posted invoice, posted credit memo, and reset entry
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Vendor);
        Assert.RecordCount(UsageDataBilling, 3);

        UsageDataBilling.FilterOnDocumentTypeAndDocumentNo(Enum::"Service Partner"::Vendor, Enum::"Usage Based Billing Doc. Type"::"Posted Credit Memo", CorrectedDocumentNo);
        Assert.RecordIsNotEmpty(UsageDataBilling);

        UsageDataBilling.FilterOnDocumentTypeAndDocumentNo(Enum::"Service Partner"::Vendor, Enum::"Usage Based Billing Doc. Type"::None, '');
        Assert.RecordIsNotEmpty(UsageDataBilling);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateVendorBillingDocumentPageHandler,MessageHandler')]
    procedure TestUpdateUsageBasedAfterPostPurchaseHeader()
    var
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
    begin
        // [SCENARIO] Posting a purchase invoice updates usage data billing to reference the posted document
        // [GIVEN] Usage data billing with a created vendor contract invoice
        Initialize();
        PurchaseInvoiceHeader.DeleteAll(false);
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataImport.CollectVendorContractsAndCreateInvoices(UsageDataImport);

        // [WHEN] Posting the purchase invoice
        PostPurchaseDocuments();

        // [THEN] Usage data billing references the posted purchase invoice
        PurchaseInvoiceHeader.FindLast();
        TestIfRelatedUsageDataBillingIsUpdated("Service Partner"::Vendor, Enum::"Usage Based Billing Doc. Type"::"Posted Invoice", PurchaseInvoiceHeader."No.", true, 0);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    procedure TestUpdateUsageBasedAfterPostSalesCreditMemo()
    var
        UsageDataBilling: Record "Usage Data Billing";
    begin
        // [SCENARIO] Posting a sales credit memo creates additional usage data billing records for the posted credit memo and a reset entry
        // [GIVEN] A posted sales invoice from usage data billing
        Initialize();
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        PostDocument := true;
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer, UsageDataBilling."Document Type"::"Posted Invoice");
        UsageDataBilling.FindFirst();

        SalesInvoiceHeader.Get(UsageDataBilling."Document No.");
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, SalesCrMemoHeader);

        // [WHEN] Posting the sales credit memo
        CorrectedDocumentNo := LibrarySales.PostSalesDocument(SalesCrMemoHeader, true, true);

        // [THEN] Three usage data billing records exist: posted invoice, posted credit memo, and reset entry
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer);
        Assert.RecordCount(UsageDataBilling, 3);

        UsageDataBilling.FilterOnDocumentTypeAndDocumentNo(Enum::"Service Partner"::Customer, Enum::"Usage Based Billing Doc. Type"::"Posted Credit Memo", CorrectedDocumentNo);
        Assert.RecordIsNotEmpty(UsageDataBilling);

        UsageDataBilling.FilterOnDocumentTypeAndDocumentNo(Enum::"Service Partner"::Customer, Enum::"Usage Based Billing Doc. Type"::None, '');
        Assert.RecordIsNotEmpty(UsageDataBilling);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,CreateCustomerBillingDocumentPageHandler,MessageHandler')]
    procedure TestUpdateUsageBasedAfterPostSalesHeader()
    begin
        // [SCENARIO] Posting a sales invoice updates usage data billing to reference the posted document
        // [GIVEN] Usage data billing with a created customer contract invoice
        Initialize();
        SalesInvoiceHeader.DeleteAll(false);
        CreateUsageDataBilling("Usage Based Pricing"::"Fixed Quantity", LibraryRandom.RandDec(10, 2));
        PostDocument := true;
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);

        // [THEN] Usage data billing references the posted sales invoice
        SalesInvoiceHeader.FindLast();
        TestIfRelatedUsageDataBillingIsUpdated("Service Partner"::Customer, "Usage Based Billing Doc. Type"::"Posted Invoice", SalesInvoiceHeader."No.", true, 0);
    end;

    [Test]
    [HandlerFunctions('MessageHandler,CreateCustomerBillingDocumentPageHandler')]
    procedure TestYearlySubscriptionWithDailyUsageData()
    begin
        // [SCENARIO] Yearly subscription line with daily usage data creates correct billing
        // Unit price set to number of days in the period to avoid rounding issues (Daily price = 1)
        TestSubscriptionWithUsageData('1Y', WorkDate(), WorkDate(), CalcDate('<1Y>', WorkDate()) - WorkDate(), true);
    end;

    [Test]
    [HandlerFunctions('MessageHandler,CreateCustomerBillingDocumentPageHandler')]
    procedure TestYearlySubscriptionWithMonthlyUsageData()
    begin
        // [SCENARIO] Yearly subscription line with monthly usage data creates correct billing
        // Unit price set to number of days in the period to avoid rounding issues (Daily price = 1)
        TestSubscriptionWithUsageData('1Y', CalcDate('<CM>', WorkDate()), CalcDate('<CM>', WorkDate()), CalcDate('<1Y>', WorkDate()) - WorkDate(), true);
    end;

    [Test]
    procedure UnitCostFromSubscriberForOtherUsageBasedPricingIsStoredForNegativeChargePeriod()
    var
        VendorSubscriptionLine: Record "Subscription Line";
        ChargeStartDate: Date;
    begin
        // [SCENARIO] For a usage based pricing handled by a subscriber, the subscriber is called and its unit cost is stored, even if the charge period of the usage data ends before it starts
        // [GIVEN] Subscription lines with a usage based pricing handled by a subscriber, a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] A subscriber that sets a unit cost of 12 per month
        // [GIVEN] Usage data with Unit Price from Import for a charge period that ends five days before it starts
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);
        UnitCostFromElseCaseSubscriber := 12;
        UnitCostPassedToElseCaseSubscriber := 0;

        // [WHEN] The usage data is processed
        BindSubscription(this);
        ProcessUsageDataForChargePeriod(ChargeStartDate, ChargeStartDate - 5, 1, 30, 22.5, "Usage Based Pricing"::"Test Above Unit Cost Surcharge", 7.5, 7.5);
        UnbindSubscription(this);

        // [THEN] The usage data was processed, and the subscriber received the unit cost per month
        UsageDataImport.Get(UsageDataImport."Entry No.");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        Assert.AreEqual(7.5, UnitCostPassedToElseCaseSubscriber, 'The subscriber must be called with the unit cost per billing base period.');

        // [THEN] The unit cost set by the subscriber is stored on the customer subscription line and as price on the vendor subscription line
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(12, SubscriptionLine."Unit Cost", 'The unit cost from the subscriber must be stored.');
        FindVendorSubscriptionLine(VendorSubscriptionLine);
        Assert.AreEqual(12, VendorSubscriptionLine.Price, 'The unit cost from the subscriber must be stored as price.');
    end;

    [Test]
    procedure UnitCostFromSubscriberForOtherUsageBasedPricingIsStoredPerBillingBasePeriod()
    var
        VendorSubscriptionLine: Record "Subscription Line";
        ChargeStartDate: Date;
    begin
        // [SCENARIO] For a usage based pricing handled by a subscriber, the subscriber receives and returns the unit cost per billing base period, even if the charge period covers several billing base periods
        // [GIVEN] Subscription lines with a usage based pricing handled by a subscriber, a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] A subscriber that sets a unit cost of 12 per month
        // [GIVEN] Usage data with Unit Price from Import for a charge period of exactly three months
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);
        UnitCostFromElseCaseSubscriber := 12;

        // [WHEN] The usage data is processed
        BindSubscription(this);
        ProcessUsageDataForChargePeriod(ChargeStartDate, CalcDate('<3M-1D>', ChargeStartDate), 1, 30, 22.5, "Usage Based Pricing"::"Test Above Unit Cost Surcharge", 7.5, 7.5);
        UnbindSubscription(this);

        // [THEN] The subscriber received the unit cost per month
        Assert.AreEqual(7.5, UnitCostPassedToElseCaseSubscriber, 'The subscriber must receive the unit cost per billing base period.');

        // [THEN] The unit cost set by the subscriber is stored per month on the customer subscription line and as price on the vendor subscription line
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(12, SubscriptionLine."Unit Cost", 'The unit cost from the subscriber must be stored per billing base period.');
        FindVendorSubscriptionLine(VendorSubscriptionLine);
        Assert.AreEqual(12, VendorSubscriptionLine.Price, 'The unit cost from the subscriber must be stored as price per billing base period.');
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure UpdatingServiceObjectAvailabilityDuringProcessing()
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
        ItemReference: Record "Item Reference";
    begin
        // [SCENARIO]: The Subscription Availability should be properly updated after processing imported lines
        // When there is no available Subscription to be connected to the imported line status should be "Not Available"
        // When there is available Subscription to be connected to the imported line status should be "Available"
        // When a Subscription is connected to the imported line status should be "Connected"

        // [GIVEN]: Setup Generic Connector and import lines from a file
        Initialize();
        SetupUsageDataForProcessingToGenericImport();
        ContractTestLibrary.CreateVendor(Vendor);
        UsageDataSupplier.Validate("Vendor No.", Vendor."No.");
        UsageDataSupplier.Modify(false);
        SetupDataExchangeDefinition();
        UsageBasedBTestLibrary.ConnectDataExchDefinitionToUsageDataGenericSettings(DataExchDef.Code, GenericImportSettings);
        SetupServiceObjectAndContracts(WorkDate());
        ProcessUsageDataImport(Enum::"Processing Step"::"Create Imported Lines");

        // [WHEN]: process imported lines
        ProcessUsageDataImport(Enum::"Processing Step"::"Process Imported Lines");

        // [THEN]: Test if Subscription Availability is set to "Not Available"
        ValidateUsageDataGenericImportAvailability(UsageDataImport."Entry No.", "Service Object Availability"::"Not Available", '');

        // [WHEN]: insert an item reference to a usage data supplier reference
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindFirst();
        UsageDataSubscription.FindForSupplierReference(UsageDataImport."Supplier No.", UsageDataGenericImport."Supp. Subscription ID");
        UsageDataSupplierReference.FindSupplierReference(UsageDataImport."Supplier No.", UsageDataSubscription."Product ID", Enum::"Usage Data Reference Type"::Product);
        LibraryItemReference.CreateItemReference(ItemReference, Item."No.", "Item Reference Type"::Vendor, UsageDataSupplier."Vendor No.");
        ItemReference."Supplier Ref. Entry No." := UsageDataSupplierReference."Entry No.";
        ItemReference.Modify(false);
        ProcessUsageDataImport(Enum::"Processing Step"::"Process Imported Lines");

        // [THEN]: Test if Subscription Availability is set to "Available"
        ValidateUsageDataGenericImportAvailability(UsageDataImport."Entry No.", "Service Object Availability"::Available, '');

        // [WHEN]: insert an subscription reference is set for Subscription Line
        UsageDataSupplierReference.FindSupplierReference(UsageDataImport."Supplier No.", UsageDataGenericImport."Supp. Subscription ID", Enum::"Usage Data Reference Type"::Subscription);
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        SubscriptionLine.SetRange(Partner, Enum::"Service Partner"::Vendor);
        SubscriptionLine.FindFirst();
        SubscriptionLine."Supplier Reference Entry No." := UsageDataSupplierReference."Entry No.";
        SubscriptionLine.Modify(false);
        ProcessUsageDataImport(Enum::"Processing Step"::"Process Imported Lines");

        // [THEN]: Test if Subscription Availability is set to "Connected"
        ValidateUsageDataGenericImportAvailability(UsageDataImport."Entry No.", "Service Object Availability"::Connected, SubscriptionHeader."No.");
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure UsageDataOfLaterPeriodIsBilledByNextCustomerBillingProposal()
    var
        InPeriodUsageDataBilling: Record "Usage Data Billing";
        LaterUsageDataBilling: Record "Usage Data Billing";
    begin
        // [SCENARIO] Customer usage data of a later period that arrives after the billing proposal is billed by the next billing proposal
        Initialize();

        // [GIVEN] A customer billing proposal for the period of the processed usage data
        SetupUsageDataBillingAndBillingProposal("Service Partner"::Customer, InPeriodUsageDataBilling);

        // [GIVEN] Usage data of the following period is added after the billing proposal was created
        AddUsageDataBillingForChargePeriod(LaterUsageDataBilling, InPeriodUsageDataBilling, BillingLine."Billing to" + 1, CalcDate('<1M-1D>', BillingLine."Billing to" + 1));

        // [GIVEN] The sales invoice is created from the billing proposal and posted
        ResetSalesPostingNoSeriesDateUsage();
        CreateBillingDocumentsFromBillingProposal(true);

        // [WHEN] The next customer billing proposal is created
        CreateBillingProposalForPartner("Service Partner"::Customer, LaterUsageDataBilling."Charge End Date");

        // [THEN] A billing line is created for the usage data of the following period
        VerifyBillingLineCreatedForUsageDataBilling(LaterUsageDataBilling);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure UsageDataOfLaterPeriodIsBilledByNextVendorBillingProposal()
    var
        InPeriodUsageDataBilling: Record "Usage Data Billing";
        LaterUsageDataBilling: Record "Usage Data Billing";
    begin
        // [SCENARIO] Vendor usage data of a later period that arrives after the billing proposal is billed by the next billing proposal
        Initialize();

        // [GIVEN] A vendor billing proposal for the period of the processed usage data
        SetupUsageDataBillingAndBillingProposal("Service Partner"::Vendor, InPeriodUsageDataBilling);

        // [GIVEN] Usage data of the following period is added after the billing proposal was created
        AddUsageDataBillingForChargePeriod(LaterUsageDataBilling, InPeriodUsageDataBilling, BillingLine."Billing to" + 1, CalcDate('<1M-1D>', BillingLine."Billing to" + 1));

        // [GIVEN] The purchase invoice is created from the billing proposal and posted
        CreateBillingDocumentsFromBillingProposal(false);
        ResetPurchasePostingNoSeriesDateUsage();
        PostPurchaseDocuments();

        // [WHEN] The next vendor billing proposal is created
        CreateBillingProposalForPartner("Service Partner"::Vendor, LaterUsageDataBilling."Charge End Date");

        // [THEN] A billing line is created for the usage data of the following period
        VerifyBillingLineCreatedForUsageDataBilling(LaterUsageDataBilling);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure UsageDataOutsideBillingPeriodIsNotAssignedToPurchaseInvoice()
    var
        BoundaryUsageDataBilling: Record "Usage Data Billing";
        EarlierUsageDataBilling: Record "Usage Data Billing";
        InPeriodUsageDataBilling: Record "Usage Data Billing";
        LaterUsageDataBilling: Record "Usage Data Billing";
    begin
        // [SCENARIO] Creating a purchase invoice from a billing line assigns only the vendor usage data of the billed period to the invoice
        Initialize();

        // [GIVEN] A vendor billing proposal for the period of the processed usage data
        SetupUsageDataBillingAndBillingProposal("Service Partner"::Vendor, InPeriodUsageDataBilling);

        // [GIVEN] Open usage data ending on the day after the billing period, which the billing line price includes
        AddUsageDataBillingForChargePeriod(BoundaryUsageDataBilling, InPeriodUsageDataBilling, BillingLine."Billing from", BillingLine."Billing to" + 1);

        // [GIVEN] Open usage data before and after the billing period of the billing line
        AddUsageDataBillingForChargePeriod(EarlierUsageDataBilling, InPeriodUsageDataBilling, BillingLine."Billing from" - 10, BillingLine."Billing from" - 1);
        AddUsageDataBillingForChargePeriod(LaterUsageDataBilling, InPeriodUsageDataBilling, BillingLine."Billing to" + 1, CalcDate('<1M-1D>', BillingLine."Billing to" + 1));

        // [WHEN] The purchase invoice is created from the billing line
        CreateBillingDocumentsFromBillingProposal(false);

        // [THEN] Only the usage data of the billing period is assigned to the purchase invoice
        VerifyUsageDataBillingAssignedToBillingLineDocument(InPeriodUsageDataBilling);
        VerifyUsageDataBillingAssignedToBillingLineDocument(BoundaryUsageDataBilling);
        VerifyUsageDataBillingIsOpen(EarlierUsageDataBilling);
        VerifyUsageDataBillingIsOpen(LaterUsageDataBilling);
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure UsageDataOutsideBillingPeriodIsNotAssignedToSalesInvoice()
    var
        BoundaryUsageDataBilling: Record "Usage Data Billing";
        EarlierUsageDataBilling: Record "Usage Data Billing";
        InPeriodUsageDataBilling: Record "Usage Data Billing";
        LaterUsageDataBilling: Record "Usage Data Billing";
    begin
        // [SCENARIO] Creating a sales invoice from a billing line assigns only the customer usage data of the billed period to the invoice
        Initialize();

        // [GIVEN] A customer billing proposal for the period of the processed usage data
        SetupUsageDataBillingAndBillingProposal("Service Partner"::Customer, InPeriodUsageDataBilling);

        // [GIVEN] Open usage data ending on the day after the billing period, which the billing line price includes
        AddUsageDataBillingForChargePeriod(BoundaryUsageDataBilling, InPeriodUsageDataBilling, BillingLine."Billing from", BillingLine."Billing to" + 1);

        // [GIVEN] Open usage data before and after the billing period of the billing line
        AddUsageDataBillingForChargePeriod(EarlierUsageDataBilling, InPeriodUsageDataBilling, BillingLine."Billing from" - 10, BillingLine."Billing from" - 1);
        AddUsageDataBillingForChargePeriod(LaterUsageDataBilling, InPeriodUsageDataBilling, BillingLine."Billing to" + 1, CalcDate('<1M-1D>', BillingLine."Billing to" + 1));

        // [WHEN] The sales invoice is created from the billing line
        CreateBillingDocumentsFromBillingProposal(false);

        // [THEN] Only the usage data of the billing period is assigned to the sales invoice
        VerifyUsageDataBillingAssignedToBillingLineDocument(InPeriodUsageDataBilling);
        VerifyUsageDataBillingAssignedToBillingLineDocument(BoundaryUsageDataBilling);
        VerifyUsageDataBillingIsOpen(EarlierUsageDataBilling);
        VerifyUsageDataBillingIsOpen(LaterUsageDataBilling);
    end;

    [Test]
    procedure UsageDataWithDocumentAndNegativeChargePeriodDoesNotStopProcessingOfSubscriptionLine()
    var
        UsageDataBilling: Record "Usage Data Billing";
        ChargeStartDate: Date;
        InvalidChargeStartDate: Date;
        SubscriptionQuantity: Decimal;
    begin
        // [SCENARIO] Usage data that is already linked to a document is not checked for an invalid charge period, so it does not stop the processing of the other usage data of its subscription line
        // [GIVEN] Subscription lines with a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with Unit Price from Import, a unit price of 30 and a quantity different from the subscription quantity: one line for one month, and one line whose charge period ends five days before it starts
        // [GIVEN] The usage data billings of the line with the invalid charge period are already linked to an invoice
        Initialize();
        CreateUsageDataBillingForValidAndNegativeChargePeriod(UsageDataBilling, ChargeStartDate, InvalidChargeStartDate, SubscriptionQuantity);
        UsageDataBilling.ModifyAll("Document Type", UsageDataBilling."Document Type"::Invoice, false);

        // [WHEN] The usage data billing is processed
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");

        // [THEN] The usage data billings with the valid charge period are processed, the subscription quantity and the price of the customer subscription line are taken over
        VerifyUsageDataBillingWithValidChargePeriodIsProcessed(ChargeStartDate, SubscriptionQuantity);
    end;

    [Test]
    procedure UsageDataWithEmptyChargePeriodCannotUpdateSubscriptionLinePrice()
    var
        ChargeEndDate: Date;
        ChargeStartDate: Date;
        SubscriptionQuantity: Decimal;
    begin
        // [SCENARIO] Usage data whose charge period ends one day before it starts is marked as an error and changes neither the subscription nor its lines
        // [GIVEN] Subscription lines with a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with Unit Price from Import and a quantity different from the subscription quantity, for a charge period that ends one day before it starts
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        ChargeEndDate := ChargeStartDate - 1;
        CreateUsageDataBillingForInvalidChargePeriod(ChargeStartDate, ChargeEndDate, SubscriptionQuantity);

        // [WHEN] The usage data billing is processed
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");

        // [THEN] The usage data billing and the import get the processing status Error, the usage data billing with the reason
        // [THEN] Price, unit cost and the subscription quantity are not changed
        VerifyUsageDataBillingWithInvalidChargePeriodIsNotProcessed(ChargeStartDate, ChargeEndDate, SubscriptionQuantity);
    end;

    [Test]
    procedure UsageDataWithEmptyChargePeriodDoesNotStopProcessingOfOtherSubscriptionLines()
    var
        CustomerUsageDataBilling: Record "Usage Data Billing";
        VendorUsageDataBilling: Record "Usage Data Billing";
        ChargeStartDate: Date;
        SubscriptionQuantity: Decimal;
    begin
        // [SCENARIO] Usage data with an invalid charge period is marked as an error only for its own subscription line, the other subscription lines are still processed
        // [GIVEN] Subscription lines with a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data billing of the customer subscription line for a charge period that ends one day before it starts
        // [GIVEN] Usage data billing of the vendor subscription line for a charge period of one month, with an imported unit cost of 30 and a quantity two above the subscription quantity
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        CreateUsageDataBillingForInvalidChargePeriod(ChargeStartDate, ChargeStartDate - 1, SubscriptionQuantity);
        VendorUsageDataBilling.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        VendorUsageDataBilling.SetRange(Partner, "Service Partner"::Vendor);
        VendorUsageDataBilling.FindFirst();
        VendorUsageDataBilling."Charge End Date" := CalcDate('<CM>', ChargeStartDate);
        VendorUsageDataBilling.Modify(false);

        // [WHEN] The usage data billing is processed
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");

        // [THEN] Only the usage data billing of the customer subscription line gets the processing status Error with the reason, the import too
        // [THEN] The customer subscription line does not take over the price and unit cost from the usage data
        FindCustomerUsageDataBilling(CustomerUsageDataBilling, UsageDataImport."Entry No.");
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(Enum::"Processing Status"::Error, CustomerUsageDataBilling."Processing Status", 'The usage data billing with an invalid charge period must get the processing status Error.');
        Assert.AreEqual(StrSubstNo(ChargePeriodWithoutBillingBasePeriodErr, SubscriptionLine.Description, SubscriptionHeader."No.", ChargeStartDate, ChargeStartDate - 1), CustomerUsageDataBilling.GetReason(), 'The reason must explain the invalid charge period.');
        UsageDataImport.Get(UsageDataImport."Entry No.");
        Assert.AreEqual(Enum::"Processing Status"::Error, UsageDataImport."Processing Status", 'The usage data import must get the processing status Error.');
        Assert.AreEqual(7.5, SubscriptionLine.Price, 'The price of the customer subscription line must not be changed.');
        Assert.AreEqual(7.5, SubscriptionLine."Unit Cost", 'The unit cost of the customer subscription line must not be changed.');

        // [THEN] The usage data billing of the vendor subscription line is processed: the vendor subscription line takes over the unit cost of the usage data for one month as its price per month
        // [THEN] The subscription quantity is changed to the quantity of the usage data
        VendorUsageDataBilling.Get(VendorUsageDataBilling."Entry No.");
        Assert.AreEqual(Enum::"Processing Status"::Ok, VendorUsageDataBilling."Processing Status", 'The usage data billing with a valid charge period must be processed.');
        FindVendorSubscriptionLine(SubscriptionLine);
        Assert.AreNearlyEqual(VendorUsageDataBilling."Cost Amount" / VendorUsageDataBilling.Quantity, SubscriptionLine.Price, 0.000001, 'The vendor subscription line must take over the unit cost from the usage data as its price per billing base period.');
        SubscriptionHeader.Get(SubscriptionHeader."No.");
        Assert.AreEqual(SubscriptionQuantity + 2, SubscriptionHeader.Quantity, 'The subscription quantity must be changed to the quantity of the usage data.');
    end;

    [Test]
    procedure UsageDataWithErrorAndNegativeChargePeriodDoesNotStopProcessingOfSubscriptionLine()
    var
        UsageDataBilling: Record "Usage Data Billing";
        ChargeStartDate: Date;
        InvalidChargeStartDate: Date;
        SubscriptionQuantity: Decimal;
    begin
        // [SCENARIO] Usage data that already has the processing status Error is not checked for an invalid charge period, so it does not stop the processing of the other usage data of its subscription line
        // [GIVEN] Subscription lines with a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with Unit Price from Import, a unit price of 30 and a quantity different from the subscription quantity: one line for one month, and one line whose charge period ends five days before it starts
        // [GIVEN] The usage data billings of the line with the invalid charge period already have the processing status Error
        Initialize();
        CreateUsageDataBillingForValidAndNegativeChargePeriod(UsageDataBilling, ChargeStartDate, InvalidChargeStartDate, SubscriptionQuantity);
        UsageDataBilling.ModifyAll("Processing Status", Enum::"Processing Status"::Error, false);

        // [WHEN] The usage data billing is processed
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");

        // [THEN] The usage data billings with the valid charge period are processed, the subscription quantity and the price of the customer subscription line are taken over
        VerifyUsageDataBillingWithValidChargePeriodIsProcessed(ChargeStartDate, SubscriptionQuantity);
    end;

    [Test]
    procedure UsageDataWithNegativeChargePeriodBeforeLastChargeEndDateCannotUpdateSubscriptionLinePrice()
    var
        UsageDataBilling: Record "Usage Data Billing";
        ChargeStartDate: Date;
        InvalidChargeStartDate: Date;
        SubscriptionQuantity: Decimal;
    begin
        // [SCENARIO] Usage data with an invalid charge period is marked as an error and changes neither the subscription nor its lines, also if another usage data line of the same subscription line has a valid charge period that ends later
        // [GIVEN] Subscription lines with a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with Unit Price from Import and a quantity different from the subscription quantity: one line for one month, and one line whose charge period ends five days before it starts, both within that month
        Initialize();
        CreateUsageDataBillingForValidAndNegativeChargePeriod(UsageDataBilling, ChargeStartDate, InvalidChargeStartDate, SubscriptionQuantity);

        // [WHEN] The usage data billing is processed
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");

        // [THEN] All usage data billings and the import get the processing status Error, the usage data billings with the reason for the invalid charge period
        // [THEN] Price, unit cost and the subscription quantity are not changed
        VerifyUsageDataBillingWithInvalidChargePeriodIsNotProcessed(InvalidChargeStartDate, ChargeStartDate + 5, SubscriptionQuantity, 4);
    end;

    [Test]
    procedure UsageDataWithNegativeChargePeriodCannotUpdateSubscriptionLinePrice()
    var
        ChargeEndDate: Date;
        ChargeStartDate: Date;
        SubscriptionQuantity: Decimal;
    begin
        // [SCENARIO] Usage data whose charge period ends several days before it starts is marked as an error and changes neither the subscription nor its lines
        // [GIVEN] Subscription lines with a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with Unit Price from Import and a quantity different from the subscription quantity, for a charge period that ends five days before it starts
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        ChargeEndDate := ChargeStartDate - 5;
        CreateUsageDataBillingForInvalidChargePeriod(ChargeStartDate, ChargeEndDate, SubscriptionQuantity);

        // [WHEN] The usage data billing is processed
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");

        // [THEN] The usage data billing and the import get the processing status Error, the usage data billing with the reason
        // [THEN] Price, unit cost and the subscription quantity are not changed
        VerifyUsageDataBillingWithInvalidChargePeriodIsNotProcessed(ChargeStartDate, ChargeEndDate, SubscriptionQuantity);
    end;

    [Test]
    procedure UsageDataWithNegativeChargePeriodCannotUpdateSubscriptionLinePricesForUnitCostSurcharge()
    var
        ChargeEndDate: Date;
        ChargeStartDate: Date;
        SubscriptionQuantity: Decimal;
    begin
        // [SCENARIO] For unit cost surcharge pricing, usage data whose charge period ends several days before it starts is marked as an error and changes neither the subscription nor its lines
        // [GIVEN] Subscription lines with a unit cost surcharge of 20 %, a price and unit cost of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with a quantity different from the subscription quantity and a unit cost of 30, for a charge period that ends five days before it starts
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        ChargeEndDate := ChargeStartDate - 5;
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);
        SubscriptionHeader.Get(SubscriptionHeader."No.");
        SubscriptionQuantity := SubscriptionHeader.Quantity;
        ImportUsageDataForChargePeriod(ChargeStartDate, ChargeEndDate, SubscriptionQuantity + 2, 30, 0, "Usage Based Pricing"::"Unit Cost Surcharge", '<1M>', '<1Y>', 7.5, 7.5, 1);
        SubscriptionLine.Reset();
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        SubscriptionLine.ModifyAll("Pricing Unit Cost Surcharge %", 20, false);

        // [WHEN] The usage data is processed
        CreateAndProcessUsageDataBilling();

        // [THEN] The usage data billings and the import get the processing status Error, the usage data billings with the reason
        // [THEN] Price, unit cost and the subscription quantity are not changed
        VerifyUsageDataBillingWithInvalidChargePeriodIsNotProcessed(ChargeStartDate, ChargeEndDate, SubscriptionQuantity);
    end;

    [Test]
    procedure UT_ValidateBillingLineNoRelation()
    var
        BillingLines: array[4] of Record "Billing Line";
        BillingLinesArchive: array[4] of Record "Billing Line Archive";
        UsageDataBillings: array[4, 2] of Record "Usage Data Billing";
    begin
        // [SCENARIO] Validate Billing Line No. table relation in Usage Data Billings

        // [GIVEN] Create Billing Lines and Billing Lines Archive, Create Usage Data from Billing Lines and Billing Lines Archive
        Initialize();
        MockBillingLine(BillingLines[1], "Service Partner"::Customer, "Rec. Billing Document Type"::Invoice);
        MockBillingLine(BillingLines[2], "Service Partner"::Customer, "Rec. Billing Document Type"::"Credit Memo");
        MockBillingLine(BillingLines[3], "Service Partner"::Vendor, "Rec. Billing Document Type"::Invoice);
        MockBillingLine(BillingLines[4], "Service Partner"::Vendor, "Rec. Billing Document Type"::"Credit Memo");
        MockBillingLineArchive(BillingLinesArchive[1], "Service Partner"::Customer, "Rec. Billing Document Type"::Invoice);
        MockBillingLineArchive(BillingLinesArchive[2], "Service Partner"::Customer, "Rec. Billing Document Type"::"Credit Memo");
        MockBillingLineArchive(BillingLinesArchive[3], "Service Partner"::Vendor, "Rec. Billing Document Type"::Invoice);
        MockBillingLineArchive(BillingLinesArchive[4], "Service Partner"::Vendor, "Rec. Billing Document Type"::"Credit Memo");

        for i := 1 to ArrayLen(BillingLines) do begin
            MockUsageData(UsageDataBillings[i, 1], BillingLines[i].Partner, ConvertDocumentType(BillingLines[i]."Document Type"), BillingLines[i]."Document No.");

            if i mod 2 = 1 then
                MockUsageData(UsageDataBillings[i, 2], BillingLinesArchive[i].Partner, "Usage Based Billing Doc. Type"::"Posted Invoice", BillingLinesArchive[i]."Document No.")
            else
                MockUsageData(UsageDataBillings[i, 2], BillingLinesArchive[i].Partner, "Usage Based Billing Doc. Type"::"Posted Credit Memo", BillingLinesArchive[i]."Document No.");
        end;

        // [WHEN] Validate Billing Line No. in Usage Data Billings
        for i := 1 to ArrayLen(BillingLines) do begin
            UsageDataBillings[i, 1].Validate("Billing Line Entry No.", BillingLines[i]."Entry No.");
            UsageDataBillings[i, 2].Validate("Billing Line Entry No.", BillingLinesArchive[i]."Entry No.");
        end;

        // [THEN] Billing Line No. has been validated
        for i := 1 to ArrayLen(BillingLines) do begin
            Assert.AreEqual(BillingLines[i]."Entry No.", UsageDataBillings[i, 1]."Billing Line Entry No.", 'Billig Line No. has not been validated');
            Assert.AreEqual(BillingLinesArchive[i]."Entry No.", UsageDataBillings[i, 2]."Billing Line Entry No.", 'Billig Line No. has not been validated');
        end;
    end;

    [Test]
    [HandlerFunctions('ExchangeRateSelectionModalPageHandler,MessageHandler')]
    procedure VendorCurrencyMismatchErrorWhenNotAllowed()
    var
        UsageDataBilling: Record "Usage Data Billing";
        UsageDataGenericImport: Record "Usage Data Generic Import";
        ContractType: Record "Subscription Contract Type";
        VendorCurrencyMismatchErr: Label 'Vendor Subscription Contract %1 uses Currency Code %2, while the usage data contains amounts in %3. Please update the currency in the contract or move the Subscription line to a contract with this currency before reprocessing the usage data import.', Locked = true;
    begin
        // [SCENARIO] When vendor contract currency differs from usage data and "Allow Diff. Curr. in Usage Data" is false, error status is set

        // [GIVEN] Setup usage data and service objects
        Initialize();
        SetupUsageDataForProcessingToGenericImport(WorkDate(), CalcDate('<CM>', WorkDate()), WorkDate(), CalcDate('<CM>', WorkDate()), LibraryRandom.RandDec(10, 2), true);
        SetupDataExchangeDefinition();
        SetupServiceObjectAndContracts(WorkDate());

        // [GIVEN] Create contract type that does not allow different vendor currencies
        ContractTestLibrary.CreateContractType(ContractType);
        ContractType."Allow Diff. Curr. in Vend. UD" := false;
        ContractType.Modify(false);

        // [GIVEN] Set vendor contract to use a different currency than the import data
        VendorContract."Contract Type" := ContractType.Code;
        VendorContract.Modify(false);

        // [GIVEN] Connect and process imported lines
        UsageBasedBTestLibrary.ConnectDataExchDefinitionToUsageDataGenericSettings(DataExchDef.Code, GenericImportSettings);
        ProcessUsageDataImport(Enum::"Processing Step"::"Create Imported Lines");
        ProcessUsageDataImport(Enum::"Processing Step"::"Process Imported Lines");

        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindFirst();
        PrepareServiceCommitmentAndUsageDataGenericImportForUsageBilling(UsageDataGenericImport, "Usage Based Pricing"::"Usage Quantity");
        Codeunit.Run(Codeunit::"Import And Process Usage Data", UsageDataImport);

        // [WHEN] Create Usage Data Billing (currency check happens here)
        UsageDataImport.SetRecFilter();
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Create Usage Data Billing");

        // [THEN] Vendor billing records should have error status due to currency mismatch
        UsageDataBilling.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataBilling.SetRange(Partner, "Service Partner"::Vendor);
        UsageDataBilling.FindFirst();
        UsageDataBilling.TestField("Processing Status", Enum::"Processing Status"::Error);
        Assert.AreEqual(
            StrSubstNo(VendorCurrencyMismatchErr, VendorContract."No.", VendorContract."Currency Code", ''),
            UsageDataBilling.GetReason(),
            'Error reason should match vendor currency mismatch message');
    end;

    [Test]
    procedure VendorSubscriptionLinePriceIsConvertedToBillingBasePeriod()
    var
        VendorSubscriptionLine: Record "Subscription Line";
        ChargeStartDate: Date;
    begin
        // [SCENARIO] A vendor cost imported for a charge period of several billing base periods is stored as the price of the vendor subscription line per billing base period
        // [GIVEN] A vendor subscription line with a price of 7.50 per month (billing base period 1M, billing rhythm 1Y)
        // [GIVEN] Usage data with a unit cost of 30 for a charge period of exactly three months
        Initialize();
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);

        // [WHEN] The usage data is processed
        ProcessUsageDataForChargePeriod(ChargeStartDate, CalcDate('<3M-1D>', ChargeStartDate), 1, 30, 0, "Usage Based Pricing"::"Usage Quantity", 7.5, 7.5);

        // [THEN] The vendor subscription line gets the imported cost per month as its price
        FindVendorSubscriptionLine(VendorSubscriptionLine);
        Assert.AreEqual(10, VendorSubscriptionLine.Price, 'The imported cost must be stored as price per billing base period.');
    end;

    [Test]
    [HandlerFunctions('UsageDataBillingsModalPageHandler')]
    procedure VerifyFilteringOfUsageDataBilling()
    var
        BillingLines: array[2] of Record "Billing Line";
        UsageDataBillings: array[2] of Record "Usage Data Billing";
    begin
        // [SCENARIO] Verify filtering of Usage Data Billings when a Document No. is either assigned or not to the lines

        // [GIVEN] Create 2 Billing Lines and Usage Data Billings
        Initialize();
        UsageBasedBTestLibrary.MockBillingLineWithServObjectNo(BillingLines[1]);
        UsageBasedBTestLibrary.MockBillingLine(BillingLines[2]);
        BillingLines[2]."Subscription Header No." := BillingLines[1]."Subscription Header No.";
        BillingLines[2]."Subscription Line Entry No." := BillingLines[1]."Subscription Line Entry No.";
        UsageBasedBTestLibrary.CreateSalesInvoiceAndAssignToBillingLine(BillingLines[1]);
        UsageBasedBTestLibrary.MockUsageDataForBillingLine(UsageDataBillings[1], BillingLines[1]);
        UsageBasedBTestLibrary.MockUsageDataForBillingLine(UsageDataBillings[2], BillingLines[2]);

        // [WHEN] Billing line with assigned Document No. is selected
        UsageDataBillings[1].ShowForRecurringBilling(BillingLines[1]."Subscription Header No.", BillingLines[1]."Subscription Line Entry No.", BillingLines[1]."Document Type", BillingLines[1]."Document No."); // UsageDataBillingsModalPageHandler

        // [THEN] Usage Data Billing is filtered and only one record is visible
        Assert.IsTrue(LibraryVariableStorage.DequeueBoolean(), 'Usage Data Billing is not found, but should be.');
        Assert.IsFalse(LibraryVariableStorage.DequeueBoolean(), 'Usage Data Billing is found, but should not be');

        // [WHEN] Billing line without Document No. is selected
        UsageDataBillings[2].ShowForRecurringBilling(BillingLines[2]."Subscription Header No.", BillingLines[2]."Subscription Line Entry No.", BillingLines[2]."Document Type", BillingLines[2]."Document No."); // UsageDataBillingsModalPageHandler

        // [THEN] Usage Data Billing is filtered and only one record is visible
        Assert.IsTrue(LibraryVariableStorage.DequeueBoolean(), 'Usage Data Billing is not found, but should be.');
        Assert.IsFalse(LibraryVariableStorage.DequeueBoolean(), 'Usage Data Billing is found, but should not be');
    end;

    #endregion Tests

    #region Procedures

    local procedure AssertUsageDataBillingMatchesImport(UsageDataGenericImport: Record "Usage Data Generic Import"; var UsageDataBilling: Record "Usage Data Billing"; ExpectedSubscriptionLine: Record "Subscription Line")
    var
        CurrencyExchRate: Record "Currency Exchange Rate";
        BillingCurrency: Record Currency;
        ExpectedUnitCost: Decimal;
        ExpectedCostAmount: Decimal;
        ExpectedUnitPrice: Decimal;
        ExpectedAmount: Decimal;
    begin
        // Verify structural/date fields are copied from the generic import
        UsageDataBilling.TestField("Usage Data Import Entry No.", UsageDataGenericImport."Usage Data Import Entry No.");
        UsageDataBilling.TestField("Subscription Header No.", UsageDataGenericImport."Subscription Header No.");
        UsageDataBilling.TestField("Charge Start Date", UsageDataGenericImport."Billing Period Start Date");
        UsageDataBilling.TestField("Charge End Date", UsageDataGenericImport."Billing Period End Date");
        UsageDataBilling.TestField(Quantity, UsageDataGenericImport.Quantity);

        // Verify amount fields, accounting for currency conversion and rounding
        ExpectedUnitCost := UsageDataGenericImport.Cost;
        ExpectedCostAmount := UsageDataGenericImport."Cost Amount";
        ExpectedUnitPrice := UsageDataGenericImport.Price;
        ExpectedAmount := UsageDataGenericImport.Amount;

        if UsageDataBilling."Currency Code" <> '' then
            BillingCurrency.Get(UsageDataBilling."Currency Code")
        else
            BillingCurrency.InitRoundingPrecision();

        if UsageDataBilling."Currency Code" <> UsageDataGenericImport.Currency then begin
            ExpectedUnitCost := CurrencyExchRate.ExchangeAmtFCYToFCY(UsageDataBilling."Charge End Date", UsageDataGenericImport.Currency, UsageDataBilling."Currency Code", ExpectedUnitCost);
            ExpectedCostAmount := CurrencyExchRate.ExchangeAmtFCYToFCY(UsageDataBilling."Charge End Date", UsageDataGenericImport.Currency, UsageDataBilling."Currency Code", ExpectedCostAmount);
            ExpectedUnitPrice := CurrencyExchRate.ExchangeAmtFCYToFCY(UsageDataBilling."Charge End Date", UsageDataGenericImport.Currency, UsageDataBilling."Currency Code", ExpectedUnitPrice);
            ExpectedAmount := CurrencyExchRate.ExchangeAmtFCYToFCY(UsageDataBilling."Charge End Date", UsageDataGenericImport.Currency, UsageDataBilling."Currency Code", ExpectedAmount);
        end;
        UsageDataBilling.TestField("Unit Cost", Round(ExpectedUnitCost, BillingCurrency."Unit-Amount Rounding Precision"));
        UsageDataBilling.TestField("Cost Amount", Round(ExpectedCostAmount, BillingCurrency."Amount Rounding Precision"));
        UsageDataBilling.TestField("Unit Price", Round(ExpectedUnitPrice, BillingCurrency."Unit-Amount Rounding Precision"));
        UsageDataBilling.TestField(Amount, Round(ExpectedAmount, BillingCurrency."Amount Rounding Precision"));

        // Verify the billing record is linked to the correct subscription line and contract
        UsageDataBilling.TestField("Subscription Header No.", ExpectedSubscriptionLine."Subscription Header No.");
        UsageDataBilling.TestField(Partner, ExpectedSubscriptionLine.Partner);
        UsageDataBilling.TestField("Subscription Contract No.", ExpectedSubscriptionLine."Subscription Contract No.");
        UsageDataBilling.TestField("Subscription Contract Line No.", ExpectedSubscriptionLine."Subscription Contract Line No.");
        UsageDataBilling.TestField("Subscription Line Entry No.", ExpectedSubscriptionLine."Entry No.");
        UsageDataBilling.TestField("Usage Base Pricing", ExpectedSubscriptionLine."Usage Based Pricing");
        UsageDataBilling.TestField("Pricing Unit Cost Surcharge %", ExpectedSubscriptionLine."Pricing Unit Cost Surcharge %");
    end;

    [Test]
    [HandlerFunctions('MessageHandler,CreateCustomerBillingDocumentPageHandler')]
    procedure UsageEntryCrossingBillingRhythmIsBilledInOneBillingLine()
    var
        CustomerBillingLine: Record "Billing Line";
        CrossingChargeEndDate: Date;
        PeriodStartDate: Date;
    begin
        // [AI Test]
        // [SCENARIO 648576] A usage entry that starts inside the billing rhythm but ends after it is billed within a single billing line

        // [GIVEN] Three usage entries where the last one crosses the monthly rhythm boundary
        Initialize();

        // [WHEN] The usage data is processed and the customer invoice is created
        SetupUsageDataWithEntryCrossingBillingRhythm(PeriodStartDate, CrossingChargeEndDate);

        // [THEN] One billing line covers the whole usage period, stretched to the charge end date of the crossing entry
        FilterCustomerBillingLinesOnSubscription(CustomerBillingLine);
        Assert.RecordCount(CustomerBillingLine, 1);
        CustomerBillingLine.FindFirst();
        Assert.AreEqual(PeriodStartDate, CustomerBillingLine."Billing from", BillingLineStartDateLbl);
        Assert.AreEqual(CrossingChargeEndDate, CustomerBillingLine."Billing to", BillingLineStretchedEndDateLbl);
    end;

    [Test]
    [HandlerFunctions('MessageHandler,CreateCustomerBillingDocumentPageHandler')]
    procedure BillingLineAmountMatchesUsageDataWhenEntryCrossesPeriod()
    var
        CustomerBillingLine: Record "Billing Line";
        UsageDataBilling: Record "Usage Data Billing";
        CrossingChargeEndDate: Date;
        PeriodStartDate: Date;
    begin
        // [AI Test]
        // [SCENARIO 648576] No usage amount is lost when a usage entry crosses the billing rhythm boundary

        // [GIVEN] Three usage entries where the last one crosses the monthly rhythm boundary
        Initialize();

        // [WHEN] The usage data is processed and the customer invoice is created
        SetupUsageDataWithEntryCrossingBillingRhythm(PeriodStartDate, CrossingChargeEndDate);

        // [THEN] The billing lines add up to the total of the usage data billing
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer);
        UsageDataBilling.CalcSums(Amount);
        FilterCustomerBillingLinesOnSubscription(CustomerBillingLine);
        CustomerBillingLine.CalcSums(Amount);
        Assert.AreEqual(
            Round(UsageDataBilling.Amount, Currency."Amount Rounding Precision"),
            Round(CustomerBillingLine.Amount, Currency."Amount Rounding Precision"),
            BillingLineAmountMismatchLbl);
    end;

    [Test]
    [HandlerFunctions('MessageHandler,CreateCustomerBillingDocumentPageHandler')]
    procedure AllUsageDataEntriesLinkToSameBillingLineWhenEntryCrossesPeriod()
    var
        CustomerBillingLine: Record "Billing Line";
        UsageDataBilling: Record "Usage Data Billing";
        CrossingChargeEndDate: Date;
        PeriodStartDate: Date;
        BillingLineEntryNo: Integer;
    begin
        // [AI Test]
        // [SCENARIO 648576] Every usage entry is linked to the billing line it was billed in, also when it crosses the rhythm boundary

        // [GIVEN] Three usage entries where the last one crosses the monthly rhythm boundary
        Initialize();

        // [WHEN] The usage data is processed and the customer invoice is created
        SetupUsageDataWithEntryCrossingBillingRhythm(PeriodStartDate, CrossingChargeEndDate);

        // [THEN] All usage data billing entries point to the single billing line
        FilterCustomerBillingLinesOnSubscription(CustomerBillingLine);
        CustomerBillingLine.FindFirst();
        BillingLineEntryNo := CustomerBillingLine."Entry No.";

        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer);
        UsageDataBilling.FindSet();
        repeat
            Assert.AreEqual(BillingLineEntryNo, UsageDataBilling."Billing Line Entry No.", BillingLineNotLinkedToUsageDataLbl);
        until UsageDataBilling.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('MessageHandler,CreateCustomerBillingDocumentPageHandler')]
    procedure UsageEntryInsideBillingRhythmKeepsRhythmBillingToDate()
    var
        CustomerBillingLine: Record "Billing Line";
        PeriodStartDate: Date;
        SupplierSubscriptionID: Text;
    begin
        // [AI Test]
        // [SCENARIO 648576] The billing period is not stretched when all usage entries end inside the billing rhythm

        // [GIVEN] Three usage entries that all end within the first monthly rhythm period
        Initialize();
        SetupUsageBasedCustomerContractForMonthlyRhythm(PeriodStartDate, SupplierSubscriptionID);
        AddUsageDataGenericImportForChargePeriod(SupplierSubscriptionID, PeriodStartDate, PeriodStartDate + 17);
        AddUsageDataGenericImportForChargePeriod(SupplierSubscriptionID, PeriodStartDate + 11, PeriodStartDate + 17);
        AddUsageDataGenericImportForChargePeriod(SupplierSubscriptionID, PeriodStartDate + 18, CalcDate('<CM>', PeriodStartDate));

        // [WHEN] The usage data is processed and the customer invoice is created
        ProcessUsageDataAndCreateCustomerInvoice();

        // [THEN] One billing line ends at the rhythm period end
        FilterCustomerBillingLinesOnSubscription(CustomerBillingLine);
        Assert.RecordCount(CustomerBillingLine, 1);
        CustomerBillingLine.FindFirst();
        Assert.AreEqual(PeriodStartDate, CustomerBillingLine."Billing from", BillingLineStartDateLbl);
        Assert.AreEqual(CalcDate('<CM>', PeriodStartDate), CustomerBillingLine."Billing to", BillingLineRhythmEndDateLbl);
    end;

    [Test]
    [HandlerFunctions('MessageHandler,CreateCustomerBillingDocumentPageHandler')]
    procedure RhythmAlignedUsageEntriesCreateOneBillingLinePerPeriod()
    var
        CustomerBillingLine: Record "Billing Line";
        PeriodStartDate: Date;
        SecondPeriodStartDate: Date;
        SupplierSubscriptionID: Text;
    begin
        // [AI Test]
        // [SCENARIO 648576] Usage entries aligned to the billing rhythm are still billed in one billing line per period

        // [GIVEN] Two usage entries, each covering exactly one monthly rhythm period
        Initialize();
        SetupUsageBasedCustomerContractForMonthlyRhythm(PeriodStartDate, SupplierSubscriptionID);
        SecondPeriodStartDate := CalcDate('<1M>', PeriodStartDate);
        AddUsageDataGenericImportForChargePeriod(SupplierSubscriptionID, PeriodStartDate, CalcDate('<CM>', PeriodStartDate));
        AddUsageDataGenericImportForChargePeriod(SupplierSubscriptionID, SecondPeriodStartDate, CalcDate('<CM>', SecondPeriodStartDate));

        // [WHEN] The usage data is processed and the customer invoice is created
        ProcessUsageDataAndCreateCustomerInvoice();

        // [THEN] Two billing lines are created with unchanged rhythm periods
        FilterCustomerBillingLinesOnSubscription(CustomerBillingLine);
        Assert.RecordCount(CustomerBillingLine, 2);
        CustomerBillingLine.FindFirst();
        Assert.AreEqual(PeriodStartDate, CustomerBillingLine."Billing from", FirstBillingLineStartDateLbl);
        Assert.AreEqual(CalcDate('<CM>', PeriodStartDate), CustomerBillingLine."Billing to", FirstBillingLineEndDateLbl);
        CustomerBillingLine.FindLast();
        Assert.AreEqual(SecondPeriodStartDate, CustomerBillingLine."Billing from", SecondBillingLineStartDateLbl);
        Assert.AreEqual(CalcDate('<CM>', SecondPeriodStartDate), CustomerBillingLine."Billing to", SecondBillingLineEndDateLbl);
    end;

    [Test]
    [HandlerFunctions('MessageHandler,CreateCustomerBillingDocumentPageHandler')]
    procedure UsageBasedBillingPeriodCanBeLimitedBySubscriber()
    var
        CustomerBillingLine: Record "Billing Line";
        PeriodStartDate: Date;
        SecondPeriodStartDate: Date;
        SupplierSubscriptionID: Text;
    begin
        // [SCENARIO] A subscriber can change the billing period derived from the open usage data of a usage-based Subscription Line

        // [GIVEN] Two usage entries, each covering one monthly rhythm period
        Initialize();
        SetupUsageBasedCustomerContractForMonthlyRhythm(PeriodStartDate, SupplierSubscriptionID);
        SecondPeriodStartDate := CalcDate('<1M>', PeriodStartDate);
        AddUsageDataGenericImportForChargePeriod(SupplierSubscriptionID, PeriodStartDate, CalcDate('<CM>', PeriodStartDate));
        AddUsageDataGenericImportForChargePeriod(SupplierSubscriptionID, SecondPeriodStartDate, CalcDate('<CM>', SecondPeriodStartDate));

        // [GIVEN] A subscriber that limits the billing period to the month of its start
        LimitUsageBasedBillingPeriodToFirstMonth := true;

        // [WHEN] The usage data is processed and the customer invoice is created
        BindSubscription(this);
        ProcessUsageDataAndCreateCustomerInvoice();
        UnbindSubscription(this);

        // [THEN] Only one billing line is created, covering the first month
        FilterCustomerBillingLinesOnSubscription(CustomerBillingLine);
        Assert.RecordCount(CustomerBillingLine, 1);
        CustomerBillingLine.FindFirst();
        Assert.AreEqual(PeriodStartDate, CustomerBillingLine."Billing from", FirstBillingLineStartDateLbl);
        Assert.AreEqual(CalcDate('<CM>', PeriodStartDate), CustomerBillingLine."Billing to", FirstBillingLineEndDateLbl);
    end;

    [Test]
    [HandlerFunctions('MessageHandler,CreateCustomerBillingDocumentPageHandler')]
    procedure NoOverlappingBillingLineCreatedAfterStretchedBillingPeriod()
    var
        CustomerBillingLine: Record "Billing Line";
        CustomerSubscriptionLine: Record "Subscription Line";
        CrossingChargeEndDate: Date;
        PeriodStartDate: Date;
    begin
        // [AI Test]
        // [SCENARIO 648576] The period following a stretched billing period starts after it instead of at the rhythm boundary

        // [GIVEN] Three usage entries where the last one crosses the monthly rhythm boundary
        Initialize();

        // [WHEN] The usage data is processed and the customer invoice is created
        SetupUsageDataWithEntryCrossingBillingRhythm(PeriodStartDate, CrossingChargeEndDate);

        // [THEN] No billing line starts at the rhythm boundary that the stretched billing line covers
        FilterCustomerBillingLinesOnSubscription(CustomerBillingLine);
        CustomerBillingLine.SetRange("Billing from", CalcDate('<CM>', PeriodStartDate) + 1);
        Assert.RecordIsEmpty(CustomerBillingLine);

        // [THEN] The Subscription Line continues after the stretched billing period
        FindCustomerSubscriptionLine(CustomerSubscriptionLine, SubscriptionHeader."No.");
        Assert.AreEqual(CrossingChargeEndDate + 1, CustomerSubscriptionLine."Next Billing Date", NextBillingDateLbl);
    end;

    [Test]
    [HandlerFunctions('MessageHandler,CreateCustomerBillingDocumentPageHandler')]
    procedure ChainedCrossingUsageEntriesAreBilledInOneBillingLine()
    var
        CustomerBillingLine: Record "Billing Line";
        UsageDataBilling: Record "Usage Data Billing";
        PeriodStartDate: Date;
        FirstCrossingChargeEndDate: Date;
        SecondCrossingChargeEndDate: Date;
        SupplierSubscriptionID: Text;
    begin
        // [AI Test]
        // [SCENARIO 648576] Multiple chained crossing usage entries extend the billing line to cover all chained entries in a single billing line

        // [GIVEN] Three usage entries where each subsequent entry starts before the previous one ends but extends past its end date
        Initialize();
        SetupUsageBasedCustomerContractForMonthlyRhythm(PeriodStartDate, SupplierSubscriptionID);
        FirstCrossingChargeEndDate := CalcDate('<1M>', PeriodStartDate) + 10;
        SecondCrossingChargeEndDate := CalcDate('<2M>', PeriodStartDate) + 10;
        AddUsageDataGenericImportForChargePeriod(SupplierSubscriptionID, PeriodStartDate, PeriodStartDate + 17);
        AddUsageDataGenericImportForChargePeriod(SupplierSubscriptionID, PeriodStartDate + 18, FirstCrossingChargeEndDate);
        AddUsageDataGenericImportForChargePeriod(SupplierSubscriptionID, FirstCrossingChargeEndDate - 5, SecondCrossingChargeEndDate);

        // [WHEN] The usage data is processed and the customer invoice is created
        ProcessUsageDataAndCreateCustomerInvoice();

        // [THEN] One billing line covers the whole chained usage period, stretched to the second crossing entry's charge end date
        FilterCustomerBillingLinesOnSubscription(CustomerBillingLine);
        Assert.RecordCount(CustomerBillingLine, 1);
        CustomerBillingLine.FindFirst();
        Assert.AreEqual(PeriodStartDate, CustomerBillingLine."Billing from", BillingLineStartDateLbl);
        Assert.AreEqual(SecondCrossingChargeEndDate, CustomerBillingLine."Billing to", BillingLineStretchedEndDateLbl);

        // [THEN] Total amount matches
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer);
        UsageDataBilling.CalcSums(Amount);
        CustomerBillingLine.CalcSums(Amount);
        Assert.AreEqual(
            Round(UsageDataBilling.Amount, Currency."Amount Rounding Precision"),
            Round(CustomerBillingLine.Amount, Currency."Amount Rounding Precision"),
            BillingLineAmountMismatchLbl);
    end;

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Usage Based Billing Test");
        ResetAll();

        if IsInitialized then
            exit;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Usage Based Billing Test");
        LibraryERMCountryData.UpdatePurchasesPayablesSetup();
        LibraryERMCountryData.UpdateSalesReceivablesSetup();
        LibraryERMCountryData.UpdateGeneralLedgerSetup();
        LibraryERMCountryData.UpdateJournalTemplMandatory(false);
        ContractTestLibrary.InitSourceCodeSetup();
        IsInitialized := true;
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Usage Based Billing Test");
    end;

    local procedure ResetAll()
    begin
        ClearAll();
        Currency.InitRoundingPrecision();
        UsageBasedBTestLibrary.DeleteAllUsageBasedRecords();
        BillingLine.Reset();
        BillingLine.DeleteAll(false);
    end;

    local procedure AddUsageDataBillingForChargePeriod(var NewUsageDataBilling: Record "Usage Data Billing"; SourceUsageDataBilling: Record "Usage Data Billing"; ChargeStartDate: Date; ChargeEndDate: Date)
    begin
        NewUsageDataBilling := SourceUsageDataBilling;
        NewUsageDataBilling."Entry No." := 0;
        NewUsageDataBilling."Charge Start Date" := ChargeStartDate;
        NewUsageDataBilling."Charge End Date" := ChargeEndDate;
        NewUsageDataBilling."Billing Line Entry No." := 0;
        NewUsageDataBilling.Insert(false);
    end;

    local procedure CheckIfCustomerSupplierReferencesAreIsCreated(CustomerID: Text[80])
    begin
        UsageDataSupplierReference.FilterUsageDataSupplierReference(UsageDataImport."Supplier No.", CustomerID, Enum::"Usage Data Reference Type"::Customer);
        UsageDataSupplierReference.FindFirst();
    end;

    local procedure CheckIfProductSupplierReferencesAreIsCreated(ProductID: Text[80])
    begin
        UsageDataSupplierReference.FilterUsageDataSupplierReference(UsageDataImport."Supplier No.", ProductID, Enum::"Usage Data Reference Type"::Product);
        UsageDataSupplierReference.FindFirst();
    end;

    local procedure CheckIfPurchaseDocumentsHaveBeenCreated()
    begin
        if BillingLine.FindSet() then
            repeat
                BillingLine.TestField("Document Type", Enum::"Rec. Billing Document Type"::Invoice);
                BillingLine.TestField("Document No.");
                SubscriptionLine.Get(BillingLine."Subscription Line Entry No.");
                SubscriptionLine.TestField("Usage Based Billing");
                SubscriptionLine.TestField("Supplier Reference Entry No.");

                PurchaseHeader.Get(Enum::"Purchase Document Type"::Invoice, BillingLine."Document No.");
                PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
                PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
                PurchaseLine.SetFilter("Recurring Billing from", '>=%1', BillingLine."Billing from");
                PurchaseLine.SetFilter("Recurring Billing to", '<=%1', BillingLine."Billing to");
                Assert.RecordCount(PurchaseLine, 1);
                TestIfRelatedUsageDataBillingIsUpdated("Service Partner"::Vendor, UsageBasedDocTypeConverter.ConvertPurchaseDocTypeToUsageBasedBillingDocType(PurchaseHeader."Document Type"), PurchaseHeader."No.", true, BillingLine."Entry No.");
                PurchaseLine.FindFirst();
                TestIfInvoicesMatchesUsageData("Service Partner"::Vendor, PurchaseLine."Line Amount", PurchaseLine."Document No.");
            until BillingLine.Next() = 0;
    end;

    local procedure CheckIfSalesDocumentsHaveBeenCreated()
    begin
        BillingLine.FindSet();
        repeat
            BillingLine.TestField("Document Type", Enum::"Rec. Billing Document Type"::Invoice);
            BillingLine.TestField("Document No.");
            SubscriptionLine.Get(BillingLine."Subscription Line Entry No.");
            SubscriptionLine.TestField("Usage Based Billing");
            SubscriptionLine.TestField("Supplier Reference Entry No.");

            SalesHeader.Get(Enum::"Sales Document Type"::Invoice, BillingLine."Document No.");
            SalesLine.SetRange("Document Type", SalesHeader."Document Type");
            SalesLine.SetRange("Document No.", SalesHeader."No.");
            SalesLine.SetFilter("Recurring Billing from", '>=%1', BillingLine."Billing from");
            SalesLine.SetFilter("Recurring Billing to", '<=%1', BillingLine."Billing to");
            Assert.RecordCount(SalesLine, 1);
            TestIfRelatedUsageDataBillingIsUpdated("Service Partner"::Customer, UsageBasedDocTypeConverter.ConvertSalesDocTypeToUsageBasedBillingDocType(SalesHeader."Document Type"), SalesHeader."No.", true, BillingLine."Entry No.");
            SalesLine.FindFirst();
            TestIfInvoicesMatchesUsageData("Service Partner"::Customer, SalesLine."Line Amount", SalesLine."Document No.");
        until BillingLine.Next() = 0;
    end;

    local procedure CheckIfServiceCommitmentRemains(UsageDataBilling: Record "Usage Data Billing")
    begin
        SubscriptionLine.Reset();
        SubscriptionLine.SetRange("Subscription Header No.", UsageDataBilling."Subscription Header No.");
        SubscriptionLine.SetRange("Entry No.", UsageDataBilling."Subscription Line Entry No.");
        SubscriptionLine.FindSet();
        repeat
            if SubscriptionLine.Partner = "Service Partner"::Customer then
                SubscriptionLine.TestField(Price, Item."Unit Price")
            else
                SubscriptionLine.TestField(Price, Item."Unit Cost");
        until SubscriptionLine.Next() = 0;
    end;

    local procedure CheckIfSubscriptionSupplierReferencesAreIsCreated(SuppSubscriptionID: Text[80])
    begin
        UsageDataSupplierReference.FilterUsageDataSupplierReference(UsageDataImport."Supplier No.", SuppSubscriptionID, Enum::"Usage Data Reference Type"::Subscription);
        UsageDataSupplierReference.FindFirst();
    end;

    local procedure CheckIfUsageDataCustomerIsCreated(CustomerID: Text[80])
    begin
        UsageDataCustomer.SetRange("Supplier No.", UsageDataImport."Supplier No.");
        UsageDataCustomer.SetRange("Supplier Reference", CustomerID);
        UsageDataCustomer.FindFirst();
    end;

    local procedure CheckIfUsageDataSubscriptionIsCreated(UsageDataGenericImport: Record "Usage Data Generic Import")
    begin
        UsageDataSubscription.FindForSupplierReference(UsageDataImport."Supplier No.", UsageDataGenericImport."Supp. Subscription ID");
        UsageDataSubscription.TestField("Customer ID", UsageDataGenericImport."Customer ID");
        UsageDataSubscription.TestField("Product ID", UsageDataGenericImport."Product ID");
        UsageDataSubscription.TestField("Product Name", UsageDataGenericImport."Product Name");
        UsageDataSubscription.TestField("Unit Type", UsageDataGenericImport.Unit);
        UsageDataSubscription.TestField(Quantity, UsageDataGenericImport.Quantity);
        UsageDataSubscription.TestField("Start Date", UsageDataGenericImport."Supp. Subscription Start Date");
        UsageDataSubscription.TestField("End Date", UsageDataGenericImport."Supp. Subscription End Date");
    end;

    local procedure ConvertDocumentType(DocumentType: Enum "Rec. Billing Document Type"): Enum "Usage Based Billing Doc. Type"
    begin
        UsageBasedDocTypeConverter.ConvertRecurringBillingDocTypeToUsageBasedBillingDocType(DocumentType);
    end;

    local procedure CreateBillingDocumentsFromBillingProposal(PostDocuments: Boolean)
    var
        CreateBillingDocuments: Codeunit "Create Billing Documents";
    begin
        BillingLine.Reset();
        BillingLine.SetRange("Billing Template Code", BillingTemplate.Code);
        CreateBillingDocuments.SetSkipRequestPageSelection(true);
        CreateBillingDocuments.SetDocumentDataFromRequestPage(WorkDate(), WorkDate(), PostDocuments, false);
        CreateBillingDocuments.SetBillingGroupingPerContract(BillingTemplate.Partner);
        CreateBillingDocuments.SetHideProcessingFinishedMessage();
        CreateBillingDocuments.Run(BillingLine);
    end;

    local procedure CreateBillingProposalForPartner(ServicePartner: Enum "Service Partner"; BillingDate: Date)
    var
        ContractFilter: Text;
    begin
        case ServicePartner of
            ServicePartner::Customer:
                begin
                    CustomerContract.SetRange("No.", CustomerContract."No.");
                    ContractFilter := CustomerContract.GetView();
                end;
            ServicePartner::Vendor:
                begin
                    VendorContract.SetRange("No.", VendorContract."No.");
                    ContractFilter := VendorContract.GetView();
                end;
        end;
        ContractTestLibrary.CreateRecurringBillingTemplate(BillingTemplate, '<CM>', '', ContractFilter, ServicePartner);
        ContractTestLibrary.CreateBillingProposal(BillingTemplate, ServicePartner, BillingDate, 0D);
        BillingLine.Reset();
        BillingLine.SetRange("Billing Template Code", BillingTemplate.Code);
    end;

    local procedure CreateBillingProposalForSimpleCustomerContract()
    begin
        ContractTestLibrary.InitContractsApp();
        CustomerContract.SetRange("No.", CustomerContract."No.");
        ContractTestLibrary.CreateRecurringBillingTemplate(BillingTemplate, '<2M-CM>', '<8M+CM>', CustomerContract.GetView(), Enum::"Service Partner"::Customer);
        ContractTestLibrary.CreateBillingProposal(BillingTemplate, Enum::"Service Partner"::Customer);
        BillingLine.Reset();
        BillingLine.SetRange("Billing Template Code", BillingTemplate.Code);
        BillingLine.FindLast();
    end;

    local procedure CreateContractInvoicesAndTestProcessedUsageData()
    var
        UsageDataBilling: Record "Usage Data Billing";
        ExpectedInvoiceAmount: Decimal;
    begin
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", "Service Partner"::Customer);
        UsageDataBilling.CalcSums(Amount);
        ExpectedInvoiceAmount := UsageDataBilling.Amount;
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);

        UsageDataBilling.FindFirst();

        CheckIfServiceCommitmentRemains(UsageDataBilling);

        BillingLine.FilterBillingLineOnContractLine(UsageDataBilling.Partner, UsageDataBilling."Subscription Contract No.", UsageDataBilling."Subscription Contract Line No.");
        BillingLine.CalcSums(Amount);
        Assert.AreEqual(Round(BillingLine.Amount, Currency."Unit-Amount Rounding Precision"), ExpectedInvoiceAmount, 'Billing lines where not created properly');
    end;

    local procedure CreateContractInvoiceFromUsageDataImportForPricingType(UsageBasedPricing: Enum "Usage Based Pricing")
    begin
        Initialize();
        CreateUsageDataBilling(UsageBasedPricing, LibraryRandom.RandDec(10, 2));
        PostDocument := false;
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);
        CheckIfSalesDocumentsHaveBeenCreated();
    end;

    local procedure CreateCustomerContractAndAssignServiceCommitments()
    var
        ContractType: Record "Subscription Contract Type";
        TempSubscriptionLine: Record "Subscription Line" temporary;
    begin
        ContractTestLibrary.CreateCustomerContract(CustomerContract, Customer."No.");
        ContractTestLibrary.CreateContractTypeAllowingDiffCurrency(ContractType);
        CustomerContract."Contract Type" := ContractType.Code;
        CustomerContract.Modify(false);
        ContractTestLibrary.FillTempServiceCommitment(TempSubscriptionLine, SubscriptionHeader, CustomerContract);
        CustomerContract.CreateCustomerContractLinesFromServiceCommitments(TempSubscriptionLine);
        CustomerContractLine.SetRange("Subscription Contract No.", CustomerContract."No.");
        CustomerContractLine.FindLast();
        ContractTestLibrary.SetGeneralPostingSetup(Customer."Gen. Bus. Posting Group", Item."Gen. Prod. Posting Group", false, Enum::"Service Partner"::Customer);
    end;

    local procedure CreateRecurringBillingTemplateSetupForCustomerContract(DateFormula1Txt: Text; DateFormula2Txt: Text; FilterText: Text)
    begin
        ContractTestLibrary.CreateRecurringBillingTemplate(BillingTemplate, DateFormula1Txt, DateFormula2Txt, FilterText, Enum::"Service Partner"::Customer);
    end;

    local procedure CreateSubscriptionItemWithPrices(UnitPrice: Decimal; UnitCost: Decimal)
    begin
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item");
        Item."Unit Price" := UnitPrice;
        Item."Unit Cost" := UnitCost;
        Item.Modify(false);
    end;

    local procedure CreateServiceObjectWithServiceCommitments(CustomerNo: Code[20]; ServiceAndCalculationStartDate: Date)
    begin
        CreateSubscriptionItemWithPrices(LibraryRandom.RandDec(1000, 2), LibraryRandom.RandDec(1000, 2));
        SetupItemWithMultipleServiceCommitmentPackages();
        ContractTestLibrary.CreateServiceObjectForItem(SubscriptionHeader, Item."No.");
        SubscriptionHeader.InsertServiceCommitmentsFromStandardServCommPackages(ServiceAndCalculationStartDate);
        SubscriptionHeader."End-User Customer No." := CustomerNo;
        SubscriptionHeader.Modify(false);
    end;

    local procedure CreateUsageDataBilling(UsageBasedPricing: Enum "Usage Based Pricing"; Quantity: Decimal)
    begin
        CreateUsageDataBilling(UsageBasedPricing, WorkDate(), CalcDate('<CM>', WorkDate()), WorkDate(), CalcDate('<CM>', WorkDate()), Quantity);
    end;

    local procedure CreateUsageDataBilling(UsageBasedPricing: Enum "Usage Based Pricing"; BillingPeriodStartingDate: Date; BillingPeriodEndingDate: Date; SubscriptionStartingDate: Date; SubscriptionEndingDate: Date; Quantity: Decimal)
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
    begin
        SetupUsageDataForProcessingToGenericImport(BillingPeriodStartingDate, BillingPeriodEndingDate, SubscriptionStartingDate, SubscriptionEndingDate, Quantity);
        SetupDataExchangeDefinition();
        SetupServiceObjectAndContracts(SubscriptionStartingDate);
        UsageBasedBTestLibrary.ConnectDataExchDefinitionToUsageDataGenericSettings(DataExchDef.Code, GenericImportSettings);
        ProcessUsageDataImport(Enum::"Processing Step"::"Create Imported Lines");
        ProcessUsageDataImport(Enum::"Processing Step"::"Process Imported Lines");

        // Error is expected because Usage data subscription is created in this step - linking with Subscription Line is second step
        // Therefore Processing needs to be performed twice - refer to AB2070
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindFirst();
        PrepareServiceCommitmentAndUsageDataGenericImportForUsageBilling(UsageDataGenericImport, UsageBasedPricing);
        Codeunit.Run(Codeunit::"Import And Process Usage Data", UsageDataImport);
        UsageDataImport.SetRecFilter();
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Create Usage Data Billing");
    end;

    local procedure CreateUsageDataBillingWithCurrencyMismatch(UsageBasedPricing: Enum "Usage Based Pricing"; Quantity: Decimal)
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
    begin
        // Usage data is imported without a currency code, while the contracts use the currency of the Customer/Vendor
        SetupUsageDataForProcessingToGenericImport(WorkDate(), CalcDate('<CM>', WorkDate()), WorkDate(), CalcDate('<CM>', WorkDate()), Quantity, false);
        SetupDataExchangeDefinition();
        SetupServiceObjectAndContracts(WorkDate());
        DisallowDifferentCurrencyInUsageDataForContracts();
        UsageBasedBTestLibrary.ConnectDataExchDefinitionToUsageDataGenericSettings(DataExchDef.Code, GenericImportSettings);
        ProcessUsageDataImport(Enum::"Processing Step"::"Create Imported Lines");
        ProcessUsageDataImport(Enum::"Processing Step"::"Process Imported Lines");

        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindFirst();
        PrepareServiceCommitmentAndUsageDataGenericImportForUsageBilling(UsageDataGenericImport, UsageBasedPricing);
        Codeunit.Run(Codeunit::"Import And Process Usage Data", UsageDataImport);
        UsageDataImport.SetRecFilter();
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Create Usage Data Billing");
    end;

    local procedure DisallowDifferentCurrencyInUsageDataForContracts()
    var
        ContractType: Record "Subscription Contract Type";
    begin
        ContractType.Get(CustomerContract."Contract Type");
        ContractType."Allow Diff. Curr. in Cust. UD" := false;
        ContractType.Modify(false);

        ContractType.Get(VendorContract."Contract Type");
        ContractType."Allow Diff. Curr. in Vend. UD" := false;
        ContractType.Modify(false);
    end;

    local procedure CreateUsageDataBillingDummyDataFromSubscriptionLine(var NewUsageDataBilling: Record "Usage Data Billing"; UsageDataImportEntryNo: Integer; SourceSubscriptionLine: Record "Subscription Line")
    begin
        SourceSubscriptionLine.SetAutoCalcFields(Quantity);
        NewUsageDataBilling."Entry No." := 0;
        NewUsageDataBilling."Usage Data Import Entry No." := UsageDataImportEntryNo;
        NewUsageDataBilling.Partner := SourceSubscriptionLine.Partner;
        NewUsageDataBilling."Subscription Header No." := SourceSubscriptionLine."Subscription Header No.";
        NewUsageDataBilling."Subscription Line Entry No." := SourceSubscriptionLine."Entry No.";
        NewUsageDataBilling."Subscription Contract No." := SourceSubscriptionLine."Subscription Contract No.";
        NewUsageDataBilling."Subscription Contract Line No." := SourceSubscriptionLine."Subscription Contract Line No.";
        NewUsageDataBilling.Quantity := SourceSubscriptionLine.Quantity;
        NewUsageDataBilling."Charge Start Date" := WorkDate();
        NewUsageDataBilling."Charge End Date" := CalcDate('<CM>', WorkDate());
        NewUsageDataBilling.Insert(true);
    end;

    local procedure CreateVendorContractAndAssignServiceCommitments()
    var
        ContractType: Record "Subscription Contract Type";
        TempSubscriptionLine: Record "Subscription Line" temporary;
    begin
        ContractTestLibrary.CreateVendor(Vendor);
        ContractTestLibrary.CreateVendorContract(VendorContract, Vendor."No.");
        ContractTestLibrary.CreateContractTypeAllowingDiffCurrency(ContractType);
        VendorContract."Contract Type" := ContractType.Code;
        VendorContract.Modify(false);
        ContractTestLibrary.FillTempServiceCommitmentForVendor(TempSubscriptionLine, SubscriptionHeader, VendorContract);
        VendorContract.CreateVendorContractLinesFromServiceCommitments(TempSubscriptionLine);
        VendorContractLine.SetRange("Subscription Contract No.", VendorContract."No.");
        VendorContractLine.FindLast();
        ContractTestLibrary.SetGeneralPostingSetup(Vendor."Gen. Bus. Posting Group", Item."Gen. Prod. Posting Group", false, Enum::"Service Partner"::Vendor);
    end;

    local procedure FilterUsageDataBillingOnUsageDataImport(var UsageDataBilling: Record "Usage Data Billing"; UsageDataImportEntryNo: Integer)
    begin
        UsageDataBilling.Reset();
        UsageDataBilling.SetRange("Usage Data Import Entry No.", UsageDataImportEntryNo);
    end;

    local procedure FilterUsageDataBillingOnUsageDataImport(var UsageDataBilling: Record "Usage Data Billing"; UsageDataImportEntryNo: Integer; ServicePartner: Enum "Service Partner")
    begin
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImportEntryNo);
        UsageDataBilling.SetRange(Partner, ServicePartner);
    end;

    local procedure FilterUsageDataBillingOnUsageDataImport(var UsageDataBilling: Record "Usage Data Billing"; UsageDataImportEntryNo: Integer; ServicePartner: Enum "Service Partner"; UsageBasedBillingDocType: Enum "Usage Based Billing Doc. Type")
    begin
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImportEntryNo, ServicePartner);
        UsageDataBilling.SetRange("Document Type", UsageBasedBillingDocType);
    end;

    local procedure FindCustomerSubscriptionLine(var FoundSubscriptionLine: Record "Subscription Line"; SubscriptionHeaderNo: Code[20])
    begin
        FoundSubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeaderNo);
        FoundSubscriptionLine.SetRange(Partner, "Service Partner"::Customer);
        FoundSubscriptionLine.FindFirst();
    end;

    local procedure FindCustomerUsageDataBilling(var UsageDataBilling: Record "Usage Data Billing"; UsageDataImportEntryNo: Integer)
    begin
        UsageDataBilling.SetRange("Usage Data Import Entry No.", UsageDataImportEntryNo);
        UsageDataBilling.SetRange(Partner, "Service Partner"::Customer);
        UsageDataBilling.FindFirst();
    end;

    local procedure FindUsageDataGenericImport(var UsageDataGenericImport: Record "Usage Data Generic Import"; UsageDataImportEntryNo: Integer)
    begin
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImportEntryNo);
        UsageDataGenericImport.FindFirst();
    end;

    local procedure FindVendorSubscriptionLine(var FoundSubscriptionLine: Record "Subscription Line")
    begin
        FoundSubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        FoundSubscriptionLine.SetRange(Partner, "Service Partner"::Vendor);
        FoundSubscriptionLine.FindFirst();
    end;

    local procedure GetBillingEntryNo(BillingDocumentType: Enum "Rec. Billing Document Type"; ServicePartner: Enum "Service Partner"; DocumentNo: Code[20]; ContractNo: Code[20]; ContractLineNo: Integer): Integer
    begin
        BillingLine.FilterBillingLineOnContractLine(ServicePartner, ContractNo, ContractLineNo);
        BillingLine.SetRange("Document Type", BillingDocumentType);
        BillingLine.SetRange("Document No.", DocumentNo);
        if BillingLine.FindLast() then
            exit(BillingLine."Entry No.")
        else
            exit(0);
    end;

    local procedure MockBillingLine(var NewBillingLine: Record "Billing Line"; Partner: Enum "Service Partner"; DocumentType: Enum "Rec. Billing Document Type")
    begin
        NewBillingLine.Init();
        NewBillingLine."User ID" := CopyStr(UserId(), 1, MaxStrLen(NewBillingLine."User ID"));
        NewBillingLine."Entry No." := 0;
        NewBillingLine.Partner := Partner;
        NewBillingLine."Document Type" := DocumentType;
        NewBillingLine."Document No." := CopyStr(LibraryRandom.RandText(MaxStrLen(Item.Description)), 1, 20);
        NewBillingLine.Insert(false);
    end;

    local procedure MockBillingLineArchive(var NewBillingLineArchive: Record "Billing Line Archive"; Partner: Enum "Service Partner"; DocumentType: Enum "Rec. Billing Document Type")
    begin
        NewBillingLineArchive.Init();
        NewBillingLineArchive.Partner := Partner;
        NewBillingLineArchive."Document Type" := DocumentType;
        NewBillingLineArchive."Document No." := CopyStr(LibraryRandom.RandText(MaxStrLen(Item.Description)), 1, 20);
        NewBillingLineArchive.Insert(false);
    end;

    local procedure MockServiceCommitment(var ServiceCommitment2: Record "Subscription Line"; BillingBasePeriod: DateFormula; BillingRhythm: DateFormula; Price: Decimal)
    begin
        ServiceCommitment2.Init();
        ServiceCommitment2."Billing Base Period" := BillingBasePeriod;
        ServiceCommitment2."Billing Rhythm" := BillingRhythm;
        ServiceCommitment2.Price := Price;
    end;

    local procedure MockUsageData(var NewUsageDataBilling: Record "Usage Data Billing"; Partner: Enum "Service Partner"; DocumentType: Enum "Usage Based Billing Doc. Type"; DocumentNo: Code[20])
    begin
        NewUsageDataBilling.Init();
        NewUsageDataBilling.Partner := Partner;
        NewUsageDataBilling."Document Type" := DocumentType;
        NewUsageDataBilling."Document No." := DocumentNo;
        NewUsageDataBilling.Insert(false);
    end;

    local procedure NegateUsageDataBillingAmounts(ServicePartner: Enum "Service Partner") TotalAmount: Decimal
    var
        UsageDataBilling: Record "Usage Data Billing";
    begin
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", ServicePartner);
        UsageDataBilling.FindSet();
        repeat
            UsageDataBilling.Amount := -Abs(UsageDataBilling.Amount);
            UsageDataBilling."Cost Amount" := -Abs(UsageDataBilling."Cost Amount");
            UsageDataBilling.Modify(false);
            if ServicePartner = ServicePartner::Customer then
                TotalAmount += UsageDataBilling.Amount
            else
                TotalAmount += UsageDataBilling."Cost Amount";
        until UsageDataBilling.Next() = 0;
    end;

    local procedure PostPurchaseDocuments()
    var

        UsageDataBilling: Record "Usage Data Billing";
    begin
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.");
        UsageDataBilling.MarkPurchaseHeaderFromUsageDataBilling(UsageDataBilling, PurchaseHeader);
        PurchaseHeader.FindSet();
        repeat
            PurchaseHeader.Validate("Vendor Invoice No.", LibraryUtility.GenerateGUID());
            PurchaseHeader.Modify(false);
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        until PurchaseHeader.Next() = 0;
    end;

    local procedure PrepareServiceCommitmentAndUsageDataGenericImportForUsageBilling(UsageDataGenericImport: Record "Usage Data Generic Import"; UsageBasedPricing: Enum "Usage Based Pricing")
    begin
        PrepareServiceCommitmentAndUsageDataGenericImportForUsageBilling(UsageDataGenericImport, UsageBasedPricing, '', '');
    end;

    local procedure PrepareServiceCommitmentAndUsageDataGenericImportForUsageBilling(UsageDataGenericImport: Record "Usage Data Generic Import"; UsageBasedPricing: Enum "Usage Based Pricing"; BillingBasePeriod: Text; BillingRhythm: Text)
    begin
        PrepareServiceCommitmentAndUsageDataGenericImportForUsageBilling(UsageDataGenericImport, UsageBasedPricing, BillingBasePeriod, BillingRhythm, 0D);
    end;

    local procedure PrepareServiceCommitmentAndUsageDataGenericImportForUsageBilling(UsageDataGenericImport: Record "Usage Data Generic Import"; UsageBasedPricing: Enum "Usage Based Pricing"; BillingBasePeriod: Text; BillingRhythm: Text; ServiceStartDate: Date)
    begin
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        SubscriptionLine.FindSet();
        repeat
            SubscriptionLine."Usage Based Pricing" := UsageBasedPricing;
            if ServiceStartDate <> 0D then
                SubscriptionLine."Subscription Line Start Date" := CalcDate('<-CM>', WorkDate());
            if BillingBasePeriod <> '' then
                Evaluate(SubscriptionLine."Billing Base Period", BillingBasePeriod);
            if BillingRhythm <> '' then
                Evaluate(SubscriptionLine."Billing Rhythm", BillingRhythm);
            UsageDataSupplierReference.FilterUsageDataSupplierReference(UsageDataImport."Supplier No.", UsageDataGenericImport."Supp. Subscription ID", Enum::"Usage Data Reference Type"::Subscription);
            if UsageDataSupplierReference.FindFirst() then
                SubscriptionLine."Supplier Reference Entry No." := UsageDataSupplierReference."Entry No.";
            SubscriptionLine.Modify(false);
            UsageDataGenericImport."Subscription Header No." := SubscriptionHeader."No.";
            UsageDataGenericImport.Modify(false);
        until SubscriptionLine.Next() = 0;
    end;

    local procedure ProcessUsageDataForChargePeriod(ChargeStartDate: Date; ChargeEndDate: Date; Quantity: Decimal; ImportUnitCost: Decimal; ImportUnitPrice: Decimal; UsageBasedPricing: Enum "Usage Based Pricing"; LinePrice: Decimal; LineUnitCost: Decimal)
    begin
        ProcessUsageDataForChargePeriod(ChargeStartDate, ChargeEndDate, Quantity, ImportUnitCost, ImportUnitPrice, UsageBasedPricing, LinePrice, LineUnitCost, 1);
    end;

    local procedure ProcessUsageDataForChargePeriod(ChargeStartDate: Date; ChargeEndDate: Date; Quantity: Decimal; ImportUnitCost: Decimal; ImportUnitPrice: Decimal; UsageBasedPricing: Enum "Usage Based Pricing"; LinePrice: Decimal; LineUnitCost: Decimal; NumberOfImportLines: Integer)
    begin
        ImportUsageDataForChargePeriod(ChargeStartDate, ChargeEndDate, Quantity, ImportUnitCost, ImportUnitPrice, UsageBasedPricing, '<1M>', '<1Y>', LinePrice, LineUnitCost, NumberOfImportLines);
        CreateAndProcessUsageDataBilling();
    end;

    local procedure CreateUsageDataBillingForValidAndNegativeChargePeriod(var InvalidUsageDataBilling: Record "Usage Data Billing"; var ChargeStartDate: Date; var InvalidChargeStartDate: Date; var SubscriptionQuantity: Decimal)
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
    begin
        ChargeStartDate := CalcDate('<-CM>', WorkDate());
        InvalidChargeStartDate := ChargeStartDate + 10;
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);
        SubscriptionHeader.Get(SubscriptionHeader."No.");
        SubscriptionQuantity := SubscriptionHeader.Quantity;
        ImportUsageDataForChargePeriod(ChargeStartDate, CalcDate('<CM>', ChargeStartDate), SubscriptionQuantity + 2, 30, 30, "Usage Based Pricing"::"Usage Quantity", '<1M>', '<1Y>', 7.5, 7.5, 2);
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindLast();
        UsageDataGenericImport."Billing Period Start Date" := InvalidChargeStartDate;
        UsageDataGenericImport."Billing Period End Date" := ChargeStartDate + 5;
        UsageDataGenericImport.Modify(false);
        UsageDataImport.SetRecFilter();
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Create Usage Data Billing");
        InvalidUsageDataBilling.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        InvalidUsageDataBilling.SetRange("Charge Start Date", InvalidChargeStartDate);
        Assert.RecordCount(InvalidUsageDataBilling, 2);
    end;

    local procedure CreateUsageDataBillingForInvalidChargePeriod(ChargeStartDate: Date; ChargeEndDate: Date; var SubscriptionQuantity: Decimal)
    begin
        SetupServiceObjectAndContractsInLCY(ChargeStartDate);
        SubscriptionHeader.Get(SubscriptionHeader."No.");
        SubscriptionQuantity := SubscriptionHeader.Quantity;
        ImportUsageDataForChargePeriod(ChargeStartDate, ChargeEndDate, SubscriptionQuantity + 2, 30, 30, "Usage Based Pricing"::"Usage Quantity", '<1M>', '<1Y>', 7.5, 7.5, 1);
        UsageDataImport.SetRecFilter();
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Create Usage Data Billing");
    end;

    local procedure CreateAndProcessUsageDataBilling()
    begin
        UsageDataImport.SetRecFilter();
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Create Usage Data Billing");
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
    end;

    local procedure ImportUsageDataForChargePeriod(ChargeStartDate: Date; ChargeEndDate: Date; Quantity: Decimal; ImportUnitCost: Decimal; ImportUnitPrice: Decimal; UsageBasedPricing: Enum "Usage Based Pricing"; BillingBasePeriod: Text; BillingRhythm: Text; LinePrice: Decimal; LineUnitCost: Decimal; NumberOfImportLines: Integer)
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
        AdditionalUsageDataGenericImport: Record "Usage Data Generic Import";
        LineNo: Integer;
    begin
        UsageBasedBTestLibrary.CreateUsageDataSupplier(UsageDataSupplier, Enum::"Usage Data Supplier Type"::Generic, ImportUnitPrice <> 0, Enum::"Vendor Invoice Per"::Import);
        UsageBasedBTestLibrary.CreateGenericImportSettings(GenericImportSettings, UsageDataSupplier."No.", true, true);
        UsageBasedBTestLibrary.CreateUsageDataImport(UsageDataImport, UsageDataSupplier."No.");
        UsageBasedBTestLibrary.CreateSimpleUsageDataGenericImport(UsageDataGenericImport, UsageDataImport."Entry No.", SubscriptionHeader."No.", Customer."No.", ImportUnitCost, ChargeStartDate, ChargeEndDate, ChargeStartDate, ChargeEndDate, Quantity);
        if ImportUnitPrice <> 0 then begin
            UsageDataGenericImport.Price := ImportUnitPrice;
            UsageDataGenericImport.Amount := ImportUnitPrice * Quantity;
            UsageDataGenericImport.Modify(false);
        end;
        for LineNo := 2 to NumberOfImportLines do begin
            AdditionalUsageDataGenericImport := UsageDataGenericImport;
            AdditionalUsageDataGenericImport."Entry No." := 0;
            AdditionalUsageDataGenericImport.Insert(false);
        end;
        ProcessUsageDataImport(Enum::"Processing Step"::"Process Imported Lines");
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindFirst();
        PrepareServiceCommitmentAndUsageDataGenericImportForUsageBilling(UsageDataGenericImport, UsageBasedPricing, BillingBasePeriod, BillingRhythm);
        SetSubscriptionLinesPriceAndUnitCost(LinePrice, LineUnitCost);
        Codeunit.Run(Codeunit::"Import And Process Usage Data", UsageDataImport);
    end;

    local procedure ImportUsageDataForDifferentChargeStartDates(ChargeStartDate: Date; ImportMonthlyUnitCost: Decimal; ImportMonthlyUnitPrice: Decimal; UsageBasedPricing: Enum "Usage Based Pricing")
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
    begin
        // Two import lines with the same charge end date: a quantity of 1 for two months and a quantity of 2 for the second month only
        ImportUsageDataForChargePeriod(ChargeStartDate, CalcDate('<1M+CM>', ChargeStartDate), 1, 2 * ImportMonthlyUnitCost, 2 * ImportMonthlyUnitPrice, UsageBasedPricing, '<1M>', '<1Y>', 7.5, 7.5, 2);
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindLast();
        UsageDataGenericImport."Billing Period Start Date" := CalcDate('<1M>', ChargeStartDate);
        UsageDataGenericImport.Quantity := 2;
        UsageDataGenericImport.Cost := ImportMonthlyUnitCost;
        UsageDataGenericImport."Cost Amount" := ImportMonthlyUnitCost * UsageDataGenericImport.Quantity;
        if ImportMonthlyUnitPrice <> 0 then begin
            UsageDataGenericImport.Price := ImportMonthlyUnitPrice;
            UsageDataGenericImport.Amount := ImportMonthlyUnitPrice * UsageDataGenericImport.Quantity;
        end;
        UsageDataGenericImport.Modify(false);
    end;

    local procedure ProcessUsageDataImport(ProcessingStep: Enum "Processing Step")
    begin
        UsageDataImport."Processing Step" := ProcessingStep;
        UsageDataImport.Modify(false);
        Codeunit.Run(Codeunit::"Import And Process Usage Data", UsageDataImport);
    end;

    local procedure ProcessUsageDataWithSimpleGenericImport(BillingPeriodStartDate: Date; BillingPeriodEndDate: Date; SubscriptionStartDate: Date; SubscriptionEndDate: Date; Quantity: Decimal)
    begin
        ProcessUsageDataWithSimpleGenericImport(BillingPeriodStartDate, BillingPeriodEndDate, SubscriptionStartDate, SubscriptionEndDate, Quantity, "Usage Based Pricing"::"Usage Quantity");
    end;

    local procedure ProcessUsageDataWithSimpleGenericImport(BillingPeriodStartDate: Date; BillingPeriodEndDate: Date; SubscriptionStartDate: Date; SubscriptionEndDate: Date; Quantity: Decimal; UsageBasedPricing: Enum "Usage Based Pricing")
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
    begin
        UsageBasedBTestLibrary.CreateUsageDataSupplier(UsageDataSupplier, Enum::"Usage Data Supplier Type"::Generic, false, Enum::"Vendor Invoice Per"::Import);
        UsageBasedBTestLibrary.CreateGenericImportSettings(GenericImportSettings, UsageDataSupplier."No.", true, true);
        UsageBasedBTestLibrary.CreateUsageDataImport(UsageDataImport, UsageDataSupplier."No.");
        UsageBasedBTestLibrary.CreateSimpleUsageDataGenericImport(UsageDataGenericImport, UsageDataImport."Entry No.", SubscriptionHeader."No.", Customer."No.", Item."Unit Cost", BillingPeriodStartDate, BillingPeriodEndDate, SubscriptionStartDate, SubscriptionEndDate, Quantity);
        ProcessUsageDataImport(Enum::"Processing Step"::"Process Imported Lines");
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindFirst();
        PrepareServiceCommitmentAndUsageDataGenericImportForUsageBilling(UsageDataGenericImport, UsageBasedPricing);
        Codeunit.Run(Codeunit::"Import And Process Usage Data", UsageDataImport);

        UsageDataImport.SetRecFilter();
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Create Usage Data Billing");
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
    end;

    local procedure ResetPurchasePostingNoSeriesDateUsage()
    var
        NoSeriesLine: Record "No. Series Line";
    begin
        PurchSetup.Get();
        NoSeriesLine.SetFilter("Series Code", '%1|%2', PurchSetup."Posted Receipt Nos.", PurchSetup."Posted Invoice Nos.");
        NoSeriesLine.ModifyAll("Last Date Used", 0D);
    end;

    local procedure ResetSalesPostingNoSeriesDateUsage()
    var
        NoSeriesLine: Record "No. Series Line";
    begin
        SalesSetup.Get();
        NoSeriesLine.SetFilter("Series Code", '%1|%2', SalesSetup."Posted Shipment Nos.", SalesSetup."Posted Invoice Nos.");
        NoSeriesLine.ModifyAll("Last Date Used", 0D);
    end;

    local procedure ReverseUsageDataBilling(ServicePartner: Enum "Service Partner"): Decimal
    var
        ReversingUsageDataBilling: Record "Usage Data Billing";
        UsageDataBilling: Record "Usage Data Billing";
    begin
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", ServicePartner);
        UsageDataBilling.FindLast();
        ReversingUsageDataBilling := UsageDataBilling;
        UsageDataBilling.CalcSums(Quantity, Amount, "Cost Amount");
        UsageDataBilling.TestField(Quantity);
        ReversingUsageDataBilling."Entry No." := 0;
        ReversingUsageDataBilling.Quantity := -UsageDataBilling.Quantity;
        ReversingUsageDataBilling.Amount := -UsageDataBilling.Amount;
        ReversingUsageDataBilling."Cost Amount" := -UsageDataBilling."Cost Amount";
        ReversingUsageDataBilling.Insert(false);
        exit(ReversingUsageDataBilling.Quantity);
    end;

    local procedure SetSubscriptionLinesPriceAndUnitCost(NewPrice: Decimal; NewUnitCost: Decimal)
    begin
        SubscriptionLine.Reset();
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        SubscriptionLine.FindSet();
        repeat
            SubscriptionLine.Validate("Calculation Base %", 100);
            SubscriptionLine.Validate("Calculation Base Amount", NewPrice);
            SubscriptionLine."Unit Cost" := NewUnitCost;
            SubscriptionLine."Unit Cost (LCY)" := NewUnitCost;
            SubscriptionLine.Modify(false);
        until SubscriptionLine.Next() = 0;
    end;

    local procedure SetupUsageBasedCustomerContractForMonthlyRhythm(var PeriodStartDate: Date; var SupplierSubscriptionID: Text)
    begin
        ContractTestLibrary.InitContractsApp();
        CreateSubscriptionItemWithPrices(LibraryRandom.RandDec(1000, 2), LibraryRandom.RandDec(1000, 2));
        SetupServiceDataForProcessing(Enum::"Usage Based Pricing"::"Usage Quantity", Enum::"Calculation Base Type"::"Item Price", Enum::"Invoicing Via"::Contract,
                                       '1M', '1M', '1M', "Service Partner"::Customer, 100, Item."No.");
        UsageBasedBTestLibrary.CreateUsageDataSupplier(UsageDataSupplier, Enum::"Usage Data Supplier Type"::Generic, false, Enum::"Vendor Invoice Per"::Import);
        UsageBasedBTestLibrary.CreateGenericImportSettings(GenericImportSettings, UsageDataSupplier."No.", true, true);
        UsageBasedBTestLibrary.CreateUsageDataImport(UsageDataImport, UsageDataSupplier."No.");
        PeriodStartDate := CalcDate('<-CM>', WorkDate());
        SupplierSubscriptionID := LibraryRandom.RandText(80);
    end;

    local procedure SetupUsageDataWithEntryCrossingBillingRhythm(var PeriodStartDate: Date; var CrossingChargeEndDate: Date)
    var
        SupplierSubscriptionID: Text;
    begin
        SetupUsageBasedCustomerContractForMonthlyRhythm(PeriodStartDate, SupplierSubscriptionID);
        // The third entry starts in the first rhythm period and ends in the second one
        CrossingChargeEndDate := CalcDate('<1M>', PeriodStartDate) + 17;
        AddUsageDataGenericImportForChargePeriod(SupplierSubscriptionID, PeriodStartDate, PeriodStartDate + 17);
        AddUsageDataGenericImportForChargePeriod(SupplierSubscriptionID, PeriodStartDate + 11, PeriodStartDate + 17);
        AddUsageDataGenericImportForChargePeriod(SupplierSubscriptionID, PeriodStartDate + 18, CrossingChargeEndDate);
        ProcessUsageDataAndCreateCustomerInvoice();
    end;

    local procedure AddUsageDataGenericImportForChargePeriod(SupplierSubscriptionID: Text; ChargeStartDate: Date; ChargeEndDate: Date)
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
    begin
        UsageBasedBTestLibrary.CreateSimpleUsageDataGenericImport(
            UsageDataGenericImport, UsageDataImport."Entry No.", SubscriptionHeader."No.", Customer."No.", Item."Unit Cost",
            ChargeStartDate, ChargeEndDate, ChargeStartDate, ChargeEndDate, LibraryRandom.RandInt(10));
        UsageDataGenericImport."Supp. Subscription ID" := CopyStr(SupplierSubscriptionID, 1, MaxStrLen(UsageDataGenericImport."Supp. Subscription ID"));
        UsageDataGenericImport.Modify(false);
    end;

    local procedure ProcessUsageDataAndCreateCustomerInvoice()
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
    begin
        ProcessUsageDataImport(Enum::"Processing Step"::"Process Imported Lines");

        UsageDataGenericImport.Reset();
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindSet();
        repeat
            PrepareServiceCommitmentAndUsageDataGenericImportForUsageBilling(UsageDataGenericImport, Enum::"Usage Based Pricing"::"Usage Quantity", '1M', '1M', CalcDate('<-CM>', WorkDate()));
        until UsageDataGenericImport.Next() = 0;
        Codeunit.Run(Codeunit::"Import And Process Usage Data", UsageDataImport);

        UsageDataImport.SetRecFilter();
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Create Usage Data Billing");
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        PostDocument := false;
        UsageDataImport.CollectCustomerContractsAndCreateInvoices(UsageDataImport);
    end;

    local procedure FilterCustomerBillingLinesOnSubscription(var CustomerBillingLine: Record "Billing Line")
    begin
        CustomerBillingLine.Reset();
        CustomerBillingLine.SetCurrentKey("Subscription Header No.", "Subscription Line Entry No.", "Billing to");
        CustomerBillingLine.SetRange(Partner, "Service Partner"::Customer);
        CustomerBillingLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
    end;

    local procedure SetupDataExchangeDefinition()
    begin
        UsageBasedBTestLibrary.CreateDataExchDefinition(DataExchDef, FileType::"Variable Text", Enum::"Data Exchange Definition Type"::"Generic Import", FileEncoding::"UTF-8", ColumnSeparator::Semicolon, '', 1);
        UsageBasedBTestLibrary.CreateDataExchDefinitionLine(DataExchLineDef, DataExchDef.Code, RRef);
        UsageBasedBTestLibrary.CreateDataExchColumnDefinition(DataExchColumnDef, DataExchDef.Code, DataExchLineDef.Code, RRef);
        UsageBasedBTestLibrary.CreateDataExchangeMapping(DataExchMapping, DataExchDef.Code, DataExchLineDef.Code, RRef);
        UsageBasedBTestLibrary.CreateDataExchangeFieldMapping(DataExchFieldMapping, DataExchDef.Code, DataExchLineDef.Code, RRef);
    end;

    local procedure SetupItemWithMultipleServiceCommitmentPackages()
    begin
        // Billing rhythm should be the same as in Usage data billing which is in the "Usage Based B. Test Library" set to 1D always (WorkDate()) Ref: CreateOutStreamData
        ContractTestLibrary.CreateServiceCommitmentTemplate(SubPackageLineTemplate);
        Evaluate(SubPackageLineTemplate."Billing Base Period", '1M');
        SubPackageLineTemplate."Calculation Base %" := LibraryRandom.RandDec(100, 2);
        SubPackageLineTemplate."Invoicing via" := Enum::"Invoicing Via"::Contract;
        SubPackageLineTemplate."Calculation Base Type" := "Calculation Base Type"::"Item Price";
        SubPackageLineTemplate."Usage Based Billing" := true;
        SubPackageLineTemplate.Modify(false);
        // Standard Subscription Package with two Subscription Package Lines
        // 1. for Customer
        // 2. for Vendor
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(SubPackageLineTemplate.Code, SubscriptionPackage, SubscriptionPackageLine);
        SubscriptionPackageLine.Partner := Enum::"Service Partner"::Customer;
        Evaluate(SubscriptionPackageLine."Extension Term", '<1Y>');
        Evaluate(SubscriptionPackageLine."Notice Period", '<1M>');
        Evaluate(SubscriptionPackageLine."Initial Term", '<1Y>');
        Evaluate(SubscriptionPackageLine."Billing Rhythm", '<1M>');
        SubscriptionPackageLine.Modify(false);

        ContractTestLibrary.CreateServiceCommitmentPackageLine(SubscriptionPackage.Code, SubPackageLineTemplate.Code, SubscriptionPackageLine);
        SubscriptionPackageLine.Partner := Enum::"Service Partner"::Vendor;
        Evaluate(SubscriptionPackageLine."Extension Term", '<1Y>');
        Evaluate(SubscriptionPackageLine."Notice Period", '<1M>');
        Evaluate(SubscriptionPackageLine."Initial Term", '<1Y>');
        Evaluate(SubscriptionPackageLine."Billing Rhythm", '<1M>');
        SubscriptionPackageLine.Modify(false);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, SubscriptionPackage.Code);
        ItemServCommitmentPackage.Get(Item."No.", SubscriptionPackage.Code);
        ItemServCommitmentPackage.Standard := true;
        ItemServCommitmentPackage.Modify(false);

        // Additional Subscription Package
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(SubPackageLineTemplate.Code, SubscriptionPackage, SubscriptionPackageLine);
        SubscriptionPackageLine.Partner := Enum::"Service Partner"::Customer;
        Evaluate(SubscriptionPackageLine."Extension Term", '<1Y>');
        Evaluate(SubscriptionPackageLine."Notice Period", '<1M>');
        Evaluate(SubscriptionPackageLine."Initial Term", '<1Y>');
        Evaluate(SubscriptionPackageLine."Billing Rhythm", '<1M>');
        SubscriptionPackageLine.Modify(false);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, SubscriptionPackage.Code);
    end;

    local procedure SetupServiceDataForProcessing(UsageBasedPricing: Enum "Usage Based Pricing"; CalculationBaseType: Enum "Calculation Base Type";
                                                                         InvoicingVia: Enum "Invoicing Via";
                                                                         BillingBasePeriod: Text;
                                                                         BillingRhythm: Text;
                                                                         ExtensionTerm: Text;
                                                                         ServicePartner: Enum "Service Partner";
                                                                         CalculationBase: Decimal;
                                                                         ItemNo: Code[20])
    begin
        ContractTestLibrary.CreateServiceCommitmentTemplate(SubPackageLineTemplate);
        SubPackageLineTemplate."Usage Based Billing" := true;
        SubPackageLineTemplate."Usage Based Pricing" := UsageBasedPricing;
        Evaluate(SubPackageLineTemplate."Billing Base Period", '1M');
        SubPackageLineTemplate."Calculation Base %" := LibraryRandom.RandDec(100, 2);
        SubPackageLineTemplate."Invoicing via" := InvoicingVia;
        SubPackageLineTemplate."Calculation Base Type" := CalculationBaseType;
        SubPackageLineTemplate.Modify(false);
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(SubPackageLineTemplate.Code, SubscriptionPackage, SubscriptionPackageLine);
        ContractTestLibrary.UpdateServiceCommitmentPackageLine(SubscriptionPackageLine, BillingBasePeriod, CalculationBase, BillingRhythm, ExtensionTerm, ServicePartner, '');
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, SubscriptionPackage.Code);
        ItemServCommitmentPackage.Get(ItemNo, SubscriptionPackage.Code);
        ItemServCommitmentPackage.Standard := true;
        ItemServCommitmentPackage.Modify(false);

        LibrarySales.CreateCustomer(Customer);
        ContractTestLibrary.CreateServiceObjectForItem(SubscriptionHeader, ItemNo);
        SubscriptionHeader.InsertServiceCommitmentsFromStandardServCommPackages(WorkDate());
        SubscriptionHeader."End-User Customer No." := Customer."No.";
        SubscriptionHeader.Modify(false);
        CreateCustomerContractAndAssignServiceCommitments();
    end;

    local procedure SetupServiceObjectAndContracts(ServiceAndCalculationStartDate: Date)
    begin
        ContractTestLibrary.CreateCustomer(Customer);
        CreateServiceObjectWithServiceCommitments(Customer."No.", ServiceAndCalculationStartDate);
        CreateCustomerContractAndAssignServiceCommitments();
        CreateVendorContractAndAssignServiceCommitments();
    end;

    local procedure SetupServiceObjectAndContractsInCurrency(ServiceAndCalculationStartDate: Date; CurrencyCode: Code[10])
    var
        TempSubscriptionLine: Record "Subscription Line" temporary;
    begin
        ContractTestLibrary.CreateCustomer(Customer, CurrencyCode);
        CreateServiceObjectWithServiceCommitments(Customer."No.", ServiceAndCalculationStartDate);
        CreateCustomerContractAndAssignServiceCommitments();
        ContractTestLibrary.CreateVendor(Vendor, CurrencyCode);
        ContractTestLibrary.CreateVendorContract(VendorContract, Vendor."No.");
        ContractTestLibrary.FillTempServiceCommitmentForVendor(TempSubscriptionLine, SubscriptionHeader, VendorContract);
        VendorContract.CreateVendorContractLinesFromServiceCommitments(TempSubscriptionLine);
    end;

    local procedure SetupServiceObjectAndContractsInLCY(ServiceAndCalculationStartDate: Date)
    begin
        SetupServiceObjectAndContractsInCurrency(ServiceAndCalculationStartDate, '');
    end;

    local procedure SetupUsageDataBillingAndBillingProposal(ServicePartner: Enum "Service Partner"; var InPeriodUsageDataBilling: Record "Usage Data Billing")
    begin
        CreateUsageDataBilling("Usage Based Pricing"::"Usage Quantity", LibraryRandom.RandDecInRange(1, 10, 2));
        UsageDataImport.ProcessUsageDataImport(UsageDataImport, Enum::"Processing Step"::"Process Usage Data Billing");
        UsageDataImport.TestField("Processing Status", "Processing Status"::Ok);
        CreateBillingProposalForPartner(ServicePartner, WorkDate());
        BillingLine.FindFirst();
        FilterUsageDataBillingOnUsageDataImport(InPeriodUsageDataBilling, UsageDataImport."Entry No.", ServicePartner);
        InPeriodUsageDataBilling.FindFirst();
        InPeriodUsageDataBilling.TestField("Billing Line Entry No.", BillingLine."Entry No.");
    end;

    local procedure SetupUsageDataForProcessingToGenericImport()
    begin
        SetupUsageDataForProcessingToGenericImport(WorkDate(), WorkDate(), WorkDate(), WorkDate(), LibraryRandom.RandDec(10, 2));
    end;

    local procedure SetupUsageDataForProcessingToGenericImport(BillingPeriodStartingDate: Date; BillingPeriodEndingDate: Date; SubscriptionStartingDate: Date; SubscriptionEndingDate: Date; Quantity: Decimal)
    begin
        SetupUsageDataForProcessingToGenericImport(BillingPeriodStartingDate, BillingPeriodEndingDate, SubscriptionStartingDate, SubscriptionEndingDate, Quantity, true);
    end;

    local procedure SetupUsageDataForProcessingToGenericImport(BillingPeriodStartingDate: Date; BillingPeriodEndingDate: Date; SubscriptionStartingDate: Date; SubscriptionEndingDate: Date; Quantity: Decimal; UnitPriceFromImport: Boolean)
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
    begin
        UsageBasedBTestLibrary.CreateUsageDataSupplier(UsageDataSupplier, Enum::"Usage Data Supplier Type"::Generic, UnitPriceFromImport, Enum::"Vendor Invoice Per"::Import);
        UsageBasedBTestLibrary.CreateGenericImportSettings(GenericImportSettings, UsageDataSupplier."No.", true, true);
        UsageBasedBTestLibrary.CreateUsageDataImport(UsageDataImport, UsageDataSupplier."No.");
        RRef.GetTable(UsageDataGenericImport);
        UsageDataBlob.InsertFromUsageDataImport(UsageDataImport);
        UsageBasedBTestLibrary.CreateUsageDataCSVFileBasedOnRecordAndImportToUsageDataBlob(
                    UsageDataBlob,
                    RRef,
                    CopyStr(LibraryRandom.RandText(80), 1, 80),
                    CopyStr(LibraryRandom.RandText(80), 1, 80),
                    SubscriptionHeader."No.",
                    SubscriptionLine."Entry No.",
                    BillingPeriodStartingDate,
                    BillingPeriodEndingDate,
                    SubscriptionStartingDate,
                    SubscriptionEndingDate,
                    Quantity);
    end;

    local procedure TestIfInvoicesMatchesUsageData(ServicePartner: Enum "Service Partner"; InvoiceAmount: Decimal; DocumentNo: Code[20])
    var
        UsageDataBilling: Record "Usage Data Billing";
    begin
        UsageDataBilling.Reset();
        UsageDataBilling.FilterOnDocumentTypeAndDocumentNo(ServicePartner, Enum::"Usage Based Billing Doc. Type"::"Invoice", DocumentNo);
        UsageDataBilling.CalcSums(Amount, "Cost Amount");
        case ServicePartner of
            ServicePartner::Customer:
                Assert.AreEqual(UsageDataBilling.Amount, InvoiceAmount, 'The Sales Invoice lines were not created properly.');
            ServicePartner::Vendor:
                Assert.AreEqual(UsageDataBilling."Cost Amount", InvoiceAmount, 'The Purchase Invoice lines were not created properly.');
        end;
    end;

    local procedure TestIfRelatedUsageDataBillingIsUpdated(ServicePartner: Enum "Service Partner"; UsageBasedBillingDocType: Enum "Usage Based Billing Doc. Type"; DocumentNo: Code[20]; TestNotEmptyDocLineNo: Boolean; BillingLineNo: Integer)
    var
        UsageDataBilling: Record "Usage Data Billing";
    begin
        FilterUsageDataBillingOnUsageDataImport(UsageDataBilling, UsageDataImport."Entry No.", ServicePartner);
        UsageDataBilling.FindSet();
        repeat
            UsageDataBilling.TestField("Document Type", UsageBasedBillingDocType);
            UsageDataBilling.TestField("Document No.", DocumentNo);
            if BillingLineNo <> 0 then
                UsageDataBilling.TestField("Billing Line Entry No.", GetBillingEntryNo(BillingLine."Document Type", BillingLine.Partner, DocumentNo, UsageDataBilling."Subscription Contract No.",
                                                              UsageDataBilling."Subscription Contract Line No."));
            // Billing Line No. is always last line no. for Contract No. and Contract Line No.
            if TestNotEmptyDocLineNo then
                UsageDataBilling.TestField("Document Line No.")
            else
                UsageDataBilling.TestField("Document Line No.", 0);
        until UsageDataBilling.Next() = 0
    end;

    local procedure TestSubscriptionWithUsageData(BillingPeriod: Text; BillingEndDate: Date; SubscriptionEndDate: Date; UnitPrice: Decimal; ValidateUnitPrice: Boolean)
    var
        UsageDataBilling: Record "Usage Data Billing";
    begin
        Initialize();
        CreateSubscriptionItemWithPrices(UnitPrice, 1);

        SetupServiceDataForProcessing(Enum::"Usage Based Pricing"::"Usage Quantity", "Calculation Base Type"::"Item Price", Enum::"Invoicing Via"::Contract,
                                       BillingPeriod, BillingPeriod, '1Y', "Service Partner"::Customer, 100, Item."No.");

        ProcessUsageDataWithSimpleGenericImport(WorkDate(), BillingEndDate, WorkDate(), SubscriptionEndDate, 1);

        if ValidateUnitPrice then begin
            UsageDataBilling.Reset();
            UsageDataBilling.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
            UsageDataBilling.SetRange(Partner, "Service Partner"::Customer);
            if UsageDataBilling.FindSet() then
                repeat
                    UsageDataBilling.TestField("Unit Price", UsageDataBilling."Charged Period (Days)");
                until UsageDataBilling.Next() = 0;
        end;

        CreateContractInvoicesAndTestProcessedUsageData();
    end;

    local procedure VerifyUsageDataBillingWithValidChargePeriodIsProcessed(ChargeStartDate: Date; SubscriptionQuantity: Decimal)
    var
        UsageDataBilling: Record "Usage Data Billing";
    begin
        UsageDataBilling.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataBilling.SetRange("Charge Start Date", ChargeStartDate);
        Assert.RecordCount(UsageDataBilling, 2);
        UsageDataBilling.SetRange("Processing Status", Enum::"Processing Status"::Ok);
        Assert.RecordCount(UsageDataBilling, 2);

        SubscriptionHeader.Get(SubscriptionHeader."No.");
        Assert.AreEqual(SubscriptionQuantity + 2, SubscriptionHeader.Quantity, 'The subscription quantity must be changed to the quantity of the usage data.');
        FindCustomerSubscriptionLine(SubscriptionLine, SubscriptionHeader."No.");
        Assert.AreNearlyEqual(30, SubscriptionLine.Price, 0.01, 'The customer subscription line must take over the imported price per billing base period.');
    end;

    local procedure VerifyUsageDataBillingWithInvalidChargePeriodIsNotProcessed(ChargeStartDate: Date; ChargeEndDate: Date; SubscriptionQuantity: Decimal)
    begin
        VerifyUsageDataBillingWithInvalidChargePeriodIsNotProcessed(ChargeStartDate, ChargeEndDate, SubscriptionQuantity, 2);
    end;

    local procedure VerifyUsageDataBillingWithInvalidChargePeriodIsNotProcessed(ChargeStartDate: Date; ChargeEndDate: Date; SubscriptionQuantity: Decimal; ExpectedNumberOfUsageDataBillings: Integer)
    var
        UsageDataBilling: Record "Usage Data Billing";
    begin
        UsageDataBilling.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        Assert.RecordCount(UsageDataBilling, ExpectedNumberOfUsageDataBillings);
        UsageDataBilling.FindSet();
        repeat
            SubscriptionLine.Get(UsageDataBilling."Subscription Line Entry No.");
            Assert.AreEqual(Enum::"Processing Status"::Error, UsageDataBilling."Processing Status", 'The usage data billing with an invalid charge period must get the processing status Error.');
            Assert.AreEqual(StrSubstNo(ChargePeriodWithoutBillingBasePeriodErr, SubscriptionLine.Description, SubscriptionHeader."No.", ChargeStartDate, ChargeEndDate), UsageDataBilling.GetReason(), 'The reason must explain the invalid charge period.');
            Assert.AreEqual(7.5, SubscriptionLine.Price, 'The price of the subscription line must not be changed.');
            Assert.AreEqual(7.5, SubscriptionLine."Unit Cost", 'The unit cost of the subscription line must not be changed.');
        until UsageDataBilling.Next() = 0;

        UsageDataImport.Get(UsageDataImport."Entry No.");
        Assert.AreEqual(Enum::"Processing Status"::Error, UsageDataImport."Processing Status", 'The usage data import must get the processing status Error.');
        SubscriptionHeader.Get(SubscriptionHeader."No.");
        Assert.AreEqual(SubscriptionQuantity, SubscriptionHeader.Quantity, 'The subscription quantity must not be changed.');
    end;

    local procedure ValidateUsageDataGenericImportAvailability(UsageDataImportEntryNo: Integer; ExpectedServiceObjectAvailability: Enum "Service Object Availability"; ExpectedServiceObjectNo: Code[20])
    var
        UsageDataGenericImport: Record "Usage Data Generic Import";
    begin
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImportEntryNo);
        UsageDataGenericImport.FindFirst();
        Assert.AreEqual(ExpectedServiceObjectAvailability, UsageDataGenericImport."Service Object Availability", 'Service Object Availability is not set to expected value in Usage Data Generic Import.');
        Assert.AreEqual(ExpectedServiceObjectNo, UsageDataGenericImport."Subscription Header No.", 'Service Object No. is not set to expected value in Usage Data Generic Import.');
    end;

    local procedure VerifyBillingLineCreatedForUsageDataBilling(var UsageDataBilling: Record "Usage Data Billing")
    begin
        UsageDataBilling.Get(UsageDataBilling."Entry No.");
        UsageDataBilling.TestField("Document Type", "Usage Based Billing Doc. Type"::None);
        Assert.IsTrue(BillingLine.FindFirst(), NoBillingLineForUsageDataLbl);
        Assert.AreEqual(UsageDataBilling."Charge Start Date", BillingLine."Billing from", BillingLineStartDateLbl);
        Assert.AreEqual(BillingLine."Entry No.", UsageDataBilling."Billing Line Entry No.", BillingLineNotLinkedToUsageDataLbl);
    end;

    local procedure VerifyUsageDataBillingAssignedToBillingLineDocument(var UsageDataBilling: Record "Usage Data Billing")
    begin
        BillingLine.Get(BillingLine."Entry No.");
        BillingLine.TestField("Document No.");
        UsageDataBilling.Get(UsageDataBilling."Entry No.");
        UsageDataBilling.TestField("Document Type", "Usage Based Billing Doc. Type"::Invoice);
        UsageDataBilling.TestField("Document No.", BillingLine."Document No.");
        UsageDataBilling.TestField("Document Line No.", BillingLine."Document Line No.");
    end;

    local procedure VerifyUsageDataBillingIsOpen(var UsageDataBilling: Record "Usage Data Billing")
    begin
        UsageDataBilling.Get(UsageDataBilling."Entry No.");
        UsageDataBilling.TestField("Document Type", "Usage Based Billing Doc. Type"::None);
        UsageDataBilling.TestField("Document No.", '');
        UsageDataBilling.TestField("Document Line No.", 0);
    end;

    #endregion Procedures

    #region Handlers

    [ConfirmHandler]
    procedure ConfirmHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [ModalPageHandler]
    procedure CreateCustomerBillingDocsContractPageHandler(var CreateCustomerBillingDocs: TestPage "Create Customer Billing Docs")
    begin
        CreateCustomerBillingDocs.OK().Invoke();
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
    procedure ExchangeRateSelectionModalPageHandler(var ExchangeRateSelectionPage: TestPage "Exchange Rate Selection")
    begin
        ExchangeRateSelectionPage.OK().Invoke();
    end;

    [MessageHandler]
    procedure MessageHandler(Message: Text[1024])
    begin
    end;

    [StrMenuHandler]
    procedure StrMenuHandlerClearBillingProposal(Option: Text[1024]; var Choice: Integer; Instruction: Text[1024])
    begin
        Choice := LibraryVariableStorage.DequeueInteger();
    end;

    [ModalPageHandler]
    procedure UsageDataBillingsModalPageHandler(var UsageDataBillings: TestPage "Usage Data Billings")
    begin
        LibraryVariableStorage.Enqueue(UsageDataBillings.First());
        LibraryVariableStorage.Enqueue(UsageDataBillings.Next());
    end;

    #endregion Handlers

    #region Subscribers

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Billing Proposal", OnAfterCalculateBillingPeriodForUsageBasedSubscriptionLine, '', false, false)]
    local procedure LimitBillingPeriodOnAfterCalculateBillingPeriodForUsageBasedSubscriptionLine(var BillingPeriodStart: Date; var BillingPeriodEnd: Date)
    begin
        if not LimitUsageBasedBillingPeriodToFirstMonth then
            exit;
        if CalcDate('<CM>', BillingPeriodStart) < BillingPeriodEnd then
            BillingPeriodEnd := CalcDate('<CM>', BillingPeriodStart);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Process Usage Data Billing", OnUsageBasedPricingElseCaseOnProcessSubscriptionLine, '', false, false)]
    local procedure SetUnitCostOnUsageBasedPricingElseCaseOnProcessSubscriptionLine(var UnitCost: Decimal; var IsHandled: Boolean)
    begin
        UnitCostPassedToElseCaseSubscriber := UnitCost;
        UnitCost := UnitCostFromElseCaseSubscriber;
        IsHandled := true;
    end;

    #endregion Subscribers
}
#pragma warning restore AA0210
