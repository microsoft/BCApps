// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument.Formats;

using Microsoft.Bank.BankAccount;
using Microsoft.Bank.DirectDebit;
using Microsoft.eServices.EDocument;
using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.Address;
using Microsoft.Foundation.Attachment;
using Microsoft.Foundation.NoSeries;
using Microsoft.Foundation.UOM;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Sales.Setup;
using System.IO;
using System.Reflection;
using System.Utilities;

codeunit 13925 "Library - E-Doc DE"
{
    Access = Internal;
    EventSubscriberInstance = Manual;

    var
        LibraryERM: Codeunit "Library - ERM";
        LibraryInventory: Codeunit "Library - Inventory";
        LibrarySales: Codeunit "Library - Sales";
        LibraryUtility: Codeunit "Library - Utility";
        CapturedPaymentMeansHeaderRecordId: RecordId;
        CapturedTradeAgreementHeaderRecordId: RecordId;
        CapturedTradeDeliveryValuesHeaderRecordId: RecordId;
        CapturedTradeDeliveryElementHeaderRecordId: RecordId;
        CustomerVATRegNoCheckRecordId: RecordId;
        OverrideZUGFeRDCustomerName: Text[100];
        OverrideZUGFeRDCustomerEmail: Text[250];
        OverrideZUGFeRDExternalDocumentNo: Code[35];
        OverrideZUGFeRDShipToName: Text[100];
        OverrideZUGFeRDShipToCity: Text[30];
        OverrideZUGFeRDActualDeliveryDate: Date;
        AddedZUGFeRDDespatchAdviceID: Text[35];
        DefaultCoarseRoutingTxt: Label '99', Locked = true;
        SEPADirectDebitMeansCodeTok: Label '59', Locked = true;
        CapturedEDocumentServiceCode: Code[20];
        ExcludedAttachmentFileName: Text[250];
        AlwaysIncludeTwoDecimalPlaces: Boolean;
        EDocumentServiceEventCount: Integer;
        OrderReferenceIdToAdd: Text;
        CustomerVATRegNoCheckServiceCode: Code[20];
        CustomerVATRegNoCheckPhase: Enum "E-Document Processing Phase";
        SkipCustomerVATRegNoCheckValue: Boolean;
        CapturedSkipCustomerVATRegNoCheck: Boolean;
        OverridePartyName: Text[100];
        OverrideCustomerName: Text[100];
        OverrideActualDeliveryDate: Date;
        OverrideDeliveryCity: Text[30];
        OverrideOrderReferenceID: Text[35];
        OverrideSalesOrderID: Code[20];
        AddedDeliveryPartyName: Text[100];
        AddedDespatchDocumentID: Text[35];
        AddedContractID: Text[35];
        AddedProjectID: Text[35];
        EmbeddedZUGFeRDXml: Text;
        AddedPdfAttachmentName: Text;
        AddedPdfAttachmentContent: Text;
        PdfPassword: SecretText;
        RAMNamespaceTxt: Label 'urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100', Locked = true;
        CACNamespaceTxt: Label 'urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2', Locked = true;
        CBCNamespaceTxt: Label 'urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2', Locked = true;

    /// <summary>
    /// Configures the customer identifier check override for a matching document, service and processing phase,
    /// and resets the captured skip flag. Bind this codeunit with BindSubscription before validation and unbind afterwards.
    /// </summary>
    /// <param name="HeaderRecordId">The source document header record ID to match.</param>
    /// <param name="ServiceCode">The E-Document Service code to match.</param>
    /// <param name="ProcessingPhase">The E-Document processing phase to match.</param>
    /// <param name="SkipCheck">True to skip the customer identifier check; false to require it.</param>
    procedure SetCustomerVATRegNoCheckOverride(HeaderRecordId: RecordId; ServiceCode: Code[20]; ProcessingPhase: Enum "E-Document Processing Phase"; SkipCheck: Boolean)
    begin
        CustomerVATRegNoCheckRecordId := HeaderRecordId;
        CustomerVATRegNoCheckServiceCode := ServiceCode;
        CustomerVATRegNoCheckPhase := ProcessingPhase;
        SkipCustomerVATRegNoCheckValue := SkipCheck;
        Clear(CapturedSkipCustomerVATRegNoCheck);
    end;

    /// <summary>
    /// Returns the incoming skip flag captured by the last matching customer identifier check event, before the override.
    /// </summary>
    /// <returns>The captured skip flag, or false if no matching event has been captured since configuring the override.</returns>
    procedure GetCapturedSkipCustomerVATRegNoCheck(): Boolean
    begin
        exit(CapturedSkipCustomerVATRegNoCheck);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"XRechnung Format", OnCheckOnBeforeSetSkipCustomerVATRegNoCheck, '', false, false)]
    local procedure OverrideXRechnungCustomerVATRegNoCheck(SourceDocumentHeader: RecordRef; EDocumentService: Record "E-Document Service"; EDocumentProcessingPhase: Enum "E-Document Processing Phase"; var SkipCustomerVATRegNoCheck: Boolean)
    begin
        OverrideCustomerVATRegNoCheck(SourceDocumentHeader, EDocumentService, EDocumentProcessingPhase, SkipCustomerVATRegNoCheck);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"ZUGFeRD Format", OnCheckOnBeforeSetSkipCustomerVATRegNoCheck, '', false, false)]
    local procedure OverrideZUGFeRDCustomerVATRegNoCheck(SourceDocumentHeader: RecordRef; EDocumentService: Record "E-Document Service"; EDocumentProcessingPhase: Enum "E-Document Processing Phase"; var SkipCustomerVATRegNoCheck: Boolean)
    begin
        OverrideCustomerVATRegNoCheck(SourceDocumentHeader, EDocumentService, EDocumentProcessingPhase, SkipCustomerVATRegNoCheck);
    end;

    local procedure OverrideCustomerVATRegNoCheck(SourceDocumentHeader: RecordRef; EDocumentService: Record "E-Document Service"; EDocumentProcessingPhase: Enum "E-Document Processing Phase"; var SkipCustomerVATRegNoCheck: Boolean)
    begin
        if (SourceDocumentHeader.RecordId() = CustomerVATRegNoCheckRecordId) and
           (EDocumentService.Code = CustomerVATRegNoCheckServiceCode) and
           (EDocumentProcessingPhase = CustomerVATRegNoCheckPhase)
        then begin
            CapturedSkipCustomerVATRegNoCheck := SkipCustomerVATRegNoCheck;
            SkipCustomerVATRegNoCheck := SkipCustomerVATRegNoCheckValue;
        end;
    end;

    /// <summary>
    /// Sets the XML that the ZUGFeRD export of a sales invoice embeds into the PDF instead of the ZUGFeRD invoice.
    /// Bind this codeunit with BindSubscription before the export and unbind afterwards.
    /// </summary>
    /// <param name="XmlContent">The XML to embed.</param>
    procedure SetEmbeddedZUGFeRDXml(XmlContent: Text)
    begin
        EmbeddedZUGFeRDXml := XmlContent;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export ZUGFeRD Document", OnCreateXMLOnBeforeSalesInvXmlDocumentWriteToFile, '', false, false)]
    local procedure ReplaceEmbeddedXmlOnCreateXMLOnBeforeSalesInvXmlDocumentWriteToFile(var XMLDoc: XmlDocument)
    begin
        if EmbeddedZUGFeRDXml <> '' then
            XmlDocument.ReadFrom(EmbeddedZUGFeRDXml, XMLDoc);
    end;

    /// <summary>
    /// Sets a file that report "ZUGFeRD Custom Sales Invoice" embeds into the PDF before the ZUGFeRD invoice.
    /// Bind this codeunit with BindSubscription before printing and unbind afterwards.
    /// </summary>
    /// <param name="AttachmentName">The name of the embedded file.</param>
    /// <param name="AttachmentContent">The content of the embedded file.</param>
    procedure SetAddedPdfAttachment(AttachmentName: Text; AttachmentContent: Text)
    begin
        AddedPdfAttachmentName := AttachmentName;
        AddedPdfAttachmentContent := AttachmentContent;
    end;

    /// <summary>
    /// Sets the password that report "ZUGFeRD Custom Sales Invoice" protects the PDF with.
    /// Bind this codeunit with BindSubscription before printing and unbind afterwards.
    /// </summary>
    /// <param name="NewPdfPassword">The password needed to open the PDF.</param>
    procedure SetPdfPassword(NewPdfPassword: SecretText)
    begin
        PdfPassword := NewPdfPassword;
    end;

    [EventSubscriber(ObjectType::Report, Report::"ZUGFeRD Custom Sales Invoice", OnBeforeAddXMLAttachment, '', false, false)]
    local procedure ChangePdfOnBeforeAddXMLAttachment(var RenderingPayload: JsonObject)
    var
        PDFDocument: Codeunit "PDF Document";
        TempBlob: Codeunit "Temp Blob";
        AttachmentOutStream: OutStream;
    begin
        if (AddedPdfAttachmentName = '') and PdfPassword.IsEmpty() then
            exit;

        PDFDocument.Initialize();
        if AddedPdfAttachmentName <> '' then begin
            TempBlob.CreateOutStream(AttachmentOutStream, TextEncoding::UTF8);
            AttachmentOutStream.WriteText(AddedPdfAttachmentContent);
            PDFDocument.AddAttachment(AddedPdfAttachmentName, Enum::"PDF Attach. Data Relationship"::Supplement, 'text/xml', TempBlob.CreateInStream(), AddedPdfAttachmentName, false);
        end;
        if not PdfPassword.IsEmpty() then
            PDFDocument.ProtectDocument(PdfPassword, PdfPassword);
        RenderingPayload := PDFDocument.ToJson(RenderingPayload);
    end;

    /// <summary>
    /// Resets the OnAfterFindEDocumentService capture state. Bind this codeunit with
    /// BindSubscription before the export and unbind afterwards.
    /// </summary>
    procedure ClearCapturedEDocumentService()
    begin
        Clear(CapturedEDocumentServiceCode);
        Clear(EDocumentServiceEventCount);
    end;

    /// <summary>
    /// Returns the Code of the E-Document Service carried by the last OnAfterFindEDocumentService event.
    /// </summary>
    /// <returns>The Code of the E-Document Service carried by the last captured event.</returns>
    procedure GetCapturedEDocumentServiceCode(): Code[20]
    begin
        exit(CapturedEDocumentServiceCode);
    end;

    /// <summary>
    /// Returns how many times OnAfterFindEDocumentService was raised while bound.
    /// </summary>
    /// <returns>The number of OnAfterFindEDocumentService events captured while the subscriber was bound.</returns>
    procedure GetEDocumentServiceEventCount(): Integer
    begin
        exit(EDocumentServiceEventCount);
    end;

