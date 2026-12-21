// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Calculation;

using Microsoft.Purchases.Document;

page 6201 "Non-Ded. VAT Statistics"
{
    Caption = 'Non-Deductible VAT Statistics';
    DeleteAllowed = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    PageType = List;
    SourceTable = "Non-Ded. VAT Group";
    SourceTableTemporary = true;

    layout
    {
        area(Content)
        {
            group(Scope)
            {
                Caption = 'Calculation Scope';
                field(DocumentNo; ScopeHeader."No.")
                {
                    ApplicationArea = VAT;
                    Caption = 'Document No.';
                    Editable = false;
                    ToolTip = 'Specifies the purchase document whose calculated VAT groups are shown.';
                }
                field(QuantityType; QtyType)
                {
                    ApplicationArea = VAT;
                    Caption = 'Quantity Type';
                    Editable = QuantityTypeEditable;
                    OptionCaption = 'General,Invoicing,Shipping';
                    ToolTip = 'Specifies the purchase quantity scope whose calculated VAT groups are shown.';

                    trigger OnValidate()
                    begin
                        LoadScope();
                        CurrPage.Update(false);
                    end;
                }
            }
            repeater(Groups)
            {
                Editable = false;
                field("VAT Identifier"; Rec."VAT Identifier")
                {
                    ApplicationArea = VAT;
                    ToolTip = 'Specifies the VAT identifier of the full-tax envelope.';
                }
                field("VAT %"; Rec."VAT %")
                {
                    ApplicationArea = VAT;
                    AutoFormatType = 0;
                    ToolTip = 'Specifies the full VAT percentage for the group.';
                }
                field("VAT Calculation Type"; Rec."VAT Calculation Type")
                {
                    ApplicationArea = VAT;
                    ToolTip = 'Specifies the VAT calculation type for the group.';
                }
                field("Tax Group Code"; Rec."Tax Group Code")
                {
                    ApplicationArea = VAT;
                    ToolTip = 'Specifies the tax group of the full-tax envelope.';
                }
                field("Use Tax"; Rec."Use Tax")
                {
                    ApplicationArea = VAT;
                    ToolTip = 'Specifies whether the full-tax envelope uses use tax.';
                }
                field(Positive; Rec.Positive)
                {
                    ApplicationArea = VAT;
                    ToolTip = 'Specifies whether the group contains positive amounts.';
                }
                field(Captured; Rec.Captured)
                {
                    ApplicationArea = VAT;
                    ToolTip = 'Specifies whether the source lines carry captured non-deductible VAT rates.';
                }
                field("Non-Deductible VAT %"; Rec."Non-Deductible VAT %")
                {
                    ApplicationArea = VAT;
                    AutoFormatType = 0;
                    ToolTip = 'Specifies the non-deductible VAT percentage for this group, not a document average.';
                }
                field("VAT Base"; Rec."VAT Base")
                {
                    ApplicationArea = VAT;
                    AutoFormatExpression = ScopeHeader."Currency Code";
                    AutoFormatType = 1;
                    ToolTip = 'Specifies the full VAT base allocated from the tax envelope.';
                }
                field("VAT Amount"; Rec."VAT Amount")
                {
                    ApplicationArea = VAT;
                    AutoFormatExpression = ScopeHeader."Currency Code";
                    AutoFormatType = 1;
                    ToolTip = 'Specifies the full VAT amount allocated from the tax envelope.';
                }
                field("Non-Deductible VAT Base"; Rec."Non-Deductible VAT Base")
                {
                    ApplicationArea = VAT;
                    AutoFormatExpression = ScopeHeader."Currency Code";
                    AutoFormatType = 1;
                    ToolTip = 'Specifies the non-deductible VAT base calculated for this rate group.';
                }
                field("Non-Deductible VAT Amount"; Rec."Non-Deductible VAT Amount")
                {
                    ApplicationArea = VAT;
                    AutoFormatExpression = ScopeHeader."Currency Code";
                    AutoFormatType = 1;
                    ToolTip = 'Specifies the non-deductible VAT amount calculated for this rate group.';
                }
                field("Deductible VAT Base"; Rec."Deductible VAT Base")
                {
                    ApplicationArea = VAT;
                    AutoFormatExpression = ScopeHeader."Currency Code";
                    AutoFormatType = 1;
                    ToolTip = 'Specifies the deductible VAT base after the VAT base discount.';
                }
                field("Deductible VAT Amount"; Rec."Deductible VAT Amount")
                {
                    ApplicationArea = VAT;
                    AutoFormatExpression = ScopeHeader."Currency Code";
                    AutoFormatType = 1;
                    ToolTip = 'Specifies the deductible VAT amount calculated for this rate group.';
                }
            }
        }
    }

    trigger OnOpenPage()
    begin
        LoadScope();
    end;

    var
        ScopeHeader: Record "Purchase Header";
        TempGeneralVATAmountLine: Record "VAT Amount Line";
        TempInvoicingVATAmountLine: Record "VAT Amount Line";
        TempShippingVATAmountLine: Record "VAT Amount Line";
        TempGeneralNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempInvoicingNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempShippingNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        ScopeCompany: Text;
        QtyType: Option General,Invoicing,Shipping;
        ScopeAvailable: array[3] of Boolean;
        ScopeInitialized: Boolean;
        QuantityTypeEditable: Boolean;
        StatisticsScopeErr: Label 'The non-deductible VAT statistics belong to a different purchase scope. Clear the statistics page and supply a new paired calculation.';
        MissingStatisticsScopeErr: Label 'Paired non-deductible VAT statistics have not been supplied for this quantity scope.';

    internal procedure SetBuffers(PurchaseHeader: Record "Purchase Header"; QuantityType: Option General,Invoicing,Shipping; TempVATAmountLine: Record "VAT Amount Line"; TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    begin
        if ScopeInitialized then
            CheckScope(PurchaseHeader);
        case QuantityType of
            QuantityType::General:
                NonDedVATGroupMgt.CopyStatistics(PurchaseHeader, QuantityType, TempVATAmountLine, TempNonDedVATGroup, TempGeneralVATAmountLine, TempGeneralNonDedVATGroup);
            QuantityType::Invoicing:
                NonDedVATGroupMgt.CopyStatistics(PurchaseHeader, QuantityType, TempVATAmountLine, TempNonDedVATGroup, TempInvoicingVATAmountLine, TempInvoicingNonDedVATGroup);
            QuantityType::Shipping:
                NonDedVATGroupMgt.CopyStatistics(PurchaseHeader, QuantityType, TempVATAmountLine, TempNonDedVATGroup, TempShippingVATAmountLine, TempShippingNonDedVATGroup);
            else
                Error(MissingStatisticsScopeErr);
        end;
        ScopeHeader := PurchaseHeader;
        ScopeCompany := CompanyName();
        ScopeInitialized := true;
        if not ScopeAvailable[1] and not ScopeAvailable[2] and not ScopeAvailable[3] then
            QtyType := QuantityType;
        ScopeAvailable[QuantityType + 1] := true;
        QuantityTypeEditable := ScopeAvailable[1] and ScopeAvailable[2] and ScopeAvailable[3];
    end;

    internal procedure GetBuffers(QuantityType: Option General,Invoicing,Shipping; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    begin
        CheckScope(ScopeHeader);
        if not (QuantityType in [QuantityType::General, QuantityType::Invoicing, QuantityType::Shipping]) then
            Error(MissingStatisticsScopeErr);
        if not ScopeAvailable[QuantityType + 1] then
            Error(MissingStatisticsScopeErr);
        case QuantityType of
            QuantityType::General:
                NonDedVATGroupMgt.CopyStatistics(ScopeHeader, QuantityType, TempGeneralVATAmountLine, TempGeneralNonDedVATGroup, TempVATAmountLine, TempNonDedVATGroup);
            QuantityType::Invoicing:
                NonDedVATGroupMgt.CopyStatistics(ScopeHeader, QuantityType, TempInvoicingVATAmountLine, TempInvoicingNonDedVATGroup, TempVATAmountLine, TempNonDedVATGroup);
            QuantityType::Shipping:
                NonDedVATGroupMgt.CopyStatistics(ScopeHeader, QuantityType, TempShippingVATAmountLine, TempShippingNonDedVATGroup, TempVATAmountLine, TempNonDedVATGroup);
        end;
    end;

    local procedure CheckScope(PurchaseHeader: Record "Purchase Header")
    begin
        if not ScopeInitialized then
            Error(MissingStatisticsScopeErr);
        if (ScopeCompany <> CompanyName()) or (PurchaseHeader.CurrentCompany() <> CompanyName()) or
           (ScopeHeader."Document Type" <> PurchaseHeader."Document Type") or
           (ScopeHeader."No." <> PurchaseHeader."No.") or
           (ScopeHeader."Currency Code" <> PurchaseHeader."Currency Code") or
           (ScopeHeader."Currency Factor" <> PurchaseHeader."Currency Factor") or
           (ScopeHeader."Posting Date" <> PurchaseHeader."Posting Date") or
           (ScopeHeader."Prices Including VAT" <> PurchaseHeader."Prices Including VAT") or
           (ScopeHeader."VAT Base Discount %" <> PurchaseHeader."VAT Base Discount %") or
           (ScopeHeader."Tax Area Code" <> PurchaseHeader."Tax Area Code") or
           (ScopeHeader."Tax Liable" <> PurchaseHeader."Tax Liable")
        then
            Error(StatisticsScopeErr);
    end;

    local procedure LoadScope()
    var
        TempVATAmountLine: Record "VAT Amount Line";
    begin
        GetBuffers(QtyType, TempVATAmountLine, Rec);
    end;
}
