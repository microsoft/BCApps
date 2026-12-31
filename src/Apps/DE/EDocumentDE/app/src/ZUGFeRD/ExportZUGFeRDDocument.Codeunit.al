// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument.Formats;

using Microsoft.Bank.BankAccount;
using Microsoft.Bank.DirectDebit;
using Microsoft.CRM.Team;
using Microsoft.eServices.EDocument;
using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.Address;
using Microsoft.Foundation.Attachment;
using Microsoft.Foundation.Company;
using Microsoft.Foundation.PaymentTerms;
using Microsoft.Foundation.Reporting;
using Microsoft.Foundation.UOM;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Peppol;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Service.History;
using System.IO;
using System.Reflection;
using System.Telemetry;
using System.Text;
using System.Utilities;

codeunit 13917 "Export ZUGFeRD Document"
{
    TableNo = "Record Export Buffer";
    InherentEntitlements = X;
    InherentPermissions = X;

    var
        CompanyInformation: Record "Company Information";
        GeneralLedgerSetup: Record "General Ledger Setup";
        EDocumentService: Record "E-Document Service";
        FeatureTelemetry: Codeunit "Feature Telemetry";
        PEPPOLMgt: Codeunit "PEPPOL30";
        PeppolVATHelper: Codeunit "PEPPOL VAT Helper";
        EDocumentDEHelper: Codeunit "E-Document DE Helper";
        EDocItemChargeMapping: Codeunit "E-Doc. Item Charge Mapping";
        DEPaymentMeansHelper: Codeunit "DE Payment Means Helper";
        SourceDocumentRecordRef: RecordRef;
        ItemChargeStructures: Dictionary of [Integer, Integer];
        LineLevelItemChargeAmounts: Dictionary of [Integer, Decimal];
        LineLevelItemChargeLineNos: Dictionary of [Integer, List of [Integer]];
        PrepaidNetAmounts: Dictionary of [Decimal, Decimal];
        PrepaidVATAmounts: Dictionary of [Decimal, Decimal];
        FeatureNameTok: Label 'E-document ZUGFeRD Format', Locked = true;
        StartEventNameTok: Label 'E-document ZUGFeRD export started', Locked = true;
        EndEventNameTok: Label 'E-document ZUGFeRD export completed', Locked = true;
        GLNSchemeIDTok: Label '0088', Locked = true;
        EMailSchemeIDTok: Label 'EM', Locked = true;
        UnitCodeOneTok: Label 'C62', Locked = true;
        AdditionalDocumentTypeCodeTok: Label '916', Locked = true;
        XmlNamespaceRSM: Text;
        XmlNamespaceRAM: Text;
        XmlNamespaceUDT: Text;
        ItemGTINCache: Dictionary of [Code[20], Code[14]];
#if not CLEAN30
        EDocumentServiceProvided: Boolean;
#endif
        DocumentLanguageCode: Code[10];

    trigger OnRun()
    var
        ZUGFeRDReportIntegration: Codeunit "ZUGFeRD Report Integration";
    begin
        BindSubscription(ZUGFeRDReportIntegration);

        ExportSalesDocument(Rec);

        UnbindSubscription(ZUGFeRDReportIntegration);
        ResetProvidedService();
    end;


    /// <summary>
    /// Use this procedure to check if the current report print is for the ZUGFeRD export.
    /// </summary>
    /// <returns>true when the XML should be embedded</returns>
    procedure IsZUGFeRDPrintProcess() Result: Boolean
    begin
        Result := false;
        OnIsZUGFeRDPrintProcess(Result);
    end;

    [InternalEvent(false)]
    local procedure OnIsZUGFeRDPrintProcess(var Result: Boolean)
    begin
    end;

    /// <summary>
    /// Creates a ZUGFeRD XML document from the sales invoice and adds it as an attachment to the rendering payload.
    /// </summary>
    /// <param name="SalesInvoiceHeader">The sales invoice header record to export.</param>
    /// <param name="RenderingPayload">The JSON object to add the XML attachment to.</param>
    procedure CreateAndAddXMLAttachmentToRenderingPayload(var SalesInvoiceHeader: Record "Sales Invoice Header"; var RenderingPayload: JsonObject)
    var
        TempBlob: Codeunit "Temp Blob";
        XmlOutStream: OutStream;
    begin
        TempBlob.CreateOutStream(XmlOutStream, TextEncoding::UTF8);
        CreateXML(SalesInvoiceHeader, XmlOutStream);

        AddXMLAttachmentToRenderingPayload(TempBlob, RenderingPayload);
    end;

    /// <summary>
    /// Creates a ZUGFeRD XML document from the sales credit memo and adds it as an attachment to the rendering payload.
    /// </summary>
    /// <param name="SalesCrMemoHeader">The sales credit memo header record to export.</param>
    /// <param name="RenderingPayload">The JSON object to add the XML attachment to.</param>
    procedure CreateAndAddXMLAttachmentToRenderingPayload(var SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var RenderingPayload: JsonObject)
    var
        TempBlob: Codeunit "Temp Blob";
        XmlOutStream: OutStream;
    begin
        TempBlob.CreateOutStream(XmlOutStream, TextEncoding::UTF8);
        CreateXML(SalesCrMemoHeader, XmlOutStream);

        AddXMLAttachmentToRenderingPayload(TempBlob, RenderingPayload);
    end;

    /// <summary>
    /// Creates a ZUGFeRD XML document from the service invoice and adds it as an attachment to the rendering payload.
    /// </summary>
    /// <param name="ServiceInvoiceHeader">The service invoice header record to export.</param>
    /// <param name="RenderingPayload">The JSON object to add the XML attachment to.</param>
    procedure CreateAndAddXMLAttachmentToRenderingPayload(var ServiceInvoiceHeader: Record "Service Invoice Header"; var RenderingPayload: JsonObject)
    var
        TempBlob: Codeunit "Temp Blob";
        XmlOutStream: OutStream;
    begin
        TempBlob.CreateOutStream(XmlOutStream, TextEncoding::UTF8);
        CreateXML(ServiceInvoiceHeader, XmlOutStream);

        AddXMLAttachmentToRenderingPayload(TempBlob, RenderingPayload);
    end;

    /// <summary>
    /// Creates a ZUGFeRD XML document from the service credit memo and adds it as an attachment to the rendering payload.
    /// </summary>
    /// <param name="ServiceCrMemoHeader">The service credit memo header record to export.</param>
    /// <param name="RenderingPayload">The JSON object to add the XML attachment to.</param>
    procedure CreateAndAddXMLAttachmentToRenderingPayload(var ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var RenderingPayload: JsonObject)
    var
        TempBlob: Codeunit "Temp Blob";
        XmlOutStream: OutStream;
    begin
        TempBlob.CreateOutStream(XmlOutStream, TextEncoding::UTF8);
        CreateXML(ServiceCrMemoHeader, XmlOutStream);

        AddXMLAttachmentToRenderingPayload(TempBlob, RenderingPayload);
    end;

    local procedure AddXMLAttachmentToRenderingPayload(var XmlAttachmentTempBlob: Codeunit "Temp Blob"; var RenderingPayload: JsonObject)
    var
        PDFDocument: Codeunit "PDF Document";
        DataType: Enum "PDF Attach. Data Relationship";
        XmlInStream: InStream;
        Name: Text;
        MimeType: Text;
        Description: Text;
        DescriptionLbl: Label 'This is the e-invoicing xml document';
    begin
        PDFDocument.Initialize();
        Name := 'xrechnung.xml';
        DataType := Enum::"PDF Attach. Data Relationship"::Alternative;
        MimeType := 'text/xml';
        Description := DescriptionLbl;

        XmlAttachmentTempBlob.CreateInStream(XmlInStream, TextEncoding::UTF8);
        PDFDocument.AddAttachment(Name, DataType, MimeType, XmlInStream, Description, true);

        RenderingPayload := PDFDocument.ToJson(RenderingPayload);
    end;

    procedure ExportSalesDocument(var RecordExportBuffer: Record "Record Export Buffer")
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempBlob: Codeunit "Temp Blob";
        FileOutStream: OutStream;
        FileInStream: InStream;
    begin
        FeatureTelemetry.LogUsage('0000EXD', FeatureNameTok, StartEventNameTok);

        case RecordExportBuffer.RecordID.TableNo of
            Database::"Sales Invoice Header":
                begin
                    SalesInvoiceHeader.Get(RecordExportBuffer.RecordID);
                    if not GenerateSalesInvoicePDFAttachment(SalesInvoiceHeader, TempBlob) then
                        exit;
                end;
            Database::"Sales Cr.Memo Header":
                begin
                    SalesCrMemoHeader.Get(RecordExportBuffer.RecordID);
                    if not GenerateSalesCrMemoPDFAttachment(SalesCrMemoHeader, TempBlob) then
                        exit;
                end;
            Database::"Service Invoice Header":
                begin
                    ServiceInvoiceHeader.Get(RecordExportBuffer.RecordID);
                    if not GenerateServiceInvoicePDFAttachment(ServiceInvoiceHeader, TempBlob) then
                        exit;
                end;
            Database::"Service Cr.Memo Header":
                begin
                    ServiceCrMemoHeader.Get(RecordExportBuffer.RecordID);
                    if not GenerateServiceCrMemoPDFAttachment(ServiceCrMemoHeader, TempBlob) then
                        exit;
                end;
        end;
        TempBlob.CreateInStream(FileInStream);
        RecordExportBuffer."File Content".CreateOutStream(FileOutStream, TextEncoding::UTF8);
        CopyStream(FileOutStream, FileInStream);
        RecordExportBuffer.Modify();
        FeatureTelemetry.LogUsage('0000EXE', FeatureNameTok, EndEventNameTok);
    end;

    procedure GenerateSalesInvoicePDFAttachment(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempBlob: Codeunit "Temp Blob"): Boolean
    var
        ReportSelections: Record "Report Selections";
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeGenerateSalesInvoicePDFAttachment(SalesInvoiceHeader, TempBlob, IsHandled);
        if IsHandled then
            exit(TempBlob.HasValue());
        SalesInvoiceHeader.SetRange("No.", SalesInvoiceHeader."No.");
        ReportSelections.GetPdfReportForCust(
            TempBlob, "Report Selection Usage"::"S.Invoice",
            SalesInvoiceHeader, SalesInvoiceHeader."Bill-to Customer No.");
        exit(TempBlob.HasValue());
    end;

    procedure GenerateSalesCrMemoPDFAttachment(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var TempBlob: Codeunit "Temp Blob"): Boolean
    var
        ReportSelections: Record "Report Selections";
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeGenerateSalesCrMemoPDFAttachment(SalesCrMemoHeader, TempBlob, IsHandled);
        if IsHandled then
            exit(TempBlob.HasValue());
        SalesCrMemoHeader.SetRange("No.", SalesCrMemoHeader."No.");
        ReportSelections.GetPdfReportForCust(
            TempBlob, "Report Selection Usage"::"S.Cr.Memo",
            SalesCrMemoHeader, SalesCrMemoHeader."Bill-to Customer No.");
        exit(TempBlob.HasValue());
    end;

    procedure GenerateServiceInvoicePDFAttachment(ServiceInvoiceHeader: Record "Service Invoice Header"; var TempBlob: Codeunit "Temp Blob"): Boolean
    var
        ReportSelections: Record "Report Selections";
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeGenerateServiceInvoicePDFAttachment(ServiceInvoiceHeader, TempBlob, IsHandled);
        if IsHandled then
            exit(TempBlob.HasValue());
        ServiceInvoiceHeader.SetRange("No.", ServiceInvoiceHeader."No.");
        ReportSelections.GetPdfReportForCust(
            TempBlob, "Report Selection Usage"::"SM.Invoice",
            ServiceInvoiceHeader, ServiceInvoiceHeader."Bill-to Customer No.");
        exit(TempBlob.HasValue());
    end;

    procedure GenerateServiceCrMemoPDFAttachment(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var TempBlob: Codeunit "Temp Blob"): Boolean
    var
        ReportSelections: Record "Report Selections";
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeGenerateServiceCrMemoPDFAttachment(ServiceCrMemoHeader, TempBlob, IsHandled);
        if IsHandled then
            exit(TempBlob.HasValue());
        ServiceCrMemoHeader.SetRange("No.", ServiceCrMemoHeader."No.");
        ReportSelections.GetPdfReportForCust(
            TempBlob, "Report Selection Usage"::"SM.Credit Memo",
            ServiceCrMemoHeader, ServiceCrMemoHeader."Bill-to Customer No.");
        exit(TempBlob.HasValue());
    end;

    procedure CreateXML(SalesInvoiceHeader: Record "Sales Invoice Header"; var FileOutstream: Outstream)
    var
        SalesInvLine: Record "Sales Invoice Line";
        Currency: Record Currency;
        CurrencyCode: Code[10];
        RootXMLNode: XmlElement;
        XMLDoc: XmlDocument;
        XMLDocText: Text;
        LineAmounts: Dictionary of [Text, Decimal];
        LineVATAmount: Dictionary of [Decimal, Decimal];
        LineAmount: Dictionary of [Decimal, Decimal];
        LineDiscAmount: Dictionary of [Decimal, Decimal];
    begin
        Clear(ItemGTINCache);
        GetSetups();
#if not CLEAN30
#pragma warning disable AL0432
        FindEDocumentService();
#pragma warning restore AL0432
#endif
        if not DocumentLinesExist(SalesInvoiceHeader, SalesInvLine) then
            exit;

        DocumentLanguageCode := SalesInvoiceHeader."Language Code";
        SourceDocumentRecordRef.Close();
        SourceDocumentRecordRef.GetTable(SalesInvoiceHeader);
        XmlDocument.ReadFrom(GetInvoiceXMLHeader(), XMLDoc);
        XmlDoc.GetRoot(RootXMLNode);

        InitializeNamespaces();
        ClassifyItemCharges(SalesInvoiceHeader, SalesInvLine);
        CurrencyCode := GetCurrencyCode(SalesInvoiceHeader."Currency Code", Currency);
        CalculateLineAmounts(SalesInvoiceHeader, SalesInvLine, Currency, LineAmounts);
        InsertVATAmounts(SalesInvLine, LineVATAmount, LineAmount, LineDiscAmount, SalesInvoiceHeader."Prices Including VAT", Currency);
        InsertHeaderData(RootXMLNode, SalesInvoiceHeader, CurrencyCode);
        InsertTradeTransaction(RootXMLNode, SalesInvoiceHeader, SalesInvLine, CurrencyCode, Currency, LineAmount, LineVATAmount, LineAmounts, LineDiscAmount);
        OnCreateXMLOnBeforeSalesInvXmlDocumentWriteToFile(XMLDoc, SalesInvoiceHeader);
        XMLDoc.WriteTo(XMLDocText);
        FileOutstream.WriteText(XMLDocText);
        Clear(XMLDoc);
        SourceDocumentRecordRef.Close();
    end;

    procedure CreateXML(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var FileOutstream: Outstream)
    var
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        Currency: Record Currency;
        CurrencyCode: Code[10];
        ReferencedInvoiceNo: Text;
        ReferencedInvoiceIssueDate: Text;
        RootXMLNode: XmlElement;
        XMLDoc: XmlDocument;
        XMLDocText: Text;
        LineAmounts: Dictionary of [Text, Decimal];
        LineVATAmount: Dictionary of [Decimal, Decimal];
        LineAmount: Dictionary of [Decimal, Decimal];
        LineDiscAmount: Dictionary of [Decimal, Decimal];
    begin
        Clear(ItemGTINCache);
        GetSetups();
#if not CLEAN30
#pragma warning disable AL0432
        FindEDocumentService();
#pragma warning restore AL0432
#endif
        if not DocumentLinesExist(SalesCrMemoHeader, SalesCrMemoLine) then
            exit;

        DocumentLanguageCode := SalesCrMemoHeader."Language Code";
        SourceDocumentRecordRef.Close();
        SourceDocumentRecordRef.GetTable(SalesCrMemoHeader);
        XmlDocument.ReadFrom(GetInvoiceXMLHeader(), XMLDoc);
        XmlDoc.GetRoot(RootXMLNode);

        InitializeNamespaces();
        ClassifyItemCharges(SalesCrMemoHeader, SalesCrMemoLine);
        CurrencyCode := GetCurrencyCode(SalesCrMemoHeader."Currency Code", Currency);
        CalculateLineAmounts(SalesCrMemoHeader, SalesCrMemoLine, Currency, LineAmounts);
        InsertVATAmounts(SalesCrMemoLine, LineVATAmount, LineAmount, LineDiscAmount, SalesCrMemoHeader."Prices Including VAT", Currency);
        InsertHeaderData(RootXMLNode, SalesCrMemoHeader, CurrencyCode);
        PEPPOLMgt.GetCrMemoBillingReferenceInfo(SalesCrMemoHeader, ReferencedInvoiceNo, ReferencedInvoiceIssueDate);
        InsertTradeTransaction(RootXMLNode, SalesCrMemoHeader, SalesCrMemoLine, CurrencyCode, Currency, LineAmount, LineVATAmount, LineAmounts, LineDiscAmount, ReferencedInvoiceNo);
        OnCreateXMLOnBeforeSalesCrMemoXmlDocumentWriteToFile(XMLDoc, SalesCrMemoHeader);
        XMLDoc.WriteTo(XMLDocText);
        FileOutstream.WriteText(XMLDocText);
        Clear(XMLDoc);
        SourceDocumentRecordRef.Close();
    end;

    procedure CreateXML(ServiceInvoiceHeader: Record "Service Invoice Header"; var FileOutstream: Outstream)
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ServiceInvoiceLine: Record "Service Invoice Line";
        TempSalesInvLine: Record "Sales Invoice Line" temporary;
        Currency: Record Currency;
        CurrencyCode: Code[10];
        RootXMLNode: XmlElement;
        XMLDoc: XmlDocument;
        XMLDocText: Text;
        LineAmounts: Dictionary of [Text, Decimal];
        LineVATAmount: Dictionary of [Decimal, Decimal];
        LineAmount: Dictionary of [Decimal, Decimal];
        LineDiscAmount: Dictionary of [Decimal, Decimal];
    begin
        Clear(ItemGTINCache);
        GetSetups();
#if not CLEAN30
#pragma warning disable AL0432
        FindEDocumentService();
#pragma warning restore AL0432
#endif
        ClearItemChargeClassification();
        TransferToSalesInvoiceHeader(ServiceInvoiceHeader, SalesInvoiceHeader);
        SalesInvoiceHeader."Company Bank Account Code" := ServiceInvoiceHeader."Company Bank Account Code";
        ServiceInvoiceLine.SetRange("Document No.", ServiceInvoiceHeader."No.");
        if ServiceInvoiceLine.FindSet() then
            repeat
                TransferToSalesInvoiceLine(ServiceInvoiceLine, TempSalesInvLine);
                TempSalesInvLine.Insert();
            until ServiceInvoiceLine.Next() = 0;
        if not DocumentLinesExist(SalesInvoiceHeader, TempSalesInvLine) then
            exit;

        DocumentLanguageCode := SalesInvoiceHeader."Language Code";
        SourceDocumentRecordRef.Close();
        SourceDocumentRecordRef.GetTable(ServiceInvoiceHeader);
        XmlDocument.ReadFrom(GetInvoiceXMLHeader(), XMLDoc);
        XmlDoc.GetRoot(RootXMLNode);

        InitializeNamespaces();
        CurrencyCode := GetCurrencyCode(SalesInvoiceHeader."Currency Code", Currency);
        CalculateLineAmounts(SalesInvoiceHeader, TempSalesInvLine, Currency, LineAmounts);
        InsertVATAmounts(TempSalesInvLine, LineVATAmount, LineAmount, LineDiscAmount, SalesInvoiceHeader."Prices Including VAT", Currency);
        InsertHeaderData(RootXMLNode, SalesInvoiceHeader, CurrencyCode);
        InsertTradeTransaction(RootXMLNode, SalesInvoiceHeader, TempSalesInvLine, CurrencyCode, Currency, LineAmount, LineVATAmount, LineAmounts, LineDiscAmount);
        OnCreateXMLOnBeforeSalesInvXmlDocumentWriteToFile(XMLDoc, SalesInvoiceHeader);
        XMLDoc.WriteTo(XMLDocText);
        FileOutstream.WriteText(XMLDocText);
        Clear(XMLDoc);
        SourceDocumentRecordRef.Close();
    end;

    procedure CreateXML(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var FileOutstream: Outstream)
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempSalesCrMemoLine: Record "Sales Cr.Memo Line" temporary;
        ServiceCrMemoLine: Record "Service Cr.Memo Line";
        Currency: Record Currency;
        ProcessedDocType: Option Sale,Service;
        CurrencyCode: Code[10];
        ReferencedInvoiceNo: Text;
        ReferencedInvoiceIssueDate: Text;
        RootXMLNode: XmlElement;
        XMLDoc: XmlDocument;
        XMLDocText: Text;
        LineAmounts: Dictionary of [Text, Decimal];
        LineVATAmount: Dictionary of [Decimal, Decimal];
        LineAmount: Dictionary of [Decimal, Decimal];
        LineDiscAmount: Dictionary of [Decimal, Decimal];
    begin
        Clear(ItemGTINCache);
        GetSetups();
#if not CLEAN30
#pragma warning disable AL0432
        FindEDocumentService();
#pragma warning restore AL0432
#endif
        ClearItemChargeClassification();
        TransferToSalesCrMemoHeader(ServiceCrMemoHeader, SalesCrMemoHeader);
        SalesCrMemoHeader."Company Bank Account Code" := ServiceCrMemoHeader."Company Bank Account Code";
        ServiceCrMemoLine.SetRange("Document No.", ServiceCrMemoHeader."No.");
        if ServiceCrMemoLine.FindSet() then
            repeat
                TransferToSalesCrMemoLine(ServiceCrMemoLine, TempSalesCrMemoLine);
                TempSalesCrMemoLine.Insert();
            until ServiceCrMemoLine.Next() = 0;
        if not DocumentLinesExist(SalesCrMemoHeader, TempSalesCrMemoLine) then
            exit;

        DocumentLanguageCode := SalesCrMemoHeader."Language Code";
        SourceDocumentRecordRef.Close();
        SourceDocumentRecordRef.GetTable(ServiceCrMemoHeader);
        XmlDocument.ReadFrom(GetInvoiceXMLHeader(), XMLDoc);
        XmlDoc.GetRoot(RootXMLNode);

        InitializeNamespaces();
        CurrencyCode := GetCurrencyCode(SalesCrMemoHeader."Currency Code", Currency);
        CalculateLineAmounts(SalesCrMemoHeader, TempSalesCrMemoLine, Currency, LineAmounts);
        InsertVATAmounts(TempSalesCrMemoLine, LineVATAmount, LineAmount, LineDiscAmount, SalesCrMemoHeader."Prices Including VAT", Currency);
        InsertHeaderData(RootXMLNode, SalesCrMemoHeader, CurrencyCode);
        PEPPOLMgt.GetCrMemoBillingReferenceInfo(SalesCrMemoHeader, ReferencedInvoiceNo, ReferencedInvoiceIssueDate, ProcessedDocType::Service);
        InsertTradeTransaction(RootXMLNode, SalesCrMemoHeader, TempSalesCrMemoLine, CurrencyCode, Currency, LineAmount, LineVATAmount, LineAmounts, LineDiscAmount, ReferencedInvoiceNo);
        OnCreateXMLOnBeforeSalesCrMemoXmlDocumentWriteToFile(XMLDoc, SalesCrMemoHeader);
        XMLDoc.WriteTo(XMLDocText);
        FileOutstream.WriteText(XMLDocText);
        Clear(XMLDoc);
        SourceDocumentRecordRef.Close();
    end;

    local procedure DocumentLinesExist(SalesInvoiceHeader: Record "Sales Invoice Header"; var SalesInvLine: Record "Sales Invoice Line"): Boolean
    begin
        SalesInvLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvLine.SetFilter(Type, '<>%1', SalesInvLine.Type::" ");
        SalesInvLine.SetFilter("No.", '<>%1', '');
        SalesInvLine.SetFilter(Quantity, '<>0');
        OnDocumentLinesExistOnAfterFilterSalesInvLine(SalesInvoiceHeader, SalesInvLine);
        EDocumentDEHelper.SeparatePrepaymentLines(SalesInvLine, PrepaidNetAmounts, PrepaidVATAmounts);
        if SalesInvLine.FindSet() then
            exit(true);
        exit(false);
    end;

    local procedure DocumentLinesExist(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var SalesCrMemoLine: Record "Sales Cr.Memo Line"): Boolean
    begin
        SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesCrMemoLine.SetFilter(Type, '<>%1', SalesCrMemoLine.Type::" ");
        SalesCrMemoLine.SetFilter("No.", '<>%1', '');
        SalesCrMemoLine.SetFilter(Quantity, '<>0');
        OnDocumentLinesExistOnAfterFilterSalesCrMemoLine(SalesCrMemoHeader, SalesCrMemoLine);
        EDocumentDEHelper.SeparatePrepaymentLines(SalesCrMemoLine, PrepaidNetAmounts, PrepaidVATAmounts);
        if SalesCrMemoLine.FindSet() then
            exit(true);
        exit(false);
    end;

    local procedure InitializeNamespaces()
    begin
        XmlNamespaceRSM := 'urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100';
        XmlNamespaceRAM := 'urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100';
        XmlNamespaceUDT := 'urn:un:unece:uncefact:data:standard:UnqualifiedDataType:100';
    end;

    local procedure GetInvoiceXMLHeader(): Text
    begin
        exit('<?xml version="1.0" encoding="UTF-8"?>' +
        '<rsm:CrossIndustryInvoice xmlns:rsm="urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100" ' +
        'xmlns:qdt="urn:un:unece:uncefact:data:standard:QualifiedDataType:100" ' +
        'xmlns:ram="urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100" ' +
        'xmlns:xs="http://www.w3.org/2001/XMLSchema" ' +
        'xmlns:udt="urn:un:unece:uncefact:data:standard:UnqualifiedDataType:100" />');
    end;

    local procedure InsertHeaderData(var RootXMLNode: XmlElement; SalesInvoiceHeader: Record "Sales Invoice Header"; CurrencyCode: Code[10])
    var
        ExchangedDocumentContextElement, GuidelineSpecifiedDocumentContextParameterElement, BusinessProcessContextElement, ExchangedDocumentElement, IssueDateTimeElement : XmlElement;
    begin
        ExchangedDocumentContextElement := XmlElement.Create('ExchangedDocumentContext', XmlNamespaceRSM);
        BusinessProcessContextElement := XmlElement.Create('BusinessProcessSpecifiedDocumentContextParameter', XmlNamespaceRAM);
        BusinessProcessContextElement.Add(XmlElement.Create('ID', XmlNamespaceRAM, 'urn:fdc:peppol.eu:2017:poacc:billing:01:1.0'));
        ExchangedDocumentContextElement.Add(BusinessProcessContextElement);

        GuidelineSpecifiedDocumentContextParameterElement := XmlElement.Create('GuidelineSpecifiedDocumentContextParameter', XmlNamespaceRAM);
        GuidelineSpecifiedDocumentContextParameterElement.Add(XmlElement.Create('ID', XmlNamespaceRAM, 'urn:cen.eu:en16931:2017#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0'));
        ExchangedDocumentContextElement.Add(GuidelineSpecifiedDocumentContextParameterElement);
        RootXMLNode.Add(ExchangedDocumentContextElement);
        ExchangedDocumentElement := XmlElement.Create('ExchangedDocument', XmlNamespaceRSM);
        ExchangedDocumentElement.Add(XmlElement.Create('ID', XmlNamespaceRAM, SalesInvoiceHeader."No."));
        ExchangedDocumentElement.Add(XmlElement.Create('TypeCode', XmlNamespaceRAM, '380')); // Invoice type code

        IssueDateTimeElement := XmlElement.Create('IssueDateTime', XmlNamespaceRAM);
        IssueDateTimeElement.Add(XmlElement.Create('DateTimeString', XmlNamespaceUDT, XmlAttribute.Create('format', '102'), FormatDate(SalesInvoiceHeader."Document Date")));
        ExchangedDocumentElement.Add(IssueDateTimeElement);
        InsertPrepaymentNote(ExchangedDocumentElement, CurrencyCode);
        RootXMLNode.Add(ExchangedDocumentElement);
        OnAfterInsertSalesInvHeaderData(RootXMLNode, SalesInvoiceHeader);
    end;

    local procedure InsertHeaderData(var RootXMLNode: XmlElement; SalesCrMemoHeader: Record "Sales Cr.Memo Header"; CurrencyCode: Code[10])
    var
        ExchangedDocumentContextElement, GuidelineSpecifiedDocumentContextParameterElement, BusinessProcessContextElement, ExchangedDocumentElement, IssueDateTimeElement : XmlElement;
    begin
        ExchangedDocumentContextElement := XmlElement.Create('ExchangedDocumentContext', XmlNamespaceRSM);
        BusinessProcessContextElement := XmlElement.Create('BusinessProcessSpecifiedDocumentContextParameter', XmlNamespaceRAM);
        BusinessProcessContextElement.Add(XmlElement.Create('ID', XmlNamespaceRAM, 'urn:fdc:peppol.eu:2017:poacc:billing:01:1.0'));
        ExchangedDocumentContextElement.Add(BusinessProcessContextElement);

        GuidelineSpecifiedDocumentContextParameterElement := XmlElement.Create('GuidelineSpecifiedDocumentContextParameter', XmlNamespaceRAM);
        GuidelineSpecifiedDocumentContextParameterElement.Add(XmlElement.Create('ID', XmlNamespaceRAM, 'urn:cen.eu:en16931:2017#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0'));
        ExchangedDocumentContextElement.Add(GuidelineSpecifiedDocumentContextParameterElement);
        RootXMLNode.Add(ExchangedDocumentContextElement);
        ExchangedDocumentElement := XmlElement.Create('ExchangedDocument', XmlNamespaceRSM);
        ExchangedDocumentElement.Add(XmlElement.Create('ID', XmlNamespaceRAM, SalesCrMemoHeader."No."));
        ExchangedDocumentElement.Add(XmlElement.Create('TypeCode', XmlNamespaceRAM, '381')); // Credit memo type code

        IssueDateTimeElement := XmlElement.Create('IssueDateTime', XmlNamespaceRAM);
        IssueDateTimeElement.Add(XmlElement.Create('DateTimeString', XmlNamespaceUDT, XmlAttribute.Create('format', '102'), FormatDate(SalesCrMemoHeader."Document Date")));
        ExchangedDocumentElement.Add(IssueDateTimeElement);
        InsertPrepaymentNote(ExchangedDocumentElement, CurrencyCode);
        RootXMLNode.Add(ExchangedDocumentElement);
        OnAfterInsertSalesCrMemoHeaderData(RootXMLNode, SalesCrMemoHeader);
    end;

    local procedure InsertApplicableHeaderTradeAgreement(var RootXMLNode: XmlElement; RecordVariant: Variant)
    var
        Customer: Record Customer;
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        DataTypeManagement: Codeunit "Data Type Management";
        HeaderRecordRef: RecordRef;
        SourceRecordRef: RecordRef;
        HeaderTradeAgreementElement, SellerTradePartyElement, BuyerTradePartyElement, SpecifiedTaxRegistrationElement, IDElement : XmlElement;
        SellerOrderReferencedDocumentElement, BuyerOrderReferencedDocumentElement : XmlElement;
        PostalTradeAddressElement, ContactElement, BuyerLegalOrganizationElement : XmlElement;
        SellerIDAttr, BuyerIDAttr : XmlAttribute;
        DocumentNo: Code[20];
        CustomerNo: Code[20];
        CustomerGLN: Code[13];
        CustomerName: Text[100];
        Address: Text[100];
        Address2: Text[100];
        PostCode: Text[20];
        City: Text[50];
        BillToCountryCode: Code[10];
        VATCountryCode: Code[10];
        VATRegistrationNo: Text[20];
        CustomerRegistrationNo: Text[50];
        YourReference: Text[35];
        Contact: Text[100];
        CustomerEmail: Text[250];
        OriginalCustomerEmail: Text[250];
        BuyerEndpointID: Text;
        BuyerEndpointSchemeID: Text;
        PhoneNumber: Text[30];
        OrderNo: Code[20];
        ExternalDocumentNo: Code[35];
        SellerStreetName: Text;
        SellerAdditionalStreetName: Text;
        SellerCityName: Text;
        SellerContactName: Text;
        SellerEmailAddress: Text;
        SellerPhoneNumber: Text;
        SellerPostalZone: Text;
        SellerCountryCode: Code[10];
        RespCentrCode: Code[10];
    begin
        if not DataTypeManagement.GetRecordRef(RecordVariant, HeaderRecordRef) then
            exit;
        case HeaderRecordRef.Number of
            Database::"Sales Invoice Header":
                begin
                    HeaderRecordRef.SetTable(SalesInvoiceHeader);
                    DocumentNo := SalesInvoiceHeader."No.";
                    CustomerNo := SalesInvoiceHeader."Bill-to Customer No.";
                    CustomerName := SalesInvoiceHeader."Bill-to Name";
                    Address := SalesInvoiceHeader."Bill-to Address";
                    Address2 := SalesInvoiceHeader."Bill-to Address 2";
                    PostCode := SalesInvoiceHeader."Bill-to Post Code";
                    City := SalesInvoiceHeader."Bill-to City";
                    BillToCountryCode := SalesInvoiceHeader."Bill-to Country/Region Code";
                    VATCountryCode := SalesInvoiceHeader."VAT Country/Region Code";
                    VATRegistrationNo := SalesInvoiceHeader."VAT Registration No.";
                    YourReference := SalesInvoiceHeader."Your Reference";
                    Contact := SalesInvoiceHeader."Sell-to Contact";
                    PhoneNumber := SalesInvoiceHeader."Sell-to Phone No.";
                    OrderNo := SalesInvoiceHeader."Order No.";
                    ExternalDocumentNo := SalesInvoiceHeader."External Document No.";
                    RespCentrCode := SalesInvoiceHeader."Responsibility Center";
                    GetSellerContactInfo(SalesInvoiceHeader, SellerContactName, SellerPhoneNumber, SellerEmailAddress);
                end;
            Database::"Sales Cr.Memo Header":
                begin
                    HeaderRecordRef.SetTable(SalesCrMemoHeader);
                    DocumentNo := SalesCrMemoHeader."No.";
                    CustomerNo := SalesCrMemoHeader."Bill-to Customer No.";
                    CustomerName := SalesCrMemoHeader."Bill-to Name";
                    Address := SalesCrMemoHeader."Bill-to Address";
                    Address2 := SalesCrMemoHeader."Bill-to Address 2";
                    PostCode := SalesCrMemoHeader."Bill-to Post Code";
                    City := SalesCrMemoHeader."Bill-to City";
                    BillToCountryCode := SalesCrMemoHeader."Bill-to Country/Region Code";
                    VATCountryCode := SalesCrMemoHeader."VAT Country/Region Code";
                    VATRegistrationNo := SalesCrMemoHeader."VAT Registration No.";
                    YourReference := SalesCrMemoHeader."Your Reference";
                    Contact := SalesCrMemoHeader."Sell-to Contact";
                    PhoneNumber := SalesCrMemoHeader."Sell-to Phone No.";
                    OrderNo := SalesCrMemoHeader."Return Order No.";
                    ExternalDocumentNo := SalesCrMemoHeader."External Document No.";
                    RespCentrCode := SalesCrMemoHeader."Responsibility Center";
                    GetSellerContactInfo(SalesCrMemoHeader, SellerContactName, SellerPhoneNumber, SellerEmailAddress);
                end;
        end;

        GetSellerPostalAddr(RespCentrCode, SellerStreetName, SellerAdditionalStreetName, SellerCityName, SellerPostalZone, SellerCountryCode);
        Customer.SetLoadFields("Use GLN in Electronic Document", GLN, "Registration Number", "Use Reg. No. in E-Document", "VAT Registration No.");
        if Customer.Get(CustomerNo) then begin
            if Customer."Use GLN in Electronic Document" then
                CustomerGLN := Customer.GLN;
            if Customer."Use Reg. No. in E-Document" and (Customer.GLN = '') and (Customer."VAT Registration No." = '') and (Customer."Registration Number" <> '') then
                CustomerRegistrationNo := Customer."Registration Number";
        end;

        // Buyer e-mail (BT-58) and buyer electronic address (BT-49), resolved once for the source document
        EDocumentDEHelper.GetBuyerElectronicAddress(GetBuyerSourceDocument(RecordVariant), EDocumentService, CustomerEmail, BuyerEndpointID, BuyerEndpointSchemeID);
        OriginalCustomerEmail := CustomerEmail;

        if GetSourceDocumentRecordRef(RecordVariant, SourceRecordRef) then
            OnInsertApplicableHeaderTradeAgreementOnBeforeCreateElement(
                SourceRecordRef, CustomerGLN, CustomerRegistrationNo, CustomerName, Address, Address2, PostCode, City, BillToCountryCode,
                VATCountryCode, VATRegistrationNo, Contact, PhoneNumber, CustomerEmail, OrderNo, ExternalDocumentNo);
        SyncBuyerEMailEndpoint(OriginalCustomerEmail, CustomerEmail, BuyerEndpointID, BuyerEndpointSchemeID);
        if VATCountryCode = '' then
            VATCountryCode := BillToCountryCode;

        HeaderTradeAgreementElement := XmlElement.Create('ApplicableHeaderTradeAgreement', XmlNamespaceRAM);
        HeaderTradeAgreementElement.Add(XmlElement.Create('BuyerReference', XmlNamespaceRAM, GetBuyerReference(RecordVariant)));

        // Seller
        SellerTradePartyElement := XmlElement.Create('SellerTradeParty', XmlNamespaceRAM);
        if CompanyInformation."Use GLN in Electronic Document" and (CompanyInformation.GLN <> '') then begin
            SellerIDAttr := XmlAttribute.Create('schemeID', GLNSchemeIDTok);
            SellerTradePartyElement.Add(XmlElement.Create('GlobalID', XmlNamespaceRAM, SellerIDAttr, CompanyInformation.GLN));
        end;
        SellerTradePartyElement.Add(XmlElement.Create('Name', XmlNamespaceRAM, CompanyInformation.Name));

        // Seller Contact
        if SellerPhoneNumber <> '' then begin
            ContactElement := XmlElement.Create('DefinedTradeContact', XmlNamespaceRAM);
            ContactElement.Add(XmlElement.Create('PersonName', XmlNamespaceRAM, SellerContactName));
            ContactElement.Add(XmlElement.Create('TelephoneUniversalCommunication', XmlNamespaceRAM,
                XmlElement.Create('CompleteNumber', XmlNamespaceRAM, SellerPhoneNumber)));
            if SellerEmailAddress <> '' then
                ContactElement.Add(XmlElement.Create('EmailURIUniversalCommunication', XmlNamespaceRAM,
                    XmlElement.Create('URIID', XmlNamespaceRAM, SellerEmailAddress)));
            SellerTradePartyElement.Add(ContactElement);
        end;

        // Seller Address
        PostalTradeAddressElement := XmlElement.Create('PostalTradeAddress', XmlNamespaceRAM);
        PostalTradeAddressElement.Add(XmlElement.Create('PostcodeCode', XmlNamespaceRAM, SellerPostalZone));
        PostalTradeAddressElement.Add(XmlElement.Create('LineOne', XmlNamespaceRAM, SellerStreetName));
        if SellerAdditionalStreetName <> '' then
            PostalTradeAddressElement.Add(XmlElement.Create('LineTwo', XmlNamespaceRAM, SellerAdditionalStreetName));
        PostalTradeAddressElement.Add(XmlElement.Create('CityName', XmlNamespaceRAM, SellerCityName));
        PostalTradeAddressElement.Add(XmlElement.Create('CountryID', XmlNamespaceRAM, GetCountryISOCode(SellerCountryCode)));
        SellerTradePartyElement.Add(PostalTradeAddressElement);

        //Seller E-Mail
        if CompanyInformation."E-Mail" <> '' then
            SellerTradePartyElement.Add(XmlElement.Create('URIUniversalCommunication', XmlNamespaceRAM,
                XmlElement.Create('URIID', XmlNamespaceRAM, XmlAttribute.Create('schemeID', 'EM'), CompanyInformation."E-Mail")));

        if CompanyInformation."VAT Registration No." <> '' then begin
            SellerIDAttr := XmlAttribute.Create('schemeID', 'VA');
            IDElement := XmlElement.Create('ID', XmlNamespaceRAM, SellerIDAttr, GetVATRegistrationNo(CompanyInformation."VAT Registration No.", SellerCountryCode));
            SpecifiedTaxRegistrationElement := XmlElement.Create('SpecifiedTaxRegistration', XmlNamespaceRAM);
            SpecifiedTaxRegistrationElement.Add(IDElement);
            SellerTradePartyElement.Add(SpecifiedTaxRegistrationElement);
        end else
            if CompanyInformation."Use Reg. No. in E-Document" and
               (CompanyInformation.GLN = '') and
               (CompanyInformation."Registration No." <> '')
            then begin
                SellerIDAttr := XmlAttribute.Create('schemeID', 'FC');
                IDElement := XmlElement.Create('ID', XmlNamespaceRAM, SellerIDAttr, CompanyInformation."Registration No.");
                SpecifiedTaxRegistrationElement := XmlElement.Create('SpecifiedTaxRegistration', XmlNamespaceRAM);
                SpecifiedTaxRegistrationElement.Add(IDElement);
                SellerTradePartyElement.Add(SpecifiedTaxRegistrationElement);
            end;
        HeaderTradeAgreementElement.Add(SellerTradePartyElement);

        // Buyer
        BuyerTradePartyElement := XmlElement.Create('BuyerTradeParty', XmlNamespaceRAM);
        if CustomerGLN <> '' then
            BuyerTradePartyElement.Add(XmlElement.Create('GlobalID', XmlNamespaceRAM, XmlAttribute.Create('schemeID', GLNSchemeIDTok), CustomerGLN));
        BuyerTradePartyElement.Add(XmlElement.Create('Name', XmlNamespaceRAM, CustomerName));

        if CustomerRegistrationNo <> '' then begin
            BuyerLegalOrganizationElement := XmlElement.Create('SpecifiedLegalOrganization', XmlNamespaceRAM);
            BuyerLegalOrganizationElement.Add(XmlElement.Create('ID', XmlNamespaceRAM, CustomerRegistrationNo));
            BuyerTradePartyElement.Add(BuyerLegalOrganizationElement);
        end;

        // Buyer Contact
        InsertBuyerContact(BuyerTradePartyElement, Contact, PhoneNumber, CustomerEmail);

        // Buyer Address
        PostalTradeAddressElement := XmlElement.Create('PostalTradeAddress', XmlNamespaceRAM);
        PostalTradeAddressElement.Add(XmlElement.Create('PostcodeCode', XmlNamespaceRAM, PostCode));
        PostalTradeAddressElement.Add(XmlElement.Create('LineOne', XmlNamespaceRAM, Address));
        if Address2 <> '' then
            PostalTradeAddressElement.Add(XmlElement.Create('LineTwo', XmlNamespaceRAM, Address2));
        PostalTradeAddressElement.Add(XmlElement.Create('CityName', XmlNamespaceRAM, City));
        PostalTradeAddressElement.Add(XmlElement.Create('CountryID', XmlNamespaceRAM, GetCountryISOCode(GetCountryRegionCode(BillToCountryCode))));
        BuyerTradePartyElement.Add(PostalTradeAddressElement);

        // Buyer electronic address (BT-49)
        if BuyerEndpointID <> '' then
            BuyerTradePartyElement.Add(XmlElement.Create('URIUniversalCommunication', XmlNamespaceRAM,
                XmlElement.Create('URIID', XmlNamespaceRAM, XmlAttribute.Create('schemeID', BuyerEndpointSchemeID), BuyerEndpointID)));

        if VATRegistrationNo <> '' then begin
            BuyerIDAttr := XmlAttribute.Create('schemeID', 'VA');
            IDElement := XmlElement.Create('ID', XmlNamespaceRAM, BuyerIDAttr, Customer.FormatVATRegistrationNo(VATRegistrationNo, GetCountryRegionCode(VATCountryCode)));
            SpecifiedTaxRegistrationElement := XmlElement.Create('SpecifiedTaxRegistration', XmlNamespaceRAM);
            SpecifiedTaxRegistrationElement.Add(IDElement);
            BuyerTradePartyElement.Add(SpecifiedTaxRegistrationElement);
        end;
        HeaderTradeAgreementElement.Add(BuyerTradePartyElement);

        // Seller Order Reference
        if OrderNo <> '' then begin
            SellerOrderReferencedDocumentElement := XmlElement.Create('SellerOrderReferencedDocument', XmlNamespaceRAM);
            SellerOrderReferencedDocumentElement.Add(XmlElement.Create('IssuerAssignedID', XmlNamespaceRAM, OrderNo));
            HeaderTradeAgreementElement.Add(SellerOrderReferencedDocumentElement);
        end;

        if ExternalDocumentNo <> '' then begin
            BuyerOrderReferencedDocumentElement := XmlElement.Create('BuyerOrderReferencedDocument', XmlNamespaceRAM);
            BuyerOrderReferencedDocumentElement.Add(XmlElement.Create('IssuerAssignedID', XmlNamespaceRAM, ExternalDocumentNo));
            HeaderTradeAgreementElement.Add(BuyerOrderReferencedDocumentElement);
        end;

        OnAfterInsertApplicableHeaderTradeAgreement(HeaderTradeAgreementElement, HeaderRecordRef);

        // The attachments are added after the event and placed at their schema position, so references that subscribers append
        // (such as ContractReferencedDocument, which must precede them) keep a valid element order.
        // The posted service documents are exported through their sales counterparts, so the attachments are read from the source document.
        // The passed header is only used when InsertSupplyChainTradeTransaction is called directly, without CreateXML.
        if SourceDocumentRecordRef.Number() <> 0 then
            InsertAttachment(HeaderTradeAgreementElement, SourceDocumentRecordRef.Number(), DocumentNo)
        else
            InsertAttachment(HeaderTradeAgreementElement, HeaderRecordRef.Number(), DocumentNo);

        RootXMLNode.Add(HeaderTradeAgreementElement);
    end;

    local procedure InsertAttachment(var HeaderTradeAgreementElement: XmlElement; TableNo: Integer; DocumentNo: Code[20])
    var
        DocumentAttachment: Record "Document Attachment";
        FollowingElement: XmlElement;
        HasFollowingElement: Boolean;
    begin
        DocumentAttachment.SetRange("Table ID", TableNo);
        DocumentAttachment.SetRange("No.", DocumentNo);
        OnInsertAttachmentOnAfterSetFilters(TableNo, DocumentNo, DocumentAttachment);
        if not DocumentAttachment.FindSet() then
            exit;

        HasFollowingElement := FindElementFollowingAttachments(HeaderTradeAgreementElement, FollowingElement);
        repeat
            AddAttachment(HeaderTradeAgreementElement, FollowingElement, HasFollowingElement, DocumentAttachment);
        until DocumentAttachment.Next() = 0;
    end;

    local procedure FindElementFollowingAttachments(HeaderTradeAgreementElement: XmlElement; var FollowingElement: XmlElement): Boolean
    var
        ChildNode: XmlNode;
    begin
        // In the header trade agreement, only these elements follow AdditionalReferencedDocument in the schema sequence.
        foreach ChildNode in HeaderTradeAgreementElement.GetChildElements() do
            if ChildNode.AsXmlElement().LocalName() in ['BuyerAgentTradeParty', 'SpecifiedProcuringProject', 'UltimateCustomerOrderReferencedDocument'] then begin
                FollowingElement := ChildNode.AsXmlElement();
                exit(true);
            end;
        exit(false);
    end;

    local procedure AddAttachment(var HeaderTradeAgreementElement: XmlElement; FollowingElement: XmlElement; HasFollowingElement: Boolean; var DocumentAttachment: Record "Document Attachment")
    var
        TempBlob: Codeunit "Temp Blob";
        Base64Convert: Codeunit "Base64 Convert";
        AdditionalReferencedDocumentElement: XmlElement;
        OutStream: OutStream;
        InStream: InStream;
        MimeCode: Text;
        FileName: Text;
    begin
        MimeCode := EDocumentDEHelper.GetAttachmentMimeCode(DocumentAttachment);
        if not EDocumentDEHelper.IsSupportedAttachmentMimeCode(MimeCode) then
            exit;

        TempBlob.CreateOutStream(OutStream);
        DocumentAttachment.ExportToStream(OutStream);
        TempBlob.CreateInStream(InStream);

        FileName := DocumentAttachment."File Name" + '.' + DocumentAttachment."File Extension";
        AdditionalReferencedDocumentElement := XmlElement.Create('AdditionalReferencedDocument', XmlNamespaceRAM);
        AdditionalReferencedDocumentElement.Add(XmlElement.Create('IssuerAssignedID', XmlNamespaceRAM, FileName));
        AdditionalReferencedDocumentElement.Add(XmlElement.Create('TypeCode', XmlNamespaceRAM, AdditionalDocumentTypeCodeTok));
        AdditionalReferencedDocumentElement.Add(XmlElement.Create('Name', XmlNamespaceRAM, DocumentAttachment."File Name"));
        AdditionalReferencedDocumentElement.Add(XmlElement.Create('AttachmentBinaryObject', XmlNamespaceRAM,
            XmlAttribute.Create('mimeCode', MimeCode),
            XmlAttribute.Create('filename', FileName),
            Base64Convert.ToBase64(InStream)));
        if HasFollowingElement then
            FollowingElement.AddBeforeSelf(AdditionalReferencedDocumentElement)
        else
            HeaderTradeAgreementElement.Add(AdditionalReferencedDocumentElement);
    end;

    local procedure InsertApplicableHeaderTradeDelivery(var RootXMLNode: XmlElement; SalesInvoiceHeader: Record "Sales Invoice Header")
    var
        DeliveryAddress: Record "Standard Address";
    begin
        DeliveryAddress.Address := SalesInvoiceHeader."Ship-to Address";
        DeliveryAddress."Address 2" := SalesInvoiceHeader."Ship-to Address 2";
        DeliveryAddress.City := SalesInvoiceHeader."Ship-to City";
        DeliveryAddress."Post Code" := SalesInvoiceHeader."Ship-to Post Code";
        DeliveryAddress.County := SalesInvoiceHeader."Ship-to County";
        DeliveryAddress."Country/Region Code" := SalesInvoiceHeader."Ship-to Country/Region Code";

        InsertApplicableHeaderTradeDelivery(
            RootXMLNode, SalesInvoiceHeader, SalesInvoiceHeader."Shipment Date", SalesInvoiceHeader."Ship-to Name", DeliveryAddress,
            GetDeliveryGLN(SalesInvoiceHeader."Sell-to Customer No.", SalesInvoiceHeader."Ship-to Code"));
    end;

    local procedure InsertApplicableHeaderTradeDelivery(var RootXMLNode: XmlElement; SalesCrMemoHeader: Record "Sales Cr.Memo Header")
    var
        DeliveryAddress: Record "Standard Address";
    begin
        DeliveryAddress.Address := SalesCrMemoHeader."Ship-to Address";
        DeliveryAddress."Address 2" := SalesCrMemoHeader."Ship-to Address 2";
        DeliveryAddress.City := SalesCrMemoHeader."Ship-to City";
        DeliveryAddress."Post Code" := SalesCrMemoHeader."Ship-to Post Code";
        DeliveryAddress.County := SalesCrMemoHeader."Ship-to County";
        DeliveryAddress."Country/Region Code" := SalesCrMemoHeader."Ship-to Country/Region Code";

        InsertApplicableHeaderTradeDelivery(
            RootXMLNode, SalesCrMemoHeader, SalesCrMemoHeader."Shipment Date", SalesCrMemoHeader."Ship-to Name", DeliveryAddress,
            GetDeliveryGLN(SalesCrMemoHeader."Sell-to Customer No.", SalesCrMemoHeader."Ship-to Code"));
    end;

    local procedure InsertApplicableHeaderTradeDelivery(var RootXMLNode: XmlElement; RecordVariant: Variant; ActualDeliveryDate: Date; ShipToName: Text[100]; DeliveryAddress: Record "Standard Address"; DeliveryGLN: Code[13])
    var
        SourceRecordRef: RecordRef;
        DeliveryElement, ActualDeliveryDateElement, OccurrenceDateTimeElement : XmlElement;
        HasSourceRecordRef: Boolean;
    begin
        HasSourceRecordRef := GetSourceDocumentRecordRef(RecordVariant, SourceRecordRef);
        if HasSourceRecordRef then
            OnInsertApplicableHeaderTradeDeliveryOnBeforeCreateElement(SourceRecordRef, ShipToName, DeliveryAddress, DeliveryGLN, ActualDeliveryDate);

        // CII requires ApplicableHeaderTradeDelivery, but the delivery information (BG-13) in it is optional.
        DeliveryElement := XmlElement.Create('ApplicableHeaderTradeDelivery', XmlNamespaceRAM);

        if (ShipToName <> '') or (DeliveryGLN <> '') or HasDeliveryAddress(DeliveryAddress) then
            InsertShipToTradeParty(DeliveryElement, ShipToName, DeliveryAddress, DeliveryGLN);

        if ActualDeliveryDate <> 0D then begin
            ActualDeliveryDateElement := XmlElement.Create('ActualDeliverySupplyChainEvent', XmlNamespaceRAM);
            OccurrenceDateTimeElement := XmlElement.Create('OccurrenceDateTime', XmlNamespaceRAM);
            OccurrenceDateTimeElement.Add(XmlElement.Create('DateTimeString', XmlNamespaceUDT, XmlAttribute.Create('format', '102'), FormatDate(ActualDeliveryDate)));
            ActualDeliveryDateElement.Add(OccurrenceDateTimeElement);
            DeliveryElement.Add(ActualDeliveryDateElement);
        end;

        if HasSourceRecordRef then
            OnInsertApplicableHeaderTradeDeliveryOnBeforeAddToRoot(DeliveryElement, SourceRecordRef);
        RootXMLNode.Add(DeliveryElement);
    end;

    local procedure InsertShipToTradeParty(var DeliveryElement: XmlElement; ShipToName: Text[100]; DeliveryAddress: Record "Standard Address"; DeliveryGLN: Code[13])
    var
        ShipToPartyElement: XmlElement;
    begin
        ShipToPartyElement := XmlElement.Create('ShipToTradeParty', XmlNamespaceRAM);
        if DeliveryGLN <> '' then
            ShipToPartyElement.Add(XmlElement.Create('GlobalID', XmlNamespaceRAM, XmlAttribute.Create('schemeID', GLNSchemeIDTok), DeliveryGLN));
        if ShipToName <> '' then
            ShipToPartyElement.Add(XmlElement.Create('Name', XmlNamespaceRAM, ShipToName));
        if HasDeliveryAddress(DeliveryAddress) then
            InsertShipToTradeAddress(ShipToPartyElement, DeliveryAddress);
        DeliveryElement.Add(ShipToPartyElement);
    end;

    local procedure InsertShipToTradeAddress(var ShipToPartyElement: XmlElement; DeliveryAddress: Record "Standard Address")
    var
        PostalAddressElement: XmlElement;
    begin
        PostalAddressElement := XmlElement.Create('PostalTradeAddress', XmlNamespaceRAM);
        if DeliveryAddress."Post Code" <> '' then
            PostalAddressElement.Add(XmlElement.Create('PostcodeCode', XmlNamespaceRAM, DeliveryAddress."Post Code"));
        if DeliveryAddress.Address <> '' then
            PostalAddressElement.Add(XmlElement.Create('LineOne', XmlNamespaceRAM, DeliveryAddress.Address));
        if DeliveryAddress."Address 2" <> '' then
            PostalAddressElement.Add(XmlElement.Create('LineTwo', XmlNamespaceRAM, DeliveryAddress."Address 2"));
        if DeliveryAddress.City <> '' then
            PostalAddressElement.Add(XmlElement.Create('CityName', XmlNamespaceRAM, DeliveryAddress.City));
        PostalAddressElement.Add(XmlElement.Create('CountryID', XmlNamespaceRAM, GetCountryISOCode(GetCountryRegionCode(DeliveryAddress."Country/Region Code"))));
        if DeliveryAddress.County <> '' then
            PostalAddressElement.Add(XmlElement.Create('CountrySubDivisionName', XmlNamespaceRAM, DeliveryAddress.County));
        ShipToPartyElement.Add(PostalAddressElement);
    end;

    local procedure HasDeliveryAddress(DeliveryAddress: Record "Standard Address"): Boolean
    begin
        exit(
          (DeliveryAddress.Address <> '') or (DeliveryAddress."Address 2" <> '') or (DeliveryAddress.City <> '') or
          (DeliveryAddress."Post Code" <> '') or (DeliveryAddress.County <> '') or (DeliveryAddress."Country/Region Code" <> ''));
    end;

    local procedure GetDeliveryGLN(CustomerNo: Code[20]; ShipToCode: Code[10]): Code[13]
    var
        Customer: Record Customer;
        ShipToAddress: Record "Ship-to Address";
    begin
        Customer.SetLoadFields("Use GLN in Electronic Document", GLN);
        if not Customer.Get(CustomerNo) then
            exit('');
        if not Customer."Use GLN in Electronic Document" then
            exit('');
        ShipToAddress.SetLoadFields(GLN);
        if (ShipToCode <> '') and ShipToAddress.Get(CustomerNo, ShipToCode) then
            if ShipToAddress.GLN <> '' then
                exit(ShipToAddress.GLN);
        exit(Customer.GLN);
    end;

    /// <summary>
    /// Returns the original source document, so that a subscriber sees the service header and not the sales header it was transferred to.
    /// The passed header is only used when InsertSupplyChainTradeTransaction is called directly, without CreateXML.
    /// </summary>
    local procedure GetSourceDocumentRecordRef(RecordVariant: Variant; var SourceRecordRef: RecordRef): Boolean
    var
        DataTypeManagement: Codeunit "Data Type Management";
    begin
        if SourceDocumentRecordRef.Number() <> 0 then begin
            SourceRecordRef := SourceDocumentRecordRef;
            exit(true);
        end;
        exit(DataTypeManagement.GetRecordRef(RecordVariant, SourceRecordRef));
    end;

    /// <summary>
    /// Keeps an e-mail buyer electronic address (BT-49, scheme EM) in step with the contact e-mail (BT-58) when a subscriber
    /// of OnInsertApplicableHeaderTradeAgreementOnBeforeCreateElement changes the e-mail.
    /// A cleared e-mail keeps the resolved address, because the buyer electronic address is required.
    /// </summary>
    local procedure SyncBuyerEMailEndpoint(OriginalCustomerEmail: Text[250]; CustomerEmail: Text[250]; var BuyerEndpointID: Text; BuyerEndpointSchemeID: Text)
    begin
        if (BuyerEndpointSchemeID = EMailSchemeIDTok) and (CustomerEmail <> '') and (CustomerEmail <> OriginalCustomerEmail) then
            BuyerEndpointID := CustomerEmail;
    end;

    local procedure ClearPrepaidAmounts()
    begin
        Clear(PrepaidNetAmounts);
        Clear(PrepaidVATAmounts);
    end;

    local procedure InsertPrepaymentNote(var ExchangedDocumentElement: XmlElement; CurrencyCode: Code[10])
    var
        IncludedNoteElement: XmlElement;
        PrepaymentNote: Text;
    begin
        PrepaymentNote := EDocumentDEHelper.GetPrepaymentNote(PrepaidNetAmounts, PrepaidVATAmounts, CurrencyCode, DocumentLanguageCode);
        if PrepaymentNote = '' then
            exit;

        IncludedNoteElement := XmlElement.Create('IncludedNote', XmlNamespaceRAM);
        IncludedNoteElement.Add(XmlElement.Create('Content', XmlNamespaceRAM, PrepaymentNote));
        ExchangedDocumentElement.Add(IncludedNoteElement);
    end;

    local procedure InsertApplicableHeaderTradeSettlement(var RootXMLNode: XmlElement; var SalesInvHeader: Record "Sales Invoice Header"; var SalesInvLine: Record "Sales Invoice Line"; CurrencyCode: Code[10]; var LineAmount: Dictionary of [Decimal, Decimal]; var LineVATAmount: Dictionary of [Decimal, Decimal]; var LineAmounts: Dictionary of [Text, Decimal]; var LineDiscAmount: Dictionary of [Decimal, Decimal])
    var
        SettlementElement, MonetarySummationElement : XmlElement;
        ItemChargeTotalAmount: Decimal;
        ItemChargeAllowanceTotalAmount: Decimal;
        PrepaidAmount: Decimal;
    begin
        SettlementElement := XmlElement.Create('ApplicableHeaderTradeSettlement', XmlNamespaceRAM);
        // BT-90 Bank assigned creditor identifier. The CII HeaderTradeSettlement sequence puts
        // CreditorReferenceID before InvoiceCurrencyCode, so it is added first.
        InsertCreditorReference(SettlementElement, SalesInvHeader."Payment Method Code", SalesInvHeader."Company Bank Account Code", SalesInvHeader."Direct Debit Mandate ID");

        SettlementElement.Add(XmlElement.Create('InvoiceCurrencyCode', XmlNamespaceRAM, CurrencyCode));
        InsertPaymentMethod(SettlementElement, SalesInvHeader."Payment Method Code", SalesInvHeader."Company Bank Account Code", SalesInvHeader."Direct Debit Mandate ID", SalesInvHeader);
        InsertTradeTax(SettlementElement, SalesInvLine, LineAmount, LineVATAmount);
        InsertInvDiscountAllowanceCharge(SettlementElement, SalesInvLine, LineDiscAmount, LineAmounts);
        InsertItemChargeAllowanceCharges(SettlementElement, SalesInvLine);

        InsertPaymentTerms(SettlementElement, SalesInvHeader."Payment Terms Code", SalesInvHeader."Due Date", GetDirectDebitMandateID(SalesInvHeader."Payment Method Code", SalesInvHeader."Direct Debit Mandate ID"));
        GetDocumentLevelItemChargeTotals(SalesInvLine, ItemChargeTotalAmount, ItemChargeAllowanceTotalAmount);
        PrepaidAmount := EDocumentDEHelper.GetPrepaidAmountInclVAT(PrepaidNetAmounts, PrepaidVATAmounts);
        MonetarySummationElement := XmlElement.Create('SpecifiedTradeSettlementHeaderMonetarySummation', XmlNamespaceRAM);
        MonetarySummationElement.Add(XmlElement.Create('LineTotalAmount', XmlNamespaceRAM, FormatDecimal(LineAmounts.Get(SalesInvLine.FieldName(Amount)) + LineAmounts.Get(SalesInvLine.FieldName("Inv. Discount Amount")) - ItemChargeTotalAmount + ItemChargeAllowanceTotalAmount)));
        if ItemChargeTotalAmount > 0 then
            MonetarySummationElement.Add(XmlElement.Create('ChargeTotalAmount', XmlNamespaceRAM, FormatDecimal(ItemChargeTotalAmount)));
        MonetarySummationElement.Add(XmlElement.Create('AllowanceTotalAmount', XmlNamespaceRAM, FormatDecimal(LineAmounts.Get(SalesInvLine.FieldName("Inv. Discount Amount")) + ItemChargeAllowanceTotalAmount)));
        MonetarySummationElement.Add(XmlElement.Create('TaxBasisTotalAmount', XmlNamespaceRAM, FormatDecimal(LineAmounts.Get(SalesInvLine.FieldName(Amount)))));
        MonetarySummationElement.Add(XmlElement.Create('TaxTotalAmount', XmlNamespaceRAM, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(LineAmounts.Get(SalesInvLine.FieldName("Amount Including VAT")) - LineAmounts.Get(SalesInvLine.FieldName(Amount)))));
        MonetarySummationElement.Add(XmlElement.Create('GrandTotalAmount', XmlNamespaceRAM, FormatDecimal(LineAmounts.Get(SalesInvLine.FieldName("Amount Including VAT")))));
        MonetarySummationElement.Add(XmlElement.Create('TotalPrepaidAmount', XmlNamespaceRAM, FormatDecimal(PrepaidAmount)));
        MonetarySummationElement.Add(XmlElement.Create('DuePayableAmount', XmlNamespaceRAM, FormatDecimal(LineAmounts.Get(SalesInvLine.FieldName("Amount Including VAT")) - PrepaidAmount)));

        SettlementElement.Add(MonetarySummationElement);
        RootXMLNode.Add(SettlementElement);
    end;

    local procedure InsertApplicableHeaderTradeSettlement(var RootXMLNode: XmlElement; var SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var SalesCrMemoLine: Record "Sales Cr.Memo Line"; CurrencyCode: Code[10]; var LineAmount: Dictionary of [Decimal, Decimal]; var LineVATAmount: Dictionary of [Decimal, Decimal]; var LineAmounts: Dictionary of [Text, Decimal]; var LineDiscAmount: Dictionary of [Decimal, Decimal]; ReferencedInvoiceNo: Text)
    var
        SettlementElement, MonetarySummationElement, InvoiceReferencedDocumentElement : XmlElement;
        ItemChargeTotalAmount: Decimal;
        ItemChargeAllowanceTotalAmount: Decimal;
        PrepaidAmount: Decimal;
    begin
        SettlementElement := XmlElement.Create('ApplicableHeaderTradeSettlement', XmlNamespaceRAM);

        SettlementElement.Add(XmlElement.Create('InvoiceCurrencyCode', XmlNamespaceRAM, CurrencyCode));
        InsertPaymentMethod(SettlementElement, SalesCrMemoHeader."Payment Method Code", SalesCrMemoHeader."Company Bank Account Code", '', SalesCrMemoHeader);
        InsertTradeTax(SettlementElement, SalesCrMemoLine, LineAmount, LineVATAmount);
        InsertInvDiscountAllowanceCharge(SettlementElement, SalesCrMemoLine, LineDiscAmount, LineAmounts);
        InsertItemChargeAllowanceCharges(SettlementElement, SalesCrMemoLine);

        InsertPaymentTerms(SettlementElement, SalesCrMemoHeader."Payment Terms Code", SalesCrMemoHeader."Due Date", '');
        GetDocumentLevelItemChargeTotals(SalesCrMemoLine, ItemChargeTotalAmount, ItemChargeAllowanceTotalAmount);
        PrepaidAmount := EDocumentDEHelper.GetPrepaidAmountInclVAT(PrepaidNetAmounts, PrepaidVATAmounts);
        MonetarySummationElement := XmlElement.Create('SpecifiedTradeSettlementHeaderMonetarySummation', XmlNamespaceRAM);
        MonetarySummationElement.Add(XmlElement.Create('LineTotalAmount', XmlNamespaceRAM, FormatDecimal(LineAmounts.Get(SalesCrMemoLine.FieldName(Amount)) + LineAmounts.Get(SalesCrMemoLine.FieldName("Inv. Discount Amount")) - ItemChargeTotalAmount + ItemChargeAllowanceTotalAmount)));
        if ItemChargeTotalAmount > 0 then
            MonetarySummationElement.Add(XmlElement.Create('ChargeTotalAmount', XmlNamespaceRAM, FormatDecimal(ItemChargeTotalAmount)));
        MonetarySummationElement.Add(XmlElement.Create('AllowanceTotalAmount', XmlNamespaceRAM, FormatDecimal(LineAmounts.Get(SalesCrMemoLine.FieldName("Inv. Discount Amount")) + ItemChargeAllowanceTotalAmount)));
        MonetarySummationElement.Add(XmlElement.Create('TaxBasisTotalAmount', XmlNamespaceRAM, FormatDecimal(LineAmounts.Get(SalesCrMemoLine.FieldName(Amount)))));
        MonetarySummationElement.Add(XmlElement.Create('TaxTotalAmount', XmlNamespaceRAM, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(LineAmounts.Get(SalesCrMemoLine.FieldName("Amount Including VAT")) - LineAmounts.Get(SalesCrMemoLine.FieldName(Amount)))));
        MonetarySummationElement.Add(XmlElement.Create('GrandTotalAmount', XmlNamespaceRAM, FormatDecimal(LineAmounts.Get(SalesCrMemoLine.FieldName("Amount Including VAT")))));
        MonetarySummationElement.Add(XmlElement.Create('TotalPrepaidAmount', XmlNamespaceRAM, FormatDecimal(PrepaidAmount)));
        MonetarySummationElement.Add(XmlElement.Create('DuePayableAmount', XmlNamespaceRAM, FormatDecimal(LineAmounts.Get(SalesCrMemoLine.FieldName("Amount Including VAT")) - PrepaidAmount)));

        SettlementElement.Add(MonetarySummationElement);
        if ReferencedInvoiceNo <> '' then begin
            InvoiceReferencedDocumentElement := XmlElement.Create('InvoiceReferencedDocument', XmlNamespaceRAM);
            InvoiceReferencedDocumentElement.Add(XmlElement.Create('IssuerAssignedID', XmlNamespaceRAM, ReferencedInvoiceNo));
            SettlementElement.Add(InvoiceReferencedDocumentElement);
        end;
        RootXMLNode.Add(SettlementElement);
    end;

    local procedure InsertBuyerContact(var BuyerTradePartyElement: XmlElement; ContactName: Text; PhoneNumber: Text; EmailAddress: Text)
    var
        ContactElement: XmlElement;
    begin
        if (ContactName = '') and (PhoneNumber = '') and (EmailAddress = '') then
            exit;

        ContactElement := XmlElement.Create('DefinedTradeContact', XmlNamespaceRAM);

        if ContactName <> '' then
            ContactElement.Add(XmlElement.Create('PersonName', XmlNamespaceRAM, ContactName));

        if PhoneNumber <> '' then
            ContactElement.Add(XmlElement.Create('TelephoneUniversalCommunication', XmlNamespaceRAM,
                XmlElement.Create('CompleteNumber', XmlNamespaceRAM, PhoneNumber)));

        if EmailAddress <> '' then
            ContactElement.Add(XmlElement.Create('EmailURIUniversalCommunication', XmlNamespaceRAM,
                XmlElement.Create('URIID', XmlNamespaceRAM, EmailAddress)));

        BuyerTradePartyElement.Add(ContactElement);
    end;

    local procedure InsertTradeTax(var SettlementElement: XmlElement; var SalesInvLine: Record "Sales Invoice Line"; var LineAmount: Dictionary of [Decimal, Decimal]; var LineVATAmount: Dictionary of [Decimal, Decimal])
    var
        VATEXCode: Text;
        VATClauseDescription: Text;
    begin
        if SalesInvLine.FindSet() then
            repeat
                if LineVATAmount.ContainsKey(SalesInvLine."VAT %") and LineAmount.ContainsKey(SalesInvLine."VAT %") then begin
                    PeppolVATHelper.GetVATClauseInfo(SalesInvLine."VAT Bus. Posting Group", SalesInvLine."VAT Prod. Posting Group", DocumentLanguageCode, VATEXCode, VATClauseDescription);
                    InsertTaxElement(SettlementElement, FormatDecimal(LineVATAmount.Get(SalesInvLine."VAT %")), FormatDecimal(LineAmount.Get(SalesInvLine."VAT %")),
                        GetTaxCategoryID(SalesInvLine."Tax Category", SalesInvLine."VAT Bus. Posting Group", SalesInvLine."VAT Prod. Posting Group"), FormatFiveDecimal(SalesInvLine."VAT %"),
                        VATEXCode, VATClauseDescription);
                    LineAmount.Remove(SalesInvLine."VAT %");
                    LineVATAmount.Remove(SalesInvLine."VAT %");
                end;
            until SalesInvLine.Next() = 0;

        SalesInvLine.SetRange("VAT %");
        SalesInvLine.SetRange("VAT Calculation Type");
    end;

    local procedure InsertTradeTax(var SettlementElement: XmlElement; var SalesCrMemoLine: Record "Sales Cr.Memo Line"; var LineAmount: Dictionary of [Decimal, Decimal]; var LineVATAmount: Dictionary of [Decimal, Decimal])
    var
        VATEXCode: Text;
        VATClauseDescription: Text;
    begin
        if SalesCrMemoLine.FindSet() then
            repeat
                if LineVATAmount.ContainsKey(SalesCrMemoLine."VAT %") and LineAmount.ContainsKey(SalesCrMemoLine."VAT %") then begin
                    PeppolVATHelper.GetVATClauseInfo(SalesCrMemoLine."VAT Bus. Posting Group", SalesCrMemoLine."VAT Prod. Posting Group", DocumentLanguageCode, VATEXCode, VATClauseDescription);
                    InsertTaxElement(SettlementElement, FormatDecimal(LineVATAmount.Get(SalesCrMemoLine."VAT %")), FormatDecimal(LineAmount.Get(SalesCrMemoLine."VAT %")),
                        GetTaxCategoryID(SalesCrMemoLine."Tax Category", SalesCrMemoLine."VAT Bus. Posting Group", SalesCrMemoLine."VAT Prod. Posting Group"), FormatFiveDecimal(SalesCrMemoLine."VAT %"),
                        VATEXCode, VATClauseDescription);

                    LineAmount.Remove(SalesCrMemoLine."VAT %");
                    LineVATAmount.Remove(SalesCrMemoLine."VAT %");
                end;
            until SalesCrMemoLine.Next() = 0;

        SalesCrMemoLine.SetRange("VAT %");
        SalesCrMemoLine.SetRange("VAT Calculation Type");
    end;

    local procedure InsertTaxElement(var SettlementElement: XmlElement; CalculatedAmount: Text; BasisAmount: Text; CategoryCode: Text; RateApplicablePercent: Text; VATEXCode: Text; VATClauseDescription: Text)
    var
        TaxElement: XmlElement;
    begin
        TaxElement := XmlElement.Create('ApplicableTradeTax', XmlNamespaceRAM);
        TaxElement.Add(XmlElement.Create('CalculatedAmount', XmlNamespaceRAM, CalculatedAmount));
        TaxElement.Add(XmlElement.Create('TypeCode', XmlNamespaceRAM, 'VAT'));
        if VATClauseDescription <> '' then
            TaxElement.Add(XmlElement.Create('ExemptionReason', XmlNamespaceRAM, VATClauseDescription));
        TaxElement.Add(XmlElement.Create('BasisAmount', XmlNamespaceRAM, BasisAmount));
        TaxElement.Add(XmlElement.Create('CategoryCode', XmlNamespaceRAM, CategoryCode));
        if VATEXCode <> '' then
            TaxElement.Add(XmlElement.Create('ExemptionReasonCode', XmlNamespaceRAM, VATEXCode));
        TaxElement.Add(XmlElement.Create('RateApplicablePercent', XmlNamespaceRAM, RateApplicablePercent));
        SettlementElement.Add(TaxElement);
    end;

    local procedure InsertCategoryTradeTax(var RootElement: XmlElement; CategoryCode: Text; RateApplicablePercent: Text)
    var
        TaxElement: XmlElement;
    begin
        TaxElement := XmlElement.Create('CategoryTradeTax', XmlNamespaceRAM);
        TaxElement.Add(XmlElement.Create('TypeCode', XmlNamespaceRAM, 'VAT'));
        TaxElement.Add(XmlElement.Create('CategoryCode', XmlNamespaceRAM, CategoryCode));
        TaxElement.Add(XmlElement.Create('RateApplicablePercent', XmlNamespaceRAM, RateApplicablePercent));
        RootElement.Add(TaxElement);
    end;

    procedure InsertSupplyChainTradeTransaction(var RootXMLNode: XmlElement; SalesInvoiceHeader: Record "Sales Invoice Header"; var SalesInvoiceLine: Record "Sales Invoice Line"; CurrencyCode: Code[10]; Currency: Record Currency; var LineAmount: Dictionary of [Decimal, Decimal]; var LineVATAmount: Dictionary of [Decimal, Decimal]; var LineAmounts: Dictionary of [Text, Decimal]; var LineDiscAmount: Dictionary of [Decimal, Decimal])
    begin
        // A direct caller passes its own lines and totals, so the prepayment of a document exported earlier by this instance does not apply.
        ClearPrepaidAmounts();
        InsertTradeTransaction(RootXMLNode, SalesInvoiceHeader, SalesInvoiceLine, CurrencyCode, Currency, LineAmount, LineVATAmount, LineAmounts, LineDiscAmount);
    end;

    local procedure InsertTradeTransaction(var RootXMLNode: XmlElement; SalesInvoiceHeader: Record "Sales Invoice Header"; var SalesInvoiceLine: Record "Sales Invoice Line"; CurrencyCode: Code[10]; Currency: Record Currency; var LineAmount: Dictionary of [Decimal, Decimal]; var LineVATAmount: Dictionary of [Decimal, Decimal]; var LineAmounts: Dictionary of [Text, Decimal]; var LineDiscAmount: Dictionary of [Decimal, Decimal])
    var
        SupplyChainTradeTransactionElement: XmlElement;
    begin
        SupplyChainTradeTransactionElement := XmlElement.Create('SupplyChainTradeTransaction', XmlNamespaceRSM);
        if SalesInvoiceLine.FindSet() then
            repeat
                if not IsItemChargeAllowanceCharge(SalesInvoiceLine."Line No.") then
                    InsertInvoiceLine(SupplyChainTradeTransactionElement, SalesInvoiceLine, Currency, CurrencyCode, SalesInvoiceHeader."Prices Including VAT");
            until SalesInvoiceLine.Next() = 0;
        InsertApplicableHeaderTradeAgreement(SupplyChainTradeTransactionElement, SalesInvoiceHeader);
        InsertApplicableHeaderTradeDelivery(SupplyChainTradeTransactionElement, SalesInvoiceHeader);
        InsertApplicableHeaderTradeSettlement(SupplyChainTradeTransactionElement, SalesInvoiceHeader, SalesInvoiceLine, CurrencyCode, LineAmount, LineVATAmount, LineAmounts, LineDiscAmount);

        RootXMLNode.Add(SupplyChainTradeTransactionElement);
    end;

    local procedure GetLineShipmentDate(SalesInvoiceLine: Record "Sales Invoice Line"): Date
    var
        SalesShipmentLine: Record "Sales Shipment Line";
    begin
        // Lines added with Get Shipment Lines inherit the order line's current Shipment Date, so take it from the posted shipment line.
        // Service invoice lines keep their service shipment keys when converted, so they must not be looked up as sales shipments.
        if SourceDocumentRecordRef.Number() = Database::"Service Invoice Header" then
            exit(SalesInvoiceLine."Shipment Date");
        if (SalesInvoiceLine."Shipment No." <> '') and (SalesInvoiceLine."Shipment Line No." <> 0) then
            if SalesShipmentLine.Get(SalesInvoiceLine."Shipment No.", SalesInvoiceLine."Shipment Line No.") then
                if SalesShipmentLine."Shipment Date" <> 0D then
                    exit(SalesShipmentLine."Shipment Date");
        exit(SalesInvoiceLine."Shipment Date");
    end;

    local procedure InsertBillingSpecifiedPeriod(var RootElement: XmlElement; StartDate: Date; EndDate: Date);
    var
        BillingSpecifiedPeriodElement: XmlElement;
        StartDateElement: XmlElement;
        EndDateElement: XmlElement;
    begin
        BillingSpecifiedPeriodElement := XmlElement.Create('BillingSpecifiedPeriod', XmlNamespaceRAM);
        StartDateElement := XmlElement.Create('StartDateTime', XmlNamespaceRAM);
        StartDateElement.Add(XmlElement.Create('DateTimeString', XmlNamespaceUDT, XmlAttribute.Create('format', '102'), FormatDate(StartDate)));
        BillingSpecifiedPeriodElement.Add(StartDateElement);
        EndDateElement := XmlElement.Create('EndDateTime', XmlNamespaceRAM);
        EndDateElement.Add(XmlElement.Create('DateTimeString', XmlNamespaceUDT, XmlAttribute.Create('format', '102'), FormatDate(EndDate)));
        BillingSpecifiedPeriodElement.Add(EndDateElement);
        RootElement.Add(BillingSpecifiedPeriodElement);
    end;

    local procedure InsertGlobalID(var SpecifiedTradeProductElement: XmlElement; ItemNo: Code[20])
    var
        GTIN: Code[14];
    begin
        GTIN := GetItemGTIN(ItemNo);
        if GTIN = '' then
            exit;

        SpecifiedTradeProductElement.Add(XmlElement.Create('GlobalID', XmlNamespaceRAM, XmlAttribute.Create('schemeID', '0160'), GTIN));
    end;

    local procedure GetItemGTIN(ItemNo: Code[20]) GTIN: Code[14]
    var
        Item: Record Item;
    begin
        if ItemGTINCache.Get(ItemNo, GTIN) then
            exit;

        Item.SetLoadFields(Item.GTIN);
        if Item.Get(ItemNo) then
            GTIN := Item.GTIN;
        ItemGTINCache.Add(ItemNo, GTIN);
    end;

    local procedure InsertInvoiceLine(var SupplyChainTradeTransactionElement: XmlElement; var SalesInvoiceLine: Record "Sales Invoice Line"; Currency: Record Currency; CurrencyCode: Code[10]; PricesIncVAT: Boolean)
    var
        InvoiceLineElement: XmlElement;
        AssociatedDocumentLineElement: XmlElement;
        SpecifiedTradeProductElement: XmlElement;
        SpecifiedLineTradeAgreementElement: XmlElement;
        NetPriceProductTradePriceElement: XmlElement;
        ChargeAmountElement: XmlElement;
        SpecifiedLineTradeDeliveryElement: XmlElement;
        BilledQuantityElement: XmlElement;
        SpecifiedLineTradeSettlementElement: XmlElement;
        ApplicableTradeTaxElement: XmlElement;
        SpecifiedTradeSettlementLineMonetarySummationElement: XmlElement;
        LineShipmentDate: Date;
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeInsertInvoiceLine(SupplyChainTradeTransactionElement, SalesInvoiceLine, Currency, CurrencyCode, PricesIncVAT, IsHandled);
        if not IsHandled then begin
            InvoiceLineElement := XmlElement.Create('IncludedSupplyChainTradeLineItem', XmlNamespaceRAM);
            if PricesIncVAT then
                ExcludeVAT(SalesInvoiceLine, Currency."Amount Rounding Precision");
            AssociatedDocumentLineElement := XmlElement.Create('AssociatedDocumentLineDocument', XmlNamespaceRAM);
            AssociatedDocumentLineElement.Add(XmlElement.Create('LineID', XmlNamespaceRAM, Format(SalesInvoiceLine."Line No.")));
            InvoiceLineElement.Add(AssociatedDocumentLineElement);

            SpecifiedTradeProductElement := XmlElement.Create('SpecifiedTradeProduct', XmlNamespaceRAM);
            if SalesInvoiceLine.Type = SalesInvoiceLine.Type::Item then
                InsertGlobalID(SpecifiedTradeProductElement, SalesInvoiceLine."No.");
            if SalesInvoiceLine."No." <> '' then
                SpecifiedTradeProductElement.Add(XmlElement.Create('SellerAssignedID', XmlNamespaceRAM, SalesInvoiceLine."No."));
            if SalesInvoiceLine."Item Reference No." <> '' then
                SpecifiedTradeProductElement.Add(XmlElement.Create('BuyerAssignedID', XmlNamespaceRAM, SalesInvoiceLine."Item Reference No."));
            SpecifiedTradeProductElement.Add(XmlElement.Create('Name', XmlNamespaceRAM, SalesInvoiceLine.Description));
            if SalesInvoiceLine."Description 2" <> '' then
                SpecifiedTradeProductElement.Add(XmlElement.Create('Description', XmlNamespaceRAM, SalesInvoiceLine."Description 2"));
            InvoiceLineElement.Add(SpecifiedTradeProductElement);

            SpecifiedLineTradeAgreementElement := XmlElement.Create('SpecifiedLineTradeAgreement', XmlNamespaceRAM);
            NetPriceProductTradePriceElement := XmlElement.Create('NetPriceProductTradePrice', XmlNamespaceRAM);
            ChargeAmountElement := XmlElement.Create('ChargeAmount', XmlNamespaceRAM, FormatDecimalUnlimited(GetInvoiceLineUnitPrice(SalesInvoiceLine)));
            NetPriceProductTradePriceElement.Add(ChargeAmountElement);
            SpecifiedLineTradeAgreementElement.Add(NetPriceProductTradePriceElement);
            InvoiceLineElement.Add(SpecifiedLineTradeAgreementElement);

            SpecifiedLineTradeDeliveryElement := XmlElement.Create('SpecifiedLineTradeDelivery', XmlNamespaceRAM);
            BilledQuantityElement := CreateBilledQuantityElement(SalesInvoiceLine);
            SpecifiedLineTradeDeliveryElement.Add(BilledQuantityElement);
            InvoiceLineElement.Add(SpecifiedLineTradeDeliveryElement);

            // Trade Settlement - VAT
            SpecifiedLineTradeSettlementElement := XmlElement.Create('SpecifiedLineTradeSettlement', XmlNamespaceRAM);

            ApplicableTradeTaxElement := XmlElement.Create('ApplicableTradeTax', XmlNamespaceRAM);
            ApplicableTradeTaxElement.Add(XmlElement.Create('TypeCode', XmlNamespaceRAM, 'VAT'));
            ApplicableTradeTaxElement.Add(XmlElement.Create('CategoryCode', XmlNamespaceRAM, GetTaxCategoryID(SalesInvoiceLine."Tax Category", SalesInvoiceLine."VAT Bus. Posting Group", SalesInvoiceLine."VAT Prod. Posting Group")));
            ApplicableTradeTaxElement.Add(XmlElement.Create('RateApplicablePercent', XmlNamespaceRAM, FormatFiveDecimal(SalesInvoiceLine."VAT %")));
            SpecifiedLineTradeSettlementElement.Add(ApplicableTradeTaxElement);

            LineShipmentDate := GetLineShipmentDate(SalesInvoiceLine);
            if LineShipmentDate <> 0D then
                InsertBillingSpecifiedPeriod(SpecifiedLineTradeSettlementElement, LineShipmentDate, LineShipmentDate);

            if SalesInvoiceLine."Line Discount Amount" <> 0 then
                InsertAllowanceCharge(SpecifiedLineTradeSettlementElement, 'Line Discount', GetTaxCategoryID(SalesInvoiceLine."Tax Category", SalesInvoiceLine."VAT Bus. Posting Group",
                    SalesInvoiceLine."VAT Prod. Posting Group"), SalesInvoiceLine."Line Discount Amount", SalesInvoiceLine."VAT %", false);
            InsertLineLevelItemChargeAllowanceCharges(SpecifiedLineTradeSettlementElement, SalesInvoiceLine);

            SpecifiedTradeSettlementLineMonetarySummationElement := XmlElement.Create('SpecifiedTradeSettlementLineMonetarySummation', XmlNamespaceRAM);
            SpecifiedTradeSettlementLineMonetarySummationElement.Add(XmlElement.Create('LineTotalAmount', XmlNamespaceRAM, FormatDecimal(SalesInvoiceLine.Amount + SalesInvoiceLine."Inv. Discount Amount" + GetLineLevelItemChargeAmount(SalesInvoiceLine))));
            SpecifiedLineTradeSettlementElement.Add(SpecifiedTradeSettlementLineMonetarySummationElement);

            InvoiceLineElement.Add(SpecifiedLineTradeSettlementElement);
            OnBeforeAddInvoiceLineElement(InvoiceLineElement, SalesInvoiceLine, Currency, CurrencyCode, PricesIncVAT);
            SupplyChainTradeTransactionElement.Add(InvoiceLineElement);
        end;
    end;

    procedure InsertSupplyChainTradeTransaction(var RootXMLNode: XmlElement; SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var SalesCrMemoLine: Record "Sales Cr.Memo Line"; CurrencyCode: Code[10]; Currency: Record Currency; var LineAmount: Dictionary of [Decimal, Decimal]; var LineVATAmount: Dictionary of [Decimal, Decimal]; var LineAmounts: Dictionary of [Text, Decimal]; var LineDiscAmount: Dictionary of [Decimal, Decimal])
    var
        ReferencedInvoiceNo: Text;
        ReferencedInvoiceIssueDate: Text;
    begin
        // A direct caller passes its own lines and totals, so the prepayment of a document exported earlier by this instance does not apply.
        ClearPrepaidAmounts();
        PEPPOLMgt.GetCrMemoBillingReferenceInfo(SalesCrMemoHeader, ReferencedInvoiceNo, ReferencedInvoiceIssueDate);
        InsertTradeTransaction(RootXMLNode, SalesCrMemoHeader, SalesCrMemoLine, CurrencyCode, Currency, LineAmount, LineVATAmount, LineAmounts, LineDiscAmount, ReferencedInvoiceNo);
    end;

    local procedure InsertTradeTransaction(var RootXMLNode: XmlElement; SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var SalesCrMemoLine: Record "Sales Cr.Memo Line"; CurrencyCode: Code[10]; Currency: Record Currency; var LineAmount: Dictionary of [Decimal, Decimal]; var LineVATAmount: Dictionary of [Decimal, Decimal]; var LineAmounts: Dictionary of [Text, Decimal]; var LineDiscAmount: Dictionary of [Decimal, Decimal]; ReferencedInvoiceNo: Text)
    var
        SupplyChainTradeTransactionElement: XmlElement;
    begin
        SupplyChainTradeTransactionElement := XmlElement.Create('SupplyChainTradeTransaction', XmlNamespaceRSM);
        if SalesCrMemoLine.FindSet() then
            repeat
                if not IsItemChargeAllowanceCharge(SalesCrMemoLine."Line No.") then
                    InsertCrMemoLine(SupplyChainTradeTransactionElement, SalesCrMemoLine, Currency, CurrencyCode, SalesCrMemoHeader."Prices Including VAT");
            until SalesCrMemoLine.Next() = 0;
        InsertApplicableHeaderTradeAgreement(SupplyChainTradeTransactionElement, SalesCrMemoHeader);
        InsertApplicableHeaderTradeDelivery(SupplyChainTradeTransactionElement, SalesCrMemoHeader);
        InsertApplicableHeaderTradeSettlement(SupplyChainTradeTransactionElement, SalesCrMemoHeader, SalesCrMemoLine, CurrencyCode, LineAmount, LineVATAmount, LineAmounts, LineDiscAmount, ReferencedInvoiceNo);

        RootXMLNode.Add(SupplyChainTradeTransactionElement);
    end;

    local procedure InsertCrMemoLine(var SupplyChainTradeTransactionElement: XmlElement; var SalesCrMemoLine: Record "Sales Cr.Memo Line"; Currency: Record Currency; CurrencyCode: Code[10]; PricesIncVAT: Boolean)
    var
        CrMemoLineElement: XmlElement;
        AssociatedDocumentLineElement: XmlElement;
        SpecifiedTradeProductElement: XmlElement;
        SpecifiedLineTradeAgreementElement: XmlElement;
        NetPriceProductTradePriceElement: XmlElement;
        ChargeAmountElement: XmlElement;
        SpecifiedLineTradeDeliveryElement: XmlElement;
        BilledQuantityElement: XmlElement;
        SpecifiedLineTradeSettlementElement: XmlElement;
        ApplicableTradeTaxElement: XmlElement;
        SpecifiedTradeSettlementLineMonetarySummationElement: XmlElement;
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeInsertCrMemoLine(SupplyChainTradeTransactionElement, SalesCrMemoLine, Currency, CurrencyCode, PricesIncVAT, IsHandled);
        if not IsHandled then begin
            CrMemoLineElement := XmlElement.Create('IncludedSupplyChainTradeLineItem', XmlNamespaceRAM);
            if PricesIncVAT then
                ExcludeVAT(SalesCrMemoLine, Currency."Amount Rounding Precision");
            AssociatedDocumentLineElement := XmlElement.Create('AssociatedDocumentLineDocument', XmlNamespaceRAM);
            AssociatedDocumentLineElement.Add(XmlElement.Create('LineID', XmlNamespaceRAM, Format(SalesCrMemoLine."Line No.")));
            CrMemoLineElement.Add(AssociatedDocumentLineElement);

            SpecifiedTradeProductElement := XmlElement.Create('SpecifiedTradeProduct', XmlNamespaceRAM);
            if SalesCrMemoLine.Type = SalesCrMemoLine.Type::Item then
                InsertGlobalID(SpecifiedTradeProductElement, SalesCrMemoLine."No.");
            if SalesCrMemoLine."No." <> '' then
                SpecifiedTradeProductElement.Add(XmlElement.Create('SellerAssignedID', XmlNamespaceRAM, SalesCrMemoLine."No."));
            if SalesCrMemoLine."Item Reference No." <> '' then
                SpecifiedTradeProductElement.Add(XmlElement.Create('BuyerAssignedID', XmlNamespaceRAM, SalesCrMemoLine."Item Reference No."));
            SpecifiedTradeProductElement.Add(XmlElement.Create('Name', XmlNamespaceRAM, SalesCrMemoLine.Description));
            if SalesCrMemoLine."Description 2" <> '' then
                SpecifiedTradeProductElement.Add(XmlElement.Create('Description', XmlNamespaceRAM, SalesCrMemoLine."Description 2"));
            CrMemoLineElement.Add(SpecifiedTradeProductElement);

            SpecifiedLineTradeAgreementElement := XmlElement.Create('SpecifiedLineTradeAgreement', XmlNamespaceRAM);
            NetPriceProductTradePriceElement := XmlElement.Create('NetPriceProductTradePrice', XmlNamespaceRAM);
            ChargeAmountElement := XmlElement.Create('ChargeAmount', XmlNamespaceRAM, FormatDecimalUnlimited(GetInvoiceLineUnitPrice(SalesCrMemoLine)));
            NetPriceProductTradePriceElement.Add(ChargeAmountElement);
            SpecifiedLineTradeAgreementElement.Add(NetPriceProductTradePriceElement);
            CrMemoLineElement.Add(SpecifiedLineTradeAgreementElement);

            SpecifiedLineTradeDeliveryElement := XmlElement.Create('SpecifiedLineTradeDelivery', XmlNamespaceRAM);
            BilledQuantityElement := CreateBilledQuantityElement(SalesCrMemoLine);
            SpecifiedLineTradeDeliveryElement.Add(BilledQuantityElement);
            CrMemoLineElement.Add(SpecifiedLineTradeDeliveryElement);

            // Trade Settlement - VAT
            SpecifiedLineTradeSettlementElement := XmlElement.Create('SpecifiedLineTradeSettlement', XmlNamespaceRAM);

            ApplicableTradeTaxElement := XmlElement.Create('ApplicableTradeTax', XmlNamespaceRAM);
            ApplicableTradeTaxElement.Add(XmlElement.Create('TypeCode', XmlNamespaceRAM, 'VAT'));
            ApplicableTradeTaxElement.Add(XmlElement.Create('CategoryCode', XmlNamespaceRAM, GetTaxCategoryID(SalesCrMemoLine."Tax Category", SalesCrMemoLine."VAT Bus. Posting Group", SalesCrMemoLine."VAT Prod. Posting Group")));
            ApplicableTradeTaxElement.Add(XmlElement.Create('RateApplicablePercent', XmlNamespaceRAM, FormatFiveDecimal(SalesCrMemoLine."VAT %")));
            SpecifiedLineTradeSettlementElement.Add(ApplicableTradeTaxElement);

            if SalesCrMemoLine."Shipment Date" <> 0D then
                InsertBillingSpecifiedPeriod(SpecifiedLineTradeSettlementElement, SalesCrMemoLine."Shipment Date", SalesCrMemoLine."Shipment Date");

            if SalesCrMemoLine."Line Discount Amount" <> 0 then
                InsertAllowanceCharge(SpecifiedLineTradeSettlementElement, 'Line Discount', GetTaxCategoryID(SalesCrMemoLine."Tax Category", SalesCrMemoLine."VAT Bus. Posting Group",
                    SalesCrMemoLine."VAT Prod. Posting Group"), SalesCrMemoLine."Line Discount Amount", SalesCrMemoLine."VAT %", false);
            InsertLineLevelItemChargeAllowanceCharges(SpecifiedLineTradeSettlementElement, SalesCrMemoLine);

            SpecifiedTradeSettlementLineMonetarySummationElement := XmlElement.Create('SpecifiedTradeSettlementLineMonetarySummation', XmlNamespaceRAM);
            SpecifiedTradeSettlementLineMonetarySummationElement.Add(XmlElement.Create('LineTotalAmount', XmlNamespaceRAM, FormatDecimal(SalesCrMemoLine.Amount + SalesCrMemoLine."Inv. Discount Amount" + GetLineLevelItemChargeAmount(SalesCrMemoLine))));
            SpecifiedLineTradeSettlementElement.Add(SpecifiedTradeSettlementLineMonetarySummationElement);

            CrMemoLineElement.Add(SpecifiedLineTradeSettlementElement);
            OnBeforeAddCrMemoLineElement(CrMemoLineElement, SalesCrMemoLine, Currency, CurrencyCode, PricesIncVAT);
            SupplyChainTradeTransactionElement.Add(CrMemoLineElement);
        end;
    end;

    local procedure InsertCreditorReference(var SettlementElement: XmlElement; PaymentMethodCode: Code[10]; CompanyBankAccountCode: Code[20]; DirectDebitMandateID: Code[35])
    var
        CreditorNo: Code[35];
    begin
        if not DEPaymentMeansHelper.IsDirectDebit(DEPaymentMeansHelper.GetEffectivePaymentMeansCode(PaymentMethodCode, DirectDebitMandateID)) then
            exit;
        CreditorNo := DEPaymentMeansHelper.GetCreditorNo(CompanyBankAccountCode);
        if CreditorNo = '' then
            exit;
        SettlementElement.Add(XmlElement.Create('CreditorReferenceID', XmlNamespaceRAM, CreditorNo));
    end;

    local procedure GetDirectDebitMandateID(PaymentMethodCode: Code[10]; DirectDebitMandateID: Code[35]): Code[35]
    begin
        if DEPaymentMeansHelper.IsDirectDebit(DEPaymentMeansHelper.GetEffectivePaymentMeansCode(PaymentMethodCode, DirectDebitMandateID)) then
            exit(DirectDebitMandateID);
        exit('');
    end;

    local procedure InsertPaymentTerms(var RootXMLNode: XmlElement; PaymentTermsCode: Code[10]; DueDate: Date; DirectDebitMandateID: Code[35])
    var
        PaymentTerms: Record "Payment Terms";
        PaymentTermsElement: XmlElement;
        PaymentTermsDescriptionElement: XmlElement;
        DueDateElement: XmlElement;
    begin
        PaymentTermsElement := XmlElement.Create('SpecifiedTradePaymentTerms', XmlNamespaceRAM);
        if PaymentTermsCode <> '' then
            if PaymentTerms.Get(PaymentTermsCode) then begin
                PaymentTermsDescriptionElement := XmlElement.Create('Description', XmlNamespaceRAM, PaymentTerms.Description);
                PaymentTermsElement.Add(PaymentTermsDescriptionElement);
            end;

        if DueDate <> 0D then begin
            DueDateElement := XmlElement.Create('DueDateDateTime', XmlNamespaceRAM);
            DueDateElement.Add(XmlElement.Create('DateTimeString', XmlNamespaceUDT, XmlAttribute.Create('format', '102'), FormatDate(DueDate)));
            PaymentTermsElement.Add(DueDateElement);
        end;
        // BT-89 Mandate reference identifier. The CII TradePaymentTerms sequence puts DirectDebitMandateID
        // after DueDateDateTime, so it is added last.
        if DirectDebitMandateID <> '' then
            PaymentTermsElement.Add(XmlElement.Create('DirectDebitMandateID', XmlNamespaceRAM, DirectDebitMandateID));
        if PaymentTermsElement.HasElements() then
            RootXMLNode.Add(PaymentTermsElement);
    end;

    local procedure InsertPaymentMethod(var RootXMLNode: XmlElement; PaymentMethodCode: Code[10]; CompanyBankAccountCode: Code[20]; DirectDebitMandateID: Code[35]; RecordVariant: Variant)
    var
        DataTypeManagement: Codeunit "Data Type Management";
        HeaderRecordRef: RecordRef;
        PaymentMethodElement, PaymentMethodTypeCodeElement : XmlElement;
        PaymentMeansCode: Code[3];
    begin
        PaymentMeansCode := DEPaymentMeansHelper.GetEffectivePaymentMeansCode(PaymentMethodCode, DirectDebitMandateID);
        PaymentMethodElement := XmlElement.Create('SpecifiedTradeSettlementPaymentMeans', XmlNamespaceRAM);
        PaymentMethodTypeCodeElement := XmlElement.Create('TypeCode', XmlNamespaceRAM, PaymentMeansCode);
        PaymentMethodElement.Add(PaymentMethodTypeCodeElement);

        case PaymentMeansCode of
            '30', '58':
                InsertCreditTransferPayment(PaymentMethodElement, CompanyBankAccountCode);
            '49', '59':
                InsertDirectDebitPayment(PaymentMethodElement, DirectDebitMandateID);
        end;

        // The original source document, so that a subscriber sees the service header and not the sales header it was transferred to.
        // The passed header is only used when InsertSupplyChainTradeTransaction is called directly, without CreateXML.
        if SourceDocumentRecordRef.Number() <> 0 then
            OnInsertPaymentMethodOnBeforeAddToRoot(PaymentMethodElement, SourceDocumentRecordRef)
        else
            if DataTypeManagement.GetRecordRef(RecordVariant, HeaderRecordRef) then
                OnInsertPaymentMethodOnBeforeAddToRoot(PaymentMethodElement, HeaderRecordRef);
        RootXMLNode.Add(PaymentMethodElement);
    end;

    local procedure InsertDirectDebitPayment(var PaymentMethodElement: XmlElement; DirectDebitMandateID: Code[35])
    var
        SEPADirectDebitMandate: Record "SEPA Direct Debit Mandate";
        CustomerBankAccount: Record "Customer Bank Account";
    begin
        // BG-17 CREDIT TRANSFER (PayeePartyCreditorFinancialAccount, PayeeSpecifiedCreditorFinancialInstitution) must not
        // be sent for direct debit (BR-DE-25-b). The creditor is identified by BT-90 CreditorReferenceID instead.

        // BT-91 PayerPartyDebtorFinancialAccount = account being charged (customer, direct debit only), resolved via the mandate.
        if DirectDebitMandateID <> '' then begin
            SEPADirectDebitMandate.SetLoadFields(SEPADirectDebitMandate."Customer No.", SEPADirectDebitMandate."Customer Bank Account Code");
            if SEPADirectDebitMandate.Get(DirectDebitMandateID) then begin
                CustomerBankAccount.SetLoadFields(CustomerBankAccount.IBAN);
                if CustomerBankAccount.Get(SEPADirectDebitMandate."Customer No.", SEPADirectDebitMandate."Customer Bank Account Code") then
                    AddDebtorAccount(PaymentMethodElement, CustomerBankAccount.IBAN);
            end;
        end;
    end;

    local procedure InsertCreditTransferPayment(var PaymentMethodElement: XmlElement; CompanyBankAccountCode: Code[20])
    var
        IBAN: Text[50];
        SWIFTCode: Code[20];
    begin
        // PayeePartyCreditorFinancialAccount = company bank account (payment recipient), for invoices and credit memos alike.
        // Customer bank data is intentionally not used as payee here, even though a customer IBAN/BIC could technically be read
        GetBankAccountPaymentDetails(CompanyBankAccountCode, IBAN, SWIFTCode);
        AddCreditorAccount(PaymentMethodElement, IBAN);
        AddCreditorFinancialInstitution(PaymentMethodElement, SWIFTCode);
    end;

    local procedure AddCreditorAccount(var PaymentMethodElement: XmlElement; IBAN: Text[50])
    var
        PaymentMethodIBANElement: XmlElement;
    begin
        if IBAN = '' then
            exit;
        PaymentMethodIBANElement := XmlElement.Create('PayeePartyCreditorFinancialAccount', XmlNamespaceRAM);
        PaymentMethodIBANElement.Add(XmlElement.Create('IBANID', XmlNamespaceRAM, GetIBAN(IBAN)));
        PaymentMethodElement.Add(PaymentMethodIBANElement);
    end;

    local procedure AddDebtorAccount(var PaymentMethodElement: XmlElement; IBAN: Text[50])
    var
        DebtorAccountElement: XmlElement;
    begin
        if IBAN = '' then
            exit;
        DebtorAccountElement := XmlElement.Create('PayerPartyDebtorFinancialAccount', XmlNamespaceRAM);
        DebtorAccountElement.Add(XmlElement.Create('IBANID', XmlNamespaceRAM, GetIBAN(IBAN)));
        PaymentMethodElement.Add(DebtorAccountElement);
    end;

    local procedure AddCreditorFinancialInstitution(var PaymentMethodElement: XmlElement; SWIFTCode: Code[20])
    var
        PaymentMethodBICElement: XmlElement;
    begin
        if SWIFTCode = '' then
            exit;
        PaymentMethodBICElement := XmlElement.Create('PayeeSpecifiedCreditorFinancialInstitution', XmlNamespaceRAM);
        PaymentMethodBICElement.Add(XmlElement.Create('BICID', XmlNamespaceRAM, GetIBAN(SWIFTCode)));
        PaymentMethodElement.Add(PaymentMethodBICElement);
    end;

    local procedure InsertInvDiscountAllowanceCharge(var RootXMLNode: XmlElement; var SalesInvLine: Record "Sales Invoice Line"; var LineDiscAmount: Dictionary of [Decimal, Decimal]; var LineAmounts: Dictionary of [Text, Decimal])
    var
        InvDiscountAmount: Decimal;
    begin
        InvDiscountAmount := LineAmounts.Get(SalesInvLine.FieldName("Inv. Discount Amount"));
        if InvDiscountAmount = 0 then
            exit;
        if SalesInvLine.FindSet() then
            repeat
                if LineDiscAmount.ContainsKey(SalesInvLine."VAT %") then begin
                    InsertAllowanceCharge(
                               RootXMLNode, 'Document discount',
                               GetTaxCategoryID(SalesInvLine."Tax Category", SalesInvLine."VAT Bus. Posting Group", SalesInvLine."VAT Prod. Posting Group"),
                               LineDiscAmount.Get(SalesInvLine."VAT %"), SalesInvLine."VAT %", true);
                    LineDiscAmount.Remove(SalesInvLine."VAT %");
                end;
            until SalesInvLine.Next() = 0;
    end;

    local procedure InsertInvDiscountAllowanceCharge(var RootXMLNode: XmlElement; var SalesCrMemoLine: Record "Sales Cr.Memo Line"; var LineDiscAmount: Dictionary of [Decimal, Decimal]; var LineAmounts: Dictionary of [Text, Decimal])
    var
        InvDiscountAmount: Decimal;
    begin
        InvDiscountAmount := LineAmounts.Get(SalesCrMemoLine.FieldName("Inv. Discount Amount"));
        if InvDiscountAmount = 0 then
            exit;
        if SalesCrMemoLine.FindSet() then
            repeat
                if LineDiscAmount.ContainsKey(SalesCrMemoLine."VAT %") then begin
                    InsertAllowanceCharge(
                               RootXMLNode, 'Document discount',
                               GetTaxCategoryID(SalesCrMemoLine."Tax Category", SalesCrMemoLine."VAT Bus. Posting Group", SalesCrMemoLine."VAT Prod. Posting Group"),
                               LineDiscAmount.Get(SalesCrMemoLine."VAT %"), SalesCrMemoLine."VAT %", true);
                    LineDiscAmount.Remove(SalesCrMemoLine."VAT %");
                end;
            until SalesCrMemoLine.Next() = 0;
    end;

    local procedure InsertAllowanceCharge(var RootXMLNode: XmlElement; AllowanceChargeReason: Text; TaxCategory: Text; Amount: Decimal; Percent: Decimal; InsertCategoryTax: Boolean)
    var
        AllowanceChargeElement: XmlElement;
    begin
        AllowanceChargeElement := XmlElement.Create('SpecifiedTradeAllowanceCharge', XmlNamespaceRAM);
        AllowanceChargeElement.Add(XmlElement.Create('ChargeIndicator', XmlNamespaceRAM, XmlElement.Create('Indicator', XmlNamespaceUDT, false)));
        AllowanceChargeElement.Add(XmlElement.Create('ActualAmount', XmlNamespaceRAM, FormatDecimal(Amount)));
        AllowanceChargeElement.Add(XmlElement.Create('Reason', XmlNamespaceRAM, AllowanceChargeReason));
        if InsertCategoryTax then
            InsertCategoryTradeTax(AllowanceChargeElement, TaxCategory, FormatFiveDecimal(Percent));
        RootXMLNode.Add(AllowanceChargeElement);
    end;

    local procedure CalculateLineAmounts(SalesInvoiceHeader: Record "Sales Invoice Header"; var SalesInvLine: Record "Sales Invoice Line"; Currency: Record Currency; var LineAmounts: Dictionary of [Text, Decimal])
    var
        TotalInvDiscountAmount: Decimal;
    begin
        repeat
            if SalesInvoiceHeader."Prices Including VAT" then
                SalesInvLine."Inv. Discount Amount" := Round(SalesInvLine."Inv. Discount Amount" / (1 + SalesInvLine."VAT %" / 100), Currency."Amount Rounding Precision");
            TotalInvDiscountAmount += SalesInvLine."Inv. Discount Amount";
        until SalesInvLine.Next() = 0;

        SalesInvLine.CalcSums(Amount, "Amount Including VAT");

        if not LineAmounts.ContainsKey(SalesInvLine.FieldName(Amount)) then
            LineAmounts.Add(SalesInvLine.FieldName(Amount), SalesInvLine.Amount);
        if not LineAmounts.ContainsKey(SalesInvLine.FieldName("Amount Including VAT")) then
            LineAmounts.Add(SalesInvLine.FieldName("Amount Including VAT"), SalesInvLine."Amount Including VAT");
        if not LineAmounts.ContainsKey(SalesInvLine.FieldName("Inv. Discount Amount")) then
            LineAmounts.Add(SalesInvLine.FieldName("Inv. Discount Amount"), TotalInvDiscountAmount);
        OnAfterCalculateInvoiceLineAmounts(SalesInvoiceHeader, SalesInvLine, Currency, LineAmounts);
    end;

    local procedure CalculateLineAmounts(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var SalesCrMemoLine: Record "Sales Cr.Memo Line"; Currency: Record Currency; var LineAmounts: Dictionary of [Text, Decimal])
    var
        TotalInvDiscountAmount: Decimal;
    begin
        repeat
            if SalesCrMemoHeader."Prices Including VAT" then
                SalesCrMemoLine."Inv. Discount Amount" := Round(SalesCrMemoLine."Inv. Discount Amount" / (1 + SalesCrMemoLine."VAT %" / 100), Currency."Amount Rounding Precision");
            TotalInvDiscountAmount += SalesCrMemoLine."Inv. Discount Amount";
        until SalesCrMemoLine.Next() = 0;

        SalesCrMemoLine.CalcSums(Amount, "Amount Including VAT");

        if not LineAmounts.ContainsKey(SalesCrMemoLine.FieldName(Amount)) then
            LineAmounts.Add(SalesCrMemoLine.FieldName(Amount), SalesCrMemoLine.Amount);
        if not LineAmounts.ContainsKey(SalesCrMemoLine.FieldName("Amount Including VAT")) then
            LineAmounts.Add(SalesCrMemoLine.FieldName("Amount Including VAT"), SalesCrMemoLine."Amount Including VAT");
        if not LineAmounts.ContainsKey(SalesCrMemoLine.FieldName("Inv. Discount Amount")) then
            LineAmounts.Add(SalesCrMemoLine.FieldName("Inv. Discount Amount"), TotalInvDiscountAmount);
        OnAfterCalculateCrMemoLineAmounts(SalesCrMemoHeader, SalesCrMemoLine, Currency, LineAmounts);
    end;

    local procedure ExcludeVAT(var SalesInvLine: Record "Sales Invoice Line"; RoundingPrecision: Decimal)
    begin
        SalesInvLine."Line Discount Amount" := Round(SalesInvLine."Line Discount Amount" / (1 + SalesInvLine."VAT %" / 100), RoundingPrecision);
        SalesInvLine."Unit Price" := SalesInvLine."Unit Price" / (1 + SalesInvLine."VAT %" / 100);
        SalesInvLine."Inv. Discount Amount" := Round(SalesInvLine."Inv. Discount Amount" / (1 + SalesInvLine."VAT %" / 100), RoundingPrecision);
    end;

    local procedure ExcludeVAT(var SalesCrMemoLine: Record "Sales Cr.Memo Line"; RoundingPrecision: Decimal)
    begin
        SalesCrMemoLine."Line Discount Amount" := Round(SalesCrMemoLine."Line Discount Amount" / (1 + SalesCrMemoLine."VAT %" / 100), RoundingPrecision);
        SalesCrMemoLine."Unit Price" := SalesCrMemoLine."Unit Price" / (1 + SalesCrMemoLine."VAT %" / 100);
        SalesCrMemoLine."Inv. Discount Amount" := Round(SalesCrMemoLine."Inv. Discount Amount" / (1 + SalesCrMemoLine."VAT %" / 100), RoundingPrecision);
    end;

    local procedure InsertVATAmounts(var SalesInvLine: Record "Sales Invoice Line"; var LineVATAmount: Dictionary of [Decimal, Decimal]; var LineAmount: Dictionary of [Decimal, Decimal]; var LineDiscAmount: Dictionary of [Decimal, Decimal]; PricesIncVAT: Boolean; Currency: Record Currency)
    begin
        if SalesInvLine.FindSet() then
            repeat
                AddAmountForVAT(SalesInvLine."VAT %", SalesInvLine."Amount Including VAT" - SalesInvLine.Amount, LineVATAmount);
                AddAmountForVAT(SalesInvLine."VAT %", SalesInvLine.Amount, LineAmount);
                if PricesIncVAT then
                    ExcludeVAT(SalesInvLine, Currency."Amount Rounding Precision");
                AddAmountForVAT(SalesInvLine."VAT %", SalesInvLine."Inv. Discount Amount", LineDiscAmount);
            until SalesInvLine.Next() = 0;
    end;

    local procedure InsertVATAmounts(var SalesCrMemoLine: Record "Sales Cr.Memo Line"; var LineVATAmount: Dictionary of [Decimal, Decimal]; var LineAmount: Dictionary of [Decimal, Decimal]; var LineDiscAmount: Dictionary of [Decimal, Decimal]; PricesIncVAT: Boolean; Currency: Record Currency)
    begin
        if SalesCrMemoLine.FindSet() then
            repeat
                AddAmountForVAT(SalesCrMemoLine."VAT %", SalesCrMemoLine."Amount Including VAT" - SalesCrMemoLine.Amount, LineVATAmount);
                AddAmountForVAT(SalesCrMemoLine."VAT %", SalesCrMemoLine.Amount, LineAmount);
                if PricesIncVAT then
                    ExcludeVAT(SalesCrMemoLine, Currency."Amount Rounding Precision");
                AddAmountForVAT(SalesCrMemoLine."VAT %", SalesCrMemoLine."Inv. Discount Amount", LineDiscAmount);
            until SalesCrMemoLine.Next() = 0;
    end;

    local procedure AddAmountForVAT(VATPercent: Decimal; NewAmount: Decimal; var TotalAmounts: Dictionary of [Decimal, Decimal])
    begin
        if not TotalAmounts.ContainsKey(VATPercent) then
            TotalAmounts.Add(VATPercent, NewAmount)
        else
            TotalAmounts.Set(VATPercent, TotalAmounts.Get(VATPercent) + NewAmount);
    end;

    /// <summary>
    /// Returns the document the buyer e-mail and buyer electronic address are resolved for: the source document
    /// of the export (for example the posted service invoice), so the report selection usage and the subscribers of
    /// OnAfterGetBuyerElectronicAddress see the same document as in the check. Falls back to the given header.
    /// </summary>
    local procedure GetBuyerSourceDocument(DocumentHeader: Variant): Variant
    begin
        if SourceDocumentRecordRef.Number() <> 0 then
            exit(SourceDocumentRecordRef);
        exit(DocumentHeader);
    end;

    local procedure GetBuyerReference(RecordVariant: Variant): Text
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        DataTypeManagement: Codeunit "Data Type Management";
        HeaderRecordRef: RecordRef;
        BuyerReferenceFieldRef: FieldRef;
        CustomerNoFieldRef: FieldRef;
        YourReferenceFieldRef: FieldRef;
        BuyerReference: Text[100];
        BillToCustomerNo: Code[20];
        YourReference: Text[35];
    begin
        if not DataTypeManagement.GetRecordRef(RecordVariant, HeaderRecordRef) then
            exit('');
        if not (HeaderRecordRef.Number() in
            [Database::"Sales Invoice Header",
            Database::"Sales Cr.Memo Header",
            Database::"Service Invoice Header",
            Database::"Service Cr.Memo Header"])
        then
            exit('');
        BuyerReferenceFieldRef := HeaderRecordRef.Field(SalesInvoiceHeader.FieldNo("Buyer Reference"));
        CustomerNoFieldRef := HeaderRecordRef.Field(SalesInvoiceHeader.FieldNo("Bill-to Customer No."));
        YourReferenceFieldRef := HeaderRecordRef.Field(SalesInvoiceHeader.FieldNo("Your Reference"));
        BuyerReference := BuyerReferenceFieldRef.Value();
        BillToCustomerNo := CustomerNoFieldRef.Value();
        YourReference := YourReferenceFieldRef.Value();
        exit(EDocumentDEHelper.GetBuyerReferenceValue(BuyerReference, BillToCustomerNo, YourReference));
    end;

    local procedure GetIBAN(IBAN: Text[50]) IBANFormatted: Text[50]
    begin
        // Format IBAN to remove spaces and ensure it is in uppercase
        if IBAN = '' then
            exit('');
        IBANFormatted := UpperCase(DelChr(IBAN, '=', ' '));
        exit(CopyStr(IBANFormatted, 1, 50));
    end;

    local procedure GetSellerPostalAddr(RespCentercode: Code[10]; var StreetName: Text; var SupplierAdditionalStreetName: Text; var CityName: Text; var PostalZone: Text; var CountryRegionCode: Code[10])
    var
        RespCenter: Record "Responsibility Center";
    begin
        if RespCenter.Get(RespCentercode) then begin
            StreetName := RespCenter.Address;
            SupplierAdditionalStreetName := RespCenter."Address 2";
            CityName := RespCenter.City;
            PostalZone := RespCenter."Post Code";
            CountryRegionCode := GetCountryRegionCode(RespCenter."Country/Region Code");
            exit;
        end;
        StreetName := CompanyInformation.Address;
        SupplierAdditionalStreetName := CompanyInformation."Address 2";
        CityName := CompanyInformation.City;
        PostalZone := CompanyInformation."Post Code";
        CountryRegionCode := CompanyInformation."Country/Region Code";
    end;

    local procedure GetSellerContactInfo(SalesInvoiceHeader: Record "Sales Invoice Header"; var ContactName: Text; var PhoneNumber: Text; var EmailAddress: Text)
    begin
        if SetSellerContactFromSalesPerson(SalesInvoiceHeader."Salesperson Code", ContactName, PhoneNumber, EmailAddress) then
            exit;
        SetSellerContactFromCompanyInformation(ContactName, PhoneNumber, EmailAddress);
    end;

    local procedure GetSellerContactInfo(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var ContactName: Text; var PhoneNumber: Text; var EmailAddress: Text)
    begin
        if SetSellerContactFromSalesPerson(SalesCrMemoHeader."Salesperson Code", ContactName, PhoneNumber, EmailAddress) then
            exit;
        SetSellerContactFromCompanyInformation(ContactName, PhoneNumber, EmailAddress);
    end;

    local procedure SetSellerContactFromSalesPerson(SalesPersonCode: Code[20]; var ContactName: Text; var PhoneNumber: Text; var EmailAddress: Text): Boolean
    var
        Salesperson: Record "Salesperson/Purchaser";
    begin
        if SalesPersonCode = '' then
            exit(false);
        Salesperson.SetLoadFields(Name, "Phone No.", "E-Mail");
        if not Salesperson.Get(SalesPersonCode) then
            exit(false);
        ContactName := Salesperson.Name;
        PhoneNumber := Salesperson."Phone No.";
        EmailAddress := Salesperson."E-Mail";
        exit(true);
    end;

    local procedure SetSellerContactFromCompanyInformation(var ContactName: Text; var PhoneNumber: Text; var EmailAddress: Text)
    begin
        ContactName := CompanyInformation."Contact Person";
        PhoneNumber := CompanyInformation."Phone No.";
        EmailAddress := CompanyInformation."E-Mail";
    end;

    #region ItemCharge
    local procedure ClassifyItemCharges(SalesInvoiceHeader: Record "Sales Invoice Header"; var SalesInvLine: Record "Sales Invoice Line")
    var
        ChargeSalesInvLine: Record "Sales Invoice Line";
        TargetSalesInvLine: Record "Sales Invoice Line";
        Structure: Enum "Item Charge E-Doc. Structure";
        ExportedLineExists: Boolean;
    begin
        ClearItemChargeClassification();

        ChargeSalesInvLine.CopyFilters(SalesInvLine);
        ChargeSalesInvLine.SetRange(Type, ChargeSalesInvLine.Type::"Charge (Item)");
        if not ChargeSalesInvLine.FindSet() then
            exit;

        ExportedLineExists := ExportedNonChargeLineExists(SalesInvLine);

        repeat
            Structure := EDocItemChargeMapping.GetItemChargeStructure(EDocumentService, SalesInvoiceHeader, ChargeSalesInvLine, TargetSalesInvLine);
            // The export skips lines that the classification cannot see, such as lines without a number, without a
            // quantity, or removed by a subscriber. Turning the item charges into allowances/charges would then leave
            // the document without any invoice line, which BR-16 does not allow.
            if not ExportedLineExists then
                Structure := Structure::"Line with Unit Code";
            // A line level allowance/charge needs an invoice line to live in. Without one it degrades to document level, so that the charge is never lost.
            if (Structure = Structure::"Line Allowance/Charge") and not IsExportedLine(SalesInvLine, TargetSalesInvLine."Line No.") then
                Structure := Structure::"Document Allowance/Charge";
            ItemChargeStructures.Add(ChargeSalesInvLine."Line No.", Structure.AsInteger());
            if Structure = Structure::"Line Allowance/Charge" then
                AddLineLevelItemCharge(TargetSalesInvLine."Line No.", ChargeSalesInvLine."Line No.", ChargeSalesInvLine.Amount);
        until ChargeSalesInvLine.Next() = 0;
    end;

    local procedure ClassifyItemCharges(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var SalesCrMemoLine: Record "Sales Cr.Memo Line")
    var
        ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line";
        TargetSalesCrMemoLine: Record "Sales Cr.Memo Line";
        Structure: Enum "Item Charge E-Doc. Structure";
        ExportedLineExists: Boolean;
    begin
        ClearItemChargeClassification();

        ChargeSalesCrMemoLine.CopyFilters(SalesCrMemoLine);
        ChargeSalesCrMemoLine.SetRange(Type, ChargeSalesCrMemoLine.Type::"Charge (Item)");
        if not ChargeSalesCrMemoLine.FindSet() then
            exit;

        ExportedLineExists := ExportedNonChargeLineExists(SalesCrMemoLine);

        repeat
            Structure := EDocItemChargeMapping.GetItemChargeStructure(EDocumentService, SalesCrMemoHeader, ChargeSalesCrMemoLine, TargetSalesCrMemoLine);
            // The export skips lines that the classification cannot see, such as lines without a number, without a
            // quantity, or removed by a subscriber. Turning the item charges into allowances/charges would then leave
            // the document without any credit memo line, which BR-16 does not allow.
            if not ExportedLineExists then
                Structure := Structure::"Line with Unit Code";
            // A line level allowance/charge needs a credit memo line to live in. Without one it degrades to document level, so that the charge is never lost.
            if (Structure = Structure::"Line Allowance/Charge") and not IsExportedLine(SalesCrMemoLine, TargetSalesCrMemoLine."Line No.") then
                Structure := Structure::"Document Allowance/Charge";
            ItemChargeStructures.Add(ChargeSalesCrMemoLine."Line No.", Structure.AsInteger());
            if Structure = Structure::"Line Allowance/Charge" then
                AddLineLevelItemCharge(TargetSalesCrMemoLine."Line No.", ChargeSalesCrMemoLine."Line No.", ChargeSalesCrMemoLine.Amount);
        until ChargeSalesCrMemoLine.Next() = 0;
    end;

    local procedure ClearItemChargeClassification()
    begin
        Clear(ItemChargeStructures);
        Clear(LineLevelItemChargeAmounts);
        Clear(LineLevelItemChargeLineNos);
    end;

    local procedure AddLineLevelItemCharge(TargetLineNo: Integer; ChargeLineNo: Integer; ChargeAmount: Decimal)
    var
        ChargeLineNos: List of [Integer];
    begin
        if LineLevelItemChargeAmounts.ContainsKey(TargetLineNo) then
            LineLevelItemChargeAmounts.Set(TargetLineNo, LineLevelItemChargeAmounts.Get(TargetLineNo) + ChargeAmount)
        else
            LineLevelItemChargeAmounts.Add(TargetLineNo, ChargeAmount);

        if not LineLevelItemChargeLineNos.Get(TargetLineNo, ChargeLineNos) then
            LineLevelItemChargeLineNos.Add(TargetLineNo, ChargeLineNos);
        ChargeLineNos.Add(ChargeLineNo);
    end;

    local procedure ExportedNonChargeLineExists(var SalesInvLine: Record "Sales Invoice Line"): Boolean
    var
        ExportedSalesInvLine: Record "Sales Invoice Line";
    begin
        ExportedSalesInvLine.CopyFilters(SalesInvLine);
        ExportedSalesInvLine.SetFilter(Type, '<>%1', ExportedSalesInvLine.Type::"Charge (Item)");
        exit(not ExportedSalesInvLine.IsEmpty());
    end;

    local procedure ExportedNonChargeLineExists(var SalesCrMemoLine: Record "Sales Cr.Memo Line"): Boolean
    var
        ExportedSalesCrMemoLine: Record "Sales Cr.Memo Line";
    begin
        ExportedSalesCrMemoLine.CopyFilters(SalesCrMemoLine);
        ExportedSalesCrMemoLine.SetFilter(Type, '<>%1', ExportedSalesCrMemoLine.Type::"Charge (Item)");
        exit(not ExportedSalesCrMemoLine.IsEmpty());
    end;

    local procedure IsExportedLine(var SalesInvLine: Record "Sales Invoice Line"; LineNo: Integer): Boolean
    var
        ExportedSalesInvLine: Record "Sales Invoice Line";
    begin
        if LineNo = 0 then
            exit(false);
        ExportedSalesInvLine.CopyFilters(SalesInvLine);
        ExportedSalesInvLine.SetRange("Line No.", LineNo);
        exit(not ExportedSalesInvLine.IsEmpty());
    end;

    local procedure IsExportedLine(var SalesCrMemoLine: Record "Sales Cr.Memo Line"; LineNo: Integer): Boolean
    var
        ExportedSalesCrMemoLine: Record "Sales Cr.Memo Line";
    begin
        if LineNo = 0 then
            exit(false);
        ExportedSalesCrMemoLine.CopyFilters(SalesCrMemoLine);
        ExportedSalesCrMemoLine.SetRange("Line No.", LineNo);
        exit(not ExportedSalesCrMemoLine.IsEmpty());
    end;

    local procedure InsertItemChargeAllowanceCharges(var SettlementElement: XmlElement; var SalesInvLine: Record "Sales Invoice Line")
    var
        ChargeSalesInvLine: Record "Sales Invoice Line";
    begin
        if ItemChargeStructures.Count() = 0 then
            exit;

        ChargeSalesInvLine.CopyFilters(SalesInvLine);
        ChargeSalesInvLine.SetRange(Type, ChargeSalesInvLine.Type::"Charge (Item)");
        if not ChargeSalesInvLine.FindSet() then
            exit;

        repeat
            if IsDocumentLevelItemCharge(ChargeSalesInvLine."Line No.") then
                InsertItemChargeAllowanceCharge(SettlementElement, ChargeSalesInvLine, true);
        until ChargeSalesInvLine.Next() = 0;
    end;

    local procedure InsertItemChargeAllowanceCharges(var SettlementElement: XmlElement; var SalesCrMemoLine: Record "Sales Cr.Memo Line")
    var
        ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line";
    begin
        if ItemChargeStructures.Count() = 0 then
            exit;

        ChargeSalesCrMemoLine.CopyFilters(SalesCrMemoLine);
        ChargeSalesCrMemoLine.SetRange(Type, ChargeSalesCrMemoLine.Type::"Charge (Item)");
        if not ChargeSalesCrMemoLine.FindSet() then
            exit;

        repeat
            if IsDocumentLevelItemCharge(ChargeSalesCrMemoLine."Line No.") then
                InsertItemChargeAllowanceCharge(SettlementElement, ChargeSalesCrMemoLine, true);
        until ChargeSalesCrMemoLine.Next() = 0;
    end;

    local procedure InsertLineLevelItemChargeAllowanceCharges(var LineTradeSettlementElement: XmlElement; var SalesInvLine: Record "Sales Invoice Line")
    var
        ChargeSalesInvLine: Record "Sales Invoice Line";
        ChargeLineNos: List of [Integer];
        ChargeLineNo: Integer;
    begin
        if not LineLevelItemChargeLineNos.Get(SalesInvLine."Line No.", ChargeLineNos) then
            exit;

        foreach ChargeLineNo in ChargeLineNos do begin
            ChargeSalesInvLine.Get(SalesInvLine."Document No.", ChargeLineNo);
            InsertItemChargeAllowanceCharge(LineTradeSettlementElement, ChargeSalesInvLine, false);
        end;
    end;

    local procedure InsertLineLevelItemChargeAllowanceCharges(var LineTradeSettlementElement: XmlElement; var SalesCrMemoLine: Record "Sales Cr.Memo Line")
    var
        ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line";
        ChargeLineNos: List of [Integer];
        ChargeLineNo: Integer;
    begin
        if not LineLevelItemChargeLineNos.Get(SalesCrMemoLine."Line No.", ChargeLineNos) then
            exit;

        foreach ChargeLineNo in ChargeLineNos do begin
            ChargeSalesCrMemoLine.Get(SalesCrMemoLine."Document No.", ChargeLineNo);
            InsertItemChargeAllowanceCharge(LineTradeSettlementElement, ChargeSalesCrMemoLine, false);
        end;
    end;

    local procedure InsertItemChargeAllowanceCharge(var ParentXMLNode: XmlElement; ChargeSalesInvLine: Record "Sales Invoice Line"; InsertCategoryTax: Boolean)
    var
        AllowanceChargeElement: XmlElement;
        ReasonCode: Code[10];
        ReasonText: Text[100];
    begin
        GetItemChargeReason(ChargeSalesInvLine, ReasonCode, ReasonText);
        AllowanceChargeElement := XmlElement.Create('SpecifiedTradeAllowanceCharge', XmlNamespaceRAM);
        AllowanceChargeElement.Add(
            XmlElement.Create('ChargeIndicator', XmlNamespaceRAM,
                XmlElement.Create('Indicator', XmlNamespaceUDT, EDocumentDEHelper.IsCharge(ChargeSalesInvLine.Amount))));
        AllowanceChargeElement.Add(XmlElement.Create('ActualAmount', XmlNamespaceRAM, FormatDecimal(EDocumentDEHelper.GetReportedAmount(ChargeSalesInvLine.Amount))));
        if ReasonCode <> '' then
            AllowanceChargeElement.Add(XmlElement.Create('ReasonCode', XmlNamespaceRAM, ReasonCode));
        AllowanceChargeElement.Add(XmlElement.Create('Reason', XmlNamespaceRAM, ReasonText));
        if InsertCategoryTax then
            InsertCategoryTradeTax(
                AllowanceChargeElement,
                GetTaxCategoryID(ChargeSalesInvLine."Tax Category", ChargeSalesInvLine."VAT Bus. Posting Group", ChargeSalesInvLine."VAT Prod. Posting Group"),
                FormatFiveDecimal(ChargeSalesInvLine."VAT %"));
        ParentXMLNode.Add(AllowanceChargeElement);
    end;

    local procedure InsertItemChargeAllowanceCharge(var ParentXMLNode: XmlElement; ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line"; InsertCategoryTax: Boolean)
    var
        AllowanceChargeElement: XmlElement;
        ReasonCode: Code[10];
        ReasonText: Text[100];
    begin
        GetItemChargeReason(ChargeSalesCrMemoLine, ReasonCode, ReasonText);
        AllowanceChargeElement := XmlElement.Create('SpecifiedTradeAllowanceCharge', XmlNamespaceRAM);
        AllowanceChargeElement.Add(
            XmlElement.Create('ChargeIndicator', XmlNamespaceRAM,
                XmlElement.Create('Indicator', XmlNamespaceUDT, EDocumentDEHelper.IsCharge(ChargeSalesCrMemoLine.Amount))));
        AllowanceChargeElement.Add(XmlElement.Create('ActualAmount', XmlNamespaceRAM, FormatDecimal(EDocumentDEHelper.GetReportedAmount(ChargeSalesCrMemoLine.Amount))));
        if ReasonCode <> '' then
            AllowanceChargeElement.Add(XmlElement.Create('ReasonCode', XmlNamespaceRAM, ReasonCode));
        AllowanceChargeElement.Add(XmlElement.Create('Reason', XmlNamespaceRAM, ReasonText));
        if InsertCategoryTax then
            InsertCategoryTradeTax(
                AllowanceChargeElement,
                GetTaxCategoryID(ChargeSalesCrMemoLine."Tax Category", ChargeSalesCrMemoLine."VAT Bus. Posting Group", ChargeSalesCrMemoLine."VAT Prod. Posting Group"),
                FormatFiveDecimal(ChargeSalesCrMemoLine."VAT %"));
        ParentXMLNode.Add(AllowanceChargeElement);
    end;

    local procedure GetItemChargeReason(ChargeSalesInvLine: Record "Sales Invoice Line"; var ReasonCode: Code[10]; var ReasonText: Text[100])
    begin
        EDocItemChargeMapping.GetItemChargeReason(ChargeSalesInvLine."No.", ReasonCode, ReasonText);
        if ReasonText = '' then
            ReasonText := ChargeSalesInvLine.Description;
        if (ReasonText = '') and (ReasonCode = '') then
            ReasonText := ChargeSalesInvLine."No.";
    end;

    local procedure GetItemChargeReason(ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line"; var ReasonCode: Code[10]; var ReasonText: Text[100])
    begin
        EDocItemChargeMapping.GetItemChargeReason(ChargeSalesCrMemoLine."No.", ReasonCode, ReasonText);
        if ReasonText = '' then
            ReasonText := ChargeSalesCrMemoLine.Description;
        if (ReasonText = '') and (ReasonCode = '') then
            ReasonText := ChargeSalesCrMemoLine."No.";
    end;

    local procedure GetDocumentLevelItemChargeTotals(var SalesInvLine: Record "Sales Invoice Line"; var TotalChargeAmount: Decimal; var TotalAllowanceAmount: Decimal)
    var
        ChargeSalesInvLine: Record "Sales Invoice Line";
    begin
        TotalChargeAmount := 0;
        TotalAllowanceAmount := 0;
        if ItemChargeStructures.Count() = 0 then
            exit;

        ChargeSalesInvLine.CopyFilters(SalesInvLine);
        ChargeSalesInvLine.SetRange(Type, ChargeSalesInvLine.Type::"Charge (Item)");
        if not ChargeSalesInvLine.FindSet() then
            exit;

        repeat
            if IsDocumentLevelItemCharge(ChargeSalesInvLine."Line No.") then
                if EDocumentDEHelper.IsCharge(ChargeSalesInvLine.Amount) then
                    TotalChargeAmount += EDocumentDEHelper.GetReportedAmount(ChargeSalesInvLine.Amount)
                else
                    TotalAllowanceAmount += EDocumentDEHelper.GetReportedAmount(ChargeSalesInvLine.Amount);
        until ChargeSalesInvLine.Next() = 0;
    end;

    local procedure GetDocumentLevelItemChargeTotals(var SalesCrMemoLine: Record "Sales Cr.Memo Line"; var TotalChargeAmount: Decimal; var TotalAllowanceAmount: Decimal)
    var
        ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line";
    begin
        TotalChargeAmount := 0;
        TotalAllowanceAmount := 0;
        if ItemChargeStructures.Count() = 0 then
            exit;

        ChargeSalesCrMemoLine.CopyFilters(SalesCrMemoLine);
        ChargeSalesCrMemoLine.SetRange(Type, ChargeSalesCrMemoLine.Type::"Charge (Item)");
        if not ChargeSalesCrMemoLine.FindSet() then
            exit;

        repeat
            if IsDocumentLevelItemCharge(ChargeSalesCrMemoLine."Line No.") then
                if EDocumentDEHelper.IsCharge(ChargeSalesCrMemoLine.Amount) then
                    TotalChargeAmount += EDocumentDEHelper.GetReportedAmount(ChargeSalesCrMemoLine.Amount)
                else
                    TotalAllowanceAmount += EDocumentDEHelper.GetReportedAmount(ChargeSalesCrMemoLine.Amount);
        until ChargeSalesCrMemoLine.Next() = 0;
    end;

    local procedure GetLineLevelItemChargeAmount(var SalesInvLine: Record "Sales Invoice Line") TotalChargeAmount: Decimal
    begin
        if not LineLevelItemChargeAmounts.Get(SalesInvLine."Line No.", TotalChargeAmount) then
            exit(0);
    end;

    local procedure GetLineLevelItemChargeAmount(var SalesCrMemoLine: Record "Sales Cr.Memo Line") TotalChargeAmount: Decimal
    begin
        if not LineLevelItemChargeAmounts.Get(SalesCrMemoLine."Line No.", TotalChargeAmount) then
            exit(0);
    end;

    local procedure CreateBilledQuantityElement(SalesInvoiceLine: Record "Sales Invoice Line") BilledQuantityElement: XmlElement
    begin
        if IsItemChargeInvoiceLine(SalesInvoiceLine."Line No.") then begin
            BilledQuantityElement := XmlElement.Create('BilledQuantity', XmlNamespaceRAM, FormatDecimalUnlimited(EDocItemChargeMapping.GetFallbackQuantity(GetLineNetAmount(SalesInvoiceLine))));
            BilledQuantityElement.SetAttribute('unitCode', EDocItemChargeMapping.GetFallbackUnitOfMeasureCode(SalesInvoiceLine."No."));
            exit;
        end;

        BilledQuantityElement := XmlElement.Create('BilledQuantity', XmlNamespaceRAM, FormatDecimalUnlimited(SalesInvoiceLine.Quantity));
        BilledQuantityElement.SetAttribute('unitCode', GetLineUoMCode(SalesInvoiceLine));
    end;

    local procedure CreateBilledQuantityElement(SalesCrMemoLine: Record "Sales Cr.Memo Line") BilledQuantityElement: XmlElement
    begin
        if IsItemChargeInvoiceLine(SalesCrMemoLine."Line No.") then begin
            BilledQuantityElement := XmlElement.Create('BilledQuantity', XmlNamespaceRAM, FormatDecimalUnlimited(EDocItemChargeMapping.GetFallbackQuantity(GetLineNetAmount(SalesCrMemoLine))));
            BilledQuantityElement.SetAttribute('unitCode', EDocItemChargeMapping.GetFallbackUnitOfMeasureCode(SalesCrMemoLine."No."));
            exit;
        end;

        BilledQuantityElement := XmlElement.Create('BilledQuantity', XmlNamespaceRAM, FormatDecimalUnlimited(SalesCrMemoLine.Quantity));
        BilledQuantityElement.SetAttribute('unitCode', GetLineUoMCode(SalesCrMemoLine));
    end;

    local procedure GetInvoiceLineUnitPrice(SalesInvoiceLine: Record "Sales Invoice Line"): Decimal
    begin
        if not IsItemChargeInvoiceLine(SalesInvoiceLine."Line No.") then
            exit(SalesInvoiceLine."Unit Price");

        exit(EDocItemChargeMapping.GetFallbackUnitPrice(GetLineNetAmount(SalesInvoiceLine)));
    end;

    local procedure GetInvoiceLineUnitPrice(SalesCrMemoLine: Record "Sales Cr.Memo Line"): Decimal
    begin
        if not IsItemChargeInvoiceLine(SalesCrMemoLine."Line No.") then
            exit(SalesCrMemoLine."Unit Price");

        exit(EDocItemChargeMapping.GetFallbackUnitPrice(GetLineNetAmount(SalesCrMemoLine)));
    end;

    local procedure GetLineNetAmount(SalesInvoiceLine: Record "Sales Invoice Line"): Decimal
    begin
        exit(SalesInvoiceLine.Amount + SalesInvoiceLine."Inv. Discount Amount");
    end;

    local procedure GetLineNetAmount(SalesCrMemoLine: Record "Sales Cr.Memo Line"): Decimal
    begin
        exit(SalesCrMemoLine.Amount + SalesCrMemoLine."Inv. Discount Amount");
    end;

    local procedure IsItemChargeAllowanceCharge(LineNo: Integer): Boolean
    var
        Structure: Enum "Item Charge E-Doc. Structure";
    begin
        if not TryGetItemChargeStructure(LineNo, Structure) then
            exit(false);
        exit(Structure <> Structure::"Line with Unit Code");
    end;

    local procedure IsItemChargeInvoiceLine(LineNo: Integer): Boolean
    var
        Structure: Enum "Item Charge E-Doc. Structure";
    begin
        if not TryGetItemChargeStructure(LineNo, Structure) then
            exit(false);
        exit(Structure = Structure::"Line with Unit Code");
    end;

    local procedure IsDocumentLevelItemCharge(LineNo: Integer): Boolean
    var
        Structure: Enum "Item Charge E-Doc. Structure";
    begin
        if not TryGetItemChargeStructure(LineNo, Structure) then
            exit(false);
        exit(Structure = Structure::"Document Allowance/Charge");
    end;

    local procedure TryGetItemChargeStructure(LineNo: Integer; var Structure: Enum "Item Charge E-Doc. Structure"): Boolean
    begin
        if not ItemChargeStructures.ContainsKey(LineNo) then
            exit(false);
        Structure := Enum::"Item Charge E-Doc. Structure".FromInteger(ItemChargeStructures.Get(LineNo));
        exit(true);
    end;
    #endregion

    #region CommonFunctions
    local procedure GetSetups()
    begin
        CompanyInformation.Get();
        GeneralLedgerSetup.Get();
        OnAfterGetSetups(CompanyInformation, GeneralLedgerSetup);
    end;

    procedure FormatDate(VarDate: Date): Text[20];
    begin
        if VarDate = 0D then
            exit('17530101');
        exit(Format(VarDate, 0, '<Year4><Month,2><Day,2>'));
    end;

    procedure FormatDecimal(VarDecimal: Decimal): Text
    var
        TypeHelper: Codeunit "Type Helper";
    begin
        exit(Format(VarDecimal, 0, TypeHelper.GetXMLAmountFormatWithTwoDecimalPlaces()))
    end;

    procedure FormatDecimalUnlimited(VarDecimal: Decimal): Text
    begin
        exit(Format(VarDecimal, 0, 9));
    end;

#if not CLEAN29
    [Obsolete('FormatFourDecimal is no longer used internally. Quantity and unit price fields are now exported with unlimited precision per EN 16931. For VAT percentages, use FormatFiveDecimal. For quantity and unit price, use FormatDecimalUnlimited.', '29.0')]
    procedure FormatFourDecimal(VarDecimal: Decimal): Text
    begin
        exit(Format(VarDecimal, 0, '<Precision,4:4><Standard Format,9>'));
    end;
#endif

    procedure FormatFiveDecimal(VarDecimal: Decimal): Text
    begin
        exit(Format(Round(VarDecimal, 0.00001), 0, 9));
    end;

    procedure GetUoMCode(UoMCode: Code[10]): Text;
    var
        UnitofMeasure: Record "Unit of Measure";
    begin
        if not UnitofMeasure.Get(UoMCode) then
            exit(Format(UoMCode));
        if UnitofMeasure."International Standard Code" <> '' then
            exit(UnitofMeasure."International Standard Code");
        exit(UoMCode);
    end;

    local procedure GetLineUoMCode(SalesInvoiceLine: Record "Sales Invoice Line"): Text
    begin
        if IsUoMCodeOptional(SalesInvoiceLine.Type, SalesInvoiceLine."Unit of Measure Code") then
            exit(UnitCodeOneTok);
        SalesInvoiceLine.TestField("Unit of Measure Code");
        exit(GetMappedUoMCode(SalesInvoiceLine."Unit of Measure Code"));
    end;

    local procedure GetLineUoMCode(SalesCrMemoLine: Record "Sales Cr.Memo Line"): Text
    begin
        if IsUoMCodeOptional(SalesCrMemoLine.Type, SalesCrMemoLine."Unit of Measure Code") then
            exit(UnitCodeOneTok);
        SalesCrMemoLine.TestField("Unit of Measure Code");
        exit(GetMappedUoMCode(SalesCrMemoLine."Unit of Measure Code"));
    end;

    local procedure GetMappedUoMCode(UoMCode: Code[10]): Text
    var
        UnitofMeasure: Record "Unit of Measure";
    begin
        UnitofMeasure.Get(UoMCode);
        UnitofMeasure.TestField("International Standard Code");
        exit(UnitofMeasure."International Standard Code");
    end;

    local procedure IsUoMCodeOptional(LineType: Enum "Sales Line Type"; UoMCode: Code[10]): Boolean
    begin
        exit((UoMCode = '') and (LineType in [LineType::"G/L Account", LineType::"Fixed Asset"]));
    end;

    local procedure GetCurrencyCode(DocumentCurrencyCode: Code[10]; var Currency: Record Currency): Code[10]
    begin
        if DocumentCurrencyCode = '' then begin
            Currency.InitRoundingPrecision();
            exit(GeneralLedgerSetup."LCY Code");
        end else begin
            Currency.Get(DocumentCurrencyCode);
            Currency.TestField("Amount Rounding Precision");
            Currency.TestField("Unit-Amount Rounding Precision");
            exit(DocumentCurrencyCode);
        end;
    end;

    local procedure GetCountryRegionCode(CountryRegionCode: Code[10]): Code[10]
    begin
        if CountryRegionCode <> '' then
            exit(CountryRegionCode);

        CompanyInformation.TestField("Country/Region Code");
        exit(CompanyInformation."Country/Region Code");
    end;

    local procedure GetCountryISOCode(CountryRegionCode: Code[10]): Code[2]
    var
        CountryRegion: Record "Country/Region";
    begin
        CountryRegion.Get(CountryRegionCode);
        exit(CountryRegion."ISO Code");
    end;

    procedure GetVATRegistrationNo(VATRegistrationNo: Text[20]; CountryRegionCode: Code[10]): Text[30];
    begin
        if CountryRegionCode = '' then
            CountryRegionCode := GetCountryRegionCode(CountryRegionCode);
        if CopyStr(VATRegistrationNo, 1, 2) <> CountryRegionCode then
            exit(CountryRegionCode + VATRegistrationNo);
        exit(VATRegistrationNo);
    end;

    local procedure GetTaxCategoryID(TaxCategory: Code[10]; VATBusPostingGroup: Code[20]; VATProductPostingGroup: Code[20]): Text[10];
    var
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        if TaxCategory <> '' then
            exit(TaxCategory);
        if not VATPostingSetup.Get(VATBusPostingGroup, VATProductPostingGroup) then
            exit('');
        exit(VATPostingSetup."Tax Category");
    end;

    procedure SetEDocumentService(NewEDocumentService: Record "E-Document Service")
    begin
        EDocumentService := NewEDocumentService;
#if not CLEAN30
        EDocumentServiceProvided := true;
#endif
    end;

    local procedure ResetProvidedService()
    begin
        // Clear the per-instance service state at the end of every run so a reused instance never carries
        // the service provided for an earlier export into a later export that does not provide one.
        Clear(EDocumentService);
#if not CLEAN30
        EDocumentServiceProvided := false;
#endif
    end;

#if not CLEAN30
#pragma warning disable AA0228, AL0432
    [Obsolete('The triggering E-Document Service is now provided through SetEDocumentService (threaded via "ZUGFeRD Export Context"). This function is still called on every export until CLEAN30: when a service was provided it only raises OnAfterFindEDocumentService without overwriting that service, otherwise it performs the legacy FindLast lookup. As of CLEAN30 this function and that fallback are removed, so any caller that does not provide a service - for example a customized sales report that never sets the ZUGFeRD Export Context - then exports with a blank E-Document Service.', '30.0')]
    local procedure FindEDocumentService()
    begin
        // A service provided through SetEDocumentService is the service that triggered the export -
        // never overwrite it with a lookup, but still raise the event so existing subscribers keep working.
        // When nothing was provided (for example a customized report that does not use the context)
        // the original lookup runs unchanged.
        if EDocumentServiceProvided then begin
            OnAfterFindEDocumentService(EDocumentService);
            exit;
        end;

        EDocumentService.SetRange("Document Format", EDocumentService."Document Format"::ZUGFeRD);
        if EDocumentService.FindLast() then;
        OnAfterFindEDocumentService(EDocumentService);
    end;
#pragma warning restore AA0228, AL0432
#endif

    local procedure GetBankAccountPaymentDetails(BankAccountCode: Code[20]; var IBAN: Text[50]; var SWIFTCode: Code[20])
    var
        BankAccount: Record "Bank Account";
    begin
        if BankAccountCode <> '' then
            if BankAccount.Get(BankAccountCode) then begin
                IBAN := BankAccount.IBAN;
                SWIFTCode := BankAccount."SWIFT Code";
                exit;
            end;

        IBAN := CompanyInformation.IBAN;
        SWIFTCode := CompanyInformation."SWIFT Code";
    end;
    #endregion

#if not CLEAN30
#pragma warning disable AA0228
    [Obsolete('The triggering E-Document Service is now provided through SetEDocumentService (threaded via "ZUGFeRD Export Context"). This event is STILL raised on every export until CLEAN30 - both when a service was provided and on the legacy FindLast lookup path - so existing subscribers keep working during the deprecation window. It no longer exists as of CLEAN30; move any logic that depends on it to the service provided through SetEDocumentService.', '30.0')]
    [IntegrationEvent(false, false)]
    local procedure OnAfterFindEDocumentService(var EDocumentService: Record "E-Document Service")
    begin
    end;
#pragma warning restore AA0228
#endif

    [IntegrationEvent(false, false)]
    local procedure OnAfterInsertSalesInvHeaderData(var XMLCurrNode: XmlElement; SalesInvoiceHeader: Record "Sales Invoice Header")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnCreateXMLOnBeforeSalesInvXmlDocumentWriteToFile(var XMLDoc: XmlDocument; SalesInvoiceHeader: Record "Sales Invoice Header")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnDocumentLinesExistOnAfterFilterSalesInvLine(var SalesInvoiceHeader: Record "Sales Invoice Header"; var SalesInvLine: Record "Sales Invoice Line")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterInsertSalesCrMemoHeaderData(var XMLCurrNode: XmlElement; SalesCrMemoHeader: Record "Sales Cr.Memo Header")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnCreateXMLOnBeforeSalesCrMemoXmlDocumentWriteToFile(var XMLDoc: XmlDocument; SalesCrMemoHeader: Record "Sales Cr.Memo Header")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnDocumentLinesExistOnAfterFilterSalesCrMemoLine(var SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var SalesCrMemoLine: Record "Sales Cr.Memo Line")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterCalculateInvoiceLineAmounts(var SalesInvoiceHeader: Record "Sales Invoice Header"; var SalesInvLine: Record "Sales Invoice Line"; Currency: Record Currency; var LineAmounts: Dictionary of [Text, Decimal])
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterCalculateCrMemoLineAmounts(var SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var SalesCrMemoLine: Record "Sales Cr.Memo Line"; Currency: Record Currency; var LineAmounts: Dictionary of [Text, Decimal])
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeGenerateSalesInvoicePDFAttachment(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempBlob: Codeunit "Temp Blob"; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeGenerateSalesCrMemoPDFAttachment(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var TempBlob: Codeunit "Temp Blob"; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeGenerateServiceInvoicePDFAttachment(ServiceInvoiceHeader: Record "Service Invoice Header"; var TempBlob: Codeunit "Temp Blob"; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeGenerateServiceCrMemoPDFAttachment(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var TempBlob: Codeunit "Temp Blob"; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterGetSetups(var CompanyInformation: Record "Company Information"; var GeneralLedgerSetup: Record "General Ledger Setup")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeInsertInvoiceLine(var SupplyChainTradeTransactionElement: XmlElement; var SalesInvoiceLine: Record "Sales Invoice Line"; Currency: Record Currency; CurrencyCode: Code[10]; PricesIncVAT: Boolean; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeAddInvoiceLineElement(var InvoiceLineElement: XmlElement; var SalesInvoiceLine: Record "Sales Invoice Line"; Currency: Record Currency; CurrencyCode: Code[10]; PricesIncVAT: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeInsertCrMemoLine(var SupplyChainTradeTransactionElement: XmlElement; var SalesCrMemoLine: Record "Sales Cr.Memo Line"; Currency: Record Currency; CurrencyCode: Code[10]; PricesIncVAT: Boolean; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeAddCrMemoLineElement(var CrMemoLineElement: XmlElement; var SalesCrMemoLine: Record "Sales Cr.Memo Line"; Currency: Record Currency; CurrencyCode: Code[10]; PricesIncVAT: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterInsertApplicableHeaderTradeAgreement(var HeaderTradeAgreementElement: XmlElement; HeaderRecordRef: RecordRef)
    begin
    end;

    /// <summary>
    /// Allows subscribers to add additional filters on the Document Attachment record after the default filters are set.
    /// </summary>
    /// <param name="TableNo">The table ID being filtered.</param>
    /// <param name="DocumentNo">The document number being filtered.</param>
    /// <param name="DocumentAttachment">The Document Attachment record to filter.</param>
    [IntegrationEvent(false, false)]
    local procedure OnInsertAttachmentOnAfterSetFilters(TableNo: Integer; DocumentNo: Code[20]; var DocumentAttachment: Record "Document Attachment")
    begin
    end;

    /// <summary>
    /// Fires immediately before the generated payment means element is added to the document root.
    /// Subscribe to inspect or extend the payment block, using HeaderRecRef to access any field of the source document.
    /// </summary>
    [IntegrationEvent(false, false)]
    local procedure OnInsertPaymentMethodOnBeforeAddToRoot(var PaymentMethodElement: XmlElement; HeaderRecRef: RecordRef)
    begin
    end;

    /// <summary>
    /// Fires after the buyer and agreement values are collected and before ram:ApplicableHeaderTradeAgreement is created.
    /// Subscribe to change the values the export writes, using HeaderRecordRef to access any field of the source document.
    /// </summary>
    /// <param name="HeaderRecordRef">The source document: Sales Invoice, Sales Cr.Memo, Service Invoice or Service Cr.Memo Header.</param>
    /// <param name="CustomerGLN">The buyer GLN (BT-46) written to ram:GlobalID. Blank omits the element.</param>
    /// <param name="CustomerRegistrationNo">The buyer legal registration identifier (BT-47) written to ram:SpecifiedLegalOrganization. Blank omits the element.</param>
    /// <param name="CustomerName">The buyer name (BT-44).</param>
    /// <param name="Address">The buyer address line 1 (BT-50).</param>
    /// <param name="Address2">The buyer address line 2 (BT-51). Blank omits the element.</param>
    /// <param name="PostCode">The buyer post code (BT-53).</param>
    /// <param name="City">The buyer city (BT-52).</param>
    /// <param name="CountryCode">The country/region code of the buyer address (BT-55).</param>
    /// <param name="VATCountryCode">The country/region code used to format the buyer VAT identifier (BT-48). Blank uses the country/region code of the buyer address.</param>
    /// <param name="VATRegistrationNo">The buyer VAT identifier (BT-48). Blank omits the element.</param>
    /// <param name="Contact">The buyer contact point (BT-56). Blank omits the element.</param>
    /// <param name="PhoneNumber">The buyer contact telephone number (BT-57). Blank omits the element.</param>
    /// <param name="CustomerEmail">The buyer contact e-mail (BT-58). Blank omits the element. If the buyer electronic address (BT-49) is an e-mail address, it follows a changed value.</param>
    /// <param name="OrderNo">The sales order reference (BT-14). Blank omits the element.</param>
    /// <param name="ExternalDocumentNo">The purchase order reference (BT-13). Blank omits the element.</param>
    [IntegrationEvent(false, false)]
    local procedure OnInsertApplicableHeaderTradeAgreementOnBeforeCreateElement(HeaderRecordRef: RecordRef; var CustomerGLN: Code[13]; var CustomerRegistrationNo: Text[50]; var CustomerName: Text[100]; var Address: Text[100]; var Address2: Text[100]; var PostCode: Text[20]; var City: Text[50]; var CountryCode: Code[10]; var VATCountryCode: Code[10]; var VATRegistrationNo: Text[20]; var Contact: Text[100]; var PhoneNumber: Text[30]; var CustomerEmail: Text[250]; var OrderNo: Code[20]; var ExternalDocumentNo: Code[35])
    begin
    end;

    /// <summary>
    /// Fires after the delivery values are collected and before ram:ApplicableHeaderTradeDelivery is created.
    /// Subscribe to change the values the export writes, using HeaderRecordRef to access any field of the source document.
    /// </summary>
    /// <param name="HeaderRecordRef">The source document: Sales Invoice, Sales Cr.Memo, Service Invoice or Service Cr.Memo Header.</param>
    /// <param name="ShipToName">The deliver-to party name (BT-70). Blank omits the element.</param>
    /// <param name="ShipToAddress">The deliver-to address (BG-15). Address, Address 2, City, Post Code, County and Country/Region Code are written; blank fields omit their elements.</param>
    /// <param name="DeliveryGLN">The deliver-to location identifier (BT-71). Blank omits the element.</param>
    /// <param name="ActualDeliveryDate">The actual delivery date (BT-72). A blank date omits the element.</param>
    [IntegrationEvent(false, false)]
    local procedure OnInsertApplicableHeaderTradeDeliveryOnBeforeCreateElement(HeaderRecordRef: RecordRef; var ShipToName: Text[100]; var ShipToAddress: Record "Standard Address"; var DeliveryGLN: Code[13]; var ActualDeliveryDate: Date)
    begin
    end;

    /// <summary>
    /// Fires immediately before ram:ApplicableHeaderTradeDelivery is added to the trade transaction.
    /// Subscribe to extend the element, for example with ram:DespatchAdviceReferencedDocument (BT-16), which follows ram:ActualDeliverySupplyChainEvent.
    /// </summary>
    /// <param name="DeliveryElement">The ram:ApplicableHeaderTradeDelivery element.</param>
    /// <param name="HeaderRecordRef">The source document: Sales Invoice, Sales Cr.Memo, Service Invoice or Service Cr.Memo Header.</param>
    [IntegrationEvent(false, false)]
    local procedure OnInsertApplicableHeaderTradeDeliveryOnBeforeAddToRoot(var DeliveryElement: XmlElement; HeaderRecordRef: RecordRef)
    begin
    end;

    /// <summary>
    /// Copies fields with matching numbers, classes, and types between two record variants.
    /// W1 PEPPOL30 only exposes generic Sales Header / Sales Line targets, but ZUGFeRD/XRechnung exports
    /// operate on the posted Sales Invoice/Cr.Memo Header and Line shapes - this local helper provides
    /// the posted-to-posted field copy that the old PEPPOL Management.Transfer*ToSalesInvoice/CrMemo*
    /// helpers used to do.
    /// </summary>
    local procedure TransferRecordFields(FromRecord: Variant; var ToRecord: Variant)
    var
        FromRecRef: RecordRef;
        ToRecRef: RecordRef;
        FromFieldRef: FieldRef;
        ToFieldRef: FieldRef;
        i: Integer;
    begin
        FromRecRef.GetTable(FromRecord);
        ToRecRef.GetTable(ToRecord);
        for i := 1 to FromRecRef.FieldCount do begin
            FromFieldRef := FromRecRef.FieldIndex(i);
            if ToRecRef.FieldExist(FromFieldRef.Number) then begin
                ToFieldRef := ToRecRef.Field(FromFieldRef.Number);
                if (FromFieldRef.Class = ToFieldRef.Class) and (FromFieldRef.Type = ToFieldRef.Type) and (FromFieldRef.Length <= ToFieldRef.Length) then
                    ToFieldRef.Value := FromFieldRef.Value();
            end;
        end;
        ToRecRef.SetTable(ToRecord);
    end;

    local procedure TransferToSalesInvoiceHeader(FromRecord: Variant; var ToSalesInvoiceHeader: Record "Sales Invoice Header")
    var
        ToRecord: Variant;
    begin
        ToRecord := ToSalesInvoiceHeader;
        TransferRecordFields(FromRecord, ToRecord);
        ToSalesInvoiceHeader := ToRecord;
    end;

    local procedure TransferToSalesCrMemoHeader(FromRecord: Variant; var ToSalesCrMemoHeader: Record "Sales Cr.Memo Header")
    var
        ToRecord: Variant;
    begin
        ToRecord := ToSalesCrMemoHeader;
        TransferRecordFields(FromRecord, ToRecord);
        ToSalesCrMemoHeader := ToRecord;
    end;

    local procedure TransferToSalesInvoiceLine(FromRecord: Variant; var ToSalesInvoiceLine: Record "Sales Invoice Line")
    var
        ToRecord: Variant;
    begin
        ToRecord := ToSalesInvoiceLine;
        TransferRecordFields(FromRecord, ToRecord);
        ToSalesInvoiceLine := ToRecord;
    end;

    local procedure TransferToSalesCrMemoLine(FromRecord: Variant; var ToSalesCrMemoLine: Record "Sales Cr.Memo Line")
    var
        ToRecord: Variant;
    begin
        ToRecord := ToSalesCrMemoLine;
        TransferRecordFields(FromRecord, ToRecord);
        ToSalesCrMemoLine := ToRecord;
    end;
}
