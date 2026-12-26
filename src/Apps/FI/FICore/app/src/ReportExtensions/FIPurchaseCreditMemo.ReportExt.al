// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Purchases.History;

reportextension 13530 "FI Purchase Credit Memo" extends "Purchase - Credit Memo"
{
    rendering
    {
        layout(FIPurchaseCreditMemo)
        {
            Type = RDLC;
            LayoutFile = './src/ReportExtensions/Layouts/PurchaseCreditMemo.rdlc';
            Caption = 'Purchase Credit Memo FI (RDLC)';
        }
    }
}
