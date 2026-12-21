// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit.Evals;

using System.TestTools.AITestToolkit;

permissionset 149070 "AIT Analysis Evals"
{
    Assignable = true;
    IncludedPermissionSets = "AI Test Toolkit";
    Permissions = codeunit "AIT Analysis Evals" = X,
                  codeunit "AIT Analysis Evals Install" = X;
}
