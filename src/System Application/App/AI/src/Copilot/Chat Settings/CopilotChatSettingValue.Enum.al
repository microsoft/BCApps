// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

/// <summary>
/// The value of a per-user Copilot Chat setting override.
/// </summary>
enum 7790 "Copilot Chat Setting Value"
{
    Access = Internal;
    Extensible = false;

    value(0; "Use environment default")
    {
        Caption = 'Use environment default';
    }
    value(1; On)
    {
        Caption = 'On';
    }
    value(2; Off)
    {
        Caption = 'Off';
    }
}
