// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.Registration.Test;

using Microsoft.Foundation.Company;
using Microsoft.Foundation.Registration;
using System.Environment.Configuration;

codeunit 144027 "Registration Migration FI Test"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        RegistrationNoFeature: Codeunit "Registration No. Feature";

    [Test]
    procedure BusinessIdentityRequiresExplicitMigration()
    var
        CompanyInformation: Record "Company Information";
        Migration: Record "Registration No. Migration";
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        // [FEATURE] [Registration No.] [Migration] [FI]
        // [SCENARIO] The Finnish business identity requires an explicit migration decision before activation.
        // [GIVEN] Global registration numbers are disabled and the company has only a Finnish business identity.
        LibraryRegistrationNo.SetFeatureEnabled(false);
        CompanyInformation.Get();
        CompanyInformation."Registration No." := '';
        CompanyInformation."Business Identity Code" := '0123456-7';
        CompanyInformation."Registration Number" := '';
        CompanyInformation.Modify(false);

        // [GIVEN] Refreshing migration discovers the business identity as a candidate awaiting review.
        RegistrationNoFeature.RefreshMigration();

        Migration.SetRange("Record ID", CompanyInformation.RecordId);
        Migration.FindFirst();
        Migration.TestField("Local Field No.", CompanyInformation.FieldNo("Business Identity Code"));
        Migration.TestField("Local Registration No.", CompanyInformation."Business Identity Code");
        Migration.TestField(Resolution, Migration.Resolution::Pending);

        // [GIVEN] A feature data update is requested without resolving the pending candidate.
        FeatureDataUpdateStatus."Feature Key" := RegistrationNoFeature.GetFeatureKey();
        FeatureDataUpdateStatus."Task Id" := CreateGuid();

        // [WHEN] The feature data update attempts to apply the migration.
        asserterror RegistrationNoFeature.UpdateData(FeatureDataUpdateStatus);

        // [THEN] Activation is blocked until a migration resolution is selected.
        Assert.ExpectedError('choose a resolution before activating');
    end;

    [Test]
    procedure ExplicitMigrationPreservesBusinessAndTaxIdentities()
    var
        CompanyInformation: Record "Company Information";
        Migration: Record "Registration No. Migration";
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        RegistrationNoMgt: Codeunit "Registration No. Mgt.";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        SnapshotNo: Text[50];
        SnapshotCountry: Code[10];
    begin
        // [FEATURE] [Registration No.] [Migration] [FI]
        // [SCENARIO] Explicit migration is repeatable and preserves Finnish, legacy, and VAT identities through activation.
        // [GIVEN] The company has distinct Finnish business, global registration, legacy registration, and VAT values.
        LibraryRegistrationNo.SetFeatureEnabled(false);
        CompanyInformation.Get();
        CompanyInformation."Registration No." := 'LEGACY-W1';
        CompanyInformation."Business Identity Code" := '0123456-7';
        CompanyInformation."Registration Number" := 'Existing global';
        CompanyInformation."Country/Region Code" := 'FI';
        CompanyInformation."VAT Registration No." := 'FI01234567';
        CompanyInformation.Modify(false);

        // [GIVEN] The company's migration candidate is explicitly approved to use the Finnish business identity.
        RegistrationNoFeature.RefreshMigration();
        Migration.ModifyAll(Resolution, Migration.Resolution::"Keep W1");
        Migration.SetRange("Record ID", CompanyInformation.RecordId);
        Migration.FindFirst();
        Migration.Resolution := Migration.Resolution::"Use Local";
        Migration.Modify();
        FeatureDataUpdateStatus."Feature Key" := RegistrationNoFeature.GetFeatureKey();
        FeatureDataUpdateStatus."Task Id" := CreateGuid();

        // [WHEN] The approved migration is applied twice.
        RegistrationNoFeature.UpdateData(FeatureDataUpdateStatus);
        RegistrationNoFeature.UpdateData(FeatureDataUpdateStatus);

        // [THEN] The global registration is migrated without changing compatibility or tax storage or enabling the feature.
        CompanyInformation.Get();
        CompanyInformation.TestField("Registration Number", '0123456-7');
        CompanyInformation.TestField("Business Identity Code", '0123456-7');
        CompanyInformation.TestField("Registration No.", 'LEGACY-W1');
        CompanyInformation.TestField("VAT Registration No.", 'FI01234567');
        Assert.IsFalse(RegistrationNoFeature.IsEnabled(), 'Migrating data must not itself enable the feature.');

        // [WHEN] Global registration numbers are enabled after migration.
        LibraryRegistrationNo.SetFeatureEnabled(true);

        // [THEN] Live company readers and document snapshots retain the migrated Finnish identity and country.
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
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        // [FEATURE] [Registration No.] [Migration] [FI]
        // [SCENARIO] Matching or empty Finnish business identities never cause migration from unrelated legacy registration.
        // [GIVEN] The global registration already matches the Finnish business identity but differs from the legacy value.
        LibraryRegistrationNo.SetFeatureEnabled(false);
        CompanyInformation.Get();
        CompanyInformation."Registration No." := 'UNRELATED-W1';
        CompanyInformation."Business Identity Code" := '0123456-7';
        CompanyInformation."Registration Number" := CompanyInformation."Business Identity Code";
        CompanyInformation.Modify(false);

        // [WHEN] Migration candidates are refreshed.
        RegistrationNoFeature.RefreshMigration();

        // [THEN] The matching Finnish identity produces no candidate for the unrelated legacy value.
        Migration.SetRange("Record ID", CompanyInformation.RecordId);
        Assert.IsTrue(Migration.IsEmpty(), 'An already migrated business identity must not fall back to a different legacy field.');

        // [GIVEN] The Finnish business identity is cleared while the unrelated legacy registration remains.
        CompanyInformation."Business Identity Code" := '';
        CompanyInformation.Modify(false);

        // [WHEN] Migration candidates are refreshed again.
        RegistrationNoFeature.RefreshMigration();

        // [THEN] An empty Finnish identity still produces no candidate for the unrelated legacy value.
        Assert.IsTrue(Migration.IsEmpty(), 'An empty business identity must not migrate a different legacy field.');
    end;
}
