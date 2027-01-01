// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Sales.Customer;

reportextension 13533 "FI Statement" extends Statement
{
    rendering
    {
        layout(FIStatement)
        {
            Type = RDLC;
            LayoutFile = './src/ReportExtensions/Layouts/Statement.rdlc';
            Caption = 'Statement FI (RDLC)';
        }
    }
}
