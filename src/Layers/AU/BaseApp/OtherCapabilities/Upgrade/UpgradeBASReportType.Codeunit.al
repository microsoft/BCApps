// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Upgrade;

#if CLEANSCHEMA33
using Microsoft.Finance.VAT.Reporting;
using Microsoft.Foundation.Attachment;
using System.Environment;
using System.Upgrade;

codeunit 11699 "Upgrade BAS Report Type"
{
    Subtype = Upgrade;

    var
        UpgradeContextErr: Label 'The BAS report type migration can only run during the Base Application upgrade.';
        TemporaryRecordsRequiredErr: Label 'Only temporary records can be used to test the BAS report type migration.';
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
        RecordLink: Record "Record Link";
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeContextErrorInfo: ErrorInfo;
    begin
        if GetCurrentModuleExecutionContext() <> ExecutionContext::Upgrade then begin
            UpgradeContextErrorInfo.DataClassification := DataClassification::SystemMetadata;
            UpgradeContextErrorInfo.ErrorType := ErrorType::Internal;
            UpgradeContextErrorInfo.Verbosity := Verbosity::Error;
            UpgradeContextErrorInfo.Message := UpgradeContextErr;
            Error(UpgradeContextErrorInfo);
        end;
        if UpgradeTag.HasUpgradeTag(GetUpgradeTag()) then
            exit;

        MigrateRecords(VATReportsConfiguration, VATReportHeader, VATReportArchive, VATStatementReportLine, DocumentAttachment, RecordLink);
        UpgradeTag.SetUpgradeTag(GetUpgradeTag());
    end;

    internal procedure MigrateTemporaryRecords(
        var VATReportsConfiguration: Record "VAT Reports Configuration"; var VATReportHeader: Record "VAT Report Header";
        var VATReportArchive: Record "VAT Report Archive"; var VATStatementReportLine: Record "VAT Statement Report Line";
        var DocumentAttachment: Record "Document Attachment"; var RecordLink: Record "Record Link")
    var
        TemporaryRecordsRequiredErrorInfo: ErrorInfo;
    begin
        if not (VATReportsConfiguration.IsTemporary() and VATReportHeader.IsTemporary() and VATReportArchive.IsTemporary() and
                VATStatementReportLine.IsTemporary() and DocumentAttachment.IsTemporary() and RecordLink.IsTemporary())
        then begin
            TemporaryRecordsRequiredErrorInfo.DataClassification := DataClassification::SystemMetadata;
            TemporaryRecordsRequiredErrorInfo.ErrorType := ErrorType::Internal;
            TemporaryRecordsRequiredErrorInfo.Verbosity := Verbosity::Error;
            TemporaryRecordsRequiredErrorInfo.Message := TemporaryRecordsRequiredErr;
            Error(TemporaryRecordsRequiredErrorInfo);
        end;

        MigrateRecords(VATReportsConfiguration, VATReportHeader, VATReportArchive, VATStatementReportLine, DocumentAttachment, RecordLink);
    end;

    local procedure MigrateRecords(
        var VATReportsConfiguration: Record "VAT Reports Configuration"; var VATReportHeader: Record "VAT Report Header";
        var VATReportArchive: Record "VAT Report Archive"; var VATStatementReportLine: Record "VAT Statement Report Line";
        var DocumentAttachment: Record "Document Attachment"; var RecordLink: Record "Record Link")
    var
        NewReportType: Enum "VAT Report Configuration";
    begin
        NewReportType := NewReportType::"BAS Report AU";
        ProcessLegacyKeys(VATReportsConfiguration, VATReportsConfiguration.FieldNo("VAT Report Type"), RecordLink, false);
        ProcessLegacyKeys(VATReportHeader, VATReportHeader.FieldNo("VAT Report Config. Code"), RecordLink, false);
        ProcessLegacyKeys(VATReportArchive, VATReportArchive.FieldNo("VAT Report Type"), RecordLink, false);
        ProcessLegacyKeys(VATStatementReportLine, VATStatementReportLine.FieldNo("VAT Report Config. Code"), RecordLink, false);
        DocumentAttachment.LockTable();

        // All collisions are checked before moving links, and all links move before any cascading rename.
        ProcessLegacyKeys(VATReportsConfiguration, VATReportsConfiguration.FieldNo("VAT Report Type"), RecordLink, true);
        ProcessLegacyKeys(VATReportHeader, VATReportHeader.FieldNo("VAT Report Config. Code"), RecordLink, true);
        ProcessLegacyKeys(VATReportArchive, VATReportArchive.FieldNo("VAT Report Type"), RecordLink, true);
        ProcessLegacyKeys(VATStatementReportLine, VATStatementReportLine.FieldNo("VAT Report Config. Code"), RecordLink, true);

        VATReportsConfiguration.Reset();
        VATReportsConfiguration.SetRange("VAT Report Type", 3);
        while VATReportsConfiguration.FindFirst() do
            VATReportsConfiguration.Rename(NewReportType, VATReportsConfiguration."VAT Report Version");

        VATReportHeader.Reset();
        VATReportHeader.SetRange("VAT Report Config. Code", 3);
        while VATReportHeader.FindFirst() do
            VATReportHeader.Rename(NewReportType, VATReportHeader."No.");

        VATReportArchive.Reset();
        VATReportArchive.SetRange("VAT Report Type", 3);
        while VATReportArchive.FindFirst() do
            VATReportArchive.Rename(NewReportType, VATReportArchive."VAT Report No.");

        VATStatementReportLine.Reset();
        VATStatementReportLine.SetRange("VAT Report Config. Code", 3);
        while VATStatementReportLine.FindFirst() do
            VATStatementReportLine.Rename(VATStatementReportLine."VAT Report No.", NewReportType, VATStatementReportLine."Line No.");

        DocumentAttachment.Reset();
        DocumentAttachment.SetRange("VAT Report Config. Code", 3);
        DocumentAttachment.ModifyAll("VAT Report Config. Code", NewReportType);

        CheckMigrationCompleted(VATReportsConfiguration, VATReportsConfiguration.FieldNo("VAT Report Type"));
        CheckMigrationCompleted(VATReportHeader, VATReportHeader.FieldNo("VAT Report Config. Code"));
        CheckMigrationCompleted(VATReportArchive, VATReportArchive.FieldNo("VAT Report Type"));
        CheckMigrationCompleted(VATStatementReportLine, VATStatementReportLine.FieldNo("VAT Report Config. Code"));
        CheckMigrationCompleted(DocumentAttachment, DocumentAttachment.FieldNo("VAT Report Config. Code"));
    end;

    local procedure CheckMigrationCompleted(SourceRecord: Variant; ReportTypeFieldNo: Integer)
    var
        RecordRef: RecordRef;
        ReportTypeField: FieldRef;
        LegacyReportTypeRemainingErrorInfo: ErrorInfo;
    begin
        RecordRef.GetTable(SourceRecord);
        RecordRef.Reset();
        ReportTypeField := RecordRef.Field(ReportTypeFieldNo);
        ReportTypeField.SetRange(3);
        if not RecordRef.IsEmpty() then begin
            LegacyReportTypeRemainingErrorInfo.DataClassification := DataClassification::SystemMetadata;
            LegacyReportTypeRemainingErrorInfo.ErrorType := ErrorType::Internal;
            LegacyReportTypeRemainingErrorInfo.Verbosity := Verbosity::Error;
            LegacyReportTypeRemainingErrorInfo.Message := StrSubstNo(LegacyReportTypeRemainingErr, RecordRef.Caption());
            Error(LegacyReportTypeRemainingErrorInfo);
        end;
    end;

    local procedure ProcessLegacyKeys(SourceRecord: Variant; ReportTypeFieldNo: Integer; var RecordLink: Record "Record Link"; UpdateRecordLinks: Boolean)
    var
        NewRecordId: RecordId;
        SourceRef: RecordRef;
        TargetRef: RecordRef;
        ReportTypeField: FieldRef;
    begin
        SourceRef.GetTable(SourceRecord);
        SourceRef.Reset();
        SourceRef.LockTable();
        TargetRef.GetTable(SourceRecord);
        TargetRef.Reset();
        ReportTypeField := SourceRef.Field(ReportTypeFieldNo);
        ReportTypeField.SetRange(3);
        if UpdateRecordLinks then begin
            RecordLink.Reset();
            RecordLink.SetFilter(Company, '%1|%2', CompanyName(), '');
        end;
        ReportTypeField := TargetRef.Field(ReportTypeFieldNo);
        if SourceRef.FindSet() then
            repeat
                TargetRef.Get(SourceRef.RecordId());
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
