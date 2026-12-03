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
            field("SAF-T Version DK"; Rec."SAF-T Version DK")
            {
                ApplicationArea = Basic, Suite;
                ToolTip = 'Specifies the version of the SAF-T format that is used by default for new audit file export documents. SAF-T 2.1 is mandatory for fiscal years that start on or after January 1, 2027, and is used automatically for these periods.';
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
            (Rec."SAF-T Modification" = Enum::"SAF-T Modification"::DK));
    end;
}
