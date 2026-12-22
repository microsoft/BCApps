// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.Wizard;

pageextension 20573 SubcTempBOMLineExt extends "Temp BOM Lines"
{
    layout
    {
        addlast(Lines)
        {
            field(SubcComponentSupplyMethod; Rec."Component Supply Method")
            {
                ApplicationArea = Manufacturing;
                Caption = 'Subcontracting Type';
                Visible = PurchaseWizard;
                Editable = PurchaseWizard;
                ToolTip = 'Specifies the subcontracting type for this BOM component.';

                trigger OnValidate()
                begin
                    if Rec."Component Supply Method" = Rec."Component Supply Method"::"Vendor-Supplied" then
                        Rec.FieldError("Component Supply Method");

                    if (Rec."Routing Link Code" = '') and (Rec."Component Supply Method" <> Rec."Component Supply Method"::Empty) then begin
                        GetManufacturingSetup();
                        Rec."Routing Link Code" := ManufacturingSetup."Subc. Rtng. Link Purch Prov";
                    end;
                end;
            }
        }
    }

    trigger OnOpenPage()
    var
        SubcontractingManagement: Codeunit "Subcontracting Management";
    begin
        PurchaseWizard := SubcontractingManagement.IsPurchaseWizard();
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        if PurchaseWizard then
            Rec."Component Supply Method" := xRec."Component Supply Method";
    end;

    var
        ManufacturingSetup: Record "Manufacturing Setup";
        ManufacturingSetupRead: Boolean;
        PurchaseWizard: Boolean;

    local procedure GetManufacturingSetup()
    begin
        if not ManufacturingSetupRead then begin
            ManufacturingSetup.SetLoadFields("Subc. Rtng. Link Purch Prov");
            ManufacturingSetup.Get();
            ManufacturingSetupRead := true;
        end;
    end;
}