// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.CashDesk;

using Microsoft.Bank.BankAccount;

tableextension 11768 "Payment Method CZP" extends "Payment Method"
{
    fields
    {
        field(11740; "Cash Desk Code CZP"; Code[20])
        {
            Caption = 'Cash Desk Code';
            TableRelation = "Cash Desk CZP";
            DataClassification = CustomerContent;

            trigger OnValidate()
            begin
                if "Cash Desk Code CZP" = '' then
                    "Cash Document Action CZP" := "Cash Document Action CZP"::" "
                else begin
                    if xRec."Cash Document Action CZP" = "Cash Document Action CZP"::" " then
                        "Cash Document Action CZP" := "Cash Document Action CZP"::Create;
                    CheckCashDocumentAction();
                end;
            end;
        }
        field(11741; "Cash Document Action CZP"; Enum "Cash Document Action CZP")
        {
            Caption = 'Cash Document Action';
            NotBlank = true;
            DataClassification = CustomerContent;

            trigger OnValidate()
            begin
                if "Cash Document Action CZP" <> "Cash Document Action CZP"::" " then begin
                    TestField("Cash Desk Code CZP");
                    CheckCashDocumentAction();
                end;
            end;
        }
        field(11745; "Cash Document Amount Type CZP"; Enum "Cash Document Amount Type CZP")
        {
            Caption = 'Cash Document Amount Type';
            DataClassification = CustomerContent;
            ToolTip = 'Specifies the default value of the Amount Type field on the cash document line when this payment method is used.';

            trigger OnValidate()
            begin
                if "Cash Document Amount Type CZP" <> "Cash Document Amount Type CZP"::" " then
                    TestField("Cash Desk Code CZP");
            end;
        }
    }

    local procedure CheckCashDocumentAction()
    var
        EETManagementCZP: Codeunit "EET Management CZP";
    begin
        EETManagementCZP.CheckCashDocumentAction("Cash Desk Code CZP", "Cash Document Action CZP");
    end;
}
