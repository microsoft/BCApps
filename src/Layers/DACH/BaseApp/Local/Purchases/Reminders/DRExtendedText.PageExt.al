#pragma warning disable AL0432
#if not CLEAN30
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.ExtendedText;

using Microsoft.Purchases.Document;

pageextension 5005273 DRExtendedText extends "Extended Text"
{
    layout
    {
        addafter("Prepmt. Purchase Credit Memo")
        {
            field("Delivery Reminder"; Rec."Delivery Reminder")
            {
                ObsoleteState = Pending;
                ObsoleteReason = 'Moved to the Delivery Reminders app.';
                ObsoleteTag = '30.0';
                ApplicationArea = Basic, Suite;
                Visible = DeliveryRemindersEnabled;
                ToolTip = 'Specifies whether the extended text will be available on delivery reminders.';
            }
        }
    }

    trigger OnOpenPage()
    begin
        DeliveryRemindersEnabled := DeliveryRemindersMgt.IsLegacyEnabled();
    end;

    var
        DeliveryRemindersMgt: Codeunit "Deliv. Reminders Feature Mgt.";
        DeliveryRemindersEnabled: Boolean;
}
#endif
#pragma warning restore AL0432
