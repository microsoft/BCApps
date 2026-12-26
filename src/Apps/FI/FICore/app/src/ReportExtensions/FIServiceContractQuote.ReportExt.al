// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Service.Reports;

reportextension 13542 "FI Service Contract Quote" extends "Service Contract Quote"
{
    rendering
    {
        layout(FIServiceContractQuote)
        {
            Type = RDLC;
            LayoutFile = './src/ReportExtensions/Layouts/ServiceContractQuoteFI.rdlc';
            Caption = 'Service Contract Quote FI (RDLC)';
        }
    }
}
