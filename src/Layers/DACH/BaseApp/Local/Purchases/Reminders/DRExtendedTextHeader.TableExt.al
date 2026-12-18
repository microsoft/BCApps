#if not CLEANSCHEMA33
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.ExtendedText;

#if not CLEAN30
using Microsoft.Purchases.Document;
#endif

tableextension 5005283 DRExtendedTextHeader extends "Extended Text Header"
{
    fields
    {
        field(5005270; "Delivery Reminder"; Boolean)
        {
            ObsoleteReason = 'Moved to the Delivery Reminders app.';
#if CLEAN30
            ObsoleteState = Removed;
            ObsoleteTag = '33.0';
#else
            ObsoleteState = Pending;
            ObsoleteTag = '30.0';
#endif
            Caption = 'Delivery Reminder';
            DataClassification = CustomerContent;
#if not CLEAN30

            trigger OnValidate()
            var
                DeliveryRemindersMgt: Codeunit "Deliv. Reminders Feature Mgt.";
            begin
                if not IsTemporary() then
                    DeliveryRemindersMgt.CheckLegacyEnabled();
            end;
#endif
        }
    }
}
#endif
