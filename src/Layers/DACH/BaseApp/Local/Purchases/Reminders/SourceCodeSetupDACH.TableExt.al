#if not CLEANSCHEMA33
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.AuditCodes;

#if not CLEAN30
using Microsoft.Purchases.Document;
#endif

#pragma warning disable AS0125
tableextension 5005270 SourceCodeSetupDACH extends "Source Code Setup"
{
    Caption = 'Source Code Setup';

    fields
    {
        field(5005270; "Delivery Reminder"; Code[10])
        {
            ObsoleteReason = 'Moved to the Delivery Reminders app.';
#if CLEAN30
            // The normal build retains Pending; this branch checks future schema removal.
#pragma warning disable AS0115
            ObsoleteState = Removed;
#pragma warning restore AS0115
            ObsoleteTag = '33.0';
#else
            ObsoleteState = Pending;
            ObsoleteTag = '30.0';
#endif
            Caption = 'Delivery Reminder';
            TableRelation = "Source Code";
            DataClassification = CustomerContent;
#if not CLEANSCHEMA27
            MovedFrom = 'f3552374-a1f2-4356-848e-196002525837';
#endif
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
