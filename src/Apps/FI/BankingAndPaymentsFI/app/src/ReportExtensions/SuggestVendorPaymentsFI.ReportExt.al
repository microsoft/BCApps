// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Payment;

using Microsoft.Purchases.Payables;

reportextension 13591 "Suggest Vendor Payments FI" extends "Suggest Vendor Payments"
{
    requestpage
    {
        layout
        {
            addbefore(SkipExportedPayments)
            {
                field(SentToBankFI; SentToBank)
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Sent to Bank';
                    ToolTip = 'Specifies if you want the batch job to only include vendor ledger entries for which payments have already been sent to the bank.';
#if not CLEAN30
                    Visible = FeatureEnabled;
#endif
                }
            }
        }

        trigger OnOpenPage()
#if not CLEAN30
        var
            Feature: Codeunit "Banking Payments Feature FI";
#endif
        begin
            RequestOptionsInitialized := true;
#if not CLEAN30
            FeatureEnabled := Feature.IsEnabled();
#endif
        end;
    }

    trigger OnPreReport()
#if not CLEAN30
    var
        Feature: Codeunit "Banking Payments Feature FI";
#endif
    begin
#if not CLEAN30
        if not Feature.IsEnabled() then
            exit;
#endif
        Payments.Initialize(RequestOptionsInitialized and SentToBank, GenJnlLine2);
        BindSubscription(Payments);
        Bound := true;
    end;

    trigger OnPostReport()
    begin
        if Bound then begin
            UnbindSubscription(Payments);
            Bound := false;
        end;
    end;

    var
        // The report owns this manual instance; report disposal also releases bindings on errors.
        Payments: Codeunit "Suggest Vendor Payments FI";
        SentToBank: Boolean;
        // XML execution also runs OnOpenPage; only bare request-page-free runs use the default.
        RequestOptionsInitialized: Boolean;
        Bound: Boolean;
#if not CLEAN30
        FeatureEnabled: Boolean;
#endif
}
