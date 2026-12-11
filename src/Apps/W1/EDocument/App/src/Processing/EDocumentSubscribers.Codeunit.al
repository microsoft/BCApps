// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument;

using Microsoft.eServices.EDocument.Format;
using Microsoft.eServices.EDocument.IO.Peppol;
using Microsoft.eServices.EDocument.OrderMatch;
using Microsoft.EServices.EDocument.Processing;
using Microsoft.eServices.EDocument.Processing.Import;
using Microsoft.eServices.EDocument.Processing.Import.Purchase;
using Microsoft.eServices.EDocument.Processing.Import.Sales;
using Microsoft.eServices.EDocument.Processing.Interfaces;
using Microsoft.eServices.EDocument.Processing.Message;
using Microsoft.eServices.EDocument.RemittanceAdvice;
using Microsoft.eServices.EDocument.Service.Participant;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Finance.GeneralLedger.Posting;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.Reporting;
using Microsoft.Inventory.Transfer;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Posting;
using Microsoft.Purchases.Setup;
using Microsoft.Sales.Document;
using Microsoft.Sales.FinanceCharge;
using Microsoft.Sales.History;
using Microsoft.Sales.Posting;
using Microsoft.Sales.Receivables;
using Microsoft.Sales.Reminder;
using Microsoft.Service.Document;
using Microsoft.Service.History;
using Microsoft.Service.Posting;
using Microsoft.Utilities;
using Microsoft.Warehouse.Activity;
using System.AI;
using System.Automation;
using System.Reflection;
using System.Telemetry;
using System.Utilities;

