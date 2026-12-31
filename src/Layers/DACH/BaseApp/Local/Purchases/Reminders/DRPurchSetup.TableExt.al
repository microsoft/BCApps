#if not CLEANSCHEMA33
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Setup;

using Microsoft.Foundation.NoSeries;
using Microsoft.Purchases.Document;

tableextension 5005282 DRPurchSetup extends "Purchases & Payables Setup"
{
    fields
    {
        field(5005270; "Delivery Reminder Nos."; Code[20])
        {
            ObsoleteReason = 'Moved to the Delivery Reminders app.';
#if CLEAN30
            ObsoleteState = Removed;
            ObsoleteTag = '33.0';
#else
            ObsoleteState = Pending;
            ObsoleteTag = '30.0';
#endif
            Caption = 'Delivery Reminder Nos.';
            TableRelation = "No. Series";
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
        field(5005271; "Issued Delivery Reminder Nos."; Code[20])
        {
            ObsoleteReason = 'Moved to the Delivery Reminders app.';
#if CLEAN30
            ObsoleteState = Removed;
            ObsoleteTag = '33.0';
#else
            ObsoleteState = Pending;
            ObsoleteTag = '30.0';
#endif
            Caption = 'Issued Delivery Reminder Nos.';
            TableRelation = "No. Series";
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
#if CLEAN30
#pragma warning disable AS0105
#endif
        field(5005272; "Default Del. Rem. Date Field"; Enum "Delivery Reminder Date Type")
#if CLEAN30
#pragma warning restore AS0105
#endif
        {
            ObsoleteReason = 'Moved to the Delivery Reminders app.';
#if CLEAN30
            ObsoleteState = Removed;
            ObsoleteTag = '33.0';
#else
            ObsoleteState = Pending;
            ObsoleteTag = '30.0';
#endif
            Caption = 'Default Del. Rem. Date Field';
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
