// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using Microsoft.Manufacturing.Wizard;

pageextension 20565 SubcTempProdOrdRtngListExt extends "Temp Prod. Ord. Rtng List"
{
    layout
    {
        addafter("No.")
        {
            field(SubcVendorNoSubcPrice; Rec."Vendor No. Subc. Price")
            {
                ApplicationArea = Manufacturing;
                Visible = PurchaseWizard;
            }
        }
    }

    trigger OnOpenPage()
    var
        SubcontractingManagement: Codeunit "Subcontracting Management";
    begin
        PurchaseWizard := SubcontractingManagement.IsPurchaseWizard();
    end;

    var
        PurchaseWizard: Boolean;
}