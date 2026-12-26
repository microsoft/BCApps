#if not CLEANSCHEMA33
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Document;

using Microsoft.Finance.Currency;
using Microsoft.Foundation.Address;
using Microsoft.Foundation.NoSeries;
#if not CLEAN30
using Microsoft.Purchases.Setup;
#endif
using Microsoft.Purchases.Vendor;
using System.Globalization;

table 5005270 "Delivery Reminder Header"
{
    ObsoleteReason = 'Moved to the Delivery Reminders app.';
#if CLEAN30
    ObsoleteState = Removed;
    ObsoleteTag = '33.0';
#else
    ObsoleteState = Pending;
    ObsoleteTag = '30.0';
#endif
    Caption = 'Delivery Reminder Header';
    DataCaptionFields = "No.", Name;
#if not CLEAN30
    DrillDownPageID = "Delivery Reminder List";
#endif
#if not CLEAN30
    LookupPageID = "Delivery Reminder List";
#endif
    DataClassification = CustomerContent;

    fields
    {
        field(1; "No."; Code[20])
        {
            Caption = 'No.';
        }
        field(2; "Vendor No."; Code[20])
        {
            Caption = 'Vendor No.';
            TableRelation = Vendor;

#if not CLEAN30
            trigger OnValidate()
            begin
                DeliveryReminderLine.Reset();
                DeliveryReminderLine.SetRange("Document No.", "No.");

                if (xRec."Vendor No." <> "Vendor No.") and
                   (xRec."Vendor No." <> '') and
                   DeliveryReminderLine.FindFirst()
                then begin
                    if not Confirm(DeleteLinesQst, false) then begin
                        "Vendor No." := xRec."Vendor No.";
                        exit;
                    end;
                    DeliveryReminderLine.DeleteAll();
                end;

                GetVend("Vendor No.");
                Name := Vend.Name;
                "Name 2" := Vend."Name 2";
                Address := Vend.Address;
                "Address 2" := Vend."Address 2";
                City := Vend.City;
                "Post Code" := Vend."Post Code";
                County := Vend.County;
                "Country/Region Code" := Vend."Country/Region Code";
                Contact := Vend.Contact;
                "Language Code" := Vend."Language Code";
                "Reminder Terms Code" := Vend."Delivery Reminder Terms";
                Validate("Reminder Terms Code");
            end;
#endif
        }
        field(3; Name; Text[100])
        {
            Caption = 'Name';
        }
        field(4; "Name 2"; Text[50])
        {
            Caption = 'Name 2';
        }
        field(5; Address; Text[100])
        {
            Caption = 'Address';
        }
        field(6; "Address 2"; Text[50])
        {
            Caption = 'Address 2';
        }
        field(7; "Post Code"; Code[20])
        {
            Caption = 'Post Code';
            TableRelation = "Post Code";
            ValidateTableRelation = false;
        }
        field(8; City; Text[30])
        {
            Caption = 'City';
        }
        field(9; County; Text[30])
        {
            Caption = 'County';
        }
        field(10; "Country/Region Code"; Code[10])
        {
            Caption = 'Country/Region Code';
            TableRelation = "Country/Region";
        }
        field(11; "Language Code"; Code[10])
        {
            Caption = 'Language Code';
            TableRelation = Language;
        }
        field(12; "Currency Code"; Code[10])
        {
            Caption = 'Currency Code';
            Editable = false;
            TableRelation = Currency;
        }
        field(13; Contact; Text[100])
        {
            Caption = 'Contact';
        }
        field(14; "Your Reference"; Text[35])
        {
            Caption = 'Your Reference';
        }
        field(21; "Posting Date"; Date)
        {
            Caption = 'Posting Date';
        }
        field(22; "Document Date"; Date)
        {
            Caption = 'Document Date';
        }
        field(24; "Reminder Terms Code"; Code[10])
        {
            Caption = 'Reminder Terms Code';
            TableRelation = "Delivery Reminder Term";

#if not CLEAN30
            trigger OnValidate()
            begin
                if CurrFieldNo = FieldNo("Reminder Terms Code") then
                    if Undo() then begin
                        "Reminder Terms Code" := xRec."Reminder Terms Code";
                        exit;
                    end;
                if "Reminder Terms Code" <> '' then begin
                    DeliveryReminderTerms.Get("Reminder Terms Code");
                    Validate("Reminder Level");
                end;
            end;
#endif
        }
        field(27; "Due Date"; Date)
        {
            Caption = 'Due Date';
        }
        field(28; "Reminder Level"; Integer)
        {
            Caption = 'Reminder Level';

#if not CLEAN30
            trigger OnValidate()
            begin
                if ("Reminder Level" <> 0) and ("Reminder Terms Code" <> '') then begin
                    DeliveryReminderTerms.Get("Reminder Terms Code");
                    DeliveryReminderLevel.SetRange("Reminder Terms Code", "Reminder Terms Code");
                    DeliveryReminderLevel.SetRange("No.", 1, "Reminder Level");
                    if DeliveryReminderLevel.FindLast() and ("Document Date" <> 0D) then
                        "Due Date" := CalcDate(DeliveryReminderLevel."Due Date Calculation", "Document Date");
                end;
            end;
#endif
        }
        field(29; "Posting Description"; Text[100])
        {
            Caption = 'Posting Description';
        }
        field(30; Comment; Boolean)
        {
            CalcFormula = exist("Delivery Reminder Comment Line" where("Document Type" = const("Delivery Reminder"),
                                                                        "No." = field("No.")));
            Caption = 'Comment';
            Editable = false;
            FieldClass = FlowField;
        }
        field(32; "User ID"; Code[50])
        {
            Caption = 'User ID';
            DataClassification = EndUserIdentifiableInformation;
        }
        field(37; "No. Series"; Code[20])
        {
            Caption = 'No. Series';
            Editable = false;
            TableRelation = "No. Series";
        }
        field(38; "Issuing No. Series"; Code[20])
        {
            Caption = 'Issuing No. Series';
            TableRelation = "No. Series";

#if not CLEAN30
            trigger OnLookup()
            var
                NoSeries: Codeunit "No. Series";
                IsHandled: Boolean;
            begin
                DeliveryReminderHeader := Rec;
                PurchSetup.Get();
                IsHandled := false;
                OnBeforeLookupIssuingNoSeries(Rec, IsHandled);
                if not IsHandled then begin
                    PurchSetup.TestField("Delivery Reminder Nos.");
                    PurchSetup.TestField("Issued Delivery Reminder Nos.");
                    if NoSeries.LookupRelatedNoSeries(PurchSetup."Issued Delivery Reminder Nos.", DeliveryReminderHeader."Issuing No. Series") then
                        DeliveryReminderHeader.Validate("Issuing No. Series");
                end;
                Rec := DeliveryReminderHeader;
            end;
#endif

#if not CLEAN30
            trigger OnValidate()
            var
                NoSeries: Codeunit "No. Series";
            begin
                if "Issuing No. Series" <> '' then begin
                    PurchSetup.Get();
                    PurchSetup.TestField("Delivery Reminder Nos.");
                    PurchSetup.TestField("Issued Delivery Reminder Nos.");
                    NoSeries.TestAreRelated(PurchSetup."Issued Delivery Reminder Nos.", "Issuing No. Series");
                end;
                TestField("Issuing No.", '');
            end;
#endif
        }
        field(39; "Issuing No."; Code[20])
        {
            Caption = 'Issuing No.';
        }
    }

    keys
    {
        key(Key1; "No.")
        {
            Clustered = true;
        }
        key(Key2; "Vendor No.")
        {
        }
    }

    fieldgroups
    {
        fieldgroup(DropDown; "No.", Name)
        {
        }
    }

#if not CLEAN30
    trigger OnDelete()
    begin
        if not IsTemporary() then
            DeliveryRemindersMgt.CheckLegacyEnabled();
        LockTable();
        DeliveryReminderLine.Reset();
        DeliveryReminderLine.SetRange("Document No.", "No.");
        DeliveryReminderLine.DeleteAll();

        DeliveryReminderCommentLine.Reset();
        DeliveryReminderCommentLine.SetRange("Document Type", DeliveryReminderCommentLine."Document Type"::"Delivery Reminder");
        DeliveryReminderCommentLine.SetRange("No.", "No.");
        DeliveryReminderCommentLine.DeleteAll();
    end;

    trigger OnInsert()
    var
        NoSeries: Codeunit "No. Series";
        IsHandled: Boolean;
    begin
        if not IsTemporary() then
            DeliveryRemindersMgt.CheckLegacyEnabled();
        PurchSetup.Get();
        IsHandled := false;
        OnBeforeInsert(Rec, IsHandled);
        if not IsHandled then begin
            if "No." = '' then begin
                PurchSetup.TestField("Delivery Reminder Nos.");
                PurchSetup.TestField("Issued Delivery Reminder Nos.");
                    "No. Series" := PurchSetup."Delivery Reminder Nos.";
                    if NoSeries.AreRelated("No. Series", xRec."No. Series") then
                        "No. Series" := xRec."No. Series";
                    "No." := NoSeries.GetNextNo("No. Series", "Posting Date");
            end;
            "Posting Description" := StrSubstNo(ReminderDescriptionLbl, "No.");
            if ("No. Series" <> '') and (PurchSetup."Delivery Reminder Nos." = PurchSetup."Issued Delivery Reminder Nos.") then
                "Issuing No. Series" := "No. Series"
            else
                if NoSeries.IsAutomatic(PurchSetup."Issued Delivery Reminder Nos.") then
                    "Issuing No. Series" := PurchSetup."Issued Delivery Reminder Nos.";
        end;
        if "Posting Date" = 0D then
            "Posting Date" := WorkDate();
        "Document Date" := WorkDate();

        if GetFilter("Vendor No.") <> '' then
            if GetRangeMin("Vendor No.") = GetRangeMax("Vendor No.") then
                Validate("Vendor No.", GetRangeMin("Vendor No."));
    end;

    var
        PurchSetup: Record "Purchases & Payables Setup";
        DeliveryReminderHeader: Record "Delivery Reminder Header";
        DeliveryReminderLine: Record "Delivery Reminder Line";
        DeliveryReminderTerms: Record "Delivery Reminder Term";
        DeliveryReminderLevel: Record "Delivery Reminder Level";
        DeliveryReminderCommentLine: Record "Delivery Reminder Comment Line";
        Vend: Record Vendor;
        DeliveryRemindersMgt: Codeunit "Deliv. Reminders Feature Mgt.";
        ReminderDescriptionLbl: Label 'Reminder %1', Comment = '%1 = Reminder number';
        DeleteLinesQst: Label 'All entered Lines will be deleted?';
        ChangeDeletesLinesMsg: Label 'This change will cause the existing lines to be deleted for this reminder.\\';
        ContinueQst: Label 'Do you want to continue?';

    [Scope('OnPrem')]
    procedure AssistEdit(OldReminderHeader: Record "Delivery Reminder Header"): Boolean
    var
        NoSeries: Codeunit "No. Series";
        IsHandled: Boolean;
    begin
        DeliveryReminderHeader := Rec;
        PurchSetup.Get();
        IsHandled := false;
        OnBeforeAssistEdit(DeliveryReminderHeader, OldReminderHeader, IsHandled);
        if not IsHandled then begin
            PurchSetup.TestField("Delivery Reminder Nos.");
            PurchSetup.TestField("Issued Delivery Reminder Nos.");
            if NoSeries.LookupRelatedNoSeries(PurchSetup."Delivery Reminder Nos.", OldReminderHeader."No. Series", DeliveryReminderHeader."No. Series") then begin
                DeliveryReminderHeader."No." := NoSeries.GetNextNo(DeliveryReminderHeader."No. Series");
                Rec := DeliveryReminderHeader;
                exit(true);
            end;
        end else
            exit(true);
    end;

    local procedure GetVend(VendNo: Code[20])
    begin
        if VendNo <> Vend."No." then
            Vend.Get(VendNo);
    end;

    local procedure Undo(): Boolean
    begin
        DeliveryReminderLine.SetRange("Document No.", "No.");
        if DeliveryReminderLine.FindFirst() then begin
            Commit();
            if not
               Confirm(
                 ChangeDeletesLinesMsg +
                 ContinueQst,
                 false)
            then
                exit(true);
            DeliveryReminderLine.DeleteAll();
            Modify();
        end;
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeAssistEdit(var DeliveryReminderHeader: Record "Delivery Reminder Header"; OldDeliveryReminderHeader: Record "Delivery Reminder Header"; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeInsert(var DeliveryReminderHeader: Record "Delivery Reminder Header"; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeLookupIssuingNoSeries(var DeliveryReminderHeader: Record "Delivery Reminder Header"; var IsHandled: Boolean)
    begin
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
