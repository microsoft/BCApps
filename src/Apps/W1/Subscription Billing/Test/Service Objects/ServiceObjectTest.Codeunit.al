namespace Microsoft.SubscriptionBilling;

using Microsoft.CRM.Contact;
using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Foundation.Attachment;
using Microsoft.Foundation.Calendar;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Item.Attribute;
using Microsoft.Pricing.Asset;
using Microsoft.Pricing.Calculation;
using Microsoft.Pricing.PriceList;
using Microsoft.Pricing.Source;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.Pricing;
using System.TestLibraries.Utilities;

#pragma warning disable AA0210
codeunit 148157 "Service Object Test"
{
    Subtype = Test;
    TestType = Uncategorized;
    Access = Internal;

    var
        Assert: Codeunit Assert;
        ContractTestLibrary: Codeunit "Contract Test Library";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryPriceCalculation: Codeunit "Library - Price Calculation";
        LibraryRandom: Codeunit "Library - Random";
        LibrarySales: Codeunit "Library - Sales";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        NoStartDateErr: Label 'Start Date is not entered.', Locked = true;
        NaturalNumberRatioErr: Label 'The ratio of ''%1'' and ''%2'' or vice versa must give a natural number.', Comment = '%1=Field Caption, %2=Field Caption';
        CurrentPeriodErr: Label 'Current Period cannot be used for The Date Formula.';
        ComplexFormulaErr: Label 'The Date Formula cannot be complex.';
        IsInitialized: Boolean;

    #region Tests
    [Test]
    procedure BillToCustomerPriceGroupIsTakenIntoAccountWhenChangingEndUserCustomer()
    var
        Item: Record Item;
        SubscriptionHeader: Record "Subscription Header";
        ServiceCommitmentTemplate: Record "Sub. Package Line Template";
        SubscriptionPackage: Record "Subscription Package";
        SubscriptionPackageLine: Record "Subscription Package Line";
        ItemSubscriptionPackage: Record "Item Subscription Package";
        BillToCustomers: array[2] of Record Customer;
        Customers: array[2] of Record Customer;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        PriceGroups: array[3] of Record "Customer Price Group";
        Index: Integer;
    begin
        // [SCENARIO] When changing End-User Customer, the Customer Price Group from new Customer "Bill-to Customer No." should be taken into account
        ClearAll();

        // [GIVEN] Two CustomerPriceGroups and two BillToCustomers, each has assigned specific CustomerPriceGroup
        for Index := 1 to ArrayLen(BillToCustomers) do begin
            LibrarySales.CreateCustomer(BillToCustomers[Index]);
            LibrarySales.CreateCustomerPriceGroup(PriceGroups[Index]);
            BillToCustomers[Index].Validate("Customer Price Group", PriceGroups[Index].Code);
            BillToCustomers[Index].Modify(false);
        end;

        // [GIVEN] Customer1 and Customer2 with changed "Billing-to Customer No." to BillToCustomer1 and BillToCustomer2 respectively
        for Index := 1 to ArrayLen(Customers) do begin
            LibrarySales.CreateCustomer(Customers[Index]);
            Customers[Index].Validate("Bill-to Customer No.", BillToCustomers[Index]."No.");
            Customers[Index].Modify(false);
        end;

        // [GIVEN] Item with "Sales with Service Commitment" option, assigned to Service Commitment Package with CustomerPriceGroup3 and set as Standard
        ContractTestLibrary.CreateServiceCommitmentTemplateSetup(ServiceCommitmentTemplate, '<12M>', Enum::"Invoicing Via"::Sales);
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, SubscriptionPackage, SubscriptionPackageLine);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Sales with Service Commitment", SubscriptionPackage.Code);
        LibrarySales.CreateCustomerPriceGroup(PriceGroups[3]);
        SubscriptionPackage.Validate("Price Group", PriceGroups[3].Code);
        SubscriptionPackage.Modify(false);

        ItemSubscriptionPackage.Get(Item."No.", SubscriptionPackage.Code);
        ItemSubscriptionPackage.Validate(Standard, true);
        ItemSubscriptionPackage.Modify(false);

        // [GIVEN] SalesOrder created and posted for Customer1 and Item
        LibrarySales.CreateSalesHeader(SalesHeader, Enum::"Sales Document Type"::Order, Customers[1]."No.");
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", 1);
        LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [WHEN] Find Service Object created from posting SalesOrder
        SubscriptionHeader.SetRange("End-User Customer No.", Customers[1]."No.");
        SubscriptionHeader.SetRange(Type, Enum::"Service Object Type"::Item);
        SubscriptionHeader.SetRange("Source No.", Item."No.");
        SubscriptionHeader.FindFirst();
        SubscriptionHeader.SetRange("End-User Customer No.");
        SubscriptionHeader.SetRange(Type, Enum::"Service Object Type"::Item);
        SubscriptionHeader.SetRange("Source No.", Item."No.");
        SubscriptionHeader.SetRecFilter();
        SubscriptionHeader.SetHideValidationDialog(true);

        // [THEN] Make sure Customer Price Group = PriceGroup1 for both Service Object and Service Commitment
        VerifyPriceGroupInServiceObjectAndServiceCommitment(SubscriptionHeader."No.", SubscriptionHeader."Customer Price Group", PriceGroups[1].Code, PriceGroups[1].Code);

        // [WHEN] Change End-User Customer to Customer2
        SubscriptionHeader.Validate("End-User Customer No.", Customers[2]."No.");
        SubscriptionHeader.Modify(true);

        // [THEN] Make sure Customer Price Group = PriceGroup2 for Service Object and PriceGroup3 for Service Commitment (taken from standard Service Commitment Package)
        VerifyPriceGroupInServiceObjectAndServiceCommitment(SubscriptionHeader."No.", SubscriptionHeader."Customer Price Group", PriceGroups[2].Code, PriceGroups[3].Code);
    end;

    [Test]
    procedure CheckArchivedServCommAmounts()
    var
        Item: Record Item;
        ServComm: Record "Subscription Line";
        TempServComm: Record "Subscription Line" temporary;
        ServCommArchive: Record "Subscription Line Archive";
        ServiceObject: Record "Subscription Header";
        OldQuantity: Decimal;
    begin
        Initialize();

        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, false, true);

        // Save Subscription Lines before changing quantity
        ServComm.SetRange("Subscription Header No.", ServiceObject."No.");
        ServComm.FindSet();
        repeat
            TempServComm := ServComm;
            TempServComm.Insert(false);
        until ServComm.Next() = 0;

        // Change quantity to create entries in Subscription Line Archive
        OldQuantity := ServiceObject.Quantity;
        ServiceObject.Validate(Quantity, LibraryRandom.RandDecInRange(2, 10, 2));
        ServiceObject.Modify(false);

        // Check if archive has saved the correct (old) Amount
        ServCommArchive.SetRange("Subscription Header No.", ServiceObject."No.");
        ServCommArchive.SetRange("Quantity (Sub. Header)", OldQuantity);
        ServCommArchive.FindSet();
        repeat
            TempServComm.Get(ServCommArchive."Original Entry No.");
            Assert.AreEqual(TempServComm.Amount, ServCommArchive.Amount, 'Service Amount in Service Commitment Archive should be the value of the Service Commitment before the quantity change.');
        until ServCommArchive.Next() = 0;
    end;

    [Test]
    procedure CheckArchivedServCommVariantCode()
    var
        Customer: Record Customer;
        Item: Record Item;
        ItemVariant: Record "Item Variant";
        ServiceCommitmentArchive: Record "Subscription Line Archive";
        ServiceObject: Record "Subscription Header";
        PreviousVariantCode: Code[10];
    begin
        // [SCENARIO] Create Subscription with the Subscription Line, create Item Variant and create Sales Price
        // [SCENARIO] Change the Variant Code in Subscription and check the value in Subscription Line Archive
        // [SCENARIO] Variant Code in Subscription Line Archive should be the value of the Subscription before the Variant Code change
        Initialize();

        // [GIVEN] Setup
        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, true, true);

        LibrarySales.CreateCustomer(Customer);
        LibraryInventory.CreateItemVariant(ItemVariant, Item."No.");
        ServiceObject.Validate("End-User Customer No.", Customer."No.");
        ServiceObject.Validate("Variant Code", ItemVariant.Code);
        ServiceObject.Modify(true);

        // [WHEN] Change the Variant Code to create entries in Subscription Line Archive
        PreviousVariantCode := ServiceObject."Variant Code";
        LibraryInventory.CreateItemVariant(ItemVariant, Item."No.");
        ServiceObject.Validate("Variant Code", ItemVariant.Code);
        ServiceObject.Modify(false);

        // Check if archive has saved the correct (old) Variant Code
        ServiceCommitmentArchive.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitmentArchive.SetRange("Variant Code (Sub. Header)", PreviousVariantCode);
        Assert.RecordIsNotEmpty(ServiceCommitmentArchive);
    end;

    [Test]
    procedure CheckCalculationDateFormulaEntry()
    var
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
    begin
        Initialize();

        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, false, false);
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");

        Commit();  // retain data after asserterror

        ContractTestLibrary.ValidateBillingBasePeriodAndBillingRhythmOnServiceCommitment(ServiceCommitment, '<5D>', '<20D>');
        ContractTestLibrary.ValidateBillingBasePeriodAndBillingRhythmOnServiceCommitment(ServiceCommitment, '<1W>', '<4W>');
        ContractTestLibrary.ValidateBillingBasePeriodAndBillingRhythmOnServiceCommitment(ServiceCommitment, '<1M>', '<6Q>');
        ContractTestLibrary.ValidateBillingBasePeriodAndBillingRhythmOnServiceCommitment(ServiceCommitment, '<1Q>', '<3Q>');
        ContractTestLibrary.ValidateBillingBasePeriodAndBillingRhythmOnServiceCommitment(ServiceCommitment, '<1Y>', '<2Y>');
        ContractTestLibrary.ValidateBillingBasePeriodAndBillingRhythmOnServiceCommitment(ServiceCommitment, '<3M>', '<1Y>');
        ContractTestLibrary.ValidateBillingBasePeriodAndBillingRhythmOnServiceCommitment(ServiceCommitment, '<6M>', '<1Q>');

        asserterror ContractTestLibrary.ValidateBillingBasePeriodAndBillingRhythmOnServiceCommitment(ServiceCommitment, '<1D>', '<1M>');
        Assert.ExpectedError(StrSubstNo(NaturalNumberRatioErr, ServiceCommitment.FieldCaption("Billing Base Period"), ServiceCommitment.FieldCaption("Billing Rhythm")));
        asserterror ContractTestLibrary.ValidateBillingBasePeriodAndBillingRhythmOnServiceCommitment(ServiceCommitment, '<1W>', '<1M>');
        Assert.ExpectedError(StrSubstNo(NaturalNumberRatioErr, ServiceCommitment.FieldCaption("Billing Base Period"), ServiceCommitment.FieldCaption("Billing Rhythm")));
        asserterror ContractTestLibrary.ValidateBillingBasePeriodAndBillingRhythmOnServiceCommitment(ServiceCommitment, '<2M>', '<7M>');
        Assert.ExpectedError(StrSubstNo(NaturalNumberRatioErr, ServiceCommitment.FieldCaption("Billing Base Period"), ServiceCommitment.FieldCaption("Billing Rhythm")));
        asserterror ContractTestLibrary.ValidateBillingBasePeriodAndBillingRhythmOnServiceCommitment(ServiceCommitment, '<2Q>', '<5Q>');
        Assert.ExpectedError(StrSubstNo(NaturalNumberRatioErr, ServiceCommitment.FieldCaption("Billing Base Period"), ServiceCommitment.FieldCaption("Billing Rhythm")));
        asserterror ContractTestLibrary.ValidateBillingBasePeriodAndBillingRhythmOnServiceCommitment(ServiceCommitment, '<2Y>', '<3Y>');
        Assert.ExpectedError(StrSubstNo(NaturalNumberRatioErr, ServiceCommitment.FieldCaption("Billing Base Period"), ServiceCommitment.FieldCaption("Billing Rhythm")));
        asserterror ContractTestLibrary.ValidateBillingBasePeriodAndBillingRhythmOnServiceCommitment(ServiceCommitment, '<CM>', '<1Y>');
        Assert.ExpectedError(StrSubstNo(CurrentPeriodErr));
        asserterror ContractTestLibrary.ValidateBillingBasePeriodAndBillingRhythmOnServiceCommitment(ServiceCommitment, '<1M + 1Q>', '<1Y>');
        Assert.ExpectedError(StrSubstNo(ComplexFormulaErr));
    end;

    [Test]
    procedure CheckChangeQuantityIfCustomerPostingGroupEmpty()
    var
        CustomerWithPostingGroup: Record Customer;
        EndUserCustomer: Record Customer;
        Item: Record Item;
        ServiceObject: Record "Subscription Header";
        OldQuantity: Decimal;
    begin
        Initialize();

        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, false, false);

        ContractTestLibrary.CreateCustomer(EndUserCustomer);
        ContractTestLibrary.CreateCustomer(CustomerWithPostingGroup);
        EndUserCustomer.Validate("Customer Posting Group", '');
        EndUserCustomer.Validate("Bill-to Customer No.", CustomerWithPostingGroup."No.");
        EndUserCustomer.Modify(false);

        ServiceObject.Validate("End-User Customer No.", EndUserCustomer."No.");
        ServiceObject.Modify(false);
        OldQuantity := ServiceObject.Quantity;
        ServiceObject.Validate(Quantity, ServiceObject.Quantity + 1);
        Assert.AreEqual(OldQuantity + 1, ServiceObject.Quantity, 'Service Object Quantity has to be changeable with "Customer Posting Group" filled for "Bill-to Customer No.".');
    end;

    [Test]
    procedure CheckChangeServiceObjectSN()
    var
        Item: Record Item;
        ServCommArchive: Record "Subscription Line Archive";
        ServiceObject: Record "Subscription Header";
        SN: Code[50];
        ServiceObjectPage: TestPage "Service Object";
    begin
        Initialize();

        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, true, false);
        SN := ServiceObject."Serial No.";

        ServCommArchive.Reset();
        ServCommArchive.SetRange("Subscription Header No.", ServiceObject."No.");
        ServCommArchive.DeleteAll(false);

        ServiceObjectPage.OpenView();
        ServiceObjectPage.GoToRecord(ServiceObject);
        ServiceObjectPage."Serial No.".SetValue(LibraryRandom.RandText(MaxStrLen(ServiceObject."Serial No.")));
        ServiceObjectPage.Close();

        ServCommArchive.Reset();
        ServCommArchive.SetRange("Subscription Header No.", ServiceObject."No.");
        ServCommArchive.FindFirst();
        Assert.AreEqual(SN, ServCommArchive."Serial No. (Sub. Header)", 'The original Serial No. should have been archived.');
        Assert.RecordCount(ServCommArchive, 1);
    end;

    [Test]
    procedure CheckClearTerminationPeriods()
    var
        ItemSubscriptionPackage: Record "Item Subscription Package";
        SubscriptionPackageLine: Record "Subscription Package Line";
        SubscriptionLine: Record "Subscription Line";
        SubscriptionPackage: Record "Subscription Package";
        SubscriptionHeader: Record "Subscription Header";
        SubscriptionTemplateCode: Code[20];
        ServiceAndCalculationStartDate: Date;
        ServiceEndDate: Date;
    begin
        // [SCENARIO] Termination periods are cleared when Service End Date is set to a date in the past
        // [SCENARIO] This ensures that ended services don't show active termination periods
        Initialize();

        // [GIVEN] A Subscription Line with Initial Term of 12M, Extension Term of 12M, and Notice Period of 1M
        // [GIVEN] Service Start Date is set to 6 months ago
        ServiceAndCalculationStartDate := CalcDate('<-6M>', WorkDate());
        SetupServiceObjectTemplatePackageAndAssignItemToPackage(SubscriptionTemplateCode, SubscriptionHeader, SubscriptionPackage, SubscriptionPackageLine);
        ModifyCurrentServiceCommPackageLine('<12M>', '<12M>', '<1M>', SubscriptionPackageLine);

        SubscriptionPackage.SetFilter(Code, ItemSubscriptionPackage.GetPackageFilterForItem(SubscriptionHeader."Source No."));
        SubscriptionHeader.InsertServiceCommitmentsFromServCommPackage(ServiceAndCalculationStartDate, SubscriptionPackage);

        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        SubscriptionLine.FindFirst();

        // [GIVEN] End Date is not auto-set because Subsequent Term (Extension Term) is defined; Term Until and Cancellation are still populated
        Assert.AreEqual(0D, SubscriptionLine."Subscription Line End Date", '"Service End Date" should not be set when Subsequent Term is defined.');
        Assert.AreNotEqual(0D, SubscriptionLine."Term Until", '"Term Until" not set.');
        Assert.AreNotEqual(0D, SubscriptionLine."Cancellation Possible Until", '"Cancellation Possible Until" is not set.');

        // [WHEN] The Subscription Line End Date is changed to a date in the past (before WorkDate)
        ServiceEndDate := CalcDate('<-3M>', WorkDate());
        SubscriptionLine.Validate("Subscription Line End Date", ServiceEndDate);

        // [THEN] Term Until and Cancellation Possible Until are cleared (set to 0D)
        Assert.AreEqual(0D, SubscriptionLine."Term Until", '"Term Until" not cleared.');
        Assert.AreEqual(0D, SubscriptionLine."Cancellation Possible Until", '"Cancellation Possible Until" is not cleared.');
    end;

    [Test]
    procedure CheckCreateServiceObjectWithGLAccountNo()
    var
        GLAccount: Record "G/L Account";
        ServiceObject: Record "Subscription Header";
    begin
        ClearAll();
        ContractTestLibrary.CreateServiceObjectForGLAccount(ServiceObject, GLAccount);
        ServiceObject.TestField(Type, ServiceObject.Type::"G/L Account");
        ServiceObject.TestField("Source No.", GLAccount."No.");
        ServiceObject.TestField(Description, GLAccount.Name);
        ServiceObject.TestField(Quantity, 1);
    end;

    [Test]
    procedure CheckDeleteServiceObjectWithArchivedServComm()
    var
        Item: Record Item;
        ServComm: Record "Subscription Line";
        ServCommArchive: Record "Subscription Line Archive";
        ServiceObject: Record "Subscription Header";
    begin
        Initialize();

        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, false, true);

        // Change quantity to create entries in Subscription Line Archive
        ServiceObject.Validate(Quantity, LibraryRandom.RandDecInRange(2, 10, 2));
        ServiceObject.Modify(false);
        ServCommArchive.SetRange("Subscription Header No.", ServiceObject."No.");
        Assert.AreNotEqual(0, ServCommArchive.Count(), 'Entries in Service Commitment Archive should exist after changing quantity in Service Object.');

        // Delete Subscription Lines & Subscriptions to check if archive gets deleted
        ServComm.Reset();
        ServComm.SetRange("Subscription Header No.", ServiceObject."No.");
        ServComm.DeleteAll(false);

        ServiceObject.Delete(true);
        Assert.AreEqual(0, ServCommArchive.Count(), 'Entries in Service Commitment Archive should be deleted after deleting Service Object.');
    end;

    [Test]
    procedure CheckSubscriptionLinesAreDeletedWhenSubscriptionHeaderIsDeleted()
    var
        Item: Record Item;
        SubscriptionLine: Record "Subscription Line";
        SubscriptionHeader: Record "Subscription Header";
    begin
        // [SCENARIO] When deleting a subscription header, all unassigned subscription lines should be deleted
        Initialize();

        // [GIVEN] A subscription header with subscription lines not assigned to contracts
        SetupServiceObjectWithServiceCommitment(Item, SubscriptionHeader, false, false);

        // Verify Subscription Lines exist
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        Assert.RecordIsNotEmpty(SubscriptionLine);

        // [WHEN] The subscription header is deleted
        SubscriptionHeader.Delete(true);

        // [THEN] The subscription lines are deleted
        SubscriptionLine.Reset();
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        Assert.RecordIsEmpty(SubscriptionLine);
    end;

    [Test]
    [HandlerFunctions('AssignServiceCommitmentsModalPageHandler')]

    procedure CheckInvoicingItemNoInServiceObjectWithServiceCommitmentItem()
    var
        Item: Record Item;
        ServiceCommPackageLine: Record "Subscription Package Line";
        ServiceCommitment: Record "Subscription Line";
        ServiceCommitmentPackage: Record "Subscription Package";
        ServiceCommitmentTemplate: Record "Sub. Package Line Template";
        ServiceObject: Record "Subscription Header";
        ServiceObjectPage: TestPage "Service Object";
    begin
        Initialize();

        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item");
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, Item, false);
        ContractTestLibrary.CreateServiceCommitmentTemplate(ServiceCommitmentTemplate, '<12M>', 10, "Invoicing Via"::Contract, "Calculation Base Type"::"Document Price", false);

        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage, ServiceCommPackageLine);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, ServiceCommitmentPackage.Code);

        Evaluate(ServiceCommPackageLine."Extension Term", '<1M>');
        Evaluate(ServiceCommPackageLine."Notice Period", '<1M>');
        Evaluate(ServiceCommPackageLine."Initial Term", '<1M>');
        ServiceCommPackageLine.Partner := Enum::"Service Partner"::Vendor;
        Evaluate(ServiceCommPackageLine."Billing Rhythm", '<12M>');
        Evaluate(ServiceCommPackageLine."Price Binding Period", '<1M>');
        ServiceCommPackageLine.Modify(false);

        ServiceObjectPage.OpenEdit();
        ServiceObjectPage.GoToRecord(ServiceObject);
        ServiceObjectPage.AssignServices.Invoke();

        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");
        ServiceCommitment.TestField("Invoicing Item No.", Item."No.");
    end;

    [Test]
    [HandlerFunctions('ServiceObjectAttributeValueEditorModalPageHandlerTestValues')]
    procedure CheckLoadServiceObjectAttributes()
    var
        Item: Record Item;
        ItemAttribute: array[2] of Record "Item Attribute";
        ItemAttributeValue: array[2] of Record "Item Attribute Value";
        ServiceObject: Record "Subscription Header";
        ServiceObjectTestPage: TestPage "Service Object";
    begin
        Initialize();

        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item");
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, Item, false);
        ContractTestLibrary.CreateItemAttributeMappedToServiceObject(ServiceObject."No.", ItemAttribute[1], ItemAttributeValue[1], false);
        ContractTestLibrary.CreateItemAttributeMappedToServiceObject(ServiceObject."No.", ItemAttribute[2], ItemAttributeValue[2], true);

        LibraryVariableStorage.Enqueue(ItemAttribute[1].ID);
        LibraryVariableStorage.Enqueue(ItemAttribute[2].ID);
        LibraryVariableStorage.Enqueue(ItemAttributeValue[1].ID);
        LibraryVariableStorage.Enqueue(ItemAttributeValue[2].ID);
        ServiceObjectTestPage.OpenEdit();
        ServiceObjectTestPage.GoToRecord(ServiceObject);
        ServiceObjectTestPage.Attributes.Invoke(); // ServiceObjectAttributeValueEditorModalPageHandlerTestValues
    end;

    [Test]
    procedure CheckServiceCommitmentBaseAmountAssignment()
    var
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
    begin
        Initialize();

        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, true, true);
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");

        ServiceCommitment.TestField("Calculation Base Amount", Item."Unit Price");

        ServiceCommitment.Next();
        ServiceCommitment.TestField("Calculation Base Amount", Item."Unit Cost");
    end;

    [Test]
    procedure CheckServiceCommitmentCalculationBaseAmountIsNotRecalculatedOnServiceObjectQuantityChange()
    var
        Currency: Record Currency;
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
        ExpectedCalculationBaseAmount: Decimal;
        ExpectedServiceAmount: Decimal;
        Price: Decimal;
        Quantity2: Decimal;
    begin
        Initialize();

        // If Subscription Line field "Calculation Base Amount" is changed manually
        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, false, false);
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");

        ServiceCommitment.TestField("Calculation Base Amount");
        ExpectedCalculationBaseAmount := LibraryRandom.RandDec(100, 2);
        ServiceCommitment.Validate("Calculation Base Amount", ExpectedCalculationBaseAmount);
        ServiceCommitment.Modify(false);

        Currency.InitRoundingPrecision();
        Price := Round(ExpectedCalculationBaseAmount * ServiceCommitment."Calculation Base %" / 100, Currency."Unit-Amount Rounding Precision");
        ExpectedServiceAmount := Round(ServiceObject.Quantity * Price, Currency."Amount Rounding Precision");
        ServiceCommitment.TestField(Amount, ExpectedServiceAmount);

        // [WHEN] Subscription Quantity is changed
        Quantity2 := LibraryRandom.RandDec(10, 2);
        while Quantity2 = ServiceObject.Quantity do
            Quantity2 := LibraryRandom.RandDec(10, 2);
        Price := Round(ExpectedCalculationBaseAmount * ServiceCommitment."Calculation Base %" / 100, Currency."Unit-Amount Rounding Precision");
        ExpectedServiceAmount := Round(Quantity2 * Price, Currency."Amount Rounding Precision");
        ServiceObject.Validate(Quantity, Quantity2);

        // [THEN] "Calculation Base Amount" field should not be recalculated
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");
        ServiceCommitment.TestField("Calculation Base Amount", ExpectedCalculationBaseAmount);
        ServiceCommitment.TestField(Amount, ExpectedServiceAmount);
    end;

    [Test]
    procedure CheckServiceCommitmentDiscountCalculation()
    var
        Currency: Record Currency;
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
        DiscountAmount: Decimal;
        DiscountPercent: Decimal;
        ExpectedDiscountAmount: Decimal;
        ExpectedDiscountPercent: Decimal;
        ServiceAmountInt: Integer;
    begin
        Initialize();

        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, false, false);
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");

        ServiceCommitment.TestField("Discount %", 0);
        ServiceCommitment.TestField("Discount Amount", 0);
        Currency.InitRoundingPrecision();

        DiscountPercent := LibraryRandom.RandDec(50, 2);
        ExpectedDiscountAmount := Round(ServiceCommitment.Amount * DiscountPercent / 100, Currency."Amount Rounding Precision");
        ServiceCommitment.Validate("Discount %", DiscountPercent);
        ServiceCommitment.TestField("Discount Amount", ExpectedDiscountAmount);

        Evaluate(ServiceAmountInt, Format(ServiceCommitment.Amount, 0, '<Integer>'));
        DiscountAmount := LibraryRandom.RandDec(ServiceAmountInt, 2);
        ExpectedDiscountPercent := Round(DiscountAmount / Round((ServiceCommitment.Price * ServiceObject.Quantity), Currency."Amount Rounding Precision") * 100, 0.00001);
        ServiceCommitment.Validate("Discount Amount", DiscountAmount);
        ServiceCommitment.TestField("Discount %", ExpectedDiscountPercent);
    end;

    [Test]
    procedure CheckServiceCommitmentPriceCalculation()
    var
        Currency: Record Currency;
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
        ExpectedPrice: Decimal;
    begin
        Initialize();

        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, true, true);
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");

        Currency.InitRoundingPrecision();
        ExpectedPrice := Round(Item."Unit Price" * ServiceCommitment."Calculation Base %" / 100, Currency."Unit-Amount Rounding Precision");
        ServiceCommitment.TestField(Price, ExpectedPrice);

        ServiceCommitment.Next();
        ExpectedPrice := Round(Item."Unit Cost" * ServiceCommitment."Calculation Base %" / 100, Currency."Unit-Amount Rounding Precision");
        ServiceCommitment.TestField(Price, ExpectedPrice);
    end;

    [Test]
    procedure CheckServiceCommitmentUnitCostCalculation()
    var
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
    begin
        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, false, true);
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");
        VerifyUnitCost(ServiceCommitment, Item);
        ServiceCommitment.Next();
        VerifyUnitCost(ServiceCommitment, Item);
    end;

    [Test]
    procedure CheckServiceCommitmentServiceAmountCalculation()
    var
        Currency: Record Currency;
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
        ChangedCalculationBaseAmount: Decimal;
        DiscountPercent: Decimal;
        ExpectedServiceAmount: Decimal;
        MaxServiceAmount: Decimal;
        NegativeServiceAmount: Decimal;
        Price: Decimal;
        ServiceAmountBiggerThanPrice: Decimal;
    begin
        Initialize();

        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, false, false);
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");

        Currency.InitRoundingPrecision();
        Price := Round(Item."Unit Price" * ServiceCommitment."Calculation Base %" / 100, Currency."Unit-Amount Rounding Precision");
        ExpectedServiceAmount := Round(ServiceObject.Quantity * Price, Currency."Amount Rounding Precision");
        ServiceCommitment.TestField(Amount, ExpectedServiceAmount);

        ChangedCalculationBaseAmount := LibraryRandom.RandDec(1000, 2);
        ServiceCommitment.Validate("Calculation Base Amount", ChangedCalculationBaseAmount);

        ExpectedServiceAmount := Round((ServiceCommitment.Price * ServiceObject.Quantity), Currency."Amount Rounding Precision");
        ServiceCommitment.TestField(Amount, ExpectedServiceAmount);

        DiscountPercent := LibraryRandom.RandDec(100, 2);
        ServiceCommitment.Validate("Discount %", DiscountPercent);

        ExpectedServiceAmount := Round((ServiceCommitment.Price * ServiceObject.Quantity), Currency."Amount Rounding Precision");
        ExpectedServiceAmount := ExpectedServiceAmount - Round((ExpectedServiceAmount * DiscountPercent / 100), Currency."Amount Rounding Precision");
        ServiceCommitment.TestField(Amount, ExpectedServiceAmount);
        Commit(); // retain data after asserterror

        ServiceAmountBiggerThanPrice := Round(ServiceCommitment.Price * (ServiceObject.Quantity + 1), Currency."Amount Rounding Precision");
        asserterror ServiceCommitment.Validate(Amount, ServiceAmountBiggerThanPrice);
        NegativeServiceAmount := -1 * LibraryRandom.RandDec(100, 2);
        asserterror ServiceCommitment.Validate(Amount, NegativeServiceAmount);
        MaxServiceAmount := Round((ServiceCommitment.Price * ServiceObject.Quantity), Currency."Amount Rounding Precision");
        asserterror ServiceCommitment.Validate("Discount Amount", MaxServiceAmount + LibraryRandom.RandDec(100, 2));
    end;

    [Test]
    procedure CheckServiceCommitmentServiceDates()
    var
        Item: Record Item;
        ServiceObject: Record "Subscription Header";
    begin
        Initialize();

        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, false, false);

        ValidateServiceDateCombination(WorkDate(), WorkDate(), WorkDate(), ServiceObject."No.");
        ValidateServiceDateCombination(WorkDate(), CalcDate('<+5D>', WorkDate()), CalcDate('<+3D>', WorkDate()), ServiceObject."No.");
        ValidateServiceDateCombination(WorkDate(), CalcDate('<+5D>', WorkDate()), CalcDate('<+6D>', WorkDate()), ServiceObject."No."); // allow setting the Subscription Line End Date one day before Next Billing Date
        asserterror ValidateServiceDateCombination(WorkDate(), CalcDate('<+5D>', WorkDate()), CalcDate('<-3D>', WorkDate()), ServiceObject."No.");
        asserterror ValidateServiceDateCombination(WorkDate(), CalcDate('<+4D>', WorkDate()), CalcDate('<+6D>', WorkDate()), ServiceObject."No."); // do not allow setting the Subscription Line End Date two or more days before Next Billing Date - because Subscription Line was invoiced up to Next Billing Date
    end;

    [Test]
    procedure CheckSubscriptionLineInitialEndDateCalculation()
    var
        Item: Record Item;
        SubscriptionLine: Record "Subscription Line";
        SubscriptionHeader: Record "Subscription Header";
        DateFormulaVariable: DateFormula;
        ExpectedServiceEndDate: Date;
    begin
        // [SCENARIO] CalculateInitialServiceEndDate sets Subscription Line End Date based on Initial Term
        // [SCENARIO] When Initial Term is empty, the End Date is not calculated
        Initialize();

        SetupServiceObjectWithServiceCommitment(Item, SubscriptionHeader, false, false);
        FindServiceCommitment(SubscriptionLine, SubscriptionHeader."No.");

        // [GIVEN] A Subscription Line with Start Date set to WorkDate and Initial Term of 1 month
        SubscriptionLine.Validate("Subscription Line Start Date", WorkDate());
        Evaluate(DateFormulaVariable, '<1M>');
        SubscriptionLine.Validate("Initial Term", DateFormulaVariable);
        ExpectedServiceEndDate := CalcDate(SubscriptionLine."Initial Term", SubscriptionLine."Subscription Line Start Date");
        ExpectedServiceEndDate := CalcDate('<-1D>', ExpectedServiceEndDate);

        // [WHEN] CalculateInitialServiceEndDate is called
        SubscriptionLine.CalculateServiceEndDate();

        // [THEN] Subscription Line End Date is set to Start Date + Initial Term - 1 day
        SubscriptionLine.TestField("Subscription Line End Date", ExpectedServiceEndDate);

        // [GIVEN] The Subscription Line End Date and Initial Term are cleared
        Clear(SubscriptionLine."Subscription Line End Date");
        Clear(SubscriptionLine."Initial Term");

        // [WHEN] CalculateInitialServiceEndDate is called with empty Initial Term
        SubscriptionLine.CalculateServiceEndDate();

        // [THEN] Subscription Line End Date remains empty (0D)
        SubscriptionLine.TestField("Subscription Line End Date", 0D);
    end;

    [Test]
    procedure CheckSubscriptionLineEndDateNotSetWhenSubsequentTermIsUsed()
    var
        Item: Record Item;
        SubscriptionLine: Record "Subscription Line";
        SubscriptionHeader: Record "Subscription Header";
        DateFormulaVariable: DateFormula;
    begin
        // [SCENARIO] CalculateServiceEndDate does not set End Date when Subsequent Term (Extension Term) is defined
        Initialize();

        SetupServiceObjectWithServiceCommitment(Item, SubscriptionHeader, false, false);
        FindServiceCommitment(SubscriptionLine, SubscriptionHeader."No.");

        // [GIVEN] A Subscription Line with Start Date, Initial Term of 1 month, and Subsequent Term of 1 month
        SubscriptionLine.Validate("Subscription Line Start Date", WorkDate());
        Evaluate(DateFormulaVariable, '<1M>');
        SubscriptionLine.Validate("Initial Term", DateFormulaVariable);
        SubscriptionLine.Validate("Extension Term", DateFormulaVariable);

        // [WHEN] CalculateServiceEndDate is called
        SubscriptionLine.CalculateServiceEndDate();

        // [THEN] Subscription Line End Date remains empty because Subsequent Term is defined
        SubscriptionLine.TestField("Subscription Line End Date", 0D);
    end;


    [Test]
    procedure CheckServiceCommitmentServiceInitialTerminationDatesCalculation()
    var
        ItemServCommitmentPackage: Record "Item Subscription Package";
        ServiceCommPackageLine: Record "Subscription Package Line";
        ServiceCommitment: Record "Subscription Line";
        ServiceCommitmentPackage: Record "Subscription Package";
        ServiceObject: Record "Subscription Header";
        ServiceCommitmentTemplateCode: Code[20];
        ServiceAndCalculationStartDate: Date;
    begin
        Initialize();

        ServiceAndCalculationStartDate := WorkDate();
        SetupServiceObjectTemplatePackageAndAssignItemToPackage(ServiceCommitmentTemplateCode, ServiceObject, ServiceCommitmentPackage, ServiceCommPackageLine);
        ModifyCurrentServiceCommPackageLine('<12M>', '<1M>', '<1M>', ServiceCommPackageLine);

        AddNewServiceCommPackageLine('<12M>', '<1M>', '', ServiceCommitmentTemplateCode, ServiceCommitmentPackage.Code, ServiceCommPackageLine);
        AddNewServiceCommPackageLine('<12M>', '', '', ServiceCommitmentTemplateCode, ServiceCommitmentPackage.Code, ServiceCommPackageLine);
        AddNewServiceCommPackageLine('', '<1M>', '<1M>', ServiceCommitmentTemplateCode, ServiceCommitmentPackage.Code, ServiceCommPackageLine);
        AddNewServiceCommPackageLine('', '<1M>', '', ServiceCommitmentTemplateCode, ServiceCommitmentPackage.Code, ServiceCommPackageLine);
        AddNewServiceCommPackageLine('', '', '', ServiceCommitmentTemplateCode, ServiceCommitmentPackage.Code, ServiceCommPackageLine);

        ServiceCommitmentPackage.SetFilter(Code, ItemServCommitmentPackage.GetPackageFilterForItem(ServiceObject."Source No."));
        ServiceObject.InsertServiceCommitmentsFromServCommPackage(ServiceAndCalculationStartDate, ServiceCommitmentPackage);

        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");

        ServiceCommitment.FindFirst();
        TestServiceCommitmentTerminationDates(ServiceAndCalculationStartDate, ServiceCommitment);
        ServiceCommitment.Next();
        TestServiceCommitmentTerminationDates(ServiceAndCalculationStartDate, ServiceCommitment);
        ServiceCommitment.Next();
        TestServiceCommitmentTerminationDates(ServiceAndCalculationStartDate, ServiceCommitment);
        ServiceCommitment.Next();
        TestServiceCommitmentTerminationDates(ServiceAndCalculationStartDate, ServiceCommitment);
        ServiceCommitment.Next();
        TestServiceCommitmentTerminationDates(ServiceAndCalculationStartDate, ServiceCommitment);
        ServiceCommitment.Next();
        TestServiceCommitmentTerminationDates(ServiceAndCalculationStartDate, ServiceCommitment);
        ServiceCommitment.Next();
        TestServiceCommitmentTerminationDates(ServiceAndCalculationStartDate, ServiceCommitment);
    end;

    [Test]
    procedure CheckSubscriptionLineUpdateTerminationDatesCalculation()
    var
        SubscriptionLine: Record "Subscription Line";
        OldSubscriptionLine: Record "Subscription Line";
        SubscriptionHeader: Record "Subscription Header";
        ServiceAndCalculationStartDate: Date;
    begin
        // [SCENARIO] UpdateTermUntilUsingExtensionTerm and UpdateCancellationPossibleUntil correctly calculate termination dates
        // [SCENARIO] The loop continues updating Term Until and Cancellation Possible Until until current date is reached
        Initialize();

        // [GIVEN] A Subscription Line created 5 years ago with Initial Term of 12M, Extension Term of 12M, and Notice Period of 1M
        ServiceAndCalculationStartDate := CalcDate('<-5Y>', WorkDate());
        ContractTestLibrary.CreateServiceObjectForItemWithTerms(SubscriptionHeader, ServiceAndCalculationStartDate, '<12M>', '<12M>', '<1M>');
        FindServiceCommitment(SubscriptionLine, SubscriptionHeader."No.");

        // [WHEN] Repeatedly applying UpdateTermUntilUsingExtensionTerm and UpdateCancellationPossibleUntil
        // [WHEN] Until the Cancellation Possible Until date reaches or exceeds WorkDate
        repeat
            OldSubscriptionLine := SubscriptionLine;
            SubscriptionLine.CalculateTermUntilUsingExtensionTerm();
            SubscriptionLine.CalculateCancellationPossibleUntil();
            SubscriptionLine.Modify(false);

            // [THEN] Termination dates are calculated correctly based on Extension Term and Notice Period
            TestSubscriptionLineUpdatedTerminationDates(OldSubscriptionLine, SubscriptionLine);
        until WorkDate() <= SubscriptionLine."Cancellation Possible Until";
    end;

    [Test]
    procedure CheckSubscriptionLineRecalculatesTerminationDatesOnStartDateChange()
    var
        SubscriptionLine: Record "Subscription Line";
        SubscriptionHeader: Record "Subscription Header";
        InitialStartDate: Date;
        NewStartDate: Date;
    begin
        // [SCENARIO] When Subscription Line Start Date is changed, End Date and termination dates are automatically recalculated
        Initialize();

        // [GIVEN] A Subscription Line with Initial Term of 12M, Extension Term of 6M, and Notice Period of 1M
        InitialStartDate := WorkDate();
        ContractTestLibrary.CreateServiceObjectForItemWithTerms(SubscriptionHeader, InitialStartDate, '<12M>', '<6M>', '<1M>');
        FindServiceCommitment(SubscriptionLine, SubscriptionHeader."No.");

        // [THEN] Initial dates are calculated correctly
        VerifySubscriptionLineDates(SubscriptionLine, InitialStartDate, '<12M>', '<1M>');

        // [WHEN] The Subscription Line Start Date is changed to a new date
        NewStartDate := CalcDate('<+1M>', InitialStartDate);
        SubscriptionLine.Validate("Subscription Line Start Date", NewStartDate);

        // [THEN] All termination dates are recalculated based on new Start Date
        VerifySubscriptionLineDates(SubscriptionLine, NewStartDate, '<12M>', '<1M>');
    end;

    [Test]
    procedure CheckServiceObjectQtyRecalculation()
    var
        Currency: Record Currency;
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
        ExpectedCalculationBaseAmount: Decimal;
        ExpectedServiceAmount: Decimal;
        Price: Decimal;
        Quantity2: Decimal;
        Quantity3: Decimal;
    begin
        Initialize();

        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, false, false);
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");

        Currency.InitRoundingPrecision();
        Price := Round(Item."Unit Price" * ServiceCommitment."Calculation Base %" / 100, Currency."Unit-Amount Rounding Precision");
        ExpectedServiceAmount := Round(ServiceObject.Quantity * Price, Currency."Amount Rounding Precision");
        ServiceCommitment.TestField("Calculation Base Amount");
        ExpectedCalculationBaseAmount := ServiceCommitment."Calculation Base Amount";
        ServiceCommitment.TestField(Amount, ExpectedServiceAmount);

        Quantity2 := LibraryRandom.RandDec(10, 2);
        while Quantity2 = ServiceObject.Quantity do
            Quantity2 := LibraryRandom.RandDec(10, 2);
        Price := Round(Item."Unit Price" * ServiceCommitment."Calculation Base %" / 100, Currency."Unit-Amount Rounding Precision");
        ExpectedServiceAmount := Round(Quantity2 * Price, Currency."Amount Rounding Precision");
        ServiceObject.Validate(Quantity, Quantity2);

        ServiceCommitment.FindFirst();
        ServiceCommitment.TestField(Amount, ExpectedServiceAmount);
        ServiceCommitment.TestField("Calculation Base Amount", ExpectedCalculationBaseAmount);

        Commit(); // retain data after asserterror
        Quantity3 := LibraryRandom.RandDec(10, 2);
        while Quantity3 = Quantity2 do
            Quantity3 := LibraryRandom.RandDec(10, 2);
        ServiceObject.SetHideValidationDialog(false);
        asserterror ServiceObject.Validate(Quantity, Quantity3);
        ServiceObject.TestField(Quantity, Quantity2);
        ServiceCommitment.FindFirst();
        ServiceCommitment.TestField(Amount, ExpectedServiceAmount);
        ServiceCommitment.TestField("Calculation Base Amount", ExpectedCalculationBaseAmount);

        asserterror ServiceObject.Validate(Quantity, 0);
    end;

    [Test]
    [HandlerFunctions('AssignServiceCommitmentsModalPageHandler')]
    procedure CheckServiceObjectsServiceCommitmentAssignment()
    var
        Item: Record Item;
        ServiceCommPackageLine: Record "Subscription Package Line";
        ServiceCommitment: Record "Subscription Line";
        ServiceCommitmentPackage: Record "Subscription Package";
        ServiceCommitmentTemplate: Record "Sub. Package Line Template";
        ServiceObject: Record "Subscription Header";
        ServiceObjectPage: TestPage "Service Object";
    begin
        Initialize();

        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, Item, false);
        ContractTestLibrary.CreateServiceCommitmentTemplate(ServiceCommitmentTemplate);

        ServiceCommitmentTemplate.Description += ' Temp';
        ServiceCommitmentTemplate."Calculation Base Type" := Enum::"Calculation Base Type"::"Document Price";
        ServiceCommitmentTemplate."Calculation Base %" := 10;
        Evaluate(ServiceCommitmentTemplate."Billing Base Period", '<12M>');
        ServiceCommitmentTemplate."Invoicing via" := Enum::"Invoicing Via"::Contract;
        ServiceCommitmentTemplate.Modify(false);

        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage, ServiceCommPackageLine);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, ServiceCommitmentPackage.Code);

        Evaluate(ServiceCommPackageLine."Extension Term", '<1M>');
        Evaluate(ServiceCommPackageLine."Notice Period", '<1M>');
        Evaluate(ServiceCommPackageLine."Initial Term", '<1M>');
        ServiceCommPackageLine.Partner := Enum::"Service Partner"::Vendor;
        Evaluate(ServiceCommPackageLine."Billing Rhythm", '<12M>');
        ServiceCommPackageLine.Modify(false);

        ServiceObjectPage.OpenEdit();
        ServiceObjectPage.GoToRecord(ServiceObject);
        ServiceObjectPage.AssignServices.Invoke();

        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");

        ServiceCommitment.TestField("Subscription Package Code", ServiceCommPackageLine."Subscription Package Code");
        ServiceCommitment.TestField(Template, ServiceCommPackageLine.Template);
        ServiceCommitment.TestField(Description, ServiceCommPackageLine.Description);
        ServiceCommitment.TestField("Subscription Line Start Date", WorkDate());
        ServiceCommitment.TestField("Extension Term", ServiceCommPackageLine."Extension Term");
        ServiceCommitment.TestField("Notice Period", ServiceCommPackageLine."Notice Period");
        ServiceCommitment.TestField("Initial Term", ServiceCommPackageLine."Initial Term");
        ServiceCommitment.TestField(Partner, ServiceCommPackageLine.Partner);
        ServiceCommitment.TestField("Calculation Base %", ServiceCommPackageLine."Calculation Base %");
        ServiceCommitment.TestField("Billing Base Period", ServiceCommPackageLine."Billing Base Period");
        ServiceCommitment.TestField("Invoicing via", ServiceCommPackageLine."Invoicing via");
        ServiceCommitment.TestField("Invoicing Item No.", ServiceCommPackageLine."Invoicing Item No.");
        ServiceCommitment.TestField("Billing Rhythm", ServiceCommPackageLine."Billing Rhythm");
        ServiceCommitment.TestField("Price (LCY)", ServiceCommitment.Price);
        ServiceCommitment.TestField("Amount (LCY)", ServiceCommitment.Amount);
        ServiceCommitment.TestField("Discount Amount (LCY)", ServiceCommitment."Discount Amount");
        ServiceCommitment.TestField("Currency Code", '');
        ServiceCommitment.TestField("Currency Factor", 0);
        ServiceCommitment.TestField("Currency Factor Date", 0D);
        ServiceCommitment.TestField(Discount, false);
        ServiceCommitment.TestField("Price Binding Period", ServiceCommPackageLine."Price Binding Period");
        ServiceCommitment.TestField("Next Price Update", CalcDate(ServiceCommPackageLine."Price Binding Period", ServiceCommitment."Subscription Line Start Date"));
        ServiceCommitment.TestField("Create Contract Deferrals", ServiceCommPackageLine."Create Contract Deferrals");
    end;

    [Test]

    procedure CheckServiceObjectsServiceCommitmentStandardPackagesAssignment()
    var
        Item: Record Item;
        ItemServCommitmentPackage: Record "Item Subscription Package";
        ServiceCommPackageLine: Record "Subscription Package Line";
        ServiceCommitment: Record "Subscription Line";
        ServiceCommitmentPackage: Record "Subscription Package";
        ServiceCommitmentTemplate: Record "Sub. Package Line Template";
        ServiceObject: Record "Subscription Header";
    begin
        Initialize();

        ContractTestLibrary.CreateServiceCommitmentTemplate(ServiceCommitmentTemplate);
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage, ServiceCommPackageLine);
        ContractTestLibrary.CreateItemForServiceObject(Item, false);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, ServiceCommitmentPackage.Code);

        ItemServCommitmentPackage.Get(Item."No.", ServiceCommitmentPackage.Code);
        ItemServCommitmentPackage.Standard := true;
        ItemServCommitmentPackage.Modify(false);
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, Item."No.");

        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitment.SetRange(Template, ServiceCommitmentTemplate.Code);
        Assert.RecordIsNotEmpty(ServiceCommitment);
    end;

    [Test]
    procedure CheckUpdatingProvisionEndDateOnAfterFinishContractLines()
    var
        ItemServCommitmentPackage: Record "Item Subscription Package";
        ServiceCommPackageLine: Record "Subscription Package Line";
        ServiceCommitment: Record "Subscription Line";
        ServiceCommitmentPackage: Record "Subscription Package";
        ServiceObject: Record "Subscription Header";
        ServiceCommitmentTemplateCode: Code[20];
        i: Integer;
    begin
        Initialize();

        i := -1;
        SetupServiceObjectTemplatePackageAndAssignItemToPackage(ServiceCommitmentTemplateCode, ServiceObject, ServiceCommitmentPackage, ServiceCommPackageLine);
        ModifyCurrentServiceCommPackageLine('<12M>', '<12M>', '<1M>', ServiceCommPackageLine);

        ServiceCommitmentPackage.SetFilter(Code, ItemServCommitmentPackage.GetPackageFilterForItem(ServiceObject."Source No."));
        ServiceObject.InsertServiceCommitmentsFromServCommPackage(WorkDate(), ServiceCommitmentPackage);
        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        if ServiceCommitment.FindSet() then
            repeat
                ServiceCommitment."Subscription Line Start Date" := CalcDate('<-2D>', Today());
                ServiceCommitment."Subscription Line End Date" := Today() + i;
                ServiceCommitment."Next Billing Date" := CalcDate('<+1D>', ServiceCommitment."Subscription Line End Date");
                ServiceCommitment.Modify(false);
                i -= 1;
            until ServiceCommitment.Next() = 0;
        ServiceObject.UpdateServicesDates();
        Assert.AreEqual(CalcDate('<-1D>', Today()), ServiceObject."Provision End Date", 'Provision End Date was not updated properly.');
    end;

    [Test]
    procedure CheckUpdatingTerminationDatesOnManualValidation()
    var
        ItemServCommitmentPackage: Record "Item Subscription Package";
        ServiceCommPackageLine: Record "Subscription Package Line";
        ServiceCommitment: Record "Subscription Line";
        ServiceCommitmentPackage: Record "Subscription Package";
        ServiceObject: Record "Subscription Header";
        DateTimeManagement: Codeunit "Date Time Management";
        NegativeDateFormula: DateFormula;
        ServiceCommitmentTemplateCode: Code[20];
        ServiceAndCalculationStartDate: Date;
        DateFormulaLbl: Label '-%1', Locked = true;
    begin
        Initialize();

        ServiceAndCalculationStartDate := WorkDate();
        SetupServiceObjectTemplatePackageAndAssignItemToPackage(ServiceCommitmentTemplateCode, ServiceObject, ServiceCommitmentPackage, ServiceCommPackageLine);
        ModifyCurrentServiceCommPackageLine('<12M>', '<12M>', '<1M>', ServiceCommPackageLine);

        ServiceCommitmentPackage.SetFilter(Code, ItemServCommitmentPackage.GetPackageFilterForItem(ServiceObject."Source No."));
        ServiceObject.InsertServiceCommitmentsFromServCommPackage(ServiceAndCalculationStartDate, ServiceCommitmentPackage);

        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitment.FindFirst();
        Assert.AreNotEqual(0D, ServiceCommitment."Term Until", '"Term Until" is not set.');
        Assert.AreNotEqual(0D, ServiceCommitment."Cancellation Possible Until", '"Cancellation Possible Until" is not set.');
        Assert.AreNotEqual('', ServiceCommitment."Notice Period", '"Notice Period" is not set.');

        ServiceCommitment.Validate("Cancellation Possible Until", CalcDate('<+5D>', ServiceCommitment."Cancellation Possible Until"));
        Assert.AreEqual(CalcDate(ServiceCommitment."Notice Period", ServiceCommitment."Cancellation Possible Until"), ServiceCommitment."Term Until", '"Term Until" Date is not calculated correctly.');

        if DateTimeManagement.IsLastDayOfMonth(CalcDate('<-7D>', ServiceCommitment."Term Until")) then
            ServiceCommitment.Validate("Term Until", CalcDate('<-8D>', ServiceCommitment."Term Until"))
        else
            ServiceCommitment.Validate("Term Until", CalcDate('<-7D>', ServiceCommitment."Term Until"));
        Evaluate(NegativeDateFormula, StrSubstNo(DateFormulaLbl, ServiceCommitment."Notice Period"));
        Assert.AreEqual(CalcDate(NegativeDateFormula, ServiceCommitment."Term Until"), ServiceCommitment."Cancellation Possible Until", '"Cancellation Possible Until" Date is not calculated correctly.');
    end;

    [Test]
    procedure ExpectDocumentAttachmentsAreDeleted()
    var
        DocumentAttachment: Record "Document Attachment";
        ServiceObject: Record "Subscription Header";
        i: Integer;
        RandomNoOfAttachments: Integer;
    begin
        Initialize();

        // Subscription has Document Attachments created
        // [WHEN] Subscription is deleted
        // expect that Document Attachments are deleted
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, '');
        ServiceObject.TestField("No.");
        RandomNoOfAttachments := LibraryRandom.RandInt(10);
        for i := 1 to RandomNoOfAttachments do
            ContractTestLibrary.InsertDocumentAttachment(Database::"Subscription Header", ServiceObject."No.");

        DocumentAttachment.SetRange("Table ID", Database::"Subscription Header");
        DocumentAttachment.SetRange("No.", ServiceObject."No.");
        Assert.AreEqual(RandomNoOfAttachments, DocumentAttachment.Count(), 'Actual number of Document Attachment(s) is incorrect.');

        ServiceObject.Delete(true);
        Assert.AreEqual(0, DocumentAttachment.Count(), 'Document Attachment(s) should be deleted.');
    end;

    [Test]
    procedure ExpectErrorForNegativeServiceCommitmentDateFormulaFields()
    var
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
        NegativeDateFormula: DateFormula;
    begin
        Initialize();

        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, false, false);
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");
        Commit(); // retain data after asserterror

        Evaluate(NegativeDateFormula, '<-1M>');
        asserterror ServiceCommitment.Validate("Billing Base Period", NegativeDateFormula);
        asserterror ServiceCommitment.Validate("Notice Period", NegativeDateFormula);
        asserterror ServiceCommitment.Validate("Initial Term", NegativeDateFormula);
        asserterror ServiceCommitment.Validate("Extension Term", NegativeDateFormula);
        asserterror ServiceCommitment.Validate("Billing Rhythm", NegativeDateFormula);
    end;

    [Test]
    procedure ExpectErrorOnChangeEndUserIfCustomerPostingGroupEmpty()
    var
        EndUserCustomer: Record Customer;
        Item: Record Item;
        ServiceObject: Record "Subscription Header";
    begin
        Initialize();

        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, false, false);
        ContractTestLibrary.CreateCustomer(EndUserCustomer);
        EndUserCustomer.Validate("Customer Posting Group", '');
        EndUserCustomer.Modify(false);

        asserterror ServiceObject.Validate("End-User Customer No.", EndUserCustomer."No.");
    end;

    [Test]
    procedure ExpectErrorOnChangeEndUserIfServiceObjectIsLinkedToContract()
    var
        Customer: Record Customer;
        Customer2: Record Customer;
        Item: Record Item;
        ServiceObject: Record "Subscription Header";
    begin
        Initialize();

        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, false, false);
        ServiceObject.SetHideValidationDialog(false);
        ContractTestLibrary.CreateCustomer(Customer);
        ServiceObject."End-User Customer No." := Customer."No.";
        ServiceObject.Modify(false);
        ContractTestLibrary.CreateCustomer(Customer2);
        asserterror ServiceObject.Validate("End-User Customer No.", Customer2."No.");
    end;

    [Test]
    [HandlerFunctions('ServiceObjectAttributeValueEditorModalPageHandlerExpectErrorOnPrimary')]
    procedure ExpectErrorOnDuplicatePrimaryServiceObjectAttribute()
    var
        Item: Record Item;
        ItemAttribute: array[2] of Record "Item Attribute";
        ItemAttributeValue: array[2] of Record "Item Attribute Value";
        ServiceObject: Record "Subscription Header";
        ServiceObjectTestPage: TestPage "Service Object";
    begin
        Initialize();

        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item");
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, Item, false);
        ContractTestLibrary.CreateItemAttributeMappedToServiceObject(ServiceObject."No.", ItemAttribute[1], ItemAttributeValue[1], false);
        ContractTestLibrary.CreateItemAttributeMappedToServiceObject(ServiceObject."No.", ItemAttribute[2], ItemAttributeValue[2], true);

        ServiceObjectTestPage.OpenEdit();
        ServiceObjectTestPage.GoToRecord(ServiceObject);
        ServiceObjectTestPage.Attributes.Invoke(); // ServiceObjectAttributeValueEditorModalPageHandlerExpectErrorOnPrimary
    end;

    [Test]
    procedure ExpectErrorWhenDeletingSubscriptionHeaderWithAssignedSubscriptionLines()
    var
        Item: Record Item;
        SubscriptionLine: Record "Subscription Line";
        SubscriptionHeader: Record "Subscription Header";
        CannotDeleteBecauseServiceCommitmentExistsErr: Label 'Cannot delete %1 while %2 connected to a contract exists.', Comment = '%1 = No., %2 = TableCaption', Locked = true;
    begin
        // [SCENARIO] When trying to delete a subscription header with subscription lines assigned to a contract, an error should be thrown
        Initialize();

        // [GIVEN] A subscription header with subscription lines
        SetupServiceObjectWithServiceCommitment(Item, SubscriptionHeader, false, false);

        // [GIVEN] Subscription lines are assigned to a contract
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        SubscriptionLine.ModifyAll("Subscription Contract No.", LibraryRandom.RandText(20));

        // [WHEN] Attempting to delete the subscription header
        asserterror SubscriptionHeader.Delete(true);

        // [THEN] An error is thrown preventing the deletion
        Assert.ExpectedError(StrSubstNo(CannotDeleteBecauseServiceCommitmentExistsErr, SubscriptionHeader."No.", SubscriptionLine.TableCaption));
    end;

    [Test]
    procedure SubscriptionLineForDiscountGetsNoLineDiscountFromPriceList()
    var
        Customer: Record Customer;
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
        SubscriptionPackage: Record "Subscription Package";
        LineDiscountPct: Decimal;
        UnitPrice: Decimal;
    begin
        // [SCENARIO] A customer discount subscription line with Calculation Base Type "Document Price And Discount" gets no line discount of the customer price list, the other customer subscription line gets it
        Initialize();

        // [GIVEN] Item with a subscription package with a customer line and a customer discount line, both with Calculation Base Type "Document Price And Discount"
        CreateItemWithSubscriptionPackage(Item, SubscriptionPackage);
        AddSubscriptionPackageLine(SubscriptionPackage.Code, CreateSubscriptionPackageLineTemplate(), Enum::"Service Partner"::Customer, Enum::"Calculation Base Type"::"Document Price And Discount", false);
        AddSubscriptionPackageLine(SubscriptionPackage.Code, CreateSubscriptionPackageLineTemplate(), Enum::"Service Partner"::Customer, Enum::"Calculation Base Type"::"Document Price And Discount", true);

        // [GIVEN] Customer with a price list line for the item with a unit price and a line discount
        ContractTestLibrary.CreateCustomerInLCY(Customer);
        UnitPrice := LibraryRandom.RandDecInRange(100, 200, 2);
        LineDiscountPct := LibraryRandom.RandDecInRange(1, 50, 2);
        CreatePriceListForCustomerWithLineDiscount(Customer."No.", Item."No.", UnitPrice, LineDiscountPct);

        // [WHEN] A subscription is created for the customer and the item
        CreateSubscriptionForCustomer(ServiceObject, Customer."No.", Item."No.");

        // [THEN] The discount subscription line has no discount, the other subscription line has the line discount from the price list
        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitment.SetRange(Discount, true);
        ServiceCommitment.FindFirst();
        ServiceCommitment.TestField("Discount %", 0);
        ServiceCommitment.SetRange(Discount, false);
        ServiceCommitment.FindFirst();
        VerifySubscriptionLinePriceAndDiscount(ServiceCommitment, ServiceObject.Quantity, UnitPrice, LineDiscountPct);
    end;

    [Test]
    procedure SubscriptionLineForVendorKeepsDiscountOnCustomerChange()
    var
        Customer: Record Customer;
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
        SubscriptionPackage: Record "Subscription Package";
        TemplateCode: Code[20];
        LineDiscountPct: Decimal;
        ManualDiscountPct: Decimal;
        UnitPrice: Decimal;
    begin
        // [SCENARIO] When the customer of a subscription changes, a vendor subscription line with Calculation Base Type "Document Price And Discount" keeps its discount
        Initialize();

        // [GIVEN] Item with a subscription package with a customer line and a vendor line, both with Calculation Base Type "Document Price And Discount"
        CreateItemWithSubscriptionPackage(Item, SubscriptionPackage);
        TemplateCode := CreateSubscriptionPackageLineTemplate();
        AddSubscriptionPackageLine(SubscriptionPackage.Code, TemplateCode, Enum::"Service Partner"::Customer, Enum::"Calculation Base Type"::"Document Price And Discount", false);
        AddSubscriptionPackageLine(SubscriptionPackage.Code, TemplateCode, Enum::"Service Partner"::Vendor, Enum::"Calculation Base Type"::"Document Price And Discount", false);

        // [GIVEN] Subscription without customer, its subscription lines have a manually entered discount
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, Item."No.");
        ServiceObject.SetHideValidationDialog(true);
        ManualDiscountPct := LibraryRandom.RandDecInRange(51, 60, 2);
        SetDiscountOnSubscriptionLines(ServiceObject."No.", ManualDiscountPct);

        // [GIVEN] Customer with a price list line for the item with a unit price and a line discount
        ContractTestLibrary.CreateCustomerInLCY(Customer);
        UnitPrice := LibraryRandom.RandDecInRange(100, 200, 2);
        LineDiscountPct := LibraryRandom.RandDecInRange(1, 50, 2);
        CreatePriceListForCustomerWithLineDiscount(Customer."No.", Item."No.", UnitPrice, LineDiscountPct);

        // [WHEN] The customer is entered on the subscription
        ServiceObject.Validate("End-User Customer No.", Customer."No.");
        ServiceObject.Modify(true);

        // [THEN] The vendor subscription line keeps its discount, the customer subscription line has the line discount from the price list
        FindSubscriptionLine(ServiceCommitment, ServiceObject."No.", Enum::"Service Partner"::Vendor, TemplateCode);
        ServiceCommitment.TestField("Discount %", ManualDiscountPct);
        FindSubscriptionLine(ServiceCommitment, ServiceObject."No.", Enum::"Service Partner"::Customer, TemplateCode);
        VerifySubscriptionLinePriceAndDiscount(ServiceCommitment, ServiceObject.Quantity, UnitPrice, LineDiscountPct);
    end;

    [Test]
    procedure SubscriptionLineGetsLineDiscountFromPriceListOnBillToCustomerChange()
    var
        BillToCustomer: Record Customer;
        Customer: Record Customer;
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
        LineDiscountPct: Decimal;
        UnitPrice: Decimal;
    begin
        // [SCENARIO] When the bill-to customer of a subscription changes, the line discount of the bill-to customer's price list replaces the discount of a customer subscription line with Calculation Base Type "Document Price And Discount"
        Initialize();

        // [GIVEN] Item with a customer subscription package line with Calculation Base Type "Document Price And Discount"
        SetupItemWithCustomerSubscriptionPackageLine(Item, Enum::"Calculation Base Type"::"Document Price And Discount");

        // [GIVEN] Subscription for a customer without a price list, its subscription line has a manually entered discount
        ContractTestLibrary.CreateCustomerInLCY(Customer);
        CreateSubscriptionForCustomer(ServiceObject, Customer."No.", Item."No.");
        SetDiscountOnSubscriptionLines(ServiceObject."No.", LibraryRandom.RandDecInRange(51, 60, 2));

        // [GIVEN] Another customer with a price list line for the item with a unit price and a line discount
        ContractTestLibrary.CreateCustomerInLCY(BillToCustomer);
        UnitPrice := LibraryRandom.RandDecInRange(100, 200, 2);
        LineDiscountPct := LibraryRandom.RandDecInRange(1, 50, 2);
        CreatePriceListForCustomerWithLineDiscount(BillToCustomer."No.", Item."No.", UnitPrice, LineDiscountPct);

        // [WHEN] The other customer is entered as bill-to customer on the subscription
        ServiceObject.Validate("Bill-to Customer No.", BillToCustomer."No.");
        ServiceObject.Modify(true);

        // [THEN] The subscription line has the price and the line discount from the price list of the bill-to customer
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");
        VerifySubscriptionLinePriceAndDiscount(ServiceCommitment, ServiceObject.Quantity, UnitPrice, LineDiscountPct);
    end;

    [Test]
    procedure SubscriptionLineGetsLineDiscountFromPriceListOnCustomerChange()
    var
        Customer: Record Customer;
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
        LineDiscountPct: Decimal;
        UnitPrice: Decimal;
    begin
        // [SCENARIO] When the customer of a subscription changes, the line discount of the customer price list replaces the discount of a customer subscription line with Calculation Base Type "Document Price And Discount"
        Initialize();

        // [GIVEN] Item with a customer subscription package line with Calculation Base Type "Document Price And Discount"
        SetupItemWithCustomerSubscriptionPackageLine(Item, Enum::"Calculation Base Type"::"Document Price And Discount");

        // [GIVEN] Subscription without customer, its subscription line has a manually entered discount
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, Item."No.");
        ServiceObject.SetHideValidationDialog(true);
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");
        ServiceCommitment.Validate("Discount %", LibraryRandom.RandDecInRange(51, 60, 2));
        ServiceCommitment.Modify(false);

        // [GIVEN] Customer with a price list line for the item with a unit price and a line discount
        ContractTestLibrary.CreateCustomerInLCY(Customer);
        UnitPrice := LibraryRandom.RandDecInRange(100, 200, 2);
        LineDiscountPct := LibraryRandom.RandDecInRange(1, 50, 2);
        CreatePriceListForCustomerWithLineDiscount(Customer."No.", Item."No.", UnitPrice, LineDiscountPct);

        // [WHEN] The customer is entered on the subscription
        ServiceObject.Validate("End-User Customer No.", Customer."No.");
        ServiceObject.Modify(true);

        // [THEN] The subscription line has the price and the line discount from the price list
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");
        VerifySubscriptionLinePriceAndDiscount(ServiceCommitment, ServiceObject.Quantity, UnitPrice, LineDiscountPct);
    end;

    [Test]
    procedure SubscriptionLineGetsLineDiscountFromPriceListOnVariantCodeChange()
    var
        Customer: Record Customer;
        Item: Record Item;
        ItemVariant: Record "Item Variant";
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
        LineDiscountPct: Decimal;
        UnitPrice: Decimal;
    begin
        // [SCENARIO] When the variant code of a subscription changes, the line discount of the customer price list for the variant replaces the discount of a customer subscription line with Calculation Base Type "Document Price And Discount"
        Initialize();

        // [GIVEN] Item with a variant and with a customer subscription package line with Calculation Base Type "Document Price And Discount"
        SetupItemWithCustomerSubscriptionPackageLine(Item, Enum::"Calculation Base Type"::"Document Price And Discount");
        LibraryInventory.CreateItemVariant(ItemVariant, Item."No.");

        // [GIVEN] Subscription for a customer, its subscription line has a manually entered discount
        ContractTestLibrary.CreateCustomerInLCY(Customer);
        CreateSubscriptionForCustomer(ServiceObject, Customer."No.", Item."No.");
        SetDiscountOnSubscriptionLines(ServiceObject."No.", LibraryRandom.RandDecInRange(51, 60, 2));

        // [GIVEN] Price list line of the customer for the item variant with a unit price and a line discount
        UnitPrice := LibraryRandom.RandDecInRange(100, 200, 2);
        LineDiscountPct := LibraryRandom.RandDecInRange(1, 50, 2);
        CreatePriceListForCustomerWithLineDiscount(Customer."No.", Item."No.", ItemVariant.Code, UnitPrice, LineDiscountPct);

        // [WHEN] The variant is entered on the subscription
        ServiceObject.Validate("Variant Code", ItemVariant.Code);
        ServiceObject.Modify(true);

        // [THEN] The subscription line has the price and the line discount from the price list line of the variant
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");
        VerifySubscriptionLinePriceAndDiscount(ServiceCommitment, ServiceObject.Quantity, UnitPrice, LineDiscountPct);
    end;

    [Test]
    procedure SubscriptionLineGetsLineDiscountFromPriceListOnlyForItsSubscriptionPackageLine()
    var
        Customer: Record Customer;
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
        SubscriptionPackage: Record "Subscription Package";
        DocumentPriceTemplateCode: Code[20];
        TemplateCode: Code[20];
        LineDiscountPct: Decimal;
        ManualDiscountPct: Decimal;
        UnitPrice: Decimal;
    begin
        // [SCENARIO] When the customer of a subscription changes, the Calculation Base Type is taken from the package line with the same partner and template as the subscription line
        Initialize();

        // [GIVEN] Item with a subscription package with a customer line with Calculation Base Type "Document Price And Discount"
        // [GIVEN] and with a customer line with another template and a vendor line with the same template, both with Calculation Base Type "Document Price"
        CreateItemWithSubscriptionPackage(Item, SubscriptionPackage);
        TemplateCode := CreateSubscriptionPackageLineTemplate();
        DocumentPriceTemplateCode := CreateSubscriptionPackageLineTemplate();
        AddSubscriptionPackageLine(SubscriptionPackage.Code, TemplateCode, Enum::"Service Partner"::Customer, Enum::"Calculation Base Type"::"Document Price And Discount", false);
        AddSubscriptionPackageLine(SubscriptionPackage.Code, DocumentPriceTemplateCode, Enum::"Service Partner"::Customer, Enum::"Calculation Base Type"::"Document Price", false);
        AddSubscriptionPackageLine(SubscriptionPackage.Code, TemplateCode, Enum::"Service Partner"::Vendor, Enum::"Calculation Base Type"::"Document Price", false);

        // [GIVEN] Subscription without customer, its subscription lines have a manually entered discount
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, Item."No.");
        ServiceObject.SetHideValidationDialog(true);
        ManualDiscountPct := LibraryRandom.RandDecInRange(51, 60, 2);
        SetDiscountOnSubscriptionLines(ServiceObject."No.", ManualDiscountPct);

        // [GIVEN] Customer with a price list line for the item with a unit price and a line discount
        ContractTestLibrary.CreateCustomerInLCY(Customer);
        UnitPrice := LibraryRandom.RandDecInRange(100, 200, 2);
        LineDiscountPct := LibraryRandom.RandDecInRange(1, 50, 2);
        CreatePriceListForCustomerWithLineDiscount(Customer."No.", Item."No.", UnitPrice, LineDiscountPct);

        // [WHEN] The customer is entered on the subscription
        ServiceObject.Validate("End-User Customer No.", Customer."No.");
        ServiceObject.Modify(true);

        // [THEN] Only the customer subscription line of the "Document Price And Discount" package line has the line discount from the price list
        FindSubscriptionLine(ServiceCommitment, ServiceObject."No.", Enum::"Service Partner"::Customer, TemplateCode);
        VerifySubscriptionLinePriceAndDiscount(ServiceCommitment, ServiceObject.Quantity, UnitPrice, LineDiscountPct);
        FindSubscriptionLine(ServiceCommitment, ServiceObject."No.", Enum::"Service Partner"::Customer, DocumentPriceTemplateCode);
        ServiceCommitment.TestField("Discount %", ManualDiscountPct);
        FindSubscriptionLine(ServiceCommitment, ServiceObject."No.", Enum::"Service Partner"::Vendor, TemplateCode);
        ServiceCommitment.TestField("Discount %", ManualDiscountPct);
    end;

    [Test]
    procedure SubscriptionLineGetsLineDiscountFromPriceListWhenCreatedForCustomer()
    var
        Customer: Record Customer;
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
        LineDiscountPct: Decimal;
        UnitPrice: Decimal;
    begin
        // [SCENARIO] A customer subscription line created for a subscription with a customer gets the line discount of the customer price list when the Calculation Base Type is "Document Price And Discount"
        Initialize();

        // [GIVEN] Item with a customer subscription package line with Calculation Base Type "Document Price And Discount"
        SetupItemWithCustomerSubscriptionPackageLine(Item, Enum::"Calculation Base Type"::"Document Price And Discount");

        // [GIVEN] Customer with a price list line for the item with a unit price and a line discount
        ContractTestLibrary.CreateCustomerInLCY(Customer);
        UnitPrice := LibraryRandom.RandDecInRange(100, 200, 2);
        LineDiscountPct := LibraryRandom.RandDecInRange(1, 50, 2);
        CreatePriceListForCustomerWithLineDiscount(Customer."No.", Item."No.", UnitPrice, LineDiscountPct);

        // [WHEN] A subscription is created for the customer and the item
        CreateSubscriptionForCustomer(ServiceObject, Customer."No.", Item."No.");

        // [THEN] The subscription line has the price and the line discount from the price list
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");
        VerifySubscriptionLinePriceAndDiscount(ServiceCommitment, ServiceObject.Quantity, UnitPrice, LineDiscountPct);
    end;

    [Test]
    procedure SubscriptionLineGetsNoLineDiscountFromPriceListForDocumentPrice()
    var
        Customer: Record Customer;
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
        UnitPrice: Decimal;
    begin
        // [SCENARIO] A customer subscription line with Calculation Base Type "Document Price" gets the price but not the line discount of the customer price list
        Initialize();

        // [GIVEN] Item with a customer subscription package line with Calculation Base Type "Document Price"
        SetupItemWithCustomerSubscriptionPackageLine(Item, Enum::"Calculation Base Type"::"Document Price");

        // [GIVEN] Customer with a price list line for the item with a unit price and a line discount
        ContractTestLibrary.CreateCustomerInLCY(Customer);
        UnitPrice := LibraryRandom.RandDecInRange(100, 200, 2);
        CreatePriceListForCustomerWithLineDiscount(Customer."No.", Item."No.", UnitPrice, LibraryRandom.RandDecInRange(1, 50, 2));

        // [WHEN] A subscription is created for the customer and the item
        CreateSubscriptionForCustomer(ServiceObject, Customer."No.", Item."No.");

        // [THEN] The subscription line has the price from the price list and no discount
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");
        VerifySubscriptionLinePriceAndDiscount(ServiceCommitment, ServiceObject.Quantity, UnitPrice, 0);
    end;

    [Test]
    procedure SubscriptionLineKeepsDiscountOnCustomerChangeIfSubscriptionPackageLineIsAmbiguous()
    var
        Customer: Record Customer;
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
        SubscriptionPackage: Record "Subscription Package";
        TemplateCode: Code[20];
        ManualDiscountPct: Decimal;
    begin
        // [SCENARIO] When the customer of a subscription changes, customer subscription lines keep their discount if their package lines share partner and template but differ in the Calculation Base Type
        Initialize();

        // [GIVEN] Item with a subscription package with two customer lines with the same template, one with Calculation Base Type "Document Price And Discount", one with "Document Price"
        CreateItemWithSubscriptionPackage(Item, SubscriptionPackage);
        TemplateCode := CreateSubscriptionPackageLineTemplate();
        AddSubscriptionPackageLine(SubscriptionPackage.Code, TemplateCode, Enum::"Service Partner"::Customer, Enum::"Calculation Base Type"::"Document Price And Discount", false);
        AddSubscriptionPackageLine(SubscriptionPackage.Code, TemplateCode, Enum::"Service Partner"::Customer, Enum::"Calculation Base Type"::"Document Price", false);

        // [GIVEN] Subscription without customer, its subscription lines have a manually entered discount
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, Item."No.");
        ServiceObject.SetHideValidationDialog(true);
        ManualDiscountPct := LibraryRandom.RandDecInRange(51, 60, 2);
        SetDiscountOnSubscriptionLines(ServiceObject."No.", ManualDiscountPct);

        // [GIVEN] Customer with a price list line for the item with a unit price and a line discount
        ContractTestLibrary.CreateCustomerInLCY(Customer);
        CreatePriceListForCustomerWithLineDiscount(Customer."No.", Item."No.", LibraryRandom.RandDecInRange(100, 200, 2), LibraryRandom.RandDecInRange(1, 50, 2));

        // [WHEN] The customer is entered on the subscription
        ServiceObject.Validate("End-User Customer No.", Customer."No.");
        ServiceObject.Modify(true);

        // [THEN] Both subscription lines keep their discount
        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        Assert.RecordCount(ServiceCommitment, 2);
        ServiceCommitment.FindSet();
        repeat
            ServiceCommitment.TestField("Discount %", ManualDiscountPct);
        until ServiceCommitment.Next() = 0;
    end;

    [Test]
    procedure SubscriptionLineKeepsDiscountOnQuantityChange()
    var
        Customer: Record Customer;
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
        ManualDiscountPct: Decimal;
        UnitPrice: Decimal;
    begin
        // [SCENARIO] When the quantity of a subscription changes, a customer subscription line with Calculation Base Type "Document Price And Discount" keeps its manually entered discount
        Initialize();

        // [GIVEN] Item with a customer subscription package line with Calculation Base Type "Document Price And Discount"
        SetupItemWithCustomerSubscriptionPackageLine(Item, Enum::"Calculation Base Type"::"Document Price And Discount");

        // [GIVEN] Customer with a price list line for the item with a unit price and a line discount
        ContractTestLibrary.CreateCustomerInLCY(Customer);
        UnitPrice := LibraryRandom.RandDecInRange(100, 200, 2);
        CreatePriceListForCustomerWithLineDiscount(Customer."No.", Item."No.", UnitPrice, LibraryRandom.RandDecInRange(1, 50, 2));

        // [GIVEN] Subscription for the customer, its subscription line has a manually entered discount
        CreateSubscriptionForCustomer(ServiceObject, Customer."No.", Item."No.");
        ManualDiscountPct := LibraryRandom.RandDecInRange(51, 60, 2);
        SetDiscountOnSubscriptionLines(ServiceObject."No.", ManualDiscountPct);

        // [WHEN] The quantity of the subscription is changed
        ServiceObject.Validate(Quantity, ServiceObject.Quantity + LibraryRandom.RandIntInRange(1, 10));
        ServiceObject.Modify(true);

        // [THEN] The subscription line keeps the price and the manually entered discount
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");
        VerifySubscriptionLinePriceAndDiscount(ServiceCommitment, ServiceObject.Quantity, UnitPrice, ManualDiscountPct);
    end;

    [Test]
    procedure TestNegativeSubscriptionQuantityBlocked()
    var
        Item: Record Item;
        ServiceObject: Record "Subscription Header";
    begin
        // [SCENARIO] Setting subscription quantity to a negative value is blocked
        Initialize();

        // [GIVEN] Create service object with subscription lines
        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, false, true);

        // [WHEN] Try to set the quantity to -1
        asserterror ServiceObject.Validate(Quantity, -1);

        // [THEN] Error is raised
        Assert.ExpectedError('The quantity cannot be negative.');
    end;

    [Test]
    procedure TestModifyCustomerAddress()
    var
        Customer: Record Customer;
        ServiceObject: Record "Subscription Header";
    begin
        Initialize();

        // Create Subscription with End-User
        ContractTestLibrary.CreateCustomer(Customer);
        ContractTestLibrary.InitContractsApp();
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, '');
        ServiceObject.SetHideValidationDialog(true);
        ServiceObject.Validate("End-User Customer No.");

        // Change in address fields should be possible without error
        ServiceObject.Validate("End-User Address", LibraryRandom.RandText(MaxStrLen(ServiceObject."End-User Address")));
        ServiceObject.Validate("End-User Address 2", LibraryRandom.RandText(MaxStrLen(ServiceObject."End-User Address 2")));
        ServiceObject.Modify(false);
    end;

    [Test]
    procedure TestPauseAndResumeSubscriptionPreservesPrice()
    var
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
        OriginalPrice: Decimal;
    begin
        // [SCENARIO] Subscription can be paused (qty 0) and resumed with original prices preserved
        Initialize();

        // [GIVEN] Create service object with subscription lines
        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, false, true);
        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitment.SetRange(Partner, "Service Partner"::Customer);
        ServiceCommitment.FindFirst();
        OriginalPrice := ServiceCommitment.Price;

        // [WHEN] Set quantity to 0 (pause)
        ServiceObject.Validate(Quantity, 0);
        ServiceObject.Modify(true);

        // [THEN] Service Object quantity is 0
        Assert.AreEqual(0, ServiceObject.Quantity, 'Service Object Quantity should be 0 after pausing.');

        // [WHEN] Resume with original quantity
        ServiceObject.Validate(Quantity, LibraryRandom.RandDecInRange(1, 10, 2));
        ServiceObject.Modify(true);

        // [THEN] Price is preserved after resume
        ServiceCommitment.Get(ServiceCommitment."Entry No.");
        Assert.AreEqual(OriginalPrice, ServiceCommitment.Price, 'Price should be preserved after pause and resume.');
    end;

    [Test]
    [HandlerFunctions('AssignServiceCommitmentsModalPageHandler')]
    procedure TestPriceGroupFilterOnAssignServiceCommitments()
    var
        Customer: Record Customer;
        CustomerPriceGroup: Record "Customer Price Group";
        Item: Record Item;
        ItemServCommitmentPackage: Record "Item Subscription Package";
        ServiceCommPackageLine: Record "Subscription Package Line";
        ServiceCommPackageLine2: Record "Subscription Package Line";
        ServiceCommitment: Record "Subscription Line";
        ServiceCommitmentPackage: Record "Subscription Package";
        ServiceCommitmentPackage2: Record "Subscription Package";
        ServiceCommitmentTemplate: Record "Sub. Package Line Template";
        ServiceObject: Record "Subscription Header";
        ServiceObjectPage: TestPage "Service Object";
    begin
        Initialize();

        ContractTestLibrary.CreateServiceCommitmentTemplate(ServiceCommitmentTemplate);
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage, ServiceCommPackageLine);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item", ServiceCommitmentPackage.Code);
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, Item, false);
        ServiceObject.SetHideValidationDialog(true);
        ServiceCommitmentPackage.FilterCodeOnPackageFilter(ItemServCommitmentPackage.GetPackageFilterForItem(ServiceObject."Source No."));
        ServiceObject.InsertServiceCommitmentsFromServCommPackage(WorkDate(), ServiceCommitmentPackage);

        LibrarySales.CreateCustomerPriceGroup(CustomerPriceGroup);
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage2, ServiceCommPackageLine2);
        ServiceCommitmentPackage2."Price Group" := CustomerPriceGroup.Code;
        ServiceCommitmentPackage2.Modify(false);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, ServiceCommitmentPackage2.Code, true);

        ContractTestLibrary.CreateCustomer(Customer);
        Customer."Customer Price Group" := CustomerPriceGroup.Code;
        Customer.Modify(false);
        ServiceObject.Validate("End-User Customer No.", Customer."No.");
        ServiceObject.Modify(true);

        ServiceCommitment.Reset();
        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitment.DeleteAll(false); // Remove all Subscription Lines assigned on Validate Item No. in Subscription

        ServiceObjectPage.OpenEdit();
        ServiceObjectPage.GoToRecord(ServiceObject);
        ServiceObjectPage.AssignServices.Invoke();
        // ServiceObjectPage.Close();

        ServiceCommitment.Reset();
        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitment.FindSet();
        repeat
            ServiceCommitment.TestField("Subscription Package Code", ServiceCommitmentPackage2.Code); // Expect only Subscription Lines from Package 1 because of the Customer Price group
        until ServiceCommitment.Next() = 0;
    end;

    [Test]
    procedure TestSetSubscriptionQuantityToZero()
    var
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
    begin
        // [SCENARIO] Setting subscription quantity to 0 is allowed and sets subscription line amounts to 0
        Initialize();

        // [GIVEN] Create service object with subscription lines
        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, false, true);

        // [WHEN] Set the quantity to 0
        ServiceObject.Validate(Quantity, 0);
        ServiceObject.Modify(true);

        // [THEN] Quantity is 0 and subscription line amounts are 0
        Assert.AreEqual(0, ServiceObject.Quantity, 'Quantity should be 0.');
        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitment.FindSet();
        repeat
            Assert.AreEqual(0, ServiceCommitment.Amount, 'Subscription Line Amount should be 0 when quantity is 0.');
        until ServiceCommitment.Next() = 0;
    end;

    [Test]
    procedure TestRecalculateServiceCommitmentsOnChangeBillToCustomer()
    var
        Customer: Record Customer;
        Customer2: Record Customer;
        Item: Record Item;
        ItemServCommitmentPackage: Record "Item Subscription Package";
        TempSalesHeader: Record "Sales Header" temporary;
        TempSalesLine: Record "Sales Line" temporary;
        ServiceCommPackageLine: Record "Subscription Package Line";
        ServiceCommPackageLine1: Record "Subscription Package Line";
        ServiceCommitment: Record "Subscription Line";
        ServiceCommitmentPackage: Record "Subscription Package";
        ServiceCommitmentPackage2: Record "Subscription Package";
        ServiceCommitmentTemplate: Record "Sub. Package Line Template";
        ServiceObject: Record "Subscription Header";
        ContractsItemManagement: Codeunit "Sub. Contracts Item Management";
        NewUnitPrice: Decimal;
    begin
        Initialize();

        ContractTestLibrary.CreateServiceCommitmentTemplate(ServiceCommitmentTemplate);
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage, ServiceCommPackageLine);
        ContractTestLibrary.CreateServiceCommitmentPackageLine(ServiceCommitmentPackage.Code, ServiceCommitmentTemplate.Code, ServiceCommPackageLine);
        ContractTestLibrary.UpdateServiceCommitmentPackageLine(
                ServiceCommPackageLine, Format(ServiceCommPackageLine."Billing Base Period"), ServiceCommPackageLine."Calculation Base %",
                Format(ServiceCommPackageLine."Billing Rhythm"), Format(ServiceCommPackageLine."Extension Term"), "Service Partner"::Vendor, ServiceCommPackageLine."Invoicing Item No.");
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item", ServiceCommitmentPackage.Code);
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, Item, false);
        ServiceObject.SetHideValidationDialog(true);
        ServiceCommitmentPackage.SetFilter(Code, ItemServCommitmentPackage.GetPackageFilterForItem(ServiceObject."Source No."));
        ServiceObject.InsertServiceCommitmentsFromServCommPackage(WorkDate(), ServiceCommitmentPackage);

        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage2, ServiceCommPackageLine1);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, ServiceCommitmentPackage2.Code, true);

        ContractTestLibrary.CreateCustomer(Customer);
        ServiceObject.Validate("End-User Customer No.", Customer."No.");
        ServiceObject.Modify(true);

        ContractTestLibrary.CreateCustomer(Customer2);
        NewUnitPrice := LibraryRandom.RandDec(1000, 2);
        CreatePriceListForCustomer(Customer2."No.", NewUnitPrice, Item."No.");
        ServiceObject.Validate("Bill-to Customer No.", Customer2."No.");
        ServiceObject.Modify(true);

        ContractsItemManagement.CreateTempSalesHeader(TempSalesHeader, TempSalesHeader."Document Type"::Order, ServiceObject."End-User Customer No.", ServiceObject."Bill-to Customer No.", WorkDate(), '');
        ContractsItemManagement.CreateTempSalesLine(TempSalesLine, TempSalesHeader, ServiceObject, WorkDate());

        ServiceCommitment.Reset();
        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitment.SetRange(Partner, "Service Partner"::Customer);
        ServiceCommitment.FindSet();
        repeat
            NewUnitPrice := ContractsItemManagement.CalculateUnitPrice(TempSalesHeader, TempSalesLine);
            ServiceCommitment.TestField("Calculation Base Amount", NewUnitPrice);
        until ServiceCommitment.Next() = 0;

        ServiceCommitment.SetRange(Partner, "Service Partner"::Vendor);
        ServiceCommitment.FindSet();
        repeat
            ServiceCommitment.TestField("Calculation Base Amount", Item."Unit Cost");
        until ServiceCommitment.Next() = 0;
    end;

    [Test]
    procedure TestRecalculateServiceCommitmentsOnChangeServiceObjectQuantity()
    var
        Item: Record Item;
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
    begin
        Initialize();

        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, false, true);
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");
        ServiceObject.Validate(Quantity, LibraryRandom.RandDecInRange(11, 100, 2)); // In the library init value for Quantity is in the range from 0 to 10
        ServiceObject.Modify(true);

        ServiceCommitment.Reset();
        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitment.SetRange(Partner, "Service Partner"::Customer);
        ServiceCommitment.FindSet();
        repeat
            ServiceCommitment.TestField("Calculation Base Amount", Item."Unit Price")
        until ServiceCommitment.Next() = 0;

        ServiceCommitment.SetRange(Partner, "Service Partner"::Vendor);
        ServiceCommitment.FindSet();
        repeat
            ServiceCommitment.TestField("Calculation Base Amount", Item."Unit Cost")
        until ServiceCommitment.Next() = 0;
    end;

    [Test]
    procedure TestRecalculateServiceCommitmentsOnChangeVariantCode()
    var
        Customer: Record Customer;
        Item: Record Item;
        ItemVariant: array[2] of Record "Item Variant";
        ServiceCommitment: Record "Subscription Line";
        ServiceObject: Record "Subscription Header";
        CustomerPrice: array[2] of Decimal;
    begin
        // [SCENARIO] Create Subscription with the Subscription Line, Create Item Variants and create Sales Prices
        // [SCENARIO] Change the Variant Code in Subscription and check the value of Calculation Base Amount in Subscription Line
        // [SCENARIO] Calculation Base Amount should be recalculated based on value of Variant Code that has been set in Sales Price
        Initialize();

        // [GIVEN] New pricing enabled
        LibraryPriceCalculation.EnableExtendedPriceCalculation();
        LibraryPriceCalculation.SetupDefaultHandler("Price Calculation Handler"::"Business Central (Version 16.0)");
        // [GIVEN] Setup
        SetupServiceObjectWithServiceCommitment(Item, ServiceObject, true, true);
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");
        LibrarySales.CreateCustomer(Customer);
        ServiceObject.Validate("End-User Customer No.", Customer."No.");
        ServiceObject.Modify(true);
        CustomerPrice[1] := LibraryRandom.RandDec(100, 2);
        CustomerPrice[2] := LibraryRandom.RandDec(100, 2);
        LibraryInventory.CreateItemVariant(ItemVariant[1], Item."No.");
        LibraryInventory.CreateItemVariant(ItemVariant[2], Item."No.");
        CreateCustomerSalesPriceWithVariantCode(Item, Customer, WorkDate(), 0, CustomerPrice[1], (CalcDate('<1M>', WorkDate())), ItemVariant[1].Code);
        CreateCustomerSalesPriceWithVariantCode(Item, Customer, WorkDate(), 0, CustomerPrice[2], (CalcDate('<1M>', WorkDate())), ItemVariant[2].Code);

        // [WHEN] Change the Variant Code on Subscription
        ServiceObject.Validate("Variant Code", ItemVariant[1].Code);
        ServiceObject.Modify(false);
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");

        // [THEN] Calculation Base Amount on Subscription Line should be recalculated based on value related to changed Variant Code
        Assert.AreEqual(CustomerPrice[1], ServiceCommitment."Calculation Base Amount", 'Calculation Base Amount should be taken from Sales Price based on Variant Code');

        // [WHEN] Change the Variant Code on Subscription
        ServiceObject.Validate("Variant Code", ItemVariant[2].Code);
        ServiceObject.Modify(false);
        FindServiceCommitment(ServiceCommitment, ServiceObject."No.");

        // [THEN] Calculation Base Amount on Subscription Line should be recalculated based on value related to changed Variant Code
        Assert.AreEqual(CustomerPrice[2], ServiceCommitment."Calculation Base Amount", 'Calculation Base Amount should be taken from Sales Price based on Variant Code');
    end;

    [Test]
    procedure TestRecreateServiceCommitmentsOnChangeEndUser()
    var
        Customer: Record Customer;
        CustomerPriceGroup: Record "Customer Price Group";
        Item: Record Item;
        ItemServCommitmentPackage: Record "Item Subscription Package";
        ServiceCommPackageLine: Record "Subscription Package Line";
        ServiceCommPackageLine1: Record "Subscription Package Line";
        ServiceCommitment: Record "Subscription Line";
        ServiceCommitmentPackage: Record "Subscription Package";
        ServiceCommitmentPackage2: Record "Subscription Package";
        ServiceCommitmentTemplate: Record "Sub. Package Line Template";
        ServiceObject: Record "Subscription Header";
    begin
        Initialize();

        ContractTestLibrary.CreateServiceCommitmentTemplate(ServiceCommitmentTemplate);
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage, ServiceCommPackageLine);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item", ServiceCommitmentPackage.Code);
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, Item, false);
        ServiceObject.SetHideValidationDialog(true);
        ServiceCommitmentPackage.SetFilter(Code, ItemServCommitmentPackage.GetPackageFilterForItem(ServiceObject."Source No."));
        ServiceObject.InsertServiceCommitmentsFromServCommPackage(WorkDate(), ServiceCommitmentPackage);

        LibrarySales.CreateCustomerPriceGroup(CustomerPriceGroup);
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage2, ServiceCommPackageLine1);
        ServiceCommitmentPackage2."Price Group" := CustomerPriceGroup.Code;
        ServiceCommitmentPackage2.Modify(false);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, ServiceCommitmentPackage2.Code, true);

        ContractTestLibrary.CreateCustomer(Customer);
        Customer."Customer Price Group" := CustomerPriceGroup.Code;
        Customer.Modify(false);
        ServiceObject.Validate("End-User Customer No.", Customer."No.");
        ServiceObject.Modify(true);

        ServiceCommitment.Reset();
        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitment.FindSet();
        repeat
            ServiceCommitment.TestField("Subscription Package Code", ServiceCommitmentPackage2.Code);
        until ServiceCommitment.Next() = 0;
    end;


    [Test]
    procedure UT_CheckCreateServiceObject()
    var
        ServiceObject: Record "Subscription Header";
    begin
        Initialize();

        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, '');

        ServiceObject.TestField("No.");
        ServiceObject.TestField(Quantity);
        asserterror ServiceObject.Validate(Quantity, -1);
    end;

    [Test]
    procedure UT_CheckCreateServiceObjectWithCustomerPriceGroup()
    var
        Customer: Record Customer;
        CustomerPriceGroup: Record "Customer Price Group";
        ServiceObject: Record "Subscription Header";
    begin
        Initialize();

        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, '');
        ServiceObject.TestField("Customer Price Group", '');
        ContractTestLibrary.CreateCustomer(Customer);
        LibrarySales.CreateCustomerPriceGroup(CustomerPriceGroup);
        Customer."Customer Price Group" := CustomerPriceGroup.Code;
        Customer.Modify(false);
        ServiceObject.SetHideValidationDialog(true);
        ServiceObject.Validate("End-User Customer No.", Customer."No.");
        ServiceObject.Modify(false);
        ServiceObject.TestField("Customer Price Group", Customer."Customer Price Group");
    end;

    [Test]
    procedure UT_CheckCreateServiceObjectWithItemNo()
    var
        Item: Record Item;
        ServiceObject: Record "Subscription Header";
    begin
        Initialize();

        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, Item, false);
        ServiceObject.TestField(Type, ServiceObject.Type::Item);
        ServiceObject.TestField("Source No.", Item."No.");
        ServiceObject.TestField(Description, Item.Description);
    end;

    [Test]
    procedure UT_CheckServiceObjectQtyCannotBeNegative()
    var
        ServiceObject: Record "Subscription Header";
    begin
        Initialize();

        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, '');
        asserterror ServiceObject.Validate(Quantity, -1);
    end;

    [Test]
    procedure UT_CheckServiceObjectQtyForSerialNo()
    var
        Item: Record Item;
        ServiceObject: Record "Subscription Header";
    begin
        Initialize();

        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, Item, true);

        ServiceObject.TestField(Quantity, 1);
        ServiceObject.Validate("Serial No.", 'S1');
        Commit(); // retain data after asserterror

        asserterror ServiceObject.Validate(Quantity, 2);
        ServiceObject.Validate("Serial No.", '');
        ServiceObject.Validate(Quantity, 2);
        asserterror ServiceObject.Validate("Serial No.", 'S2');
    end;

    [Test]
    procedure UT_CheckTransferDefaultsFromContactToServiceObject()
    var
        Contact: Record Contact;
        Customer: Record Customer;
        ServiceObject: Record "Subscription Header";
    begin
        Initialize();

        ContractTestLibrary.CreateContactsWithCustomerAndGetContactPerson(Contact, Customer);
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, '');
        ServiceObject.SetHideValidationDialog(true);
        ServiceObject.Validate("End-User Contact No.", Contact."No.");
        ServiceObject.TestField("End-User Customer No.", Customer."No.");
        ServiceObject.TestField("End-User Customer Name", Customer.Name);
    end;

    [Test]
    procedure UT_CheckTransferDefaultsFromCustomerToServiceObject()
    var
        Customer: Record Customer;
        Customer2: Record Customer;
        ServiceObject: Record "Subscription Header";
    begin
        Initialize();

        ContractTestLibrary.CreateCustomer(Customer);
        ContractTestLibrary.CreateCustomer(Customer2);
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, '');
        ServiceObject.SetHideValidationDialog(true);

        ServiceObject.Validate("End-User Customer Name", Customer.Name);
        ServiceObject.TestField("End-User Customer No.", Customer."No.");
        ServiceObject.Validate("Bill-to Name", Customer2.Name);
        ServiceObject.TestField("Bill-to Customer No.", Customer2."No.");
    end;

    [Test]
    procedure UT_ExpectItemDescriptionWhenCreateServiceObjectWithoutEndUser()
    var
        Item: Record Item;
        ItemTranslation: Record "Item Translation";
        ServiceObject: Record "Subscription Header";
    begin
        // [SCENARIO] When Create Subscription Without End User and add Item with translation, Item Description in Subscription should not be translated
        Initialize();

        // [GIVEN] Create: Language, Subscription Item with translation defined
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item");
        ContractTestLibrary.CreateItemTranslation(ItemTranslation, Item."No.", '', '');

        // [WHEN] Create Subscription without End User
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, Item, false);

        // [THEN] Item Description should not be translated in Subscription
        Assert.AreEqual(Item.Description, ServiceObject.Description, 'Item description should not be translated in Service Object');
    end;

    [Test]
    procedure UT_ExpectTranslatedItemDescriptionBasedOnCustomerLanguageCodeWhenCreateServiceObjectWithEndUser()
    var
        Customer: Record Customer;
        Item: Record Item;
        ItemTranslation: Record "Item Translation";
        ServiceObject: Record "Subscription Header";
    begin
        // [SCENARIO] When Create Subscription With End User and add Item with translation defined that match Customer Language Code, Item Description in Subscription should be translated
        Initialize();

        // [GIVEN] Create: Language, Subscription Item with translation defined, Customer with Language Code, Subscription with End User
        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item");
        ContractTestLibrary.CreateItemTranslation(ItemTranslation, Item."No.", '', '');
        LibrarySales.CreateCustomer(Customer);
        Customer."Language Code" := ItemTranslation."Language Code";
        Customer.Modify(false);
        MockServiceObjectWithEndUserCustomerNo(ServiceObject, Customer."No.");

        // [WHEN] add Item in Subscription
        ServiceObject.Validate(Type, Enum::"Service Object Type"::Item);
        ServiceObject.Validate("Source No.", Item."No.");
        ServiceObject.Modify(false);

        // [THEN] Item Description should be translated in Subscription
        Assert.AreEqual(ItemTranslation.Description, ServiceObject.Description, 'Item description should be translated in Service Object');
    end;

    [Test]
    procedure UT_UpdateServiceDatesDoesNotCalculateCancellationPossibleUntilAndTermUntilWhenNoticePeriodIsEmpty()
    var
        Item: Record Item;
        SubscriptionHeader: Record "Subscription Header";
        SubscriptionLine: Record "Subscription Line";
        DateFormulaManagement: Codeunit "Date Formula Management";
        DateTimeManagement: Codeunit "Date Time Management";
        ExpectedCancellationPossibleUntil: Date;
        ExpectedTermUntil: Date;
    begin
        // [SCENARIO] When "Notice Period" is empty, the action "Update Service Dates" does not calculate "Cancellation possible until" and "Term until"

        // [GIVEN] Create Service Object with Service Commitment. Make sure that the "Notice Period" is empty.
        ClearAll();
        SetupServiceObjectWithServiceCommitment(Item, SubscriptionHeader, false, false);
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeader."No.");
        SubscriptionLine.FindFirst();
        SubscriptionLine.Validate("Subscription Line Start Date", CalcDate('<-CM>', Today()));
        SubscriptionLine.Validate("Cancellation possible until", CalcDate('<-1D>', SubscriptionLine."Subscription Line Start Date"));
        Evaluate(SubscriptionLine."Extension Term", '<1Y>');
        SubscriptionLine.Modify(false);

        // [WHEN] Run action Update Services Dates from Service Object when "Notice Period" is empty
        SubscriptionHeader.UpdateServicesDates();

        // [THEN] "Cancellation possible until" and "Term until" are not recalculated
        ExpectedTermUntil := SubscriptionLine."Term until";
        ExpectedCancellationPossibleUntil := SubscriptionLine."Cancellation possible until";
        Assert.AreEqual(ExpectedTermUntil, SubscriptionLine."Term until", 'Term until should not be recalculated.');
        Assert.AreEqual(ExpectedCancellationPossibleUntil, SubscriptionLine."Cancellation possible until", 'Cancellation possible until should not be recalculated.');

        // [WHEN] Run action Update Service Dates from Service Object when "Notice Period" is not empty
        Evaluate(SubscriptionLine."Notice Period", '<1M>');
        SubscriptionLine.Validate(SubscriptionLine."Notice Period");
        SubscriptionLine.Modify(false);
        SubscriptionHeader.UpdateServicesDates();
        SubscriptionLine.Get(SubscriptionLine."Entry No.");

        // [THEN] "Cancellation possible until" and "Term until" are recalculated
        ExpectedTermUntil := CalcDate(SubscriptionLine."Extension Term", SubscriptionLine."Subscription Line Start Date" - 1);
        if DateTimeManagement.IsLastDayOfMonth(SubscriptionLine."Subscription Line Start Date" - 1) and DateFormulaManagement.IsMonthBasedDateFormula(SubscriptionLine."Extension Term") then
            DateTimeManagement.MoveDateToLastDayOfMonth(ExpectedTermUntil);
        ExpectedCancellationPossibleUntil := CalcDate('-' + Format(SubscriptionLine."Notice Period"), SubscriptionLine."Term until");
        if DateTimeManagement.IsLastDayOfMonth(ExpectedTermUntil) and DateFormulaManagement.IsMonthBasedDateFormula(SubscriptionLine."Notice Period") then
            DateTimeManagement.MoveDateToLastDayOfMonth(ExpectedCancellationPossibleUntil);
        Assert.AreEqual(ExpectedTermUntil, SubscriptionLine."Term until", 'Term until should be recalculated.');
        Assert.AreEqual(ExpectedCancellationPossibleUntil, SubscriptionLine."Cancellation possible until", 'Cancellation possible until should be recalculated.');
    end;

    #endregion Tests

    #region Procedures

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Service Object Test");
        LibraryVariableStorage.AssertEmpty();

        if IsInitialized then
            exit;

        ContractTestLibrary.InitContractsApp();
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Service Object Test");
        LibraryERMCountryData.UpdatePurchasesPayablesSetup();
        LibraryERMCountryData.UpdateSalesReceivablesSetup();
        ContractTestLibrary.EnableNewPricingExperience();
        IsInitialized := true;
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Service Object Test");
    end;

    local procedure AddNewServiceCommPackageLine(InitialTermDateFormulaText: Text; ExtensionTermDateFormulaText: Text; NoticePeriodDateFormulaText: Text; ServiceCommitmentTemplateCode: Code[20]; ServiceCommitmentPackageCode: Code[20]; var ServiceCommPackageLine: Record "Subscription Package Line")
    begin
        ContractTestLibrary.CreateServiceCommitmentPackageLine(ServiceCommitmentPackageCode, ServiceCommitmentTemplateCode, ServiceCommPackageLine);
        ModifyCurrentServiceCommPackageLine(InitialTermDateFormulaText, ExtensionTermDateFormulaText, NoticePeriodDateFormulaText, ServiceCommPackageLine);
    end;

    local procedure AddSubscriptionPackageLine(SubscriptionPackageCode: Code[20]; TemplateCode: Code[20]; Partner: Enum "Service Partner"; CalculationBaseType: Enum "Calculation Base Type"; Discount: Boolean)
    var
        SubscriptionPackageLine: Record "Subscription Package Line";
    begin
        ContractTestLibrary.CreateServiceCommitmentPackageLine(SubscriptionPackageCode, TemplateCode, SubscriptionPackageLine);
        ContractTestLibrary.UpdateServiceCommitmentPackageLine(SubscriptionPackageLine, '<12M>', 100, '<12M>', Partner, '', Enum::"Invoicing Via"::Contract, CalculationBaseType, '', '<1M>', Discount);
    end;

    local procedure CreateCustomerSalesPriceWithVariantCode(SourceItem: Record Item; SourceCustomer: Record Customer; StartingDate: Date; Quantity: Decimal; CustomerPrice: Decimal; EndingDate: Date; VariantCode: Code[10])
    begin
        CreateCustomerSalesPriceWithVariantCode(SourceItem, SourceCustomer, StartingDate, EndingDate, Quantity, CustomerPrice, VariantCode);
    end;

    local procedure CreateCustomerSalesPriceWithVariantCode(SourceItem: Record Item; SourceCustomer: Record Customer; StartingDate: Date; EndingDate: Date; Quantity: Decimal; CustomerPrice: Decimal; VariantCode: Code[10])
    var
        PriceListHeader: Record "Price List Header";
        PriceListLine: Record "Price List Line";
    begin
        LibraryPriceCalculation.CreatePriceHeader(PriceListHeader, "Price Type"::Sale, "Price Source Type"::Customer, SourceCustomer."No.");
        PriceListHeader.Status := "Price Status"::Active;
        PriceListHeader."Allow Updating Defaults" := true;
        PriceListHeader."Currency Code" := '';
        PriceListHeader.Modify(true);

        LibraryPriceCalculation.CreatePriceListLine(PriceListLine, PriceListHeader, "Price Amount Type"::Price, "Price Asset Type"::Item, SourceItem."No.");
        PriceListLine.Validate("Starting Date", StartingDate);
        PriceListLine.Validate("Ending Date", EndingDate);

        PriceListLine."Asset Type" := PriceListLine."Asset Type"::Item;
        PriceListLine."Product No." := SourceItem."No.";

        PriceListLine."Currency Code" := '';
        PriceListLine.Validate("Variant Code", VariantCode);
        PriceListLine.Validate("Unit Price", CustomerPrice);
        PriceListLine.Validate("Minimum Quantity", Quantity);
        PriceListLine.Status := "Price Status"::Active;
        PriceListLine.Modify(true);
    end;

    local procedure CreateItemWithSubscriptionPackage(var Item: Record Item; var SubscriptionPackage: Record "Subscription Package")
    begin
        ContractTestLibrary.CreateServiceCommitmentPackage(SubscriptionPackage);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item", SubscriptionPackage.Code);
    end;

    local procedure CreatePriceListForCustomer(CustomerNo: Code[20]; NewUnitPrice: Decimal; ItemNo: Code[20])
    var
        PriceListHeader: Record "Price List Header";
        PriceListLine: Record "Price List Line";
    begin
        LibraryPriceCalculation.CreatePriceHeader(PriceListHeader, "Price Type"::Sale, "Price Source Type"::Customer, CustomerNo);
        PriceListHeader.Status := "Price Status"::Active;
        PriceListHeader."Currency Code" := '';
        PriceListHeader.Modify(true);
        LibraryPriceCalculation.CreatePriceListLine(PriceListLine, PriceListHeader, "Price Amount Type"::Price, "Price Asset Type"::Item, ItemNo);
        PriceListLine.Validate("Unit Price", NewUnitPrice);
        PriceListLine.Modify(true);
    end;

    local procedure CreatePriceListForCustomerWithLineDiscount(CustomerNo: Code[20]; ItemNo: Code[20]; NewUnitPrice: Decimal; LineDiscountPct: Decimal)
    begin
        CreatePriceListForCustomerWithLineDiscount(CustomerNo, ItemNo, '', NewUnitPrice, LineDiscountPct);
    end;

    local procedure CreatePriceListForCustomerWithLineDiscount(CustomerNo: Code[20]; ItemNo: Code[20]; VariantCode: Code[10]; NewUnitPrice: Decimal; LineDiscountPct: Decimal)
    var
        PriceListHeader: Record "Price List Header";
        PriceListLine: Record "Price List Line";
        PriceCalculationSetupLibrary: Codeunit "Library - Price Calculation";
    begin
        LibraryPriceCalculation.EnableExtendedPriceCalculation();
        // A fresh library instance: SetupDefaultHandler skips the setup when its instance already ran it in an earlier test, whose data may have been rolled back
        PriceCalculationSetupLibrary.SetupDefaultHandler("Price Calculation Handler"::"Business Central (Version 16.0)");
        LibraryPriceCalculation.CreatePriceHeader(PriceListHeader, "Price Type"::Sale, "Price Source Type"::Customer, CustomerNo);
        PriceListHeader.Status := "Price Status"::Active;
        PriceListHeader."Currency Code" := '';
        PriceListHeader.Modify(true);
        LibraryPriceCalculation.CreatePriceListLine(PriceListLine, PriceListHeader, "Price Amount Type"::Any, "Price Asset Type"::Item, ItemNo);
        PriceListLine.Validate("Variant Code", VariantCode);
        PriceListLine.Validate("Unit Price", NewUnitPrice);
        PriceListLine.Validate("Allow Line Disc.", true);
        PriceListLine.Validate("Line Discount %", LineDiscountPct);
        PriceListLine.Status := "Price Status"::Active;
        PriceListLine.Modify(true);
    end;

    local procedure CreateSubscriptionForCustomer(var ServiceObject: Record "Subscription Header"; CustomerNo: Code[20]; ItemNo: Code[20])
    begin
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, '');
        ServiceObject.SetHideValidationDialog(true);
        ServiceObject.Validate("End-User Customer No.", CustomerNo);
        ServiceObject.Type := ServiceObject.Type::Item;
        ServiceObject.Validate("Source No.", ItemNo);
        ServiceObject.Validate(Quantity, LibraryRandom.RandIntInRange(1, 10));
        ServiceObject.Modify(true);
        ServiceObject.InsertServiceCommitmentsFromStandardServCommPackages();
    end;

    local procedure CreateSubscriptionPackageLineTemplate(): Code[20]
    var
        SubPackageLineTemplate: Record "Sub. Package Line Template";
    begin
        ContractTestLibrary.CreateServiceCommitmentTemplate(SubPackageLineTemplate, '<12M>', 100, Enum::"Invoicing Via"::Contract, Enum::"Calculation Base Type"::"Item Price", false);
        exit(SubPackageLineTemplate.Code);
    end;

    local procedure FindServiceCommitment(var ServiceCommitmentLine: Record "Subscription Line"; ServiceObjectNo: Code[20])
    begin
        ServiceCommitmentLine.SetRange("Subscription Header No.", ServiceObjectNo);
        ServiceCommitmentLine.FindFirst();
    end;

    local procedure FindSubscriptionLine(var SubscriptionLine: Record "Subscription Line"; SubscriptionHeaderNo: Code[20]; Partner: Enum "Service Partner"; TemplateCode: Code[20])
    begin
        SubscriptionLine.Reset();
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeaderNo);
        SubscriptionLine.SetRange(Partner, Partner);
        SubscriptionLine.SetRange(Template, TemplateCode);
        SubscriptionLine.FindFirst();
    end;

    local procedure GetCancellationPossibleUntilDate(StartDate: Date; InitialTermDateFormula: DateFormula; ExtensionTermDateFormula: DateFormula; NoticePeriodDateFormula: DateFormula) CancellationPossibleUntil: Date
    var
        NegativeDateFormula: DateFormula;
        DateFormulaLbl: Label '-%1', Locked = true;
    begin
        if Format(ExtensionTermDateFormula) = '' then
            exit;
        if Format(NoticePeriodDateFormula) = '' then
            exit;
        if Format(InitialTermDateFormula) = '' then
            exit;

        if StartDate = 0D then
            Error(NoStartDateErr);
        CancellationPossibleUntil := CalcDate(InitialTermDateFormula, StartDate);
        Evaluate(NegativeDateFormula, StrSubstNo(DateFormulaLbl, NoticePeriodDateFormula));
        CancellationPossibleUntil := CalcDate(NegativeDateFormula, CancellationPossibleUntil);
        CancellationPossibleUntil := CalcDate('<-1D>', CancellationPossibleUntil);
    end;

    local procedure GetTermUntilDate(StartDate: Date; EndDate: Date; InitialTermDateFormula: DateFormula; ExtensionTermDateFormula: DateFormula; NoticePeriodDateFormula: DateFormula) TermUntil: Date
    begin
        if EndDate <> 0D then begin
            TermUntil := EndDate;
            exit;
        end;

        if Format(ExtensionTermDateFormula) = '' then
            exit;
        if (Format(NoticePeriodDateFormula) = '') and (Format(InitialTermDateFormula) = '') then
            exit;

        if StartDate = 0D then
            Error(NoStartDateErr);
        if Format(InitialTermDateFormula) <> '' then begin
            TermUntil := CalcDate(InitialTermDateFormula, StartDate);
            TermUntil := CalcDate('<-1D>', TermUntil);
        end else begin
            TermUntil := CalcDate(NoticePeriodDateFormula, StartDate);
            TermUntil := CalcDate('<-1D>', TermUntil);
        end;
    end;

    local procedure GetUpdatedCancellationPossibleUntilDate(CalculationStartDate: Date; SourceServiceCommitment: Record "Subscription Line") CancellationPossibleUntil: Date
    var
        CalendarManagement: Codeunit "Calendar Management";
        DateFormulaManagement: Codeunit "Date Formula Management";
        DateTimeManagement: Codeunit "Date Time Management";
        NegativeDateFormula: DateFormula;
    begin
        if SourceServiceCommitment.IsNoticePeriodEmpty() then
            exit(0D);
        CalendarManagement.ReverseDateFormula(NegativeDateFormula, SourceServiceCommitment."Notice Period");
        CancellationPossibleUntil := CalcDate(NegativeDateFormula, CalculationStartDate);
        if DateTimeManagement.IsLastDayOfMonth(SourceServiceCommitment."Term Until") and DateFormulaManagement.IsMonthBasedDateFormula(SourceServiceCommitment."Notice Period") then
            DateTimeManagement.MoveDateToLastDayOfMonth(CancellationPossibleUntil);
    end;

    local procedure MockServiceObjectWithEndUserCustomerNo(var ServiceObject: Record "Subscription Header"; CustomerNo: Code[20])
    begin
        ServiceObject.Init();
        ServiceObject.Validate("End-User Customer No.", CustomerNo);
        ServiceObject.Insert(true);
    end;

    local procedure ModifyCurrentServiceCommPackageLine(InitialTermDateFormulaText: Text; ExtensionTermDateFormulaText: Text; NoticePeriodDateFormulaText: Text; var ServiceCommPackageLine: Record "Subscription Package Line")
    begin
        if InitialTermDateFormulaText <> '' then
            Evaluate(ServiceCommPackageLine."Initial Term", InitialTermDateFormulaText);
        if ExtensionTermDateFormulaText <> '' then
            Evaluate(ServiceCommPackageLine."Extension Term", ExtensionTermDateFormulaText);
        if NoticePeriodDateFormulaText <> '' then
            Evaluate(ServiceCommPackageLine."Notice Period", NoticePeriodDateFormulaText);
        if (InitialTermDateFormulaText <> '') or (ExtensionTermDateFormulaText <> '') or (NoticePeriodDateFormulaText <> '') then
            ServiceCommPackageLine.Modify(false);
    end;

    local procedure SetDiscountOnSubscriptionLines(SubscriptionHeaderNo: Code[20]; DiscountPct: Decimal)
    var
        SubscriptionLine: Record "Subscription Line";
    begin
        SubscriptionLine.SetRange("Subscription Header No.", SubscriptionHeaderNo);
        SubscriptionLine.FindSet();
        repeat
            SubscriptionLine.Validate("Discount %", DiscountPct);
            SubscriptionLine.Modify(false);
        until SubscriptionLine.Next() = 0;
    end;

    local procedure SetupItemWithCustomerSubscriptionPackageLine(var Item: Record Item; CalculationBaseType: Enum "Calculation Base Type")
    var
        ServiceCommitmentTemplate: Record "Sub. Package Line Template";
        ServiceCommitmentPackage: Record "Subscription Package";
        ServiceCommPackageLine: Record "Subscription Package Line";
    begin
        ContractTestLibrary.CreateServiceCommitmentTemplate(ServiceCommitmentTemplate, '<12M>', 100, Enum::"Invoicing Via"::Contract, CalculationBaseType, false);
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplate.Code, ServiceCommitmentPackage, ServiceCommPackageLine);
        ContractTestLibrary.UpdateServiceCommitmentPackageLine(ServiceCommPackageLine, '<12M>', 100, '<12M>', Enum::"Service Partner"::Customer, '', Enum::"Invoicing Via"::Contract, CalculationBaseType, '', '<1M>', false);
        ContractTestLibrary.SetupSalesServiceCommitmentItemAndAssignToServiceCommitmentPackage(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item", ServiceCommitmentPackage.Code);
    end;

    local procedure SetupServiceObjectTemplatePackageAndAssignItemToPackage(var ServiceCommitmentTemplateCode: Code[20]; var ServiceObject: Record "Subscription Header"; var ServiceCommitmentPackage: Record "Subscription Package"; var ServiceCommPackageLine: Record "Subscription Package Line")
    var
        Item: Record Item;
        ServiceCommitmentTemplate: Record "Sub. Package Line Template";
    begin
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, Item, false);
        ServiceObject.SetHideValidationDialog(true);
        ContractTestLibrary.CreateServiceCommitmentTemplate(ServiceCommitmentTemplate);
        ContractTestLibrary.CreateServiceCommitmentPackageWithLine(ServiceCommitmentTemplateCode, ServiceCommitmentPackage, ServiceCommPackageLine);
        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, ServiceCommitmentPackage.Code);
        ServiceCommitmentTemplateCode := ServiceCommitmentTemplate.Code;
    end;

    local procedure SetupServiceObjectWithServiceCommitment(var Item: Record Item; var ServiceObject: Record "Subscription Header"; SNSpecificTracking: Boolean; CreateWithAdditionalVendorServCommLine: Boolean)
    begin
        if CreateWithAdditionalVendorServCommLine then
            ContractTestLibrary.CreateServiceObjectForItemWithServiceCommitments(ServiceObject, Enum::"Invoicing Via"::Contract, SNSpecificTracking, Item, 1, 1)
        else
            ContractTestLibrary.CreateServiceObjectForItemWithServiceCommitments(ServiceObject, Enum::"Invoicing Via"::Contract, SNSpecificTracking, Item, 1, 0);
        ServiceObject.SetHideValidationDialog(true);
    end;

    local procedure TestServiceCommitmentTerminationDates(ServiceAndCalculationStartDate: Date; SourceServiceCommitment: Record "Subscription Line")
    var
        ExpectedDate: Date;
    begin
        if Format(SourceServiceCommitment."Initial Term") <> '' then
            ExpectedDate := GetCancellationPossibleUntilDate(ServiceAndCalculationStartDate, SourceServiceCommitment."Initial Term", SourceServiceCommitment."Extension Term", SourceServiceCommitment."Notice Period")
        else
            ExpectedDate := GetUpdatedCancellationPossibleUntilDate(SourceServiceCommitment."Term Until", SourceServiceCommitment);
        Assert.AreEqual(ExpectedDate, SourceServiceCommitment."Cancellation Possible Until", '"Cancellation Possible Until" Date is not calculated correctly.');
        ExpectedDate := GetTermUntilDate(ServiceAndCalculationStartDate, SourceServiceCommitment."Subscription Line End Date", SourceServiceCommitment."Initial Term", SourceServiceCommitment."Extension Term", SourceServiceCommitment."Notice Period");
        Assert.AreEqual(ExpectedDate, SourceServiceCommitment."Term Until", '"Term Until" Date is not calculated correctly.');
    end;

    local procedure TestSubscriptionLineUpdatedTerminationDates(OldSubscriptionLine: Record "Subscription Line"; UpdatedSubscriptionLine: Record "Subscription Line")
    var
        DateFormulaManagement: Codeunit "Date Formula Management";
        DateTimeManagement: Codeunit "Date Time Management";
        ExpectedTermUntilDate: Date;
        ExpectedCancellationPossibleUntilDate: Date;
    begin
        ExpectedTermUntilDate := CalcDate(OldSubscriptionLine."Extension Term", OldSubscriptionLine."Term Until");
        if DateTimeManagement.IsLastDayOfMonth(OldSubscriptionLine."Term Until") and DateFormulaManagement.IsMonthBasedDateFormula(OldSubscriptionLine."Extension Term") then
            DateTimeManagement.MoveDateToLastDayOfMonth(ExpectedTermUntilDate);
        Assert.AreEqual(ExpectedTermUntilDate, UpdatedSubscriptionLine."Term Until", '"Term Until" Date is not calculated correctly.');
        ExpectedCancellationPossibleUntilDate := GetUpdatedCancellationPossibleUntilDate(UpdatedSubscriptionLine."Term Until", UpdatedSubscriptionLine);
        Assert.AreEqual(ExpectedCancellationPossibleUntilDate, UpdatedSubscriptionLine."Cancellation Possible Until", '"Cancellation Possible Until" Date is not calculated correctly.');
    end;

    local procedure ValidateServiceDateCombination(StartDate: Date; EndDate: Date; NextCalcDate: Date; ServiceObjectNo: Code[20])
    var
        ServiceCommitment: Record "Subscription Line";
    begin
        FindServiceCommitment(ServiceCommitment, ServiceObjectNo);
        Clear(ServiceCommitment."Subscription Line Start Date");
        Clear(ServiceCommitment."Subscription Line End Date");
        Clear(ServiceCommitment."Next Billing Date");
        ServiceCommitment."Subscription Line Start Date" := StartDate;
        ServiceCommitment."Subscription Line End Date" := EndDate;
        ServiceCommitment."Next Billing Date" := NextCalcDate;
        ServiceCommitment.Validate("Subscription Line End Date");
    end;

    local procedure VerifyPriceGroupInServiceObjectAndServiceCommitment(ServiceObjectCode: Code[20]; ServiceObjectPriceGroup: Code[10]; ExpectedPriceGroupServiceObject: Code[10]; ExpectedPriceGroupServiceCommitment: Code[10])
    var
        SubscriptionLine: Record "Subscription Line";
    begin
        Assert.AreEqual(ExpectedPriceGroupServiceObject, ServiceObjectPriceGroup, 'Unexpected Customer Price Group in Service Object');
        FindServiceCommitment(SubscriptionLine, ServiceObjectCode);
        Assert.AreEqual(ExpectedPriceGroupServiceCommitment, SubscriptionLine."Customer Price Group", 'Unexpected Customer Price Group in Service Commitment');
    end;

    local procedure VerifySubscriptionLineDates(var SubscriptionLine: Record "Subscription Line"; StartDate: Date; InitialTerm: Text; NoticePeriod: Text)
    var
        DateFormulaManagement: Codeunit "Date Formula Management";
        DateTimeManagement: Codeunit "Date Time Management";
        NoticePeriodDateFormula: DateFormula;
        ExpectedEndDate: Date;
        ExpectedTermUntil: Date;
        ExpectedCancellationPossibleUntil: Date;
    begin
        ExpectedTermUntil := CalcDate(InitialTerm + '-1D', StartDate);
        if Format(SubscriptionLine."Extension Term") = '' then
            ExpectedEndDate := ExpectedTermUntil
        else
            ExpectedEndDate := 0D;
        ExpectedCancellationPossibleUntil := CalcDate('-' + NoticePeriod, ExpectedTermUntil);
        Evaluate(NoticePeriodDateFormula, NoticePeriod);
        if DateTimeManagement.IsLastDayOfMonth(ExpectedTermUntil) and DateFormulaManagement.IsMonthBasedDateFormula(NoticePeriodDateFormula) then
            DateTimeManagement.MoveDateToLastDayOfMonth(ExpectedCancellationPossibleUntil);

        SubscriptionLine.TestField("Subscription Line Start Date", StartDate);
        SubscriptionLine.TestField("Subscription Line End Date", ExpectedEndDate);
        SubscriptionLine.TestField("Term Until", ExpectedTermUntil);
        SubscriptionLine.TestField("Cancellation Possible Until", ExpectedCancellationPossibleUntil);
    end;

    local procedure VerifySubscriptionLinePriceAndDiscount(SubscriptionLine: Record "Subscription Line"; Quantity: Decimal; ExpectedCalculationBaseAmount: Decimal; ExpectedDiscountPct: Decimal)
    var
        ExpectedAmountBeforeDiscount: Decimal;
        ExpectedDiscountAmount: Decimal;
    begin
        SubscriptionLine.TestField("Calculation Base Amount", ExpectedCalculationBaseAmount);
        SubscriptionLine.TestField(Price, ExpectedCalculationBaseAmount);
        SubscriptionLine.TestField("Discount %", ExpectedDiscountPct);
        ExpectedAmountBeforeDiscount := Round(SubscriptionLine.Price * Quantity);
        ExpectedDiscountAmount := Round(ExpectedAmountBeforeDiscount * ExpectedDiscountPct / 100);
        SubscriptionLine.TestField("Discount Amount", ExpectedDiscountAmount);
        SubscriptionLine.TestField(Amount, ExpectedAmountBeforeDiscount - ExpectedDiscountAmount);
    end;

    local procedure VerifyUnitCost(ServiceCommitment: Record "Subscription Line"; Item: Record Item)
    var
        ExpectedUnitCost: Decimal;
        ValueNotCorrectTok: Label '%1 value is not correct.', Locked = true;
    begin
        case ServiceCommitment.Partner of
            "Service Partner"::Customer:
                begin
                    ExpectedUnitCost := Item."Unit Cost" * ServiceCommitment."Calculation Base %" / 100;
                    Assert.AreEqual(ExpectedUnitCost, ServiceCommitment."Unit Cost", StrSubstNo(ValueNotCorrectTok, ServiceCommitment.FieldCaption("Unit Cost")));
                    Assert.AreEqual(ExpectedUnitCost, ServiceCommitment."Unit Cost (LCY)", StrSubstNo(ValueNotCorrectTok, ServiceCommitment.FieldCaption("Unit Cost (LCY)")));
                end;
            "Service Partner"::Vendor:
                begin
                    Assert.AreEqual(ServiceCommitment.Price, ServiceCommitment."Unit Cost", StrSubstNo(ValueNotCorrectTok, ServiceCommitment.FieldCaption("Unit Cost")));
                    Assert.AreEqual(ServiceCommitment.Price, ServiceCommitment."Unit Cost (LCY)", StrSubstNo(ValueNotCorrectTok, ServiceCommitment.FieldCaption("Unit Cost (LCY)")));
                end;
        end;

    end;

    #endregion Procedures

    #region Handlers

    [ModalPageHandler]
    procedure AssignServiceCommitmentsModalPageHandler(var AssignServiceCommitments: TestPage "Assign Service Commitments")
    begin
        AssignServiceCommitments.FieldServiceAndCalculationStartDate.SetValue(WorkDate());
        AssignServiceCommitments.First();
        AssignServiceCommitments.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure ServiceObjectAttributeValueEditorModalPageHandlerExpectErrorOnPrimary(var ServiceObjectAttributeValueEditor: TestPage "Serv. Object Attr. Values")
    begin
        ServiceObjectAttributeValueEditor.ServiceObjectAttributeValueList.First();
        asserterror ServiceObjectAttributeValueEditor.ServiceObjectAttributeValueList.Primary.SetValue(true);
    end;

    [ModalPageHandler]
    procedure ServiceObjectAttributeValueEditorModalPageHandlerTestValues(var ServiceObjectAttributeValueEditor: TestPage "Serv. Object Attr. Values")
    var
        ItemAttribute: array[2] of Record "Item Attribute";
        ItemAttributeValue: array[2] of Record "Item Attribute Value";
    begin
        ItemAttribute[1].Get(LibraryVariableStorage.DequeueInteger());
        ItemAttribute[2].Get(LibraryVariableStorage.DequeueInteger());
        ItemAttributeValue[1].Get(ItemAttribute[1].ID, LibraryVariableStorage.DequeueInteger());
        ItemAttributeValue[2].Get(ItemAttribute[2].ID, LibraryVariableStorage.DequeueInteger());

        ServiceObjectAttributeValueEditor.ServiceObjectAttributeValueList.First();
        Assert.AreEqual(ServiceObjectAttributeValueEditor.ServiceObjectAttributeValueList."Attribute Name".Value, ItemAttribute[1].Name, 'Unexpected Service Object Attribute Name');
        Assert.AreEqual(ServiceObjectAttributeValueEditor.ServiceObjectAttributeValueList.Value.Value, ItemAttributeValue[1].Value, 'Unexpected Service Object Attribute Value');
        Assert.IsFalse(ServiceObjectAttributeValueEditor.ServiceObjectAttributeValueList.Primary.AsBoolean(), 'Unexpected Service Object Attribute Primary value');
        ServiceObjectAttributeValueEditor.ServiceObjectAttributeValueList.Next();
        Assert.AreEqual(ServiceObjectAttributeValueEditor.ServiceObjectAttributeValueList."Attribute Name".Value, ItemAttribute[2].Name, 'Unexpected Service Object Attribute Name');
        Assert.AreEqual(ServiceObjectAttributeValueEditor.ServiceObjectAttributeValueList.Value.Value, ItemAttributeValue[2].Value, 'Unexpected Service Object Attribute Value');
        Assert.IsTrue(ServiceObjectAttributeValueEditor.ServiceObjectAttributeValueList.Primary.AsBoolean(), 'Unexpected Service Object Attribute Primary value');
    end;

    #endregion Handlers
}
#pragma warning restore AA0210
