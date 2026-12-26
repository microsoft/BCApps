// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Finance.Core;
using Microsoft.Foundation.Reporting;
using System.Security.AccessControl;

permissionsetextension 13548 "FI Company Documents" extends "D365 FINANCIAL REP."
{
    Permissions = codeunit "FI Company Document Reports" = X,
                  codeunit "FI Company Document Routing" = X,
                  codeunit "FI Core Feature Management" = X,
                  codeunit "FI Core Upgrade" = X,
#if not CLEAN30
#pragma warning disable AL0432
                  codeunit "Feature - FI Company Documents" = X,
#pragma warning restore AL0432
#endif
                  codeunit "FI Core Upgrade Tags" = X;
}
