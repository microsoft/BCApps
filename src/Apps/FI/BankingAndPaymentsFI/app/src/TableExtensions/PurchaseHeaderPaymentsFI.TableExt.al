// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Purchases.Document;

using Microsoft.Bank.BankAccount;
#if not CLEAN30
using Microsoft.Bank.Payment;
#endif

tableextension 13539 "Purchase Header Payments FI" extends "Purchase Header"
{
    fields
    {
        field(13512; "Bank Message Type"; Option)
        {
            DataClassification = CustomerContent;
            Caption = 'Message Type';
            InitValue = "Reference No.";
            OptionCaption = 'Reference No.,Invoice Information,Message,Long Message,Tax Message';
            OptionMembers = "Reference No.","Invoice Information",Message,"Long Message","Tax Message";

            trigger OnValidate()
            begin
#if not CLEAN30
                if not Feature.IsEnabled() then
                    exit;
#endif

                BankNosCheck.PurchMessageCheck(Rec);
            end;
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

                if ("Payment Message" <> '') and ("Bank Message Type" = "Bank Message Type"::"Reference No.") then begin
                    if StrLen("Payment Message") > 20 then
                        Error(Text1090000, FieldCaption("Payment Message"), 20);
                    BankNosCheck.InvReferenceCheck("Payment Message");
                end;

                if "Bank Message Type" = "Bank Message Type"::Message then
                    if StrLen("Payment Message") > 70 then
                        Error(Text1090000, FieldCaption("Payment Message"), 70);

                if ("Payment Message" <> '') and ("Bank Message Type" = "Bank Message Type"::"Tax Message") then begin
                    if StrLen("Payment Message") > 20 then
                        Error(Text1090000, FieldCaption("Payment Message"), 20);
                    BankNosCheck.InvReferenceCheck("Payment Message");
                end;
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
                        Error(Text1090003, FieldCaption("Payment Message"), FieldCaption("Payment Message 2"), 420);
            end;
        }
    }

    var
        BankNosCheck: Codeunit "Bank Nos Check FI";
        Text1090000: Label '%1 cannot exceed %2 characters.';
        Text1090003: Label 'The combined length of %1 and %2 cannot exceed %3 characters.';
#if not CLEAN30
        Feature: Codeunit "Banking Payments Feature FI";
#endif
}
