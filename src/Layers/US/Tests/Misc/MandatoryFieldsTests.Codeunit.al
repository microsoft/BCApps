codeunit 134590 "Mandatory Fields Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Show Mandatory] [UI]
        IsInitialized := false;
    end;

    var
        Assert: Codeunit Assert;
        LibrarySales: Codeunit "Library - Sales";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryTemplates: Codeunit "Library - Templates";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryApplicationArea: Codeunit "Library - Application Area";
        UnexpectedShowMandatoryValueTxt: Label 'Unexpected value of ShowMandatory property.';
        UnexpectedVisibleValueTxt: Label 'Unexpected value of Visible property.';
        IsInitialized: Boolean;

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(CODEUNIT::"Mandatory Fields Tests");
        if IsInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(CODEUNIT::"Mandatory Fields Tests");

        LibraryTemplates.EnableTemplatesFeature();
        IsInitialized := true;
        LibraryTestInitialize.OnAfterTestSuiteInitialize(CODEUNIT::"Mandatory Fields Tests");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MandatoryFieldsOnItem()
    var
        ItemCard: TestPage "Item Card";
    begin
        // [FEATURE] [Item]
        Initialize();
        DeleteAllTemplates();

        ItemCard.OpenNew();
        Assert.IsTrue(ItemCard.Description.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(ItemCard."Base Unit of Measure".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(ItemCard."Gen. Prod. Posting Group".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(ItemCard."Inventory Posting Group".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        ItemCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MandatoryFieldsOnCustomer()
    var
        CustomerCard: TestPage "Customer Card";
    begin
        // [FEATURE] [Customer]
        Initialize();
        DeleteAllTemplates();

        CustomerCard.OpenNew();
        Assert.IsTrue(CustomerCard.Name.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(CustomerCard."Gen. Bus. Posting Group".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(CustomerCard."Customer Posting Group".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(CustomerCard."Payment Terms Code".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(CustomerCard."Tax Area Code".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        CustomerCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MandatoryFieldsOnVendor()
    var
        VendorCard: TestPage "Vendor Card";
    begin
        // [FEATURE] [Vendor]
        Initialize();
        DeleteAllTemplates();

        VendorCard.OpenNew();
        Assert.IsTrue(VendorCard.Name.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(VendorCard."Gen. Bus. Posting Group".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(VendorCard."Vendor Posting Group".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(VendorCard."Tax Area Code".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        VendorCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MandatoryFieldsOnSalesDocuments()
    var
        Customer: Record Customer;
        LibraryApplicationArea: Codeunit "Library - Application Area";
    begin
        // [FEATURE] [Sales]
        Initialize();
        LibraryApplicationArea.DisableApplicationAreaSetup();

        LibrarySales.DisableWarningOnCloseUnpostedDoc();
        LibrarySales.DisableWarningOnCloseUnreleasedDoc();
        LibrarySales.CreateCustomer(Customer);
        VerifyMandatoryFieldsOnSalesInvoice(Customer);
        VerifyMandatoryFieldsOnSalesOrder(Customer);
        VerifyMandatoryFieldsOnSalesReturnOrder(Customer);
        VerifyMandatoryFieldsOnSalesQuote(Customer);
        VerifyMandatoryFieldsOnSalesCreditMemo(Customer);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MandatoryFieldsOnPurchaseDocuments()
    var
        Vendor: Record Vendor;
        LibraryApplicationArea: Codeunit "Library - Application Area";
    begin
        // [FEATURE] [Purchase]
        LibraryApplicationArea.DisableApplicationAreaSetup();

        Initialize();
        LibraryPurchase.DisableWarningOnCloseUnpostedDoc();
        LibraryPurchase.DisableWarningOnCloseUnreleasedDoc();
        LibraryPurchase.CreateVendor(Vendor);
        VerifyMandatoryFieldsOnPurchaseInvoice(Vendor);
        VerifyMandatoryFieldsOnPurchaseOrder(Vendor);
        VerifyMandatoryFieldsOnPurchaseCreditMemo(Vendor);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MandatoryFieldsOnReminder()
    var
        Customer: Record Customer;
        ReminderLine: Record "Reminder Line";
        ReminderTerms: Record "Reminder Terms";
        Reminder: TestPage Reminder;
    begin
        // [FEATURE] [Sales] [Reminder]
        Initialize();
        LibrarySales.CreateCustomer(Customer);
        Reminder.OpenNew();
        Assert.IsTrue(Reminder."Customer No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(Reminder."Reminder Terms Code".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Reminder."Customer No.".SetValue(Customer."No.");
        ReminderTerms.FindFirst();
        Reminder."Reminder Terms Code".SetValue(ReminderTerms.Code);
        Reminder.ReminderLines.New();
        Assert.IsTrue(Reminder.ReminderLines.Type.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsFalse(Reminder.ReminderLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsFalse(Reminder.ReminderLines."Document Type".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsFalse(Reminder.ReminderLines."Document No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Reminder.ReminderLines.Type.SetValue(ReminderLine.Type::"Customer Ledger Entry");
        Assert.IsFalse(Reminder.ReminderLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(Reminder.ReminderLines."Document Type".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(Reminder.ReminderLines."Document No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Reminder.ReminderLines.Type.SetValue(ReminderLine.Type::"G/L Account");
        Assert.IsTrue(Reminder.ReminderLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsFalse(Reminder.ReminderLines."Document Type".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsFalse(Reminder.ReminderLines."Document No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Reminder.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MandatoryFieldsOnFinanceChargeMemo()
    var
        Customer: Record Customer;
        FinanceChargeMemoLine: Record "Finance Charge Memo Line";
        FinanceChargeTerms: Record "Finance Charge Terms";
        FinanceChargeMemo: TestPage "Finance Charge Memo";
    begin
        // [FEATURE] [Sales] [Finance Charge Memo]
        Initialize();
        LibrarySales.CreateCustomer(Customer);
        FinanceChargeMemo.OpenNew();
        Assert.IsTrue(FinanceChargeMemo."Customer No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(FinanceChargeMemo."Fin. Charge Terms Code".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        FinanceChargeMemo."Customer No.".SetValue(Customer."No.");
        FinanceChargeTerms.FindFirst();
        FinanceChargeMemo."Fin. Charge Terms Code".SetValue(FinanceChargeTerms.Code);
        FinanceChargeMemo.FinChrgMemoLines.New();
        Assert.IsTrue(FinanceChargeMemo.FinChrgMemoLines.Type.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsFalse(FinanceChargeMemo.FinChrgMemoLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsFalse(FinanceChargeMemo.FinChrgMemoLines."Document Type".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsFalse(FinanceChargeMemo.FinChrgMemoLines."Document No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        FinanceChargeMemo.FinChrgMemoLines.Type.SetValue(FinanceChargeMemoLine.Type::"Customer Ledger Entry");
        Assert.IsFalse(FinanceChargeMemo.FinChrgMemoLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(FinanceChargeMemo.FinChrgMemoLines."Document Type".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(FinanceChargeMemo.FinChrgMemoLines."Document No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        FinanceChargeMemo.FinChrgMemoLines.Type.SetValue(FinanceChargeMemoLine.Type::"G/L Account");
        Assert.IsTrue(FinanceChargeMemo.FinChrgMemoLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsFalse(FinanceChargeMemo.FinChrgMemoLines."Document Type".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsFalse(FinanceChargeMemo.FinChrgMemoLines."Document No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        FinanceChargeMemo.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MandatoryFieldsOnCompanyInformation()
    var
        CompanyInformation: TestPage "Company Information";
    begin
        // [FEATURE] [Company Information]
        Initialize();
        CompanyInformation.OpenEdit();
        Assert.IsTrue(CompanyInformation.Name.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(CompanyInformation.Address.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(CompanyInformation."Post Code".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(CompanyInformation.City.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(CompanyInformation."Country/Region Code".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(CompanyInformation."Bank Name".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(CompanyInformation."Bank Branch No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(CompanyInformation."Bank Account No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(CompanyInformation.IBAN.ShowMandatory(), UnexpectedShowMandatoryValueTxt);

        // if you set Bank Branch No. and Bank Account No., IBAN is no longer mandatory
        CompanyInformation."Bank Branch No.".SetValue('0123');
        CompanyInformation."Bank Account No.".SetValue('3176000000');
        Assert.IsFalse(CompanyInformation.IBAN.ShowMandatory(), UnexpectedShowMandatoryValueTxt);

        // if you set IBAN, Bank Branch No. and Bank Account No. are no longer mandatory
        CompanyInformation."Bank Branch No.".SetValue('');
        CompanyInformation."Bank Account No.".SetValue('');
        CompanyInformation.IBAN.SetValue('DK44 0123 3176 0000 00');
        Assert.IsFalse(CompanyInformation."Bank Branch No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsFalse(CompanyInformation."Bank Account No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        CompanyInformation.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MandatorySalesTaxFieldOnItem()
    var
        ItemCard: TestPage "Item Card";
    begin
        // [FEATURE] [Sales Tax] [Item]
        // [SCENARIO 161104] "VAT Prod. Posting Group" on Item Card should be invisible while Sales Tax is enabled
        Initialize();
        DeleteAllTemplates();
        // [GIVEN] Sales Tax enabled
        LibraryApplicationArea.EnableSalesTaxSetup();
        // [GIVEN] "VAT in Use" is 'No'
        SetVATInUse(false);
        // [WHEN] Open Item Card
        ItemCard.OpenNew();
        // [THEN] "VAT Prod. Posting Group" is invisible
        Assert.IsFalse(ItemCard."VAT Prod. Posting Group".Visible(), UnexpectedVisibleValueTxt);
        // [THEN] "Tax Group Code" is not marked as mandatory
        Assert.IsFalse(ItemCard."Tax Group Code".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        ItemCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MandatoryVATFieldOnItem()
    var
        ItemCard: TestPage "Item Card";
    begin
        // [FEATURE] [VAT In Use] [Item]
        // [SCENARIO 161104] "VAT Prod. Posting Group" is visible and marked as mandatory on Item Card while "VAT in Use" is 'Yes'
        Initialize();
        DeleteAllTemplates();
        // [GIVEN] "VAT in Use" is 'Yes'
        SetVATInUse(true);
        // [WHEN] Open Item Card
        ItemCard.OpenNew();
        // [THEN] "VAT Prod. Posting Group" is visible and marked as mandatory
        Assert.IsTrue(ItemCard."VAT Prod. Posting Group".Visible(), UnexpectedVisibleValueTxt);
        Assert.IsTrue(ItemCard."VAT Prod. Posting Group".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        ItemCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MandatorySalesTaxFieldOnCustomer()
    var
        CustomerCard: TestPage "Customer Card";
    begin
        // [FEATURE] [Sales Tax] [Customer]
        // [SCENARIO 161104] "VAT Bus. Posting Group" on Customer Card should be invisible while Sales Tax is enabled
        Initialize();
        DeleteAllTemplates();
        // [GIVEN] Sales Tax is enabled
        LibraryApplicationArea.EnableSalesTaxSetup();
        // [GIVEN] "VAT in Use" is 'No'
        SetVATInUse(false);
        // [WHEN] Open Customer Card
        CustomerCard.OpenNew();
        // [THEN] "VAT Bus. Posting Group" is invisible
        Assert.IsFalse(CustomerCard."VAT Bus. Posting Group".Visible(), UnexpectedVisibleValueTxt);
        // [THEN] "Tax Area Code" is marked as mandatory
        Assert.IsTrue(CustomerCard."Tax Area Code".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        // [THEN] "Tax Liable" is visible
        Assert.IsTrue(CustomerCard."Tax Liable".Visible(), UnexpectedVisibleValueTxt);
        CustomerCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MandatoryVATFieldOnCustomer()
    var
        CustomerCard: TestPage "Customer Card";
    begin
        // [FEATURE] [VAT In Use] [Customer]
        // [SCENARIO 161104] "VAT Bus. Posting Group" is visible and not marked as mandatory on Customer Card while "VAT in Use" is 'Yes'
        Initialize();
        DeleteAllTemplates();
        // [GIVEN] "VAT in Use" is 'Yes'
        SetVATInUse(true);
        // [WHEN] Open Customer Card
        CustomerCard.OpenNew();
        // [THEN] "VAT Bus. Posting Group" is visible and not marked as mandatory
        Assert.IsTrue(CustomerCard."VAT Bus. Posting Group".Visible(), UnexpectedVisibleValueTxt);
        Assert.IsFalse(CustomerCard."VAT Bus. Posting Group".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        CustomerCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MandatorySalesTaxFieldOnVendor()
    var
        VendorCard: TestPage "Vendor Card";
    begin
        // [FEATURE] [Sales Tax] [Vendor]
        // [SCENARIO 161104] "VAT Bus. Posting Group" on Vendor Card should be invisible while Sales Tax is enabled
        Initialize();
        DeleteAllTemplates();
        // [GIVEN] Sales Tax is enabled
        LibraryApplicationArea.EnableSalesTaxSetup();
        // [GIVEN] "VAT in Use" is 'No'
        SetVATInUse(false);
        // [WHEN] Open Vendor Card
        VendorCard.OpenNew();
        // [THEN] "VAT Bus. Posting Group" is invisible
        Assert.IsFalse(VendorCard."VAT Bus. Posting Group".Visible(), UnexpectedVisibleValueTxt);
        // [THEN] "Tax Area Code" is marked as mandatory
        Assert.IsTrue(VendorCard."Tax Area Code".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        // [THEN] "Tax Liable" is visible
        Assert.IsTrue(VendorCard."Tax Liable".Visible(), UnexpectedVisibleValueTxt);
        VendorCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MandatoryVATFieldOnVendor()
    var
        VendorCard: TestPage "Vendor Card";
    begin
        // [FEATURE] [VAT In Use] [Vendor]
        // [SCENARIO 161104] "VAT Bus. Posting Group" is visible and not marked as mandatory on Vendor Card while  while "VAT in Use" is 'Yes'
        Initialize();
        DeleteAllTemplates();
        // [GIVEN] "VAT in Use" is 'Yes'
        SetVATInUse(true);
        // [WHEN] Open Vendor Card
        VendorCard.OpenNew();
        // [THEN] "VAT Bus. Posting Group" is visible and not marked as mandatory
        Assert.IsTrue(VendorCard."VAT Bus. Posting Group".Visible(), UnexpectedVisibleValueTxt);
        Assert.IsFalse(VendorCard."VAT Bus. Posting Group".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        VendorCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ItemTemplateVATPostingGroupHiddenWithoutVAT()
    var
        ItemTemplCard: TestPage "Item Templ. Card";
    begin
        // [FEATURE] [AI test 0.3] [VAT In Use] [Item Template]
        // [SCENARIO] VAT posting group is hidden on an item template when VAT is not in use
        Initialize();

        // [GIVEN] No item templates exist and VAT is not in use
        DeleteAllTemplates();
        SetVATInUse(false);

        // [WHEN] A new item template is opened
        ItemTemplCard.OpenNew();

        // [THEN] The VAT product posting group is hidden
        Assert.IsFalse(ItemTemplCard."VAT Prod. Posting Group".Visible(), UnexpectedVisibleValueTxt);
        ItemTemplCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ItemTemplateVATPriceHiddenWithoutVAT()
    var
        ItemTemplCard: TestPage "Item Templ. Card";
    begin
        // [FEATURE] [AI test 0.3] [VAT In Use] [Item Template]
        // [SCENARIO] Price including VAT is hidden on an item template when VAT is not in use
        Initialize();

        // [GIVEN] No item templates exist and VAT is not in use
        DeleteAllTemplates();
        SetVATInUse(false);

        // [WHEN] A new item template is opened
        ItemTemplCard.OpenNew();

        // [THEN] Price including VAT is hidden
        Assert.IsFalse(ItemTemplCard."Price Includes VAT".Visible(), UnexpectedVisibleValueTxt);
        ItemTemplCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ItemTemplateVATNotMandatoryWithoutVAT()
    var
        ItemTemplCard: TestPage "Item Templ. Card";
    begin
        // [FEATURE] [AI test 0.3] [VAT In Use] [Item Template]
        // [SCENARIO] VAT posting group is not mandatory on an item template when VAT is not in use
        Initialize();

        // [GIVEN] No item templates exist and VAT is not in use
        DeleteAllTemplates();
        SetVATInUse(false);

        // [WHEN] A new item template is opened
        ItemTemplCard.OpenNew();

        // [THEN] The irrelevant VAT product posting group is not mandatory
        Assert.IsFalse(ItemTemplCard."VAT Prod. Posting Group".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        ItemTemplCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure GLAccountVATBusGroupHiddenWithoutVAT()
    var
        GLAccountCard: TestPage "G/L Account Card";
    begin
        // [FEATURE] [AI test 0.3] [VAT In Use] [G/L Account]
        // [SCENARIO] VAT business posting group is hidden on a G/L account when VAT is not in use
        Initialize();

        // [GIVEN] VAT is not in use
        SetVATInUse(false);

        // [WHEN] A new G/L account is opened
        GLAccountCard.OpenNew();

        // [THEN] The VAT business posting group is hidden
        Assert.IsFalse(GLAccountCard."VAT Bus. Posting Group".Visible(), UnexpectedVisibleValueTxt);
        GLAccountCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure GLAccountVATProdGroupHiddenWithoutVAT()
    var
        GLAccountCard: TestPage "G/L Account Card";
    begin
        // [FEATURE] [AI test 0.3] [VAT In Use] [G/L Account]
        // [SCENARIO] VAT product posting group is hidden on a G/L account when VAT is not in use
        Initialize();

        // [GIVEN] VAT is not in use
        SetVATInUse(false);

        // [WHEN] A new G/L account is opened
        GLAccountCard.OpenNew();

        // [THEN] The VAT product posting group is hidden
        Assert.IsFalse(GLAccountCard."VAT Prod. Posting Group".Visible(), UnexpectedVisibleValueTxt);
        GLAccountCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CustomerTemplateVATGroupHiddenWithoutVAT()
    var
        CustomerTemplCard: TestPage "Customer Templ. Card";
    begin
        // [FEATURE] [AI test 0.3] [VAT In Use] [Customer Template]
        // [SCENARIO] VAT posting group is hidden on a customer template when VAT is not in use
        Initialize();

        // [GIVEN] No customer templates exist and VAT is not in use, independently of the VAT application area
        LibraryApplicationArea.EnableVATSetup();
        DeleteAllTemplates();
        SetVATInUse(false);

        // [WHEN] A new customer template is opened
        CustomerTemplCard.OpenNew();

        // [THEN] The VAT business posting group is hidden
        Assert.IsFalse(CustomerTemplCard."VAT Bus. Posting Group".Visible(), UnexpectedVisibleValueTxt);
        CustomerTemplCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CustomerTemplateVATPriceHiddenWithoutVAT()
    var
        CustomerTemplCard: TestPage "Customer Templ. Card";
    begin
        // [FEATURE] [AI test 0.3] [VAT In Use] [Customer Template]
        // [SCENARIO] Prices including VAT is hidden on a customer template when VAT is not in use
        Initialize();

        // [GIVEN] No customer templates exist and VAT is not in use, independently of the VAT application area
        LibraryApplicationArea.EnableVATSetup();
        DeleteAllTemplates();
        SetVATInUse(false);

        // [WHEN] A new customer template is opened
        CustomerTemplCard.OpenNew();

        // [THEN] Prices including VAT is hidden
        Assert.IsFalse(CustomerTemplCard."Prices Including VAT".Visible(), UnexpectedVisibleValueTxt);
        CustomerTemplCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CustomerTemplateEUValidationHiddenWithoutVAT()
    var
        CustomerTemplCard: TestPage "Customer Templ. Card";
    begin
        // [FEATURE] [AI test 0.3] [VAT In Use] [Customer Template]
        // [SCENARIO] EU VAT validation is hidden on a customer template when VAT is not in use
        Initialize();

        // [GIVEN] No customer templates exist and VAT is not in use
        DeleteAllTemplates();
        SetVATInUse(false);

        // [WHEN] A new customer template is opened
        CustomerTemplCard.OpenNew();

        // [THEN] EU VAT registration validation is hidden
        Assert.IsFalse(CustomerTemplCard."Validate EU Vat Reg. No.".Visible(), UnexpectedVisibleValueTxt);
        CustomerTemplCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTemplateVATGroupHiddenWithoutVAT()
    var
        VendorTemplCard: TestPage "Vendor Templ. Card";
    begin
        // [FEATURE] [AI test 0.3] [VAT In Use] [Vendor Template]
        // [SCENARIO] VAT posting group is hidden on a vendor template when VAT is not in use
        Initialize();

        // [GIVEN] No vendor templates exist and VAT is not in use
        DeleteAllTemplates();
        SetVATInUse(false);

        // [WHEN] A new vendor template is opened
        VendorTemplCard.OpenNew();

        // [THEN] The VAT business posting group is hidden
        Assert.IsFalse(VendorTemplCard."VAT Bus. Posting Group".Visible(), UnexpectedVisibleValueTxt);
        VendorTemplCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTemplateVATPriceHiddenWithoutVAT()
    var
        VendorTemplCard: TestPage "Vendor Templ. Card";
    begin
        // [FEATURE] [AI test 0.3] [VAT In Use] [Vendor Template]
        // [SCENARIO] Prices including VAT is hidden on a vendor template when VAT is not in use
        Initialize();

        // [GIVEN] No vendor templates exist and VAT is not in use
        DeleteAllTemplates();
        SetVATInUse(false);

        // [WHEN] A new vendor template is opened
        VendorTemplCard.OpenNew();

        // [THEN] Prices including VAT is hidden
        Assert.IsFalse(VendorTemplCard."Prices Including VAT".Visible(), UnexpectedVisibleValueTxt);
        VendorTemplCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTemplateEUValidationHiddenWithoutVAT()
    var
        VendorTemplCard: TestPage "Vendor Templ. Card";
    begin
        // [FEATURE] [AI test 0.3] [VAT In Use] [Vendor Template]
        // [SCENARIO] EU VAT validation is hidden on a vendor template when VAT is not in use
        Initialize();

        // [GIVEN] No vendor templates exist and VAT is not in use
        DeleteAllTemplates();
        SetVATInUse(false);

        // [WHEN] A new vendor template is opened
        VendorTemplCard.OpenNew();

        // [THEN] EU VAT registration validation is hidden
        Assert.IsFalse(VendorTemplCard."Validate EU Vat Reg. No.".Visible(), UnexpectedVisibleValueTxt);
        VendorTemplCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ResourceVATGroupHiddenWithoutVAT()
    var
        ResourceCard: TestPage "Resource Card";
    begin
        // [FEATURE] [AI test 0.3] [VAT In Use] [Resource]
        // [SCENARIO] VAT posting group is hidden on a resource when VAT is not in use
        Initialize();

        // [GIVEN] VAT is not in use
        SetVATInUse(false);

        // [WHEN] A new resource is opened
        ResourceCard.OpenNew();

        // [THEN] The VAT product posting group is hidden
        Assert.IsFalse(ResourceCard."VAT Prod. Posting Group".Visible(), UnexpectedVisibleValueTxt);
        ResourceCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ItemTemplateVATControlsVisibleWithVAT()
    var
        ItemTemplCard: TestPage "Item Templ. Card";
    begin
        // [FEATURE] [AI test 0.3] [VAT In Use] [Item Template]
        // [SCENARIO] VAT controls remain available on an item template when VAT is in use
        Initialize();

        // [GIVEN] No item templates exist and VAT is in use
        DeleteAllTemplates();
        SetVATInUse(true);

        // [WHEN] A new item template is opened
        ItemTemplCard.OpenNew();

        // [THEN] VAT controls are visible and the VAT posting group is mandatory
        VerifyItemTemplateVATControls(ItemTemplCard, true);
        ItemTemplCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure GLAccountVATControlsVisibleWithVAT()
    var
        GLAccountCard: TestPage "G/L Account Card";
    begin
        // [FEATURE] [AI test 0.3] [VAT In Use] [G/L Account]
        // [SCENARIO] VAT controls remain available on a G/L account when VAT is in use
        Initialize();

        // [GIVEN] VAT is in use
        SetVATInUse(true);

        // [WHEN] A new G/L account is opened
        GLAccountCard.OpenNew();

        // [THEN] Both VAT posting groups are visible
        VerifyGLAccountVATControls(GLAccountCard, true);
        GLAccountCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CustomerTemplateVATControlsVisibleWithVAT()
    var
        CustomerTemplCard: TestPage "Customer Templ. Card";
    begin
        // [FEATURE] [AI test 0.3] [VAT In Use] [Customer Template]
        // [SCENARIO] VAT controls remain available on a customer template when VAT is in use
        Initialize();

        // [GIVEN] No customer templates exist and VAT is in use
        LibraryApplicationArea.EnableVATSetup();
        DeleteAllTemplates();
        SetVATInUse(true);

        // [WHEN] A new customer template is opened
        CustomerTemplCard.OpenNew();

        // [THEN] All VAT controls are visible
        VerifyCustomerTemplateVATControls(CustomerTemplCard);
        CustomerTemplCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTemplateVATControlsVisibleWithVAT()
    var
        VendorTemplCard: TestPage "Vendor Templ. Card";
    begin
        // [FEATURE] [AI test 0.3] [VAT In Use] [Vendor Template]
        // [SCENARIO] VAT controls remain available on a vendor template when VAT is in use
        Initialize();

        // [GIVEN] No vendor templates exist and VAT is in use
        DeleteAllTemplates();
        SetVATInUse(true);

        // [WHEN] A new vendor template is opened
        VendorTemplCard.OpenNew();

        // [THEN] All VAT controls are visible
        VerifyVendorTemplateVATControls(VendorTemplCard, true);
        VendorTemplCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ResourceVATGroupVisibleWithVAT()
    var
        ResourceCard: TestPage "Resource Card";
    begin
        // [FEATURE] [AI test 0.3] [VAT In Use] [Resource]
        // [SCENARIO] VAT posting group remains available on a resource when VAT is in use
        Initialize();

        // [GIVEN] VAT is in use
        SetVATInUse(true);

        // [WHEN] A new resource is opened
        ResourceCard.OpenNew();

        // [THEN] The VAT product posting group is visible
        Assert.IsTrue(ResourceCard."VAT Prod. Posting Group".Visible(), UnexpectedVisibleValueTxt);
        ResourceCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TemplateTaxControlsUnchangedWithoutVAT()
    var
        ItemTemplCard: TestPage "Item Templ. Card";
    begin
        // [FEATURE] [AI test 0.3] [Sales Tax] [Item Template]
        // [SCENARIO] Sales tax remains available on an item template when VAT is not in use
        Initialize();

        // [GIVEN] No item templates exist and VAT is not in use
        DeleteAllTemplates();
        SetVATInUse(false);

        // [WHEN] A new item template is opened
        ItemTemplCard.OpenNew();

        // [THEN] Tax Group Code remains visible
        Assert.IsTrue(ItemTemplCard."Tax Group Code".Visible(), UnexpectedVisibleValueTxt);
        ItemTemplCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TemplateTaxControlsUnchangedWithVAT()
    var
        ItemTemplCard: TestPage "Item Templ. Card";
    begin
        // [FEATURE] [AI test 0.3] [Sales Tax] [Item Template]
        // [SCENARIO] Sales tax remains available on an item template when VAT is in use
        Initialize();

        // [GIVEN] No item templates exist and VAT is in use
        DeleteAllTemplates();
        SetVATInUse(true);

        // [WHEN] A new item template is opened
        ItemTemplCard.OpenNew();

        // [THEN] Tax Group Code remains visible
        Assert.IsTrue(ItemTemplCard."Tax Group Code".Visible(), UnexpectedVisibleValueTxt);
        ItemTemplCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesTaxControlsUnchangedWithoutVAT()
    var
        GLAccountCard: TestPage "G/L Account Card";
        ResourceCard: TestPage "Resource Card";
    begin
        // [FEATURE] [AI test 0.3] [Sales Tax]
        // [SCENARIO] Sales tax fields remain available on master data when VAT is not in use
        Initialize();

        // [GIVEN] VAT is not in use
        SetVATInUse(false);

        // [WHEN] The G/L account and resource cards are opened
        GLAccountCard.OpenNew();
        ResourceCard.OpenNew();

        // [THEN] Tax Group Code remains visible on both pages
        VerifySalesTaxControls(GLAccountCard, ResourceCard);
        ResourceCard.Close();
        GLAccountCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesTaxControlsUnchangedWithVAT()
    var
        GLAccountCard: TestPage "G/L Account Card";
        ResourceCard: TestPage "Resource Card";
    begin
        // [FEATURE] [AI test 0.3] [Sales Tax]
        // [SCENARIO] Sales tax fields remain available on master data when VAT is in use
        Initialize();

        // [GIVEN] VAT is in use
        SetVATInUse(true);

        // [WHEN] The G/L account and resource cards are opened
        GLAccountCard.OpenNew();
        ResourceCard.OpenNew();

        // [THEN] Tax Group Code remains visible on both pages
        VerifySalesTaxControls(GLAccountCard, ResourceCard);
        ResourceCard.Close();
        GLAccountCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ItemTemplateVATHiddenInSalesTax()
    var
        ItemTemplCard: TestPage "Item Templ. Card";
    begin
        // [FEATURE] [AI test 0.3] [Sales Tax] [Item Template]
        // [SCENARIO] VAT controls are hidden on an item template in a Sales Tax company
        Initialize();

        // [GIVEN] Sales Tax is enabled, no templates exist, and VAT is not in use
        LibraryApplicationArea.EnableSalesTaxSetup();
        DeleteAllTemplates();
        SetVATInUse(false);

        // [WHEN] A new item template is opened
        ItemTemplCard.OpenNew();

        // [THEN] VAT controls are hidden while Tax Group Code is visible
        VerifyItemTemplateVATControls(ItemTemplCard, false);
        Assert.IsTrue(ItemTemplCard."Tax Group Code".Visible(), UnexpectedVisibleValueTxt);
        ItemTemplCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure GLAccountVATHiddenInSalesTax()
    var
        GLAccountCard: TestPage "G/L Account Card";
    begin
        // [FEATURE] [AI test 0.3] [Sales Tax] [G/L Account]
        // [SCENARIO] VAT controls are hidden on a G/L account in a Sales Tax company
        Initialize();

        // [GIVEN] Sales Tax is enabled and VAT is not in use
        LibraryApplicationArea.EnableSalesTaxSetup();
        SetVATInUse(false);

        // [WHEN] A new G/L account is opened
        GLAccountCard.OpenNew();

        // [THEN] VAT controls are hidden while Tax Group Code is visible
        VerifyGLAccountVATControls(GLAccountCard, false);
        Assert.IsTrue(GLAccountCard."Tax Group Code".Visible(), UnexpectedVisibleValueTxt);
        GLAccountCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CustomerTemplateVATHiddenInSalesTax()
    var
        CustomerTemplCard: TestPage "Customer Templ. Card";
    begin
        // [FEATURE] [AI test 0.3] [Sales Tax] [Customer Template]
        // [SCENARIO] VAT controls are hidden on a customer template in a Sales Tax company
        Initialize();

        // [GIVEN] Sales Tax is enabled, no templates exist, and VAT is not in use
        LibraryApplicationArea.EnableSalesTaxSetup();
        DeleteAllTemplates();
        SetVATInUse(false);

        // [WHEN] A new customer template is opened
        CustomerTemplCard.OpenNew();

        // [THEN] VAT controls are hidden (prices including VAT is separately disabled by its application area)
        VerifyCustomerTemplateSalesTaxControls(CustomerTemplCard);
        CustomerTemplCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTemplateVATHiddenInSalesTax()
    var
        VendorTemplCard: TestPage "Vendor Templ. Card";
    begin
        // [FEATURE] [AI test 0.3] [Sales Tax] [Vendor Template]
        // [SCENARIO] VAT controls are hidden on a vendor template in a Sales Tax company
        Initialize();

        // [GIVEN] Sales Tax is enabled, no templates exist, and VAT is not in use
        LibraryApplicationArea.EnableSalesTaxSetup();
        DeleteAllTemplates();
        SetVATInUse(false);

        // [WHEN] A new vendor template is opened
        VendorTemplCard.OpenNew();

        // [THEN] VAT controls are hidden
        VerifyVendorTemplateVATControls(VendorTemplCard, false);
        VendorTemplCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ResourceVATHiddenInSalesTax()
    var
        ResourceCard: TestPage "Resource Card";
    begin
        // [FEATURE] [AI test 0.3] [Sales Tax] [Resource]
        // [SCENARIO] VAT controls are hidden on a resource in a Sales Tax company
        Initialize();

        // [GIVEN] Sales Tax is enabled and VAT is not in use
        LibraryApplicationArea.EnableSalesTaxSetup();
        SetVATInUse(false);

        // [WHEN] A new resource is opened
        ResourceCard.OpenNew();

        // [THEN] The VAT posting group is hidden while Tax Group Code is visible
        VerifyResourceSalesTaxControls(ResourceCard);
        ResourceCard.Close();
    end;

    local procedure VerifyItemTemplateVATControls(var ItemTemplCard: TestPage "Item Templ. Card"; VATInUse: Boolean)
    begin
        Assert.AreEqual(VATInUse, ItemTemplCard."VAT Prod. Posting Group".Visible(), UnexpectedVisibleValueTxt);
        Assert.AreEqual(VATInUse, ItemTemplCard."VAT Prod. Posting Group".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.AreEqual(VATInUse, ItemTemplCard."Price Includes VAT".Visible(), UnexpectedVisibleValueTxt);
    end;

    local procedure VerifyGLAccountVATControls(var GLAccountCard: TestPage "G/L Account Card"; VATInUse: Boolean)
    begin
        Assert.AreEqual(VATInUse, GLAccountCard."VAT Bus. Posting Group".Visible(), UnexpectedVisibleValueTxt);
        Assert.AreEqual(VATInUse, GLAccountCard."VAT Prod. Posting Group".Visible(), UnexpectedVisibleValueTxt);
    end;

    local procedure VerifyCustomerTemplateVATControls(var CustomerTemplCard: TestPage "Customer Templ. Card")
    begin
        Assert.IsTrue(CustomerTemplCard."VAT Bus. Posting Group".Visible(), UnexpectedVisibleValueTxt);
        Assert.IsTrue(CustomerTemplCard."Prices Including VAT".Visible(), UnexpectedVisibleValueTxt);
        Assert.IsTrue(CustomerTemplCard."Validate EU Vat Reg. No.".Visible(), UnexpectedVisibleValueTxt);
    end;

    local procedure VerifyCustomerTemplateSalesTaxControls(var CustomerTemplCard: TestPage "Customer Templ. Card")
    begin
        Assert.IsFalse(CustomerTemplCard."VAT Bus. Posting Group".Visible(), UnexpectedVisibleValueTxt);
        Assert.IsFalse(CustomerTemplCard."Validate EU Vat Reg. No.".Visible(), UnexpectedVisibleValueTxt);
    end;

    local procedure VerifyVendorTemplateVATControls(var VendorTemplCard: TestPage "Vendor Templ. Card"; VATInUse: Boolean)
    begin
        Assert.AreEqual(VATInUse, VendorTemplCard."VAT Bus. Posting Group".Visible(), UnexpectedVisibleValueTxt);
        Assert.AreEqual(VATInUse, VendorTemplCard."Prices Including VAT".Visible(), UnexpectedVisibleValueTxt);
        Assert.AreEqual(VATInUse, VendorTemplCard."Validate EU Vat Reg. No.".Visible(), UnexpectedVisibleValueTxt);
    end;

    local procedure VerifySalesTaxControls(var GLAccountCard: TestPage "G/L Account Card"; var ResourceCard: TestPage "Resource Card")
    begin
        Assert.IsTrue(GLAccountCard."Tax Group Code".Visible(), UnexpectedVisibleValueTxt);
        Assert.IsTrue(ResourceCard."Tax Group Code".Visible(), UnexpectedVisibleValueTxt);
    end;

    local procedure VerifyResourceSalesTaxControls(var ResourceCard: TestPage "Resource Card")
    begin
        Assert.IsFalse(ResourceCard."VAT Prod. Posting Group".Visible(), UnexpectedVisibleValueTxt);
        Assert.IsTrue(ResourceCard."Tax Group Code".Visible(), UnexpectedVisibleValueTxt);
    end;

    local procedure VerifyMandatoryFieldsOnSalesInvoice(Customer: Record Customer)
    var
        SalesLine: Record "Sales Line";
        SalesInvoice: TestPage "Sales Invoice";
    begin
        SetExternalDocNoMandatory(true);
        SalesInvoice.OpenNew();
        Assert.IsTrue(SalesInvoice."Sell-to Customer Name".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(SalesInvoice."External Document No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesInvoice."Sell-to Customer Name".SetValue(Customer."No.");
        SalesInvoice.SalesLines.New();
        Assert.AreEqual(false, SalesInvoice.SalesLines.Quantity.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsFalse(SalesInvoice.SalesLines."Unit Price".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesInvoice.SalesLines.Type.SetValue(SalesLine.Type::Item);
        Assert.IsTrue(SalesInvoice.SalesLines.Description.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesInvoice.SalesLines."No.".SetValue(LibraryInventory.CreateItemNo());
        Assert.IsTrue(SalesInvoice.SalesLines.Quantity.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(SalesInvoice.SalesLines."Unit Price".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(SalesInvoice.SalesLines."Tax Group Code".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesInvoice.SalesLines.FilteredTypeField.SetValue(SalesLine.Type::Item);
        Assert.IsTrue(SalesInvoice.SalesLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesInvoice.SalesLines.FilteredTypeField.SetValue(SalesLine.FormatTypeAsText());
        Assert.IsFalse(SalesInvoice.SalesLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesInvoice.Close();

        // verify that external document number is not mandatory if you specify so in the setup
        SetExternalDocNoMandatory(false);
        SalesInvoice.OpenNew();
        Assert.IsFalse(SalesInvoice."External Document No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesInvoice.Close();
    end;

    local procedure VerifyMandatoryFieldsOnSalesOrder(Customer: Record Customer)
    var
        SalesLine: Record "Sales Line";
        SalesOrder: TestPage "Sales Order";
    begin
        SetExternalDocNoMandatory(true);
        SalesOrder.OpenNew();
        Assert.IsTrue(SalesOrder."Sell-to Customer Name".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(SalesOrder."External Document No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesOrder."Sell-to Customer Name".SetValue(Customer."No.");
        SalesOrder.SalesLines.New();
        Assert.IsFalse(SalesOrder.SalesLines.Quantity.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsFalse(SalesOrder.SalesLines."Unit Price".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesOrder.SalesLines.Type.SetValue(SalesLine.Type::Item);
        Assert.IsTrue(SalesOrder.SalesLines.Description.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesOrder.SalesLines."No.".SetValue(LibraryInventory.CreateItemNo());
        Assert.IsTrue(SalesOrder.SalesLines.Quantity.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(SalesOrder.SalesLines."Unit Price".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(SalesOrder.SalesLines."Tax Group Code".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesOrder.SalesLines.FilteredTypeField.SetValue(SalesLine.Type::Item);
        Assert.IsTrue(SalesOrder.SalesLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesOrder.SalesLines.FilteredTypeField.SetValue(SalesLine.FormatTypeAsText());
        Assert.IsFalse(SalesOrder.SalesLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesOrder.Close();

        // verify that external document number is not mandatory if you specify so in the setup
        SetExternalDocNoMandatory(false);
        SalesOrder.OpenNew();
        Assert.IsFalse(SalesOrder."External Document No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesOrder.Close();
    end;

    local procedure VerifyMandatoryFieldsOnSalesReturnOrder(Customer: Record Customer)
    var
        SalesLine: Record "Sales Line";
        SalesReturnOrder: TestPage "Sales Return Order";
    begin
        SalesReturnOrder.OpenNew();
        Assert.IsTrue(SalesReturnOrder."Sell-to Customer Name".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesReturnOrder."Sell-to Customer Name".SetValue(Customer."No.");
        SalesReturnOrder.SalesLines.New();
        Assert.IsFalse(SalesReturnOrder.SalesLines.Quantity.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsFalse(SalesReturnOrder.SalesLines."Unit Price".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesReturnOrder.SalesLines.Type.SetValue(SalesLine.Type::Item);
        Assert.IsTrue(SalesReturnOrder.SalesLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesReturnOrder.SalesLines."No.".SetValue(LibraryInventory.CreateItemNo());
        Assert.IsTrue(SalesReturnOrder.SalesLines.Quantity.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(SalesReturnOrder.SalesLines."Unit Price".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(SalesReturnOrder.SalesLines."Tax Group Code".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesReturnOrder.Close();
    end;

    local procedure VerifyMandatoryFieldsOnSalesQuote(Customer: Record Customer)
    var
        SalesLine: Record "Sales Line";
        SalesQuote: TestPage "Sales Quote";
    begin
        SalesQuote.OpenNew();
        Assert.IsTrue(SalesQuote."Sell-to Customer Name".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesQuote."Sell-to Customer Name".SetValue(Customer.Name);
        SalesQuote.SalesLines.New();
        Assert.IsFalse(SalesQuote.SalesLines.Quantity.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsFalse(SalesQuote.SalesLines."Unit Price".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesQuote.SalesLines.Type.SetValue(SalesLine.Type::Item);
        Assert.IsTrue(SalesQuote.SalesLines.Description.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesQuote.SalesLines."No.".SetValue(LibraryInventory.CreateItemNo());
        Assert.IsTrue(SalesQuote.SalesLines.Quantity.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(SalesQuote.SalesLines."Unit Price".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(SalesQuote.SalesLines."Tax Group Code".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesQuote.SalesLines.FilteredTypeField.SetValue(SalesLine.Type::Item);
        Assert.IsTrue(SalesQuote.SalesLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesQuote.SalesLines.FilteredTypeField.SetValue(SalesLine.FormatTypeAsText());
        Assert.IsFalse(SalesQuote.SalesLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesQuote.Close();
    end;

    local procedure VerifyMandatoryFieldsOnSalesCreditMemo(Customer: Record Customer)
    var
        SalesLine: Record "Sales Line";
        SalesCreditMemo: TestPage "Sales Credit Memo";
    begin
        SetExternalDocNoMandatory(true);
        SalesCreditMemo.OpenNew();
        Assert.AreEqual(true, SalesCreditMemo."Sell-to Customer Name".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesCreditMemo."Sell-to Customer Name".SetValue(Customer."No.");
        SalesCreditMemo.SalesLines.New();
        Assert.IsFalse(SalesCreditMemo.SalesLines.Quantity.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsFalse(SalesCreditMemo.SalesLines."Unit Price".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesCreditMemo.SalesLines.Type.SetValue(SalesLine.Type::Item);
        Assert.IsTrue(SalesCreditMemo.SalesLines.Description.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesCreditMemo.SalesLines."No.".SetValue(LibraryInventory.CreateItemNo());
        Assert.IsTrue(SalesCreditMemo.SalesLines.Quantity.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(SalesCreditMemo.SalesLines."Unit Price".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(SalesCreditMemo.SalesLines."Tax Group Code".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesCreditMemo.SalesLines.FilteredTypeField.SetValue(SalesLine.Type::Item);
        Assert.IsTrue(SalesCreditMemo.SalesLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesCreditMemo.SalesLines.FilteredTypeField.SetValue(SalesLine.FormatTypeAsText());
        Assert.IsFalse(SalesCreditMemo.SalesLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesCreditMemo.Close();

        // verify that external document number is not mandatory if you specify so in the setup
        SetExternalDocNoMandatory(false);
        SalesCreditMemo.OpenNew();
        Assert.IsFalse(SalesCreditMemo."External Document No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        SalesCreditMemo.Close();
    end;

    local procedure VerifyMandatoryFieldsOnPurchaseInvoice(Vendor: Record Vendor)
    var
        PurchaseLine: Record "Purchase Line";
        PurchaseInvoice: TestPage "Purchase Invoice";
    begin
        SetVendorInvoiceNoMandatory(true);
        PurchaseInvoice.OpenNew();
        Assert.IsTrue(PurchaseInvoice."Buy-from Vendor Name".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(PurchaseInvoice."Vendor Invoice No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        PurchaseInvoice."Buy-from Vendor Name".SetValue(Vendor.Name);
        PurchaseInvoice.PurchLines.New();
        Assert.IsFalse(PurchaseInvoice.PurchLines.Quantity.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsFalse(PurchaseInvoice.PurchLines."Direct Unit Cost".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        PurchaseInvoice.PurchLines.Type.SetValue(PurchaseLine.Type::Item);
        Assert.IsTrue(PurchaseInvoice.PurchLines.Description.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        PurchaseInvoice.PurchLines."No.".SetValue(LibraryInventory.CreateItemNo());
        Assert.IsTrue(PurchaseInvoice.PurchLines.Quantity.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(PurchaseInvoice.PurchLines."Direct Unit Cost".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.AreEqual(Vendor."Tax Area Code" <> '',
            PurchaseInvoice.PurchLines."Tax Group Code".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        PurchaseInvoice.PurchLines.FilteredTypeField.SetValue(PurchaseLine.Type::Item);
        Assert.IsTrue(PurchaseInvoice.PurchLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        PurchaseInvoice.PurchLines.FilteredTypeField.SetValue(PurchaseLine.FormatTypeAsText());
        Assert.IsFalse(PurchaseInvoice.PurchLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        PurchaseInvoice.Close();

        // verify that external document number is not mandatory if you specify so in the setup
        SetVendorInvoiceNoMandatory(false);
        PurchaseInvoice.OpenNew();
        Assert.IsFalse(PurchaseInvoice."Vendor Invoice No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        PurchaseInvoice.Close();
    end;

    local procedure VerifyMandatoryFieldsOnPurchaseOrder(Vendor: Record Vendor)
    var
        PurchaseLine: Record "Purchase Line";
        PurchaseOrder: TestPage "Purchase Order";
    begin
        SetVendorInvoiceNoMandatory(true);
        PurchaseOrder.OpenNew();
        Assert.IsTrue(PurchaseOrder."Buy-from Vendor Name".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(PurchaseOrder."Vendor Invoice No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        PurchaseOrder."Buy-from Vendor Name".SetValue(Vendor."No.");
        PurchaseOrder.PurchLines.New();
        Assert.IsFalse(PurchaseOrder.PurchLines.Quantity.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsFalse(PurchaseOrder.PurchLines."Direct Unit Cost".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        PurchaseOrder.PurchLines.Type.SetValue(PurchaseLine.Type::Item);
        PurchaseOrder.PurchLines."No.".SetValue(LibraryInventory.CreateItemNo());
        Assert.IsTrue(PurchaseOrder.PurchLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(PurchaseOrder.PurchLines.Quantity.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(PurchaseOrder.PurchLines."Direct Unit Cost".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(PurchaseOrder.PurchLines."Tax Group Code".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        PurchaseOrder.PurchLines.FilteredTypeField.SetValue(PurchaseLine.Type::Item);
        Assert.IsTrue(PurchaseOrder.PurchLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        PurchaseOrder.PurchLines.FilteredTypeField.SetValue(PurchaseLine.FormatTypeAsText());
        Assert.IsFalse(PurchaseOrder.PurchLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        PurchaseOrder.Close();

        // verify that external document number is not mandatory if you specify so in the setup
        SetVendorInvoiceNoMandatory(false);
        PurchaseOrder.OpenNew();
        Assert.IsFalse(PurchaseOrder."Vendor Invoice No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        PurchaseOrder.Close();
    end;

    local procedure VerifyMandatoryFieldsOnPurchaseCreditMemo(Vendor: Record Vendor)
    var
        PurchaseLine: Record "Purchase Line";
        PurchaseCreditMemo: TestPage "Purchase Credit Memo";
    begin
        SetVendorInvoiceNoMandatory(true);
        PurchaseCreditMemo.OpenNew();
        Assert.IsTrue(PurchaseCreditMemo."Buy-from Vendor Name".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(PurchaseCreditMemo."Vendor Cr. Memo No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        PurchaseCreditMemo."Buy-from Vendor Name".SetValue(Vendor.Name);
        PurchaseCreditMemo.PurchLines.New();
        Assert.IsFalse(PurchaseCreditMemo.PurchLines.Quantity.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsFalse(PurchaseCreditMemo.PurchLines."Direct Unit Cost".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        PurchaseCreditMemo.PurchLines.Type.SetValue(PurchaseLine.Type::Item);
        Assert.IsTrue(PurchaseCreditMemo.PurchLines.Description.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        PurchaseCreditMemo.PurchLines."No.".SetValue(LibraryInventory.CreateItemNo());
        Assert.IsTrue(PurchaseCreditMemo.PurchLines.Quantity.ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(PurchaseCreditMemo.PurchLines."Direct Unit Cost".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(PurchaseCreditMemo."Vendor Cr. Memo No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        Assert.IsTrue(PurchaseCreditMemo.PurchLines."Tax Group Code".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        PurchaseCreditMemo.PurchLines.FilteredTypeField.SetValue(PurchaseLine.Type::Item);
        Assert.IsTrue(PurchaseCreditMemo.PurchLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        PurchaseCreditMemo.PurchLines.FilteredTypeField.SetValue(PurchaseLine.FormatTypeAsText());
        Assert.IsFalse(PurchaseCreditMemo.PurchLines."No.".ShowMandatory(), UnexpectedShowMandatoryValueTxt);
        PurchaseCreditMemo.Close();
    end;

    local procedure SetVendorInvoiceNoMandatory(VendorInvoiceNoMandatory: Boolean)
    var
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
    begin
        PurchasesPayablesSetup.FindFirst();
        PurchasesPayablesSetup."Ext. Doc. No. Mandatory" := VendorInvoiceNoMandatory;
        PurchasesPayablesSetup.Modify();
    end;

    local procedure SetExternalDocNoMandatory(ExternalDocNoMandatory: Boolean)
    var
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
    begin
        SalesReceivablesSetup.FindFirst();
        SalesReceivablesSetup."Ext. Doc. No. Mandatory" := ExternalDocNoMandatory;
        SalesReceivablesSetup.Modify();
    end;

    local procedure DeleteAllTemplates()
    var
        CustomerTempl: Record "Customer Templ.";
        VendorTempl: Record "Vendor Templ.";
        ItemTempl: Record "Item Templ.";
    begin
        CustomerTempl.DeleteAll(true);
        VendorTempl.DeleteAll(true);
        ItemTempl.DeleteAll(true);
    end;

    local procedure SetVATInUse(VATInUse: Boolean)
    var
        GLSetup: Record "General Ledger Setup";
    begin
        GLSetup.Get();
        GLSetup."VAT in Use" := VATinUse;
        GLSetup.Modify();
    end;
}