codeunit 6103 "E-Document Subscribers"
{
    Access = Internal;
    Permissions =
        tabledata "E-Document" = m;

    var
        EDocExport: Codeunit "E-Doc. Export";
        EDocumentProcessing: Codeunit "E-Document Processing";
        EDocumentProcessingPhase: Enum "E-Document Processing Phase";
        DeleteDocumentQst: Label 'This document is linked to E-Document %1. Do you want to continue?', Comment = '%1 - E-Document Entry No.';
        ResendOrderQst: Label 'This purchase order was already sent electronically. The receiver may reject the resend as a duplicate. Do you want to continue?';
        ResendOrderNotConfirmedErr: Label 'This purchase order was already sent electronically and the resend cannot be confirmed without a user. Release the order from the purchase order page to confirm the resend.';
        RemittanceAdviceCreatedMsg: Label '%1 remittance advice(s) created.', Comment = '%1 - Number of remittance advice e-documents created.';
        RemittanceAdviceAlreadyExistsMsg: Label 'A remittance advice already exists for %1 payment(s).', Comment = '%1 - Number of payments for which a remittance advice already existed.';


    [EventSubscriber(ObjectType::Page, Page::"Copilot AI Capabilities", OnRegisterCopilotCapability, '', false, false)]
    local procedure HandleOnRegisterCopilotCapability()
    var
        EDocumentMLLMHandler: Codeunit "E-Document MLLM Handler";
    begin
        EDocumentMLLMHandler.RegisterCopilotCapabilityIfNeeded();
    end;

    #region Draft page user edits 

    [EventSubscriber(ObjectType::Page, Page::"E-Document Purchase Draft", OnAfterValidateEvent, "Vendor No.", false, false)]
    local procedure OnAfterValidateDraftPageVendorNo(var Rec: Record "E-Document"; var xRec: Record "E-Document")
    var
        NullGuid: Guid;
    begin
        LogAfterValidate(Rec."Entry No", NullGuid, 'Vendor No.');
    end;

    [EventSubscriber(ObjectType::Page, Page::"E-Document Purchase Draft", OnAfterValidateEvent, "Applies-to Vendor Inv. No.", false, false)]
    local procedure OnAfterValidateDraftPageAppliesToVendorInvNo(var Rec: Record "E-Document"; var xRec: Record "E-Document")
    var
        NullGuid: Guid;
    begin
        LogAfterValidate(Rec."Entry No", NullGuid, 'Applies-to Vendor Inv. No.');
    end;

    [EventSubscriber(ObjectType::Page, Page::"E-Document Purchase Draft", OnAfterValidateEvent, "Invoice Discount", false, false)]
    local procedure OnAfterValidateDraftPageDiscount(var Rec: Record "E-Document"; var xRec: Record "E-Document")
    var
        NullGuid: Guid;
    begin
        LogAfterValidate(Rec."Entry No", NullGuid, 'Invoice Discount');
    end;

    [EventSubscriber(ObjectType::Page, Page::"E-Document Purchase Draft", OnAfterValidateEvent, "Total VAT", false, false)]
    local procedure OnAfterValidateDraftPageVAT(var Rec: Record "E-Document"; var xRec: Record "E-Document")
    var
        NullGuid: Guid;
    begin
        LogAfterValidate(Rec."Entry No", NullGuid, 'Total VAT');
    end;

    [EventSubscriber(ObjectType::Page, Page::"E-Doc. Purchase Draft Subform", OnAfterValidateEvent, "Line Type", false, false)]
    local procedure OnAfterValidateDraftPageLineType(var Rec: Record "E-Document Purchase Line"; var xRec: Record "E-Document Purchase Line")
    begin
        if Rec."[BC] Purchase Line Type" = xRec."[BC] Purchase Line Type" then
            exit;
        LogAfterValidate(Rec."E-Document Entry No.", Rec.SystemId, 'Line Type');
    end;

    [EventSubscriber(ObjectType::Page, Page::"E-Doc. Purchase Draft Subform", OnAfterValidateEvent, "No.", false, false)]
    local procedure OnAfterValidateDraftPageNo(var Rec: Record "E-Document Purchase Line"; var xRec: Record "E-Document Purchase Line")
    begin
        if Rec."[BC] Purchase Type No." = xRec."[BC] Purchase Type No." then
            exit;
        LogAfterValidate(Rec."E-Document Entry No.", Rec.SystemId, 'No.');
    end;

    [EventSubscriber(ObjectType::Page, Page::"E-Doc. Purchase Draft Subform", OnAfterValidateEvent, "Item Reference No.", false, false)]
    local procedure OnAfterValidateDraftPageItemReferenceNo(var Rec: Record "E-Document Purchase Line"; var xRec: Record "E-Document Purchase Line")
    begin
        if Rec."[BC] Item Reference No." = xRec."[BC] Item Reference No." then
            exit;
        LogAfterValidate(Rec."E-Document Entry No.", Rec.SystemId, 'Item Reference No.');
    end;

    [EventSubscriber(ObjectType::Page, Page::"E-Doc. Purchase Draft Subform", OnAfterValidateEvent, "Unit Of Measure", false, false)]
    local procedure OnAfterValidateDraftPageUnitOfMeasure(var Rec: Record "E-Document Purchase Line"; var xRec: Record "E-Document Purchase Line")
    begin
        if Rec."[BC] Unit of Measure" = xRec."[BC] Unit of Measure" then
            exit;
        LogAfterValidate(Rec."E-Document Entry No.", Rec.SystemId, 'Unit Of Measure');
    end;

    [EventSubscriber(ObjectType::Page, Page::"E-Doc. Purchase Draft Subform", OnAfterValidateEvent, "Variant Code", false, false)]
    local procedure OnAfterValidateDraftPageVariantCode(var Rec: Record "E-Document Purchase Line"; var xRec: Record "E-Document Purchase Line")
    begin
        if Rec."[BC] Variant Code" = xRec."[BC] Variant Code" then
            exit;
        LogAfterValidate(Rec."E-Document Entry No.", Rec.SystemId, 'Variant Code');
    end;

    [EventSubscriber(ObjectType::Page, Page::"E-Doc. Purchase Draft Subform", OnAfterValidateEvent, Quantity, false, false)]
    local procedure OnAfterValidateDraftPageQuantity(var Rec: Record "E-Document Purchase Line"; var xRec: Record "E-Document Purchase Line")
    begin
        if Rec.Quantity = xRec.Quantity then
            exit;
        LogAfterValidate(Rec."E-Document Entry No.", Rec.SystemId, 'Quantity');
    end;

    [EventSubscriber(ObjectType::Page, Page::"E-Doc. Purchase Draft Subform", OnAfterValidateEvent, "Direct Unit Cost", false, false)]
    local procedure OnAfterValidateDraftPageDirectUnitCost(var Rec: Record "E-Document Purchase Line"; var xRec: Record "E-Document Purchase Line")
    begin
        if Rec."Unit Price" = xRec."Unit Price" then
            exit;
        LogAfterValidate(Rec."E-Document Entry No.", Rec.SystemId, 'Direct Unit Cost');
    end;

    [EventSubscriber(ObjectType::Page, Page::"E-Doc. Purchase Draft Subform", OnAfterValidateEvent, "Total Discount", false, false)]
    local procedure OnAfterValidateDraftPageTotalDiscount(var Rec: Record "E-Document Purchase Line"; var xRec: Record "E-Document Purchase Line")
    begin
        if Rec."Total Discount" = xRec."Total Discount" then
            exit;
        LogAfterValidate(Rec."E-Document Entry No.", Rec.SystemId, 'Total Discount');
    end;

    [EventSubscriber(ObjectType::Page, Page::"E-Doc. Purchase Draft Subform", OnAfterValidateEvent, "Deferral Code", false, false)]
    local procedure OnAfterValidateDraftPageDeferralCode(var Rec: Record "E-Document Purchase Line"; var xRec: Record "E-Document Purchase Line")
    begin
        if Rec."[BC] Deferral Code" = xRec."[BC] Deferral Code" then
            exit;
        LogAfterValidate(Rec."E-Document Entry No.", Rec.SystemId, 'Deferral Code');
    end;

    [EventSubscriber(ObjectType::Page, Page::"E-Doc. Purchase Draft Subform", OnAfterValidateEvent, "Shortcut Dimension 1 Code", false, false)]
    local procedure OnAfterValidateDraftPageShortcutDim1(var Rec: Record "E-Document Purchase Line"; var xRec: Record "E-Document Purchase Line")
    begin
        if Rec."[BC] Shortcut Dimension 1 Code" = xRec."[BC] Shortcut Dimension 1 Code" then
            exit;
        LogAfterValidate(Rec."E-Document Entry No.", Rec.SystemId, 'Shortcut Dimension 1 Code');
    end;

    [EventSubscriber(ObjectType::Page, Page::"E-Doc. Purchase Draft Subform", OnAfterValidateEvent, "Shortcut Dimension 2 Code", false, false)]
    local procedure OnAfterValidateDraftPageShortcutDim2(var Rec: Record "E-Document Purchase Line"; var xRec: Record "E-Document Purchase Line")
    begin
        if Rec."[BC] Shortcut Dimension 2 Code" = xRec."[BC] Shortcut Dimension 2 Code" then
            exit;
        LogAfterValidate(Rec."E-Document Entry No.", Rec.SystemId, 'Shortcut Dimension 2 Code');
    end;

    #endregion

    #region Created purchase invoice user edits

    [EventSubscriber(ObjectType::Page, Page::"Purchase Invoice", OnAfterValidateEvent, "Buy-from Vendor No.", false, false)]
    local procedure OnAfterValidatePurchInvBuyFromVendorNo(var Rec: Record "Purchase Header"; var xRec: Record "Purchase Header")
    begin
        if Rec."Buy-from Vendor No." = xRec."Buy-from Vendor No." then
            exit;
        LogPurchaseHeaderAfterValidate(Rec, 'Buy-from Vendor No.');
    end;

    [EventSubscriber(ObjectType::Page, Page::"Purchase Invoice", OnAfterValidateEvent, "Pay-to Name", false, false)]
    local procedure OnAfterValidatePurchInvPayToVendorNo(var Rec: Record "Purchase Header"; var xRec: Record "Purchase Header")
    begin
        // The purchase invoice page has no "Pay-to Vendor No." control; the vendor is changed through "Pay-to Name".
        if Rec."Pay-to Vendor No." = xRec."Pay-to Vendor No." then
            exit;
        LogPurchaseHeaderAfterValidate(Rec, 'Pay-to Vendor No.');
    end;

    [EventSubscriber(ObjectType::Page, Page::"Purchase Invoice", OnAfterValidateEvent, "Vendor Invoice No.", false, false)]
    local procedure OnAfterValidatePurchInvVendorInvoiceNo(var Rec: Record "Purchase Header"; var xRec: Record "Purchase Header")
    begin
        if Rec."Vendor Invoice No." = xRec."Vendor Invoice No." then
            exit;
        LogPurchaseHeaderAfterValidate(Rec, 'Vendor Invoice No.');
    end;

    [EventSubscriber(ObjectType::Page, Page::"Purchase Invoice", OnAfterValidateEvent, "Currency Code", false, false)]
    local procedure OnAfterValidatePurchInvCurrencyCode(var Rec: Record "Purchase Header"; var xRec: Record "Purchase Header")
    begin
        if Rec."Currency Code" = xRec."Currency Code" then
            exit;
        LogPurchaseHeaderAfterValidate(Rec, 'Currency Code');
    end;

    [EventSubscriber(ObjectType::Page, Page::"Purchase Invoice", OnAfterValidateEvent, "Posting Date", false, false)]
    local procedure OnAfterValidatePurchInvPostingDate(var Rec: Record "Purchase Header"; var xRec: Record "Purchase Header")
    begin
        if Rec."Posting Date" = xRec."Posting Date" then
            exit;
        LogPurchaseHeaderAfterValidate(Rec, 'Posting Date');
    end;

    [EventSubscriber(ObjectType::Page, Page::"Purchase Invoice", OnAfterValidateEvent, "Due Date", false, false)]
    local procedure OnAfterValidatePurchInvDueDate(var Rec: Record "Purchase Header"; var xRec: Record "Purchase Header")
    begin
        if Rec."Due Date" = xRec."Due Date" then
            exit;
        LogPurchaseHeaderAfterValidate(Rec, 'Due Date');
    end;

    [EventSubscriber(ObjectType::Page, Page::"Purch. Invoice Subform", OnAfterValidateEvent, Type, false, false)]
    local procedure OnAfterValidatePurchInvLineType(var Rec: Record "Purchase Line"; var xRec: Record "Purchase Line")
    begin
        if Rec.Type = xRec.Type then
            exit;
        LogPurchaseLineAfterValidate(Rec, 'Line Type');
    end;

    [EventSubscriber(ObjectType::Page, Page::"Purch. Invoice Subform", OnAfterValidateEvent, "No.", false, false)]
    local procedure OnAfterValidatePurchInvLineNo(var Rec: Record "Purchase Line"; var xRec: Record "Purchase Line")
    begin
        if Rec."No." = xRec."No." then
            exit;
        LogPurchaseLineAfterValidate(Rec, 'No.');
    end;

    [EventSubscriber(ObjectType::Page, Page::"Purch. Invoice Subform", OnAfterValidateEvent, "Item Reference No.", false, false)]
    local procedure OnAfterValidatePurchInvLineItemReferenceNo(var Rec: Record "Purchase Line"; var xRec: Record "Purchase Line")
    begin
        if Rec."Item Reference No." = xRec."Item Reference No." then
            exit;
        LogPurchaseLineAfterValidate(Rec, 'Item Reference No.');
    end;

    [EventSubscriber(ObjectType::Page, Page::"Purch. Invoice Subform", OnAfterValidateEvent, "Unit of Measure Code", false, false)]
    local procedure OnAfterValidatePurchInvLineUnitOfMeasure(var Rec: Record "Purchase Line"; var xRec: Record "Purchase Line")
    begin
        if Rec."Unit of Measure Code" = xRec."Unit of Measure Code" then
            exit;
        LogPurchaseLineAfterValidate(Rec, 'Unit Of Measure');
    end;

    [EventSubscriber(ObjectType::Page, Page::"Purch. Invoice Subform", OnAfterValidateEvent, "Variant Code", false, false)]
    local procedure OnAfterValidatePurchInvLineVariantCode(var Rec: Record "Purchase Line"; var xRec: Record "Purchase Line")
    begin
        if Rec."Variant Code" = xRec."Variant Code" then
            exit;
        LogPurchaseLineAfterValidate(Rec, 'Variant Code');
    end;

    [EventSubscriber(ObjectType::Page, Page::"Purch. Invoice Subform", OnAfterValidateEvent, Quantity, false, false)]
    local procedure OnAfterValidatePurchInvLineQuantity(var Rec: Record "Purchase Line"; var xRec: Record "Purchase Line")
    begin
        if Rec.Quantity = xRec.Quantity then
            exit;
        LogPurchaseLineAfterValidate(Rec, 'Quantity');
    end;

    [EventSubscriber(ObjectType::Page, Page::"Purch. Invoice Subform", OnAfterValidateEvent, "Direct Unit Cost", false, false)]
    local procedure OnAfterValidatePurchInvLineDirectUnitCost(var Rec: Record "Purchase Line"; var xRec: Record "Purchase Line")
    begin
        if Rec."Direct Unit Cost" = xRec."Direct Unit Cost" then
            exit;
        LogPurchaseLineAfterValidate(Rec, 'Direct Unit Cost');
    end;

    [EventSubscriber(ObjectType::Page, Page::"Purch. Invoice Subform", OnAfterValidateEvent, "Line Discount Amount", false, false)]
    local procedure OnAfterValidatePurchInvLineTotalDiscount(var Rec: Record "Purchase Line"; var xRec: Record "Purchase Line")
    begin
        if Rec."Line Discount Amount" = xRec."Line Discount Amount" then
            exit;
        LogPurchaseLineAfterValidate(Rec, 'Total Discount');
    end;

    [EventSubscriber(ObjectType::Page, Page::"Purch. Invoice Subform", OnAfterValidateEvent, "Deferral Code", false, false)]
    local procedure OnAfterValidatePurchInvLineDeferralCode(var Rec: Record "Purchase Line"; var xRec: Record "Purchase Line")
    begin
        if Rec."Deferral Code" = xRec."Deferral Code" then
            exit;
        LogPurchaseLineAfterValidate(Rec, 'Deferral Code');
    end;

    [EventSubscriber(ObjectType::Page, Page::"Purch. Invoice Subform", OnAfterValidateEvent, "Shortcut Dimension 1 Code", false, false)]
    local procedure OnAfterValidatePurchInvLineShortcutDim1(var Rec: Record "Purchase Line"; var xRec: Record "Purchase Line")
    begin
        if Rec."Shortcut Dimension 1 Code" = xRec."Shortcut Dimension 1 Code" then
            exit;
        LogPurchaseLineAfterValidate(Rec, 'Shortcut Dimension 1 Code');
    end;

    [EventSubscriber(ObjectType::Page, Page::"Purch. Invoice Subform", OnAfterValidateEvent, "Shortcut Dimension 2 Code", false, false)]
    local procedure OnAfterValidatePurchInvLineShortcutDim2(var Rec: Record "Purchase Line"; var xRec: Record "Purchase Line")
    begin
        if Rec."Shortcut Dimension 2 Code" = xRec."Shortcut Dimension 2 Code" then
            exit;
        LogPurchaseLineAfterValidate(Rec, 'Shortcut Dimension 2 Code');
    end;

    /// <summary>
    /// Copying a document transfers all fields from the source document, which would otherwise make the copy
    /// look like it was created from an e-document draft. We clear the traces on the copy.
    /// </summary>
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", 'OnAfterCopyPurchaseDocument', '', false, false)]
    local procedure OnAfterCopyPurchaseDocumentClearEDocumentTraces(FromDocumentType: Option; FromDocumentNo: Code[20]; var ToPurchaseHeader: Record "Purchase Header"; FromDocOccurenceNo: Integer; FromDocVersionNo: Integer; IncludeHeader: Boolean)
    var
        EDocPurchaseDocumentHelper: Codeunit "E-Doc. Purch. Doc. Helper";
    begin
        // Without the header, the target document keeps its own identity and any flags on it are still valid.
        if not IncludeHeader then
            exit;
        if IsNullGuid(ToPurchaseHeader."E-Document Link") and (not ToPurchaseHeader."Created From Draft E-Doc") then
            exit;

        EDocPurchaseDocumentHelper.ClearDraftEDocTraces(ToPurchaseHeader);
    end;

    local procedure LogPurchaseHeaderAfterValidate(PurchaseHeader: Record "Purchase Header"; FieldName: Text)
    var
        NullGuid: Guid;
    begin
        if not PurchaseHeader."Created From Draft E-Doc" then
            exit;
        LogPurchaseDocFieldValidation(PurchaseHeader."E-Document Link", NullGuid, FieldName);
    end;

    local procedure LogPurchaseLineAfterValidate(PurchaseLine: Record "Purchase Line"; FieldName: Text)
    var
        EDocRecordLink: Record "E-Doc. Record Link";
        EDocument: Record "E-Document";
    begin
        if not PurchaseLine."Created From Draft E-Doc" then
            exit;

        // The link back to the draft line is authoritative; a line without one (a copied line, or a receipt
        // comment line) has no draft counterpart to correlate against.
        EDocRecordLink.ReadIsolation(IsolationLevel::ReadUncommitted);
        EDocRecordLink.SetLoadFields("E-Document Entry No.", "Source SystemId");
        EDocRecordLink.SetRange("Target Table No.", Database::"Purchase Line");
        EDocRecordLink.SetRange("Target SystemId", PurchaseLine.SystemId);
        EDocRecordLink.SetRange("Source Table No.", Database::"E-Document Purchase Line");
        if not EDocRecordLink.FindFirst() then
            exit;

        EDocument.SetLoadFields("Entry No");
        EDocument.ReadIsolation(IsolationLevel::ReadUncommitted);
        if not EDocument.Get(EDocRecordLink."E-Document Entry No.") then
            exit;

        LogPurchaseDocFieldValidation(EDocument.SystemId, EDocRecordLink."Source SystemId", FieldName);
    end;

    local procedure LogPurchaseDocFieldValidation(EDocumentSystemId: Guid; DraftLineSystemId: Guid; FieldName: Text)
    var
        PurchaseDocChangeTok: Label 'Purchase Document Field Validation', Locked = true;
        PurchaseInvoiceStageTok: Label 'Purchase Invoice', Locked = true;
    begin
        LogFieldValidation('0000VBT', PurchaseDocChangeTok, PurchaseInvoiceStageTok, EDocumentSystemId, DraftLineSystemId, FieldName);
    end;

    #endregion

    #region Release events
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Sales Document", 'OnBeforeReleaseSalesDoc', '', false, false)]
    local procedure OnBeforeReleaseSalesDoc(var SalesHeader: Record "Sales Header"; PreviewMode: Boolean; var IsHandled: Boolean; SkipCheckReleaseRestrictions: Boolean)
    begin
        EDocumentProcessing.RunEDocumentCheck(SalesHeader, EDocumentProcessingPhase::Release);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Purchase Document", 'OnBeforeReleasePurchaseDoc', '', false, false)]
    local procedure OnBeforeReleasePurchaseDoc(var PurchaseHeader: Record "Purchase Header"; PreviewMode: Boolean; var SkipCheckReleaseRestrictions: Boolean; var IsHandled: Boolean)
    begin
        EDocumentProcessing.RunEDocumentCheck(PurchaseHeader, EDocumentProcessingPhase::Release);
    end;

    // Manual release only, so the reopen-and-release cycles in posting and warehouse flows are never blocked.
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Purchase Document", 'OnBeforeManualReleasePurchaseDoc', '', false, false)]
    local procedure OnBeforeManualReleasePurchaseDoc(var PurchaseHeader: Record "Purchase Header"; PreviewMode: Boolean)
    var
        ConfirmDialogMgt: Codeunit "Confirm Management";
    begin
        if PreviewMode then
            exit;

        if PurchaseHeader."Document Type" <> PurchaseHeader."Document Type"::Order then
            exit;

        if PurchaseHeader.Status in [PurchaseHeader.Status::Released, PurchaseHeader.Status::"Pending Approval"] then
            exit;

        if not OrderWasSentElectronically(PurchaseHeader) then
            exit;

        if not GuiAllowed() then
            Error(ResendOrderNotConfirmedErr);

        if not ConfirmDialogMgt.GetResponse(ResendOrderQst, false) then
            Error('');
    end;

    local procedure OrderWasSentElectronically(PurchaseHeader: Record "Purchase Header"): Boolean
    var
        EDocument: Record "E-Document";
        EDocumentLog: Record "E-Document Log";
    begin
        EDocument.SetLoadFields("Entry No");
        EDocument.SetRange("Document Record ID", PurchaseHeader.RecordId());
        EDocument.SetRange(Direction, EDocument.Direction::Outgoing);
        if not EDocument.FindSet() then
            exit(false);

        EDocumentLog.SetFilter(Status, '%1|%2|%3|%4',
            Enum::"E-Document Service Status"::Exported,
            Enum::"E-Document Service Status"::Sent,
            Enum::"E-Document Service Status"::"Pending Response",
            Enum::"E-Document Service Status"::Approved);
        repeat
            EDocumentLog.SetRange("E-Doc. Entry No", EDocument."Entry No");
            if not EDocumentLog.IsEmpty() then
                exit(true);
        until EDocument.Next() = 0;

        exit(false);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Service Document", 'OnBeforeReleaseServiceDoc', '', false, false)]
    local procedure OnBeforeReleaseServiceDoc(var ServiceHeader: Record "Service Header");
    begin
        EDocumentProcessing.RunEDocumentCheck(ServiceHeader, EDocumentProcessingPhase::Release);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Purchase Document", 'OnAfterReleasePurchaseDoc', '', false, false)]
    local procedure OnAfterReleasePurchaseDoc(var PurchaseHeader: Record "Purchase Header"; PreviewMode: Boolean; var LinesWereModified: Boolean; SkipWhseRequestOperations: Boolean)
    var
        DocumentSendingProfile: Record "Document Sending Profile";
        EDocumentHelper: Codeunit "E-Document Helper";
        SourceDocumentHeader: RecordRef;
    begin
        if PreviewMode then
            exit;

        if PurchaseHeader."Document Type" <> PurchaseHeader."Document Type"::Order then
            exit;

        SourceDocumentHeader.GetTable(PurchaseHeader);
        if not EDocumentHelper.IsElectronicDocument(SourceDocumentHeader, DocumentSendingProfile) then
            exit;

        CreateEDocumentFromPostedDocument(SourceDocumentHeader, DocumentSendingProfile, Enum::"E-Document Type"::"Purchase Order", true);
    end;
    #endregion Release events

    #region Posting check events
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", 'OnAfterCheckAndUpdate', '', false, false)]
    local procedure OnAfterCheckAndUpdateSales(var SalesHeader: Record "Sales Header"; CommitIsSuppressed: Boolean; PreviewMode: Boolean)
    begin
        EDocumentProcessing.RunEDocumentCheck(SalesHeader, EDocumentProcessingPhase::Post);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", 'OnAfterCheckAndUpdate', '', false, false)]
    local procedure OnAfterCheckAndUpdatePurch(var PurchaseHeader: Record "Purchase Header"; CommitIsSuppressed: Boolean; PreviewMode: Boolean)
    begin
        EDocumentProcessing.RunEDocumentCheck(PurchaseHeader, EDocumentProcessingPhase::Post);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Service-Post", 'OnAfterInitialize', '', false, false)]
    local procedure OnAfterInitializeService(var ServiceHeader: Record "Service Header"; var ServiceLine: Record "Service Line")
    begin
        EDocumentProcessing.RunEDocumentCheck(ServiceHeader, EDocumentProcessingPhase::Post);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"FinChrgMemo-Issue", 'OnBeforeIssueFinChargeMemo', '', false, false)]
    local procedure OnBeforeIssueFinChargeMemo(var FinChargeMemoHeader: Record "Finance Charge Memo Header")
    begin
        EDocumentProcessing.RunEDocumentCheck(FinChargeMemoHeader, EDocumentProcessingPhase::Post);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Reminder-Issue", 'OnBeforeIssueReminder', '', false, false)]
    local procedure OnBeforeIssueReminder(var ReminderHeader: Record "Reminder Header"; var ReplacePostingDate: Boolean; var PostingDate: Date; var IsHandled: Boolean; var IssuedReminderHeader: Record "Issued Reminder Header")
    begin
        EDocumentProcessing.RunEDocumentCheck(ReminderHeader, EDocumentProcessingPhase::Post);
    end;
    #endregion Posting check events

    #region After posting events
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", OnAfterPostSalesDoc, '', false, false)]
    local procedure OnAfterPostSalesDoc(var SalesHeader: Record "Sales Header"; var GenJnlPostLine: Codeunit "Gen. Jnl.-Post Line"; SalesShptHdrNo: Code[20]; RetRcpHdrNo: Code[20]; SalesInvHdrNo: Code[20]; SalesCrMemoHdrNo: Code[20]; CommitIsSuppressed: Boolean; InvtPickPutaway: Boolean; var CustLedgerEntry: Record "Cust. Ledger Entry"; WhseShip: Boolean; WhseReceiv: Boolean; PreviewMode: Boolean)
    var
        SalesInvHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesShipmentHeader: Record "Sales Shipment Header";
        DocumentSendingProfile: Record "Document Sending Profile";
    begin

        if not AllowCreateEDocument(CommitIsSuppressed, InvtPickPutaway, PreviewMode, 'Sales-Post') then
            exit;

        if (SalesInvHdrNo = '') and (SalesCrMemoHdrNo = '') and (SalesShptHdrNo = '') then
            exit;
        if not EDocumentProcessing.GetDocSendingProfileForCust(SalesHeader."Bill-to Customer No.", DocumentSendingProfile) then
            exit;

        if SalesInvHdrNo <> '' then begin
            if SalesInvHeader.Get(SalesInvHdrNo) then
                CreateEDocumentFromPostedDocument(SalesInvHeader, DocumentSendingProfile, Enum::"E-Document Type"::"Sales Invoice");
        end else
            if SalesCrMemoHeader.Get(SalesCrMemoHdrNo) then
                CreateEDocumentFromPostedDocument(SalesCrMemoHeader, DocumentSendingProfile, Enum::"E-Document Type"::"Sales Credit Memo");

        if SalesShptHdrNo <> '' then
            if SalesShipmentHeader.Get(SalesShptHdrNo) then
                CreateEDocumentFromPostedDocument(SalesShipmentHeader, DocumentSendingProfile, Enum::"E-Document Type"::"Sales Shipment");
    end;


    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnAfterPostPurchaseDoc, '', false, false)]
    local procedure OnAfterPostPurchaseDoc(var PurchaseHeader: Record "Purchase Header"; var GenJnlPostLine: Codeunit "Gen. Jnl.-Post Line"; PurchRcpHdrNo: Code[20]; RetShptHdrNo: Code[20]; PurchInvHdrNo: Code[20]; PurchCrMemoHdrNo: Code[20]; CommitIsSupressed: Boolean)
    var
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchCrMemoHdr: Record "Purch. Cr. Memo Hdr.";
    begin
        if (PurchInvHdrNo = '') and (PurchCrMemoHdrNo = '') then
            exit;
        if PurchInvHdrNo <> '' then begin
            if PurchInvHeader.Get(PurchInvHdrNo) then begin
                PointEDocumentToPostedDocument(PurchaseHeader, PurchInvHeader, PurchInvHdrNo, Enum::"E-Document Type"::"Purchase Invoice", PurchInvHeader."Posting Date");
                if IsEligibleForSelfBilling(PurchInvHeader) then
                    CreateSelfBilledEDocument(CommitIsSupressed, PurchInvHeader, Enum::"E-Document Type"::"Self-Billed Purchase Invoice");
            end;
        end else
            if PurchCrMemoHdr.Get(PurchCrMemoHdrNo) then begin
                PointEDocumentToPostedDocument(PurchaseHeader, PurchCrMemoHdr, PurchCrMemoHdrNo, Enum::"E-Document Type"::"Purchase Credit Memo", PurchCrMemoHdr."Posting Date");
                if IsEligibleForSelfBilling(PurchCrMemoHdr) then
                    CreateSelfBilledEDocument(CommitIsSupressed, PurchCrMemoHdr, Enum::"E-Document Type"::"Self-Billed Purch. Cr. Memo");
            end;
    end;

    local procedure CreateSelfBilledEDocument(CommitIsSupressed: Boolean; PostedRecord: Variant; DocumentType: Enum "E-Document Type")
    var
        DocumentSendingProfile: Record "Document Sending Profile";
        RecRef: RecordRef;
    begin
        if not AllowCreateEDocument(CommitIsSupressed, false, false, 'Purch.-Post') then
            exit;

        RecRef.GetTable(PostedRecord);
        DocumentSendingProfile := EDocumentProcessing.GetDocSendingProfileForDocRef(RecRef);
        CreateEDocumentFromPostedDocument(PostedRecord, DocumentSendingProfile, DocumentType);
    end;

    /// <summary>
    /// Self-billing eligibility gate: the posted invoice is a self-billing invoice and both participant IDs
    /// are present. Shared by the posting subscriber and the manual "Create E-Document" page action's Enabled guard.
    /// </summary>
    /// <param name="PurchInvHeader">The posted purchase invoice to check.</param>
    procedure IsEligibleForSelfBilling(PurchInvHeader: Record "Purch. Inv. Header"): Boolean
    begin
        if not PurchInvHeader."Self-Billing Invoice" then
            exit(false);
        exit(HasSelfBillingParticipants(PurchInvHeader."Buy-from Vendor No."));
    end;

    /// <summary>
    /// Self-billing eligibility gate: the posted credit memo is applied to a self-billing invoice and both participant
    /// IDs are present. Shared by the posting subscriber and the manual "Create E-Document" page action's Enabled guard.
    /// </summary>
    /// <param name="PurchCrMemoHdr">The posted purchase credit memo to check.</param>
    procedure IsEligibleForSelfBilling(PurchCrMemoHdr: Record "Purch. Cr. Memo Hdr."): Boolean
    begin
        if not EDocumentProcessing.IsSelfBilledCreditMemo(PurchCrMemoHdr) then
            exit(false);
        exit(HasSelfBillingParticipants(PurchCrMemoHdr."Buy-from Vendor No."));
    end;

    local procedure HasSelfBillingParticipants(VendorNo: Code[20]): Boolean
    var
        ServiceParticipant: Codeunit "Service Participant";
    begin
        if VendorNo = '' then
            exit(false);
        if ServiceParticipant.GetParticipantIdCount(Enum::"E-Document Source Type"::Vendor, VendorNo) = 0 then
            exit(false);
        if ServiceParticipant.GetParticipantIdCount(Enum::"E-Document Source Type"::Company, '') = 0 then
            exit(false);
        exit(true);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"TransferOrder-Post Shipment", OnAfterTransferOrderPostShipment, '', false, false)]
    local procedure CreateEDocumentFromPostedTransferShipment(var TransferHeader: Record "Transfer Header"; CommitIsSuppressed: Boolean; PreviewMode: Boolean; var TransferShipmentHeader: Record "Transfer Shipment Header"; InvtPickPutaway: Boolean)
    var
        DocumentSendingProfile: Record "Document Sending Profile";
    begin
        if not AllowCreateEDocument(CommitIsSuppressed, InvtPickPutaway, PreviewMode, 'TransferOrder-Post Shipment') then
            exit;

        if TransferShipmentHeader."No." = '' then
            exit;

        if not EDocumentProcessing.GetDocSendingProfileForTransferShipment(DocumentSendingProfile, TransferShipmentHeader."Transfer-to Code") then
            exit;

        CreateEDocumentFromPostedDocument(TransferShipmentHeader, DocumentSendingProfile, Enum::"E-Document Type"::"Transfer Shipment");
    end;
    #endregion After posting events

    #region Warehouse completion — deferred E-Document creation
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Whse.-Activity-Post", OnAfterPostWhseActivityCompleted, '', false, false)]
    local procedure OnAfterPostWhseActivityCompleted(WhseActivHeader: Record "Warehouse Activity Header"; var PurchaseHeader: Record "Purchase Header"; var SalesHeader: Record "Sales Header"; var TransferHeader: Record "Transfer Header"; SuppressCommit: Boolean; IsPreview: Boolean)
    var
        SalesShipmentHeader: Record "Sales Shipment Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TransferShipmentHeader: Record "Transfer Shipment Header";
        DocumentSendingProfile: Record "Document Sending Profile";
    begin
        // For Inventory Pick flows, E-Documents are created here instead of inline in the posting
        // subscribers, because this event fires after all posting work completes (including
        // PostRelatedInboundTransfer) — so the full transaction is already persisted.
        // Other activity types (Put-away, Movement) are not affected.

        if WhseActivHeader.Type <> WhseActivHeader.Type::"Invt. Pick" then
            exit;
        if not AllowCreateEDocument(SuppressCommit, false, IsPreview, 'Whse.-Activity-Post') then
            exit;

        // Sales Shipment
        if SalesHeader."Last Shipping No." <> '' then
            if SalesShipmentHeader.Get(SalesHeader."Last Shipping No.") then
                if EDocumentProcessing.GetDocSendingProfileForCust(SalesHeader."Bill-to Customer No.", DocumentSendingProfile) then
                    CreateEDocumentFromPostedDocument(SalesShipmentHeader, DocumentSendingProfile, Enum::"E-Document Type"::"Sales Shipment");

        // Sales Invoice (Ship+Invoice scenario)
        if SalesHeader."Last Posting No." <> '' then
            if SalesInvoiceHeader.Get(SalesHeader."Last Posting No.") then
                if EDocumentProcessing.GetDocSendingProfileForCust(SalesHeader."Bill-to Customer No.", DocumentSendingProfile) then
                    CreateEDocumentFromPostedDocument(SalesInvoiceHeader, DocumentSendingProfile, Enum::"E-Document Type"::"Sales Invoice");

        // Transfer Shipment
        if TransferHeader."Last Shipment No." <> '' then
            if TransferShipmentHeader.Get(TransferHeader."Last Shipment No.") then
                if EDocumentProcessing.GetDocSendingProfileForTransferShipment(DocumentSendingProfile, TransferShipmentHeader."Transfer-to Code") then
                    CreateEDocumentFromPostedDocument(TransferShipmentHeader, DocumentSendingProfile, Enum::"E-Document Type"::"Transfer Shipment");
    end;
    #endregion Warehouse completion

    [EventSubscriber(ObjectType::Table, Database::"Purchases & Payables Setup", OnAfterShouldDocumentTotalAmountsBeChecked, '', false, false)]
    local procedure OnShouldDocumentTotalAmountsBeChecked(PurchaseHeader: Record "Purchase Header"; var ShouldDocumentTotalAmountsBeChecked: Boolean)
    var
        EDocument: Record "E-Document";
    begin
        if ShouldDocumentTotalAmountsBeChecked then
            exit;
        EDocument.SetRange(SystemId, PurchaseHeader."E-Document Link");
        if EDocument.FindFirst() then
            ShouldDocumentTotalAmountsBeChecked := EDocument.GetEDocumentService()."Verify Purch. Total Amounts";
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchases & Payables Setup", OnCanDocumentTotalAmountsBeEditable, '', false, false)]
    local procedure OnCanDocumentTotalAmountsBeEditable(PurchaseHeader: Record "Purchase Header"; var CanDocumentTotalAmountsBeEdited: Boolean)
    var
        EDocument: Record "E-Document";
    begin
        if not CanDocumentTotalAmountsBeEdited then
            exit;
        if not EDocument.GetBySystemId(PurchaseHeader."E-Document Link") then
            exit;
        CanDocumentTotalAmountsBeEdited := not EDocument.IsSourceDocumentStructured();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Service-Post", OnAfterPostServiceDoc, '', false, false)]
    local procedure OnAfterPostServiceDoc(var ServiceHeader: Record "Service Header"; ServShipmentNo: Code[20]; ServInvoiceNo: Code[20]; ServCrMemoNo: Code[20]; var ServDocumentsMgt: Codeunit "Serv-Documents Mgt."; CommitIsSuppressed: Boolean; PassedShip: Boolean; PassedConsume: Boolean; PassedInvoice: Boolean; WhseShip: Boolean)
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        ServiceCrMemoHdr: Record "Service Cr.Memo Header";
        DocumentSendingProfile: Record "Document Sending Profile";
    begin
        if not AllowCreateEDocument(CommitIsSuppressed, false, false, 'Service-Post') then
            exit;

        if (ServInvoiceNo = '') and (ServCrMemoNo = '') then
            exit;

        if not EDocumentProcessing.GetDocSendingProfileForCust(ServiceHeader."Bill-to Customer No.", DocumentSendingProfile) then
            exit;

        if ServInvoiceNo <> '' then begin
            if ServiceInvoiceHeader.Get(ServInvoiceNo) then
                CreateEDocumentFromPostedDocument(ServiceInvoiceHeader, DocumentSendingProfile, Enum::"E-Document Type"::"Service Invoice");
        end else
            if ServiceCrMemoHdr.Get(ServCrMemoNo) then
                CreateEDocumentFromPostedDocument(ServiceCrMemoHdr, DocumentSendingProfile, Enum::"E-Document Type"::"Service Credit Memo");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"FinChrgMemo-Issue", 'OnAfterIssueFinChargeMemo', '', false, false)]
    local procedure OnAfterIssueFinChargeMemo(var FinChargeMemoHeader: Record "Finance Charge Memo Header"; IssuedFinChargeMemoNo: Code[20])
    var
        IssuedFinChrgMemoHeader: Record "Issued Fin. Charge Memo Header";
        DocumentSendingProfile: Record "Document Sending Profile";
    begin
        if not EDocumentProcessing.GetDocSendingProfileForCust(FinChargeMemoHeader."Customer No.", DocumentSendingProfile) then
            exit;

        if IssuedFinChargeMemoNo = '' then
            exit;
        if IssuedFinChrgMemoHeader.Get(IssuedFinChargeMemoNo) then
            CreateEDocumentFromPostedDocument(IssuedFinChrgMemoHeader, DocumentSendingProfile, Enum::"E-Document Type"::"Issued Finance Charge Memo");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Reminder-Issue", 'OnAfterIssueReminder', '', false, false)]
    local procedure OnAfterIssueReminder(var ReminderHeader: Record "Reminder Header"; IssuedReminderNo: Code[20]; var GenJnlPostLine: Codeunit "Gen. Jnl.-Post Line")
    var
        IssuedReminderHeader: Record "Issued Reminder Header";
        DocumentSendingProfile: Record "Document Sending Profile";
    begin
        if not EDocumentProcessing.GetDocSendingProfileForCust(ReminderHeader."Customer No.", DocumentSendingProfile) then
            exit;

        if IssuedReminderNo = '' then
            exit;
        if IssuedReminderHeader.Get(IssuedReminderNo) then
            CreateEDocumentFromPostedDocument(IssuedReminderHeader, DocumentSendingProfile, Enum::"E-Document Type"::"Issued Reminder");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Document Sending Profile", OnCheckElectronicSendingEnabled, '', false, false)]
    local procedure OnCheckElectronicSendingEnabled(Sender: Record "Document Sending Profile"; var ExchServiceEnabled: Boolean)
    begin
        // If document sending profile is Extended E-Document Service Flow, then this document sending profile is using "3rd party exchange service, aka E-Documents" 
        if Sender."Electronic Document" = Sender."Electronic Document"::"Extended E-Document Service Flow" then
            ExchServiceEnabled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Gen. Jnl.-Post Line", 'OnAfterPostGLAcc', '', false, false)]
    local procedure OnAfterPostGLAcc(var GenJnlLine: Record "Gen. Journal Line"; var TempGLEntryBuf: Record "G/L Entry" temporary; var NextEntryNo: BigInteger; var NextTransactionNo: BigInteger; Balancing: Boolean; var GLEntry: Record "G/L Entry"; VATPostingSetup: Record "VAT Posting Setup")
    var
        EDocument: Record "E-Document";
    begin
        if not IsNullGuid(GenJnlLine.SystemId) then begin
            EDocument.SetRange("Journal Line System ID", GenJnlLine.SystemId);
            EDocument.SetFilter("Document Type", '<>%1', EDocument."Document Type"::"Remittance Advice");
            if EDocument.FindFirst() then begin
                EDocument.Validate("Document Record ID", GLEntry.RecordId);
                EDocument."Document No." := GLEntry."Document No.";
                EDocument."Document Type" := EDocument."Document Type"::"G/L Entry";
                EDocument."Posting Date" := GLEntry."Posting Date";
                EDocument.Modify();
            end;
        end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Gen. Jnl.-Post Line", 'OnAfterVendLedgEntryInsert', '', false, false)]
    local procedure OnAfterVendLedgEntryInsert(var VendorLedgerEntry: Record "Vendor Ledger Entry"; GenJournalLine: Record "Gen. Journal Line"; var DtldLedgEntryInserted: Boolean; PreviewMode: Boolean)
    var
        EDocument: Record "E-Document";
    begin
        if PreviewMode then
            exit;
        if IsNullGuid(GenJournalLine.SystemId) then
            exit;

        EDocument.SetRange("Journal Line System ID", GenJournalLine.SystemId);
        EDocument.SetRange("Document Type", EDocument."Document Type"::"Remittance Advice");
        if EDocument.FindFirst() then begin
            EDocument.Validate("Document Record ID", VendorLedgerEntry.RecordId);
            EDocument."Document No." := VendorLedgerEntry."Document No.";
            EDocument."Posting Date" := VendorLedgerEntry."Posting Date";
            EDocument.Modify();
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Gen. Journal Line", 'OnAfterDeleteEvent', '', false, false)]
    local procedure OnAfterDeleteEventGenJournalLine(var Rec: Record "Gen. Journal Line"; RunTrigger: Boolean)
    var
        EDocument: Record "E-Document";
        EDocumentService: Record "E-Document Service";
        EDocumentServiceStatus: Record "E-Document Service Status";
    begin
        if Rec.IsTemporary then
            exit;

        EDocument.SetRange("Journal Line System ID", Rec.SystemId);
        EDocument.SetRange("Document Type", EDocument."Document Type"::"Remittance Advice");
        if not EDocument.FindFirst() then
            exit;

        // If the E-Document was already re-pointed to the posted Vendor Ledger Entry (by
        // OnAfterVendLedgEntryInsert above), it is no longer tied to this journal line's lifecycle.
        if EDocument."Document Record ID".TableNo <> Database::"Gen. Journal Line" then
            exit;

        EDocumentServiceStatus.SetRange("E-Document Entry No", EDocument."Entry No");
        if EDocumentServiceStatus.FindSet() then
            repeat
                EDocumentService.Get(EDocumentServiceStatus."E-Document Service Code");
                EDocumentProcessing.ModifyServiceStatus(EDocument, EDocumentService, Enum::"E-Document Service Status"::"Canceled");
            until EDocumentServiceStatus.Next() = 0;

        EDocumentProcessing.ModifyEDocumentStatus(EDocument);

        // The journal line no longer exists — clear the now-dangling reference so the
        // E-Document doesn't point at a deleted record.
        Clear(EDocument."Document Record ID");
        EDocument.Modify();
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchase Header", 'OnBeforeOnDelete', '', false, false)]
    local procedure OnBeforeOnDeletePurchaseHeader(var PurchaseHeader: Record "Purchase Header"; var IsHandled: Boolean)
    var
        EDocument: Record "E-Document";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        EDocImport: Codeunit "E-Doc. Import";
        ConfirmDialogMgt: Codeunit "Confirm Management";
    begin
        if IsNullGuid(PurchaseHeader."E-Document Link") then
            exit;

        if not EDocument.GetBySystemId(PurchaseHeader."E-Document Link") then
            exit;
        if not ConfirmDialogMgt.GetResponseOrDefault(StrSubstNo(DeleteDocumentQst, EDocument."Entry No")) then
            Error('');

        TempEDocImportParameters."Step to Run / Desired Status" := TempEDocImportParameters."Step to Run / Desired Status"::"Desired E-Document Status";
        TempEDocImportParameters."Desired E-Document Status" := "Import E-Doc. Proc. Status"::"Draft Ready";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);

        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Header", 'OnDeleteOnBeforeArchiveSalesDocument', '', false, false)]
    local procedure OnDeleteOnBeforeArchiveSalesDocumentSalesHeader(var SalesHeader: Record "Sales Header")
    var
        EDocument: Record "E-Document";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        EDocImport: Codeunit "E-Doc. Import";
        ConfirmDialogMgt: Codeunit "Confirm Management";
    begin
        if IsNullGuid(SalesHeader."E-Document Link") then
            exit;

        if not EDocument.GetBySystemId(SalesHeader."E-Document Link") then
            exit;
        if not ConfirmDialogMgt.GetResponseOrDefault(StrSubstNo(DeleteDocumentQst, EDocument."Entry No")) then
            Error('');

        TempEDocImportParameters."Step to Run / Desired Status" := TempEDocImportParameters."Step to Run / Desired Status"::"Desired E-Document Status";
        TempEDocImportParameters."Desired E-Document Status" := "Import E-Doc. Proc. Status"::"Draft Ready";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);

        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Data Classification Eval. Data", 'OnCreateEvaluationDataOnAfterClassifyTablesToNormal', '', false, false)]
    local procedure ClassifyDataSensitivity()
    var
        DataClassificationEvalData: Codeunit "Data Classification Eval. Data";
    begin
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Doc. Service Data Exch. Def.");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Document");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Document Message");
#if not CLEAN28
#pragma warning disable AL0432
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Documents Setup");
#pragma warning restore AL0432
#endif
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Doc. Data Storage");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Document Integration Log");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Document Log");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Doc. Mapping");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Doc. Mapping Log");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Document Header Mapping");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Document Line Mapping");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Document Purchase Header");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Document Purchase Line");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Doc. Imported Line");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Doc. Order Match");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Doc. Service Supported Type");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Document Service");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Document Service Status");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"Service Participant");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Doc. Purchase Line History");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Document Line - Field");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"ED Purchase Line Field Setup");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Doc. PO Matching Setup");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Doc. Vendor Assign. History");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Doc. Record Link");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Document Notification");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Doc. PO Matching Setup");
#if not CLEAN26
#pragma warning disable AL0432
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"EDoc. Purch. Line Field Setup");
#pragma warning restore AL0432
#endif
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Doc Sample Purch. Inv File");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Document Sales Header");
        DataClassificationEvalData.SetTableFieldsToNormal(Database::"E-Document Sales Line");
    end;


    #region Send To Customer - Posted documents

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post and Send", OnBeforeValidateElectronicFormats, '', false, false)]
    local procedure OnBeforeValidateElectronicFormats(DocumentSendingProfile: Record "Document Sending Profile"; var IsHandled: Boolean)
    begin
        // Skip validation if E-Document emailing is selected
        if (DocumentSendingProfile."E-Mail" <> DocumentSendingProfile."E-Mail"::No) then
            if DocumentSendingProfile."E-Mail Attachment" in [DocumentSendingProfile."E-Mail Attachment"::"E-Document",
                                                                DocumentSendingProfile."E-Mail Attachment"::"PDF & E-Document"] then begin
                VerifyCorrectFlowSetupOnProfile(DocumentSendingProfile);
                IsHandled := true;
            end;

        // If the document sending profile is set to use the extended e-document service flow, then skip validation
        if DocumentSendingProfile."Electronic Document" = DocumentSendingProfile."Electronic Document"::"Extended E-Document Service Flow" then
            IsHandled := true;

    end;

    /// <summary>
    /// This event is fired as part of sending when posting. Called after document has been posted.
    /// We subscribe to enable creating an e-document from posted document.
    /// </summary>
    [EventSubscriber(ObjectType::Table, Database::"Document Sending Profile", OnAfterSend, '', false, false)]
    local procedure OnAfterSendEDocument(ReportUsage: Integer; RecordVariant: Variant; DocNo: Code[20]; ToCust: Code[20]; DocName: Text[150]; CustomerFieldNo: Integer; DocumentNoFieldNo: Integer; DocumentSendingProfile: Record "Document Sending Profile")
    var
        EDocument: Record "E-Document";
    begin
        if DocumentSendingProfile."Electronic Document" <> Enum::"Doc. Sending Profile Elec.Doc."::"Extended E-Document Service Flow" then
            exit;
        if DocumentSendingProfile."Electronic Service Flow" = '' then
            exit;

        if not EDocument.IsEDocumentCreatedForRecord(RecordVariant) then
            CreateEDocumentFromPostedDocument(RecordVariant, DocumentSendingProfile);
    end;

    /// <summary>
    /// This event is fired when after emailing has happened, but only in the case that no emailing was sent because of no match for email attachment, do we sent it here. 
    /// For sending E-Document via email as attachment. 
    /// </summary>
    [EventSubscriber(ObjectType::Table, Database::"Document Sending Profile", OnAfterSendToEMail, '', false, false)]
    local procedure OnAfterSendToEMailEDocument(var DocumentSendingProfile: Record "Document Sending Profile"; ReportUsage: Enum "Report Selection Usage"; RecordVariant: Variant; DocNo: Code[20]; DocName: Text[150]; ToCust: Code[20]; DocNoFieldNo: Integer; ShowDialog: Boolean)
    var
        EDocument: Record "E-Document";
    begin
        if DocumentSendingProfile."E-Mail" = DocumentSendingProfile."E-Mail"::"No" then
            exit;

        if not (DocumentSendingProfile."E-Mail Attachment" in [Enum::"Document Sending Profile Attachment Type"::"E-Document",
                                                                Enum::"Document Sending Profile Attachment Type"::"PDF & E-Document"]) then
            exit;

        if not EDocument.IsEDocumentCreatedForRecord(RecordVariant) then
            CreateEDocumentFromPostedDocument(RecordVariant, DocumentSendingProfile);

        EDocumentProcessing.ProcessEDocumentAsEmail(DocumentSendingProfile, ReportUsage, RecordVariant, DocNo, DocName, ToCust, ShowDialog);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Document Sending Profile", OnSendWithReportDistributionManagement, '', false, false)]
    local procedure OnSendWithReportDistributionManagementDisableIfEDocument(var DocumentSendingProfile: Record "Document Sending Profile"; var SendWithReportDistributionManagement: Boolean)
    begin
        if DocumentSendingProfile."Electronic Document" = DocumentSendingProfile."Electronic Document"::"Extended E-Document Service Flow" then
            SendWithReportDistributionManagement := false;
    end;

    #endregion Send To Customer

    #region Send To Vendor

    /// <summary>
    /// This event is fired at the end of sending vendor records through a document sending profile
    /// (print/email/disk). We subscribe to also create the e-document when the chosen profile uses
    /// the Extended E-Document Service Flow - the vendor-side mirror of OnAfterSendEDocument above.
    /// The profile from the event is used as-is (not re-resolved from the vendor) because the user
    /// may have modified it in the Select Sending Options dialog.
    /// </summary>
    [EventSubscriber(ObjectType::Table, Database::"Document Sending Profile", OnAfterSendVendor, '', false, false)]
    local procedure OnAfterSendVendorEDocument(ReportUsage: Integer; RecordVariant: Variant; DocNo: Code[20]; ToVendor: Code[20]; DocName: Text[150]; VendorNoFieldNo: Integer; DocumentNoFieldNo: Integer; DocumentSendingProfile: Record "Document Sending Profile")
    begin
        if DocumentSendingProfile."Electronic Document" <> Enum::"Doc. Sending Profile Elec.Doc."::"Extended E-Document Service Flow" then
            exit;
        if DocumentSendingProfile."Electronic Service Flow" = '' then
            exit;

        // The source record type alone is ambiguous (a Gen. Journal Line maps to "General Journal"
        // elsewhere), so the document type is derived from the report selection usage instead.
        case Enum::"Report Selection Usage".FromInteger(ReportUsage) of
            Enum::"Report Selection Usage"::"V.Remittance":
                CreateRemittanceAdviceFromJournalLines(RecordVariant, DocumentSendingProfile);
            Enum::"Report Selection Usage"::"P.V.Remit.":
                CreateRemittanceAdviceFromPostedPayments(RecordVariant, DocumentSendingProfile);
        end;
    end;

    local procedure CreateRemittanceAdviceFromJournalLines(RecordVariant: Variant; DocumentSendingProfile: Record "Document Sending Profile")
    var
        GenJournalLine, AnchorGenJournalLine : Record "Gen. Journal Line";
        TempProcessedGenJnlLine: Record "Gen. Journal Line" temporary;
        EDocRemittanceAdviceMgt: Codeunit "E-Doc. Remittance Advice Mgt.";
        EDocRemitAdviceExport: Codeunit "E-Doc. Remit. Advice Export";
        RecRef: RecordRef;
    begin
        RecRef.GetTable(RecordVariant);
        if RecRef.Number() <> Database::"Gen. Journal Line" then
            exit;

        // The selection can span multiple payments; create one e-document per payment group,
        // anchored on the group's lowest vendor line.
        if RecRef.FindSet() then
            repeat
                RecRef.SetTable(GenJournalLine);
                if (GenJournalLine."Account Type" = GenJournalLine."Account Type"::Vendor) and (GenJournalLine."Account No." <> '') then
                    if not PaymentGroupProcessed(TempProcessedGenJnlLine, GenJournalLine) then
                        if EDocRemittanceAdviceMgt.FindGroupAnchor(GenJournalLine, AnchorGenJournalLine) then
                            EDocRemitAdviceExport.ExportFromJournalLine(AnchorGenJournalLine, DocumentSendingProfile, false);
            until RecRef.Next() = 0;
    end;

    local procedure PaymentGroupProcessed(var TempProcessedGenJnlLine: Record "Gen. Journal Line" temporary; GenJournalLine: Record "Gen. Journal Line"): Boolean
    begin
        TempProcessedGenJnlLine.Reset();
        TempProcessedGenJnlLine.SetRange("Journal Template Name", GenJournalLine."Journal Template Name");
        TempProcessedGenJnlLine.SetRange("Journal Batch Name", GenJournalLine."Journal Batch Name");
        TempProcessedGenJnlLine.SetRange("Account No.", GenJournalLine."Account No.");
        TempProcessedGenJnlLine.SetRange("Document No.", GenJournalLine."Document No.");
        if not TempProcessedGenJnlLine.IsEmpty() then
            exit(true);

        TempProcessedGenJnlLine := GenJournalLine;
        if TempProcessedGenJnlLine.Insert() then;
        exit(false);
    end;

    local procedure CreateRemittanceAdviceFromPostedPayments(RecordVariant: Variant; DocumentSendingProfile: Record "Document Sending Profile")
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        EDocRemitAdviceExport: Codeunit "E-Doc. Remit. Advice Export";
        RecRef: RecordRef;
        AlreadyExists: Boolean;
        NoOfCreated: Integer;
        NoOfAlreadyExisting: Integer;
    begin
        RecRef.GetTable(RecordVariant);
        if RecRef.Number() <> Database::"Vendor Ledger Entry" then
            exit;

        if RecRef.FindSet() then
            repeat
                RecRef.SetTable(VendorLedgerEntry);
                if EDocRemitAdviceExport.ExportFromPostedPayment(VendorLedgerEntry, DocumentSendingProfile, false, AlreadyExists) then
                    NoOfCreated += 1
                else
                    if AlreadyExists then
                        NoOfAlreadyExisting += 1;
            until RecRef.Next() = 0;

        if not GuiAllowed() then
            exit;
        if NoOfCreated > 0 then
            Message(RemittanceAdviceCreatedMsg, NoOfCreated);
        if NoOfAlreadyExisting > 0 then
            Message(RemittanceAdviceAlreadyExistsMsg, NoOfAlreadyExisting);
    end;

    #endregion Send To Vendor

    local procedure IsEDocumentLinkedToPurchaseDocument(var EDocument: Record "E-Document"; OpenRecord: Variant): Boolean
    var
        PurchaseHeader: Record "Purchase Header";
        OpenSourceDocumentHeader: RecordRef;
    begin
        OpenSourceDocumentHeader.GetTable(OpenRecord);
        if OpenSourceDocumentHeader.Number() <> Database::"Purchase Header" then
            exit(false);

        OpenSourceDocumentHeader.SetTable(PurchaseHeader);
        PurchaseHeader.SetRecFilter();
        if EDocument.GetBySystemId(PurchaseHeader."E-Document Link") then
            exit(true);
    end;

    local procedure RemoveEDocumentLinkFromPurchaseDocument(OpenRecord: Variant)
    var
        PurchaseHeader: Record "Purchase Header";
        OpenSourceDocumentHeader: RecordRef;
        NullGuid: Guid;
    begin
        OpenSourceDocumentHeader.GetTable(OpenRecord);
        if OpenSourceDocumentHeader.Number() <> Database::"Purchase Header" then
            exit;

        OpenSourceDocumentHeader.SetTable(PurchaseHeader);
        PurchaseHeader.SetRecFilter();
        if not PurchaseHeader.IsEmpty() then begin
            PurchaseHeader.Validate("E-Document Link", NullGuid);
            PurchaseHeader.Modify();
        end;
    end;

    local procedure VerifyCorrectFlowSetupOnProfile(DocumentSendingProfile: Record "Document Sending Profile")
    var
        Workflow: Record Workflow;
    begin
        DocumentSendingProfile.TestField("Electronic Document", DocumentSendingProfile."Electronic Document"::"Extended E-Document Service Flow");
        DocumentSendingProfile.Validate("Electronic Service Flow");
        Workflow.SetLoadFields(Enabled);
        Workflow.ReadIsolation(IsolationLevel::ReadUncommitted);
        Workflow.Get(DocumentSendingProfile."Electronic Service Flow");
        Workflow.TestField(Enabled, true);
    end;

    local procedure UpdateToPostedPurchaseEDocument(var EDocument: Record "E-Document"; PostedRecord: Variant; PostedDocumentNo: Code[20]; DocumentType: Enum "E-Document Type"; PostedDocumentPostingDate: Date)
    var
        EDocService: Record "E-Document Service";
        EDocumentLog: Codeunit "E-Document Log";
        EDocLogHelper: Codeunit "E-Document Log Helper";
        EDocIntegrationManagement: Codeunit "E-Doc. Integration Management";
        PostedSourceDocumentHeader: RecordRef;
    begin
        PostedSourceDocumentHeader.GetTable(PostedRecord);
        EDocument.Validate("Document Record ID", PostedSourceDocumentHeader.RecordId);
        EDocument."Document No." := PostedDocumentNo;
        EDocument."Document Type" := DocumentType;
        EDocument."Posting Date" := PostedDocumentPostingDate;
        EDocument.Status := Enum::"E-Document Status"::Processed;
        EDocument.Modify(true);

        EDocIntegrationManagement.RunOnAfterUpdateToPostedPurchaseEDocument(EDocument, PostedRecord, PostedDocumentNo, DocumentType);

        EDocService := EDocumentLog.GetLastServiceFromLog(EDocument);
        EDocLogHelper.InsertLog(EDocument, EDocService, Enum::"E-Document Service Status"::"Imported Document Created");
    end;

    /// <summary>
    /// Creates a new E-Document for the provided posted document if possible.
    /// </summary>
    /// <returns>
    /// true if the E-Document has been created;
    /// otherwise false.
    /// </returns>
    procedure CreateEDocumentFromPostedDocument(PostedRecord: Variant; DocumentSendingProfile: Record "Document Sending Profile"): Boolean
    begin
        exit(CreateEDocumentFromPostedDocument(PostedRecord, DocumentSendingProfile, EDocumentProcessing.GetTypeFromSourceDocument(PostedRecord), false));
    end;

    /// <summary>
    /// Creates a new E-Document of specified type for the provided posted document if possible.
    /// </summary>
    /// <returns>
    /// true if the E-Document has been created;
    /// otherwise false.
    /// </returns>
    procedure CreateEDocumentFromPostedDocument(PostedRecord: Variant; DocumentSendingProfile: Record "Document Sending Profile"; DocumentType: Enum "E-Document Type"): Boolean
    begin
        exit(CreateEDocumentFromPostedDocument(PostedRecord, DocumentSendingProfile, DocumentType, false));
    end;

    /// <summary>
    /// Creates a new E-Document of specified type for the provided posted document if possible.
    /// </summary>
    /// <returns>
    /// true if the E-Document has been created;
    /// otherwise false.
    /// </returns>
    procedure CreateEDocumentFromPostedDocument(PostedRecord: Variant; DocumentSendingProfile: Record "Document Sending Profile"; DocumentType: Enum "E-Document Type"; AllowReExport: Boolean): Boolean
    var
        TypeHelper: Codeunit "Type Helper";
        RecordRef: RecordRef;
        PostedSourceDocumentHeader: RecordRef;
        UnsupportedRecordTypeErr: Label 'Unsupported record %1.', Comment = '%1 - Record Type';
    begin
        if DocumentType = DocumentType::None then begin // Undefined document type is not supported
            TypeHelper.CopyRecVariantToRecRef(PostedRecord, RecordRef);
            Error(UnsupportedRecordTypeErr, RecordRef.Name());
        end;

        PostedSourceDocumentHeader.GetTable(PostedRecord);
        if (DocumentSendingProfile."Electronic Document" <> DocumentSendingProfile."Electronic Document"::"Extended E-Document Service Flow") then
            exit(false);

        exit(EDocExport.CreateEDocument(PostedSourceDocumentHeader, DocumentSendingProfile, DocumentType, AllowReExport));
    end;

    local procedure PointEDocumentToPostedDocument(OpenRecord: Variant; PostedRecord: Variant; PostedDocumentNo: Code[20]; DocumentType: Enum "E-Document Type"; PostedDocumentPostingDate: Date)
    var
        EDocument: Record "E-Document";
    begin
        if IsEDocumentLinkedToPurchaseDocument(EDocument, OpenRecord) then begin
            EDocument.TestField(Direction, Enum::"E-Document Direction"::Incoming);
            UpdateToPostedPurchaseEDocument(EDocument, PostedRecord, PostedDocumentNo, DocumentType, PostedDocumentPostingDate);
            RemoveEDocumentLinkFromPurchaseDocument(OpenRecord);
        end;
    end;

    /// <summary>
    /// Determine whether to allow creating E-Document based on the context of posting.
    /// For Inventory Pick, we want to allow E-Document creation only in the OnAfterPostWhseActivityCompleted event, but not in the Sales-Post event, to avoid creating E-Document before the transaction is fully committed.
    /// For other scenarios, we can create E-Document in the posting event.
    /// </summary>
    local procedure AllowCreateEDocument(CommitIsSuppressed: Boolean; InvtPickPutaway: Boolean; PreviewMode: Boolean; SourceEvent: Text): Boolean
    var
        Telemetry: Codeunit Telemetry;
        TelemetryDimensions: Dictionary of [Text, Text];
        DeferredCreationLbl: Label 'E-Document creation deferred', Locked = true;
    begin
        if not (CommitIsSuppressed or InvtPickPutaway or PreviewMode) then
            exit(true);

        TelemetryDimensions.Add('Source', SourceEvent);
        TelemetryDimensions.Add('PreviewMode', Format(PreviewMode));
        TelemetryDimensions.Add('InvtPickPutaway', Format(InvtPickPutaway));
        TelemetryDimensions.Add('CommitIsSuppressed', Format(CommitIsSuppressed));
        Telemetry.LogMessage('0000SIG', DeferredCreationLbl, Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::All, TelemetryDimensions);
        exit(false);
    end;

    local procedure LogAfterValidate(EDocumentEntryNo: Integer; LineSystemId: Guid; FieldName: Text)
    var
        EDocument: Record "E-Document";
        DraftChangeTok: Label 'Draft Field Validation', Locked = true;
        DraftStageTok: Label 'Draft', Locked = true;
    begin
        EDocument.SetLoadFields("Entry No");
        EDocument.ReadIsolation(IsolationLevel::ReadUncommitted);
        if not EDocument.Get(EDocumentEntryNo) then
            exit;
        LogFieldValidation('0000PYF', DraftChangeTok, DraftStageTok, EDocument.SystemId, LineSystemId, FieldName);
    end;

    local procedure LogFieldValidation(EventId: Text; EventMessage: Text; Stage: Text; EDocumentSystemId: Guid; LineSystemId: Guid; FieldName: Text)
    var
        EDocImpSessionTelemetry: Codeunit "E-Doc. Imp. Session Telemetry";
        Telemetry: Codeunit Telemetry;
        TelemetryDimensions: Dictionary of [Text, Text];
        StageTok: Label 'Stage', Locked = true;
    begin
        if IsNullGuid(EDocumentSystemId) then
            exit;
        TelemetryDimensions.Add('Field', FieldName);
        TelemetryDimensions.Add(StageTok, Stage);
        TelemetryDimensions.Add(EDocImpSessionTelemetry.GetEDocSystemIdTok(), EDocImpSessionTelemetry.CreateSystemIdText(EDocumentSystemId));
        if not IsNullGuid(LineSystemId) then
            TelemetryDimensions.Add(EDocImpSessionTelemetry.GetEDocLineSystemIdTok(), EDocImpSessionTelemetry.CreateSystemIdText(LineSystemId));
        Telemetry.LogMessage(EventId, EventMessage, Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::All, TelemetryDimensions);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Sales Document", 'OnAfterReleaseSalesDoc', '', false, false)]
    local procedure OnAfterReleaseSalesDoc(var SalesHeader: Record "Sales Header"; PreviewMode: Boolean; var LinesWereModified: Boolean; SkipWhseRequestOperations: Boolean)
    var
        EDocument: Record "E-Document";
        EDocMessageMgt: Codeunit "E-Doc. Message Mgt.";
        SalesHeaderRef: RecordRef;
        IResponseProvider: Interface IEDocResponseProvider;
        MessageType: Enum "E-Document Message Type";
    begin
        if PreviewMode then
            exit;
        SalesHeaderRef.GetTable(SalesHeader);
        EDocument.SetRange("Document Record ID", SalesHeaderRef.RecordId);
        EDocument.SetRange(Direction, EDocument.Direction::Incoming);
        if not EDocument.FindLast() then
            exit;
        IResponseProvider := EDocument.GetEDocumentService()."Document Format";
        MessageType := IResponseProvider.GetResponseMessageType(EDocument);
        if MessageType = "E-Document Message Type"::Unknown then
            exit;

        EDocMessageMgt.CreateResponseMessage(EDocument, MessageType, "E-Doc. Response Type"::Accepted);
    end;
}
