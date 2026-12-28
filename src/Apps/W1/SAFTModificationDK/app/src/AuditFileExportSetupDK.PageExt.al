// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.AuditFileExport;

pageextension 13688 "Audit File Export Setup DK" extends "Audit File Export Setup"
{
    layout
    {
        addafter("Default Payment Method Code")
        {
            field(SAFTVersionDK; Rec."SAF-T Modification")
            {
                ApplicationArea = Basic, Suite;
                Caption = 'SAF-T Version';
                ToolTip = 'Specifies the version of the Danish SAF-T Financial format that is used when you export audit files. The version cannot be changed while an export is in progress. To get the audit files of a completed export in another version, change the version and restart the export.';
                ValuesAllowed = DK, "DK 2.1";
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
        SAFTModificationDK := IsSAFTModificationDK();
    end;

    var
        SAFTModificationDK: Boolean;

    local procedure IsSAFTModificationDK(): Boolean
    begin
        exit(
            (Rec."Audit File Export Format" = Enum::"Audit File Export Format"::SAFT) and
            (Rec."SAF-T Modification" in [Enum::"SAF-T Modification"::DK, Enum::"SAF-T Modification"::"DK 2.1"]));
    end;
}