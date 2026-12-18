// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify;

using Microsoft.Foundation.Address;
using Microsoft.Foundation.Company;
using Microsoft.Sales.Customer;

/// <summary>
/// Codeunit Shpfy Company Export (ID 30284).
/// </summary>
codeunit 30284 "Shpfy Company Export"
{
    Access = Internal;
    TableNo = Customer;

    trigger OnRun()
    var
        Customer: Record Customer;
        ShopifyCompany: Record "Shpfy Company";
    begin
        Customer.CopyFilters(Rec);
        if Customer.FindSet(false) then
            repeat
                ShopifyCompany.SetRange("Shop Code", Shop.Code);
                ShopifyCompany.SetRange("Customer SystemId", Customer.SystemId);
                if not ShopifyCompany.FindFirst() then begin
                    if CreateCustomers then
                        CreateShopifyCompany(Customer)
                end else
                    if not CreateCustomers then
                        UpdateShopifyCompany(Customer, ShopifyCompany.Id);
                Commit();
            until Customer.Next() = 0;
    end;

    var
        Shop: Record "Shpfy Shop";
        CompanyAPI: Codeunit "Shpfy Company API";
        CatalogAPI: Codeunit "Shpfy Catalog API";
        SkippedRecord: Codeunit "Shpfy Skipped Record";
        CreateCustomers: Boolean;
        CountyCodeTooLongLbl: Label 'Can not export customer %1 %2. The length of the string is %3, but it must be less than or equal to %4 characters. Value: %5, field: %6', Comment = '%1 - Customer No., %2 - Customer Name, %3 - Length, %4 - Max Length, %5 - Value, %6 - Field Name';
        EmptyEmailAddressLbl: Label 'Customer (Company) has no e-mail address.';
        CompanyWithPhoneNoOrEmailExistsLbl: Label 'Company already exists with the same e-mail or phone.';
        CompanyWithExternalIdExistsLbl: Label 'A company with the same external ID %1 already exists in Shopify.', Comment = '%1 - External ID';
        ////// bug 2 ///////
        UnsupportedPaymentTermsLbl: Label 'Customer (Company) has payment terms ''%1'' that aren''t supported for Shopify company locations.', Comment = '%1 - Shopify payment terms name';

    local procedure CreateShopifyCompany(Customer: Record Customer)
    var
        ShopifyCompany: Record "Shpfy Company";
        ShopifyCustomer: Record "Shpfy Customer";
        CompanyLocation: Record "Shpfy Company Location";
    begin
        if Customer."E-Mail" = '' then begin
            SkippedRecord.LogSkippedRecord(Customer.RecordId, EmptyEmailAddressLbl, Shop);
            exit;
        end;

        ShopifyCompany.SetRange("Shop Code", Shop.Code);
        ShopifyCompany.SetRange("External Id", Customer."No.");
        if not ShopifyCompany.IsEmpty() then begin
            SkippedRecord.LogSkippedRecord(Customer.RecordId, StrSubstNo(CompanyWithExternalIdExistsLbl, Customer."No."), Shop);
            exit;
        end;

        if CreateCompanyContact(Customer, ShopifyCustomer) then
            if FillInShopifyCompany(Customer, ShopifyCompany) or FillInShopifyCompanyLocation(Customer, CompanyLocation) then
                if CompanyAPI.CreateCompany(ShopifyCompany, CompanyLocation, ShopifyCustomer) then begin
                    ShopifyCompany."Main Contact Customer Id" := ShopifyCustomer.Id;
                    ShopifyCompany."Customer SystemId" := Customer.SystemId;
                    ShopifyCompany."Last Updated by BC" := CurrentDateTime();
                    ShopifyCompany."Shop Id" := Shop."Shop Id";
                    ShopifyCompany."Shop Code" := Shop.Code;
                    ShopifyCompany.Insert();

                    if Shop."Auto Create Catalog" then
                        CatalogAPI.CreateCatalog(ShopifyCompany, Customer);

                    CompanyLocation.Default := true;
                    CompanyLocation."Company SystemId" := ShopifyCompany.SystemId;
                    CompanyLocation.Insert();
                end;
    end;

    internal procedure CreateCompanyContact(Customer: Record Customer; var ShopifyCustomer: Record "Shpfy Customer"): Boolean
    var
        CustomerExport: Codeunit "Shpfy Customer Export";
    begin
        ////// bug 2 ///////
        if not CheckPaymentTerms(Customer) then
            exit(false);

        CustomerExport.SetCreateCustomers(true);
        CustomerExport.SetShop(Shop);
        Customer.SetRange("No.", Customer."No.");
        CustomerExport.Run(Customer);

        ShopifyCustomer.SetRange("Shop Id", Shop."Shop Id");
        ShopifyCustomer.SetRange("Customer SystemId", Customer.SystemId);
        exit(ShopifyCustomer.FindFirst());
    end;

    internal procedure FillInShopifyCompany(Customer: Record Customer; var ShopifyCompany: Record "Shpfy Company"): Boolean
    var
        TempShopifyCompany: Record "Shpfy Company" temporary;
    begin
        TempShopifyCompany := ShopifyCompany;

        ShopifyCompany.Name := Customer.Name;
        ShopifyCompany."External Id" := Customer."No.";

        if HasDiff(ShopifyCompany, TempShopifyCompany) then begin
            ShopifyCompany."Last Updated by BC" := CurrentDateTime;
            exit(true);
        end;
    end;

    internal procedure FillInShopifyCompanyLocation(Customer: Record Customer; var CompanyLocation: Record "Shpfy Company Location"): Boolean
    var
        CompanyInformation: Record "Company Information";
        CountryRegion: Record "Country/Region";
        TaxArea: Record "Shpfy Tax Area";
        ShopifyPaymentTerms: Record "Shpfy Payment Terms";
        TempCompanyLocation: Record "Shpfy Company Location" temporary;
        TaxRegistrationIdMapping: Interface "Shpfy Tax Registration Id Mapping";
        CountyCodeTooLongErr: Text;
        ISOCountryCode: Code[2];
    begin
        TempCompanyLocation := CompanyLocation;

        CompanyLocation.Name := Customer.Address;
        CompanyLocation.Address := Customer.Address;
        CompanyLocation."Address 2" := Customer."Address 2";
        CompanyLocation.Zip := Customer."Post Code";
        CompanyLocation.City := Customer.City;
        CompanyLocation.Recipient := Customer.Name;

        if (Customer."Country/Region Code" = '') and CompanyInformation.Get() then
            Customer."Country/Region Code" := CompanyInformation."Country/Region Code";

        // Shpfy Tax Area is keyed by Shopify's ISO 3166-1 alpha-2 codes (e.g. "GR")
        // which can differ from BC's Country/Region Code (e.g. "EL" used for EU/VIES).
        // Resolve once and reuse for both Tax Area filtering and the Shopify-side location.
        if CountryRegion.Get(Customer."Country/Region Code") then begin
            CountryRegion.TestField("ISO Code");
            ISOCountryCode := CountryRegion."ISO Code";
            CompanyLocation."Country/Region Code" := ISOCountryCode;
        end;

        if Customer.County <> '' then begin
            TaxArea.SetRange("Country/Region Code", ISOCountryCode);
            if not TaxArea.IsEmpty() then
                case Shop."County Source" of
                    Shop."County Source"::Code:
                        begin
                            if StrLen(Customer.County) > MaxStrLen(TaxArea."County Code") then begin
                                CountyCodeTooLongErr := StrSubstNo(CountyCodeTooLongLbl, Customer."No.", Customer.Name, StrLen(Customer.County), MaxStrLen(TaxArea."County Code"), Customer.County, Customer.FieldCaption(County));
                                Error(CountyCodeTooLongErr);
                            end;
                            TaxArea.SetRange("Country/Region Code", ISOCountryCode);
                            TaxArea.SetRange("County Code", Customer.County);
                            if TaxArea.FindFirst() then begin
                                CompanyLocation."Province Code" := TaxArea."County Code";
                                CompanyLocation."Province Name" := TaxArea.County;
                            end;
                        end;
                    Shop."County Source"::Name:
                        begin
                            TaxArea.SetRange("Country/Region Code", ISOCountryCode);
                            TaxArea.SetRange(County, Customer.County);
                            if TaxArea.FindFirst() then begin
                                CompanyLocation."Province Code" := TaxArea."County Code";
                                CompanyLocation."Province Name" := TaxArea.County;
                            end else begin
                                TaxArea.SetFilter(County, Customer.County + '*');
                                if TaxArea.FindFirst() then begin
                                    CompanyLocation."Province Code" := TaxArea."County Code";
                                    CompanyLocation."Province Name" := TaxArea.County;
                                end;
                            end;
                        end;
                end;
        end;

        CompanyLocation."Phone No." := Customer."Phone No.";

        TaxRegistrationIdMapping := Shop."Shpfy Comp. Tax Id Mapping";
        CompanyLocation."Tax Registration Id" := TaxRegistrationIdMapping.GetTaxRegistrationId(Customer);

        ////// bug 1 ///////
        if ShopifyPaymentTerms.FindMapping(Shop.Code, Customer."Payment Terms Code", false) then
            CompanyLocation."Shpfy Payment Terms Id" := ShopifyPaymentTerms.Id;

        exit(HasDiff(CompanyLocation, TempCompanyLocation));
    end;

    local procedure HasDiff(RecAsVariant: Variant; xRecAsVariant: Variant): Boolean
    var
        RecordRef: RecordRef;
        xRecordRef: RecordRef;
        Index: Integer;
    begin
        RecordRef.GetTable(RecAsVariant);
        xRecordRef.GetTable(xRecAsVariant);
        if RecordRef.Number = xRecordRef.Number then
            for Index := 1 to RecordRef.FieldCount do
                if RecordRef.FieldIndex(Index).Value <> xRecordRef.FieldIndex(Index).Value then
                    exit(true);
    end;

    internal procedure SetShop(Code: Code[20])
    begin
        Clear(Shop);
        Shop.Get(Code);
        SetShop(Shop);
    end;

    internal procedure SetShop(ShopifyShop: Record "Shpfy Shop")
    begin
        Shop := ShopifyShop;
        CompanyAPI.SetShop(Shop);
        CatalogAPI.SetShop(Shop);
    end;

    local procedure UpdateShopifyCompany(Customer: Record Customer; CompanyId: BigInteger)
    var
        CurrCustomer: Record Customer;
        ShopifyCompany: Record "Shpfy Company";
        CompanyLocation: Record "Shpfy Company Location";
    begin
        ShopifyCompany.Get(CompanyId);
        if ShopifyCompany."Customer SystemId" <> Customer.SystemId then begin
            SkippedRecord.LogSkippedRecord(ShopifyCompany.Id, Customer.RecordId, CompanyWithPhoneNoOrEmailExistsLbl, Shop);
            exit;
        end;

        ////// bug 2 ///////
        if not CheckPaymentTerms(Customer) then
            exit;

        if FillInShopifyCompany(Customer, ShopifyCompany) then begin
            CompanyAPI.UpdateCompany(ShopifyCompany);
            ShopifyCompany.Modify();
        end;

        CompanyLocation.SetRange("Company SystemId", ShopifyCompany.SystemId);
        CompanyLocation.FindSet();
        repeat
            if IsNullGuid(CompanyLocation."Customer Id") then
                CurrCustomer := Customer
            else
                CurrCustomer.GetBySystemId(CompanyLocation."Customer Id");

            ////// bug 2 ///////
            if CheckPaymentTerms(CurrCustomer) then
                if FillInShopifyCompanyLocation(CurrCustomer, CompanyLocation) then begin
                    CompanyAPI.UpdateCompanyLocation(CompanyLocation);
                    CompanyLocation.Modify();
                end;
        until CompanyLocation.Next() = 0;

        if Shop."Company Metafields To Shopify" then
            UpdateMetafields(ShopifyCompany.Id);
    end;

    local procedure UpdateMetafields(ComppanyId: BigInteger)
    var
        Metafields: Codeunit "Shpfy Metafields";
    begin
        Metafields.SyncMetafieldsToShopify(Database::"Shpfy Company", ComppanyId, Shop.Code);
    end;

    internal procedure SetCreateCompanies(NewCustomers: Boolean)
    begin
        CreateCustomers := NewCustomers;
    end;

    ////// bug 2 ///////
    internal procedure CheckPaymentTerms(Customer: Record Customer): Boolean
    var
        ShopifyPaymentTerms: Record "Shpfy Payment Terms";
    begin
        if ShopifyPaymentTerms.FindMapping(Shop.Code, Customer."Payment Terms Code", false) then
            if ShopifyPaymentTerms.Type in ['RECEIPT', 'FIXED'] then begin
                SkippedRecord.LogSkippedRecord(Customer.RecordId, StrSubstNo(UnsupportedPaymentTermsLbl, ShopifyPaymentTerms.Name), Shop);
                exit(false);
            end;

        exit(true);
    end;
}
