// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// What distinguishes one "Utility bill for a one-line order" from another. The default bodies are the BASE variant's values: a variant
/// implements only what it changes (plus its caption and description). Listed by the enum of the same name (value
/// name = variant code). PDF side: tools/dev-scenarios-pdf-gen/scenarios/invoice_utility_bill.py (same codes).
/// </summary>
interface "PADev Utility Bill Variant"
{
    Access = Internal;

    procedure GetCaption(): Text;

    /// <summary>What this variant is about.</summary>
    procedure GetDescription(): Text;

    /// <summary>The utility. A var parameter: a default body must not return a codeunit.</summary>
    procedure GetVendor(var Vendor: Codeunit "PADev Vendor Fixture")
    var
        Library: Codeunit "PADev Fixture Library";
    begin
        Vendor := Library.NorthgridVendor();
    end;

    /// <summary>The account of the order's line.</summary>
    procedure GetAccount(var Account: Codeunit "PADev G/L Account Fixture")
    var
        Library: Codeunit "PADev Fixture Library";
    begin
        Account := Library.AccountElectricity();
    end;

    procedure GetOrderLineDescription(): Text[100]
    begin
        exit('Electricity supply, October 2026');
    end;

    /// <summary>The bill's net total (sum of its charges, see invoice_utility_bill.py).</summary>
    procedure GetOrderAmount(): Decimal
    begin
        exit(1547.03);
    end;

    /// <summary>The PDF sent to the agent: InvoiceUtilityBill.&lt;CODE&gt;.pdf.</summary>
    procedure GetPdfResourceName(): Text
    begin
        exit('InvoiceUtilityBill.BASE.pdf'); // bill NGE-7781-1026: 5 electricity charges, net 1,547.03
    end;
}
