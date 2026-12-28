// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.Foundation.Reporting.FileNaming;

using Microsoft.Shared.Report;
using System.Environment.Configuration;

permissionset 149502 "Filename Layout Read"
{
    Assignable = false;

    Permissions = tabledata "Tenant Report Layout" = R,
                  page "Report Layouts" = X;
}
