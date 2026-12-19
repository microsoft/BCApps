// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Finance.RoleCenters;

using Microsoft.Bank.Payment;

pageextension 13561 "Payables Activities FI" extends "Acc. Payables Activities"
{
    layout
    {
        addafter(Payments)
        {
            cuegroup("Banking and Payments FI")
            {
                Caption = 'Banking and Payments';
                actions
                {
                    action("Edit Bank Payment to send FI")
                    {
                        ApplicationArea = Basic, Suite;
                        Caption = 'Edit Bank Payment to send';
                        RunObject = Codeunit "Bank Payments Navigation FI";
                        ToolTip = 'View and edit the payments that will be registered to the vendors.';
                    }
                }
            }
        }
    }
}
