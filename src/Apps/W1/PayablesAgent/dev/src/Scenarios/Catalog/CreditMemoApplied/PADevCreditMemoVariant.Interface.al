// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// What distinguishes one "Credit note for a posted invoice" from another. The default bodies are the BASE variant's values: a variant
/// implements only what it changes (plus its caption and description). Listed by the enum of the same name (value
/// name = variant code). PDF side: tools/dev-scenarios-pdf-gen/scenarios/credit_memo_applied.py (same codes).
/// </summary>
interface "PADev Credit Memo Variant"
{
    Access = Internal;

    procedure GetCaption(): Text;

    /// <summary>What this variant is about.</summary>
    procedure GetDescription(): Text;

    /// <summary>The PDF sent to the agent: CreditMemoApplied.&lt;CODE&gt;.pdf.</summary>
    procedure GetPdfResourceName(): Text
    begin
        exit('CreditMemoApplied.BASE.pdf'); // credit note SOS-CN-0042 for invoice SOS-10180: 2 damaged desk lamps
    end;
}
