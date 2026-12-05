#if not CLEANSCHEMA33
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Document;

table 5005278 "Delivery Reminder Text"
{
    ObsoleteReason = 'Moved to the Delivery Reminders app.';
#if CLEAN30
    ObsoleteState = Removed;
    ObsoleteTag = '33.0';
#else
    ObsoleteState = Pending;
    ObsoleteTag = '30.0';
#endif
    Caption = 'Delivery Reminder Text';
#if not CLEAN30
    DrillDownPageID = "Delivery Reminder Text";
#endif
#if not CLEAN30
    LookupPageID = "Delivery Reminder Text";
#endif
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Reminder Terms Code"; Code[10])
        {
            Caption = 'Reminder Terms Code';
            NotBlank = true;
            TableRelation = "Delivery Reminder Term";
        }
        field(2; "Reminder Level"; Integer)
        {
            Caption = 'Reminder Level';
            MinValue = 1;
            NotBlank = true;
            TableRelation = "Delivery Reminder Level"."No." where("Reminder Terms Code" = field("Reminder Terms Code"));
        }
        field(3; Position; Option)
        {
            Caption = 'Position';
            OptionCaption = 'Beginning,Ending';
            OptionMembers = Beginning,Ending;
        }
        field(4; "Line No."; Integer)
        {
            Caption = 'Line No.';
        }
        field(5; Description; Text[100])
        {
            Caption = 'Description';
        }
    }

    keys
    {
        key(Key1; "Reminder Terms Code", "Reminder Level", Position, "Line No.")
        {
            Clustered = true;
        }
    }

    fieldgroups
    {
    }

#if not CLEAN30
    trigger OnInsert()
    begin
        if not IsTemporary() then
            DeliveryRemindersMgt.CheckLegacyEnabled();
        DeliveryReminderLevel.Get("Reminder Terms Code", "Reminder Level");
    end;

    var
        DeliveryRemindersMgt: Codeunit "Deliv. Reminders Feature Mgt.";
        DeliveryReminderLevel: Record "Delivery Reminder Level";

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
