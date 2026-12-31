// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Foundation.AuditCodes;

pageextension 11800 SourceCodeSetupDACH extends "Source Code Setup"
{
    layout
    {
        addafter("Compress Vend. Ledger")
        {
            field("Delivery Reminder DR"; Rec."Delivery Reminder DR")
            {
                ApplicationArea = Basic, Suite;
                Visible = DeliveryRemindersEnabled;
                ToolTip = 'Specifies the source code linked to entries that are posted from a Delivery Reminder Header.';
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