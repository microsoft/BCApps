// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// What distinguishes one "Invoice from an unknown vendor" from another. The default bodies are the BASE variant's values: a variant
/// implements only what it changes (plus its caption and description). Listed by the enum of the same name (value
/// name = variant code). PDF side: tools/dev-scenarios-pdf-gen/scenarios/invoice_new_vendor.py (same codes).
/// </summary>
interface "PADev New Vendor Variant"
{
    Access = Internal;

    procedure GetCaption(): Text;

    /// <summary>What this variant is about.</summary>
    procedure GetDescription(): Text;

    /// <summary>The vendor the document is from, as a run would create it. A var parameter: a default body must not return a codeunit.</summary>
    procedure GetCreatedVendor(var NewVendor: Codeunit "PADev New Vendor Side Effect")
    var
        Library: Codeunit "PADev Fixture Library";
    begin
        NewVendor := Library.FernhillCreatedVendor();
    end;

    /// <summary>The PDF sent to the agent: InvoiceNewVendor.&lt;CODE&gt;.pdf.</summary>
    procedure GetPdfResourceName(): Text
    begin
        exit('InvoiceNewVendor.BASE.pdf'); // invoice FPS-0388 from Fernhill: business cards, flyers, a banner
    end;
}
