// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

using Microsoft.HumanResources.Employee;

pageextension 6908 "Expense Employee List" extends "Employee List"
{
    actions
    {
        addlast(Navigation)
        {
            action(CorporateCards)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Corporate Cards';
                Image = Card;
                AccessByPermission = tabledata "EA Corp Card" = R;
                Enabled = Rec."No." <> '';
                ToolTip = 'Opens the Corporate Cards page filtered to this employee''s expense user.';

                trigger OnAction()
                var
                    CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
                begin
                    CorpCardSelectionMgt.OpenEmployeeCorporateCards(Rec);
                end;
            }
        }
        addafter(PayEmployee_Promoted)
        {
            actionref(CorporateCards_Promoted; CorporateCards)
            {
            }
        }
    }
}
