// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

/// <summary>
/// Allows administrators to view and change the Microsoft Copilot settings for the environment and for individual users.
/// </summary>
permissionset 7790 "Copilot Chat - Admin"
{
    Access = Public;
    Assignable = true;
    Caption = 'Microsoft Copilot Settings - Admin';

    Permissions = tabledata "Copilot Chat Env. Setting" = RIMD,
                  tabledata "Copilot Chat User Setting" = RIMD,
                  page "Copilot Chat Settings" = X,
                  page "Copilot Chat User Settings" = X;
}
