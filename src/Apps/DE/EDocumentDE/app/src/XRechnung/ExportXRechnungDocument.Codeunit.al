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
codeunit 13916 "Export XRechnung Document"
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
        TypeHelper: Codeunit "Type Helper";
        EDocumentDEHelper: Codeunit "E-Document DE Helper";
        EDocItemChargeMapping: Codeunit "E-Doc. Item Charge Mapping";
        DEPaymentMeansHelper: Codeunit "DE Payment Means Helper";
        SourceDocumentRecordRef: RecordRef;
        ItemChargeStructures: Dictionary of [Integer, Integer];
        LineLevelItemChargeAmounts: Dictionary of [Integer, Decimal];
        LineLevelItemChargeLineNos: Dictionary of [Integer, List of [Integer]];
        PrepaidNetAmounts: Dictionary of [Decimal, Decimal];
        PrepaidVATAmounts: Dictionary of [Decimal, Decimal];
        FeatureNameTok: Label 'E-document XRechnung Format', Locked = true;
        StartEventNameTok: Label 'E-document XRechnung export started', Locked = true;
        EndEventNameTok: Label 'E-document XRechnung export completed', Locked = true;
        GLNSchemeIDTok: Label '0088', Locked = true;
        EMailSchemeIDTok: Label 'EM', Locked = true;
        SEPASchemeIDTok: Label 'SEPA', Locked = true;
        NotApplicableOrderReferenceTok: Label 'NA', Locked = true;
        UnitCodeOneTok: Label 'C62', Locked = true;
        XmlNamespaceCBC: Text;
        XmlNamespaceCAC: Text;
        ItemGTINCache: Dictionary of [Code[20], Code[14]];
        AlwaysIncludeTwoDecimalPlacesForAmountFields: Boolean;
        AllLinesNotSubjectToVAT: Boolean;
#if not CLEAN30
        EDocumentServiceProvided: Boolean;
#endif
        DocumentLanguageCode: Code[10];

    trigger OnRun();
    begin
        case Rec.RecordID.TableNo of
            Database::"Sales Invoice Header":
                ExportSalesInvoice(Rec);
            Database::"Sales Cr.Memo Header":
                ExportSalesCreditMemo(Rec);
            Database::"Service Invoice Header":
                ExportServiceInvoice(Rec);
            Database::"Service Cr.Memo Header":
                ExportServiceCreditMemo(Rec);
        end;
        ResetProvidedService();
    end;

    procedure ExportSalesInvoice(var RecordExportBuffer: Record "Record Export Buffer")
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        RecordRef: RecordRef;
        FileOutStream: OutStream;
    begin
        FeatureTelemetry.LogUsage('0000EXD', FeatureNameTok, StartEventNameTok);
        RecordRef.Get(RecordExportBuffer.RecordID);
        RecordRef.SetTable(SalesInvoiceHeader);

#if not CLEAN30
#pragma warning disable AL0432
        FindEDocumentService(RecordExportBuffer."Electronic Document Format");
#pragma warning restore AL0432
#endif
        InitializeDecimalFormatFlags();
        RecordExportBuffer."File Content".CreateOutStream(FileOutStream, TextEncoding::UTF8);
        CreateXML(SalesInvoiceHeader, FileOutStream);
        RecordExportBuffer.Modify();
        FeatureTelemetry.LogUsage('0000EXE', FeatureNameTok, EndEventNameTok);
    end;

    procedure ExportSalesCreditMemo(var RecordExportBuffer: Record "Record Export Buffer")
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        RecordRef: RecordRef;
        FileOutStream: OutStream;
    begin
        FeatureTelemetry.LogUsage('0000EXF', FeatureNameTok, StartEventNameTok);
        RecordRef.Get(RecordExportBuffer.RecordID);
        RecordRef.SetTable(SalesCrMemoHeader);

#if not CLEAN30
#pragma warning disable AL0432
        FindEDocumentService(RecordExportBuffer."Electronic Document Format");
#pragma warning restore AL0432
#endif
        InitializeDecimalFormatFlags();
        RecordExportBuffer."File Content".CreateOutStream(FileOutStream, TextEncoding::UTF8);
        CreateXML(SalesCrMemoHeader, FileOutStream);
        RecordExportBuffer.Modify();
        FeatureTelemetry.LogUsage('0000EXG', FeatureNameTok, EndEventNameTok);
    end;

    procedure ExportServiceInvoice(var RecordExportBuffer: Record "Record Export Buffer")
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        RecordRef: RecordRef;
        FileOutStream: OutStream;
    begin
        FeatureTelemetry.LogUsage('0000EXH', FeatureNameTok, StartEventNameTok);
        RecordRef.Get(RecordExportBuffer.RecordID);
        RecordRef.SetTable(ServiceInvoiceHeader);

#if not CLEAN30
#pragma warning disable AL0432
        FindEDocumentService(RecordExportBuffer."Electronic Document Format");
#pragma warning restore AL0432
#endif
        InitializeDecimalFormatFlags();
        RecordExportBuffer."File Content".CreateOutStream(FileOutStream, TextEncoding::UTF8);
        CreateXML(ServiceInvoiceHeader, FileOutStream);
        RecordExportBuffer.Modify();
        FeatureTelemetry.LogUsage('0000EXI', FeatureNameTok, EndEventNameTok);
    end;

    procedure ExportServiceCreditMemo(var RecordExportBuffer: Record "Record Export Buffer")
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        RecordRef: RecordRef;
        FileOutStream: OutStream;
    begin
        FeatureTelemetry.LogUsage('0000EXJ', FeatureNameTok, StartEventNameTok);
        RecordRef.Get(RecordExportBuffer.RecordID);
        RecordRef.SetTable(ServiceCrMemoHeader);

#if not CLEAN30
#pragma warning disable AL0432
        FindEDocumentService(RecordExportBuffer."Electronic Document Format");
