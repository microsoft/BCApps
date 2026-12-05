// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.Registration.Test;

using Microsoft.Foundation.Company;
using Microsoft.Foundation.Registration;
using System.Environment.Configuration;

codeunit 139937 "Registration Migration FI Test"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        RegistrationNoFeature: Codeunit "Registration No. Feature";

    [Test]
    procedure BusinessIdentityRequiresExplicitMigration()
    var
        CompanyInformation: Record "Company Information";
        Migration: Record "Registration No. Migration";
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
    begin
        LibraryRegistrationNo.SetFeatureEnabled(false);
        CompanyInformation.Get();
        CompanyInformation."Registration No." := '';
        CompanyInformation."Business Identity Code" := '0123456-7';
        CompanyInformation."Registration Number" := '';
        CompanyInformation.Modify(false);

        RegistrationNoFeature.RefreshMigration();

        Migration.SetRange("Record ID", CompanyInformation.RecordId);
        Migration.FindFirst();
        Migration.TestField("Local Field No.", CompanyInformation.FieldNo("Business Identity Code"));
        Migration.TestField("Local Registration No.", CompanyInformation."Business Identity Code");
        Migration.TestField(Resolution, Migration.Resolution::Pending);
        FeatureDataUpdateStatus."Feature Key" := RegistrationNoFeature.GetFeatureKey();
        FeatureDataUpdateStatus."Task Id" := CreateGuid();
        asserterror RegistrationNoFeature.UpdateData(FeatureDataUpdateStatus);
        Assert.ExpectedError('choose a resolution before activating');
    end;

    [Test]
    procedure ExplicitMigrationPreservesBusinessAndTaxIdentities()
    var
        CompanyInformation: Record "Company Information";
        Migration: Record "Registration No. Migration";
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        RegistrationNoMgt: Codeunit "Registration No. Mgt.";
        SnapshotNo: Text[50];
        SnapshotCountry: Code[10];
    begin
        LibraryRegistrationNo.SetFeatureEnabled(false);
        CompanyInformation.Get();
        CompanyInformation."Registration No." := 'LEGACY-W1';
        CompanyInformation."Business Identity Code" := '0123456-7';
        CompanyInformation."Registration Number" := 'Existing global';
        CompanyInformation."Country/Region Code" := 'FI';
        CompanyInformation."VAT Registration No." := 'FI01234567';
        CompanyInformation.Modify(false);
        RegistrationNoFeature.RefreshMigration();
        Migration.ModifyAll(Resolution, Migration.Resolution::"Keep W1");
        Migration.SetRange("Record ID", CompanyInformation.RecordId);
        Migration.FindFirst();
        Migration.Resolution := Migration.Resolution::"Use Local";
        Migration.Modify();
        FeatureDataUpdateStatus."Feature Key" := RegistrationNoFeature.GetFeatureKey();
        FeatureDataUpdateStatus."Task Id" := CreateGuid();

        RegistrationNoFeature.UpdateData(FeatureDataUpdateStatus);
        RegistrationNoFeature.UpdateData(FeatureDataUpdateStatus);

        CompanyInformation.Get();
        CompanyInformation.TestField("Registration Number", '0123456-7');
        CompanyInformation.TestField("Business Identity Code", '0123456-7');
        CompanyInformation.TestField("Registration No.", 'LEGACY-W1');
        CompanyInformation.TestField("VAT Registration No.", 'FI01234567');
        Assert.IsFalse(RegistrationNoFeature.IsEnabled(), 'Migrating data must not itself enable the feature.');

        LibraryRegistrationNo.SetFeatureEnabled(true);
        Assert.AreEqual('0123456-7', CompanyInformation.GetRegistrationNumber(), 'Activation must retain the Finnish business identity.');
        RegistrationNoMgt.GetCompanyRegistrationSnapshot(SnapshotNo, SnapshotCountry);
        Assert.AreEqual('0123456-7', SnapshotNo, 'Company snapshots must retain the migrated business identity.');
        Assert.AreEqual('FI', SnapshotCountry, 'Company snapshots must retain the registration country.');
    end;

    [Test]
    procedure MatchingOrEmptyBusinessIdentityDoesNotUseLegacyRegistration()
    var
        CompanyInformation: Record "Company Information";
        Migration: Record "Registration No. Migration";
    begin
        LibraryRegistrationNo.SetFeatureEnabled(false);
        CompanyInformation.Get();
        CompanyInformation."Registration No." := 'UNRELATED-W1';
        CompanyInformation."Business Identity Code" := '0123456-7';
        CompanyInformation."Registration Number" := CompanyInformation."Business Identity Code";
        CompanyInformation.Modify(false);

        RegistrationNoFeature.RefreshMigration();

        Migration.SetRange("Record ID", CompanyInformation.RecordId);
        Assert.IsTrue(Migration.IsEmpty(), 'An already migrated business identity must not fall back to a different legacy field.');

        CompanyInformation."Business Identity Code" := '';
        CompanyInformation.Modify(false);

        RegistrationNoFeature.RefreshMigration();

        Assert.IsTrue(Migration.IsEmpty(), 'An empty business identity must not migrate a different legacy field.');
    end;
}
