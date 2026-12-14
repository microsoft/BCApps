// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Upgrade;

using Microsoft.Finance.VAT.Reporting;
using Microsoft.Foundation.Attachment;
using System.Environment;
using System.Environment.Configuration;
using System.Upgrade;

#if CLEAN30
codeunit 104011 "Upgrade BAS Report Type"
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
        RecordLink: Record "Record Link";
        DataUpgradeMgt: Codeunit "Data Upgrade Mgt.";
        UpgradeTag: Codeunit "Upgrade Tag";
        OldRecordIds: List of [RecordId];
        NewRecordIds: List of [RecordId];
        NewReportType: Enum "VAT Report Configuration";
        Index: Integer;
    begin
        if UpgradeTag.HasUpgradeTag(GetUpgradeTag()) then
            exit;

        NewReportType := NewReportType::"BAS Report AU";
        CheckKeys(Database::"VAT Reports Configuration", VATReportsConfiguration.FieldNo("VAT Report Type"), OldRecordIds, NewRecordIds);
        CheckKeys(Database::"VAT Report Header", VATReportHeader.FieldNo("VAT Report Config. Code"), OldRecordIds, NewRecordIds);
        CheckKeys(Database::"VAT Report Archive", VATReportArchive.FieldNo("VAT Report Type"), OldRecordIds, NewRecordIds);
        CheckKeys(Database::"VAT Statement Report Line", VATStatementReportLine.FieldNo("VAT Report Config. Code"), OldRecordIds, NewRecordIds);
        DocumentAttachment.LockTable();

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

        // Use the keys captured before any cascading rename.
        RecordLink.SetFilter(Company, '%1|%2', CompanyName(), '');
        for Index := 1 to OldRecordIds.Count() do begin
            RecordLink.SetRange("Record ID", OldRecordIds.Get(Index));
            RecordLink.ModifyAll("Record ID", NewRecordIds.Get(Index));
        end;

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

    local procedure CheckKeys(TableId: Integer; ReportTypeFieldNo: Integer; var OldRecordIds: List of [RecordId]; var NewRecordIds: List of [RecordId])
    var
        SourceRef: RecordRef;
        TargetRef: RecordRef;
        ReportTypeField: FieldRef;
        NewRecordId: RecordId;
    begin
        SourceRef.Open(TableId);
        SourceRef.LockTable();
        TargetRef.Open(TableId);
        ReportTypeField := SourceRef.Field(ReportTypeFieldNo);
        ReportTypeField.SetRange(3);
        if SourceRef.FindSet() then
            repeat
                TargetRef.Get(SourceRef.RecordId());
                ReportTypeField := TargetRef.Field(ReportTypeFieldNo);
                ReportTypeField.Value := Enum::"VAT Report Configuration"::"BAS Report AU";
                NewRecordId := TargetRef.RecordId();
                if TargetRef.Get(NewRecordId) then
                    Error(ReportTypeCollisionErr, SourceRef.Caption(), Format(NewRecordId));
                OldRecordIds.Add(SourceRef.RecordId());
                NewRecordIds.Add(NewRecordId);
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
