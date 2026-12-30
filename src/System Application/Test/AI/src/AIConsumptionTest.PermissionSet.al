// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.AI;

using System.AI;

/// <summary>
/// Opens the AI consumption overview without permission to read the AI consumption summaries.
/// </summary>
permissionset 132693 "AI Consumption Test"
{
    Assignable = true;
    Caption = 'AI Consumption Test';

    Permissions = page "AI Consumption" = X;
}
