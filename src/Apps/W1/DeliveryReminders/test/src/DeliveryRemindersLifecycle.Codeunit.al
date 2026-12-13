#pragma warning disable AL0432
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Foundation.Reporting;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;
using System.Environment.Configuration;
using System.Reflection;
using System.TestLibraries.Upgrade;
using System.Upgrade;
using System.Utilities;

codeunit 148850 "Delivery Reminders Lifecycle"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;
    RequiredTestIsolation = Codeunit;

    var
        Assert: Codeunit Assert;
        Migration: Codeunit "Delivery Reminders Migration";
        FailInitialization: Boolean;
        InitializationFailedErr: Label 'Delivery reminder initialization failed for testing.', Locked = true;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DefaultsAreInitializedWithoutDocuments()
    var
        ReportSelections: Record "Report Selections";
    begin
        Initialize();
        DeleteNewReportSelections();

        Migration.Migrate();

        ReportSelections.Get(Enum::"Report Selection Usage"::"Delivery Reminder Test DR", '1');
        Assert.AreEqual(Report::"Purch. Deliv. Rem. - Test", ReportSelections."Report ID", 'The test report must be initialized.');
        ReportSelections.Get(Enum::"Report Selection Usage"::"Issued Delivery Reminder DR", '1');
        Assert.AreEqual(Report::"Issued Purch. Deliv. Reminder", ReportSelections."Report ID", 'The issued report must be initialized.');
        Assert.IsTrue(Migration.IsComplete(), 'Initialization must complete even without legacy documents.');
#if CLEAN30
        AssertApplicationAreas(true);
