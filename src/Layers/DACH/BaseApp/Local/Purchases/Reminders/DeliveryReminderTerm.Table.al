#if not CLEANSCHEMA33
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Document;

table 5005276 "Delivery Reminder Term"
{
    ObsoleteReason = 'Moved to the Delivery Reminders app.';
#if CLEAN30
    ObsoleteState = Removed;
    ObsoleteTag = '33.0';
#else
    ObsoleteState = Pending;
    ObsoleteTag = '30.0';
#endif
    Caption = 'Delivery Reminder Term';
    DataCaptionFields = "Code", Description;
#if not CLEAN30
    DrillDownPageID = "Delivery Reminder Terms List";
#endif
#if not CLEAN30
    LookupPageID = "Delivery Reminder Terms List";
#endif
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Code"; Code[10])
        {
            Caption = 'Code';
            NotBlank = true;
        }
        field(2; Description; Text[30])
        {
            Caption = 'Description';
        }
        field(3; "Max. No. of Delivery Reminders"; Integer)
        {
            Caption = 'Max. No. of Delivery Reminders';
            MinValue = 0;
        }
    }

    keys
    {
        key(Key1; "Code")
        {
            Clustered = true;
        }
    }

    fieldgroups
    {
        fieldgroup(DropDown; "Code", Description, "Max. No. of Delivery Reminders")
        {
        }
    }

#if not CLEAN30
    trigger OnDelete()
    begin
        if not IsTemporary() then
            DeliveryRemindersMgt.CheckLegacyEnabled();
        DeliveryReminderLevel.SetRange("Reminder Terms Code", Code);
        DeliveryReminderLevel.DeleteAll(true);
    end;

    var
        DeliveryRemindersMgt: Codeunit "Deliv. Reminders Feature Mgt.";
        DeliveryReminderLevel: Record "Delivery Reminder Level";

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

    trigger OnRename()
    begin
        if not IsTemporary() then
            DeliveryRemindersMgt.CheckLegacyEnabled();
    end;
#endif
}
#endif
