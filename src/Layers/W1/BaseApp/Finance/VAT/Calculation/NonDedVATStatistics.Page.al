// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Calculation;

using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Setup;

page 6201 "Non-Ded. VAT Statistics"
{
    Caption = 'Non-Deductible VAT Statistics';
    DeleteAllowed = false;
    InsertAllowed = false;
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
                field("VAT Identifier"; Rec."VAT Identifier")
                {
                    ApplicationArea = VAT;
                    Editable = false;
                    ToolTip = 'Specifies the VAT identifier of the full-tax envelope.';
                }
                field("VAT %"; Rec."VAT %")
                {
                    ApplicationArea = VAT;
                    AutoFormatType = 0;
                    Editable = false;
                    ToolTip = 'Specifies the full VAT percentage for the group.';
                }
                field("VAT Calculation Type"; Rec."VAT Calculation Type")
                {
                    ApplicationArea = VAT;
                    Editable = false;
                    ToolTip = 'Specifies the VAT calculation type for the group.';
                }
                field("Tax Group Code"; Rec."Tax Group Code")
                {
                    ApplicationArea = VAT;
                    Editable = false;
                    ToolTip = 'Specifies the tax group of the full-tax envelope.';
                }
                field("Use Tax"; Rec."Use Tax")
                {
                    ApplicationArea = VAT;
                    Editable = false;
                    ToolTip = 'Specifies whether the full-tax envelope uses use tax.';
                }
                field(Positive; Rec.Positive)
                {
                    ApplicationArea = VAT;
                    Editable = false;
                    ToolTip = 'Specifies whether the group contains positive amounts.';
                }
                field(Captured; Rec.Captured)
                {
                    ApplicationArea = VAT;
                    Editable = false;
                    ToolTip = 'Specifies whether the source lines carry captured non-deductible VAT rates.';
                }
                field("Non-Deductible VAT %"; Rec."Non-Deductible VAT %")
                {
                    ApplicationArea = VAT;
                    AutoFormatType = 0;
                    Editable = false;
                    ToolTip = 'Specifies the non-deductible VAT percentage for this group, not a document average.';
                }
                field("Invoice Discount Amount"; Rec."Invoice Discount Amount")
                {
                    ApplicationArea = VAT;
                    AutoFormatExpression = ScopeHeader."Currency Code";
                    AutoFormatType = 1;
                    Editable = InvoiceDiscountEditable;
                    Visible = EditorEnabled;
                    ToolTip = 'Specifies the invoice discount allocated to this rate group. Editing it updates the document invoice discount total and recalculates the paired VAT groups.';

                    trigger OnValidate()
                    begin
                        ApplyGroupAmount(Rec.FieldNo("Invoice Discount Amount"), Rec."Invoice Discount Amount");
                    end;
                }
                field("VAT Base"; Rec."VAT Base")
                {
                    ApplicationArea = VAT;
                    AutoFormatExpression = ScopeHeader."Currency Code";
                    AutoFormatType = 1;
                    Editable = false;
                    ToolTip = 'Specifies the full VAT base allocated from the tax envelope.';
                }
                field("VAT Amount"; Rec."VAT Amount")
                {
                    ApplicationArea = VAT;
                    AutoFormatExpression = ScopeHeader."Currency Code";
                    AutoFormatType = 1;
                    Editable = VATAmountEditable;
                    ToolTip = 'Specifies the full VAT amount allocated from the tax envelope.';

                    trigger OnValidate()
                    begin
                        ApplyGroupAmount(Rec.FieldNo("VAT Amount"), Rec."VAT Amount");
                    end;
                }
                field("Non-Deductible VAT Base"; Rec."Non-Deductible VAT Base")
                {
                    ApplicationArea = VAT;
                    AutoFormatExpression = ScopeHeader."Currency Code";
                    AutoFormatType = 1;
                    Editable = false;
                    ToolTip = 'Specifies the non-deductible VAT base calculated for this rate group.';
                }
                field("Non-Deductible VAT Amount"; Rec."Non-Deductible VAT Amount")
                {
                    ApplicationArea = VAT;
                    AutoFormatExpression = ScopeHeader."Currency Code";
                    AutoFormatType = 1;
                    Editable = NonDeductibleVATAmountEditable;
                    ToolTip = 'Specifies the non-deductible VAT amount calculated for this rate group.';

                    trigger OnValidate()
                    begin
                        ApplyGroupAmount(Rec.FieldNo("Non-Deductible VAT Amount"), Rec."Non-Deductible VAT Amount");
                    end;
                }
                field("Deductible VAT Base"; Rec."Deductible VAT Base")
                {
                    ApplicationArea = VAT;
                    AutoFormatExpression = ScopeHeader."Currency Code";
                    AutoFormatType = 1;
                    Editable = false;
                    ToolTip = 'Specifies the deductible VAT base after the VAT base discount.';
                }
                field("Deductible VAT Amount"; Rec."Deductible VAT Amount")
                {
                    ApplicationArea = VAT;
                    AutoFormatExpression = ScopeHeader."Currency Code";
                    AutoFormatType = 1;
                    Editable = false;
                    ToolTip = 'Specifies the deductible VAT amount calculated for this rate group.';
                }
            }
        }
    }

    trigger OnOpenPage()
    begin
        LoadScope();
    end;

    trigger OnAfterGetRecord()
    begin
        SetEditability();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        SetEditability();
    end;

    trigger OnModifyRecord(): Boolean
    begin
        if not EditorEnabled then
            Error(StatisticsReadOnlyErr);
        exit(false);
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
        EditorEnabled: Boolean;
        EditorIncludesQuantityScopes: Boolean;
        VATAmountEditable: Boolean;
        NonDeductibleVATAmountEditable: Boolean;
        InvoiceDiscountEditable: Boolean;
        SourceTableID: Integer;
        StatisticsScopeErr: Label 'The non-deductible VAT statistics belong to a different purchase scope. Clear the statistics page and supply a new paired calculation.';
        MissingStatisticsScopeErr: Label 'Paired non-deductible VAT statistics have not been supplied for this quantity scope.';
        StatisticsReadOnlyErr: Label 'This non-deductible VAT statistics view is read-only. Edits require the explicit General or Invoicing scope editor.';
        StatisticsStoredDocumentErr: Label 'The non-deductible VAT statistics editor requires a stored purchase document in the current company.';

    internal procedure SetEditableDocument(PurchaseHeader: Record "Purchase Header"; IncludeQuantityScopes: Boolean)
    begin
        if SourceTableID <> 0 then
            Error(StatisticsReadOnlyErr);
        if PurchaseHeader.IsTemporary() or (PurchaseHeader.CurrentCompany() <> CompanyName()) then
            Error(StatisticsStoredDocumentErr);
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseHeader.TestStatusOpen();
        if ScopeInitialized then
            CheckScope(PurchaseHeader);
        RefreshEditorScopes(PurchaseHeader, IncludeQuantityScopes);
        EditorIncludesQuantityScopes := IncludeQuantityScopes;
        EditorEnabled := true;
        QtyType := QtyType::General;
    end;

    internal procedure SetBuffers(PurchaseHeader: Record "Purchase Header"; RequestedQtyType: Option General,Invoicing,Shipping; TempVATAmountLine: Record "VAT Amount Line"; TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    begin
        SetBuffers(PurchaseHeader, RequestedQtyType, TempVATAmountLine, TempNonDedVATGroup, 0);
    end;

    internal procedure SetPostedDocument(PurchInvHeader: Record "Purch. Inv. Header")
    var
        PurchInvLine: Record "Purch. Inv. Line";
    begin
        SetPostedDocument(PurchInvHeader, PurchInvLine);
    end;

    internal procedure SetPostedDocument(PurchInvHeader: Record "Purch. Inv. Header"; PurchInvLine: Record "Purch. Inv. Line")
    var
        PurchaseHeader: Record "Purchase Header";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
    begin
        NonDedVATGroupMgt.CalculatePostedStatistics(PurchInvHeader, PurchInvLine, PurchaseHeader, TempVATAmountLine, TempNonDedVATGroup);
        SetBuffers(PurchaseHeader, 0, TempVATAmountLine, TempNonDedVATGroup, Database::"Purch. Inv. Line");
    end;

    internal procedure SetPostedDocument(PurchCrMemoHeader: Record "Purch. Cr. Memo Hdr.")
    var
        PurchCrMemoLine: Record "Purch. Cr. Memo Line";
    begin
        SetPostedDocument(PurchCrMemoHeader, PurchCrMemoLine);
    end;

    internal procedure SetPostedDocument(PurchCrMemoHeader: Record "Purch. Cr. Memo Hdr."; PurchCrMemoLine: Record "Purch. Cr. Memo Line")
    var
        PurchaseHeader: Record "Purchase Header";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
    begin
        NonDedVATGroupMgt.CalculatePostedStatistics(PurchCrMemoHeader, PurchCrMemoLine, PurchaseHeader, TempVATAmountLine, TempNonDedVATGroup);
        SetBuffers(PurchaseHeader, 0, TempVATAmountLine, TempNonDedVATGroup, Database::"Purch. Cr. Memo Line");
    end;

    local procedure SetBuffers(PurchaseHeader: Record "Purchase Header"; RequestedQtyType: Option General,Invoicing,Shipping; TempVATAmountLine: Record "VAT Amount Line"; TempNonDedVATGroup: Record "Non-Ded. VAT Group"; NewSourceTableID: Integer)
    begin
        if ScopeInitialized then begin
            if SourceTableID <> NewSourceTableID then
                Error(StatisticsScopeErr);
            CheckScope(PurchaseHeader);
        end;
        case RequestedQtyType of
            RequestedQtyType::General:
                NonDedVATGroupMgt.CopyStatistics(PurchaseHeader, RequestedQtyType, TempVATAmountLine, TempNonDedVATGroup, TempGeneralVATAmountLine, TempGeneralNonDedVATGroup, NewSourceTableID);
            RequestedQtyType::Invoicing:
                NonDedVATGroupMgt.CopyStatistics(PurchaseHeader, RequestedQtyType, TempVATAmountLine, TempNonDedVATGroup, TempInvoicingVATAmountLine, TempInvoicingNonDedVATGroup, NewSourceTableID);
            RequestedQtyType::Shipping:
                NonDedVATGroupMgt.CopyStatistics(PurchaseHeader, RequestedQtyType, TempVATAmountLine, TempNonDedVATGroup, TempShippingVATAmountLine, TempShippingNonDedVATGroup, NewSourceTableID);
            else
                Error(MissingStatisticsScopeErr);
        end;
        ScopeHeader := PurchaseHeader;
        SourceTableID := NewSourceTableID;
        ScopeCompany := CompanyName();
        ScopeInitialized := true;
        if not ScopeAvailable[1] and not ScopeAvailable[2] and not ScopeAvailable[3] then
            QtyType := RequestedQtyType;
        ScopeAvailable[RequestedQtyType + 1] := true;
        QuantityTypeEditable := ScopeAvailable[1] and ScopeAvailable[2] and ScopeAvailable[3];
    end;

    internal procedure GetBuffers(RequestedQtyType: Option General,Invoicing,Shipping; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    begin
        CheckScope(ScopeHeader);
        if not (RequestedQtyType in [RequestedQtyType::General, RequestedQtyType::Invoicing, RequestedQtyType::Shipping]) then
            Error(MissingStatisticsScopeErr);
        if not ScopeAvailable[RequestedQtyType + 1] then
            Error(MissingStatisticsScopeErr);
        case RequestedQtyType of
            RequestedQtyType::General:
                NonDedVATGroupMgt.CopyStatistics(ScopeHeader, RequestedQtyType, TempGeneralVATAmountLine, TempGeneralNonDedVATGroup, TempVATAmountLine, TempNonDedVATGroup, SourceTableID);
            RequestedQtyType::Invoicing:
                NonDedVATGroupMgt.CopyStatistics(ScopeHeader, RequestedQtyType, TempInvoicingVATAmountLine, TempInvoicingNonDedVATGroup, TempVATAmountLine, TempNonDedVATGroup, SourceTableID);
            RequestedQtyType::Shipping:
                NonDedVATGroupMgt.CopyStatistics(ScopeHeader, RequestedQtyType, TempShippingVATAmountLine, TempShippingNonDedVATGroup, TempVATAmountLine, TempNonDedVATGroup, SourceTableID);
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
        SetEditability();
    end;

    local procedure SetEditability()
    var
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        PurchCalcDiscByType: Codeunit "Purch - Calc Disc. By Type";
        AmountScopeEditable: Boolean;
        AllowVATDifference: Boolean;
    begin
        VATAmountEditable := false;
        NonDeductibleVATAmountEditable := false;
        InvoiceDiscountEditable := false;
        AmountScopeEditable := EditorEnabled and (QtyType in [QtyType::General, QtyType::Invoicing]) and not Rec."Includes Prepayment";
        if not AmountScopeEditable then
            exit;
        PurchasesPayablesSetup.Get();
        AllowVATDifference := PurchasesPayablesSetup."Allow VAT Difference" and
            not (ScopeHeader."Document Type" in [ScopeHeader."Document Type"::Quote, ScopeHeader."Document Type"::"Blanket Order"]);
        VATAmountEditable := AllowVATDifference and (Rec."VAT %" <> 0) and (Rec."VAT Base" <> 0);
        NonDeductibleVATAmountEditable := AllowVATDifference and (Rec."Non-Deductible VAT %" <> 0);
        InvoiceDiscountEditable := (Rec."Inv. Disc. Base Amount" <> 0) and PurchCalcDiscByType.InvoiceDiscIsAllowed(ScopeHeader."Invoice Disc. Code");
    end;

    local procedure ApplyGroupAmount(AmountFieldNo: Integer; NewAmount: Decimal)
    var
        CurrentPurchaseHeader: Record "Purchase Header";
        TempEditedVATAmountLine: Record "VAT Amount Line";
        TempEditedNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempSelectedGroup: Record "Non-Ded. VAT Group";
    begin
        if not EditorEnabled or not (QtyType in [QtyType::General, QtyType::Invoicing]) then
            Error(StatisticsReadOnlyErr);
        CheckScope(ScopeHeader);
        TempSelectedGroup := Rec;
        GetBuffers(QtyType, TempEditedVATAmountLine, TempEditedNonDedVATGroup);
        SelectGroup(TempEditedNonDedVATGroup, TempSelectedGroup);
        CurrentPurchaseHeader := ScopeHeader;
        if NonDedVATGroupMgt.UpdateStatisticsAmount(CurrentPurchaseHeader, QtyType, TempEditedVATAmountLine, TempEditedNonDedVATGroup, AmountFieldNo, NewAmount) then
            RefreshEditorScopes(CurrentPurchaseHeader, EditorIncludesQuantityScopes);
        LoadScope();
        SelectGroup(Rec, TempSelectedGroup);
        SetEditability();
        CurrPage.Update(false);
    end;

    local procedure SelectGroup(var TempNonDedVATGroup: Record "Non-Ded. VAT Group"; TempSelectedGroup: Record "Non-Ded. VAT Group")
    begin
        TempNonDedVATGroup.Reset();
        if not TempNonDedVATGroup.Get(
             TempSelectedGroup."VAT Identifier", TempSelectedGroup."VAT Calculation Type", TempSelectedGroup."Tax Group Code",
             TempSelectedGroup."Use Tax", TempSelectedGroup.Positive, TempSelectedGroup.Captured, TempSelectedGroup."Captured Rate")
        then
            Error(MissingStatisticsScopeErr);
    end;

    local procedure RefreshEditorScopes(PurchaseHeader: Record "Purchase Header"; IncludeQuantityScopes: Boolean)
    var
        PurchaseLine: Record "Purchase Line";
        TempVATAmountLine: array[3] of Record "VAT Amount Line";
        TempNonDedVATGroup: array[3] of Record "Non-Ded. VAT Group";
        QtyTypeIndex: Integer;
        LastQtyTypeIndex: Integer;
    begin
        if IncludeQuantityScopes then
            LastQtyTypeIndex := 2;
        for QtyTypeIndex := 0 to LastQtyTypeIndex do
            NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, PurchaseLine, QtyTypeIndex, TempVATAmountLine[QtyTypeIndex + 1], TempNonDedVATGroup[QtyTypeIndex + 1]);
        Clear(ScopeAvailable);
        for QtyTypeIndex := 0 to LastQtyTypeIndex do
            SetBuffers(PurchaseHeader, QtyTypeIndex, TempVATAmountLine[QtyTypeIndex + 1], TempNonDedVATGroup[QtyTypeIndex + 1]);
    end;
}
