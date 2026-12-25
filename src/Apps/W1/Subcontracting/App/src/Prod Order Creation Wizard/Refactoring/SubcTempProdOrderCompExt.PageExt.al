// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.Wizard;

pageextension 20564 SubcTempProdOrderCompExt extends "Temp Prod. Order Comp. List"
{
    layout
    {
        modify("Location Code")
        {
            trigger OnAfterValidate()
            begin
                UpdateComponentOrigin();
            end;
        }
        modify("Flushing Method")
        {
            trigger OnAfterValidate()
            begin
                UpdateComponentOrigin();
            end;
        }
        addafter("Location Code")
        {
            field(SubcComponentSupplyMethod; Rec."Component Supply Method")
            {
                ApplicationArea = Manufacturing;
                Caption = 'Subcontracting Type';
                Visible = PurchaseWizard;
                Editable = PurchaseWizard;
                ToolTip = 'Specifies the subcontracting type for this production order component.';

                trigger OnValidate()
                var
                    SubcontractingManagement: Codeunit "Subcontracting Management";
                begin
                    if Rec."Component Supply Method" = Rec."Component Supply Method"::"Vendor-Supplied" then
                        Rec.FieldError("Component Supply Method");

                    if (Rec."Routing Link Code" = '') and (Rec."Component Supply Method" <> Rec."Component Supply Method"::Empty) then begin
                        GetManufacturingSetup();
                        Rec."Routing Link Code" := ManufacturingSetup."Subc. Rtng. Link Purch Prov";
                    end;

                    if Rec."Component Supply Method" in [Rec."Component Supply Method"::"Transfer to Vendor", Rec."Component Supply Method"::Empty] then begin
                        if Rec."Component Supply Method" = Rec."Component Supply Method"::"Transfer to Vendor" then
                            OnBeforeRestoreTransferLocation(Rec);
                        SubcontractingManagement.ValidateProdOrderCompLocationPreservingFlushingMethod(Rec, Rec."Subc. Original Location Code");
                        // Routing refresh restores the saved bin, which may predate a change to the flushing method.
                        Rec."Subc. Orig. Bin Code" := Rec."Bin Code";
                    end else
                        OnValidateOnAfterSubcontractingTypeChangedToNonTransfer(Rec);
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
        if not PurchaseWizard then
            exit;
        Rec."Component Supply Method" := xRec."Component Supply Method";
        Rec."Subc. Original Location Code" := xRec."Subc. Original Location Code";
    end;

    var
        ManufacturingSetup: Record "Manufacturing Setup";
        ManufacturingSetupRead: Boolean;
        PurchaseWizard: Boolean;

    local procedure UpdateComponentOrigin()
    var
        TempProdOrderComponent: Record "Prod. Order Component" temporary;
    begin
        if not PurchaseWizard then
            exit;
        if not (Rec."Component Supply Method" in ["Component Supply Method"::Empty, "Component Supply Method"::"Transfer to Vendor"]) then
            exit;

        // Temporary records skip UpdateBin when the location's SKU changes the flushing method.
        TempProdOrderComponent := Rec;
        TempProdOrderComponent.GetDefaultBin();
        Rec."Bin Code" := TempProdOrderComponent."Bin Code";
        Rec."Subc. Original Location Code" := Rec."Location Code";
        Rec."Subc. Orig. Bin Code" := Rec."Bin Code";
    end;

    local procedure GetManufacturingSetup()
    begin
        if not ManufacturingSetupRead then begin
            ManufacturingSetup.SetLoadFields("Subc. Rtng. Link Purch Prov");
            ManufacturingSetup.Get();
            ManufacturingSetupRead := true;
        end;
    end;

    [InternalEvent(false, false)]
    local procedure OnBeforeRestoreTransferLocation(var ProdOrderComponent: Record "Prod. Order Component")
    begin
    end;

    [IntegrationEvent(false, false)]
    internal procedure OnValidateOnAfterSubcontractingTypeChangedToNonTransfer(var ProdOrderComponent: Record "Prod. Order Component")
    begin
    end;
}