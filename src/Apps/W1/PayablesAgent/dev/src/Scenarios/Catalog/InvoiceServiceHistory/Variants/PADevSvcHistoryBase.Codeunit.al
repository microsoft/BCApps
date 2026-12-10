// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>BASE: everything is the interface's default.</summary>
codeunit 133341 "PADev SvcHistory Base" implements "PADev Service History Variant"
{
    Access = Internal;

    procedure GetCaption(): Text
    begin
        exit('Base');
    end;

    procedure GetDescription(): Text
    begin
        exit('Kestrel Consulting Ltd: IT support, licences and travel, worded as on its two previous invoices; minimal layout.');
    end;
}
