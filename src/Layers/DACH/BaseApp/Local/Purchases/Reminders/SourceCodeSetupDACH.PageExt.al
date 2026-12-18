#pragma warning disable AL0432
#if not CLEAN30
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Foundation.AuditCodes;

using Microsoft.Purchases.Document;

pageextension 5005270 SourceCodeSetupDACH extends "Source Code Setup"
{
    layout
    {
        addafter("Compress Vend. Ledger")
        {
            field("Delivery Reminder"; Rec."Delivery Reminder")
            {
                ObsoleteState = Pending;
                ObsoleteReason = 'Moved to the Delivery Reminders app.';
                ObsoleteTag = '30.0';
                ApplicationArea = Basic, Suite;
                Visible = DeliveryRemindersEnabled;
                ToolTip = 'Specifies the source code linked to entries that are posted from a Delivery Reminder Header.';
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
