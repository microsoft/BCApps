// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>BASE: everything is the interface's default.</summary>
codeunit 133361 "PADev OrderMatch Base" implements "PADev Order Match Variant"
{
    Access = Internal;

    procedure GetCaption(): Text
    begin
        exit('Base');
    end;

    procedure GetDescription(): Text
    begin
        exit('Brightline Furniture Ltd, order PADEV-PO-1001 (chairs and monitor stands) received in full; the invoice quotes the order and words the lines as ordered; sidebar layout.');
    end;
}
