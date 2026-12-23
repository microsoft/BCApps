// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

/// <summary>
/// The value of a per-user override of a Copilot pause and ask setting.
/// </summary>
enum 7792 "Copilot Chat Pause Override"
{
    Access = Internal;
    Extensible = false;

    value(0; "Use environment default")
    {
        Caption = 'Use environment default';
    }
    value(1; Blocked)
    {
        Caption = 'Blocked';
    }
    value(2; "Always Ask")
    {
        Caption = 'Always pause and ask';
    }
    value(3; "Proceed Without Asking")
    {
        Caption = 'Proceed without asking';
    }
}
