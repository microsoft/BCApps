// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Reports;

using Microsoft.Localization.FI;
using System.Security.AccessControl;

permissionsetextension 13524 "FI G/L Register" extends "D365 FINANCIAL REP."
{
    Permissions = report "FI G/L Register" = X,
                  codeunit "FI G/L Register Launcher" = X,
                  codeunit "FI Core Feature Management" = X,
                  codeunit "FI Core Upgrade" = X,
#if not CLEAN30
#pragma warning disable AL0432
                  codeunit "Feature - FI G/L Register" = X,
#pragma warning restore AL0432
#endif
                  codeunit "FI Core Upgrade Tags" = X;
}
