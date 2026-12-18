// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Finance.GeneralLedger.Journal;

using Microsoft.Bank.BankAccount;
#if not CLEAN30
using Microsoft.Bank.Payment;
#endif

tableextension 13536 "Gen. Journal Payments FI" extends "Gen. Journal Line"
{
    fields
    {
        modify("Due Date")
        {
            trigger OnAfterValidate()
            begin
#if not CLEAN30
                if not Feature.IsEnabled() then
                    exit;
#endif
                if Rec."Planned Payment Date" = 0D then
                    Rec."Planned Payment Date" := Rec."Due Date";
            end;
        }
        field(13511; "Payment Reference No."; Code[20])
        {
            DataClassification = CustomerContent;
            Caption = 'Reference No.';
        }
        field(13512; "Bank Message Type"; Option)
        {
            DataClassification = CustomerContent;
            Caption = 'Message Type';
            InitValue = "Reference No";
            OptionCaption = 'Reference No,Invoice Information,Message,Long Message,Tax Message';
            OptionMembers = "Reference No","Invoice Information",Message,"Long Message","Tax Message";
        }
        field(13513; "Payment Message"; Text[250])
        {
            DataClassification = CustomerContent;
            Caption = 'Invoice Message';

            trigger OnValidate()
            begin
#if not CLEAN30
                if not Feature.IsEnabled() then
                    exit;
#endif
                if ("Payment Message" <> '') and ("Bank Message Type" = "Bank Message Type"::"Reference No") then begin
                    if StrLen("Payment Message") > 20 then
                        Error(Text1090006Lbl, FieldCaption("Payment Message"), 20);
                    BankNosCheck.InvReferenceCheck(CopyStr("Payment Message", 1, 20));
                end;
                if "Bank Message Type" = "Bank Message Type"::Message then
                    if StrLen("Payment Message") > 70 then
                        Error(Text1090006Lbl, FieldCaption("Payment Message"), 70);
            end;
        }
        field(13514; "Payment Message 2"; Text[250])
        {
            DataClassification = CustomerContent;
            Caption = 'Invoice Message 2';

            trigger OnValidate()
            begin
#if not CLEAN30
                if not Feature.IsEnabled() then
                    exit;
#endif
                if "Bank Message Type" = "Bank Message Type"::"Long Message" then
                    if StrLen("Payment Message" + "Payment Message 2") > 420 then
                        Error(Text1090008Lbl, FieldCaption("Payment Message"), FieldCaption("Payment Message 2"), 420);
            end;
        }
        field(13515; "Planned Payment Date"; Date)
        {
            DataClassification = CustomerContent;
            Caption = 'Payment date';
        }
    }

    keys
    {
        key(PaymentReference; "Journal Template Name", "Journal Batch Name", "Applies-to Doc. No.", "Payment Reference No.") { }
    }

    var
        BankNosCheck: Codeunit "Bank Nos Check FI";
#if not CLEAN30
        Feature: Codeunit "Banking Payments Feature FI";
#endif
        Text1090006Lbl: Label '%1 cannot exceed %2 characters.', Comment = '%1 = field caption, %2 = maximum length';
        Text1090008Lbl: Label 'The combined length of %1 and %2 cannot exceed %3 characters.', Comment = '%1 = first field caption, %2 = second field caption, %3 = maximum combined length';
}
