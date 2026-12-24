// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.DataMigration.Tests;

using Microsoft.DataMigration;
using System.Environment;
using System.Environment.Configuration;
using System.Integration;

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
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CloudMigSelectTables: TestPage "Cloud Mig - Select Tables";
    begin
        // [SCENARIO] Including an excluded table can be undone by resetting its replication rules.
        Initialize();

        // [GIVEN] The intelligent cloud is enabled
        LibraryHybridManagement.SetCanModifyDataReplicationRules(true);
        HybridCloudManagement.RefreshIntelligentCloudStatusTable();

        // [WHEN] User opens the cloud migration select tables page and selects a table to be replicated
        OpenCloudMigSelectTablesPage(CloudMigSelectTables);

#pragma warning disable AA0210
        IntelligentCloudStatus.SetRange("Replicate Data", false);
#pragma warning restore AA0210
        IntelligentCloudStatus.SetFilter("Table Id", '<%1|>%2', 2000000000, 2000100000);
        IntelligentCloudStatus.FindFirst();
        CloudMigSelectTables.Filter.SetFilter("Table Id", Format(IntelligentCloudStatus."Table Id"));
        CloudMigSelectTables.IncludeTablesInMigration.Invoke();

        // [THEN] The table is marked as included in replication and log is inserted
        VerifyReplicateDataProperty(CloudMigSelectTables, true, IntelligentCloudStatus."Table Id");

        // [WHEN] User invokes reset to default
        CloudMigSelectTables.ResetToDefault.Invoke();

        // [THEN] The table is marked as excluded from replication
        VerifyReplicateDataProperty(CloudMigSelectTables, false, IntelligentCloudStatus."Table Id");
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
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        CloudMigSelectTables: TestPage "Cloud Mig - Select Tables";
    begin
        // [SCENARIO] Excluding an included table can be undone by resetting its replication rules.
        Initialize();

        // [GIVEN] The intelligent cloud is enabled
        LibraryHybridManagement.SetCanModifyDataReplicationRules(true);
        HybridCloudManagement.RefreshIntelligentCloudStatusTable();

        // [WHEN] User opens the cloud migration select tables page and selects a table to be replicated
        OpenCloudMigSelectTablesPage(CloudMigSelectTables);

#pragma warning disable AA0210
        IntelligentCloudStatus.SetRange("Replicate Data", true);
#pragma warning restore AA0210
        IntelligentCloudStatus.FindFirst();
        CloudMigSelectTables.Filter.SetFilter("Table Id", Format(IntelligentCloudStatus."Table Id"));
        CloudMigSelectTables.ExcludeTablesFromMigration.Invoke();

        // [THEN] The table is excluded from replication and the change is logged.
        VerifyReplicateDataProperty(CloudMigSelectTables, false, IntelligentCloudStatus."Table Id");

        // [WHEN] User invokes reset to default
        CloudMigSelectTables.ResetToDefault.Invoke();

        // [THEN] The table is included in replication again.
        VerifyReplicateDataProperty(CloudMigSelectTables, true, IntelligentCloudStatus."Table Id");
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
