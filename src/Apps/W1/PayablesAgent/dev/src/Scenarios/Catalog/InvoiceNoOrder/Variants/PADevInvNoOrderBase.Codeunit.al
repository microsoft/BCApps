// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>BASE: everything is the interface's default.</summary>
codeunit 133331 "PADev InvNoOrder Base" implements "PADev Invoice No Order Variant"
{
    Access = Internal;

    procedure GetCaption(): Text
    begin
        exit('Base');
    end;

    procedure GetDescription(): Text
    begin
        exit('Sunshine Office Supplies Ltd, two known items, classic invoice layout.');
    end;
}
