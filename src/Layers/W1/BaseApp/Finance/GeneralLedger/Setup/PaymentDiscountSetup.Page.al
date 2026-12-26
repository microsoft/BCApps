// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Setup;

page 3505 "Payment Discount Setup"
{
    Access = Internal;
    Caption = 'Configure Payment Discount';
    PageType = StandardDialog;
    SourceTable = "General Ledger Setup";
    SourceTableTemporary = true;

    layout
    {
        area(Content)
        {
            field(Method; PaymentDiscountMethod)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Payment Discount Method';
                ToolTip = 'Specifies the payment discount method to capture when new documents are initialized.';
            }
            field(Combination; DiscountCombination)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Discount Combination';
                ToolTip = 'Specifies how line, invoice, and payment discounts are combined for newly initialized documents.';
            }
            label(NewDocuments)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'The selected settings apply only to newly initialized documents. Existing documents retain their captured settings.';
            }
        }
    }

    trigger OnQueryClosePage(CloseAction: Action): Boolean
    var
        PaymentDiscountPolicy: Codeunit "Payment Discount Policy";
    begin
        if CloseAction = Action::OK then begin
            PaymentDiscountPolicy.CheckCombination(PaymentDiscountMethod, DiscountCombination);
            Rec."Payment Discount Method" := PaymentDiscountMethod;
            Rec."Discount Combination" := DiscountCombination;
            Rec.Modify();
        end;
        exit(true);
    end;

    var
        PaymentDiscountMethod: Enum "Payment Discount Method";
        DiscountCombination: Enum "Discount Combination";

    procedure SetSetup(GLSetup: Record "General Ledger Setup")
    begin
        Rec := GLSetup;
        Rec.Insert();
        PaymentDiscountMethod := GLSetup."Payment Discount Method";
        DiscountCombination := GLSetup."Discount Combination";
    end;
}
