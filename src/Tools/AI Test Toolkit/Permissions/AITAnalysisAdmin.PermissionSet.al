// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

permissionset 149035 "AIT Analysis Admin"
{
    Caption = 'AI Evaluation Analysis Admin';
    Assignable = true;
    IncludedPermissionSets = "AI Test Toolkit";
    Permissions = tabledata "AIT Analysis Setup" = RIMD;
}
