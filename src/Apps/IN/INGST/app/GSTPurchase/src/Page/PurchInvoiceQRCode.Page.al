// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GST.Purchase;

using Microsoft.Purchases.History;

page 18006 "Purch. Invoice QR Code"
{
    Caption = 'Purch. Invoice QR Code';
    PageType = CardPart;
    SourceTable = "Purch. Inv. Header";
    Editable = false;

    layout
    {
        area(Content)
        {
            field("QR Code"; Rec."QR Code")
            {
                ApplicationArea = Basic, Suite;
                DrillDown = false;
                ToolTip = 'Specifies the QR code assigned by the e-invoice portal for the purchase invoice.';
            }
        }
    }
}
