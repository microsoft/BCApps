// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.Agents.Designer.AgentSamples.SalesValidation;

using Microsoft.Sales.Document;

pageextension 4450 "SV Sales Order Currency" extends "Sales Order"
{
    layout
    {
        addlast("Shipping and Billing")
        {
            field(SVUsesLocalCurrency; Rec."Currency Code" = '')
            {
                ApplicationArea = All;
                Caption = 'Uses Local Currency';
                Editable = false;
                Visible = false;
                ToolTip = 'Specifies whether this sales order has a blank Currency Code and uses local currency.';
            }
        }
    }
}
