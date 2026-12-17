// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument.Formats;

using Microsoft.Bank.BankAccount;
using Microsoft.eServices.EDocument;
using Microsoft.eServices.EDocument.IO.Peppol;
using Microsoft.Foundation.Company;
using Microsoft.Peppol.DE;
using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Service.Document;
using Microsoft.Service.History;
using System.IO;
using System.Utilities;

codeunit 13914 "XRechnung Format" implements "E-Document"
{
    InherentEntitlements = X;
    InherentPermissions = X;

    var
        EDocPEPPOLBIS30: Codeunit "EDoc PEPPOL BIS 3.0";
        EDocImportXRechnung: Codeunit "Import XRechnung Document";
        EDocumentDEHelper: Codeunit "E-Document DE Helper";
        DEPaymentMeansHelper: Codeunit "DE Payment Means Helper";

    procedure Check(var SourceDocumentHeader: RecordRef; EDocumentService: Record "E-Document Service"; EDocumentProcessingPhase: Enum "E-Document Processing Phase")
    var
        CompanyInformation: Record "Company Information";
        DEContext: Codeunit "PEPPOL30 DE Context";
        HasRoutingNo: Boolean;
        SkipCustomerVATRegNoCheck: Boolean;
    begin
        OnBeforeCheck(SourceDocumentHeader, EDocumentService, EDocumentProcessingPhase);
        CheckCompanyInfoMandatory(CompanyInformation);
        EDocumentDEHelper.CheckSellerContactMandatory(SourceDocumentHeader);
        CheckBankAccountIBANMandatory(SourceDocumentHeader, CompanyInformation);
        // XRechnung always requires the buyer reference (BT-10, BR-DE-15), regardless of the service setting.
        EDocumentDEHelper.CheckBuyerReferenceMandatory(SourceDocumentHeader);
        // XRechnung requires the buyer electronic address (BT-49, PEPPOL-EN16931-R010). It replaces the Sell-to E-Mail check.
        EDocumentDEHelper.CheckBuyerElectronicAddressMandatory(EDocumentService, SourceDocumentHeader);
        DEPaymentMeansHelper.CheckPaymentDataAvailable(SourceDocumentHeader);
        HasRoutingNo := EDocumentDEHelper.HasRoutingNo(SourceDocumentHeader);
        SkipCustomerVATRegNoCheck := HasRoutingNo;
        OnCheckOnBeforeSetSkipCustomerVATRegNoCheck(SourceDocumentHeader, EDocumentService, EDocumentProcessingPhase, SkipCustomerVATRegNoCheck);
        // Preserve both subscriber overrides, including forcing the legacy check for a routed document.
        if not (HasRoutingNo or SkipCustomerVATRegNoCheck) then
            SkipCustomerVATRegNoCheck := EDocumentDEHelper.CheckBuyerIdentifiers(SourceDocumentHeader);
        DEContext.Start();
        DEContext.SetSkipCustomerVATRegNoCheck(SkipCustomerVATRegNoCheck);
        DEContext.SetSkipSellToEMailCheck(true);
        EDocPEPPOLBIS30.Check(SourceDocumentHeader, EDocumentService, EDocumentProcessingPhase);
        DEContext.Stop();
        OnAfterCheck(SourceDocumentHeader, EDocumentService, EDocumentProcessingPhase);
    end;

    procedure Create(EDocumentService: Record "E-Document Service"; var EDocument: Record "E-Document"; var SourceDocumentHeader: RecordRef; var SourceDocumentLines: RecordRef; var TempBlob: Codeunit "Temp Blob")
    begin
        CreateSourceDocumentBlob(SourceDocumentHeader, TempBlob, EDocumentService);
    end;

    procedure CreateBatch(EDocumentService: Record "E-Document Service"; var EDocuments: Record "E-Document"; var SourceDocumentHeaders: RecordRef; var SourceDocumentsLines: RecordRef; var TempBlob: Codeunit "Temp Blob")
    begin
    end;

    procedure GetBasicInfoFromReceivedDocument(var EDocument: Record "E-Document"; var TempBlob: Codeunit "Temp Blob")
    begin
        EDocImportXRechnung.ParseBasicInfo(EDocument, TempBlob);
    end;

    procedure GetCompleteInfoFromReceivedDocument(var EDocument: Record "E-Document"; var CreatedDocumentHeader: RecordRef; var CreatedDocumentLines: RecordRef; var TempBlob: Codeunit "Temp Blob")
    var
        TempPurchaseHeader: Record "Purchase Header" temporary;
        TempPurchaseLine: Record "Purchase Line" temporary;
    begin
        EDocImportXRechnung.ParseCompleteInfo(EDocument, TempPurchaseHeader, TempPurchaseLine, TempBlob);

        CreatedDocumentHeader.GetTable(TempPurchaseHeader);
        CreatedDocumentLines.GetTable(TempPurchaseLine);
    end;

    local procedure CreateSourceDocumentBlob(DocumentRecordRef: RecordRef; var TempBlob: Codeunit "Temp Blob"; EDocumentService: Record "E-Document Service")
    var
        TempRecordExportBuffer: Record "Record Export Buffer" temporary;
        ExportXRechnungDocument: Codeunit "Export XRechnung Document";
    begin
        TempRecordExportBuffer.RecordID := DocumentRecordRef.RecordId;
        TempRecordExportBuffer."Electronic Document Format" := Format(EDocumentService."Document Format");
        TempRecordExportBuffer.Insert();

        ExportXRechnungDocument.SetEDocumentService(EDocumentService);
        ExportXRechnungDocument.Run(TempRecordExportBuffer);
        if not TempRecordExportBuffer."File Content".HasValue() then
            exit;
        TempBlob.FromRecord(TempRecordExportBuffer, TempRecordExportBuffer.FieldNo("File Content"));
    end;

    /// <summary>
    /// Checks the Company Information data that the electronic document requires.
    /// The E-Mail supplies the seller electronic address (BT-34), which XRechnung requires
    /// (PEPPOL-EN16931-R020). BT-34 is a party level routing address and is always taken from Company
    /// Information, never from the salesperson, so it is independent of the seller contact (BG-6).
    /// </summary>
    local procedure CheckCompanyInfoMandatory(var CompanyInformation: Record "Company Information")
    begin
        CompanyInformation.Get();
        CompanyInformation.TestField("E-Mail");
    end;

    local procedure CheckBankAccountIBANMandatory(SourceDocumentHeader: RecordRef; var CompanyInformation: Record "Company Information")
    var
        BankAccount: Record "Bank Account";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        BankAccountCodeFieldRef: FieldRef;
        CheckBankAccount: Boolean;
        BankAccountCode: Code[20];
        BankAccFieldNo: Integer;
    begin
        if not (SourceDocumentHeader.Number() in
            [Database::"Sales Header",
             Database::"Sales Invoice Header",
             Database::"Sales Cr.Memo Header",
             Database::"Service Header",
             Database::"Service Invoice Header",
             Database::"Service Cr.Memo Header"])
        then
            exit;

        BankAccFieldNo := SalesInvoiceHeader.FieldNo("Company Bank Account Code");
        if SourceDocumentHeader.Number() in [Database::"Service Header", Database::"Service Invoice Header", Database::"Service Cr.Memo Header"] then
            BankAccFieldNo := ServiceInvoiceHeader.FieldNo("Company Bank Account Code");

        BankAccountCodeFieldRef := SourceDocumentHeader.Field(BankAccFieldNo);
        BankAccountCode := BankAccountCodeFieldRef.Value();

        if BankAccountCode <> '' then
            CheckBankAccount := BankAccount.Get(BankAccountCode);

        if CheckBankAccount then
            BankAccount.TestField(IBAN)
        else
            CompanyInformation.TestField(IBAN);
    end;

    [EventSubscriber(ObjectType::Table, Database::"E-Document Service", 'OnAfterValidateEvent', 'Document Format', false, false)]
    local procedure OnAfterValidateDocumentFormat(var Rec: Record "E-Document Service"; var xRec: Record "E-Document Service"; CurrFieldNo: Integer)
    var
        EDocServiceSupportedType: Record "E-Doc. Service Supported Type";
    begin
        if Rec."Document Format" <> Rec."Document Format"::XRechnung then
            exit;

        EDocumentDEHelper.SetDefaultDraftFormat(Rec, xRec."Document Format", Rec."Read into Draft Impl."::XRechnung);

        EDocServiceSupportedType.SetRange("E-Document Service Code", Rec.Code);
        if not EDocServiceSupportedType.IsEmpty() then
            exit;

        EDocServiceSupportedType.Init();
        EDocServiceSupportedType."E-Document Service Code" := Rec.Code;
        EDocServiceSupportedType."Source Document Type" := EDocServiceSupportedType."Source Document Type"::"Sales Invoice";
        EDocServiceSupportedType.Insert();

        EDocServiceSupportedType."Source Document Type" := EDocServiceSupportedType."Source Document Type"::"Sales Credit Memo";
        EDocServiceSupportedType.Insert();

        EDocServiceSupportedType."Source Document Type" := EDocServiceSupportedType."Source Document Type"::"Purchase Invoice";
        EDocServiceSupportedType.Insert();

        EDocServiceSupportedType."Source Document Type" := EDocServiceSupportedType."Source Document Type"::"Purchase Credit Memo";
        EDocServiceSupportedType.Insert();

        EDocServiceSupportedType."Source Document Type" := EDocServiceSupportedType."Source Document Type"::"Service Invoice";
        EDocServiceSupportedType.Insert();

        EDocServiceSupportedType."Source Document Type" := EDocServiceSupportedType."Source Document Type"::"Service Credit Memo";
        EDocServiceSupportedType.Insert();

        EDocServiceSupportedType."Source Document Type" := EDocServiceSupportedType."Source Document Type"::"Service Order";
        EDocServiceSupportedType.Insert();
    end;

#if not CLEAN29
#pragma warning disable AA0228
    [Obsolete('Buyer Reference is resolved automatically via priority chain: Document field > Customer E-Invoice Routing No. > Your Reference.', '29.0')]
    [IntegrationEvent(false, false)]
    local procedure OnBuyerReferenceOnElseCase(var SourceDocumentHeader: RecordRef; EDocumentService: Record "E-Document Service")
    begin
    end;
#pragma warning restore AA0228
#endif

    [IntegrationEvent(false, false)]
    local procedure OnBeforeCheck(var SourceDocumentHeader: RecordRef; EDocumentService: Record "E-Document Service"; EDocumentProcessingPhase: Enum "E-Document Processing Phase")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnCheckOnBeforeSetSkipCustomerVATRegNoCheck(SourceDocumentHeader: RecordRef; EDocumentService: Record "E-Document Service"; EDocumentProcessingPhase: Enum "E-Document Processing Phase"; var SkipCustomerVATRegNoCheck: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterCheck(var SourceDocumentHeader: RecordRef; EDocumentService: Record "E-Document Service"; EDocumentProcessingPhase: Enum "E-Document Processing Phase")
    begin
    end;
}