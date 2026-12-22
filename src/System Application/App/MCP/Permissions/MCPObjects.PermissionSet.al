// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.MCP;

permissionset 8350 "MCP - Objects"
{
    Access = Internal;
    Assignable = false;
    Caption = 'MCP - Objects';

    Permissions =
#if not CLEAN30
#pragma warning disable AL0432
                  page "MCP Billing Confirmation" = X,
#pragma warning restore AL0432
#endif
                  page "MCP Client Config. Mappings" = X,
                  page "MCP Client Mapping Editor" = X,
                  table "MCP API Publisher Group" = X,
                  table "MCP API Version" = X,
                  table "MCP Client Config. Mapping" = X,
                  table "MCP Configuration" = X,
                  table "MCP Configuration Agent" = X,
                  table "MCP Configuration Tool" = X,
                  table "MCP Config Warning" = X,
                  table "MCP Entra Application" = X,
                  table "MCP System Tool" = X,
                  table "MCP Server Feature" = X,
                  table "MCP API Object Buffer" = X;
}
