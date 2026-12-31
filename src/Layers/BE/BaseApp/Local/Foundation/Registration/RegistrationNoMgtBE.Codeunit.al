// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.Registration;

using Microsoft.CRM.Contact;
using Microsoft.Finance.VAT.Registration;
using Microsoft.Foundation.Address;
using Microsoft.Foundation.Company;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;

codeunit 11313 "Registration No. Mgt. BE"
{
    var
        RegistrationNoFeature: Codeunit "Registration No. Feature";
        InvalidRegistrationNoErr: Label 'Registration number %1 must contain a valid Belgian enterprise number with 10 digits and a valid MOD97 checksum.', Comment = '%1 = Registration number';
        TaxEnterpriseNoCaptionLbl: Label 'Enterprise No. (Tax)';

    procedure GetEnterpriseNoCaption(): Text
    var
        CompanyInformation: Record "Company Information";
    begin
        if RegistrationNoFeature.IsEnabled() then
            exit(TaxEnterpriseNoCaptionLbl);
        exit(CompanyInformation.FieldCaption("Enterprise No."));
    end;

    procedure GetPostedCompanyRegistrationNumber(CompanyInformation: Record "Company Information"; CompanyRegistrationNumber: Text[50]): Text[50]
    begin
        if RegistrationNoFeature.IsEnabled() then
            exit(CompanyRegistrationNumber);
        exit(CompanyInformation."Enterprise No.");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Registration No. Mgt.", 'OnAfterValidateRegistrationNo', '', false, false)]
    local procedure ValidateBelgianRegistrationNo(RegistrationNumber: Text[50]; CountryCode: Code[10]; SourceRecordId: RecordId)
    var
        CountryRegion: Record "Country/Region";
        VATLogicalTests: Codeunit VATLogicalTests;
        Digits: Text;
    begin
        if (RegistrationNumber = '') or (CountryCode = '') then
            exit;
        if not (SourceRecordId.TableNo in [Database::Customer, Database::Vendor, Database::Contact, Database::"Company Information"]) then
            exit;
        if not CountryRegion.Get(CountryCode) then
            exit;
        if CountryRegion."ISO Code" <> 'BE' then
            exit;

        Digits := DelChr(RegistrationNumber, '=', DelChr(RegistrationNumber, '=', '0123456789'));
        if StrLen(Digits) <> 10 then
            Error(InvalidRegistrationNoErr, RegistrationNumber);
        if not VATLogicalTests.MOD97Check(RegistrationNumber) then
            Error(InvalidRegistrationNoErr, RegistrationNumber);
    end;
}
