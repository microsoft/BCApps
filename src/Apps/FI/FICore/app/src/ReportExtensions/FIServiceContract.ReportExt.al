// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Service.Reports;

reportextension 13541 "FI Service Contract" extends "Service Contract"
{
    rendering
    {
        layout(FIServiceContract)
        {
            Type = RDLC;
            LayoutFile = './src/ReportExtensions/Layouts/ServiceContractFI.rdlc';
            Caption = 'Service Contract FI (RDLC)';
        }
    }
}
