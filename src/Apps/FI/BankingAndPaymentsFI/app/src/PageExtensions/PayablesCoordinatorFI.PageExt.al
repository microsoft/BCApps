// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Finance.RoleCenters;

using Microsoft.Bank.Payment;

pageextension 13562 "Payables Coordinator FI" extends "Acc. Payables Coordinator RC"
{
    actions
    {
#if not CLEAN30
#pragma warning disable AL0432
        modify("Bank payments to send")
        {
            Visible = false;
        }
#pragma warning restore AL0432
#endif
        addafter(PaymentJournals)
        {
            action("Bank payments to send FI")
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Bank payments to send';
                Image = VendorPayment;
                RunObject = codeunit "Bank Payments Navigation FI";
                ToolTip = 'View the payments that will be registered to the vendors.';
            }
        }
    }
}
