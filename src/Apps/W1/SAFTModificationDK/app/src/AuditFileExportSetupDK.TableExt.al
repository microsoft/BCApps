// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.AuditFileExport;

tableextension 13687 "Audit File Export Setup DK" extends "Audit File Export Setup"
{
    fields
    {
        modify("SAF-T Modification")
        {
            trigger OnBeforeValidate()
            begin
                if "SAF-T Modification" <> xRec."SAF-T Modification" then
                    CheckNoExportInProgressDK();
            end;
        }
    }

    var
        SAFTVersionCannotBeChangedErr: Label 'You cannot change the SAF-T version while audit file export %1 is in progress.', Comment = '%1 - ID of the audit file export document';

    local procedure CheckNoExportInProgressDK()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
    begin
        // All files of an export must be generated in the same version, and the files are generated with the version from the setup
        AuditFileExportHeader.SetLoadFields(ID);
        AuditFileExportHeader.SetRange(Status, AuditFileExportHeader.Status::"In Progress");
        if AuditFileExportHeader.FindFirst() then
            Error(SAFTVersionCannotBeChangedErr, AuditFileExportHeader.ID);
    end;
}