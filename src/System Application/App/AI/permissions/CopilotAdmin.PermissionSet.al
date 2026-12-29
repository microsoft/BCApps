// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

/// <summary>
/// Allows administrators to view and change the Microsoft Copilot settings for the environment and for individual users.
/// </summary>
permissionset 7790 "Copilot - Admin"
{
    Access = Public;
    Assignable = true;
    Caption = 'Copilot - Admin';

    Permissions = tabledata "Copilot Environment Settings" = RIMD,
                  tabledata "Copilot User Settings" = RIMD,
                  page "Copilot Chat Settings" = X,
                  page "Copilot Chat User Settings" = X;
}