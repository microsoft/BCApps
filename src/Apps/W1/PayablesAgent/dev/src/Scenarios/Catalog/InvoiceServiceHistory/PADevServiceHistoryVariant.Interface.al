// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// What distinguishes one "Invoice for services billed before" from another. The default bodies are the BASE variant's values: a variant
/// implements only what it changes (plus its caption and description). Listed by the enum of the same name (value
/// name = variant code). PDF side: tools/dev-scenarios-pdf-gen/scenarios/invoice_service_history.py (same codes).
/// </summary>
interface "PADev Service History Variant"
{
    Access = Internal;

    procedure GetCaption(): Text;

    /// <summary>What this variant is about.</summary>
    procedure GetDescription(): Text;

    /// <summary>The PDF sent to the agent: InvoiceServiceHistory.&lt;CODE&gt;.pdf.</summary>
    procedure GetPdfResourceName(): Text
    begin
        exit('InvoiceServiceHistory.BASE.pdf'); // invoice KCS-2026-1002: the services worded as on the previous invoices
    end;
}
