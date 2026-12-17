// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument.Formats;

using Microsoft.Bank.BankAccount;
using Microsoft.Bank.DirectDebit;
using Microsoft.CRM.Team;
using Microsoft.eServices.EDocument;
using Microsoft.eServices.EDocument.Integration;
using Microsoft.eServices.EDocument.Processing.Import;
using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.VAT.Clause;
using Microsoft.Finance.VAT.Ledger;
using Microsoft.Finance.VAT.Registration;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.Address;
using Microsoft.Foundation.Attachment;
using Microsoft.Foundation.Company;
using Microsoft.Foundation.NoSeries;
using Microsoft.Foundation.PaymentTerms;
using Microsoft.Foundation.Reporting;
using Microsoft.Foundation.UOM;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Item.Attribute;
using Microsoft.Inventory.Item.Catalog;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Setup;
using Microsoft.Projects.Project.Job;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Sales.Receivables;
using Microsoft.Sales.Setup;
using Microsoft.Service.Document;
using Microsoft.Service.History;
using Microsoft.Service.Setup;
using Microsoft.Service.Test;
using System.Globalization;
using System.IO;
using System.Text;
using System.Utilities;

codeunit 13922 "ZUGFeRD XML Document Tests"
{
    Subtype = Test;
    TestType = Uncategorized;
    Permissions = tabledata "Sales Cr.Memo Header" = m,
                  tabledata "Sales Invoice Header" = im,
                  tabledata "Sales Shipment Line" = i,
                  tabledata "Service Invoice Header" = im,
                  tabledata "Service Invoice Line" = m,
                  tabledata "Service Cr.Memo Header" = m;

    trigger OnRun();
    begin
        // [FEATURE] [ZUGFeRD E-document]
    end;

    var
        CompanyInformation: Record "Company Information";
        GeneralLedgerSetup: Record "General Ledger Setup";
        EDocumentService: Record "E-Document Service";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySales: Codeunit "Library - Sales";
        LibraryService: Codeunit "Library - Service";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryRandom: Codeunit "Library - Random";
        LibraryERM: Codeunit "Library - ERM";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryEdocument: Codeunit "Library - E-Document";
        LibraryEDocDE: Codeunit "Library - E-Doc DE";
        LibraryAltCustVATReg: Codeunit "Library - Alt. Cust. VAT Reg.";
        Assert: Codeunit Assert;
        ZUGFeRDFormat: Codeunit "ZUGFeRD Format";
        ExportZUGFeRDDocument: Codeunit "Export ZUGFeRD Document";
        DEXMLDocumentValidator: Codeunit "DE XML Document Validator";
        IncorrectValueErr: Label 'Incorrect value for %1', Locked = true;
        MissingCustomerIdentifierErr: Label 'You must specify either GLN or VAT Registration No. for Customer %1.', Locked = true;
        BuyerURIIDTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:BuyerTradeParty/ram:URIUniversalCommunication/ram:URIID', Locked = true;
        BuyerContactEMailTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:BuyerTradeParty/ram:DefinedTradeContact/ram:EmailURIUniversalCommunication/ram:URIID', Locked = true;
        AttributeNotFoundErr: Label 'Attribute %1 not found for node: %2', Locked = true, Comment = '%1 = XML attribute name, %2 = XML element XPath';
        SellerContactReasonErr: Label 'must be filled in. It is required for the seller contact (BG-6) of the electronic document', Locked = true;
        UnexpectedNodeErr: Label 'Node %1 must not exist.', Locked = true;
        DocumentAllowanceChargeTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeAllowanceCharge', Locked = true;
        InvoiceLineTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem', Locked = true;
        InvoiceLineAllowanceChargeTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeAllowanceCharge', Locked = true;
        MonetarySummationTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeSettlementHeaderMonetarySummation', Locked = true;
        HeaderTradeTaxTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax', Locked = true;
        LineMonetarySummationTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeSettlementLineMonetarySummation', Locked = true;
        BilledQuantityTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedLineTradeDelivery/ram:BilledQuantity', Locked = true;
        UBLInvoiceTok: Label '<?xml version="1.0" encoding="UTF-8"?><Invoice xmlns="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2"><ID xmlns="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2">UBL-1</ID></Invoice>', Locked = true;
        TaxCategoryStandardTok: Label 'S', Locked = true;
        ItemChargeReasonTextTok: Label 'Freight surcharge', Locked = true;
        ItemChargeReasonCodeTok: Label 'ZZZ', Locked = true;
        UnitCodeOneTok: Label 'C62', Locked = true;
        UnitCodeHourTok: Label 'HUR', Locked = true;
        DocumentLineTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem', Locked = true;
        SellerTaxRegistrationTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:SellerTradeParty/ram:SpecifiedTaxRegistration/ram:ID', Locked = true;
        BuyerGlobalIdTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:BuyerTradeParty/ram:GlobalID', Locked = true;
        BuyerLegalOrganizationIdTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:BuyerTradeParty/ram:SpecifiedLegalOrganization/ram:ID', Locked = true;
        ShipToGlobalIdTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeDelivery/ram:ShipToTradeParty/ram:GlobalID', Locked = true;
        GuidelineIDTok: Label '/rsm:CrossIndustryInvoice/rsm:ExchangedDocumentContext/ram:GuidelineSpecifiedDocumentContextParameter/ram:ID', Locked = true;
        HeaderNoteTok: Label '/rsm:CrossIndustryInvoice/rsm:ExchangedDocument/ram:IncludedNote', Locked = true;
        BuyerTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:BuyerTradeParty', Locked = true;
        DeliveryTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeDelivery', Locked = true;
        ShipToTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeDelivery/ram:ShipToTradeParty', Locked = true;
        ShipFromTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeDelivery/ram:ShipFromTradeParty', Locked = true;
        SettlementTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement', Locked = true;
        InvoiceeTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:InvoiceeTradeParty', Locked = true;
        DiscountTermsTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradePaymentTerms/ram:ApplicableTradePaymentDiscountTerms', Locked = true;
        AgreementTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement', Locked = true;
        CurrencyExchangeTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:TaxApplicableTradeCurrencyExchange', Locked = true;
        ProductTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedTradeProduct', Locked = true;
        LineAgreementTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedLineTradeAgreement', Locked = true;
        LineDeliveryTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedLineTradeDelivery', Locked = true;
        LineSettlementTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedLineTradeSettlement', Locked = true;
        XRechnungGuidelineIDTok: Label 'urn:cen.eu:en16931:2017#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0', Locked = true;
        ExtendedGuidelineIDTok: Label 'urn:cen.eu:en16931:2017#conformant#urn:factur-x.eu:1p0:extended', Locked = true;
        ShipToTradePartyTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeDelivery/ram:ShipToTradeParty', Locked = true;
        ApplicableHeaderTradeDeliveryTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeDelivery', Locked = true;
        ActualDeliveryDateTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeDelivery/ram:ActualDeliverySupplyChainEvent/ram:OccurrenceDateTime/udt:DateTimeString', Locked = true;
        AdditionalReferencedDocumentTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:AdditionalReferencedDocument', Locked = true;
        ContractReferencedDocumentTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:ContractReferencedDocument', Locked = true;
        SpecifiedProcuringProjectTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:SpecifiedProcuringProject', Locked = true;
        AdditionalDocumentTypeCodeTok: Label '916', Locked = true;
        CSVMimeCodeTok: Label 'text/csv', Locked = true;
        XLSXMimeCodeTok: Label 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', Locked = true;
        ODSMimeCodeTok: Label 'application/vnd.oasis.opendocument.spreadsheet', Locked = true;
        AdditionalReferencedDocumentNotFoundErr: Label 'AdditionalReferencedDocument with IssuerAssignedID %1 not found', Locked = true, Comment = '%1 = file name';
        ChildNodeNotFoundErr: Label 'Node %1 not found under %2', Locked = true, Comment = '%1 = node name, %2 = entry number of the parent node';
        IsInitialized: Boolean;
        OriginalCompanyGLN: Code[13];
        OriginalCompanyUsesGLN: Boolean;
        OriginalCompanyUsesRegistrationNo: Boolean;
        OriginalCompanyVATRegistrationNo: Text[20];
        OriginalCompanyRegistrationNo: Text[20];
        OriginalCompanyName2: Text[50];
        OriginalCompanyCounty: Text[30];
        OriginalBillToSellToVATCalc: Enum "G/L Setup VAT Calculation";
        OriginalPmtDiscExclVAT: Boolean;

    [Test]
    procedure SalesCreditMemoExportsOriginalInvoiceReference()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658066] A sales credit memo references its original sales invoice.
        Initialize();

        // [GIVEN] Posted credit memo "CM" applied to invoice "SI".
        CreateCreditMemoWithInvoiceReference(SalesCrMemoHeader);

        // [WHEN] Exporting "CM" and extracting its embedded ZUGFeRD XML.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The original invoice number occurs exactly once in InvoiceReferencedDocument.
        VerifyOriginalInvoiceReference(TempXMLBuffer, SalesCrMemoHeader."Applies-to Doc. No.");
    end;

    [Test]
    procedure SalesCreditMemoOmitsBlankInvoiceReference()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658066] A blank applies-to number does not create an empty reference.
        Initialize();

        // [GIVEN] Posted credit memo "CM" without an applies-to number.
        CreateCreditMemoWithInvoiceReference(SalesCrMemoHeader);
        SalesCrMemoHeader."Applies-to Doc. No." := '';
        SalesCrMemoHeader.Modify(false);

        // [WHEN] Exporting "CM" and extracting its embedded XML.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] No InvoiceReferencedDocument is emitted.
        VerifyNodeDoesNotExist(TempXMLBuffer, OriginalInvoiceReferencePath());
    end;

    [Test]
    procedure SalesCreditMemoOmitsNonInvoiceReference()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658066] Only applies-to type Invoice produces an invoice reference.
        Initialize();

        // [GIVEN] Posted credit memo "CM" with a non-invoice applies-to type.
        CreateCreditMemoWithInvoiceReference(SalesCrMemoHeader);
        SalesCrMemoHeader."Applies-to Doc. Type" := SalesCrMemoHeader."Applies-to Doc. Type"::"Credit Memo";
        SalesCrMemoHeader.Modify(false);

        // [WHEN] Exporting "CM" and extracting its embedded XML.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] No InvoiceReferencedDocument is emitted.
        VerifyNodeDoesNotExist(TempXMLBuffer, OriginalInvoiceReferencePath());
    end;

    [Test]
    procedure SalesCreditMemoOmitsMissingInvoiceReference()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658066] A historical reference to a missing sales invoice is optional.
        Initialize();

        // [GIVEN] Posted credit memo "CM" referencing a nonexistent invoice.
        CreateCreditMemoWithInvoiceReference(SalesCrMemoHeader);
        SalesCrMemoHeader."Applies-to Doc. No." := LibraryUtility.GenerateGUID();
        SalesCrMemoHeader.Modify(false);
        Assert.IsFalse(SalesInvoiceHeader.Get(SalesCrMemoHeader."Applies-to Doc. No."), 'The invoice fixture must not exist.');

        // [WHEN] Exporting "CM" and extracting its embedded XML.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Export succeeds without InvoiceReferencedDocument.
        VerifyNodeDoesNotExist(TempXMLBuffer, OriginalInvoiceReferencePath());
    end;

    [Test]
    procedure SalesCreditMemoDoesNotReferenceServiceInvoice()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658066] A sales credit memo cannot resolve a service-only invoice number.
        Initialize();

        // [GIVEN] Credit memo "CM" referencing a number present only in service history.
        CreateCreditMemoWithInvoiceReference(SalesCrMemoHeader);
        ServiceInvoiceHeader."No." := LibraryUtility.GenerateGUID();
        ServiceInvoiceHeader.Insert(false);
        SalesCrMemoHeader."Applies-to Doc. No." := ServiceInvoiceHeader."No.";
        SalesCrMemoHeader.Modify(false);
        Assert.IsFalse(SalesInvoiceHeader.Get(ServiceInvoiceHeader."No."), 'No sales invoice may have the service-only number.');

        // [WHEN] Exporting "CM" and extracting its embedded XML.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] No reference to the service invoice is emitted.
        VerifyNodeDoesNotExist(TempXMLBuffer, OriginalInvoiceReferencePath());
    end;

    [Test]
    procedure ServiceCreditMemoExportsOriginalInvoiceReference()
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658066] A service credit memo references its original service invoice.
        Initialize();

        // [GIVEN] Posted service credit memo "CM" applied to service invoice "SI".
        CreateCreditMemoWithInvoiceReference(ServiceCrMemoHeader);

        // [WHEN] Exporting "CM" and extracting its embedded ZUGFeRD XML.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] The service invoice number occurs exactly once in InvoiceReferencedDocument.
        VerifyOriginalInvoiceReference(TempXMLBuffer, ServiceCrMemoHeader."Applies-to Doc. No.");
    end;

    [Test]
    procedure ServiceCreditMemoOmitsBlankInvoiceReference()
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658066] A service credit memo without an applies-to number omits the reference.
        Initialize();

        // [GIVEN] Posted service credit memo "CM" without an applies-to number.
        CreateCreditMemoWithInvoiceReference(ServiceCrMemoHeader);
        ServiceCrMemoHeader."Applies-to Doc. No." := '';
        ServiceCrMemoHeader.Modify(false);

        // [WHEN] Exporting "CM" and extracting its embedded XML.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] No empty InvoiceReferencedDocument is emitted.
        VerifyNodeDoesNotExist(TempXMLBuffer, OriginalInvoiceReferencePath());
    end;

    [Test]
    procedure ServiceCreditMemoOmitsNonInvoiceReference()
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658066] A service credit memo with a non-invoice applies-to type omits the reference.
        Initialize();

        // [GIVEN] Posted service credit memo "CM" with a non-invoice applies-to type.
        CreateCreditMemoWithInvoiceReference(ServiceCrMemoHeader);
        ServiceCrMemoHeader."Applies-to Doc. Type" := ServiceCrMemoHeader."Applies-to Doc. Type"::"Credit Memo";
        ServiceCrMemoHeader.Modify(false);

        // [WHEN] Exporting "CM" and extracting its embedded XML.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] No InvoiceReferencedDocument is emitted.
        VerifyNodeDoesNotExist(TempXMLBuffer, OriginalInvoiceReferencePath());
    end;

    [Test]
    procedure ServiceCreditMemoOmitsMissingInvoiceReference()
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658066] A historical reference to a missing service invoice is optional.
        Initialize();

        // [GIVEN] Posted service credit memo "CM" referencing a nonexistent invoice.
        CreateCreditMemoWithInvoiceReference(ServiceCrMemoHeader);
        ServiceCrMemoHeader."Applies-to Doc. No." := LibraryUtility.GenerateGUID();
        ServiceCrMemoHeader.Modify(false);
        Assert.IsFalse(ServiceInvoiceHeader.Get(ServiceCrMemoHeader."Applies-to Doc. No."), 'The invoice fixture must not exist.');

        // [WHEN] Exporting "CM" and extracting its embedded XML.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] Export succeeds without InvoiceReferencedDocument.
        VerifyNodeDoesNotExist(TempXMLBuffer, OriginalInvoiceReferencePath());
    end;

    [Test]
    procedure ServiceCreditMemoDoesNotReferenceSalesInvoice()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658066] A service credit memo cannot resolve a sales-only invoice number.
        Initialize();

        // [GIVEN] Credit memo "CM" referencing a number present only in sales history.
        CreateCreditMemoWithInvoiceReference(ServiceCrMemoHeader);
        SalesInvoiceHeader."No." := LibraryUtility.GenerateGUID();
        SalesInvoiceHeader.Insert(false);
        ServiceCrMemoHeader."Applies-to Doc. No." := SalesInvoiceHeader."No.";
        ServiceCrMemoHeader.Modify(false);
        Assert.IsFalse(ServiceInvoiceHeader.Get(SalesInvoiceHeader."No."), 'No service invoice may have the sales-only number.');

        // [WHEN] Exporting "CM" and extracting its embedded XML.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] No reference to the sales invoice is emitted.
        VerifyNodeDoesNotExist(TempXMLBuffer, OriginalInvoiceReferencePath());
    end;

    [Test]
    procedure ServiceCreditMemoReferencesInvoiceWithCollidingNumber()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658066] A sales invoice with the same number does not prevent a service reference.
        Initialize();

        // [GIVEN] Service credit memo "CM" linked to an invoice whose number also exists in sales history.
        CreateCreditMemoWithInvoiceReference(ServiceCrMemoHeader);
        ServiceInvoiceHeader."No." := LibraryUtility.GenerateGUID();
        ServiceInvoiceHeader.Insert(false);
        SalesInvoiceHeader."No." := ServiceInvoiceHeader."No.";
        SalesInvoiceHeader.Insert(false);
        ServiceCrMemoHeader."Applies-to Doc. No." := ServiceInvoiceHeader."No.";
        ServiceCrMemoHeader.Modify(false);

        // [WHEN] Exporting "CM" and extracting its embedded XML.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] The valid original invoice number is included exactly once.
        VerifyOriginalInvoiceReference(TempXMLBuffer, ServiceCrMemoHeader."Applies-to Doc. No.");
    end;

    [Test]
    procedure SalesCreditMemoDoesNotReuseInvoiceReference()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658066] Reusing the exporter does not retain a sales invoice reference.
        Initialize();

        // [GIVEN] The exporter has generated a linked credit memo "CM".
        CreateCreditMemoWithInvoiceReference(SalesCrMemoHeader);
        ExportCreditMemoOnSameInstance(SalesCrMemoHeader, TempXMLBuffer);
        VerifyOriginalInvoiceReference(TempXMLBuffer, SalesCrMemoHeader."Applies-to Doc. No.");
        SalesCrMemoHeader."Applies-to Doc. No." := '';
        SalesCrMemoHeader.Modify(false);

        // [WHEN] Exporting "CM" without its link using the same instance.
        ExportCreditMemoOnSameInstance(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The previous reference is not retained.
        VerifyNodeDoesNotExist(TempXMLBuffer, OriginalInvoiceReferencePath());
    end;

    [Test]
    procedure ServiceCreditMemoDoesNotReuseInvoiceReference()
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658066] Reusing the exporter does not retain a service invoice reference.
        Initialize();

        // [GIVEN] The exporter has generated a linked service credit memo "CM".
        CreateCreditMemoWithInvoiceReference(ServiceCrMemoHeader);
        ExportCreditMemoOnSameInstance(ServiceCrMemoHeader, TempXMLBuffer);
        VerifyOriginalInvoiceReference(TempXMLBuffer, ServiceCrMemoHeader."Applies-to Doc. No.");
        ServiceCrMemoHeader."Applies-to Doc. No." := '';
        ServiceCrMemoHeader.Modify(false);

        // [WHEN] Exporting "CM" without its link using the same instance.
        ExportCreditMemoOnSameInstance(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] The previous reference is not retained.
        VerifyNodeDoesNotExist(TempXMLBuffer, OriginalInvoiceReferencePath());
    end;

    #region SalesInvoice
    [Test]
    procedure ExportSalesInvoiceWithoutUnitOfMeasureUsesFallbackUnitCode()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        Initialize();

        SalesInvoiceHeader.Get(PostGLSalesInvoiceWithUnitOfMeasure(''));

        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        Assert.AreEqual(UnitCodeOneTok, GetAttributeByPathWithError(TempXMLBuffer, BilledQuantityTok, 'unitCode'), StrSubstNo(IncorrectValueErr, BilledQuantityTok));
    end;

    [Test]
    procedure ExportSalesCreditMemoWithoutUnitOfMeasureUsesFallbackUnitCode()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        Initialize();

        SalesHeader.Get("Sales Document Type"::"Credit Memo", CreateSalesDocumentWithLine("Sales Document Type"::"Credit Memo", "Sales Line Type"::"G/L Account", false));
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.FindFirst();
        SalesLine.Validate("Unit of Measure Code", '');
        SalesLine.Modify(true);
        SalesCrMemoHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        Assert.AreEqual(UnitCodeOneTok, GetAttributeByPathWithError(TempXMLBuffer, BilledQuantityTok, 'unitCode'), StrSubstNo(IncorrectValueErr, BilledQuantityTok));
    end;

    [Test]
    procedure ExportSalesInvoiceWithUnmappedUnitOfMeasureRaisesError()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        UnitOfMeasure: Record "Unit of Measure";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        Initialize();

        LibraryInventory.CreateUnitOfMeasureCode(UnitOfMeasure);
        UnitOfMeasure."International Standard Code" := '';
        UnitOfMeasure.Modify(true);
        SalesInvoiceHeader.Get(PostGLSalesInvoiceWithUnitOfMeasure(UnitOfMeasure.Code));

        asserterror ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);
        Assert.ExpectedTestFieldError(UnitOfMeasure.FieldCaption("International Standard Code"), '');
    end;

    [Test]
    procedure ExportSalesInvoiceWithMissingUnitOfMeasureRaisesError()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        UnitOfMeasure: Record "Unit of Measure";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        Initialize();

        LibraryInventory.CreateUnitOfMeasureCode(UnitOfMeasure);
        SalesInvoiceHeader.Get(PostGLSalesInvoiceWithUnitOfMeasure(UnitOfMeasure.Code));
        UnitOfMeasure.Delete(true);

        asserterror ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);
        Assert.ExpectedErrorCode('DB:RecordNotFound');
    end;

    [Test]
    procedure UnitOfMeasureKeepsInternationalCode()
    var
        UnitOfMeasure: Record "Unit of Measure";
    begin
        Initialize();

        LibraryInventory.CreateUnitOfMeasureCode(UnitOfMeasure);
        UnitOfMeasure."International Standard Code" := UnitCodeHourTok;
        UnitOfMeasure.Modify(true);

        Assert.AreEqual(UnitCodeHourTok, ExportZUGFeRDDocument.GetUoMCode(UnitOfMeasure.Code), StrSubstNo(IncorrectValueErr, UnitOfMeasure.FieldCaption("International Standard Code")));
    end;

    [Test]
    procedure ExportSalesInvoiceWithAlternativeVATCountry()
    var
        Customer: Record Customer;
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] ZUGFeRD preserves the buyer postal country independently of the posted alternative VAT registration.
        Initialize();

        // [GIVEN] Invoice "SI" is posted with a German alternative VAT registration for Italian customer "C".
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithAlternativeVAT("Sales Document Type"::Invoice));
        VerifyBuyerVATCountries(SalesInvoiceHeader."Bill-to Country/Region Code", SalesInvoiceHeader."VAT Country/Region Code", 'DE');

        // [GIVEN] The primary VAT registration of "C" changes after posting.
        Customer.Get(SalesInvoiceHeader."Bill-to Customer No.");
        Customer."VAT Registration No." := 'IT99999999999';
        Customer.Modify(true);

        // [WHEN] The posted invoice is exported as a PDF with embedded XML.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The embedded XML retains the posted German VAT number, Italian postal country, and existing schemes.
        VerifyBuyerVATWithItalianAddress(TempXMLBuffer, 'DE123456789');
    end;

    [Test]
    procedure ExportSalesCreditMemoWithAlternativeVATCountry()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] ZUGFeRD credit notes retain the buyer postal country when the fiscal country differs.
        Initialize();

        // [GIVEN] Credit memo "SC" is posted with a German alternative VAT registration for Italian customer "C".
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithAlternativeVAT("Sales Document Type"::"Credit Memo"));
        VerifyBuyerVATCountries(SalesCrMemoHeader."Bill-to Country/Region Code", SalesCrMemoHeader."VAT Country/Region Code", 'DE');

        // [WHEN] The posted credit memo is exported.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The buyer has the German fiscal identity and Italian postal country.
        VerifyBuyerVATWithItalianAddress(TempXMLBuffer, 'DE123456789');
    end;

    [Test]
    procedure ExportServiceInvoiceWithDifferentVATCountry()
    var
        ServiceHeader: Record "Service Header";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Service invoice VAT formatting uses the document VAT country's ISO code.
        Initialize();

        // [GIVEN] Service invoice "SI" has an Italian buyer and a German VAT number without its prefix.
        CreateServiceDocumentWithVATCountry(ServiceHeader, ServiceHeader."Document Type"::Invoice);
        ServiceHeader."VAT Registration No." := '123 456 789';
        ServiceHeader.Modify(true);
        ServiceInvoiceHeader.Get(PostServiceDocument(ServiceHeader));

        VerifyBuyerVATCountries(ServiceInvoiceHeader."Bill-to Country/Region Code", ServiceInvoiceHeader."VAT Country/Region Code", 'DE');

        // [WHEN] The posted service invoice is exported.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] The VAT number uses DE, not the internal country code, while the postal country remains IT.
        VerifyBuyerVATWithItalianAddress(TempXMLBuffer, 'DE123456789');
    end;

    [Test]
    procedure ExportServiceCreditMemoWithDifferentVATCountry()
    var
        ServiceHeader: Record "Service Header";
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] ZUGFeRD service credit notes preserve separate fiscal and postal countries.
        Initialize();

        // [GIVEN] Service credit memo "SC" is posted with German VAT data for an Italian buyer.
        CreateServiceDocumentWithVATCountry(ServiceHeader, ServiceHeader."Document Type"::"Credit Memo");
        ServiceCrMemoHeader.Get(PostServiceCrMemoDocument(ServiceHeader));

        VerifyBuyerVATCountries(ServiceCrMemoHeader."Bill-to Country/Region Code", ServiceCrMemoHeader."VAT Country/Region Code", 'DE');

        // [WHEN] The posted service credit memo is exported.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] The buyer has the German fiscal identity and Italian postal country.
        VerifyBuyerVATWithItalianAddress(TempXMLBuffer, 'DE123456789');
    end;

    [Test]
    procedure ExportBuyerVATFallsBackToBillToCountry()
    var
        AltCustVATReg: Record "Alt. Cust. VAT Reg.";
        PostCode: Record "Post Code";
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        CustomerNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Blank document VAT country falls back to the buyer postal country rather than the seller country.
        Initialize();

        // [GIVEN] Invoice "SI" has Italian VAT data without a prefix and no VAT country.
        CustomerNo := CreateCustomerWithAlternativeVAT(AltCustVATReg, PostCode);
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, CustomerNo, PostCode);
        CreateSalesLine(SalesHeader, "Sales Line Type"::Item, false);
        SalesHeader."VAT Country/Region Code" := '';
        SalesHeader."VAT Registration No." := '12345678901';
        SalesHeader.Modify(true);
        VerifyBuyerVATCountries(SalesHeader."Bill-to Country/Region Code", SalesHeader."VAT Country/Region Code", '');
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        VerifyBuyerVATCountries(SalesInvoiceHeader."Bill-to Country/Region Code", SalesInvoiceHeader."VAT Country/Region Code", '');

        // [WHEN] The posted invoice is exported.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Both the VAT prefix and the postal country identify Italy.
        VerifyBuyerVATWithItalianAddress(TempXMLBuffer, 'IT12345678901');
    end;

    [Test]
    procedure ExportBuyerVATPreservesDomesticCountryFallback()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The existing company-country fallback is preserved when both buyer country fields are blank.
        Initialize();

        // [GIVEN] Posted invoice "SI" has an unprefixed VAT number and neither buyer country field is populated.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, "Sales Line Type"::Item, false));
        SalesInvoiceHeader."VAT Country/Region Code" := '';
        SalesInvoiceHeader."Bill-to Country/Region Code" := '';
        SalesInvoiceHeader."VAT Registration No." := '123456789';
        SalesInvoiceHeader.Modify(true);

        // [WHEN] The posted invoice is exported.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Both fiscal and postal identity retain the existing domestic-country fallback.
        VerifyBuyerVATWithCompanyCountry(TempXMLBuffer);
    end;

    [Test]
    procedure ExportBuyerGLNWithAlternativeVATCountry()
    var
        Customer: Record Customer;
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] GLN selection remains independent of the posted alternative VAT registration.
        Initialize();

        // [GIVEN] Invoice "SI" has German VAT data and Italian buyer "C" is configured to use GLN.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithAlternativeVAT("Sales Document Type"::Invoice));
        VerifyBuyerVATCountries(SalesInvoiceHeader."Bill-to Country/Region Code", SalesInvoiceHeader."VAT Country/Region Code", 'DE');
        Customer.Get(SalesInvoiceHeader."Bill-to Customer No.");
        Customer.GLN := CustomerGLN();
        Customer."Use GLN in Electronic Document" := true;
        Customer.Modify(true);

        // [WHEN] The posted invoice is exported.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The buyer GLN is retained alongside the German tax identity and Italian postal country.
        VerifyBuyerVATWithItalianAddress(TempXMLBuffer, 'DE123456789');
        VerifyGLNIdentifier(CustomerGLN(), TempXMLBuffer, BuyerGlobalIdTok);
    end;

    [Test]
    procedure CheckSalesInvoiceInZUGFeRDFormatVATRegNoNotMandatoryWithCustomerReference();
    var
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO] When Buyer Reference is Customer Reference, VAT Registration No. is not required if customer has E-Invoice Routing No.
        Initialize();

        // [GIVEN] Buyer Reference is Customer Reference
        SetBuyerReferenceMandatory();

        // [GIVEN] Sales Invoice for a customer with E-Invoice Routing No. but without VAT Registration No.
        SalesHeader.Get("Sales Document Type"::Invoice, CreateSalesDocumentWithCustomerWithoutVATRegNo("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item));

        // [WHEN/THEN] Check does not throw an error - VAT Registration No. is not required
        CheckSalesHeader(SalesHeader);
    end;

    [Test]
    procedure CheckSalesInvoiceInZUGFeRDFormatVATRegNoMandatoryWithYourReference();
    var
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO] When Buyer Reference resolves to Your Reference, VAT Registration No. is still required
        Initialize();

        // [GIVEN] Buyer Reference Mandatory is enabled
        SetBuyerReferenceMandatory();

        // [GIVEN] Sales Invoice for a customer without VAT Registration No. and without E-Invoice Routing No.
        SalesHeader.Get("Sales Document Type"::Invoice, CreateSalesDocumentWithCustomerWithoutVATRegNoAndRoutingNo("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item));

        // [WHEN/THEN] Check throws an error - VAT Registration No. is required
        asserterror CheckSalesHeader(SalesHeader);
        Assert.ExpectedError(StrSubstNo(MissingCustomerIdentifierErr, SalesHeader."Bill-to Customer No."));
    end;

    [Test]
    procedure CheckSalesInvoiceCustomerVATRegNoSkippedBySubscriber()
    var
        SalesHeader: Record "Sales Header";
        CustomerVATRegNoSubscriber: Codeunit "Library - E-Doc DE";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A subscriber receives the document context and overrides the default identifier check.
        Initialize();

        // [GIVEN] Invoice "SI" without customer identifiers or a routing number and a subscriber that skips the identifier check.
        SetBuyerReferenceMandatory();
        SalesHeader.Get("Sales Document Type"::Invoice, CreateSalesDocumentWithCustomerWithoutVATRegNoAndRoutingNo("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item));

        CustomerVATRegNoSubscriber.SetCustomerVATRegNoCheckOverride(SalesHeader.RecordId(), EDocumentService.Code, "E-Document Processing Phase"::Release, true);
        BindSubscription(CustomerVATRegNoSubscriber);

        // [WHEN] Invoice "SI" is checked with the subscriber bound.
        CheckSalesHeader(SalesHeader);
        UnbindSubscription(CustomerVATRegNoSubscriber);

        // [THEN] Validation succeeds and the subscriber received the default false skip flag.
        Assert.IsFalse(CustomerVATRegNoSubscriber.GetCapturedSkipCustomerVATRegNoCheck(), 'Without a routing number, the subscriber must receive a false skip flag.');
    end;

    [Test]
    procedure CheckSalesInvoiceCustomerVATRegNoRequiredBySubscriber()
    var
        SalesHeader: Record "Sales Header";
        CustomerVATRegNoSubscriber: Codeunit "Library - E-Doc DE";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A subscriber receives a true default skip flag and can require a customer identifier.
        Initialize();

        // [GIVEN] Invoice "SI" with a routing number but no customer identifiers and a subscriber that requires the identifier check.
        SetBuyerReferenceMandatory();
        SalesHeader.Get("Sales Document Type"::Invoice, CreateSalesDocumentWithCustomerWithoutVATRegNo("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item));

        CustomerVATRegNoSubscriber.SetCustomerVATRegNoCheckOverride(SalesHeader.RecordId(), EDocumentService.Code, "E-Document Processing Phase"::Release, false);
        BindSubscription(CustomerVATRegNoSubscriber);

        // [WHEN] Invoice "SI" is checked with the subscriber bound, then the subscriber is unbound.
        asserterror CheckSalesHeader(SalesHeader);
        UnbindSubscription(CustomerVATRegNoSubscriber);

        // [THEN] The subscriber requires a customer identifier despite the routing number.
        VerifyCustomerVATRegNoRequiredBySubscriber(SalesHeader."Bill-to Customer No.", CustomerVATRegNoSubscriber.GetCapturedSkipCustomerVATRegNoCheck());
    end;

    [Test]
    procedure CheckSalesInvoiceCustomerVATRegNoSkipKeepsOtherChecks()
    var
        SalesHeader: Record "Sales Header";
        CustomerVATRegNoSubscriber: Codeunit "Library - E-Doc DE";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Skipping the customer identifier check does not skip the remaining PEPPOL validation.
        Initialize();

        // [GIVEN] Invoice "SI" without customer identifiers and routing number, without a due date, and a subscriber that skips the identifier check.
        SetBuyerReferenceMandatory();
        SalesHeader.Get("Sales Document Type"::Invoice, CreateSalesDocumentWithCustomerWithoutVATRegNoAndRoutingNo("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item));
        SalesHeader."Due Date" := 0D;
        SalesHeader.Modify();

        CustomerVATRegNoSubscriber.SetCustomerVATRegNoCheckOverride(SalesHeader.RecordId(), EDocumentService.Code, "E-Document Processing Phase"::Release, true);
        BindSubscription(CustomerVATRegNoSubscriber);

        // [WHEN] Invoice "SI" is checked with the subscriber bound, then the subscriber is unbound.
        asserterror CheckSalesHeader(SalesHeader);
        UnbindSubscription(CustomerVATRegNoSubscriber);

        // [THEN] The missing due date is still reported for "SI".
        Assert.ExpectedTestFieldError(SalesHeader.FieldCaption("Due Date"), '');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyHeaderData();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales invoice creates electronic document in ZUGFeRD format with header data from the document
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created
        VerifyHeaderData(SalesInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatWithSecondServicePresent()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 8414] The ZUGFeRD export no longer looks the service up by format via FindLast;
        // with a second ZUGFeRD service present the export still succeeds using the triggering service
        // threaded through the ZUGFeRD Export Context.
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [GIVEN] A second ZUGFeRD service whose Code sorts after the triggering service.
        CreateTrailingZUGFeRDService();

        // [WHEN] Export ZUGFeRD Electronic Document using the triggering service.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);
        RemoveTrailingZUGFeRDServices();

        // [THEN] ZUGFeRD Electronic Document is produced correctly.
        VerifyHeaderData(SalesInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ZUGFeRDExportContextCarriesServiceAndClearsOnStop()
    var
        ServiceFromContext: Record "E-Document Service";
        ZUGFeRDExportContext: Codeunit "ZUGFeRD Export Context";
    begin
        // [SCENARIO 8414] The ZUGFeRD Export Context carries the triggering service between Start and
        // Stop and clears it on Stop, so the plain report-print path never inherits a stale service.
        Initialize();

        // [GIVEN] No context is bound.
        Assert.IsFalse(ZUGFeRDExportContext.HasContext(), 'No context should be bound before Start');

        // [WHEN] The context is started but no service is pushed yet
        ZUGFeRDExportContext.Start();

        // [THEN] HasContext is still false - bound alone must not suppress the legacy fallback
        Assert.IsFalse(ZUGFeRDExportContext.HasContext(), 'A started context without a service should not report a context');

        // [WHEN] A blank service is pushed
        Clear(ServiceFromContext);
        ZUGFeRDExportContext.SetEDocumentService(ServiceFromContext);

        // [THEN] The blank service is refused
        Assert.IsFalse(ZUGFeRDExportContext.HasContext(), 'A blank service should be refused by the context');

        // [WHEN] The triggering service is pushed.
        ZUGFeRDExportContext.SetEDocumentService(EDocumentService);

        // [THEN] The context is bound and returns the pushed service.
        Assert.IsTrue(ZUGFeRDExportContext.HasContext(), 'Context should report a context once a real service is pushed');
        ZUGFeRDExportContext.GetEDocumentService(ServiceFromContext);
        Assert.AreEqual(EDocumentService.Code, ServiceFromContext.Code, 'Context should carry the triggering service');

        // [WHEN] The context is stopped.
        ZUGFeRDExportContext.Stop();

        // [THEN] The context is no longer bound and returns no service (no leak to the plain-print path).
        Clear(ServiceFromContext);
        Assert.IsFalse(ZUGFeRDExportContext.HasContext(), 'Context should be cleared after Stop');
        ZUGFeRDExportContext.GetEDocumentService(ServiceFromContext);
        Assert.AreEqual('', ServiceFromContext.Code, 'No service should be returned once the context is stopped');
    end;

    [Test]
    procedure ZUGFeRDBlankContextStillFallsBackToFindLastLookup()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        BlankEDocumentService: Record "E-Document Service";
        TempRecordExportBuffer: Record "Record Export Buffer" temporary;
        LegacyExportZUGFeRDDocument: Codeunit "Export ZUGFeRD Document";
        ZUGFeRDExportContext: Codeunit "ZUGFeRD Export Context";
        TrailingServiceCode: Code[20];
    begin
        // [SCENARIO 8414] A context that is started but only ever receives a blank service must not
        // suppress the legacy FindLast fallback - otherwise the export would silently use a blank service.
        Initialize();

        // [GIVEN] Create and Post Sales Invoice and a trailing ZUGFeRD service
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        TrailingServiceCode := CreateTrailingZUGFeRDService();

        // [WHEN] The context is started and only a blank service is pushed, then the export runs
        LibraryEDocDE.ClearCapturedEDocumentService();
        BindSubscription(LibraryEDocDE);
        ZUGFeRDExportContext.Start();
        ZUGFeRDExportContext.SetEDocumentService(BlankEDocumentService);
        TempRecordExportBuffer.RecordID := SalesInvoiceHeader.RecordId();
        TempRecordExportBuffer."Electronic Document Format" := Format("E-Document Format"::ZUGFeRD);
        TempRecordExportBuffer.Insert();
        LegacyExportZUGFeRDDocument.Run(TempRecordExportBuffer);
        ZUGFeRDExportContext.Stop();
        UnbindSubscription(LibraryEDocDE);
        RemoveTrailingZUGFeRDServices();

        // [THEN] The legacy FindLast lookup still ran, so the event carried the trailing service
        Assert.AreEqual(1, LibraryEDocDE.GetEDocumentServiceEventCount(), 'OnAfterFindEDocumentService should be raised once');
        Assert.AreEqual(TrailingServiceCode, LibraryEDocDE.GetCapturedEDocumentServiceCode(), 'A blank context must not suppress the legacy FindLast fallback');
    end;

    [Test]
    procedure OnAfterFindEDocumentServiceFiresWithProvidedServiceZUGFeRD()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 8414] The obsolete OnAfterFindEDocumentService event still fires during the
        // deprecation window and carries the service threaded through the ZUGFeRD Export Context.
        Initialize();

        // [GIVEN] Create and Post Sales Invoice and a trailing ZUGFeRD service
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        CreateTrailingZUGFeRDService();

        // [WHEN] Export through the format, which sets the context with the triggering service
        LibraryEDocDE.ClearCapturedEDocumentService();
        BindSubscription(LibraryEDocDE);
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);
        RemoveTrailingZUGFeRDServices();

        // [THEN] The event fired and carried the triggering service, not the trailing one
        Assert.AreEqual(1, LibraryEDocDE.GetEDocumentServiceEventCount(), 'OnAfterFindEDocumentService should be raised once');
        Assert.AreEqual(EDocumentService.Code, LibraryEDocDE.GetCapturedEDocumentServiceCode(), 'Event should carry the triggering service');
    end;

    [Test]
    procedure OnAfterFindEDocumentServiceFiresOnLegacyPathZUGFeRD()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempRecordExportBuffer: Record "Record Export Buffer" temporary;
        LegacyExportZUGFeRDDocument: Codeunit "Export ZUGFeRD Document";
        TrailingServiceCode: Code[20];
    begin
        // [SCENARIO 8414] A legacy/customized report path that never sets the ZUGFeRD Export Context
        // keeps the original behaviour: the FindLast lookup runs and the event fires with that service.
        Initialize();

        // [GIVEN] Create and Post Sales Invoice and a trailing ZUGFeRD service
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        TrailingServiceCode := CreateTrailingZUGFeRDService();

        // [WHEN] The export is run directly, so the context is never set
        LibraryEDocDE.ClearCapturedEDocumentService();
        BindSubscription(LibraryEDocDE);
        TempRecordExportBuffer.RecordID := SalesInvoiceHeader.RecordId();
        TempRecordExportBuffer."Electronic Document Format" := Format("E-Document Format"::ZUGFeRD);
        TempRecordExportBuffer.Insert();
        LegacyExportZUGFeRDDocument.Run(TempRecordExportBuffer);
        UnbindSubscription(LibraryEDocDE);
        RemoveTrailingZUGFeRDServices();

        // [THEN] The event fired and carried the service resolved by FindLast
        Assert.AreEqual(1, LibraryEDocDE.GetEDocumentServiceEventCount(), 'OnAfterFindEDocumentService should be raised once');
        Assert.AreEqual(TrailingServiceCode, LibraryEDocDE.GetCapturedEDocumentServiceCode(), 'Event should carry the service resolved by FindLast');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyIssueDateUsesDocumentDate();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        DocumentDate: Date;
        IssueDatePathTok: Label '/rsm:CrossIndustryInvoice/rsm:ExchangedDocument/ram:IssueDateTime/udt:DateTimeString', Locked = true;
    begin
        // [SCENARIO 8904] Export posted sales invoice uses Document Date, not Posting Date, as IssueDateTime
        Initialize();

        // [GIVEN] Create and post Sales Invoice with a Document Date different from the Posting Date
        DocumentDate := CalcDate('<-10D>', WorkDate());
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithDocumentDate("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, DocumentDate));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] IssueDateTime equals the Document Date and not the Posting Date
        Assert.AreEqual(FormatDate(SalesInvoiceHeader."Document Date"), GetNodeByPathWithError(TempXMLBuffer, IssueDatePathTok), StrSubstNo(IncorrectValueErr, IssueDatePathTok));
        Assert.AreNotEqual(FormatDate(SalesInvoiceHeader."Posting Date"), GetNodeByPathWithError(TempXMLBuffer, IssueDatePathTok), 'IssueDateTime should not equal Posting Date');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyIssueDateUsesDocumentDate();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        DocumentDate: Date;
        IssueDatePathTok: Label '/rsm:CrossIndustryInvoice/rsm:ExchangedDocument/ram:IssueDateTime/udt:DateTimeString', Locked = true;
    begin
        // [SCENARIO 8904] Export posted sales credit memo uses Document Date, not Posting Date, as IssueDateTime
        Initialize();

        // [GIVEN] Create and post Sales Credit Memo with a Document Date different from the Posting Date
        DocumentDate := CalcDate('<-10D>', WorkDate());
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithDocumentDate("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, DocumentDate));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] IssueDateTime equals the Document Date and not the Posting Date
        Assert.AreEqual(FormatDate(SalesCrMemoHeader."Document Date"), GetNodeByPathWithError(TempXMLBuffer, IssueDatePathTok), StrSubstNo(IncorrectValueErr, IssueDatePathTok));
        Assert.AreNotEqual(FormatDate(SalesCrMemoHeader."Posting Date"), GetNodeByPathWithError(TempXMLBuffer, IssueDatePathTok), 'IssueDateTime should not equal Posting Date');
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInZUGFeRDFormatVerifyIssueDateUsesDocumentDate();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        DocumentDate: Date;
        IssueDatePathTok: Label '/rsm:CrossIndustryInvoice/rsm:ExchangedDocument/ram:IssueDateTime/udt:DateTimeString', Locked = true;
    begin
        // [SCENARIO 8904] Export posted service invoice uses Document Date, not Posting Date, as IssueDateTime
        Initialize();

        // [GIVEN] Create and post Service Invoice with a Document Date different from the Posting Date
        DocumentDate := CalcDate('<-10D>', WorkDate());
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocumentWithDocumentDate(DocumentDate));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] IssueDateTime equals the Document Date and not the Posting Date
        Assert.AreEqual(FormatDate(ServiceInvoiceHeader."Document Date"), GetNodeByPathWithError(TempXMLBuffer, IssueDatePathTok), StrSubstNo(IncorrectValueErr, IssueDatePathTok));
        Assert.AreNotEqual(FormatDate(ServiceInvoiceHeader."Posting Date"), GetNodeByPathWithError(TempXMLBuffer, IssueDatePathTok), 'IssueDateTime should not equal Posting Date');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyBuyerReferenceAsCustomerReference();
    var
        Customer: Record Customer;
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales invoice creates electronic document in ZUGFeRD format with customer reference
        Initialize();

        // [GIVEN] Create and Post Sales Invoice with Customer X, E-invoice routing no. = XY
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with buyer reference XY
        Customer.Get(SalesInvoiceHeader."Bill-to Customer No.");
        VerifyBuyerReference(Customer."E-Invoice Routing No.", TempXMLBuffer, '/rsm:CrossIndustryInvoice');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyBuyerReferenceAsYourReference();
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales invoice creates electronic document in ZUGFeRD format with your reference from the document
        Initialize();

        // [GIVEN] Create and Post Sales Invoice for customer without routing no.
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, CreateCustomerWithoutRoutingNo());
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with buyer reference XX
        VerifyBuyerReference(SalesInvoiceHeader."Your Reference", TempXMLBuffer, '/rsm:CrossIndustryInvoice');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifySellerOrderReference();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Export posted sales invoice from sales order creates electronic document in ZUGFeRD format with seller order reference
        Initialize();

        // [GIVEN] Create and Post Sales Invoice from Sales Order
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceFromOrder());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with seller order reference
        VerifySellerOrderReference(SalesInvoiceHeader."Order No.", TempXMLBuffer, '/rsm:CrossIndustryInvoice');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyBuyerOrderReference();
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ExternalDocumentNo: Code[35];
    begin
        // [SCENARIO 644035] Export posted sales invoice creates electronic document in ZUGFeRD format with buyer order reference
        Initialize();

        // [GIVEN] Create and post sales invoice with external document no.
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, CreateCustomerWithoutRoutingNo());
        ExternalDocumentNo := CopyStr(LibraryRandom.RandText(MaxStrLen(ExternalDocumentNo)), 1, MaxStrLen(ExternalDocumentNo));
        SalesHeader.Validate("External Document No.", ExternalDocumentNo);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with buyer order reference from external document no.
        VerifyBuyerOrderReference(ExternalDocumentNo, TempXMLBuffer, '/rsm:CrossIndustryInvoice');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatMandateBuyerReferenceAsYourReference();
    var
        SalesHeader: Record "Sales Header";
    begin
        // Mandate buyer reference as your reference when releasing sales invoice for ZUGFeRD format
        Initialize();

        // [GIVEN] Set Buyer reference = your reference
        SetBuyerReferenceMandatory();

        // [GIVEN] Create Sales Invoice for customer without routing no.
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, CreateCustomerWithoutRoutingNo());
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);

        // [WHEN] Remove your reference
        SalesHeader.Validate("Your Reference", '');
        SalesHeader.Modify(false);

        // [THEN] Error message is shown when releasing the sales invoice
        asserterror CheckSalesHeader(SalesHeader);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifySellerDataApplicableHeaderTradeAgreement();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales invoice creates electronic document in ZUGFeRD format with company data as seller in applicable header trade agreement
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with company data as seller in applicable header trade agreement
        VerifySellerData(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:SellerTradeParty');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatWithRespCenterVerifySellerDataApplicableHeaderTradeAgreement();
    var
        ResponsibilityCenter: Record "Responsibility Center";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Export posted sales invoice creates electronic document in ZUGFeRD format with responsibility center data as seller in applicable header trade agreement
        Initialize();

        // [GIVEN] Responsibility Center
        CreateResponsibilityCenter(ResponsibilityCenter);

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithRespCenter("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, ResponsibilityCenter.Code));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with responsibility data as seller in applicable header trade agreement
        VerifySellerData(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:SellerTradeParty', ResponsibilityCenter);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyBuyerDataApplicableHeaderTradeAgreement();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales invoice creates electronic document in ZUGFeRD format with customer data
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with customer data
        VerifyBuyerData(SalesInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifySupplierRegistrationNo()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        RegistrationNo: Text[20];
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 646793] Supplier Registration No. is exported as the FC tax identifier when GLN and VAT ID are unavailable
        Initialize();

        // [GIVEN] Company "C" has a Registration No. but no GLN or VAT ID
        RegistrationNo := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(RegistrationNo));
        SetCompanyRegistrationNo(RegistrationNo);
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD electronic document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Seller tax identifier contains the Registration No. with FC tax scheme
        Assert.AreEqual(RegistrationNo, GetNodeByPathWithError(TempXMLBuffer, SellerTaxRegistrationTok), StrSubstNo(IncorrectValueErr, SellerTaxRegistrationTok));
        Assert.AreEqual('FC', GetAttributeByPathWithError(TempXMLBuffer, SellerTaxRegistrationTok, 'schemeID'), StrSubstNo(IncorrectValueErr, SellerTaxRegistrationTok + '/@schemeID'));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyCustomerRegistrationNo()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        RegistrationNo: Text[50];
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 652557] Customer Registration No. is exported as the legal organization identifier when GLN and VAT ID are unavailable
        Initialize();

        // [GIVEN] A customer with a Registration No. longer than 20 characters but no GLN or VAT ID
        RegistrationNo := CopyStr(LibraryUtility.GenerateRandomAlphabeticText(30, 0), 1, MaxStrLen(RegistrationNo));
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceForCustomerWithRegistrationNo(RegistrationNo));

        // [WHEN] Export ZUGFeRD electronic document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Customer legal organization identifier contains the Registration No.
        Assert.AreEqual(RegistrationNo, GetNodeByPathWithError(TempXMLBuffer, BuyerLegalOrganizationIdTok), StrSubstNo(IncorrectValueErr, BuyerLegalOrganizationIdTok));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyCustomerGLN();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 646443] Customer GLN is exported for buyer and ship-to parties in ZUGFeRD format
        Initialize();

        // [GIVEN] Create and post a sales invoice for a customer that uses GLN in electronic documents
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceForCustomerWithGLNAndShipToGLN(CustomerGLN(), ShipToGLN(), true));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Buyer and ship-to GlobalID contain the customer GLN with schemeID 0088
        VerifyGLNIdentifier(CustomerGLN(), TempXMLBuffer, BuyerGlobalIdTok);
        VerifyGLNIdentifier(ShipToGLN(), TempXMLBuffer, ShipToGlobalIdTok);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatDoesNotExportCustomerGLNWhenDisabled();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 646443] Customer GLN is not exported in ZUGFeRD format when GLN use is disabled
        Initialize();

        // [GIVEN] A customer and ship-to address with GLNs, but GLN use in electronic documents disabled
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceForCustomerWithGLNAndShipToGLN(CustomerGLN(), ShipToGLN(), false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Buyer and ship-to GLN identifiers are not exported
        VerifyNodeDoesNotExist(TempXMLBuffer, BuyerGlobalIdTok);
        VerifyNodeDoesNotExist(TempXMLBuffer, ShipToGlobalIdTok);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyBuyerContactWithAllFields();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales invoice with all buyer contact fields populated
        Initialize();

        // [GIVEN] Create and Post Sales Invoice with contact, phone, and email.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with all buyer contact fields
        VerifyBuyerContactData(SalesInvoiceHeader, TempXMLBuffer, true, true, true);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyBuyerContactWithoutPhone();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales invoice without buyer phone number
        Initialize();

        // [GIVEN] Create and Post Sales Invoice without phone number.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithoutPhone("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with contact and email, but no phone
        VerifyBuyerContactData(SalesInvoiceHeader, TempXMLBuffer, true, false, true);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyBuyerContactWithoutContactName();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales invoice without buyer contact name
        Initialize();

        // [GIVEN] Create and Post Sales Invoice without contact name.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithoutContact("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with phone and email, but no contact name
        VerifyBuyerContactData(SalesInvoiceHeader, TempXMLBuffer, false, true, true);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyPaymentMeans();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales invoice creates electronic document in ZUGFeRD format with bank informarion as payment means
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with bank information as payment means
        VerifyPaymentMeans(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement', SalesInvoiceHeader."Currency Code");
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyBankAccountPaymentMeans();
    var
        BankAccount: Record "Bank Account";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        BankAccountIBAN: Code[50];
        BankAccountSWIFT: Code[20];
    begin
        // [SCENARIO 496414] Export posted sales invoice uses Bank Account IBAN and SWIFT Code when Company Bank Account Code is specified
        Initialize();

        // [GIVEN] Create Bank Account with specific IBAN and SWIFT Code
        BankAccountIBAN := LibraryUtility.GenerateMOD97CompliantCode();
        BankAccountSWIFT := LibraryUtility.GenerateGUID();
        LibraryERM.CreateBankAccount(BankAccount);
        BankAccount.IBAN := BankAccountIBAN;
        BankAccount."SWIFT Code" := BankAccountSWIFT;
        BankAccount.Modify(true);

        // [GIVEN] Create and Post Sales Invoice with Bank Account Code
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithBankAccount("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, BankAccount."No."));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document uses Bank Account IBAN and SWIFT Code
        VerifyPaymentMeans(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement', BankAccountIBAN, BankAccountSWIFT);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyDirectDebitPaymentMeans();
    var
        SEPADirectDebitMandate: Record "SEPA Direct Debit Mandate";
        CustomerBankAccount: Record "Customer Bank Account";
        BankAccount: Record "Bank Account";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        CompanyBankAccountCode: Code[20];
    begin
        // [SCENARIO] Export posted sales invoice with SEPA direct debit payment means exports the customer's mandate account as payer, the mandate reference and creditor identifier, and no credit transfer account
        Initialize();

        // [GIVEN] Create and Post Sales Invoice with a Payment Method for SEPA direct debit (59), a Direct Debit Mandate, and a company Bank Account with a Creditor No.
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithDirectDebit(SEPADirectDebitMandate, CustomerBankAccount, CompanyBankAccountCode));
        BankAccount.Get(CompanyBankAccountCode);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Settlement contains the mandate reference (BT-89), creditor identifier (BT-90) and customer account as payer (BT-91), but no payee account (BR-DE-25-b)
        VerifyDirectDebitPaymentMeans(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement', SEPADirectDebitMandate.ID, BankAccount, CustomerBankAccount.IBAN);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyPaymentTerms();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales invoice creates electronic document in ZUGFeRD format with payment terms
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with payment terms
        VerifyPaymentTerms(SalesInvoiceHeader."Payment Terms Code", SalesInvoiceHeader."Due Date", TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradePaymentTerms');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyDueDate();
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Export "Due Date" when no "Payment Terms" are defined for the customer, ensuring a valid ZUGFeRD format.
        Initialize();

        // [GIVEN] Create and Post Sales Invoice without Payment Terms.
        SalesHeader.Get("Sales Document Type"::Invoice, CreateSalesDocumentWithLine("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesHeader."Payment Terms Code" := '';
        SalesHeader.Modify();
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with due date
        VerifyDueDate(SalesInvoiceHeader."Due Date", TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradePaymentTerms');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyTaxTotal();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales invoice creates electronic document in ZUGFeRD format with different tax totals
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with different tax totals
        VerifyTaxTotals(SalesInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyLegalMonetaryTotal();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales invoice creates electronic document in ZUGFeRD format with document totals
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with document totals
        VerifyLegalMonetaryTotal(SalesInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyLegalMonetaryTotalWithMultipleLines();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Export posted sales invoice with multiple lines creates ZUGFeRD document where LineTotalAmount equals the sum of all line amounts (BR-CO-10)
        Initialize();

        // [GIVEN] Create and Post Sales Invoice with two lines.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithTwoLines("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] LineTotalAmount reflects the sum of all invoice lines, not just the last line
        VerifyLegalMonetaryTotal(SalesInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyInvoiceLine();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales invoice creates electronic document in ZUGFeRD format with 2 invoice lines
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithTwoLines("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with 2 invoice lines
        VerifyInvoiceLine(SalesInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatIncludesGTIN()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        GTIN: Code[14];
        Path: Text;
    begin
        // [SCENARIO] Exported ZUGFeRD product identification contains the item's GTIN and GS1 scheme
        Initialize();
        GTIN := '4006381333931';

        // [GIVEN] A posted item invoice where the item has a GTIN
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SetItemGTIN(SalesInvoiceHeader, GTIN);

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Global product identification contains the GTIN with scheme 0160
        Path := '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedTradeProduct/ram:GlobalID';
        Assert.AreEqual(GTIN, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual('0160', GetNodeByPathWithError(TempXMLBuffer, Path + '/@schemeID'), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatIncludesProductIdentifiers()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        GTIN: Code[14];
        ItemReferenceNo: Code[50];
        Path: Text;
    begin
        // [SCENARIO] Exported ZUGFeRD invoice keeps standard, seller, and buyer product identifiers separate
        Initialize();
        GTIN := '4006381333931';
        ItemReferenceNo := LibraryUtility.GenerateGUID();

        // [GIVEN] A posted item invoice with a GTIN and buyer item reference
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithItemReference("Sales Document Type"::Invoice, ItemReferenceNo));
        SetItemGTIN(SalesInvoiceHeader, GTIN);
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.SetRange(Type, SalesInvoiceLine.Type::Item);
        SalesInvoiceLine.FindFirst();

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Each product identifier is exported in its corresponding element
        Path := DocumentLineTok + '/ram:SpecifiedTradeProduct/ram:GlobalID';
        Assert.AreEqual(1, CountNodesByPath(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(GTIN, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual('0160', GetNodeByPathWithError(TempXMLBuffer, Path + '/@schemeID'), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentLineTok + '/ram:SpecifiedTradeProduct/ram:SellerAssignedID';
        Assert.AreEqual(SalesInvoiceLine."No.", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentLineTok + '/ram:SpecifiedTradeProduct/ram:BuyerAssignedID';
        Assert.AreEqual(ItemReferenceNo, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatOmitsGTINForNonItemLine()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        Path: Text;
    begin
        // [SCENARIO] Exported ZUGFeRD product identification omits GTIN for a non-item line
        Initialize();

        // [GIVEN] A posted invoice with a non-item line
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::"G/L Account", false));

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Global product identification does not exist
        Path := '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedTradeProduct/ram:GlobalID';
        Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, Path), StrSubstNo(UnexpectedNodeErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyInvoiceLineWithLineDiscount();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 575895] Export posted sales invoice creates electronic document in ZUGFeRD format with 2 invoice lines, one line has line discount
        Initialize();

        // [GIVEN] Create and Post Sales Invoice with line discount
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithTwoLinesLineDiscount("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with 2 invoice lines and one line has line discount
        VerifyInvoiceLineWithDiscount(SalesInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatWithCustomReportLayout();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Export posted sales invoice with Custom Report Layout creates electronic document in ZUGFeRD format
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [GIVEN] Custom Report Layout is used
        UpdateReport(Enum::"Report Selection Usage"::"S.Invoice", Report::"ZUGFeRD Custom Sales Invoice");

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created
        VerifyHeaderData(SalesInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyVATEXCodeAndExemptionReason();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        TradeTaxTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax', Locked = true;
        Path: Text;
    begin
        // [SCENARIO] Export posted sales invoice creates electronic document in ZUGFeRD format with VATEX code and exemption reason from VAT Clause
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [GIVEN] VAT Clause with VATEX Code 'VATEX-EU-O' and Description 'Not subject to VAT' linked to the VAT Posting Setup
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.FindFirst();
        CreateVATClauseWithVATEXCode(SalesInvoiceLine."VAT Bus. Posting Group", SalesInvoiceLine."VAT Prod. Posting Group");

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ExemptionReasonCode and ExemptionReason are exported with correct values
        Path := TradeTaxTok + '/ram:ExemptionReasonCode';
        Assert.AreEqual('VATEX-EU-O', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := TradeTaxTok + '/ram:ExemptionReason';
        Assert.AreEqual('Not subject to VAT', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure PrintPostedSalesInvoiceWithCustomReportLayout();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        PDFDocument: Codeunit "PDF Document";
        PDFTempBlob: Codeunit "Temp Blob";
        TempBlob: Codeunit "Temp Blob";
        PDFInStream: InStream;
    begin
        // [SCENARIO] Print a posted sales invoice with Custom Report Layout. Ensure that no xml is embedded
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [GIVEN] Custom Report Layout is used
        UpdateReport(Enum::"Report Selection Usage"::"S.Invoice", Report::"ZUGFeRD Custom Sales Invoice");

        // [WHEN] Create PDF Attachment
        ExportZUGFeRDDocument.GenerateSalesInvoicePDFAttachment(SalesInvoiceHeader, PDFTempBlob);

        // [THEN] No XML should be embedded
        PDFTempBlob.CreateInStream(PDFInStream);
        Assert.IsFalse(PDFDocument.GetDocumentAttachmentStream(PDFInStream, TempBlob), 'No Document Attachment should be found.');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyGlobalID()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        GTIN: Code[14];
        Path: Text;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 622248] Export posted sales invoice verifies GlobalID contains GTIN when set
        Initialize();
        GTIN := '4006381333931';

        // [GIVEN] Create and Post Sales Invoice with GTIN
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SetItemGTIN(SalesInvoiceHeader, GTIN);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] GlobalID element exists with the GTIN value
        Path := DocumentLineTok + '/ram:SpecifiedTradeProduct/ram:GlobalID';
        Assert.AreEqual(GTIN, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatNoGlobalIDWhenEmpty()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        Path: Text;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 622248] Export posted sales invoice does not export GlobalID when GTIN is empty
        Initialize();

        // [GIVEN] Create and Post Sales Invoice without GTIN
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] GlobalID element does not exist
        Path := DocumentLineTok + '/ram:SpecifiedTradeProduct/ram:GlobalID';
        Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, Path), StrSubstNo(UnexpectedNodeErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyShipToAddress();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ShipToAddress: Record "Ship-to Address";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 12458] Export posted sales invoice uses the Ship-to name and address, not the Sell-to address, for ShipToTradeParty
        Initialize();

        // [GIVEN] Ship-to Address whose name, address, post code, city and country differ from the Sell-to address
        // [GIVEN] Create and post Sales Invoice with that Ship-to Code
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithShipToCode("Sales Document Type"::Invoice, ShipToAddress));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ShipToTradeParty contains the Ship-to name and address
        VerifyShipToData(ShipToAddress, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyAlternateShipToAddress();
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempShipToAddress: Record "Ship-to Address" temporary;
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 12458] Export posted sales invoice with a ship-to address entered on the document without a Ship-to Code uses that address for ShipToTradeParty
        Initialize();

        // [GIVEN] Sales Invoice without Ship-to Code, with a ship-to name and address entered on the document
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice);
        InitShipToAddressValues(TempShipToAddress);
        SetShipToAddress(SalesHeader, TempShipToAddress);
        SalesHeader.Modify(true);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        ResetSalesPostingNoSeriesDateUsage();
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ShipToTradeParty contains the ship-to name and address entered on the document
        VerifyShipToData(TempShipToAddress, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatOmitsBlankShipToNameAndLineTwo();
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        Path: Text;
    begin
        // [SCENARIO 12458] Export posted sales invoice omits Name and LineTwo of ShipToTradeParty when Ship-to Name and Ship-to Address 2 are blank
        Initialize();

        // [GIVEN] Create and post Sales Invoice with blank Ship-to Name and Ship-to Address 2
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice);
        SalesHeader."Ship-to Name" := '';
        SalesHeader."Ship-to Address 2" := '';
        SalesHeader.Modify(true);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        ResetSalesPostingNoSeriesDateUsage();
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ShipToTradeParty has no Name and its address has no LineTwo
        VerifyNodeDoesNotExist(TempXMLBuffer, ShipToTradePartyTok + '/ram:Name');
        VerifyNodeDoesNotExist(TempXMLBuffer, ShipToTradePartyTok + '/ram:PostalTradeAddress/ram:LineTwo');

        // [THEN] LineOne contains the Ship-to Address
        Path := ShipToTradePartyTok + '/ram:PostalTradeAddress/ram:LineOne';
        Assert.AreEqual(SalesInvoiceHeader."Ship-to Address", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatWithGLNOnlyOmitsPostalTradeAddress()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 9815] A deliver-to party with only a GLN exports the GlobalID and no empty PostalTradeAddress
        Initialize();

        // [GIVEN] Posted Sales Invoice for a customer that uses GLN, without ship-to name and address
        ResetSalesPostingNoSeriesDateUsage();
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceForCustomerWithGLNAndShipToGLN(CustomerGLN(), '', true));
        ClearShipToAddress(SalesInvoiceHeader);
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ShipToTradeParty holds the customer GLN, and neither a Name nor a PostalTradeAddress
        VerifyGLNIdentifier(CustomerGLN(), TempXMLBuffer, ShipToGlobalIdTok);
        VerifyNodeDoesNotExist(TempXMLBuffer, ShipToTradePartyTok + '/ram:Name');
        VerifyNodeDoesNotExist(TempXMLBuffer, ShipToTradePartyTok + '/ram:PostalTradeAddress');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatWithShipToNameOnlyOmitsPostalTradeAddress()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        Path: Text;
    begin
        // [SCENARIO 9815] A deliver-to party with only a name exports the Name and no empty PostalTradeAddress
        Initialize();

        // [GIVEN] Posted Sales Invoice with only "Ship-to Name" filled, for a customer that does not use GLN
        ResetSalesPostingNoSeriesDateUsage();
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        ClearShipToAddress(SalesInvoiceHeader);
        SalesInvoiceHeader."Ship-to Name" := LibraryUtility.GenerateGUID();
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ShipToTradeParty holds the Name, and no PostalTradeAddress
        Path := ShipToTradePartyTok + '/ram:Name';
        Assert.AreEqual(SalesInvoiceHeader."Ship-to Name", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        VerifyNodeDoesNotExist(TempXMLBuffer, ShipToTradePartyTok + '/ram:PostalTradeAddress');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatWithShipToCityOnlyOmitsEmptyAddressFields()
    var
        CountryRegion: Record "Country/Region";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        Path: Text;
    begin
        // [SCENARIO 9815] A partially filled deliver-to address exports no empty elements and falls back to the company country
        Initialize();

        // [GIVEN] Posted Sales Invoice where only "Ship-to City" is filled
        ResetSalesPostingNoSeriesDateUsage();
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        ClearShipToAddress(SalesInvoiceHeader);
        SalesInvoiceHeader."Ship-to City" := LibraryUtility.GenerateGUID();
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] PostalTradeAddress holds the CityName and the company country, and no empty PostcodeCode, LineOne or LineTwo
        Path := ShipToTradePartyTok + '/ram:PostalTradeAddress/ram:CityName';
        Assert.AreEqual(SalesInvoiceHeader."Ship-to City", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        VerifyNodeDoesNotExist(TempXMLBuffer, ShipToTradePartyTok + '/ram:PostalTradeAddress/ram:PostcodeCode');
        VerifyNodeDoesNotExist(TempXMLBuffer, ShipToTradePartyTok + '/ram:PostalTradeAddress/ram:LineOne');
        VerifyNodeDoesNotExist(TempXMLBuffer, ShipToTradePartyTok + '/ram:PostalTradeAddress/ram:LineTwo');
        CountryRegion.Get(CompanyInformation."Country/Region Code");
        Path := ShipToTradePartyTok + '/ram:PostalTradeAddress/ram:CountryID';
        Assert.AreEqual(CountryRegion."ISO Code", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatAnyShipToFieldExportsPostalTradeAddress()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ShipToFieldNo: Integer;
    begin
        // [SCENARIO 9815] Each ship-to address field on its own makes the deliver-to PostalTradeAddress exported
        Initialize();

        // [GIVEN] Posted Sales Invoice for a customer that does not use GLN
        ResetSalesPostingNoSeriesDateUsage();
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        foreach ShipToFieldNo in GetShipToAddressFieldNos() do begin
            // [GIVEN] Only one ship-to address field is filled
            SalesInvoiceHeader.Get(SalesInvoiceHeader."No.");
            SetSingleShipToAddressField(SalesInvoiceHeader, ShipToFieldNo);

            // [WHEN] Export ZUGFeRD Electronic Document
            TempXMLBuffer.Reset();
            TempXMLBuffer.DeleteAll();
            ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

            // [THEN] ShipToTradeParty holds a PostalTradeAddress without empty elements
            Assert.AreEqual(
                1, GetNodeCountByPath(TempXMLBuffer, ShipToTradePartyTok + '/ram:PostalTradeAddress'),
                StrSubstNo(IncorrectValueErr, ShipToTradePartyTok + '/ram:PostalTradeAddress'));
            VerifyNoEmptyShipToAddressElement(TempXMLBuffer);
        end;
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyShipToCounty()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        Path: Text;
    begin
        // [SCENARIO 9815] The deliver-to country subdivision (BT-79) is exported from "Ship-to County"
        Initialize();

        // [GIVEN] Posted Sales Invoice with a ship-to address and a "Ship-to County"
        ResetSalesPostingNoSeriesDateUsage();
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceHeader."Ship-to County" := LibraryUtility.GenerateGUID();
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] PostalTradeAddress holds the county in CountrySubDivisionName
        Path := ShipToTradePartyTok + '/ram:PostalTradeAddress/ram:CountrySubDivisionName';
        Assert.AreEqual(SalesInvoiceHeader."Ship-to County", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyActualDeliveryDate()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        Path: Text;
    begin
        // [SCENARIO 9815] The actual delivery date (BT-72) is exported from "Shipment Date"
        Initialize();

        // [GIVEN] Posted Sales Invoice with a "Shipment Date" before the posting date
        ResetSalesPostingNoSeriesDateUsage();
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceHeader."Shipment Date" := CalcDate('<-1D>', SalesInvoiceHeader."Posting Date");
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ActualDeliverySupplyChainEvent holds the "Shipment Date"
        Path := ActualDeliveryDateTok;
        Assert.AreEqual(FormatDate(SalesInvoiceHeader."Shipment Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyDocumentAttachments()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        CSVText1: Text;
        CSVText2: Text;
    begin
        // [SCENARIO] Export posted sales invoice in ZUGFeRD format embeds the document attachments as additional supporting documents
        Initialize();

        // [GIVEN] Posted sales invoice with two CSV document attachments
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        CSVText1 := CreateCSVDocumentAttachment(SalesInvoiceHeader, 'attachment.csv');
        CSVText2 := CreateCSVDocumentAttachment(SalesInvoiceHeader, 'document.csv');

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The header trade agreement holds one AdditionalReferencedDocument per attachment with ID, type code 916, name and the Base64 content
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, AdditionalReferencedDocumentTok), StrSubstNo(IncorrectValueErr, AdditionalReferencedDocumentTok));
        VerifyAdditionalReferencedDocument(TempXMLBuffer, 'attachment.csv', CSVText1);
        VerifyAdditionalReferencedDocument(TempXMLBuffer, 'document.csv', CSVText2);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyUnsupportedAttachmentIsSkipped()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        RecRef: RecordRef;
        CSVText: Text;
    begin
        // [SCENARIO] Attachments with unsupported MIME types are not exported in ZUGFeRD format
        Initialize();

        // [GIVEN] Posted sales invoice with one supported CSV attachment and one unsupported TXT attachment
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        CSVText := CreateCSVDocumentAttachment(SalesInvoiceHeader, 'data.csv');
        RecRef.GetTable(SalesInvoiceHeader);
        CreateDocumentAttachment(RecRef, 'report.txt', 'Some text content');

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Only the CSV attachment is exported
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, AdditionalReferencedDocumentTok), StrSubstNo(IncorrectValueErr, AdditionalReferencedDocumentTok));
        VerifyAdditionalReferencedDocument(TempXMLBuffer, 'data.csv', CSVText);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatExportsOnlyAttachmentsOfTheDocument()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        OtherSalesInvoiceHeader: Record "Sales Invoice Header";
        DocumentAttachment: Record "Document Attachment";
        TempXMLBuffer: Record "XML Buffer" temporary;
        CSVText: Text;
    begin
        // [SCENARIO] Export posted sales invoice in ZUGFeRD format does not embed attachments of other documents
        Initialize();

        // [GIVEN] Posted sales invoice "A" with a CSV attachment
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        CSVText := CreateCSVDocumentAttachment(SalesInvoiceHeader, 'own.csv');

        // [GIVEN] Posted sales invoice "B" with a CSV attachment
        OtherSalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        CreateCSVDocumentAttachment(OtherSalesInvoiceHeader, 'otherinvoice.csv');

        // [GIVEN] A CSV attachment on a posted sales credit memo with the same number as "A"
        CreateCSVDocumentAttachment(SalesInvoiceHeader, 'othertable.csv');
        DocumentAttachment.SetRange("Table ID", Database::"Sales Invoice Header");
        DocumentAttachment.SetRange("No.", SalesInvoiceHeader."No.");
        DocumentAttachment.FindLast();
        DocumentAttachment.Rename(Database::"Sales Cr.Memo Header", DocumentAttachment."No.", DocumentAttachment."Document Type", DocumentAttachment."Line No.", DocumentAttachment.ID);

        // [WHEN] Export ZUGFeRD Electronic Document for "A"
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Only the attachment of "A" is exported
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, AdditionalReferencedDocumentTok), StrSubstNo(IncorrectValueErr, AdditionalReferencedDocumentTok));
        VerifyAdditionalReferencedDocument(TempXMLBuffer, 'own.csv', CSVText);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatSubscriberCanFilterAttachments()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        FilteringLibraryEDocDE: Codeunit "Library - E-Doc DE";
        CSVText: Text;
    begin
        // [SCENARIO] A subscriber to OnInsertAttachmentOnAfterSetFilters can exclude attachments from the ZUGFeRD export
        Initialize();

        // [GIVEN] Posted sales invoice with the CSV attachments "kept" and "excluded"
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        CSVText := CreateCSVDocumentAttachment(SalesInvoiceHeader, 'kept.csv');
        CreateCSVDocumentAttachment(SalesInvoiceHeader, 'excluded.csv');

        // [GIVEN] A subscriber that filters out the attachment "excluded"
        FilteringLibraryEDocDE.SetExcludedAttachmentFileName('excluded');
        BindSubscription(FilteringLibraryEDocDE);

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);
        UnbindSubscription(FilteringLibraryEDocDE);

        // [THEN] Only the attachment "kept" is exported
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, AdditionalReferencedDocumentTok), StrSubstNo(IncorrectValueErr, AdditionalReferencedDocumentTok));
        VerifyAdditionalReferencedDocument(TempXMLBuffer, 'kept.csv', CSVText);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatKeepsSchemaOrderOfReferencesAddedBySubscriber()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ReferencesLibraryEDocDE: Codeunit "Library - E-Doc DE";
    begin
        // [SCENARIO] The attachments keep their schema position between the contract and the project reference that a subscriber appends to the header trade agreement
        Initialize();

        // [GIVEN] Posted sales invoice with two CSV attachments
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        CreateCSVDocumentAttachment(SalesInvoiceHeader, 'first.csv');
        CreateCSVDocumentAttachment(SalesInvoiceHeader, 'second.csv');

        // [GIVEN] A subscriber to OnAfterInsertApplicableHeaderTradeAgreement that appends a contract reference and a project reference
        ReferencesLibraryEDocDE.SetZUGFeRDAddedAgreementReferences('CONTRACT-1', 'PROJECT-1');
        BindSubscription(ReferencesLibraryEDocDE);

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);
        UnbindSubscription(ReferencesLibraryEDocDE);

        // [THEN] The header trade agreement holds the contract reference, then both attachments, then the project reference
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, AdditionalReferencedDocumentTok), StrSubstNo(IncorrectValueErr, AdditionalReferencedDocumentTok));
        Assert.IsTrue(
            GetLastEntryNoByPath(TempXMLBuffer, ContractReferencedDocumentTok) < GetFirstEntryNoByPath(TempXMLBuffer, AdditionalReferencedDocumentTok),
            'ContractReferencedDocument must precede AdditionalReferencedDocument');
        Assert.IsTrue(
            GetLastEntryNoByPath(TempXMLBuffer, AdditionalReferencedDocumentTok) < GetFirstEntryNoByPath(TempXMLBuffer, SpecifiedProcuringProjectTok),
            'AdditionalReferencedDocument must precede SpecifiedProcuringProject');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatExportsXlsxButSkipsXlsAttachment()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] An .xlsx attachment is exported with the Office Open XML spreadsheet MIME code, an .xls attachment is skipped
        Initialize();

        // [GIVEN] Posted sales invoice with the attachments "sheet.xlsx" and "legacy.xls"
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        CreateDocumentAttachmentWithExtension(SalesInvoiceHeader, 'sheet', 'xlsx', 'xlsx content');
        CreateDocumentAttachmentWithExtension(SalesInvoiceHeader, 'legacy', 'xls', 'xls content');

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Only "sheet.xlsx" is exported, with the Office Open XML spreadsheet MIME code
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, AdditionalReferencedDocumentTok), StrSubstNo(IncorrectValueErr, AdditionalReferencedDocumentTok));
        VerifyAdditionalReferencedDocument(TempXMLBuffer, 'sheet.xlsx', 'xlsx content', XLSXMimeCodeTok);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatExportsOdsButSkipsOtsAttachment()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        RecRef: RecordRef;
    begin
        // [SCENARIO] An .ods attachment is exported with the OpenDocument spreadsheet MIME code, an .ots template attachment is skipped
        Initialize();

        // [GIVEN] Posted sales invoice with the attachments "sheet.ods" and "template.ots"
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        RecRef.GetTable(SalesInvoiceHeader);
        CreateDocumentAttachment(RecRef, 'sheet.ods', 'ods content');
        CreateDocumentAttachment(RecRef, 'template.ots', 'ots content');

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Only "sheet.ods" is exported, with the OpenDocument spreadsheet MIME code
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, AdditionalReferencedDocumentTok), StrSubstNo(IncorrectValueErr, AdditionalReferencedDocumentTok));
        VerifyAdditionalReferencedDocument(TempXMLBuffer, 'sheet.ods', 'ods content', ODSMimeCodeTok);
    end;

    [Test]
    procedure DirectInsertSupplyChainTradeTransactionExportsDocumentAttachments()
    var
        FirstSalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempSalesInvoiceLine: Record "Sales Invoice Line" temporary;
        Currency: Record Currency;
        DirectExportZUGFeRDDocument: Codeunit "Export ZUGFeRD Document";
        TempBlob: Codeunit "Temp Blob";
        RootXMLNode: XmlElement;
        XmlOutStream: OutStream;
        AdditionalReferencedDocumentNodes: XmlNodeList;
        AdditionalReferencedDocumentNode: XmlNode;
        IssuerAssignedIDNode: XmlNode;
        LineAmount: Dictionary of [Decimal, Decimal];
        LineVATAmount: Dictionary of [Decimal, Decimal];
        LineAmounts: Dictionary of [Text, Decimal];
        LineDiscAmount: Dictionary of [Decimal, Decimal];
    begin
        // [SCENARIO] Building the trade transaction directly, without CreateXML, embeds the attachments of the passed posted sales invoice
        Initialize();

        // [GIVEN] Posted sales invoice "A" without attachments and posted sales invoice "B" with a CSV attachment
        FirstSalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        CreateCSVDocumentAttachment(SalesInvoiceHeader, 'direct.csv');

        // [GIVEN] A first export of "A" on the instance, which loads its setup
        TempBlob.CreateOutStream(XmlOutStream);
        DirectExportZUGFeRDDocument.CreateXML(FirstSalesInvoiceHeader, XmlOutStream);

        // [WHEN] The same instance builds the trade transaction for "B" by a direct InsertSupplyChainTradeTransaction call
        LineAmounts.Add(TempSalesInvoiceLine.FieldName(Amount), 0);
        LineAmounts.Add(TempSalesInvoiceLine.FieldName("Inv. Discount Amount"), 0);
        LineAmounts.Add(TempSalesInvoiceLine.FieldName("Amount Including VAT"), 0);
        RootXMLNode := XmlElement.Create('Root');
        DirectExportZUGFeRDDocument.InsertSupplyChainTradeTransaction(RootXMLNode, SalesInvoiceHeader, TempSalesInvoiceLine, '', Currency, LineAmount, LineVATAmount, LineAmounts, LineDiscAmount);

        // [THEN] The header trade agreement holds one AdditionalReferencedDocument for "direct.csv"
        RootXMLNode.SelectNodes('//*[local-name()="ApplicableHeaderTradeAgreement"]/*[local-name()="AdditionalReferencedDocument"]', AdditionalReferencedDocumentNodes);
        Assert.AreEqual(1, AdditionalReferencedDocumentNodes.Count(), StrSubstNo(IncorrectValueErr, 'AdditionalReferencedDocument'));
        AdditionalReferencedDocumentNodes.Get(1, AdditionalReferencedDocumentNode);
        AdditionalReferencedDocumentNode.SelectSingleNode('*[local-name()="IssuerAssignedID"]', IssuerAssignedIDNode);
        Assert.AreEqual('direct.csv', IssuerAssignedIDNode.AsXmlElement().InnerText(), StrSubstNo(IncorrectValueErr, 'IssuerAssignedID'));
    end;

    [Test]
    procedure ExportInvoiceFromShipmentsWithDifferentShipmentDatesExportsLineBillingPeriodPerShipment()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        FirstShipmentDate: Date;
        SecondShipmentDate: Date;
        Path: Text;
    begin
        // [SCENARIO 661589] An invoice consolidating two partial shipments of one order line exports each shipment's date as the line billing period (BG-26)
        Initialize();
        ResetSalesPostingNoSeriesDateUsage();

        // [GIVEN] Sales order line shipped partially on date D1 and the rest on date D2 after changing its "Shipment Date"
        // [GIVEN] Posted sales invoice created with Get Shipment Lines from both shipments
        FirstShipmentDate := WorkDate();
        SecondShipmentDate := CalcDate('<+5D>', WorkDate());
        SalesInvoiceHeader.Get(CreateAndPostInvoiceFromTwoShipmentsWithDifferentShipmentDates(FirstShipmentDate, SecondShipmentDate));

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The first invoice line has billing period D1 and the second invoice line has billing period D2
        Path := InvoiceLineTok + '/ram:SpecifiedLineTradeSettlement/ram:BillingSpecifiedPeriod/ram:StartDateTime/udt:DateTimeString';
        Assert.AreEqual(FormatDate(FirstShipmentDate), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(FormatDate(SecondShipmentDate), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportServiceInvoiceWithShipmentKeysOfSalesShipmentDoesNotExportSalesShipmentDate()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 661589] Service invoice lines are not looked up as sales shipment lines, even when their shipment keys match one
        Initialize();

        // [GIVEN] Posted service invoice whose line has "Shipment No." and "Shipment Line No." of an existing sales shipment line with a "Shipment Date"
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());
        LinkServiceInvoiceLineToSalesShipmentLineKeys(ServiceInvoiceHeader."No.");

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] No line billing period is exported from the unrelated sales shipment
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceLineTok + '/ram:SpecifiedLineTradeSettlement/ram:BillingSpecifiedPeriod');
    end;

    #endregion

    #region SalesCreditMemo
    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyHeaderData();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales cr. memo creates electronic document in ZUGFeRD format with header data from the document
        Initialize();

        // [GIVEN] Create and Post sales cr. memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created
        VerifyHeaderData(SalesCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDUsesTriggeringServiceWithSecondServicePresent()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 8414] On the non-invoice Sales Cr.Memo report-extension path the ZUGFeRD export threads the
        // triggering service through the ZUGFeRD Export Context: with a second (later-sorting) ZUGFeRD service
        // present the export uses the triggering service, not the one a FindLast lookup would resolve.
        Initialize();

        // [GIVEN] Create and Post Sales Credit Memo and a trailing ZUGFeRD service.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));
        CreateTrailingZUGFeRDService();

        // [WHEN] Export through the format, which sets the context with the triggering service.
        LibraryEDocDE.ClearCapturedEDocumentService();
        BindSubscription(LibraryEDocDE);
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);
        RemoveTrailingZUGFeRDServices();

        // [THEN] The document is produced and the Cr.Memo report extension pushed the triggering service
        // through the context, so the export used it rather than the trailing one from a FindLast lookup.
        VerifyHeaderData(SalesCrMemoHeader, TempXMLBuffer);
        Assert.AreEqual(EDocumentService.Code, LibraryEDocDE.GetCapturedEDocumentServiceCode(), 'Report extension must push the triggering service through the context on the Cr.Memo path');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatIncludesGTIN()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        GTIN: Code[14];
        Path: Text;
    begin
        // [SCENARIO] Exported ZUGFeRD credit-memo product identification contains the item's GTIN and GS1 scheme
        Initialize();
        GTIN := '4006381333931';

        // [GIVEN] A posted item credit memo where the item has a GTIN
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));
        SetItemGTIN(SalesCrMemoHeader, GTIN);

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Global product identification contains the GTIN with scheme 0160
        Path := '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedTradeProduct/ram:GlobalID';
        Assert.AreEqual(GTIN, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual('0160', GetNodeByPathWithError(TempXMLBuffer, Path + '/@schemeID'), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatIncludesProductIdentifiers()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        GTIN: Code[14];
        ItemReferenceNo: Code[50];
        Path: Text;
    begin
        // [SCENARIO] Exported ZUGFeRD credit memo keeps standard, seller, and buyer product identifiers separate
        Initialize();
        GTIN := '4006381333931';
        ItemReferenceNo := LibraryUtility.GenerateGUID();

        // [GIVEN] A posted item credit memo with a GTIN and buyer item reference
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithItemReference("Sales Document Type"::"Credit Memo", ItemReferenceNo));
        SetItemGTIN(SalesCrMemoHeader, GTIN);
        SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesCrMemoLine.FindFirst();

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Each product identifier is exported in its corresponding element
        Path := DocumentLineTok + '/ram:SpecifiedTradeProduct/ram:GlobalID';
        Assert.AreEqual(1, CountNodesByPath(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(GTIN, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual('0160', GetNodeByPathWithError(TempXMLBuffer, Path + '/@schemeID'), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentLineTok + '/ram:SpecifiedTradeProduct/ram:SellerAssignedID';
        Assert.AreEqual(SalesCrMemoLine."No.", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentLineTok + '/ram:SpecifiedTradeProduct/ram:BuyerAssignedID';
        Assert.AreEqual(ItemReferenceNo, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatOmitsGTINForNonItemLine()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        Path: Text;
    begin
        // [SCENARIO] Exported ZUGFeRD credit-memo product identification omits GTIN for a non-item line
        Initialize();

        // [GIVEN] A posted credit memo with a non-item line
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::"G/L Account", false));

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Global product identification does not exist
        Path := DocumentLineTok + '/ram:SpecifiedTradeProduct/ram:GlobalID';
        Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, Path), StrSubstNo(UnexpectedNodeErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyBuyerReferenceAsCustomerReference();
    var
        Customer: Record Customer;
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales cr. memo creates electronic document in ZUGFeRD format with customer reference
        Initialize();

        // [GIVEN] Create and Post sales cr. memo with Customer X, E-invoice routing no. = XY
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with buyer reference XY
        Customer.Get(SalesCrMemoHeader."Bill-to Customer No.");
        VerifyBuyerReference(Customer."E-Invoice Routing No.", TempXMLBuffer, '/rsm:CrossIndustryInvoice');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyBuyerReferenceAsYourReference();
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales cr. memo creates electronic document in ZUGFeRD format with your reference from the document
        Initialize();

        // [GIVEN] Create and Post sales cr. memo for customer without routing no.
        CreateSalesHeader(SalesHeader, "Sales Document Type"::"Credit Memo", CreateCustomerWithoutRoutingNo());
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        SalesCrMemoHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with buyer reference XX
        VerifyBuyerReference(SalesCrMemoHeader."Your Reference", TempXMLBuffer, '/rsm:CrossIndustryInvoice');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyCustomerGLN();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 646443] Customer GLN is exported for buyer and ship-to parties in ZUGFeRD credit memo format
        Initialize();

        // [GIVEN] Create and post a sales credit memo for a customer that uses GLN in electronic documents
        SalesCrMemoHeader.Get(CreateAndPostSalesCrMemoForCustomerWithGLN(CustomerGLN()));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Buyer and ship-to GlobalID contain the customer GLN with schemeID 0088
        VerifyGLNIdentifier(CustomerGLN(), TempXMLBuffer, BuyerGlobalIdTok);
        VerifyGLNIdentifier(CustomerGLN(), TempXMLBuffer, ShipToGlobalIdTok);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifySellerOrderReference();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Export posted sales cr. memo from return order creates electronic document in ZUGFeRD format with seller order reference
        Initialize();

        // [GIVEN] Create and Post Sales Cr. Memo from Sales Return Order
        SalesCrMemoHeader.Get(CreateAndPostSalesCrMemoFromReturnOrder());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with seller order reference
        VerifySellerOrderReference(SalesCrMemoHeader."Return Order No.", TempXMLBuffer, '/rsm:CrossIndustryInvoice');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatMandateBuyerReferenceAsYourReference();
    var
        SalesHeader: Record "Sales Header";
    begin
        // Mandate buyer reference as your reference when releasing sales credit memo for ZUGFeRD format
        Initialize();

        // [GIVEN] Set Buyer reference = your reference
        SetBuyerReferenceMandatory();

        // [GIVEN] Create Sales Credit Memo for customer without routing no.
        CreateSalesHeader(SalesHeader, "Sales Document Type"::"Credit Memo", CreateCustomerWithoutRoutingNo());
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);

        // [WHEN] Remove your reference
        SalesHeader.Validate("Your Reference", '');
        SalesHeader.Modify(false);

        // [THEN] Error message is shown when releasing the sales invoice
        asserterror CheckSalesHeader(SalesHeader);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifySellerDataApplicableHeaderTradeAgreement();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales cr. memo creates electronic document in ZUGFeRD format with company data as seller in applicable header trade agreement
        Initialize();

        // [GIVEN] Create and Post sales cr. memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with company data as seller in applicable header trade agreement
        VerifySellerData(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:SellerTradeParty');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatWithRespCenterVerifySellerDataApplicableHeaderTradeAgreement();
    var
        ResponsibilityCenter: Record "Responsibility Center";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Export posted sales cr. memo creates electronic document in ZUGFeRD format with responsibility center data as seller in applicable header trade agreement
        Initialize();

        // [GIVEN] Responsibility Center
        CreateResponsibilityCenter(ResponsibilityCenter);

        // [GIVEN] Create and Post sales cr. memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithRespCenter("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, ResponsibilityCenter.Code));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with responsibility data as seller in applicable header trade agreement
        VerifySellerData(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:SellerTradeParty', ResponsibilityCenter);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyBuyerDataApplicableHeaderTradeAgreement();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales cr. memo creates electronic document in ZUGFeRD format with customer data
        Initialize();

        // [GIVEN] Create and Post sales cr. memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with customer data
        VerifyBuyerData(SalesCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyPaymentMeans();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales cr. memo creates electronic document in ZUGFeRD format with bank informarion as payment means
        Initialize();

        // [GIVEN] Create and Post sales cr. memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with bank information as payment means
        VerifyPaymentMeans(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement', SalesCrMemoHeader."Currency Code");
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyBankAccountPaymentMeans();
    var
        BankAccount: Record "Bank Account";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        BankAccountIBAN: Code[50];
        BankAccountSWIFT: Code[20];
    begin
        // [SCENARIO 496414] Export posted sales credit memo uses Bank Account IBAN and SWIFT Code when Company Bank Account Code is specified
        Initialize();

        // [GIVEN] Create Bank Account with specific IBAN and SWIFT Code
        BankAccountIBAN := LibraryUtility.GenerateMOD97CompliantCode();
        BankAccountSWIFT := LibraryUtility.GenerateGUID();
        LibraryERM.CreateBankAccount(BankAccount);
        BankAccount.IBAN := BankAccountIBAN;
        BankAccount."SWIFT Code" := BankAccountSWIFT;
        BankAccount.Modify(true);

        // [GIVEN] Create and Post Sales Credit Memo with Bank Account Code
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithBankAccount("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, BankAccount."No."));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document uses Bank Account IBAN and SWIFT Code
        VerifyPaymentMeans(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement', BankAccountIBAN, BankAccountSWIFT);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyPaymentTerms();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales cr. memo creates electronic document in ZUGFeRD format with payment terms
        Initialize();

        // [GIVEN] Create and Post sales cr. memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with payment terms
        VerifyPaymentTerms(SalesCrMemoHeader."Payment Terms Code", SalesCrMemoHeader."Due Date", TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradePaymentTerms');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyDueDate();
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Export "Due Date" when no "Payment Terms" are defined for the customer, ensuring a valid ZUGFeRD format.
        Initialize();

        // [GIVEN] Create and Post Credit Memo without Payment Terms.
        SalesHeader.Get("Sales Document Type"::"Credit Memo", CreateSalesDocumentWithLine("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));
        SalesHeader."Payment Terms Code" := '';
        SalesHeader.Modify();
        SalesCrMemoHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with due date
        VerifyDueDate(SalesCrMemoHeader."Due Date", TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradePaymentTerms');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyTaxTotal();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales cr. memo creates electronic document in ZUGFeRD format with different tax totals
        Initialize();

        // [GIVEN] Create and Post sales cr. memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with different tax totals
        VerifyTaxTotals(SalesCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyLegalMonetaryTotal();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales cr. memo creates electronic document in ZUGFeRD format with document totals
        Initialize();

        // [GIVEN] Create and Post sales cr. memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with document totals
        VerifyLegalMonetaryTotal(SalesCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyLegalMonetaryTotalWithMultipleLines();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Export posted sales cr. memo with multiple lines creates ZUGFeRD document where LineTotalAmount equals the sum of all line amounts (BR-CO-10)
        Initialize();

        // [GIVEN] Create and Post Sales Cr. Memo with two lines.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithTwoLines("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] LineTotalAmount reflects the sum of all cr. memo lines, not just the last line
        VerifyLegalMonetaryTotal(SalesCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyCrMemoLine();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 556034] Export posted sales cr. memo creates electronic document in ZUGFeRD format with 2 cr.memo lines
        Initialize();

        // [GIVEN] Create and Post sales cr. memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithTwoLines("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with 2 cr.memo lines
        VerifyCrMemoLine(SalesCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyVATEXCodeAndExemptionReason();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        TradeTaxTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax', Locked = true;
        Path: Text;
    begin
        // [SCENARIO] Export posted sales cr. memo creates electronic document in ZUGFeRD format with VATEX code and exemption reason from VAT Clause
        Initialize();

        // [GIVEN] Create and Post Sales Credit Memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [GIVEN] VAT Clause with VATEX Code 'VATEX-EU-O' and Description 'Not subject to VAT' linked to the VAT Posting Setup
        SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesCrMemoLine.FindFirst();
        CreateVATClauseWithVATEXCode(SalesCrMemoLine."VAT Bus. Posting Group", SalesCrMemoLine."VAT Prod. Posting Group");

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] ExemptionReasonCode and ExemptionReason are exported with correct values
        Path := TradeTaxTok + '/ram:ExemptionReasonCode';
        Assert.AreEqual('VATEX-EU-O', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := TradeTaxTok + '/ram:ExemptionReason';
        Assert.AreEqual('Not subject to VAT', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyGlobalID()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        GTIN: Code[14];
        Path: Text;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 622248] Export posted sales cr. memo verifies GlobalID contains GTIN when set
        Initialize();
        GTIN := '4006381333931';

        // [GIVEN] Create and Post Sales Cr. Memo with GTIN
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));
        SetItemGTIN(SalesCrMemoHeader, GTIN);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] GlobalID element exists with the GTIN value
        Path := DocumentLineTok + '/ram:SpecifiedTradeProduct/ram:GlobalID';
        Assert.AreEqual(GTIN, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatNoGlobalIDWhenEmpty()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        Path: Text;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 622248] Export posted sales cr. memo does not export GlobalID when GTIN is empty
        Initialize();

        // [GIVEN] Create and Post Sales Cr. Memo without GTIN
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] GlobalID element does not exist
        Path := DocumentLineTok + '/ram:SpecifiedTradeProduct/ram:GlobalID';
        Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, Path), StrSubstNo(UnexpectedNodeErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyCompanyIBANInPaymentMeans();
    var
        Customer: Record Customer;
        CustomerBankAccount: Record "Customer Bank Account";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        CustomerIBAN: Text[50];
        Path: Text;
    begin
        // [SCENARIO] Export posted sales cr. memo uses the company IBAN (not the customer's) in PayeePartyCreditorFinancialAccount
        Initialize();

        // [GIVEN] Create customer with a bank account that has a specific IBAN
        CustomerIBAN := LibraryUtility.GenerateMOD97CompliantCode();
        Customer.Get(CreateCustomer());
        LibrarySales.CreateCustomerBankAccount(CustomerBankAccount, Customer."No.");
        CustomerBankAccount.IBAN := CustomerIBAN;
        CustomerBankAccount.Modify(true);
        Customer.Validate("Preferred Bank Account Code", CustomerBankAccount.Code);
        Customer.Modify(true);

        // [GIVEN] Create and Post sales cr. memo for that customer
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentForCustomer("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, Customer."No."));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Payment means contains the company IBAN, not the customer's
        Path := '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeSettlementPaymentMeans/ram:PayeePartyCreditorFinancialAccount/ram:IBANID';
        Assert.AreEqual(GetIBAN(CompanyInformation.IBAN), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatWithoutShipToAddress()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesHeader: Record "Sales Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 9815] A sales credit memo without a deliver-to address is released, posted and exported in ZUGFeRD format without ShipToTradeParty
        Initialize();

        // [GIVEN] Sales Credit Memo without ship-to name, ship-to address and "Shipment Date", for a customer that does not use GLN
        SalesHeader.Get("Sales Document Type"::"Credit Memo", CreateSalesDocumentWithLine("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));
        ClearShipToAddress(SalesHeader);
        SalesHeader."Shipment Date" := 0D;
        SalesHeader.Modify(false);

        // [WHEN] Check the Sales Credit Memo for release, post it and export ZUGFeRD Electronic Document
        CheckSalesHeader(SalesHeader);
        ResetSalesPostingNoSeriesDateUsage();
        SalesCrMemoHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The empty ApplicableHeaderTradeDelivery is exported without ShipToTradeParty and ActualDeliverySupplyChainEvent; the header data is still exported
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, ApplicableHeaderTradeDeliveryTok), StrSubstNo(IncorrectValueErr, ApplicableHeaderTradeDeliveryTok));
        VerifyNodeDoesNotExist(TempXMLBuffer, ShipToTradePartyTok);
        VerifyNodeDoesNotExist(TempXMLBuffer, ApplicableHeaderTradeDeliveryTok + '/ram:ActualDeliverySupplyChainEvent');
        VerifyHeaderData(SalesCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyShipToAddress();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        ShipToAddress: Record "Ship-to Address";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 12458] Export posted sales cr. memo uses the Ship-to name and address, not the Sell-to address, for ShipToTradeParty
        Initialize();

        // [GIVEN] Ship-to Address whose name, address, post code, city and country differ from the Sell-to address
        // [GIVEN] Create and post Sales Cr. Memo with that Ship-to Code
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithShipToCode("Sales Document Type"::"Credit Memo", ShipToAddress));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] ShipToTradeParty contains the Ship-to name and address
        VerifyShipToData(ShipToAddress, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyDocumentAttachments()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        CSVText: Text;
    begin
        // [SCENARIO] Export posted sales cr. memo in ZUGFeRD format embeds the document attachments as additional supporting documents
        Initialize();

        // [GIVEN] Posted sales cr. memo with a CSV document attachment
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));
        CSVText := CreateCSVDocumentAttachment(SalesCrMemoHeader, 'attachment.csv');

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The attachment is exported as AdditionalReferencedDocument
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, AdditionalReferencedDocumentTok), StrSubstNo(IncorrectValueErr, AdditionalReferencedDocumentTok));
        VerifyAdditionalReferencedDocument(TempXMLBuffer, 'attachment.csv', CSVText);
    end;

    #endregion

    #region ServiceInvoice
    [Test]
    procedure ExportPostedServiceInvoiceInZUGFeRDFormatVerifyHeaderData();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in ZUGFeRD format with header data from the document
        Initialize();

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created
        VerifyHeaderData(ServiceInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInZUGFeRDFormatVerifyBuyerReferenceAsCustomerReference();
    var
        Customer: Record Customer;
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in ZUGFeRD format with customer reference
        Initialize();

        // [GIVEN] Create and Post Service Invoice with Customer X, E-invoice routing no. = XY
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with buyer reference XY
        Customer.Get(ServiceInvoiceHeader."Customer No.");
        VerifyBuyerReference(Customer."E-Invoice Routing No.", TempXMLBuffer, '/rsm:CrossIndustryInvoice');
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInZUGFeRDFormatVerifyBuyerReferenceAsYourReference();
    var
        ServiceHeader: Record "Service Header";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in ZUGFeRD format with your reference from the document
        Initialize();

        // [GIVEN] Create and Post Service Invoice for customer without routing no.
        CreateServiceHeader(ServiceHeader, CreateCustomerWithoutRoutingNo());
        CreateServiceLine(ServiceHeader);
        ServiceInvoiceHeader.Get(PostServiceDocument(ServiceHeader));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with buyer reference XX
        VerifyBuyerReference(ServiceInvoiceHeader."Your Reference", TempXMLBuffer, '/rsm:CrossIndustryInvoice');
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInZUGFeRDFormatMandateBuyerReferenceAsYourReference();
    var
        ServiceHeader: Record "Service Header";
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Mandate buyer reference as your reference when releasing service invoice for ZUGFeRD format
        Initialize();

        // [GIVEN] Set Buyer reference = your reference
        SetBuyerReferenceMandatory();

        // [GIVEN] Create Service Invoice for customer without routing no.
        CreateServiceHeader(ServiceHeader, CreateCustomerWithoutRoutingNo());
        CreateServiceLine(ServiceHeader);

        // [WHEN] Remove your reference
        ServiceHeader.Validate("Your Reference", '');
        ServiceHeader.Modify(false);

        // [THEN] Error message is shown when releasing the service invoice
        asserterror CheckServiceHeader(ServiceHeader);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInZUGFeRDFormatVerifySellerDataApplicableHeaderTradeAgreement();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in ZUGFeRD format with company data as seller in applicable header trade agreement
        Initialize();

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with company data as seller in applicable header trade agreement
        VerifySellerData(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:SellerTradeParty');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure ExportPostedServiceInvoiceInZUGFeRDFormatWithRespCenterVerifySellerDataApplicableHeaderTradeAgreement();
    var
        ResponsibilityCenter: Record "Responsibility Center";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in ZUGFeRD format with responsibility center data as seller in applicable header trade agreement
        Initialize();

        // [GIVEN] Responsibility Center
        CreateResponsibilityCenter(ResponsibilityCenter);

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocumentWithRespCenter(ResponsibilityCenter.Code));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with responsibility data as seller in applicable header trade agreement
        VerifySellerData(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:SellerTradeParty', ResponsibilityCenter);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInZUGFeRDFormatVerifyBuyerDataApplicableHeaderTradeAgreement();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in ZUGFeRD format with customer data
        Initialize();

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with customer data
        VerifyBuyerData(ServiceInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInZUGFeRDFormatVerifyPaymentMeans();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in ZUGFeRD format with bank information as payment means
        Initialize();

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with bank informarion as payment means
        VerifyPaymentMeans(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement', ServiceInvoiceHeader."Currency Code");
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInZUGFeRDFormatPassesServiceHeaderToPaymentMeansEvent();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] OnInsertPaymentMethodOnBeforeAddToRoot carries the posted service invoice, not the sales invoice header it is transferred to for the export
        Initialize();

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export ZUGFeRD Electronic Document.
        BindSubscription(LibraryEDocDE);
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);

        // [THEN] The payment means event carried the posted service invoice
        Assert.AreEqual(ServiceInvoiceHeader.RecordId(), LibraryEDocDE.GetCapturedPaymentMeansHeaderRecordId(), 'The payment means event should carry the posted service invoice');
    end;

    [Test]
    procedure ReusedInstanceDirectCallPassesGivenHeaderToPaymentMeansEvent();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempSalesInvoiceLine: Record "Sales Invoice Line" temporary;
        Currency: Record Currency;
        ReusedExportZUGFeRDDocument: Codeunit "Export ZUGFeRD Document";
        TempBlob: Codeunit "Temp Blob";
        RootXMLNode: XmlElement;
        XmlOutStream: OutStream;
        LineAmount: Dictionary of [Decimal, Decimal];
        LineVATAmount: Dictionary of [Decimal, Decimal];
        LineAmounts: Dictionary of [Text, Decimal];
        LineDiscAmount: Dictionary of [Decimal, Decimal];
    begin
        // [SCENARIO] A reused Export ZUGFeRD Document instance must not carry the source document of an earlier
        // CreateXML into a later direct InsertSupplyChainTradeTransaction call: the payment means event gets the header passed to that call.
        Initialize();

        // [GIVEN] A posted service invoice and a posted sales invoice
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [GIVEN] A first export of the service invoice on this instance
        TempBlob.CreateOutStream(XmlOutStream);
        ReusedExportZUGFeRDDocument.CreateXML(ServiceInvoiceHeader, XmlOutStream);

        // [WHEN] The same instance builds the trade transaction for the sales invoice directly, without CreateXML
        LineAmounts.Add(TempSalesInvoiceLine.FieldName(Amount), 0);
        LineAmounts.Add(TempSalesInvoiceLine.FieldName("Inv. Discount Amount"), 0);
        LineAmounts.Add(TempSalesInvoiceLine.FieldName("Amount Including VAT"), 0);
        RootXMLNode := XmlElement.Create('Root');
        BindSubscription(LibraryEDocDE);
        ReusedExportZUGFeRDDocument.InsertSupplyChainTradeTransaction(RootXMLNode, SalesInvoiceHeader, TempSalesInvoiceLine, '', Currency, LineAmount, LineVATAmount, LineAmounts, LineDiscAmount);
        UnbindSubscription(LibraryEDocDE);

        // [THEN] The payment means event carried the sales invoice passed to the direct call, not the earlier service invoice
        Assert.AreEqual(SalesInvoiceHeader.RecordId(), LibraryEDocDE.GetCapturedPaymentMeansHeaderRecordId(), 'A direct call on a reused instance should pass its own header to the payment means event');
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInZUGFeRDFormatVerifyDirectDebitPaymentMeans();
    var
        SEPADirectDebitMandate: Record "SEPA Direct Debit Mandate";
        CustomerBankAccount: Record "Customer Bank Account";
        BankAccount: Record "Bank Account";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        CompanyBankAccountCode: Code[20];
    begin
        // [SCENARIO] Export posted service invoice with SEPA direct debit payment means exports the customer's mandate account as payer, the mandate reference and creditor identifier, and no credit transfer account
        Initialize();

        // [GIVEN] Create and Post Service Invoice with a Payment Method for SEPA direct debit (59), a Direct Debit Mandate, and a company Bank Account with a Creditor No.
        ServiceInvoiceHeader.Get(CreateAndPostServiceInvoiceWithDirectDebit(SEPADirectDebitMandate, CustomerBankAccount, CompanyBankAccountCode));
        BankAccount.Get(CompanyBankAccountCode);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] Settlement contains the mandate reference (BT-89), creditor identifier (BT-90) and customer account as payer (BT-91), but no payee account (BR-DE-25-b)
        VerifyDirectDebitPaymentMeans(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement', SEPADirectDebitMandate.ID, BankAccount, CustomerBankAccount.IBAN);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInZUGFeRDFormatVerifyPaymentTerms();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in ZUGFeRD format with payment terms
        Initialize();

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with payment terms
        VerifyPaymentTerms(ServiceInvoiceHeader."Payment Terms Code", ServiceInvoiceHeader."Due Date", TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradePaymentTerms');
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInZUGFeRDFormatVerifyTaxTotal();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in ZUGFeRD format with different tax totals
        Initialize();

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with different tax totals
        VerifyTaxTotals(ServiceInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInZUGFeRDFormatVerifyLegalMonetaryTotal();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in ZUGFeRD format with document totals
        Initialize();

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with document totals
        VerifyLegalMonetaryTotal(ServiceInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInZUGFeRDFormatVerifyInvoiceLine();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in ZUGFeRD format with 2 invoice lines
        Initialize();

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocumentWithTwoLines());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with 2 invoice lines
        VerifyServiceInvoiceLine(ServiceInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInZUGFeRDFormatVerifyShipToAddress();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        ShipToAddress: Record "Ship-to Address";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 12458] Export posted service invoice uses the Ship-to name and address, not the customer address, for ShipToTradeParty
        Initialize();

        // [GIVEN] Ship-to Address whose name, address, post code, city and country differ from the customer address
        // [GIVEN] Create and post Service Invoice with that Ship-to Code
        ServiceInvoiceHeader.Get(CreateAndPostServiceInvoiceWithShipToCode(ShipToAddress));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] ShipToTradeParty contains the Ship-to name and address
        VerifyShipToData(ShipToAddress, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInZUGFeRDFormatWithoutShipToAddressOmitsShipToTradeParty()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 9815] A service invoice without a deliver-to address and without a shipment date exports neither ShipToTradeParty nor ActualDeliverySupplyChainEvent
        Initialize();

        // [GIVEN] Posted Service Invoice without ship-to name and address, for a customer that does not use GLN
        ResetServicePostingNoSeriesDateUsage();
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());
        ClearShipToAddress(ServiceInvoiceHeader);
        ServiceInvoiceHeader.Modify(false);

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] The empty ApplicableHeaderTradeDelivery is exported without ShipToTradeParty and ActualDeliverySupplyChainEvent; the header data is still exported
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, ApplicableHeaderTradeDeliveryTok), StrSubstNo(IncorrectValueErr, ApplicableHeaderTradeDeliveryTok));
        VerifyNodeDoesNotExist(TempXMLBuffer, ShipToTradePartyTok);
        VerifyNodeDoesNotExist(TempXMLBuffer, ApplicableHeaderTradeDeliveryTok + '/ram:ActualDeliverySupplyChainEvent');
        VerifyHeaderData(ServiceInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInZUGFeRDFormatVerifyDocumentAttachments()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        CSVText: Text;
    begin
        // [SCENARIO] Export posted service invoice in ZUGFeRD format embeds the document attachments as additional supporting documents
        Initialize();

        // [GIVEN] Posted service invoice with a CSV document attachment
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());
        CSVText := CreateCSVDocumentAttachment(ServiceInvoiceHeader, 'attachment.csv');

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] The attachment is exported as AdditionalReferencedDocument
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, AdditionalReferencedDocumentTok), StrSubstNo(IncorrectValueErr, AdditionalReferencedDocumentTok));
        VerifyAdditionalReferencedDocument(TempXMLBuffer, 'attachment.csv', CSVText);
    end;
    #endregion

    #region ServiceCreditMemo
    [Test]
    procedure ExportPostedServiceCrMemoInZUGFeRDFormatVerifyHeaderData();
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in ZUGFeRD format with header data from the document
        Initialize();

        // [GIVEN] Create and Post service cr. memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created
        VerifyHeaderData(ServiceCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInZUGFeRDFormatVerifyBuyerReferenceAsCustomerReference();
    var
        Customer: Record Customer;
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in ZUGFeRD format with customer reference
        Initialize();

        // [GIVEN] Create and Post service cr. memo with Customer X, E-invoice routing no. = XY
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with buyer reference XY
        Customer.Get(ServiceCrMemoHeader."Customer No.");
        VerifyBuyerReference(Customer."E-Invoice Routing No.", TempXMLBuffer, '/rsm:CrossIndustryInvoice');
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInZUGFeRDFormatVerifyBuyerReferenceAsYourReference();
    var
        ServiceHeader: Record "Service Header";
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in ZUGFeRD format with your reference from the document
        Initialize();

        // [GIVEN] Create and Post service cr. memo for customer without routing no.
        CreateServiceCrMemoHeader(ServiceHeader, CreateCustomerWithoutRoutingNo());
        CreateServiceLine(ServiceHeader);
        ServiceCrMemoHeader.Get(PostServiceCrMemoDocument(ServiceHeader));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with buyer reference XX
        VerifyBuyerReference(ServiceCrMemoHeader."Your Reference", TempXMLBuffer, '/rsm:CrossIndustryInvoice');
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInZUGFeRDFormatMandateBuyerReferenceAsYourReference();
    var
        ServiceHeader: Record "Service Header";
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Mandate buyer reference as your reference when releasing service credit memo for ZUGFeRD format
        Initialize();

        // [GIVEN] Set Buyer reference = your reference
        SetBuyerReferenceMandatory();

        // [GIVEN] Create Service Credit Memo for customer without routing no.
        CreateServiceCrMemoHeader(ServiceHeader, CreateCustomerWithoutRoutingNo());
        CreateServiceLine(ServiceHeader);

        // [WHEN] Remove your reference
        ServiceHeader.Validate("Your Reference", '');
        ServiceHeader.Modify(false);

        // [THEN] Error message is shown when releasing the service credit memo
        asserterror CheckServiceHeader(ServiceHeader);
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInZUGFeRDFormatVerifySellerDataApplicableHeaderTradeAgreement();
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in ZUGFeRD format with company data as seller in applicable header trade agreement
        Initialize();

        // [GIVEN] Create and Post service cr. memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with company data as seller in applicable header trade agreement
        VerifySellerData(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:SellerTradeParty');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure ExportPostedServiceCrMemoInZUGFeRDFormatWithRespCenterVerifySellerDataApplicableHeaderTradeAgreement();
    var
        ResponsibilityCenter: Record "Responsibility Center";
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in ZUGFeRD format with responsibility center data as seller in applicable header trade agreement
        Initialize();

        // [GIVEN] Responsibility Center
        CreateResponsibilityCenter(ResponsibilityCenter);

        // [GIVEN] Create and Post service cr. memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocumentWithRespCenter(ResponsibilityCenter.Code));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with responsibility data as seller in applicable header trade agreement
        VerifySellerData(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:SellerTradeParty', ResponsibilityCenter);
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInZUGFeRDFormatVerifyBuyerDataApplicableHeaderTradeAgreement();
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in ZUGFeRD format with customer data
        Initialize();

        // [GIVEN] Create and Post service cr. memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with customer data
        VerifyBuyerData(ServiceCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInZUGFeRDFormatVerifyPaymentMeans();
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in ZUGFeRD format with bank information as payment means
        Initialize();

        // [GIVEN] Create and Post service cr. memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with bank informarion as payment means
        VerifyPaymentMeans(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement', ServiceCrMemoHeader."Currency Code");
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInZUGFeRDFormatPassesServiceHeaderToPaymentMeansEvent();
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] OnInsertPaymentMethodOnBeforeAddToRoot carries the posted service cr. memo, not the sales cr. memo header it is transferred to for the export
        Initialize();

        // [GIVEN] Create and Post service cr. memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export ZUGFeRD Electronic Document.
        BindSubscription(LibraryEDocDE);
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);

        // [THEN] The payment means event carried the posted service cr. memo
        Assert.AreEqual(ServiceCrMemoHeader.RecordId(), LibraryEDocDE.GetCapturedPaymentMeansHeaderRecordId(), 'The payment means event should carry the posted service cr. memo');
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInZUGFeRDFormatVerifyPaymentTerms();
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in ZUGFeRD format with payment terms
        Initialize();

        // [GIVEN] Create and Post service cr. memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with payment terms
        VerifyPaymentTerms(ServiceCrMemoHeader."Payment Terms Code", ServiceCrMemoHeader."Due Date", TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradePaymentTerms');
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInZUGFeRDFormatVerifyTaxTotal();
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in ZUGFeRD format with different tax totals
        Initialize();

        // [GIVEN] Create and Post service cr. memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with different tax totals
        VerifyTaxTotals(ServiceCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInZUGFeRDFormatVerifyLegalMonetaryTotal();
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in ZUGFeRD format with document totals
        Initialize();

        // [GIVEN] Create and Post service cr. memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with document totals
        VerifyLegalMonetaryTotal(ServiceCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInZUGFeRDFormatVerifyCrMemoLine();
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in ZUGFeRD format with 2 cr.memo lines
        Initialize();

        // [GIVEN] Create and Post service cr. memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocumentWithTwoLines());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with 2 cr.memo lines
        VerifyServiceCrMemoLine(ServiceCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInZUGFeRDFormatVerifyShipToAddress();
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        ShipToAddress: Record "Ship-to Address";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 12458] Export posted service cr. memo uses the Ship-to name and address, not the customer address, for ShipToTradeParty
        Initialize();

        // [GIVEN] Ship-to Address whose name, address, post code, city and country differ from the customer address
        // [GIVEN] Create and post Service Cr. Memo with that Ship-to Code
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoWithShipToCode(ShipToAddress));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] ShipToTradeParty contains the Ship-to name and address
        VerifyShipToData(ShipToAddress, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInZUGFeRDFormatVerifyDocumentAttachments()
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        CSVText: Text;
    begin
        // [SCENARIO] Export posted service cr. memo in ZUGFeRD format embeds the document attachments as additional supporting documents
        Initialize();

        // [GIVEN] Posted service cr. memo with a CSV document attachment
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());
        CSVText := CreateCSVDocumentAttachment(ServiceCrMemoHeader, 'attachment.csv');

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] The attachment is exported as AdditionalReferencedDocument
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, AdditionalReferencedDocumentTok), StrSubstNo(IncorrectValueErr, AdditionalReferencedDocumentTok));
        VerifyAdditionalReferencedDocument(TempXMLBuffer, 'attachment.csv', CSVText);
    end;
    #endregion
    #region InvoiceDiscount

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyInvoiceWithInvoiceDiscounts();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 575895] Export posted sales invoice creates electronic document in ZUGFeRD format with 2 invoice lines and invoice discount
        Initialize();

        // [GIVEN] Create and Post Sales Invoice with invoice discount
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithTwoLines("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, true));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with 2 invoice lines and invoice discount
        VerifyInvoiceWithInvDiscount(SalesInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyInvoiceWithInvoiceDiscountsAndLineDiscount();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 575895] Export posted sales invoice creates electronic document in ZUGFeRD format with 2 invoice lines with discount and invoice discount
        Initialize();

        // [GIVEN] Create and Post Sales Invoice with invoice discount and line discount on one line
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithTwoLinesLineDiscount("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, true));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with 2 invoice lines with line discount and invoice discount
        VerifyInvoiceWithInvDiscount(SalesInvoiceHeader, TempXMLBuffer);
        VerifyInvoiceLineWithDiscount(SalesInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyCrMemoWithInvoiceDiscounts();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 575895] Export posted sales cr. memo creates electronic document in ZUGFeRD format with 2 lines and invoice discount
        Initialize();

        // [GIVEN] Create and Post Sales Invoice with invoice discount
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithTwoLines("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, true));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with 2 lines and invoice discount
        VerifyCrMemoWithInvDiscount(SalesCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyCrMemoWithInvoiceDiscountsAndLineDiscount();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 575895] Export posted sales cr.memo creates electronic document in ZUGFeRD format with 2 cr.memo lines with discount and invoice discount
        Initialize();

        // [GIVEN] Create and Post Sales Cr. Memo with invoice discount and line discount on one line
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithTwoLinesLineDiscount("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, true));

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] ZUGFeRD Electronic Document is created with 2 lines with line discount and invoice discount
        VerifyCrMemoWithInvDiscount(SalesCrMemoHeader, TempXMLBuffer);
        VerifyCrMemoLineWithDiscounts(SalesCrMemoHeader, TempXMLBuffer);
    end;
    #endregion
    #region PurchaseInvoice
    [Test]
    procedure ReleasePurchaseInvoiceInZUGFeRDFormat();
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        // [SCENARIO] Release purchase invoice regardless if ZUGFeRD format is setup with customer reference
        Initialize();

        // [GIVEN] Set Buyer reference = customer reference
        SetBuyerReferenceMandatory();

        // [WHEN] Create and release Purchase Invoice
        CreatePurchDocument(PurchaseHeader, "Purchase Document Type"::Invoice);
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);

        // [THEN] No error occurs
    end;
    #endregion

    #region PurchaseCreditMemo
    [Test]
    procedure ReleasePurchaseCreditMemoInZUGFeRDFormat();
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        // [SCENARIO] Release purchase credit memo regardless if ZUGFeRD format is setup with customer reference
        Initialize();

        // [GIVEN] Set Buyer reference = customer reference
        SetBuyerReferenceMandatory();

        // [WHEN] Create and release Purchase credit Memo
        CreatePurchDocument(PurchaseHeader, "Purchase Document Type"::"Credit Memo");
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);

        // [THEN] No error occurs
    end;
    #endregion

    #region SellerContact
    [Test]
    procedure CheckSalesInvoiceInZUGFeRDFormatSalespersonWithoutPhoneNo();
    var
        SalespersonPurchaser: Record "Salesperson/Purchaser";
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO 8416] Posting is blocked when the assigned salesperson has no Phone No., because the seller contact (BG-6) cannot be supplied.
        Initialize();

        // [GIVEN] Salesperson with Name and E-Mail but without Phone No.
        CreateSalespersonWithContactInfo(SalespersonPurchaser);
        SalespersonPurchaser."Phone No." := '';
        SalespersonPurchaser.Modify();

        // [GIVEN] Sales Invoice with that salesperson
        CreateSalesInvoiceWithSalesperson(SalesHeader, SalespersonPurchaser.Code);

        // [WHEN] Check the document
        asserterror CheckSalesHeader(SalesHeader);

        // [THEN] The error names the Phone No. field and the Salesperson/Purchaser as the source
        Assert.ExpectedError(StrSubstNo('%1 %2', SalespersonPurchaser.FieldCaption("Phone No."), SellerContactReasonErr));
    end;

    [Test]
    procedure CheckSalesInvoiceInZUGFeRDFormatNoSalespersonCompanyInfoWithoutContactPerson();
    var
        CompanyInfo: Record "Company Information";
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO 8416] Posting is blocked when no salesperson is assigned and Company Information has no Contact Person.
        Initialize();

        // [GIVEN] Company Information without Contact Person
        SetCompleteCompanyInfoContact();
        CompanyInfo.Get();
        CompanyInfo."Contact Person" := '';
        CompanyInfo.Modify();

        // [GIVEN] Sales Invoice without a salesperson
        CreateSalesInvoiceWithSalesperson(SalesHeader, '');

        // [WHEN] Check the document
        asserterror CheckSalesHeader(SalesHeader);

        // [THEN] The error names the Contact Person field and Company Information as the source
        Assert.ExpectedError(StrSubstNo('%1 %2', CompanyInfo.FieldCaption("Contact Person"), SellerContactReasonErr));

        SetCompleteCompanyInfoContact();
    end;

    [Test]
    procedure CheckSalesInvoiceInZUGFeRDFormatSalespersonWithCompleteContact();
    var
        CompanyInfo: Record "Company Information";
        SalespersonPurchaser: Record "Salesperson/Purchaser";
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO 8416] A complete salesperson supplies the seller contact (BG-6) even when Company Information is incomplete.
        Initialize();

        // [GIVEN] Company Information without Contact Person and without Phone No.
        SetCompleteCompanyInfoContact();
        CompanyInfo.Get();
        CompanyInfo."Contact Person" := '';
        CompanyInfo."Phone No." := '';
        CompanyInfo.Modify();

        // [GIVEN] Salesperson with Name, Phone No. and E-Mail
        CreateSalespersonWithContactInfo(SalespersonPurchaser);

        // [GIVEN] Sales Invoice with that salesperson
        CreateSalesInvoiceWithSalesperson(SalesHeader, SalespersonPurchaser.Code);

        // [WHEN/THEN] Check does not throw an error
        CheckSalesHeader(SalesHeader);

        SetCompleteCompanyInfoContact();
    end;

    [Test]
    procedure CheckServiceInvoiceInZUGFeRDFormatNoSalespersonCompanyInfoWithoutPhoneNo();
    var
        CompanyInfo: Record "Company Information";
        ServiceHeader: Record "Service Header";
    begin
        // [SCENARIO 8416] The seller contact check also applies to service documents.
        Initialize();

        // [GIVEN] Company Information without Phone No.
        SetCompleteCompanyInfoContact();
        CompanyInfo.Get();
        CompanyInfo."Phone No." := '';
        CompanyInfo.Modify();

        // [GIVEN] Service Invoice without a salesperson
        ServiceHeader.Get(ServiceHeader."Document Type"::Invoice, CreateServiceDocumentWithLine());

        // [WHEN] Check the document
        asserterror CheckServiceHeader(ServiceHeader);

        // [THEN] The error names the Phone No. field and Company Information as the source
        Assert.ExpectedError(StrSubstNo('%1 %2', CompanyInfo.FieldCaption("Phone No."), SellerContactReasonErr));

        SetCompleteCompanyInfoContact();
    end;

    [Test]
    procedure CheckSalesInvoiceInZUGFeRDFormatSalespersonWithoutName();
    var
        SalespersonPurchaser: Record "Salesperson/Purchaser";
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO 8416] Posting is blocked when the assigned salesperson has no Name, because the seller contact (BG-6) cannot be supplied.
        Initialize();

        // [GIVEN] Salesperson with Phone No. and E-Mail but without Name
        CreateSalespersonWithContactInfo(SalespersonPurchaser);
        SalespersonPurchaser.Name := '';
        SalespersonPurchaser.Modify();

        // [GIVEN] Sales Invoice with that salesperson
        CreateSalesInvoiceWithSalesperson(SalesHeader, SalespersonPurchaser.Code);

        // [WHEN] Check the document
        asserterror CheckSalesHeader(SalesHeader);

        // [THEN] The error names the Name field and the Salesperson/Purchaser as the source
        Assert.ExpectedError(StrSubstNo('%1 %2', SalespersonPurchaser.FieldCaption(Name), SellerContactReasonErr));
    end;

    [Test]
    procedure CheckSalesInvoiceInZUGFeRDFormatSalespersonWithoutEmail();
    var
        SalespersonPurchaser: Record "Salesperson/Purchaser";
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO 8416] Posting is blocked when the assigned salesperson has no E-Mail.
        Initialize();

        // [GIVEN] Salesperson with Name and Phone No. but without E-Mail
        CreateSalespersonWithContactInfo(SalespersonPurchaser);
        SalespersonPurchaser."E-Mail" := '';
        SalespersonPurchaser.Modify();

        // [GIVEN] Sales Invoice with that salesperson
        CreateSalesInvoiceWithSalesperson(SalesHeader, SalespersonPurchaser.Code);

        // [WHEN] Check the document
        asserterror CheckSalesHeader(SalesHeader);

        // [THEN] The error names the E-Mail field and the Salesperson/Purchaser as the source
        Assert.ExpectedError(StrSubstNo('%1 %2', SalespersonPurchaser.FieldCaption("E-Mail"), SellerContactReasonErr));
    end;

    [Test]
    procedure CheckSalesInvoiceInZUGFeRDFormatNoSalespersonCompanyInfoWithoutPhoneNo();
    var
        CompanyInfo: Record "Company Information";
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO 8416] Posting is blocked when no salesperson is assigned and Company Information has no Phone No.
        Initialize();

        // [GIVEN] Company Information without Phone No.
        SetCompleteCompanyInfoContact();
        CompanyInfo.Get();
        CompanyInfo."Phone No." := '';
        CompanyInfo.Modify();

        // [GIVEN] Sales Invoice without a salesperson
        CreateSalesInvoiceWithSalesperson(SalesHeader, '');

        // [WHEN] Check the document
        asserterror CheckSalesHeader(SalesHeader);

        // [THEN] The error names the Phone No. field and Company Information as the source
        Assert.ExpectedError(StrSubstNo('%1 %2', CompanyInfo.FieldCaption("Phone No."), SellerContactReasonErr));

        SetCompleteCompanyInfoContact();
    end;

    [Test]
    procedure CheckSalesInvoiceInZUGFeRDFormatCompanyInfoWithoutEmail();
    var
        CompanyInfo: Record "Company Information";
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO 8416] Posting is blocked when Company Information has no E-Mail, because it supplies
        // the seller electronic address (BT-34). That also guarantees the seller contact e-mail (BT-43)
        // whenever the contact falls back to Company Information.
        Initialize();

        // [GIVEN] Company Information with a complete seller contact but without E-Mail
        SetCompleteCompanyInfoContact();
        CompanyInfo.Get();
        CompanyInfo."E-Mail" := '';
        CompanyInfo.Modify();

        // [GIVEN] Sales Invoice without a salesperson
        CreateSalesInvoiceWithSalesperson(SalesHeader, '');

        // [WHEN] Check the document
        asserterror CheckSalesHeader(SalesHeader);

        // [THEN] The error names the E-Mail field of Company Information
        Assert.ExpectedTestFieldError(CompanyInfo.FieldCaption("E-Mail"), '');

        SetCompleteCompanyInfoContact();
    end;

    [Test]
    procedure CheckSalesInvoiceInZUGFeRDFormatNoSalespersonCompanyInfoComplete();
    var
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO 8416] A complete Company Information supplies the seller contact (BG-6) when no salesperson is assigned.
        Initialize();

        // [GIVEN] Sales Invoice without a salesperson and complete Company Information contact data
        SetCompleteCompanyInfoContact();
        CreateSalesInvoiceWithSalesperson(SalesHeader, '');

        // [WHEN/THEN] Check does not throw an error
        CheckSalesHeader(SalesHeader);
    end;

    [Test]
    procedure CheckSalesInvoiceInZUGFeRDFormatDeletedSalespersonFallsBackToCompanyInfo();
    var
        CompanyInfo: Record "Company Information";
        SalespersonPurchaser: Record "Salesperson/Purchaser";
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO 8416] When the assigned salesperson no longer exists the seller contact falls back to Company Information, like the export does.
        Initialize();

        // [GIVEN] Company Information without Contact Person
        SetCompleteCompanyInfoContact();
        CompanyInfo.Get();
        CompanyInfo."Contact Person" := '';
        CompanyInfo.Modify();

        // [GIVEN] Sales Invoice with a salesperson that is deleted afterwards
        CreateSalespersonWithContactInfo(SalespersonPurchaser);
        CreateSalesInvoiceWithSalesperson(SalesHeader, SalespersonPurchaser.Code);
        SalespersonPurchaser.Delete();

        // [WHEN] Check the document
        asserterror CheckSalesHeader(SalesHeader);

        // [THEN] The error names Company Information as the source, not the salesperson
        Assert.ExpectedError(StrSubstNo('%1 %2', CompanyInfo.FieldCaption("Contact Person"), SellerContactReasonErr));

        SetCompleteCompanyInfoContact();
    end;

    [Test]
    procedure CheckServiceInvoiceInZUGFeRDFormatSalespersonWithoutPhoneNo();
    var
        SalespersonPurchaser: Record "Salesperson/Purchaser";
        ServiceHeader: Record "Service Header";
    begin
        // [SCENARIO 8416] The seller contact check also applies to service documents.
        Initialize();

        // [GIVEN] Salesperson with Name and E-Mail but without Phone No.
        CreateSalespersonWithContactInfo(SalespersonPurchaser);
        SalespersonPurchaser."Phone No." := '';
        SalespersonPurchaser.Modify();

        // [GIVEN] Service Invoice with that salesperson
        ServiceHeader.Get(ServiceHeader."Document Type"::Invoice, CreateServiceDocumentWithLine());
        ServiceHeader.Validate("Salesperson Code", SalespersonPurchaser.Code);
        ServiceHeader.Modify(true);

        // [WHEN] Check the document
        asserterror CheckServiceHeader(ServiceHeader);

        // [THEN] The error names the Phone No. field and the Salesperson/Purchaser as the source
        Assert.ExpectedError(StrSubstNo('%1 %2', SalespersonPurchaser.FieldCaption("Phone No."), SellerContactReasonErr));
    end;
    #endregion

    #region ItemCharge
    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyDocumentLevelItemChargeAllowanceCharge()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ChargeSalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] An item charge classified as a document level allowance/charge is exported as ram:SpecifiedTradeAllowanceCharge in the header trade settlement instead of as an invoice line
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales invoice with two item lines and one item charge assigned to both of them
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithItemCharge(2, 2, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeInvoiceLine(SalesInvoiceHeader, ChargeSalesInvoiceLine);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] A document level charge is exported with the amount and the VAT category of the item charge
        Path := DocumentAllowanceChargeTok + '/ram:ChargeIndicator/udt:Indicator';
        Assert.AreEqual('true', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentAllowanceChargeTok + '/ram:ActualAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentAllowanceChargeTok + '/ram:CategoryTradeTax/ram:CategoryCode';
        Assert.AreEqual(TaxCategoryStandardTok, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentAllowanceChargeTok + '/ram:CategoryTradeTax/ram:RateApplicablePercent';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatFiveDecimal(ChargeSalesInvoiceLine."VAT %"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The item charge is no longer exported as an invoice line
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'Only the item lines must be exported as invoice lines.');
        Assert.IsFalse(NodeValueExists(TempXMLBuffer, InvoiceLineTok + '/ram:SpecifiedTradeProduct/ram:SellerAssignedID', ItemChargeNo), 'The item charge must not be exported as an invoice line.');

        // [THEN] The charge is not repeated as a line level allowance/charge
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, InvoiceLineAllowanceChargeTok), 'A document level charge must not be exported inside an invoice line.');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyDocumentLevelItemChargeReason()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] The reason text and reason code of the item charge are exported on the document level allowance/charge
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales invoice with an item charge that is a document level charge
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithItemCharge(2, 2, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));

        // [GIVEN] The item charge carries a reason text and a reason code
        SetItemChargeReason(ItemChargeNo, ItemChargeReasonTextTok, ItemChargeReasonCodeTok);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The reason code and the reason text of the item charge are exported
        Path := DocumentAllowanceChargeTok + '/ram:ReasonCode';
        Assert.AreEqual(ItemChargeReasonCodeTok, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentAllowanceChargeTok + '/ram:Reason';
        Assert.AreEqual(ItemChargeReasonTextTok, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyDocumentLevelItemChargeReasonFallsBackToDescription()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ChargeSalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] Without a reason text on the item charge the description of the item charge line is exported, so that the mandatory allowance/charge reason is never empty
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales invoice with an item charge that is a document level charge and has no reason text
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithItemCharge(2, 2, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeInvoiceLine(SalesInvoiceHeader, ChargeSalesInvoiceLine);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The description of the item charge line is exported as the reason
        Path := DocumentAllowanceChargeTok + '/ram:Reason';
        Assert.AreEqual(ChargeSalesInvoiceLine.Description, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] No empty reason code is exported
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, DocumentAllowanceChargeTok + '/ram:ReasonCode'), 'An item charge without a reason code must not export an empty reason code.');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyDocumentLevelItemChargeReasonFallsBackToItemChargeNo()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ChargeSalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] Without a reason text, a reason code and a line description the item charge code is exported as the reason, so that the allowance/charge always carries one of the two reason elements EN 16931 requires
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales invoice with a document level item charge that has neither a reason text, nor a reason code, nor a line description
        SalesInvoiceHeader.Get(
            CreateAndPostSalesDocumentWithItemCharge("Sales Document Type"::Invoice, 2, 2, 2, LibraryRandom.RandDecInRange(10, 50, 2), true, ItemChargeNo));
        GetChargeInvoiceLine(SalesInvoiceHeader, ChargeSalesInvoiceLine);
        Assert.AreEqual('', ChargeSalesInvoiceLine.Description, 'The scenario requires an item charge line without a description.');

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The code of the item charge is exported as the reason
        Path := DocumentAllowanceChargeTok + '/ram:Reason';
        Assert.AreEqual(ItemChargeNo, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyDocumentLevelItemChargeWithReasonCodeOnlyKeepsTheReasonCode()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] A reason code alone already satisfies the reason requirement of EN 16931, so the item charge code is not substituted as the reason text
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales invoice with a document level item charge without a line description
        SalesInvoiceHeader.Get(
            CreateAndPostSalesDocumentWithItemCharge("Sales Document Type"::Invoice, 2, 2, 2, LibraryRandom.RandDecInRange(10, 50, 2), true, ItemChargeNo));

        // [GIVEN] The item charge carries a reason code but no reason text
        SetItemChargeReason(ItemChargeNo, '', ItemChargeReasonCodeTok);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The reason code of the item charge is exported
        Path := DocumentAllowanceChargeTok + '/ram:ReasonCode';
        Assert.AreEqual(ItemChargeReasonCodeTok, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The code of the item charge is not exported as the reason
        Path := DocumentAllowanceChargeTok + '/ram:Reason';
        Assert.AreEqual('', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyLineLevelItemChargeAllowanceCharge()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ChargeSalesInvoiceLine: Record "Sales Invoice Line";
        ItemSalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] An item charge classified as a line level allowance/charge is exported inside the line trade settlement of the invoice line it is assigned to
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales invoice with one item line and an item charge with the same VAT assigned to that line
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithItemCharge(1, 1, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeInvoiceLine(SalesInvoiceHeader, ChargeSalesInvoiceLine);
        GetItemInvoiceLine(SalesInvoiceHeader, ItemSalesInvoiceLine);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The charge is exported inside the invoice line of the assigned line
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'The item charge must not be exported as a separate invoice line.');
        Path := InvoiceLineTok + '/ram:AssociatedDocumentLineDocument/ram:LineID';
        Assert.AreEqual(Format(ItemSalesInvoiceLine."Line No."), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := InvoiceLineAllowanceChargeTok + '/ram:ChargeIndicator/udt:Indicator';
        Assert.AreEqual('true', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := InvoiceLineAllowanceChargeTok + '/ram:ActualAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The line level allowance/charge carries no VAT category, because the VAT category of the invoice line applies
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, InvoiceLineAllowanceChargeTok + '/ram:CategoryTradeTax/ram:CategoryCode'), 'A line level allowance/charge must not carry its own VAT category.');

        // [THEN] The charge is not repeated as a document level allowance/charge
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, DocumentAllowanceChargeTok), 'A line level charge must not be exported as a document level allowance/charge.');

        // [THEN] The net amount of the invoice line includes the charge
        Path := LineMonetarySummationTok + '/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(ItemSalesInvoiceLine.Amount + ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyLineLevelItemChargeOnlyAffectsTheAssignedLine()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ChargeSalesInvoiceLine: Record "Sales Invoice Line";
        ItemSalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        AssignedLineAmount: Decimal;
        UnassignedLineAmount: Decimal;
        Path: Text;
    begin
        // [SCENARIO] A line level allowance/charge is exported only in the invoice line it is assigned to, and leaves the other invoice lines untouched
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales invoice with two item lines and an item charge assigned to the first line only
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithItemCharge(2, 1, 1, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeInvoiceLine(SalesInvoiceHeader, ChargeSalesInvoiceLine);
        GetItemInvoiceLine(SalesInvoiceHeader, ItemSalesInvoiceLine);
        AssignedLineAmount := ItemSalesInvoiceLine.Amount;
        ItemSalesInvoiceLine.Next();
        UnassignedLineAmount := ItemSalesInvoiceLine.Amount;

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Exactly one invoice line carries the allowance/charge
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'The item charge must not be exported as a separate invoice line.');
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, InvoiceLineAllowanceChargeTok), 'The charge must be exported in the assigned invoice line only.');

        // [THEN] Only the assigned invoice line reports the charge in its net amount
        Path := LineMonetarySummationTok + '/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(AssignedLineAmount + ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(UnassignedLineAmount), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyItemChargeInvoiceLineUsesFallbackQuantityAndUnitCode()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ChargeSalesInvoiceLine: Record "Sales Invoice Line";
        ItemSalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] An item charge exported as a regular invoice line carries quantity 1 and the unit code C62, never an empty unit code
        Initialize();

        // [GIVEN] A service that forces item charges into an invoice line with a unit code
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::"Line with Unit Code");

        // [GIVEN] A posted sales invoice with one item line and an item charge of quantity 2 assigned to that line
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithItemCharge(1, 2, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeInvoiceLine(SalesInvoiceHeader, ChargeSalesInvoiceLine);
        GetItemInvoiceLine(SalesInvoiceHeader, ItemSalesInvoiceLine);
        Assert.AreEqual(2, ChargeSalesInvoiceLine.Quantity, 'The scenario requires an item charge quantity that differs from the fallback quantity.');
        Assert.AreEqual('', ChargeSalesInvoiceLine."Unit of Measure Code", 'The scenario requires an item charge line without a unit of measure.');

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The item charge is exported as an invoice line
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'The item charge must be exported as an invoice line.');
        Path := InvoiceLineTok + '/ram:AssociatedDocumentLineDocument/ram:LineID';
        Assert.AreEqual(Format(ChargeSalesInvoiceLine."Line No."), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The invoice line of the item charge carries quantity 1 and the unit code C62
        Path := BilledQuantityTok;
        Assert.AreEqual('1', GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(UnitCodeOneTok, GetLastAttributeByPathWithError(TempXMLBuffer, Path, 'unitCode'), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The unit price of the invoice line matches the net amount, so that quantity times price stays the net amount of the line
        Path := InvoiceLineTok + '/ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice/ram:ChargeAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(ChargeSalesInvoiceLine.Amount), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The item line keeps its own quantity and unit code
        Path := BilledQuantityTok;
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(ItemSalesInvoiceLine.Quantity), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(ExportZUGFeRDDocument.GetUoMCode(ItemSalesInvoiceLine."Unit of Measure Code"), GetAttributeByPathWithError(TempXMLBuffer, Path, 'unitCode'), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyItemChargeInvoiceLineUsesUnitCodeOfItemCharge()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] A unit code configured on the item charge replaces C62 on the invoice line of the item charge
        Initialize();

        // [GIVEN] A service that forces item charges into an invoice line with a unit code
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::"Line with Unit Code");

        // [GIVEN] A posted sales invoice with an item charge that carries the unit code HUR
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithItemCharge(1, 2, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        SetItemChargeUnitCode(ItemChargeNo, UnitCodeHourTok);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The invoice line of the item charge carries the unit code of the item charge
        Path := BilledQuantityTok;
        Assert.AreEqual(UnitCodeHourTok, GetLastAttributeByPathWithError(TempXMLBuffer, Path, 'unitCode'), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyNegativeItemChargeInvoiceLineUsesNegativeQuantity()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ChargeSalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] A negative item charge exported as a regular invoice line reports a negative quantity and a positive net price, so that the exported document satisfies BR-27
        Initialize();

        // [GIVEN] A service that forces item charges into an invoice line with a unit code
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::"Line with Unit Code");

        // [GIVEN] A posted sales invoice with one item line and a negative item charge assigned to that line
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithItemCharge(1, 2, -LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeInvoiceLine(SalesInvoiceHeader, ChargeSalesInvoiceLine);
        Assert.IsTrue(ChargeSalesInvoiceLine.Amount < 0, 'The scenario requires a negative item charge amount.');

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The item charge is exported as an invoice line
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'The item charge must be exported as an invoice line.');
        Path := InvoiceLineTok + '/ram:AssociatedDocumentLineDocument/ram:LineID';
        Assert.AreEqual(Format(ChargeSalesInvoiceLine."Line No."), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The invoice line of the item charge reports the negative fallback quantity with the fallback unit code
        Path := BilledQuantityTok;
        Assert.AreEqual('-1', GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(UnitCodeOneTok, GetLastAttributeByPathWithError(TempXMLBuffer, Path, 'unitCode'), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The net price of the invoice line is not negative, because the item net price must never be negative
        Path := InvoiceLineTok + '/ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice/ram:ChargeAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(-ChargeSalesInvoiceLine.Amount), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The net amount of the invoice line stays negative
        Path := LineMonetarySummationTok + '/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(ChargeSalesInvoiceLine.Amount), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The quantity of the invoice line times its net price stays the net amount of the line
        VerifyLastLineAmountMatchesQuantityTimesPrice(
            TempXMLBuffer, BilledQuantityTok,
            InvoiceLineTok + '/ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice/ram:ChargeAmount',
            LineMonetarySummationTok + '/ram:LineTotalAmount');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyNegativeItemChargeIsExportedAsAllowance()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ChargeSalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] A negative item charge is exported as an allowance with a positive amount
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales invoice with two item lines and a negative item charge assigned to both of them
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithItemCharge(2, 2, -LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeInvoiceLine(SalesInvoiceHeader, ChargeSalesInvoiceLine);
        Assert.IsTrue(ChargeSalesInvoiceLine.Amount < 0, 'The scenario requires a negative item charge amount.');

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The charge is exported as an allowance with a positive amount
        Path := DocumentAllowanceChargeTok + '/ram:ChargeIndicator/udt:Indicator';
        Assert.AreEqual('false', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentAllowanceChargeTok + '/ram:ActualAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(-ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The allowance is reported in the allowance total and not in a charge total
        SalesInvoiceHeader.CalcFields(Amount, "Amount Including VAT");
        Path := MonetarySummationTok + '/ram:AllowanceTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(-ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, MonetarySummationTok + '/ram:ChargeTotalAmount'), 'A negative item charge must not be reported as a charge total.');

        // [THEN] The totals stay consistent
        Path := MonetarySummationTok + '/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesInvoiceHeader.Amount - ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := MonetarySummationTok + '/ram:TaxBasisTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesInvoiceHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyForcedLineLevelItemChargeWithoutTargetLineIsDocumentLevel()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ChargeSalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] A forced line level allowance/charge that cannot be resolved to a single invoice line degrades to a document level allowance/charge
        Initialize();

        // [GIVEN] A service that forces item charges into an invoice line allowance/charge
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::"Line Allowance/Charge");

        // [GIVEN] A posted sales invoice with an item charge assigned to two item lines, so that no single target line can be resolved
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithItemCharge(2, 2, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeInvoiceLine(SalesInvoiceHeader, ChargeSalesInvoiceLine);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The charge is exported at document level instead of inside an invoice line
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, InvoiceLineAllowanceChargeTok), 'An unresolved line level charge must not be exported inside an invoice line.');
        Path := DocumentAllowanceChargeTok + '/ram:ActualAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The charge is not exported as an invoice line either
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'Only the item lines must be exported as invoice lines.');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyTotalsWithDocumentLevelItemCharge()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ChargeSalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] Moving an item charge out of the invoice lines keeps the monetary summation and the tax subtotals consistent
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales invoice with two item lines and one item charge assigned to both of them
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithItemCharge(2, 2, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeInvoiceLine(SalesInvoiceHeader, ChargeSalesInvoiceLine);
        SalesInvoiceHeader.CalcFields(Amount, "Amount Including VAT");

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The sum of the invoice lines no longer contains the charge and the charge is reported as the charge total
        Path := MonetarySummationTok + '/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesInvoiceHeader.Amount - ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := MonetarySummationTok + '/ram:ChargeTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := MonetarySummationTok + '/ram:AllowanceTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(0), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The exported invoice lines add up to the reported line total amount
        Assert.AreEqual(
            SalesInvoiceHeader.Amount - ChargeSalesInvoiceLine.Amount, SumNodeValuesByPath(TempXMLBuffer, LineMonetarySummationTok + '/ram:LineTotalAmount'),
            'The exported invoice lines must add up to the reported line total amount.');

        // [THEN] The remaining document totals are unchanged
        Path := MonetarySummationTok + '/ram:TaxBasisTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesInvoiceHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := MonetarySummationTok + '/ram:GrandTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesInvoiceHeader."Amount Including VAT"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := MonetarySummationTok + '/ram:DuePayableAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesInvoiceHeader."Amount Including VAT"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := MonetarySummationTok + '/ram:TaxTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesInvoiceHeader."Amount Including VAT" - SalesInvoiceHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The tax subtotal still covers the charge
        Path := HeaderTradeTaxTok + '/ram:CalculatedAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesInvoiceHeader."Amount Including VAT" - SalesInvoiceHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := HeaderTradeTaxTok + '/ram:BasisAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesInvoiceHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyTotalsWithLineLevelItemCharge()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] A line level allowance/charge stays inside the sum of the invoice lines and leaves the document totals untouched
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales invoice with one item line and an item charge with the same VAT assigned to that line
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithItemCharge(1, 1, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        SalesInvoiceHeader.CalcFields(Amount, "Amount Including VAT");

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The charge is exported inside the invoice line it is assigned to
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'The item charge must not be exported as a separate invoice line.');
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, InvoiceLineAllowanceChargeTok), 'The item charge must be exported as a line level allowance/charge.');

        // [THEN] The line total amount still contains the charge and no charge total is reported
        Path := MonetarySummationTok + '/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesInvoiceHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, MonetarySummationTok + '/ram:ChargeTotalAmount'), 'A line level charge must not be reported as a charge total.');
        Path := MonetarySummationTok + '/ram:AllowanceTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(0), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The exported invoice lines add up to the reported line total amount
        Assert.AreEqual(
            SalesInvoiceHeader.Amount, SumNodeValuesByPath(TempXMLBuffer, LineMonetarySummationTok + '/ram:LineTotalAmount'),
            'The exported invoice lines must add up to the reported line total amount.');

        // [THEN] The remaining document totals are unchanged
        Path := MonetarySummationTok + '/ram:TaxBasisTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesInvoiceHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := MonetarySummationTok + '/ram:DuePayableAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesInvoiceHeader."Amount Including VAT"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The tax subtotal still covers the charge
        Path := HeaderTradeTaxTok + '/ram:BasisAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesInvoiceHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyDocumentLevelItemChargeAllowanceCharge()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] An item charge of a posted sales credit memo classified as a document level allowance/charge is exported as ram:SpecifiedTradeAllowanceCharge in the header trade settlement instead of as a credit memo line
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales credit memo with two item lines and one item charge assigned to both of them
        SalesCrMemoHeader.Get(CreateAndPostSalesCrMemoWithItemCharge(2, 2, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeCrMemoLine(SalesCrMemoHeader, ChargeSalesCrMemoLine);

        // [THEN] The item charge line of the credit memo carries a positive amount, so that a charge on a credit note keeps the charge indicator of an invoice
        Assert.IsTrue(ChargeSalesCrMemoLine.Amount > 0, 'The scenario requires a positive item charge amount on the credit memo.');

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] A document level charge is exported with the amount and the VAT category of the item charge
        Path := DocumentAllowanceChargeTok + '/ram:ChargeIndicator/udt:Indicator';
        Assert.AreEqual('true', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentAllowanceChargeTok + '/ram:ActualAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(ChargeSalesCrMemoLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentAllowanceChargeTok + '/ram:CategoryTradeTax/ram:CategoryCode';
        Assert.AreEqual(TaxCategoryStandardTok, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentAllowanceChargeTok + '/ram:CategoryTradeTax/ram:RateApplicablePercent';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatFiveDecimal(ChargeSalesCrMemoLine."VAT %"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The description of the item charge line is exported as the reason
        Path := DocumentAllowanceChargeTok + '/ram:Reason';
        Assert.AreEqual(ChargeSalesCrMemoLine.Description, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The item charge is no longer exported as a credit memo line
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'Only the item lines must be exported as credit memo lines.');
        Assert.IsFalse(NodeValueExists(TempXMLBuffer, InvoiceLineTok + '/ram:SpecifiedTradeProduct/ram:SellerAssignedID', ItemChargeNo), 'The item charge must not be exported as a credit memo line.');

        // [THEN] The charge is not repeated as a line level allowance/charge
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, InvoiceLineAllowanceChargeTok), 'A document level charge must not be exported inside a credit memo line.');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyDocumentLevelItemChargeReasonFallsBackToItemChargeNo()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] Without a reason text, a reason code and a line description the item charge code is exported as the reason, so that the allowance/charge always carries one of the two reason elements EN 16931 requires
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales credit memo with a document level item charge that has neither a reason text, nor a reason code, nor a line description
        SalesCrMemoHeader.Get(
            CreateAndPostSalesDocumentWithItemCharge("Sales Document Type"::"Credit Memo", 2, 2, 2, LibraryRandom.RandDecInRange(10, 50, 2), true, ItemChargeNo));
        GetChargeCrMemoLine(SalesCrMemoHeader, ChargeSalesCrMemoLine);
        Assert.AreEqual('', ChargeSalesCrMemoLine.Description, 'The scenario requires an item charge line without a description.');

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The code of the item charge is exported as the reason
        Path := DocumentAllowanceChargeTok + '/ram:Reason';
        Assert.AreEqual(ItemChargeNo, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyDocumentLevelItemChargeWithReasonCodeOnlyKeepsTheReasonCode()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] A reason code alone already satisfies the reason requirement of EN 16931, so the item charge code is not substituted as the reason text
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales credit memo with a document level item charge without a line description
        SalesCrMemoHeader.Get(
            CreateAndPostSalesDocumentWithItemCharge("Sales Document Type"::"Credit Memo", 2, 2, 2, LibraryRandom.RandDecInRange(10, 50, 2), true, ItemChargeNo));

        // [GIVEN] The item charge carries a reason code but no reason text
        SetItemChargeReason(ItemChargeNo, '', ItemChargeReasonCodeTok);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The reason code of the item charge is exported
        Path := DocumentAllowanceChargeTok + '/ram:ReasonCode';
        Assert.AreEqual(ItemChargeReasonCodeTok, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The code of the item charge is not exported as the reason
        Path := DocumentAllowanceChargeTok + '/ram:Reason';
        Assert.AreEqual('', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyLineLevelItemChargeAllowanceCharge()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line";
        ItemSalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] An item charge of a posted sales credit memo classified as a line level allowance/charge is exported inside the line trade settlement of the credit memo line it is assigned to
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales credit memo with one item line and an item charge with the same VAT assigned to that line
        SalesCrMemoHeader.Get(CreateAndPostSalesCrMemoWithItemCharge(1, 1, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeCrMemoLine(SalesCrMemoHeader, ChargeSalesCrMemoLine);
        GetItemCrMemoLine(SalesCrMemoHeader, ItemSalesCrMemoLine);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The charge is exported inside the credit memo line of the assigned line
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'The item charge must not be exported as a separate credit memo line.');
        Path := InvoiceLineTok + '/ram:AssociatedDocumentLineDocument/ram:LineID';
        Assert.AreEqual(Format(ItemSalesCrMemoLine."Line No."), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := InvoiceLineAllowanceChargeTok + '/ram:ChargeIndicator/udt:Indicator';
        Assert.AreEqual('true', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := InvoiceLineAllowanceChargeTok + '/ram:ActualAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(ChargeSalesCrMemoLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The line level allowance/charge carries no VAT category, because the VAT category of the credit memo line applies
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, InvoiceLineAllowanceChargeTok + '/ram:CategoryTradeTax/ram:CategoryCode'), 'A line level allowance/charge must not carry its own VAT category.');

        // [THEN] The charge is not repeated as a document level allowance/charge
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, DocumentAllowanceChargeTok), 'A line level charge must not be exported as a document level allowance/charge.');

        // [THEN] The net amount of the credit memo line includes the charge
        Path := LineMonetarySummationTok + '/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(ItemSalesCrMemoLine.Amount + ChargeSalesCrMemoLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyItemChargeCrMemoLineUsesFallbackQuantityAndUnitCode()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] An item charge of a posted sales credit memo exported as a regular credit memo line carries quantity 1 and the unit code C62, never an empty unit code
        Initialize();

        // [GIVEN] A service that forces item charges into a document line with a unit code
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::"Line with Unit Code");

        // [GIVEN] A posted sales credit memo with one item line and an item charge of quantity 2 assigned to that line
        SalesCrMemoHeader.Get(CreateAndPostSalesCrMemoWithItemCharge(1, 2, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeCrMemoLine(SalesCrMemoHeader, ChargeSalesCrMemoLine);
        Assert.AreEqual(2, ChargeSalesCrMemoLine.Quantity, 'The scenario requires an item charge quantity that differs from the fallback quantity.');
        Assert.AreEqual('', ChargeSalesCrMemoLine."Unit of Measure Code", 'The scenario requires an item charge line without a unit of measure.');

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The item charge is exported as a credit memo line
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'The item charge must be exported as a credit memo line.');
        Path := InvoiceLineTok + '/ram:AssociatedDocumentLineDocument/ram:LineID';
        Assert.AreEqual(Format(ChargeSalesCrMemoLine."Line No."), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The credit memo line of the item charge carries quantity 1 and the unit code C62
        Assert.AreEqual('1', GetLastNodeByPathWithError(TempXMLBuffer, BilledQuantityTok), StrSubstNo(IncorrectValueErr, BilledQuantityTok));
        Assert.AreEqual(UnitCodeOneTok, GetLastAttributeByPathWithError(TempXMLBuffer, BilledQuantityTok, 'unitCode'), StrSubstNo(IncorrectValueErr, BilledQuantityTok));

        // [THEN] The unit price of the credit memo line matches the net amount, so that quantity times price stays the net amount of the line
        Path := InvoiceLineTok + '/ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice/ram:ChargeAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(ChargeSalesCrMemoLine.Amount), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] No allowance/charge is exported for the item charge
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, DocumentAllowanceChargeTok), 'An item charge exported as a credit memo line must not be exported as an allowance/charge.');
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, InvoiceLineAllowanceChargeTok), 'An item charge exported as a credit memo line must not be exported as an allowance/charge.');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyNegativeItemChargeCrMemoLineUsesNegativeQuantity()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] A negative item charge of a posted sales credit memo exported as a regular credit memo line reports a negative quantity and a positive net price, so that the exported document satisfies BR-27
        Initialize();

        // [GIVEN] A service that forces item charges into a document line with a unit code
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::"Line with Unit Code");

        // [GIVEN] A posted sales credit memo with one item line and a negative item charge assigned to that line
        SalesCrMemoHeader.Get(CreateAndPostSalesCrMemoWithItemCharge(1, 2, -LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeCrMemoLine(SalesCrMemoHeader, ChargeSalesCrMemoLine);
        Assert.IsTrue(ChargeSalesCrMemoLine.Amount < 0, 'The scenario requires a negative item charge amount.');

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The credit memo line of the item charge reports the negative fallback quantity with the fallback unit code
        Assert.AreEqual('-1', GetLastNodeByPathWithError(TempXMLBuffer, BilledQuantityTok), StrSubstNo(IncorrectValueErr, BilledQuantityTok));
        Assert.AreEqual(UnitCodeOneTok, GetLastAttributeByPathWithError(TempXMLBuffer, BilledQuantityTok, 'unitCode'), StrSubstNo(IncorrectValueErr, BilledQuantityTok));

        // [THEN] The net price of the credit memo line is not negative, because the item net price must never be negative
        Path := InvoiceLineTok + '/ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice/ram:ChargeAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(-ChargeSalesCrMemoLine.Amount), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The quantity of the credit memo line times its net price stays the net amount of the line
        VerifyLastLineAmountMatchesQuantityTimesPrice(
            TempXMLBuffer, BilledQuantityTok,
            InvoiceLineTok + '/ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice/ram:ChargeAmount',
            LineMonetarySummationTok + '/ram:LineTotalAmount');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyNegativeItemChargeIsExportedAsAllowance()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] A negative item charge of a posted sales credit memo is exported as an allowance with a positive amount
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales credit memo with two item lines and a negative item charge assigned to both of them
        SalesCrMemoHeader.Get(CreateAndPostSalesCrMemoWithItemCharge(2, 2, -LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeCrMemoLine(SalesCrMemoHeader, ChargeSalesCrMemoLine);
        Assert.IsTrue(ChargeSalesCrMemoLine.Amount < 0, 'The scenario requires a negative item charge amount.');

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The charge is exported as an allowance with a positive amount
        Path := DocumentAllowanceChargeTok + '/ram:ChargeIndicator/udt:Indicator';
        Assert.AreEqual('false', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentAllowanceChargeTok + '/ram:ActualAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(-ChargeSalesCrMemoLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The allowance is reported in the allowance total and not in a charge total
        SalesCrMemoHeader.CalcFields(Amount, "Amount Including VAT");
        Path := MonetarySummationTok + '/ram:AllowanceTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(-ChargeSalesCrMemoLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, MonetarySummationTok + '/ram:ChargeTotalAmount'), 'A negative item charge must not be reported as a charge total.');

        // [THEN] The totals stay consistent
        Path := MonetarySummationTok + '/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesCrMemoHeader.Amount - ChargeSalesCrMemoLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := MonetarySummationTok + '/ram:TaxBasisTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesCrMemoHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyTotalsWithDocumentLevelItemCharge()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] Moving an item charge out of the credit memo lines keeps the monetary summation and the tax subtotals consistent
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales credit memo with two item lines and one item charge assigned to both of them
        SalesCrMemoHeader.Get(CreateAndPostSalesCrMemoWithItemCharge(2, 2, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeCrMemoLine(SalesCrMemoHeader, ChargeSalesCrMemoLine);
        SalesCrMemoHeader.CalcFields(Amount, "Amount Including VAT");

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The sum of the credit memo lines no longer contains the charge and the charge is reported as the charge total
        Path := MonetarySummationTok + '/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesCrMemoHeader.Amount - ChargeSalesCrMemoLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := MonetarySummationTok + '/ram:ChargeTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(ChargeSalesCrMemoLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := MonetarySummationTok + '/ram:AllowanceTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(0), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The exported credit memo lines add up to the reported line total amount
        Assert.AreEqual(
            SalesCrMemoHeader.Amount - ChargeSalesCrMemoLine.Amount, SumNodeValuesByPath(TempXMLBuffer, LineMonetarySummationTok + '/ram:LineTotalAmount'),
            'The exported credit memo lines must add up to the reported line total amount.');

        // [THEN] The remaining document totals are unchanged
        Path := MonetarySummationTok + '/ram:TaxBasisTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesCrMemoHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := MonetarySummationTok + '/ram:GrandTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesCrMemoHeader."Amount Including VAT"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := MonetarySummationTok + '/ram:DuePayableAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesCrMemoHeader."Amount Including VAT"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The tax subtotal still covers the charge
        Path := HeaderTradeTaxTok + '/ram:CalculatedAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesCrMemoHeader."Amount Including VAT" - SalesCrMemoHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := HeaderTradeTaxTok + '/ram:BasisAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesCrMemoHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyTotalsWithLineLevelItemCharge()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] A line level allowance/charge on a posted sales credit memo stays inside the sum of the credit memo lines and leaves the document totals untouched
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales credit memo with one item line and an item charge with the same VAT assigned to that line
        SalesCrMemoHeader.Get(CreateAndPostSalesCrMemoWithItemCharge(1, 1, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        SalesCrMemoHeader.CalcFields(Amount, "Amount Including VAT");

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The charge is exported inside the credit memo line it is assigned to
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'The item charge must not be exported as a separate credit memo line.');
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, InvoiceLineAllowanceChargeTok), 'The item charge must be exported as a line level allowance/charge.');

        // [THEN] The line total amount still contains the charge and no charge total is reported
        Path := MonetarySummationTok + '/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesCrMemoHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, MonetarySummationTok + '/ram:ChargeTotalAmount'), 'A line level charge must not be reported as a charge total.');
        Path := MonetarySummationTok + '/ram:AllowanceTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(0), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The exported credit memo lines add up to the reported line total amount
        Assert.AreEqual(
            SalesCrMemoHeader.Amount, SumNodeValuesByPath(TempXMLBuffer, LineMonetarySummationTok + '/ram:LineTotalAmount'),
            'The exported credit memo lines must add up to the reported line total amount.');

        // [THEN] The remaining document totals are unchanged
        Path := MonetarySummationTok + '/ram:TaxBasisTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesCrMemoHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := MonetarySummationTok + '/ram:DuePayableAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesCrMemoHeader."Amount Including VAT"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The tax subtotal still covers the charge
        Path := HeaderTradeTaxTok + '/ram:BasisAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesCrMemoHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatVerifyChargeKeepsInvoiceLineWhenTheOnlyItemLineIsNotExported()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ItemSalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] A posted sales invoice whose only item line is skipped by the export keeps the item charge as an invoice line even when the service forces a document level allowance/charge, so that the exported document satisfies BR-16
        Initialize();

        // [GIVEN] A service that forces item charges into a document level allowance/charge
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::"Document Allowance/Charge");

        // [GIVEN] A posted sales invoice with an item charge assigned to an earlier shipment and one item line without a quantity, which the export skips
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithChargeAndZeroQuantityLine(ItemChargeNo));
        GetItemInvoiceLine(SalesInvoiceHeader, ItemSalesInvoiceLine);
        Assert.AreEqual(0, ItemSalesInvoiceLine.Quantity, 'The scenario requires an item line without a quantity.');

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The item charge is exported as the only invoice line
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'The item charge must be exported as an invoice line, so that the document keeps at least one invoice line.');
        Assert.IsTrue(NodeValueExists(TempXMLBuffer, InvoiceLineTok + '/ram:SpecifiedTradeProduct/ram:SellerAssignedID', ItemChargeNo), 'The exported invoice line must be the item charge.');

        // [THEN] The invoice line of the item charge carries the fallback quantity and the unit code C62
        Path := BilledQuantityTok;
        Assert.AreEqual('1', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(UnitCodeOneTok, GetAttributeByPathWithError(TempXMLBuffer, Path, 'unitCode'), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The charge is not exported as a document level allowance/charge
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, DocumentAllowanceChargeTok), 'The item charge must not be exported as a document level allowance/charge.');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDFormatVerifyChargeKeepsCrMemoLineWhenTheOnlyItemLineIsNotExported()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        ItemSalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
    begin
        // [SCENARIO] A posted sales credit memo whose only item line is skipped by the export keeps the item charge as a credit memo line even when the service forces a document level allowance/charge, so that the exported document satisfies BR-16
        Initialize();

        // [GIVEN] A service that forces item charges into a document level allowance/charge
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::"Document Allowance/Charge");

        // [GIVEN] A posted sales credit memo with an item charge assigned to an earlier return receipt and one item line without a quantity, which the export skips
        SalesCrMemoHeader.Get(CreateAndPostSalesCrMemoWithChargeAndZeroQuantityLine(ItemChargeNo));
        GetItemCrMemoLine(SalesCrMemoHeader, ItemSalesCrMemoLine);
        Assert.AreEqual(0, ItemSalesCrMemoLine.Quantity, 'The scenario requires an item line without a quantity.');

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The item charge is exported as the only credit memo line
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'The item charge must be exported as a credit memo line, so that the document keeps at least one credit memo line.');
        Assert.IsTrue(NodeValueExists(TempXMLBuffer, InvoiceLineTok + '/ram:SpecifiedTradeProduct/ram:SellerAssignedID', ItemChargeNo), 'The exported credit memo line must be the item charge.');

        // [THEN] The credit memo line of the item charge carries the fallback quantity and the unit code C62
        Assert.AreEqual('1', GetNodeByPathWithError(TempXMLBuffer, BilledQuantityTok), StrSubstNo(IncorrectValueErr, BilledQuantityTok));
        Assert.AreEqual(UnitCodeOneTok, GetAttributeByPathWithError(TempXMLBuffer, BilledQuantityTok, 'unitCode'), StrSubstNo(IncorrectValueErr, BilledQuantityTok));

        // [THEN] The charge is not exported as a document level allowance/charge
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, DocumentAllowanceChargeTok), 'The item charge must not be exported as a document level allowance/charge.');
    end;
    #endregion

    #region ServiceSetup
    [Test]
    procedure SelectingZUGFeRDFormatSetsZUGFeRDDraftFormat()
    var
        NewEDocumentService: Record "E-Document Service";
    begin
        // [SCENARIO] Choosing ZUGFeRD as the document format of a service also chooses ZUGFeRD as its draft format
        Initialize();

        // [GIVEN] A new e-document service without a draft format
        CreateServiceWithoutDraftFormat(NewEDocumentService);

        // [WHEN] ZUGFeRD is chosen as the document format
        NewEDocumentService.Validate("Document Format", NewEDocumentService."Document Format"::ZUGFeRD);

        // [THEN] The draft format is ZUGFeRD, so import process Version 2.0 can read the received documents into a draft
        Assert.AreEqual("E-Doc. Read into Draft"::ZUGFeRD, NewEDocumentService."Read into Draft Impl.", 'Choosing ZUGFeRD as the document format must choose ZUGFeRD as the draft format.');
    end;

    [Test]
    procedure SelectingZUGFeRDFormatKeepsChosenDraftFormat()
    var
        NewEDocumentService: Record "E-Document Service";
    begin
        // [SCENARIO] Choosing ZUGFeRD as the document format keeps a draft format that was already chosen
        Initialize();

        // [GIVEN] A new e-document service whose draft format is PEPPOL
        CreateServiceWithoutDraftFormat(NewEDocumentService);
        NewEDocumentService."Read into Draft Impl." := "E-Doc. Read into Draft"::PEPPOL;
        NewEDocumentService.Modify();

        // [WHEN] ZUGFeRD is chosen as the document format
        NewEDocumentService.Validate("Document Format", NewEDocumentService."Document Format"::ZUGFeRD);

        // [THEN] The chosen draft format is kept
        Assert.AreEqual("E-Doc. Read into Draft"::PEPPOL, NewEDocumentService."Read into Draft Impl.", 'Choosing ZUGFeRD as the document format must keep the chosen draft format.');
    end;

    [Test]
    procedure SwitchingFromXRechnungToZUGFeRDSetsZUGFeRDDraftFormat()
    var
        NewEDocumentService: Record "E-Document Service";
    begin
        // [SCENARIO] Switching the document format from XRechnung to ZUGFeRD also switches the draft format to ZUGFeRD
        Initialize();

        // [GIVEN] A service whose document format is XRechnung, with the draft format that XRechnung chose
        CreateServiceWithoutDraftFormat(NewEDocumentService);
        NewEDocumentService.Validate("Document Format", NewEDocumentService."Document Format"::XRechnung);

        // [WHEN] The document format is switched to ZUGFeRD
        NewEDocumentService.Validate("Document Format", NewEDocumentService."Document Format"::ZUGFeRD);

        // [THEN] The draft format follows the new document format
        Assert.AreEqual("E-Doc. Read into Draft"::ZUGFeRD, NewEDocumentService."Read into Draft Impl.", 'Switching the document format must replace the draft format of the previous document format.');
    end;

    #endregion

    local procedure CreateServiceWithoutDraftFormat(var NewEDocumentService: Record "E-Document Service")
    begin
        NewEDocumentService.Get(LibraryEdocument.CreateService(Enum::"E-Document Format"::Mock, Enum::"Service Integration"::"No Integration"));
    end;

    #region ImportFromPDF
    [Test]
    procedure ZUGFeRDPdfIsStructuredFromItsEmbeddedInvoice()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        EDocument: Record "E-Document";
        EDocDataStorage: Record "E-Doc. Data Storage";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Import from PDF]
        // [SCENARIO] Import process Version 2.0 structures a received ZUGFeRD PDF from the invoice embedded in it instead of from the rendered page
        Initialize();

        // [GIVEN] A ZUGFeRD PDF of a posted sales invoice
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        ExportInvoicePdf(SalesInvoiceHeader, TempBlob);

        // [GIVEN] The PDF received as an e-document of a service with import process Version 2.0, without a structure implementation
        CreateReceivedEDocument(EDocument, EDocDataStorage, TempBlob, Enum::"E-Doc. File Format"::PDF);

        // [WHEN] The received data is structured
        RunStructureReceivedDataStep(EDocument);

        // [THEN] ZUGFeRD structures the e-document and reads it into a draft
        EDocument.Get(EDocument."Entry No");
        Assert.AreEqual("Structure Received E-Doc."::ZUGFeRD, EDocument."Structure Data Impl.", 'A PDF with an embedded ZUGFeRD invoice must be structured by ZUGFeRD.');
        Assert.AreEqual("E-Doc. Read into Draft"::ZUGFeRD, EDocument."Read into Draft Impl.", 'A PDF with an embedded ZUGFeRD invoice must be read into a draft by ZUGFeRD.');
        EDocument.CalcFields("Import Processing Status");
        Assert.AreEqual(Enum::"Import E-Doc. Proc. Status"::Readable, EDocument."Import Processing Status", 'The ZUGFeRD PDF must be structured.');

        // [THEN] The structured data is the Cross Industry Invoice embedded in the PDF
        EDocDataStorage.Get(EDocument."Structured Data Entry No.");
        Assert.AreEqual(Enum::"E-Doc. File Format"::XML, EDocDataStorage."File Format", 'The structured data must be the embedded XML.');
        Assert.IsTrue(ReadDataStorage(EDocDataStorage).Contains(SalesInvoiceHeader."No."), 'The structured data must be the invoice embedded in the PDF.');
    end;

    [Test]
    procedure PdfWithoutEmbeddedInvoiceKeepsPreferredStructureImplementation()
    var
        EDocument: Record "E-Document";
        EDocDataStorage: Record "E-Doc. Data Storage";
        EDocImport: Codeunit "E-Doc. Import";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Import from PDF]
        // [SCENARIO] A received PDF without an embedded ZUGFeRD invoice keeps the preferred structure implementation of PDF files
        Initialize();

        // [GIVEN] A PDF without an embedded invoice, received as an e-document
        CreatePdfWithoutAttachment(TempBlob);
        CreateReceivedEDocument(EDocument, EDocDataStorage, TempBlob, Enum::"E-Doc. File Format"::PDF);

        // [WHEN] The structure implementation is determined
        // [THEN] ZUGFeRD is not chosen and the preferred implementation is kept
        Assert.AreEqual(
            "Structure Received E-Doc."::MLLM, EDocImport.GetStructureDataImplementation(EDocument, EDocDataStorage, "Structure Received E-Doc."::MLLM),
            'A PDF without an embedded ZUGFeRD invoice must keep the preferred structure implementation.');
    end;

    [Test]
    procedure PdfWithEmbeddedNonCIIInvoiceKeepsPreferredStructureImplementation()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        EDocument: Record "E-Document";
        EDocDataStorage: Record "E-Doc. Data Storage";
        EDocImport: Codeunit "E-Doc. Import";
        UBLLibraryEDocDE: Codeunit "Library - E-Doc DE";
        PDFDocument: Codeunit "PDF Document";
        TempBlob: Codeunit "Temp Blob";
        AttachmentTempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Import from PDF]
        // [SCENARIO] A received PDF whose embedded XML is not a Cross Industry Invoice is not structured as ZUGFeRD
        Initialize();

        // [GIVEN] A PDF of a posted sales invoice that embeds a UBL invoice instead of a ZUGFeRD invoice
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        UBLLibraryEDocDE.SetEmbeddedZUGFeRDXml(UBLInvoiceTok);
        BindSubscription(UBLLibraryEDocDE);
        ExportInvoicePdf(SalesInvoiceHeader, TempBlob);
        UnbindSubscription(UBLLibraryEDocDE);
        Assert.IsTrue(PDFDocument.GetDocumentAttachmentStream(TempBlob.CreateInStream(), AttachmentTempBlob), 'The PDF must embed an invoice attachment.');

        // [GIVEN] The PDF received as an e-document
        CreateReceivedEDocument(EDocument, EDocDataStorage, TempBlob, Enum::"E-Doc. File Format"::PDF);

        // [WHEN] The structure implementation is determined
        // [THEN] ZUGFeRD is not chosen and the preferred implementation is kept
        Assert.AreEqual(
            "Structure Received E-Doc."::MLLM, EDocImport.GetStructureDataImplementation(EDocument, EDocDataStorage, "Structure Received E-Doc."::MLLM),
            'A PDF whose embedded XML is not a Cross Industry Invoice must keep the preferred structure implementation.');
    end;

    [Test]
    procedure ZUGFeRDPdfWithFurtherAttachmentIsStructuredFromItsInvoice()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        EDocument: Record "E-Document";
        EDocDataStorage: Record "E-Doc. Data Storage";
        AttachmentLibraryEDocDE: Codeunit "Library - E-Doc DE";
        PDFDocument: Codeunit "PDF Document";
        TempBlob: Codeunit "Temp Blob";
        StructuredContent: Text;
    begin
        // [FEATURE] [Import from PDF]
        // [SCENARIO] A received ZUGFeRD PDF that embeds a further file before the invoice is structured from the invoice
        Initialize();

        // [GIVEN] A ZUGFeRD PDF of a posted sales invoice with a document attachment, which the export writes into the invoice XML
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        CreateCSVDocumentAttachment(SalesInvoiceHeader, 'timesheet.csv');

        // [GIVEN] The PDF embeds a delivery note XML before the invoice XML
        UpdateReport(Enum::"Report Selection Usage"::"S.Invoice", Report::"ZUGFeRD Custom Sales Invoice");
        AttachmentLibraryEDocDE.SetAddedPdfAttachment('delivery-note.xml', '<DeliveryNote/>');
        BindSubscription(AttachmentLibraryEDocDE);
        ExportInvoicePdf(SalesInvoiceHeader, TempBlob);
        UnbindSubscription(AttachmentLibraryEDocDE);
        Assert.AreEqual(2, PDFDocument.GetAttachmentNames(TempBlob.CreateInStream()).Count(), 'The PDF must embed the delivery note and the invoice.');

        // [GIVEN] The PDF received as an e-document of a service with import process Version 2.0
        CreateReceivedEDocument(EDocument, EDocDataStorage, TempBlob, Enum::"E-Doc. File Format"::PDF);

        // [WHEN] The received data is structured
        RunStructureReceivedDataStep(EDocument);

        // [THEN] ZUGFeRD structures the e-document from the invoice, including its document attachment
        EDocument.Get(EDocument."Entry No");
        Assert.AreEqual("Structure Received E-Doc."::ZUGFeRD, EDocument."Structure Data Impl.", 'A ZUGFeRD PDF with a further attachment must be structured by ZUGFeRD.');
        EDocDataStorage.Get(EDocument."Structured Data Entry No.");
        StructuredContent := ReadDataStorage(EDocDataStorage);
        Assert.IsTrue(StructuredContent.Contains(SalesInvoiceHeader."No."), 'The structured data must be the invoice embedded in the PDF.');
        Assert.IsTrue(StructuredContent.Contains('timesheet.csv'), 'The structured data must keep the document attachment of the invoice.');
        Assert.IsFalse(StructuredContent.Contains('DeliveryNote'), 'The further attachment must not be used as the structured data.');
    end;

    [Test]
    procedure CorruptPdfKeepsPreferredStructureImplementation()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        EDocument: Record "E-Document";
        EDocDataStorage: Record "E-Doc. Data Storage";
        EDocImport: Codeunit "E-Doc. Import";
        PdfTempBlob: Codeunit "Temp Blob";
        CorruptPdfTempBlob: Codeunit "Temp Blob";
        PdfInStream: InStream;
        CorruptPdfOutStream: OutStream;
    begin
        // [FEATURE] [Import from PDF]
        // [SCENARIO] A received PDF that cannot be read keeps the preferred structure implementation instead of failing the import
        Initialize();

        // [GIVEN] The first half of a ZUGFeRD PDF, received as an e-document
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        ExportInvoicePdf(SalesInvoiceHeader, PdfTempBlob);
        PdfTempBlob.CreateInStream(PdfInStream);
        CorruptPdfTempBlob.CreateOutStream(CorruptPdfOutStream);
        CopyStream(CorruptPdfOutStream, PdfInStream, PdfTempBlob.Length() div 2);
        CreateReceivedEDocument(EDocument, EDocDataStorage, CorruptPdfTempBlob, Enum::"E-Doc. File Format"::PDF);

        // [WHEN] The structure implementation is determined
        // [THEN] No error is raised and the preferred implementation is kept
        Assert.AreEqual(
            "Structure Received E-Doc."::MLLM, EDocImport.GetStructureDataImplementation(EDocument, EDocDataStorage, "Structure Received E-Doc."::MLLM),
            'A PDF that cannot be read must keep the preferred structure implementation.');
    end;

    [Test]
    procedure PasswordProtectedPdfKeepsPreferredStructureImplementation()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        EDocument: Record "E-Document";
        EDocDataStorage: Record "E-Doc. Data Storage";
        EDocImport: Codeunit "E-Doc. Import";
        PasswordLibraryEDocDE: Codeunit "Library - E-Doc DE";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Import from PDF]
        // [SCENARIO] A received PDF that is protected by a password keeps the preferred structure implementation instead of failing the import
        Initialize();

        // [GIVEN] A password-protected PDF, received as an e-document
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        UpdateReport(Enum::"Report Selection Usage"::"S.Invoice", Report::"ZUGFeRD Custom Sales Invoice");
        PasswordLibraryEDocDE.SetPdfPassword(LibraryUtility.GenerateGUID());
        BindSubscription(PasswordLibraryEDocDE);
        ExportZUGFeRDDocument.GenerateSalesInvoicePDFAttachment(SalesInvoiceHeader, TempBlob);
        UnbindSubscription(PasswordLibraryEDocDE);
        CreateReceivedEDocument(EDocument, EDocDataStorage, TempBlob, Enum::"E-Doc. File Format"::PDF);

        // [WHEN] The structure implementation is determined
        // [THEN] No error is raised and the preferred implementation is kept
        Assert.AreEqual(
            "Structure Received E-Doc."::MLLM, EDocImport.GetStructureDataImplementation(EDocument, EDocDataStorage, "Structure Received E-Doc."::MLLM),
            'A password-protected PDF must keep the preferred structure implementation.');
    end;

    [Test]
    procedure EmbeddedInvoiceIsOnlyLookedUpInPdfFiles()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        EDocument: Record "E-Document";
        EDocDataStorage: Record "E-Doc. Data Storage";
        EDocImport: Codeunit "E-Doc. Import";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Import from PDF]
        // [SCENARIO] ZUGFeRD is only chosen for files received as PDF
        Initialize();

        // [GIVEN] A ZUGFeRD PDF received as an e-document whose file format is XML
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        ExportInvoicePdf(SalesInvoiceHeader, TempBlob);
        CreateReceivedEDocument(EDocument, EDocDataStorage, TempBlob, Enum::"E-Doc. File Format"::XML);

        // [WHEN] The structure implementation is determined
        // [THEN] The preferred implementation of the file format is kept
        Assert.AreEqual(
            "Structure Received E-Doc."::"Already Structured", EDocImport.GetStructureDataImplementation(EDocument, EDocDataStorage, "Structure Received E-Doc."::"Already Structured"),
            'ZUGFeRD must only be chosen for files received as PDF.');
    end;

    [Test]
    procedure OrdinaryPdfThatReplacesZUGFeRDPdfKeepsPreferredStructureImplementation()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        EDocument: Record "E-Document";
        EDocDataStorage: Record "E-Doc. Data Storage";
        EDocImport: Codeunit "E-Doc. Import";
        TempBlob: Codeunit "Temp Blob";
        OrdinaryPdfTempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Import from PDF]
        // [SCENARIO] An ordinary PDF that replaces a ZUGFeRD PDF is not structured as ZUGFeRD
        Initialize();

        // [GIVEN] An e-document whose received ZUGFeRD PDF was structured from its embedded invoice
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        ExportInvoicePdf(SalesInvoiceHeader, TempBlob);
        CreatePdfWithoutAttachment(OrdinaryPdfTempBlob);
        CreateReceivedEDocument(EDocument, EDocDataStorage, TempBlob, Enum::"E-Doc. File Format"::PDF);
        RunStructureReceivedDataStep(EDocument);
        EDocument.Get(EDocument."Entry No");
        EDocument.TestField("Structure Data Impl.", "Structure Received E-Doc."::ZUGFeRD);

        // [WHEN] A PDF without an embedded invoice replaces the source document
        EDocImport.UploadDocument(EDocument, EDocument.GetEDocumentService(), 'Scan.pdf', OrdinaryPdfTempBlob.CreateInStream());

        // [THEN] Neither the structure implementation nor the draft implementation of the ZUGFeRD PDF is kept
        EDocument.Get(EDocument."Entry No");
        Assert.AreEqual("Structure Received E-Doc."::Unspecified, EDocument."Structure Data Impl.", 'The structure implementation of the replaced PDF must not be kept.');
        Assert.AreEqual("E-Doc. Read into Draft"::Unspecified, EDocument."Read into Draft Impl.", 'The draft implementation of the replaced PDF must not be kept.');

        // [THEN] The preferred implementation structures the new PDF
        EDocDataStorage.Get(EDocument."Unstructured Data Entry No.");
        Assert.AreEqual(
            "Structure Received E-Doc."::MLLM, EDocImport.GetStructureDataImplementation(EDocument, EDocDataStorage, "Structure Received E-Doc."::MLLM),
            'The PDF that replaced the ZUGFeRD PDF must keep the preferred structure implementation.');
    end;
    #endregion

    local procedure ExportInvoicePdf(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempBlob: Codeunit "Temp Blob")
    var
        SalesInvoiceLine: Record "Sales Invoice Line";
        EDocument: Record "E-Document";
        SourceDocumentHeader: RecordRef;
        SourceDocumentLines: RecordRef;
    begin
        SourceDocumentHeader.GetTable(SalesInvoiceHeader);
        SourceDocumentLines.GetTable(SalesInvoiceLine);
        ZUGFeRDFormat.Create(EDocumentService, EDocument, SourceDocumentHeader, SourceDocumentLines, TempBlob);
    end;

    local procedure CreatePdfWithoutAttachment(var TempBlob: Codeunit "Temp Blob")
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceRecordRef: RecordRef;
        PdfOutStream: OutStream;
    begin
        // Printing outside of the e-document export does not embed the ZUGFeRD XML
        SalesInvoiceHeader.SetRange("No.", CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceRecordRef.GetTable(SalesInvoiceHeader);
        TempBlob.CreateOutStream(PdfOutStream);
        Report.SaveAs(Report::"Standard Sales - Invoice", '', ReportFormat::Pdf, PdfOutStream, SalesInvoiceRecordRef);
    end;

    local procedure CreateReceivedEDocument(var EDocument: Record "E-Document"; var EDocDataStorage: Record "E-Doc. Data Storage"; TempBlob: Codeunit "Temp Blob"; FileFormat: Enum "E-Doc. File Format")
    var
        ImportV2EDocumentService: Record "E-Document Service";
        EDocLogRecord: Record "E-Document Log";
        EDocumentLog: Codeunit "E-Document Log";
        EDocumentProcessing: Codeunit "E-Document Processing";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        // The test runner restricts the permissions, and users cannot insert e-documents directly
        LibraryLowerPermissions.SetOutsideO365Scope();
        ImportV2EDocumentService.Get(LibraryEdocument.CreateService("E-Document Format"::Mock, "Service Integration"::"No Integration", "E-Document Import Process"::"Version 2.0"));
        LibraryEdocument.CreateInboundEDocument(EDocument, ImportV2EDocumentService);
        EDocumentLog.SetBlob('Invoice.pdf', FileFormat, TempBlob);
        EDocumentLog.SetFields(EDocument, ImportV2EDocumentService);
        EDocLogRecord := EDocumentLog.InsertLog(Enum::"E-Document Service Status"::Imported, Enum::"Import E-Doc. Proc. Status"::Unprocessed);
        EDocument."Unstructured Data Entry No." := EDocLogRecord."E-Doc. Data Storage Entry No.";
        EDocument."File Name" := 'Invoice.pdf';
        EDocument.Modify();
        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::Unprocessed);
        EDocDataStorage.Get(EDocument."Unstructured Data Entry No.");
    end;

    local procedure RunStructureReceivedDataStep(var EDocument: Record "E-Document")
    var
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        EDocImport: Codeunit "E-Doc. Import";
    begin
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Structure received data";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);
    end;

    local procedure ReadDataStorage(EDocDataStorage: Record "E-Doc. Data Storage") Content: Text
    var
        ContentTextBuilder: TextBuilder;
        DataInStream: InStream;
        Line: Text;
    begin
        EDocDataStorage.GetTempBlob().CreateInStream(DataInStream, TextEncoding::UTF8);
        while not DataInStream.EOS() do begin
            DataInStream.ReadText(Line);
            ContentTextBuilder.AppendLine(Line);
        end;
        Content := ContentTextBuilder.ToText();
    end;

    #region BuyerElectronicAddress
    [Test]
    procedure CheckSalesInvoiceInZUGFeRDFormatWithRoutingNoWithoutEMail()
    var
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO] The ZUGFeRD check does not require an e-mail when the E-Invoice Routing No. supplies the buyer electronic address (BT-49).
        Initialize();

        // [GIVEN] Sales invoice for a customer with an E-Invoice Routing No. and without e-mail, the Sell-to E-Mail is blank
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, CreateCustomerWithBuyerAddresses(false, true));
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        SalesHeader."Sell-to E-Mail" := '';
        SalesHeader.Modify(false);

        // [WHEN] Check the document
        CheckSalesHeader(SalesHeader);

        // [THEN] No error is raised
    end;

    [Test]
    procedure CheckSalesInvoiceInZUGFeRDFormatWithoutSellToEMail()
    var
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO] The ZUGFeRD check does not require the Sell-to E-Mail when the buyer e-mail comes from the bill-to customer.
        Initialize();

        // [GIVEN] Sales invoice for a customer with an e-mail address and without E-Invoice Routing No., the Sell-to E-Mail is blank
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, CreateCustomerWithBuyerAddresses(true, false));
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        SalesHeader."Sell-to E-Mail" := '';
        SalesHeader.Modify(false);

        // [WHEN] Check the document
        CheckSalesHeader(SalesHeader);

        // [THEN] No error is raised
    end;

    [Test]
    procedure CheckSalesInvoiceInZUGFeRDFormatWithoutBuyerElectronicAddress()
    var
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO] The ZUGFeRD XML follows the XRechnung guideline, so the check fails when no buyer electronic address (BT-49) can be resolved.
        Initialize();

        // [GIVEN] Sales invoice for a customer without e-mail, E-Invoice Routing No. and GLN, the Sell-to E-Mail is blank
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, CreateCustomerWithBuyerAddresses(false, false));
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        SalesHeader."Sell-to E-Mail" := '';
        SalesHeader.Modify(false);

        // [WHEN] Check the document
        asserterror CheckSalesHeader(SalesHeader);

        // [THEN] The error names the buyer electronic address (BT-49)
        Assert.ExpectedError('BT-49');
    end;

    [Test]
    procedure CheckSalesInvoiceInZUGFeRDFormatBuyerReferenceAlwaysMandatory()
    var
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO] The ZUGFeRD XML follows the XRechnung guideline, so the buyer reference (BT-10, BR-DE-15) is required even when "Buyer Reference Mandatory" is off.
        Initialize();

        // [GIVEN] "Buyer Reference Mandatory" is off on the E-Document Service
        EDocumentService.Get(EDocumentService.Code);
        EDocumentService."Buyer Reference Mandatory" := false;
        EDocumentService.Modify();

        // [GIVEN] Sales invoice for a customer without E-Invoice Routing No. and with a blank Your Reference
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, CreateCustomerWithBuyerAddresses(true, false));
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        SalesHeader.Validate("Your Reference", '');
        SalesHeader.Modify(false);

        // [WHEN] Check the document
        asserterror CheckSalesHeader(SalesHeader);

        // [THEN] The error states that the buyer reference is mandatory
        Assert.ExpectedError('Buyer Reference is mandatory');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatWithoutBuyerElectronicAddress()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Without e-mail, E-Invoice Routing No. and GLN the export writes neither an empty buyer electronic address (BT-49) nor a contact e-mail (BT-58).
        // The check blocks such documents before the export; this test covers the export on its own.
        Initialize();

        // [GIVEN] Posted sales invoice for a customer without e-mail and E-Invoice Routing No., the Sell-to E-Mail is blank
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, CreateCustomerWithBuyerAddresses(false, false));
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        SalesHeader."Sell-to E-Mail" := '';
        SalesHeader.Modify(false);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Neither BT-49 nor BT-58 is exported
        Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, BuyerURIIDTok), StrSubstNo(UnexpectedNodeErr, BuyerURIIDTok));
        Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, BuyerContactEMailTok), StrSubstNo(UnexpectedNodeErr, BuyerContactEMailTok));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatBuyerElectronicAddressFromRoutingNo()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Without any e-mail the E-Invoice Routing No. is exported as buyer electronic address (BT-49) with schemeID 0204.
        Initialize();

        // [GIVEN] Posted sales invoice for a customer with an E-Invoice Routing No. and without e-mail
        Customer.Get(CreateCustomerWithBuyerAddresses(false, true));
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, Customer."No.");
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        SalesHeader."Sell-to E-Mail" := '';
        SalesHeader.Modify(false);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export ZUGFeRD Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] URIID is the E-Invoice Routing No. with schemeID 0204, no contact e-mail is exported
        Assert.AreEqual(Customer."E-Invoice Routing No.", GetNodeByPathWithError(TempXMLBuffer, BuyerURIIDTok), StrSubstNo(IncorrectValueErr, BuyerURIIDTok));
        Assert.AreEqual('0204', GetAttributeByPathWithError(TempXMLBuffer, BuyerURIIDTok, 'schemeID'), StrSubstNo(IncorrectValueErr, BuyerURIIDTok + '/@schemeID'));
        Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, BuyerContactEMailTok), StrSubstNo(UnexpectedNodeErr, BuyerContactEMailTok));
    end;
    #endregion

    local procedure CreateAndPostSalesInvoiceWithChargeAndZeroQuantityLine(var ItemChargeNo: Code[20]): Code[20]
    var
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        ZeroQuantitySalesLine: Record "Sales Line";
        ChargeSalesLine: Record "Sales Line";
        CustomerNo: Code[20];
        ShipmentNo: Code[20];
    begin
        PrepareItemChargePosting();
        LibraryInventory.CreateItem(Item);
        CustomerNo := CreateCustomer();
        ShipmentNo := CreateAndPostShipmentOnly(CustomerNo, Item);

        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, CustomerNo);
        LibrarySales.CreateSalesLine(ZeroQuantitySalesLine, SalesHeader, ZeroQuantitySalesLine.Type::Item, Item."No.", 0);
        ZeroQuantitySalesLine.Validate("Unit Price", LibraryRandom.RandDecInRange(100, 200, 2));
        ZeroQuantitySalesLine.Validate("Tax Category", TaxCategoryStandardTok);
        ZeroQuantitySalesLine.Modify(true);

        ItemChargeNo := CreateItemChargeForItem(Item);
        LibrarySales.CreateSalesLine(ChargeSalesLine, SalesHeader, ChargeSalesLine.Type::"Charge (Item)", ItemChargeNo, 1);
        ChargeSalesLine.Validate("Unit Price", LibraryRandom.RandDecInRange(10, 50, 2));
        ChargeSalesLine.Validate("Tax Category", TaxCategoryStandardTok);
        ChargeSalesLine.Modify(true);
        AssignItemChargeToShipment(ChargeSalesLine, ShipmentNo);

        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostSalesCrMemoWithChargeAndZeroQuantityLine(var ItemChargeNo: Code[20]): Code[20]
    var
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        ZeroQuantitySalesLine: Record "Sales Line";
        ChargeSalesLine: Record "Sales Line";
        CustomerNo: Code[20];
        ReturnReceiptNo: Code[20];
    begin
        PrepareItemChargePosting();
        LibraryInventory.CreateItem(Item);
        CustomerNo := CreateCustomer();
        ReturnReceiptNo := CreateAndPostReturnReceiptOnly(CustomerNo, Item);

        CreateSalesHeader(SalesHeader, "Sales Document Type"::"Credit Memo", CustomerNo);
        LibrarySales.CreateSalesLine(ZeroQuantitySalesLine, SalesHeader, ZeroQuantitySalesLine.Type::Item, Item."No.", 0);
        ZeroQuantitySalesLine.Validate("Unit Price", LibraryRandom.RandDecInRange(100, 200, 2));
        ZeroQuantitySalesLine.Validate("Tax Category", TaxCategoryStandardTok);
        ZeroQuantitySalesLine.Modify(true);

        ItemChargeNo := CreateItemChargeForItem(Item);
        LibrarySales.CreateSalesLine(ChargeSalesLine, SalesHeader, ChargeSalesLine.Type::"Charge (Item)", ItemChargeNo, 1);
        ChargeSalesLine.Validate("Unit Price", LibraryRandom.RandDecInRange(10, 50, 2));
        ChargeSalesLine.Validate("Tax Category", TaxCategoryStandardTok);
        ChargeSalesLine.Modify(true);
        AssignItemChargeToReturnReceipt(ChargeSalesLine, ReturnReceiptNo);

        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostReturnReceiptOnly(CustomerNo: Code[20]; Item: Record Item): Code[20]
    var
        SalesHeader: Record "Sales Header";
        ItemSalesLine: Record "Sales Line";
        ReturnReceiptHeader: Record "Return Receipt Header";
    begin
        CreateSalesHeader(SalesHeader, "Sales Document Type"::"Return Order", CustomerNo);
        CreateItemSalesLine(ItemSalesLine, SalesHeader, Item);
        LibrarySales.PostSalesDocument(SalesHeader, true, false);

        ReturnReceiptHeader.SetRange("Return Order No.", SalesHeader."No.");
        ReturnReceiptHeader.FindFirst();
        exit(ReturnReceiptHeader."No.");
    end;

    local procedure AssignItemChargeToReturnReceipt(ChargeSalesLine: Record "Sales Line"; ReturnReceiptNo: Code[20])
    var
        ItemChargeAssignmentSales: Record "Item Charge Assignment (Sales)";
        ReturnReceiptLine: Record "Return Receipt Line";
        ItemChargeAssgntSales: Codeunit "Item Charge Assgnt. (Sales)";
    begin
        ItemChargeAssignmentSales.Init();
        ItemChargeAssignmentSales.Validate("Document Type", ChargeSalesLine."Document Type");
        ItemChargeAssignmentSales.Validate("Document No.", ChargeSalesLine."Document No.");
        ItemChargeAssignmentSales.Validate("Document Line No.", ChargeSalesLine."Line No.");
        ItemChargeAssignmentSales.Validate("Item Charge No.", ChargeSalesLine."No.");
        ItemChargeAssignmentSales.Validate("Unit Cost", ChargeSalesLine."Unit Price");
        ReturnReceiptLine.SetRange("Document No.", ReturnReceiptNo);
        ReturnReceiptLine.FindFirst();
        ItemChargeAssgntSales.CreateRcptChargeAssgnt(ReturnReceiptLine, ItemChargeAssignmentSales);

        ItemChargeAssignmentSales.SetRange("Document Type", ChargeSalesLine."Document Type");
        ItemChargeAssignmentSales.SetRange("Document No.", ChargeSalesLine."Document No.");
        ItemChargeAssignmentSales.SetRange("Document Line No.", ChargeSalesLine."Line No.");
        ItemChargeAssignmentSales.FindFirst();
        ItemChargeAssignmentSales.Validate("Qty. to Assign", ChargeSalesLine.Quantity);
        ItemChargeAssignmentSales.Modify(true);
    end;

    local procedure CreateAndPostShipmentOnly(CustomerNo: Code[20]; Item: Record Item): Code[20]
    var
        SalesHeader: Record "Sales Header";
        ItemSalesLine: Record "Sales Line";
        SalesShipmentHeader: Record "Sales Shipment Header";
    begin
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Order, CustomerNo);
        CreateItemSalesLine(ItemSalesLine, SalesHeader, Item);
        LibrarySales.PostSalesDocument(SalesHeader, true, false);

        SalesShipmentHeader.SetRange("Order No.", SalesHeader."No.");
        SalesShipmentHeader.FindFirst();
        exit(SalesShipmentHeader."No.");
    end;

    local procedure AssignItemChargeToShipment(ChargeSalesLine: Record "Sales Line"; ShipmentNo: Code[20])
    var
        ItemChargeAssignmentSales: Record "Item Charge Assignment (Sales)";
        SalesShipmentLine: Record "Sales Shipment Line";
        ItemChargeAssgntSales: Codeunit "Item Charge Assgnt. (Sales)";
    begin
        ItemChargeAssignmentSales.Init();
        ItemChargeAssignmentSales.Validate("Document Type", ChargeSalesLine."Document Type");
        ItemChargeAssignmentSales.Validate("Document No.", ChargeSalesLine."Document No.");
        ItemChargeAssignmentSales.Validate("Document Line No.", ChargeSalesLine."Line No.");
        ItemChargeAssignmentSales.Validate("Item Charge No.", ChargeSalesLine."No.");
        ItemChargeAssignmentSales.Validate("Unit Cost", ChargeSalesLine."Unit Price");
        SalesShipmentLine.SetRange("Document No.", ShipmentNo);
        SalesShipmentLine.FindFirst();
        ItemChargeAssgntSales.CreateShptChargeAssgnt(SalesShipmentLine, ItemChargeAssignmentSales);

        ItemChargeAssignmentSales.SetRange("Document Type", ChargeSalesLine."Document Type");
        ItemChargeAssignmentSales.SetRange("Document No.", ChargeSalesLine."Document No.");
        ItemChargeAssignmentSales.SetRange("Document Line No.", ChargeSalesLine."Line No.");
        ItemChargeAssignmentSales.FindFirst();
        ItemChargeAssignmentSales.Validate("Qty. to Assign", ChargeSalesLine.Quantity);
        ItemChargeAssignmentSales.Modify(true);
    end;

    local procedure CreateAndPostSalesInvoiceWithItemCharge(NoOfItemLines: Integer; ChargeQuantity: Decimal; ChargeUnitPrice: Decimal; var ItemChargeNo: Code[20]): Code[20]
    begin
        exit(CreateAndPostSalesInvoiceWithItemCharge(NoOfItemLines, NoOfItemLines, ChargeQuantity, ChargeUnitPrice, ItemChargeNo));
    end;

    local procedure CreateAndPostSalesCrMemoWithItemCharge(NoOfItemLines: Integer; ChargeQuantity: Decimal; ChargeUnitPrice: Decimal; var ItemChargeNo: Code[20]): Code[20]
    begin
        exit(CreateAndPostSalesDocumentWithItemCharge("Sales Document Type"::"Credit Memo", NoOfItemLines, NoOfItemLines, ChargeQuantity, ChargeUnitPrice, ItemChargeNo));
    end;

    local procedure CreateAndPostSalesInvoiceWithItemCharge(NoOfItemLines: Integer; NoOfAssignedLines: Integer; ChargeQuantity: Decimal; ChargeUnitPrice: Decimal; var ItemChargeNo: Code[20]): Code[20]
    begin
        exit(CreateAndPostSalesDocumentWithItemCharge("Sales Document Type"::Invoice, NoOfItemLines, NoOfAssignedLines, ChargeQuantity, ChargeUnitPrice, ItemChargeNo));
    end;

    local procedure CreateAndPostSalesDocumentWithItemCharge(DocumentType: Enum "Sales Document Type"; NoOfItemLines: Integer; NoOfAssignedLines: Integer; ChargeQuantity: Decimal; ChargeUnitPrice: Decimal; var ItemChargeNo: Code[20]): Code[20]
    begin
        exit(CreateAndPostSalesDocumentWithItemCharge(DocumentType, NoOfItemLines, NoOfAssignedLines, ChargeQuantity, ChargeUnitPrice, false, ItemChargeNo));
    end;

    local procedure CreateAndPostSalesDocumentWithItemCharge(DocumentType: Enum "Sales Document Type"; NoOfItemLines: Integer; NoOfAssignedLines: Integer; ChargeQuantity: Decimal; ChargeUnitPrice: Decimal; BlankChargeDescription: Boolean; var ItemChargeNo: Code[20]): Code[20]
    var
        ItemChargeAssignmentSales: Record "Item Charge Assignment (Sales)";
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        ChargeSalesLine: Record "Sales Line";
        ItemSalesLine: Record "Sales Line";
        ItemLineNo: array[2] of Integer;
        Index: Integer;
    begin
        PrepareItemChargePosting();
        LibraryInventory.CreateItem(Item);
        CreateSalesHeader(SalesHeader, DocumentType);
        for Index := 1 to NoOfItemLines do begin
            CreateItemSalesLine(ItemSalesLine, SalesHeader, Item);
            ItemLineNo[Index] := ItemSalesLine."Line No.";
        end;

        ItemChargeNo := CreateItemChargeForItem(Item);
        LibrarySales.CreateSalesLine(ChargeSalesLine, SalesHeader, ChargeSalesLine.Type::"Charge (Item)", ItemChargeNo, ChargeQuantity);
        ChargeSalesLine.Validate("Unit Price", ChargeUnitPrice);
        ChargeSalesLine.Validate("Tax Category", TaxCategoryStandardTok);
        if BlankChargeDescription then
            ChargeSalesLine.Description := '';
        ChargeSalesLine.Modify(true);

        for Index := 1 to NoOfAssignedLines do begin
            LibraryInventory.CreateItemChargeAssignment(
                ItemChargeAssignmentSales, ChargeSalesLine, SalesHeader."Document Type", SalesHeader."No.", ItemLineNo[Index], Item."No.");
            ItemChargeAssignmentSales.Validate("Qty. to Assign", ChargeQuantity / NoOfAssignedLines);
            ItemChargeAssignmentSales.Modify(true);
        end;

        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure PrepareItemChargePosting()
    var
        InventorySetup: Record "Inventory Setup";
    begin
        LibrarySales.SetStockoutWarning(false);
        LibrarySales.SetCreditWarningsToNoWarnings();
        LibrarySales.SetCalcInvDiscount(false);
        InventorySetup.Get();
        InventorySetup.Validate("Prevent Negative Inventory", false);
        InventorySetup.Modify(true);
    end;

    local procedure CreateItemSalesLine(var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header"; Item: Record Item)
    var
        UnitOfMeasure: Record "Unit of Measure";
    begin
        LibraryInventory.CreateUnitOfMeasureCode(UnitOfMeasure);
        UnitOfMeasure."International Standard Code" := LibraryUtility.GenerateGUID();
        UnitOfMeasure.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", 1);
        SalesLine.Validate("Unit Price", LibraryRandom.RandDecInRange(100, 200, 2));
        SalesLine.Validate("Unit of Measure", UnitOfMeasure.Code);
        SalesLine.Validate("Tax Category", TaxCategoryStandardTok);
        SalesLine.Modify(true);
    end;

    local procedure CreateItemChargeForItem(Item: Record Item): Code[20]
    var
        ItemCharge: Record "Item Charge";
    begin
        ItemCharge.Get(LibraryInventory.CreateItemChargeNo());
        ItemCharge.Validate("Gen. Prod. Posting Group", Item."Gen. Prod. Posting Group");
        ItemCharge.Validate("VAT Prod. Posting Group", Item."VAT Prod. Posting Group");
        ItemCharge.Modify(true);
        exit(ItemCharge."No.");
    end;

    local procedure SetServiceItemChargeMapping(ItemChargeMapping: Enum "Item Charge E-Invoice Mapping")
    begin
        EDocumentService."Item Charge E-Invoice Mapping" := ItemChargeMapping;
        EDocumentService.Modify();
    end;

    local procedure SetItemChargeReason(ItemChargeNo: Code[20]; ReasonText: Text[100]; ReasonCode: Code[10])
    var
        ItemCharge: Record "Item Charge";
    begin
        ItemCharge.Get(ItemChargeNo);
        ItemCharge."E-Invoice Reason Text" := ReasonText;
        ItemCharge."E-Invoice Reason Code" := ReasonCode;
        ItemCharge.Modify(false);
    end;

    local procedure SetItemChargeUnitCode(ItemChargeNo: Code[20]; UnitCode: Code[10])
    var
        ItemCharge: Record "Item Charge";
    begin
        ItemCharge.Get(ItemChargeNo);
        ItemCharge."E-Invoice Unit Code" := UnitCode;
        ItemCharge.Modify(false);
    end;

    local procedure GetChargeInvoiceLine(SalesInvoiceHeader: Record "Sales Invoice Header"; var SalesInvoiceLine: Record "Sales Invoice Line")
    begin
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.SetRange(Type, SalesInvoiceLine.Type::"Charge (Item)");
        SalesInvoiceLine.FindFirst();
    end;

    local procedure GetItemInvoiceLine(SalesInvoiceHeader: Record "Sales Invoice Header"; var SalesInvoiceLine: Record "Sales Invoice Line")
    begin
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.SetRange(Type, SalesInvoiceLine.Type::Item);
        SalesInvoiceLine.FindFirst();
    end;

    local procedure GetChargeCrMemoLine(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var SalesCrMemoLine: Record "Sales Cr.Memo Line")
    begin
        SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesCrMemoLine.SetRange(Type, SalesCrMemoLine.Type::"Charge (Item)");
        SalesCrMemoLine.FindFirst();
    end;

    local procedure GetItemCrMemoLine(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var SalesCrMemoLine: Record "Sales Cr.Memo Line")
    begin
        SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesCrMemoLine.SetRange(Type, SalesCrMemoLine.Type::Item);
        SalesCrMemoLine.FindFirst();
    end;

    local procedure GetFirstEntryNoByPath(var TempXMLBuffer: Record "XML Buffer" temporary; XPath: Text): Integer
    begin
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Type, TempXMLBuffer.Type::Element);
        TempXMLBuffer.SetRange(Path, XPath);
        TempXMLBuffer.FindFirst();
        exit(TempXMLBuffer."Entry No.");
    end;

    local procedure GetLastEntryNoByPath(var TempXMLBuffer: Record "XML Buffer" temporary; XPath: Text): Integer
    begin
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Type, TempXMLBuffer.Type::Element);
        TempXMLBuffer.SetRange(Path, XPath);
        TempXMLBuffer.FindLast();
        exit(TempXMLBuffer."Entry No.");
    end;

    local procedure GetNodeCountByPath(var TempXMLBuffer: Record "XML Buffer" temporary; XPath: Text): Integer
    begin
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Type, TempXMLBuffer.Type::Element);
        TempXMLBuffer.SetRange(Path, XPath);
        exit(TempXMLBuffer.Count());
    end;

    local procedure NodeValueExists(var TempXMLBuffer: Record "XML Buffer" temporary; XPath: Text; NodeValue: Text): Boolean
    begin
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Type, TempXMLBuffer.Type::Element);
        TempXMLBuffer.SetRange(Path, XPath);
        TempXMLBuffer.SetRange(Value, NodeValue);
        exit(not TempXMLBuffer.IsEmpty());
    end;

    local procedure SumNodeValuesByPath(var TempXMLBuffer: Record "XML Buffer" temporary; XPath: Text) Total: Decimal
    var
        NodeValue: Decimal;
    begin
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Type, TempXMLBuffer.Type::Element);
        TempXMLBuffer.SetRange(Path, XPath);
        if TempXMLBuffer.FindSet() then
            repeat
                Evaluate(NodeValue, TempXMLBuffer.Value, 9);
                Total += NodeValue;
            until TempXMLBuffer.Next() = 0;
    end;

    local procedure GetAttributeByPathWithError(var TempXMLBuffer: Record "XML Buffer" temporary; ElementXPath: Text; AttributeName: Text): Text
    var
        TempXMLBufferAttribute: Record "XML Buffer" temporary;
    begin
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Type, TempXMLBuffer.Type::Element);
        TempXMLBuffer.SetRange(Path, ElementXPath);
        if TempXMLBuffer.FindFirst() then begin
            TempXMLBufferAttribute.Copy(TempXMLBuffer, true);
            TempXMLBufferAttribute.Reset();
            TempXMLBufferAttribute.SetRange("Parent Entry No.", TempXMLBuffer."Entry No.");
            TempXMLBufferAttribute.SetRange(Type, TempXMLBufferAttribute.Type::Attribute);
            TempXMLBufferAttribute.SetRange(Name, AttributeName);
            if TempXMLBufferAttribute.FindFirst() then
                exit(TempXMLBufferAttribute.Value);
        end;
        Error(AttributeNotFoundErr, AttributeName, ElementXPath);
    end;

    local procedure GetLastAttributeByPathWithError(var TempXMLBuffer: Record "XML Buffer" temporary; ElementXPath: Text; AttributeName: Text): Text
    var
        TempXMLBufferAttribute: Record "XML Buffer" temporary;
    begin
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Type, TempXMLBuffer.Type::Element);
        TempXMLBuffer.SetRange(Path, ElementXPath);
        if TempXMLBuffer.FindLast() then begin
            TempXMLBufferAttribute.Copy(TempXMLBuffer, true);
            TempXMLBufferAttribute.Reset();
            TempXMLBufferAttribute.SetRange("Parent Entry No.", TempXMLBuffer."Entry No.");
            TempXMLBufferAttribute.SetRange(Type, TempXMLBufferAttribute.Type::Attribute);
            TempXMLBufferAttribute.SetRange(Name, AttributeName);
            if TempXMLBufferAttribute.FindFirst() then
                exit(TempXMLBufferAttribute.Value);
        end;
        Error(AttributeNotFoundErr, AttributeName, ElementXPath);
    end;

    local procedure CreateCustomerWithAlternativeVAT(var AltCustVATReg: Record "Alt. Cust. VAT Reg."; var PostCode: Record "Post Code"): Code[20]
    var
        CountryRegion: Record "Country/Region";
        Customer: Record Customer;
    begin
        Customer.Get(CreateCustomer());
        LibraryERM.CreateCountryRegion(CountryRegion);
        CountryRegion."ISO Code" := 'IT';
        CountryRegion.Modify(true);
        LibraryERM.CreatePostCode(PostCode);
        PostCode.Validate("Country/Region Code", CountryRegion.Code);
        PostCode.Modify(true);
        Customer."Country/Region Code" := CountryRegion.Code;
        Customer."Post Code" := PostCode.Code;
        Customer.City := PostCode.City;
        Customer.County := PostCode.County;
        Customer."VAT Registration No." := 'IT12345678901';
        Customer.GLN := '';
        Customer."Use GLN in Electronic Document" := false;
        Customer.Modify(true);

        Clear(CountryRegion);
        LibraryERM.CreateCountryRegion(CountryRegion);
        CountryRegion."ISO Code" := 'DE';
        CountryRegion.Modify(true);
        LibraryAltCustVATReg.CreateAlternativeCustVATReg(
            AltCustVATReg, Customer."No.", CountryRegion.Code, 'DE123456789',
            Customer."Gen. Bus. Posting Group", Customer."VAT Bus. Posting Group");
        exit(Customer."No.");
    end;

    local procedure CreateAndPostSalesDocumentWithAlternativeVAT(DocumentType: Enum "Sales Document Type"): Code[20]
    var
        AltCustVATReg: Record "Alt. Cust. VAT Reg.";
        PostCode: Record "Post Code";
        SalesHeader: Record "Sales Header";
        CustomerNo: Code[20];
    begin
        CustomerNo := CreateCustomerWithAlternativeVAT(AltCustVATReg, PostCode);
        CreateSalesHeader(SalesHeader, DocumentType, CustomerNo, PostCode);
        SalesHeader.SetHideValidationDialog(true);
        SalesHeader.Validate("VAT Country/Region Code", AltCustVATReg."VAT Country/Region Code");
        SalesHeader.Modify(true);
        CreateSalesLine(SalesHeader, "Sales Line Type"::Item, false);
        VerifyBuyerVATCountries(SalesHeader."Bill-to Country/Region Code", SalesHeader."VAT Country/Region Code", 'DE');
        Assert.IsTrue(SalesHeader."Alt. VAT Registration No.", 'The alternative VAT registration must be selected before posting.');
        Assert.AreEqual(AltCustVATReg."VAT Registration No.", SalesHeader."VAT Registration No.", 'The document must use the selected alternative VAT number.');
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateServiceDocumentWithVATCountry(var ServiceHeader: Record "Service Header"; DocumentType: Enum "Service Document Type")
    var
        AltCustVATReg: Record "Alt. Cust. VAT Reg.";
        PostCode: Record "Post Code";
        CustomerNo: Code[20];
    begin
        CustomerNo := CreateCustomerWithAlternativeVAT(AltCustVATReg, PostCode);
        case DocumentType of
            DocumentType::Invoice:
                CreateServiceHeader(ServiceHeader, CustomerNo, PostCode);
            DocumentType::"Credit Memo":
                CreateServiceCrMemoHeader(ServiceHeader, CustomerNo, PostCode);
        end;
        ServiceHeader."VAT Country/Region Code" := AltCustVATReg."VAT Country/Region Code";
        ServiceHeader."VAT Registration No." := AltCustVATReg."VAT Registration No.";
        ServiceHeader.Modify(true);
        CreateServiceLine(ServiceHeader);
        VerifyBuyerVATCountries(ServiceHeader."Bill-to Country/Region Code", ServiceHeader."VAT Country/Region Code", 'DE');
    end;

    local procedure VerifyBuyerVATCountries(BillToCountryCode: Code[10]; VATCountryCode: Code[10]; ExpectedVATCountryISOCode: Code[2])
    var
        CountryRegion: Record "Country/Region";
    begin
        CountryRegion.Get(BillToCountryCode);
        Assert.AreEqual('IT', CountryRegion."ISO Code", 'The document bill-to country must remain Italian.');
        if ExpectedVATCountryISOCode = '' then
            Assert.AreEqual('', VATCountryCode, 'The document VAT country must remain blank to exercise the bill-to fallback.')
        else begin
            CountryRegion.Get(VATCountryCode);
            Assert.AreEqual(ExpectedVATCountryISOCode, CountryRegion."ISO Code", 'The document VAT country must match the fiscal registration.');
        end;
    end;

    local procedure VerifyBuyerVATWithItalianAddress(var TempXMLBuffer: Record "XML Buffer" temporary; ExpectedVATRegistrationNo: Text)
    var
        PartyPath: Text;
    begin
        PartyPath := '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:BuyerTradeParty';
        Assert.AreEqual(
            ExpectedVATRegistrationNo, GetNodeByPathWithError(TempXMLBuffer, PartyPath + '/ram:SpecifiedTaxRegistration/ram:ID'),
            'The buyer tax identifier must use the posted VAT number and fiscal country.');
        Assert.AreEqual(
            'VA', GetAttributeByPathWithError(TempXMLBuffer, PartyPath + '/ram:SpecifiedTaxRegistration/ram:ID', 'schemeID'),
            'The VAT tax-registration scheme must remain VA.');
        Assert.AreEqual(
            'IT', GetNodeByPathWithError(TempXMLBuffer, PartyPath + '/ram:PostalTradeAddress/ram:CountryID'),
            'The buyer postal country must remain Italian.');
        Assert.AreEqual(
            'EM', GetAttributeByPathWithError(TempXMLBuffer, PartyPath + '/ram:URIUniversalCommunication/ram:URIID', 'schemeID'),
            'The email endpoint scheme must remain unchanged.');
    end;

    local procedure VerifyBuyerVATWithCompanyCountry(var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        CountryRegion: Record "Country/Region";
        PartyPath: Text;
    begin
        CountryRegion.Get(CompanyInformation."Country/Region Code");
        PartyPath := '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:BuyerTradeParty';
        Assert.AreEqual(
            CountryRegion."ISO Code" + '123456789', GetNodeByPathWithError(TempXMLBuffer, PartyPath + '/ram:SpecifiedTaxRegistration/ram:ID'),
            'The existing domestic buyer VAT prefix must be retained.');
        Assert.AreEqual(
            CountryRegion."ISO Code", GetNodeByPathWithError(TempXMLBuffer, PartyPath + '/ram:PostalTradeAddress/ram:CountryID'),
            'The existing domestic buyer postal country must be retained.');
    end;

    local procedure CreateAndPostSalesDocument(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"; InvoiceDiscount: Boolean): Code[20];
    var
        SalesHeader: Record "Sales Header";
    begin
        SalesHeader.Get(DocumentType, CreateSalesDocumentWithLine(DocumentType, LineType, InvoiceDiscount));
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostInvoiceFromTwoShipmentsWithDifferentShipmentDates(FirstShipmentDate: Date; SecondShipmentDate: Date): Code[20]
    var
        SalesHeader: Record "Sales Header";
        InvoiceSalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesShipmentLine: Record "Sales Shipment Line";
        SalesGetShipment: Codeunit "Sales-Get Shipment";
    begin
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Order);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        LibrarySales.FindFirstSalesLine(SalesLine, SalesHeader);
        SalesLine.Validate("Shipment Date", FirstShipmentDate);
        SalesLine.Validate("Qty. to Ship", Round(SalesLine.Quantity / 2, 1));
        SalesLine.Modify(true);
        LibrarySales.PostSalesDocument(SalesHeader, true, false);

        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        LibrarySales.ReopenSalesDocument(SalesHeader);
        SalesLine.Find();
        SalesLine.Validate("Shipment Date", SecondShipmentDate);
        SalesLine.Modify(true);
        LibrarySales.PostSalesDocument(SalesHeader, true, false);

        CreateSalesHeader(InvoiceSalesHeader, "Sales Document Type"::Invoice, SalesHeader."Sell-to Customer No.");
        SalesShipmentLine.SetRange("Order No.", SalesHeader."No.");
        SalesGetShipment.SetSalesHeader(InvoiceSalesHeader);
        SalesGetShipment.CreateInvLines(SalesShipmentLine);
        exit(LibrarySales.PostSalesDocument(InvoiceSalesHeader, false, true));
    end;

    local procedure LinkServiceInvoiceLineToSalesShipmentLineKeys(ServiceInvoiceNo: Code[20])
    var
        ServiceInvoiceLine: Record "Service Invoice Line";
        SalesShipmentLine: Record "Sales Shipment Line";
    begin
        SalesShipmentLine.Init();
        SalesShipmentLine."Document No." := LibraryUtility.GenerateGUID();
        SalesShipmentLine."Line No." := 10000;
        SalesShipmentLine."Shipment Date" := CalcDate('<-1D>', WorkDate());
        SalesShipmentLine.Insert(false);

        ServiceInvoiceLine.SetRange("Document No.", ServiceInvoiceNo);
        ServiceInvoiceLine.ModifyAll("Shipment No.", SalesShipmentLine."Document No.", false);
        ServiceInvoiceLine.ModifyAll("Shipment Line No.", SalesShipmentLine."Line No.", false);
    end;

    local procedure CreateAndPostSalesDocumentWithItemReference(DocumentType: Enum "Sales Document Type"; ItemReferenceNo: Code[50]): Code[20]
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        SalesHeader.Get(DocumentType, CreateSalesDocumentWithLine(DocumentType, Enum::"Sales Line Type"::Item, false));
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        SalesLine.FindFirst();
        SalesLine."Item Reference No." := ItemReferenceNo;
        SalesLine.Modify();
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostSalesInvoiceFromOrder(): Code[20]
    var
        SalesHeader: Record "Sales Header";
    begin
        SalesHeader.Get("Sales Document Type"::Order, CreateSalesDocumentWithLine("Sales Document Type"::Order, Enum::"Sales Line Type"::Item, false));
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostSalesCrMemoFromReturnOrder(): Code[20]
    var
        SalesHeader: Record "Sales Header";
    begin
        SalesHeader.Get("Sales Document Type"::"Return Order", CreateSalesDocumentWithLine("Sales Document Type"::"Return Order", Enum::"Sales Line Type"::Item, false));
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostSalesDocumentWithoutPhone(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"): Code[20]
    var
        SalesHeader: Record "Sales Header";
    begin
        SalesHeader.Get(DocumentType, CreateSalesDocumentWithoutPhone(DocumentType, LineType));
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostSalesDocumentWithoutContact(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"): Code[20]
    var
        SalesHeader: Record "Sales Header";
    begin
        SalesHeader.Get(DocumentType, CreateSalesDocumentWithoutContact(DocumentType, LineType));
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostSalesDocumentWithTwoLines(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"; InvoiceDiscount: Boolean): Code[20];
    var
        SalesHeader: Record "Sales Header";
    begin
        SalesHeader.Get(DocumentType, CreateSalesDocumentWithTwoLine(DocumentType, LineType, InvoiceDiscount));
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostSalesDocumentWithTwoLinesLineDiscount(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"; InvoiceDiscount: Boolean): Code[20];
    var
        SalesHeader: Record "Sales Header";
    begin
        SalesHeader.Get(DocumentType, CreateSalesDocumentWithTwoLineLineDiscount(DocumentType, LineType, InvoiceDiscount));
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostSalesDocumentWithRespCenter(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"; RespCenterCode: Code[10]): Code[20];
    var
        SalesHeader: Record "Sales Header";
    begin
        SalesHeader.Get(DocumentType, CreateSalesDocumentWithLine(DocumentType, LineType, false, RespCenterCode));
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostSalesDocumentWithDocumentDate(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"; DocumentDate: Date): Code[20];
    var
        SalesHeader: Record "Sales Header";
    begin
        CreateSalesHeader(SalesHeader, DocumentType);
        SalesHeader.Validate("Posting Date", WorkDate());
        SalesHeader.Validate("Document Date", DocumentDate);
        SalesHeader.Modify(true);
        CreateSalesLine(SalesHeader, LineType, false);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostSalesDocumentWithBankAccount(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"; BankAccountCode: Code[20]): Code[20];
    var
        SalesHeader: Record "Sales Header";
    begin
        CreateSalesHeader(SalesHeader, DocumentType);
        SalesHeader.Validate("Company Bank Account Code", BankAccountCode);
        SalesHeader.Modify(true);
        CreateSalesLine(SalesHeader, LineType, false);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateCreditorBankAccount(): Code[20]
    var
        BankAccount: Record "Bank Account";
    begin
        LibraryERM.CreateBankAccount(BankAccount);
        BankAccount.IBAN := LibraryUtility.GenerateMOD97CompliantCode();
        BankAccount."SWIFT Code" := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(BankAccount."SWIFT Code"));
        BankAccount.Validate("Creditor No.", LibraryUtility.GenerateRandomCode(BankAccount.FieldNo("Creditor No."), Database::"Bank Account"));
        BankAccount.Modify(true);
        exit(BankAccount."No.");
    end;

    local procedure CreateAndPostSalesInvoiceWithDirectDebit(var SEPADirectDebitMandate: Record "SEPA Direct Debit Mandate"; var CustomerBankAccount: Record "Customer Bank Account"; var CompanyBankAccountCode: Code[20]): Code[20]
    var
        SalesHeader: Record "Sales Header";
        PaymentMethodCode: Code[10];
        CustomerNo: Code[20];
    begin
        PaymentMethodCode := LibraryEDocDE.CreateDirectDebitPaymentMethod();
        CustomerNo := LibraryEDocDE.AddDirectDebitMandateToCustomer(SEPADirectDebitMandate, CustomerBankAccount, CreateCustomer(), PaymentMethodCode);
        CompanyBankAccountCode := CreateCreditorBankAccount();
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, CustomerNo);
        SalesHeader.Validate("Payment Method Code", PaymentMethodCode);
        SalesHeader.Validate("Company Bank Account Code", CompanyBankAccountCode);
        SalesHeader.Validate("Direct Debit Mandate ID", SEPADirectDebitMandate.ID);
        SalesHeader.Modify(true);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostServiceInvoiceWithDirectDebit(var SEPADirectDebitMandate: Record "SEPA Direct Debit Mandate"; var CustomerBankAccount: Record "Customer Bank Account"; var CompanyBankAccountCode: Code[20]): Code[20]
    var
        ServiceHeader: Record "Service Header";
        PaymentMethodCode: Code[10];
        CustomerNo: Code[20];
    begin
        PaymentMethodCode := LibraryEDocDE.CreateDirectDebitPaymentMethod();
        CustomerNo := LibraryEDocDE.AddDirectDebitMandateToCustomer(SEPADirectDebitMandate, CustomerBankAccount, CreateCustomer(), PaymentMethodCode);
        CompanyBankAccountCode := CreateCreditorBankAccount();
        CreateServiceHeader(ServiceHeader, CustomerNo);
        ServiceHeader.Validate("Payment Method Code", PaymentMethodCode);
        ServiceHeader.Validate("Company Bank Account Code", CompanyBankAccountCode);
        ServiceHeader.Validate("Direct Debit Mandate ID", SEPADirectDebitMandate.ID);
        ServiceHeader.Modify(true);
        CreateServiceLine(ServiceHeader);
        exit(PostServiceDocument(ServiceHeader));
    end;

    local procedure CreateAndPostSalesDocumentForCustomer(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"; CustomerNo: Code[20]): Code[20];
    var
        SalesHeader: Record "Sales Header";
    begin
        CreateSalesHeader(SalesHeader, DocumentType, CustomerNo);
        CreateSalesLine(SalesHeader, LineType, false);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostServiceDocument(): Code[20]
    var
        ServiceHeader: Record "Service Header";
    begin
        ServiceHeader.Get(ServiceHeader."Document Type"::Invoice, CreateServiceDocumentWithLine());
        exit(PostServiceDocument(ServiceHeader));
    end;

    local procedure CreateAndPostServiceDocumentWithDocumentDate(DocumentDate: Date): Code[20]
    var
        ServiceHeader: Record "Service Header";
    begin
        ServiceHeader.Get(ServiceHeader."Document Type"::Invoice, CreateServiceDocumentWithLine());
        ServiceHeader.Validate("Document Date", DocumentDate);
        ServiceHeader.Modify(true);
        exit(PostServiceDocument(ServiceHeader));
    end;

    local procedure CreateAndPostServiceDocumentWithTwoLines(): Code[20]
    var
        ServiceHeader: Record "Service Header";
    begin
        ServiceHeader.Get(ServiceHeader."Document Type"::Invoice, CreateServiceDocumentWithTwoLines());
        exit(PostServiceDocument(ServiceHeader));
    end;

    local procedure CreateAndPostServiceDocumentWithRespCenter(RespCenterCode: Code[10]): Code[20]
    var
        ServiceHeader: Record "Service Header";
    begin
        ServiceHeader.Get(ServiceHeader."Document Type"::Invoice, CreateServiceDocumentWithLine());
        ServiceHeader.Validate("Responsibility Center", RespCenterCode);
        ServiceHeader.Modify(true);
        exit(PostServiceDocument(ServiceHeader));
    end;

    local procedure PostServiceDocument(var ServiceHeader: Record "Service Header"): Code[20]
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
    begin
        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);
        LibraryService.FindServiceInvoiceHeader(ServiceInvoiceHeader, ServiceHeader."No.");
        exit(ServiceInvoiceHeader."No.");
    end;

    local procedure CreateAndPostServiceCrMemoDocument(): Code[20]
    var
        ServiceHeader: Record "Service Header";
    begin
        ServiceHeader.Get(ServiceHeader."Document Type"::"Credit Memo", CreateServiceCrMemoDocumentWithLine());
        exit(PostServiceCrMemoDocument(ServiceHeader));
    end;

    local procedure CreateAndPostServiceCrMemoDocumentWithTwoLines(): Code[20]
    var
        ServiceHeader: Record "Service Header";
    begin
        ServiceHeader.Get(ServiceHeader."Document Type"::"Credit Memo", CreateServiceCrMemoDocumentWithTwoLines());
        exit(PostServiceCrMemoDocument(ServiceHeader));
    end;

    local procedure CreateAndPostServiceCrMemoDocumentWithRespCenter(RespCenterCode: Code[10]): Code[20]
    var
        ServiceHeader: Record "Service Header";
    begin
        ServiceHeader.Get(ServiceHeader."Document Type"::"Credit Memo", CreateServiceCrMemoDocumentWithLine());
        ServiceHeader.Validate("Responsibility Center", RespCenterCode);
        ServiceHeader.Modify(true);
        exit(PostServiceCrMemoDocument(ServiceHeader));
    end;

    local procedure PostServiceCrMemoDocument(var ServiceHeader: Record "Service Header"): Code[20]
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
    begin
        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);
        ServiceCrMemoHeader.FindLast();
        exit(ServiceCrMemoHeader."No.");
    end;

    local procedure CreatePurchDocument(var PurchaseHeader: Record "Purchase Header"; DocumentType: Enum "Purchase Document Type")
    var
        PurchaseLine: Record "Purchase Line";
    begin
        CreatePurchHeader(PurchaseHeader, DocumentType);
        LibraryPurchase.CreatePurchaseLine(
          PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, LibraryInventory.CreateItemNo(), LibraryRandom.RandDecInRange(10, 20, 5));
        PurchaseLine.Validate("Direct Unit Cost", LibraryRandom.RandDec(50, 5));
        PurchaseLine.Modify(true);
    end;

    local procedure CreatePurchHeader(var PurchaseHeader: Record "Purchase Header"; DocumentType: Enum "Purchase Document Type")
    var
        Vendor: Record Vendor;
    begin
        LibraryPurchase.CreateVendor(Vendor);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, DocumentType, Vendor."No.");
        PurchaseHeader.Validate("Vendor Invoice No.", PurchaseHeader."No.");
        PurchaseHeader.Modify(true);
    end;

    local procedure CreateSalesDocumentWithLine(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"; InvoiceDiscount: Boolean): Code[20]
    begin
        exit(CreateSalesDocumentWithLine(DocumentType, LineType, InvoiceDiscount, ''));
    end;

    local procedure PostGLSalesInvoiceWithUnitOfMeasure(UoMCode: Code[10]): Code[20]
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        SalesHeader.Get("Sales Document Type"::Invoice, CreateSalesDocumentWithLine("Sales Document Type"::Invoice, "Sales Line Type"::"G/L Account", false));
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.FindFirst();
        SalesLine.Validate("Unit of Measure Code", UoMCode);
        SalesLine.Modify(true);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateSalesDocumentWithoutPhone(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"): Code[20]
    var
        SalesHeader: Record "Sales Header";
    begin
        CreateSalesHeader(SalesHeader, DocumentType);
        SalesHeader.Validate("Sell-to Phone No.", '');
        SalesHeader.Modify(true);
        CreateSalesLine(SalesHeader, LineType, false);
        exit(SalesHeader."No.");
    end;

    local procedure CreateSalesDocumentWithoutContact(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"): Code[20]
    var
        SalesHeader: Record "Sales Header";
    begin
        CreateSalesHeader(SalesHeader, DocumentType);
        SalesHeader.SetHideValidationDialog(true);
        SalesHeader.Validate("Sell-to Contact", '');
        SalesHeader.SetHideValidationDialog(false);
        SalesHeader.Modify(true);
        CreateSalesLine(SalesHeader, LineType, false);
        exit(SalesHeader."No.");
    end;

    local procedure CreateSalesDocumentWithLine(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"; InvoiceDiscount: Boolean; RespCenterCode: Code[20]): Code[20]
    var
        SalesHeader: Record "Sales Header";
    begin
        CreateSalesHeader(SalesHeader, DocumentType);
        if RespCenterCode <> '' then begin
            SalesHeader.Validate("Responsibility Center", RespCenterCode);
            SalesHeader.Modify(true);
        end;
        CreateSalesLine(SalesHeader, LineType, false);

        if InvoiceDiscount then
            ApplyInvoiceDiscount(SalesHeader);
        exit(SalesHeader."No.");
    end;

    local procedure CreateSalesDocumentWithTwoLine(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"; InvoiceDiscount: Boolean): Code[20];
    var
        SalesHeader: Record "Sales Header";
    begin
        CreateSalesHeader(SalesHeader, DocumentType);
        CreateSalesLine(SalesHeader, LineType, false);
        CreateSalesLine(SalesHeader, LineType, false);

        if InvoiceDiscount then
            ApplyInvoiceDiscount(SalesHeader);
        exit(SalesHeader."No.");
    end;

    local procedure CreateSalesDocumentWithTwoLineLineDiscount(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"; InvoiceDiscount: Boolean): Code[20];
    var
        SalesHeader: Record "Sales Header";
    begin
        CreateSalesHeader(SalesHeader, DocumentType);
        CreateSalesLine(SalesHeader, LineType, false);
        CreateSalesLine(SalesHeader, LineType, true);

        if InvoiceDiscount then
            ApplyInvoiceDiscount(SalesHeader);
        exit(SalesHeader."No.");
    end;

    local procedure ApplyInvoiceDiscount(SalesHeader: Record "Sales Header");
    var
        SalesCalcDiscountByType: Codeunit "Sales - Calc Discount By Type";
    begin
        LibrarySales.SetCalcInvDiscount(true);
        SalesHeader.CalcFields(Amount);
        SalesCalcDiscountByType.ApplyInvDiscBasedOnAmt(SalesHeader.Amount / 2, SalesHeader);
    end;

    local procedure CreateSalesHeader(var SalesHeader: Record "Sales Header"; DocumentType: Enum "Sales Document Type");
    begin
        CreateSalesHeader(SalesHeader, DocumentType, CreateCustomer());
    end;

    local procedure CreateSalesHeader(var SalesHeader: Record "Sales Header"; DocumentType: Enum "Sales Document Type"; CustomerNo: Code[20]);
    var
        PostCode: Record "Post Code";
    begin
        LibraryERM.FindPostCode(PostCode);
        CreateSalesHeader(SalesHeader, DocumentType, CustomerNo, PostCode);
    end;

    local procedure CreateSalesHeader(var SalesHeader: Record "Sales Header"; DocumentType: Enum "Sales Document Type"; CustomerNo: Code[20]; PostCode: Record "Post Code")
    var
        PaymentMethod: Record "Payment Method";
        PaymentTermsCode: Code[10];
    begin
        PaymentTermsCode := LibraryERM.FindPaymentTermsCode();
        LibraryERM.FindPaymentMethod(PaymentMethod);
        LibrarySales.CreateSalesHeader(SalesHeader, DocumentType, CustomerNo);
        SalesHeader.Validate("Sell-to Contact", SalesHeader."No.");
        SalesHeader.Validate("Bill-to Address", LibraryUtility.GenerateGUID());
        SalesHeader.Validate("Bill-to City", PostCode.City);
        SalesHeader.Validate("Ship-to Address", LibraryUtility.GenerateGUID());
        SalesHeader.Validate("Ship-to City", PostCode.City);
        SalesHeader.Validate("Sell-to Address", LibraryUtility.GenerateGUID());
        SalesHeader.Validate("Sell-to City", PostCode.City);
        SalesHeader.Validate("Sell-to Phone No.", LibraryUtility.GenerateRandomPhoneNo());
        SalesHeader.Validate("Your Reference", LibraryUtility.GenerateRandomText(20));
        SalesHeader.Validate("Payment Terms Code", PaymentTermsCode);
        SalesHeader.Validate("Payment Method Code", PaymentMethod.Code);
        SalesHeader.Validate("Due Date", LibraryRandom.RandDate(LibraryRandom.RandIntInRange(5, 10)));
        SalesHeader.Modify(true);
    end;

    local procedure CreateCustomer(): Code[20];
    var
        Customer: Record Customer;
    begin
        Customer.DeleteAll();
        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("Country/Region Code", CompanyInformation."Country/Region Code");
        Customer.Validate("VAT Registration No.", LibraryERM.GenerateVATRegistrationNo(Customer."Country/Region Code"));
        Customer.Validate("E-Invoice Routing No.", LibraryEDocDE.CreateValidRoutingNo());
        Customer.Validate("E-Mail", LibraryUtility.GenerateRandomEmail());
        Customer.Modify(true);
        exit(Customer."No.")
    end;

    local procedure CreateCustomerWithoutRoutingNo(): Code[20]
    var
        Customer: Record Customer;
    begin
        Customer.Get(CreateCustomer());
        Customer."E-Invoice Routing No." := '';
        Customer.Modify(true);
        exit(Customer."No.");
    end;

    local procedure CreateCustomerWithGLN(GLN: Code[13]; UseGLNInElectronicDocument: Boolean): Code[20]
    var
        Customer: Record Customer;
    begin
        Customer.Get(CreateCustomer());
        Customer.GLN := GLN;
        Customer."Use GLN in Electronic Document" := UseGLNInElectronicDocument;
        Customer.Modify(true);
        exit(Customer."No.");
    end;

    local procedure CreateAndPostSalesInvoiceForCustomerWithRegistrationNo(RegistrationNo: Text[50]): Code[20]
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
    begin
        Customer.Get(CreateCustomer());
        Customer.GLN := '';
        Customer."Use GLN in Electronic Document" := false;
        Customer."VAT Registration No." := '';
        Customer."Registration Number" := RegistrationNo;
        Customer."Use Reg. No. in E-Document" := true;
        Customer.Modify(true);
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, Customer."No.");
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostSalesInvoiceForCustomerWithGLNAndShipToGLN(GLN: Code[13]; NewShipToGLN: Code[13]; UseGLNInElectronicDocument: Boolean): Code[20]
    var
        SalesHeader: Record "Sales Header";
        ShipToAddress: Record "Ship-to Address";
        CustomerNo: Code[20];
    begin
        CustomerNo := CreateCustomerWithGLN(GLN, UseGLNInElectronicDocument);
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, CustomerNo);
        LibrarySales.CreateShipToAddress(ShipToAddress, CustomerNo);
        ShipToAddress.GLN := NewShipToGLN;
        ShipToAddress.Modify(true);
        SalesHeader.Validate("Ship-to Code", ShipToAddress.Code);
        SalesHeader.Modify(true);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostSalesCrMemoForCustomerWithGLN(GLN: Code[13]): Code[20]
    var
        SalesHeader: Record "Sales Header";
    begin
        CreateSalesHeader(SalesHeader, "Sales Document Type"::"Credit Memo", CreateCustomerWithGLN(GLN, true));
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostSalesDocumentWithShipToCode(DocumentType: Enum "Sales Document Type"; var ShipToAddress: Record "Ship-to Address"): Code[20]
    var
        SalesHeader: Record "Sales Header";
        CustomerNo: Code[20];
    begin
        CustomerNo := CreateCustomer();
        CreateShipToAddressWithFullAddress(ShipToAddress, CustomerNo);
        CreateSalesHeader(SalesHeader, DocumentType, CustomerNo);
        SalesHeader.Validate("Ship-to Code", ShipToAddress.Code);
        // Credit documents do not copy the address from the Ship-to Code
        if SalesHeader.IsCreditDocType() then
            SetShipToAddress(SalesHeader, ShipToAddress);
        SalesHeader.Modify(true);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        ResetSalesPostingNoSeriesDateUsage();
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostServiceInvoiceWithShipToCode(var ShipToAddress: Record "Ship-to Address"): Code[20]
    var
        ServiceHeader: Record "Service Header";
        CustomerNo: Code[20];
    begin
        CustomerNo := CreateCustomer();
        CreateShipToAddressWithFullAddress(ShipToAddress, CustomerNo);
        CreateServiceHeader(ServiceHeader, CustomerNo);
        ServiceHeader.Validate("Ship-to Code", ShipToAddress.Code);
        ServiceHeader.Modify(true);
        CreateServiceLine(ServiceHeader);
        ResetServicePostingNoSeriesDateUsage();
        exit(PostServiceDocument(ServiceHeader));
    end;

    local procedure CreateAndPostServiceCrMemoWithShipToCode(var ShipToAddress: Record "Ship-to Address"): Code[20]
    var
        ServiceHeader: Record "Service Header";
        CustomerNo: Code[20];
    begin
        CustomerNo := CreateCustomer();
        CreateShipToAddressWithFullAddress(ShipToAddress, CustomerNo);
        CreateServiceCrMemoHeader(ServiceHeader, CustomerNo);
        ServiceHeader.Validate("Ship-to Code", ShipToAddress.Code);
        // Credit memos do not copy the address from the Ship-to Code
        ServiceHeader.SetShipToAddress(
            ShipToAddress.Name, '', ShipToAddress.Address, ShipToAddress."Address 2",
            ShipToAddress.City, ShipToAddress."Post Code", '', ShipToAddress."Country/Region Code");
        ServiceHeader.Modify(true);
        CreateServiceLine(ServiceHeader);
        ResetServicePostingNoSeriesDateUsage();
        exit(PostServiceCrMemoDocument(ServiceHeader));
    end;

    local procedure CreateShipToAddressWithFullAddress(var ShipToAddress: Record "Ship-to Address"; CustomerNo: Code[20])
    begin
        LibrarySales.CreateShipToAddress(ShipToAddress, CustomerNo);
        InitShipToAddressValues(ShipToAddress);
        ShipToAddress.Modify(true);
    end;

    local procedure InitShipToAddressValues(var ShipToAddress: Record "Ship-to Address")
    var
        PostCode: Record "Post Code";
    begin
        // Every value differs from the Sell-to values set by CreateSalesHeader and CreateServiceHeader
        LibraryERM.CreatePostCode(PostCode);
        ShipToAddress.Name := LibraryUtility.GenerateGUID();
        ShipToAddress.Address := LibraryUtility.GenerateGUID();
        ShipToAddress."Address 2" := LibraryUtility.GenerateGUID();
        ShipToAddress."Post Code" := PostCode.Code;
        ShipToAddress.City := PostCode.City;
        ShipToAddress."Country/Region Code" := FindCountryRegionWithISOCodeOtherThan(CompanyInformation."Country/Region Code");
    end;

    local procedure SetShipToAddress(var SalesHeader: Record "Sales Header"; ShipToAddress: Record "Ship-to Address")
    begin
        SalesHeader.SetShipToAddress(
            ShipToAddress.Name, '', ShipToAddress.Address, ShipToAddress."Address 2",
            ShipToAddress.City, ShipToAddress."Post Code", '', ShipToAddress."Country/Region Code");
    end;

    local procedure FindCountryRegionWithISOCodeOtherThan(CountryRegionCode: Code[10]): Code[10]
    var
        CountryRegion: Record "Country/Region";
    begin
        CountryRegion.SetFilter(Code, '<>%1', CountryRegionCode);
#pragma warning disable AA0210
        CountryRegion.SetFilter("ISO Code", '<>%1', '');
#pragma warning restore AA0210
        CountryRegion.FindFirst();
        exit(CountryRegion.Code);
    end;

    local procedure CustomerGLN(): Code[13]
    begin
        exit('4313205158428');
    end;

    local procedure ShipToGLN(): Code[13]
    begin
        exit('1234567890128');
    end;

    local procedure CreateResponsibilityCenter(var ResponsibilityCenter: Record "Responsibility Center")
    begin
        ResponsibilityCenter.Init();
        ResponsibilityCenter.Validate(Code, LibraryUtility.GenerateRandomCode(ResponsibilityCenter.FieldNo(Code), DATABASE::"Responsibility Center"));
        ResponsibilityCenter.Validate(Name, ResponsibilityCenter.Code);  // Validating Code as Name because value is not important.
        ResponsibilityCenter.Insert(true);
        ResponsibilityCenter.Address := CopyStr(LibraryUtility.GenerateRandomText(10), 1, MaxStrLen(ResponsibilityCenter.Address));
        ResponsibilityCenter."Address 2" := CopyStr(LibraryUtility.GenerateRandomText(10), 1, MaxStrLen(ResponsibilityCenter."Address 2"));
        ResponsibilityCenter."Post Code" := CopyStr(LibraryUtility.GenerateRandomText(10), 1, MaxStrLen(ResponsibilityCenter."Post Code"));
        ResponsibilityCenter.City := CopyStr(LibraryUtility.GenerateRandomText(10), 1, MaxStrLen(ResponsibilityCenter.City));
        ResponsibilityCenter."Country/Region Code" := CompanyInformation."Country/Region Code";
        ResponsibilityCenter.Modify(true);
    end;

    local procedure CreateSalesLine(SalesHeader: Record "Sales Header"; LineType: Enum "Sales Line Type"; LineDiscount: Boolean);
    var
        SalesLine: Record "Sales Line";
        UnitOfMeasure: Record "Unit of Measure";
        LineNo: Code[20];
    begin
        LibraryInventory.CreateUnitOfMeasureCode(UnitOfMeasure);
        UnitOfMeasure."International Standard Code" := LibraryUtility.GenerateGUID();
        UnitOfMeasure.Modify(true);
        if LineType = LineType::"G/L Account" then
            LineNo := LibraryERM.CreateGLAccountWithSalesSetup()
        else
            LineNo := LibraryInventory.CreateItemNo();
        LibrarySales.CreateSalesLine(
        SalesLine, SalesHeader, LineType, LineNo, LibraryRandom.RandDecInRange(10, 20, 5));
        SalesLine.Validate("Unit Price", LibraryRandom.RandDecInRange(100, 200, 5));
        SalesLine.Validate("Unit of Measure", UnitOfMeasure.Code);
        SalesLine.Validate("Tax Category", TaxCategoryStandardTok);
        if LineDiscount then
            SalesLine.Validate("Line Discount %", LibraryRandom.RandDecInRange(10, 20, 5));
        SalesLine.Modify(true);
    end;

    local procedure SetItemGTIN(SalesInvoiceHeader: Record "Sales Invoice Header"; GTIN: Code[14])
    var
        SalesInvoiceLine: Record "Sales Invoice Line";
    begin
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.SetRange(Type, SalesInvoiceLine.Type::Item);
        SalesInvoiceLine.FindFirst();
        SetItemGTIN(SalesInvoiceLine."No.", GTIN);
    end;

    local procedure SetItemGTIN(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; GTIN: Code[14])
    var
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
    begin
        SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesCrMemoLine.FindFirst();
        SetItemGTIN(SalesCrMemoLine."No.", GTIN);
    end;

    local procedure SetItemGTIN(ItemNo: Code[20]; GTIN: Code[14])
    var
        Item: Record Item;
    begin
        Item.Get(ItemNo);
        Item.Validate(GTIN, GTIN);
        Item.Modify(true);
    end;

    local procedure CreateServiceDocumentWithLine(): Code[20]
    var
        ServiceHeader: Record "Service Header";
    begin
        CreateServiceHeader(ServiceHeader);
        CreateServiceLine(ServiceHeader);
        exit(ServiceHeader."No.");
    end;

    local procedure CreateServiceDocumentWithTwoLines(): Code[20]
    var
        ServiceHeader: Record "Service Header";
    begin
        CreateServiceHeader(ServiceHeader);
        CreateServiceLine(ServiceHeader);
        CreateServiceLine(ServiceHeader);
        exit(ServiceHeader."No.");
    end;

    local procedure CreateServiceHeader(var ServiceHeader: Record "Service Header")
    begin
        CreateServiceHeader(ServiceHeader, CreateCustomer());
    end;

    local procedure CreateServiceHeader(var ServiceHeader: Record "Service Header"; CustomerNo: Code[20])
    var
        PostCode: Record "Post Code";
    begin
        LibraryERM.FindPostCode(PostCode);
        CreateServiceHeader(ServiceHeader, CustomerNo, PostCode);
    end;

    local procedure CreateServiceHeader(var ServiceHeader: Record "Service Header"; CustomerNo: Code[20]; PostCode: Record "Post Code")
    var
        PaymentTermsCode: Code[10];
    begin
        PaymentTermsCode := LibraryERM.FindPaymentTermsCode();
        LibraryService.CreateServiceHeader(ServiceHeader, ServiceHeader."Document Type"::Invoice, CustomerNo);
        ServiceHeader.Validate("Bill-to Address", LibraryUtility.GenerateGUID());
        ServiceHeader.Validate("Bill-to City", PostCode.City);
        ServiceHeader.Validate("Ship-to Address", LibraryUtility.GenerateGUID());
        ServiceHeader.Validate("Ship-to City", PostCode.City);
        ServiceHeader.Validate(Address, LibraryUtility.GenerateGUID());
        ServiceHeader.Validate(City, PostCode.City);
        ServiceHeader.Validate("Your Reference", LibraryUtility.GenerateRandomText(20));
        ServiceHeader.Validate("Payment Terms Code", PaymentTermsCode);
        ServiceHeader.Modify(true);
    end;

    local procedure CreateServiceLine(ServiceHeader: Record "Service Header")
    var
        ServiceLine: Record "Service Line";
        UnitOfMeasure: Record "Unit of Measure";
    begin
        LibraryInventory.CreateUnitOfMeasureCode(UnitOfMeasure);
        UnitOfMeasure."International Standard Code" := LibraryUtility.GenerateGUID();
        UnitOfMeasure.Modify(true);
        LibraryService.CreateServiceLine(ServiceLine, ServiceHeader, ServiceLine.Type::Item, LibraryInventory.CreateItemNo());
        ServiceLine.Validate(Quantity, LibraryRandom.RandDecInRange(10, 20, 2));
        ServiceLine.Validate("Unit Price", LibraryRandom.RandDecInRange(100, 200, 2));
        ServiceLine.Validate("Unit of Measure", UnitOfMeasure.Code);
        ServiceLine.Modify(true);
    end;

    local procedure CreateServiceCrMemoDocumentWithLine(): Code[20]
    var
        ServiceHeader: Record "Service Header";
    begin
        CreateServiceCrMemoHeader(ServiceHeader);
        CreateServiceLine(ServiceHeader);
        exit(ServiceHeader."No.");
    end;

    local procedure CreateServiceCrMemoDocumentWithTwoLines(): Code[20]
    var
        ServiceHeader: Record "Service Header";
    begin
        CreateServiceCrMemoHeader(ServiceHeader);
        CreateServiceLine(ServiceHeader);
        CreateServiceLine(ServiceHeader);
        exit(ServiceHeader."No.");
    end;

    local procedure CreateServiceCrMemoHeader(var ServiceHeader: Record "Service Header")
    begin
        CreateServiceCrMemoHeader(ServiceHeader, CreateCustomer());
    end;

    local procedure CreateServiceCrMemoHeader(var ServiceHeader: Record "Service Header"; CustomerNo: Code[20])
    var
        PostCode: Record "Post Code";
    begin
        LibraryERM.FindPostCode(PostCode);
        CreateServiceCrMemoHeader(ServiceHeader, CustomerNo, PostCode);
    end;

    local procedure CreateServiceCrMemoHeader(var ServiceHeader: Record "Service Header"; CustomerNo: Code[20]; PostCode: Record "Post Code")
    var
        PaymentTermsCode: Code[10];
    begin
        PaymentTermsCode := LibraryERM.FindPaymentTermsCode();
        LibraryService.CreateServiceHeader(ServiceHeader, ServiceHeader."Document Type"::"Credit Memo", CustomerNo);
        ServiceHeader.Validate("Bill-to Address", LibraryUtility.GenerateGUID());
        ServiceHeader.Validate("Bill-to City", PostCode.City);
        ServiceHeader.Validate("Ship-to Address", LibraryUtility.GenerateGUID());
        ServiceHeader.Validate("Ship-to City", PostCode.City);
        ServiceHeader.Validate(Address, LibraryUtility.GenerateGUID());
        ServiceHeader.Validate(City, PostCode.City);
        ServiceHeader.Validate("Your Reference", LibraryUtility.GenerateRandomText(20));
        ServiceHeader.Validate("Payment Terms Code", PaymentTermsCode);
        ServiceHeader.Modify(true);
    end;

    local procedure CheckServiceHeader(ServiceHeader: Record "Service Header")
    var
        SourceDocumentHeader: RecordRef;
    begin
        SourceDocumentHeader.GetTable(ServiceHeader);
        ZUGFeRDFormat.Check(SourceDocumentHeader, EDocumentService, "E-Document Processing Phase"::Release);
    end;

    local procedure VerifyCustomerVATRegNoRequiredBySubscriber(CustomerNo: Code[20]; IncomingSkipCustomerVATRegNoCheck: Boolean)
    begin
        Assert.ExpectedError(StrSubstNo(MissingCustomerIdentifierErr, CustomerNo));
        Assert.ExpectedErrorCode('Dialog');
        Assert.IsTrue(IncomingSkipCustomerVATRegNoCheck, 'With a routing number, the subscriber must receive a true skip flag.');
    end;

    local procedure CheckSalesHeader(SalesHeader: Record "Sales Header")
    var
        SourceDocumentHeader: RecordRef;
    begin
        SourceDocumentHeader.GetTable(SalesHeader);
        ZUGFeRDFormat.Check(SourceDocumentHeader, EDocumentService, "E-Document Processing Phase"::Release);
    end;

    local procedure CreateSalespersonWithContactInfo(var SalespersonPurchaser: Record "Salesperson/Purchaser")
    begin
        LibrarySales.CreateSalesperson(SalespersonPurchaser);
        SalespersonPurchaser.Validate(Name, CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(SalespersonPurchaser.Name)));
        SalespersonPurchaser.Validate("Phone No.", Format(LibraryRandom.RandIntInRange(1000000, 9999999)));
        SalespersonPurchaser.Validate("E-Mail", LibraryUtility.GenerateRandomEmail());
        SalespersonPurchaser.Modify(true);
    end;

    local procedure CreateSalesInvoiceWithSalesperson(var SalesHeader: Record "Sales Header"; SalespersonCode: Code[20])
    begin
        SalesHeader.Get("Sales Document Type"::Invoice, CreateSalesDocumentWithLine("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesHeader.Validate("Salesperson Code", SalespersonCode);
        SalesHeader.Modify(true);
    end;

    /// <summary>
    /// Fills the Company Information seller contact (BG-6) fields with valid values.
    /// Initialize() seeds them only once per suite, so the seller contact tests call this both before
    /// and after blanking a field, to stay independent of the order the tests run in.
    /// </summary>
    local procedure SetCompleteCompanyInfoContact()
    var
        CompanyInfo: Record "Company Information";
    begin
        CompanyInfo.Get();
        CompanyInfo."Contact Person" := CopyStr(LibraryUtility.GenerateRandomText(50), 1, MaxStrLen(CompanyInfo."Contact Person"));
        CompanyInfo."Phone No." := CopyStr(LibraryUtility.GenerateRandomText(20), 1, MaxStrLen(CompanyInfo."Phone No."));
        CompanyInfo."E-Mail" := LibraryUtility.GenerateRandomEmail();
        CompanyInfo.Modify();
    end;

    local procedure CreateSalesDocumentWithCustomerWithoutVATRegNo(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"): Code[20];
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
    begin
        Customer.Get(CreateCustomer());
        Customer.GLN := '';
        Customer."VAT Registration No." := '';
        Customer."Registration Number" := '';
        Customer."Use Reg. No. in E-Document" := false;
        Customer.Modify(true);
        CreateSalesHeader(SalesHeader, DocumentType, Customer."No.");
        CreateSalesLine(SalesHeader, LineType, false);
        exit(SalesHeader."No.");
    end;

    local procedure CreateSalesDocumentWithCustomerWithoutVATRegNoAndRoutingNo(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"): Code[20];
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
    begin
        Customer.Get(CreateCustomer());
        Customer.GLN := '';
        Customer."VAT Registration No." := '';
        Customer."Registration Number" := '';
        Customer."Use Reg. No. in E-Document" := false;
        Customer."E-Invoice Routing No." := '';
        Customer.Modify(true);
        CreateSalesHeader(SalesHeader, DocumentType, Customer."No.");
        CreateSalesLine(SalesHeader, LineType, false);
        exit(SalesHeader."No.");
    end;

    /// <summary>
    /// Validates the XML against the full CII schema and, for the profile EXTENDED, also against the stricter EXTENDED schema.
    /// The profile is read from the XML (BT-24), because a subscriber can override the profile of the service.
    /// </summary>
    local procedure ValidateZUGFeRDXML(var XmlInStream: InStream)
    var
        TempProfileXMLBuffer: Record "XML Buffer" temporary;
    begin
        DEXMLDocumentValidator.ValidateZUGFeRDXML(XmlInStream);
        XmlInStream.ResetPosition();
        TempProfileXMLBuffer.LoadFromStream(XmlInStream);
        if not NodeValueExists(TempProfileXMLBuffer, GuidelineIDTok, ExtendedGuidelineIDTok) then
            exit;
        XmlInStream.ResetPosition();
        DEXMLDocumentValidator.ValidateZUGFeRDExtendedXML(XmlInStream);
    end;

    local procedure ExportInvoice(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        SalesInvoiceLine: Record "Sales Invoice Line";
        EDocument: Record "E-Document";
        TempBlob: Codeunit "Temp Blob";
        TempBlob2: Codeunit "Temp Blob";
        PDFDocument: Codeunit "PDF Document";
        SourceDocumentHeader: RecordRef;
        SourceDocumentLines: RecordRef;
        PDFInStream: InStream;
        PdfAttachmentStream: InStream;
    begin
        SourceDocumentHeader.GetTable(SalesInvoiceHeader);
        SourceDocumentLines.GetTable(SalesInvoiceLine);
        ZUGFeRDFormat.Create(EDocumentService, EDocument, SourceDocumentHeader, SourceDocumentLines, TempBlob);

        TempBlob.CreateInStream(PdfInStream);
        PDFDocument.GetDocumentAttachmentStream(PdfInStream, TempBlob2);
        TempBlob2.CreateInStream(PdfAttachmentStream);
        ValidateZUGFeRDXML(PdfAttachmentStream);
        PdfAttachmentStream.ResetPosition();
        TempXMLBuffer.LoadFromStream(PdfAttachmentStream);
    end;

    local procedure CreateCreditMemoWithInvoiceReference(var SalesCrMemoHeader: Record "Sales Cr.Memo Header")
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice);
        CreateSalesLine(SalesHeader, "Sales Line Type"::Item, false);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        CreateSalesHeader(SalesHeader, "Sales Document Type"::"Credit Memo", SalesInvoiceHeader."Sell-to Customer No.");
        CreateSalesLine(SalesHeader, "Sales Line Type"::Item, false);
        SalesHeader.Validate("Applies-to Doc. Type", SalesHeader."Applies-to Doc. Type"::Invoice);
        SalesHeader.Validate("Applies-to Doc. No.", SalesInvoiceHeader."No.");
        SalesHeader.Modify(true);
        SalesCrMemoHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateCreditMemoWithInvoiceReference(var ServiceCrMemoHeader: Record "Service Cr.Memo Header")
    var
        ServiceHeader: Record "Service Header";
        ServiceInvoiceHeader: Record "Service Invoice Header";
    begin
        CreateServiceHeader(ServiceHeader);
        CreateServiceLine(ServiceHeader);
        ServiceInvoiceHeader.Get(PostServiceDocument(ServiceHeader));

        CreateServiceCrMemoHeader(ServiceHeader, ServiceInvoiceHeader."Customer No.");
        CreateServiceLine(ServiceHeader);
        ServiceHeader.Validate("Applies-to Doc. Type", ServiceHeader."Applies-to Doc. Type"::Invoice);
        ServiceHeader.Validate("Applies-to Doc. No.", ServiceInvoiceHeader."No.");
        ServiceHeader.Modify(true);
        ServiceCrMemoHeader.Get(PostServiceCrMemoDocument(ServiceHeader));
    end;

    local procedure OriginalInvoiceReferencePath(): Text
    begin
        exit('/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:InvoiceReferencedDocument');
    end;

    local procedure VerifyOriginalInvoiceReference(var TempXMLBuffer: Record "XML Buffer" temporary; ExpectedInvoiceNo: Code[20])
    begin
        Assert.AreEqual(ExpectedInvoiceNo, GetNodeByPathWithError(TempXMLBuffer, OriginalInvoiceReferencePath() + '/ram:IssuerAssignedID'), 'The original invoice number must be exported.');
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Path, OriginalInvoiceReferencePath());
        Assert.RecordCount(TempXMLBuffer, 1);
        TempXMLBuffer.SetRange(Path, OriginalInvoiceReferencePath() + '/ram:IssuerAssignedID');
        Assert.RecordCount(TempXMLBuffer, 1);
        TempXMLBuffer.Reset();
    end;

    local procedure ExportCreditMemoOnSameInstance(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        TempBlob: Codeunit "Temp Blob";
        XmlOutStream: OutStream;
        XmlInStream: InStream;
    begin
        TempBlob.CreateOutStream(XmlOutStream, TextEncoding::UTF8);
        ExportZUGFeRDDocument.CreateXML(SalesCrMemoHeader, XmlOutStream);
        TempBlob.CreateInStream(XmlInStream);
        ValidateZUGFeRDXML(XmlInStream);
        XmlInStream.ResetPosition();
        TempXMLBuffer.Reset();
        TempXMLBuffer.DeleteAll();
        TempXMLBuffer.LoadFromStream(XmlInStream);
    end;

    local procedure ExportCreditMemoOnSameInstance(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        TempBlob: Codeunit "Temp Blob";
        XmlOutStream: OutStream;
        XmlInStream: InStream;
    begin
        TempBlob.CreateOutStream(XmlOutStream, TextEncoding::UTF8);
        ExportZUGFeRDDocument.CreateXML(ServiceCrMemoHeader, XmlOutStream);
        TempBlob.CreateInStream(XmlInStream);
        ValidateZUGFeRDXML(XmlInStream);
        XmlInStream.ResetPosition();
        TempXMLBuffer.Reset();
        TempXMLBuffer.DeleteAll();
        TempXMLBuffer.LoadFromStream(XmlInStream);
    end;

    local procedure ExportCreditMemo(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        EDocument: Record "E-Document";
        TempBlob: Codeunit "Temp Blob";
        TempBlob2: Codeunit "Temp Blob";
        PDFDocument: Codeunit "PDF Document";
        SourceDocumentHeader: RecordRef;
        SourceDocumentLines: RecordRef;
        PDFInStream: InStream;
        PdfAttachmentStream: InStream;
    begin
        SourceDocumentHeader.GetTable(SalesCrMemoHeader);
        SourceDocumentLines.GetTable(SalesCrMemoLine);
        ZUGFeRDFormat.Create(EDocumentService, EDocument, SourceDocumentHeader, SourceDocumentLines, TempBlob);

        TempBlob.CreateInStream(PdfInStream);
        PDFDocument.GetDocumentAttachmentStream(PdfInStream, TempBlob2);
        TempBlob2.CreateInStream(PdfAttachmentStream);
        ValidateZUGFeRDXML(PdfAttachmentStream);
        PdfAttachmentStream.ResetPosition();
        TempXMLBuffer.LoadFromStream(PdfAttachmentStream);
    end;

    local procedure ExportServiceInvoice(ServiceInvoiceHeader: Record "Service Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ServiceInvoiceLine: Record "Service Invoice Line";
        EDocument: Record "E-Document";
        TempBlob: Codeunit "Temp Blob";
        TempBlob2: Codeunit "Temp Blob";
        PDFDocument: Codeunit "PDF Document";
        SourceDocumentHeader: RecordRef;
        SourceDocumentLines: RecordRef;
        PDFInStream: InStream;
        PdfAttachmentStream: InStream;
    begin
        SourceDocumentHeader.GetTable(ServiceInvoiceHeader);
        SourceDocumentLines.GetTable(ServiceInvoiceLine);
        ZUGFeRDFormat.Create(EDocumentService, EDocument, SourceDocumentHeader, SourceDocumentLines, TempBlob);

        TempBlob.CreateInStream(PdfInStream);
        PDFDocument.GetDocumentAttachmentStream(PdfInStream, TempBlob2);
        TempBlob2.CreateInStream(PdfAttachmentStream);
        ValidateZUGFeRDXML(PdfAttachmentStream);
        PdfAttachmentStream.ResetPosition();
        TempXMLBuffer.LoadFromStream(PdfAttachmentStream);
    end;

    local procedure ExportServiceCreditMemo(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ServiceCrMemoLine: Record "Service Cr.Memo Line";
        EDocument: Record "E-Document";
        TempBlob: Codeunit "Temp Blob";
        TempBlob2: Codeunit "Temp Blob";
        PDFDocument: Codeunit "PDF Document";
        SourceDocumentHeader: RecordRef;
        SourceDocumentLines: RecordRef;
        PDFInStream: InStream;
        PdfAttachmentStream: InStream;
    begin
        SourceDocumentHeader.GetTable(ServiceCrMemoHeader);
        SourceDocumentLines.GetTable(ServiceCrMemoLine);
        ZUGFeRDFormat.Create(EDocumentService, EDocument, SourceDocumentHeader, SourceDocumentLines, TempBlob);

        TempBlob.CreateInStream(PdfInStream);
        PDFDocument.GetDocumentAttachmentStream(PdfInStream, TempBlob2);
        TempBlob2.CreateInStream(PdfAttachmentStream);
        ValidateZUGFeRDXML(PdfAttachmentStream);
        PdfAttachmentStream.ResetPosition();
        TempXMLBuffer.LoadFromStream(PdfAttachmentStream);
    end;

    local procedure CreateTrailingZUGFeRDService(): Code[20]
    var
        TrailingEDocumentService: Record "E-Document Service";
    begin
        // Insert a second ZUGFeRD service whose Code sorts strictly after the triggering service, so
        // that a FindLast() lookup by format would select this one instead of the triggering service.
        RemoveTrailingZUGFeRDServices();
        TrailingEDocumentService := EDocumentService;
        TrailingEDocumentService.Code := CopyStr(CopyStr(EDocumentService.Code, 1, MaxStrLen(TrailingEDocumentService.Code) - 1) + 'Z', 1, MaxStrLen(TrailingEDocumentService.Code));
        TrailingEDocumentService.Insert();
        exit(TrailingEDocumentService.Code);
    end;

    local procedure RemoveTrailingZUGFeRDServices()
    var
        TrailingEDocumentService: Record "E-Document Service";
    begin
        // The export path commits under codeunit-level test isolation, so remove the extra service
        // explicitly to keep the single-service assumption for the rest of the suite.
        TrailingEDocumentService.SetFilter(Code, '<>%1', EDocumentService.Code);
        TrailingEDocumentService.DeleteAll();
    end;

    local procedure VerifyGLNIdentifier(ExpectedGLN: Code[13]; var TempXMLBuffer: Record "XML Buffer" temporary; XPath: Text)
    begin
        Assert.AreEqual(ExpectedGLN, GetNodeByPathWithError(TempXMLBuffer, XPath), StrSubstNo(IncorrectValueErr, XPath));
        Assert.AreEqual('0088', GetAttributeByPathWithError(TempXMLBuffer, XPath, 'schemeID'), StrSubstNo(IncorrectValueErr, XPath + '/@schemeID'));
    end;

    local procedure VerifyNodeDoesNotExist(var TempXMLBuffer: Record "XML Buffer" temporary; XPath: Text)
    begin
        Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, XPath), StrSubstNo(UnexpectedNodeErr, XPath));
    end;

    local procedure VerifyShipToData(ShipToAddress: Record "Ship-to Address"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        CountryRegion: Record "Country/Region";
        Path: Text;
    begin
        Path := ShipToTradePartyTok + '/ram:Name';
        Assert.AreEqual(ShipToAddress.Name, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ShipToTradePartyTok + '/ram:PostalTradeAddress/ram:PostcodeCode';
        Assert.AreEqual(ShipToAddress."Post Code", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ShipToTradePartyTok + '/ram:PostalTradeAddress/ram:LineOne';
        Assert.AreEqual(ShipToAddress.Address, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ShipToTradePartyTok + '/ram:PostalTradeAddress/ram:LineTwo';
        Assert.AreEqual(ShipToAddress."Address 2", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ShipToTradePartyTok + '/ram:PostalTradeAddress/ram:CityName';
        Assert.AreEqual(ShipToAddress.City, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        CountryRegion.Get(ShipToAddress."Country/Region Code");
        Path := ShipToTradePartyTok + '/ram:PostalTradeAddress/ram:CountryID';
        Assert.AreEqual(CountryRegion."ISO Code", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyHeaderData(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        DocumentTok: Label '/rsm:CrossIndustryInvoice', Locked = true;
        Path: Text;
    begin
        Path := DocumentTok + '/rsm:ExchangedDocument/ram:TypeCode';
        Assert.AreEqual('380', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/rsm:ExchangedDocument/ram:ID';
        Assert.AreEqual(SalesInvoiceHeader."No.", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/rsm:ExchangedDocument/ram:IssueDateTime/udt:DateTimeString';
        Assert.AreEqual(FormatDate(SalesInvoiceHeader."Document Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        // Verify Seller Order Reference is not present when invoice is posted directly (without order)
        if SalesInvoiceHeader."Order No." = '' then
            Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:SellerOrderReferencedDocument'), 'Seller Order Reference should not exist');
    end;

    local procedure VerifyHeaderData(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        DocumentCreditNoteTok: Label '/rsm:CrossIndustryInvoice', Locked = true;
        Path: Text;
    begin
        Path := DocumentCreditNoteTok + '/rsm:ExchangedDocument/ram:TypeCode';
        Assert.AreEqual('381', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentCreditNoteTok + '/rsm:ExchangedDocument/ram:ID';
        Assert.AreEqual(SalesCrMemoHeader."No.", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentCreditNoteTok + '/rsm:ExchangedDocument/ram:IssueDateTime/udt:DateTimeString';
        Assert.AreEqual(FormatDate(SalesCrMemoHeader."Document Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        // Verify Seller Order Reference is not present when cr. memo is posted directly (without return order)
        if SalesCrMemoHeader."Return Order No." = '' then
            Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:SellerOrderReferencedDocument'), 'Seller Order Reference should not exist');
    end;

    local procedure VerifyHeaderData(ServiceInvoiceHeader: Record "Service Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ServiceDocumentTok: Label '/rsm:CrossIndustryInvoice', Locked = true;
        Path: Text;
    begin
        Path := ServiceDocumentTok + '/rsm:ExchangedDocument/ram:TypeCode';
        Assert.AreEqual('380', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentTok + '/rsm:ExchangedDocument/ram:ID';
        Assert.AreEqual(ServiceInvoiceHeader."No.", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentTok + '/rsm:ExchangedDocument/ram:IssueDateTime/udt:DateTimeString';
        Assert.AreEqual(FormatDate(ServiceInvoiceHeader."Document Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyHeaderData(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ServiceDocumentCreditNoteTok: Label '/rsm:CrossIndustryInvoice', Locked = true;
        Path: Text;
    begin
        Path := ServiceDocumentCreditNoteTok + '/rsm:ExchangedDocument/ram:TypeCode';
        Assert.AreEqual('381', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentCreditNoteTok + '/rsm:ExchangedDocument/ram:ID';
        Assert.AreEqual(ServiceCrMemoHeader."No.", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentCreditNoteTok + '/rsm:ExchangedDocument/ram:IssueDateTime/udt:DateTimeString';
        Assert.AreEqual(FormatDate(ServiceCrMemoHeader."Document Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyBuyerReference(BuyerReference: Text[50]; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text);
    var
        Path: Text;
    begin
        Path := DocumentTok + '/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:BuyerReference';
        Assert.AreEqual(BuyerReference, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifySellerOrderReference(OrderNo: Code[20]; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text);
    var
        Path: Text;
    begin
        Path := DocumentTok + '/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:SellerOrderReferencedDocument/ram:IssuerAssignedID';
        Assert.AreEqual(OrderNo, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyBuyerOrderReference(ExternalDocumentNo: Code[35]; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text);
    var
        Path: Text;
    begin
        Path := DocumentTok + '/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:BuyerOrderReferencedDocument/ram:IssuerAssignedID';
        Assert.AreEqual(ExternalDocumentNo, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifySellerData(var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text);
    begin
        VerifySellerData(TempXMLBuffer, DocumentTok, CompanyInformation.Address, CompanyInformation."Post Code", CompanyInformation.City);
    end;

    local procedure VerifySellerData(var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text; ResponsibilityCenter: Record "Responsibility Center");
    begin
        VerifySellerData(TempXMLBuffer, DocumentTok, ResponsibilityCenter.Address, ResponsibilityCenter."Post Code", ResponsibilityCenter.City);
    end;

    local procedure VerifySellerData(var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text; Address: Text[100]; PostCode: Code[20]; City: Text[30])
    var
        Path: Text;
    begin
        Path := DocumentTok + '/ram:Name';
        Assert.AreEqual(CompanyInformation.Name, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        Path := DocumentTok + '/ram:PostalTradeAddress/ram:LineOne';
        Assert.AreEqual(Address, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:PostalTradeAddress/ram:PostcodeCode';
        Assert.AreEqual(PostCode, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:PostalTradeAddress/ram:CityName';
        Assert.AreEqual(City, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        Path := DocumentTok + '/ram:URIUniversalCommunication/ram:URIID';
        Assert.AreEqual(CompanyInformation."E-Mail", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        Path := DocumentTok + '/ram:SpecifiedTaxRegistration/ram:ID';
        Assert.AreEqual(GetVATRegistrationNo(CompanyInformation."VAT Registration No.", CompanyInformation."Country/Region Code"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyBuyerData(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        DocumentPartyTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:BuyerTradeParty', Locked = true;
        Path: Text;
    begin
        Path := DocumentPartyTok + '/ram:Name';
        Assert.AreEqual(SalesInvoiceHeader."Bill-to Name", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        Path := DocumentPartyTok + '/ram:URIUniversalCommunication/ram:URIID';
        Assert.AreEqual(SalesInvoiceHeader."Sell-to E-Mail", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        Path := DocumentPartyTok + '/ram:SpecifiedTaxRegistration/ram:ID';
        Assert.AreEqual(GetVATRegistrationNo(SalesInvoiceHeader."VAT Registration No.", CompanyInformation."Country/Region Code"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyBuyerContactData(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary; ExpectContactName: Boolean; ExpectPhone: Boolean; ExpectEmail: Boolean);
    var
        DocumentBuyerContactTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:BuyerTradeParty/ram:DefinedTradeContact', Locked = true;
        Path: Text;
        NodeValue: Text;
    begin
        // Check if DefinedTradeContact element exists when any field is populated
        if ExpectContactName or ExpectPhone or ExpectEmail then
            Assert.IsTrue(NodeExistsByPath(TempXMLBuffer, DocumentBuyerContactTok), 'DefinedTradeContact element should exist when contact fields are populated');

        // Verify PersonName
        Path := DocumentBuyerContactTok + '/ram:PersonName';
        if ExpectContactName then begin
            NodeValue := GetNodeByPathWithError(TempXMLBuffer, Path);
            Assert.AreEqual(SalesInvoiceHeader."Sell-to Contact", NodeValue, StrSubstNo(IncorrectValueErr, Path));
        end else
            Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, Path), 'PersonName should not exist when contact name is empty');

        // Verify TelephoneUniversalCommunication/CompleteNumber
        Path := DocumentBuyerContactTok + '/ram:TelephoneUniversalCommunication/ram:CompleteNumber';
        if ExpectPhone then begin
            NodeValue := GetNodeByPathWithError(TempXMLBuffer, Path);
            Assert.AreEqual(SalesInvoiceHeader."Sell-to Phone No.", NodeValue, StrSubstNo(IncorrectValueErr, Path));
        end else
            Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, Path), 'TelephoneUniversalCommunication/CompleteNumber should not exist when phone is empty');

        // Verify EmailURIUniversalCommunication/URIID
        Path := DocumentBuyerContactTok + '/ram:EmailURIUniversalCommunication/ram:URIID';
        if ExpectEmail then begin
            NodeValue := GetNodeByPathWithError(TempXMLBuffer, Path);
            Assert.AreEqual(SalesInvoiceHeader."Sell-to E-Mail", NodeValue, StrSubstNo(IncorrectValueErr, Path));
        end else
            Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, Path), 'EmailURIUniversalCommunication/URIID should not exist when email is empty');
    end;

    local procedure VerifyBuyerData(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        DocumentBuyerTradePartyTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:BuyerTradeParty', Locked = true;
        Path: Text;
    begin
        Path := DocumentBuyerTradePartyTok + '/ram:Name';
        Assert.AreEqual(SalesCrMemoHeader."Bill-to Name", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentBuyerTradePartyTok + '/ram:SpecifiedTaxRegistration/ram:ID';
        Assert.AreEqual(GetVATRegistrationNo(SalesCrMemoHeader."VAT Registration No.", CompanyInformation."Country/Region Code"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyBuyerData(ServiceInvoiceHeader: Record "Service Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ServiceDocumentPartyTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:BuyerTradeParty', Locked = true;
        Path: Text;
    begin
        Path := ServiceDocumentPartyTok + '/ram:Name';
        Assert.AreEqual(ServiceInvoiceHeader."Bill-to Name", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        Path := ServiceDocumentPartyTok + '/ram:URIUniversalCommunication/ram:URIID';
        Assert.AreEqual(ServiceInvoiceHeader."E-Mail", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        Path := ServiceDocumentPartyTok + '/ram:SpecifiedTaxRegistration/ram:ID';
        Assert.AreEqual(GetVATRegistrationNo(ServiceInvoiceHeader."VAT Registration No.", CompanyInformation."Country/Region Code"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyBuyerData(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ServiceDocumentBuyerTradePartyTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:BuyerTradeParty', Locked = true;
        Path: Text;
    begin
        Path := ServiceDocumentBuyerTradePartyTok + '/ram:Name';
        Assert.AreEqual(ServiceCrMemoHeader."Bill-to Name", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentBuyerTradePartyTok + '/ram:SpecifiedTaxRegistration/ram:ID';
        Assert.AreEqual(GetVATRegistrationNo(ServiceCrMemoHeader."VAT Registration No.", CompanyInformation."Country/Region Code"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyPaymentMeans(var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text; CurrencyCode: Code[10]);
    var
        Path: Text;
    begin
        Path := DocumentTok + '/ram:InvoiceCurrencyCode';
        Assert.AreEqual(GetCurrencyCode(CurrencyCode), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedTradeSettlementPaymentMeans/ram:TypeCode';
        Assert.AreEqual('58', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedTradeSettlementPaymentMeans/ram:PayeePartyCreditorFinancialAccount/ram:IBANID';
        Assert.AreEqual(GetIBAN(CompanyInformation.IBAN), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyPaymentMeans(var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text; ExpectedIBAN: Code[50]; ExpectedSWIFT: Code[20])
    var
        Path: Text;
    begin
        Path := DocumentTok + '/ram:SpecifiedTradeSettlementPaymentMeans/ram:TypeCode';
        Assert.AreEqual('58', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedTradeSettlementPaymentMeans/ram:PayeePartyCreditorFinancialAccount/ram:IBANID';
        Assert.AreEqual(GetIBAN(ExpectedIBAN), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        if ExpectedSWIFT <> '' then begin
            Path := DocumentTok + '/ram:SpecifiedTradeSettlementPaymentMeans/ram:PayeeSpecifiedCreditorFinancialInstitution/ram:BICID';
            Assert.AreEqual(GetIBAN(ExpectedSWIFT), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        end;
    end;

    local procedure VerifyDirectDebitPaymentMeans(var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text; ExpectedMandateID: Code[35]; BankAccount: Record "Bank Account"; ExpectedPayerIBAN: Text[50])
    var
        Path: Text;
    begin
        Path := DocumentTok + '/ram:SpecifiedTradeSettlementPaymentMeans/ram:TypeCode';
        Assert.AreEqual('59', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        // BT-91 Debited account identifier
        Path := DocumentTok + '/ram:SpecifiedTradeSettlementPaymentMeans/ram:PayerPartyDebtorFinancialAccount/ram:IBANID';
        Assert.AreEqual(GetIBAN(ExpectedPayerIBAN), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        // BG-17 CREDIT TRANSFER must not be exported for direct debit (BR-DE-25-b)
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, DocumentTok + '/ram:SpecifiedTradeSettlementPaymentMeans/ram:PayeePartyCreditorFinancialAccount'), 'PayeePartyCreditorFinancialAccount must not be exported for direct debit (BR-DE-25-b).');
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, DocumentTok + '/ram:SpecifiedTradeSettlementPaymentMeans/ram:PayeeSpecifiedCreditorFinancialInstitution'), 'PayeeSpecifiedCreditorFinancialInstitution must not be exported for direct debit (BR-DE-25-b).');
        // BT-89 Mandate reference identifier
        Path := DocumentTok + '/ram:SpecifiedTradePaymentTerms/ram:DirectDebitMandateID';
        Assert.AreEqual(ExpectedMandateID, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        // BT-90 Bank assigned creditor identifier
        Path := DocumentTok + '/ram:CreditorReferenceID';
        Assert.AreEqual(BankAccount."Creditor No.", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyPaymentTerms(PaymentTermsCode: Code[10]; DueDate: Date; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text);
    var
        PaymentTerms: Record "Payment Terms";
        Path: Text;
    begin
        PaymentTerms.Get(PaymentTermsCode);
        Path := DocumentTok + '/ram:Description';
        Assert.AreEqual(PaymentTerms.Description, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:DueDateDateTime/udt:DateTimeString';
        Assert.AreEqual(FormatDate(DueDate), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyDueDate(DueDate: Date; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text);
    var
        Path: Text;
    begin
        Path := DocumentTok + '/ram:DueDateDateTime/udt:DateTimeString';
        Assert.AreEqual(FormatDate(DueDate), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyTaxTotals(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        DocumentTaxTotalTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax', Locked = true;
        Path: Text;
    begin
        Path := DocumentTaxTotalTok + '/ram:CalculatedAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(GetTotalTaxAmount(SalesInvoiceHeader)), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyTaxTotals(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        DocumentTaxTotalsTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax', Locked = true;
        Path: Text;
    begin
        Path := DocumentTaxTotalsTok + '/ram:CalculatedAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(GetTotalTaxAmount(SalesCrMemoHeader)), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyTaxTotals(ServiceInvoiceHeader: Record "Service Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ServiceDocumentTaxTotalTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax', Locked = true;
        Path: Text;
    begin
        Path := ServiceDocumentTaxTotalTok + '/ram:CalculatedAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(GetTotalTaxAmount(ServiceInvoiceHeader)), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyTaxTotals(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ServiceDocumentTaxTotalsTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax', Locked = true;
        Path: Text;
    begin
        Path := ServiceDocumentTaxTotalsTok + '/ram:CalculatedAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(GetTotalTaxAmount(ServiceCrMemoHeader)), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyLegalMonetaryTotal(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        LineAmounts: Dictionary of [Text, Decimal];
        DocumentLegalMonetaryTotalTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeSettlementHeaderMonetarySummation', Locked = true;
        Path: Text;
    begin
        CalculateLineAmounts(SalesInvoiceHeader, LineAmounts);
        Path := DocumentLegalMonetaryTotalTok + '/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(LineAmounts.Get(SalesInvoiceHeader.FieldName(Amount))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentLegalMonetaryTotalTok + '/ram:TaxBasisTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(LineAmounts.Get(SalesInvoiceHeader.FieldName(Amount))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentLegalMonetaryTotalTok + '/ram:GrandTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(LineAmounts.Get(SalesInvoiceHeader.FieldName("Amount Including VAT"))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentLegalMonetaryTotalTok + '/ram:DuePayableAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(LineAmounts.Get(SalesInvoiceHeader.FieldName("Amount Including VAT"))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyLegalMonetaryTotal(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        LineAmounts: Dictionary of [Text, Decimal];
        DocumentLegalMonetaryTotalsTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeSettlementHeaderMonetarySummation', Locked = true;
        Path: Text;
    begin
        CalculateLineAmounts(SalesCrMemoHeader, LineAmounts);
        Path := DocumentLegalMonetaryTotalsTok + '/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(LineAmounts.Get(SalesCrMemoHeader.FieldName(Amount))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentLegalMonetaryTotalsTok + '/ram:TaxBasisTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(LineAmounts.Get(SalesCrMemoHeader.FieldName(Amount))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentLegalMonetaryTotalsTok + '/ram:GrandTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(LineAmounts.Get(SalesCrMemoHeader.FieldName("Amount Including VAT"))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentLegalMonetaryTotalsTok + '/ram:DuePayableAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(LineAmounts.Get(SalesCrMemoHeader.FieldName("Amount Including VAT"))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyLegalMonetaryTotal(ServiceInvoiceHeader: Record "Service Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        LineAmounts: Dictionary of [Text, Decimal];
        ServiceDocumentLegalMonetaryTotalTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeSettlementHeaderMonetarySummation', Locked = true;
        Path: Text;
    begin
        CalculateLineAmounts(ServiceInvoiceHeader, LineAmounts);
        Path := ServiceDocumentLegalMonetaryTotalTok + '/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(LineAmounts.Get(ServiceInvoiceHeader.FieldName(Amount))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentLegalMonetaryTotalTok + '/ram:TaxBasisTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(LineAmounts.Get(ServiceInvoiceHeader.FieldName(Amount))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentLegalMonetaryTotalTok + '/ram:GrandTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(LineAmounts.Get(ServiceInvoiceHeader.FieldName("Amount Including VAT"))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentLegalMonetaryTotalTok + '/ram:DuePayableAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(LineAmounts.Get(ServiceInvoiceHeader.FieldName("Amount Including VAT"))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyLegalMonetaryTotal(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        LineAmounts: Dictionary of [Text, Decimal];
        ServiceDocumentLegalMonetaryTotalsTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeSettlementHeaderMonetarySummation', Locked = true;
        Path: Text;
    begin
        CalculateLineAmounts(ServiceCrMemoHeader, LineAmounts);
        Path := ServiceDocumentLegalMonetaryTotalsTok + '/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(LineAmounts.Get(ServiceCrMemoHeader.FieldName(Amount))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentLegalMonetaryTotalsTok + '/ram:TaxBasisTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(LineAmounts.Get(ServiceCrMemoHeader.FieldName(Amount))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentLegalMonetaryTotalsTok + '/ram:GrandTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(LineAmounts.Get(ServiceCrMemoHeader.FieldName("Amount Including VAT"))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentLegalMonetaryTotalsTok + '/ram:DuePayableAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(LineAmounts.Get(ServiceCrMemoHeader.FieldName("Amount Including VAT"))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyInvoiceLine(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        SalesInvoiceLine: Record "Sales Invoice Line";
        DocumentTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem', Locked = true;
    begin
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.FindSet();
        VerifyFirstSalesInvoiceLine(SalesInvoiceLine, TempXMLBuffer, DocumentTok);
        SalesInvoiceLine.Next();
        VerifySecondSalesInvoiceLine(SalesInvoiceLine, TempXMLBuffer, DocumentTok);
    end;

    local procedure VerifyFirstSalesInvoiceLine(SalesInvoiceLine: Record "Sales Invoice Line"; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text);
    var
        Path: Text;
    begin
        Path := DocumentTok + '/ram:AssociatedDocumentLineDocument/ram:LineID';
        Assert.AreEqual(Format(SalesInvoiceLine."Line No."), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeDelivery/ram:BilledQuantity';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(SalesInvoiceLine."Quantity"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeSettlementLineMonetarySummation/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesInvoiceLine."Amount"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedTradeProduct/ram:SellerAssignedID';
        Assert.AreEqual(SalesInvoiceLine."No.", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedTradeProduct/ram:Name';
        Assert.AreEqual(SalesInvoiceLine."Description", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice/ram:ChargeAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(SalesInvoiceLine."Unit Price"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:ApplicableTradeTax/ram:CategoryCode';
        Assert.AreEqual(SalesInvoiceLine."Tax Category", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:BillingSpecifiedPeriod/ram:StartDateTime/udt:DateTimeString';
        Assert.AreEqual(FormatDate(SalesInvoiceLine."Shipment Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:BillingSpecifiedPeriod/ram:EndDateTime/udt:DateTimeString';
        Assert.AreEqual(FormatDate(SalesInvoiceLine."Shipment Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifySecondSalesInvoiceLine(SalesInvoiceLine: Record "Sales Invoice Line"; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text);
    var
        Path: Text;
    begin
        Path := DocumentTok + '/ram:AssociatedDocumentLineDocument/ram:LineID';
        Assert.AreEqual(Format(SalesInvoiceLine."Line No."), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeDelivery/ram:BilledQuantity';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(SalesInvoiceLine."Quantity"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeSettlementLineMonetarySummation/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesInvoiceLine."Amount"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedTradeProduct/ram:SellerAssignedID';
        Assert.AreEqual(SalesInvoiceLine."No.", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedTradeProduct/ram:Name';
        Assert.AreEqual(SalesInvoiceLine."Description", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice/ram:ChargeAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(SalesInvoiceLine."Unit Price"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:ApplicableTradeTax/ram:CategoryCode';
        Assert.AreEqual(SalesInvoiceLine."Tax Category", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:BillingSpecifiedPeriod/ram:StartDateTime/udt:DateTimeString';
        Assert.AreEqual(FormatDate(SalesInvoiceLine."Shipment Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:BillingSpecifiedPeriod/ram:EndDateTime/udt:DateTimeString';
        Assert.AreEqual(FormatDate(SalesInvoiceLine."Shipment Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyInvoiceLineWithDiscount(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        SalesInvoiceLine: Record "Sales Invoice Line";
        DocumentTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeAllowanceCharge', Locked = true;
        Path: Text;
    begin
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.FindLast();
        Path := DocumentTok + '/ram:Reason';
        Assert.AreEqual('Line Discount', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:ActualAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesInvoiceLine."Line Discount Amount"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyInvoiceWithInvDiscount(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        DocumentTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeAllowanceCharge', Locked = true;
        Path: Text;
    begin
        SalesInvoiceHeader.CalcFields("Invoice Discount Amount");
        Path := DocumentTok + '/ram:Reason';
        Assert.AreEqual('Document discount', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:ActualAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesInvoiceHeader."Invoice Discount Amount"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyCrMemoLine(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        DocumentTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem', Locked = true;
    begin
        SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesCrMemoLine.FindSet();
        VerifyFirstSalesICrMemoLine(SalesCrMemoLine, TempXMLBuffer, DocumentTok);
        SalesCrMemoLine.Next();
        VerifySecondSalesCrMemoLine(SalesCrMemoLine, TempXMLBuffer, DocumentTok);
    end;

    local procedure VerifyFirstSalesICrMemoLine(SalesCrMemoLine: Record "Sales Cr.Memo Line"; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text);
    var
        Path: Text;
    begin
        Path := DocumentTok + '/ram:AssociatedDocumentLineDocument/ram:LineID';
        Assert.AreEqual(Format(SalesCrMemoLine."Line No."), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeDelivery/ram:BilledQuantity';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(SalesCrMemoLine."Quantity"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeSettlementLineMonetarySummation/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesCrMemoLine."Amount"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedTradeProduct/ram:SellerAssignedID';
        Assert.AreEqual(SalesCrMemoLine."No.", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedTradeProduct/ram:Name';
        Assert.AreEqual(SalesCrMemoLine."Description", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice/ram:ChargeAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(SalesCrMemoLine."Unit Price"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:ApplicableTradeTax/ram:CategoryCode';
        Assert.AreEqual(SalesCrMemoLine."Tax Category", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:BillingSpecifiedPeriod/ram:StartDateTime/udt:DateTimeString';
        Assert.AreEqual(FormatDate(SalesCrMemoLine."Shipment Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:BillingSpecifiedPeriod/ram:EndDateTime/udt:DateTimeString';
        Assert.AreEqual(FormatDate(SalesCrMemoLine."Shipment Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifySecondSalesCrMemoLine(SalesCrMemoLine: Record "Sales Cr.Memo Line"; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text);
    var
        Path: Text;
    begin
        Path := DocumentTok + '/ram:AssociatedDocumentLineDocument/ram:LineID';
        Assert.AreEqual(Format(SalesCrMemoLine."Line No."), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeDelivery/ram:BilledQuantity';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(SalesCrMemoLine."Quantity"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeSettlementLineMonetarySummation/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesCrMemoLine."Amount"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedTradeProduct/ram:SellerAssignedID';
        Assert.AreEqual(SalesCrMemoLine."No.", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedTradeProduct/ram:Name';
        Assert.AreEqual(SalesCrMemoLine."Description", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice/ram:ChargeAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(SalesCrMemoLine."Unit Price"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:ApplicableTradeTax/ram:CategoryCode';
        Assert.AreEqual(SalesCrMemoLine."Tax Category", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:BillingSpecifiedPeriod/ram:StartDateTime/udt:DateTimeString';
        Assert.AreEqual(FormatDate(SalesCrMemoLine."Shipment Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:BillingSpecifiedPeriod/ram:EndDateTime/udt:DateTimeString';
        Assert.AreEqual(FormatDate(SalesCrMemoLine."Shipment Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyCrMemoLineWithDiscounts(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        DocumentTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeAllowanceCharge', Locked = true;
        Path: Text;
    begin
        SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesCrMemoLine.FindLast();
        Path := DocumentTok + '/ram:Reason';
        Assert.AreEqual('Line Discount', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:ActualAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesCrMemoLine."Line Discount Amount"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyCrMemoWithInvDiscount(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        DocumentTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeAllowanceCharge', Locked = true;
        Path: Text;
    begin
        SalesCrMemoHeader.CalcFields("Invoice Discount Amount");
        Path := DocumentTok + '/ram:Reason';
        Assert.AreEqual('Document discount', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:ActualAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesCrMemoHeader."Invoice Discount Amount"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyServiceInvoiceLine(ServiceInvoiceHeader: Record "Service Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ServiceInvoiceLine: Record "Service Invoice Line";
        DocumentTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem', Locked = true;
    begin
        ServiceInvoiceLine.SetRange("Document No.", ServiceInvoiceHeader."No.");
        ServiceInvoiceLine.FindSet();
        VerifyFirstServiceInvoiceLine(ServiceInvoiceLine, TempXMLBuffer, DocumentTok);
        ServiceInvoiceLine.Next();
        VerifySecondServiceInvoiceLine(ServiceInvoiceLine, TempXMLBuffer, DocumentTok);
    end;

    local procedure VerifyFirstServiceInvoiceLine(ServiceInvoiceLine: Record "Service Invoice Line"; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text)
    var
        Path: Text;
    begin
        Path := DocumentTok + '/ram:AssociatedDocumentLineDocument/ram:LineID';
        Assert.AreEqual(Format(ServiceInvoiceLine."Line No."), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeDelivery/ram:BilledQuantity';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(ServiceInvoiceLine."Quantity"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeSettlementLineMonetarySummation/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(ServiceInvoiceLine."Amount"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedTradeProduct/ram:SellerAssignedID';
        Assert.AreEqual(ServiceInvoiceLine."No.", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedTradeProduct/ram:Name';
        Assert.AreEqual(ServiceInvoiceLine."Description", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice/ram:ChargeAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(ServiceInvoiceLine."Unit Price"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifySecondServiceInvoiceLine(ServiceInvoiceLine: Record "Service Invoice Line"; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text)
    var
        Path: Text;
    begin
        Path := DocumentTok + '/ram:AssociatedDocumentLineDocument/ram:LineID';
        Assert.AreEqual(Format(ServiceInvoiceLine."Line No."), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeDelivery/ram:BilledQuantity';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(ServiceInvoiceLine."Quantity"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeSettlementLineMonetarySummation/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(ServiceInvoiceLine."Amount"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedTradeProduct/ram:SellerAssignedID';
        Assert.AreEqual(ServiceInvoiceLine."No.", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedTradeProduct/ram:Name';
        Assert.AreEqual(ServiceInvoiceLine."Description", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice/ram:ChargeAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(ServiceInvoiceLine."Unit Price"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyServiceCrMemoLine(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ServiceCrMemoLine: Record "Service Cr.Memo Line";
        DocumentTok: Label '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem', Locked = true;
    begin
        ServiceCrMemoLine.SetRange("Document No.", ServiceCrMemoHeader."No.");
        ServiceCrMemoLine.FindSet();
        VerifyFirstServiceCrMemoLine(ServiceCrMemoLine, TempXMLBuffer, DocumentTok);
        ServiceCrMemoLine.Next();
        VerifySecondServiceCrMemoLine(ServiceCrMemoLine, TempXMLBuffer, DocumentTok);
    end;

    local procedure VerifyFirstServiceCrMemoLine(ServiceCrMemoLine: Record "Service Cr.Memo Line"; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text)
    var
        Path: Text;
    begin
        Path := DocumentTok + '/ram:AssociatedDocumentLineDocument/ram:LineID';
        Assert.AreEqual(Format(ServiceCrMemoLine."Line No."), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeDelivery/ram:BilledQuantity';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(ServiceCrMemoLine."Quantity"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeSettlementLineMonetarySummation/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(ServiceCrMemoLine."Amount"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedTradeProduct/ram:SellerAssignedID';
        Assert.AreEqual(ServiceCrMemoLine."No.", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedTradeProduct/ram:Name';
        Assert.AreEqual(ServiceCrMemoLine."Description", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice/ram:ChargeAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(ServiceCrMemoLine."Unit Price"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifySecondServiceCrMemoLine(ServiceCrMemoLine: Record "Service Cr.Memo Line"; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text)
    var
        Path: Text;
    begin
        Path := DocumentTok + '/ram:AssociatedDocumentLineDocument/ram:LineID';
        Assert.AreEqual(Format(ServiceCrMemoLine."Line No."), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeDelivery/ram:BilledQuantity';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(ServiceCrMemoLine."Quantity"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeSettlementLineMonetarySummation/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(ServiceCrMemoLine."Amount"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedTradeProduct/ram:SellerAssignedID';
        Assert.AreEqual(ServiceCrMemoLine."No.", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedTradeProduct/ram:Name';
        Assert.AreEqual(ServiceCrMemoLine."Description", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice/ram:ChargeAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(ServiceCrMemoLine."Unit Price"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure GetCurrencyCode(CurrencyCode: Code[10]): Code[10];
    begin
        if CurrencyCode <> '' then
            exit(CurrencyCode);

        exit(GeneralLedgerSetup."LCY Code");
    end;

    local procedure SetBuyerReferenceMandatory()
    begin
        EDocumentService."Buyer Reference Mandatory" := true;
        EDocumentService.Modify();
    end;

    local procedure GetNodeByPathWithError(var TempXMLBuffer: Record "XML Buffer" temporary; XPath: Text): Text
    begin
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Path, XPath);
        if TempXMLBuffer.FindFirst() then
            exit(TempXMLBuffer.GetValue());
        Error('Node not found: %1', XPath);
    end;

    local procedure CreateCSVDocumentAttachment(RecordVariant: Variant; FileName: Text) CSVText: Text
    var
        RecRef: RecordRef;
        TextBuilder: TextBuilder;
    begin
        TextBuilder.AppendLine('Name,Value');
        TextBuilder.Append(LibraryUtility.GenerateGUID() + ',100');
        CSVText := TextBuilder.ToText();
        RecRef.GetTable(RecordVariant);
        CreateDocumentAttachment(RecRef, FileName, CSVText);
    end;

    local procedure CreateDocumentAttachment(RecRef: RecordRef; FileName: Text; ContentText: Text)
    var
        DocumentAttachment: Record "Document Attachment";
        TempBlob: Codeunit "Temp Blob";
        OutStream: OutStream;
    begin
        TempBlob.CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText(ContentText);
        DocumentAttachment.SaveAttachment(RecRef, FileName, TempBlob);
    end;

    local procedure CreateDocumentAttachmentWithExtension(SalesInvoiceHeader: Record "Sales Invoice Header"; FileName: Text[250]; FileExtension: Text[30]; ContentText: Text)
    var
        DocumentAttachment: Record "Document Attachment";
        RecRef: RecordRef;
    begin
        // Microsoft Office content is validated on import, so the content is saved with a neutral extension that is replaced afterwards.
        RecRef.GetTable(SalesInvoiceHeader);
        CreateDocumentAttachment(RecRef, FileName + '.txt', ContentText);
        DocumentAttachment.SetRange("Table ID", Database::"Sales Invoice Header");
        DocumentAttachment.SetRange("No.", SalesInvoiceHeader."No.");
        DocumentAttachment.FindLast();
        DocumentAttachment.Validate("File Extension", FileExtension);
        DocumentAttachment.Modify(true);
    end;

    local procedure VerifyAdditionalReferencedDocument(var TempXMLBuffer: Record "XML Buffer" temporary; FileName: Text; ExpectedContent: Text)
    begin
        VerifyAdditionalReferencedDocument(TempXMLBuffer, FileName, ExpectedContent, CSVMimeCodeTok);
    end;

    local procedure VerifyAdditionalReferencedDocument(var TempXMLBuffer: Record "XML Buffer" temporary; FileName: Text; ExpectedContent: Text; ExpectedMimeCode: Text)
    var
        TempXMLBufferBinaryObject: Record "XML Buffer" temporary;
        Base64Convert: Codeunit "Base64 Convert";
        DocumentEntryNo: Integer;
    begin
        DocumentEntryNo := FindAdditionalReferencedDocument(TempXMLBuffer, FileName);
        Assert.AreEqual(AdditionalDocumentTypeCodeTok, GetChildNodeValue(TempXMLBuffer, DocumentEntryNo, 'TypeCode'), StrSubstNo(IncorrectValueErr, 'TypeCode'));
        Assert.AreEqual(CopyStr(FileName, 1, StrPos(FileName, '.') - 1), GetChildNodeValue(TempXMLBuffer, DocumentEntryNo, 'Name'), StrSubstNo(IncorrectValueErr, 'Name'));
        GetChildNode(TempXMLBuffer, DocumentEntryNo, 'AttachmentBinaryObject', TempXMLBufferBinaryObject);
        Assert.AreEqual(Base64Convert.ToBase64(ExpectedContent), TempXMLBufferBinaryObject.GetValue(), StrSubstNo(IncorrectValueErr, 'AttachmentBinaryObject'));
        Assert.AreEqual(ExpectedMimeCode, GetChildNodeValue(TempXMLBuffer, TempXMLBufferBinaryObject."Entry No.", 'mimeCode'), StrSubstNo(IncorrectValueErr, 'mimeCode'));
        Assert.AreEqual(FileName, GetChildNodeValue(TempXMLBuffer, TempXMLBufferBinaryObject."Entry No.", 'filename'), StrSubstNo(IncorrectValueErr, 'filename'));
    end;

    local procedure FindAdditionalReferencedDocument(var TempXMLBuffer: Record "XML Buffer" temporary; FileName: Text): Integer
    begin
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Type, TempXMLBuffer.Type::Element);
        TempXMLBuffer.SetRange(Path, AdditionalReferencedDocumentTok);
        if TempXMLBuffer.FindSet() then
            repeat
                if GetChildNodeValue(TempXMLBuffer, TempXMLBuffer."Entry No.", 'IssuerAssignedID') = FileName then
                    exit(TempXMLBuffer."Entry No.");
            until TempXMLBuffer.Next() = 0;
        Error(AdditionalReferencedDocumentNotFoundErr, FileName);
    end;

    local procedure GetChildNodeValue(var TempXMLBuffer: Record "XML Buffer" temporary; ParentEntryNo: Integer; NodeName: Text): Text
    var
        TempXMLBufferChild: Record "XML Buffer" temporary;
    begin
        GetChildNode(TempXMLBuffer, ParentEntryNo, NodeName, TempXMLBufferChild);
        exit(TempXMLBufferChild.GetValue());
    end;

    local procedure GetChildNode(var TempXMLBuffer: Record "XML Buffer" temporary; ParentEntryNo: Integer; NodeName: Text; var TempXMLBufferChild: Record "XML Buffer" temporary)
    begin
        TempXMLBufferChild.Copy(TempXMLBuffer, true);
        TempXMLBufferChild.Reset();
        TempXMLBufferChild.SetRange("Parent Entry No.", ParentEntryNo);
        TempXMLBufferChild.SetRange(Name, NodeName);
        if not TempXMLBufferChild.FindFirst() then
            Error(ChildNodeNotFoundErr, NodeName, ParentEntryNo);
    end;

    local procedure NodeExistsByPath(var TempXMLBuffer: Record "XML Buffer" temporary; XPath: Text): Boolean
    begin
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Type, TempXMLBuffer.Type::Element);
        TempXMLBuffer.SetRange(Path, XPath);
        exit(TempXMLBuffer.FindFirst());
    end;

    local procedure CountNodesByPath(var TempXMLBuffer: Record "XML Buffer" temporary; XPath: Text): Integer
    begin
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Type, TempXMLBuffer.Type::Element);
        TempXMLBuffer.SetRange(Path, XPath);
        exit(TempXMLBuffer.Count());
    end;

    local procedure GetLastNodeByPathWithError(var TempXMLBuffer: Record "XML Buffer" temporary; XPath: Text): Text
    begin
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Type, TempXMLBuffer.Type::Element);
        TempXMLBuffer.SetRange(Path, XPath);
        if TempXMLBuffer.FindLast() then
            exit(TempXMLBuffer.Value);
        Error('Node not found: %1', XPath);
    end;

    local procedure VerifyLastLineAmountMatchesQuantityTimesPrice(var TempXMLBuffer: Record "XML Buffer" temporary; QuantityXPath: Text; PriceXPath: Text; LineAmountXPath: Text)
    var
        LineAmount: Decimal;
        Price: Decimal;
        Quantity: Decimal;
    begin
        Evaluate(Quantity, GetLastNodeByPathWithError(TempXMLBuffer, QuantityXPath), 9);
        Evaluate(Price, GetLastNodeByPathWithError(TempXMLBuffer, PriceXPath), 9);
        Evaluate(LineAmount, GetLastNodeByPathWithError(TempXMLBuffer, LineAmountXPath), 9);
        Assert.AreEqual(LineAmount, Round(Quantity * Price, 0.01), 'The quantity times the unit price must stay the net amount of the line.');
    end;

    local procedure GetVATRegistrationNo(VATRegistrationNo: Text[20]; CountryRegionCode: Code[10]): Text[30];
    begin
        if CopyStr(VATRegistrationNo, 1, 2) <> CountryRegionCode then
            exit(CountryRegionCode + VATRegistrationNo);
        exit(VATRegistrationNo);
    end;

    local procedure GetIBAN(IBAN: Text[50]) IBANFormatted: Text[50]
    begin
        // Format IBAN to remove spaces and ensure it is in uppercase
        if IBAN = '' then
            exit('');
        IBANFormatted := UpperCase(DelChr(IBAN, '=', ' '));
        exit(CopyStr(IBANFormatted, 1, 50));
    end;

    local procedure CalculateLineAmounts(SalesInvoiceHeader: Record "Sales Invoice Header"; var LineAmounts: Dictionary of [Text, Decimal])
    var
        SalesInvLine: Record "Sales Invoice Line";
        Currency: Record Currency;
    begin
        GetCurrencyCode(SalesInvoiceHeader."Currency Code", Currency);
        SalesInvLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvLine.FindSet();
        if SalesInvoiceHeader."Prices Including VAT" then
            repeat
                SalesInvLine."Line Discount Amount" := Round(SalesInvLine."Line Discount Amount" / (1 + SalesInvLine."VAT %" / 100), Currency."Amount Rounding Precision");
                SalesInvLine."Inv. Discount Amount" := Round(SalesInvLine."Inv. Discount Amount" / (1 + SalesInvLine."VAT %" / 100), Currency."Amount Rounding Precision");
                SalesInvLine."Unit Price" := Round(SalesInvLine."Unit Price" / (1 + SalesInvLine."VAT %" / 100), Currency."Amount Rounding Precision");
                SalesInvLine.Modify(true);
            until SalesInvLine.Next() = 0;

        SalesInvLine.CalcSums(Amount, "Amount Including VAT", "Inv. Discount Amount");

        if not LineAmounts.ContainsKey(SalesInvLine.FieldName(Amount)) then
            LineAmounts.Add(SalesInvLine.FieldName(Amount), SalesInvLine.Amount);
        if not LineAmounts.ContainsKey(SalesInvLine.FieldName("Amount Including VAT")) then
            LineAmounts.Add(SalesInvLine.FieldName("Amount Including VAT"), SalesInvLine."Amount Including VAT");
        if not LineAmounts.ContainsKey(SalesInvLine.FieldName("Inv. Discount Amount")) then
            LineAmounts.Add(SalesInvLine.FieldName("Inv. Discount Amount"), SalesInvLine."Inv. Discount Amount");
    end;

    local procedure CalculateLineAmounts(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var LineAmounts: Dictionary of [Text, Decimal])
    var
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        Currency: Record Currency;
    begin
        GetCurrencyCode(SalesCrMemoHeader."Currency Code", Currency);
        SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesCrMemoLine.FindSet();
        if SalesCrMemoHeader."Prices Including VAT" then
            repeat
                SalesCrMemoLine."Line Discount Amount" := Round(SalesCrMemoLine."Line Discount Amount" / (1 + SalesCrMemoLine."VAT %" / 100), Currency."Amount Rounding Precision");
                SalesCrMemoLine."Inv. Discount Amount" := Round(SalesCrMemoLine."Inv. Discount Amount" / (1 + SalesCrMemoLine."VAT %" / 100), Currency."Amount Rounding Precision");
                SalesCrMemoLine."Unit Price" := Round(SalesCrMemoLine."Unit Price" / (1 + SalesCrMemoLine."VAT %" / 100), Currency."Amount Rounding Precision");
                SalesCrMemoLine.Modify(true);
            until SalesCrMemoLine.Next() = 0;

        SalesCrMemoLine.CalcSums(Amount, "Amount Including VAT", "Inv. Discount Amount");

        if not LineAmounts.ContainsKey(SalesCrMemoLine.FieldName(Amount)) then
            LineAmounts.Add(SalesCrMemoLine.FieldName(Amount), SalesCrMemoLine.Amount);
        if not LineAmounts.ContainsKey(SalesCrMemoLine.FieldName("Amount Including VAT")) then
            LineAmounts.Add(SalesCrMemoLine.FieldName("Amount Including VAT"), SalesCrMemoLine."Amount Including VAT");
        if not LineAmounts.ContainsKey(SalesCrMemoLine.FieldName("Inv. Discount Amount")) then
            LineAmounts.Add(SalesCrMemoLine.FieldName("Inv. Discount Amount"), SalesCrMemoLine."Inv. Discount Amount");
    end;

    local procedure CalculateLineAmounts(ServiceInvoiceHeader: Record "Service Invoice Header"; var LineAmounts: Dictionary of [Text, Decimal])
    var
        ServiceInvoiceLine: Record "Service Invoice Line";
    begin
        ServiceInvoiceLine.SetRange("Document No.", ServiceInvoiceHeader."No.");
        ServiceInvoiceLine.CalcSums(Amount, "Amount Including VAT");

        if not LineAmounts.ContainsKey(ServiceInvoiceLine.FieldName(Amount)) then
            LineAmounts.Add(ServiceInvoiceLine.FieldName(Amount), ServiceInvoiceLine.Amount);
        if not LineAmounts.ContainsKey(ServiceInvoiceLine.FieldName("Amount Including VAT")) then
            LineAmounts.Add(ServiceInvoiceLine.FieldName("Amount Including VAT"), ServiceInvoiceLine."Amount Including VAT");
    end;

    local procedure CalculateLineAmounts(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var LineAmounts: Dictionary of [Text, Decimal])
    var
        ServiceCrMemoLine: Record "Service Cr.Memo Line";
    begin
        ServiceCrMemoLine.SetRange("Document No.", ServiceCrMemoHeader."No.");
        ServiceCrMemoLine.CalcSums(Amount, "Amount Including VAT");

        if not LineAmounts.ContainsKey(ServiceCrMemoLine.FieldName(Amount)) then
            LineAmounts.Add(ServiceCrMemoLine.FieldName(Amount), ServiceCrMemoLine.Amount);
        if not LineAmounts.ContainsKey(ServiceCrMemoLine.FieldName("Amount Including VAT")) then
            LineAmounts.Add(ServiceCrMemoLine.FieldName("Amount Including VAT"), ServiceCrMemoLine."Amount Including VAT");
    end;

    local procedure GetTotalTaxAmount(SalesInvoiceHeader: Record "Sales Invoice Header"): Decimal
    var
        SalesInvLine: Record "Sales Invoice Line";
    begin
        SalesInvLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvLine.SetFilter(
          "VAT Calculation Type", '%1|%2|%3',
          SalesInvLine."VAT Calculation Type"::"Normal VAT",
          SalesInvLine."VAT Calculation Type"::"Full VAT",
          SalesInvLine."VAT Calculation Type"::"Reverse Charge VAT");
        SalesInvLine.CalcSums(Amount, "Amount Including VAT");
        SalesInvLine.SetRange("VAT Calculation Type");
        exit(SalesInvLine."Amount Including VAT" - SalesInvLine.Amount);
    end;

    local procedure GetTotalTaxAmount(SalesCrMemoHeader: Record "Sales Cr.Memo Header"): Decimal
    var
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
    begin
        SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesCrMemoLine.SetFilter(
          "VAT Calculation Type", '%1|%2|%3',
          SalesCrMemoLine."VAT Calculation Type"::"Normal VAT",
          SalesCrMemoLine."VAT Calculation Type"::"Full VAT",
          SalesCrMemoLine."VAT Calculation Type"::"Reverse Charge VAT");
        SalesCrMemoLine.CalcSums(Amount, "Amount Including VAT");
        SalesCrMemoLine.SetRange("VAT Calculation Type");
        exit(SalesCrMemoLine."Amount Including VAT" - SalesCrMemoLine.Amount);
    end;

    local procedure GetTotalTaxAmount(ServiceInvoiceHeader: Record "Service Invoice Header"): Decimal
    var
        ServiceInvoiceLine: Record "Service Invoice Line";
    begin
        ServiceInvoiceLine.SetRange("Document No.", ServiceInvoiceHeader."No.");
        ServiceInvoiceLine.SetFilter(
          "VAT Calculation Type", '%1|%2|%3',
          ServiceInvoiceLine."VAT Calculation Type"::"Normal VAT",
          ServiceInvoiceLine."VAT Calculation Type"::"Full VAT",
          ServiceInvoiceLine."VAT Calculation Type"::"Reverse Charge VAT");
        ServiceInvoiceLine.CalcSums(Amount, "Amount Including VAT");
        ServiceInvoiceLine.SetRange("VAT Calculation Type");
        exit(ServiceInvoiceLine."Amount Including VAT" - ServiceInvoiceLine.Amount);
    end;

    local procedure GetTotalTaxAmount(ServiceCrMemoHeader: Record "Service Cr.Memo Header"): Decimal
    var
        ServiceCrMemoLine: Record "Service Cr.Memo Line";
    begin
        ServiceCrMemoLine.SetRange("Document No.", ServiceCrMemoHeader."No.");
        ServiceCrMemoLine.SetFilter(
          "VAT Calculation Type", '%1|%2|%3',
          ServiceCrMemoLine."VAT Calculation Type"::"Normal VAT",
          ServiceCrMemoLine."VAT Calculation Type"::"Full VAT",
          ServiceCrMemoLine."VAT Calculation Type"::"Reverse Charge VAT");
        ServiceCrMemoLine.CalcSums(Amount, "Amount Including VAT");
        ServiceCrMemoLine.SetRange("VAT Calculation Type");
        exit(ServiceCrMemoLine."Amount Including VAT" - ServiceCrMemoLine.Amount);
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

    local procedure UpdateReport(ReportUsage: Enum "Report Selection Usage"; ReportId: Integer)
    var
        ReportSelection: Record "Report Selections";
    begin
        if not ReportSelection.Get(ReportUsage, '1') then begin
            ReportSelection.Init();
            ReportSelection.Validate(Usage, ReportUsage);
            ReportSelection.Validate(Sequence, '1');
            ReportSelection.Validate("Report ID", ReportId);
            ReportSelection.Insert(true);
        end;
        if ReportSelection."Report ID" <> ReportId then begin
            ReportSelection.Validate("Report ID", ReportId);
            ReportSelection.Modify(true);
        end;
        ReportSelection.SetRange(Usage, ReportUsage);
        ReportSelection.SetFilter(Sequence, '<>1');
        if not ReportSelection.IsEmpty() then
            ReportSelection.DeleteAll(true);
    end;

    procedure FormatDate(VarDate: Date): Text[20];
    begin
        if VarDate = 0D then
            exit('17530101');
        exit(Format(VarDate, 0, '<Year4><Month,2><Day,2>'));
    end;

    local procedure CreateVATClauseWithVATEXCode(VATBusPostingGroup: Code[20]; VATProductPostingGroup: Code[20])
    var
        VATClause: Record "VAT Clause";
        VATPostingSetup: Record "VAT Posting Setup";
        VATClauseCode: Code[10];
    begin
        VATClauseCode := LibraryUtility.GenerateRandomCode(VATClause.FieldNo(Code), Database::"VAT Clause");
        VATClause.Init();
        VATClause.Validate(Code, VATClauseCode);
        VATClause.Validate(Description, 'Not subject to VAT');
        VATClause.Validate("VATEX Code", 'VATEX-EU-O');
        VATClause.Insert(true);
        VATPostingSetup.Get(VATBusPostingGroup, VATProductPostingGroup);
        VATPostingSetup.Validate("VAT Clause Code", VATClauseCode);
        VATPostingSetup.Modify(true);
    end;

    local procedure SetCompanyRegistrationNo(RegistrationNo: Text[20])
    begin
        CompanyInformation.Get();
        CompanyInformation.GLN := '';
        CompanyInformation."Use GLN in Electronic Document" := false;
        CompanyInformation."VAT Registration No." := '';
        CompanyInformation."Registration No." := RegistrationNo;
        CompanyInformation."Use Reg. No. in E-Document" := true;
        CompanyInformation.Modify();
    end;

    #region ZUGFeRDProfile
    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDXRechnungProfileKeepsXRechnungGuideline()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] A ZUGFeRD service with the default profile XRechnung exports the XRechnung specification identifier (BT-24)
        Initialize();

        // [GIVEN] A posted sales invoice and a ZUGFeRD service with the default profile
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        Assert.AreEqual("ZUGFeRD Profile"::XRechnung, EDocumentService."ZUGFeRD Profile", 'The default ZUGFeRD profile must be XRechnung');

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The XRechnung specification identifier is exported
        Assert.AreEqual(XRechnungGuidelineIDTok, GetNodeByPathWithError(TempXMLBuffer, GuidelineIDTok), StrSubstNo(IncorrectValueErr, GuidelineIDTok));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDExtendedProfileWritesExtendedGuideline()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] A ZUGFeRD service with the profile Extended exports the EXTENDED specification identifier (BT-24)
        Initialize();

        // [GIVEN] A posted sales invoice and a ZUGFeRD service with the profile Extended
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The EXTENDED specification identifier is exported
        Assert.AreEqual(ExtendedGuidelineIDTok, GetNodeByPathWithError(TempXMLBuffer, GuidelineIDTok), StrSubstNo(IncorrectValueErr, GuidelineIDTok));
    end;

    [Test]
    procedure ZUGFeRDExtendedProfileEmbedsFacturXFileName()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        LocalExportZUGFeRDDocument: Codeunit "Export ZUGFeRD Document";
        RenderingPayload: JsonObject;
        RenderingPayloadText: Text;
    begin
        // [SCENARIO] The EXTENDED profile embeds the XML as factur-x.xml instead of xrechnung.xml (BR-HYBRID)
        Initialize();

        // [GIVEN] A posted sales invoice and a ZUGFeRD service with the profile Extended
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);

        // [WHEN] The XML is created and added to the rendering payload for the service
        LocalExportZUGFeRDDocument.SetEDocumentService(EDocumentService);
        LocalExportZUGFeRDDocument.CreateAndAddXMLAttachmentToRenderingPayload(SalesInvoiceHeader, RenderingPayload);

        // [THEN] The attachment is named factur-x.xml
        RenderingPayload.WriteTo(RenderingPayloadText);
        Assert.IsTrue(RenderingPayloadText.Contains('factur-x.xml'), 'The EXTENDED profile must embed factur-x.xml');
        Assert.IsFalse(RenderingPayloadText.Contains('xrechnung.xml'), 'The EXTENDED profile must not embed xrechnung.xml');
    end;

    [Test]
    procedure ExtendedSchemaRejectsElementOutsideTheProfile()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        LocalExportZUGFeRDDocument: Codeunit "Export ZUGFeRD Document";
        TempBlob: Codeunit "Temp Blob";
        XmlInStream: InStream;
        XmlOutStream: OutStream;
        XmlText: Text;
        IssueDateTimeEndTok: Label '</ram:IssueDateTime>', Locked = true;
        OutsideProfileElementTok: Label '<ram:ControlRequirementIndicator><udt:Indicator>true</udt:Indicator></ram:ControlRequirementIndicator>', Locked = true;
    begin
        // [SCENARIO] The EXTENDED schema rejects an element that the full CII schema allows but the profile EXTENDED does not know
        Initialize();

        // [GIVEN] The XML of a posted sales invoice with the EXTENDED profile
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);
        LocalExportZUGFeRDDocument.SetEDocumentService(EDocumentService);
        TempBlob.CreateOutStream(XmlOutStream, TextEncoding::UTF8);
        LocalExportZUGFeRDDocument.CreateXML(SalesInvoiceHeader, XmlOutStream);
        TempBlob.CreateInStream(XmlInStream, TextEncoding::UTF8);
        XmlInStream.Read(XmlText);

        // [GIVEN] A control requirement indicator in the document header, which only the full CII schema knows
        Assert.IsTrue(XmlText.Contains(IssueDateTimeEndTok), StrSubstNo(IncorrectValueErr, IssueDateTimeEndTok));
        XmlText := XmlText.Replace(IssueDateTimeEndTok, IssueDateTimeEndTok + OutsideProfileElementTok);
        Clear(TempBlob);
        TempBlob.CreateOutStream(XmlOutStream, TextEncoding::UTF8);
        XmlOutStream.WriteText(XmlText);
        TempBlob.CreateInStream(XmlInStream, TextEncoding::UTF8);

        // [WHEN] The XML is validated against both schemas
        DEXMLDocumentValidator.ValidateZUGFeRDXML(XmlInStream);
        XmlInStream.ResetPosition();
        asserterror DEXMLDocumentValidator.ValidateZUGFeRDExtendedXML(XmlInStream);

        // [THEN] Only the EXTENDED schema reports the element
        Assert.ExpectedError('ControlRequirementIndicator');
    end;

    [Test]
    procedure ZUGFeRDProfileCanBeOverriddenPerDocument()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] A subscriber of OnAfterResolveZUGFeRDProfile can export one document with the EXTENDED profile
        Initialize();

        // [GIVEN] A posted sales invoice, a ZUGFeRD service with the default profile and a subscriber that forces EXTENDED
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        LibraryEDocDE.ForceZUGFeRDExtendedProfile();

        // [WHEN] Export ZUGFeRD Electronic Document.
        BindSubscription(LibraryEDocDE);
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);

        // [THEN] The EXTENDED specification identifier is exported
        Assert.AreEqual(ExtendedGuidelineIDTok, GetNodeByPathWithError(TempXMLBuffer, GuidelineIDTok), StrSubstNo(IncorrectValueErr, GuidelineIDTok));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDExtendedProfileWithSubLines()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        UsedPartAmount: Decimal;
        UsedPartAmountInclVAT: Decimal;
        DespatchAdviceNo: Code[20];
    begin
        // [SCENARIO] Automotive invoice in the EXTENDED profile: header notes, sub-lines, an additional old-part value line,
        // the old-part value as paid amount and a despatch advice reference, all from event subscribers
        Initialize();

        // [GIVEN] A posted sales invoice with two lines and a ZUGFeRD service with the profile Extended
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithTwoLines("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.FindFirst();

        // [GIVEN] Subscribers that add the notes ADU and REG, put the second line and an old-part value line of 100 under the first line,
        // set the old-part value as paid amount and add a despatch advice reference
        UsedPartAmount := 100;
        DespatchAdviceNo := LibraryUtility.GenerateGUID();
        LibraryEDocDE.EnableZUGFeRDSubLineScenario(UsedPartAmount, GetAdditionalLineNo(), DespatchAdviceNo);
        UsedPartAmountInclVAT := LibraryEDocDE.GetUsedPartAmountIncludingVAT(SalesInvoiceLine."VAT %");

        // [WHEN] Export ZUGFeRD Electronic Document.
        BindSubscription(LibraryEDocDE);
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);

        // [THEN] The notes, sub-lines, additional line, totals and despatch advice are exported
        SalesInvoiceHeader.CalcFields(Amount, "Amount Including VAT");
        VerifySubLineScenario(TempXMLBuffer, SalesInvoiceLine."Line No.", SalesInvoiceHeader.Amount, SalesInvoiceHeader."Amount Including VAT", UsedPartAmount, UsedPartAmountInclVAT, DespatchAdviceNo);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInZUGFeRDExtendedProfileWithSubLines()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        UsedPartAmount: Decimal;
        UsedPartAmountInclVAT: Decimal;
        DespatchAdviceNo: Code[20];
    begin
        // [SCENARIO] Automotive credit memo in the EXTENDED profile: the same events work for credit memos
        Initialize();

        // [GIVEN] A posted sales credit memo with two lines and a ZUGFeRD service with the profile Extended
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithTwoLines("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);
        SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesCrMemoLine.FindFirst();

        // [GIVEN] The automotive subscribers
        UsedPartAmount := 100;
        DespatchAdviceNo := LibraryUtility.GenerateGUID();
        LibraryEDocDE.EnableZUGFeRDSubLineScenario(UsedPartAmount, GetAdditionalLineNo(), DespatchAdviceNo);
        UsedPartAmountInclVAT := LibraryEDocDE.GetUsedPartAmountIncludingVAT(SalesCrMemoLine."VAT %");

        // [WHEN] Export ZUGFeRD Electronic Document.
        BindSubscription(LibraryEDocDE);
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);

        // [THEN] The notes, sub-lines, additional line, totals and despatch advice are exported
        SalesCrMemoHeader.CalcFields(Amount, "Amount Including VAT");
        VerifySubLineScenario(TempXMLBuffer, SalesCrMemoLine."Line No.", SalesCrMemoHeader.Amount, SalesCrMemoHeader."Amount Including VAT", UsedPartAmount, UsedPartAmountInclVAT, DespatchAdviceNo);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDXRechnungProfileOmitsSubLineElements()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Parent line and sub-line type exist only in EXTENDED: the XRechnung profile ignores them, the other event data is still exported
        Initialize();

        // [GIVEN] A posted sales invoice with two lines and a ZUGFeRD service with the default profile
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithTwoLines("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        LibraryEDocDE.EnableZUGFeRDSubLineScenario(100, GetAdditionalLineNo(), LibraryUtility.GenerateGUID());

        // [WHEN] Export ZUGFeRD Electronic Document.
        BindSubscription(LibraryEDocDE);
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);

        // [THEN] No parent line and no sub-line type are exported
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceLineTok + '/ram:AssociatedDocumentLineDocument/ram:ParentLineID');
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceLineTok + '/ram:AssociatedDocumentLineDocument/ram:LineStatusReasonCode');
        // [THEN] The additional line and the notes are exported
        Assert.AreEqual(3, CountNodesByPath(TempXMLBuffer, InvoiceLineTok), 'The additional line must be exported');
        Assert.AreEqual(2, CountNodesByPath(TempXMLBuffer, HeaderNoteTok), 'The notes must be exported');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInZUGFeRDFormatWithOwnLineIDs()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] A subscriber can replace the line ID (BT-126), for example with an own position numbering
        Initialize();

        // [GIVEN] A posted sales invoice and a subscriber that prefixes every line ID with 'POS-'
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        LibraryEDocDE.SetZUGFeRDLineIDPrefix('POS-');
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.FindFirst();

        // [WHEN] Export ZUGFeRD Electronic Document.
        BindSubscription(LibraryEDocDE);
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);

        // [THEN] The line ID is the one of the subscriber
        Assert.AreEqual('POS-' + Format(SalesInvoiceLine."Line No."), GetNodeByPathWithError(TempXMLBuffer, InvoiceLineTok + '/ram:AssociatedDocumentLineDocument/ram:LineID'), 'Line ID');
    end;

    [Test]
    procedure ExportZUGFeRDWithAdditionalLineThatReusesALineNoFails()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] An additional line must not reuse the line number of a document line
        Initialize();

        // [GIVEN] A posted sales invoice and a subscriber that adds a line with the line number of the first document line
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.FindFirst();
        LibraryEDocDE.EnableZUGFeRDSubLineScenario(100, SalesInvoiceLine."Line No.", LibraryUtility.GenerateGUID());

        // [WHEN] Export ZUGFeRD Electronic Document.
        BindSubscription(LibraryEDocDE);
        asserterror ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);

        // [THEN] The export fails with an error about the line number
        Assert.ExpectedError('uses a line number that the document already has');
    end;

    #region FP2 parties
    [Test]
    procedure ExtendedBuyerIsSellToAndInvoiceeIsBillToWhenVATIsCalculatedFromSellTo()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] D-05/D-06: with "Bill-to/Sell-to VAT Calc." = Sell-to, the EXTENDED buyer is the sell-to customer
        // whose VAT data was posted, and the other bill-to customer becomes the invoicee
        Initialize();

        // [GIVEN] G/L Setup calculates VAT from the sell-to customer
        SetBillToSellToVATCalc(GeneralLedgerSetup."Bill-to/Sell-to VAT Calc."::"Sell-to/Buy-from No.");
        // [GIVEN] A posted invoice whose bill-to customer differs from the sell-to customer
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithOtherBillToCustomer());
        // [GIVEN] The EXTENDED profile
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The buyer is the sell-to customer, the invoicee the bill-to customer with its VAT ID
        Assert.AreEqual(SalesInvoiceHeader."Sell-to Customer Name", GetNodeByPathWithError(TempXMLBuffer, BuyerTok + '/ram:Name'), StrSubstNo(IncorrectValueErr, BuyerTok));
        Assert.AreEqual(SalesInvoiceHeader."Bill-to Name", GetNodeByPathWithError(TempXMLBuffer, InvoiceeTok + '/ram:Name'), StrSubstNo(IncorrectValueErr, InvoiceeTok));
        Assert.IsTrue(NodeExistsByPath(TempXMLBuffer, InvoiceeTok + '/ram:SpecifiedTaxRegistration/ram:ID'), 'The invoicee must carry the VAT ID of the bill-to customer');
    end;

    [Test]
    procedure ExtendedBuyerIsBillToAndNoInvoiceeWhenVATIsCalculatedFromBillTo()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] D-05/D-06: with "Bill-to/Sell-to VAT Calc." = Bill-to, the EXTENDED buyer stays the bill-to customer and no invoicee is written
        Initialize();

        // [GIVEN] G/L Setup calculates VAT from the bill-to customer, a posted invoice with another bill-to customer, the EXTENDED profile
        SetBillToSellToVATCalc(GeneralLedgerSetup."Bill-to/Sell-to VAT Calc."::"Bill-to/Pay-to No.");
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithOtherBillToCustomer());
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The buyer is the bill-to customer, there is no invoicee
        Assert.AreEqual(SalesInvoiceHeader."Bill-to Name", GetNodeByPathWithError(TempXMLBuffer, BuyerTok + '/ram:Name'), StrSubstNo(IncorrectValueErr, BuyerTok));
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceeTok);
    end;

    [Test]
    procedure XRechnungProfileKeepsBillToBuyerAndWritesNoInvoicee()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] The buyer selection by VAT calculation applies to EXTENDED only; XRechnung keeps the bill-to customer
        Initialize();

        // [GIVEN] G/L Setup calculates VAT from the sell-to customer, a posted invoice with another bill-to customer, the XRechnung profile
        SetBillToSellToVATCalc(GeneralLedgerSetup."Bill-to/Sell-to VAT Calc."::"Sell-to/Buy-from No.");
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithOtherBillToCustomer());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The buyer is the bill-to customer, there is no invoicee
        Assert.AreEqual(SalesInvoiceHeader."Bill-to Name", GetNodeByPathWithError(TempXMLBuffer, BuyerTok + '/ram:Name'), StrSubstNo(IncorrectValueErr, BuyerTok));
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceeTok);
    end;

    [Test]
    procedure ExtendedShipToUsesShipToAddressAndContact()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] EXTENDED writes the deliver-to party (BG-13) from the ship-to fields, with the ship-to contact
        Initialize();

        // [GIVEN] A posted invoice whose ship-to name, address and contact differ from the sell-to data
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice);
        SalesHeader.Validate("Ship-to Name", LibraryUtility.GenerateGUID());
        SalesHeader.Validate("Ship-to Address", LibraryUtility.GenerateGUID());
        SalesHeader.Validate("Ship-to Contact", LibraryUtility.GenerateGUID());
        SalesHeader.Modify(true);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        // [GIVEN] The EXTENDED profile
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Name, address and contact of the ship-to party come from the ship-to fields
        Assert.AreEqual(SalesInvoiceHeader."Ship-to Name", GetNodeByPathWithError(TempXMLBuffer, ShipToTok + '/ram:Name'), StrSubstNo(IncorrectValueErr, ShipToTok));
        Assert.AreEqual(SalesInvoiceHeader."Ship-to Address", GetNodeByPathWithError(TempXMLBuffer, ShipToTok + '/ram:PostalTradeAddress/ram:LineOne'), StrSubstNo(IncorrectValueErr, ShipToTok));
        Assert.AreEqual(SalesInvoiceHeader."Ship-to Contact", GetNodeByPathWithError(TempXMLBuffer, ShipToTok + '/ram:DefinedTradeContact/ram:PersonName'), StrSubstNo(IncorrectValueErr, ShipToTok));
    end;

    [Test]
    procedure ExtendedShipFromIsLocationWithOwnAddress()
    var
        Location: Record Location;
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] EXTENDED writes the ship-from party (BG-X-30) from the location when its address differs from the seller's
        Initialize();

        // [GIVEN] A location with its own address and a posted invoice from that location (G/L line, no inventory needed)
        CreateLocationWithAddress(Location);
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice);
        SalesHeader.Validate("Location Code", Location.Code);
        SalesHeader.Modify(true);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::"G/L Account", false);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        // [GIVEN] The EXTENDED profile
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The ship-from party carries name and address of the location
        Assert.AreEqual(Location.Name, GetNodeByPathWithError(TempXMLBuffer, ShipFromTok + '/ram:Name'), StrSubstNo(IncorrectValueErr, ShipFromTok));
        Assert.AreEqual(Location.Address, GetNodeByPathWithError(TempXMLBuffer, ShipFromTok + '/ram:PostalTradeAddress/ram:LineOne'), StrSubstNo(IncorrectValueErr, ShipFromTok));
    end;
    #endregion

    #region FP0 fixes
    [Test]
    procedure InvoiceWithoutShipmentDateHasNoDeliveryDate()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] CII R74: without a shipment date the delivery date is omitted instead of written as 17530101
        Initialize();

        // [GIVEN] A posted invoice without shipment date
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceHeader."Shipment Date" := 0D;
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] No actual delivery event
        VerifyNodeDoesNotExist(TempXMLBuffer, DeliveryTok + '/ram:ActualDeliverySupplyChainEvent');
    end;

    [Test]
    procedure BuyerCountryIsAddressCountryNotVATCountry()
    var
        CountryRegion: Record "Country/Region";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] BT-55 is the country of the buyer's address; the VAT country of the posting can differ
        Initialize();

        // [GIVEN] A posted invoice with a domestic bill-to address and another VAT country
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        LibraryERM.CreateCountryRegion(CountryRegion);
        SalesInvoiceHeader."Bill-to Country/Region Code" := CompanyInformation."Country/Region Code";
        SalesInvoiceHeader."VAT Country/Region Code" := CountryRegion.Code;
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The buyer's country is the ISO code of the bill-to country
        CountryRegion.Get(CompanyInformation."Country/Region Code");
        Assert.AreEqual(CountryRegion."ISO Code", GetNodeByPathWithError(TempXMLBuffer, BuyerTok + '/ram:PostalTradeAddress/ram:CountryID'), StrSubstNo(IncorrectValueErr, BuyerTok));
    end;

    [Test]
    procedure VATBreakdownSeparatesCategoriesWithTheSameRate()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] D-15: lines with the same VAT rate but different VAT categories get one VAT breakdown each
        Initialize();

        // [GIVEN] A posted invoice with two lines at the same VAT rate, the second one in another VAT category
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithTwoLines("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.FindLast();
        SalesInvoiceLine."Tax Category" := 'AE';
        SalesInvoiceLine.Modify(false);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Two VAT breakdowns, the second one for category AE with the basis of the second line
        Assert.AreEqual(2, CountNodesByPath(TempXMLBuffer, HeaderTradeTaxTok), 'Number of VAT breakdowns');
        Assert.AreEqual('AE', GetLastNodeByPathWithError(TempXMLBuffer, HeaderTradeTaxTok + '/ram:CategoryCode'), StrSubstNo(IncorrectValueErr, HeaderTradeTaxTok));
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesInvoiceLine.Amount), GetLastNodeByPathWithError(TempXMLBuffer, HeaderTradeTaxTok + '/ram:BasisAmount'), StrSubstNo(IncorrectValueErr, HeaderTradeTaxTok));
    end;
    #endregion

    #region FP3 payment
    [Test]
    procedure ExtendedInvoiceWritesPaymentDiscountTerms()
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] EXTENDED writes the payment discount (BT-X-282..287) from the posted invoice and its ledger entry
        Initialize();

        // [GIVEN] The discount base includes VAT
        SetPmtDiscExclVAT(false);
        // [GIVEN] A posted invoice with payment terms that grant a payment discount
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithPaymentDiscount());
        // [GIVEN] The EXTENDED profile
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Basis date = document date, period = days until the discount date, percentage, base incl. VAT and the posted discount
        SalesInvoiceHeader.CalcFields("Amount Including VAT");
        CustLedgerEntry.SetRange("Document Type", CustLedgerEntry."Document Type"::Invoice);
        CustLedgerEntry.SetRange("Document No.", SalesInvoiceHeader."No.");
        CustLedgerEntry.FindFirst();
        Assert.AreEqual(FormatDate(SalesInvoiceHeader."Document Date"), GetNodeByPathWithError(TempXMLBuffer, DiscountTermsTok + '/ram:BasisDateTime/udt:DateTimeString'), StrSubstNo(IncorrectValueErr, DiscountTermsTok));
        Assert.AreEqual(Format(SalesInvoiceHeader."Pmt. Discount Date" - SalesInvoiceHeader."Document Date"), GetNodeByPathWithError(TempXMLBuffer, DiscountTermsTok + '/ram:BasisPeriodMeasure'), StrSubstNo(IncorrectValueErr, DiscountTermsTok));
        Assert.AreEqual(ExportZUGFeRDDocument.FormatFiveDecimal(SalesInvoiceHeader."Payment Discount %"), GetNodeByPathWithError(TempXMLBuffer, DiscountTermsTok + '/ram:CalculationPercent'), StrSubstNo(IncorrectValueErr, DiscountTermsTok));
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(SalesInvoiceHeader."Amount Including VAT"), GetNodeByPathWithError(TempXMLBuffer, DiscountTermsTok + '/ram:BasisAmount'), StrSubstNo(IncorrectValueErr, DiscountTermsTok));
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(CustLedgerEntry."Original Pmt. Disc. Possible"), GetNodeByPathWithError(TempXMLBuffer, DiscountTermsTok + '/ram:ActualDiscountAmount'), StrSubstNo(IncorrectValueErr, DiscountTermsTok));
    end;

    [Test]
    procedure XRechnungProfileWritesNoPaymentDiscountTerms()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] The structured payment discount exists in EXTENDED only
        Initialize();

        // [GIVEN] A posted invoice with payment discount and the XRechnung profile
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithPaymentDiscount());

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] No discount terms
        VerifyNodeDoesNotExist(TempXMLBuffer, DiscountTermsTok);
    end;

    [Test]
    procedure ExtendedInvoiceWritesPaymentReferenceMeansTextAndAccountName()
    var
        PaymentMethod: Record "Payment Method";
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] EXTENDED writes the remittance information (BT-83), the payment means text (BT-82) and the account name (BT-85)
        Initialize();

        // [GIVEN] A posted invoice paid by credit transfer (payment means code 58)
        PaymentMethod.Get(LibraryEDocDE.CreatePaymentMethodWithMeansCode('58'));
        PaymentMethod.Description := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(PaymentMethod.Description));
        PaymentMethod.Modify(false);
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice);
        SalesHeader.Validate("Payment Method Code", PaymentMethod.Code);
        SalesHeader.Modify(true);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        // [GIVEN] The EXTENDED profile
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Payment reference = invoice no. (no own payment reference), payment means text = payment method, account name = company name
        Assert.AreEqual(SalesInvoiceHeader."No.", GetNodeByPathWithError(TempXMLBuffer, SettlementTok + '/ram:PaymentReference'), StrSubstNo(IncorrectValueErr, SettlementTok));
        Assert.AreEqual(PaymentMethod.Description, GetNodeByPathWithError(TempXMLBuffer, SettlementTok + '/ram:SpecifiedTradeSettlementPaymentMeans/ram:Information'), StrSubstNo(IncorrectValueErr, SettlementTok));
        Assert.AreEqual(CompanyInformation.Name, GetNodeByPathWithError(TempXMLBuffer, SettlementTok + '/ram:SpecifiedTradeSettlementPaymentMeans/ram:PayeePartyCreditorFinancialAccount/ram:AccountName'), StrSubstNo(IncorrectValueErr, SettlementTok));
    end;
    #endregion

    #region FP4 references
    [Test]
    procedure ExtendedInvoiceLineFromOrderWritesSellerOrderAndDeliveryNote()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        SalesShipmentHeader: Record "Sales Shipment Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] EXTENDED writes the order line (BG-X-81) and the shipment (BT-X-85, BG-X-83) the invoice line comes from
        Initialize();

        // [GIVEN] An order posted as shipped and invoiced: the invoice line is linked to the shipment through the item ledger entry
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceFromOrder());
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.FindFirst();
        SalesShipmentHeader.SetRange("Order No.", SalesInvoiceHeader."Order No.");
        SalesShipmentHeader.FindFirst();
        // [GIVEN] The EXTENDED profile
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Order no. and order line no. of the line
        Assert.AreEqual(SalesInvoiceLine."Order No.", GetNodeByPathWithError(TempXMLBuffer, LineAgreementTok + '/ram:SellerOrderReferencedDocument/ram:IssuerAssignedID'), StrSubstNo(IncorrectValueErr, LineAgreementTok));
        Assert.AreEqual(Format(SalesInvoiceLine."Order Line No."), GetNodeByPathWithError(TempXMLBuffer, LineAgreementTok + '/ram:SellerOrderReferencedDocument/ram:LineID'), StrSubstNo(IncorrectValueErr, LineAgreementTok));
        // [THEN] Shipment no., its date as delivery date and as date of the delivery note
        Assert.AreEqual(SalesShipmentHeader."No.", GetNodeByPathWithError(TempXMLBuffer, LineDeliveryTok + '/ram:DeliveryNoteReferencedDocument/ram:IssuerAssignedID'), StrSubstNo(IncorrectValueErr, LineDeliveryTok));
        Assert.AreEqual(FormatDate(SalesShipmentHeader."Posting Date"), GetNodeByPathWithError(TempXMLBuffer, LineDeliveryTok + '/ram:DeliveryNoteReferencedDocument/ram:FormattedIssueDateTime/qdt:DateTimeString'), StrSubstNo(IncorrectValueErr, LineDeliveryTok));
        Assert.AreEqual(FormatDate(SalesShipmentHeader."Posting Date"), GetNodeByPathWithError(TempXMLBuffer, LineDeliveryTok + '/ram:ActualDeliverySupplyChainEvent/ram:OccurrenceDateTime/udt:DateTimeString'), StrSubstNo(IncorrectValueErr, LineDeliveryTok));
    end;

    [Test]
    procedure ExtendedInvoiceWritesQuotationIncotermsAndProject()
    var
        Job: Record Job;
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] EXTENDED writes Incoterms (BT-X-145), the quote (BT-X-403) and the project of all lines (BT-11)
        Initialize();

        // [GIVEN] A posted invoice from quote Q with shipment method FCA, all lines for project J
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceHeader."Quote No." := LibraryUtility.GenerateGUID();
        SalesInvoiceHeader."Shipment Method Code" := 'FCA';
        SalesInvoiceHeader.Modify(false);
        CreateJob(Job);
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.ModifyAll("Job No.", Job."No.", false);
        // [GIVEN] The EXTENDED profile
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Delivery terms FCA, quote no., project no. and name
        Assert.AreEqual('FCA', GetNodeByPathWithError(TempXMLBuffer, AgreementTok + '/ram:ApplicableTradeDeliveryTerms/ram:DeliveryTypeCode'), StrSubstNo(IncorrectValueErr, AgreementTok));
        Assert.AreEqual(SalesInvoiceHeader."Quote No.", GetNodeByPathWithError(TempXMLBuffer, AgreementTok + '/ram:QuotationReferencedDocument/ram:IssuerAssignedID'), StrSubstNo(IncorrectValueErr, AgreementTok));
        Assert.AreEqual(Job."No.", GetNodeByPathWithError(TempXMLBuffer, AgreementTok + '/ram:SpecifiedProcuringProject/ram:ID'), StrSubstNo(IncorrectValueErr, AgreementTok));
        Assert.AreEqual(Job.Description, GetNodeByPathWithError(TempXMLBuffer, AgreementTok + '/ram:SpecifiedProcuringProject/ram:Name'), StrSubstNo(IncorrectValueErr, AgreementTok));
    end;
    #endregion

    #region FP5 line data
    [Test]
    procedure ExtendedInvoiceLineWritesItemData()
    var
        CountryRegion: Record "Country/Region";
        Item: Record Item;
        ItemAttribute: Record "Item Attribute";
        ItemAttributeValue: Record "Item Attribute Value";
        ItemVariant: Record "Item Variant";
        Manufacturer: Record Manufacturer;
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] EXTENDED writes variant, description 2, attributes, tariff no., country of origin and manufacturer of the item (BG-31, BG-32)
        Initialize();

        // [GIVEN] A posted invoice line for item I with variant V and description 2
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.FindFirst();
        LibraryInventory.CreateItemVariant(ItemVariant, SalesInvoiceLine."No.");
        ItemVariant.Description := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(ItemVariant.Description));
        ItemVariant.Modify(false);
        SalesInvoiceLine."Variant Code" := ItemVariant.Code;
        SalesInvoiceLine."Description 2" := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(SalesInvoiceLine."Description 2"));
        SalesInvoiceLine.Modify(false);
        // [GIVEN] Item I with a text attribute, a tariff no., a country of origin and a manufacturer
        LibraryInventory.CreateItemAttribute(ItemAttribute, ItemAttribute.Type::Text, '');
        LibraryInventory.CreateItemAttributeValue(ItemAttributeValue, ItemAttribute.ID, LibraryUtility.GenerateGUID());
        LibraryInventory.CreateItemAttributeValueMapping(Database::Item, SalesInvoiceLine."No.", ItemAttribute.ID, ItemAttributeValue.ID);
        Manufacturer.Init();
        Manufacturer.Code := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(Manufacturer.Code));
        Manufacturer.Name := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(Manufacturer.Name));
        Manufacturer.Insert(false);
        Item.Get(SalesInvoiceLine."No.");
        Item."Tariff No." := '84099100';
        Item."Country/Region of Origin Code" := CompanyInformation."Country/Region Code";
        Item."Manufacturer Code" := Manufacturer.Code;
        Item.Modify(false);
        // [GIVEN] The EXTENDED profile
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] All item data is in the product of the line
        CountryRegion.Get(CompanyInformation."Country/Region Code");
        Assert.AreEqual(ItemVariant.Code, GetNodeByPathWithError(TempXMLBuffer, ProductTok + '/ram:ModelID'), StrSubstNo(IncorrectValueErr, ProductTok));
        Assert.AreEqual(SalesInvoiceLine."Description 2", GetNodeByPathWithError(TempXMLBuffer, ProductTok + '/ram:Description'), StrSubstNo(IncorrectValueErr, ProductTok));
        Assert.AreEqual(ItemVariant.Description, GetNodeByPathWithError(TempXMLBuffer, ProductTok + '/ram:ModelName'), StrSubstNo(IncorrectValueErr, ProductTok));
        Assert.AreEqual(ItemAttribute.Name, GetNodeByPathWithError(TempXMLBuffer, ProductTok + '/ram:ApplicableProductCharacteristic/ram:Description'), StrSubstNo(IncorrectValueErr, ProductTok));
        Assert.AreEqual(ItemAttributeValue.Value, GetNodeByPathWithError(TempXMLBuffer, ProductTok + '/ram:ApplicableProductCharacteristic/ram:Value'), StrSubstNo(IncorrectValueErr, ProductTok));
        Assert.AreEqual(Item."Tariff No.", GetNodeByPathWithError(TempXMLBuffer, ProductTok + '/ram:DesignatedProductClassification/ram:ClassCode'), StrSubstNo(IncorrectValueErr, ProductTok));
        Assert.AreEqual(CountryRegion."ISO Code", GetNodeByPathWithError(TempXMLBuffer, ProductTok + '/ram:OriginTradeCountry/ram:ID'), StrSubstNo(IncorrectValueErr, ProductTok));
        Assert.AreEqual(Manufacturer.Name, GetNodeByPathWithError(TempXMLBuffer, ProductTok + '/ram:ManufacturerTradeParty/ram:Name'), StrSubstNo(IncorrectValueErr, ProductTok));
    end;

    [Test]
    procedure ExtendedInvoiceLineWritesNoteExemptionAndDiscountPercent()
    var
        AttachedSalesInvoiceLine: Record "Sales Invoice Line";
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] EXTENDED writes the attached text as line note (BT-127), the VAT exemption of the line and the line discount percentage
        Initialize();

        // [GIVEN] A posted invoice with a line discount and a text line attached to the item line
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, true);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.FindFirst();
        AttachedSalesInvoiceLine.Init();
        AttachedSalesInvoiceLine."Document No." := SalesInvoiceLine."Document No.";
        AttachedSalesInvoiceLine."Line No." := SalesInvoiceLine."Line No." + 1;
        AttachedSalesInvoiceLine.Type := AttachedSalesInvoiceLine.Type::" ";
        AttachedSalesInvoiceLine.Description := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(AttachedSalesInvoiceLine.Description));
        AttachedSalesInvoiceLine."Attached to Line No." := SalesInvoiceLine."Line No.";
        AttachedSalesInvoiceLine.Insert(false);
        // [GIVEN] A VAT clause with VATEX code for the VAT posting setup of the line
        CreateVATClauseWithVATEXCode(SalesInvoiceLine."VAT Bus. Posting Group", SalesInvoiceLine."VAT Prod. Posting Group");
        // [GIVEN] The EXTENDED profile
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] One line with the attached text as note
        Assert.AreEqual(1, CountNodesByPath(TempXMLBuffer, InvoiceLineTok), 'Number of lines');
        Assert.AreEqual(AttachedSalesInvoiceLine.Description, GetNodeByPathWithError(TempXMLBuffer, InvoiceLineTok + '/ram:AssociatedDocumentLineDocument/ram:IncludedNote/ram:Content'), StrSubstNo(IncorrectValueErr, InvoiceLineTok));
        // [THEN] Exemption code and reason in the VAT of the line
        Assert.AreEqual('VATEX-EU-O', GetNodeByPathWithError(TempXMLBuffer, LineSettlementTok + '/ram:ApplicableTradeTax/ram:ExemptionReasonCode'), StrSubstNo(IncorrectValueErr, LineSettlementTok));
        Assert.AreEqual('Not subject to VAT', GetNodeByPathWithError(TempXMLBuffer, LineSettlementTok + '/ram:ApplicableTradeTax/ram:ExemptionReason'), StrSubstNo(IncorrectValueErr, LineSettlementTok));
        // [THEN] Line discount with percentage and reason code 95
        Assert.AreEqual(ExportZUGFeRDDocument.FormatFiveDecimal(SalesInvoiceLine."Line Discount %"), GetNodeByPathWithError(TempXMLBuffer, InvoiceLineAllowanceChargeTok + '/ram:CalculationPercent'), StrSubstNo(IncorrectValueErr, InvoiceLineAllowanceChargeTok));
        Assert.AreEqual('95', GetNodeByPathWithError(TempXMLBuffer, InvoiceLineAllowanceChargeTok + '/ram:ReasonCode'), StrSubstNo(IncorrectValueErr, InvoiceLineAllowanceChargeTok));
    end;
    #endregion

    #region FP8 currency and preceding invoice
    [Test]
    procedure ExtendedForeignCurrencyInvoiceWritesExchangeRateAndVATInLCY()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        VATEntry: Record "VAT Entry";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] EXTENDED writes the VAT currency (BT-6), the VAT total in local currency (BT-111) and the exchange rate (BG-X-41)
        Initialize();

        // [GIVEN] A posted invoice in a foreign currency
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice);
        SalesHeader.Validate("Currency Code", CreateCurrencyWithISOCode());
        SalesHeader.Modify(true);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        // [GIVEN] The EXTENDED profile
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] VAT currency = local currency, exchange rate from the document currency into local currency at the posting date
        GeneralLedgerSetup.Get();
        Assert.AreEqual(GeneralLedgerSetup."LCY Code", GetNodeByPathWithError(TempXMLBuffer, SettlementTok + '/ram:TaxCurrencyCode'), StrSubstNo(IncorrectValueErr, SettlementTok));
        Assert.AreEqual(SalesInvoiceHeader."Currency Code", GetNodeByPathWithError(TempXMLBuffer, CurrencyExchangeTok + '/ram:SourceCurrencyCode'), StrSubstNo(IncorrectValueErr, CurrencyExchangeTok));
        Assert.AreEqual(GeneralLedgerSetup."LCY Code", GetNodeByPathWithError(TempXMLBuffer, CurrencyExchangeTok + '/ram:TargetCurrencyCode'), StrSubstNo(IncorrectValueErr, CurrencyExchangeTok));
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimalUnlimited(Round(1 / SalesInvoiceHeader."Currency Factor", 0.000001)), GetNodeByPathWithError(TempXMLBuffer, CurrencyExchangeTok + '/ram:ConversionRate'), StrSubstNo(IncorrectValueErr, CurrencyExchangeTok));
        Assert.AreEqual(FormatDate(SalesInvoiceHeader."Posting Date"), GetNodeByPathWithError(TempXMLBuffer, CurrencyExchangeTok + '/ram:ConversionRateDateTime/udt:DateTimeString'), StrSubstNo(IncorrectValueErr, CurrencyExchangeTok));
        // [THEN] A second VAT total with the posted VAT in local currency
        VATEntry.SetRange("Document Type", VATEntry."Document Type"::Invoice);
        VATEntry.SetRange("Document No.", SalesInvoiceHeader."No.");
        VATEntry.CalcSums(Amount);
        Assert.AreEqual(2, CountNodesByPath(TempXMLBuffer, MonetarySummationTok + '/ram:TaxTotalAmount'), 'Number of VAT totals');
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(Abs(VATEntry.Amount)), GetLastNodeByPathWithError(TempXMLBuffer, MonetarySummationTok + '/ram:TaxTotalAmount'), StrSubstNo(IncorrectValueErr, MonetarySummationTok));
    end;

    [Test]
    procedure ExtendedCrMemoWritesPrecedingInvoice()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] EXTENDED writes the invoice a credit memo is applied to as preceding invoice (BG-3)
        Initialize();

        // [GIVEN] A posted invoice and a posted credit memo applied to it
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));
        SalesCrMemoHeader."Applies-to Doc. Type" := SalesCrMemoHeader."Applies-to Doc. Type"::Invoice;
        SalesCrMemoHeader."Applies-to Doc. No." := SalesInvoiceHeader."No.";
        SalesCrMemoHeader.Modify(false);
        // [GIVEN] The EXTENDED profile
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Invoice no. and its posting date
        Assert.AreEqual(SalesInvoiceHeader."No.", GetNodeByPathWithError(TempXMLBuffer, SettlementTok + '/ram:InvoiceReferencedDocument/ram:IssuerAssignedID'), StrSubstNo(IncorrectValueErr, SettlementTok));
        Assert.AreEqual(FormatDate(SalesInvoiceHeader."Posting Date"), GetNodeByPathWithError(TempXMLBuffer, SettlementTok + '/ram:InvoiceReferencedDocument/ram:FormattedIssueDateTime/qdt:DateTimeString'), StrSubstNo(IncorrectValueErr, SettlementTok));
    end;
    #endregion

    #region FP9 parties and document
    [Test]
    procedure ExtendedInvoiceWritesSellerIDLegalOrganizationsAndCounties()
    var
        Customer: Record Customer;
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        SellerTok: Text;
    begin
        // [SCENARIO] EXTENDED writes the seller ID (BT-29), the legal organizations with trading names (BT-28, BT-30, BT-45) and the counties
        Initialize();

        // [GIVEN] Company with VAT registration no. (so the registration no. is no tax number), registration no., name 2 and county
        CompanyInformation.Get();
        CompanyInformation."Use Reg. No. in E-Document" := false;
        CompanyInformation."Registration No." := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(CompanyInformation."Registration No."));
        CompanyInformation."Name 2" := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(CompanyInformation."Name 2"));
        CompanyInformation.County := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(CompanyInformation.County));
        CompanyInformation.Modify(false);
        // [GIVEN] A posted invoice with bill-to name 2 and county, the customer knows us by account no. A
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceHeader."Bill-to Name 2" := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(SalesInvoiceHeader."Bill-to Name 2"));
        SalesInvoiceHeader."Bill-to County" := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(SalesInvoiceHeader."Bill-to County"));
        SalesInvoiceHeader.Modify(false);
        Customer.Get(SalesInvoiceHeader."Bill-to Customer No.");
        Customer."Our Account No." := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(Customer."Our Account No."));
        Customer.Modify(false);
        // [GIVEN] The EXTENDED profile
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Seller: ID, legal organization with registration no. and trading name, county
        SellerTok := AgreementTok + '/ram:SellerTradeParty';
        Assert.AreEqual(Customer."Our Account No.", GetNodeByPathWithError(TempXMLBuffer, SellerTok + '/ram:ID'), StrSubstNo(IncorrectValueErr, SellerTok));
        Assert.AreEqual(CompanyInformation."Registration No.", GetNodeByPathWithError(TempXMLBuffer, SellerTok + '/ram:SpecifiedLegalOrganization/ram:ID'), StrSubstNo(IncorrectValueErr, SellerTok));
        Assert.AreEqual(CompanyInformation."Name 2", GetNodeByPathWithError(TempXMLBuffer, SellerTok + '/ram:SpecifiedLegalOrganization/ram:TradingBusinessName'), StrSubstNo(IncorrectValueErr, SellerTok));
        Assert.AreEqual(CompanyInformation.County, GetNodeByPathWithError(TempXMLBuffer, SellerTok + '/ram:PostalTradeAddress/ram:CountrySubDivisionName'), StrSubstNo(IncorrectValueErr, SellerTok));
        // [THEN] Buyer: trading name and county
        Assert.AreEqual(SalesInvoiceHeader."Bill-to Name 2", GetNodeByPathWithError(TempXMLBuffer, BuyerTok + '/ram:SpecifiedLegalOrganization/ram:TradingBusinessName'), StrSubstNo(IncorrectValueErr, BuyerTok));
        Assert.AreEqual(SalesInvoiceHeader."Bill-to County", GetNodeByPathWithError(TempXMLBuffer, BuyerTok + '/ram:PostalTradeAddress/ram:CountrySubDivisionName'), StrSubstNo(IncorrectValueErr, BuyerTok));
    end;

    [Test]
    procedure ExtendedInvoiceWritesLanguageAndWorkDescription()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        WorkDescriptionOutStream: OutStream;
        WorkDescription: Text;
    begin
        // [SCENARIO] EXTENDED writes the document language (BT-X-4) and the work description as header note (BT-22)
        Initialize();

        // [GIVEN] Language DEU = German (1031)
        EnsureGermanLanguage();
        // [GIVEN] A posted invoice in German with a work description
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceHeader."Language Code" := 'DEU';
        WorkDescription := LibraryUtility.GenerateGUID();
        SalesInvoiceHeader."Work Description".CreateOutStream(WorkDescriptionOutStream, TextEncoding::UTF8);
        WorkDescriptionOutStream.WriteText(WorkDescription);
        SalesInvoiceHeader.Modify(false);
        // [GIVEN] The EXTENDED profile
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Language de and the work description as the first header note
        Assert.AreEqual('de', GetNodeByPathWithError(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:ExchangedDocument/ram:LanguageID'), 'LanguageID');
        Assert.AreEqual(WorkDescription, GetNodeByPathWithError(TempXMLBuffer, HeaderNoteTok + '/ram:Content'), StrSubstNo(IncorrectValueErr, HeaderNoteTok));
    end;

    [Test]
    procedure XRechnungProfileWritesNoAdditionalData()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] D-17: the data of FP4, FP5, FP8 and FP9 is written in EXTENDED only, the XRechnung output stays as it was
        Initialize();

        // [GIVEN] A posted invoice with quote no., Incoterms, language, bill-to name 2 and county, a line with description 2
        EnsureGermanLanguage();
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceHeader."Quote No." := LibraryUtility.GenerateGUID();
        SalesInvoiceHeader."Shipment Method Code" := 'FCA';
        SalesInvoiceHeader."Language Code" := 'DEU';
        SalesInvoiceHeader."Bill-to Name 2" := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(SalesInvoiceHeader."Bill-to Name 2"));
        SalesInvoiceHeader."Bill-to County" := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(SalesInvoiceHeader."Bill-to County"));
        SalesInvoiceHeader.Modify(false);
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.ModifyAll("Description 2", LibraryUtility.GenerateGUID(), false);
        // [GIVEN] The XRechnung profile (default)

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] None of the additional elements
        VerifyNodeDoesNotExist(TempXMLBuffer, AgreementTok + '/ram:ApplicableTradeDeliveryTerms');
        VerifyNodeDoesNotExist(TempXMLBuffer, AgreementTok + '/ram:QuotationReferencedDocument');
        VerifyNodeDoesNotExist(TempXMLBuffer, '/rsm:CrossIndustryInvoice/rsm:ExchangedDocument/ram:LanguageID');
        VerifyNodeDoesNotExist(TempXMLBuffer, BuyerTok + '/ram:SpecifiedLegalOrganization');
        VerifyNodeDoesNotExist(TempXMLBuffer, BuyerTok + '/ram:PostalTradeAddress/ram:CountrySubDivisionName');
        VerifyNodeDoesNotExist(TempXMLBuffer, ProductTok + '/ram:Description');
    end;
    #endregion

    #region Combined invoices: delivery notes, line ship-to and delivery dates
    [Test]
    procedure ExtendedCombinedInvoiceWritesDeliveryNotePerLine()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesShipmentLine: Record "Sales Shipment Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        CustomerNo: Code[20];
        ShipmentNo: array[2] of Code[20];
        ShipmentDate: array[2] of Date;
        i: Integer;
    begin
        // [SCENARIO] An EXTENDED invoice that combines two shipments writes each line's own delivery note (BG-X-83) and
        // date, and no single header delivery date (BT-72) but the invoicing period (BG-14)
        Initialize();

        // [GIVEN] Two orders of one customer, shipped on different dates and invoiced together through Get Shipment Lines
        CustomerNo := CreateCustomer();
        ShipmentDate[1] := WorkDate();
        ShipmentDate[2] := WorkDate() + 7;
        for i := 1 to 2 do
            ShipmentNo[i] := CreateAndShipSalesOrder(CustomerNo, '', ShipmentDate[i]);
        SalesInvoiceHeader.Get(CreateAndPostCombinedSalesInvoice(CustomerNo, ShipmentNo));
        // [GIVEN] The EXTENDED profile
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Every item line carries its own shipment no., shipment line no. and shipment date
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, LineDeliveryTok + '/ram:DeliveryNoteReferencedDocument'), StrSubstNo(IncorrectValueErr, LineDeliveryTok));
        for i := 1 to 2 do begin
            SalesShipmentLine.SetRange("Document No.", ShipmentNo[i]);
            SalesShipmentLine.SetRange(Type, SalesShipmentLine.Type::Item);
            SalesShipmentLine.FindFirst();
            Assert.IsTrue(NodeValueExists(TempXMLBuffer, LineDeliveryTok + '/ram:DeliveryNoteReferencedDocument/ram:IssuerAssignedID', ShipmentNo[i]), StrSubstNo(IncorrectValueErr, LineDeliveryTok));
            Assert.IsTrue(NodeValueExists(TempXMLBuffer, LineDeliveryTok + '/ram:DeliveryNoteReferencedDocument/ram:LineID', Format(SalesShipmentLine."Line No.")), StrSubstNo(IncorrectValueErr, LineDeliveryTok));
            Assert.IsTrue(NodeValueExists(TempXMLBuffer, LineDeliveryTok + '/ram:ActualDeliverySupplyChainEvent/ram:OccurrenceDateTime/udt:DateTimeString', FormatDate(ShipmentDate[i])), StrSubstNo(IncorrectValueErr, LineDeliveryTok));
        end;
        // [THEN] No header delivery date, but the period from the first to the last shipment
        Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, DeliveryTok + '/ram:ActualDeliverySupplyChainEvent'), StrSubstNo(IncorrectValueErr, DeliveryTok));
        Assert.AreEqual(FormatDate(ShipmentDate[1]), GetNodeByPathWithError(TempXMLBuffer, SettlementTok + '/ram:BillingSpecifiedPeriod/ram:StartDateTime/udt:DateTimeString'), StrSubstNo(IncorrectValueErr, SettlementTok));
        Assert.AreEqual(FormatDate(ShipmentDate[2]), GetNodeByPathWithError(TempXMLBuffer, SettlementTok + '/ram:BillingSpecifiedPeriod/ram:EndDateTime/udt:DateTimeString'), StrSubstNo(IncorrectValueErr, SettlementTok));
    end;

    [Test]
    procedure ExtendedCombinedInvoiceWritesLineShipToFromShipment()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ShipToAddress: array[2] of Record "Ship-to Address";
        CustomerNo: Code[20];
        ShipmentNo: array[2] of Code[20];
        i: Integer;
    begin
        // [SCENARIO] An EXTENDED invoice that combines shipments to two delivery sites writes each line's ship-to (BG-X-7)
        Initialize();

        // [GIVEN] Two orders of one customer, shipped on the same date to two ship-to addresses and invoiced together
        CustomerNo := CreateCustomer();
        for i := 1 to 2 do begin
            CreateShipToAddressWithFullAddress(ShipToAddress[i], CustomerNo);
            ShipmentNo[i] := CreateAndShipSalesOrder(CustomerNo, ShipToAddress[i].Code, WorkDate());
        end;
        SalesInvoiceHeader.Get(CreateAndPostCombinedSalesInvoice(CustomerNo, ShipmentNo));
        // [GIVEN] The EXTENDED profile
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Every line carries the name and address of its shipment's ship-to
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, LineDeliveryTok + '/ram:ShipToTradeParty'), StrSubstNo(IncorrectValueErr, LineDeliveryTok));
        for i := 1 to 2 do begin
            Assert.IsTrue(NodeValueExists(TempXMLBuffer, LineDeliveryTok + '/ram:ShipToTradeParty/ram:Name', ShipToAddress[i].Name), StrSubstNo(IncorrectValueErr, LineDeliveryTok));
            Assert.IsTrue(NodeValueExists(TempXMLBuffer, LineDeliveryTok + '/ram:ShipToTradeParty/ram:PostalTradeAddress/ram:CityName', ShipToAddress[i].City), StrSubstNo(IncorrectValueErr, LineDeliveryTok));
            Assert.IsTrue(NodeValueExists(TempXMLBuffer, LineDeliveryTok + '/ram:ShipToTradeParty/ram:PostalTradeAddress/ram:PostcodeCode', ShipToAddress[i]."Post Code"), StrSubstNo(IncorrectValueErr, LineDeliveryTok));
        end;
        // [THEN] Both shipments have the same date, so it is the header delivery date (BT-72) and there is no invoicing period
        Assert.AreEqual(FormatDate(WorkDate()), GetNodeByPathWithError(TempXMLBuffer, DeliveryTok + '/ram:ActualDeliverySupplyChainEvent/ram:OccurrenceDateTime/udt:DateTimeString'), StrSubstNo(IncorrectValueErr, DeliveryTok));
        Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, SettlementTok + '/ram:BillingSpecifiedPeriod'), StrSubstNo(IncorrectValueErr, SettlementTok));
    end;

    [Test]
    procedure XRechnungCombinedInvoiceWritesNoLineDeliveryData()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ShipToAddress: array[2] of Record "Ship-to Address";
        CustomerNo: Code[20];
        ShipmentNo: array[2] of Code[20];
        i: Integer;
    begin
        // [SCENARIO] The XRechnung profile keeps its output for a combined invoice: no line ship-to, delivery note or invoicing period
        Initialize();

        // [GIVEN] Two orders of one customer, shipped on different dates to two ship-to addresses and invoiced together
        CustomerNo := CreateCustomer();
        for i := 1 to 2 do begin
            CreateShipToAddressWithFullAddress(ShipToAddress[i], CustomerNo);
            ShipmentNo[i] := CreateAndShipSalesOrder(CustomerNo, ShipToAddress[i].Code, WorkDate() + i);
        end;
        SalesInvoiceHeader.Get(CreateAndPostCombinedSalesInvoice(CustomerNo, ShipmentNo));
        // [GIVEN] The XRechnung profile (default)

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] No line ship-to, no delivery note, no header invoicing period
        Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, LineDeliveryTok + '/ram:ShipToTradeParty'), StrSubstNo(IncorrectValueErr, LineDeliveryTok));
        Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, LineDeliveryTok + '/ram:DeliveryNoteReferencedDocument'), StrSubstNo(IncorrectValueErr, LineDeliveryTok));
        Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, SettlementTok + '/ram:BillingSpecifiedPeriod'), StrSubstNo(IncorrectValueErr, SettlementTok));
    end;

    [Test]
    procedure LineTradeDeliveryEventAddsDespatchAdvice()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        DespatchAdviceNo: Code[20];
    begin
        // [SCENARIO] A subscriber of OnAfterInsertLineTradeDelivery adds a line despatch advice (BG-X-79) at its schema position
        Initialize();

        // [GIVEN] An order posted as shipped and invoiced, so that the line also carries a delivery note
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceFromOrder());
        // [GIVEN] The EXTENDED profile and a subscriber that adds despatch advice D to every line
        SetZUGFeRDProfile("ZUGFeRD Profile"::Extended);
        DespatchAdviceNo := LibraryUtility.GenerateGUID();
        LibraryEDocDE.SetZUGFeRDLineDespatchAdvice(DespatchAdviceNo);
        BindSubscription(LibraryEDocDE);

        // [WHEN] Export ZUGFeRD Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);
        LibraryEDocDE.ResetZUGFeRDScenario();

        // [THEN] The line carries despatch advice D before its delivery note; the export validates against the XSD
        Assert.AreEqual(DespatchAdviceNo, GetNodeByPathWithError(TempXMLBuffer, LineDeliveryTok + '/ram:DespatchAdviceReferencedDocument/ram:IssuerAssignedID'), StrSubstNo(IncorrectValueErr, LineDeliveryTok));
        Assert.IsTrue(
            GetFirstEntryNoByPath(TempXMLBuffer, LineDeliveryTok + '/ram:DespatchAdviceReferencedDocument') <
            GetFirstEntryNoByPath(TempXMLBuffer, LineDeliveryTok + '/ram:DeliveryNoteReferencedDocument'), StrSubstNo(IncorrectValueErr, LineDeliveryTok));
    end;

    local procedure CreateAndShipSalesOrder(CustomerNo: Code[20]; ShipToCode: Code[10]; PostingDate: Date): Code[20]
    var
        SalesHeader: Record "Sales Header";
        SalesShipmentHeader: Record "Sales Shipment Header";
    begin
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Order, CustomerNo);
        if ShipToCode <> '' then
            SalesHeader.Validate("Ship-to Code", ShipToCode);
        SalesHeader.Validate("Posting Date", PostingDate);
        SalesHeader.Modify(true);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        ResetSalesPostingNoSeriesDateUsage();
        LibrarySales.PostSalesDocument(SalesHeader, true, false);
        SalesShipmentHeader.SetRange("Order No.", SalesHeader."No.");
        SalesShipmentHeader.FindFirst();
        exit(SalesShipmentHeader."No.");
    end;

    local procedure CreateAndPostCombinedSalesInvoice(CustomerNo: Code[20]; ShipmentNo: array[2] of Code[20]): Code[20]
    var
        SalesHeader: Record "Sales Header";
        SalesShipmentLine: Record "Sales Shipment Line";
        SalesGetShipment: Codeunit "Sales-Get Shipment";
    begin
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, CustomerNo);
        SalesShipmentLine.SetFilter("Document No.", '%1|%2', ShipmentNo[1], ShipmentNo[2]);
        SalesGetShipment.SetSalesHeader(SalesHeader);
        SalesGetShipment.CreateInvLines(SalesShipmentLine);
        ResetSalesPostingNoSeriesDateUsage();
        exit(LibrarySales.PostSalesDocument(SalesHeader, false, true));
    end;
    #endregion

    local procedure CreateJob(var Job: Record Job)
    begin
        Job.Init();
        Job."No." := LibraryUtility.GenerateGUID();
        Job.Description := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(Job.Description));
        Job.Insert(false);
    end;

    local procedure CreateCurrencyWithISOCode(): Code[10]
    var
        Currency: Record Currency;
        ISOCurrencyCodes: List of [Code[10]];
        ISOCurrencyCode: Code[10];
    begin
        // The XSD only accepts ISO 4217 codes as currency, so the library currency gets one that is not in use yet.
        ISOCurrencyCodes.AddRange('CHF', 'SEK', 'NOK', 'DKK', 'PLN', 'CZK', 'HUF', 'XTS');
        foreach ISOCurrencyCode in ISOCurrencyCodes do
            if not Currency.Get(ISOCurrencyCode) then begin
                Currency.Get(LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 2, 2));
                Currency.Rename(ISOCurrencyCode);
                exit(ISOCurrencyCode);
            end;
        Assert.Fail('No unused ISO currency code');
    end;

    local procedure EnsureGermanLanguage()
    var
        Language: Record Language;
    begin
        if Language.Get('DEU') then begin
            if Language."Windows Language ID" = 1031 then
                exit;
            Language."Windows Language ID" := 1031;
            Language.Modify(false);
            exit;
        end;
        Language.Init();
        Language.Code := 'DEU';
        Language.Name := 'German';
        Language."Windows Language ID" := 1031;
        Language.Insert(false);
    end;

    local procedure CreateAndPostSalesInvoiceWithOtherBillToCustomer(): Code[20]
    var
        BillToCustomer: Record Customer;
        SalesHeader: Record "Sales Header";
    begin
        // CreateCustomer deletes all customers, so the bill-to customer is created afterwards.
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice);
        LibrarySales.CreateCustomerWithAddress(BillToCustomer);
        BillToCustomer.Validate(Name, LibraryUtility.GenerateGUID());
        BillToCustomer.Validate("Country/Region Code", CompanyInformation."Country/Region Code");
        BillToCustomer.Validate("VAT Registration No.", LibraryERM.GenerateVATRegistrationNo(BillToCustomer."Country/Region Code"));
        BillToCustomer.Modify(true);
        // Without UI the confirmation "change Bill-to Customer No.?" answers No and keeps the old customer.
        SalesHeader.SetHideValidationDialog(true);
        SalesHeader.Validate("Bill-to Customer No.", BillToCustomer."No.");
        SalesHeader.Modify(true);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostSalesInvoiceWithPaymentDiscount(): Code[20]
    var
        PaymentTerms: Record "Payment Terms";
        SalesHeader: Record "Sales Header";
    begin
        LibraryERM.CreatePaymentTermsDiscount(PaymentTerms, false);
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice);
        SalesHeader.Validate("Payment Terms Code", PaymentTerms.Code);
        // Pinned: the export reads the posted percentage and discount date, not the payment terms.
        SalesHeader.Validate("Payment Discount %", PaymentTerms."Discount %");
        SalesHeader.Validate("Pmt. Discount Date", CalcDate(PaymentTerms."Discount Date Calculation", SalesHeader."Document Date"));
        SalesHeader.Modify(true);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateLocationWithAddress(var Location: Record Location)
    var
        LibraryWarehouse: Codeunit "Library - Warehouse";
    begin
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        Location.Name := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(Location.Name));
        Location.Address := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(Location.Address));
        Location.City := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(Location.City));
        Location."Post Code" := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(Location."Post Code"));
        Location."Country/Region Code" := CompanyInformation."Country/Region Code";
        Location.Modify(false);
    end;

    local procedure SetBillToSellToVATCalc(BillToSellToVATCalc: Enum "G/L Setup VAT Calculation")
    begin
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."Bill-to/Sell-to VAT Calc." := BillToSellToVATCalc;
        GeneralLedgerSetup.Modify(false);
    end;

    local procedure SetPmtDiscExclVAT(PmtDiscExclVAT: Boolean)
    begin
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."Pmt. Disc. Excl. VAT" := PmtDiscExclVAT;
        GeneralLedgerSetup.Modify(false);
    end;

    local procedure RestoreGeneralLedgerSetup()
    begin
        GeneralLedgerSetup.Get();
        if (GeneralLedgerSetup."Bill-to/Sell-to VAT Calc." = OriginalBillToSellToVATCalc) and (GeneralLedgerSetup."Pmt. Disc. Excl. VAT" = OriginalPmtDiscExclVAT) then
            exit;
        GeneralLedgerSetup."Bill-to/Sell-to VAT Calc." := OriginalBillToSellToVATCalc;
        GeneralLedgerSetup."Pmt. Disc. Excl. VAT" := OriginalPmtDiscExclVAT;
        GeneralLedgerSetup.Modify(false);
    end;

    local procedure VerifySubLineScenario(var TempXMLBuffer: Record "XML Buffer" temporary; FirstLineNo: Integer; DocumentAmount: Decimal; DocumentAmountInclVAT: Decimal; UsedPartAmount: Decimal; UsedPartAmountInclVAT: Decimal; DespatchAdviceNo: Code[20])
    var
        GrandTotalAmount: Decimal;
        Path: Text;
    begin
        // Notes ADU and REG in the document header
        Assert.AreEqual(2, CountNodesByPath(TempXMLBuffer, HeaderNoteTok), 'Number of header notes');
        Assert.AreEqual(LibraryEDocDE.GetZUGFeRDUsedPartNote(), GetNodeByPathWithError(TempXMLBuffer, HeaderNoteTok + '/ram:Content'), 'ADU note content');
        Assert.AreEqual('ADU', GetNodeByPathWithError(TempXMLBuffer, HeaderNoteTok + '/ram:SubjectCode'), 'ADU note subject code');
        Assert.AreEqual(LibraryEDocDE.GetZUGFeRDRegisterNote(), GetLastNodeByPathWithError(TempXMLBuffer, HeaderNoteTok + '/ram:Content'), 'REG note content');
        Assert.AreEqual('REG', GetLastNodeByPathWithError(TempXMLBuffer, HeaderNoteTok + '/ram:SubjectCode'), 'REG note subject code');

        // Two document lines and the additional line; the second line and the additional line are DETAIL sub-lines of the first line
        Assert.AreEqual(3, CountNodesByPath(TempXMLBuffer, InvoiceLineTok), 'Number of lines');
        Path := InvoiceLineTok + '/ram:AssociatedDocumentLineDocument/ram:ParentLineID';
        Assert.AreEqual(2, CountNodesByPath(TempXMLBuffer, Path), 'Number of sub-lines');
        Assert.AreEqual(Format(FirstLineNo), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(Format(FirstLineNo), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := InvoiceLineTok + '/ram:AssociatedDocumentLineDocument/ram:LineStatusReasonCode';
        Assert.AreEqual(2, CountNodesByPath(TempXMLBuffer, Path), 'Number of sub-line types');
        Assert.AreEqual('DETAIL', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual('DETAIL', GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := InvoiceLineTok + '/ram:AssociatedDocumentLineDocument/ram:LineID';
        Assert.AreEqual(Format(GetAdditionalLineNo()), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := LineMonetarySummationTok + '/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(UsedPartAmount), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // The additional line counts for the totals, the old-part value is paid and not due (BR-CO-16)
        GrandTotalAmount := DocumentAmountInclVAT + UsedPartAmountInclVAT;
        Path := MonetarySummationTok + '/ram:LineTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(DocumentAmount + UsedPartAmount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := MonetarySummationTok + '/ram:TaxBasisTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(DocumentAmount + UsedPartAmount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := MonetarySummationTok + '/ram:GrandTotalAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(GrandTotalAmount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := MonetarySummationTok + '/ram:TotalPrepaidAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(UsedPartAmount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := MonetarySummationTok + '/ram:DuePayableAmount';
        Assert.AreEqual(ExportZUGFeRDDocument.FormatDecimal(GrandTotalAmount - UsedPartAmount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // The despatch advice reference follows the actual delivery date in the delivery block
        Path := '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeDelivery/ram:DespatchAdviceReferencedDocument/ram:IssuerAssignedID';
        Assert.AreEqual(DespatchAdviceNo, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure GetAdditionalLineNo(): Integer
    begin
        // Above the line numbers of the test documents, so that it is never used by a document line.
        exit(999000);
    end;

    local procedure SetZUGFeRDProfile(ZUGFeRDProfile: Enum "ZUGFeRD Profile")
    begin
        if EDocumentService."ZUGFeRD Profile" = ZUGFeRDProfile then
            exit;
        EDocumentService."ZUGFeRD Profile" := ZUGFeRDProfile;
        EDocumentService.Modify();
    end;
    #endregion

    local procedure ClearShipToAddress(var SalesHeader: Record "Sales Header")
    begin
        SalesHeader."Ship-to Code" := '';
        SalesHeader."Ship-to Name" := '';
        SalesHeader."Ship-to Address" := '';
        SalesHeader."Ship-to Address 2" := '';
        SalesHeader."Ship-to City" := '';
        SalesHeader."Ship-to Post Code" := '';
        SalesHeader."Ship-to County" := '';
        SalesHeader."Ship-to Country/Region Code" := '';
    end;

    local procedure ResetSalesPostingNoSeriesDateUsage()
    var
        NoSeriesLine: Record "No. Series Line";
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
    begin
        SalesReceivablesSetup.Get();
        NoSeriesLine.SetFilter(
            "Series Code", '%1|%2|%3|%4',
            SalesReceivablesSetup."Posted Shipment Nos.", SalesReceivablesSetup."Posted Invoice Nos.",
            SalesReceivablesSetup."Posted Credit Memo Nos.", SalesReceivablesSetup."Posted Return Receipt Nos.");
        NoSeriesLine.ModifyAll("Last Date Used", 0D);
    end;

    local procedure ResetServicePostingNoSeriesDateUsage()
    var
        NoSeriesLine: Record "No. Series Line";
        ServiceMgtSetup: Record "Service Mgt. Setup";
    begin
        ServiceMgtSetup.Get();
        NoSeriesLine.SetFilter(
            "Series Code", '%1|%2|%3',
            ServiceMgtSetup."Posted Service Shipment Nos.", ServiceMgtSetup."Posted Service Invoice Nos.", ServiceMgtSetup."Posted Serv. Credit Memo Nos.");
        NoSeriesLine.ModifyAll("Last Date Used", 0D);
    end;

    local procedure ClearShipToAddress(var SalesInvoiceHeader: Record "Sales Invoice Header")
    begin
        SalesInvoiceHeader."Ship-to Code" := '';
        SalesInvoiceHeader."Ship-to Name" := '';
        SalesInvoiceHeader."Ship-to Address" := '';
        SalesInvoiceHeader."Ship-to Address 2" := '';
        SalesInvoiceHeader."Ship-to City" := '';
        SalesInvoiceHeader."Ship-to Post Code" := '';
        SalesInvoiceHeader."Ship-to County" := '';
        SalesInvoiceHeader."Ship-to Country/Region Code" := '';
    end;

    local procedure ClearShipToAddress(var ServiceInvoiceHeader: Record "Service Invoice Header")
    begin
        ServiceInvoiceHeader."Ship-to Code" := '';
        ServiceInvoiceHeader."Ship-to Name" := '';
        ServiceInvoiceHeader."Ship-to Address" := '';
        ServiceInvoiceHeader."Ship-to Address 2" := '';
        ServiceInvoiceHeader."Ship-to City" := '';
        ServiceInvoiceHeader."Ship-to Post Code" := '';
        ServiceInvoiceHeader."Ship-to County" := '';
        ServiceInvoiceHeader."Ship-to Country/Region Code" := '';
    end;

    local procedure GetShipToAddressFieldNos() ShipToFieldNos: List of [Integer]
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        ShipToFieldNos.Add(SalesInvoiceHeader.FieldNo("Ship-to Address"));
        ShipToFieldNos.Add(SalesInvoiceHeader.FieldNo("Ship-to Address 2"));
        ShipToFieldNos.Add(SalesInvoiceHeader.FieldNo("Ship-to City"));
        ShipToFieldNos.Add(SalesInvoiceHeader.FieldNo("Ship-to Post Code"));
        ShipToFieldNos.Add(SalesInvoiceHeader.FieldNo("Ship-to County"));
        ShipToFieldNos.Add(SalesInvoiceHeader.FieldNo("Ship-to Country/Region Code"));
    end;

    local procedure SetSingleShipToAddressField(var SalesInvoiceHeader: Record "Sales Invoice Header"; ShipToFieldNo: Integer)
    var
        SalesInvoiceHeaderRecRef: RecordRef;
    begin
        ClearShipToAddress(SalesInvoiceHeader);
        SalesInvoiceHeader.Modify(false);
        SalesInvoiceHeaderRecRef.GetTable(SalesInvoiceHeader);
        if ShipToFieldNo = SalesInvoiceHeader.FieldNo("Ship-to Country/Region Code") then
            SalesInvoiceHeaderRecRef.Field(ShipToFieldNo).Value := FindCountryRegionWithISOCodeOtherThan(CompanyInformation."Country/Region Code")
        else
            SalesInvoiceHeaderRecRef.Field(ShipToFieldNo).Value := LibraryUtility.GenerateGUID();
        SalesInvoiceHeaderRecRef.Modify(false);
        SalesInvoiceHeaderRecRef.SetTable(SalesInvoiceHeader);
    end;

    local procedure VerifyNoEmptyShipToAddressElement(var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ElementName: Text;
        Path: Text;
    begin
        foreach ElementName in '/ram:PostcodeCode,/ram:LineOne,/ram:LineTwo,/ram:CityName,/ram:CountryID,/ram:CountrySubDivisionName'.Split(',') do begin
            Path := ShipToTradePartyTok + '/ram:PostalTradeAddress' + ElementName;
            if NodeExistsByPath(TempXMLBuffer, Path) then
                Assert.AreNotEqual('', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        end;
    end;

    local procedure CreateCustomerWithBuyerAddresses(WithEMail: Boolean; WithRoutingNo: Boolean): Code[20]
    var
        Customer: Record Customer;
    begin
        Customer.Get(CreateCustomer());
        if not WithEMail then
            Customer."E-Mail" := '';
        if not WithRoutingNo then
            Customer."E-Invoice Routing No." := '';
        Customer.Modify(true);
        exit(Customer."No.");
    end;

    local procedure Initialize();
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"ZUGFeRD XML Document Tests");
        if IsInitialized then begin
            // Self-heal: a prior test that asserted (and possibly failed) after inserting a trailing
            // service leaves it behind under codeunit-level isolation. Remove it so every test starts
            // from the single-service fixture regardless of a previous failure.
            RemoveTrailingZUGFeRDServices();
            RestoreCompanyIdentifiers();
            SetZUGFeRDProfile("ZUGFeRD Profile"::XRechnung);
            LibraryEDocDE.ResetZUGFeRDScenario();
            RestoreGeneralLedgerSetup();
            exit;
        end;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"ZUGFeRD XML Document Tests");
        IsInitialized := true;
        CompanyInformation.Get();
        OriginalCompanyGLN := CompanyInformation.GLN;
        OriginalCompanyUsesGLN := CompanyInformation."Use GLN in Electronic Document";
        OriginalCompanyUsesRegistrationNo := CompanyInformation."Use Reg. No. in E-Document";
        OriginalCompanyVATRegistrationNo := CompanyInformation."VAT Registration No.";
        OriginalCompanyRegistrationNo := CompanyInformation."Registration No.";
        OriginalCompanyName2 := CompanyInformation."Name 2";
        OriginalCompanyCounty := CompanyInformation.County;
        CompanyInformation.IBAN := LibraryUtility.GenerateMOD97CompliantCode();
        CompanyInformation."SWIFT Code" := LibraryUtility.GenerateGUID();
        CompanyInformation."E-Mail" := LibraryUtility.GenerateRandomEmail();
        CompanyInformation."Contact Person" := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(CompanyInformation."Contact Person"));
        CompanyInformation."Phone No." := Format(LibraryRandom.RandIntInRange(1000000, 9999999));
        CompanyInformation.Modify();
        GeneralLedgerSetup.Get();
        OriginalBillToSellToVATCalc := GeneralLedgerSetup."Bill-to/Sell-to VAT Calc.";
        OriginalPmtDiscExclVAT := GeneralLedgerSetup."Pmt. Disc. Excl. VAT";
        EDocumentService.DeleteAll();
        EDocumentService.Get(LibraryEdocument.CreateService("E-Document Format"::ZUGFeRD, "Service Integration"::"No Integration"));
        Commit();

        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"ZUGFeRD XML Document Tests");
    end;

    local procedure RestoreCompanyIdentifiers()
    begin
        CompanyInformation.Get();
        CompanyInformation.GLN := OriginalCompanyGLN;
        CompanyInformation."Use GLN in Electronic Document" := OriginalCompanyUsesGLN;
        CompanyInformation."Use Reg. No. in E-Document" := OriginalCompanyUsesRegistrationNo;
        CompanyInformation."VAT Registration No." := OriginalCompanyVATRegistrationNo;
        CompanyInformation."Registration No." := OriginalCompanyRegistrationNo;
        CompanyInformation."Name 2" := OriginalCompanyName2;
        CompanyInformation.County := OriginalCompanyCounty;
        CompanyInformation.Modify();
    end;

    [ConfirmHandler]
    procedure ConfirmHandlerYes(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;
}
