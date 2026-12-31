// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Purchases.Setup;

using Microsoft.Foundation.NoSeries;

tableextension 13545 "Purch. Setup Payments FI" extends "Purchases & Payables Setup"
{
    fields
    {
        field(13519; "Payment Batch Nos."; Code[20])
        {
            DataClassification = CustomerContent;
            Caption = 'Bank Batch Nos.';
            TableRelation = "No. Series";
        }
    }
}