#endif
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure FailedInitializationDoesNotMarkMigrationComplete()
    var
        FailureSubscriber: Codeunit "Delivery Reminders Lifecycle";
    begin
        Initialize();
        DeleteNewReportSelections();
        Commit();
        FailureSubscriber.SetFailInitialization();
        BindSubscription(FailureSubscriber);

        asserterror Migration.Migrate();

        Assert.ExpectedError(InitializationFailedErr);
        UnbindSubscription(FailureSubscriber);
        Assert.IsFalse(Migration.IsComplete(), 'The migration tag must not be written before initialization succeeds.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DormantPurchaseUsagesSelectTheirOwnReportConfiguration()
    var
        ReportSelections: Record "Report Selections";
        Management: Codeunit "Delivery Reminders Mgt.";
        ReportSelectionPurchase: TestPage "Report Selection - Purchase";
    begin
        Initialize();
        DeleteNewReportSelections();
        Assert.IsFalse(Management.IsEnabled(), 'The replacement must be dormant for this metadata test.');
        ReportSelections.Init();
        ReportSelections.Usage := Enum::"Report Selection Usage"::"Delivery Reminder Test DR";
        ReportSelections.Sequence := '1';
        ReportSelections."Report ID" := Report::"Purch. Deliv. Rem. - Test";
        ReportSelections.Insert();
        ReportSelections.Usage := Enum::"Report Selection Usage"::"Issued Delivery Reminder DR";
        ReportSelections."Report ID" := Report::"Issued Purch. Deliv. Reminder";
        Clear(ReportSelections.SystemId);
        ReportSelections.Insert();

        ReportSelectionPurchase.OpenEdit();
        ReportSelectionPurchase.ReportUsage2.SetValue(Enum::"Report Selection Usage Purchase"::Order);
        ReportSelectionPurchase.ReportUsage2.SetValue(Enum::"Report Selection Usage Purchase"::"Delivery Reminder Test DR");
        ReportSelectionPurchase.First();
        ReportSelectionPurchase."Report ID".AssertEquals(Report::"Purch. Deliv. Rem. - Test");
        ReportSelectionPurchase.ReportUsage2.SetValue(Enum::"Report Selection Usage Purchase"::"Issued Delivery Reminder DR");
        ReportSelectionPurchase.First();
        ReportSelectionPurchase."Report ID".AssertEquals(Report::"Issued Purch. Deliv. Reminder");
        ReportSelectionPurchase.Close();
    end;

#if not CLEAN30
    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DataUpdateIsRequiredWithoutLegacyDocuments()
    var
        Feature: Codeunit "Delivery Reminders Feature";
    begin
        Initialize();

        Assert.IsTrue(Feature.IsDataUpdateRequired(), 'The data update must not depend on the legacy document count.');

        Assert.IsFalse(Migration.IsComplete(), 'Checking whether an update is required must not mark it complete.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure PendingDACHInstallationDoesNotMigrate()
    var
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        Management: Codeunit "Delivery Reminders Mgt.";
        FeatureLibrary: Codeunit "DR Test Library";
    begin
        Initialize();
        if not Management.IsDACH() then
            exit;
        FeatureLibrary.DisableFeature();
        if FeatureDataUpdateStatus.Get(Management.GetFeatureKeyId(), CompanyName()) then
            FeatureDataUpdateStatus.Delete();

        Migration.InitializeCompany();

        Assert.IsFalse(Migration.IsComplete(), 'A pending DACH feature must not migrate or set a completion tag.');
        Assert.IsFalse(Management.IsEnabled(), 'Pending initialization must not enable the replacement.');
        AssertApplicationAreas(false);
        FeatureLibrary.RestoreFeature();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure EnabledDACHInstallationCompletesPendingCompanyUpdate()
    var
        FeatureKey: Record "Feature Key";
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        Management: Codeunit "Delivery Reminders Mgt.";
        FeatureManagementFacade: Codeunit "Feature Management Facade";
        FeatureLibrary: Codeunit "DR Test Library";
    begin
        Initialize();
        if not Management.IsDACH() then
            exit;
        FeatureLibrary.EnableFeature();
        Assert.IsTrue(Management.GetFeatureKey(FeatureKey), 'The feature library must supply the key.');
        FeatureManagementFacade.GetFeatureDataUpdateStatus(FeatureKey, FeatureDataUpdateStatus);
        FeatureDataUpdateStatus."Data Update Required" := true;
        FeatureDataUpdateStatus."Feature Status" := FeatureDataUpdateStatus."Feature Status"::Pending;
        FeatureDataUpdateStatus.Modify();
        Assert.IsFalse(Management.IsEnabled(), 'A simulated enabled key must not bypass pending migration and data update.');

        Migration.InitializeCompany();

        FeatureDataUpdateStatus.Get(Management.GetFeatureKeyId(), CompanyName());
        FeatureDataUpdateStatus.TestField("Feature Status", FeatureDataUpdateStatus."Feature Status"::Complete);
        Assert.IsTrue(Migration.IsComplete(), 'An already opted-in company must migrate during install or upgrade.');
        Assert.IsTrue(Management.IsEnabled(), 'Installation must complete the framework status as well as the migration tag.');
        AssertApplicationAreas(true);
        FeatureLibrary.RestoreFeature();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure EnabledFeatureRemainsDormantUntilDataUpdateCompletes()
    var
        FeatureKey: Record "Feature Key";
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        Management: Codeunit "Delivery Reminders Mgt.";
        FeatureManagementFacade: Codeunit "Feature Management Facade";
        FeatureLibrary: Codeunit "DR Test Library";
    begin
        // [SCENARIO] Simulating an enabled feature does not bypass the framework's pending data update.
        Initialize();
        if not Management.IsDACH() then
            exit;

        // [GIVEN] A simulated enabled key whose framework status is still pending.
        FeatureLibrary.EnableFeature();
        Assert.IsTrue(Management.GetFeatureKey(FeatureKey), 'The feature library must supply the key.');
        FeatureManagementFacade.GetFeatureDataUpdateStatus(FeatureKey, FeatureDataUpdateStatus);
        FeatureDataUpdateStatus."Data Update Required" := true;
        FeatureDataUpdateStatus."Feature Status" := FeatureDataUpdateStatus."Feature Status"::Pending;
        FeatureDataUpdateStatus.Modify();

        // [WHEN] The migration finishes without completing the framework data update.
        Migration.Migrate();

        // [THEN] The migration tag alone does not enable the replacement or its application areas.
        Assert.IsTrue(Migration.IsComplete(), 'The migration must be complete for this readiness check.');
        Assert.IsFalse(Management.IsEnabled(), 'An enabled key and migration tag must not bypass a pending data update.');
        AssertApplicationAreas(false);
        FeatureLibrary.RestoreFeature();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ActivationRefreshesStoredApplicationAreasAfterTheKeyIsSaved()
    var
        FeatureKey: Record "Feature Key";
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        ExperienceTierSetup: Record "Experience Tier Setup";
        ApplicationAreaSetup: Record "Application Area Setup";
        Management: Codeunit "Delivery Reminders Mgt.";
        FeatureManagementFacade: Codeunit "Feature Management Facade";
        ApplicationAreaMgmtFacade: Codeunit "Application Area Mgmt. Facade";
        FeatureLibrary: Codeunit "DR Test Library";
    begin
        Initialize();
        if not Management.IsDACH() then
            exit;
        FeatureLibrary.DisableFeature();
        Assert.IsTrue(Management.GetFeatureKey(FeatureKey), 'The feature library must supply the key.');
        ExperienceTierSetup.Init();
        ExperienceTierSetup."Company Name" := CopyStr(CompanyName(), 1, MaxStrLen(ExperienceTierSetup."Company Name"));
        ExperienceTierSetup.Essential := true;
        if not ExperienceTierSetup.Insert() then
            ExperienceTierSetup.Modify();
        FeatureManagementFacade.GetFeatureDataUpdateStatus(FeatureKey, FeatureDataUpdateStatus);

        FeatureManagementFacade.UpdateData(FeatureDataUpdateStatus);
        FeatureDataUpdateStatus.TestField("Feature Status", FeatureDataUpdateStatus."Feature Status"::Complete);

        Assert.IsTrue(ApplicationAreaMgmtFacade.GetApplicationAreaSetupRecFromCompany(ApplicationAreaSetup, CompanyName()), 'The experience setup must exist.');
        Assert.IsFalse(ApplicationAreaSetup.DeliveryReminders, 'Data migration alone must not enable the replacement navigation.');
        FeatureLibrary.EnableFeature();

        ApplicationAreaSetup.Get(CompanyName(), '', '');
        Assert.IsTrue(ApplicationAreaSetup.DeliveryReminders, 'Saving the enabled key must refresh navigation after the data update completed.');
        FeatureLibrary.RestoreFeature();
    end;
#endif

#if not CLEANSCHEMA33
    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure LegacyTermPreservesIdentityAndDoesNotOverwriteOnRetry()
    var
        Term: Record "Purch. Deliv. Rem. Term";
        TableMetadata: Record "Table Metadata";
        Source: RecordRef;
        SourceField: FieldRef;
        SourceId: Guid;
    begin
        Initialize();
        if not TableMetadata.Get(5005276) then
            exit;
        Source.Open(5005276);
        Source.Init();
        SourceField := Source.Field(1);
        SourceField.Value := 'DRMIGTEST';
        SourceField := Source.Field(2);
        SourceField.Value := 'Legacy delivery reminder terms';
        Source.Insert(false);
        SourceField := Source.Field(Source.SystemIdNo);
        SourceId := SourceField.Value;
        Source.Close();

        Migration.Migrate();

        Term.Get('DRMIGTEST');
        Assert.AreEqual(SourceId, Term.SystemId, 'Migration must retain the legacy SystemId.');
        Assert.AreEqual('Legacy delivery reminder terms', Term.Description, 'Normal non-key fields must be copied.');
        Term.Description := 'App-owned change';
        Term.Modify(false);
        Initialize();

        Migration.Migrate();

        Term.Get('DRMIGTEST');
        Assert.AreEqual('App-owned change', Term.Description, 'Retry must not overwrite an existing destination record.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure LegacyVendorSetupDoesNotOverwriteAppOwnedSetup()
    var
        Vendor: Record Vendor;
        VendorRef: RecordRef;
        LegacyField: FieldRef;
    begin
        Initialize();
        VendorRef.Open(Database::Vendor);
        if not VendorRef.FieldExist(5005270) then begin
            VendorRef.Close();
            exit;
        end;
        VendorRef.Close();
        Vendor.Init();
        Vendor."No." := 'DR-MIGRATION-TEST';
        Vendor."Delivery Reminder Terms DR" := 'APP';
        Vendor.Insert(false);
        VendorRef.GetTable(Vendor);
        LegacyField := VendorRef.Field(5005270);
        LegacyField.Value := 'LEGACY';
        VendorRef.Modify();
        VendorRef.Close();
        Vendor.Init();
        Vendor."No." := 'DR-MIGRATION-EMPTY';
        Vendor.Insert(false);
        VendorRef.GetTable(Vendor);
        LegacyField := VendorRef.Field(5005270);
        LegacyField.Value := 'LEGACY';
        VendorRef.Modify();
        VendorRef.Close();

        Migration.Migrate();

        Vendor.Get('DR-MIGRATION-TEST');
        Assert.AreEqual('APP', Vendor."Delivery Reminder Terms DR", 'Existing app-owned setup must be retained.');
        Vendor.Get('DR-MIGRATION-EMPTY');
        Assert.AreEqual('LEGACY', Vendor."Delivery Reminder Terms DR", 'An unset destination field must receive the legacy setup.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure CopiesLegacyReportChoicesWithoutChangingSource()
    var
        Source: Record "Report Selections";
        Destination: Record "Report Selections";
#if not CLEAN30
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        Feature: Codeunit "Delivery Reminders Feature";
#endif
    begin
        Initialize();
        Source.SetRange(Usage, Enum::"Report Selection Usage".FromInteger(5005272));
        Source.DeleteAll();
        DeleteNewReportSelections();
        Source.Init();
        Source.Usage := Enum::"Report Selection Usage".FromInteger(5005272);
        Source.Sequence := '1';
        Source."Report ID" := 5005272;
        Source.Insert();
        Source.Sequence := '2';
        Source."Report ID" := Report::"Standard Purchase - Order";
        Source."Report Layout Name" := 'Custom layout';
        Source.Insert();

#if not CLEAN30
        Feature.UpdateData(FeatureDataUpdateStatus);
#else
        Migration.Migrate();
#endif

        Destination.Get(Enum::"Report Selection Usage"::"Delivery Reminder Test DR", '1');
        Assert.AreEqual(Report::"Purch. Deliv. Rem. - Test", Destination."Report ID", 'The standard legacy report must map to the app report.');
        Destination.Get(Enum::"Report Selection Usage"::"Delivery Reminder Test DR", '2');
        Assert.AreEqual(Report::"Standard Purchase - Order", Destination."Report ID", 'A custom report ID must be retained.');
        Assert.AreEqual('Custom layout', Destination."Report Layout Name", 'A custom layout selection must be retained.');
        Source.Get(Enum::"Report Selection Usage".FromInteger(5005272), '1');
        Assert.AreEqual(5005272, Source."Report ID", 'Migration must leave the legacy report configuration untouched.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure CopiesNotesToNewRecordIdsWithoutCrossCompanyCopiesOrRetryDuplicates()
    var
        TableMetadata: Record "Table Metadata";
        Term: Record "Purch. Deliv. Rem. Term";
        SourceLink: Record "Record Link";
        OtherCompanyLink: Record "Record Link";
        DestinationLink: Record "Record Link";
        RecordLinkManagement: Codeunit "Record Link Management";
        SourceRecordId: RecordId;
        Source: RecordRef;
        SourceField: FieldRef;
        DestinationLinkId: Integer;
    begin
        Initialize();
        if not TableMetadata.Get(5005276) then
            exit;
        Source.Open(5005276);
        Source.Init();
        SourceField := Source.Field(1);
        SourceField.Value := 'DRLINKTEST';
        Source.Insert(false);
        SourceRecordId := Source.RecordId();
        Source.Close();
        SourceLink.Init();
        SourceLink."Record ID" := SourceRecordId;
        SourceLink.Company := CopyStr(CompanyName(), 1, MaxStrLen(SourceLink.Company));
        SourceLink.Type := SourceLink.Type::Note;
        SourceLink.Description := 'Legacy delivery reminder note';
        SourceLink.URL1 := 'https://example.invalid/delivery-reminder';
        SourceLink.Created := CurrentDateTime();
        SourceLink."User ID" := CopyStr(UserId(), 1, MaxStrLen(SourceLink."User ID"));
        SourceLink.Notify := true;
        RecordLinkManagement.WriteNote(SourceLink, 'Original note content');
        SourceLink.Insert(false);
        OtherCompanyLink := SourceLink;
        OtherCompanyLink."Link ID" := 0;
        OtherCompanyLink.Company := 'OTHER-DR-COMPANY';
        Clear(OtherCompanyLink.SystemId);
        OtherCompanyLink.Insert(false);

        Migration.Migrate();

        Term.Get('DRLINKTEST');
        DestinationLink.SetRange("Record ID", Term.RecordId());
        Assert.AreEqual(1, DestinationLink.Count(), 'Only links belonging to the current company may be copied.');
        DestinationLink.FindFirst();
        DestinationLink.CalcFields(Note);
        Assert.AreEqual(SourceLink.Company, DestinationLink.Company, 'The company must be retained.');
        Assert.AreEqual(SourceLink.Type, DestinationLink.Type, 'The link type must be retained.');
        Assert.AreEqual(SourceLink.Created, DestinationLink.Created, 'The creation time must be retained.');
        Assert.AreEqual(SourceLink."User ID", DestinationLink."User ID", 'The author must be retained.');
        Assert.AreEqual(SourceLink.Notify, DestinationLink.Notify, 'Notification settings must be retained.');
        Assert.AreEqual(SourceLink.URL1, DestinationLink.URL1, 'The link URL must be retained.');
        Assert.AreEqual(SourceLink.Description, DestinationLink.Description, 'The link description must be retained.');
        Assert.AreEqual('Original note content', RecordLinkManagement.ReadNote(DestinationLink), 'The complete note BLOB must be copied.');
        DestinationLinkId := DestinationLink."Link ID";
        RecordLinkManagement.WriteNote(DestinationLink, 'App-owned note edit');
        DestinationLink.Modify(false);
        Initialize();

        Migration.Migrate();

        Assert.AreEqual(1, DestinationLink.Count(), 'Retry must not duplicate migrated links.');
        DestinationLink.Get(DestinationLinkId);
        DestinationLink.CalcFields(Note);
        Assert.AreEqual('App-owned note edit', RecordLinkManagement.ReadNote(DestinationLink), 'Retry must preserve edits to the app-owned note.');
        SourceLink.Get(SourceLink."Link ID");
        Assert.AreEqual(Format(SourceRecordId), Format(SourceLink."Record ID"), 'The original legacy link must not be changed.');
        SourceLink.Description := 'A stale legacy note edit';
        asserterror SourceLink.Modify(false);
        Assert.ExpectedError('This delivery reminder has moved to the Delivery Reminders app.');
    end;
#endif

    internal procedure SetFailInitialization()
    begin
        FailInitialization := true;
    end;

    local procedure Initialize()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Delivery Reminders Upgrade Tag";
        UpgradeTagLibrary: Codeunit "Upgrade Tag Library";
    begin
        if UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()) then
            UpgradeTagLibrary.DeleteUpgradeTag(Tags.GetMigrationTag(), CopyStr(CompanyName(), 1, 30));
    end;

    local procedure DeleteNewReportSelections()
    var
        ReportSelections: Record "Report Selections";
    begin
        ReportSelections.SetFilter(Usage, '%1|%2',
            Enum::"Report Selection Usage"::"Delivery Reminder Test DR", Enum::"Report Selection Usage"::"Issued Delivery Reminder DR");
        ReportSelections.DeleteAll();
    end;

    local procedure AssertApplicationAreas(ExpectedEnabled: Boolean)
    var
        TempApplicationAreaSetup: Record "Application Area Setup" temporary;
        ApplicationAreaMgmtFacade: Codeunit "Application Area Mgmt. Facade";
    begin
        ApplicationAreaMgmtFacade.GetBasicApplicationAreas(TempApplicationAreaSetup);
        Assert.AreEqual(ExpectedEnabled, TempApplicationAreaSetup.DeliveryReminders, 'Basic experience must reflect replacement readiness.');
        Clear(TempApplicationAreaSetup);
        ApplicationAreaMgmtFacade.GetEssentialExperienceAppAreas(TempApplicationAreaSetup);
        Assert.AreEqual(ExpectedEnabled, TempApplicationAreaSetup.DeliveryReminders, 'Essential experience must reflect replacement readiness.');
        Clear(TempApplicationAreaSetup);
        ApplicationAreaMgmtFacade.GetPremiumExperienceAppAreas(TempApplicationAreaSetup);
        Assert.AreEqual(ExpectedEnabled, TempApplicationAreaSetup.DeliveryReminders, 'Premium experience must reflect replacement readiness.');
    end;

    [EventSubscriber(ObjectType::Table, Database::"Report Selections", 'OnBeforeInsertEvent', '', false, false)]
    local procedure FailReportInitialization(var Rec: Record "Report Selections"; RunTrigger: Boolean)
    begin
        if FailInitialization and (Rec.Usage = Rec.Usage::"Delivery Reminder Test DR") then
            Error(InitializationFailedErr);
    end;
}
#pragma warning restore AL0432
