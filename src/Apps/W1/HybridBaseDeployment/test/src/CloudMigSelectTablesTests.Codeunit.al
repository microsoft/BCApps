// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.DataMigration.Tests;

using Microsoft.DataMigration;
using System.Environment;
using System.Environment.Configuration;
using System.Integration;
using System.Security.AccessControl;

codeunit 148498 "Cloud Mig Select Tables Tests"
{
    // [FEATURE] [Cloud Migration] [Table Selection]
    Subtype = Test;
    TestPermissions = Disabled;
    TestType = UnitTest;

    var
        Assert: Codeunit Assert;
        LibraryHybridManagement: Codeunit "Library - Hybrid Management";
        Initialized: Boolean;
        TableNotMarkedForDeltaSyncErr: Label 'Table %1 was not correctly marked for delta sync', Comment = '%1 - Table ID';
        IntelligentCloudStatusRecordNotFoundErr: Label 'Intelligent cloud status record for table %1 not found', Comment = '%1 - Table ID';
        TableNotMarkedForReplicationErr: Label 'Table %1 was not correctly marked for replication', Comment = '%1 - Table ID';

    local procedure Initialize()
    var
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
        HybridDeploymentSetup: Record "Hybrid Deployment Setup";
        HybridReplicationSummary: Record "Hybrid Replication Summary";
        HybridReplicationDetail: Record "Hybrid Replication Detail";
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
    begin
        if not Initialized then begin
            HybridDeploymentSetup.DeleteAll();
            HybridDeploymentSetup."Handler Codeunit ID" := Codeunit::"Library - Hybrid Management";
            HybridDeploymentSetup.Insert();
            BindSubscription(LibraryHybridManagement);

            IntelligentCloudStatus.SetRange("Table Id", 2000000000, 2000100000);
            IntelligentCloudStatus.DeleteAll();
        end;

        HybridReplicationDetail.DeleteAll();
        HybridReplicationSummary.DeleteAll();
        IntelligentCloudSetup.DeleteAll();
        Initialized := true;
    end;

    [Test]
    procedure TestIncludingTableInReplication()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        CloudMigSelectTables: TestPage "Cloud Mig - Select Tables";
        PreviousLogEntryNo: Integer;
    begin
        // [SCENARIO] Including an excluded table enables replication and records the change.
        // [GIVEN] An excluded table is selected and replication-rule changes are allowed.
        InitializeReplicationTest(false, IntelligentCloudStatus, CloudMigSelectTables, PreviousLogEntryNo);

        // [WHEN] The user includes the selected table.
        CloudMigSelectTables.IncludeTablesInMigration.Invoke();

        // [THEN] Replication is enabled and the change is logged.
        VerifyReplicateDataProperty(CloudMigSelectTables, true, IntelligentCloudStatus."Table Id");

        RestoreReplicationTestStatus(IntelligentCloudStatus, false, PreviousLogEntryNo);
    end;

    [Test]
    procedure TestResetIncludedTableToDefault()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        CloudMigSelectTables: TestPage "Cloud Mig - Select Tables";
        PreviousLogEntryNo: Integer;
    begin
        // [SCENARIO] Resetting an inclusion restores the original excluded setting.
        // [GIVEN] A table originally excluded from replication has been included.
        InitializeReplicationTest(false, IntelligentCloudStatus, CloudMigSelectTables, PreviousLogEntryNo);
        CloudMigSelectTables.IncludeTablesInMigration.Invoke();
        VerifyReplicateDataProperty(CloudMigSelectTables, true, IntelligentCloudStatus."Table Id");

        // [WHEN] The user resets the selected table's replication rules.
        CloudMigSelectTables.ResetToDefault.Invoke();

        // [THEN] The original excluded setting is restored and the reset is logged.
        VerifyReplicateDataProperty(CloudMigSelectTables, false, IntelligentCloudStatus."Table Id");

        RestoreReplicationTestStatus(IntelligentCloudStatus, false, PreviousLogEntryNo);
    end;

    [Test]
    procedure TestReportLayoutExcludeThenInclude()
    var
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CloudMigSelectTables: TestPage "Cloud Mig - Select Tables";
    begin
        // [SCENARIO] A platform-enabled report-layout table can be excluded and included again.
        Initialize();

        // [GIVEN] The table-selection page contains the report-layout table and allows changes.
        LibraryHybridManagement.SetCanModifyDataReplicationRules(true);
        HybridCloudManagement.RefreshIntelligentCloudStatusTable();
        OpenCloudMigSelectTablesPage(CloudMigSelectTables);
        CloudMigSelectTables.Filter.SetFilter("Table Id", Format(Database::"Tenant Report Layout"));

        // [WHEN] The user excludes the report-layout table.
        CloudMigSelectTables.ExcludeTablesFromMigration.Invoke();

        // [THEN] Replication is disabled and the change is logged.
        VerifyReplicateDataProperty(CloudMigSelectTables, false, Database::"Tenant Report Layout");

        // [WHEN] The user includes the report-layout table again.
        CloudMigSelectTables.IncludeTablesInMigration.Invoke();

        // [THEN] Replication is enabled and the change is logged.
        VerifyReplicateDataProperty(CloudMigSelectTables, true, Database::"Tenant Report Layout");
    end;

    [Test]
    procedure TestProtectedTableExcludeThenIncludeRejected()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        CloudMigOverrideLog: Record "Cloud Migration Override Log";
        CloudMigSelectTables: TestPage "Cloud Mig - Select Tables";
        PreviousLogEntryNo: Integer;
        PreviousReplicateData: Boolean;
        StatusExisted: Boolean;
    begin
        // [SCENARIO] A wrongly included protected table is visible for exclusion but cannot be included again.
        Initialize();
        LibraryHybridManagement.SetCanModifyDataReplicationRules(true);
        if CloudMigOverrideLog.FindLast() then
            PreviousLogEntryNo := CloudMigOverrideLog."Primary Key";

        // [GIVEN] A protected table has replication enabled in its persisted status row.
        StatusExisted := IntelligentCloudStatus.Get('Access Control', '');
        if StatusExisted then begin
            PreviousReplicateData := IntelligentCloudStatus."Replicate Data";
            IntelligentCloudStatus.Delete();
        end else begin
            IntelligentCloudStatus.Init();
            IntelligentCloudStatus."Table Name" := 'Access Control';
            IntelligentCloudStatus."Table Id" := Database::"Access Control";
        end;

        LibraryHybridManagement.InsertEnabledProtectedStatus(IntelligentCloudStatus);
        OpenCloudMigSelectTablesPage(CloudMigSelectTables);
        CloudMigSelectTables.Filter.SetFilter("Table Id", Format(Database::"Access Control"));
        Assert.AreEqual(Database::"Access Control", CloudMigSelectTables."Table Id".AsInteger(), 'A wrongly included protected table must be visible for exclusion.');

        // [WHEN] The user excludes the protected table.
        CloudMigSelectTables.ExcludeTablesFromMigration.Invoke();

        // [THEN] Replication is disabled and the recovery change is logged.
        VerifyReplicateDataProperty(CloudMigSelectTables, false, Database::"Access Control");
        Commit();

        // [WHEN] The user tries to include the protected table again.
        asserterror CloudMigSelectTables.IncludeTablesInMigration.Invoke();

        // [THEN] Inclusion is rejected by the existing eligibility check.
        Assert.ExpectedError('The replication properties of the table Access Control cannot be changed because it is internal.');

        IntelligentCloudStatus.Get('Access Control', '');
        if StatusExisted then begin
            IntelligentCloudStatus.Delete();
            IntelligentCloudStatus."Replicate Data" := PreviousReplicateData;
            if PreviousReplicateData then
                LibraryHybridManagement.InsertEnabledProtectedStatus(IntelligentCloudStatus)
            else
                IntelligentCloudStatus.Insert(false);
        end else
            IntelligentCloudStatus.Delete();
        CloudMigOverrideLog.SetRange("Table Id", Database::"Access Control");
        CloudMigOverrideLog.SetRange("Company Name", '');
        CloudMigOverrideLog.SetFilter("Primary Key", '>%1', PreviousLogEntryNo);
        CloudMigOverrideLog.DeleteAll();
        Commit();
    end;

    [Test]
    procedure TestRecordLinkIncludeThenExclude()
    var
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CloudMigSelectTables: TestPage "Cloud Mig - Select Tables";
    begin
        // [SCENARIO] Record Link retains its supported include-and-exclude flow.
        Initialize();

        // [GIVEN] The table-selection page contains Record Link and allows changes.
        LibraryHybridManagement.SetCanModifyDataReplicationRules(true);
        HybridCloudManagement.RefreshIntelligentCloudStatusTable();
        OpenCloudMigSelectTablesPage(CloudMigSelectTables);
        CloudMigSelectTables.Filter.SetFilter("Table Id", Format(Database::"Record Link"));

        // [WHEN] The user includes Record Link.
        CloudMigSelectTables.IncludeTablesInMigration.Invoke();

        // [THEN] Replication is enabled and the change is logged.
        VerifyReplicateDataProperty(CloudMigSelectTables, true, Database::"Record Link");

        // [WHEN] The user excludes Record Link.
        CloudMigSelectTables.ExcludeTablesFromMigration.Invoke();

        // [THEN] Replication is disabled and the change is logged.
        VerifyReplicateDataProperty(CloudMigSelectTables, false, Database::"Record Link");
    end;

    [Test]
    procedure TestExcludingTableFromReplication()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        CloudMigSelectTables: TestPage "Cloud Mig - Select Tables";
        PreviousLogEntryNo: Integer;
    begin
        // [SCENARIO] Excluding an included table disables replication and records the change.
        // [GIVEN] An included table is selected and replication-rule changes are allowed.
        InitializeReplicationTest(true, IntelligentCloudStatus, CloudMigSelectTables, PreviousLogEntryNo);

        // [WHEN] The user excludes the selected table.
        CloudMigSelectTables.ExcludeTablesFromMigration.Invoke();

        // [THEN] Replication is disabled and the change is logged.
        VerifyReplicateDataProperty(CloudMigSelectTables, false, IntelligentCloudStatus."Table Id");

        RestoreReplicationTestStatus(IntelligentCloudStatus, true, PreviousLogEntryNo);
    end;

    [Test]
    procedure TestResetExcludedTableToDefault()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        CloudMigSelectTables: TestPage "Cloud Mig - Select Tables";
        PreviousLogEntryNo: Integer;
    begin
        // [SCENARIO] Resetting an exclusion restores the original included setting.
        // [GIVEN] A table originally included in replication has been excluded.
        InitializeReplicationTest(true, IntelligentCloudStatus, CloudMigSelectTables, PreviousLogEntryNo);
        CloudMigSelectTables.ExcludeTablesFromMigration.Invoke();
        VerifyReplicateDataProperty(CloudMigSelectTables, false, IntelligentCloudStatus."Table Id");

        // [WHEN] The user resets the selected table's replication rules.
        CloudMigSelectTables.ResetToDefault.Invoke();

        // [THEN] The original included setting is restored and the reset is logged.
        VerifyReplicateDataProperty(CloudMigSelectTables, true, IntelligentCloudStatus."Table Id");

        RestoreReplicationTestStatus(IntelligentCloudStatus, true, PreviousLogEntryNo);
    end;

    [Test]
    procedure TestSettingTableToDeltaSync()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CloudMigSelectTables: TestPage "Cloud Mig - Select Tables";
    begin
        // [SCENARIO] Selecting delta synchronization preserves the existing cloud data.
        Initialize();

        // [GIVEN] The intelligent cloud is enabled
        LibraryHybridManagement.SetCanModifyDataReplicationRules(true);
        HybridCloudManagement.RefreshIntelligentCloudStatusTable();

        // [WHEN] User opens the cloud migration select tables page and selects a table to be delta synced
#pragma warning disable AA0210
        IntelligentCloudStatus.SetRange("Company Name", '');
        IntelligentCloudStatus.SetRange("Preserve Cloud Data", false);
        IntelligentCloudStatus.SetFilter("Table Id", '<%1|>%2', 2000000000, 2000100000);
#pragma warning restore AA0210
        if not IntelligentCloudStatus.FindFirst() then begin
            IntelligentCloudStatus.SetRange("Preserve Cloud Data");
            IntelligentCloudStatus.FindFirst();
            IntelligentCloudStatus."Preserve Cloud Data" := false;
            IntelligentCloudStatus.Modify();
        end;

        OpenCloudMigSelectTablesPage(CloudMigSelectTables);
        CloudMigSelectTables.Filter.SetFilter("Table Id", Format(IntelligentCloudStatus."Table Id"));
        CloudMigSelectTables.DeltaSyncTables.Invoke();

        // [THEN] The table is marked as delta sync data in replication and log is inserted
        VerifyDeltaSyncProperty(CloudMigSelectTables, true, IntelligentCloudStatus."Table Id");
    end;

    [Test]
    procedure TestSettingToReplaceTableData()
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CloudMigSelectTables: TestPage "Cloud Mig - Select Tables";
    begin
        // [SCENARIO] Selecting replacement synchronization can be undone by resetting the rules.
        Initialize();

        // [GIVEN] The intelligent cloud is enabled
        LibraryHybridManagement.SetCanModifyDataReplicationRules(true);
        HybridCloudManagement.RefreshIntelligentCloudStatusTable();

        // [WHEN] User opens the cloud migration select tables page and selects a table to be replicated
        OpenCloudMigSelectTablesPage(CloudMigSelectTables);
#pragma warning disable AA0210
        IntelligentCloudStatus.SetRange("Preserve Cloud Data", true);
        IntelligentCloudStatus.SetRange("Replicate Data", true);
#pragma warning restore AA0210
        IntelligentCloudStatus.SetFilter("Table Id", '<%1|>%2', 2000000000, 2000100000);
        IntelligentCloudStatus.FindFirst();

        CloudMigSelectTables.Filter.SetFilter("Table Id", Format(IntelligentCloudStatus."Table Id"));
        CloudMigSelectTables.ReplaceSyncTables.Invoke();

        // [THEN] Existing cloud data will be replaced and the change is logged.
        VerifyDeltaSyncProperty(CloudMigSelectTables, false, IntelligentCloudStatus."Table Id");

        // [WHEN] User invokes reset to default
        CloudMigSelectTables.ResetToDefault.Invoke();

        // [THEN] Existing cloud data will be preserved again.
        VerifyDeltaSyncProperty(CloudMigSelectTables, true, IntelligentCloudStatus."Table Id");
    end;

    local procedure InitializeReplicationTest(InitialReplicateData: Boolean; var IntelligentCloudStatus: Record "Intelligent Cloud Status"; var CloudMigSelectTables: TestPage "Cloud Mig - Select Tables"; var PreviousLogEntryNo: Integer)
    var
        CloudMigOverrideLog: Record "Cloud Migration Override Log";
    begin
        Initialize();
        LibraryHybridManagement.SetCanModifyDataReplicationRules(true);
        OpenCloudMigSelectTablesPage(CloudMigSelectTables);

        IntelligentCloudStatus.SetRange("Replicate Data", InitialReplicateData);
        IntelligentCloudStatus.SetFilter("Table Id", '<%1|>%2', 2000000000, 2000100000);
        IntelligentCloudStatus.FindFirst();
        CloudMigSelectTables.Filter.SetFilter("Table Id", Format(IntelligentCloudStatus."Table Id"));
        CloudMigSelectTables.GoToRecord(IntelligentCloudStatus);

        if CloudMigOverrideLog.FindLast() then
            PreviousLogEntryNo := CloudMigOverrideLog."Primary Key";

        Clear(CloudMigOverrideLog);
        CloudMigOverrideLog.TransferFields(IntelligentCloudStatus, true);
        CloudMigOverrideLog."Change Type" := CloudMigOverrideLog."Change Type"::"Initial Entry";
        CloudMigOverrideLog.Insert(false);
    end;

    local procedure RestoreReplicationTestStatus(var IntelligentCloudStatus: Record "Intelligent Cloud Status"; InitialReplicateData: Boolean; PreviousLogEntryNo: Integer)
    var
        CloudMigOverrideLog: Record "Cloud Migration Override Log";
    begin
        IntelligentCloudStatus.Get(IntelligentCloudStatus."Table Name", IntelligentCloudStatus."Company Name");
        IntelligentCloudStatus."Replicate Data" := InitialReplicateData;
        IntelligentCloudStatus.Modify(false);
        CloudMigOverrideLog.SetRange("Table Name", IntelligentCloudStatus."Table Name");
        CloudMigOverrideLog.SetRange("Company Name", IntelligentCloudStatus."Company Name");
        CloudMigOverrideLog.SetFilter("Primary Key", '>%1', PreviousLogEntryNo);
        CloudMigOverrideLog.DeleteAll();
        Commit();
    end;

    local procedure OpenCloudMigSelectTablesPage(var CloudMigSelectTables: TestPage "Cloud Mig - Select Tables")
    var
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
        CloudMigReplicateDataManagement: Codeunit "Cloud Mig. Replicate Data Mgt.";
    begin
        CloudMigSelectTables.Trap();
        CloudMigReplicateDataManagement.LoadRecords(IntelligentCloudStatus);
        Page.Run(Page::"Cloud Mig - Select Tables", IntelligentCloudStatus);
    end;

    local procedure VerifyReplicateDataProperty(var CloudMigSelectTables: TestPage "Cloud Mig - Select Tables"; ExpectedReplicateProperty: Boolean; SelectedTableId: Integer)
    var
        CloudMigOverrideLog: Record "Cloud Migration Override Log";
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
    begin
        Assert.AreEqual(ExpectedReplicateProperty, CloudMigSelectTables."Replicate Data".AsBoolean(), StrSubstNo(TableNotMarkedForReplicationErr, SelectedTableId));
        Assert.IsTrue(IntelligentCloudStatus.Get(CloudMigSelectTables."Table Name".Value, CloudMigSelectTables."Company Name".Value), 'Intelligent cloud status record not found');
        Assert.AreEqual(ExpectedReplicateProperty, IntelligentCloudStatus."Replicate Data", 'Intelligent cloud status record not updated correctly');
        Assert.IsTrue(CloudMigOverrideLog.FindLast(), 'Cloud migration override log record not found');
        Assert.AreEqual(CloudMigOverrideLog."Table Id", SelectedTableId, 'Cloud migration override log record not updated correctly');
        Assert.AreEqual(ExpectedReplicateProperty, CloudMigOverrideLog."Replicate Data", 'Cloud migration override log record not updated correctly');
    end;

    local procedure VerifyDeltaSyncProperty(var CloudMigSelectTables: TestPage "Cloud Mig - Select Tables"; ExpectedDeltaSyncProperty: Boolean; SelectedTableId: Integer)
    var
        CloudMigOverrideLog: Record "Cloud Migration Override Log";
        IntelligentCloudStatus: Record "Intelligent Cloud Status";
    begin
        Assert.AreEqual(ExpectedDeltaSyncProperty, CloudMigSelectTables."Preserve Cloud Data".AsBoolean(), StrSubstNo(TableNotMarkedForDeltaSyncErr, SelectedTableId));
        Assert.IsTrue(IntelligentCloudStatus.Get(CloudMigSelectTables."Table Name".Value, CloudMigSelectTables."Company Name".Value), StrSubstNo(IntelligentCloudStatusRecordNotFoundErr, CloudMigSelectTables."Table Name".Value));
        Assert.AreEqual(ExpectedDeltaSyncProperty, IntelligentCloudStatus."Preserve Cloud Data", 'Intelligent cloud status record not updated correctly');
        Assert.IsTrue(CloudMigOverrideLog.FindLast(), 'Cloud migration override log record not found');
        Assert.AreEqual(SelectedTableId, CloudMigOverrideLog."Table Id", 'Cloud migration override log record not updated correctly');
        Assert.AreEqual(ExpectedDeltaSyncProperty, CloudMigOverrideLog."Preserve Cloud Data", 'Cloud migration override log record not updated correctly');
    end;
}
