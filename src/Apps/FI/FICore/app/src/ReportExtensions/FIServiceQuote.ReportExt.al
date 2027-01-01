// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Service.Document;

reportextension 13539 "FI Service Quote" extends "Service Quote"
{
    rendering
    {
        layout(FIServiceQuote)
        {
            Type = RDLC;
            LayoutFile = './src/ReportExtensions/Layouts/ServiceQuoteFI.rdlc';
            Caption = 'Service Quote FI (RDLC)';
        }
    }
}
