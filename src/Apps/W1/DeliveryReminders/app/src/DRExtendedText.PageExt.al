// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Foundation.ExtendedText;

pageextension 11803 DRExtendedText extends "Extended Text"
{
    layout
    {
        addafter("Prepmt. Purchase Credit Memo")
        {
            field("Delivery Reminder DR"; Rec."Delivery Reminder DR")
            {
                ApplicationArea = Basic, Suite;
                Visible = DeliveryRemindersEnabled;
                ToolTip = 'Specifies whether the extended text will be available on delivery reminders.';
            }
        }
    }

    trigger OnOpenPage()
    begin
        DeliveryRemindersEnabled := DeliveryRemindersMgt.IsEnabled();
    end;

    var
        DeliveryRemindersMgt: Codeunit "Delivery Reminders Mgt.";
        DeliveryRemindersEnabled: Boolean;
}
