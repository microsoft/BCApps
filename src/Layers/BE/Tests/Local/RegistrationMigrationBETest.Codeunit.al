// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.Registration.Test;

using Microsoft.CRM.Contact;
using Microsoft.Foundation.Address;
using Microsoft.Foundation.Company;
using Microsoft.Foundation.Registration;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.History;
using System.Environment.Configuration;
using System.Utilities;

codeunit 139936 "Registration Migration BE Test"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        LibrarySales: Codeunit "Library - Sales";
        RegistrationNoFeature: Codeunit "Registration No. Feature";

    [Test]
    procedure MigrationRequiresReviewAndDoesNotOverwriteConflicts()
    var
        Customer: Record Customer;
        Migration: Record "Registration No. Migration";
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        LibraryRegistrationNo.SetFeatureEnabled(false);
        CreateCustomer(Customer);
        RegistrationNoFeature.RefreshMigration();
        Migration.SetRange("Record ID", Customer.RecordId);
        Migration.FindFirst();
        Assert.AreEqual(Migration.Resolution::Pending, Migration.Resolution, 'Different values must not be approved automatically.');
        FeatureDataUpdateStatus."Feature Key" := RegistrationNoFeature.GetFeatureKey();
        FeatureDataUpdateStatus."Task Id" := CreateGuid();
        Commit();

        asserterror RegistrationNoFeature.UpdateData(FeatureDataUpdateStatus);
        Assert.ExpectedError('choose a resolution before activating');
        Customer.Get(Customer."No.");
        Assert.AreEqual('Existing W1', Customer."Registration Number", 'Pending migration must not overwrite existing W1 data.');

        Migration.FindFirst();
        Migration.Resolution := Migration.Resolution::"Keep W1";
        Migration.Modify();
        Customer."Enterprise No." := 'Changed since review';
        Customer.Modify(false);
        RegistrationNoFeature.RefreshMigration();
        Migration.FindFirst();
        Assert.AreEqual(Migration.Resolution::Pending, Migration.Resolution, 'Changing the local value must invalidate its earlier approval.');
    end;

    [Test]
    procedure ExplicitMigrationPreservesLocalAndTaxValuesAndCanBeRepeated()
    var
        Customer: Record Customer;
        Migration: Record "Registration No. Migration";
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        LocalRegistrationNo: Text[50];
    begin
        LibraryRegistrationNo.SetFeatureEnabled(false);
        CreateCustomer(Customer);
        LocalRegistrationNo := Customer."Enterprise No.";
        RegistrationNoFeature.RefreshMigration();
        Migration.ModifyAll(Resolution, Migration.Resolution::"Keep W1");
        Migration.SetRange("Record ID", Customer.RecordId);
        Migration.FindFirst();
        Migration.Resolution := Migration.Resolution::"Use Local";
        Migration.Modify();
        FeatureDataUpdateStatus."Feature Key" := RegistrationNoFeature.GetFeatureKey();
        FeatureDataUpdateStatus."Task Id" := CreateGuid();

        RegistrationNoFeature.UpdateData(FeatureDataUpdateStatus);
        RegistrationNoFeature.UpdateData(FeatureDataUpdateStatus);

        Customer.Get(Customer."No.");
        Assert.AreEqual(LocalRegistrationNo, Customer."Registration Number", 'Explicit migration must preserve all 50 characters.');
        Assert.AreEqual(LocalRegistrationNo, Customer."Enterprise No.", 'Migration must not change or revalidate local enterprise storage.');
        Assert.AreEqual('Existing VAT', Customer."VAT Registration No.", 'Legal-registration migration must not change VAT identity.');
        Assert.IsFalse(RegistrationNoFeature.IsEnabled(), 'Migrating data must not itself enable the environment feature key.');
    end;

    [Test]
    procedure BelgianLegalRegistrationPreservesEnterpriseAndVATStorage()
    var
        TempCustomer: Record Customer temporary;
        TempVendor: Record Vendor temporary;
        TempContact: Record Contact temporary;
        TempCompanyInformation: Record "Company Information" temporary;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        CountryCode: Code[10];
    begin
        CountryCode := CreateCountry('BE-REG', 'BE');
        LibraryRegistrationNo.SetFeatureEnabled(true);
        TempCustomer."Country/Region Code" := CountryCode;
        TempCustomer."Enterprise No." := 'Legacy enterprise';
        TempCustomer."VAT Registration No." := 'Existing VAT';
        TempVendor."Country/Region Code" := CountryCode;
        TempVendor."Enterprise No." := 'Legacy enterprise';
        TempVendor."VAT Registration No." := 'Existing VAT';
        TempContact."Country/Region Code" := CountryCode;
        TempContact."Enterprise No." := 'Legacy enterprise';
        TempContact."VAT Registration No." := 'Existing VAT';
        TempCompanyInformation."Country/Region Code" := CountryCode;
        TempCompanyInformation."Enterprise No." := 'Legacy enterprise';
        TempCompanyInformation."VAT Registration No." := 'Existing VAT';
        TempCompanyInformation."Enterprise No. Accountant" := 'Accountant enterprise';

        TempCustomer.Validate("Registration Number", '0200.068.636');
        TempVendor.Validate("Registration Number", '0200.068.636');
        TempContact.Validate("Registration Number", '0200.068.636');
        TempCompanyInformation.Validate("Registration Number", '0200.068.636');

        Assert.AreEqual('0200.068.636', TempCustomer.GetRegistrationNumber(), 'Legal readers must use global storage without removing separators.');
        Assert.AreEqual('0200.068.636', TempVendor.GetRegistrationNumber(), 'Vendor legal readers must use global storage.');
        Assert.AreEqual('0200.068.636', TempContact.GetRegistrationNumber(), 'Contact legal readers must use global storage.');
        Assert.AreEqual('0200.068.636', TempCompanyInformation.GetRegistrationNumber(), 'Company legal readers must use global storage.');
        Assert.AreEqual('Legacy enterprise', TempCustomer."Enterprise No.", 'Legal validation must not synchronize enterprise storage.');
        Assert.AreEqual('Legacy enterprise', TempVendor."Enterprise No.", 'Legal validation must not synchronize enterprise storage.');
        Assert.AreEqual('Legacy enterprise', TempContact."Enterprise No.", 'Legal validation must not synchronize enterprise storage.');
        Assert.AreEqual('Legacy enterprise', TempCompanyInformation."Enterprise No.", 'Legal validation must not synchronize enterprise storage.');
        Assert.AreEqual('Existing VAT', TempCustomer."VAT Registration No.", 'Legal validation must not clear VAT storage.');
        Assert.AreEqual('Existing VAT', TempVendor."VAT Registration No.", 'Legal validation must not clear VAT storage.');
        Assert.AreEqual('Existing VAT', TempContact."VAT Registration No.", 'Legal validation must not clear VAT storage.');
        Assert.AreEqual('Existing VAT', TempCompanyInformation."VAT Registration No.", 'Legal validation must not clear VAT storage.');
        Assert.AreEqual('Accountant enterprise', TempCompanyInformation."Enterprise No. Accountant", 'Legal validation must not change the accountant identity.');
    end;

    [Test]
    procedure BelgianLegalRegistrationRejectsInvalidChecksumsOnAllMasters()
    var
        TempCustomer: Record Customer temporary;
        TempVendor: Record Vendor temporary;
        TempContact: Record Contact temporary;
        TempCompanyInformation: Record "Company Information" temporary;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        CountryCode: Code[10];
    begin
        CountryCode := CreateCountry('BE-REG', 'BE');
        LibraryRegistrationNo.SetFeatureEnabled(true);
        TempCustomer."Country/Region Code" := CountryCode;
        TempVendor."Country/Region Code" := CountryCode;
        TempContact."Country/Region Code" := CountryCode;
        TempCompanyInformation."Country/Region Code" := CountryCode;

        asserterror TempCustomer.Validate("Registration Number", '0123456789');
        Assert.ExpectedError('MOD97');
        asserterror TempVendor.Validate("Registration Number", '0123456789');
        Assert.ExpectedError('MOD97');
        asserterror TempContact.Validate("Registration Number", '0123456789');
        Assert.ExpectedError('MOD97');
        asserterror TempCompanyInformation.Validate("Registration Number", '0123456789');
        Assert.ExpectedError('MOD97');
        asserterror TempCustomer.Validate("Registration Number", PadStr('', 50, '1'));
        Assert.ExpectedError('10 digits');
    end;

    [Test]
    procedure BelgianRulesDoNotApplyWithoutExplicitBelgianCountryOrActivation()
    var
        TempCustomer: Record Customer temporary;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        TempCustomer."Country/Region Code" := CreateCountry('BE-REG', 'BE');
        LibraryRegistrationNo.SetFeatureEnabled(false);
        TempCustomer.Validate("Registration Number", 'Unvalidated legacy legal value');

        LibraryRegistrationNo.SetFeatureEnabled(true);
        TempCustomer."Country/Region Code" := '';
        TempCustomer.Validate("Registration Number", PadStr('Foreign legal number ', 50, 'x'));
        TempCustomer."Country/Region Code" := CreateCountry('FR-REG', 'FR');
        TempCustomer.Validate("Registration Number", PadStr('Foreign legal number ', 50, 'x'));
        TempCustomer."Country/Region Code" := 'BE-REG';
        TempCustomer.Validate("Registration Number", '');
    end;

    [Test]
    procedure ChangingToBelgianCountryRevalidatesLegalRegistration()
    var
        TempCustomer: Record Customer temporary;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        CountryCode: Code[10];
    begin
        CountryCode := CreateCountry('BE-REG', 'BE');
        TempCustomer."Country/Region Code" := CreateCountry('FR-REG', 'FR');
        LibraryRegistrationNo.SetFeatureEnabled(true);
        TempCustomer.Validate("Registration Number", 'Foreign legal number');

        asserterror TempCustomer.Validate("Country/Region Code", CountryCode);
        Assert.ExpectedError('MOD97');
    end;

    [Test]
    procedure BelgianMigrationValidatesLegalNumberBeforeActivation()
    var
        Customer: Record Customer;
        Migration: Record "Registration No. Migration";
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        LibraryRegistrationNo.SetFeatureEnabled(false);
        CreateCustomer(Customer);
        Customer."Country/Region Code" := CreateCountry('BE-REG', 'BE');
        Customer."Enterprise No." := '0123456789';
        Customer.Modify(false);
        RegistrationNoFeature.RefreshMigration();
        Migration.ModifyAll(Resolution, Migration.Resolution::"Keep W1");
        Migration.SetRange("Record ID", Customer.RecordId);
        Migration.FindFirst();
        Migration.Resolution := Migration.Resolution::"Use Local";
        Migration.Modify();
        FeatureDataUpdateStatus."Feature Key" := RegistrationNoFeature.GetFeatureKey();
        FeatureDataUpdateStatus."Task Id" := CreateGuid();

        // Preserve the customer and reviewed migration when the expected error rolls back.
        Commit();
        asserterror RegistrationNoFeature.UpdateData(FeatureDataUpdateStatus);
        Assert.ExpectedError('MOD97');
        Customer.Get(Customer."No.");
        Assert.AreEqual('Existing W1', Customer."Registration Number", 'Invalid migration must leave the existing legal number unchanged.');
        Assert.AreEqual('Existing VAT', Customer."VAT Registration No.", 'Invalid migration must leave tax identity unchanged.');
    end;

    [Test]
    procedure PostedLegalRegistrationNeverFallsBackToCurrentCompany()
    var
        TempCompanyInformation: Record "Company Information" temporary;
        TempSalesShipmentHeader: Record "Sales Shipment Header" temporary;
        RegistrationNoMgtBE: Codeunit "Registration No. Mgt. BE";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        TempCompanyInformation."Enterprise No." := 'Current tax identity';
        TempCompanyInformation."Registration Number" := 'Current legal identity';
        TempSalesShipmentHeader."Company Registration No." := 'Posted legal identity';
        LibraryRegistrationNo.SetFeatureEnabled(false);
        Assert.AreEqual(
            'Current tax identity',
            RegistrationNoMgtBE.GetPostedCompanyRegistrationNumber(TempCompanyInformation, TempSalesShipmentHeader.GetCompanyRegistrationNumber()),
            'Disabled feature must preserve legacy report behavior.');

        LibraryRegistrationNo.SetFeatureEnabled(true);
        Assert.AreEqual(
            'Posted legal identity',
            RegistrationNoMgtBE.GetPostedCompanyRegistrationNumber(TempCompanyInformation, TempSalesShipmentHeader.GetCompanyRegistrationNumber()),
            'Posted reports must use the frozen legal identity.');
        TempSalesShipmentHeader."Company Registration No." := '';
        Assert.AreEqual(
            '',
            RegistrationNoMgtBE.GetPostedCompanyRegistrationNumber(TempCompanyInformation, TempSalesShipmentHeader.GetCompanyRegistrationNumber()),
            'An empty historical snapshot must not be filled from current legal or tax identity.');
    end;

    [Test]
    procedure ContactExportUsesLegalRegistrationOnlyAfterActivation()
    var
        Contact: Record Contact;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        ExportText: Text;
    begin
        Contact."No." := CopyStr(DelChr(Format(CreateGuid()), '=', '{}-'), 1, MaxStrLen(Contact."No."));
        Contact."Enterprise No." := 'Tax enterprise identity';
        Contact."VAT Registration No." := 'Existing VAT';
        Contact."Registration Number" := 'Legal registration identity';
        Contact.Insert(false);
        Contact.SetRecFilter();
        LibraryRegistrationNo.SetFeatureEnabled(false);

        ExportText := ExportContact(Contact);
        Assert.IsTrue(ExportText.Contains('Tax enterprise identity'), 'Disabled feature must preserve the enterprise export.');
        Assert.IsFalse(ExportText.Contains('Legal registration identity'), 'Disabled feature must not export the new legal identity.');

        LibraryRegistrationNo.SetFeatureEnabled(true);
        ExportText := ExportContact(Contact);
        Assert.IsTrue(ExportText.Contains('Legal registration identity'), 'Enabled feature must export the global legal identity.');
        Assert.IsFalse(ExportText.Contains('Tax enterprise identity'), 'Legal exports must not expose the separate enterprise identity.');

        Contact."Registration Number" := '';
        Contact.Modify(false);
        ExportText := ExportContact(Contact);
        Assert.IsFalse(ExportText.Contains('Tax enterprise identity'), 'A blank legal number must not fall back to tax identity.');
        Contact.Get(Contact."No.");
        Assert.AreEqual('Tax enterprise identity', Contact."Enterprise No.", 'Export must not change enterprise storage.');
        Assert.AreEqual('Existing VAT', Contact."VAT Registration No.", 'Export must not change VAT identity.');
    end;

    local procedure ExportContact(var Contact: Record Contact): Text
    var
        TempBlob: Codeunit "Temp Blob";
        ExportStream: OutStream;
        ImportStream: InStream;
        ExportText: Text;
        ExportLine: Text;
    begin
        TempBlob.CreateOutStream(ExportStream, TextEncoding::UTF8);
        Xmlport.Export(Xmlport::"Export Contact", ExportStream, Contact);
        TempBlob.CreateInStream(ImportStream, TextEncoding::UTF8);
        while not ImportStream.EOS do begin
            ImportStream.ReadText(ExportLine);
            ExportText += ExportLine;
        end;
        exit(ExportText);
    end;

    local procedure CreateCountry(CountryCode: Code[10]; ISOCode: Code[2]): Code[10]
    var
        CountryRegion: Record "Country/Region";
    begin
        if not CountryRegion.Get(CountryCode) then begin
            CountryRegion.Code := CountryCode;
            CountryRegion.Insert();
        end;
        CountryRegion."ISO Code" := ISOCode;
        CountryRegion.Modify();
        exit(CountryCode);
    end;

    local procedure CreateCustomer(var Customer: Record Customer)
    begin
        LibrarySales.CreateCustomer(Customer);
        Customer."Enterprise No." := PadStr('Local 0012-/ ', 50, 'x');
        Customer."Registration Number" := 'Existing W1';
        Customer."VAT Registration No." := 'Existing VAT';
        Customer.Modify(false);
    end;

}
