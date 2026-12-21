// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Security.AccessControl;

using System.Agents;
using System.Environment.Consumption;

permissionset 4307 "AI Consumption View"
{
    Assignable = true;
    Caption = 'View AI consumption';
    Permissions = tabledata "AI Consumption Summary" = R,
                  tabledata Agent = r,
                  tabledata User = r,
                  tabledata "User Property" = r;
}
