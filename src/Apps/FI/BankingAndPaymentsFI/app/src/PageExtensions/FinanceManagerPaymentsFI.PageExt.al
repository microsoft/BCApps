// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Finance.RoleCenters;

using Microsoft.Bank.Payment;

pageextension 13564 "Finance Manager Payments FI" extends "Finance Manager Role Center"
{
    actions
    {
#if not CLEAN30
#pragma warning disable AL0432
        modify("Bank Reference Payments")
        {
            Visible = false;
        }
        modify(Transferfiles)
        {
            Visible = false;
        }
        modify("Payment Method Codes")
        {
            Visible = false;
        }
#pragma warning restore AL0432
#endif
        addafter("Payment Application Rules")
        {
            action("Bank Reference Payments FI")
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Bank Payments to Send';
                ToolTip = 'View bank payments and create payment files.';
                RunObject = Codeunit "Bank Payments Navigation FI";
            }
            action("Transferfiles FI")
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Bank Reference File Setup';
                ToolTip = 'Set up bank reference payment files.';
                RunObject = Codeunit "Ref File Setup Navigation FI";
            }
        }
        addafter("Payment Methods")
        {
            action("Payment Method Codes FI")
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Payment Method Codes';
                ToolTip = 'Set up payment methods.';
                RunObject = Codeunit "Payment Methods Navigation FI";
            }
        }
    }
}
