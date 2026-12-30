// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting.Test;

using Microsoft.Manufacturing.Wizard;

pageextension 139985 "Subc. TST WizComp" extends "Temp Prod. Order Comp. List"
{
    layout
    {
        addafter("Location Code")
        {
            field(SubcTestBinCode; Rec."Bin Code")
            {
                ApplicationArea = All;
                Caption = 'Bin Code';
                Editable = false;
                ToolTip = 'Specifies the bin selected for the temporary component.';
            }
        }
    }

    actions
    {
        addlast(Processing)
        {
            action("Sub Delete")
            {
                ApplicationArea = All;
                Caption = 'Delete';
                Image = Delete;
                ToolTip = 'Delete the current record.';
                trigger OnAction()
                begin
                    Rec.Delete(true);
                end;
            }
        }
    }
}