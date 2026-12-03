// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.AuditFileExport;

using System.Utilities;

tableextension 13688 "Audit File Export Header DK" extends "Audit File Export Header"
{
    fields
    {
        field(13687; "SAF-T Version DK"; Enum "SAF-T Version DK")
        {
            Caption = 'SAF-T Version';
            DataClassification = CustomerContent;

            trigger OnValidate()
            begin
                if "SAF-T Version DK" = xRec."SAF-T Version DK" then
                    exit;
                CheckSAFTVersionCanBeChangedDK(xRec."SAF-T Version DK", "SAF-T Version DK");
            end;
        }
    }

    trigger OnInsert()
    begin
        if "SAF-T Version DK" = "SAF-T Version DK"::"SAF-T 1.0" then
            "SAF-T Version DK" := GetDefaultSAFTVersionDK();
    end;

    var
        SAFTVersionCannotBeChangedErr: Label 'You cannot change the SAF-T version while the export is in progress.';
        ChangeSAFTVersionQst: Label 'The audit files of this export were generated in %1. To get audit files in %2, you must restart the export after you change the version.\\Do you want to change the SAF-T version?', Comment = '%1, %2 - SAF-T version, e.g. SAF-T 1.0';

    /// <summary>
    /// Returns the SAF-T version that is used by default for new audit file export documents.
    /// </summary>
    procedure GetDefaultSAFTVersionDK(): Enum "SAF-T Version DK"
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
    begin
        AuditFileExportSetup.SetLoadFields("SAF-T Version DK");
        if AuditFileExportSetup.Get() then
            exit(AuditFileExportSetup."SAF-T Version DK");
        exit("SAF-T Version DK"::"SAF-T 1.0");
    end;

    local procedure CheckSAFTVersionCanBeChangedDK(OldSAFTVersion: Enum "SAF-T Version DK"; NewSAFTVersion: Enum "SAF-T Version DK")
    var
        ConfirmManagement: Codeunit "Confirm Management";
    begin
        case Status of
            Status::"In Progress":
                Error(SAFTVersionCannotBeChangedErr);
            Status::Completed, Status::Failed:
                if not ConfirmManagement.GetResponseOrDefault(StrSubstNo(ChangeSAFTVersionQst, OldSAFTVersion, NewSAFTVersion), true) then
                    Error('');
        end;
    end;
}