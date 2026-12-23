// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

/// <summary>
/// Specifies how Copilot behaves when it needs to take a sensitive action, such as deleting records.
/// </summary>
enum 7791 "Copilot Chat Pause Behavior"
{
    Access = Internal;
    Extensible = false;

    value(2; Blocked)
    {
        Caption = 'Blocked';
    }
    value(0; "Always Ask")
    {
        Caption = 'Always pause and ask';
    }
    value(1; "Proceed Without Asking")
    {
        Caption = 'Proceed without asking';
    }
}
