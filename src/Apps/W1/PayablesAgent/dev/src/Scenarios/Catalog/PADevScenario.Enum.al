// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// The catalog of scenarios (one expected behavior each, see interface "PADev Scenario"). Value name = scenario folder
/// next to this file (without spaces) = PDF module in tools/dev-scenarios-pdf-gen (snake case).
/// </summary>
enum 133300 "PADev Scenario" implements "PADev Scenario"
{
    Access = Internal;
    Extensible = false;

    value(0; "Invoice No Order")
    {
        Caption = 'Invoice from a known vendor (no order)', Locked = true;
        Implementation = "PADev Scenario" = "PADev Invoice No Order";
    }
    value(1; "Invoice Service History")
    {
        Caption = 'Invoice for services billed before', Locked = true;
        Implementation = "PADev Scenario" = "PADev Invoice Service History";
    }
    value(2; "Invoice New Vendor")
    {
        Caption = 'Invoice from an unknown vendor', Locked = true;
        Implementation = "PADev Scenario" = "PADev Invoice New Vendor";
    }
    value(3; "Invoice Order Match")
    {
        Caption = 'Invoice for a received order', Locked = true;
        Implementation = "PADev Scenario" = "PADev Invoice Order Match";
    }
    value(4; "Invoice Utility Bill")
    {
        Caption = 'Utility bill for a one-line order', Locked = true;
        Implementation = "PADev Scenario" = "PADev Invoice Utility Bill";
    }
    value(5; "Credit Memo Applied")
    {
        Caption = 'Credit note for a posted invoice', Locked = true;
        Implementation = "PADev Scenario" = "PADev Credit Memo Applied";
    }
}
