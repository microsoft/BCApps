// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.Foundation.Reporting.FileNaming;

using Microsoft.Shared.Report;
using System.Environment.Configuration;
using System.Reflection;

permissionset 149501 "Filename Layout Edit"
{
    Assignable = false;

    Permissions = tabledata "Tenant Report Layout" = Rm,
                  page "Report Layouts" = X;
}
