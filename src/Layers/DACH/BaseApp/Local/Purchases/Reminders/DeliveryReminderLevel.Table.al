#if not CLEANSCHEMA33
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Document;

table 5005277 "Delivery Reminder Level"
{
    ObsoleteReason = 'Moved to the Delivery Reminders app.';
#if CLEAN30
    ObsoleteState = Removed;
    ObsoleteTag = '33.0';
#else
    ObsoleteState = Pending;
    ObsoleteTag = '30.0';
#endif
    Caption = 'Delivery Reminder Level';
#if not CLEAN30
    DrillDownPageID = "Delivery Reminder Levels";
#endif
#if not CLEAN30
    LookupPageID = "Delivery Reminder Levels";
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
        field(2; "No."; Integer)
        {
            Caption = 'No.';
            MinValue = 1;
            NotBlank = true;
        }
        field(3; "Due Date Calculation"; DateFormula)
        {
            Caption = 'Due Date Calculation';
        }
    }

    keys
    {
        key(Key1; "Reminder Terms Code", "No.")
        {
            Clustered = true;
        }
    }

    fieldgroups
    {
    }

#if not CLEAN30
    trigger OnDelete()
    begin
        if not IsTemporary() then
            DeliveryRemindersMgt.CheckLegacyEnabled();
        DeliveryReminderText.SetRange("Reminder Terms Code", "Reminder Terms Code");
        DeliveryReminderText.SetRange("Reminder Level", "No.");
        DeliveryReminderText.DeleteAll();
    end;

    var
        DeliveryReminderLevel: Record "Delivery Reminder Level";
        DeliveryReminderText: Record "Delivery Reminder Text";
        DeliveryRemindersMgt: Codeunit "Deliv. Reminders Feature Mgt.";

    [Scope('OnPrem')]
    procedure NewRecord()
    begin
        DeliveryReminderLevel.SetRange("Reminder Terms Code", "Reminder Terms Code");
        if DeliveryReminderLevel.FindLast() then;
        "No." := DeliveryReminderLevel."No." + 1;
    end;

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
