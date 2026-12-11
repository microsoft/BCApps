// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.Agents.Designer.AgentSamples.SalesValidation;

using Microsoft.Sales.Document;

pagecustomization SVSalesOrderSubform customizes "Sales Order Subform"
{
    ClearLayout = true;
    ClearActions = true;

    layout
    {
        modify(Type)
        {
            Visible = false;
        }
        modify(FilteredTypeField)
        {
            Visible = false;
        }
        addbefore("No.")
        {
            field(SVLineType; Rec.Type)
            {
                ApplicationArea = All;
                Caption = 'Type';
                Editable = false;
                Visible = true;
            }
        }
        modify("No.")
        {
            Visible = true;
        }
        modify(Description)
        {
            Visible = true;
        }
        modify("Location Code")
        {
            Visible = true;
        }
        modify(Quantity)
        {
            Visible = true;
        }
        modify("Reserved Quantity")
        {
            Visible = true;
        }
        modify("Shipment Date")
        {
            Visible = true;
        }
        modify("Total Amount Excl. VAT")
        {
            Visible = true;
        }
    }
}
