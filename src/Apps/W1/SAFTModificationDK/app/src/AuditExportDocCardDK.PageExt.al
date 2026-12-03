// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.AuditFileExport;

pageextension 13689 "Audit Export Doc. Card DK" extends "Audit File Export Doc. Card"
{
    layout
    {
        addafter(EndingDate)
        {
            field("SAF-T Version DK"; Rec."SAF-T Version DK")
            {
                ApplicationArea = Basic, Suite;
                Editable = SAFTVersionEditable;
                ToolTip = 'Specifies the version of the SAF-T format that is used for the export. The default version is taken from the Audit File Export Setup page.';
                Visible = SAFTModificationDK;
            }
        }
    }

    trigger OnOpenPage()
    begin
        SAFTModificationDK := IsSAFTModificationDK();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        SAFTVersionEditable := Rec.Status <> Rec.Status::"In Progress";
    end;

    var
        SAFTModificationDK: Boolean;
        SAFTVersionEditable: Boolean;

    local procedure IsSAFTModificationDK(): Boolean
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
    begin
        if not AuditFileExportSetup.Get() then
            exit(false);
        exit(
            (AuditFileExportSetup."Audit File Export Format" = Enum::"Audit File Export Format"::SAFT) and
            (AuditFileExportSetup."SAF-T Modification" = Enum::"SAF-T Modification"::DK));
    end;
}