#if not CLEANSCHEMA33
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Document;

table 5005275 "Delivery Reminder Comment Line"
{
    ObsoleteReason = 'Moved to the Delivery Reminders app.';
#if CLEAN30
    ObsoleteState = Removed;
    ObsoleteTag = '33.0';
#else
    ObsoleteState = Pending;
    ObsoleteTag = '30.0';
#endif
    Caption = 'Delivery Reminder Comment Line';
#if not CLEAN30
    DrillDownPageID = "Deliv. Rem. Comment Line List";
#endif
#if not CLEAN30
    LookupPageID = "Deliv. Rem. Comment Line List";
#endif
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Document Type"; Option)
        {
            Caption = 'Document Type';
            OptionCaption = 'Delivery Reminder,Issued Delivery Reminder';
            OptionMembers = "Delivery Reminder","Issued Delivery Reminder";
        }
        field(2; "No."; Code[20])
        {
            Caption = 'No.';
        }
        field(3; "Line No."; Integer)
        {
            Caption = 'Line No.';
        }
        field(4; Date; Date)
        {
            Caption = 'Date';
        }
        field(5; "Code"; Code[10])
        {
            Caption = 'Code';
        }
        field(6; Comment; Text[80])
        {
            Caption = 'Comment';
        }
    }

    keys
    {
        key(Key1; "Document Type", "No.", "Line No.")
        {
            Clustered = true;
        }
    }

    fieldgroups
    {
    }

#if not CLEAN30
    var
        DeliveryRemindersMgt: Codeunit "Deliv. Reminders Feature Mgt.";

    trigger OnInsert()
    begin
        if not IsTemporary() then
            DeliveryRemindersMgt.CheckLegacyEnabled();
    end;

    trigger OnModify()
    begin
        if not IsTemporary() then
            DeliveryRemindersMgt.CheckLegacyEnabled();
    end;

    trigger OnDelete()
    begin
        if not IsTemporary() then
            DeliveryRemindersMgt.CheckLegacyEnabled();
    end;

    trigger OnRename()
    begin
        if not IsTemporary() then
            DeliveryRemindersMgt.CheckLegacyEnabled();
    end;
#endif
}
#endif
