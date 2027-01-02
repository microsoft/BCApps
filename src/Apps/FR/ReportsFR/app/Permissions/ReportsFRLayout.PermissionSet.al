// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Reports;

using Microsoft.Foundation.Reporting;
using System.Environment.Configuration;

permissionset 10829 "Reports FR Layout"
{
    Assignable = true;
    Caption = 'French report layout setup';
    IncludedPermissionSets = "Reports FR";

    Permissions = tabledata "Report Layout Selection" = ri,
                  tabledata "Tenant Report Layout Selection" = rim,
                  table "Report Layout Selection" = X;
}
