// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Setup;

using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.VAT.Calculation;
using Microsoft.Purchases.Archive;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Posting;
using Microsoft.Sales.Archive;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Sales.Posting;
using Microsoft.Service.Archive;
using Microsoft.Service.Document;
using Microsoft.Service.History;

codeunit 354 "Payment Discount Context Mgt."
{
    Access = Internal;
    Permissions = tabledata "Payment Discount Context" = ri;

    var
        ContextLockedErr: Label 'A captured payment discount context cannot be changed.';
        MissingContextErr: Label 'Payment discount context %1 does not exist. Complete the document context initialization or migration before processing the document.', Comment = '%1 = Payment discount context ID';
        CopyContextMismatchErr: Label 'The source and target documents have incompatible payment discount contexts. Select Recalculate Lines to copy using the target document''s locked context.';
        RestoreContextMismatchErr: Label 'The archived and current documents have incompatible payment discount contexts. Restore cannot replace the current document''s locked context.';
        LegacyHistoryContinuationErr: Label 'The historical document has no captured payment discount context. Automatic correction or cancellation is not supported while global payment discount is enabled. Use an initialized target and explicit Recalculate Lines in Copy Document instead.';
        MixedVATContextsErr: Label 'The VAT amount lines have incompatible payment discount contexts. Calculate VAT amount lines for one document at a time.';

    procedure CreateContext(GLSetup: Record "General Ledger Setup"; Method: Enum "Payment Discount Method"; Combination: Enum "Discount Combination"): Guid
    begin
        exit(CreateContext(GLSetup, Method, Combination, false));
    end;

    local procedure CreateContext(GLSetup: Record "General Ledger Setup"; Method: Enum "Payment Discount Method"; Combination: Enum "Discount Combination"; GlobalCalculationSelected: Boolean): Guid
    var
        PaymentDiscountContext: Record "Payment Discount Context";
    begin
        CheckContextConfiguration(Method, Combination);
        if GlobalCalculationSelected then
            GLSetup.CheckGlobalPaymentDiscountConfiguration();

        PaymentDiscountContext.ID := CreateGuid();
        PaymentDiscountContext.Method := Method;
        PaymentDiscountContext.Combination := Combination;
        PaymentDiscountContext."Global Calculation Selected" := GlobalCalculationSelected;
        PaymentDiscountContext."Pmt. Disc. Excl. VAT" := GLSetup."Pmt. Disc. Excl. VAT";
        PaymentDiscountContext."Adjust for Payment Disc." := GLSetup."Adjust for Payment Disc.";
        PaymentDiscountContext."VAT Tolerance %" := GLSetup."VAT Tolerance %";
        OnBeforeInsertContext(PaymentDiscountContext, GLSetup);
        PaymentDiscountContext.Insert(true);
        exit(PaymentDiscountContext.ID);
    end;

    procedure CreateLegacyContext(GLSetup: Record "General Ledger Setup"): Guid
    var
        Method: Enum "Payment Discount Method";
        Combination: Enum "Discount Combination";
    begin
        ResolveLegacySetup(GLSetup, Method, Combination);
        exit(CreateContext(GLSetup, Method, Combination));
    end;

    procedure InitializeGlobalSetup(var GLSetup: Record "General Ledger Setup")
    var
        Method: Enum "Payment Discount Method";
        Combination: Enum "Discount Combination";
    begin
        if GLSetup."Global Discount Initialized" then
            exit;
        ResolveLegacySetup(GLSetup, Method, Combination);
        CheckContextConfiguration(Method, Combination);
        GLSetup."Payment Discount Method" := Method;
        GLSetup."Discount Combination" := Combination;
        GLSetup."Global Discount Initialized" := true;
        GLSetup."Global Discount Configured" := false;
    end;

    procedure IsGlobalCalculation(ContextID: Guid): Boolean
    var
        PaymentDiscountContext: Record "Payment Discount Context";
    begin
        if IsNullGuid(ContextID) then
            exit(false);
        CheckContextChange(ContextID, ContextID);
        PaymentDiscountContext.Get(ContextID);
        exit(PaymentDiscountContext."Global Calculation Selected");
    end;

    procedure CheckCopyContext(FromContextID: Guid; ToContextID: Guid; RecalculateLines: Boolean) RecalculationRequired: Boolean
    begin
        if IsNullGuid(FromContextID) and IsNullGuid(ToContextID) then
            exit;

        CheckContextPair(FromContextID, ToContextID);

        RecalculationRequired := not ContextsAreCompatible(FromContextID, ToContextID);
        if RecalculationRequired and not RecalculateLines then
            Error(CopyContextMismatchErr);

    end;

    procedure CheckLegacySetup(GLSetup: Record "General Ledger Setup")
    var
        Method: Enum "Payment Discount Method";
        Combination: Enum "Discount Combination";
    begin
        ResolveLegacySetup(GLSetup, Method, Combination);
        CheckContextConfiguration(Method, Combination);
    end;

    local procedure CheckContextConfiguration(Method: Enum "Payment Discount Method"; Combination: Enum "Discount Combination")
    var
        PaymentDiscountPolicy: Codeunit "Payment Discount Policy";
    begin
        PaymentDiscountPolicy.CheckCombination(Method, Combination);
    end;

    procedure CheckPostedCopyContext(FromContextID: Guid; ToContextID: Guid; RecalculateLines: Boolean): Boolean
    begin
        if not IsNullGuid(FromContextID) or IsNullGuid(ToContextID) then
            exit(CheckCopyContext(FromContextID, ToContextID, RecalculateLines));

        CheckContextChange(ToContextID, ToContextID);
        if not RecalculateLines then
            Error(CopyContextMismatchErr);
        exit(true);
    end;

    procedure CheckRestoreContext(ArchivedContextID: Guid; CurrentContextID: Guid)
    begin
        if IsNullGuid(ArchivedContextID) and IsNullGuid(CurrentContextID) then
            exit;

        CheckContextPair(ArchivedContextID, CurrentContextID);
        if not ContextsAreCompatible(ArchivedContextID, CurrentContextID) then
            Error(RestoreContextMismatchErr);

    end;

    procedure CheckArchivedContextChange(ContextID: Guid; PreviousContextID: Guid)
    begin
        CheckHistoricalContextChange(ContextID, PreviousContextID);
    end;

    procedure CheckHistoricalContextChange(ContextID: Guid; PreviousContextID: Guid)
    begin
        if ContextID <> PreviousContextID then
            Error(ContextLockedErr);
        CheckContextChange(ContextID, ContextID);
    end;

    procedure CheckSalesPostingContext(SalesHeader: Record "Sales Header")
    begin
        CheckSalesHeader(SalesHeader);
    end;

    procedure CheckSalesPostingContext(SalesHeader: Record "Sales Header"; PostedContextID: Guid)
    begin
        CheckSalesPostingContext(SalesHeader);
        CheckHistoricalContextChange(PostedContextID, SalesHeader."Payment Discount Context ID");
    end;

    procedure CheckSalesArchiveContext(SalesHeader: Record "Sales Header"; SalesHeaderArchive: Record "Sales Header Archive")
    begin
        CheckSalesHeader(SalesHeader);
        CheckArchivedContextChange(SalesHeaderArchive."Payment Discount Context ID", SalesHeader."Payment Discount Context ID");
    end;

    procedure CheckPurchasePostingContext(PurchaseHeader: Record "Purchase Header")
    begin
        CheckPurchaseHeader(PurchaseHeader);
    end;

    procedure CheckPurchasePostingContext(PurchaseHeader: Record "Purchase Header"; PostedContextID: Guid)
    begin
        CheckPurchasePostingContext(PurchaseHeader);
        CheckHistoricalContextChange(PostedContextID, PurchaseHeader."Payment Discount Context ID");
    end;

    procedure CheckPurchaseArchiveContext(PurchaseHeader: Record "Purchase Header"; PurchaseHeaderArchive: Record "Purchase Header Archive")
    begin
        CheckPurchaseHeader(PurchaseHeader);
        CheckArchivedContextChange(PurchaseHeaderArchive."Payment Discount Context ID", PurchaseHeader."Payment Discount Context ID");
    end;

    procedure CheckServicePostingContext(ServiceHeader: Record "Service Header")
    var
        PostingServiceHeader: Record "Service Header";
    begin
        // Service posting uses temporary source buffers; still check the persisted reference.
        PostingServiceHeader := ServiceHeader;
        CheckServiceHeader(PostingServiceHeader);
    end;

    procedure CheckServicePostingContext(ServiceHeader: Record "Service Header"; PostedContextID: Guid)
    begin
        CheckServicePostingContext(ServiceHeader);
        CheckHistoricalContextChange(PostedContextID, ServiceHeader."Payment Discount Context ID");
    end;

    procedure CheckServiceArchiveContext(ServiceHeader: Record "Service Header"; ServiceHeaderArchive: Record "Service Header Archive")
    begin
        CheckServiceHeader(ServiceHeader);
        CheckArchivedContextChange(ServiceHeaderArchive."Payment Discount Context ID", ServiceHeader."Payment Discount Context ID");
    end;

    procedure ApplyToSetup(ContextID: Guid; var GLSetup: Record "General Ledger Setup")
    var
        PaymentDiscountContext: Record "Payment Discount Context";
    begin
        if IsNullGuid(ContextID) then
            Error(MissingContextErr, ContextID);
        if not PaymentDiscountContext.Get(ContextID) then
            Error(MissingContextErr, ContextID);

        GLSetup."Pmt. Disc. Excl. VAT" := PaymentDiscountContext."Pmt. Disc. Excl. VAT";
        GLSetup."Adjust for Payment Disc." := PaymentDiscountContext."Adjust for Payment Disc.";
        GLSetup."VAT Tolerance %" := PaymentDiscountContext."VAT Tolerance %";
        GLSetup."Payment Discount Method" := PaymentDiscountContext.Method;
        GLSetup."Discount Combination" := PaymentDiscountContext.Combination;
        GLSetup."Global Discount Configured" := PaymentDiscountContext."Global Calculation Selected";
        OnAfterApplyToSetup(PaymentDiscountContext, GLSetup);
    end;

    // Callers supply setup before calculation and persist the header themselves.
    // Repeated InitRecord calls must not refresh an existing snapshot.
    procedure InitializeSalesHeader(var SalesHeader: Record "Sales Header"; GLSetup: Record "General Ledger Setup")
    begin
        CheckSalesHeader(SalesHeader);
        InitializeCurrentContext(SalesHeader."Payment Discount Context ID", GLSetup);
    end;

    procedure InitializeSalesHeader(var SalesHeader: Record "Sales Header"; GLSetup: Record "General Ledger Setup"; Method: Enum "Payment Discount Method"; Combination: Enum "Discount Combination")
    begin
        CheckSalesHeader(SalesHeader);
        InitializeContext(SalesHeader."Payment Discount Context ID", GLSetup, Method, Combination);
    end;

    procedure InitializePurchaseHeader(var PurchaseHeader: Record "Purchase Header"; GLSetup: Record "General Ledger Setup")
    begin
        CheckPurchaseHeader(PurchaseHeader);
        InitializeCurrentContext(PurchaseHeader."Payment Discount Context ID", GLSetup);
    end;

    procedure InitializePurchaseHeader(var PurchaseHeader: Record "Purchase Header"; GLSetup: Record "General Ledger Setup"; Method: Enum "Payment Discount Method"; Combination: Enum "Discount Combination")
    begin
        CheckPurchaseHeader(PurchaseHeader);
        InitializeContext(PurchaseHeader."Payment Discount Context ID", GLSetup, Method, Combination);
    end;

    procedure InitializeServiceHeader(var ServiceHeader: Record "Service Header"; GLSetup: Record "General Ledger Setup")
    begin
        CheckServiceHeader(ServiceHeader);
        InitializeCurrentContext(ServiceHeader."Payment Discount Context ID", GLSetup);
    end;

    procedure InitializeServiceHeader(var ServiceHeader: Record "Service Header"; GLSetup: Record "General Ledger Setup"; Method: Enum "Payment Discount Method"; Combination: Enum "Discount Combination")
    begin
        CheckServiceHeader(ServiceHeader);
        InitializeContext(ServiceHeader."Payment Discount Context ID", GLSetup, Method, Combination);
    end;

    procedure ApplySalesHeaderToSetup(SalesHeader: Record "Sales Header"; var GLSetup: Record "General Ledger Setup")
    begin
        CheckSalesHeader(SalesHeader);
        ApplyToSetup(SalesHeader."Payment Discount Context ID", GLSetup);
    end;

    procedure ApplyPurchaseHeaderToSetup(PurchaseHeader: Record "Purchase Header"; var GLSetup: Record "General Ledger Setup")
    begin
        CheckPurchaseHeader(PurchaseHeader);
        ApplyToSetup(PurchaseHeader."Payment Discount Context ID", GLSetup);
    end;

    procedure ApplyServiceHeaderToSetup(ServiceHeader: Record "Service Header"; var GLSetup: Record "General Ledger Setup")
    begin
        CheckServiceHeader(ServiceHeader);
        ApplyToSetup(ServiceHeader."Payment Discount Context ID", GLSetup);
    end;

    procedure GetSalesDiscountSetup(SalesHeader: Record "Sales Header") GLSetup: Record "General Ledger Setup"
    begin
        GLSetup.Get();
        CheckSalesHeader(SalesHeader);
        if not IsNullGuid(SalesHeader."Payment Discount Context ID") then
            ApplyToSetup(SalesHeader."Payment Discount Context ID", GLSetup);
    end;

    procedure GetPurchaseDiscountSetup(PurchaseHeader: Record "Purchase Header") GLSetup: Record "General Ledger Setup"
    begin
        GLSetup.Get();
        CheckPurchaseHeader(PurchaseHeader);
        if not IsNullGuid(PurchaseHeader."Payment Discount Context ID") then
            ApplyToSetup(PurchaseHeader."Payment Discount Context ID", GLSetup);
    end;

    procedure GetServiceDiscountSetup(ServiceHeader: Record "Service Header") GLSetup: Record "General Ledger Setup"
    begin
        GLSetup.Get();
        CheckServiceHeader(ServiceHeader);
        if not IsNullGuid(ServiceHeader."Payment Discount Context ID") then
            ApplyToSetup(ServiceHeader."Payment Discount Context ID", GLSetup);
    end;

    procedure CheckVATAmountLineContexts(VATAmountLine: Record "VAT Amount Line")
    var
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        ContextID: Guid;
    begin
        TempVATAmountLine.Copy(VATAmountLine, true);
        if not TempVATAmountLine.FindSet() then
            exit;
        ContextID := TempVATAmountLine."Payment Discount Context ID";
        CheckContextChange(ContextID, ContextID);
        repeat
            if TempVATAmountLine."Payment Discount Context ID" <> ContextID then begin
                if IsNullGuid(ContextID) or IsNullGuid(TempVATAmountLine."Payment Discount Context ID") then
                    Error(MixedVATContextsErr);
                CheckContextPair(ContextID, TempVATAmountLine."Payment Discount Context ID");
                if not ContextsAreCompatible(ContextID, TempVATAmountLine."Payment Discount Context ID") then
                    Error(MixedVATContextsErr);
            end;
        until TempVATAmountLine.Next() = 0;
    end;

    procedure CheckContextChange(ContextID: Guid; PreviousContextID: Guid)
    var
        PaymentDiscountContext: Record "Payment Discount Context";
    begin
        if not IsNullGuid(PreviousContextID) and (ContextID <> PreviousContextID) then
            Error(ContextLockedErr);

        if not IsNullGuid(ContextID) then
            if not PaymentDiscountContext.Get(ContextID) then
                Error(MissingContextErr, ContextID);
    end;

    local procedure CheckContextPair(FromContextID: Guid; ToContextID: Guid)
    begin
        CheckContextChange(FromContextID, FromContextID);
        CheckContextChange(ToContextID, ToContextID);
        if IsNullGuid(FromContextID) then
            Error(MissingContextErr, FromContextID);
        if IsNullGuid(ToContextID) then
            Error(MissingContextErr, ToContextID);
    end;

    local procedure ContextsAreCompatible(FromContextID: Guid; ToContextID: Guid): Boolean
    var
        FromContext: Record "Payment Discount Context";
        ToContext: Record "Payment Discount Context";
        FromGLSetup: Record "General Ledger Setup";
        ToGLSetup: Record "General Ledger Setup";
    begin
        FromContext.Get(FromContextID);
        ToContext.Get(ToContextID);
        ApplyToSetup(FromContextID, FromGLSetup);
        ApplyToSetup(ToContextID, ToGLSetup);
        if (FromContext.Method <> ToContext.Method) or (FromContext.Combination <> ToContext.Combination) or
           (FromContext."Global Calculation Selected" <> ToContext."Global Calculation Selected")
        then
            exit(false);

        exit(DiscountSetupsAreCompatible(FromGLSetup, ToGLSetup));
    end;

    local procedure DiscountSetupsAreCompatible(FirstGLSetup: Record "General Ledger Setup"; SecondGLSetup: Record "General Ledger Setup") Compatible: Boolean
    begin
        if (FirstGLSetup."Pmt. Disc. Excl. VAT" <> SecondGLSetup."Pmt. Disc. Excl. VAT") or
           (FirstGLSetup."Adjust for Payment Disc." <> SecondGLSetup."Adjust for Payment Disc.") or
           (FirstGLSetup."VAT Tolerance %" <> SecondGLSetup."VAT Tolerance %")
        then
            exit(false);

        Compatible := true;
        OnAfterCompareDiscountSetup(FirstGLSetup, SecondGLSetup, Compatible);
    end;

    local procedure ResolveLegacySetup(GLSetup: Record "General Ledger Setup"; var Method: Enum "Payment Discount Method"; var Combination: Enum "Discount Combination")
    begin
        Method := Method::"Conditional Ledger";
        Combination := Combination::" ";
        OnAfterResolveLegacySetup(GLSetup, Method, Combination);
    end;

    local procedure InitializeCurrentContext(var ContextID: Guid; GLSetup: Record "General Ledger Setup")
    begin
        if not IsNullGuid(ContextID) then begin
            CheckContextChange(ContextID, ContextID);
            exit;
        end;

        if GLSetup.UseGlobalPaymentDiscountSetup() then
            ContextID := CreateContext(GLSetup, GLSetup."Payment Discount Method", GLSetup."Discount Combination", true)
        else
            ContextID := CreateLegacyContext(GLSetup);
    end;

    local procedure InitializeContext(var ContextID: Guid; GLSetup: Record "General Ledger Setup"; Method: Enum "Payment Discount Method"; Combination: Enum "Discount Combination")
    begin
        if not IsNullGuid(ContextID) then begin
            CheckContextChange(ContextID, ContextID);
            exit;
        end;

        ContextID := CreateContext(GLSetup, Method, Combination);
    end;

    local procedure CheckSalesHeader(SalesHeader: Record "Sales Header")
    var
        StoredSalesHeader: Record "Sales Header";
        FeaturePaymentDiscount: Codeunit "Feature - Payment Discount";
    begin
        if not SalesHeader.IsTemporary() then
            if StoredSalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.") then begin
                CheckContextChange(SalesHeader."Payment Discount Context ID", StoredSalesHeader."Payment Discount Context ID");
                if IsNullGuid(SalesHeader."Payment Discount Context ID") and FeaturePaymentDiscount.IsEnabled() then
                    Error(MissingContextErr, SalesHeader."Payment Discount Context ID");
            end;
        CheckContextChange(SalesHeader."Payment Discount Context ID", SalesHeader."Payment Discount Context ID");
    end;

    local procedure CheckPurchaseHeader(PurchaseHeader: Record "Purchase Header")
    var
        StoredPurchaseHeader: Record "Purchase Header";
        FeaturePaymentDiscount: Codeunit "Feature - Payment Discount";
    begin
        if not PurchaseHeader.IsTemporary() then
            if StoredPurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.") then begin
                CheckContextChange(PurchaseHeader."Payment Discount Context ID", StoredPurchaseHeader."Payment Discount Context ID");
                if IsNullGuid(PurchaseHeader."Payment Discount Context ID") and FeaturePaymentDiscount.IsEnabled() then
                    Error(MissingContextErr, PurchaseHeader."Payment Discount Context ID");
            end;
        CheckContextChange(PurchaseHeader."Payment Discount Context ID", PurchaseHeader."Payment Discount Context ID");
    end;

    local procedure CheckServiceHeader(ServiceHeader: Record "Service Header")
    var
        StoredServiceHeader: Record "Service Header";
        FeaturePaymentDiscount: Codeunit "Feature - Payment Discount";
    begin
        if not ServiceHeader.IsTemporary() then
            if StoredServiceHeader.Get(ServiceHeader."Document Type", ServiceHeader."No.") then begin
                CheckContextChange(ServiceHeader."Payment Discount Context ID", StoredServiceHeader."Payment Discount Context ID");
                if IsNullGuid(ServiceHeader."Payment Discount Context ID") and FeaturePaymentDiscount.IsEnabled() then
                    Error(MissingContextErr, ServiceHeader."Payment Discount Context ID");
            end;
        CheckContextChange(ServiceHeader."Payment Discount Context ID", ServiceHeader."Payment Discount Context ID");
    end;

    local procedure CheckSalesInvoiceHeader(SalesInvoiceHeader: Record "Sales Invoice Header")
    var
        StoredSalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        if not SalesInvoiceHeader.IsTemporary() then
            if StoredSalesInvoiceHeader.Get(SalesInvoiceHeader."No.") then
                CheckHistoricalContextChange(SalesInvoiceHeader."Payment Discount Context ID", StoredSalesInvoiceHeader."Payment Discount Context ID");
        CheckContextChange(SalesInvoiceHeader."Payment Discount Context ID", SalesInvoiceHeader."Payment Discount Context ID");
    end;

    local procedure CheckSalesShipmentHeader(SalesShipmentHeader: Record "Sales Shipment Header")
    var
        StoredSalesShipmentHeader: Record "Sales Shipment Header";
    begin
        if not SalesShipmentHeader.IsTemporary() then
            if StoredSalesShipmentHeader.Get(SalesShipmentHeader."No.") then
                CheckHistoricalContextChange(SalesShipmentHeader."Payment Discount Context ID", StoredSalesShipmentHeader."Payment Discount Context ID");
        CheckContextChange(SalesShipmentHeader."Payment Discount Context ID", SalesShipmentHeader."Payment Discount Context ID");
    end;

    local procedure CheckSalesCrMemoHeader(SalesCrMemoHeader: Record "Sales Cr.Memo Header")
    var
        StoredSalesCrMemoHeader: Record "Sales Cr.Memo Header";
    begin
        if not SalesCrMemoHeader.IsTemporary() then
            if StoredSalesCrMemoHeader.Get(SalesCrMemoHeader."No.") then
                CheckHistoricalContextChange(SalesCrMemoHeader."Payment Discount Context ID", StoredSalesCrMemoHeader."Payment Discount Context ID");
        CheckContextChange(SalesCrMemoHeader."Payment Discount Context ID", SalesCrMemoHeader."Payment Discount Context ID");
    end;

    local procedure CheckReturnReceiptHeader(ReturnReceiptHeader: Record "Return Receipt Header")
    var
        StoredReturnReceiptHeader: Record "Return Receipt Header";
    begin
        if not ReturnReceiptHeader.IsTemporary() then
            if StoredReturnReceiptHeader.Get(ReturnReceiptHeader."No.") then
                CheckHistoricalContextChange(ReturnReceiptHeader."Payment Discount Context ID", StoredReturnReceiptHeader."Payment Discount Context ID");
        CheckContextChange(ReturnReceiptHeader."Payment Discount Context ID", ReturnReceiptHeader."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Invoice Header", 'OnBeforeInsertEvent', '', false, false)]
    local procedure OnBeforeInsertSalesInvoiceHeader(var Rec: Record "Sales Invoice Header")
    begin
        CheckSalesInvoiceHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Invoice Header", 'OnBeforeModifyEvent', '', false, false)]
    local procedure OnBeforeModifySalesInvoiceHeader(var Rec: Record "Sales Invoice Header")
    begin
        CheckSalesInvoiceHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Invoice Header", 'OnBeforeRenameEvent', '', false, false)]
    local procedure OnBeforeRenameSalesInvoiceHeader(var Rec: Record "Sales Invoice Header"; var xRec: Record "Sales Invoice Header")
    begin
        CheckSalesInvoiceHeader(xRec);
        CheckHistoricalContextChange(Rec."Payment Discount Context ID", xRec."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Shipment Header", 'OnBeforeInsertEvent', '', false, false)]
    local procedure OnBeforeInsertSalesShipmentHeader(var Rec: Record "Sales Shipment Header")
    begin
        CheckSalesShipmentHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Shipment Header", 'OnBeforeModifyEvent', '', false, false)]
    local procedure OnBeforeModifySalesShipmentHeader(var Rec: Record "Sales Shipment Header")
    begin
        CheckSalesShipmentHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Shipment Header", 'OnBeforeRenameEvent', '', false, false)]
    local procedure OnBeforeRenameSalesShipmentHeader(var Rec: Record "Sales Shipment Header"; var xRec: Record "Sales Shipment Header")
    begin
        CheckSalesShipmentHeader(xRec);
        CheckHistoricalContextChange(Rec."Payment Discount Context ID", xRec."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Cr.Memo Header", 'OnBeforeInsertEvent', '', false, false)]
    local procedure OnBeforeInsertSalesCrMemoHeader(var Rec: Record "Sales Cr.Memo Header")
    begin
        CheckSalesCrMemoHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Cr.Memo Header", 'OnBeforeModifyEvent', '', false, false)]
    local procedure OnBeforeModifySalesCrMemoHeader(var Rec: Record "Sales Cr.Memo Header")
    begin
        CheckSalesCrMemoHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Cr.Memo Header", 'OnBeforeRenameEvent', '', false, false)]
    local procedure OnBeforeRenameSalesCrMemoHeader(var Rec: Record "Sales Cr.Memo Header"; var xRec: Record "Sales Cr.Memo Header")
    begin
        CheckSalesCrMemoHeader(xRec);
        CheckHistoricalContextChange(Rec."Payment Discount Context ID", xRec."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Return Receipt Header", 'OnBeforeInsertEvent', '', false, false)]
    local procedure OnBeforeInsertReturnReceiptHeader(var Rec: Record "Return Receipt Header")
    begin
        CheckReturnReceiptHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Return Receipt Header", 'OnBeforeModifyEvent', '', false, false)]
    local procedure OnBeforeModifyReturnReceiptHeader(var Rec: Record "Return Receipt Header")
    begin
        CheckReturnReceiptHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Return Receipt Header", 'OnBeforeRenameEvent', '', false, false)]
    local procedure OnBeforeRenameReturnReceiptHeader(var Rec: Record "Return Receipt Header"; var xRec: Record "Return Receipt Header")
    begin
        CheckReturnReceiptHeader(xRec);
        CheckHistoricalContextChange(Rec."Payment Discount Context ID", xRec."Payment Discount Context ID");
    end;

    local procedure CheckPurchInvHeader(PurchInvHeader: Record "Purch. Inv. Header")
    var
        StoredPurchInvHeader: Record "Purch. Inv. Header";
    begin
        if not PurchInvHeader.IsTemporary() then
            if StoredPurchInvHeader.Get(PurchInvHeader."No.") then
                CheckHistoricalContextChange(PurchInvHeader."Payment Discount Context ID", StoredPurchInvHeader."Payment Discount Context ID");
        CheckContextChange(PurchInvHeader."Payment Discount Context ID", PurchInvHeader."Payment Discount Context ID");
    end;

    local procedure CheckPurchRcptHeader(PurchRcptHeader: Record "Purch. Rcpt. Header")
    var
        StoredPurchRcptHeader: Record "Purch. Rcpt. Header";
    begin
        if not PurchRcptHeader.IsTemporary() then
            if StoredPurchRcptHeader.Get(PurchRcptHeader."No.") then
                CheckHistoricalContextChange(PurchRcptHeader."Payment Discount Context ID", StoredPurchRcptHeader."Payment Discount Context ID");
        CheckContextChange(PurchRcptHeader."Payment Discount Context ID", PurchRcptHeader."Payment Discount Context ID");
    end;

    local procedure CheckPurchCrMemoHeader(PurchCrMemoHeader: Record "Purch. Cr. Memo Hdr.")
    var
        StoredPurchCrMemoHeader: Record "Purch. Cr. Memo Hdr.";
    begin
        if not PurchCrMemoHeader.IsTemporary() then
            if StoredPurchCrMemoHeader.Get(PurchCrMemoHeader."No.") then
                CheckHistoricalContextChange(PurchCrMemoHeader."Payment Discount Context ID", StoredPurchCrMemoHeader."Payment Discount Context ID");
        CheckContextChange(PurchCrMemoHeader."Payment Discount Context ID", PurchCrMemoHeader."Payment Discount Context ID");
    end;

    local procedure CheckReturnShipmentHeader(ReturnShipmentHeader: Record "Return Shipment Header")
    var
        StoredReturnShipmentHeader: Record "Return Shipment Header";
    begin
        if not ReturnShipmentHeader.IsTemporary() then
            if StoredReturnShipmentHeader.Get(ReturnShipmentHeader."No.") then
                CheckHistoricalContextChange(ReturnShipmentHeader."Payment Discount Context ID", StoredReturnShipmentHeader."Payment Discount Context ID");
        CheckContextChange(ReturnShipmentHeader."Payment Discount Context ID", ReturnShipmentHeader."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purch. Inv. Header", 'OnBeforeInsertEvent', '', false, false)]
    local procedure OnBeforeInsertPurchInvHeader(var Rec: Record "Purch. Inv. Header")
    begin
        CheckPurchInvHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purch. Inv. Header", 'OnBeforeModifyEvent', '', false, false)]
    local procedure OnBeforeModifyPurchInvHeader(var Rec: Record "Purch. Inv. Header")
    begin
        CheckPurchInvHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purch. Inv. Header", 'OnBeforeRenameEvent', '', false, false)]
    local procedure OnBeforeRenamePurchInvHeader(var Rec: Record "Purch. Inv. Header"; var xRec: Record "Purch. Inv. Header")
    begin
        CheckPurchInvHeader(xRec);
        CheckHistoricalContextChange(Rec."Payment Discount Context ID", xRec."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purch. Rcpt. Header", 'OnBeforeInsertEvent', '', false, false)]
    local procedure OnBeforeInsertPurchRcptHeader(var Rec: Record "Purch. Rcpt. Header")
    begin
        CheckPurchRcptHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purch. Rcpt. Header", 'OnBeforeModifyEvent', '', false, false)]
    local procedure OnBeforeModifyPurchRcptHeader(var Rec: Record "Purch. Rcpt. Header")
    begin
        CheckPurchRcptHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purch. Rcpt. Header", 'OnBeforeRenameEvent', '', false, false)]
    local procedure OnBeforeRenamePurchRcptHeader(var Rec: Record "Purch. Rcpt. Header"; var xRec: Record "Purch. Rcpt. Header")
    begin
        CheckPurchRcptHeader(xRec);
        CheckHistoricalContextChange(Rec."Payment Discount Context ID", xRec."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purch. Cr. Memo Hdr.", 'OnBeforeInsertEvent', '', false, false)]
    local procedure OnBeforeInsertPurchCrMemoHeader(var Rec: Record "Purch. Cr. Memo Hdr.")
    begin
        CheckPurchCrMemoHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purch. Cr. Memo Hdr.", 'OnBeforeModifyEvent', '', false, false)]
    local procedure OnBeforeModifyPurchCrMemoHeader(var Rec: Record "Purch. Cr. Memo Hdr.")
    begin
        CheckPurchCrMemoHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purch. Cr. Memo Hdr.", 'OnBeforeRenameEvent', '', false, false)]
    local procedure OnBeforeRenamePurchCrMemoHeader(var Rec: Record "Purch. Cr. Memo Hdr."; var xRec: Record "Purch. Cr. Memo Hdr.")
    begin
        CheckPurchCrMemoHeader(xRec);
        CheckHistoricalContextChange(Rec."Payment Discount Context ID", xRec."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Return Shipment Header", 'OnBeforeInsertEvent', '', false, false)]
    local procedure OnBeforeInsertReturnShipmentHeader(var Rec: Record "Return Shipment Header")
    begin
        CheckReturnShipmentHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Return Shipment Header", 'OnBeforeModifyEvent', '', false, false)]
    local procedure OnBeforeModifyReturnShipmentHeader(var Rec: Record "Return Shipment Header")
    begin
        CheckReturnShipmentHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Return Shipment Header", 'OnBeforeRenameEvent', '', false, false)]
    local procedure OnBeforeRenameReturnShipmentHeader(var Rec: Record "Return Shipment Header"; var xRec: Record "Return Shipment Header")
    begin
        CheckReturnShipmentHeader(xRec);
        CheckHistoricalContextChange(Rec."Payment Discount Context ID", xRec."Payment Discount Context ID");
    end;

    local procedure CheckServiceInvoiceHeader(ServiceInvoiceHeader: Record "Service Invoice Header")
    var
        StoredServiceInvoiceHeader: Record "Service Invoice Header";
    begin
        if not ServiceInvoiceHeader.IsTemporary() then
            if StoredServiceInvoiceHeader.Get(ServiceInvoiceHeader."No.") then
                CheckHistoricalContextChange(ServiceInvoiceHeader."Payment Discount Context ID", StoredServiceInvoiceHeader."Payment Discount Context ID");
        CheckContextChange(ServiceInvoiceHeader."Payment Discount Context ID", ServiceInvoiceHeader."Payment Discount Context ID");
    end;

    local procedure CheckServiceShipmentHeader(ServiceShipmentHeader: Record "Service Shipment Header")
    var
        StoredServiceShipmentHeader: Record "Service Shipment Header";
    begin
        if not ServiceShipmentHeader.IsTemporary() then
            if StoredServiceShipmentHeader.Get(ServiceShipmentHeader."No.") then
                CheckHistoricalContextChange(ServiceShipmentHeader."Payment Discount Context ID", StoredServiceShipmentHeader."Payment Discount Context ID");
        CheckContextChange(ServiceShipmentHeader."Payment Discount Context ID", ServiceShipmentHeader."Payment Discount Context ID");
    end;

    local procedure CheckServiceCrMemoHeader(ServiceCrMemoHeader: Record "Service Cr.Memo Header")
    var
        StoredServiceCrMemoHeader: Record "Service Cr.Memo Header";
    begin
        if not ServiceCrMemoHeader.IsTemporary() then
            if StoredServiceCrMemoHeader.Get(ServiceCrMemoHeader."No.") then
                CheckHistoricalContextChange(ServiceCrMemoHeader."Payment Discount Context ID", StoredServiceCrMemoHeader."Payment Discount Context ID");
        CheckContextChange(ServiceCrMemoHeader."Payment Discount Context ID", ServiceCrMemoHeader."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Invoice Header", 'OnBeforeInsertEvent', '', false, false)]
    local procedure OnBeforeInsertServiceInvoiceHeader(var Rec: Record "Service Invoice Header")
    begin
        CheckServiceInvoiceHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Invoice Header", 'OnBeforeModifyEvent', '', false, false)]
    local procedure OnBeforeModifyServiceInvoiceHeader(var Rec: Record "Service Invoice Header")
    begin
        CheckServiceInvoiceHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Invoice Header", 'OnBeforeRenameEvent', '', false, false)]
    local procedure OnBeforeRenameServiceInvoiceHeader(var Rec: Record "Service Invoice Header"; var xRec: Record "Service Invoice Header")
    begin
        CheckServiceInvoiceHeader(xRec);
        CheckHistoricalContextChange(Rec."Payment Discount Context ID", xRec."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Shipment Header", 'OnBeforeInsertEvent', '', false, false)]
    local procedure OnBeforeInsertServiceShipmentHeader(var Rec: Record "Service Shipment Header")
    begin
        CheckServiceShipmentHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Shipment Header", 'OnBeforeModifyEvent', '', false, false)]
    local procedure OnBeforeModifyServiceShipmentHeader(var Rec: Record "Service Shipment Header")
    begin
        CheckServiceShipmentHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Shipment Header", 'OnBeforeRenameEvent', '', false, false)]
    local procedure OnBeforeRenameServiceShipmentHeader(var Rec: Record "Service Shipment Header"; var xRec: Record "Service Shipment Header")
    begin
        CheckServiceShipmentHeader(xRec);
        CheckHistoricalContextChange(Rec."Payment Discount Context ID", xRec."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Cr.Memo Header", 'OnBeforeInsertEvent', '', false, false)]
    local procedure OnBeforeInsertServiceCrMemoHeader(var Rec: Record "Service Cr.Memo Header")
    begin
        CheckServiceCrMemoHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Cr.Memo Header", 'OnBeforeModifyEvent', '', false, false)]
    local procedure OnBeforeModifyServiceCrMemoHeader(var Rec: Record "Service Cr.Memo Header")
    begin
        CheckServiceCrMemoHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Cr.Memo Header", 'OnBeforeRenameEvent', '', false, false)]
    local procedure OnBeforeRenameServiceCrMemoHeader(var Rec: Record "Service Cr.Memo Header"; var xRec: Record "Service Cr.Memo Header")
    begin
        CheckServiceCrMemoHeader(xRec);
        CheckHistoricalContextChange(Rec."Payment Discount Context ID", xRec."Payment Discount Context ID");
    end;

    local procedure CheckSalesHeaderArchive(SalesHeaderArchive: Record "Sales Header Archive")
    var
        StoredSalesHeaderArchive: Record "Sales Header Archive";
    begin
        if not SalesHeaderArchive.IsTemporary() then
            if StoredSalesHeaderArchive.Get(SalesHeaderArchive."Document Type", SalesHeaderArchive."No.", SalesHeaderArchive."Doc. No. Occurrence", SalesHeaderArchive."Version No.") then
                CheckArchivedContextChange(SalesHeaderArchive."Payment Discount Context ID", StoredSalesHeaderArchive."Payment Discount Context ID");
        CheckContextChange(SalesHeaderArchive."Payment Discount Context ID", SalesHeaderArchive."Payment Discount Context ID");
    end;

    local procedure CheckPurchaseHeaderArchive(PurchaseHeaderArchive: Record "Purchase Header Archive")
    var
        StoredPurchaseHeaderArchive: Record "Purchase Header Archive";
    begin
        if not PurchaseHeaderArchive.IsTemporary() then
            if StoredPurchaseHeaderArchive.Get(PurchaseHeaderArchive."Document Type", PurchaseHeaderArchive."No.", PurchaseHeaderArchive."Doc. No. Occurrence", PurchaseHeaderArchive."Version No.") then
                CheckArchivedContextChange(PurchaseHeaderArchive."Payment Discount Context ID", StoredPurchaseHeaderArchive."Payment Discount Context ID");
        CheckContextChange(PurchaseHeaderArchive."Payment Discount Context ID", PurchaseHeaderArchive."Payment Discount Context ID");
    end;

    local procedure CheckServiceHeaderArchive(ServiceHeaderArchive: Record "Service Header Archive")
    var
        StoredServiceHeaderArchive: Record "Service Header Archive";
    begin
        if not ServiceHeaderArchive.IsTemporary() then
            if StoredServiceHeaderArchive.Get(ServiceHeaderArchive."Document Type", ServiceHeaderArchive."No.", ServiceHeaderArchive."Doc. No. Occurrence", ServiceHeaderArchive."Version No.") then
                CheckArchivedContextChange(ServiceHeaderArchive."Payment Discount Context ID", StoredServiceHeaderArchive."Payment Discount Context ID");
        CheckContextChange(ServiceHeaderArchive."Payment Discount Context ID", ServiceHeaderArchive."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Header Archive", 'OnBeforeInsertEvent', '', false, false)]
    local procedure OnBeforeInsertSalesHeaderArchive(var Rec: Record "Sales Header Archive")
    begin
        CheckSalesHeaderArchive(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Header Archive", 'OnBeforeModifyEvent', '', false, false)]
    local procedure OnBeforeModifySalesHeaderArchive(var Rec: Record "Sales Header Archive")
    begin
        CheckSalesHeaderArchive(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Header Archive", 'OnBeforeRenameEvent', '', false, false)]
    local procedure OnBeforeRenameSalesHeaderArchive(var Rec: Record "Sales Header Archive"; var xRec: Record "Sales Header Archive")
    begin
        CheckSalesHeaderArchive(xRec);
        CheckArchivedContextChange(Rec."Payment Discount Context ID", xRec."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchase Header Archive", 'OnBeforeInsertEvent', '', false, false)]
    local procedure OnBeforeInsertPurchaseHeaderArchive(var Rec: Record "Purchase Header Archive")
    begin
        CheckPurchaseHeaderArchive(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchase Header Archive", 'OnBeforeModifyEvent', '', false, false)]
    local procedure OnBeforeModifyPurchaseHeaderArchive(var Rec: Record "Purchase Header Archive")
    begin
        CheckPurchaseHeaderArchive(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchase Header Archive", 'OnBeforeRenameEvent', '', false, false)]
    local procedure OnBeforeRenamePurchaseHeaderArchive(var Rec: Record "Purchase Header Archive"; var xRec: Record "Purchase Header Archive")
    begin
        CheckPurchaseHeaderArchive(xRec);
        CheckArchivedContextChange(Rec."Payment Discount Context ID", xRec."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Header Archive", 'OnBeforeInsertEvent', '', false, false)]
    local procedure OnBeforeInsertServiceHeaderArchive(var Rec: Record "Service Header Archive")
    begin
        CheckServiceHeaderArchive(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Header Archive", 'OnBeforeModifyEvent', '', false, false)]
    local procedure OnBeforeModifyServiceHeaderArchive(var Rec: Record "Service Header Archive")
    begin
        CheckServiceHeaderArchive(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Header Archive", 'OnBeforeRenameEvent', '', false, false)]
    local procedure OnBeforeRenameServiceHeaderArchive(var Rec: Record "Service Header Archive"; var xRec: Record "Service Header Archive")
    begin
        CheckServiceHeaderArchive(xRec);
        CheckArchivedContextChange(Rec."Payment Discount Context ID", xRec."Payment Discount Context ID");
    end;

    local procedure TransferContext(SourceContextID: Guid; var TargetContextID: Guid)
    var
        FeaturePaymentDiscount: Codeunit "Feature - Payment Discount";
    begin
        if IsNullGuid(SourceContextID) and FeaturePaymentDiscount.IsEnabled() then
            Error(MissingContextErr, SourceContextID);
        CheckContextChange(SourceContextID, SourceContextID);
        CheckContextChange(SourceContextID, TargetContextID);
        TargetContextID := SourceContextID;
    end;

    local procedure CheckHistoricalContinuation(ContextID: Guid)
    var
        FeaturePaymentDiscount: Codeunit "Feature - Payment Discount";
    begin
        if IsNullGuid(ContextID) and FeaturePaymentDiscount.IsEnabled() then
            Error(LegacyHistoryContinuationErr);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Quote to Order", 'OnBeforeInsertSalesOrderHeader', '', false, false)]
    local procedure OnBeforeInsertSalesQuoteOrder(var SalesOrderHeader: Record "Sales Header"; var SalesQuoteHeader: Record "Sales Header")
    begin
        CheckSalesHeader(SalesQuoteHeader);
        TransferContext(SalesQuoteHeader."Payment Discount Context ID", SalesOrderHeader."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Blanket Sales Order to Order", 'OnBeforeInsertSalesOrderHeader', '', false, false)]
    local procedure OnBeforeInsertBlanketSalesOrder(var SalesOrderHeader: Record "Sales Header"; var BlanketOrderSalesHeader: Record "Sales Header")
    begin
        CheckSalesHeader(BlanketOrderSalesHeader);
        TransferContext(BlanketOrderSalesHeader."Payment Discount Context ID", SalesOrderHeader."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Quote to Order", 'OnCreatePurchHeaderOnBeforePurchOrderHeaderInsert', '', false, false)]
    local procedure OnBeforeInsertPurchaseQuoteOrder(var PurchOrderHeader: Record "Purchase Header"; var PurchHeader: Record "Purchase Header")
    begin
        CheckPurchaseHeader(PurchHeader);
        TransferContext(PurchHeader."Payment Discount Context ID", PurchOrderHeader."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Blanket Purch. Order to Order", 'OnBeforeInsertPurchOrderHeader', '', false, false)]
    local procedure OnBeforeInsertBlanketPurchaseOrder(var PurchOrderHeader: Record "Purchase Header"; BlanketOrderPurchHeader: Record "Purchase Header")
    begin
        CheckPurchaseHeader(BlanketOrderPurchHeader);
        TransferContext(BlanketOrderPurchHeader."Payment Discount Context ID", PurchOrderHeader."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Service-Quote to Order", 'OnBeforeInsertServHeader', '', false, false)]
    local procedure OnBeforeInsertServiceQuoteOrder(var ServiceHeaderOrder: Record "Service Header"; ServiceHeaderQuote: Record "Service Header")
    begin
        CheckServiceHeader(ServiceHeaderQuote);
        TransferContext(ServiceHeaderQuote."Payment Discount Context ID", ServiceHeaderOrder."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Correct Posted Sales Invoice", 'OnBeforeSalesHeaderInsert', '', false, false)]
    local procedure OnBeforeInsertSalesCorrection(var SalesHeader: Record "Sales Header"; var SalesInvoiceHeader: Record "Sales Invoice Header")
    begin
        CheckSalesInvoiceHeader(SalesInvoiceHeader);
        CheckHistoricalContinuation(SalesInvoiceHeader."Payment Discount Context ID");
        TransferContext(SalesInvoiceHeader."Payment Discount Context ID", SalesHeader."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Correct Posted Purch. Invoice", 'OnBeforePurchaseHeaderInsert', '', false, false)]
    local procedure OnBeforeInsertPurchaseCorrection(var PurchaseHeader: Record "Purchase Header"; PurchInvHeader: Record "Purch. Inv. Header")
    begin
        CheckPurchInvHeader(PurchInvHeader);
        CheckHistoricalContinuation(PurchInvHeader."Payment Discount Context ID");
        TransferContext(PurchInvHeader."Payment Discount Context ID", PurchaseHeader."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Cancel Posted Sales Cr. Memo", 'OnCreateCopyDocumentOnBeforeSalesHeaderInsert', '', false, false)]
    local procedure OnBeforeInsertSalesCancellation(var SalesHeader: Record "Sales Header"; var SalesCrMemoHeader: Record "Sales Cr.Memo Header")
    begin
        CheckSalesCrMemoHeader(SalesCrMemoHeader);
        CheckHistoricalContinuation(SalesCrMemoHeader."Payment Discount Context ID");
        TransferContext(SalesCrMemoHeader."Payment Discount Context ID", SalesHeader."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Cancel Posted Purch. Cr. Memo", 'OnCreateCopyDocumentOnBeforePurchHeaderInsert', '', false, false)]
    local procedure OnBeforeInsertPurchaseCancellation(var PurchHeader: Record "Purchase Header"; var PurchCrMemoHdr: Record "Purch. Cr. Memo Hdr.")
    begin
        CheckPurchCrMemoHeader(PurchCrMemoHdr);
        CheckHistoricalContinuation(PurchCrMemoHdr."Payment Discount Context ID");
        TransferContext(PurchCrMemoHdr."Payment Discount Context ID", PurchHeader."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post Prepayments", 'OnBeforePostPrepayments', '', false, false)]
    local procedure OnBeforePostSalesPrepayments(var SalesHeader: Record "Sales Header")
    begin
        CheckSalesPostingContext(SalesHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purchase-Post Prepayments", 'OnBeforePostPrepayments', '', false, false)]
    local procedure OnBeforePostPurchasePrepayments(var PurchHeader: Record "Purchase Header")
    begin
        CheckPurchasePostingContext(PurchHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post Prepayments", 'OnBeforePostCustomerEntry', '', false, false)]
    local procedure OnBeforePostSalesPrepaymentEntry(var GenJnlLine: Record "Gen. Journal Line"; SalesHeader: Record "Sales Header")
    begin
        CheckSalesPostingContext(SalesHeader);
        GenJnlLine."Payment Discount Context ID" := SalesHeader."Payment Discount Context ID";
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purchase-Post Prepayments", 'OnBeforePostVendorEntry', '', false, false)]
    local procedure OnBeforePostPurchasePrepaymentEntry(var GenJnlLine: Record "Gen. Journal Line"; PurchaseHeader: Record "Purchase Header")
    begin
        CheckPurchasePostingContext(PurchaseHeader);
        GenJnlLine."Payment Discount Context ID" := PurchaseHeader."Payment Discount Context ID";
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post Prepayments", 'OnPostBalancingEntryOnBeforeGenJnlPostLineRunWithCheck', '', false, false)]
    local procedure OnBeforePostSalesPrepaymentBalancingEntry(var GenJnlLine: Record "Gen. Journal Line"; SalesHeader: Record "Sales Header")
    begin
        CheckSalesPostingContext(SalesHeader);
        GenJnlLine."Payment Discount Context ID" := SalesHeader."Payment Discount Context ID";
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purchase-Post Prepayments", 'OnBeforePostBalancingEntry', '', false, false)]
    local procedure OnBeforePostPurchasePrepaymentBalancingEntry(var GenJnlLine: Record "Gen. Journal Line"; VendLedgEntry: Record "Vendor Ledger Entry")
    begin
        CheckContextChange(VendLedgEntry."Payment Discount Context ID", VendLedgEntry."Payment Discount Context ID");
        GenJnlLine."Payment Discount Context ID" := VendLedgEntry."Payment Discount Context ID";
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Line", 'OnAfterCalcVATAmountLines', '', false, false)]
    local procedure OnAfterCalcSalesVATAmountLines(var SalesHeader: Record "Sales Header"; var VATAmountLine: Record "VAT Amount Line")
    begin
        VATAmountLine.SetPaymentDiscountContext(SalesHeader."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchase Line", 'OnAfterCalcVATAmountLines', '', false, false)]
    local procedure OnAfterCalcPurchaseVATAmountLines(var PurchHeader: Record "Purchase Header"; var VATAmountLine: Record "VAT Amount Line")
    begin
        VATAmountLine.SetPaymentDiscountContext(PurchHeader."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Line", 'OnAfterCalcVATAmountLines', '', false, false)]
    local procedure OnAfterCalcServiceVATAmountLines(var ServHeader: Record "Service Header"; var VATAmountLine: Record "VAT Amount Line")
    begin
        VATAmountLine.SetPaymentDiscountContext(ServHeader."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Header", 'OnBeforeInsertEvent', '', false, false)]
    local procedure OnBeforeInsertSalesHeader(var Rec: Record "Sales Header"; RunTrigger: Boolean)
    var
        GLSetup: Record "General Ledger Setup";
        FeaturePaymentDiscount: Codeunit "Feature - Payment Discount";
        CaptureContext: Boolean;
    begin
        CheckSalesHeader(Rec);
        if Rec.IsTemporary() then
            exit;
        CaptureContext := FeaturePaymentDiscount.CheckDocumentCreation();
        if not RunTrigger and IsNullGuid(Rec."Payment Discount Context ID") and CaptureContext then
            Error(MissingContextErr, Rec."Payment Discount Context ID");
        if RunTrigger and IsNullGuid(Rec."Payment Discount Context ID") and CaptureContext then begin
            GLSetup.Get();
            InitializeSalesHeader(Rec, GLSetup);
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Header", 'OnBeforeModifyEvent', '', false, false)]
    local procedure OnBeforeModifySalesHeader(var Rec: Record "Sales Header")
    begin
        CheckSalesHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Header", 'OnBeforeRenameEvent', '', false, false)]
    local procedure OnBeforeRenameSalesHeader(var Rec: Record "Sales Header"; var xRec: Record "Sales Header")
    begin
        CheckSalesHeader(xRec);
        CheckContextChange(Rec."Payment Discount Context ID", xRec."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchase Header", 'OnBeforeInsertEvent', '', false, false)]
    local procedure OnBeforeInsertPurchaseHeader(var Rec: Record "Purchase Header"; RunTrigger: Boolean)
    var
        GLSetup: Record "General Ledger Setup";
        FeaturePaymentDiscount: Codeunit "Feature - Payment Discount";
        CaptureContext: Boolean;
    begin
        CheckPurchaseHeader(Rec);
        if Rec.IsTemporary() then
            exit;
        CaptureContext := FeaturePaymentDiscount.CheckDocumentCreation();
        if not RunTrigger and IsNullGuid(Rec."Payment Discount Context ID") and CaptureContext then
            Error(MissingContextErr, Rec."Payment Discount Context ID");
        if RunTrigger and IsNullGuid(Rec."Payment Discount Context ID") and CaptureContext then begin
            GLSetup.Get();
            InitializePurchaseHeader(Rec, GLSetup);
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchase Header", 'OnBeforeModifyEvent', '', false, false)]
    local procedure OnBeforeModifyPurchaseHeader(var Rec: Record "Purchase Header")
    begin
        CheckPurchaseHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchase Header", 'OnBeforeRenameEvent', '', false, false)]
    local procedure OnBeforeRenamePurchaseHeader(var Rec: Record "Purchase Header"; var xRec: Record "Purchase Header")
    begin
        CheckPurchaseHeader(xRec);
        CheckContextChange(Rec."Payment Discount Context ID", xRec."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Header", 'OnBeforeInsertEvent', '', false, false)]
    local procedure OnBeforeInsertServiceHeader(var Rec: Record "Service Header"; RunTrigger: Boolean)
    var
        GLSetup: Record "General Ledger Setup";
        FeaturePaymentDiscount: Codeunit "Feature - Payment Discount";
        CaptureContext: Boolean;
    begin
        CheckServiceHeader(Rec);
        if Rec.IsTemporary() then
            exit;
        CaptureContext := FeaturePaymentDiscount.CheckDocumentCreation();
        if not RunTrigger and IsNullGuid(Rec."Payment Discount Context ID") and CaptureContext then
            Error(MissingContextErr, Rec."Payment Discount Context ID");
        if RunTrigger and IsNullGuid(Rec."Payment Discount Context ID") and CaptureContext then begin
            GLSetup.Get();
            InitializeServiceHeader(Rec, GLSetup);
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Header", 'OnBeforeModifyEvent', '', false, false)]
    local procedure OnBeforeModifyServiceHeader(var Rec: Record "Service Header")
    begin
        CheckServiceHeader(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Header", 'OnBeforeRenameEvent', '', false, false)]
    local procedure OnBeforeRenameServiceHeader(var Rec: Record "Service Header"; var xRec: Record "Service Header")
    begin
        CheckServiceHeader(xRec);
        CheckContextChange(Rec."Payment Discount Context ID", xRec."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Payment Discount Context", 'OnBeforeModifyEvent', '', false, false)]
    local procedure OnBeforeModifyContext()
    begin
        Error(ContextLockedErr);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Payment Discount Context", 'OnBeforeRenameEvent', '', false, false)]
    local procedure OnBeforeRenameContext()
    begin
        Error(ContextLockedErr);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Payment Discount Context", 'OnBeforeDeleteEvent', '', false, false)]
    local procedure OnBeforeDeleteContext()
    begin
        Error(ContextLockedErr);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterCompareDiscountSetup(FirstGLSetup: Record "General Ledger Setup"; SecondGLSetup: Record "General Ledger Setup"; var Compatible: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterResolveLegacySetup(GLSetup: Record "General Ledger Setup"; var Method: Enum "Payment Discount Method"; var Combination: Enum "Discount Combination")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeInsertContext(var PaymentDiscountContext: Record "Payment Discount Context"; GLSetup: Record "General Ledger Setup")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterApplyToSetup(PaymentDiscountContext: Record "Payment Discount Context"; var GLSetup: Record "General Ledger Setup")
    begin
    end;
}
