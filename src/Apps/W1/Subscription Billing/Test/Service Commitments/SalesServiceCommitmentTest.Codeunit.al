namespace Microsoft.SubscriptionBilling;

using Microsoft.CRM.Team;
using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.NoSeries;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Item.Catalog;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Setup;
using Microsoft.Inventory.Tracking;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Archive;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Sales.Pricing;
using Microsoft.Sales.Receivables;
using Microsoft.Sales.Setup;
using Microsoft.Utilities;
using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Request;
using Microsoft.Warehouse.Setup;
using System.TestLibraries.Utilities;

#pragma warning disable AA0210
codeunit 139915 "Sales Service Commitment Test"
{
    Subtype = Test;
    TestType = Uncategorized;
    Access = Internal;
    EventSubscriberInstance = Manual;

    var
        Currency: Record Currency;
        Customer: Record Customer;
        Item: Record Item;
        Location: Record Location;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesServiceCommitment: Record "Sales Subscription Line";
        ServiceCommPackageLine: Record "Subscription Package Line";
        ServiceCommitment: Record "Subscription Line";
        ServiceCommitmentPackage: Record "Subscription Package";
        ServiceCommitmentTemplate: Record "Sub. Package Line Template";
        ServiceObject: Record "Subscription Header";
        Assert: Codeunit Assert;
        ContractTestLibrary: Codeunit "Contract Test Library";
        LibraryAssembly: Codeunit "Library - Assembly";
        LibraryERM: Codeunit "Library - ERM";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
        LibraryPlanning: Codeunit "Library - Planning";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryRandom: Codeunit "Library - Random";
        LibraryReportDataset: Codeunit "Library - Report Dataset";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibrarySales: Codeunit "Library - Sales";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        SerialNo: array[10] of Code[50];
        AssignSubscriptionLinesOpenedCount: Integer;
        NoOfServiceObjects: Integer;
        SalesLineNoExcludedFromDocTotals: Integer;
        AssignSubscriptionLinesNotOfferedErr: Label 'The Assign Subscription Lines page must be opened for a Sales Line that is created after Explode BOM.', Locked = true;
        AssignSubscriptionLinesOpenedPerComponentErr: Label 'The Assign Subscription Lines page must be opened exactly once per exploded BOM component.', Locked = true;
        AssignSubscriptionLinesTok: Label 'Assign Subscription Lines', Locked = true;
        CaptionDoesNotContainErr: Label 'The caption ''%1'' of the Assign Subscription Lines page does not contain ''%2''.', Locked = true;
        CaptionNotCorrectErr: Label 'The caption of the Assign Subscription Lines page is not correct.', Locked = true;
        NotCreatedProperlyErr: Label 'Subscription Lines are not created properly.', Locked = true;
        SalesLineCaptionTok: Label '%1 · %2', Locked = true;
        SalesServiceCommitmentCannotBeDeletedErr: Label 'The Sales Subscription Line cannot be deleted, because it is the last line with Process Contract Renewal. Please delete the Sales line in order to delete the Sales Subscription Line.', Locked = true;
        NaturalNumberRatioErr: Label 'The ratio of ''%1'' and ''%2'' or vice versa must give a natural number.', Comment = '%1=Field Caption, %2=Field Caption', Locked = true;
        SalesOrderNotDeletedErr: Label 'The Sales Order was not deleted by the Delete Invoiced Sales Orders batch job.', Locked = true;
        BlanketSalesOrderNotDeletedErr: Label 'The Blanket Sales Order was not deleted by the Delete Invoiced Blanket Sales Orders batch job.', Locked = true;

    #region Tests

    [Test]
    [HandlerFunctions('AssignServiceCommitmentsCaptureCaptionModalPageHandler')]
    procedure AssignSubscriptionLinesCaptionIdentifiesSalesLine()
    var
        SalesItem: Record Item;
        VATPostingSetup: Record "VAT Posting Setup";
        SalesServiceCommMgmt: Codeunit "Sales Subscription Line Mgmt.";
        ActualCaption: Text;
    begin
        // [SCENARIO] The Assign Subscription Lines page identifies the Sales Line it has been opened for

        // [GIVEN] Sales Line for an Item with a Subscription Package assigned to it
        Initialize();
        LibraryERM.FindVATPostingSetupInvt(VATPostingSetup);
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(SalesItem, Enum::"Item Service Commitment Type"::"Sales with Service Commitment");
        SalesItem.Validate("VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
        SalesItem.Modify(true);
        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("VAT Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group");
        Customer.Modify(true);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, SalesItem."No.", LibraryRandom.RandIntInRange(1, 100));
        SalesLine.Description := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(SalesLine.Description));
        SalesLine.Modify(false);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(SalesItem, ServiceCommitmentPackage.Code, false);

        // [WHEN] Assign Subscription Lines page is opened for the Sales Line
        SalesServiceCommMgmt.AddAdditionalSalesServiceCommitmentsForSalesLine(SalesLine);

        // [THEN] The caption of the page contains the page name, the No. and the Description of the Sales Line
        ActualCaption := LibraryVariableStorage.DequeueText();
        Assert.IsTrue(StrPos(ActualCaption, AssignSubscriptionLinesTok) > 0, StrSubstNo(CaptionDoesNotContainErr, ActualCaption, AssignSubscriptionLinesTok));
        Assert.IsTrue(StrPos(ActualCaption, SalesLine."No.") > 0, StrSubstNo(CaptionDoesNotContainErr, ActualCaption, SalesLine."No."));
        Assert.IsTrue(StrPos(ActualCaption, SalesLine.Description) > 0, StrSubstNo(CaptionDoesNotContainErr, ActualCaption, SalesLine.Description));
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure AssignSubscriptionLinesCaptionIsEmptyWhenNotOpenedFromSalesLine()
    var
        SalesServiceCommMgmt: Codeunit "Sales Subscription Line Mgmt.";
    begin
        // [SCENARIO] No Sales Line caption is provided if the Assign Subscription Lines page has not been opened from a Sales Line

        // [GIVEN] Sales Line with No. and Description
        Initialize();
        SalesLine.Init();
        SalesLine.Type := SalesLine.Type::Item;
        SalesLine."No." := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(SalesLine."No."));
        SalesLine.Description := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(SalesLine.Description));

        // [WHEN] The caption is fetched for a page that has not been opened from a Sales Line
        // [THEN] The caption is empty
        Assert.AreEqual('', SalesServiceCommMgmt.GetAssignSubscriptionLinesCaption(SalesLine, ServiceObject, false), CaptionNotCorrectErr);
    end;

    [Test]
    procedure AssignSubscriptionLinesCaptionShowsSubscriptionPackageWhenNotOpenedFromSalesLine()
    var
        AssignServiceCommitments: TestPage "Assign Service Commitments";
        ActualCaption: Text;
    begin
        // [SCENARIO] The caption of the Assign Subscription Lines page keeps identifying the Subscription Package if the page has not been opened from a Sales Line

        // [GIVEN] Subscription Package
        Initialize();

        // [WHEN] Assign Subscription Lines page is opened without a Sales Line
        AssignServiceCommitments.OpenView();
        AssignServiceCommitments.GoToRecord(ServiceCommitmentPackage);

        // [THEN] The caption of the page contains the page name and the Code of the Subscription Package
        ActualCaption := AssignServiceCommitments.Caption();
        AssignServiceCommitments.Close();
        Assert.IsTrue(StrPos(ActualCaption, AssignSubscriptionLinesTok) > 0, StrSubstNo(CaptionDoesNotContainErr, ActualCaption, AssignSubscriptionLinesTok));
        Assert.IsTrue(StrPos(ActualCaption, ServiceCommitmentPackage.Code) > 0, StrSubstNo(CaptionDoesNotContainErr, ActualCaption, ServiceCommitmentPackage.Code));
    end;

    [Test]
    procedure AssignSubscriptionLinesCaptionSkipsEmptySalesLineDescription()
    var
        SalesServiceCommMgmt: Codeunit "Sales Subscription Line Mgmt.";
    begin
        // [SCENARIO] The caption of the Assign Subscription Lines page contains no separator if the Sales Line has no Description

        // [GIVEN] Sales Line with No. but without Description
        Initialize();
        SalesLine.Init();
        SalesLine.Type := SalesLine.Type::Item;
        SalesLine."No." := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(SalesLine."No."));

        // [WHEN] The caption is fetched for a page that has been opened from the Sales Line
        // [THEN] The caption consists of the No. of the Sales Line only
        Assert.AreEqual(SalesLine."No.", SalesServiceCommMgmt.GetAssignSubscriptionLinesCaption(SalesLine, ServiceObject, true), CaptionNotCorrectErr);
    end;

    [Test]
    procedure AssignSubscriptionLinesCaptionUsesSalesLineNoAndDescription()
    var
        SalesServiceCommMgmt: Codeunit "Sales Subscription Line Mgmt.";
    begin
        // [SCENARIO] The caption of the Assign Subscription Lines page consists of the No. and the Description of the Sales Line

        // [GIVEN] Sales Line with No. and Description
        Initialize();
        SalesLine.Init();
        SalesLine.Type := SalesLine.Type::Item;
        SalesLine."No." := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(SalesLine."No."));
        SalesLine.Description := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(SalesLine.Description));

        // [WHEN] The caption is fetched for a page that has been opened from the Sales Line
        // [THEN] The caption consists of the No. and the Description of the Sales Line
        Assert.AreEqual(
            StrSubstNo(SalesLineCaptionTok, SalesLine."No.", SalesLine.Description),
            SalesServiceCommMgmt.GetAssignSubscriptionLinesCaption(SalesLine, ServiceObject, true), CaptionNotCorrectErr);
    end;

    [Test]
    procedure CalcVATAmountLinesSkipsSalesLinesExcludedFromDocumentTotals()
    var
        Item2: Record Item;
        Item3: Record Item;
        TempSalesServiceCommitmentBuff: Record "Sales Service Commitment Buff." temporary;
        ExpectedLineAmount: Decimal;
        ExpectedVATAmount: Decimal;
        UniqueRhythmDictionary: Dictionary of [Code[20], Text];
    begin
        // [SCENARIO 660446] Subscription lines of a sales line that is excluded from document totals (e.g. CH Quote Variant line)
        // do not contribute to the recurring subtotal and VAT, while all other subscription lines still do.
        Initialize();

        // [GIVEN] Sales Quote with two sales lines with subscription lines that are included in document totals
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, '');
        SetupSalesLineForTotalAndVatCalculation(Item, true);
        SetupSalesLineForTotalAndVatCalculation(Item2, true);

        // [GIVEN] Recurring subtotal and VAT of the two included sales lines
        SalesServiceCommitment.CalcVATAmountLines(SalesHeader, TempSalesServiceCommitmentBuff, UniqueRhythmDictionary);
        TempSalesServiceCommitmentBuff.CalcSums("Line Amount", "VAT Amount");
        ExpectedLineAmount := TempSalesServiceCommitmentBuff."Line Amount";
        ExpectedVATAmount := TempSalesServiceCommitmentBuff."VAT Amount";
        Assert.AreNotEqual(0, ExpectedLineAmount, 'Setup-Failure: Recurring subtotal of the included sales lines should have a value.');

        // [GIVEN] Third sales line with subscription lines that is excluded from document totals
        SetupSalesLineForTotalAndVatCalculation(Item3, true);
        SalesLineNoExcludedFromDocTotals := SalesLine."Line No.";

        // [WHEN] VAT amount lines are calculated for the Sales Quote
        Clear(UniqueRhythmDictionary);
        BindSubscription(this);
        SalesServiceCommitment.CalcVATAmountLines(SalesHeader, TempSalesServiceCommitmentBuff, UniqueRhythmDictionary);
        UnbindSubscription(this);

        // [THEN] Only the two included sales lines contribute to the recurring subtotal and VAT
        TempSalesServiceCommitmentBuff.CalcSums("Line Amount", "VAT Amount");
        Assert.AreEqual(ExpectedLineAmount, TempSalesServiceCommitmentBuff."Line Amount", 'Excluded sales line must not contribute to the recurring subtotal.');
        Assert.AreEqual(ExpectedVATAmount, TempSalesServiceCommitmentBuff."VAT Amount", 'Excluded sales line must not contribute to the recurring VAT.');
    end;

    [Test]
    procedure CheckCopySalesServiceCommitmentFromSalesDocument()
    var
        SalesHeader2: Record "Sales Header";
        SalesLine2: Record "Sales Line";
        SalesServiceCommitment2: Record "Sales Subscription Line";
        CopyDocMgt: Codeunit "Copy Document Mgt.";
    begin
        Initialize();
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Vendor);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        LibrarySales.CreateCustomer(Customer);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, Customer."No.");
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandIntInRange(1, 100));
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindSet();

        LibrarySales.CreateSalesHeader(SalesHeader2, SalesHeader."Document Type"::Quote, Customer."No.");
        CopyDocMgt.CopySalesDoc(Enum::"Sales Document Type From"::Quote, SalesHeader."No.", SalesHeader2);
        SalesLine2.SetRange("Document Type", SalesHeader2."Document Type");
        SalesLine2.SetRange("Document No.", SalesHeader2."No.");
        SalesLine2.FindSet();
        repeat
            SalesServiceCommitment2.FilterOnSalesLine(SalesLine2);
            SalesServiceCommitment2.FindSet();
            repeat
                TestSalesServiceCommitmentValues(SalesServiceCommitment2, SalesServiceCommitment);
                SalesServiceCommitment.Next();
            until SalesServiceCommitment2.Next() = 0;
        until SalesLine2.Next() = 0;
    end;

    [Test]
    procedure CheckCreateServCommitmentsFromSalesServiceCommitment()
    var
        TempSalesServiceCommitment: Record "Sales Subscription Line" temporary;
        i: Integer;
        MaxAdditionalServiceCommitmentPackageLine: Integer;
        SalesServiceCommCount: Integer;
    begin
        Initialize();
        MaxAdditionalServiceCommitmentPackageLine := Random(10);
        for i := 1 to MaxAdditionalServiceCommitmentPackageLine do
            SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Vendor);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", WorkDate(), LibraryRandom.RandInt(100));
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommCount := SalesServiceCommitment.Count();
        SalesServiceCommitment.FindSet();
        repeat
            TempSalesServiceCommitment := SalesServiceCommitment;
            TempSalesServiceCommitment.Insert(false);
        until SalesServiceCommitment.Next() = 0;
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        ServiceObject.FilterOnItemNo(Item."No.");
        ServiceObject.FindFirst();
        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        Assert.RecordCount(ServiceCommitment, SalesServiceCommCount);
        ServiceCommitment.FindSet();
        TempSalesServiceCommitment.FindSet();
        repeat
            TestServiceCommitmentValues(ServiceCommitment, TempSalesServiceCommitment);
            TestServiceCommitmentPriceCalculation(ServiceCommitment);
            VerifyServiceCommitmentUnitCostFromSalesServiceCommitment(ServiceCommitment, TempSalesServiceCommitment);
            TempSalesServiceCommitment.Next();
        until ServiceCommitment.Next() = 0;
    end;

    [Test]
    procedure CheckCreateServiceObjectFromSales()
    var
        CustomerPriceGroup: Record "Customer Price Group";
        FetchSalesLine: Record "Sales Line";
        ReleaseSalesDoc: Codeunit "Release Sales Document";
        InitServiceObjectCount: Integer;
        CustomerReference: Text;
    begin
        // Create Item as Sales with Subscription
        // Ship Item -  Subscription created
        // Invoice Item - nothing happens
        Initialize();

        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment");
        CreateCustomerWithAssignedPriceGroup(Customer, CustomerPriceGroup);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");
        CustomerReference := CopyStr(LibraryRandom.RandText(MaxStrLen(SalesHeader."Your Reference")), 1, MaxStrLen(SalesHeader."Your Reference"));
        SalesHeader."Your Reference" := CopyStr(CustomerReference, 1, MaxStrLen(SalesHeader."Your Reference"));
        SalesHeader.Modify(false);

        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandInt(100));
        SalesLine."Qty. to Invoice" := 0;
        SalesLine."Variant Code" := CopyStr(LibraryRandom.RandText(MaxStrLen(SalesLine."Variant Code")), 1, MaxStrLen(SalesLine."Variant Code"));
        SalesLine.Modify(false);
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        ServiceObject.FilterOnItemNo(Item."No.");
        ServiceObject.FilterOnItemNo(Item."No.");
        InitServiceObjectCount := ServiceObject.Count;
        ServiceObject.FindFirst();
        ServiceObject.TestField(Type, ServiceObject.Type::Item);
        ServiceObject.TestField("Source No.", Item."No.");
        ServiceObject.TestField(Description, SalesLine.Description);
        ServiceObject.TestField(Quantity, Abs(SalesLine."Qty. to Ship"));
        ServiceObject.TestField("Unit of Measure", SalesLine."Unit of Measure Code");
        ServiceObject.TestField("Provision Start Date", SalesLine."Shipment Date");
        ServiceObject.TestField("End-User Contact No.", SalesHeader."Sell-to Contact No.");
        ServiceObject.TestField("End-User Customer No.", SalesHeader."Sell-to Customer No.");
        ServiceObject.TestField("Bill-to Customer No.", SalesHeader."Bill-to Customer No.");
        ServiceObject.TestField("Customer Price Group", CustomerPriceGroup.Code);
        ServiceObject.TestField("Customer Reference", CustomerReference);
        ServiceObject.TestField("Variant Code", SalesLine."Variant Code");

        FetchSalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        ReleaseSalesDoc.PerformManualReopen(SalesHeader);
        FetchSalesLine.Validate("Shipment Date", WorkDate()); // set shipment date for next delivery
        FetchSalesLine.Validate("Qty. to Invoice", 1);
        FetchSalesLine.Modify(false);
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        ServiceObject.FilterOnItemNo(Item."No.");
        Assert.RecordCount(ServiceObject, InitServiceObjectCount);
    end;

    [Test]
    procedure CheckCreateServiceObjectWithSerialNoOnDropShipment()
    var
        PurchaseHeader: Record "Purchase Header";
        RequisitionLine: Record "Requisition Line";
        Vendor: Record Vendor;
    begin
        // [SCENARIO] Subscriptions with serial numbers are created when posting a purchase order for a drop shipment sales order.
        Initialize();

        // [GIVEN] A released sales order with serial no. tracked subscription item set up for drop shipment
        CreateAndReleaseSalesDocumentWithSerialNoForDropShipment();

        LibraryPurchase.CreateVendor(Vendor);
        Item."Vendor No." := Vendor."No.";
        Item.Modify(false);

        // [WHEN] A purchase order is created from the sales order via requisition worksheet and received
        RunGetSalesOrders(RequisitionLine, SalesHeader);
        ReqWkshCarryOutActionMessage(RequisitionLine);
        PurchaseHeader.SetRange("Buy-from Vendor No.", Vendor."No.");
        PurchaseHeader.FindLast();
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);

        // [THEN] One Subscription per serial number is created with the correct serial number and quantity of 1
        TestServiceObjectWithSerialNoExpectedCount();
        TestServiceObjectWithSerialNoExists();
    end;

    [Test]
    procedure CheckCreateServiceObjectWithSerialNoOnShipSalesOrder()
    begin
        Initialize();
        CreateAndPostSalesDocumentWithSerialNo(true, true);
        TestServiceObjectWithSerialNoExpectedCount();
        TestServiceObjectWithSerialNoExists();
    end;

    [Test]
    procedure CheckCreateServiceObjectOnDropShipment()
    var
        PurchaseHeader: Record "Purchase Header";
        RequisitionLine: Record "Requisition Line";
        Vendor: Record Vendor;
        ExpectedQuantity: Decimal;
    begin
        // [SCENARIO] The Subscription created for a drop shipped non-serialized Subscription Item carries the posted quantity, not zero.
        Initialize();

        // [GIVEN] A released drop shipment sales order for a non-serialized Subscription Item
        CreateAndReleaseSalesDocumentForDropShipment();
        ExpectedQuantity := SalesLine.Quantity;

        CreateVendorForDropShipmentItem(Vendor);

        // [WHEN] The linked purchase order is created from the sales order and received
        RunGetSalesOrders(RequisitionLine, SalesHeader);
        ReqWkshCarryOutActionMessage(RequisitionLine);
        PurchaseHeader.SetRange("Buy-from Vendor No.", Vendor."No.");
        PurchaseHeader.FindLast();
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);

        // [THEN] A single Subscription is created with the posted quantity (Qty. to Ship on the sales line is 0 for a drop shipment)
        ServiceObject.Reset();
        ServiceObject.FilterOnItemNo(Item."No.");
        Assert.RecordCount(ServiceObject, 1);
        ServiceObject.FindFirst();
        ServiceObject.TestField(Quantity, ExpectedQuantity);
    end;

    [Test]
    procedure CheckSalesOrderLineClosedAfterDropShipment()
    var
        PurchaseHeader: Record "Purchase Header";
        FetchSalesLine: Record "Sales Line";
        RequisitionLine: Record "Requisition Line";
        Vendor: Record Vendor;
    begin
        // [SCENARIO] After a drop shipment receipt the Subscription Item sales line is treated as fully invoiced, so the sales order can be completed.
        Initialize();

        // [GIVEN] A released drop shipment sales order for a non-serialized Subscription Item
        CreateAndReleaseSalesDocumentForDropShipment();

        CreateVendorForDropShipmentItem(Vendor);

        // [WHEN] The linked purchase order is created from the sales order and received
        RunGetSalesOrders(RequisitionLine, SalesHeader);
        ReqWkshCarryOutActionMessage(RequisitionLine);
        PurchaseHeader.SetRange("Buy-from Vendor No.", Vendor."No.");
        PurchaseHeader.FindLast();
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);

        // [THEN] The sales line is fully shipped and marked as fully invoiced, with nothing left shipped not invoiced.
        // This is what lets the order be completed: Qty. Shipped Not Invoiced = 0 makes Sales Line CheckNotInvoicedQty pass on delete.
        FetchSalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        FetchSalesLine.TestField("Quantity Shipped", SalesLine.Quantity);
        FetchSalesLine.TestField("Quantity Invoiced", FetchSalesLine."Quantity Shipped");
        FetchSalesLine.TestField("Qty. Shipped Not Invoiced", 0);
    end;

    [Test]
    procedure CheckDeleteSalesServiceCommitmentWhenTypeOrNoChangedForSalesLine()
    var
        Item2: Record Item;
    begin
        Initialize();
        // Sales Subscription Lines created for this item
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        // no Sales Subscription Lines for this item
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item2, Enum::"Item Service Commitment Type"::"Sales without Service Commitment", ServiceCommitmentPackage.Code);

        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandIntInRange(1, 100));
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindSet();
        // change Sales Line Type
        SalesLine.Validate(Type, Enum::"Sales Line Type"::" ");
        SalesLine.Modify(false);

        Assert.RecordIsEmpty(SalesServiceCommitment);

        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandIntInRange(1, 100));
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindSet();
        // change Sales Line Item No. to one without Subscription Lines
        SalesLine.Validate("No.", Item2."No.");
        SalesLine.Modify(false);

        Assert.RecordIsEmpty(SalesServiceCommitment);
    end;

    [Test]
    procedure CheckEqualServiceStartDateAndAgreedServCommStartDateAfterInsertServCommFromSalesServComm()
    begin
        Initialize();
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Vendor);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", WorkDate(), 2);
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        Clear(SalesServiceCommitment."Sub. Line Start Formula");
        SalesServiceCommitment.ModifyAll("Agreed Sub. Line Start Date", WorkDate(), false);
        SalesServiceCommitment.FindFirst();
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        ServiceObject.FilterOnItemNo(Item."No.");
        ServiceObject.FindFirst();
        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitment.FindFirst();
        Assert.AreEqual(SalesServiceCommitment."Agreed Sub. Line Start Date", ServiceCommitment."Subscription Line Start Date", NotCreatedProperlyErr);
    end;

    [Test]
    procedure CheckEqualServiceStartDateAndSalesLineShipmentDateAfterInsertServCommFromSalesLine()
    begin
        Initialize();
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", WorkDate(), LibraryRandom.RandInt(100));
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.ModifyAll(SalesServiceCommitment."Agreed Sub. Line Start Date", 0D, false);
        SalesServiceCommitment.FindFirst();
        Evaluate(SalesServiceCommitment."Sub. Line Start Formula", '');
        SalesServiceCommitment.Modify(false);
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        ServiceObject.FilterOnItemNo(Item."No.");
        ServiceObject.FindFirst();
        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitment.FindFirst();
        Assert.AreEqual(SalesLine."Shipment Date", ServiceCommitment."Subscription Line Start Date", NotCreatedProperlyErr);
    end;

    [Test]
    procedure CheckEqualShipmentDateForPartialSalesShipment()
    var
        FetchSalesLine: Record "Sales Line";
        ReleaseSalesDoc: Codeunit "Release Sales Document";
        OldShipmentDate: Date;
    begin
        Initialize();
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Vendor);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item", ServiceCommitmentPackage.Code);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", WorkDate(), 2);
        OldShipmentDate := SalesLine."Shipment Date";
        SalesLine.Validate("Qty. to Ship", 1);
        SalesLine.Modify(false);
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        FetchSalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        Assert.AreEqual(1, FetchSalesLine."Quantity Shipped", NotCreatedProperlyErr);
        ReleaseSalesDoc.PerformManualReopen(SalesHeader);
        FetchSalesLine.Validate("Shipment Date", CalcDate('<1D>', OldShipmentDate));
        FetchSalesLine.Validate("Qty. to Ship", 1);
        FetchSalesLine.Modify(false);
        OldShipmentDate := FetchSalesLine."Shipment Date";
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        FetchSalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        Assert.AreEqual(OldShipmentDate, FetchSalesLine."Shipment Date", NotCreatedProperlyErr); // After posting last line shipment date must be the same
    end;

    [Test]
    procedure CheckExcludeFromDocumentTotals()
    var
        SalesQuote: TestPage "Sales Quote";
    begin
        Initialize();
        LibrarySales.CreateSalesHeader(SalesHeader, Enum::"Sales Document Type"::Quote, '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, '', 1);
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Modify(false);
        Assert.AreEqual(false, SalesLine."Exclude from Doc. Total", 'Setup-Failure: Exclude from Doc. Total should be false by default');
        Assert.AreNotEqual(0, SalesLine."Line Amount", 'Setup-Failure: Sales Line "Line Amount" should have a value.');

        SalesQuote.OpenView();
        SalesQuote.GoToRecord(SalesHeader);
        SalesQuote.SalesLines."Total Amount Excl. VAT".AssertEquals(100);
        SalesQuote.Close();

        SalesLine."Exclude from Doc. Total" := true;
        SalesLine.Modify(false);
        SalesQuote.OpenView();
        SalesQuote.GoToRecord(SalesHeader);
        SalesQuote.SalesLines."Total Amount Excl. VAT".AssertEquals(0);
        SalesQuote.Close();
    end;

    [Test]
    procedure CheckInsertSalesServiceCommitmentsBasedOnDifferentPriceGroupOnHeader()
    var
        CustomerPriceGroup1: Record "Customer Price Group";
        CustomerPriceGroup2: Record "Customer Price Group";
        ServiceCommPackageLine2: Record "Subscription Package Line";
        ServiceCommitmentPackage2: Record "Subscription Package";
    begin
        Initialize();
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage2, ServiceCommPackageLine2);
        ContractTestLibrary.InitServiceCommitmentPackageLineFields(ServiceCommPackageLine2);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item", ServiceCommitmentPackage2.Code);
        ServiceCommitmentPackage."Price Group" := '';
        ServiceCommitmentPackage.Modify(false);
        LibrarySales.CreateCustomerPriceGroup(CustomerPriceGroup1);
        LibrarySales.CreateCustomerPriceGroup(CustomerPriceGroup2);
        ServiceCommitmentPackage2."Price Group" := CustomerPriceGroup1.Code;
        ServiceCommitmentPackage2.Modify(false);

        TestSalesServiceCommitmentCustomerPriceGroup(CustomerPriceGroup2.Code, CustomerPriceGroup1.Code + '|' + '');
    end;

    [Test]
    procedure CheckInsertSalesServiceCommitmentsBasedOnEmptyPriceGroupOnHeader()
    var
        CustomerPriceGroup: Record "Customer Price Group";
        ServiceCommPackageLine2: Record "Subscription Package Line";
        ServiceCommitmentPackage2: Record "Subscription Package";
    begin
        Initialize();
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage2, ServiceCommPackageLine2);
        ContractTestLibrary.InitServiceCommitmentPackageLineFields(ServiceCommPackageLine2);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item", ServiceCommitmentPackage2.Code);
        ServiceCommitmentPackage."Price Group" := '';
        ServiceCommitmentPackage.Modify(false);
        LibrarySales.CreateCustomerPriceGroup(CustomerPriceGroup);
        ServiceCommitmentPackage2."Price Group" := CustomerPriceGroup.Code;
        ServiceCommitmentPackage2.Modify(false);

        TestSalesServiceCommitmentCustomerPriceGroup('', '');
    end;

    [Test]
    procedure CheckInsertSalesServiceCommitmentsBasedSameOnPriceGroupOnHeader()
    var
        CustomerPriceGroup: Record "Customer Price Group";
        ServiceCommPackageLine2: Record "Subscription Package Line";
        ServiceCommitmentPackage2: Record "Subscription Package";
    begin
        Initialize();
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage2, ServiceCommPackageLine2);
        ContractTestLibrary.InitServiceCommitmentPackageLineFields(ServiceCommPackageLine2);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item", ServiceCommitmentPackage2.Code);
        ServiceCommitmentPackage."Price Group" := '';
        ServiceCommitmentPackage.Modify(false);
        LibrarySales.CreateCustomerPriceGroup(CustomerPriceGroup);
        ServiceCommitmentPackage2."Price Group" := CustomerPriceGroup.Code;
        ServiceCommitmentPackage2.Modify(false);

        TestSalesServiceCommitmentCustomerPriceGroup(CustomerPriceGroup.Code, CustomerPriceGroup.Code);
    end;

    [Test]
    [HandlerFunctions('SalesOrderConfRequestPageHandler')]
    procedure CheckIsServiceItemExcludedFromTotalsInReports()
    var
        Item2: Record Item;
        Item3: Record Item;
        XmlParameters: Text;
    begin
        Initialize();
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        SetupSalesLineForTotalAndVatCalculation(Item, true);
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Validate(Quantity, 1);
        SalesLine.Modify(false);
        SetupSalesLineForTotalAndVatCalculation(Item2, false);
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Validate(Quantity, 1);
        SalesLine.Modify(false);
        SetupSalesLineForTotalAndVatCalculation(Item3, false);
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Validate(Quantity, 1);
        SalesLine.Validate("Line Discount %", 50);
        SalesLine.Modify(false);
        Commit(); // Commit Data prior to calling the report

        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        // Exclude Subscription Item from expected Totals
        SalesLine.SetFilter("No.", '<>%1', Item."No.");
        SalesLine.CalcSums("Line Amount", "Inv. Discount Amount", Amount, "Amount Including VAT");

        // Filter to only print one document
        SalesHeader.SetRange(SystemId, SalesHeader.SystemId);
        // Run the Report
        XmlParameters := Report.RunRequestPage(Report::"Standard Sales - Order Conf."); // SalesOrderConfRequestPageHandler
        LibraryReportDataset.RunReportAndLoad(Report::"Standard Sales - Order Conf.", SalesHeader, XmlParameters);

        // Verifying totals on report
        LibraryReportDataset.AssertElementWithValueExists('TotalNetAmount', SalesLine.Amount); // TotalAmount
        LibraryReportDataset.AssertElementWithValueExists('TotalSubTotal', SalesLine."Line Amount"); // TotalSubTotal
        LibraryReportDataset.AssertElementWithValueExists('TotalInvoiceDiscountAmount', SalesLine."Inv. Discount Amount"); // TotalInvDiscAmount
        LibraryReportDataset.AssertElementWithValueExists('TotalVATAmount', SalesLine."Amount Including VAT" - SalesLine.Amount); // TotalAmountVAT
        LibraryReportDataset.AssertElementWithValueExists('TotalAmountIncludingVAT', SalesLine."Amount Including VAT"); // TotalAmountInclVAT
    end;

    [Test]
    procedure CheckLedgerEntryValues()
    var
        DetailedCustLedgEntry: Record "Detailed Cust. Ledg. Entry";
        GLEntry: Record "G/L Entry";
        Item2: Record Item;
        SalesInvoiceHeader: Record "Sales Invoice Header";
        PostedDocumentNo: Code[20];
    begin
        Initialize();
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment");
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item2, Enum::"Item Service Commitment Type"::"Service Commitment Item");
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", 1);
        SalesLine.Validate("Unit Price", LibraryRandom.RandDec(10000, 2));
        SalesLine.Modify(false);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item2."No.", 1);
        SalesLine.Validate("Unit Price", LibraryRandom.RandDec(10000, 2));
        SalesLine.Modify(false);
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.FindFirst();
        PostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
        SalesInvoiceHeader.Get(PostedDocumentNo);
        SalesInvoiceHeader.CalcFields(Amount);
        Assert.AreEqual(SalesLine.Amount, SalesInvoiceHeader.Amount, 'Amounts in Posted Sales Invoice is not correct');
        GLEntry.SetRange("Document No.", PostedDocumentNo);
        GLEntry.SetRange("Gen. Posting Type", GLEntry."Gen. Posting Type"::Sale);
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(SalesLine.Amount, -GLEntry.Amount, 'Amount in GL Entry is not correct');
        DetailedCustLedgEntry.SetRange("Document No.", PostedDocumentNo);
        DetailedCustLedgEntry.CalcSums(Amount);
        Assert.AreEqual(SalesLine."Amount Including VAT", DetailedCustLedgEntry.Amount, 'Amount in Customer Ledger Entry is not correct');
    end;

    [Test]
    procedure CheckNoGetSalesShipmentLinesAvailableForInvoiceForServiceCommitmentItem()
    var
        SalesShptLine: Record "Sales Shipment Line";
    begin
        // [WHEN] posting Sales Order with Item which is Subscription Item
        // it should not be possible to Get Shipment Lines in Sales Invoice
        Initialize();
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item", ServiceCommitmentPackage.Code);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');

        // Post
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", WorkDate(), 1);
        SalesLine.Validate("Qty. to Ship", 1);
        SalesLine.Modify(false);
        LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // Test that no Sales Shipment Line is found
        // filter code taken from codeunit 64 "Sales-Get Shipment"
        SalesShptLine.SetCurrentKey("Bill-to Customer No.");
        SalesShptLine.SetRange("Bill-to Customer No.", SalesHeader."Bill-to Customer No.");
        SalesShptLine.SetRange("Sell-to Customer No.", SalesHeader."Sell-to Customer No.");
        SalesShptLine.SetFilter("Qty. Shipped Not Invoiced", '<>0');
        SalesShptLine.SetRange("Currency Code", SalesHeader."Currency Code");
        SalesShptLine.SetRange("Authorized for Credit Card", false);
        Assert.RecordIsEmpty(SalesShptLine);
    end;

    [Test]
    procedure CheckPartiallyShippedSalesOrder()
    var
        FetchSalesLine: Record "Sales Line";
        ReleaseSalesDoc: Codeunit "Release Sales Document";
        ServiceObjectCount: Integer;
    begin
        // For each shipment of one sales line new Subscription is created
        Initialize();
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Vendor);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item", ServiceCommitmentPackage.Code);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        // Quantity=2; Qty. to Ship=1; Quantity Shipped=Quantity Invoiced=1
        // Post
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", WorkDate(), 2);
        SalesLine.Validate("Qty. to Ship", 1);
        SalesLine.Modify(false);
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        FetchSalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        Assert.AreEqual(1, FetchSalesLine."Quantity Shipped", NotCreatedProperlyErr);
        Assert.AreEqual(1, FetchSalesLine."Quantity Invoiced", NotCreatedProperlyErr);
        // Quantity=2; Qty. to Ship=1; Quantity Shipped=Quantity Invoiced=2
        // Post
        ReleaseSalesDoc.PerformManualReopen(SalesHeader);
        FetchSalesLine.Validate("Shipment Date", WorkDate()); // set shipment date for next delivery
        FetchSalesLine.Validate("Qty. to Ship", 1);
        FetchSalesLine.Modify(false);
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        FetchSalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        Assert.AreEqual(2, FetchSalesLine."Quantity Shipped", NotCreatedProperlyErr);
        Assert.AreEqual(2, FetchSalesLine."Quantity Invoiced", NotCreatedProperlyErr);
        // Number of Subscriptions = initial quantity on order
        ServiceObject.FilterOnItemNo(SalesLine."No.");
        ServiceObjectCount := ServiceObject.Count();
        Assert.AreEqual(2, ServiceObjectCount, NotCreatedProperlyErr);

        SalesServiceCommitment.FilterOnSalesLine(FetchSalesLine);
        SalesServiceCommitment.FindFirst();
        ServiceObject.FindFirst();
        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitment.FindFirst();
        ServiceCommitment.TestField(Amount);
        Assert.AreEqual(ServiceCommitment.Amount, SalesServiceCommitment.Amount * ServiceObject.Quantity / FetchSalesLine.Quantity, NotCreatedProperlyErr);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure CheckRestoreSalesServiceCommitmentFromArchive()
    var
        SalesHeaderArchive: Record "Sales Header Archive";
        ArchiveManagement: Codeunit ArchiveManagement;
    begin
        Initialize();
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Vendor);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandIntInRange(1, 100));
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindSet();

        ArchiveManagement.ArchSalesDocumentNoConfirm(SalesHeader);
        FindSalesHeaderArchive(SalesHeaderArchive, SalesHeader);

        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.DeleteAll(true);

        ArchiveManagement.RestoreSalesDocument(SalesHeaderArchive);

        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.FindSet();
        repeat
            SalesServiceCommitment.FilterOnSalesLine(SalesLine);
            SalesServiceCommitment.FindSet();
        until SalesLine.Next() = 0;
    end;

    [Test]
    procedure CheckSalesLineQtyToInvoiceAfterPartialShipment()
    var
        ReleaseSalesDoc: Codeunit "Release Sales Document";
    begin
        // [SCENARIO] After posting a partial (ship-only) shipment for a subscription item, "Qty. to Invoice" must stay 0.
        //            A subsequent Ship+Invoice posting of the remaining quantity must succeed without error
        Initialize();
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Vendor);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(
            Item, Enum::"Item Service Commitment Type"::"Service Commitment Item", ServiceCommitmentPackage.Code);

        // [GIVEN] Sales order for a subscription item with quantity 2; first shipment covers 1 piece
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", WorkDate(), 2);
        SalesLine.Validate("Qty. to Ship", 1);
        SalesLine.Modify(false);

        // [WHEN] Post ship-only for the first piece
        LibrarySales.PostSalesDocument(SalesHeader, true, false);

        // [THEN] "Qty. to Invoice" on the remaining order line must be 0
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        Assert.AreEqual(0, SalesLine."Qty. to Invoice", '"Qty. to Invoice" must be 0 for subscription item after partial shipment.');

        // [WHEN] Post ship+invoice for the remaining piece - must succeed without error
        ReleaseSalesDoc.PerformManualReopen(SalesHeader);
        SalesLine.Validate("Qty. to Ship", 1);
        SalesLine.Modify(false);
        LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] All quantity has been shipped and "Qty. to Invoice" is still 0
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        Assert.AreEqual(2, SalesLine."Quantity Shipped", '"Quantity Shipped" must equal the full quantity after complete shipment.');
        Assert.AreEqual(0, SalesLine."Qty. to Invoice", '"Qty. to Invoice" must remain 0 for subscription item after full shipment.');
    end;

    [Test]
    procedure CheckSalesLineQtyToInvoiceAfterSalesQuoteToOrder()
    var
        SalesOrder: Record "Sales Header";
        SalesQuoteToOrder: Codeunit "Sales-Quote to Order";
    begin
        Initialize();
        ContractTestLibrary.InitContractsApp();
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item");
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandInt(100));

        SalesQuoteToOrder.SetHideValidationDialog(true);
        SalesQuoteToOrder.Run(SalesHeader);
        SalesQuoteToOrder.GetSalesOrderHeader(SalesOrder);

        SalesLine.SetRange("Document No.", SalesOrder."No.");
        SalesLine.FindFirst();
        repeat
            SalesLine.TestField(SalesLine."Qty. to Invoice", 0);
        until SalesLine.Next() = 0;
    end;

    [Test]
    procedure CheckSalesLineQtyToInvoiceOnCreateSalesOrder()
    var
        Item2: Record Item;
        SalesLine2: Record "Sales Line";
    begin
        // [SCENARIO] Create two sales line , one for Subscription item and one for item with subscription
        Initialize();
        LibrarySetupStorage.Save(DATABASE::"Sales & Receivables Setup");

        // [GIVEN] "Default Item Quantity is set to Yes in Sales & Receivables Setup""
        UpdateDefaultItemQuantityOnSalesSetup(true);

        // [GIVEN] Create Subscription item and Item with subscriptions
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item");
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item2, Enum::"Item Service Commitment Type"::"Sales with Service Commitment");

        // [WHEN] Create new Sales order with two sales line referencing Subscription item and Item with subscription
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandInt(100));
        LibrarySales.CreateSalesLine(SalesLine2, SalesHeader, Enum::"Sales Line Type"::Item, Item2."No.", LibraryRandom.RandInt(100));

        // [THEN] "Qty. to Invoice" must be 0 for Subscription Item
        Assert.AreEqual(SalesLine."Qty. to Invoice", 0, '');

        // [THEN] "Qty. to Invoice" must be the same as Quantity for Item with subscription
        Assert.AreEqual(SalesLine2."Qty. to Invoice", SalesLine2.Quantity, '');

        LibrarySetupStorage.Restore();
        Clear(LibrarySetupStorage);
    end;

    [Test]
    procedure CheckSalesServiceCommitmentArchive()
    var
        SalesServiceCommArchive: Record "Sales Sub. Line Archive";
        ArchiveManagement: Codeunit ArchiveManagement;
        FirstArchiveLineFound: Boolean;
    begin
        Initialize();
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Vendor);

        ServiceCommPackageLine.SetRange("Subscription Package Code", ServiceCommitmentPackage.Code);
        ServiceCommPackageLine.FindSet(true);
        repeat
            ServiceCommPackageLine."Usage Based Billing" := true;
            ServiceCommPackageLine."Usage Based Pricing" := Enum::"Usage Based Pricing"::"Usage Quantity";
            ServiceCommPackageLine."Pricing Unit Cost Surcharge %" := LibraryRandom.RandDec(50, 2);
            ServiceCommPackageLine.Modify(false);
        until ServiceCommPackageLine.Next() = 0;

        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandIntInRange(1, 100));

        ArchiveManagement.ArchSalesDocumentNoConfirm(SalesHeader);

        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.FindSet();
        repeat
            SalesServiceCommitment.FilterOnSalesLine(SalesLine);
            SalesServiceCommitment.FindSet();
            repeat
                if not FirstArchiveLineFound then begin
                    SalesServiceCommArchive.SetRange("Document Type", SalesLine."Document Type");
                    SalesServiceCommArchive.SetRange("Document No.", SalesLine."Document No.");
                    SalesServiceCommArchive.SetRange("Document Line No.", SalesLine."Line No.");
                    SalesServiceCommArchive.SetRange("Doc. No. Occurrence", 1);
                    SalesServiceCommArchive.SetRange("Version No.", 1);
                    SalesServiceCommArchive.FindSet();
                    FirstArchiveLineFound := true;
                end else
                    SalesServiceCommArchive.Next();
                SalesServiceCommArchive.TestField("Item No.", SalesServiceCommitment."Item No.");
                SalesServiceCommArchive.TestField("Package Code", SalesServiceCommitment."Subscription Package Code");
                SalesServiceCommArchive.TestField(Template, SalesServiceCommitment.Template);
                SalesServiceCommArchive.TestField(Description, SalesServiceCommitment.Description);
                SalesServiceCommArchive.TestField("Invoicing via", SalesServiceCommitment."Invoicing via");
                SalesServiceCommArchive.TestField("Extension Term", SalesServiceCommitment."Extension Term");
                SalesServiceCommArchive.TestField("Notice Period", SalesServiceCommitment."Notice Period");
                SalesServiceCommArchive.TestField("Initial Term", SalesServiceCommitment."Initial Term");
                SalesServiceCommArchive.TestField(Partner, SalesServiceCommitment.Partner);
                SalesServiceCommArchive.TestField("Calculation Base Type", SalesServiceCommitment."Calculation Base Type");
                SalesServiceCommArchive.TestField("Billing Base Period", SalesServiceCommitment."Billing Base Period");
                SalesServiceCommArchive.TestField("Calculation Base %", SalesServiceCommitment."Calculation Base %");
                SalesServiceCommArchive.TestField("Sub. Line Start Formula", SalesServiceCommitment."Sub. Line Start Formula");
                SalesServiceCommArchive.TestField("Billing Rhythm", SalesServiceCommitment."Billing Rhythm");
                SalesServiceCommArchive.TestField("Customer Price Group", SalesServiceCommitment."Customer Price Group");
                SalesServiceCommArchive.TestField("Unit Cost", SalesServiceCommitment."Unit Cost");
                SalesServiceCommArchive.TestField("Unit Cost (LCY)", SalesServiceCommitment."Unit Cost (LCY)");
                SalesServiceCommArchive.TestField("Usage Based Billing", SalesServiceCommitment."Usage Based Billing");
                SalesServiceCommArchive.TestField("Usage Based Pricing", SalesServiceCommitment."Usage Based Pricing");
                SalesServiceCommArchive.TestField("Pricing Unit Cost Surcharge %", SalesServiceCommitment."Pricing Unit Cost Surcharge %");
            until SalesServiceCommitment.Next() = 0;
        until SalesLine.Next() = 0;
    end;

    [Test]
    procedure CheckSalesServiceCommitmentAssignmentPerItemServiceCommitmentOption()
    var
        Item2: Record Item;
        Item3: Record Item;
        Item4: Record Item;
    begin
        Initialize();
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Vendor);
        // no Sales Subscription Lines for this item
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales without Service Commitment", ServiceCommitmentPackage.Code);
        // Sales Subscription Lines created for this item
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item2, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        // Sales Subscription Lines created for this item
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item3, Enum::"Item Service Commitment Type"::"Service Commitment Item", ServiceCommitmentPackage.Code);
        // no sales line for this item
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item4, Enum::"Item Service Commitment Type"::"Invoicing Item", ServiceCommitmentPackage.Code);

        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandDec(100, 2));
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);

        Assert.RecordIsEmpty(SalesServiceCommitment);

        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item2."No.", LibraryRandom.RandIntInRange(1, 100));
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindSet();
        CheckAssignedSalesServiceCommitmentValues(SalesServiceCommitment, SalesLine);

        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item3."No.", LibraryRandom.RandIntInRange(1, 100));
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindSet();
        CheckAssignedSalesServiceCommitmentValues(SalesServiceCommitment, SalesLine);

        Commit(); // retain data after asserterror
        asserterror LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item4."No.", LibraryRandom.RandIntInRange(1, 100));

        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, '');
        asserterror LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item4."No.", LibraryRandom.RandIntInRange(1, 100));
    end;

    [Test]
    procedure CheckSalesServiceCommitmentAssignmentPerSalesDocumentType()
    var
        i: Integer;
    begin
        Initialize();

        for i := 0 to 5 do begin
            ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
            LibrarySales.CreateSalesHeader(SalesHeader, Enum::"Sales Document Type".FromInteger(i), '');
            LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandIntInRange(1, 100));
            SalesServiceCommitment.FilterOnSalesLine(SalesLine);
            case SalesHeader."Document Type" of
                Enum::"Sales Document Type"::Quote,
                Enum::"Sales Document Type"::Order,
                Enum::"Sales Document Type"::"Blanket Order":
                    Assert.RecordIsNotEmpty(SalesServiceCommitment);
                Enum::"Sales Document Type"::Invoice, Enum::"Sales Document Type"::"Credit Memo":
                    Assert.RecordIsEmpty(SalesServiceCommitment);
            end;
        end;
    end;

    [Test]
    procedure CheckSalesServiceCommitmentBaseAmountCalculation()
    var
        ExpectedCalculationBaseAmount: Decimal;
        UnexpectedValueTok: Label 'Unexpected value of %1 for %2. Partner: %3, Calculation Base Type: %4', Locked = true;
    begin
        // Creates Subscription Packages with Subscription Package Lines with combinations of Customer/Vendor and Calculation Base Type
        // Customer - Item Price
        // Customer - Document Price
        // Customer - Document Price and Discount
        // Vendor - Item Price
        // Vendor - Document Price

        Initialize(); // Customer - Item Price
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Customer, Enum::"Calculation Base Type"::"Document Price");
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Customer, Enum::"Calculation Base Type"::"Document Price And Discount");
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Vendor, Enum::"Calculation Base Type"::"Item Price");
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Vendor, Enum::"Calculation Base Type"::"Document Price");
        SetupServiceCommitmentItemAndSalesLineWithServiceCommitments(Item);

        SalesServiceCommitment.FilterOnSalesLine(SalesLine);

        // Customer
        ExpectedCalculationBaseAmount := Item."Unit Price";
        SalesServiceCommitment.SetRange(Partner, Enum::"Service Partner"::Customer);
        SalesServiceCommitment.SetRange("Calculation Base Type", Enum::"Calculation Base Type"::"Item Price");
        SalesServiceCommitment.FindFirst();
        Assert.AreEqual(ExpectedCalculationBaseAmount, SalesServiceCommitment."Calculation Base Amount", StrSubstNo(UnexpectedValueTok, SalesServiceCommitment.FieldCaption("Calculation Base Amount"), SalesServiceCommitment.TableCaption(), SalesServiceCommitment.Partner, SalesServiceCommitment."Calculation Base Type"));

        SalesLine.Validate("Unit Price", LibraryRandom.RandDec(10000, 2));
        SalesLine.Modify(false);
        ExpectedCalculationBaseAmount := SalesLine."Unit Price";
        SalesServiceCommitment.SetRange("Calculation Base Type", Enum::"Calculation Base Type"::"Document Price");
        SalesServiceCommitment.FindFirst();
        Assert.AreEqual(ExpectedCalculationBaseAmount, SalesServiceCommitment."Calculation Base Amount", StrSubstNo(UnexpectedValueTok, SalesServiceCommitment.FieldCaption("Calculation Base Amount"), SalesServiceCommitment.TableCaption(), SalesServiceCommitment.Partner, SalesServiceCommitment."Calculation Base Type"));

        SalesLine.Validate("Line Discount %", LibraryRandom.RandDec(100, 2));
        SalesLine.Modify(false);
        ExpectedCalculationBaseAmount := SalesLine."Unit Price";
        SalesServiceCommitment.SetRange("Calculation Base Type", Enum::"Calculation Base Type"::"Document Price And Discount");
        SalesServiceCommitment.FindFirst();
        Assert.AreEqual(ExpectedCalculationBaseAmount, SalesServiceCommitment."Calculation Base Amount", StrSubstNo(UnexpectedValueTok, SalesServiceCommitment.FieldCaption("Calculation Base Amount"), SalesServiceCommitment.TableCaption(), SalesServiceCommitment.Partner, SalesServiceCommitment."Calculation Base Type"));
        SalesServiceCommitment.TestField("Discount %", SalesLine."Line Discount %");

        // Vendor
        ExpectedCalculationBaseAmount := Item."Unit Cost";
        SalesServiceCommitment.SetRange(Partner, Enum::"Service Partner"::Vendor);
        SalesServiceCommitment.SetRange("Calculation Base Type", Enum::"Calculation Base Type"::"Item Price");
        SalesServiceCommitment.FindFirst();
        Assert.AreEqual(ExpectedCalculationBaseAmount, SalesServiceCommitment."Calculation Base Amount", StrSubstNo(UnexpectedValueTok, SalesServiceCommitment.FieldCaption("Calculation Base Amount"), SalesServiceCommitment.TableCaption(), SalesServiceCommitment.Partner, SalesServiceCommitment."Calculation Base Type"));

        SalesLine.Validate("Unit Cost (LCY)", LibraryRandom.RandDec(10000, 2));
        SalesLine.Modify(false);
        ExpectedCalculationBaseAmount := SalesLine."Unit Cost";
        SalesServiceCommitment.SetRange("Calculation Base Type", Enum::"Calculation Base Type"::"Document Price");
        SalesServiceCommitment.FindFirst();
        Assert.AreEqual(ExpectedCalculationBaseAmount, SalesServiceCommitment."Calculation Base Amount", StrSubstNo(UnexpectedValueTok, SalesServiceCommitment.FieldCaption("Calculation Base Amount"), SalesServiceCommitment.TableCaption(), SalesServiceCommitment.Partner, SalesServiceCommitment."Calculation Base Type"));
    end;

    [Test]
    procedure CheckCalculationBaseAmountEqualsSalesLineUnitPriceIncludingVAT()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        CalcBaseAmtMustEqualUnitPriceWithVATErr: Label 'Calculation Base Amount must equal the unit price when Prices Including VAT is enabled.', Locked = true;
    begin
        // [SCENARIO] When Prices Including VAT is enabled on the Sales Header, the Calculation Base Amount
        // on the Sales Subscription Line stores the VAT-inclusive unit price as-is (same as Sales Line Unit Price).

        // [GIVEN] A subscription item with a non-zero VAT%, and a Sales Order with Prices Including VAT = true
        Initialize();
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Customer, Enum::"Calculation Base Type"::"Document Price");
        SetupItemCustomerAndSalesHeaderWithVAT(VATPostingSetup);
        SalesHeader.Validate("Prices Including VAT", true);
        SalesHeader.Modify(true);

        // [WHEN] A sales line is created with the subscription item
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", 1);

        // [THEN] Calculation Base Amount equals the unit price as stored on the sales line (VAT-inclusive)
        FindCustomerDocumentPriceSalesServiceCommitment();
        Assert.AreEqual(
            SalesLine."Unit Price",
            SalesServiceCommitment."Calculation Base Amount",
            CalcBaseAmtMustEqualUnitPriceWithVATErr);
    end;

    [Test]
    procedure CheckCalculationBaseAmountEqualsSalesLineUnitPriceExcludingVAT()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        CalcBaseAmtMustEqualUnitPriceNoVATErr: Label 'Calculation Base Amount must equal unit price when Prices Including VAT is disabled.', Locked = true;
    begin
        // [SCENARIO] When Prices Including VAT is disabled (default), the Calculation Base Amount on the
        // Sales Subscription Line equals the unit price directly, with no VAT adjustment.

        // [GIVEN] A subscription item with a non-zero VAT%, and a Sales Order with Prices Including VAT = false
        Initialize();
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Customer, Enum::"Calculation Base Type"::"Document Price");
        SetupItemCustomerAndSalesHeaderWithVAT(VATPostingSetup);

        // [WHEN] A sales line is created with the subscription item (Prices Including VAT = false by default)
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", 1);

        // [THEN] Calculation Base Amount equals the unit price without any VAT adjustment
        FindCustomerDocumentPriceSalesServiceCommitment();
        Assert.AreEqual(
            SalesLine."Unit Price",
            SalesServiceCommitment."Calculation Base Amount",
            CalcBaseAmtMustEqualUnitPriceNoVATErr);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure CheckCalculationBaseAmountRecalculatedOnPricesIncludingVATChange()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        InitCalcBaseAmtMustEqualUnitPriceErr: Label 'Initial Calculation Base Amount must equal unit price when Prices Including VAT is disabled.', Locked = true;
        CalcBaseAmtMustEqualUpdatedUnitPriceErr: Label 'Calculation Base Amount must equal the updated unit price when Prices Including VAT is toggled on.', Locked = true;
        CalcBaseAmtMustRevertToUnitPriceErr: Label 'Calculation Base Amount must revert to unit price when Prices Including VAT is toggled off.', Locked = true;
    begin
        // [SCENARIO] Toggling Prices Including VAT on a Sales Header triggers recalculation of the
        // Calculation Base Amount on all existing Sales Subscription Lines using the VAT factor,
        // preserving any manual edits rather than recalculating from scratch.

        // [GIVEN] A Sales Order with Prices Including VAT = false and an existing subscription line
        Initialize();
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Customer, Enum::"Calculation Base Type"::"Document Price");
        SetupItemCustomerAndSalesHeaderWithVAT(VATPostingSetup);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", 1);
        FindCustomerDocumentPriceSalesServiceCommitment();
        Assert.AreEqual(
            SalesLine."Unit Price",
            SalesServiceCommitment."Calculation Base Amount",
            InitCalcBaseAmtMustEqualUnitPriceErr);

        // [WHEN] Prices Including VAT is toggled to true on the Sales Header
        SalesHeader.Validate("Prices Including VAT", true);
        SalesHeader.Modify(true);

        // [THEN] Calculation Base Amount is updated to match the new VAT-inclusive unit price
        SalesLine.Find();
        SalesServiceCommitment.Find();
        Assert.AreEqual(
            SalesLine."Unit Price",
            SalesServiceCommitment."Calculation Base Amount",
            CalcBaseAmtMustEqualUpdatedUnitPriceErr);

        // [WHEN] Prices Including VAT is toggled back to false
        SalesHeader.Validate("Prices Including VAT", false);
        SalesHeader.Modify(true);

        // [THEN] Calculation Base Amount reverts to the VAT-exclusive unit price
        SalesLine.Find();
        SalesServiceCommitment.Find();
        Assert.AreEqual(
            SalesLine."Unit Price",
            SalesServiceCommitment."Calculation Base Amount",
            CalcBaseAmtMustRevertToUnitPriceErr);
    end;

    [Test]
    procedure CheckSubscriptionLineCalculationBaseAmountExcludesVATAfterPosting()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        ExpectedNetBaseAmount: Decimal;
        PostedSubLineCalcBaseAmtMustBeNetErr: Label 'Posted Subscription Line Calculation Base Amount must be the net (VAT-exclusive) amount when Prices Including VAT was enabled.', Locked = true;
    begin
        // [SCENARIO] When a Sales Order with Prices Including VAT is posted, the resulting Subscription Line
        // Calculation Base Amount must be the VAT-exclusive (net) amount.

        // [GIVEN] A subscription item with a non-zero VAT%, and a Sales Order with Prices Including VAT = true
        Initialize();
        // Use the single package line from Initialize: set Calculation Base Type = Document Price and Calculation Base % = 100
        // so that Calculation Base Amount exactly equals the Sales Line Unit Price (no scaling).
        ServiceCommPackageLine."Calculation Base Type" := Enum::"Calculation Base Type"::"Document Price";
        ServiceCommPackageLine."Calculation Base %" := 100;
        ServiceCommPackageLine.Modify(false);
        SetupItemCustomerAndSalesHeaderWithVAT(VATPostingSetup);
        SalesHeader.Validate("Prices Including VAT", true);
        SalesHeader.Modify(true);

        // [WHEN] A sales line is created, the unit price is set, and the order is posted (shipped)
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", WorkDate(), 1);
        SalesLine.Validate("Unit Price", LibraryRandom.RandDecInRange(100, 200, 2));
        SalesLine.Modify(true);
        Currency.InitRoundingPrecision();
        ExpectedNetBaseAmount := Round(
            SalesLine."Unit Price" / (1 + VATPostingSetup."VAT %" / 100),
            Currency."Unit-Amount Rounding Precision");
        LibrarySales.PostSalesDocument(SalesHeader, true, false);

        // [THEN] The posted Subscription Line Calculation Base Amount is the net (VAT-exclusive) amount
        ServiceObject.FilterOnItemNo(Item."No.");
        ServiceObject.FindFirst();
        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitment.SetRange(Partner, Enum::"Service Partner"::Customer);
        ServiceCommitment.FindFirst();
        Assert.AreEqual(
            ExpectedNetBaseAmount,
            ServiceCommitment."Calculation Base Amount",
            PostedSubLineCalcBaseAmtMustBeNetErr);
    end;

    [Test]
    procedure CheckSalesServiceCommitmentDiscountCalculation()
    var
        DiscountAmount: Decimal;
        DiscountPercent: Decimal;
        ExpectedDiscountAmount: Decimal;
        ExpectedDiscountPercent: Decimal;
        ServiceAmountInt: Integer;
    begin
        Initialize();
        SetupServiceCommitmentItemAndSalesLineWithServiceCommitments(Item);

        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindFirst();

        SalesServiceCommitment.TestField("Discount %", 0);
        SalesServiceCommitment.TestField("Discount Amount", 0);
        Currency.InitRoundingPrecision();

        DiscountPercent := LibraryRandom.RandDec(50, 2);
        ExpectedDiscountAmount := Round(SalesServiceCommitment.Amount * DiscountPercent / 100, Currency."Amount Rounding Precision");
        SalesServiceCommitment.Validate("Discount %", DiscountPercent);
        SalesServiceCommitment.TestField("Discount Amount", ExpectedDiscountAmount);

        Evaluate(ServiceAmountInt, Format(SalesServiceCommitment.Amount, 0, '<Integer>'));
        DiscountAmount := LibraryRandom.RandDec(ServiceAmountInt, 2);
        ExpectedDiscountPercent := Round(DiscountAmount / Round((SalesServiceCommitment.Price * SalesLine.Quantity), Currency."Amount Rounding Precision") * 100, 0.00001);
        SalesServiceCommitment.Validate("Discount Amount", DiscountAmount);
        SalesServiceCommitment.TestField("Discount %", ExpectedDiscountPercent);
    end;

    [Test]
    procedure SalesServiceCommitmentAmountIsZeroWithFullDiscountWhenPriceEndsOnHalfCent()
    begin
        // [SCENARIO] A Sales Subscription Line with a 100 % discount has Amount 0 and never a rounding difference, even if Price * Quantity ends on a half cent

        // [GIVEN] Sales Subscription Line with Quantity 1
        Initialize();
        SetupServiceCommitmentItem(Item);
        SetupSalesLineWithSalesServiceCommitments(1);
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindFirst();
        Currency.InitRoundingPrecision();

        // [GIVEN] Price ends on a half cent (141.355)
        SalesServiceCommitment.Validate(Price, 141.355);
        SalesServiceCommitment.TestField(Price, 141.355);

        // [WHEN] Discount % is set to 100
        SalesServiceCommitment.Validate("Discount %", 100);

        // [THEN] Discount Amount equals the rounded amount and Amount is 0 (not -0.01)
        SalesServiceCommitment.TestField("Discount Amount", Round(141.355, Currency."Amount Rounding Precision"));
        SalesServiceCommitment.TestField(Amount, 0);
    end;

    [Test]
    procedure NegativeValuesAreExpectedWhenSalesServiceCommitmentWithDiscountIsChanged()
    begin
        // [SCENARIO] When Calculation Base % on Sales Service Commitment with Discount is changed, negative values in Calculation Base amount, Price and Service Amount are expected

        // [GIVEN] Create Sales Service Commitment for Service Commitment Item with Discount
        ClearAll();
        ContractTestLibrary.CreateServiceCommitmentTemplateWithDiscount(ServiceCommitmentTemplate);
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage, ServiceCommPackageLine);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item", ServiceCommitmentPackage.Code);
        SetupSalesLineWithSalesServiceCommitments(LibraryRandom.RandDec(10, 0));
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindFirst();

        // [WHEN] Change Calculation Base % on Sales Service Commitment
        SalesServiceCommitment.Validate("Calculation Base %", LibraryRandom.RandDec(100, 0));

        // [THEN] Calculation Base Amount, Price and Service Amount are recalculated and have negative values
        Assert.IsTrue(SalesServiceCommitment."Calculation Base Amount" < 0, 'Calculation Base Amount in Sales Service Commitment should be negative');
        Assert.IsTrue(SalesServiceCommitment.Price < 0, 'Price in Sales Service Commitment should be negative');
        Assert.IsTrue(SalesServiceCommitment.Amount < 0, 'Service Amount in Sales Service Commitment should be negative');
    end;

    [Test]
    [HandlerFunctions('AssignServiceCommitmentsModalPageHandler')]
    procedure CheckSalesServiceCommitmentPackageFilterForSalesLine()
    begin
        // Create three Subscription Packages and assign them to one Item. First Serv. Comm. Package is set as Standard
        Initialize();
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        SetupAdditionalServiceCommPackageAndAssignToItem();
        SetupAdditionalServiceCommPackageAndAssignToItem();

        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandIntInRange(1, 100));
        TestSalesServiceCommitmentPackageFilterForSalesLine(SalesLine, true);
        TestSalesServiceCommitmentPackageFilterForSalesLine(SalesLine, false);
    end;

    [Test]
    procedure CheckSalesServiceCommitmentPartialMakeOrderFromBlanketOrder()
    var
        SalesOrder: Record "Sales Header";
        BlanketSalesOrderToOrder: Codeunit "Blanket Sales Order to Order";
    begin
        Initialize();
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Vendor);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Blanket Order", '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandIntInRange(2, 100));
        SalesLine.Validate("Qty. to Ship", 1);
        SalesLine.Modify(false);

        Clear(BlanketSalesOrderToOrder);
        BlanketSalesOrderToOrder.SetHideValidationDialog(true);
        BlanketSalesOrderToOrder.Run(SalesHeader);
        BlanketSalesOrderToOrder.GetSalesOrderHeader(SalesOrder);

        SalesLine.Reset();
        SalesLine.SetRange("Document Type", SalesOrder."Document Type");
        SalesLine.SetRange("Document No.", SalesOrder."No.");
        SalesLine.FindSet();
        repeat
            SalesServiceCommitment.FilterOnSalesLine(SalesLine);
            SalesServiceCommitment.FindSet();
            repeat
                SalesServiceCommitment.TestField(Amount, Round(SalesServiceCommitment.Price, 0.01));
            until SalesServiceCommitment.Next() = 0;
        until SalesLine.Next() = 0;
    end;

    [Test]
    procedure CheckSalesServiceCommitmentPriceCalculation()
    var
        ExpectedPrice: Decimal;
    begin
        Initialize();
        SetupServiceCommitmentItemAndSalesLineWithServiceCommitments(Item);
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindFirst();
        Currency.InitRoundingPrecision();
        ExpectedPrice := Round(SalesServiceCommitment."Calculation Base Amount" * SalesServiceCommitment."Calculation Base %" / 100, Currency."Unit-Amount Rounding Precision");
        SalesServiceCommitment.TestField(Price, ExpectedPrice);
    end;

    [Test]
    procedure CheckSalesServiceCommitmentServiceAmountCalculation()
    var
        ChangedCalculationBaseAmount: Decimal;
        DiscountPercent: Decimal;
        ExpectedServiceAmount: Decimal;
        Price: Decimal;
        ServiceAmountBiggerThanPrice: Decimal;
    begin
        Initialize();
        SetupServiceCommitmentItemAndSalesLineWithServiceCommitments(Item);

        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindFirst();

        Currency.InitRoundingPrecision();
        Price := Round(SalesServiceCommitment."Calculation Base Amount" * SalesServiceCommitment."Calculation Base %" / 100, Currency."Unit-Amount Rounding Precision");
        ExpectedServiceAmount := Round(SalesLine.Quantity * Price, Currency."Amount Rounding Precision");
        SalesServiceCommitment.TestField(Amount, ExpectedServiceAmount);

        ChangedCalculationBaseAmount := LibraryRandom.RandDec(1000, 2);
        SalesServiceCommitment.Validate("Calculation Base Amount", ChangedCalculationBaseAmount);

        ExpectedServiceAmount := Round((SalesServiceCommitment.Price * SalesLine.Quantity), Currency."Amount Rounding Precision");
        SalesServiceCommitment.TestField(Amount, ExpectedServiceAmount);

        DiscountPercent := LibraryRandom.RandDec(100, 2);
        SalesServiceCommitment.Validate("Discount %", DiscountPercent);

        ExpectedServiceAmount := ExpectedServiceAmount - Round(ExpectedServiceAmount * DiscountPercent / 100, Currency."Amount Rounding Precision");
        SalesServiceCommitment.TestField(Amount, ExpectedServiceAmount);

        ServiceAmountBiggerThanPrice := SalesServiceCommitment.Price * (SalesLine.Quantity + 1);
        asserterror SalesServiceCommitment.Validate(Amount, ServiceAmountBiggerThanPrice);
    end;

    [Test]
    procedure CheckSalesServiceCommitmentsInBlanketOrderOnAfterMakeOrder()
    var
        SalesOrder: Record "Sales Header";
        BlanketSalesOrderToOrder: Codeunit "Blanket Sales Order to Order";
    begin
        Initialize();
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Vendor);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Blanket Order", '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandIntInRange(2, 100));
        SalesLine.Validate("Qty. to Ship", 1);
        SalesLine.Modify(false);

        Clear(BlanketSalesOrderToOrder);
        BlanketSalesOrderToOrder.SetHideValidationDialog(true);
        BlanketSalesOrderToOrder.Run(SalesHeader);
        BlanketSalesOrderToOrder.GetSalesOrderHeader(SalesOrder);

        SalesLine.Reset();
        SalesLine.SetRange("Document Type", SalesOrder."Document Type");
        SalesLine.SetRange("Document No.", SalesOrder."No.");
        SalesLine.FindSet();
        repeat
            SalesServiceCommitment.FilterOnSalesLine(SalesLine);
            SalesServiceCommitment.FindSet();
        until SalesLine.Next() = 0;
    end;

    [Test]
    procedure CheckServiceStartDateCalculationFromDateFormulaAfterInsertServCommFromSalesLine()
    begin
        Initialize();
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Vendor);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", WorkDate(), LibraryRandom.RandInt(100));
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        Evaluate(SalesServiceCommitment."Sub. Line Start Formula", '<1M>');
        SalesServiceCommitment.ModifyAll(SalesServiceCommitment."Agreed Sub. Line Start Date", 0D, false);
        SalesServiceCommitment.FindFirst();
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        ServiceObject.FilterOnItemNo(Item."No.");
        ServiceObject.FindFirst();
        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitment.FindFirst();
        Assert.AreEqual(ServiceCommitment."Subscription Line Start Date", CalcDate(SalesServiceCommitment."Sub. Line Start Formula", SalesLine."Shipment Date"), NotCreatedProperlyErr);
    end;

    [Test]
    procedure CheckShippedNotInvoicedIsZeroForServiceCommitmentItemAfterPostingSalesOrder()
    begin
        Initialize();
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item");
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandInt(10));
        LibrarySales.PostSalesDocument(SalesHeader, true, false);
        SalesHeader.Get(Enum::"Sales Document Type"::Order, SalesHeader."No.");
        SalesHeader.TestField("Shipped Not Invoiced", false);
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.FindFirst();
        SalesLine.TestField("Qty. Shipped Not Invoiced", 0);
        SalesLine.TestField("Qty. Shipped Not Invd. (Base)", 0);
        SalesLine.TestField("Shipped Not Invoiced", 0);
        SalesLine.TestField("Shipped Not Invoiced (LCY)", 0);
        SalesLine.TestField("Shipped Not Inv. (LCY) No VAT", 0);
    end;

    [Test]
    procedure CheckVatCalculationForServiceCommitmentRhythmInReports()
    var
        Item2: Record Item;
        Item3: Record Item;
        Item4: Record Item;
        TempSalesServiceCommitmentBuff: Record "Sales Service Commitment Buff." temporary;
        ExpectedVATAmount: Decimal;
        ItemVATPercent: Decimal;
        UniqueRhythmDictionary: Dictionary of [Code[20], Text];
    begin
        // [SCENARIO] CalcVATAmountLines correctly prorates subscription amounts by billing rhythm/period
        // and groups buffer rows by (rhythm + base period + VAT rate). The expected VAT is calculated
        // manually using the proration formula: Amount / (BasePeriodMonths / RhythmMonths) * VAT%.

        // [GIVEN] A Sales Order with four subscription lines covering three rhythm/period combinations:
        //   - Item  (VAT rate A): Billing Rhythm <1M>, Billing Base Period <12M>  → prorated as Amount/12*1
        //   - Item4 (VAT rate B): Billing Rhythm <1M>, Billing Base Period <12M>  → same rhythm, different VAT rate
        //                         (produces a second buffer row for the same rhythm combination)
        //   - Item2 (VAT rate A): Billing Rhythm <3M>, Billing Base Period <12M>  → prorated as Amount/12*3
        //   - Item3 (VAT rate A): Billing Rhythm <3M>, Billing Base Period <2Y>   → prorated as Amount/24*3
        Initialize();
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        if SalesHeader."Currency Code" = '' then
            Currency.InitRoundingPrecision()
        else
            Currency.Get(SalesHeader."Currency Code");
        ExpectedVATAmount := 0;

        // Item — Billing Rhythm <1M>, Billing Base Period <12M>, VAT rate A
        SetupSalesLineForTotalAndVatCalculation(Item, true);
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindFirst();
        ExpectedVATAmount += Round((SalesServiceCommitment.Amount / 12 * 1) * SalesLine."VAT %" / 100, Currency."Amount Rounding Precision", Currency.VATRoundingDirection());

        // Item4 — same rhythm <1M>/<12M> but a different VAT rate (B), so it lands in a separate buffer row
        ItemVATPercent := SalesLine."VAT %";
        SetupSalesLineForTotalAndVatCalculation(Item4, true);
        ReassignSalesLineToDifferentVATGroup(ItemVATPercent);
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindFirst();
        ExpectedVATAmount += Round((SalesServiceCommitment.Amount / 12 * 1) * SalesLine."VAT %" / 100, Currency."Amount Rounding Precision", Currency.VATRoundingDirection());

        // Item2 — Billing Rhythm <3M>, Billing Base Period <12M>
        SetupSalesLineForTotalAndVatCalculation(Item2, true);
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindFirst();
        Evaluate(SalesServiceCommitment."Billing Rhythm", '3M');
        SalesServiceCommitment.Modify(false);
        ExpectedVATAmount += (SalesServiceCommitment.Amount / 12 * 3) * SalesLine."VAT %" / 100;

        // Item3 — Billing Rhythm <3M>, Billing Base Period <2Y>
        SetupSalesLineForTotalAndVatCalculation(Item3, true);
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindFirst();
        Evaluate(SalesServiceCommitment."Billing Base Period", '<2Y>');
        Evaluate(SalesServiceCommitment."Billing Rhythm", '<3M>');
        SalesServiceCommitment.Modify(false);
        ExpectedVATAmount += (SalesServiceCommitment.Amount / 24 * 3) * SalesLine."VAT %" / 100;
        ExpectedVATAmount := Round(ExpectedVATAmount, Currency."Amount Rounding Precision", Currency.VATRoundingDirection());

        // [WHEN] VAT amount lines are calculated for the Sales Order
        SalesServiceCommitment.CalcVATAmountLines(SalesHeader, TempSalesServiceCommitmentBuff, UniqueRhythmDictionary);

        // [THEN] The buffer contains one row per unique (rhythm + base period + VAT rate) combination.
        // There are 3 unique rhythm/period combinations (UniqueRhythmDictionary.Count), but the <1M>/<12M>
        // combination has two VAT rates (A and B), producing one extra row → Count + 1 rows in total.
        Assert.RecordCount(TempSalesServiceCommitmentBuff, UniqueRhythmDictionary.Count + 1);
        // [THEN] The summed VAT amount across all buffer rows matches the manually prorated expected amount.
        TempSalesServiceCommitmentBuff.CalcSums("VAT Amount");
        Assert.AreEqual(ExpectedVATAmount, TempSalesServiceCommitmentBuff."VAT Amount", 'Service Items VAT Amount not calculated properly.');
    end;

    [Test]
    procedure CreateServiceObjectWithItemTrackingCodeWithoutSNSpecificFlag()
    begin
        // Check that Subscription is created with Item with Item Tracking Code without SNSpecific flag
        Initialize();
        CreateSalesServiceCommitmentItemWithSNSpecificTracking(false, false);
        CreateSalesDocumentAndLineWithRandomQuantity("Sales Document Type"::Order);
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        ServiceObject.FilterOnItemNo(Item."No.");

        Assert.RecordCount(ServiceObject, 1);
        ServiceObject.FindFirst();
        ServiceObject.TestField("Serial No.", '');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure DoNotCreateServiceObjectFromSalesWhenShippingWithNegativeQuantity()
    var
        CustomerPriceGroup: Record "Customer Price Group";
        CustomerReference: Text;
    begin
        // [SCENARIO] No Subscription is created when shipping a sales order with a negative quantity for a subscription item.
        Initialize();

        // [GIVEN] A sales order with a subscription item that has a negative quantity
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment");
        LibrarySales.CreateCustomer(Customer);
        LibrarySales.CreateCustomerPriceGroup(CustomerPriceGroup);
        Customer.Validate("Customer Price Group", CustomerPriceGroup.Code);
        Customer.Modify(false);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");
        CustomerReference := CopyStr(LibraryRandom.RandText(MaxStrLen(SalesHeader."Your Reference")), 1, MaxStrLen(SalesHeader."Your Reference"));
        SalesHeader."Your Reference" := CopyStr(CustomerReference, 1, MaxStrLen(SalesHeader."Your Reference"));
        SalesHeader.Modify(false);

        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", -LibraryRandom.RandInt(100));

        // [WHEN] The sales order is shipped
        LibrarySales.PostSalesDocument(SalesHeader, true, false);

        // [THEN] No Subscription is created for the item
        ServiceObject.FilterOnItemNo(Item."No.");
        ServiceObject.SetRange("Customer Reference", CustomerReference);
        Assert.RecordIsEmpty(ServiceObject);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure DoNotCreateServiceObjectWithSerialNoOnShipSalesOrderWithNegativeQuantity()
    begin
        // [SCENARIO] Shipping a sales order with a negative quantity for a serial no. tracked subscription item does not create duplicate Subscriptions.
        Initialize();

        // [GIVEN] Subscriptions with serial numbers exist from a previously shipped sales order
        CreateAndPostSalesDocumentWithSerialNo(true, true);
        CheckThatOnlyOneServiceObjectWithSerialNoExists();

        // [WHEN] A new sales order with the same item and negative quantity is shipped with serial no. tracking
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", -NoOfServiceObjects);
        CreateSalesLineItemTrackingAndPostSalesDocument(-1, true, false);

        // [THEN] No additional Subscriptions are created; only the original ones still exist
        CheckThatOnlyOneServiceObjectWithSerialNoExists();
    end;

    [Test]
    procedure ExpectErrorOnAssignServiceCommitmentWithInvoicingViaContract()
    begin
        // Expect error if Invoicing Via No. is empty
        Initialize();
        ServiceCommPackageLine."Invoicing Item No." := '';
        ServiceCommPackageLine.Modify(false);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');

        asserterror LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", WorkDate(), 1);
    end;

    [Test]
    procedure ExpectErrorOnInsertSalesServiceCommitmentWithoutBillingRhythm()
    begin
        Initialize();
        ContractTestLibrary.InitContractsApp();
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Invoicing Item");
        SetupServiceCommitmentTemplate();
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage, ServiceCommPackageLine);
        ContractTestLibrary.InitServiceCommitmentPackageLineFields(ServiceCommPackageLine);        // Sales Subscription Lines created for this item
        Evaluate(ServiceCommPackageLine."Billing Rhythm", '');
        ServiceCommPackageLine.Modify(false);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);

        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, '');
        asserterror LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandIntInRange(1, 100));
    end;

    [Test]
    procedure ExpectErrorOnInsertSalesServiceCommitmentWithoutInvoicingItemNo()
    begin
        Initialize();
        ContractTestLibrary.InitContractsApp();
        ContractTestLibrary.CreateServiceCommitmentTemplate(ServiceCommitmentTemplate);
        ServiceCommitmentTemplate."Calculation Base %" := LibraryRandom.RandDecInRange(0, 100, 2);
        Evaluate(ServiceCommitmentTemplate."Billing Base Period", '<12M>');
        ServiceCommitmentTemplate.Modify(false);
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage, ServiceCommPackageLine);
        ContractTestLibrary.InitServiceCommitmentPackageLineFields(ServiceCommPackageLine);        // Sales Subscription Lines created for this item
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);

        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, '');
        asserterror LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandIntInRange(1, 100));
    end;

    [Test]
    procedure ExpectErrorOnMergeContractLinesWithDifferentSerialNo()
    var
        CustomerContract: Record "Customer Subscription Contract";
        CustomerContractLine: Record "Cust. Sub. Contract Line";
    begin
        Initialize();
        CreateAndPostSalesDocumentWithSerialNo(true, true);
        ContractTestLibrary.CreateCustomerContract(CustomerContract, Customer."No.");

        ServiceObject.Reset();
        ServiceObject.SetFilter("Serial No.", '<>%1', '');
        ServiceObject.FindFirst();
        repeat
            ContractTestLibrary.AssignServiceObjectForItemToCustomerContract(CustomerContract, ServiceObject, false);
        until ServiceObject.Next() = 0;

        CustomerContractLine.Reset();
        CustomerContractLine.SetRange("Subscription Contract No.", CustomerContract."No.");
        asserterror CustomerContractLine.MergeContractLines(CustomerContractLine);
    end;

    [Test]
    procedure ExpectErrorOnModifySalesServiceCommitmentIfSalesOrderIsReleased()
    begin
        Initialize();
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Vendor);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", WorkDate(), LibraryRandom.RandInt(100));
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindFirst();

        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        SalesServiceCommitment.Price := LibraryRandom.RandDec(1000, 2);
        asserterror SalesServiceCommitment.Modify(true);
    end;

    [Test]
    [HandlerFunctions('AssignServiceCommitmentsCountingModalPageHandler,StrMenuHandler')]
    procedure ExplodeBOMOffersSubscriptionPackagesOncePerComponent()
    var
        BOMItem: Record Item;
        ComponentItem1: Record Item;
        ComponentItem2: Record Item;
        ComponentSalesLine: Record "Sales Line";
        StandardPackageCode1: Code[20];
        StandardPackageCode2: Code[20];
    begin
        // [SCENARIO] Exploding the BOM of an Item offers the Subscription Packages exactly once per exploded component

        // [GIVEN] Assembly Item with two components, each with a standard and an additional Subscription Package
        Initialize();
        LibraryAssembly.CreateItem(BOMItem, Item."Costing Method"::Standard, Item."Replenishment System"::Assembly, '', '');
        CreateComponentItemWithAdditionalServiceCommPackage(BOMItem."No.", ComponentItem1, StandardPackageCode1);
        CreateComponentItemWithAdditionalServiceCommPackage(BOMItem."No.", ComponentItem2, StandardPackageCode2);

        // [GIVEN] Sales Order with a Sales Line for the Assembly Item
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, BOMItem."No.", WorkDate(), LibraryRandom.RandIntInRange(1, 10));

        // [WHEN] The BOM is exploded
        Codeunit.Run(Codeunit::"Sales-Explode BOM", SalesLine);

        // [THEN] The Assign Subscription Lines page has been opened exactly once per component
        Assert.AreEqual(2, AssignSubscriptionLinesOpenedCount, AssignSubscriptionLinesOpenedPerComponentErr);

        // [THEN] Every component Sales Line holds the Subscription Lines of its standard Subscription Package only
        VerifySalesSubscriptionLinesFromStandardPackageOnly(ComponentItem1."No.", StandardPackageCode1);
        VerifySalesSubscriptionLinesFromStandardPackageOnly(ComponentItem2."No.", StandardPackageCode2);
        ComponentSalesLine.SetRange("Document Type", SalesHeader."Document Type");
        ComponentSalesLine.SetRange("Document No.", SalesHeader."No.");
        ComponentSalesLine.SetRange(Type, Enum::"Sales Line Type"::Item);
        ComponentSalesLine.SetFilter("No.", '%1|%2', ComponentItem1."No.", ComponentItem2."No.");
        Assert.RecordCount(ComponentSalesLine, 2);
    end;

    [Test]
    procedure InsertSalesServiceCommitmentWithInvoiceViaSalesWithoutInvoicingItemNo()
    begin
        Initialize();
        ContractTestLibrary.InitContractsApp();
        ContractTestLibrary.CreateServiceCommitmentTemplate(ServiceCommitmentTemplate);
        ServiceCommitmentTemplate."Calculation Base %" := LibraryRandom.RandDecInRange(0, 100, 2);
        Evaluate(ServiceCommitmentTemplate."Billing Base Period", '<12M>');
        ServiceCommitmentTemplate."Invoicing via" := ServiceCommitmentTemplate."Invoicing via"::Sales;
        ServiceCommitmentTemplate.Modify(false);
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage, ServiceCommPackageLine);
        ContractTestLibrary.InitServiceCommitmentPackageLineFields(ServiceCommPackageLine);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);

        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandIntInRange(1, 100));
    end;

    [Test]
    procedure PreventInvalidDateFormulaRatioForSalesSubscriptionLine()
    var
        TwelveMonthsDateFormula: DateFormula;
        FifteenMonthsDateFormula: DateFormula;
    begin
        // [SCENARIO] When a Sales Subscription Line has been created with a Billing Base Period and a Billing Rhythm that do not have a valid ratio, the error is thrown as soon as an invalid date formula is entered

        // [GIVEN] When a Sales Subscription Line with Billing Base Period and Billing Rhythm equal to 12M has been created
        Initialize();
        Evaluate(TwelveMonthsDateFormula, '<12M>');
        ServiceCommPackageLine.Validate("Billing Base Period", TwelveMonthsDateFormula);
        ServiceCommPackageLine.Validate("Billing Rhythm", TwelveMonthsDateFormula);
        ServiceCommPackageLine.Modify(false);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item", ServiceCommitmentPackage.Code);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandIntInRange(1, 100));

        Commit(); // retain data after asserterror

        // [WHEN] An invalid date formula is created for the purpose of validating Billing Base Period and Billing Rhythm
        Evaluate(FifteenMonthsDateFormula, '<15M>');

        // [THEN] Error expected when invalid date formula is entered for Billing Base Period or Billing Rhythm
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindFirst();
        asserterror SalesServiceCommitment.Validate("Billing Base Period", FifteenMonthsDateFormula);
        Assert.ExpectedError(StrSubstNo(NaturalNumberRatioErr, SalesServiceCommitment.FieldCaption("Billing Base Period"), SalesServiceCommitment.FieldCaption("Billing Rhythm")));
        asserterror SalesServiceCommitment.Validate("Billing Rhythm", FifteenMonthsDateFormula);
        Assert.ExpectedError(StrSubstNo(NaturalNumberRatioErr, SalesServiceCommitment.FieldCaption("Billing Base Period"), SalesServiceCommitment.FieldCaption("Billing Rhythm")));
    end;

    [Test]
    procedure RunNormalSalesServiceCommitmentDeletion()
    begin
        // [SCENARIO] Manual deletion of simple Sales Subscription Line Line should run with no error.

        // [GIVEN] Setup a new Subscription Item
        Initialize();
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item", ServiceCommitmentPackage.Code);

        // [WHEN] A sales line has been created for a Subscription Item
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandIntInRange(1, 100));

        // [THEN] Make sure that Sales Subscription Line Line has been created and can be deleted with no errors
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindFirst();
        SalesServiceCommitment.Delete(true);
    end;

    [Test]
    procedure RunSalesServiceCommitmentDeletionForContractRenewal()
    var
        SalesLine2: Record "Sales Line";
        SalesServiceCommitment2: Record "Sales Subscription Line";
    begin
        // [SCENARIO] Manual deletion of Sales Subscription Line Line with Contract Renewal should hit an error when the only remaining Line For Contract Renewal is left in the document

        // [GIVEN] Setup a new Subscription Item
        Initialize();
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item", ServiceCommitmentPackage.Code);

        // [WHEN] Two sales lines has been created for a Subscription Item, both of them for Contract Renewal
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandIntInRange(1, 100));
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindFirst();
        SalesServiceCommitment.Process := SalesServiceCommitment.Process::"Contract Renewal";
        SalesServiceCommitment.Modify(false);
        LibrarySales.CreateSalesLine(SalesLine2, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandIntInRange(1, 100));
        SalesServiceCommitment2.FilterOnSalesLine(SalesLine2);
        SalesServiceCommitment2.FindFirst();
        SalesServiceCommitment2.Process := SalesServiceCommitment.Process::"Contract Renewal";
        SalesServiceCommitment2.Modify(false);

        // [THEN] Make sure that first Sales Subscription Line Line can be deleted with no errors
        SalesServiceCommitment.Delete(true);

        // [THEN] Make sure that second Sales Subscription Line Line can not be deleted
        asserterror SalesServiceCommitment2.Delete(true);
        Assert.ExpectedError(SalesServiceCommitmentCannotBeDeletedErr);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure SalesLineWithServiceCommitmentItemRevertedOnUndoPostedSalesShipmentLine()
    var
        SalesShipmentLine: Record "Sales Shipment Line";
    begin
        // [SCENARIO] Post Sales order with Subscription Item. Only Posted sales shipment will be created and Quantity Invoiced will be automatically set to shipped quantity
        // [SCENARIO] Test if Invoiced quantity will be reverted automatically when shipment is canceled

        // [GIVEN] Create Subscription Item, Create Sales Order and post it
        Initialize();
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item");
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, LibrarySales.CreateCustomerNo());
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandDecInRange(1, 8, 0));
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        // [WHEN] Run Undo Shipment action
        SalesShipmentLine.SetRange("Order No.", SalesHeader."No.");
        SalesShipmentLine.FindFirst();
        Codeunit.Run(Codeunit::"Undo Sales Shipment Line", SalesShipmentLine); // ConfirmHandlerYes

        // [THEN] Correction line is added in the sales shipment
        SalesShipmentLine.SetRange("Order No.");
        SalesShipmentLine.SetRange("Document No.", SalesShipmentLine."Document No.");
        SalesShipmentLine.SetRange(Correction, true);
        Assert.RecordIsNotEmpty(SalesShipmentLine);

        // [THEN] In Sales Order Invoiced Quantity is reverted automatically
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        Assert.AreEqual(SalesLine."Quantity Shipped", SalesLine."Quantity Invoiced", 'Quantity Invoiced was not reverted correctly');
        Assert.AreEqual(SalesLine."Qty. Shipped (Base)", SalesLine."Qty. Invoiced (Base)", 'Qty. Invoiced (Base) was not reverted correctly');

        Assert.AreEqual(0, SalesLine."Quantity Invoiced", 'Quantity Invoiced was not reverted correctly');
        Assert.AreEqual(0, SalesLine."Qty. Invoiced (Base)", 'Qty. Invoiced (Base) was not reverted correctly');

        // Additionally check if sales order can be posted again, to make sure everything is reverted properly
        LibrarySales.PostSalesDocument(SalesHeader, true, true); // Expect no errors
    end;

    [Test]
    procedure SalesServiceCommitmentMakeOrderFromBlanketOrder()
    var
        SalesOrder: Record "Sales Header";
        TempSalesServiceCommitment: Record "Sales Subscription Line" temporary;
        BlanketSalesOrderToOrder: Codeunit "Blanket Sales Order to Order";
    begin
        Initialize();
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Vendor);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Blanket Order", '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandIntInRange(1, 100));
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindSet();
        repeat
            ModifyServiceCommitmentCalculationBaseAmountAndDiscountPercent();
            TempSalesServiceCommitment := SalesServiceCommitment;
            TempSalesServiceCommitment.Insert(false);
        until SalesServiceCommitment.Next() = 0;

        Clear(BlanketSalesOrderToOrder);
        BlanketSalesOrderToOrder.SetHideValidationDialog(true);
        BlanketSalesOrderToOrder.Run(SalesHeader);
        BlanketSalesOrderToOrder.GetSalesOrderHeader(SalesOrder);

        SalesLine.Reset();
        SalesLine.SetRange("Document Type", SalesOrder."Document Type");
        SalesLine.SetRange("Document No.", SalesOrder."No.");
        SalesLine.FindSet();
        repeat
            TempSalesServiceCommitment.FindSet();
            SalesServiceCommitment.FilterOnSalesLine(SalesLine);
            SalesServiceCommitment.FindSet();
            repeat
                TestSalesServiceCommitmentValues(SalesServiceCommitment, TempSalesServiceCommitment);
                TempSalesServiceCommitment.Next();
            until SalesServiceCommitment.Next() = 0;
        until SalesLine.Next() = 0;
    end;

    [Test]
    procedure SalesServiceCommitmentMakeOrderFromQuote()
    var
        SalesOrder: Record "Sales Header";
        TempSalesServiceCommitment: Record "Sales Subscription Line" temporary;
        SalesQuoteToOrder: Codeunit "Sales-Quote to Order";
    begin
        Initialize();
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Vendor);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandIntInRange(1, 100));
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.FindSet();
        repeat
            ModifyServiceCommitmentCalculationBaseAmountAndDiscountPercent();
            TempSalesServiceCommitment := SalesServiceCommitment;
            TempSalesServiceCommitment.Insert(false);
        until SalesServiceCommitment.Next() = 0;

        SalesQuoteToOrder.SetHideValidationDialog(true);
        SalesQuoteToOrder.Run(SalesHeader);
        SalesQuoteToOrder.GetSalesOrderHeader(SalesOrder);

        SalesLine.Reset();
        SalesLine.SetRange("Document Type", SalesOrder."Document Type");
        SalesLine.SetRange("Document No.", SalesOrder."No.");
        SalesLine.FindSet();
        repeat
            TempSalesServiceCommitment.FindSet();
            SalesServiceCommitment.FilterOnSalesLine(SalesLine);
            SalesServiceCommitment.FindSet();
            repeat
                TestSalesServiceCommitmentValues(SalesServiceCommitment, TempSalesServiceCommitment);
                TempSalesServiceCommitment.Next();
            until SalesServiceCommitment.Next() = 0;
        until SalesLine.Next() = 0;

        //Test no sales service commitments are left hanging
        SalesServiceCommitment.FilterOnDocument(SalesHeader."Document Type", SalesHeader."No.");
        Assert.RecordIsEmpty(SalesServiceCommitment);
    end;

    [Test]
    procedure SalesSrvCommBaseAmtCalcDocPriceAndDiscountWithLineDiscAmount()
    var
        ExpectedCalculationBaseAmount: Decimal;
    begin
        // [SCENARIO] Sales Service Commitment Base Amount Calculation for Document Price and Discount with Line Discount Amount
        // [GIVEN] Creates Service Commitment Packages with Service Commitment Package Lines with Customer and Calculation Base Type Document Price and Discount
        // [WHEN] Sales Line is created with a Line Discount Amount
        // [THEN] The Calculation Base Amount and Discount Percentage are correctly calculated and validated

        Initialize(); // Customer - Item Price
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Customer, Enum::"Calculation Base Type"::"Document Price And Discount");
        SetupServiceCommitmentItemAndSalesLineWithServiceCommitments(Item);

        SalesServiceCommitment.FilterOnSalesLine(SalesLine);

        // Customer
        ExpectedCalculationBaseAmount := Item."Unit Price";

        SalesLine.Validate("Line Discount Amount", LibraryRandom.RandDec(100, 2));
        SalesLine.Modify(false);
        ExpectedCalculationBaseAmount := SalesLine."Unit Price";

        FilterSalesServiceCommForLineDisc(ExpectedCalculationBaseAmount);
        Assert.RecordIsNotEmpty(SalesServiceCommitment);
    end;

    [Test]
    procedure SalesSrvCommBaseAmtCalcDocPriceAndDiscountWithLineDiscPercentage()
    var
        ExpectedCalculationBaseAmount: Decimal;
    begin
        // [SCENARIO] Sales Service Commitment Base Amount Calculation for Document Price and Discount with Line Discount Percentage
        // [GIVEN] Creates Service Commitment Packages with Service Commitment Package Lines with Customer and Calculation Base Type Document Price and Discount
        // [WHEN] Sales Line is created with a Line Discount Percentage
        // [THEN] The Calculation Base Amount and Discount Percentage are correctly calculated and validated

        Initialize(); // Customer - Item Price
        SetupAdditionalServiceCommPackageLine(Enum::"Service Partner"::Customer, Enum::"Calculation Base Type"::"Document Price And Discount");
        SetupServiceCommitmentItemAndSalesLineWithServiceCommitments(Item);

        SalesServiceCommitment.FilterOnSalesLine(SalesLine);

        // Customer
        ExpectedCalculationBaseAmount := Item."Unit Price";

        SalesLine.Validate("Line Discount %", LibraryRandom.RandDec(100, 2));
        SalesLine.Modify(false);
        ExpectedCalculationBaseAmount := SalesLine."Unit Price";

        FilterSalesServiceCommForLineDisc(ExpectedCalculationBaseAmount);
        Assert.RecordIsNotEmpty(SalesServiceCommitment);
    end;

    [Test]
    [HandlerFunctions('GetListOfProposedSrvCommitmentsModalPageHandler')]
    procedure ServiceCommitmentPackageSelectionShowsPackagesWithNoPriceGroup()
    var
        CustomerPriceGroup: Record "Customer Price Group";
        SubscriptionPackage: array[2] of Record "Subscription Package";
    begin
        // [SCENARIO] When an Item and Customer share the same Price Group, and the Item is assigned to a Service Commitment Package with that Price Group,
        // then both that Package AND any Service Commitment Package without a specified Price Group should be available for selection when adding the item to a Sales Line.
        Initialize();
        SubscriptionPackage[1].DeleteAll(false);

        // [GIVEN] Customer PriceGroup and a Customer
        CreateCustomerWithAssignedPriceGroup(Customer, CustomerPriceGroup);

        // [GIVEN] Sales with Service Commitment Item
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, "Item Service Commitment Type"::"Sales with Service Commitment");

        // [GIVEN] Service Commitment Packages 1 and 2 where Package 1 has a PriceGroup and Package 2 has not, Item is assigned to both
        ContractTestLibrary.CreateServiceCommitmentTemplate(ServiceCommitmentTemplate, '12M', 100, "Invoicing Via"::Contract, "Calculation Base Type"::"Item Price", false);
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, SubscriptionPackage[1]);
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, SubscriptionPackage[2]);
        ContractTestLibrary.UpdateServiceCommitmentPackageWithPriceGroup(SubscriptionPackage[1], CustomerPriceGroup.Code);

        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, SubscriptionPackage[1].Code);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, SubscriptionPackage[2].Code);

        // [GIVEN] SalesQuote created for Customer
        LibrarySales.CreateSalesHeader(SalesHeader, "Sales Document Type"::Quote, Customer."No.");

        // [WHEN] SalesLine created for the SalesQuote and Item is added
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, "Sales Line Type"::Item, Item."No.", 1); // GetListOfProposedSrvCommitmentsModalPageHandler

        // [THEN] Service Commitment Package Selection shows both Service Commitment Packages, with and without PriceGroup
        Assert.AreEqual(SubscriptionPackage[1].Code, LibraryVariableStorage.DequeueText(), 'Service Commitment Package with PriceGroup should be available for selection');
        Assert.AreEqual(SubscriptionPackage[2].Code, LibraryVariableStorage.DequeueText(), 'Service Commitment Package without PriceGroup should be available for selection');

        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('GetListOfProposedSrvCommitmentsModalPageHandler')]
    procedure ServiceCommitmentPackageSelectionHidesPriceGroupPackagesForCustomerWithoutPriceGroup()
    var
        CustomerPriceGroup: Record "Customer Price Group";
        SubscriptionPackage: array[2] of Record "Subscription Package";
    begin
        // [SCENARIO 655942] A Customer without a Customer Price Group is only offered Subscription Packages without a Price Group
        Initialize();
        SubscriptionPackage[1].DeleteAll(false);

        // [GIVEN] Customer without Customer Price Group
        LibrarySales.CreateCustomer(Customer);

        // [GIVEN] Item assigned to Package 1 with a Price Group and to Package 2 without a Price Group
        LibrarySales.CreateCustomerPriceGroup(CustomerPriceGroup);
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, "Item Service Commitment Type"::"Sales with Service Commitment");
        ContractTestLibrary.CreateServiceCommitmentTemplate(ServiceCommitmentTemplate, '12M', 100, "Invoicing Via"::Contract, "Calculation Base Type"::"Item Price", false);
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, SubscriptionPackage[1]);
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, SubscriptionPackage[2]);
        ContractTestLibrary.UpdateServiceCommitmentPackageWithPriceGroup(SubscriptionPackage[1], CustomerPriceGroup.Code);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, SubscriptionPackage[1].Code);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, SubscriptionPackage[2].Code);

        // [GIVEN] Sales Quote for the Customer
        LibrarySales.CreateSalesHeader(SalesHeader, "Sales Document Type"::Quote, Customer."No.");

        // [WHEN] Sales Line with the Item is created
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, "Sales Line Type"::Item, Item."No.", 1); // GetListOfProposedSrvCommitmentsModalPageHandler

        // [THEN] Only the Package without Price Group is offered for selection
        Assert.AreEqual(SubscriptionPackage[2].Code, LibraryVariableStorage.DequeueText(), 'Subscription Package without Price Group should be available for selection');
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('AssignServiceCommitmentsCountingModalPageHandler,StrMenuHandler')]
    procedure SubscriptionPackagesAreOfferedForSalesLineCreatedAfterExplodeBOM()
    var
        BOMItem: Record Item;
        ComponentItem: Record Item;
        SalesItem: Record Item;
        ComponentStandardPackageCode: Code[20];
        SalesItemStandardPackageCode: Code[20];
    begin
        // [SCENARIO] The Subscription Packages are offered again for a Sales Line that is created after a BOM has been exploded

        // [GIVEN] Sales Order in which the BOM of an Assembly Item with one component has been exploded
        Initialize();
        LibraryAssembly.CreateItem(BOMItem, Item."Costing Method"::Standard, Item."Replenishment System"::Assembly, '', '');
        CreateComponentItemWithAdditionalServiceCommPackage(BOMItem."No.", ComponentItem, ComponentStandardPackageCode);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, BOMItem."No.", WorkDate(), LibraryRandom.RandIntInRange(1, 10));
        Codeunit.Run(Codeunit::"Sales-Explode BOM", SalesLine);
        Assert.AreEqual(1, AssignSubscriptionLinesOpenedCount, AssignSubscriptionLinesOpenedPerComponentErr);

        // [WHEN] A Sales Line is created for another Item with Subscription Packages
        CreateItemWithStandardAndAdditionalServiceCommPackage(SalesItem, SalesItemStandardPackageCode);
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, SalesItem."No.", WorkDate(), LibraryRandom.RandIntInRange(1, 10));

        // [THEN] The Subscription Packages are offered for the new Sales Line
        Assert.AreEqual(2, AssignSubscriptionLinesOpenedCount, AssignSubscriptionLinesNotOfferedErr);

        // [THEN] The Subscription Lines of the standard Subscription Package are created for the new Sales Line
        VerifySalesSubscriptionLinesFromStandardPackageOnly(SalesItem."No.", SalesItemStandardPackageCode);
    end;

    [Test]
    procedure TestSalesInvoiceLineOnPostSalesOrder()
    var
        Item2: Record Item;
        SalesInvoiceLine: Record "Sales Invoice Line";
        PostedDocumentNo: Code[20];
        MainSalesLineLineNo: Integer;
    begin
        Initialize();
        // Setup a Subscription Item with attributed extended text & a "normal" sales item with Subscription Line
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item");
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item2, Enum::"Item Service Commitment Type"::"Sales with Service Commitment");
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandInt(100));
        MainSalesLineLineNo := SalesLine."Line No.";
        LibrarySales.CreateSalesLineSimple(SalesLine, SalesHeader);
        SalesLine.Validate(Type, SalesLine.Type::" ");
        SalesLine.Description := CopyStr(LibraryRandom.RandText(MaxStrLen(SalesLine.Description)), 1, MaxStrLen(SalesLine.Description));
        SalesLine."Attached to Line No." := MainSalesLineLineNo;
        SalesLine.Modify(false);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item2."No.", LibraryRandom.RandInt(100));

        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        Assert.RecordCount(SalesLine, 3);

        PostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
        SalesInvoiceLine.SetRange("Document No.", PostedDocumentNo);
        Assert.RecordCount(SalesInvoiceLine, 1);
    end;

    [Test]
    [HandlerFunctions('StrMenuHandler')]
    procedure TestTransferSalesServiceCommitmentsOnExplodeBOM()
    var
        Item2: Record Item;
    begin
        Initialize();
        LibraryAssembly.CreateItem(Item2, Item."Costing Method"::Standard, Item."Replenishment System"::Assembly, '', '');
        CreateComponentItemWithSalesServiceCommitments(Item2."No.");

        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item2."No.", WorkDate(), LibraryRandom.RandInt(100));
        Codeunit.Run(Codeunit::"Sales-Explode BOM", SalesLine);

        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, Enum::"Sales Line Type"::Item);
        SalesLine.SetRange("No.", Item."No.");
        SalesLine.FindLast();
        SalesLine.CalcFields("Subscription Lines");
        SalesLine.TestField("Subscription Lines");
    end;

    [Test]
    procedure UnitPriceOnSalesLineForServiceCommitmentItemShouldRemainAfterPosting()
    var
        SalesWithSubscription: Record Item;
        SubscriptionItem: Record Item;
    begin
        // [SCENARIO] Create Sales Order with two Sales Lines, one with Sales with Service Commitment Item and one Service Commitment Item.
        // [SCENARIO] Sales line with Sales with Service Commitment Item should be set for Qty. to Ship = 1 and Sales line with Service Commitment Item should be set for Qty. to Ship = 0.
        // [SCENARIO] Post (ship) the Sales Order and check that the Unit Price on the Service Commitment Item is not changed.

        // [GIVEN] Create Service Commitment Item and assign to Service Commitment Package
        Initialize();
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(SubscriptionItem, Enum::"Item Service Commitment Type"::"Service Commitment Item");
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine('', ServiceCommitmentPackage, ServiceCommPackageLine);
        ServiceCommPackageLine.Validate("Invoicing via", Enum::"Invoicing Via"::Sales);
        ServiceCommPackageLine.Modify(false);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(SubscriptionItem, ServiceCommitmentPackage.Code, true);

        // [GIVEN] Create Sales with Service Commitment Item and assign to Service Commitment Package
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(SalesWithSubscription, Enum::"Item Service Commitment Type"::"Sales with Service Commitment");
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine('', ServiceCommitmentPackage, ServiceCommPackageLine);
        ContractTestLibrary.UpdateServiceCommitmentPackageLineWithInvoicingItem(ServiceCommPackageLine, '');
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(SalesWithSubscription, ServiceCommitmentPackage.Code, true);

        // [GIVEN] Create Sales Order and add two Sales Lines with created items and check unit prices
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, LibrarySales.CreateCustomerNo());
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, SalesWithSubscription."No.", LibraryRandom.RandDecInRange(1, 8, 0));
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Validate("Qty. to Ship", 1);
        SalesLine.Modify(false);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, SubscriptionItem."No.", LibraryRandom.RandDecInRange(1, 8, 0));
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Validate("Qty. to Ship", 0);
        SalesLine.Modify(false);

        // [WHEN] Post Sales Order
        LibrarySales.PostSalesDocument(SalesHeader, true, false);

        // [THEN] Sales Line with Service Commitment Item should have the same Unit Price as before posting
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        Assert.AreEqual(100, SalesLine."Unit Price", 'Unit Price on Service Commitment Item was changed after posting');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure UsePostingDateFromInventoryPickWhenPostingSalesOrder()
    var
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        CreateInvtPutAwayPickMvmt: Report "Create Invt Put-away/Pick/Mvmt";
        InventoryPickPostingDate: Date;
    begin
        Initialize();
        // [WHEN] using Inventory Pick to post Sales Order if "Posting Date" option has been used in Subscription Contract Setup (Subscription Line Start Date for Inventory Pick)
        // [THEN] Posting Date is set as Subscription Line Start Date in Subscription Lines and Provision Start Date in Subscription
        LibrarySetupStorage.Save(Database::"Subscription Contract Setup");
        LibrarySetupStorage.Save(Database::"Inventory Setup");
        SetupForInventoryPick();
        PurchaseHardwareItemForLocation();
        CreateAndReleaseSalesOrder();
        CreateInvtPutAwayPickMvmt.InitializeRequest(false, true, false, false, false);
        CreateInvtPutAwayPickMvmt.UseRequestPage(false);
        CreateInvtPutAwayPickMvmt.Run();

        InventoryPickPostingDate := SalesLine."Shipment Date" + 10;
        FindAndUpdateWhseActivityPostingDate(
          WarehouseActivityHeader, WarehouseActivityLine,
          Database::"Sales Line", SalesHeader."No.",
          WarehouseActivityHeader.Type::"Invt. Pick", InventoryPickPostingDate);

        LibraryWarehouse.SetQtyToHandleWhseActivity(WarehouseActivityHeader, WarehouseActivityLine.Quantity);
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, false);

        ServiceObject.FilterOnItemNo(Item."No.");
        ServiceObject.SetRange("Provision Start Date", InventoryPickPostingDate);
        ServiceObject.FindFirst();

        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitment.FindSet();
        repeat
            ServiceCommitment.TestField("Subscription Line Start Date", InventoryPickPostingDate);
        until ServiceCommitment.Next() = 0;

        LibrarySetupStorage.Restore();
        Clear(LibrarySetupStorage);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure SalesLineWithServiceCommitmentItemCanBeDeletedAfterUndoPostedSalesShipmentLine()
    var
        SalesShipmentLine: Record "Sales Shipment Line";
        ReleaseSalesDoc: Codeunit "Release Sales Document";
    begin
        // [SCENARIO] After Undo Sales Shipment Line, "Qty. Shipped Not Invoiced" on Sales Line will be reverted automatically and Sales Line will be deletable

        // [GIVEN] Create Service Commitment Item, Create Sales Order and post (ship)
        ClearAll();
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item");
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, LibrarySales.CreateCustomerNo());
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandDecInRange(1, 8, 0));
        LibrarySales.PostSalesDocument(SalesHeader, true, false);

        // [WHEN] Run Undo Shipment action
        SalesShipmentLine.SetRange("Order No.", SalesHeader."No.");
        SalesShipmentLine.FindFirst();
        Codeunit.Run(Codeunit::"Undo Sales Shipment Line", SalesShipmentLine); // ConfirmHandlerYes

        // [THEN] In Sales Order "Qty. Shipped Not Invoiced" is reverted and Sales Line is deletable
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        Assert.AreEqual(0, SalesLine."Qty. Shipped Not Invoiced", 'Qty. Shipped Not Invoiced was not reverted correctly');
        Assert.AreEqual(0, SalesLine."Qty. Shipped Not Invd. (Base)", 'Qty. Shipped Not Invd. (Base) was not reverted correctly');
        ReleaseSalesDoc.PerformManualReopen(SalesHeader);
        SalesLine.Delete(true);
    end;

    [Test]
    procedure SubscriptionHeaderCreatedFromSalesOrderHasTraceabilityFieldsValues()
    var
        Vendor: Record Vendor;
        Manufacturer: Record Manufacturer;
        SalespersonPurchaser: Record "Salesperson/Purchaser";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ItemLedgerEntry: Record "Item Ledger Entry";
        SubscriptionHeader: Record "Subscription Header";
        TestItems: array[2] of Record Item;
        ItemServiceCommitmentTypes: array[2] of Enum "Item Service Commitment Type";
        SalesOrderNo: Code[20];
        i: Integer;
    begin
        // [SCENARIO] Subscription Header created from Sales Order inherits Vendor, Manufacturer, Salesperson, Sales Order No., Item Ledger Entry No. and Last Sales Invoice No.
        // [SCENARIO] Last Sales Invoice No. is only populated for "Sales with Service Commitment" items, not for "Service Commitment Item" items
        Initialize();

        // [GIVEN] Vendor and Manufacturer
        LibraryPurchase.CreateVendor(Vendor);
        CreateManufacturer(Manufacturer);

        // [GIVEN] Sales Order with Salesperson
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, LibrarySales.CreateCustomerNo());
        LibrarySales.CreateSalesperson(SalespersonPurchaser);
        SalesHeader.Validate("Salesperson Code", SalespersonPurchaser.Code);
        SalesHeader.Modify(true);
        SalesOrderNo := SalesHeader."No.";

        // [GIVEN] Items with different Service Commitment Types
        ItemServiceCommitmentTypes[1] := Enum::"Item Service Commitment Type"::"Sales with Service Commitment";
        ItemServiceCommitmentTypes[2] := Enum::"Item Service Commitment Type"::"Service Commitment Item";
        for i := 1 to ArrayLen(ItemServiceCommitmentTypes) do begin
            ContractTestLibrary.CreateItemWithServiceCommitmentOption(TestItems[i], ItemServiceCommitmentTypes[i]);
            TestItems[i].Validate("Vendor No.", Vendor."No.");
            TestItems[i].Validate("Vendor Item No.", LibraryUtility.GenerateRandomCode(TestItems[i].FieldNo("Vendor Item No."), Database::Item));
            TestItems[i].Validate("Manufacturer Code", Manufacturer.Code);
            TestItems[i].Modify(true);
            LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, TestItems[i]."No.", LibraryRandom.RandIntInRange(1, 10));
        end;

        // [WHEN] Sales Order is posted (Ship and Invoice)
        LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] Subscription Headers are created with correct traceability fields
        SalesInvoiceHeader.SetRange("Order No.", SalesOrderNo);
        SalesInvoiceHeader.FindFirst();

        for i := 1 to ArrayLen(TestItems) do begin
            SubscriptionHeader.Reset();
            SubscriptionHeader.SetRange("Sales Order No.", SalesOrderNo);
            SubscriptionHeader.SetRange("Source No.", TestItems[i]."No.");
            Assert.RecordIsNotEmpty(SubscriptionHeader);
            SubscriptionHeader.FindFirst();

            Assert.AreEqual(Vendor."No.", SubscriptionHeader."Vendor No.", 'Vendor No. should match Item Vendor No.');
            Assert.AreEqual(Vendor.Name, SubscriptionHeader."Vendor Name", 'Vendor Name should match Vendor Name');
            Assert.AreEqual(TestItems[i]."Vendor Item No.", SubscriptionHeader."Vendor Item No.", 'Vendor Item No. should match Item Vendor Item No.');
            Assert.AreEqual(Manufacturer.Code, SubscriptionHeader."Manufacturer Code", 'Manufacturer Code should match Item Manufacturer Code');
            Assert.AreEqual(Manufacturer.Name, SubscriptionHeader."Manufacturer Name", 'Manufacturer Name should match Manufacturer Name');
            Assert.AreEqual(SalespersonPurchaser.Code, SubscriptionHeader."Salesperson Code", 'Salesperson Code should match Sales Header Salesperson Code');
            Assert.AreEqual(SalesOrderNo, SubscriptionHeader."Sales Order No.", 'Sales Order No. should match Sales Header No.');

            ItemLedgerEntry.Reset();
            ItemLedgerEntry.SetRange("Item No.", TestItems[i]."No.");
            ItemLedgerEntry.FindLast();
            Assert.AreEqual(ItemLedgerEntry."Entry No.", SubscriptionHeader."Item Ledger Entry No.", 'Item Ledger Entry No. should be populated');

            if ItemServiceCommitmentTypes[i] = Enum::"Item Service Commitment Type"::"Sales with Service Commitment" then
                Assert.AreEqual(SalesInvoiceHeader."No.", SubscriptionHeader."Last Sales Invoice No.", 'Last Sales Invoice No. should be populated for Sales with Service Commitment')
            else
                Assert.AreEqual('', SubscriptionHeader."Last Sales Invoice No.", 'Last Sales Invoice No. should be empty for Service Commitment Item');
        end;
    end;

    [Test]
    procedure ManualCreationOfSubscriptionHeaderPopulatesVendorManufacturerAndSalespersonFromCustomer()
    var
        Vendor: Record Vendor;
        Manufacturer: Record Manufacturer;
        SalespersonPurchaser: Record "Salesperson/Purchaser";
    begin
        // [SCENARIO] Manually validating Source No. on Subscription Header populates Vendor and Manufacturer fields from Item
        // [SCENARIO] Validating End-User Customer No. populates Salesperson Code from Customer
        Initialize();

        // [GIVEN] Vendor and Manufacturer
        LibraryPurchase.CreateVendor(Vendor);
        CreateManufacturer(Manufacturer);

        // [GIVEN] Item with Vendor and Manufacturer
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item");
        Item.Validate("Vendor No.", Vendor."No.");
        Item.Validate("Vendor Item No.", LibraryUtility.GenerateRandomCode(Item.FieldNo("Vendor Item No."), Database::Item));
        Item.Validate("Manufacturer Code", Manufacturer.Code);
        Item.Modify(true);

        // [GIVEN] Customer with Salesperson
        LibrarySales.CreateSalesperson(SalespersonPurchaser);
        Customer.Get(LibrarySales.CreateCustomerNo());
        Customer.Validate("Salesperson Code", SalespersonPurchaser.Code);
        Customer.Modify(true);

        // [WHEN] New Subscription Header is created and Source No. and Customer are validated
        ServiceObject.Init();
        ServiceObject.Insert(true);
        ServiceObject.Validate(Type, ServiceObject.Type::Item);
        ServiceObject.Validate("Source No.", Item."No.");
        ServiceObject.Validate("End-User Customer No.", Customer."No.");
        ServiceObject.Modify(true);

        // [THEN] Vendor and Manufacturer fields are populated from Item
        Assert.AreEqual(Vendor."No.", ServiceObject."Vendor No.", 'Vendor No. should be populated from Item');
        Assert.AreEqual(Vendor.Name, ServiceObject."Vendor Name", 'Vendor Name should be populated from Vendor');
        Assert.AreEqual(Item."Vendor Item No.", ServiceObject."Vendor Item No.", 'Vendor Item No. should be populated from Item');
        Assert.AreEqual(Manufacturer.Code, ServiceObject."Manufacturer Code", 'Manufacturer Code should be populated from Item');
        Assert.AreEqual(Manufacturer.Name, ServiceObject."Manufacturer Name", 'Manufacturer Name should be populated from Manufacturer');

        // [THEN] Salesperson Code is populated from Customer
        Assert.AreEqual(SalespersonPurchaser.Code, ServiceObject."Salesperson Code", 'Salesperson Code should be populated from Customer');
    end;

    [Test]
    procedure CheckSubscriptionLineEndDateNotSetWhenSubsequentTermIsUsed()
    begin
        // [SCENARIO] When posting a Sales Order for an item with both Initial Term and Subsequent Term,
        // the resulting Subscription Line End Date must remain empty (contract auto-renews indefinitely)
        Initialize();

        // [GIVEN] A Sales Service Commitment Item with a package having Initial Term <12M> and Subsequent Term <12M>
        // Note: InitServiceCommitmentPackageLineFields (called in Initialize) already sets both terms
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);

        // [GIVEN] A Sales Order for the item
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", WorkDate(), 1);

        // [WHEN] The Sales Order is posted
        LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] The resulting Subscription Line End Date is empty because a Subsequent Term is defined
        ServiceObject.FilterOnItemNo(Item."No.");
        ServiceObject.FindFirst();
        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitment.FindFirst();
        ServiceCommitment.TestField("Subscription Line End Date", 0D);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CheckDeleteSalesServiceCommitmentOnDeleteInvoicedSalesOrders()
    var
        FetchSalesHeader: Record "Sales Header";
        OtherSalesHeader: Record "Sales Header";
        OtherSalesLine: Record "Sales Line";
        SalesOrderNo: Code[20];
    begin
        // [SCENARIO] Report "Delete Invoiced Sales Orders" deletes the Sales Subscription Lines of the removed Sales Order
        Initialize();

        // [GIVEN] A Sales Order with a Subscription Item that has Sales Subscription Lines
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item", ServiceCommitmentPackage.Code);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", WorkDate(), LibraryRandom.RandIntInRange(2, 10));
        SalesOrderNo := SalesHeader."No.";
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        Assert.RecordIsNotEmpty(SalesServiceCommitment);

        // [GIVEN] A second, untouched Sales Order with Sales Subscription Lines
        LibrarySales.CreateSalesHeader(OtherSalesHeader, OtherSalesHeader."Document Type"::Order, '');
        LibrarySales.CreateSalesLineWithShipmentDate(OtherSalesLine, OtherSalesHeader, Enum::"Sales Line Type"::Item, Item."No.", WorkDate(), LibraryRandom.RandIntInRange(2, 10));
        SalesServiceCommitment.Reset();
        SalesServiceCommitment.FilterOnSalesLine(OtherSalesLine);
        Assert.RecordIsNotEmpty(SalesServiceCommitment);

        // [GIVEN] The Sales Order is fully shipped and invoiced, but not removed by posting
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        FetchSalesHeader.Get(SalesHeader."Document Type"::Order, SalesOrderNo);
        SalesServiceCommitment.Reset();
        SalesServiceCommitment.FilterOnDocument(SalesHeader."Document Type"::Order, SalesOrderNo);
        Assert.RecordIsNotEmpty(SalesServiceCommitment);

        // [WHEN] Running report "Delete Invoiced Sales Orders" for the Sales Order
        RunDeleteInvoicedSalesOrders(SalesOrderNo);

        // [THEN] The Sales Order is deleted
        Assert.IsFalse(FetchSalesHeader.Get(SalesHeader."Document Type"::Order, SalesOrderNo), SalesOrderNotDeletedErr);

        // [THEN] No Sales Subscription Line of the deleted Sales Order is left behind
        SalesServiceCommitment.Reset();
        SalesServiceCommitment.FilterOnDocument(SalesHeader."Document Type"::Order, SalesOrderNo);
        Assert.RecordIsEmpty(SalesServiceCommitment);

        // [THEN] The Sales Subscription Lines of the second Sales Order are untouched
        SalesServiceCommitment.Reset();
        SalesServiceCommitment.FilterOnSalesLine(OtherSalesLine);
        Assert.RecordIsNotEmpty(SalesServiceCommitment);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CheckDeleteSalesServiceCommitmentOnDeleteInvdBlnktSalesOrders()
    var
        FetchSalesHeader: Record "Sales Header";
        OtherSalesHeader: Record "Sales Header";
        OtherSalesLine: Record "Sales Line";
        SalesOrder: Record "Sales Header";
        SecondSalesLine: Record "Sales Line";
        BlanketSalesOrderToOrder: Codeunit "Blanket Sales Order to Order";
        BlanketOrderNo: Code[20];
    begin
        // [SCENARIO] Report "Delete Invd Blnkt Sales Orders" deletes the Sales Subscription Lines of the removed Blanket Sales Order
        Initialize();

        // [GIVEN] A Blanket Sales Order with two lines that both have Sales Subscription Lines
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Blanket Order", '');
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", WorkDate(), LibraryRandom.RandIntInRange(2, 10));
        LibrarySales.CreateSalesLineWithShipmentDate(SecondSalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", WorkDate(), LibraryRandom.RandIntInRange(2, 10));
        BlanketOrderNo := SalesHeader."No.";
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        Assert.RecordIsNotEmpty(SalesServiceCommitment);
        SalesServiceCommitment.Reset();
        SalesServiceCommitment.FilterOnSalesLine(SecondSalesLine);
        Assert.RecordIsNotEmpty(SalesServiceCommitment);

        // [GIVEN] A second, untouched Blanket Sales Order with Sales Subscription Lines
        LibrarySales.CreateSalesHeader(OtherSalesHeader, OtherSalesHeader."Document Type"::"Blanket Order", '');
        LibrarySales.CreateSalesLineWithShipmentDate(OtherSalesLine, OtherSalesHeader, Enum::"Sales Line Type"::Item, Item."No.", WorkDate(), LibraryRandom.RandIntInRange(2, 10));
        SalesServiceCommitment.Reset();
        SalesServiceCommitment.FilterOnSalesLine(OtherSalesLine);
        Assert.RecordIsNotEmpty(SalesServiceCommitment);

        // [GIVEN] The Blanket Sales Order is fully converted into a Sales Order, which is then fully shipped and invoiced
        Clear(BlanketSalesOrderToOrder);
        BlanketSalesOrderToOrder.SetHideValidationDialog(true);
        BlanketSalesOrderToOrder.Run(SalesHeader);
        BlanketSalesOrderToOrder.GetSalesOrderHeader(SalesOrder);
        LibrarySales.PostSalesDocument(SalesOrder, true, true);

        FetchSalesHeader.Get(SalesHeader."Document Type"::"Blanket Order", BlanketOrderNo);
        SalesServiceCommitment.Reset();
        SalesServiceCommitment.FilterOnDocument(SalesHeader."Document Type"::"Blanket Order", BlanketOrderNo);
        Assert.RecordIsNotEmpty(SalesServiceCommitment);

        // [WHEN] Running report "Delete Invd Blnkt Sales Orders" for the Blanket Sales Order
        RunDeleteInvdBlnktSalesOrders(BlanketOrderNo);

        // [THEN] The Blanket Sales Order is deleted
        Assert.IsFalse(FetchSalesHeader.Get(SalesHeader."Document Type"::"Blanket Order", BlanketOrderNo), BlanketSalesOrderNotDeletedErr);

        // [THEN] No Sales Subscription Line of the deleted Blanket Sales Order is left behind
        SalesServiceCommitment.Reset();
        SalesServiceCommitment.FilterOnDocument(SalesHeader."Document Type"::"Blanket Order", BlanketOrderNo);
        Assert.RecordIsEmpty(SalesServiceCommitment);

        // [THEN] The Sales Subscription Lines of the second Blanket Sales Order are untouched
        SalesServiceCommitment.Reset();
        SalesServiceCommitment.FilterOnSalesLine(OtherSalesLine);
        Assert.RecordIsNotEmpty(SalesServiceCommitment);
    end;

    [Test]
    procedure CheckDeleteSalesServiceCommitmentOnPostSalesInvoiceCopiedFromSalesOrder()
    var
        SalesInvoiceHeader2: Record "Sales Header";
        CopyDocMgt: Codeunit "Copy Document Mgt.";
        SalesInvoiceNo: Code[20];
    begin
        // [SCENARIO] Posting a Sales Invoice that carries Sales Subscription Lines copied from a Sales Order deletes them
        Initialize();

        // [GIVEN] A Sales Order with an Item with Subscription Lines
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", WorkDate(), LibraryRandom.RandIntInRange(2, 10));

        // [GIVEN] A Sales Invoice copied from that Sales Order, which carries over the Sales Subscription Lines
        LibrarySales.CreateSalesHeader(SalesInvoiceHeader2, SalesInvoiceHeader2."Document Type"::Invoice, SalesHeader."Sell-to Customer No.");
        SalesInvoiceNo := SalesInvoiceHeader2."No.";
        CopyDocMgt.CopySalesDoc(Enum::"Sales Document Type From"::Order, SalesHeader."No.", SalesInvoiceHeader2);
        SalesServiceCommitment.Reset();
        SalesServiceCommitment.FilterOnDocument(SalesInvoiceHeader2."Document Type"::Invoice, SalesInvoiceNo);
        Assert.RecordIsNotEmpty(SalesServiceCommitment);

        // [WHEN] Posting the Sales Invoice
        ResetSalesPostingNoSeriesDateUsage();
        LibrarySales.PostSalesDocument(SalesInvoiceHeader2, true, true);

        // [THEN] No Sales Subscription Line of the posted Sales Invoice is left behind
        SalesServiceCommitment.Reset();
        SalesServiceCommitment.FilterOnDocument(SalesInvoiceHeader2."Document Type"::Invoice, SalesInvoiceNo);
        Assert.RecordIsEmpty(SalesServiceCommitment);
    end;

    [Test]
    [HandlerFunctions('StrMenuHandler')]
    procedure TestTransferSalesServiceCommitmentsOnExplodeBOMForFCYCustomer()
    var
        Item2: Record Item;
        Currency2: Record Currency;
    begin
        // [SCENARIO 649784] Exploding an Assembly BOM on a sales order for a foreign-currency
        // customer creates the Sales Subscription Line without a "Sales Line does not exist" error.

        // [GIVEN] An Assembly item with a sales service commitment BOM component
        Initialize();

        LibraryAssembly.CreateItem(Item2, Item."Costing Method"::Standard, Item."Replenishment System"::Assembly, '', '');
        CreateComponentItemWithSalesServiceCommitments(Item2."No.");

        // [GIVEN] A foreign currency with an exchange rate
        LibraryERM.CreateCurrency(Currency2);
        LibraryERM.CreateRandomExchangeRate(Currency2.Code);

        // [GIVEN] A customer using the foreign currency
        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("Currency Code", Currency2.Code);
        Customer.Modify(true);

        // [GIVEN] A sales order for the foreign-currency customer
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");

        // [GIVEN] The Assembly item is added to the sales order
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item2."No.", WorkDate(), LibraryRandom.RandInt(100));

        // [WHEN] The BOM is exploded
        Codeunit.Run(Codeunit::"Sales-Explode BOM", SalesLine);

        // [THEN] The BOM component Sales Line is created
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, Enum::"Sales Line Type"::Item);
        SalesLine.SetRange("No.", Item."No.");
        SalesLine.FindLast();

        // [THEN] A Sales Subscription Line is created for the BOM component
        SalesLine.CalcFields("Subscription Lines");
        SalesLine.TestField("Subscription Lines");
    end;

    #endregion Tests

    #region Procedures

    local procedure RunDeleteInvdBlnktSalesOrders(BlanketOrderNo: Code[20])
    var
        FilterSalesHeader: Record "Sales Header";
        DeleteInvdBlnktSalesOrders: Report "Delete Invd Blnkt Sales Orders";
    begin
        FilterSalesHeader.SetRange("Document Type", FilterSalesHeader."Document Type"::"Blanket Order");
        FilterSalesHeader.SetRange("No.", BlanketOrderNo);
        DeleteInvdBlnktSalesOrders.SetTableView(FilterSalesHeader);
        DeleteInvdBlnktSalesOrders.UseRequestPage(false);
        DeleteInvdBlnktSalesOrders.Run();
    end;

    local procedure RunDeleteInvoicedSalesOrders(SalesOrderNo: Code[20])
    var
        FilterSalesHeader: Record "Sales Header";
        DeleteInvoicedSalesOrders: Report "Delete Invoiced Sales Orders";
    begin
        FilterSalesHeader.SetRange("Document Type", FilterSalesHeader."Document Type"::Order);
        FilterSalesHeader.SetRange("No.", SalesOrderNo);
        DeleteInvoicedSalesOrders.SetTableView(FilterSalesHeader);
        DeleteInvoicedSalesOrders.UseRequestPage(false);
        DeleteInvoicedSalesOrders.Run();
    end;

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Sales Service Commitment Test");
        ClearAll();
        ContractTestLibrary.InitContractsApp();
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Invoicing Item");
        SetupServiceCommitmentTemplate();
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage, ServiceCommPackageLine);
        ContractTestLibrary.InitServiceCommitmentPackageLineFields(ServiceCommPackageLine);
        LibraryVariableStorage.AssertEmpty();
    end;

    local procedure CheckAssignedSalesServiceCommitmentValues(var SalesServiceCommitmentToTest: Record "Sales Subscription Line"; SourceSalesLine: Record "Sales Line")
    var
        SalesServiceCommMgmt: Codeunit "Sales Subscription Line Mgmt.";
    begin
        ServiceCommPackageLine.SetRange("Subscription Package Code", ServiceCommitmentPackage.Code);
        ServiceCommPackageLine.FindSet();
        repeat
            SalesServiceCommitmentToTest.SetRange("Subscription Package Code", ServiceCommPackageLine."Subscription Package Code");
            SalesServiceCommitmentToTest.SetRange(Partner, ServiceCommPackageLine.Partner);
            SalesServiceCommitmentToTest.FindFirst();
            SalesServiceCommitmentToTest.TestField("Item No.", SalesServiceCommMgmt.GetItemNoForSalesServiceCommitment(SourceSalesLine, ServiceCommPackageLine));
            SalesServiceCommitmentToTest.TestField("Subscription Package Code", ServiceCommPackageLine."Subscription Package Code");
            SalesServiceCommitmentToTest.TestField(Template, ServiceCommPackageLine.Template);
            SalesServiceCommitmentToTest.TestField(Description, ServiceCommPackageLine.Description);
            SalesServiceCommitmentToTest.TestField("Invoicing via", ServiceCommPackageLine."Invoicing via");
            SalesServiceCommitmentToTest.TestField("Extension Term", ServiceCommPackageLine."Extension Term");
            SalesServiceCommitmentToTest.TestField("Notice Period", ServiceCommPackageLine."Notice Period");
            SalesServiceCommitmentToTest.TestField("Initial Term", ServiceCommPackageLine."Initial Term");
            SalesServiceCommitmentToTest.TestField(Partner, ServiceCommPackageLine.Partner);
            SalesServiceCommitmentToTest.TestField("Calculation Base Type", ServiceCommPackageLine."Calculation Base Type");
            SalesServiceCommitmentToTest.TestField("Billing Base Period", ServiceCommPackageLine."Billing Base Period");
            SalesServiceCommitmentToTest.TestField("Calculation Base %", ServiceCommPackageLine."Calculation Base %");
            SalesServiceCommitmentToTest.TestField("Sub. Line Start Formula", ServiceCommPackageLine."Sub. Line Start Formula");
            SalesServiceCommitmentToTest.TestField("Billing Rhythm", ServiceCommPackageLine."Billing Rhythm");
            SalesServiceCommitmentToTest.TestField("Customer Price Group", SourceSalesLine."Customer Price Group");
            SalesServiceCommitmentToTest.TestField("Create Contract Deferrals", ServiceCommPackageLine."Create Contract Deferrals");
        until ServiceCommPackageLine.Next() = 0;
    end;

    local procedure CheckThatOnlyOneServiceObjectWithSerialNoExists()
    var
        i: Integer;
    begin
        for i := 1 to NoOfServiceObjects do begin
            ServiceObject.Reset();
            ServiceObject.FilterOnItemNo(Item."No.");
            ServiceObject.SetRange("Serial No.", SerialNo[i]);
            Assert.RecordCount(ServiceObject, 1);
        end;
    end;

    local procedure CreateAndPostSalesDocumentWithSerialNo(Ship: Boolean; Invoice: Boolean)
    begin
        CreateSalesServiceCommitmentItemWithSNSpecificTracking();
        CreateSalesDocumentAndLineWithRandomQuantity("Sales Document Type"::Order);

        PopulateSerialNo();
        CreateAndReceivePurchaseOrderWithItemWithSerialNo();
        CreateSalesLineItemTrackingAndPostSalesDocument(1, Ship, Invoice);
    end;

    local procedure CreateAndReceivePurchaseOrderWithItemWithSerialNo()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReservationEntry: Record "Reservation Entry";
        i: Integer;
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, '');
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", NoOfServiceObjects);
        for i := 1 to NoOfServiceObjects do
            LibraryItemTracking.CreatePurchOrderItemTracking(ReservationEntry, PurchaseLine, SerialNo[i], '', 1);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);
    end;

    local procedure CreateAndReleaseSalesDocumentForDropShipment()
    var
        Purchasing: Record Purchasing;
        VATPostingSetup: Record "VAT Posting Setup";
        Quantity: Decimal;
    begin
        LibraryPurchase.CreateDropShipmentPurchasingCode(Purchasing);
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item");
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, ServiceCommitmentPackage.Code, true);

        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", LibraryRandom.RandIntInRange(10, 25));
        Item.Validate("VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
        Item.Modify(true);

        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("VAT Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group");
        Customer.Modify(true);

        LibrarySales.CreateSalesHeader(SalesHeader, "Sales Document Type"::Order, Customer."No.");
        Quantity := LibraryRandom.RandInt(10);
        NoOfServiceObjects := Quantity;
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", Quantity);

        SalesLine.Validate("Purchasing Code", Purchasing.Code);
        SalesLine.Modify(true);
        LibrarySales.ReleaseSalesDocument(SalesHeader);
    end;

    local procedure CreateAndReleaseSalesDocumentWithSerialNoForDropShipment()
    var
        Purchasing: Record Purchasing;
    begin
        LibraryPurchase.CreateDropShipmentPurchasingCode(Purchasing);
        CreateSalesServiceCommitmentItemWithSNSpecificTracking();
        CreateSalesDocumentAndLineWithRandomQuantity("Sales Document Type"::Order);
        SalesLine.Validate("Purchasing Code", Purchasing.Code);
        SalesLine.Modify(true);

        PopulateSerialNo();
        CreateSalesLineItemTracking(1);
        LibrarySales.ReleaseSalesDocument(SalesHeader);
    end;

    local procedure CreateAndReleaseSalesOrder()
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        SalesHeader.Validate("Location Code", Location.Code);
        SalesHeader.Modify(false);
        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", WorkDate(), 1);
        LibrarySales.ReleaseSalesDocument(SalesHeader);
    end;

    local procedure CreateComponentItemWithAdditionalServiceCommPackage(BOMItemNo: Code[20]; var ComponentItem: Record Item; var StandardPackageCode: Code[20])
    begin
        CreateItemWithStandardAndAdditionalServiceCommPackage(ComponentItem, StandardPackageCode);
        ContractTestLibrary.CreateBOMComponentForItem(BOMItemNo, ComponentItem."No.", 1, ComponentItem."Base Unit of Measure");
    end;

    local procedure CreateItemWithStandardAndAdditionalServiceCommPackage(var NewItem: Record Item; var StandardPackageCode: Code[20])
    begin
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage, ServiceCommPackageLine);
        ContractTestLibrary.InitServiceCommitmentPackageLineFields(ServiceCommPackageLine);
        StandardPackageCode := ServiceCommitmentPackage.Code;
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(NewItem, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", StandardPackageCode);
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage, ServiceCommPackageLine);
        ContractTestLibrary.InitServiceCommitmentPackageLineFields(ServiceCommPackageLine);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(NewItem, ServiceCommitmentPackage.Code, false);
    end;

    local procedure CreateComponentItemWithSalesServiceCommitments(Item2No: Code[20])
    begin
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        ContractTestLibrary.CreateBOMComponentForItem(Item2No, Item."No.", 1, Item."Base Unit of Measure");
    end;

    local procedure CreateCustomerWithAssignedPriceGroup(var NewCustomer: Record Customer; var CustomerPriceGroup: Record "Customer Price Group")
    begin
        LibrarySales.CreateCustomerPriceGroup(CustomerPriceGroup);
        LibrarySales.CreateCustomer(NewCustomer);
        NewCustomer.Validate("Customer Price Group", CustomerPriceGroup.Code);
        NewCustomer.Modify(true);
    end;

    local procedure CreateManufacturer(var Manufacturer: Record Manufacturer)
    begin
        Manufacturer.Init();
        Manufacturer.Code := LibraryUtility.GenerateRandomCode(Manufacturer.FieldNo(Code), Database::Manufacturer);
        Manufacturer.Name := CopyStr(LibraryUtility.GenerateRandomText(MaxStrLen(Manufacturer.Name)), 1, MaxStrLen(Manufacturer.Name));
        Manufacturer.Insert(true);
    end;

    local procedure CreateNoSeriesWithLine(): Code[20]
    var
        NoSeries: Record "No. Series";
        NoSeriesLine: Record "No. Series Line";
    begin
        LibraryUtility.CreateNoSeries(NoSeries, true, true, false);
        LibraryUtility.CreateNoSeriesLine(
            NoSeriesLine,
            NoSeries.Code,
            CopyStr(NoSeries.Code + '000', 1, MaxStrLen(NoSeries.Code)),
            CopyStr(NoSeries.Code + '999', 1, MaxStrLen(NoSeries.Code)));
        exit(NoSeries.Code);
    end;

    local procedure CreateSalesDocumentAndLineWithRandomQuantity(SalesDocumentType: Enum "Sales Document Type")
    var
        Quantity: Decimal;
    begin
        LibrarySales.CreateCustomer(Customer);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesDocumentType, Customer."No.");
        Quantity := LibraryRandom.RandInt(10);
        NoOfServiceObjects := Quantity;
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", Quantity);
    end;

    local procedure CreateSalesLineItemTracking(Sign: Integer)
    var
        ReservationEntry: Record "Reservation Entry";
        i: Integer;
    begin
        for i := 1 to NoOfServiceObjects do
            LibraryItemTracking.CreateSalesOrderItemTracking(ReservationEntry, SalesLine, SerialNo[i], '', 1 * Sign);
    end;

    local procedure CreateSalesLineItemTrackingAndPostSalesDocument(Sign: Integer; Ship: Boolean; Invoice: Boolean)
    begin
        CreateSalesLineItemTracking(Sign);
        LibrarySales.PostSalesDocument(SalesHeader, Ship, Invoice);
    end;

    local procedure CreateSalesServiceCommitmentItemWithSNSpecificTracking()
    begin
        CreateSalesServiceCommitmentItemWithSNSpecificTracking(true, false);
    end;

    local procedure CreateSalesServiceCommitmentItemWithSNSpecificTracking(SNSpecific: Boolean; LNSpecific: Boolean)
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, SNSpecific, LNSpecific);
        LibraryItemTracking.CreateItemWithItemTrackingCode(Item, ItemTrackingCode);
        Item."Subscription Option" := Enum::"Item Service Commitment Type"::"Sales with Service Commitment";
        Item.Modify(false);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, ServiceCommitmentPackage.Code, true);
    end;

    local procedure CreateVendorForDropShipmentItem(var Vendor: Record Vendor)
    begin
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate("VAT Bus. Posting Group", Customer."VAT Bus. Posting Group");
        Vendor.Modify(true);

        Item."Vendor No." := Vendor."No.";
        Item.Modify(false);
    end;

    local procedure FilterSalesServiceCommForLineDisc(ExpectedCalculationBaseAmount: Decimal)
    begin
        SalesServiceCommitment.SetRange("Calculation Base Type", Enum::"Calculation Base Type"::"Document Price And Discount");
        SalesServiceCommitment.SetRange("Calculation Base Amount", ExpectedCalculationBaseAmount);
        SalesServiceCommitment.SetRange("Discount %", SalesLine."Line Discount %");
    end;

    local procedure FindAndUpdateWhseActivityPostingDate(var WarehouseActivityHeader: Record "Warehouse Activity Header"; var WarehouseActivityLine: Record "Warehouse Activity Line"; SourceType: Integer; SourceNo: Code[20]; ActivityType: Enum "Warehouse Activity Type"; PostingDate: Date)
    begin
        FindWarehouseActivityLine(WarehouseActivityLine, SourceType, SourceNo, ActivityType);
        WarehouseActivityHeader.Get(ActivityType, WarehouseActivityLine."No.");
        WarehouseActivityHeader.Validate("Posting Date", PostingDate);
        WarehouseActivityHeader.Modify(true);
    end;

    local procedure FindSalesHeaderArchive(var SalesHeaderArchive: Record "Sales Header Archive"; SourceSalesHeader: Record "Sales Header")
    begin
        SalesHeaderArchive.SetRange("Document Type", SourceSalesHeader."Document Type");
        SalesHeaderArchive.SetRange("No.", SourceSalesHeader."No.");
        SalesHeaderArchive.FindFirst();
    end;

    local procedure FindCustomerDocumentPriceSalesServiceCommitment()
    begin
        SalesServiceCommitment.FilterOnSalesLine(SalesLine);
        SalesServiceCommitment.SetRange(Partner, Enum::"Service Partner"::Customer);
        SalesServiceCommitment.SetRange("Calculation Base Type", Enum::"Calculation Base Type"::"Document Price");
        SalesServiceCommitment.FindFirst();
    end;

    local procedure FindNonZeroVATPostingSetup(var VATPostingSetup: Record "VAT Posting Setup")
    begin
        LibraryERM.FindVATPostingSetupInvt(VATPostingSetup);
        if VATPostingSetup."VAT %" = 0 then begin
            VATPostingSetup."VAT %" := LibraryRandom.RandDecInRange(10, 25, 0);
            VATPostingSetup.Modify(false);
        end;
    end;

    local procedure ReassignSalesLineToDifferentVATGroup(ExcludeVATPct: Decimal)
    var
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        LibraryERM.FindVATPostingSetupInvt(VATPostingSetup);
        VATPostingSetup.SetFilter("VAT %", '<>%1', ExcludeVATPct);
        VATPostingSetup.FindFirst();
        SalesLine.Validate("VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
        SalesLine.Modify(true);
    end;

    local procedure FindWarehouseActivityLine(var WarehouseActivityLine: Record "Warehouse Activity Line"; SourceType: Integer; SourceNo: Code[20]; ActivityType: Enum "Warehouse Activity Type")
    begin
        WarehouseActivityLine.SetRange("Source Type", SourceType);
        WarehouseActivityLine.SetRange("Source No.", SourceNo);
        WarehouseActivityLine.SetRange("Activity Type", ActivityType);
        WarehouseActivityLine.FindFirst();
    end;

    local procedure ModifyServiceCommitmentCalculationBaseAmountAndDiscountPercent()
    begin
        SalesServiceCommitment.Validate("Calculation Base Amount", LibraryRandom.RandDec(10, 2));
        SalesServiceCommitment.Validate("Discount %", LibraryRandom.RandDecInRange(5, 10, 2));
        SalesServiceCommitment.Modify(false);
    end;

    local procedure PopulateSerialNo()
    var
        i: Integer;
    begin
        for i := 1 to NoOfServiceObjects do
            SerialNo[i] := CopyStr(LibraryRandom.RandText(50), 1, MaxStrLen(SerialNo[i]));
    end;

    local procedure PurchaseHardwareItemForLocation()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        LibraryPurchase.CreatePurchaseOrderWithLocation(PurchaseHeader, '', Location.Code);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", LibraryRandom.RandDecInRange(1, 100, 0));
        PurchaseLine.Validate("Direct Unit Cost", LibraryRandom.RandDecInRange(1, 100, 2));
        PurchaseLine.Modify(true);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);
    end;

    local procedure ReqWkshCarryOutActionMessage(var SourceRequisitionLine: Record "Requisition Line")
    var
        CarryOutActionMessage: Report "Carry Out Action Msg. - Req.";
    begin
        CarryOutActionMessage.SetReqWkshLine(SourceRequisitionLine);
        CarryOutActionMessage.SetHideDialog(true);

        CarryOutActionMessage.UseRequestPage(false);
        CarryOutActionMessage.RunModal();
    end;

    local procedure ResetSalesPostingNoSeriesDateUsage()
    var
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
        NoSeriesLine: Record "No. Series Line";
    begin
        SalesReceivablesSetup.Get();
        NoSeriesLine.SetFilter(
            "Series Code", '%1|%2',
            SalesReceivablesSetup."Posted Shipment Nos.", SalesReceivablesSetup."Posted Invoice Nos.");
        NoSeriesLine.ModifyAll("Last Date Used", 0D);
    end;

    local procedure RunGetSalesOrders(var NewRequisitionLine: Record "Requisition Line"; SourceSalesHeader: Record "Sales Header")
    var
        ReqWkshTemplate: Record "Req. Wksh. Template";
        ReqWkshName: Record "Requisition Wksh. Name";
        GetSalesOrders: Report "Get Sales Orders";

        RetrieveDimensions: Option "Sales Line",Item;
    begin
        ReqWkshTemplate.SetRange(Type, ReqWkshName."Template Type"::"Req.");
        ReqWkshTemplate.FindFirst();

        LibraryPlanning.CreateRequisitionWkshName(ReqWkshName, ReqWkshTemplate.Name);
        NewRequisitionLine.Init();
        NewRequisitionLine.Validate("Worksheet Template Name", ReqWkshName."Worksheet Template Name");
        NewRequisitionLine.Validate("Journal Batch Name", ReqWkshName.Name);

        SalesLine.SetRange("Document Type", SourceSalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SourceSalesHeader."No.");
        Clear(GetSalesOrders);
        GetSalesOrders.SetTableView(SalesLine);
        GetSalesOrders.InitializeRequest(RetrieveDimensions::"Sales Line");
        GetSalesOrders.SetReqWkshLine(NewRequisitionLine, 0);
        GetSalesOrders.UseRequestPage(false);
        GetSalesOrders.Run();

        NewRequisitionLine.SetRange("Journal Batch Name", ReqWkshName.Name);
        NewRequisitionLine.FindFirst();
    end;

    local procedure SetupAdditionalServiceCommPackageAndAssignToItem()
    begin
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage, ServiceCommPackageLine);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, ServiceCommitmentPackage.Code, false);
    end;

    local procedure SetupAdditionalServiceCommPackageLine(ServicePartner: Enum "Service Partner")
    begin
        ContractTestLibrary.CreateServiceCommitmentPackageLine(ServiceCommitmentPackage.Code, ServiceCommitmentTemplate.Code, ServiceCommPackageLine);
        ServiceCommPackageLine.Partner := ServicePartner;
        ContractTestLibrary.InitServiceCommitmentPackageLineFields(ServiceCommPackageLine);
    end;

    local procedure SetupAdditionalServiceCommPackageLine(ServicePartner: Enum "Service Partner"; CalculationBaseType: Enum "Calculation Base Type")
    begin
        SetupAdditionalServiceCommPackageLine(ServicePartner);
        ServiceCommPackageLine."Calculation Base Type" := CalculationBaseType;
        ServiceCommPackageLine.Modify(false);
    end;

    local procedure SetupItemCustomerAndSalesHeaderWithVAT(var VATPostingSetup: Record "VAT Posting Setup")
    begin
        FindNonZeroVATPostingSetup(VATPostingSetup);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(
            Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        Item.Validate("VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
        Item.Modify(true);
        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("VAT Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group");
        Customer.Modify(true);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");
    end;

    local procedure SetupForInventoryPick()
    begin
        SetupInventorySetupForInventoryPick();
        SetupServiceContractSetupForInventoryPick();
        SetupHardwareItemWithServiceCommitment("Item Service Commitment Type"::"Sales with Service Commitment");
        SetupLocationForInventoryPick();
        SetupWarehouseEmployee();
    end;

    local procedure SetupHardwareItemWithServiceCommitment(ServiceCommitmentType: Enum "Item Service Commitment Type")
    var
        EmptyDateFormula: DateFormula;
    begin
        ServiceCommitmentPackage.Reset();
        ServiceCommitmentPackage.DeleteAll(false);
        ServiceCommPackageLine.Reset();
        ServiceCommPackageLine.DeleteAll(false);
        ContractTestLibrary.CreateInventoryItem(Item);
        Item."Subscription Option" := ServiceCommitmentType;
        Item.Modify(false);
        SetupServiceCommitmentTemplate();
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage, ServiceCommPackageLine);
        ContractTestLibrary.InitServiceCommitmentPackageLineFields(ServiceCommPackageLine);
        ServiceCommPackageLine."Sub. Line Start Formula" := EmptyDateFormula;
        ServiceCommPackageLine.Modify(false);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, ServiceCommitmentPackage.Code, true);
    end;

    local procedure SetupInventorySetupForInventoryPick()
    var
        InventorySetup: Record "Inventory Setup";
    begin
        InventorySetup.Get();
        if InventorySetup."Inventory Pick Nos." = '' then begin
            InventorySetup."Inventory Pick Nos." := CreateNoSeriesWithLine();
            InventorySetup.Modify(false);
        end;
        if InventorySetup."Posted Invt. Pick Nos." = '' then begin
            InventorySetup."Posted Invt. Pick Nos." := CreateNoSeriesWithLine();
            InventorySetup.Modify(false);
        end;
    end;

    local procedure SetupLocationForInventoryPick()
    begin
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        Location.Validate("Require Pick", true);
        Location.Modify(true);
    end;

    local procedure SetupSalesLineForTotalAndVatCalculation(var NewItem: Record Item; SetupServiceItemWithPackage: Boolean)
    var
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        if SetupServiceItemWithPackage then
            ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(NewItem, Enum::"Item Service Commitment Type"::"Service Commitment Item", ServiceCommitmentPackage.Code)
        else
            ContractTestLibrary.CreateInventoryItem(NewItem);
        FindNonZeroVATPostingSetup(VATPostingSetup);
        NewItem.Validate("VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
        ContractTestLibrary.UpdateItemUnitCostAndPrice(NewItem, LibraryRandom.RandDec(10000, 2), LibraryRandom.RandDec(10000, 2), false);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, NewItem."No.", LibraryRandom.RandInt(100));
    end;

    local procedure SetupSalesLineWithSalesServiceCommitments(NewCurrentQty: Decimal)
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, '');
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", NewCurrentQty);
    end;

    local procedure SetupServiceCommitmentItem(var NewItem: Record Item)
    begin
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(NewItem, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", ServiceCommitmentPackage.Code);
        ContractTestLibrary.UpdateItemUnitCostAndPrice(NewItem, LibraryRandom.RandDec(10000, 2), LibraryRandom.RandDec(10000, 2), false);
    end;

    local procedure SetupServiceCommitmentItemAndSalesLineWithServiceCommitments(var NewItem: Record Item)
    var
        CurrentQty: Decimal;
    begin
        SetupServiceCommitmentItem(NewItem);
        CurrentQty := Random(100);
        SetupSalesLineWithSalesServiceCommitments(CurrentQty);
    end;

    local procedure SetupServiceCommitmentTemplate()
    begin
        ContractTestLibrary.CreateServiceCommitmentTemplate(ServiceCommitmentTemplate);
        ServiceCommitmentTemplate."Invoicing Item No." := Item."No.";
        ServiceCommitmentTemplate."Calculation Base %" := LibraryRandom.RandDecInRange(0, 100, 2);
        Evaluate(ServiceCommitmentTemplate."Billing Base Period", '<12M>');
        ServiceCommitmentTemplate.Modify(false);
    end;

    local procedure SetupServiceContractSetupForInventoryPick()
    var
        ServiceContractSetup: Record "Subscription Contract Setup";
    begin
        ServiceContractSetup.Get();
        ServiceContractSetup."Sub. Line Start Date Inv. Pick" := ServiceContractSetup."Sub. Line Start Date Inv. Pick"::"Posting Date";
        ServiceContractSetup.Modify(false);
    end;

    local procedure SetupWarehouseEmployee()
    var
        WarehouseEmployee: Record "Warehouse Employee";
    begin
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, Location.Code, true);
    end;

    local procedure TestSalesServiceCommitmentCustomerPriceGroup(CustomerPriceGroupCode: Code[20]; CustomerPriceGroupFilter: Text)
    var
        SalesServiceCommPriceGroupFilter: Text;
    begin
        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("Customer Price Group", CustomerPriceGroupCode);
        Customer.Modify(false);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", LibraryRandom.RandIntInRange(1, 100));
        SalesServiceCommitment.SetRange("Document No.", SalesLine."Document No.");
        SalesServiceCommPriceGroupFilter := CustomerPriceGroupFilter; // SalesServiceCommitment.GetCustomerPriceGroupFilter(SalesServiceCommitment);
        SalesServiceCommitment.FindSet();
        repeat
            Assert.AreEqual(SalesServiceCommPriceGroupFilter, CustomerPriceGroupFilter, 'Sales Service Commitments not created properly.');
        until SalesServiceCommitment.Next() = 0;
    end;

    local procedure TestSalesServiceCommitmentPackageFilterForSalesLine(SourceSalesLine: Record "Sales Line"; RemoveExistingPackageFromFilter: Boolean)
    var
        ItemServiceCommitmentPackage: Record "Item Subscription Package";
        StandardItemSrvCommPackageNotFoundErr: Label 'Item Subscription Package with Standard=true not found.', Locked = true;
        StandardServCommPackageFound: Boolean;
        PackageFilter: Text;
    begin
        PackageFilter := ItemServiceCommitmentPackage.GetPackageFilterForItem(SourceSalesLine, RemoveExistingPackageFromFilter);
        ServiceCommitmentPackage.SetFilter(Code, PackageFilter);
        ServiceCommitmentPackage.FindSet();
        repeat
            ItemServiceCommitmentPackage.Get(Item."No.", ServiceCommitmentPackage.Code);
            if RemoveExistingPackageFromFilter then
                ItemServiceCommitmentPackage.TestField(Standard, false);
            if ItemServiceCommitmentPackage.Standard then
                StandardServCommPackageFound := true;
        until ServiceCommitmentPackage.Next() = 0;

        if not RemoveExistingPackageFromFilter then
            if not StandardServCommPackageFound then
                Error(StandardItemSrvCommPackageNotFoundErr);
    end;

    local procedure TestSalesServiceCommitmentValues(var SalesServiceCommitmentToTest: Record "Sales Subscription Line"; var SalesServiceCommitmentToTestWith: Record "Sales Subscription Line")
    begin
        SalesServiceCommitmentToTest.TestField("Item No.", SalesServiceCommitmentToTestWith."Item No.");
        SalesServiceCommitmentToTest.TestField("Subscription Package Code", SalesServiceCommitmentToTestWith."Subscription Package Code");
        SalesServiceCommitmentToTest.TestField(Template, SalesServiceCommitmentToTestWith.Template);
        SalesServiceCommitmentToTest.TestField(Description, SalesServiceCommitmentToTestWith.Description);
        SalesServiceCommitmentToTest.TestField("Invoicing via", SalesServiceCommitmentToTestWith."Invoicing via");
        SalesServiceCommitmentToTest.TestField("Extension Term", SalesServiceCommitmentToTestWith."Extension Term");
        SalesServiceCommitmentToTest.TestField("Notice Period", SalesServiceCommitmentToTestWith."Notice Period");
        SalesServiceCommitmentToTest.TestField("Initial Term", SalesServiceCommitmentToTestWith."Initial Term");
        SalesServiceCommitmentToTest.TestField(Partner, SalesServiceCommitmentToTestWith.Partner);
        SalesServiceCommitmentToTest.TestField("Calculation Base Type", SalesServiceCommitmentToTestWith."Calculation Base Type");
        SalesServiceCommitmentToTest.TestField("Billing Base Period", SalesServiceCommitmentToTestWith."Billing Base Period");
        SalesServiceCommitmentToTest.TestField("Calculation Base %", SalesServiceCommitmentToTestWith."Calculation Base %");
        SalesServiceCommitmentToTest.TestField("Sub. Line Start Formula", SalesServiceCommitmentToTestWith."Sub. Line Start Formula");
        SalesServiceCommitmentToTest.TestField("Billing Rhythm", SalesServiceCommitmentToTestWith."Billing Rhythm");
        SalesServiceCommitmentToTest.TestField("Calculation Base Amount", SalesServiceCommitmentToTestWith."Calculation Base Amount");
        SalesServiceCommitmentToTest.TestField(Price, SalesServiceCommitmentToTestWith.Price);
        SalesServiceCommitmentToTest.TestField("Discount %", SalesServiceCommitmentToTestWith."Discount %");
        SalesServiceCommitmentToTest.TestField(Amount, SalesServiceCommitmentToTestWith.Amount);
    end;

    local procedure TestServiceCommitmentPriceCalculation(ServiceCommitmentToTest: Record "Subscription Line")
    var
        ExpectedPrice: Decimal;
    begin
        Currency.InitRoundingPrecision();
        ServiceCommitmentToTest.Validate("Calculation Base Amount", LibraryRandom.RandDec(1000, 2));
        ExpectedPrice := Round(ServiceCommitmentToTest."Calculation Base Amount" * ServiceCommitmentToTest."Calculation Base %" / 100, Currency."Unit-Amount Rounding Precision");
        ServiceCommitmentToTest.TestField(Price, ExpectedPrice);
    end;

    local procedure TestServiceCommitmentValues(var ServiceCommitmentToTest: Record "Subscription Line"; var SalesServiceCommitmentToTestWith: Record "Sales Subscription Line")
    var
        CurrExchRate: Record "Currency Exchange Rate";
    begin
        ServiceCommitmentToTest.TestField("Subscription Package Code", SalesServiceCommitmentToTestWith."Subscription Package Code");
        ServiceCommitmentToTest.TestField(Template, SalesServiceCommitmentToTestWith.Template);
        ServiceCommitmentToTest.TestField(Description, SalesServiceCommitmentToTestWith.Description);
        ServiceCommitmentToTest.TestField("Invoicing via", SalesServiceCommitmentToTestWith."Invoicing via");
        ServiceCommitmentToTest.TestField("Extension Term", SalesServiceCommitmentToTestWith."Extension Term");
        ServiceCommitmentToTest.TestField("Notice Period", SalesServiceCommitmentToTestWith."Notice Period");
        ServiceCommitmentToTest.TestField("Initial Term", SalesServiceCommitmentToTestWith."Initial Term");
        ServiceCommitmentToTest.TestField("Billing Base Period", SalesServiceCommitmentToTestWith."Billing Base Period");
        ServiceCommitmentToTest.TestField("Calculation Base %", SalesServiceCommitmentToTestWith."Calculation Base %");
        ServiceCommitmentToTest.TestField("Billing Rhythm", SalesServiceCommitmentToTestWith."Billing Rhythm");
        ServiceCommitmentToTest.TestField("Currency Code", Customer."Currency Code");
        ServiceCommitmentToTest.TestField(Price, SalesServiceCommitmentToTestWith.Price);
        ServiceCommitmentToTest.TestField(Amount, SalesServiceCommitmentToTestWith.Amount);
        ServiceCommitmentToTest.TestField("Discount Amount", SalesServiceCommitmentToTestWith."Discount Amount");
        ServiceCommitmentToTest.TestField("Price (LCY)",
                    CurrExchRate.ExchangeAmtFCYToLCY(WorkDate(), Customer."Currency Code", SalesServiceCommitmentToTestWith.Price, ServiceCommitmentToTest."Currency Factor"));
        ServiceCommitmentToTest.TestField("Amount (LCY)",
                    CurrExchRate.ExchangeAmtFCYToLCY(WorkDate(), Customer."Currency Code", SalesServiceCommitmentToTestWith.Amount, ServiceCommitmentToTest."Currency Factor"));
        ServiceCommitmentToTest.TestField("Discount Amount (LCY)",
                    CurrExchRate.ExchangeAmtFCYToLCY(WorkDate(), Customer."Currency Code", SalesServiceCommitmentToTestWith."Discount Amount", ServiceCommitmentToTest."Currency Factor"));
        ServiceCommitmentToTest.TestField("Unit Cost", SalesServiceCommitmentToTestWith."Unit Cost");
        ServiceCommitmentToTest.TestField("Unit Cost (LCY)",
                    CurrExchRate.ExchangeAmtFCYToLCY(WorkDate(), Customer."Currency Code", SalesServiceCommitmentToTestWith."Unit Cost", ServiceCommitmentToTest."Currency Factor"));
        ServiceCommitmentToTest.TestField("Price Binding Period", SalesServiceCommitmentToTestWith."Price Binding Period");
        ServiceCommitmentToTest.TestField("Next Price Update", CalcDate(SalesServiceCommitmentToTestWith."Price Binding Period", ServiceCommitmentToTest."Subscription Line Start Date"));
        ServiceCommitmentToTest.TestField("Create Contract Deferrals", SalesServiceCommitmentToTestWith."Create Contract Deferrals");
    end;

    local procedure TestServiceObjectWithSerialNoExists()
    var
        i: Integer;
    begin
        ServiceObject.Reset();
        ServiceObject.FilterOnItemNo(Item."No.");
        for i := 1 to NoOfServiceObjects do begin
            ServiceObject.SetRange("Serial No.", SerialNo[i]); // check if Serial Object with specific Serial No. is created
            ServiceObject.FindFirst();
            ServiceObject.TestField(Quantity, 1);
        end;
    end;

    local procedure TestServiceObjectWithSerialNoExpectedCount()
    begin
        ServiceObject.Reset();
        ServiceObject.FilterOnItemNo(Item."No.");
        ServiceObject.SetFilter("Serial No.", '<>%1', '');
        Assert.RecordCount(ServiceObject, NoOfServiceObjects);
    end;

    local procedure UpdateDefaultItemQuantityOnSalesSetup(DefaultItemQuantity: Boolean)
    var
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
    begin
        SalesReceivablesSetup.Get();
        SalesReceivablesSetup.Validate("Default Item Quantity", DefaultItemQuantity);
        SalesReceivablesSetup.Modify(true);
    end;

    local procedure VerifySalesSubscriptionLinesFromStandardPackageOnly(ItemNo: Code[20]; StandardPackageCode: Code[20])
    var
        ItemSalesLine: Record "Sales Line";
        SalesSubscriptionLine: Record "Sales Subscription Line";
        SubscriptionPackageLine: Record "Subscription Package Line";
    begin
        ItemSalesLine.SetRange("Document Type", SalesHeader."Document Type");
        ItemSalesLine.SetRange("Document No.", SalesHeader."No.");
        ItemSalesLine.SetRange(Type, Enum::"Sales Line Type"::Item);
        ItemSalesLine.SetRange("No.", ItemNo);
        ItemSalesLine.FindFirst();

        SubscriptionPackageLine.SetRange("Subscription Package Code", StandardPackageCode);
        SalesSubscriptionLine.FilterOnSalesLine(ItemSalesLine);
        Assert.RecordCount(SalesSubscriptionLine, SubscriptionPackageLine.Count());

        SalesSubscriptionLine.SetFilter("Subscription Package Code", '<>%1', StandardPackageCode);
        Assert.RecordIsEmpty(SalesSubscriptionLine);
    end;

    local procedure VerifyServiceCommitmentUnitCostFromSalesServiceCommitment(ServiceCommitmentParam: Record "Subscription Line"; var TempSalesServiceCommitment: Record "Sales Subscription Line" temporary)
    var
        ValueNotCorrectTok: Label '%1 value is not correct.', Locked = true;
    begin
        ServiceCommitmentParam.TestField("Unit Cost");
        ServiceCommitmentParam.TestField("Unit Cost (LCY)");
        Assert.AreEqual(ServiceCommitmentParam."Unit Cost", TempSalesServiceCommitment."Unit Cost", StrSubstNo(ValueNotCorrectTok, ServiceCommitmentParam.FieldCaption("Unit Cost")));
        Assert.AreEqual(ServiceCommitmentParam."Unit Cost (LCY)", TempSalesServiceCommitment."Unit Cost (LCY)", StrSubstNo(ValueNotCorrectTok, ServiceCommitmentParam.FieldCaption("Unit Cost (LCY)")));
    end;
    #endregion Procedures

    #region Subscribers

    [EventSubscriber(ObjectType::Table, Database::"Sales Line", OnAfterIsExcludedFromDocumentTotals, '', false, false)]
    local procedure ExcludeSalesLineOnAfterIsExcludedFromDocumentTotals(SalesLine: Record "Sales Line"; var Result: Boolean)
    begin
        if SalesLine."Line No." = SalesLineNoExcludedFromDocTotals then
            Result := true;
    end;

    #endregion Subscribers

    #region Handlers

    [ModalPageHandler]
    procedure AssignServiceCommitmentsCaptureCaptionModalPageHandler(var AssignServiceCommitments: TestPage "Assign Service Commitments")
    begin
        LibraryVariableStorage.Enqueue(AssignServiceCommitments.Caption());
        AssignServiceCommitments.Cancel().Invoke();
    end;

    [ModalPageHandler]
    procedure AssignServiceCommitmentsCountingModalPageHandler(var AssignServiceCommitments: TestPage "Assign Service Commitments")
    begin
        AssignSubscriptionLinesOpenedCount += 1;
        AssignServiceCommitments.Cancel().Invoke();
    end;

    [ModalPageHandler]
    procedure AssignServiceCommitmentsModalPageHandler(var AssignServiceCommitments: TestPage "Assign Service Commitments")
    begin
        AssignServiceCommitments.Cancel().Invoke();
    end;

    [ConfirmHandler]
    procedure ConfirmHandlerYes(Message: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [ModalPageHandler]
    procedure ExchangeRateSelectionModalPageHandler(var ExchangeRateSelectionPage: TestPage "Exchange Rate Selection")
    begin
        ExchangeRateSelectionPage.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure GetListOfProposedSrvCommitmentsModalPageHandler(var AssignServiceCommitments: TestPage "Assign Service Commitments")
    begin
        AssignServiceCommitments.First();
        repeat
            LibraryVariableStorage.Enqueue(AssignServiceCommitments.Code.Value);
        until AssignServiceCommitments.Next() = false;
    end;

    [MessageHandler]
    procedure MessageHandler(Message: Text[1024])
    begin
    end;

    [RequestPageHandler]
    procedure SalesOrderConfRequestPageHandler(var StandardSalesOrderConf: TestRequestPage "Standard Sales - Order Conf.")
    begin
    end;

    [PageHandler]
    procedure ServCommWOCustContractPageHandler(var ServCommWOCustContractPage: TestPage "Serv. Comm. WO Cust. Contract")
    begin
        ServCommWOCustContractPage.AssignAllServiceCommitmentsAction.Invoke();
    end;

    [StrMenuHandler]
    procedure StrMenuHandler(Option: Text[1024]; var Choice: Integer; Instruction: Text[1024])
    begin
        Choice := 2;
    end;

    #endregion Handlers
}
#pragma warning restore AA0210
