// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Sales.Receivables;


tableextension 13551 "Cust. Ledger Payments FI" extends "Cust. Ledger Entry"
{
    fields
    {
        field(13511; "Payment Reference No."; Code[20])
        {
            DataClassification = CustomerContent;
            Caption = 'Reference No.';
        }
        field(13516; "Disreg. Full Payment Discount"; Boolean)
        {
            DataClassification = CustomerContent;
            Caption = 'Disreg. Pmt. Disc. at Full Pmt';
        }
    }

    keys
    {
        key(PaymentReference; "Payment Reference No.") { }
    }
}
