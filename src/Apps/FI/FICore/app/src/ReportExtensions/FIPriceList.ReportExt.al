// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Inventory.Reports;

reportextension 13525 "FI Price List" extends "Price List"
{
    rendering
    {
        layout(FIPriceList)
        {
            Type = RDLC;
            LayoutFile = './src/ReportExtensions/Layouts/PriceList.rdlc';
            Caption = 'Price List FI (RDLC)';
        }
    }
}
