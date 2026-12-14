// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.EServices.EDocument.Interfactura;

using Microsoft.eServices.EDocument;

pageextension 3364 "EDoc CFDI E-Document Ext" extends "E-Document"
{
    layout
    {
        addlast(ClearanceInfo)
        {
            field(FiscalInvoiceNumberPAC; FiscalInvoiceNumberPAC)
            {
                ApplicationArea = All;
                Caption = 'Fiscal Invoice Number PAC';
                Visible = MXFeatureEnabled;
                Editable = false;
                ToolTip = 'Specifies the UUID assigned by SAT when the CFDI document was stamped (cleared).';
            }
        }
        addafter(ClearanceInfo)
        {
            part(CFDIDataPart; "EDoc CFDI Data Part MX")
            {
                ApplicationArea = All;
                Caption = 'CFDI';
                Visible = CFDIDataVisible and not CartaPorteVisible;
                SubPageLink = "Entry No" = field("Entry No");
            }
            part(CartaPorteDataPart; "EDoc CFDI Data Part MX")
            {
                ApplicationArea = All;
                Caption = 'Carta Porte';
                Visible = CartaPorteVisible;
                SubPageLink = "Entry No" = field("Entry No");
            }
        }
    }

    actions
    {
        addlast(Processing)
        {
            action(EditCFDIData)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Edit CFDI Data';
                ToolTip = 'Edit the CFDI values sent to the PAC. Available until the document is stamped. After editing, recreate and send the e-document.';
                Image = Edit;
                Visible = CFDIDataVisible;
                Enabled = CFDIDataEditable;

                trigger OnAction()
                var
                    EDocument: Record "E-Document";
                begin
                    EDocument.Get(Rec."Entry No");
                    EDocument.SetRecFilter();
                    Page.RunModal(Page::"E-Doc. CFDI Data MX", EDocument);
                    CurrPage.Update(false);
                end;
            }
            action(ViewPaymentOccurrences)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Payment Complement Occurrences';
                ToolTip = 'Shows the CFDI payment complement occurrences linked to this e-document.';
                Image = Payment;
                Visible = IsCFDIDocument;
                RunObject = page "E-Doc. Payment Occurrences MX";
                RunPageLink = "E-Document Entry No." = field("Entry No");
            }
            action(PrintCFDI)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Print CFDI';
                ToolTip = 'Prints the CFDI electronic document as a PDF.';
                Image = Print;
                Visible = IsCFDIDocument;

                trigger OnAction()
                var
                    EDocCFDIPrintMX: Codeunit "EDoc CFDI Print MX";
                begin
                    EDocCFDIPrintMX.PrintCFDI(Rec);
                end;
            }
            action(MarkAsCanceled)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Mark as Canceled';
                ToolTip = 'Manually marks this CFDI document as canceled in Business Central without contacting the PAC. Use this when the document is already canceled in SAT but the status has not been updated here.';
                Image = Cancel;
                Visible = IsCFDIDocument;

                trigger OnAction()
                var
                    EDocumentService: Record "E-Document Service";
                    EDocumentServiceStatus: Record "E-Document Service Status";
                    EDocumentProcessing: Codeunit "E-Document Processing";
                    MXEDocumentTelemetry: Codeunit "MX E-Document Telemetry";
                    EDocumentServices: Page "E-Document Services";
                begin
                    if not Confirm(MarkAsCanceledConfirmQst, false) then
                        exit;

                    EDocumentService.SetFilter(Code, GetLinkedCFDIServiceFilter());
                    case EDocumentService.Count() of
                        0:
                            Error(NoLinkedServiceErr);
                        1:
                            EDocumentService.FindFirst();
                        else begin
                            EDocumentServices.SetTableView(EDocumentService);
                            EDocumentServices.LookupMode := true;
                            if EDocumentServices.RunModal() <> Action::LookupOK then
                                exit;
                            EDocumentServices.GetRecord(EDocumentService);
                        end;
                    end;

                    EDocumentServiceStatus.Get(Rec."Entry No", EDocumentService.Code);
                    if not (EDocumentServiceStatus.Status in [
                        Enum::"E-Document Service Status"::Sent,
                        Enum::"E-Document Service Status"::"Pending Response",
                        Enum::"E-Document Service Status"::"Cancel Error"])
                    then
                        Error(InvalidStatusForMarkAsCanceledErr, EDocumentServiceStatus.Status);

                    EDocumentProcessing.ModifyServiceStatus(Rec, EDocumentService, Enum::"E-Document Service Status"::Canceled);
                    EDocumentProcessing.ModifyEDocumentStatus(Rec);
                    MXEDocumentTelemetry.LogCanceledWithoutPAC(EDocumentKindTok, Rec."Entry No", MarkAsCanceledTok);
                    CurrPage.Update(false);
                end;
            }
        }
    }

    trigger OnOpenPage()
    var
        MXEDocumentFeature: Codeunit "MX E-Document Feature";
    begin
        MXFeatureEnabled := MXEDocumentFeature.IsEnabled();
    end;

    trigger OnAfterGetRecord()
    var
        CFDIWriteBackMX: Codeunit "CFDI Write-Back MX";
        EDocCFDIDataMX: Codeunit "EDoc CFDI Data MX";
    begin
        if Rec.Direction = Rec.Direction::Outgoing then
            FiscalInvoiceNumberPAC := CopyStr(CFDIWriteBackMX.GetUUIDForDocument(Rec."Document Record ID"), 1, MaxStrLen(FiscalInvoiceNumberPAC))
        else
            FiscalInvoiceNumberPAC := CopyStr(Rec."Source Details", 1, MaxStrLen(FiscalInvoiceNumberPAC));

        IsCFDIDocument := (Rec.Direction = Rec.Direction::Outgoing) and (GetLinkedCFDIServiceFilter() <> '''''') and MXFeatureEnabled;
        CFDIDataVisible := IsCFDIDocument and EDocCFDIDataMX.IsSupportedSource(Rec);
        CFDIDataEditable := CFDIDataVisible and (FiscalInvoiceNumberPAC = '');
        CartaPorteVisible := CFDIDataVisible and EDocCFDIDataMX.IsCartaPorte(Rec);
    end;

    local procedure GetLinkedCFDIServiceFilter() ServiceFilter: Text
    var
        EDocumentService: Record "E-Document Service";
        EDocumentServiceStatus: Record "E-Document Service Status";
    begin
        EDocumentServiceStatus.SetRange("E-Document Entry No", Rec."Entry No");
        if EDocumentServiceStatus.FindSet() then
            repeat
                if EDocumentService.Get(EDocumentServiceStatus."E-Document Service Code") then
                    if EDocumentService."Document Format" = EDocumentService."Document Format"::CFDI then begin
                        if ServiceFilter <> '' then
                            ServiceFilter += '|';
                        ServiceFilter += '''' + EDocumentServiceStatus."E-Document Service Code" + '''';
                    end;
            until EDocumentServiceStatus.Next() = 0;
        if ServiceFilter = '' then
            ServiceFilter := '''''';
    end;

    var
        FiscalInvoiceNumberPAC: Text[50];
        IsCFDIDocument: Boolean;
        MXFeatureEnabled: Boolean;
        CFDIDataVisible: Boolean;
        CFDIDataEditable: Boolean;
        CartaPorteVisible: Boolean;
        EDocumentKindTok: Label 'E-Document', Locked = true;
        MarkAsCanceledTok: Label 'Mark as Canceled', Locked = true;
        MarkAsCanceledConfirmQst: Label 'This will mark the document as Canceled in Business Central without contacting the PAC. Only use this if you have confirmed the document is already canceled in SAT. Do you want to continue?';
        NoLinkedServiceErr: Label 'No E-Document service is linked to this document.';
        InvalidStatusForMarkAsCanceledErr: Label 'The document cannot be marked as canceled because it has status %1. Only documents with status Sent, Pending Response, or Cancel Error can be manually marked as canceled.', Comment = '%1 = current service status';
}
