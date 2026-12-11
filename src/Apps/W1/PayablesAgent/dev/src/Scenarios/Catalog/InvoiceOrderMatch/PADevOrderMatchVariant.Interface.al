// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// What distinguishes one "Invoice for a received order" from another. The default bodies are the BASE variant's values: a variant
/// implements only what it changes (plus its caption and description). Listed by the enum of the same name (value
/// name = variant code). PDF side: tools/dev-scenarios-pdf-gen/scenarios/invoice_order_match.py (same codes).
/// </summary>
interface "PADev Order Match Variant"
{
    Access = Internal;

    procedure GetCaption(): Text;

    /// <summary>What this variant is about.</summary>
    procedure GetDescription(): Text;

    /// <summary>The PDF sent to the agent: InvoiceOrderMatch.&lt;CODE&gt;.pdf.</summary>
    procedure GetPdfResourceName(): Text
    begin
        exit('InvoiceOrderMatch.BASE.pdf'); // invoice BLF-2026-0457 quoting order PADEV-PO-1001: 4 chairs, 6 monitor stands
    end;
}
