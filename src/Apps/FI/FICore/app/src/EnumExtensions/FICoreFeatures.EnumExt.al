// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.Core;

#if not CLEAN30
using Microsoft.Finance.FinancialReports;
using Microsoft.Finance.GeneralLedger.Reports;
#endif
using System.Environment.Configuration;

enumextension 13520 "FI Core Features" extends "Feature To Update"
{
#if not CLEAN30
    value(13547; FICompanyLegalDocuments)
    {
        Implementation = "Feature Data Update" = "Feature - FI Company Documents";
        ObsoleteState = Pending;
        ObsoleteReason = 'Finnish company documents will be enabled by default in version 30.0.';
        ObsoleteTag = '30.0';
    }

    value(13521; FIGLRegister)
    {
        Implementation = "Feature Data Update" = "Feature - FI G/L Register";
        ObsoleteState = Pending;
        ObsoleteReason = 'The Finnish G/L register feature will be enabled by default in version 30.0.';
        ObsoleteTag = '30.0';
    }
#endif
}
