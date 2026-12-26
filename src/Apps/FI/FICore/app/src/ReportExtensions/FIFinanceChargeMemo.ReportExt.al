// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Sales.FinanceCharge;

reportextension 13535 "FI Finance Charge Memo" extends "Finance Charge Memo"
{
    rendering
    {
        layout(FIFinanceChargeMemo)
        {
            Type = RDLC;
            LayoutFile = './src/ReportExtensions/Layouts/FinanceChargeMemo.rdlc';
            Caption = 'Finance Charge Memo FI (RDLC)';
        }
    }
}
