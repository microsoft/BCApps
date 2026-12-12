#if not CLEANSCHEMA33
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Document;

using Microsoft.Foundation.AuditCodes;
using Microsoft.Purchases.Vendor;
#if not CLEAN30
using Microsoft.Utilities;
#endif

table 5005274 "Delivery Reminder Ledger Entry"
{
    ObsoleteReason = 'Moved to the Delivery Reminders app.';
#if CLEAN30
    ObsoleteState = Removed;
    ObsoleteTag = '33.0';
#else
    ObsoleteState = Pending;
    ObsoleteTag = '30.0';
#endif
    Caption = 'Delivery Reminder Ledger Entry';
#if not CLEAN30
    DrillDownPageID = "Deliv. Reminder Ledger Entries";
#endif
#if not CLEAN30
    LookupPageID = "Deliv. Reminder Ledger Entries";
#endif
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Entry No."; Integer)
        {
            Caption = 'Entry No.';
            NotBlank = true;
        }
        field(2; "Reminder No."; Code[20])
        {
            Caption = 'Reminder No.';
        }
        field(3; "Reminder Line No."; Integer)
        {
            Caption = 'Reminder Line No.';
        }
        field(10; "Vendor No."; Code[20])
        {
            Caption = 'Vendor No.';
            TableRelation = Vendor;
        }
        field(11; "Order No."; Code[20])
        {
            Caption = 'Order No.';
        }
        field(12; "Order Line No."; Integer)
        {
            Caption = 'Order Line No.';
        }
        field(13; Type; Option)
        {
            Caption = 'Type';
            OptionCaption = ' ,Account (G/L),Item';
            OptionMembers = " ","Account (G/L)",Item;
        }
        field(14; "No."; Code[20])
        {
            Caption = 'No.';
        }
        field(15; "Reorder Quantity"; Decimal)
        {
            AutoFormatType = 0;
            Caption = 'Reorder Quantity';
            DecimalPlaces = 0 : 5;
        }
        field(16; "Remaining Quantity"; Decimal)
        {
            AutoFormatType = 0;
            Caption = 'Remaining Quantity';
            DecimalPlaces = 0 : 5;
        }
        field(17; Quantity; Decimal)
        {
            AutoFormatType = 0;
            Caption = 'Quantity';
            DecimalPlaces = 0 : 5;
        }
        field(20; "Posting Date"; Date)
        {
            Caption = 'Posting Date';
        }
        field(21; "Document Date"; Date)
        {
            Caption = 'Document Date';
        }
        field(22; "User ID"; Code[50])
        {
            Caption = 'User ID';
            DataClassification = EndUserIdentifiableInformation;
        }
        field(23; "Source Code"; Code[10])
        {
            Caption = 'Source Code';
            TableRelation = "Source Code";
        }
        field(24; "Reminder Level"; Integer)
        {
            Caption = 'Reminder Level';
        }
        field(30; "Purch. Expected Receipt Date"; Date)
        {
            Caption = 'Purch. Expected Receipt Date';
        }
        field(31; "Days overdue"; Integer)
        {
            Caption = 'Days overdue';
        }
    }

    keys
    {
        key(Key1; "Entry No.")
        {
            Clustered = true;
        }
        key(Key2; "Order No.", "Order Line No.", "Posting Date")
        {
        }
        key(Key3; "Reminder No.", "Reminder Line No.")
        {
        }
        key(Key4; "Reminder No.", "Posting Date")
        {
        }
        key(Key5; "Vendor No.", "Posting Date")
        {
        }
    }

    fieldgroups
    {
    }

#if not CLEAN30
    procedure GetLastEntryNo(): Integer;
    var
        FindRecordManagement: Codeunit "Find Record Management";
    begin
        exit(FindRecordManagement.GetLastEntryIntFieldValue(Rec, FieldNo("Entry No.")))
    end;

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
