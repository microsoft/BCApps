// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.Registration;

using Microsoft.CRM.Contact;
using Microsoft.Foundation.Company;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;

codeunit 10822 "Registration No. Mgt. FR"
{
    var
        RegistrationNoFeature: Codeunit "Registration No. Feature";
        RegistrationNoTemplateTxt: Label '%1: %2', Comment = '%1 = Registration number caption, %2 = Registration number', Locked = true;
        InvalidSIRENErr: Label 'Registration number %1 cannot be represented as a nine-digit SIREN.', Comment = '%1 = Registration number';

    procedure GetSIREN(RegistrationNo: Text): Text[9]
    var
        SIREN: Text;
    begin
        if RegistrationNo = '' then
            exit('');
        SIREN := DelChr(RegistrationNo, '=', ' .-/');
        if (StrLen(SIREN) <> 9) or (DelChr(SIREN, '=', '0123456789') <> '') then
            Error(InvalidSIRENErr, RegistrationNo);
        exit(CopyStr(SIREN, 1, 9));
    end;

    procedure CheckCompanyRegistrationNo(CompanyInformation: Record "Company Information")
    begin
        if RegistrationNoFeature.IsEnabled() then
            CompanyInformation.TestField("Registration Number")
        else
            CompanyInformation.TestField("Registration No.");
    end;

    procedure GetRegistrationNoForReport(RegistrationNo: Text[50]; LegacyValue: Text): Text
    var
        Customer: Record Customer;
    begin
        if RegistrationNoFeature.IsEnabled() then
            exit(StrSubstNo(RegistrationNoTemplateTxt, Customer.FieldCaption("Registration Number"), RegistrationNo));
        exit(LegacyValue);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Registration No. Feature", 'OnBeforeCollectMigrationCandidates', '', false, false)]
    local procedure CollectMigrationCandidates(var TempMigration: Record "Registration No. Migration" temporary)
    var
        Customer: Record Customer;
        Vendor: Record Vendor;
        Contact: Record Contact;
    begin
        CollectSIRENMigrationCandidates(TempMigration, Database::Customer, Customer.FieldNo("Registration Number"), Customer.FieldNo("Country/Region Code"));
        CollectSIRENMigrationCandidates(TempMigration, Database::Vendor, Vendor.FieldNo("Registration Number"), Vendor.FieldNo("Country/Region Code"));
        CollectSIRENMigrationCandidates(TempMigration, Database::Contact, Contact.FieldNo("Registration Number"), Contact.FieldNo("Country/Region Code"));
    end;

    local procedure CollectSIRENMigrationCandidates(var TempMigration: Record "Registration No. Migration" temporary; TableNo: Integer; RegistrationFieldNo: Integer; CountryFieldNo: Integer)
    var
        SourceRecord: RecordRef;
        LocalField: FieldRef;
        LocalFieldNo: Integer;
    begin
        if TableNo = Database::Vendor then
            LocalFieldNo := 10805;
#if not CLEAN30
        if TableNo in [Database::Customer, Database::Contact] then
            LocalFieldNo := 10805;
#endif
        OnCollectSIRENMigrationCandidatesOnAfterSetLocalFieldNo(TableNo, LocalFieldNo);
        if LocalFieldNo = 0 then
            exit;

        SourceRecord.Open(TableNo);
        LocalField := SourceRecord.Field(LocalFieldNo);
        LocalField.SetFilter('<>%1', '');
        SourceRecord.SetLoadFields(LocalFieldNo, RegistrationFieldNo, CountryFieldNo);
        if SourceRecord.FindSet() then
            repeat
                RegistrationNoFeature.AddMigrationCandidate(
                    TempMigration, SourceRecord.RecordId, SourceRecord.Caption, Format(LocalField.Value),
                    Format(SourceRecord.Field(RegistrationFieldNo).Value), Format(SourceRecord.Field(CountryFieldNo).Value),
                    LocalFieldNo, RegistrationFieldNo, CountryFieldNo);
            until SourceRecord.Next() = 0;
        SourceRecord.Close();
    end;

    [IntegrationEvent(false, false)]
    local procedure OnCollectSIRENMigrationCandidatesOnAfterSetLocalFieldNo(TableNo: Integer; var LocalFieldNo: Integer)
    begin
    end;
}
