// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Upgrade;

#if CLEANSCHEMA33
using Microsoft.Finance.VAT.Reporting;
using Microsoft.Foundation.Attachment;
using System.Environment;
using System.Environment.Configuration;
using System.Upgrade;

codeunit 11699 "Upgrade BAS Report Type"
{
    Subtype = Upgrade;

    var
        ReportTypeCollisionErr: Label 'Cannot migrate %1 to the AU-local BAS report type because the destination key %2 already exists. Resolve the duplicate records before upgrading.', Comment = '%1 = table caption, %2 = destination record ID';
        LegacyReportTypeRemainingErr: Label 'The BAS report type upgrade is incomplete. Legacy report type 3 remains in %1.', Comment = '%1 = table caption';

    trigger OnUpgradePerCompany()
    var
        HybridDeployment: Codeunit "Hybrid Deployment";
    begin
        if not HybridDeployment.VerifyCanStartUpgrade(CompanyName()) then
            exit;

        UpgradeBASReportType();
    end;

    procedure UpgradeBASReportType()
    var
        VATReportsConfiguration: Record "VAT Reports Configuration";
        VATReportHeader: Record "VAT Report Header";
        VATReportArchive: Record "VAT Report Archive";
        VATStatementReportLine: Record "VAT Statement Report Line";
        DocumentAttachment: Record "Document Attachment";
        DataUpgradeMgt: Codeunit "Data Upgrade Mgt.";
        UpgradeTag: Codeunit "Upgrade Tag";
        NewReportType: Enum "VAT Report Configuration";
    begin
        if UpgradeTag.HasUpgradeTag(GetUpgradeTag()) then
            exit;

        NewReportType := NewReportType::"BAS Report AU";
        ProcessLegacyKeys(Database::"VAT Reports Configuration", VATReportsConfiguration.FieldNo("VAT Report Type"), false);
        ProcessLegacyKeys(Database::"VAT Report Header", VATReportHeader.FieldNo("VAT Report Config. Code"), false);
        ProcessLegacyKeys(Database::"VAT Report Archive", VATReportArchive.FieldNo("VAT Report Type"), false);
        ProcessLegacyKeys(Database::"VAT Statement Report Line", VATStatementReportLine.FieldNo("VAT Report Config. Code"), false);
        DocumentAttachment.LockTable();

        // All collisions are checked before moving links, and all links move before any cascading rename.
        ProcessLegacyKeys(Database::"VAT Reports Configuration", VATReportsConfiguration.FieldNo("VAT Report Type"), true);
        ProcessLegacyKeys(Database::"VAT Report Header", VATReportHeader.FieldNo("VAT Report Config. Code"), true);
        ProcessLegacyKeys(Database::"VAT Report Archive", VATReportArchive.FieldNo("VAT Report Type"), true);
        ProcessLegacyKeys(Database::"VAT Statement Report Line", VATStatementReportLine.FieldNo("VAT Report Config. Code"), true);

        if not DataUpgradeMgt.IsUpgradeInProgress() then
            DataUpgradeMgt.SetUpgradeInProgress();

        VATReportsConfiguration.SetRange("VAT Report Type", 3);
        while VATReportsConfiguration.FindFirst() do
            VATReportsConfiguration.Rename(NewReportType, VATReportsConfiguration."VAT Report Version");

        VATReportHeader.SetRange("VAT Report Config. Code", 3);
        while VATReportHeader.FindFirst() do
            VATReportHeader.Rename(NewReportType, VATReportHeader."No.");

        VATReportArchive.SetRange("VAT Report Type", 3);
        while VATReportArchive.FindFirst() do
            VATReportArchive.Rename(NewReportType, VATReportArchive."VAT Report No.");

        VATStatementReportLine.SetRange("VAT Report Config. Code", 3);
        while VATStatementReportLine.FindFirst() do
            VATStatementReportLine.Rename(VATStatementReportLine."VAT Report No.", NewReportType, VATStatementReportLine."Line No.");

        DocumentAttachment.SetRange("VAT Report Config. Code", 3);
        DocumentAttachment.ModifyAll("VAT Report Config. Code", NewReportType);

        CheckMigrationCompleted(Database::"VAT Reports Configuration", VATReportsConfiguration.FieldNo("VAT Report Type"));
        CheckMigrationCompleted(Database::"VAT Report Header", VATReportHeader.FieldNo("VAT Report Config. Code"));
        CheckMigrationCompleted(Database::"VAT Report Archive", VATReportArchive.FieldNo("VAT Report Type"));
        CheckMigrationCompleted(Database::"VAT Statement Report Line", VATStatementReportLine.FieldNo("VAT Report Config. Code"));
        CheckMigrationCompleted(Database::"Document Attachment", DocumentAttachment.FieldNo("VAT Report Config. Code"));
        UpgradeTag.SetUpgradeTag(GetUpgradeTag());
    end;

    local procedure CheckMigrationCompleted(TableId: Integer; ReportTypeFieldNo: Integer)
    var
        RecordRef: RecordRef;
        ReportTypeField: FieldRef;
    begin
        RecordRef.Open(TableId);
        ReportTypeField := RecordRef.Field(ReportTypeFieldNo);
        ReportTypeField.SetRange(3);
        if not RecordRef.IsEmpty() then
            Error(LegacyReportTypeRemainingErr, RecordRef.Caption());
    end;

    local procedure ProcessLegacyKeys(TableId: Integer; ReportTypeFieldNo: Integer; UpdateRecordLinks: Boolean)
    var
        RecordLink: Record "Record Link";
        NewRecordId: RecordId;
        SourceRef: RecordRef;
        TargetRef: RecordRef;
        ReportTypeField: FieldRef;
    begin
        SourceRef.Open(TableId);
        SourceRef.LockTable();
        TargetRef.Open(TableId);
        ReportTypeField := SourceRef.Field(ReportTypeFieldNo);
        ReportTypeField.SetRange(3);
        if UpdateRecordLinks then
            RecordLink.SetFilter(Company, '%1|%2', CompanyName(), '');
        if SourceRef.FindSet() then
            repeat
                TargetRef.Get(SourceRef.RecordId());
                ReportTypeField := TargetRef.Field(ReportTypeFieldNo);
                ReportTypeField.Value := Enum::"VAT Report Configuration"::"BAS Report AU";
                NewRecordId := TargetRef.RecordId();
                if TargetRef.Get(NewRecordId) then
                    Error(ReportTypeCollisionErr, SourceRef.Caption(), Format(NewRecordId));
                if UpdateRecordLinks then begin
                    RecordLink.SetRange("Record ID", SourceRef.RecordId());
                    RecordLink.ModifyAll("Record ID", NewRecordId);
                end;
            until SourceRef.Next() = 0;
    end;

    procedure GetUpgradeTag(): Code[250]
    begin
        exit('MS-AU-BASReportType-20261214');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Upgrade Tag", 'OnGetPerCompanyUpgradeTags', '', false, false)]
    local procedure RegisterPerCompanyTags(var PerCompanyUpgradeTags: List of [Code[250]])
    begin
        PerCompanyUpgradeTags.Add(GetUpgradeTag());
    end;
}
#endif
