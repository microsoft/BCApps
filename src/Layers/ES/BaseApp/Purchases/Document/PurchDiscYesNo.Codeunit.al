// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Document;

using Microsoft.Finance.GeneralLedger.Setup;
using System.Utilities;

codeunit 71 "Purch.-Disc. (Yes/No)"
{
    TableNo = "Purchase Line";

    trigger OnRun()
    var
        PurchaseHeader: Record "Purchase Header";
        GLSetup: Record "General Ledger Setup";
        ConfirmManagement: Codeunit "Confirm Management";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        IsHandled: Boolean;
        ConfirmationText: Text[1024];
    begin
        IsHandled := false;
        OnBeforeOnRun(Rec, IsHandled);
        if IsHandled then
            exit;

        if PurchaseHeader.Get(Rec."Document Type", Rec."Document No.") then
            GLSetup := PaymentDiscountContextMgt.GetPurchaseDiscountSetup(PurchaseHeader)
        else
            GLSetup.Get();
        if GLSetup.ShouldCalculatePaymentDiscountOnLines(PurchaseHeader."Payment Discount Context ID") then
            ConfirmationText := Text1100000
        else
            ConfirmationText := Text000;
        if ConfirmManagement.GetResponseOrDefault(ConfirmationText, true) then
            CODEUNIT.Run(CODEUNIT::"Purch.-Calc.Discount", Rec);
    end;

    var
#pragma warning disable AA0074
        Text000: Label 'Do you want to calculate the invoice discount?';
        Text1100000: Label 'Do you want to calculate the invoice discount and payment discount?';
#pragma warning restore AA0074

    [IntegrationEvent(false, false)]
    local procedure OnBeforeOnRun(var PurchaseLine: Record "Purchase Line"; var IsHandled: Boolean)
    begin
    end;
}