#if not CLEAN30
#pragma warning disable AL0432
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export XRechnung Document", 'OnAfterFindEDocumentService', '', false, false)]
    local procedure CaptureXRechnungOnAfterFindEDocumentService(var EDocumentService: Record "E-Document Service"; EDocumentFormat: Code[20])
    begin
        CapturedEDocumentServiceCode := EDocumentService.Code;
        EDocumentServiceEventCount += 1;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export ZUGFeRD Document", 'OnAfterFindEDocumentService', '', false, false)]
    local procedure CaptureZUGFeRDOnAfterFindEDocumentService(var EDocumentService: Record "E-Document Service")
    begin
        CapturedEDocumentServiceCode := EDocumentService.Code;
        EDocumentServiceEventCount += 1;
    end;
#pragma warning restore AL0432
#endif

    /// <summary>
    /// Returns the record ID of the header carried by the last payment means event of the XRechnung or
    /// ZUGFeRD export. Bind this codeunit with BindSubscription before the export and unbind afterwards.
    /// </summary>
    /// <returns>The record ID of the header carried by the last captured payment means event.</returns>
    procedure GetCapturedPaymentMeansHeaderRecordId(): RecordId
    begin
        exit(CapturedPaymentMeansHeaderRecordId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export XRechnung Document", OnInsertPaymentMeansOnBeforeAddToRoot, '', false, false)]
    local procedure CaptureXRechnungOnInsertPaymentMeansOnBeforeAddToRoot(var PaymentMeansElement: XmlElement; HeaderRecRef: RecordRef)
    begin
        CapturedPaymentMeansHeaderRecordId := HeaderRecRef.RecordId();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export ZUGFeRD Document", OnInsertPaymentMethodOnBeforeAddToRoot, '', false, false)]
    local procedure CaptureZUGFeRDOnInsertPaymentMethodOnBeforeAddToRoot(var PaymentMethodElement: XmlElement; HeaderRecRef: RecordRef)
    begin
        CapturedPaymentMeansHeaderRecordId := HeaderRecRef.RecordId();
    end;

    /// <summary>
    /// Sets the cbc:ID the XRechnung order reference subscribers add to an empty cac:OrderReference element.
    /// Bind this codeunit with BindSubscription before the export and unbind afterwards. A blank value disables it.
    /// </summary>
    /// <param name="NewOrderReferenceId">The value to add as cbc:ID.</param>
    procedure SetOrderReferenceIdToAdd(NewOrderReferenceId: Text)
    begin
        OrderReferenceIdToAdd := NewOrderReferenceId;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export XRechnung Document", OnInsertOrderReferenceOnBeforeInsertSalesInvoiceElement, '', false, false)]
    local procedure AddIdOnInsertOrderReferenceOnBeforeInsertSalesInvoiceElement(var SalesInvoiceHeader: Record "Sales Invoice Header"; var OrderReferenceElement: XmlElement)
    begin
        AddOrderReferenceId(OrderReferenceElement);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export XRechnung Document", OnInsertOrderReferenceOnBeforeInsertSalesCrMemoElement, '', false, false)]
    local procedure AddIdOnInsertOrderReferenceOnBeforeInsertSalesCrMemoElement(var SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var OrderReferenceElement: XmlElement)
    begin
        AddOrderReferenceId(OrderReferenceElement);
    end;

    local procedure AddOrderReferenceId(var OrderReferenceElement: XmlElement)
    begin
        if OrderReferenceIdToAdd = '' then
            exit;
        if OrderReferenceElement.HasElements() then
            exit;
        OrderReferenceElement.Add(XmlElement.Create('ID', CBCNamespaceTxt, OrderReferenceIdToAdd));
    end;

    /// <summary>
    /// Makes the bound subscriber exclude document attachments with the given file name from the ZUGFeRD export.
    /// Bind this codeunit with BindSubscription before the export and unbind afterwards.
    /// </summary>
    /// <param name="FileName">The file name, without extension, of the attachments to exclude.</param>
    procedure SetExcludedAttachmentFileName(FileName: Text[250])
    begin
        ExcludedAttachmentFileName := FileName;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export ZUGFeRD Document", OnInsertAttachmentOnAfterSetFilters, '', false, false)]
    local procedure ExcludeZUGFeRDAttachmentOnInsertAttachmentOnAfterSetFilters(TableNo: Integer; DocumentNo: Code[20]; var DocumentAttachment: Record "Document Attachment")
    begin
        if ExcludedAttachmentFileName <> '' then
            DocumentAttachment.SetFilter("File Name", '<>%1', ExcludedAttachmentFileName);
    end;

    /// <summary>
    /// Makes the bound subscriber append a contract reference (BT-12) and a project reference (BT-11) to the ZUGFeRD header trade agreement.
    /// Bind this codeunit with BindSubscription before the export and unbind afterwards.
    /// </summary>
    /// <param name="ContractID">The contract reference to append.</param>
    /// <param name="ProjectID">The project reference to append.</param>
    procedure SetZUGFeRDAddedAgreementReferences(ContractID: Text[35]; ProjectID: Text[35])
    begin
        AddedContractID := ContractID;
        AddedProjectID := ProjectID;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export ZUGFeRD Document", OnAfterInsertApplicableHeaderTradeAgreement, '', false, false)]
    local procedure AddZUGFeRDReferencesOnAfterInsertApplicableHeaderTradeAgreement(var HeaderTradeAgreementElement: XmlElement; HeaderRecordRef: RecordRef)
    var
        ContractReferencedDocumentElement: XmlElement;
        SpecifiedProcuringProjectElement: XmlElement;
    begin
        if AddedContractID <> '' then begin
            ContractReferencedDocumentElement := XmlElement.Create('ContractReferencedDocument', RAMNamespaceTxt);
            ContractReferencedDocumentElement.Add(XmlElement.Create('IssuerAssignedID', RAMNamespaceTxt, AddedContractID));
            HeaderTradeAgreementElement.Add(ContractReferencedDocumentElement);
        end;
        if AddedProjectID <> '' then begin
            SpecifiedProcuringProjectElement := XmlElement.Create('SpecifiedProcuringProject', RAMNamespaceTxt);
            SpecifiedProcuringProjectElement.Add(XmlElement.Create('ID', RAMNamespaceTxt, AddedProjectID));
            SpecifiedProcuringProjectElement.Add(XmlElement.Create('Name', RAMNamespaceTxt, AddedProjectID));
            HeaderTradeAgreementElement.Add(SpecifiedProcuringProjectElement);
        end;
    end;

    /// <summary>
    /// Resets the values that the XRechnung buyer, delivery and order reference subscribers set or add.
    /// Bind this codeunit with BindSubscription before the export and unbind afterwards.
    /// </summary>
    procedure ClearXRechnungOverrides()
    begin
        Clear(OverridePartyName);
        Clear(OverrideCustomerName);
        Clear(OverrideActualDeliveryDate);
        Clear(OverrideDeliveryCity);
        Clear(OverrideOrderReferenceID);
        Clear(OverrideSalesOrderID);
        Clear(AddedDeliveryPartyName);
        Clear(AddedDespatchDocumentID);
    end;

    /// <summary>
    /// Sets the values that the subscribers of the XRechnung buyer, delivery and order reference events pass back to the export.
    /// </summary>
    /// <param name="PartyName">The buyer name (BT-44) to pass back to the export.</param>
    /// <param name="CustomerName">The buyer legal registration name to pass back to the export.</param>
    /// <param name="ActualDeliveryDate">The actual delivery date (BT-72) to pass back to the export.</param>
    /// <param name="DeliveryCity">The deliver-to city (BT-77) to pass back to the export.</param>
    /// <param name="OrderReferenceID">The purchase order reference (BT-13) to pass back to the export.</param>
    /// <param name="SalesOrderID">The sales order reference (BT-14) to pass back to the export.</param>
    procedure SetXRechnungValueOverrides(PartyName: Text[100]; CustomerName: Text[100]; ActualDeliveryDate: Date; DeliveryCity: Text[30]; OrderReferenceID: Text[35]; SalesOrderID: Code[20])
    begin
        OverridePartyName := PartyName;
        OverrideCustomerName := CustomerName;
        OverrideActualDeliveryDate := ActualDeliveryDate;
        OverrideDeliveryCity := DeliveryCity;
        OverrideOrderReferenceID := OrderReferenceID;
        OverrideSalesOrderID := SalesOrderID;
    end;

    /// <summary>
    /// Sets the elements that the subscribers add to the XRechnung delivery (deliver-to party, BT-70)
    /// and after the order reference (despatch advice reference, BT-16).
    /// </summary>
    /// <param name="DeliveryPartyName">The deliver-to party name to add to cac:Delivery.</param>
    /// <param name="DespatchDocumentID">The despatch advice reference to add after cac:OrderReference.</param>
    procedure SetXRechnungAddedElements(DeliveryPartyName: Text[100]; DespatchDocumentID: Text[35])
    begin
        AddedDeliveryPartyName := DeliveryPartyName;
        AddedDespatchDocumentID := DespatchDocumentID;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export XRechnung Document", OnInsertAccountingCustomerPartyOnBeforeCreateSalesInvoiceElement, '', false, false)]
    local procedure OverrideXRechnungOnInsertAccountingCustomerPartyOnBeforeCreateSalesInvoiceElement(var PartyName: Text[100]; var CustomerName: Text[100])
    begin
        OverrideCustomerPartyValues(PartyName, CustomerName);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export XRechnung Document", OnInsertAccountingCustomerPartyOnBeforeCreateSalesCrMemoElement, '', false, false)]
    local procedure OverrideXRechnungOnInsertAccountingCustomerPartyOnBeforeCreateSalesCrMemoElement(var PartyName: Text[100]; var CustomerName: Text[100])
    begin
        OverrideCustomerPartyValues(PartyName, CustomerName);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export XRechnung Document", OnInsertDeliveryOnBeforeCreateSalesInvDeliveryElement, '', false, false)]
    local procedure OverrideXRechnungOnInsertDeliveryOnBeforeCreateSalesInvDeliveryElement(var ActualDeliveryDate: Date; var DeliveryAddress: Record "Standard Address")
    begin
        OverrideDeliveryValues(ActualDeliveryDate, DeliveryAddress);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export XRechnung Document", OnInsertDeliveryOnBeforeCreateSalesCrMemoDeliveryElement, '', false, false)]
    local procedure OverrideXRechnungOnInsertDeliveryOnBeforeCreateSalesCrMemoDeliveryElement(var ActualDeliveryDate: Date; var DeliveryAddress: Record "Standard Address")
    begin
        OverrideDeliveryValues(ActualDeliveryDate, DeliveryAddress);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export XRechnung Document", OnInsertDeliveryOnBeforeAddSalesInvDeliveryElement, '', false, false)]
    local procedure AddXRechnungDeliveryPartyOnBeforeAddSalesInvDeliveryElement(var DeliveryElement: XmlElement)
    begin
        AddDeliveryParty(DeliveryElement);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export XRechnung Document", OnInsertDeliveryOnBeforeAddSalesCrMemoDeliveryElement, '', false, false)]
    local procedure AddXRechnungDeliveryPartyOnBeforeAddSalesCrMemoDeliveryElement(var DeliveryElement: XmlElement)
    begin
        AddDeliveryParty(DeliveryElement);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export XRechnung Document", OnInsertOrderReferenceOnBeforeCreateSalesInvoiceElement, '', false, false)]
    local procedure OverrideXRechnungOnInsertOrderReferenceOnBeforeCreateSalesInvoiceElement(var OrderReferenceID: Text[35]; var SalesOrderID: Code[20])
    begin
        OverrideOrderReferenceValues(OrderReferenceID, SalesOrderID);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export XRechnung Document", OnInsertOrderReferenceOnBeforeCreateSalesCrMemoElement, '', false, false)]
    local procedure OverrideXRechnungOnInsertOrderReferenceOnBeforeCreateSalesCrMemoElement(var OrderReferenceID: Text[35]; var SalesOrderID: Code[20])
    begin
        OverrideOrderReferenceValues(OrderReferenceID, SalesOrderID);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export XRechnung Document", OnInsertOrderReferenceOnAfterInsertSalesInvoiceElement, '', false, false)]
    local procedure AddXRechnungDespatchReferenceOnAfterInsertSalesInvoiceElement(var RootElement: XmlElement)
    begin
        AddDespatchDocumentReference(RootElement);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export XRechnung Document", OnInsertOrderReferenceOnAfterInsertSalesCrMemoElement, '', false, false)]
    local procedure AddXRechnungDespatchReferenceOnAfterInsertSalesCrMemoElement(var RootElement: XmlElement)
    begin
        AddDespatchDocumentReference(RootElement);
    end;

    local procedure OverrideCustomerPartyValues(var PartyName: Text[100]; var CustomerName: Text[100])
    begin
        if OverridePartyName <> '' then
            PartyName := OverridePartyName;
        if OverrideCustomerName <> '' then
            CustomerName := OverrideCustomerName;
    end;

    local procedure OverrideDeliveryValues(var ActualDeliveryDate: Date; var DeliveryAddress: Record "Standard Address")
    begin
        if OverrideActualDeliveryDate <> 0D then
            ActualDeliveryDate := OverrideActualDeliveryDate;
        if OverrideDeliveryCity <> '' then
            DeliveryAddress.City := OverrideDeliveryCity;
    end;

    local procedure OverrideOrderReferenceValues(var OrderReferenceID: Text[35]; var SalesOrderID: Code[20])
    begin
        if OverrideOrderReferenceID <> '' then
            OrderReferenceID := OverrideOrderReferenceID;
        if OverrideSalesOrderID <> '' then
            SalesOrderID := OverrideSalesOrderID;
    end;

    local procedure AddDeliveryParty(var DeliveryElement: XmlElement)
    var
        DeliveryPartyElement: XmlElement;
        PartyNameElement: XmlElement;
    begin
        if AddedDeliveryPartyName = '' then
            exit;
        PartyNameElement := XmlElement.Create('PartyName', CACNamespaceTxt);
        PartyNameElement.Add(XmlElement.Create('Name', CBCNamespaceTxt, AddedDeliveryPartyName));
        DeliveryPartyElement := XmlElement.Create('DeliveryParty', CACNamespaceTxt);
        DeliveryPartyElement.Add(PartyNameElement);
        DeliveryElement.Add(DeliveryPartyElement);
    end;

    local procedure AddDespatchDocumentReference(var RootElement: XmlElement)
    var
        DespatchDocumentReferenceElement: XmlElement;
    begin
        if AddedDespatchDocumentID = '' then
            exit;
        DespatchDocumentReferenceElement := XmlElement.Create('DespatchDocumentReference', CACNamespaceTxt);
        DespatchDocumentReferenceElement.Add(XmlElement.Create('ID', CBCNamespaceTxt, AddedDespatchDocumentID));
        RootElement.Add(DespatchDocumentReferenceElement);
    end;

    /// <summary>
    /// Creates a payment method with the SEPA direct debit payment means code '59'.
    /// </summary>
    /// <returns>The Code of the new payment method.</returns>
    procedure CreateDirectDebitPaymentMethod(): Code[10]
    begin
        exit(CreatePaymentMethodWithMeansCode(SEPADirectDebitMeansCodeTok));
    end;

    /// <summary>
    /// Creates a payment method with the given UNCL4461 payment means code.
    /// </summary>
    /// <param name="PaymentMeansCode">The payment means code to set up on the payment method.</param>
    /// <returns>The Code of the new payment method.</returns>
    procedure CreatePaymentMethodWithMeansCode(PaymentMeansCode: Code[3]): Code[10]
    var
        PaymentMethod: Record "Payment Method";
    begin
        LibraryERM.CreatePaymentMethod(PaymentMethod);
        PaymentMethod.Validate("Payment Means Code", PaymentMeansCode);
        PaymentMethod.Modify(true);
        exit(PaymentMethod.Code);
    end;

    /// <summary>
    /// Creates a customer with a bank account with an IBAN and a SEPA direct debit mandate for it.
    /// </summary>
    /// <param name="SEPADirectDebitMandate">Returns the new mandate.</param>
    /// <param name="CustomerBankAccount">Returns the new customer bank account the mandate refers to.</param>
    /// <param name="PaymentMethodCode">The payment method to set on the customer.</param>
    /// <returns>The No. of the new customer.</returns>
    procedure CreateCustomerWithDirectDebitMandate(var SEPADirectDebitMandate: Record "SEPA Direct Debit Mandate"; var CustomerBankAccount: Record "Customer Bank Account"; PaymentMethodCode: Code[10]): Code[20]
    var
        Customer: Record Customer;
    begin
        LibrarySales.CreateCustomer(Customer);
        exit(AddDirectDebitMandateToCustomer(SEPADirectDebitMandate, CustomerBankAccount, Customer."No.", PaymentMethodCode));
    end;

    /// <summary>
    /// Gives an existing customer a bank account with an IBAN and a SEPA direct debit mandate for it.
    /// Use this when the test needs a customer built by its own suite, for example one with the
    /// address and VAT data a format requires.
    /// </summary>
    /// <param name="SEPADirectDebitMandate">Returns the new mandate.</param>
    /// <param name="CustomerBankAccount">Returns the new customer bank account the mandate refers to.</param>
    /// <param name="CustomerNo">The customer that gets the bank account and the mandate.</param>
    /// <param name="PaymentMethodCode">The payment method to set on the customer.</param>
    /// <returns>The No. of the customer.</returns>
    procedure AddDirectDebitMandateToCustomer(var SEPADirectDebitMandate: Record "SEPA Direct Debit Mandate"; var CustomerBankAccount: Record "Customer Bank Account"; CustomerNo: Code[20]; PaymentMethodCode: Code[10]): Code[20]
    var
        Customer: Record Customer;
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
    begin
        LibraryUtility.UpdateSetupNoSeriesCode(Database::"Sales & Receivables Setup", SalesReceivablesSetup.FieldNo("Direct Debit Mandate Nos."));
        Customer.Get(CustomerNo);
        Customer.Validate("Payment Method Code", PaymentMethodCode);
        Customer.Modify(true);
        LibrarySales.CreateCustomerBankAccount(CustomerBankAccount, Customer."No.");
        CustomerBankAccount.IBAN := LibraryUtility.GenerateMOD97CompliantCode();
        CustomerBankAccount.Modify(true);
        LibrarySales.CreateCustomerMandate(SEPADirectDebitMandate, Customer."No.", CustomerBankAccount.Code, WorkDate(), CalcDate('<1Y>', WorkDate()));
        Customer.Validate("Preferred Bank Account Code", CustomerBankAccount.Code);
        Customer.Modify(true);
        exit(Customer."No.");
    end;

    /// <summary>
    /// Resets the values that the ZUGFeRD trade agreement and trade delivery subscribers set or add, and the headers they captured.
    /// Bind this codeunit with BindSubscription before the export and unbind afterwards.
    /// </summary>
    procedure ClearZUGFeRDOverrides()
    begin
        Clear(CapturedTradeAgreementHeaderRecordId);
        Clear(CapturedTradeDeliveryValuesHeaderRecordId);
        Clear(CapturedTradeDeliveryElementHeaderRecordId);
        Clear(OverrideZUGFeRDCustomerName);
        Clear(OverrideZUGFeRDCustomerEmail);
        Clear(OverrideZUGFeRDExternalDocumentNo);
        Clear(OverrideZUGFeRDShipToName);
        Clear(OverrideZUGFeRDShipToCity);
        Clear(OverrideZUGFeRDActualDeliveryDate);
        Clear(AddedZUGFeRDDespatchAdviceID);
    end;

    /// <summary>
    /// Sets the values that the subscribers of the ZUGFeRD trade agreement and trade delivery events pass back to the export.
    /// </summary>
    /// <param name="CustomerName">The buyer name (BT-44) to pass back to the export.</param>
    /// <param name="ExternalDocumentNo">The purchase order reference (BT-13) to pass back to the export.</param>
    /// <param name="ShipToName">The deliver-to party name (BT-70) to pass back to the export.</param>
    /// <param name="ShipToCity">The deliver-to city (BT-77) to pass back to the export.</param>
    /// <param name="ActualDeliveryDate">The actual delivery date (BT-72) to pass back to the export.</param>
    procedure SetZUGFeRDValueOverrides(CustomerName: Text[100]; ExternalDocumentNo: Code[35]; ShipToName: Text[100]; ShipToCity: Text[30]; ActualDeliveryDate: Date)
    begin
        OverrideZUGFeRDCustomerName := CustomerName;
        OverrideZUGFeRDExternalDocumentNo := ExternalDocumentNo;
        OverrideZUGFeRDShipToName := ShipToName;
        OverrideZUGFeRDShipToCity := ShipToCity;
        OverrideZUGFeRDActualDeliveryDate := ActualDeliveryDate;
    end;

    /// <summary>
    /// Sets the buyer contact e-mail (BT-58) that the subscriber of the ZUGFeRD trade agreement event passes back to the export.
    /// </summary>
    /// <param name="CustomerEmail">The buyer contact e-mail to pass back to the export.</param>
    procedure SetZUGFeRDCustomerEmailOverride(CustomerEmail: Text[250])
    begin
        OverrideZUGFeRDCustomerEmail := CustomerEmail;
    end;

    /// <summary>
    /// Sets the despatch advice reference (BT-16) that the subscriber adds to ram:ApplicableHeaderTradeDelivery of the ZUGFeRD export.
    /// </summary>
    /// <param name="DespatchAdviceID">The despatch advice reference to add as ram:DespatchAdviceReferencedDocument.</param>
    procedure SetZUGFeRDDespatchAdviceID(DespatchAdviceID: Text[35])
    begin
        AddedZUGFeRDDespatchAdviceID := DespatchAdviceID;
    end;

    /// <summary>
    /// Returns the record IDs of the headers carried by the last ZUGFeRD trade agreement and trade delivery events.
    /// </summary>
    /// <param name="TradeAgreementHeaderRecordId">The header carried by OnInsertApplicableHeaderTradeAgreementOnBeforeCreateElement.</param>
    /// <param name="TradeDeliveryValuesHeaderRecordId">The header carried by OnInsertApplicableHeaderTradeDeliveryOnBeforeCreateElement.</param>
    /// <param name="TradeDeliveryElementHeaderRecordId">The header carried by OnInsertApplicableHeaderTradeDeliveryOnBeforeAddToRoot.</param>
    procedure GetCapturedZUGFeRDTradeHeaderRecordIds(var TradeAgreementHeaderRecordId: RecordId; var TradeDeliveryValuesHeaderRecordId: RecordId; var TradeDeliveryElementHeaderRecordId: RecordId)
    begin
        TradeAgreementHeaderRecordId := CapturedTradeAgreementHeaderRecordId;
        TradeDeliveryValuesHeaderRecordId := CapturedTradeDeliveryValuesHeaderRecordId;
        TradeDeliveryElementHeaderRecordId := CapturedTradeDeliveryElementHeaderRecordId;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export ZUGFeRD Document", OnInsertApplicableHeaderTradeAgreementOnBeforeCreateElement, '', false, false)]
    local procedure OverrideZUGFeRDOnInsertApplicableHeaderTradeAgreementOnBeforeCreateElement(HeaderRecordRef: RecordRef; var CustomerName: Text[100]; var CustomerEmail: Text[250]; var ExternalDocumentNo: Code[35])
    begin
        CapturedTradeAgreementHeaderRecordId := HeaderRecordRef.RecordId();
        if OverrideZUGFeRDCustomerName <> '' then
            CustomerName := OverrideZUGFeRDCustomerName;
        if OverrideZUGFeRDCustomerEmail <> '' then
            CustomerEmail := OverrideZUGFeRDCustomerEmail;
        if OverrideZUGFeRDExternalDocumentNo <> '' then
            ExternalDocumentNo := OverrideZUGFeRDExternalDocumentNo;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export ZUGFeRD Document", OnInsertApplicableHeaderTradeDeliveryOnBeforeCreateElement, '', false, false)]
    local procedure OverrideZUGFeRDOnInsertApplicableHeaderTradeDeliveryOnBeforeCreateElement(HeaderRecordRef: RecordRef; var ShipToName: Text[100]; var ShipToAddress: Record "Standard Address"; var ActualDeliveryDate: Date)
    begin
        CapturedTradeDeliveryValuesHeaderRecordId := HeaderRecordRef.RecordId();
        if OverrideZUGFeRDShipToName <> '' then
            ShipToName := OverrideZUGFeRDShipToName;
        if OverrideZUGFeRDShipToCity <> '' then
            ShipToAddress.City := OverrideZUGFeRDShipToCity;
        if OverrideZUGFeRDActualDeliveryDate <> 0D then
            ActualDeliveryDate := OverrideZUGFeRDActualDeliveryDate;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export ZUGFeRD Document", OnInsertApplicableHeaderTradeDeliveryOnBeforeAddToRoot, '', false, false)]
    local procedure AddZUGFeRDDespatchAdviceOnInsertApplicableHeaderTradeDeliveryOnBeforeAddToRoot(var DeliveryElement: XmlElement; HeaderRecordRef: RecordRef)
    var
        DespatchAdviceElement: XmlElement;
    begin
        CapturedTradeDeliveryElementHeaderRecordId := HeaderRecordRef.RecordId();
        if AddedZUGFeRDDespatchAdviceID = '' then
            exit;
        DespatchAdviceElement := XmlElement.Create('DespatchAdviceReferencedDocument', RAMNamespaceTxt);
        DespatchAdviceElement.Add(XmlElement.Create('IssuerAssignedID', RAMNamespaceTxt, AddedZUGFeRDDespatchAdviceID));
        DeliveryElement.Add(DespatchAdviceElement);
    end;

    procedure CreateValidRoutingNo(): Text[50]
    var
        FineRouting: Text[20];
        CheckDigit: Text[2];
    begin
        FineRouting := GenerateAlphanumFineRouting();
        CheckDigit := ComputeCheckDigit(DefaultCoarseRoutingTxt, FineRouting);
        exit(CopyStr(DefaultCoarseRoutingTxt + '-' + FineRouting + '-' + CheckDigit, 1, 50));
    end;

    local procedure GenerateAlphanumFineRouting(): Text[20]
    begin
        // CreateGuid() produces hex chars (0-9, A-F) which are valid alphanumeric fine routing characters
        exit(CopyStr(DelChr(Format(CreateGuid()), '=', '{-}'), 1, 20));
    end;

    local procedure ComputeCheckDigit(CoarseRouting: Text; FineRouting: Text): Text[2]
    var
        NumericString: Text;
        Remainder: Integer;
        CheckDigitValue: Integer;
    begin
        NumericString := ConvertToNumericString(CoarseRouting + FineRouting) + '00';
        Remainder := ComputeMod97(NumericString);
        CheckDigitValue := 98 - Remainder;
        if CheckDigitValue < 10 then
            exit(CopyStr('0' + Format(CheckDigitValue), 1, 2));
        exit(CopyStr(Format(CheckDigitValue), 1, 2));
    end;

    local procedure ConvertToNumericString(Input: Text): Text
    var
        TypeHelper: Codeunit "Type Helper";
        UpperInput: Text;
        Result: Text;
        Ch: Char;
        i: Integer;
    begin
        UpperInput := UpperCase(Input);
        for i := 1 to StrLen(UpperInput) do begin
            Ch := UpperInput[i];
            if TypeHelper.IsLatinLetter(Ch) then
                Result += Format(Ch - 55)
            else
                Result += Format(Ch - 48);
        end;
        exit(Result);
    end;

    local procedure ComputeMod97(NumericString: Text): Integer
    var
        Remainder: Integer;
        DigitValue: Integer;
        i: Integer;
    begin
        Remainder := 0;
        for i := 1 to StrLen(NumericString) do begin
            Evaluate(DigitValue, CopyStr(NumericString, i, 1));
            Remainder := (Remainder * 10 + DigitValue) mod 97;
        end;
        exit(Remainder);
    end;

    /// <summary>
    /// Makes sure that prepayment invoices can be numbered. Must run before the sales order is created, because the order copies the number series.
    /// </summary>
    procedure SetPostedPrepaymentInvoiceNos()
    var
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
    begin
        SalesReceivablesSetup.Get();
        if SalesReceivablesSetup."Posted Prepmt. Inv. Nos." <> '' then
            exit;
        SalesReceivablesSetup.Validate("Posted Prepmt. Inv. Nos.", LibraryERM.CreateNoSeriesCode());
        SalesReceivablesSetup.Modify(true);
    end;

    /// <summary>
    /// Sets whether the XRechnung export writes all amounts with two decimal places.
    /// Bind this codeunit with BindSubscription before exporting and unbind afterwards.
    /// </summary>
    /// <param name="NewAlwaysIncludeTwoDecimalPlaces">True to write all amounts with two decimal places.</param>
    procedure SetAlwaysIncludeTwoDecimalPlaces(NewAlwaysIncludeTwoDecimalPlaces: Boolean)
    begin
        AlwaysIncludeTwoDecimalPlaces := NewAlwaysIncludeTwoDecimalPlaces;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export XRechnung Document", OnInitializeDecimalFormatFlags, '', false, false)]
    local procedure IncludeTwoDecimalPlacesOnInitializeDecimalFormatFlags(var AlwaysIncludeTwoDecimalPlacesForAmountFields: Boolean)
    begin
        if AlwaysIncludeTwoDecimalPlaces then
            AlwaysIncludeTwoDecimalPlacesForAmountFields := true;
    end;

    /// <summary>
    /// Creates a G/L account that can be sold to the customer with the given VAT rate, together with its sales prepayments account.
    /// </summary>
    /// <param name="CustomerNo">The customer to sell to. Its business posting groups are used, so later tests find the same posting setups as before.</param>
    /// <param name="VATRate">The VAT rate of the sale and of its prepayment.</param>
    /// <returns>The number of the G/L account to use on sales lines.</returns>
    procedure CreateSalesAccountWithPrepaymentSetup(CustomerNo: Code[20]; VATRate: Decimal): Code[20]
    var
        Customer: Record Customer;
        GeneralPostingSetup: Record "General Posting Setup";
        GenProductPostingGroup: Record "Gen. Product Posting Group";
        VATPostingSetup: Record "VAT Posting Setup";
        VATProductPostingGroup: Record "VAT Product Posting Group";
    begin
        Customer.Get(CustomerNo);
        LibraryERM.CreateVATProductPostingGroup(VATProductPostingGroup);
        LibraryERM.CreateVATPostingSetup(VATPostingSetup, Customer."VAT Bus. Posting Group", VATProductPostingGroup.Code);
        VATPostingSetup.Validate("VAT Identifier", VATProductPostingGroup.Code);
        VATPostingSetup.Validate("VAT %", VATRate);
        VATPostingSetup.Validate("Sales VAT Account", LibraryERM.CreateGLAccountNo());
        VATPostingSetup.Validate("Tax Category", 'S');
        VATPostingSetup.Modify(true);

        LibraryERM.CreateGenProdPostingGroup(GenProductPostingGroup);
        LibraryERM.CreateGeneralPostingSetup(GeneralPostingSetup, Customer."Gen. Bus. Posting Group", GenProductPostingGroup.Code);
        GeneralPostingSetup.Validate("Sales Account", LibraryERM.CreateGLAccountNo());
        GeneralPostingSetup.Validate("Sales Credit Memo Account", LibraryERM.CreateGLAccountNo());
        GeneralPostingSetup.Validate("Sales Line Disc. Account", LibraryERM.CreateGLAccountNo());
        GeneralPostingSetup.Validate("Sales Inv. Disc. Account", LibraryERM.CreateGLAccountNo());
        GeneralPostingSetup.Validate("Sales Prepayments Account", CreateSalesGLAccount(GeneralPostingSetup, VATPostingSetup));
        GeneralPostingSetup.Modify(true);
        exit(CreateSalesGLAccount(GeneralPostingSetup, VATPostingSetup));
    end;

    local procedure CreateSalesGLAccount(GeneralPostingSetup: Record "General Posting Setup"; VATPostingSetup: Record "VAT Posting Setup"): Code[20]
    var
        GLAccount: Record "G/L Account";
    begin
        LibraryERM.CreateGLAccount(GLAccount);
        LibraryERM.UpdateGLAccountWithPostingSetup(GLAccount, GLAccount."Gen. Posting Type"::Sale, GeneralPostingSetup, VATPostingSetup);
        exit(GLAccount."No.");
    end;

    /// <summary>
    /// Provides a foreign currency with an exchange rate whose code is a valid ISO 4217 code, as the document schemas require.
    /// </summary>
    /// <returns>The code of the currency.</returns>
    procedure CreateForeignCurrencyWithISOCode(): Code[10]
    var
        Currency: Record Currency;
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        GeneralLedgerSetup: Record "General Ledger Setup";
        CurrencyCode: Code[10];
    begin
        CurrencyCode := 'USD';
        GeneralLedgerSetup.Get();
        if GeneralLedgerSetup."LCY Code" = CurrencyCode then
            CurrencyCode := 'EUR';
        if not Currency.Get(CurrencyCode) then begin
            Currency.Init();
            Currency.Validate(Code, CurrencyCode);
            Currency.Insert(true);
        end;
        CurrencyExchangeRate.SetRange("Currency Code", CurrencyCode);
        CurrencyExchangeRate.DeleteAll();
        LibraryERM.CreateExchangeRate(CurrencyCode, WorkDate(), 2, 2);
        exit(CurrencyCode);
    end;

    /// <summary>
    /// Creates a sales line for a G/L account.
    /// </summary>
    /// <param name="SalesHeader">The sales document.</param>
    /// <param name="GLAccountNo">The G/L account to sell.</param>
    /// <param name="Quantity">The quantity of the line.</param>
    /// <param name="UnitPrice">The unit price of the line.</param>
    /// <param name="PrepaymentPct">The prepayment percentage of the line.</param>
    procedure CreateGLAccountSalesLine(SalesHeader: Record "Sales Header"; GLAccountNo: Code[20]; Quantity: Decimal; UnitPrice: Decimal; PrepaymentPct: Decimal)
    var
        SalesLine: Record "Sales Line";
        UnitOfMeasure: Record "Unit of Measure";
    begin
        LibraryInventory.CreateUnitOfMeasureCode(UnitOfMeasure);
        UnitOfMeasure."International Standard Code" := LibraryUtility.GenerateGUID();
        UnitOfMeasure.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::"G/L Account", GLAccountNo, Quantity);
        SalesLine.Validate("Unit of Measure Code", UnitOfMeasure.Code);
        SalesLine.Validate("Unit Price", UnitPrice);
        SalesLine.Validate("Tax Category", 'S');
        SalesLine.Validate("Allow Invoice Disc.", true);
        if SalesLine."Prepayment %" <> PrepaymentPct then
            SalesLine.Validate("Prepayment %", PrepaymentPct);
        SalesLine.Modify(true);
    end;

    /// <summary>
    /// Posts the prepayment invoice of a sales order and then the final invoice, which deducts the prepayment.
    /// </summary>
    /// <param name="SalesHeader">The sales order with a prepayment.</param>
    /// <returns>The number of the posted final invoice.</returns>
    procedure PostPrepaymentAndFinalInvoice(var SalesHeader: Record "Sales Header"): Code[20]
    begin
        ResetSalesPostingNoSeriesDateUsage();
        LibrarySales.PostSalesPrepaymentInvoice(SalesHeader);
        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    /// <summary>
    /// Allows the sales posting number series to be used on any date, because some localizations require chronological numbers.
    /// </summary>
    procedure ResetSalesPostingNoSeriesDateUsage()
    var
        NoSeriesLine: Record "No. Series Line";
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
    begin
        SalesReceivablesSetup.Get();
        NoSeriesLine.SetFilter(
            "Series Code", '%1|%2|%3|%4|%5',
            SalesReceivablesSetup."Posted Shipment Nos.", SalesReceivablesSetup."Posted Invoice Nos.",
            SalesReceivablesSetup."Posted Credit Memo Nos.", SalesReceivablesSetup."Posted Return Receipt Nos.",
            SalesReceivablesSetup."Posted Prepmt. Inv. Nos.");
        NoSeriesLine.ModifyAll("Last Date Used", 0D);
    end;
}
