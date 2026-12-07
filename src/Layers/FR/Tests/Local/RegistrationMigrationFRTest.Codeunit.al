// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.Registration.Test;

using Microsoft.Foundation.Company;
using Microsoft.Foundation.Registration;
using Microsoft.Purchases.Vendor;
using System.Environment.Configuration;

codeunit 139937 "Registration Migration FR Test"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        LibraryPurchase: Codeunit "Library - Purchase";
        RegistrationNoFeature: Codeunit "Registration No. Feature";
        RegistrationNoMgtFR: Codeunit "Registration No. Mgt. FR";

    [Test]
    procedure VendorSIRENMigrationRequiresReviewAndPreservesLegacyAndVAT()
    var
        Vendor: Record Vendor;
        Migration: Record "Registration No. Migration";
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        LibraryRegistrationNo.SetFeatureEnabled(false);
        LibraryPurchase.CreateVendor(Vendor);
        Vendor."SIREN No." := '012345678';
        Vendor."Registration Number" := 'Existing W1';
        Vendor."VAT Registration No." := 'Existing VAT';
        Vendor.Modify(false);

        RegistrationNoFeature.RefreshMigration();
        Migration.SetRange("Record ID", Vendor.RecordId);
        Migration.FindFirst();
        Assert.AreEqual(Migration.Resolution::Pending, Migration.Resolution, 'Different legal identifiers require explicit review.');
        Migration.Resolution := Migration.Resolution::"Keep W1";
        Migration.Modify();
        Vendor."SIREN No." := '001234567';
        Vendor.Modify(false);
        RegistrationNoFeature.RefreshMigration();
        Migration.FindFirst();
        Assert.AreEqual(Migration.Resolution::Pending, Migration.Resolution, 'A changed SIREN must invalidate its earlier review.');

        Migration.Reset();
        Migration.ModifyAll(Resolution, Migration.Resolution::"Keep W1");
        Migration.SetRange("Record ID", Vendor.RecordId);
        Migration.FindFirst();
        Migration.Resolution := Migration.Resolution::"Use Local";
        Migration.Modify();
        FeatureDataUpdateStatus."Feature Key" := RegistrationNoFeature.GetFeatureKey();
        FeatureDataUpdateStatus."Task Id" := CreateGuid();
        RegistrationNoFeature.UpdateData(FeatureDataUpdateStatus);
        RegistrationNoFeature.UpdateData(FeatureDataUpdateStatus);

        Vendor.Get(Vendor."No.");
        Assert.AreEqual('001234567', Vendor."Registration Number", 'Explicit migration must preserve leading zeroes.');
        Assert.AreEqual('001234567', Vendor."SIREN No.", 'Migration must retain compatibility storage.');
        Assert.AreEqual('Existing VAT', Vendor."VAT Registration No.", 'Migration must not change VAT identity.');
        Assert.IsFalse(RegistrationNoFeature.IsEnabled(), 'Migration must not enable the environment feature key.');
    end;

    [Test]
    procedure CompanyLegalReadersAndSIRETConsistencyUseGlobalRegistration()
    var
        TempCompanyInformation: Record "Company Information" temporary;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        TempCompanyInformation."Country/Region Code" := 'FR';
        TempCompanyInformation."Registration No." := '987654321';
        TempCompanyInformation."Registration Number" := '012 345 678';
        TempCompanyInformation."VAT Registration No." := 'Existing VAT';
        LibraryRegistrationNo.SetFeatureEnabled(false);
        Assert.AreEqual(987654321, TempCompanyInformation.GetSIREN(), 'Disabled feature must preserve the legacy company reader.');

        LibraryRegistrationNo.SetFeatureEnabled(true);
        TempCompanyInformation.Validate("SIRET No.", '01234567800012');
        Assert.AreEqual('012 345 678', TempCompanyInformation.GetRegistrationNumber(), 'The stored legal representation must remain unchanged.');
        Assert.AreEqual(12345678, TempCompanyInformation.GetSIREN(), 'The legacy integer API must read the global legal identity.');
        Assert.IsTrue(Format(TempCompanyInformation.GetPartyID()).EndsWith('012345678'), 'French party IDs must retain leading zeroes.');
        Assert.AreEqual('987654321', TempCompanyInformation."Registration No.", 'Legal readers must not overwrite legacy company storage.');
        Assert.AreEqual('Existing VAT', TempCompanyInformation."VAT Registration No.", 'Legal readers must not change VAT identity.');
        Assert.AreEqual('01234567800012', TempCompanyInformation."SIRET No.", 'SIRET remains a separate establishment identifier.');
    end;

    [Test]
    procedure SIRENExportRejectsNarrowingAndPreservesLeadingZeroes()
    begin
        Assert.AreEqual('012345678', RegistrationNoMgtFR.GetSIREN('012 345 678'), 'SIREN conversion must preserve leading zeroes.');
        Assert.AreEqual('', RegistrationNoMgtFR.GetSIREN(''), 'An optional blank identifier must remain blank.');
        asserterror RegistrationNoMgtFR.GetSIREN('01234567800012');
        Assert.ExpectedError('nine-digit SIREN');
        asserterror RegistrationNoMgtFR.GetSIREN('01234567A');
        Assert.ExpectedError('nine-digit SIREN');
        asserterror RegistrationNoMgtFR.GetSIREN(PadStr('012345678', 50, '1'));
        Assert.ExpectedError('nine-digit SIREN');
    end;

    [Test]
    procedure ReportReadersNeverReplaceAnEmptyDocumentSnapshot()
    var
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        LibraryRegistrationNo.SetFeatureEnabled(false);
        Assert.AreEqual('Current local SIREN', RegistrationNoMgtFR.GetRegistrationNoForReport('Posted legal identity', 'Current local SIREN'), 'Disabled feature must preserve legacy report behavior.');
        LibraryRegistrationNo.SetFeatureEnabled(true);
        Assert.IsTrue(RegistrationNoMgtFR.GetRegistrationNoForReport('Posted legal identity', 'Current local SIREN').EndsWith('Posted legal identity'), 'Reports must use the document identity.');
        Assert.IsFalse(RegistrationNoMgtFR.GetRegistrationNoForReport('', 'Current local SIREN').Contains('Current local SIREN'), 'Empty historical snapshots must not fall back to master data.');
    end;

    [Test]
    procedure CompanyRegistrationRequirementDoesNotFallBackToLegacyStorage()
    var
        TempCompanyInformation: Record "Company Information" temporary;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        TempCompanyInformation."Registration No." := '987654321';
        LibraryRegistrationNo.SetFeatureEnabled(false);
        RegistrationNoMgtFR.CheckCompanyRegistrationNo(TempCompanyInformation);
        LibraryRegistrationNo.SetFeatureEnabled(true);
        asserterror RegistrationNoMgtFR.CheckCompanyRegistrationNo(TempCompanyInformation);
        Assert.ExpectedError(TempCompanyInformation.FieldCaption("Registration Number"));
    end;
}
