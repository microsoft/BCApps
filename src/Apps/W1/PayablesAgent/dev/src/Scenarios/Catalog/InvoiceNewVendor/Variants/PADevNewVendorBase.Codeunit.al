// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>BASE: everything is the interface's default.</summary>
codeunit 133351 "PADev NewVendor Base" implements "PADev New Vendor Variant"
{
    Access = Internal;

    procedure GetCaption(): Text
    begin
        exit('Base');
    end;

    procedure GetDescription(): Text
    begin
        exit('Fernhill Print Studio Ltd (not in the company): business cards, flyers and a banner; minimal layout.');
    end;
}
