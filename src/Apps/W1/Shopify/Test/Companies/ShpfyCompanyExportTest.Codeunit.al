// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify.Test;

using Microsoft.Foundation.Address;
using Microsoft.Foundation.PaymentTerms;
using Microsoft.Integration.Shopify;
using Microsoft.Sales.Customer;
using System.TestLibraries.Utilities;

codeunit 139636 "Shpfy Company Export Test"
{
    Subtype = Test;
    TestType = Uncategorized;
    TestPermissions = Disabled;
    TestHttpRequestPolicy = BlockOutboundRequests;

    var
        Shop: Record "Shpfy Shop";
        InitializeTest: Codeunit "Shpfy Initialize Test";
        Any: Codeunit Any;
        LibraryAssert: Codeunit "Library Assert";
        CompanyExport: Codeunit "Shpfy Company Export";
        IsInitialized: Boolean;
        UnsupportedPaymentTermsLbl: Label 'Customer (Company) has payment terms ''%1'' that aren''t supported for Shopify company locations.', Comment = '%1 - Shopify payment terms name', Locked = true;

    trigger OnRun()
    begin
        IsInitialized := false;
    end;

    [Test]
    procedure UnitTestFillInShopifyCustomerData()
    var
        Customer: Record Customer;
        ShopifyCompany: Record "Shpfy Company";
        CompanyLocation: Record "Shpfy Company Location";
        ShopifyShop: Record "Shpfy Shop";
        Result: Boolean;
        ShopifyPaymentTermsId: BigInteger;
    begin
        // [SCENARIO] Convert an existing company record to a "Shpfy Company" and "Shpfy Company Location" record.

        // [GIVEN] Customer record
        Customer.FindFirst();
        ShopifyShop := InitializeTest.CreateShop();
        ShopifyShop."Name Source" := Enum::"Shpfy Name Source"::CompanyName;
        ShopifyShop."Name 2 Source" := Enum::"Shpfy Name Source"::None;
        ShopifyShop."Contact Source" := Enum::"Shpfy Name Source"::None;
        ShopifyShop."County Source" := Enum::"Shpfy County Source"::Name;
        ShopifyCompany.Init();
        CompanyLocation.Init();
        ShopifyPaymentTermsId := 0;

        // [GIVEN] Shop
        CompanyExport.SetShop(ShopifyShop);

        // [WHEN] Invoke ShpfyCustomerExport.FillInShopifyCompany(Customer, ShopifyCompany) and ShpfyCustomerExport.FillInShopifyCompanyLocation(Customer, CompanyLocation)
        Result := CompanyExport.FillInShopifyCompany(Customer, ShopifyCompany) and
                  CompanyExport.FillInShopifyCompanyLocation(Customer, CompanyLocation);

        // [THEN] The result is true and the content of address fields can be found in the shpfy records.
        LibraryAssert.IsTrue(Result, 'Result');
        LibraryAssert.AreEqual(Customer.Name, ShopifyCompany.Name, 'Name');
        LibraryAssert.AreEqual(Customer."Phone No.", CompanyLocation."Phone No.", 'Phone No.');
        LibraryAssert.AreEqual(Customer.Address, CompanyLocation.Address, 'Address 1');
        LibraryAssert.AreEqual(Customer."Address 2", CompanyLocation."Address 2", 'Address 2');
        LibraryAssert.AreEqual(Customer."Post Code", CompanyLocation.Zip, 'Post Code');
        LibraryAssert.AreEqual(Customer.City, CompanyLocation.City, 'City');
        LibraryAssert.AreEqual(Customer."Country/Region Code", CompanyLocation."Country/Region Code", 'Country');
        LibraryAssert.AreEqual(Customer.Name, CompanyLocation.Recipient, 'Recipient');
        LibraryAssert.AreEqual(ShopifyPaymentTermsId, CompanyLocation."Shpfy Payment Terms Id", 'Payment Terms Id should be 0');
    end;

    [Test]
    procedure UnitTestFillInShopifyCustomerDataWithLocationPaymentTerm()
    var
        Customer: Record Customer;
        ShopifyCompany: Record "Shpfy Company";
        CompanyLocation: Record "Shpfy Company Location";
        PaymentTermsCode: Code[10];
        ShopifyPaymentTermsId: BigInteger;
    begin
        // [SCENARIO] Export company with payment terms.
        Initialize();

        // [GIVEN] Payment terms
        PaymentTermsCode := CreatePaymentTerms();
        // [GIVEN] Shopify payment terms
        ShopifyPaymentTermsId := CreateShopifyPaymentTerms(PaymentTermsCode);
        // [GIVEN] Customer record with payment terms
        CreateCustomer(Customer, PaymentTermsCode);
        // [GIVEN] Shopify Company 
        CreateCompany(ShopifyCompany, Customer.SystemId);
        // [GIVEN] Company Location
        CreateCompanyLocation(CompanyLocation, ShopifyCompany.SystemId, ShopifyPaymentTermsId);

        // [WHEN] Invoke FillInShopifyCompany and FillInShopifyCompanyLocation
        CompanyExport.FillInShopifyCompany(Customer, ShopifyCompany);
        CompanyExport.FillInShopifyCompanyLocation(Customer, CompanyLocation);

        // [THEN] The payment terms id is set in the company location record.
        LibraryAssert.AreEqual(ShopifyPaymentTermsId, CompanyLocation."Shpfy Payment Terms Id", 'Payment Terms Id');
    end;

    ////// bug 1 ///////
    [Test]
    procedure UnitTestBlankCompanyPaymentTermsAreOmitted()
    var
        Customer: Record Customer;
        ShopifyCompany: Record "Shpfy Company";
        CompanyLocation: Record "Shpfy Company Location";
        ShopifyPaymentTerms: Record "Shpfy Payment Terms";
        CompanyAPI: Codeunit "Shpfy Company API";
        ExistingPaymentTermsId: BigInteger;
    begin
        Initialize();
        CompanyExport.SetShop(Shop);
        CreateCustomer(Customer, '');
        ShopifyPaymentTerms.Get(Shop.Code, CreateShopifyPaymentTerms(''));
        ShopifyPaymentTerms.Type := 'RECEIPT';
        ShopifyPaymentTerms."Is Primary" := true;
        ShopifyPaymentTerms.Modify(false);

        CompanyExport.FillInShopifyCompany(Customer, ShopifyCompany);
        CompanyExport.FillInShopifyCompanyLocation(Customer, CompanyLocation);

        LibraryAssert.IsTrue(CompanyExport.CheckPaymentTerms(Customer), 'Unmapped terms must not prevent company export.');
        LibraryAssert.AreEqual(0L, CompanyLocation."Shpfy Payment Terms Id", 'Blank customer terms must not match an unmapped term.');
        LibraryAssert.IsFalse(
            CompanyAPI.CreateCompanyGraphQLQuery(ShopifyCompany, CompanyLocation).Contains('paymentTermsTemplateId'),
            'New company locations must omit unspecified payment terms.');

        ExistingPaymentTermsId := Any.IntegerInRange(100000, 999999);
        CompanyLocation."Shpfy Payment Terms Id" := ExistingPaymentTermsId;
        CompanyExport.FillInShopifyCompanyLocation(Customer, CompanyLocation);
        LibraryAssert.AreEqual(ExistingPaymentTermsId, CompanyLocation."Shpfy Payment Terms Id", 'Unspecified terms must not overwrite existing location terms.');
    end;

    ////// bug 2 ///////
    [Test]
    procedure UnitTestSupportedCompanyPaymentTermsAreMapped()
    begin
        Initialize();
        VerifySupportedPaymentTerms('NET', 'Net 15');
        VerifySupportedPaymentTerms('FULFILLMENT', 'Due on fulfillment');
    end;

    ////// bug 2 ///////
    [Test]
    procedure UnitTestCreateCompanySkipsUnsupportedPaymentTerms()
    begin
        Initialize();
        VerifyCompanyCreationSkipped('RECEIPT', 'Due on receipt', "Shpfy Logging Mode"::All);
        VerifyCompanyCreationSkipped('FIXED', 'Fixed', "Shpfy Logging Mode"::All);
        VerifyCompanyCreationSkipped('RECEIPT', 'Due on receipt', "Shpfy Logging Mode"::Disabled);
    end;

    ////// bug 2 ///////
    [Test]
    procedure UnitTestUpdateCompanySkipsUnsupportedPaymentTerms()
    var
        Customer: Record Customer;
        ShopifyCompany: Record "Shpfy Company";
        ShopifyPaymentTerms: Record "Shpfy Payment Terms";
        ShopifyShop: Record "Shpfy Shop";
    begin
        Initialize();
        CreateCustomerWithPaymentTerms(Customer, ShopifyPaymentTerms, 'FIXED', 'Fixed');
        CreateCompany(ShopifyCompany, Customer.SystemId);
        ShopifyCompany.Name := 'Original company';
        ShopifyCompany.Modify(false);
        ShopifyShop := Shop;
        ShopifyShop."Logging Mode" := ShopifyShop."Logging Mode"::All;
        CompanyExport.SetShop(ShopifyShop);
        CompanyExport.SetCreateCompanies(false);
        Customer.SetRecFilter();

        CompanyExport.Run(Customer);

        ShopifyCompany.Get(ShopifyCompany.Id);
        LibraryAssert.AreEqual('Original company', ShopifyCompany.Name, 'Skipped company exports must leave existing data unchanged.');
        VerifySkippedCustomer(Customer, ShopifyPaymentTerms.Name);
    end;

    ////// bug 2 ///////
    [Test]
    procedure UnitTestUpdateLocationSkipsUnsupportedPaymentTerms()
    var
        Customer: Record Customer;
        LocationCustomer: Record Customer;
        ShopifyCompany: Record "Shpfy Company";
        CompanyLocation: Record "Shpfy Company Location";
        ShopifyPaymentTerms: Record "Shpfy Payment Terms";
        ShopifyShop: Record "Shpfy Shop";
        ExistingPaymentTermsId: BigInteger;
    begin
        Initialize();
        CreateCustomer(Customer, '');
        CreateCustomerWithPaymentTerms(LocationCustomer, ShopifyPaymentTerms, 'RECEIPT', 'Due on receipt');
        CreateCompany(ShopifyCompany, Customer.SystemId);
        CompanyExport.FillInShopifyCompany(Customer, ShopifyCompany);
        ShopifyCompany.Modify(false);
        ExistingPaymentTermsId := Any.IntegerInRange(100000, 999999);
        CreateCompanyLocation(CompanyLocation, ShopifyCompany.SystemId, ExistingPaymentTermsId);
        CompanyLocation."Customer Id" := LocationCustomer.SystemId;
        CompanyLocation.Name := 'Original location';
        CompanyLocation.Modify(false);
        ShopifyShop := Shop;
        ShopifyShop."Logging Mode" := ShopifyShop."Logging Mode"::All;
        ShopifyShop."Company Metafields To Shopify" := false;
        CompanyExport.SetShop(ShopifyShop);
        CompanyExport.SetCreateCompanies(false);
        Customer.SetRecFilter();

        CompanyExport.Run(Customer);

        CompanyLocation.Get(CompanyLocation.Id);
        LibraryAssert.AreEqual('Original location', CompanyLocation.Name, 'Skipped location exports must leave existing data unchanged.');
        LibraryAssert.AreEqual(ExistingPaymentTermsId, CompanyLocation."Shpfy Payment Terms Id", 'Skipped location exports must preserve existing terms.');
        VerifySkippedCustomer(LocationCustomer, ShopifyPaymentTerms.Name);
    end;

    [Test]
    procedure UnitTestFillInShopifyCustomerDataCounty()
    var
        Customer: Record Customer;
        CompanyLocation: Record "Shpfy Company Location";
        ShopifyShop: Record "Shpfy Shop";
        TaxArea: Record "Shpfy Tax Area";
        Result: Boolean;
    begin
        // [SCENARIO] County information is only sent to Shopify if the country has any provinces

        // [GIVEN] Customer record
        Customer.FindFirst();
        Customer."Country/Region Code" := 'US';
        Customer."County" := 'CA';
        Customer.Modify();

        TaxArea."Country/Region Code" := 'US';
        TaxArea.County := 'CA';
        TaxArea."County Code" := 'CA';
        TaxArea.Insert();

        ShopifyShop := InitializeTest.CreateShop();
        ShopifyShop."Name Source" := Enum::"Shpfy Name Source"::CompanyName;
        ShopifyShop."Name 2 Source" := Enum::"Shpfy Name Source"::None;
        ShopifyShop."Contact Source" := Enum::"Shpfy Name Source"::None;
        ShopifyShop."County Source" := Enum::"Shpfy County Source"::Name;
        CompanyLocation.Init();

        // [GIVEN] Shop
        CompanyExport.SetShop(ShopifyShop);

        // [GIVEN] Customer record
        // [WHEN] Invoke ShpfyCustomerExport.FillInShopifyCompanyLocation(Customer, CompanyLocation)
        Result := CompanyExport.FillInShopifyCompanyLocation(Customer, CompanyLocation);

        // [THEN] The result is true and the content of address fields can be found in the shpfy records.
        LibraryAssert.IsTrue(Result, 'Result');
        LibraryAssert.IsTrue(CompanyLocation."Province Code" <> '', 'Province Code');
        LibraryAssert.IsTrue(CompanyLocation."Province Name" <> '', 'Province Name');

        // [WHEN] Change the county to a country without provinces
        Customer."Country/Region Code" := 'DE';
        Customer.Modify();
        Clear(CompanyLocation);
        Result := CompanyExport.FillInShopifyCompanyLocation(Customer, CompanyLocation);

        // [THEN] The result is true and the province fields are empty.
        LibraryAssert.IsTrue(Result, 'Result');
        LibraryAssert.IsTrue(CompanyLocation."Province Code" = '', 'Province Code');
        LibraryAssert.IsTrue(CompanyLocation."Province Name" = '', 'Province Name');
    end;

    [Test]
    procedure UnitTestFillInShopifyCompanyLocationISOCountryCodeMapping()
    var
        Customer: Record Customer;
        CountryRegion: Record "Country/Region";
        CompanyLocation: Record "Shpfy Company Location";
        ShopifyShop: Record "Shpfy Shop";
        TaxArea: Record "Shpfy Tax Area";
        Result: Boolean;
    begin
        // [SCENARIO] When BC's Country/Region Code differs from its ISO Code (e.g. "EL" vs "GR" for Greece),
        // the Shopify company location export uses the ISO code for both Tax Area lookups and the Shopify-side location.

        // [GIVEN] A Country/Region with mismatched BC code and ISO code (Greece: BC = "EL", ISO = "GR")
        if not CountryRegion.Get('EL') then begin
            CountryRegion.Init();
            CountryRegion.Code := 'EL';
            CountryRegion."ISO Code" := 'GR';
            CountryRegion.Insert();
        end else
            if CountryRegion."ISO Code" <> 'GR' then begin
                CountryRegion."ISO Code" := 'GR';
                CountryRegion.Modify();
            end;

        // [GIVEN] A Customer in that country with a county set
        Customer.FindFirst();
        Customer."Country/Region Code" := 'EL';
        Customer.County := 'ATT';
        Customer.Modify();

        // [GIVEN] A Shpfy Tax Area keyed by the Shopify-side ISO code, not BC's local code
        TaxArea."Country/Region Code" := 'GR';
        TaxArea.County := 'Attica';
        TaxArea."County Code" := 'ATT';
        TaxArea.Insert();

        ShopifyShop := InitializeTest.CreateShop();
        ShopifyShop."Name Source" := Enum::"Shpfy Name Source"::CompanyName;
        ShopifyShop."Name 2 Source" := Enum::"Shpfy Name Source"::None;
        ShopifyShop."Contact Source" := Enum::"Shpfy Name Source"::None;
        ShopifyShop."County Source" := Enum::"Shpfy County Source"::Code;
        CompanyLocation.Init();

        // [GIVEN] Shop
        CompanyExport.SetShop(ShopifyShop);

        // [WHEN] Filling in Shopify company location data
        Result := CompanyExport.FillInShopifyCompanyLocation(Customer, CompanyLocation);

        // [THEN] CompanyLocation."Country/Region Code" is the ISO code, not BC's local code
        LibraryAssert.IsTrue(Result, 'Result');
        LibraryAssert.AreEqual('GR', CompanyLocation."Country/Region Code", 'Country/Region Code should be ISO');

        // [THEN] Province lookup against the ISO-keyed Shpfy Tax Area succeeded
        LibraryAssert.AreEqual('ATT', CompanyLocation."Province Code", 'Province Code');
        LibraryAssert.AreEqual('Attica', CompanyLocation."Province Name", 'Province Name');
    end;


    local procedure Initialize()
    begin
        Any.SetDefaultSeed();

        if IsInitialized then
            exit;
        Shop := InitializeTest.CreateShop();

        IsInitialized := true;

        Commit();
    end;

    local procedure CreatePaymentTerms(): Code[10]
    var
        PaymentTerms: Record "Payment Terms";
    begin
        PaymentTerms.Init();
        PaymentTerms.Code := CopyStr(Any.AlphanumericText(10), 1, MaxStrLen(PaymentTerms.Code));
        PaymentTerms.Insert(false);
        exit(PaymentTerms.Code);
    end;

    local procedure CreateShopifyPaymentTerms(PaymentTermsCode: Code[10]): BigInteger
    var
        ShopifyPaymentTerms: Record "Shpfy Payment Terms";
    begin
        ShopifyPaymentTerms.Init();
        ShopifyPaymentTerms."Shop Code" := Shop.Code;
        ShopifyPaymentTerms.Id := Any.IntegerInRange(10000, 99999);
        ShopifyPaymentTerms."Payment Terms Code" := PaymentTermsCode;
        ShopifyPaymentTerms.Insert(false);
        exit(ShopifyPaymentTerms.Id);
    end;

    local procedure CreateCustomer(var Customer: Record Customer; PaymentTermsCode: Code[10])
    begin
        Customer.Init();
        Customer."No." := CopyStr(Any.AlphanumericText(20), 1, MaxStrLen(Customer."No."));
        Customer."Payment Terms Code" := PaymentTermsCode;
        Customer.Insert(false);
    end;

    local procedure CreateCompany(var ShopifyCompany: Record "Shpfy Company"; CustomerSystemId: Guid)
    begin
        ShopifyCompany.Init();
        ShopifyCompany.Id := Any.IntegerInRange(10000, 99999);
        ShopifyCompany."Shop Code" := Shop.Code;
        ShopifyCompany."Customer SystemId" := CustomerSystemId;
        ShopifyCompany.Insert(false);
    end;

    local procedure CreateCompanyLocation(var CompanyLocation: Record "Shpfy Company Location"; ShopifyCompanySystemId: Guid; PaymentTermsId: BigInteger)
    begin
        CompanyLocation.Init();
        CompanyLocation."Company SystemId" := ShopifyCompanySystemId;
        CompanyLocation.Id := Any.IntegerInRange(10000, 99999);
        CompanyLocation."Shpfy Payment Terms Id" := PaymentTermsId;
        CompanyLocation.Insert(false);
    end;

    ////// bug 2 ///////
    local procedure CreateCustomerWithPaymentTerms(var Customer: Record Customer; var ShopifyPaymentTerms: Record "Shpfy Payment Terms"; PaymentTermsType: Code[20]; PaymentTermsName: Text[50])
    begin
        CreateCustomer(Customer, CreatePaymentTerms());
        Customer.Name := Customer."No.";
        Customer."E-Mail" := 'company@example.com';
        Customer.Modify(false);
        ShopifyPaymentTerms.Get(Shop.Code, CreateShopifyPaymentTerms(Customer."Payment Terms Code"));
        ShopifyPaymentTerms.Type := PaymentTermsType;
        ShopifyPaymentTerms.Name := PaymentTermsName;
        ShopifyPaymentTerms.Modify(false);
    end;

    local procedure VerifySupportedPaymentTerms(PaymentTermsType: Code[20]; PaymentTermsName: Text[50])
    var
        Customer: Record Customer;
        CompanyLocation: Record "Shpfy Company Location";
        ShopifyPaymentTerms: Record "Shpfy Payment Terms";
    begin
        CreateCustomerWithPaymentTerms(Customer, ShopifyPaymentTerms, PaymentTermsType, PaymentTermsName);
        CompanyExport.SetShop(Shop);

        LibraryAssert.IsTrue(CompanyExport.CheckPaymentTerms(Customer), 'Supported company payment terms must remain exportable.');
        CompanyExport.FillInShopifyCompanyLocation(Customer, CompanyLocation);
        LibraryAssert.AreEqual(ShopifyPaymentTerms.Id, CompanyLocation."Shpfy Payment Terms Id", 'Supported payment terms must be mapped.');
    end;

    local procedure VerifyCompanyCreationSkipped(PaymentTermsType: Code[20]; PaymentTermsName: Text[50]; LoggingMode: Enum "Shpfy Logging Mode")
    var
        Customer: Record Customer;
        ShopifyCompany: Record "Shpfy Company";
        ShopifyCustomer: Record "Shpfy Customer";
        ShopifyPaymentTerms: Record "Shpfy Payment Terms";
        ShopifyShop: Record "Shpfy Shop";
        SkippedRecord: Record "Shpfy Skipped Record";
    begin
        CreateCustomerWithPaymentTerms(Customer, ShopifyPaymentTerms, PaymentTermsType, PaymentTermsName);
        ShopifyShop := Shop;
        ShopifyShop."Logging Mode" := LoggingMode;
        CompanyExport.SetShop(ShopifyShop);
        CompanyExport.SetCreateCompanies(true);
        Customer.SetRecFilter();

        CompanyExport.Run(Customer);

        ShopifyCompany.SetRange("Customer SystemId", Customer.SystemId);
        LibraryAssert.IsTrue(ShopifyCompany.IsEmpty(), 'Unsupported terms must prevent company creation.');
        ShopifyCustomer.SetRange("Customer SystemId", Customer.SystemId);
        LibraryAssert.IsTrue(ShopifyCustomer.IsEmpty(), 'Unsupported terms must prevent company contact creation.');
        if LoggingMode = LoggingMode::Disabled then begin
            SkippedRecord.SetRange("Record ID", Customer.RecordId);
            LibraryAssert.IsTrue(SkippedRecord.IsEmpty(), 'Disabled logging must not create skipped records.');
        end else
            VerifySkippedCustomer(Customer, ShopifyPaymentTerms.Name);
    end;

    local procedure VerifySkippedCustomer(Customer: Record Customer; PaymentTermsName: Text[50])
    var
        SkippedRecord: Record "Shpfy Skipped Record";
    begin
        SkippedRecord.SetRange("Table ID", Database::Customer);
        SkippedRecord.SetRange("Record ID", Customer.RecordId);
        LibraryAssert.RecordCount(SkippedRecord, 1);
        SkippedRecord.FindFirst();
        LibraryAssert.AreEqual(StrSubstNo(UnsupportedPaymentTermsLbl, PaymentTermsName), SkippedRecord."Skipped Reason", 'Unsupported company terms must be explained.');
        LibraryAssert.IsTrue(SkippedRecord.Description.Contains(Customer."No."), 'The skipped record must identify the source customer.');
    end;
}
