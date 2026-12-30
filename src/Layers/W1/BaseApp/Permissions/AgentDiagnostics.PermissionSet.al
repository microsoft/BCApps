// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Security.AccessControl;

using System.Environment.Consumption;

permissionset 4306 "Agent - Diagnostics"
{
    Assignable = true;
    Caption = 'Agent Diagnostics';
    IncludedPermissionSets = "D365 Agent",
                             "AI Consumption View";
    Permissions = tabledata "AI Consumption Log Entry" = R,
                  tabledata "User AI Consumption Data" = R,
                  system "Troubleshoot All Agents" = X;
}