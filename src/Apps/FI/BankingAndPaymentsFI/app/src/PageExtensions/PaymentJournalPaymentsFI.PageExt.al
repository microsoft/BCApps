// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Finance.GeneralLedger.Journal;

#if not CLEAN30
using Microsoft.Bank.Payment;
#endif

pageextension 13558 "Payment Journal Payments FI" extends "Payment Journal"
{
    layout
    {
#if not CLEAN30
#pragma warning disable AL0432
        modify("Message Type")
        {
            Visible = false;
        }
#pragma warning restore AL0432
#endif
        addlast(Control1)
        {
            field("Bank Message Type"; Rec."Bank Message Type")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the message type for the purchase header.';
                    Visible = false;
                }
        }
#if not CLEAN30
#pragma warning disable AL0432
        modify("Invoice Message")
        {
            Visible = false;
        }
#pragma warning restore AL0432
#endif
        addlast(Control1)
        {
            field("Payment Message"; Rec."Payment Message")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies an invoice message for the general journal.';
                    Visible = false;
                }
        }
    }
#if not CLEAN30
    trigger OnOpenPage()
    var
        Feature: Codeunit "Banking Payments Feature FI";
    begin
        FeatureEnabled := Feature.IsEnabled();
    end;

    var
        FeatureEnabled: Boolean;
#endif
}