#pragma warning restore AL0432
#endif
        InitializeDecimalFormatFlags();
        RecordExportBuffer."File Content".CreateOutStream(FileOutStream, TextEncoding::UTF8);
        CreateXML(ServiceCrMemoHeader, FileOutStream);
        RecordExportBuffer.Modify();
        FeatureTelemetry.LogUsage('0000EXK', FeatureNameTok, EndEventNameTok);
    end;

    procedure CreateXML(SalesInvoiceHeader: Record "Sales Invoice Header"; var FileOutstream: Outstream)
    var
        Currency: Record "Currency";
        SalesInvLine: Record "Sales Invoice Line";
        RootXMLNode: XmlElement;
        XMLDoc: XmlDocument;
        XMLDocText: Text;
        CurrencyCode: Code[10];
        LineAmounts: Dictionary of [Text, Decimal];
        LineVATAmount: Dictionary of [Decimal, Decimal];
        LineAmount: Dictionary of [Decimal, Decimal];
        LineDiscAmount: Dictionary of [Decimal, Decimal];
    begin
        Clear(ItemGTINCache);
        GetSetups();
        if not DocumentLinesExist(SalesInvoiceHeader, SalesInvLine) then
            exit;

        DocumentLanguageCode := SalesInvoiceHeader."Language Code";
        SourceDocumentRecordRef.Close();
        SourceDocumentRecordRef.GetTable(SalesInvoiceHeader);
        CurrencyCode := GetCurrencyCode(SalesInvoiceHeader."Currency Code", Currency);

        XmlDocument.ReadFrom(GetInvoiceXMLHeader(), XMLDoc);
        XmlDoc.GetRoot(RootXMLNode);

        InitializeNamespaces();

        InsertHeaderData(RootXMLNode, SalesInvoiceHeader, CurrencyCode);
        InsertOrderReference(RootXMLNode, SalesInvoiceHeader);
        InsertEmbeddedDocument(RootXMLNode, SalesInvoiceHeader);
        InsertAttachment(RootXMLNode, Database::"Sales Invoice Header", SalesInvoiceHeader."No.");
        CalculateLineAmounts(SalesInvoiceHeader, SalesInvLine, Currency, LineAmounts);
        DetectNotSubjectToVATLines(SalesInvLine);
        ClassifyItemCharges(SalesInvoiceHeader, SalesInvLine);
        InsertAccountingSupplierParty(SalesInvoiceHeader."Responsibility Center", SalesInvoiceHeader."Salesperson Code", RootXMLNode, SalesInvoiceHeader."Payment Method Code", SalesInvoiceHeader."Company Bank Account Code", SalesInvoiceHeader."Direct Debit Mandate ID");
        InsertAccountingCustomerParty(RootXMLNode, SalesInvoiceHeader);
        InsertDelivery(RootXMLNode, SalesInvoiceHeader);
        InsertPaymentMeans(RootXMLNode, SalesInvoiceHeader."Payment Method Code", SalesInvoiceHeader."Company Bank Account Code", SalesInvoiceHeader."Direct Debit Mandate ID");
        InsertPaymentTerms(RootXMLNode, SalesInvoiceHeader."Payment Terms Code");
        InsertVATAmounts(SalesInvLine, LineVATAmount, LineAmount, LineDiscAmount, SalesInvoiceHeader."Prices Including VAT", Currency);
        InsertInvDiscountAllowanceCharge(LineAmounts, SalesInvLine, CurrencyCode, RootXMLNode, LineDiscAmount, LineAmount, Currency."Amount Rounding Precision");
        InsertItemChargeAllowanceCharges(RootXMLNode, SalesInvLine, CurrencyCode);
        InsertTaxTotal(RootXMLNode, SalesInvLine, CurrencyCode, LineAmount, LineVATAmount);
        InsertLegalMonetaryTotal(RootXMLNode, SalesInvLine, LineAmounts, CurrencyCode);
        InsertInvoiceLines(RootXMLNode, SalesInvLine, Currency, CurrencyCode, SalesInvoiceHeader."Prices Including VAT");
        OnCreateXMLOnBeforeSalesInvXmlDocumentWriteToFile(XMLDoc, SalesInvoiceHeader);
        XMLDoc.WriteTo(XMLDocText);
        FileOutstream.WriteText(XMLDocText);
        Clear(XMLDoc);
    end;

    procedure CreateXML(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var FileOutstream: Outstream)
    var
        Currency: Record "Currency";
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        RootXMLNode: XmlElement;
        XMLDoc: XmlDocument;
        XMLDocText: Text;
        CurrencyCode: Code[10];
        ReferencedInvoiceNo: Text;
        ReferencedInvoiceIssueDate: Text;
        LineAmounts: Dictionary of [Text, Decimal];
        LineVATAmount: Dictionary of [Decimal, Decimal];
        LineAmount: Dictionary of [Decimal, Decimal];
        LineDiscAmount: Dictionary of [Decimal, Decimal];
    begin
        Clear(ItemGTINCache);
        GetSetups();
        if not DocumentLinesExist(SalesCrMemoHeader, SalesCrMemoLine) then
            exit;

        DocumentLanguageCode := SalesCrMemoHeader."Language Code";
        SourceDocumentRecordRef.Close();
        SourceDocumentRecordRef.GetTable(SalesCrMemoHeader);
        CurrencyCode := GetCurrencyCode(SalesCrMemoHeader."Currency Code", Currency);

        XmlDocument.ReadFrom(GetCrMemoXMLHeader(), XMLDoc);
        XmlDoc.GetRoot(RootXMLNode);

        InitializeNamespaces();

        InsertHeaderData(RootXMLNode, SalesCrMemoHeader, CurrencyCode);
        InsertOrderReference(RootXMLNode, SalesCrMemoHeader);
        PEPPOLMgt.GetCrMemoBillingReferenceInfo(SalesCrMemoHeader, ReferencedInvoiceNo, ReferencedInvoiceIssueDate);
        if ReferencedInvoiceNo <> '' then
            InsertBillingReference(RootXMLNode, ReferencedInvoiceNo);
        InsertEmbeddedDocument(RootXMLNode, SalesCrMemoHeader);
        InsertAttachment(RootXMLNode, Database::"Sales Cr.Memo Header", SalesCrMemoHeader."No.");
        CalculateLineAmounts(SalesCrMemoHeader, SalesCrMemoLine, Currency, LineAmounts);
        DetectNotSubjectToVATLines(SalesCrMemoLine);
        ClassifyItemCharges(SalesCrMemoHeader, SalesCrMemoLine);
        InsertAccountingSupplierParty(SalesCrMemoHeader."Responsibility Center", SalesCrMemoHeader."Salesperson Code", RootXMLNode, SalesCrMemoHeader."Payment Method Code", SalesCrMemoHeader."Company Bank Account Code", '');
        InsertAccountingCustomerParty(RootXMLNode, SalesCrMemoHeader);
        InsertDelivery(RootXMLNode, SalesCrMemoHeader);
        InsertPaymentMeans(RootXMLNode, SalesCrMemoHeader."Payment Method Code", SalesCrMemoHeader."Company Bank Account Code", '');
        InsertPaymentTerms(RootXMLNode, SalesCrMemoHeader."Payment Terms Code");
        InsertVATAmounts(SalesCrMemoLine, LineVATAmount, LineAmount, LineDiscAmount, SalesCrMemoHeader."Prices Including VAT", Currency);
        InsertInvDiscountAllowanceCharge(LineAmounts, SalesCrMemoLine, CurrencyCode, RootXMLNode, LineDiscAmount, LineAmount, Currency."Amount Rounding Precision");
        InsertItemChargeAllowanceCharges(RootXMLNode, SalesCrMemoLine, CurrencyCode);
        InsertTaxTotal(RootXMLNode, SalesCrMemoLine, CurrencyCode, LineAmount, LineVATAmount);
        InsertLegalMonetaryTotal(RootXMLNode, SalesCrMemoLine, LineAmounts, CurrencyCode);
        InsertCrMemoLines(RootXMLNode, SalesCrMemoLine, Currency, CurrencyCode, SalesCrMemoHeader."Prices Including VAT");
        OnCreateXMLOnBeforeSalesCrMemoXmlDocumentWriteToFile(XMLDoc, SalesCrMemoHeader);
        XMLDoc.WriteTo(XMLDocText);
        FileOutstream.WriteText(XMLDocText);
        Clear(XMLDoc);
    end;

    procedure CreateXML(ServiceInvoiceHeader: Record "Service Invoice Header"; var FileOutstream: Outstream)
    var
        Currency: Record "Currency";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempSalesInvLine: Record "Sales Invoice Line" temporary;
        ServiceInvoiceLine: Record "Service Invoice Line";
        RootXMLNode: XmlElement;
        XMLDoc: XmlDocument;
        XMLDocText: Text;
        CurrencyCode: Code[10];
        LineAmounts: Dictionary of [Text, Decimal];
        LineVATAmount: Dictionary of [Decimal, Decimal];
        LineAmount: Dictionary of [Decimal, Decimal];
        LineDiscAmount: Dictionary of [Decimal, Decimal];
    begin
        Clear(ItemGTINCache);
        GetSetups();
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
        CurrencyCode := GetCurrencyCode(SalesInvoiceHeader."Currency Code", Currency);

        XmlDocument.ReadFrom(GetInvoiceXMLHeader(), XMLDoc);
        XmlDoc.GetRoot(RootXMLNode);

        InitializeNamespaces();

        InsertHeaderData(RootXMLNode, SalesInvoiceHeader, CurrencyCode);
        InsertOrderReference(RootXMLNode, SalesInvoiceHeader);
        InsertEmbeddedDocument(RootXMLNode, SalesInvoiceHeader);
        InsertAttachment(RootXMLNode, Database::"Service Invoice Header", SalesInvoiceHeader."No.");
        CalculateLineAmounts(SalesInvoiceHeader, TempSalesInvLine, Currency, LineAmounts);
        DetectNotSubjectToVATLines(TempSalesInvLine);
        InsertAccountingSupplierParty(SalesInvoiceHeader."Responsibility Center", SalesInvoiceHeader."Salesperson Code", RootXMLNode, SalesInvoiceHeader."Payment Method Code", SalesInvoiceHeader."Company Bank Account Code", SalesInvoiceHeader."Direct Debit Mandate ID");
        InsertAccountingCustomerParty(RootXMLNode, SalesInvoiceHeader);
        InsertDelivery(RootXMLNode, SalesInvoiceHeader);
        InsertPaymentMeans(RootXMLNode, SalesInvoiceHeader."Payment Method Code", SalesInvoiceHeader."Company Bank Account Code", SalesInvoiceHeader."Direct Debit Mandate ID");
        InsertPaymentTerms(RootXMLNode, SalesInvoiceHeader."Payment Terms Code");
        InsertVATAmounts(TempSalesInvLine, LineVATAmount, LineAmount, LineDiscAmount, SalesInvoiceHeader."Prices Including VAT", Currency);
        InsertInvDiscountAllowanceCharge(LineAmounts, TempSalesInvLine, CurrencyCode, RootXMLNode, LineDiscAmount, LineAmount, Currency."Amount Rounding Precision");
        InsertTaxTotal(RootXMLNode, TempSalesInvLine, CurrencyCode, LineAmount, LineVATAmount);
        InsertLegalMonetaryTotal(RootXMLNode, TempSalesInvLine, LineAmounts, CurrencyCode);
        InsertInvoiceLines(RootXMLNode, TempSalesInvLine, Currency, CurrencyCode, SalesInvoiceHeader."Prices Including VAT");
        OnCreateXMLOnBeforeSalesInvXmlDocumentWriteToFile(XMLDoc, SalesInvoiceHeader);
        XMLDoc.WriteTo(XMLDocText);
        FileOutstream.WriteText(XMLDocText);
        Clear(XMLDoc);
    end;

    procedure CreateXML(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var FileOutstream: Outstream)
    var
        Currency: Record "Currency";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempSalesCrMemoLine: Record "Sales Cr.Memo Line" temporary;
        ServiceCrMemoLine: Record "Service Cr.Memo Line";
        ProcessedDocType: Option Sale,Service;
        RootXMLNode: XmlElement;
        XMLDoc: XmlDocument;
        XMLDocText: Text;
        CurrencyCode: Code[10];
        ReferencedInvoiceNo: Text;
        ReferencedInvoiceIssueDate: Text;
        LineAmounts: Dictionary of [Text, Decimal];
        LineVATAmount: Dictionary of [Decimal, Decimal];
        LineAmount: Dictionary of [Decimal, Decimal];
        LineDiscAmount: Dictionary of [Decimal, Decimal];
    begin
        Clear(ItemGTINCache);
        GetSetups();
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
        CurrencyCode := GetCurrencyCode(SalesCrMemoHeader."Currency Code", Currency);

        XmlDocument.ReadFrom(GetCrMemoXMLHeader(), XMLDoc);
        XmlDoc.GetRoot(RootXMLNode);

        InitializeNamespaces();

        InsertHeaderData(RootXMLNode, SalesCrMemoHeader, CurrencyCode);
        InsertOrderReference(RootXMLNode, SalesCrMemoHeader);
        PEPPOLMgt.GetCrMemoBillingReferenceInfo(SalesCrMemoHeader, ReferencedInvoiceNo, ReferencedInvoiceIssueDate, ProcessedDocType::Service);
        if ReferencedInvoiceNo <> '' then
            InsertBillingReference(RootXMLNode, ReferencedInvoiceNo);
        InsertEmbeddedDocument(RootXMLNode, SalesCrMemoHeader);
        InsertAttachment(RootXMLNode, Database::"Service Cr.Memo Header", SalesCrMemoHeader."No.");
        CalculateLineAmounts(SalesCrMemoHeader, TempSalesCrMemoLine, Currency, LineAmounts);
        DetectNotSubjectToVATLines(TempSalesCrMemoLine);
        InsertAccountingSupplierParty(SalesCrMemoHeader."Responsibility Center", SalesCrMemoHeader."Salesperson Code", RootXMLNode, SalesCrMemoHeader."Payment Method Code", SalesCrMemoHeader."Company Bank Account Code", '');
        InsertAccountingCustomerParty(RootXMLNode, SalesCrMemoHeader);
        InsertDelivery(RootXMLNode, SalesCrMemoHeader);
        InsertPaymentMeans(RootXMLNode, SalesCrMemoHeader."Payment Method Code", SalesCrMemoHeader."Company Bank Account Code", '');
        InsertPaymentTerms(RootXMLNode, SalesCrMemoHeader."Payment Terms Code");
        InsertVATAmounts(TempSalesCrMemoLine, LineVATAmount, LineAmount, LineDiscAmount, SalesCrMemoHeader."Prices Including VAT", Currency);
        InsertInvDiscountAllowanceCharge(LineAmounts, TempSalesCrMemoLine, CurrencyCode, RootXMLNode, LineDiscAmount, LineAmount, Currency."Amount Rounding Precision");
        InsertTaxTotal(RootXMLNode, TempSalesCrMemoLine, CurrencyCode, LineAmount, LineVATAmount);
        InsertLegalMonetaryTotal(RootXMLNode, TempSalesCrMemoLine, LineAmounts, CurrencyCode);
        InsertCrMemoLines(RootXMLNode, TempSalesCrMemoLine, Currency, CurrencyCode, SalesCrMemoHeader."Prices Including VAT");
        OnCreateXMLOnBeforeSalesCrMemoXmlDocumentWriteToFile(XMLDoc, SalesCrMemoHeader);
        XMLDoc.WriteTo(XMLDocText);
        FileOutstream.WriteText(XMLDocText);
        Clear(XMLDoc);
    end;

    local procedure GetInvoiceXMLHeader(): Text
    begin
        exit('<?xml version="1.0" encoding="UTF-8"?>' +
        '<ubl:Invoice xmlns:ubl="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2" ' +
        'xmlns:cac="urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2" ' +
        'xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2" ' +
        'xmlns:ccts="urn:un:unece:uncefact:documentation:2" ' +
        'xmlns:qdt="urn:oasis:names:specification:ubl:schema:xsd:QualifiedDatatypes-2" ' +
        'xmlns:udt="urn:un:unece:uncefact:data:speficiation:UnqualifiedDataTypesSchemaModule:2" />');
    end;

    local procedure GetCrMemoXMLHeader(): Text;
    begin
        exit('<?xml version="1.0" encoding="UTF-8"?>' +
        '<ns0:CreditNote xmlns:ns0="urn:oasis:names:specification:ubl:schema:xsd:CreditNote-2" ' +
        'xmlns:cac="urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2" ' +
        'xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2" ' +
        'xmlns:ccts="urn:un:unece:uncefact:documentation:2" ' +
        'xmlns:qdt="urn:oasis:names:specification:ubl:schema:xsd:QualifiedDatatypes-2" ' +
        'xmlns:udt="urn:un:unece:uncefact:data:speficiation:UnqualifiedDataTypesSchemaModule:2" />');
    end;

    local procedure InitializeNamespaces()
    begin
        XmlNamespaceCBC := 'urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2';
        XmlNamespaceCAC := 'urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2';
    end;

    local procedure InsertHeaderData(var RootXMLNode: XmlElement; SalesInvoiceHeader: Record "Sales Invoice Header"; CurrencyCode: Code[10])
    begin
        RootXMLNode.Add(XmlElement.Create('CustomizationID', XmlNamespaceCBC, 'urn:cen.eu:en16931:2017#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0'));
        RootXMLNode.Add(XmlElement.Create('ProfileID', XmlNamespaceCBC, 'urn:fdc:peppol.eu:2017:poacc:billing:01:1.0'));
        RootXMLNode.Add(XmlElement.Create('ID', XmlNamespaceCBC, SalesInvoiceHeader."No."));
        RootXMLNode.Add(XmlElement.Create('IssueDate', XmlNamespaceCBC, FormatDate(SalesInvoiceHeader."Document Date")));
        if SalesInvoiceHeader."Due Date" <> 0D then
            RootXMLNode.Add(XmlElement.Create('DueDate', XmlNamespaceCBC, FormatDate(SalesInvoiceHeader."Due Date")));
        RootXMLNode.Add(XmlElement.Create('InvoiceTypeCode', XmlNamespaceCBC, '380'));
        InsertPrepaymentNote(RootXMLNode, CurrencyCode);
        RootXMLNode.Add(XmlElement.Create('DocumentCurrencyCode', XmlNamespaceCBC, CurrencyCode));
        InsertBuyerReference(RootXMLNode, SalesInvoiceHeader);
        OnAfterInsertSalesInvHeaderData(RootXMLNode, SalesInvoiceHeader);
    end;

    local procedure InsertHeaderData(var RootXMLNode: XmlElement; SalesCrMemoHeader: Record "Sales Cr.Memo Header"; CurrencyCode: Code[10])
    begin
        RootXMLNode.Add(XmlElement.Create('CustomizationID', XmlNamespaceCBC, 'urn:cen.eu:en16931:2017#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0'));
        RootXMLNode.Add(XmlElement.Create('ProfileID', XmlNamespaceCBC, 'urn:fdc:peppol.eu:2017:poacc:billing:01:1.0'));
        RootXMLNode.Add(XmlElement.Create('ID', XmlNamespaceCBC, SalesCrMemoHeader."No."));
        RootXMLNode.Add(XmlElement.Create('IssueDate', XmlNamespaceCBC, FormatDate(SalesCrMemoHeader."Document Date")));
        RootXMLNode.Add(XmlElement.Create('CreditNoteTypeCode', XmlNamespaceCBC, '381'));
        InsertPrepaymentNote(RootXMLNode, CurrencyCode);
        RootXMLNode.Add(XmlElement.Create('DocumentCurrencyCode', XmlNamespaceCBC, CurrencyCode));
        InsertBuyerReference(RootXMLNode, SalesCrMemoHeader);
        OnAfterInsertSalesCrMemoHeaderData(RootXMLNode, SalesCrMemoHeader);
    end;

    local procedure InsertBuyerReference(var RootXMLNode: XmlElement; SalesInvoiceHeader: Record "Sales Invoice Header")
    var
        BuyerReferenceValue: Text;
    begin
        BuyerReferenceValue := EDocumentDEHelper.GetBuyerReferenceValue(SalesInvoiceHeader."Buyer Reference", SalesInvoiceHeader."Bill-to Customer No.", SalesInvoiceHeader."Your Reference");
        if BuyerReferenceValue <> '' then
            RootXMLNode.Add(XmlElement.Create('BuyerReference', XmlNamespaceCBC, BuyerReferenceValue));
    end;

    local procedure InsertBuyerReference(var RootXMLNode: XmlElement; SalesCrMemoHeader: Record "Sales Cr.Memo Header")
    var
        BuyerReferenceValue: Text;
    begin
        BuyerReferenceValue := EDocumentDEHelper.GetBuyerReferenceValue(SalesCrMemoHeader."Buyer Reference", SalesCrMemoHeader."Bill-to Customer No.", SalesCrMemoHeader."Your Reference");
        if BuyerReferenceValue <> '' then
            RootXMLNode.Add(XmlElement.Create('BuyerReference', XmlNamespaceCBC, BuyerReferenceValue));
    end;

    local procedure InsertInvDiscountAllowanceCharge(var LineAmounts: Dictionary of [Text, Decimal]; var SalesInvLine: Record "Sales Invoice Line"; CurrencyCode: Code[10]; var RootXMLNode: XmlElement; LineDiscAmount: Dictionary of [Decimal, Decimal]; LineAmount: Dictionary of [Decimal, Decimal]; RoundingPrecision: Decimal)
    var
        InvDiscountAmount: Decimal;
        VATEXCode: Text;
        VATClauseDescription: Text;
    begin
        InvDiscountAmount := LineAmounts.Get(SalesInvLine.FieldName("Inv. Discount Amount"));
        if InvDiscountAmount = 0 then
            exit;
        if SalesInvLine.FindSet() then
            repeat
                if LineDiscAmount.ContainsKey(SalesInvLine."VAT %") and LineAmount.ContainsKey(SalesInvLine."VAT %") then begin
                    PeppolVATHelper.GetVATClauseInfo(SalesInvLine."VAT Bus. Posting Group", SalesInvLine."VAT Prod. Posting Group", DocumentLanguageCode, VATEXCode, VATClauseDescription);
                    InsertAllowanceCharge(
                               RootXMLNode, 'Document discount',
                               GetTaxCategoryID(SalesInvLine."Tax Category", SalesInvLine."VAT Bus. Posting Group", SalesInvLine."VAT Prod. Posting Group"),
                               LineDiscAmount.Get(SalesInvLine."VAT %"), Round(LineAmount.Get(SalesInvLine."VAT %"), RoundingPrecision) + Round(LineDiscAmount.Get(SalesInvLine."VAT %"), RoundingPrecision),
                               CurrencyCode, SalesInvLine."VAT %", 100 * LineDiscAmount.Get(SalesInvLine."VAT %") / (Round(LineAmount.Get(SalesInvLine."VAT %"), RoundingPrecision) + Round(LineDiscAmount.Get(SalesInvLine."VAT %"), RoundingPrecision)), true, VATEXCode, VATClauseDescription);
                    LineDiscAmount.Remove(SalesInvLine."VAT %");
                end;
            until SalesInvLine.Next() = 0;

    end;

    local procedure InsertInvDiscountAllowanceCharge(var LineAmounts: Dictionary of [Text, Decimal]; var SalesCrMemoLine: Record "Sales Cr.Memo Line"; CurrencyCode: Code[10]; var RootXMLNode: XmlElement; LineDiscAmount: Dictionary of [Decimal, Decimal]; LineAmount: Dictionary of [Decimal, Decimal]; RoundingPrecision: Decimal)
    var
        InvDiscountAmount: Decimal;
        VATEXCode: Text;
        VATClauseDescription: Text;
    begin
        InvDiscountAmount := LineAmounts.Get(SalesCrMemoLine.FieldName("Inv. Discount Amount"));
        if InvDiscountAmount = 0 then
            exit;
        if SalesCrMemoLine.FindSet() then
            repeat
                if LineDiscAmount.ContainsKey(SalesCrMemoLine."VAT %") and LineAmount.ContainsKey(SalesCrMemoLine."VAT %") then begin
                    PeppolVATHelper.GetVATClauseInfo(SalesCrMemoLine."VAT Bus. Posting Group", SalesCrMemoLine."VAT Prod. Posting Group", DocumentLanguageCode, VATEXCode, VATClauseDescription);
                    InsertAllowanceCharge(
                               RootXMLNode, 'Document discount',
                               GetTaxCategoryID(SalesCrMemoLine."Tax Category", SalesCrMemoLine."VAT Bus. Posting Group", SalesCrMemoLine."VAT Prod. Posting Group"),
                               LineDiscAmount.Get(SalesCrMemoLine."VAT %"), Round(LineAmount.Get(SalesCrMemoLine."VAT %"), RoundingPrecision) + Round(LineDiscAmount.Get(SalesCrMemoLine."VAT %"), RoundingPrecision),
                               CurrencyCode, SalesCrMemoLine."VAT %", 100 * LineDiscAmount.Get(SalesCrMemoLine."VAT %") / (Round(LineAmount.Get(SalesCrMemoLine."VAT %"), RoundingPrecision) + Round(LineDiscAmount.Get(SalesCrMemoLine."VAT %"), RoundingPrecision)), true, VATEXCode, VATClauseDescription);
                    LineDiscAmount.Remove(SalesCrMemoLine."VAT %");
                end;
            until SalesCrMemoLine.Next() = 0;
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

    local procedure InsertItemChargeAllowanceCharges(var RootXMLNode: XmlElement; var SalesInvLine: Record "Sales Invoice Line"; CurrencyCode: Code[10])
    var
        ChargeSalesInvLine: Record "Sales Invoice Line";
        VATEXCode: Text;
        VATClauseDescription: Text;
    begin
        if ItemChargeStructures.Count() = 0 then
            exit;

        ChargeSalesInvLine.CopyFilters(SalesInvLine);
        ChargeSalesInvLine.SetRange(Type, ChargeSalesInvLine.Type::"Charge (Item)");
        if not ChargeSalesInvLine.FindSet() then
            exit;

        repeat
            if IsDocumentLevelItemCharge(ChargeSalesInvLine."Line No.") then begin
                PeppolVATHelper.GetVATClauseInfo(
                    ChargeSalesInvLine."VAT Bus. Posting Group", ChargeSalesInvLine."VAT Prod. Posting Group", DocumentLanguageCode, VATEXCode, VATClauseDescription);
                InsertItemChargeAllowanceCharge(RootXMLNode, ChargeSalesInvLine, CurrencyCode, true, VATEXCode, VATClauseDescription);
            end;
        until ChargeSalesInvLine.Next() = 0;
    end;

    local procedure InsertLineLevelItemChargeAllowanceCharges(var InvoiceLineElement: XmlElement; var SalesInvLine: Record "Sales Invoice Line"; CurrencyCode: Code[10])
    var
        ChargeSalesInvLine: Record "Sales Invoice Line";
        ChargeLineNos: List of [Integer];
        ChargeLineNo: Integer;
    begin
        if not LineLevelItemChargeLineNos.Get(SalesInvLine."Line No.", ChargeLineNos) then
            exit;

        foreach ChargeLineNo in ChargeLineNos do begin
            ChargeSalesInvLine.Get(SalesInvLine."Document No.", ChargeLineNo);
            InsertItemChargeAllowanceCharge(InvoiceLineElement, ChargeSalesInvLine, CurrencyCode, false, '', '');
        end;
    end;

    local procedure InsertItemChargeAllowanceCharges(var RootXMLNode: XmlElement; var SalesCrMemoLine: Record "Sales Cr.Memo Line"; CurrencyCode: Code[10])
    var
        ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line";
        VATEXCode: Text;
        VATClauseDescription: Text;
    begin
        if ItemChargeStructures.Count() = 0 then
            exit;

        ChargeSalesCrMemoLine.CopyFilters(SalesCrMemoLine);
        ChargeSalesCrMemoLine.SetRange(Type, ChargeSalesCrMemoLine.Type::"Charge (Item)");
        if not ChargeSalesCrMemoLine.FindSet() then
            exit;

        repeat
            if IsDocumentLevelItemCharge(ChargeSalesCrMemoLine."Line No.") then begin
                PeppolVATHelper.GetVATClauseInfo(
                    ChargeSalesCrMemoLine."VAT Bus. Posting Group", ChargeSalesCrMemoLine."VAT Prod. Posting Group", DocumentLanguageCode, VATEXCode, VATClauseDescription);
                InsertItemChargeAllowanceCharge(RootXMLNode, ChargeSalesCrMemoLine, CurrencyCode, true, VATEXCode, VATClauseDescription);
            end;
        until ChargeSalesCrMemoLine.Next() = 0;
    end;

    local procedure InsertLineLevelItemChargeAllowanceCharges(var CrMemoLineElement: XmlElement; var SalesCrMemoLine: Record "Sales Cr.Memo Line"; CurrencyCode: Code[10])
    var
        ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line";
        ChargeLineNos: List of [Integer];
        ChargeLineNo: Integer;
    begin
        if not LineLevelItemChargeLineNos.Get(SalesCrMemoLine."Line No.", ChargeLineNos) then
            exit;

        foreach ChargeLineNo in ChargeLineNos do begin
            ChargeSalesCrMemoLine.Get(SalesCrMemoLine."Document No.", ChargeLineNo);
            InsertItemChargeAllowanceCharge(CrMemoLineElement, ChargeSalesCrMemoLine, CurrencyCode, false, '', '');
        end;
    end;

    local procedure InsertItemChargeAllowanceCharge(var ParentXMLNode: XmlElement; ChargeSalesInvLine: Record "Sales Invoice Line"; CurrencyCode: Code[10]; InsertTaxCat: Boolean; VATEXCode: Text; VATClauseDescription: Text)
    var
        AllowanceChargeElement: XmlElement;
        ReasonCode: Code[10];
        ReasonText: Text[100];
    begin
        GetItemChargeReason(ChargeSalesInvLine, ReasonCode, ReasonText);
        AllowanceChargeElement :=
            CreateAllowanceCharge(
                EDocumentDEHelper.IsCharge(ChargeSalesInvLine.Amount),
                ReasonCode,
                ReasonText,
                FormatDecimal(EDocumentDEHelper.GetReportedAmount(ChargeSalesInvLine.Amount), AlwaysIncludeTwoDecimalPlacesForAmountFields),
                CurrencyCode);
        if InsertTaxCat then
            InsertTaxCategory(
                AllowanceChargeElement,
                GetTaxCategoryID(ChargeSalesInvLine."Tax Category", ChargeSalesInvLine."VAT Bus. Posting Group", ChargeSalesInvLine."VAT Prod. Posting Group"),
                ChargeSalesInvLine."VAT %", VATEXCode, VATClauseDescription);
        ParentXMLNode.Add(AllowanceChargeElement);
    end;

    local procedure InsertItemChargeAllowanceCharge(var ParentXMLNode: XmlElement; ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line"; CurrencyCode: Code[10]; InsertTaxCat: Boolean; VATEXCode: Text; VATClauseDescription: Text)
    var
        AllowanceChargeElement: XmlElement;
        ReasonCode: Code[10];
        ReasonText: Text[100];
    begin
        GetItemChargeReason(ChargeSalesCrMemoLine, ReasonCode, ReasonText);
        AllowanceChargeElement :=
            CreateAllowanceCharge(
                EDocumentDEHelper.IsCharge(ChargeSalesCrMemoLine.Amount),
                ReasonCode,
                ReasonText,
                FormatDecimal(EDocumentDEHelper.GetReportedAmount(ChargeSalesCrMemoLine.Amount), AlwaysIncludeTwoDecimalPlacesForAmountFields),
                CurrencyCode);
        if InsertTaxCat then
            InsertTaxCategory(
                AllowanceChargeElement,
                GetTaxCategoryID(ChargeSalesCrMemoLine."Tax Category", ChargeSalesCrMemoLine."VAT Bus. Posting Group", ChargeSalesCrMemoLine."VAT Prod. Posting Group"),
                ChargeSalesCrMemoLine."VAT %", VATEXCode, VATClauseDescription);
        ParentXMLNode.Add(AllowanceChargeElement);
    end;

    /// <summary>
    /// Creates a UBL cac:AllowanceCharge element with its child elements in the order the UBL schema requires.
    /// The caller adds the returned element to its parent, and may append a cac:TaxCategory to it beforehand,
    /// which the UBL schema expects after the elements written here.
    /// </summary>
    /// <param name="ChargeIndicator">True writes a charge, false writes an allowance.</param>
    /// <param name="ReasonCode">The allowance/charge reason code. Not written when empty.</param>
    /// <param name="ReasonText">The allowance/charge reason. Not written when empty.</param>
    /// <param name="FormattedAmount">The already formatted, non negative amount of the allowance/charge.</param>
    /// <param name="CurrencyCode">The currency of the amount.</param>
    /// <returns>The cac:AllowanceCharge element.</returns>
    local procedure CreateAllowanceCharge(ChargeIndicator: Boolean; ReasonCode: Code[10]; ReasonText: Text; FormattedAmount: Text; CurrencyCode: Code[10]) AllowanceChargeElement: XmlElement
    begin
        AllowanceChargeElement := XmlElement.Create('AllowanceCharge', XmlNamespaceCAC);
        AllowanceChargeElement.Add(XmlElement.Create('ChargeIndicator', XmlNamespaceCBC, GetChargeIndicator(ChargeIndicator)));
        if ReasonCode <> '' then
            AllowanceChargeElement.Add(XmlElement.Create('AllowanceChargeReasonCode', XmlNamespaceCBC, ReasonCode));
        if ReasonText <> '' then
            AllowanceChargeElement.Add(XmlElement.Create('AllowanceChargeReason', XmlNamespaceCBC, ReasonText));
        AllowanceChargeElement.Add(
            XmlElement.Create('Amount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormattedAmount));
    end;

    local procedure GetChargeIndicator(IsChargeIndicator: Boolean): Text
    begin
        if IsChargeIndicator then
            exit('true');
        exit('false');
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

    local procedure InsertInvoicedQuantity(var InvoiceLineElement: XmlElement; SalesInvLine: Record "Sales Invoice Line")
    begin
        if IsItemChargeInvoiceLine(SalesInvLine."Line No.") then begin
            InvoiceLineElement.Add(
                XmlElement.Create(
                    'InvoicedQuantity', XmlNamespaceCBC,
                    XmlAttribute.Create('unitCode', EDocItemChargeMapping.GetFallbackUnitOfMeasureCode(SalesInvLine."No.")),
                    FormatDecimalUnlimited(EDocItemChargeMapping.GetFallbackQuantity(GetLineNetAmount(SalesInvLine)))));
            exit;
        end;

        InvoiceLineElement.Add(
            XmlElement.Create(
                'InvoicedQuantity', XmlNamespaceCBC,
                XmlAttribute.Create('unitCode', GetLineUoMCode(SalesInvLine)),
                FormatDecimalUnlimited(SalesInvLine.Quantity)));
    end;

    local procedure InsertCreditedQuantity(var CrMemoLineElement: XmlElement; SalesCrMemoLine: Record "Sales Cr.Memo Line")
    begin
        if IsItemChargeInvoiceLine(SalesCrMemoLine."Line No.") then begin
            CrMemoLineElement.Add(
                XmlElement.Create(
                    'CreditedQuantity', XmlNamespaceCBC,
                    XmlAttribute.Create('unitCode', EDocItemChargeMapping.GetFallbackUnitOfMeasureCode(SalesCrMemoLine."No.")),
                    FormatDecimalUnlimited(EDocItemChargeMapping.GetFallbackQuantity(GetLineNetAmount(SalesCrMemoLine)))));
            exit;
        end;

        CrMemoLineElement.Add(
            XmlElement.Create(
                'CreditedQuantity', XmlNamespaceCBC,
                XmlAttribute.Create('unitCode', GetLineUoMCode(SalesCrMemoLine)),
                FormatDecimalUnlimited(SalesCrMemoLine.Quantity)));
    end;

    local procedure GetInvoiceLineUnitPrice(SalesInvLine: Record "Sales Invoice Line"): Decimal
    begin
        if not IsItemChargeInvoiceLine(SalesInvLine."Line No.") then
            exit(SalesInvLine."Unit Price");

        exit(EDocItemChargeMapping.GetFallbackUnitPrice(GetLineNetAmount(SalesInvLine)));
    end;

    local procedure GetInvoiceLineUnitPrice(SalesCrMemoLine: Record "Sales Cr.Memo Line"): Decimal
    begin
        if not IsItemChargeInvoiceLine(SalesCrMemoLine."Line No.") then
            exit(SalesCrMemoLine."Unit Price");

        exit(EDocItemChargeMapping.GetFallbackUnitPrice(GetLineNetAmount(SalesCrMemoLine)));
    end;

    local procedure GetLineNetAmount(SalesInvLine: Record "Sales Invoice Line"): Decimal
    begin
        exit(SalesInvLine.Amount + SalesInvLine."Inv. Discount Amount");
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

    local procedure InsertAccountingSupplierParty(RespCenterCode: Code[10]; SalespersonCode: Code[20]; var RootXMLNode: XmlElement; PaymentMethodCode: Code[10]; CompanyBankAccountCode: Code[20]; DirectDebitMandateID: Code[35])
    var
        AccountingSupplierPartyElement: XmlElement;
        PaymentMeansCode: Code[3];
    begin
        AccountingSupplierPartyElement := XmlElement.Create('AccountingSupplierParty', XmlNamespaceCAC);
        PaymentMeansCode := DEPaymentMeansHelper.GetEffectivePaymentMeansCode(PaymentMethodCode, DirectDebitMandateID);
        case PaymentMeansCode of
            '49', '59':
                InsertDirectDebitSupplierParty(RespCenterCode, SalespersonCode, AccountingSupplierPartyElement, CompanyBankAccountCode);
            else
                InsertStandardSupplierParty(RespCenterCode, SalespersonCode, AccountingSupplierPartyElement);
        end;
        RootXMLNode.Add(AccountingSupplierPartyElement);
    end;

    local procedure InsertDirectDebitSupplierParty(RespCenterCode: Code[10]; SalespersonCode: Code[20]; var AccountingSupplierPartyElement: XmlElement; CompanyBankAccountCode: Code[20])
    var
        CreditorNo: Code[35];
    begin
        // BT-90 Bank assigned creditor identifier (BG-19), required for SEPA Direct Debit.
        CreditorNo := DEPaymentMeansHelper.GetCreditorNo(CompanyBankAccountCode);
        InsertSupplierParty(RespCenterCode, SalespersonCode, AccountingSupplierPartyElement, CreditorNo);
    end;

    local procedure InsertStandardSupplierParty(RespCenterCode: Code[10]; SalespersonCode: Code[20]; var AccountingSupplierPartyElement: XmlElement)
    begin
        InsertSupplierParty(RespCenterCode, SalespersonCode, AccountingSupplierPartyElement);
    end;

    local procedure InsertDelivery(var RootXMLNode: XmlElement; SalesInvoiceHeader: Record "Sales Invoice Header")
    var
        DeliveryAddress: Record "Standard Address";
        ActualDeliveryDate: Date;
        DeliveryGLN: Code[13];
        DeliveryElement: XmlElement;
    begin
        DeliveryAddress.Address := SalesInvoiceHeader."Ship-to Address";
        DeliveryAddress."Address 2" := SalesInvoiceHeader."Ship-to Address 2";
        DeliveryAddress.City := SalesInvoiceHeader."Ship-to City";
        DeliveryAddress."Post Code" := SalesInvoiceHeader."Ship-to Post Code";
        DeliveryAddress.County := SalesInvoiceHeader."Ship-to County";
        DeliveryAddress."Country/Region Code" := SalesInvoiceHeader."Ship-to Country/Region Code";
        ActualDeliveryDate := SalesInvoiceHeader."Shipment Date";
        DeliveryGLN := GetDeliveryGLN(SalesInvoiceHeader."Sell-to Customer No.", SalesInvoiceHeader."Ship-to Code");

        OnInsertDeliveryOnBeforeCreateSalesInvDeliveryElement(SalesInvoiceHeader, ActualDeliveryDate, DeliveryAddress, DeliveryGLN);

        if not CreateDeliveryElement(DeliveryElement, ActualDeliveryDate, SalesInvoiceHeader."Ship-to Name", DeliveryAddress, DeliveryGLN) then
            exit;

        OnInsertDeliveryOnBeforeAddSalesInvDeliveryElement(SalesInvoiceHeader, DeliveryElement);
        RootXMLNode.Add(DeliveryElement);
    end;

    local procedure InsertDelivery(var RootXMLNode: XmlElement; SalesCrMemoHeader: Record "Sales Cr.Memo Header")
    var
        DeliveryAddress: Record "Standard Address";
        ActualDeliveryDate: Date;
        DeliveryGLN: Code[13];
        DeliveryElement: XmlElement;
    begin
        DeliveryAddress.Address := SalesCrMemoHeader."Ship-to Address";
        DeliveryAddress."Address 2" := SalesCrMemoHeader."Ship-to Address 2";
        DeliveryAddress.City := SalesCrMemoHeader."Ship-to City";
        DeliveryAddress."Post Code" := SalesCrMemoHeader."Ship-to Post Code";
        DeliveryAddress.County := SalesCrMemoHeader."Ship-to County";
        DeliveryAddress."Country/Region Code" := SalesCrMemoHeader."Ship-to Country/Region Code";
        ActualDeliveryDate := SalesCrMemoHeader."Shipment Date";
        DeliveryGLN := GetDeliveryGLN(SalesCrMemoHeader."Sell-to Customer No.", SalesCrMemoHeader."Ship-to Code");

        OnInsertDeliveryOnBeforeCreateSalesCrMemoDeliveryElement(SalesCrMemoHeader, ActualDeliveryDate, DeliveryAddress, DeliveryGLN);

        if not CreateDeliveryElement(DeliveryElement, ActualDeliveryDate, SalesCrMemoHeader."Ship-to Name", DeliveryAddress, DeliveryGLN) then
            exit;

        OnInsertDeliveryOnBeforeAddSalesCrMemoDeliveryElement(SalesCrMemoHeader, DeliveryElement);
        RootXMLNode.Add(DeliveryElement);
    end;

    local procedure CreateDeliveryElement(var DeliveryElement: XmlElement; ActualDeliveryDate: Date; ShipToName: Text[100]; DeliveryAddress: Record "Standard Address"; DeliveryGLN: Code[13]): Boolean
    begin
        // The delivery information (BG-13) is optional: write it only when there is something to deliver to or a date to state.
        if (ActualDeliveryDate = 0D) and (ShipToName = '') and (DeliveryGLN = '') and not HasDeliveryAddress(DeliveryAddress) then
            exit(false);

        DeliveryElement := XmlElement.Create('Delivery', XmlNamespaceCAC);

        if ActualDeliveryDate <> 0D then
            DeliveryElement.Add(XmlElement.Create('ActualDeliveryDate', XmlNamespaceCBC, FormatDate(ActualDeliveryDate)));

        if (DeliveryGLN <> '') or HasDeliveryAddress(DeliveryAddress) then
            InsertDeliveryLocation(DeliveryElement, DeliveryAddress, DeliveryGLN);

        // UBL DeliveryType sequence: DeliveryParty follows DeliveryLocation.
        if ShipToName <> '' then
            InsertDeliveryParty(DeliveryElement, ShipToName);

        exit(true);
    end;

    local procedure InsertDeliveryParty(var DeliveryElement: XmlElement; ShipToName: Text[100])
    var
        DeliveryPartyElement, PartyNameElement : XmlElement;
    begin
        // Deliver to party name (BT-70)
        PartyNameElement := XmlElement.Create('PartyName', XmlNamespaceCAC);
        PartyNameElement.Add(XmlElement.Create('Name', XmlNamespaceCBC, ShipToName));
        DeliveryPartyElement := XmlElement.Create('DeliveryParty', XmlNamespaceCAC);
        DeliveryPartyElement.Add(PartyNameElement);
        DeliveryElement.Add(DeliveryPartyElement);
    end;

    local procedure InsertDeliveryLocation(var DeliveryElement: XmlElement; DeliveryAddress: Record "Standard Address"; DeliveryGLN: Code[13]);
    var
        DeliveryLocationElement: XmlElement;
    begin
        DeliveryLocationElement := XmlElement.Create('DeliveryLocation', XmlNamespaceCAC);
        if DeliveryGLN <> '' then
            DeliveryLocationElement.Add(XmlElement.Create('ID', XmlNamespaceCBC, XmlAttribute.Create('schemeID', GLNSchemeIDTok), DeliveryGLN));
        if HasDeliveryAddress(DeliveryAddress) then
            InsertDeliveryAddress(DeliveryLocationElement, DeliveryAddress);
        DeliveryElement.Add(DeliveryLocationElement);
    end;

    local procedure InsertDeliveryAddress(var DeliveryLocationElement: XmlElement; DeliveryAddress: Record "Standard Address")
    var
        AddressElement: XmlElement;
    begin
        AddressElement := XmlElement.Create('Address', XmlNamespaceCAC);
        if DeliveryAddress.Address <> '' then
            AddressElement.Add(XmlElement.Create('StreetName', XmlNamespaceCBC, DeliveryAddress.Address));
        if DeliveryAddress."Address 2" <> '' then
            AddressElement.Add(XmlElement.Create('AdditionalStreetName', XmlNamespaceCBC, DeliveryAddress."Address 2"));
        if DeliveryAddress.City <> '' then
            AddressElement.Add(XmlElement.Create('CityName', XmlNamespaceCBC, DeliveryAddress.City));
        if DeliveryAddress."Post Code" <> '' then
            AddressElement.Add(XmlElement.Create('PostalZone', XmlNamespaceCBC, DeliveryAddress."Post Code"));
        if DeliveryAddress.County <> '' then
            AddressElement.Add(XmlElement.Create('CountrySubentity', XmlNamespaceCBC, DeliveryAddress.County));
        InsertCountry(AddressElement, GetCountryISOCode(GetCountryRegionCode(DeliveryAddress."Country/Region Code")));
        DeliveryLocationElement.Add(AddressElement);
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

    local procedure InsertAddress(var RootElement: XmlElement; ElementName: Text; Address: Record "Standard Address");
    var
        AddressElement: XmlElement;
        IdentificationCode: Code[2];
    begin
        AddressElement := XmlElement.Create(ElementName, XmlNamespaceCAC);
        AddressElement.Add(XmlElement.Create('StreetName', XmlNamespaceCBC, Address.Address));
        if Address."Address 2" <> '' then
            AddressElement.Add(XmlElement.Create('AdditionalStreetName', XmlNamespaceCBC, Address."Address 2"));
        AddressElement.Add(XmlElement.Create('CityName', XmlNamespaceCBC, Address.City));
        AddressElement.Add(XmlElement.Create('PostalZone', XmlNamespaceCBC, Address."Post Code"));
        IdentificationCode := GetCountryISOCode(GetCountryRegionCode(Address."Country/Region Code"));
        InsertCountry(AddressElement, IdentificationCode);
        RootElement.Add(AddressElement);
    end;

    local procedure InsertCountry(var AddressElement: XmlElement; IdentificationCode: Text);
    var
        CountryElement: XmlElement;
    begin
        CountryElement := XmlElement.Create('Country', XmlNamespaceCAC);
        CountryElement.Add(XmlElement.Create('IdentificationCode', XmlNamespaceCBC, IdentificationCode));
        AddressElement.Add(CountryElement);
    end;

    local procedure InsertPaymentMeans(var RootXMLNode: XmlElement; PaymentMethodCode: Code[10]; CompanyBankAccountCode: Code[20]; DirectDebitMandateID: Code[35])
    var
        PaymentMeansElement: XmlElement;
        PaymentMeansCode: Code[3];
    begin
        PaymentMeansCode := DEPaymentMeansHelper.GetEffectivePaymentMeansCode(PaymentMethodCode, DirectDebitMandateID);
        PaymentMeansElement := XmlElement.Create('PaymentMeans', XmlNamespaceCAC);
        PaymentMeansElement.Add(XmlElement.Create('PaymentMeansCode', XmlNamespaceCBC, PaymentMeansCode));

        case PaymentMeansCode of
            '30', '58':
                InsertCreditTransferPaymentMeans(PaymentMeansElement, CompanyBankAccountCode);
            '49', '59':
                InsertDirectDebitPaymentMeans(PaymentMeansElement, DirectDebitMandateID);
        end;

        // The original source document, so that a subscriber sees the service header and not the sales header it was transferred to.
        OnInsertPaymentMeansOnBeforeAddToRoot(PaymentMeansElement, SourceDocumentRecordRef);
        RootXMLNode.Add(PaymentMeansElement);
    end;

    local procedure InsertDirectDebitPaymentMeans(var PaymentMeansElement: XmlElement; DirectDebitMandateID: Code[35])
    var
        SEPADirectDebitMandate: Record "SEPA Direct Debit Mandate";
        CustomerBankAccount: Record "Customer Bank Account";
        PaymentMandateElement: XmlElement;
        PayerFinancialAccountElement: XmlElement;
    begin
        // BG-17 CREDIT TRANSFER (PayeeFinancialAccount) must not be sent for direct debit (BR-DE-25-b).
        // The creditor is identified by BT-90 in the supplier party instead.
        if DirectDebitMandateID = '' then
            exit;

        // BG-19 DIRECT DEBIT -> PaymentMandate.
        PaymentMandateElement := XmlElement.Create('PaymentMandate', XmlNamespaceCAC);
        // BT-89 Mandate reference identifier.
        PaymentMandateElement.Add(XmlElement.Create('ID', XmlNamespaceCBC, DirectDebitMandateID));
        // BT-91 Debited account identifier: customer account (debtor), resolved from the mandate.
        SEPADirectDebitMandate.SetLoadFields(SEPADirectDebitMandate."Customer No.", SEPADirectDebitMandate."Customer Bank Account Code");
        if SEPADirectDebitMandate.Get(DirectDebitMandateID) then begin
            CustomerBankAccount.SetLoadFields(CustomerBankAccount.IBAN);
            if CustomerBankAccount.Get(SEPADirectDebitMandate."Customer No.", SEPADirectDebitMandate."Customer Bank Account Code") then
                if CustomerBankAccount.IBAN <> '' then begin
                    PayerFinancialAccountElement := XmlElement.Create('PayerFinancialAccount', XmlNamespaceCAC);
                    PayerFinancialAccountElement.Add(XmlElement.Create('ID', XmlNamespaceCBC, GetIBAN(CustomerBankAccount.IBAN)));
                    PaymentMandateElement.Add(PayerFinancialAccountElement);
                end;
        end;
        PaymentMeansElement.Add(PaymentMandateElement);
    end;

    local procedure InsertCreditTransferPaymentMeans(var PaymentMeansElement: XmlElement; CompanyBankAccountCode: Code[20])
    begin
        // BT-84 Payment account identifier -> PayeeFinancialAccount (company account), for invoices and credit memos alike.
        // Customer bank data is intentionally not used as payee here - see tech-design.md #5/#10 (BG-17/BT-84 describe the
        // seller's account; BG-10 Payee only applies when the payee differs from the seller, which is not the case here).
        InsertPayeeFinancialAccount(PaymentMeansElement, 'PayeeFinancialAccount', CompanyBankAccountCode);
    end;

    local procedure InsertPayeeFinancialAccount(var PaymentMeansElement: XmlElement; PayeeFinancialAccount: Text[30]; CompanyBankAccountCode: Code[20]);
    var
        PayeeFinancialAccountElement: XmlElement;
        IBAN: Text[50];
        SWIFTCode: Code[20];
    begin
        PayeeFinancialAccountElement := XmlElement.Create(PayeeFinancialAccount, XmlNamespaceCAC);
        GetBankAccountPaymentDetails(CompanyBankAccountCode, IBAN, SWIFTCode);
        PayeeFinancialAccountElement.Add(XmlElement.Create('ID', XmlNamespaceCBC, GetIBAN(IBAN)));
        if SWIFTCode <> '' then
            InsertFinancialInstitutionBranch(PayeeFinancialAccountElement, SWIFTCode);
        PaymentMeansElement.Add(PayeeFinancialAccountElement);
    end;

    local procedure InsertFinancialInstitutionBranch(var RootElement: XmlElement; SWIFTCode: Code[20]);
    var
        FinancialInstitutionBranchElement: XmlElement;
    begin
        FinancialInstitutionBranchElement := XmlElement.Create('FinancialInstitutionBranch', XmlNamespaceCAC);
        FinancialInstitutionBranchElement.Add(XmlElement.Create('ID', XmlNamespaceCBC, GetIBAN(SWIFTCode)));
        RootElement.Add(FinancialInstitutionBranchElement);
    end;

    local procedure InsertPaymentTerms(var RootXMLNode: XmlElement; PaymentTermsCode: Code[10])
    var
        PaymentTerms: Record "Payment Terms";
        PaymentTermsElement: XmlElement;
    begin
        if PaymentTermsCode = '' then
            exit;
        PaymentTermsElement := XmlElement.Create('PaymentTerms', XmlNamespaceCAC);
        if PaymentTerms.Get(PaymentTermsCode) then
            PaymentTermsElement.Add(XmlElement.Create('Note', XmlNamespaceCBC, PaymentTerms.Description));
        RootXMLNode.Add(PaymentTermsElement);
    end;

    local procedure InsertItem(var RootElement: XmlElement; var SalesInvLine: Record "Sales Invoice Line");
    var
        ItemElement: XmlElement;
    begin
        ItemElement := XmlElement.Create('Item', XmlNamespaceCAC);
        if SalesInvLine."Description 2" <> '' then
            ItemElement.Add(XmlElement.Create('Description', XmlNamespaceCBC, SalesInvLine."Description 2"));
        ItemElement.Add(XmlElement.Create('Name', XmlNamespaceCBC, SalesInvLine.Description));
        InsertSellersItemIdentification(ItemElement, SalesInvLine."No.");
        if SalesInvLine.Type = SalesInvLine.Type::Item then
            InsertStandardItemIdentification(ItemElement, SalesInvLine."No.");
        InsertClassifiedTaxCategory(ItemElement, GetTaxCategoryID(SalesInvLine."Tax Category", SalesInvLine."VAT Bus. Posting Group", SalesInvLine."VAT Prod. Posting Group"), SalesInvLine."VAT %");
        RootElement.Add(ItemElement);
    end;

    local procedure InsertItem(var RootElement: XmlElement; var SalesCrMemoLine: Record "Sales Cr.Memo Line");
    var
        ItemElement: XmlElement;
    begin
        ItemElement := XmlElement.Create('Item', XmlNamespaceCAC);
        if SalesCrMemoLine."Description 2" <> '' then
            ItemElement.Add(XmlElement.Create('Description', XmlNamespaceCBC, SalesCrMemoLine."Description 2"));
        ItemElement.Add(XmlElement.Create('Name', XmlNamespaceCBC, SalesCrMemoLine.Description));
        InsertSellersItemIdentification(ItemElement, SalesCrMemoLine."No.");
        if SalesCrMemoLine.Type = SalesCrMemoLine.Type::Item then
            InsertStandardItemIdentification(ItemElement, SalesCrMemoLine."No.");
        InsertClassifiedTaxCategory(ItemElement, GetTaxCategoryID(SalesCrMemoLine."Tax Category", SalesCrMemoLine."VAT Bus. Posting Group", SalesCrMemoLine."VAT Prod. Posting Group"), SalesCrMemoLine."VAT %");
        RootElement.Add(ItemElement);
    end;

    local procedure InsertPrice(var RootElement: XmlElement; UnitPrice: Decimal; CurrencyCode: Code[10]);
    var
        PriceElement: XmlElement;
    begin
        PriceElement := XmlElement.Create('Price', XmlNamespaceCAC);
        PriceElement.Add(XmlElement.Create('PriceAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimalUnlimited(UnitPrice, AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        RootElement.Add(PriceElement);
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

    local procedure InsertInvoicePeriod(var RootElement: XmlElement; StartDate: Date; EndDate: Date);
    var
        InvoicePeriodElement: XmlElement;
    begin
        InvoicePeriodElement := XmlElement.Create('InvoicePeriod', XmlNamespaceCAC);
        InvoicePeriodElement.Add(XmlElement.Create('StartDate', XmlNamespaceCBC, StartDate));
        InvoicePeriodElement.Add(XmlElement.Create('EndDate', XmlNamespaceCBC, EndDate));
        RootElement.Add(InvoicePeriodElement);
    end;

    local procedure InsertSellersItemIdentification(var ItemElement: XmlElement; ItemNo: Code[20]);
    var
        SellersItemIdElement: XmlElement;
    begin
        SellersItemIdElement := XmlElement.Create('SellersItemIdentification', XmlNamespaceCAC);
        SellersItemIdElement.Add(XmlElement.Create('ID', XmlNamespaceCBC, ItemNo));
        ItemElement.Add(SellersItemIdElement);
    end;

    local procedure InsertStandardItemIdentification(var ItemElement: XmlElement; ItemNo: Code[20])
    var
        StandardItemIdElement: XmlElement;
        GTIN: Code[14];
    begin
        GTIN := GetItemGTIN(ItemNo);
        if GTIN = '' then
            exit;

        StandardItemIdElement := XmlElement.Create('StandardItemIdentification', XmlNamespaceCAC);
        StandardItemIdElement.Add(XmlElement.Create('ID', XmlNamespaceCBC, XmlAttribute.Create('schemeID', '0160'), GTIN));
        ItemElement.Add(StandardItemIdElement);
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

    local procedure InsertPartyIdentification(var PartyElement: XmlElement; ID: Text);
    begin
        InsertPartyIdentification(PartyElement, ID, '');
    end;

    local procedure InsertPartyIdentification(var PartyElement: XmlElement; ID: Text; SchemeID: Text);
    var
        IDElement: XmlElement;
        PartyIdentificationElement: XmlElement;
    begin
        PartyIdentificationElement := XmlElement.Create('PartyIdentification', XmlNamespaceCAC);
        if SchemeID <> '' then
            IDElement := XmlElement.Create('ID', XmlNamespaceCBC, XmlAttribute.Create('schemeID', SchemeID), ID)
        else
            IDElement := XmlElement.Create('ID', XmlNamespaceCBC, ID);
        PartyIdentificationElement.Add(IDElement);
        PartyElement.Add(PartyIdentificationElement);
    end;

    local procedure InsertPartyName(var PartyElement: XmlElement; Name: Text);
    var
        PartyNameElement: XmlElement;
    begin
        PartyNameElement := XmlElement.Create('PartyName', XmlNamespaceCAC);
        PartyNameElement.Add(XmlElement.Create('Name', XmlNamespaceCBC, Name));
        PartyElement.Add(PartyNameElement);
    end;

    local procedure InsertPartyTaxScheme(var PartyElement: XmlElement; VATRegistrationNo: Text[20]; CountryCode: Code[10]);
    begin
        InsertPartyTaxScheme(PartyElement, GetVATRegistrationNo(VATRegistrationNo, CountryCode));
    end;

    local procedure InsertPartyTaxScheme(var PartyElement: XmlElement; VATRegistrationNo: Text)
    var
        PartyTaxSchemeElement: XmlElement;
    begin
        PartyTaxSchemeElement := XmlElement.Create('PartyTaxScheme', XmlNamespaceCAC);
        PartyTaxSchemeElement.Add(XmlElement.Create('CompanyID', XmlNamespaceCBC, VATRegistrationNo));
        InsertTaxScheme(PartyTaxSchemeElement);
        PartyElement.Add(PartyTaxSchemeElement);
    end;

    local procedure InsertPartyRegistrationNoTaxScheme(var PartyElement: XmlElement; RegistrationNo: Text[20])
    var
        PartyTaxSchemeElement: XmlElement;
        TaxSchemeElement: XmlElement;
    begin
        PartyTaxSchemeElement := XmlElement.Create('PartyTaxScheme', XmlNamespaceCAC);
        PartyTaxSchemeElement.Add(XmlElement.Create('CompanyID', XmlNamespaceCBC, RegistrationNo));
        TaxSchemeElement := XmlElement.Create('TaxScheme', XmlNamespaceCAC);
        TaxSchemeElement.Add(XmlElement.Create('ID', XmlNamespaceCBC, 'FC'));
        PartyTaxSchemeElement.Add(TaxSchemeElement);
        PartyElement.Add(PartyTaxSchemeElement);
    end;

    local procedure InsertTaxScheme(var RootElement: XmlElement)
    var
        TaxSchemeElement: XmlElement;
    begin
        TaxSchemeElement := XmlElement.Create('TaxScheme', XmlNamespaceCAC);
        TaxSchemeElement.Add(XmlElement.Create('ID', XmlNamespaceCBC, 'VAT'));
        RootElement.Add(TaxSchemeElement);
    end;

    local procedure InsertPartyLegalEntity(var PartyElement: XmlElement);
    var
        PartyLegalEntityElement: XmlElement;
    begin
        PartyLegalEntityElement := XmlElement.Create('PartyLegalEntity', XmlNamespaceCAC);
        PartyLegalEntityElement.Add(XmlElement.Create('RegistrationName', XmlNamespaceCBC, CompanyInformation.Name));
        if CompanyInformation."Use GLN in Electronic Document" and (CompanyInformation.GLN <> '') then
            PartyLegalEntityElement.Add(XmlElement.Create('CompanyID', XmlNamespaceCBC, XmlAttribute.Create('schemeID', GLNSchemeIDTok), CompanyInformation.GLN))
        else
            PartyLegalEntityElement.Add(XmlElement.Create('CompanyID', XmlNamespaceCBC, GetVATRegistrationNo(CompanyInformation."VAT Registration No.", CompanyInformation."Country/Region Code")));
        PartyElement.Add(PartyLegalEntityElement);
    end;

    local procedure InsertCustomerPartyLegalEntity(var PartyElement: XmlElement; CustomerName: Text[100]; CustomerGLN: Code[13]; CustomerRegistrationNo: Text[50]);
    var
        PartyLegalEntityElement: XmlElement;
    begin
        PartyLegalEntityElement := XmlElement.Create('PartyLegalEntity', XmlNamespaceCAC);
        PartyLegalEntityElement.Add(XmlElement.Create('RegistrationName', XmlNamespaceCBC, CustomerName));
        if CustomerGLN <> '' then
            PartyLegalEntityElement.Add(XmlElement.Create('CompanyID', XmlNamespaceCBC, XmlAttribute.Create('schemeID', GLNSchemeIDTok), CustomerGLN))
        else
            if CustomerRegistrationNo <> '' then
                PartyLegalEntityElement.Add(XmlElement.Create('CompanyID', XmlNamespaceCBC, CustomerRegistrationNo));
        PartyElement.Add(PartyLegalEntityElement);
    end;

    local procedure InsertContact(var RootElement: XmlElement; ContactName: Text[100]; Email: Text[250]);
    var
        ContactElement: XmlElement;
    begin
        ContactElement := XmlElement.Create('Contact', XmlNamespaceCAC);
        ContactElement.Add(XmlElement.Create('Name', XmlNamespaceCBC, ContactName));
        if Email <> '' then
            ContactElement.Add(XmlElement.Create('ElectronicMail', XmlNamespaceCBC, Email));
        RootElement.Add(ContactElement);
    end;

    local procedure InsertSupplierContact(SalespersonCode: Code[20]; var RootElement: XmlElement)
    var
        ContactElement: XmlElement;
        ContactName: Text;
        EmailAddress: Text;
        PhoneNumber: Text;
    begin
        if not SetSupplierContactFromSalesPerson(SalespersonCode, ContactName, PhoneNumber, EmailAddress) then
            SetSupplierContactFromCompanyInformation(ContactName, PhoneNumber, EmailAddress);

        ContactElement := XmlElement.Create('Contact', XmlNamespaceCAC);
        ContactElement.Add(XmlElement.Create('Name', XmlNamespaceCBC, ContactName));
        ContactElement.Add(XmlElement.Create('Telephone', XmlNamespaceCBC, PhoneNumber));
        ContactElement.Add(XmlElement.Create('ElectronicMail', XmlNamespaceCBC, EmailAddress));
        RootElement.Add(ContactElement);
    end;

    local procedure SetSupplierContactFromSalesPerson(SalespersonCode: Code[20]; var ContactName: Text; var PhoneNumber: Text; var EmailAddress: Text): Boolean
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

    local procedure SetSupplierContactFromCompanyInformation(var ContactName: Text; var PhoneNumber: Text; var EmailAddress: Text)
    begin
        ContactName := CompanyInformation."Contact Person";
        PhoneNumber := CompanyInformation."Phone No.";
        EmailAddress := CompanyInformation."E-Mail";
    end;

    local procedure InsertSupplierParty(RespCenterCode: Code[10]; SalespersonCode: Code[20]; var AccountingSupplierPartyElement: XmlElement);
    begin
        InsertSupplierParty(RespCenterCode, SalespersonCode, AccountingSupplierPartyElement, '');
    end;

    local procedure InsertSupplierParty(RespCenterCode: Code[10]; SalespersonCode: Code[20]; var AccountingSupplierPartyElement: XmlElement; CreditorNo: Code[35]);
    var
        TempCompanyAddress: Record "Standard Address" temporary;
        PartyElement: XmlElement;
    begin
        PartyElement := XmlElement.Create('Party', XmlNamespaceCAC);

        PartyElement.Add(XmlElement.Create('EndpointID', XmlNamespaceCBC, XmlAttribute.Create('schemeID', 'EM'), CompanyInformation."E-Mail"));
        if CompanyInformation."Use GLN in Electronic Document" and (CompanyInformation.GLN <> '') then
            InsertPartyIdentification(PartyElement, CompanyInformation.GLN, GLNSchemeIDTok)
        else
            InsertPartyIdentification(PartyElement, GetVATRegistrationNo(CompanyInformation."VAT Registration No.", CompanyInformation."Country/Region Code"));
        // BT-90 Bank assigned creditor identifier (BG-19), required for SEPA Direct Debit.
        if CreditorNo <> '' then
            InsertPartyIdentification(PartyElement, CreditorNo, SEPASchemeIDTok);
        InsertPartyName(PartyElement, CompanyInformation.Name);
        TempCompanyAddress.CopyFromCompanyInformation(CompanyInformation);
        UpdateSellerAddressFromResponsibilityCenter(RespCenterCode, TempCompanyAddress);
        InsertAddress(PartyElement, 'PostalAddress', TempCompanyAddress);
        if CompanyInformation."VAT Registration No." = '' then begin
            if CompanyInformation."Use Reg. No. in E-Document" and
               (CompanyInformation.GLN = '') and
               (CompanyInformation."Registration No." <> '')
            then
                InsertPartyRegistrationNoTaxScheme(PartyElement, CompanyInformation."Registration No.");
        end else
            if not AllLinesNotSubjectToVAT then
                InsertPartyTaxScheme(PartyElement, CompanyInformation."VAT Registration No.", CompanyInformation."Country/Region Code");
        InsertPartyLegalEntity(PartyElement);
        InsertSupplierContact(SalespersonCode, PartyElement);
        AccountingSupplierPartyElement.Add(PartyElement);
    end;

    local procedure InsertAccountingCustomerParty(var RootXMLNode: XmlElement; SalesInvoiceHeader: Record "Sales Invoice Header")
    var
        BillToAddress: Record "Standard Address";
        Customer: Record Customer;
        VATRegNo: Text[20];
        CustomerGLN: Code[13];
        CustomerRegistrationNo: Text[50];
        PartyName: Text[100];
        CustomerName: Text[100];
        ContactName: Text[100];
        ContactEMail: Text[250];
        AccountingCustomerParty: XmlElement;
        OriginalContactEMail: Text[250];
        BuyerEndpointID: Text;
        BuyerEndpointSchemeID: Text;
    begin
        BillToAddress.Address := SalesInvoiceHeader."Bill-to Address";
        BillToAddress."Address 2" := SalesInvoiceHeader."Bill-to Address 2";
        BillToAddress.City := SalesInvoiceHeader."Bill-to City";
        BillToAddress."Post Code" := SalesInvoiceHeader."Bill-to Post Code";
        BillToAddress."Country/Region Code" := SalesInvoiceHeader."Bill-to Country/Region Code";

        if Customer.Get(SalesInvoiceHeader."Sell-to Customer No.") then;
        if Customer."Use GLN in Electronic Document" then
            CustomerGLN := Customer.GLN;
        if Customer."Use Reg. No. in E-Document" and (Customer.GLN = '') and (Customer."VAT Registration No." = '') and (Customer."Registration Number" <> '') then
            CustomerRegistrationNo := Customer."Registration Number";
        VATRegNo := SalesInvoiceHeader."VAT Registration No.";
        PartyName := SalesInvoiceHeader."Bill-to Name";
        CustomerName := SalesInvoiceHeader."Sell-to Customer Name";
        ContactName := SalesInvoiceHeader."Sell-to Contact";
        EDocumentDEHelper.GetBuyerElectronicAddress(GetBuyerSourceDocument(SalesInvoiceHeader), EDocumentService, ContactEMail, BuyerEndpointID, BuyerEndpointSchemeID);
        OriginalContactEMail := ContactEMail;

        OnInsertAccountingCustomerPartyOnBeforeCreateSalesInvoiceElement(SalesInvoiceHeader, VATRegNo, CustomerGLN, CustomerRegistrationNo, PartyName, BillToAddress, CustomerName, ContactName, ContactEMail);
        SyncBuyerEMailEndpoint(OriginalContactEMail, ContactEMail, BuyerEndpointID, BuyerEndpointSchemeID);

        AccountingCustomerParty := XmlElement.Create('AccountingCustomerParty', XmlNamespaceCAC);
        InsertCustomerParty(AccountingCustomerParty, VATRegNo, SalesInvoiceHeader."VAT Country/Region Code", CustomerGLN, CustomerRegistrationNo, PartyName, BillToAddress, CustomerName, ContactName, ContactEMail, BuyerEndpointID, BuyerEndpointSchemeID);
        RootXMLNode.Add(AccountingCustomerParty);
    end;

    local procedure InsertAccountingCustomerParty(var RootXMLNode: XmlElement; SalesCrMemoHeader: Record "Sales Cr.Memo Header")
    var
        BillToAddress: Record "Standard Address";
        Customer: Record Customer;
        VATRegNo: Text[20];
        CustomerGLN: Code[13];
        CustomerRegistrationNo: Text[50];
        PartyName: Text[100];
        CustomerName: Text[100];
        ContactName: Text[100];
        ContactEMail: Text[250];
        AccountingCustomerParty: XmlElement;
        OriginalContactEMail: Text[250];
        BuyerEndpointID: Text;
        BuyerEndpointSchemeID: Text;
    begin
        BillToAddress.Address := SalesCrMemoHeader."Bill-to Address";
        BillToAddress."Address 2" := SalesCrMemoHeader."Bill-to Address 2";
        BillToAddress.City := SalesCrMemoHeader."Bill-to City";
        BillToAddress."Post Code" := SalesCrMemoHeader."Bill-to Post Code";
        BillToAddress."Country/Region Code" := SalesCrMemoHeader."Bill-to Country/Region Code";

        if Customer.Get(SalesCrMemoHeader."Sell-to Customer No.") then;
        if Customer."Use GLN in Electronic Document" then
            CustomerGLN := Customer.GLN;
        if Customer."Use Reg. No. in E-Document" and (Customer.GLN = '') and (Customer."VAT Registration No." = '') and (Customer."Registration Number" <> '') then
            CustomerRegistrationNo := Customer."Registration Number";
        VATRegNo := SalesCrMemoHeader."VAT Registration No.";
        PartyName := SalesCrMemoHeader."Bill-to Name";
        CustomerName := SalesCrMemoHeader."Sell-to Customer Name";
        ContactName := SalesCrMemoHeader."Sell-to Contact";
        EDocumentDEHelper.GetBuyerElectronicAddress(GetBuyerSourceDocument(SalesCrMemoHeader), EDocumentService, ContactEMail, BuyerEndpointID, BuyerEndpointSchemeID);
        OriginalContactEMail := ContactEMail;

        OnInsertAccountingCustomerPartyOnBeforeCreateSalesCrMemoElement(SalesCrMemoHeader, VATRegNo, CustomerGLN, CustomerRegistrationNo, PartyName, BillToAddress, CustomerName, ContactName, ContactEMail);
        SyncBuyerEMailEndpoint(OriginalContactEMail, ContactEMail, BuyerEndpointID, BuyerEndpointSchemeID);

        AccountingCustomerParty := XmlElement.Create('AccountingCustomerParty', XmlNamespaceCAC);
        InsertCustomerParty(AccountingCustomerParty, VATRegNo, SalesCrMemoHeader."VAT Country/Region Code", CustomerGLN, CustomerRegistrationNo, PartyName, BillToAddress, CustomerName, ContactName, ContactEMail, BuyerEndpointID, BuyerEndpointSchemeID);
        RootXMLNode.Add(AccountingCustomerParty);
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

    /// <summary>
    /// Keeps an e-mail buyer electronic address (BT-49, scheme EM) in step with the contact e-mail (BT-58) when a subscriber
    /// of OnInsertAccountingCustomerPartyOnBefore...Element changes the e-mail, as the endpoint followed the contact e-mail before.
    /// A cleared e-mail keeps the resolved address, because XRechnung requires BT-49.
    /// </summary>
    local procedure SyncBuyerEMailEndpoint(OriginalContactEMail: Text[250]; ContactEMail: Text[250]; var BuyerEndpointID: Text; BuyerEndpointSchemeID: Text)
    begin
        if (BuyerEndpointSchemeID = EMailSchemeIDTok) and (ContactEMail <> '') and (ContactEMail <> OriginalContactEMail) then
            BuyerEndpointID := ContactEMail;
    end;

    local procedure InsertCustomerParty(var AccountingCustomerParty: XmlElement; VATRegNo: Text[20]; VATCountryCode: Code[10]; CustomerGLN: Code[13]; CustomerRegistrationNo: Text[50]; PartyName: Text[100]; PostalAddress: Record "Standard Address"; CustomerName: Text[100]; ContactName: Text[100]; ContactEMail: Text[250]; BuyerEndpointID: Text; BuyerEndpointSchemeID: Text);
    var
        Customer: Record Customer;
        PartyElement: XmlElement;
        FormattedVATRegistrationNo: Text;
    begin
        if VATCountryCode = '' then
            VATCountryCode := PostalAddress."Country/Region Code";
        if VATRegNo <> '' then
            FormattedVATRegistrationNo := Customer.FormatVATRegistrationNo(VATRegNo, GetCountryRegionCode(VATCountryCode));
        if ContactName = '' then
            ContactName := CustomerName;
        PartyElement := XmlElement.Create('Party', XmlNamespaceCAC);
        if BuyerEndpointID <> '' then
            PartyElement.Add(XmlElement.Create('EndpointID', XmlNamespaceCBC, XmlAttribute.Create('schemeID', BuyerEndpointSchemeID), BuyerEndpointID));
        if CustomerGLN <> '' then
            InsertPartyIdentification(PartyElement, CustomerGLN, GLNSchemeIDTok)
        else
            if VATRegNo <> '' then
                InsertPartyIdentification(PartyElement, FormattedVATRegistrationNo);

        InsertPartyName(PartyElement, PartyName);
        InsertAddress(PartyElement, 'PostalAddress', PostalAddress);
        if (VATRegNo <> '') and not AllLinesNotSubjectToVAT then
            InsertPartyTaxScheme(PartyElement, FormattedVATRegistrationNo);
        InsertCustomerPartyLegalEntity(PartyElement, CustomerName, CustomerGLN, CustomerRegistrationNo);
        InsertContact(PartyElement, ContactName, ContactEMail);
        AccountingCustomerParty.Add(PartyElement);
    end;

    local procedure InsertClassifiedTaxCategory(var RootElement: XmlElement; TaxCategoryID: Text; Percent: Decimal);
    var
        TaxCategoryElement: XmlElement;
    begin
        TaxCategoryElement := XmlElement.Create('ClassifiedTaxCategory', XmlNamespaceCAC);
        TaxCategoryElement.Add(XmlElement.Create('ID', XmlNamespaceCBC, TaxCategoryID));
        if not IsTaxCategoryNotSubjectToVAT(TaxCategoryID) then
            TaxCategoryElement.Add(XmlElement.Create('Percent', XmlNamespaceCBC, FormatFiveDecimal(Percent)));
        InsertTaxScheme(TaxCategoryElement);
        RootElement.Add(TaxCategoryElement);
    end;

    local procedure InsertTaxCategory(var RootElement: XmlElement; TaxCategoryID: Text; Percent: Decimal; VATEXCode: Text; VATClauseDescription: Text);
    var
        TaxCategoryElement: XmlElement;
    begin
        TaxCategoryElement := XmlElement.Create('TaxCategory', XmlNamespaceCAC);
        TaxCategoryElement.Add(XmlElement.Create('ID', XmlNamespaceCBC, TaxCategoryID));
        TaxCategoryElement.Add(XmlElement.Create('Percent', XmlNamespaceCBC, FormatFiveDecimal(Percent)));
        if VATEXCode <> '' then
            TaxCategoryElement.Add(XmlElement.Create('TaxExemptionReasonCode', XmlNamespaceCBC, VATEXCode));
        if VATClauseDescription <> '' then
            TaxCategoryElement.Add(XmlElement.Create('TaxExemptionReason', XmlNamespaceCBC, VATClauseDescription));
        InsertTaxScheme(TaxCategoryElement);
        RootElement.Add(TaxCategoryElement);
    end;

    local procedure InsertAllowanceCharge(var RootXMLNode: XmlElement; AllowanceChargeReason: Text; TaxCategory: Text; Amount: Decimal; BaseAmount: Decimal; CurrencyCode: Code[10]; Percent: Decimal; MultiplierFactorNumeric: Decimal; InsertTaxCat: Boolean; VATEXCode: Text; VATClauseDescription: Text)
    var
        AllowanceChargeElement: XmlElement;
    begin
        AllowanceChargeElement := XmlElement.Create('AllowanceCharge', XmlNamespaceCAC);
        AllowanceChargeElement.Add(XmlElement.Create('ChargeIndicator', XmlNamespaceCBC, 'false'));
        AllowanceChargeElement.Add(XmlElement.Create('AllowanceChargeReason', XmlNamespaceCBC, AllowanceChargeReason));
        AllowanceChargeElement.Add(XmlElement.Create('MultiplierFactorNumeric', XmlNamespaceCBC, FormatFiveDecimal(MultiplierFactorNumeric)));
        AllowanceChargeElement.Add(XmlElement.Create('Amount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(Amount, AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        AllowanceChargeElement.Add(XmlElement.Create('BaseAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(BaseAmount, AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        if InsertTaxCat then
            InsertTaxCategory(AllowanceChargeElement, TaxCategory, Percent, VATEXCode, VATClauseDescription);
        RootXMLNode.Add(AllowanceChargeElement);
    end;

    local procedure InsertAllowanceCharge(var RootXMLNode: XmlElement; AllowanceChargeReason: Text; Amount: Decimal; BaseAmount: Decimal; CurrencyCode: Code[10]; MultiplierFactorNumeric: Decimal)
    var
        AllowanceChargeElement: XmlElement;
    begin
        AllowanceChargeElement := XmlElement.Create('AllowanceCharge', XmlNamespaceCAC);
        AllowanceChargeElement.Add(XmlElement.Create('ChargeIndicator', XmlNamespaceCBC, 'false'));
        AllowanceChargeElement.Add(XmlElement.Create('AllowanceChargeReason', XmlNamespaceCBC, AllowanceChargeReason));
        AllowanceChargeElement.Add(XmlElement.Create('MultiplierFactorNumeric', XmlNamespaceCBC, FormatFiveDecimal(MultiplierFactorNumeric)));
        AllowanceChargeElement.Add(XmlElement.Create('Amount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(Amount, AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        AllowanceChargeElement.Add(XmlElement.Create('BaseAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(BaseAmount, AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        RootXMLNode.Add(AllowanceChargeElement);
    end;

    local procedure InsertTaxSubtotal(var RootElement: XmlElement; TaxCategory: Code[10]; TaxableAmount: Decimal; TaxAmount: Decimal; VATPercentage: Decimal; CurrencyCode: Code[10]; VATEXCode: Text; VATClauseDescription: Text);
    var
        TaxSubtotalElement: XmlElement;
    begin
        TaxSubtotalElement := XmlElement.Create('TaxSubtotal', XmlNamespaceCAC);
        TaxSubtotalElement.Add(XmlElement.Create('TaxableAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(TaxableAmount, AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        TaxSubtotalElement.Add(XmlElement.Create('TaxAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(TaxAmount, AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        InsertTaxCategory(TaxSubtotalElement, TaxCategory, VATPercentage, VATEXCode, VATClauseDescription);
        RootElement.Add(TaxSubtotalElement);
    end;

    procedure GetTaxCategoryID(TaxCategory: Code[10]; VATBusPostingGroup: Code[20]; VATProductPostingGroup: Code[20]): Text[10];
    var
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        if TaxCategory <> '' then
            exit(TaxCategory);
        if not VATPostingSetup.Get(VATBusPostingGroup, VATProductPostingGroup) then
            exit('');
        exit(VATPostingSetup."Tax Category");
    end;

    local procedure IsTaxCategoryNotSubjectToVAT(TaxCategoryID: Text): Boolean
    begin
        exit(TaxCategoryID = 'O');
    end;

    local procedure DetectNotSubjectToVATLines(var SalesInvLine: Record "Sales Invoice Line")
    begin
        AllLinesNotSubjectToVAT := false;
        if SalesInvLine.FindSet() then begin
            AllLinesNotSubjectToVAT := true;
            repeat
                if not IsTaxCategoryNotSubjectToVAT(GetTaxCategoryID(SalesInvLine."Tax Category", SalesInvLine."VAT Bus. Posting Group", SalesInvLine."VAT Prod. Posting Group")) then begin
                    AllLinesNotSubjectToVAT := false;
                    exit;
                end;
            until SalesInvLine.Next() = 0;
        end;
    end;

    local procedure DetectNotSubjectToVATLines(var SalesCrMemoLine: Record "Sales Cr.Memo Line")
    begin
        AllLinesNotSubjectToVAT := false;
        if SalesCrMemoLine.FindSet() then begin
            AllLinesNotSubjectToVAT := true;
            repeat
                if not IsTaxCategoryNotSubjectToVAT(GetTaxCategoryID(SalesCrMemoLine."Tax Category", SalesCrMemoLine."VAT Bus. Posting Group", SalesCrMemoLine."VAT Prod. Posting Group")) then begin
                    AllLinesNotSubjectToVAT := false;
                    exit;
                end;
            until SalesCrMemoLine.Next() = 0;
        end;
    end;

    local procedure InsertTaxTotal(var RootXMLNode: XmlElement; var SalesInvLine: Record "Sales Invoice Line"; CurrencyCode: Code[10]; var LineAmount: Dictionary of [Decimal, Decimal]; var LineVATAmount: Dictionary of [Decimal, Decimal])
    var
        TaxTotalElement: XmlElement;
        VATEXCode: Text;
        VATClauseDescription: Text;
    begin
        TaxTotalElement := XmlElement.Create('TaxTotal', XmlNamespaceCAC);
        TaxTotalElement.Add(XmlElement.Create('TaxAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(GetTotalTaxAmount(SalesInvLine), AlwaysIncludeTwoDecimalPlacesForAmountFields)));

        if SalesInvLine.FindSet() then
            repeat
                if LineVATAmount.ContainsKey(SalesInvLine."VAT %") and LineAmount.ContainsKey(SalesInvLine."VAT %") then begin
                    PeppolVATHelper.GetVATClauseInfo(SalesInvLine."VAT Bus. Posting Group", SalesInvLine."VAT Prod. Posting Group", DocumentLanguageCode, VATEXCode, VATClauseDescription);
                    InsertTaxSubtotal(
                        TaxTotalElement, GetTaxCategoryID(SalesInvLine."Tax Category", SalesInvLine."VAT Bus. Posting Group", SalesInvLine."VAT Prod. Posting Group"), LineAmount.Get(SalesInvLine."VAT %"),
                        LineVATAmount.Get(SalesInvLine."VAT %"), SalesInvLine."VAT %", CurrencyCode, VATEXCode, VATClauseDescription);
                    LineAmount.Remove(SalesInvLine."VAT %");
                    LineVATAmount.Remove(SalesInvLine."VAT %");
                end;
            until SalesInvLine.Next() = 0;

        SalesInvLine.SetRange("VAT Calculation Type");
        SalesInvLine.SetRange("VAT %");
        SalesInvLine.CalcSums(Amount);
        if SalesInvLine.FindLast() then;

        RootXMLNode.Add(TaxTotalElement);
    end;

    local procedure InsertTaxTotal(var RootXMLNode: XmlElement; var SalesCrMemoLine: Record "Sales Cr.Memo Line"; CurrencyCode: Code[10]; var LineAmount: Dictionary of [Decimal, Decimal]; var LineVATAmount: Dictionary of [Decimal, Decimal])
    var
        TaxTotalElement: XmlElement;
        VATEXCode: Text;
        VATClauseDescription: Text;
    begin
        TaxTotalElement := XmlElement.Create('TaxTotal', XmlNamespaceCAC);
        TaxTotalElement.Add(XmlElement.Create('TaxAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(GetTotalTaxAmount(SalesCrMemoLine), AlwaysIncludeTwoDecimalPlacesForAmountFields)));

        if SalesCrMemoLine.FindSet() then
            repeat
                if LineVATAmount.ContainsKey(SalesCrMemoLine."VAT %") and LineAmount.ContainsKey(SalesCrMemoLine."VAT %") then begin
                    PeppolVATHelper.GetVATClauseInfo(SalesCrMemoLine."VAT Bus. Posting Group", SalesCrMemoLine."VAT Prod. Posting Group", DocumentLanguageCode, VATEXCode, VATClauseDescription);
                    InsertTaxSubtotal(
                        TaxTotalElement, GetTaxCategoryID(SalesCrMemoLine."Tax Category", SalesCrMemoLine."VAT Bus. Posting Group", SalesCrMemoLine."VAT Prod. Posting Group"), LineAmount.Get(SalesCrMemoLine."VAT %"),
                        LineVATAmount.Get(SalesCrMemoLine."VAT %"), SalesCrMemoLine."VAT %", CurrencyCode, VATEXCode, VATClauseDescription);
                    LineAmount.Remove(SalesCrMemoLine."VAT %");
                    LineVATAmount.Remove(SalesCrMemoLine."VAT %");
                end;
            until SalesCrMemoLine.Next() = 0;

        SalesCrMemoLine.SetRange("VAT Calculation Type");
        SalesCrMemoLine.SetRange("VAT %");
        SalesCrMemoLine.CalcSums(Amount);
        if SalesCrMemoLine.FindLast() then;

        RootXMLNode.Add(TaxTotalElement);
    end;

    local procedure InsertPrepaymentNote(var RootXMLNode: XmlElement; CurrencyCode: Code[10])
    var
        PrepaymentNote: Text;
    begin
        PrepaymentNote := EDocumentDEHelper.GetPrepaymentNote(PrepaidNetAmounts, PrepaidVATAmounts, CurrencyCode, DocumentLanguageCode);
        if PrepaymentNote <> '' then
            RootXMLNode.Add(XmlElement.Create('Note', XmlNamespaceCBC, PrepaymentNote));
    end;

    local procedure InsertLegalMonetaryTotal(var RootXMLNode: XmlElement; var SalesInvLine: Record "Sales Invoice Line"; LineAmounts: Dictionary of [Text, Decimal]; CurrencyCode: Code[10])
    var
        LegalMonetaryTotalElement: XmlElement;
        ItemChargeTotalAmount: Decimal;
        ItemChargeAllowanceTotalAmount: Decimal;
        AllowanceTotalAmount: Decimal;
        LineExtensionAmount: Decimal;
        PrepaidAmount: Decimal;
    begin
        GetDocumentLevelItemChargeTotals(SalesInvLine, ItemChargeTotalAmount, ItemChargeAllowanceTotalAmount);
        AllowanceTotalAmount := LineAmounts.Get(SalesInvLine.FieldName("Inv. Discount Amount")) + ItemChargeAllowanceTotalAmount;
        LineExtensionAmount :=
            LineAmounts.Get(SalesInvLine.FieldName(Amount)) + LineAmounts.Get(SalesInvLine.FieldName("Inv. Discount Amount"))
            - ItemChargeTotalAmount + ItemChargeAllowanceTotalAmount;

        LegalMonetaryTotalElement := XmlElement.Create('LegalMonetaryTotal', XmlNamespaceCAC);
        LegalMonetaryTotalElement.Add(XmlElement.Create('LineExtensionAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(LineExtensionAmount, AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        LegalMonetaryTotalElement.Add(XmlElement.Create('TaxExclusiveAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(LineAmounts.Get(SalesInvLine.FieldName(Amount)), AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        LegalMonetaryTotalElement.Add(XmlElement.Create('TaxInclusiveAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(LineAmounts.Get(SalesInvLine.FieldName("Amount Including VAT")), AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        if AllowanceTotalAmount > 0 then
            LegalMonetaryTotalElement.Add(XmlElement.Create('AllowanceTotalAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(AllowanceTotalAmount, AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        if ItemChargeTotalAmount > 0 then
            LegalMonetaryTotalElement.Add(XmlElement.Create('ChargeTotalAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(ItemChargeTotalAmount, AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        PrepaidAmount := EDocumentDEHelper.GetPrepaidAmountInclVAT(PrepaidNetAmounts, PrepaidVATAmounts);
        if PrepaidAmount <> 0 then
            LegalMonetaryTotalElement.Add(XmlElement.Create('PrepaidAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(PrepaidAmount, AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        LegalMonetaryTotalElement.Add(XmlElement.Create('PayableAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(LineAmounts.Get(SalesInvLine.FieldName("Amount Including VAT")) - PrepaidAmount, AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        RootXMLNode.Add(LegalMonetaryTotalElement);
    end;

    local procedure InsertLegalMonetaryTotal(var RootXMLNode: XmlElement; var SalesCrMemoLine: Record "Sales Cr.Memo Line"; LineAmounts: Dictionary of [Text, Decimal]; CurrencyCode: Code[10])
    var
        LegalMonetaryTotalElement: XmlElement;
        ItemChargeTotalAmount: Decimal;
        ItemChargeAllowanceTotalAmount: Decimal;
        AllowanceTotalAmount: Decimal;
        LineExtensionAmount: Decimal;
        PrepaidAmount: Decimal;
    begin
        GetDocumentLevelItemChargeTotals(SalesCrMemoLine, ItemChargeTotalAmount, ItemChargeAllowanceTotalAmount);
        AllowanceTotalAmount := LineAmounts.Get(SalesCrMemoLine.FieldName("Inv. Discount Amount")) + ItemChargeAllowanceTotalAmount;
        LineExtensionAmount :=
            LineAmounts.Get(SalesCrMemoLine.FieldName(Amount)) + LineAmounts.Get(SalesCrMemoLine.FieldName("Inv. Discount Amount"))
            - ItemChargeTotalAmount + ItemChargeAllowanceTotalAmount;

        LegalMonetaryTotalElement := XmlElement.Create('LegalMonetaryTotal', XmlNamespaceCAC);
        LegalMonetaryTotalElement.Add(XmlElement.Create('LineExtensionAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(LineExtensionAmount, AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        LegalMonetaryTotalElement.Add(XmlElement.Create('TaxExclusiveAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(LineAmounts.Get(SalesCrMemoLine.FieldName(Amount)), AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        LegalMonetaryTotalElement.Add(XmlElement.Create('TaxInclusiveAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(LineAmounts.Get(SalesCrMemoLine.FieldName("Amount Including VAT")), AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        if AllowanceTotalAmount > 0 then
            LegalMonetaryTotalElement.Add(XmlElement.Create('AllowanceTotalAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(AllowanceTotalAmount, AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        if ItemChargeTotalAmount > 0 then
            LegalMonetaryTotalElement.Add(XmlElement.Create('ChargeTotalAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(ItemChargeTotalAmount, AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        PrepaidAmount := EDocumentDEHelper.GetPrepaidAmountInclVAT(PrepaidNetAmounts, PrepaidVATAmounts);
        if PrepaidAmount <> 0 then
            LegalMonetaryTotalElement.Add(XmlElement.Create('PrepaidAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(PrepaidAmount, AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        LegalMonetaryTotalElement.Add(XmlElement.Create('PayableAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(LineAmounts.Get(SalesCrMemoLine.FieldName("Amount Including VAT")) - PrepaidAmount, AlwaysIncludeTwoDecimalPlacesForAmountFields)));
        RootXMLNode.Add(LegalMonetaryTotalElement);
    end;

    local procedure InsertBillingReference(var RootElement: XmlElement; InvoiceNo: Text)
    var
        BillingReferenceElement, InvoiceDocumentReferenceElement : XmlElement;
    begin
        InvoiceDocumentReferenceElement := XmlElement.Create('InvoiceDocumentReference', XmlNamespaceCAC);
        InvoiceDocumentReferenceElement.Add(XmlElement.Create('ID', XmlNamespaceCBC, InvoiceNo));
        BillingReferenceElement := XmlElement.Create('BillingReference', XmlNamespaceCAC);
        BillingReferenceElement.Add(InvoiceDocumentReferenceElement);
        RootElement.Add(BillingReferenceElement);
    end;

    local procedure InsertOrderLineReference(var InvoiceLineElement: XmlElement; LineNo: Integer);
    var
        OrderLineReferenceElement: XmlElement;
    begin
        OrderLineReferenceElement := XmlElement.Create('OrderLineReference', XmlNamespaceCAC);
        OrderLineReferenceElement.Add(XmlElement.Create('LineID', XmlNamespaceCBC, Format(LineNo)));
        InvoiceLineElement.Add(OrderLineReferenceElement);
    end;

    procedure InsertOrderReference(var RootElement: XmlElement; SalesInvoiceHeader: Record "Sales Invoice Header");
    var
        OrderReferenceID: Text[35];
        SalesOrderID: Code[20];
        OrderReferenceElement: XmlElement;
    begin
        OrderReferenceID := SalesInvoiceHeader."External Document No.";
        SalesOrderID := SalesInvoiceHeader."Order No.";

        OnInsertOrderReferenceOnBeforeCreateSalesInvoiceElement(SalesInvoiceHeader, OrderReferenceID, SalesOrderID);

        OrderReferenceElement := CreateOrderReferenceElement(OrderReferenceID, SalesOrderID);
        OnInsertOrderReferenceOnBeforeInsertSalesInvoiceElement(SalesInvoiceHeader, OrderReferenceElement);
        if OrderReferenceElement.HasElements() then
            RootElement.Add(OrderReferenceElement);
        OnInsertOrderReferenceOnAfterInsertSalesInvoiceElement(SalesInvoiceHeader, RootElement);
    end;

    procedure InsertOrderReference(var RootElement: XmlElement; SalesCrMemoHeader: Record "Sales Cr.Memo Header");
    var
        OrderReferenceID: Text[35];
        SalesOrderID: Code[20];
        OrderReferenceElement: XmlElement;
    begin
        OrderReferenceID := SalesCrMemoHeader."External Document No.";
        SalesOrderID := SalesCrMemoHeader."Return Order No.";

        OnInsertOrderReferenceOnBeforeCreateSalesCrMemoElement(SalesCrMemoHeader, OrderReferenceID, SalesOrderID);

        OrderReferenceElement := CreateOrderReferenceElement(OrderReferenceID, SalesOrderID);
        OnInsertOrderReferenceOnBeforeInsertSalesCrMemoElement(SalesCrMemoHeader, OrderReferenceElement);
        if OrderReferenceElement.HasElements() then
            RootElement.Add(OrderReferenceElement);
        OnInsertOrderReferenceOnAfterInsertSalesCrMemoElement(SalesCrMemoHeader, RootElement);
    end;

    /// <summary>
    /// Creates cac:OrderReference with BT-13 (cbc:ID, purchase order reference) and BT-14 (cbc:SalesOrderID, sales order reference).
    /// The element stays empty when neither reference is known. UBL requires cbc:ID inside cac:OrderReference,
    /// so it is set to NA when only the sales order reference is known.
    /// </summary>
    local procedure CreateOrderReferenceElement(PurchaseOrderReference: Text; SalesOrderReference: Text) OrderReferenceElement: XmlElement
    begin
        OrderReferenceElement := XmlElement.Create('OrderReference', XmlNamespaceCAC);
        if (PurchaseOrderReference = '') and (SalesOrderReference = '') then
            exit;

        if PurchaseOrderReference = '' then
            PurchaseOrderReference := NotApplicableOrderReferenceTok;
        OrderReferenceElement.Add(XmlElement.Create('ID', XmlNamespaceCBC, PurchaseOrderReference));
        if SalesOrderReference <> '' then
            OrderReferenceElement.Add(XmlElement.Create('SalesOrderID', XmlNamespaceCBC, SalesOrderReference));
    end;

    local procedure InsertInvoiceLines(var InvoiceElement: XmlElement; var SalesInvLine: Record "Sales Invoice Line"; Currency: Record Currency; CurrencyCode: Code[10]; PricesIncVAT: Boolean)
    begin
        SalesInvLine.FindSet();
        repeat
            if not IsItemChargeAllowanceCharge(SalesInvLine."Line No.") then
                InsertInvoiceLine(InvoiceElement, SalesInvLine, Currency, CurrencyCode, PricesIncVAT);
        until SalesInvLine.Next() = 0;
    end;

    local procedure InsertInvoiceLine(var InvoiceElement: XmlElement; var SalesInvLine: Record "Sales Invoice Line"; Currency: Record Currency; CurrencyCode: Code[10]; PricesIncVAT: Boolean)
    var
        InvoiceLineElement: XmlElement;
        LineShipmentDate: Date;
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeInsertInvoiceLine(InvoiceElement, SalesInvLine, Currency, CurrencyCode, PricesIncVAT, IsHandled);
        if not IsHandled then begin
            InvoiceLineElement := XmlElement.Create('InvoiceLine', XmlNamespaceCAC);

            if PricesIncVAT then
                ExcludeVAT(SalesInvLine, Currency."Amount Rounding Precision");
            InvoiceLineElement.Add(XmlElement.Create('ID', XmlNamespaceCBC, Format(SalesInvLine."Line No.")));
            InsertInvoicedQuantity(InvoiceLineElement, SalesInvLine);
            InvoiceLineElement.Add(XmlElement.Create('LineExtensionAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(SalesInvLine.Amount + SalesInvLine."Inv. Discount Amount" + GetLineLevelItemChargeAmount(SalesInvLine), AlwaysIncludeTwoDecimalPlacesForAmountFields)));
            LineShipmentDate := GetLineShipmentDate(SalesInvLine);
            if LineShipmentDate <> 0D then
                InsertInvoicePeriod(InvoiceLineElement, LineShipmentDate, LineShipmentDate);
            InsertOrderLineReference(InvoiceLineElement, SalesInvLine."Line No.");
            if SalesInvLine."Line Discount Amount" > 0 then
                InsertAllowanceCharge(
                    InvoiceLineElement, 'LineDiscount',
                    SalesInvLine."Line Discount Amount", SalesInvLine."Unit Price" * SalesInvLine.Quantity,
                    CurrencyCode, SalesInvLine."Line Discount %");
            InsertLineLevelItemChargeAllowanceCharges(InvoiceLineElement, SalesInvLine, CurrencyCode);

            InsertItem(InvoiceLineElement, SalesInvLine);
            InsertPrice(InvoiceLineElement, GetInvoiceLineUnitPrice(SalesInvLine), CurrencyCode);
            OnBeforeAddInvoiceLineElement(InvoiceLineElement, SalesInvLine, Currency, CurrencyCode, PricesIncVAT);
            InvoiceElement.Add(InvoiceLineElement);
        end;
    end;

    local procedure InsertCrMemoLines(var CrMemoElement: XmlElement; var SalesCrMemoLine: Record "Sales Cr.Memo Line"; Currency: Record Currency; CurrencyCode: Code[10]; PricesIncVAT: Boolean)
    begin
        SalesCrMemoLine.FindSet();
        repeat
            if not IsItemChargeAllowanceCharge(SalesCrMemoLine."Line No.") then
                InsertCrMemoLine(CrMemoElement, SalesCrMemoLine, Currency, CurrencyCode, PricesIncVAT);
        until SalesCrMemoLine.Next() = 0;
    end;

    local procedure InsertCrMemoLine(var CrMemoElement: XmlElement; var SalesCrMemoLine: Record "Sales Cr.Memo Line"; Currency: Record Currency; CurrencyCode: Code[10]; PricesIncVAT: Boolean)
    var
        CrMemoLineElement: XmlElement;
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeInsertCrMemoLine(CrMemoElement, SalesCrMemoLine, Currency, CurrencyCode, PricesIncVAT, IsHandled);
        if not IsHandled then begin
            CrMemoLineElement := XmlElement.Create('CreditNoteLine', XmlNamespaceCAC);

            if PricesIncVAT then
                ExcludeVAT(SalesCrMemoLine, Currency."Amount Rounding Precision");
            CrMemoLineElement.Add(XmlElement.Create('ID', XmlNamespaceCBC, Format(SalesCrMemoLine."Line No.")));
            InsertCreditedQuantity(CrMemoLineElement, SalesCrMemoLine);
            CrMemoLineElement.Add(XmlElement.Create('LineExtensionAmount', XmlNamespaceCBC, XmlAttribute.Create('currencyID', CurrencyCode), FormatDecimal(SalesCrMemoLine.Amount + SalesCrMemoLine."Inv. Discount Amount" + GetLineLevelItemChargeAmount(SalesCrMemoLine), AlwaysIncludeTwoDecimalPlacesForAmountFields)));
            if SalesCrMemoLine."Shipment Date" <> 0D then
                InsertInvoicePeriod(CrMemoLineElement, SalesCrMemoLine."Shipment Date", SalesCrMemoLine."Shipment Date");
            InsertOrderLineReference(CrMemoLineElement, SalesCrMemoLine."Line No.");
            if SalesCrMemoLine."Line Discount Amount" > 0 then
                InsertAllowanceCharge(
                    CrMemoLineElement, 'LineDiscount',
                    SalesCrMemoLine."Line Discount Amount", SalesCrMemoLine."Unit Price" * SalesCrMemoLine.Quantity,
                    CurrencyCode, SalesCrMemoLine."Line Discount %");
            InsertLineLevelItemChargeAllowanceCharges(CrMemoLineElement, SalesCrMemoLine, CurrencyCode);

            InsertItem(CrMemoLineElement, SalesCrMemoLine);
            InsertPrice(CrMemoLineElement, GetInvoiceLineUnitPrice(SalesCrMemoLine), CurrencyCode);
            OnBeforeAddCrMemoLineElement(CrMemoLineElement, SalesCrMemoLine, Currency, CurrencyCode, PricesIncVAT);
            CrMemoElement.Add(CrMemoLineElement);
        end;
    end;

    local procedure InsertEmbeddedDocument(RootElement: XmlElement; RecordVariant: Variant)
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        DataTypeManagement: Codeunit "Data Type Management";
        HeaderRecordRef: RecordRef;
        AttachmentElement: XmlElement;
        AttachmentObjectElement: XmlElement;
        AdditionalDocumentReferenceID: Text;
        AdditionalDocRefDocumentType: Text;
        URI: Text;
        filename: Text;
        mimeCode: Text;
        EmbeddedDocumentBinaryObject: Text;
    begin
        if not EDocumentService."Embed PDF in export" then
            exit;
        if not DataTypeManagement.GetRecordRef(RecordVariant, HeaderRecordRef) then
            exit;
        case HeaderRecordRef.Number of
            Database::"Sales Invoice Header":
                begin
                    HeaderRecordRef.SetTable(SalesInvoiceHeader);
                    SalesHeader.TransferFields(SalesInvoiceHeader);
                    SalesHeader."Document Type" := SalesHeader."Document Type"::Invoice;
                end;
            Database::"Sales Cr.Memo Header":
                begin
                    HeaderRecordRef.SetTable(SalesCrMemoHeader);
                    SalesHeader.TransferFields(SalesCrMemoHeader);
                    SalesHeader."Document Type" := SalesHeader."Document Type"::"Credit Memo";
                end;
        end;
        PEPPOLMgt.GeneratePDFAttachmentAsAdditionalDocRef(
            SalesHeader,
            AdditionalDocumentReferenceID,
            AdditionalDocRefDocumentType,
            URI,
            filename,
            mimeCode,
            EmbeddedDocumentBinaryObject);
        AttachmentElement := XmlElement.Create('AdditionalDocumentReference', XmlNamespaceCAC);
        AttachmentElement.Add(XmlElement.Create('ID', XmlNamespaceCBC, filename));
        AttachmentObjectElement := XmlElement.Create('Attachment', XmlNamespaceCAC);
        AttachmentObjectElement.Add(
            XmlElement.Create(
                'EmbeddedDocumentBinaryObject',
                XmlNamespaceCBC,
                XmlAttribute.Create('mimeCode', mimeCode),
                XmlAttribute.Create('filename', filename),
                EmbeddedDocumentBinaryObject));
        AttachmentElement.Add(AttachmentObjectElement);
        RootElement.Add(AttachmentElement);
    end;

    procedure InsertAttachment(var RootElement: XmlElement; TableNo: Integer; DocumentNo: Code[20]);
    var
        DocumentAttachment: Record "Document Attachment";
    begin
        DocumentAttachment.SetRange("Table ID", TableNo);
        DocumentAttachment.SetRange("No.", DocumentNo);
        OnInsertAttachmentOnAfterSetFilters(TableNo, DocumentNo, DocumentAttachment);
        if DocumentAttachment.IsEmpty() then
            exit;

        if DocumentAttachment.FindSet() then
            repeat
                AddAttachment(RootElement, DocumentAttachment);
            until DocumentAttachment.Next() = 0;
    end;

    procedure AddAttachment(var RootElement: XmlElement; var DocumentAttachment: Record "Document Attachment");
    var
        TempBlob: Codeunit "Temp Blob";
        AttachmentElement: XmlElement;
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
        AttachmentElement := XmlElement.Create('AdditionalDocumentReference', XmlNamespaceCAC);
        AttachmentElement.Add(XmlElement.Create('ID', XmlNamespaceCBC, FileName));
        AttachmentElement.Add(XmlElement.Create('DocumentDescription', XmlNamespaceCBC, DocumentAttachment."File Name"));
        AddAttachmentObject(AttachmentElement, InStream, MimeCode, FileName);

        RootElement.Add(AttachmentElement);
    end;

    local procedure AddAttachmentObject(var AttachmentElement: XmlElement; var InStream: InStream; MimeCode: Text; FileName: Text);
    var
        Base64Convert: Codeunit "Base64 Convert";
        AttachmentObjectElement: XmlElement;
    begin
        AttachmentObjectElement := XmlElement.Create('Attachment', XmlNamespaceCAC);
        AttachmentObjectElement.Add(XmlElement.Create('EmbeddedDocumentBinaryObject', XmlNamespaceCBC,
            XmlAttribute.Create('mimeCode', MimeCode),
            XmlAttribute.Create('filename', FileName),
            Base64Convert.ToBase64(InStream)));
        AttachmentElement.Add(AttachmentObjectElement);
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

    local procedure UpdateSellerAddressFromResponsibilityCenter(RespCenterCode: Code[10]; var TempCompanyAddress: Record "Standard Address" temporary)
    var
        RespCenter: Record "Responsibility Center";
    begin
        if RespCenterCode = '' then
            exit;
        if not RespCenter.Get(RespCenterCode) then
            exit;

        TempCompanyAddress.Address := RespCenter.Address;
        TempCompanyAddress."Address 2" := RespCenter."Address 2";
        TempCompanyAddress.City := RespCenter.City;
        TempCompanyAddress."Country/Region Code" := RespCenter."Country/Region Code";
        TempCompanyAddress."Post Code" := RespCenter."Post Code";
        TempCompanyAddress.County := RespCenter.County;
        TempCompanyAddress.Modify(false);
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
    [Obsolete('The triggering E-Document Service is now provided through SetEDocumentService. This function is still called on every export until CLEAN30: when a service was provided it only raises OnAfterFindEDocumentService without overwriting that service, otherwise it performs the legacy FindLast lookup. As of CLEAN30 this function and that fallback are removed, so any caller that does not provide a service through SetEDocumentService - for example a customized report - then exports with a blank E-Document Service.', '30.0')]
    local procedure FindEDocumentService(EDocumentFormat: Code[20])
    begin
        // A service provided through SetEDocumentService is the service that triggered the export -
        // never overwrite it with a lookup, but still raise the event so existing subscribers keep working.
        if EDocumentServiceProvided then begin
            OnAfterFindEDocumentService(EDocumentService, EDocumentFormat);
            exit;
        end;

        if EDocumentFormat = '' then
            exit;

        if UpperCase(Format("E-Document Format"::XRechnung)) <> UpperCase(EDocumentFormat) then
            exit;
        EDocumentService.SetRange("Document Format", EDocumentService."Document Format"::XRechnung);
        if EDocumentService.FindLast() then;
        OnAfterFindEDocumentService(EDocumentService, EDocumentFormat);
    end;
#pragma warning restore AA0228, AL0432
#endif

    local procedure InitializeDecimalFormatFlags()
    begin
        AlwaysIncludeTwoDecimalPlacesForAmountFields := false;
        OnInitializeDecimalFormatFlags(AlwaysIncludeTwoDecimalPlacesForAmountFields);
    end;

    #region CommonFunctions
    procedure FormatDate(VarDate: Date): Text[20];
    begin
        if VarDate = 0D then
            exit('1753-01-01');
        exit(Format(VarDate, 0, '<Year4>-<Month,2>-<Day,2>'));
    end;

    procedure FormatDecimal(VarDecimal: Decimal): Text[30];
    begin
        exit(FormatDecimal(VarDecimal, false));
    end;

    procedure FormatDecimal(VarDecimal: Decimal; IncludeDecimalPlaces: Boolean): Text[30];
    var
        DecimalRounded: Decimal;
    begin
        DecimalRounded := Round(VarDecimal, 0.01);
        if IncludeDecimalPlaces then
            exit(Format(DecimalRounded, 0, TypeHelper.GetXMLAmountFormatWithTwoDecimalPlaces()))
        else
            exit(Format(DecimalRounded, 0, 9));
    end;

    procedure FormatDecimalUnlimited(VarDecimal: Decimal): Text
    begin
        exit(FormatDecimalUnlimited(VarDecimal, false));
    end;

    procedure FormatDecimalUnlimited(VarDecimal: Decimal; IncludeMinTwoDecimals: Boolean): Text
    begin
        if IncludeMinTwoDecimals then
            exit(Format(VarDecimal, 0, '<Precision,2:><Standard Format,9>'))
        else
            exit(Format(VarDecimal, 0, 9));
    end;

#if not CLEAN29
    [Obsolete('FormatFourDecimal is no longer used internally. Quantity and unit price fields are now exported with unlimited precision per EN 16931. For VAT percentages, use FormatFiveDecimal. For quantity and unit price, use FormatDecimalUnlimited.', '29.0')]
    procedure FormatFourDecimal(VarDecimal: Decimal): Text[30];
    begin
        exit(Format(Round(VarDecimal, 0.0001), 0, 9));
    end;
#endif

    procedure FormatFiveDecimal(VarDecimal: Decimal): Text[30];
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

    local procedure GetLineUoMCode(SalesInvLine: Record "Sales Invoice Line"): Text
    begin
        if IsUoMCodeOptional(SalesInvLine.Type, SalesInvLine."Unit of Measure Code") then
            exit(UnitCodeOneTok);
        SalesInvLine.TestField("Unit of Measure Code");
        exit(GetMappedUoMCode(SalesInvLine."Unit of Measure Code"));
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

    local procedure GetTotalTaxAmount(var SalesInvLine: Record "Sales Invoice Line"): Decimal
    begin
        SalesInvLine.SetFilter(
          "VAT Calculation Type", '%1|%2|%3',
          SalesInvLine."VAT Calculation Type"::"Normal VAT",
          SalesInvLine."VAT Calculation Type"::"Full VAT",
          SalesInvLine."VAT Calculation Type"::"Reverse Charge VAT");
        SalesInvLine.CalcSums(Amount, "Amount Including VAT");
        SalesInvLine.SetRange("VAT Calculation Type");
        exit(SalesInvLine."Amount Including VAT" - SalesInvLine.Amount);
    end;

    local procedure GetTotalTaxAmount(var SalesCrMemoLine: Record "Sales Cr.Memo Line"): Decimal
    begin
        SalesCrMemoLine.SetFilter(
          "VAT Calculation Type", '%1|%2|%3',
          SalesCrMemoLine."VAT Calculation Type"::"Normal VAT",
          SalesCrMemoLine."VAT Calculation Type"::"Full VAT",
          SalesCrMemoLine."VAT Calculation Type"::"Reverse Charge VAT");
        SalesCrMemoLine.CalcSums(Amount, "Amount Including VAT");
        SalesCrMemoLine.SetRange("VAT Calculation Type");
        exit(SalesCrMemoLine."Amount Including VAT" - SalesCrMemoLine.Amount);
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

    local procedure GetCountryISOCode(CountryRegionCode: Code[10]): Code[2]
    var
        CountryRegion: Record "Country/Region";
    begin
        CountryRegion.Get(CountryRegionCode);
        exit(CountryRegion."ISO Code");
    end;

    local procedure GetCountryRegionCode(CountryRegionCode: Code[10]): Code[10]
    begin
        if CountryRegionCode <> '' then
            exit(CountryRegionCode);

        CompanyInformation.TestField("Country/Region Code");
        exit(CompanyInformation."Country/Region Code");
    end;

    procedure GetVATRegistrationNo(VATRegistrationNo: Text[20]; CountryRegionCode: Code[10]): Text[30];
    begin
        if CountryRegionCode = '' then
            CountryRegionCode := GetCountryRegionCode(CountryRegionCode);
        if CopyStr(VATRegistrationNo, 1, 2) <> CountryRegionCode then
            exit(CountryRegionCode + VATRegistrationNo);
        exit(VATRegistrationNo);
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

    local procedure GetSetups()
    begin
        CompanyInformation.Get();
        GeneralLedgerSetup.Get();
        OnAfterGetSetups(CompanyInformation, GeneralLedgerSetup);
    end;

    local procedure GetIBAN(IBAN: Text[50]) IBANFormatted: Text[50]
    begin
        // Format IBAN to remove spaces and ensure it is in uppercase
        if IBAN = '' then
            exit('');
        IBANFormatted := UpperCase(DelChr(IBAN, '=', ' '));
        exit(CopyStr(IBANFormatted, 1, 50));
    end;

    local procedure GetBankAccountPaymentDetails(BankAccountCode: Code[20]; var IBAN: Text[50]; var SWIFTCode: Code[20])
    var
        BankAccount: Record "Bank Account";
    begin
        Clear(IBAN);
        Clear(SWIFTCode);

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

    [IntegrationEvent(false, false)]
    local procedure OnCreateXMLOnBeforeSalesInvXmlDocumentWriteToFile(var XMLDoc: XmlDocument; SalesInvoiceHeader: Record "Sales Invoice Header")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnCreateXMLOnBeforeSalesCrMemoXmlDocumentWriteToFile(var XMLDoc: XmlDocument; SalesCrMemoHeader: Record "Sales Cr.Memo Header")
    begin
    end;

#if not CLEAN30
#pragma warning disable AA0228
    [Obsolete('The triggering E-Document Service is now provided through SetEDocumentService. This event is STILL raised on every export until CLEAN30 - both when a service was provided and on the legacy FindLast lookup path - so existing subscribers keep working during the deprecation window. It no longer exists as of CLEAN30; move any logic that depends on it to the service provided through SetEDocumentService.', '30.0')]
    [IntegrationEvent(false, false)]
    local procedure OnAfterFindEDocumentService(var EDocumentService: Record "E-Document Service"; EDocumentFormat: Code[20])
    begin
    end;
#pragma warning restore AA0228
#endif

    [IntegrationEvent(false, false)]
    local procedure OnAfterInsertSalesInvHeaderData(var XMLCurrNode: XmlElement; SalesInvoiceHeader: Record "Sales Invoice Header")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterInsertSalesCrMemoHeaderData(var XMLCurrNode: XmlElement; SalesCrMemoHeader: Record "Sales Cr.Memo Header")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnInsertOrderReferenceOnBeforeInsertSalesInvoiceElement(var SalesInvoiceHeader: Record "Sales Invoice Header"; var OrderReferenceElement: XmlElement)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnInsertOrderReferenceOnBeforeInsertSalesCrMemoElement(var SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var OrderReferenceElement: XmlElement)
    begin
    end;

    /// <summary>
    /// Fires before the order reference (BT-13, BT-14) is created for a sales invoice. Subscribe to override its values.
    /// </summary>
    [IntegrationEvent(false, false)]
    local procedure OnInsertOrderReferenceOnBeforeCreateSalesInvoiceElement(SalesInvoiceHeader: Record "Sales Invoice Header"; var OrderReferenceID: Text[35]; var SalesOrderID: Code[20])
    begin
    end;

    /// <summary>
    /// Fires before the order reference (BT-13, BT-14) is created for a sales credit memo. Subscribe to override its values.
    /// </summary>
    [IntegrationEvent(false, false)]
    local procedure OnInsertOrderReferenceOnBeforeCreateSalesCrMemoElement(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var OrderReferenceID: Text[35]; var SalesOrderID: Code[20])
    begin
    end;

    /// <summary>
    /// Fires after the order reference is added to the document root of a sales invoice, before the additional document references.
    /// Also fires when the document has no order reference and none is added.
    /// Subscribe to append document references that UBL places at this position, such as the despatch advice reference (BT-16).
    /// </summary>
    [IntegrationEvent(false, false)]
    local procedure OnInsertOrderReferenceOnAfterInsertSalesInvoiceElement(SalesInvoiceHeader: Record "Sales Invoice Header"; var RootElement: XmlElement)
    begin
    end;

    /// <summary>
    /// Fires after the order reference is added to the document root of a sales credit memo, before the additional document references.
    /// Also fires when the document has no order reference and none is added.
    /// Subscribe to append document references that UBL places at this position, such as the despatch advice reference (BT-16).
    /// </summary>
    [IntegrationEvent(false, false)]
    local procedure OnInsertOrderReferenceOnAfterInsertSalesCrMemoElement(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var RootElement: XmlElement)
    begin
    end;

    /// <summary>
    /// Fires before the buyer (BG-7) is created for a sales invoice. Subscribe to override its values.
    /// </summary>
    [IntegrationEvent(false, false)]
    local procedure OnInsertAccountingCustomerPartyOnBeforeCreateSalesInvoiceElement(SalesInvoiceHeader: Record "Sales Invoice Header"; var VATRegNo: Text[20]; var CustomerGLN: Code[13]; var CustomerRegistrationNo: Text[50]; var PartyName: Text[100]; var PostalAddress: Record "Standard Address"; var CustomerName: Text[100]; var ContactName: Text[100]; var ContactEMail: Text[250])
    begin
    end;

    /// <summary>
    /// Fires before the buyer (BG-7) is created for a sales credit memo. Subscribe to override its values.
    /// </summary>
    [IntegrationEvent(false, false)]
    local procedure OnInsertAccountingCustomerPartyOnBeforeCreateSalesCrMemoElement(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var VATRegNo: Text[20]; var CustomerGLN: Code[13]; var CustomerRegistrationNo: Text[50]; var PartyName: Text[100]; var PostalAddress: Record "Standard Address"; var CustomerName: Text[100]; var ContactName: Text[100]; var ContactEMail: Text[250])
    begin
    end;

    /// <summary>
    /// Fires before the delivery information (BG-13) is created for a sales invoice. Subscribe to override its values.
    /// </summary>
    [IntegrationEvent(false, false)]
    local procedure OnInsertDeliveryOnBeforeCreateSalesInvDeliveryElement(SalesInvoiceHeader: Record "Sales Invoice Header"; var ActualDeliveryDate: Date; var DeliveryAddress: Record "Standard Address"; var DeliveryGLN: Code[13])
    begin
    end;

    /// <summary>
    /// Fires before the delivery information (BG-13) is created for a sales credit memo. Subscribe to override its values.
    /// </summary>
    [IntegrationEvent(false, false)]
    local procedure OnInsertDeliveryOnBeforeCreateSalesCrMemoDeliveryElement(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var ActualDeliveryDate: Date; var DeliveryAddress: Record "Standard Address"; var DeliveryGLN: Code[13])
    begin
    end;

    /// <summary>
    /// Fires before the delivery element is added to the document root of a sales invoice.
    /// Subscribe to add optional delivery elements. The deliver-to party (BT-70) is already included when the Ship-to Name is filled.
    /// </summary>
    [IntegrationEvent(false, false)]
    local procedure OnInsertDeliveryOnBeforeAddSalesInvDeliveryElement(SalesInvoiceHeader: Record "Sales Invoice Header"; var DeliveryElement: XmlElement)
    begin
    end;

    /// <summary>
    /// Fires before the delivery element is added to the document root of a sales credit memo.
    /// Subscribe to add optional delivery elements. The deliver-to party (BT-70) is already included when the Ship-to Name is filled.
    /// </summary>
    [IntegrationEvent(false, false)]
    local procedure OnInsertDeliveryOnBeforeAddSalesCrMemoDeliveryElement(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var DeliveryElement: XmlElement)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnDocumentLinesExistOnAfterFilterSalesInvLine(var SalesInvoiceHeader: Record "Sales Invoice Header"; var SalesInvLine: Record "Sales Invoice Line")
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
    local procedure OnAfterGetSetups(var CompanyInformation: Record "Company Information"; var GeneralLedgerSetup: Record "General Ledger Setup")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeInsertInvoiceLine(var InvoiceElement: XmlElement; var SalesInvLine: Record "Sales Invoice Line"; Currency: Record Currency; CurrencyCode: Code[10]; PricesIncVAT: Boolean; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeAddInvoiceLineElement(var InvoiceLineElement: XmlElement; var SalesInvLine: Record "Sales Invoice Line"; Currency: Record Currency; CurrencyCode: Code[10]; PricesIncVAT: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeInsertCrMemoLine(var CrMemoElement: XmlElement; var SalesCrMemoLine: Record "Sales Cr.Memo Line"; Currency: Record Currency; CurrencyCode: Code[10]; PricesIncVAT: Boolean; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeAddCrMemoLineElement(var CrMemoLineElement: XmlElement; var SalesCrMemoLine: Record "Sales Cr.Memo Line"; Currency: Record Currency; CurrencyCode: Code[10]; PricesIncVAT: Boolean)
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
    /// Use this event to always include two decimal places for amount fields
    /// </summary>
    /// <param name="AlwaysIncludeTwoDecimalPlacesForAmountFields">Set to true to force all amount fields to include two decimal places (e.g. 1.10 instead of 1.1)</param>
    [IntegrationEvent(false, false)]
    local procedure OnInitializeDecimalFormatFlags(var AlwaysIncludeTwoDecimalPlacesForAmountFields: Boolean)
    begin
    end;

    /// <summary>
    /// Fires immediately before the generated payment means element is added to the document root.
    /// Subscribe to inspect or extend the payment block, using HeaderRecRef to access any field of the source document.
    /// </summary>
    [IntegrationEvent(false, false)]
    local procedure OnInsertPaymentMeansOnBeforeAddToRoot(var PaymentMeansElement: XmlElement; HeaderRecRef: RecordRef)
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