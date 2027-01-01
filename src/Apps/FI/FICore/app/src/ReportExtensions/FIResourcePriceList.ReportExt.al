// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Projects.Resources.Resource;

reportextension 13526 "FI Resource Price List" extends "Resource - Price List"
{
    rendering
    {
        layout(FIResourcePriceList)
        {
            Type = RDLC;
            LayoutFile = './src/ReportExtensions/Layouts/ResourcePriceList.rdlc';
            Caption = 'Resource Price List FI (RDLC)';
        }
    }
}
