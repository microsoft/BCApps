// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument.Formats;

using Microsoft.CRM.Team;
using Microsoft.eServices.EDocument;
using Microsoft.eServices.EDocument.Integration;
using Microsoft.eServices.EDocument.IO.Peppol;
using Microsoft.Finance.VAT.Registration;
using Microsoft.Foundation.Address;
using Microsoft.Foundation.AuditCodes;
using Microsoft.Foundation.Company;
using Microsoft.Foundation.NoSeries;
using Microsoft.Foundation.UOM;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Sales.Setup;
using System.IO;
using System.Utilities;

codeunit 13923 "PEPPOL BIS XML Document Tests"
{
    Subtype = Test;
    TestType = Uncategorized;

    trigger OnRun();
    begin
        // [FEATURE] [PEPPOL BIS 3.0 DE E-document]
    end;

    var
        CompanyInformation: Record "Company Information";
        EDocumentService: Record "E-Document Service";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibrarySales: Codeunit "Library - Sales";
        LibraryAltCustVATReg: Codeunit "Library - Alt. Cust. VAT Reg.";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryRandom: Codeunit "Library - Random";
        LibraryERM: Codeunit "Library - ERM";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryEdocument: Codeunit "Library - E-Document";
        LibraryEDocDE: Codeunit "Library - E-Doc DE";
        Assert: Codeunit Assert;
        ExportPeppolBISFormat: Codeunit "EDoc PEPPOL BIS 3.0 DE";
        IncorrectValueErr: Label 'Incorrect value for %1', Comment = '%1 = Field or element name';
        IsInitialized: Boolean;
        OriginalCompanyGLN: Code[13];
        OriginalCompanyUsesGLN: Boolean;
        OriginalCompanyUsesRegistrationNo: Boolean;
        OriginalCompanyVATRegistrationNo: Text[20];
        OriginalCompanyRegistrationNo: Text[20];

    #region SalesInvoice
    [Test]
    procedure ExportSalesInvSellerContactFromCompanyInfo()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 622979] Export posted sales invoice in PEPPOL BIS 3.0 DE format with seller contact (BG-6) from company information when no salesperson is assigned
        Initialize();

        // [GIVEN] Sales Invoice "SI" without salesperson
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithoutSalesperson("Sales Document Type"::Invoice));

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Seller contact (BG-6) is populated from company information
        VerifySellerContactFromCompanyInfo(TempXMLBuffer, '/Invoice/cac:AccountingSupplierParty/cac:Party/cac:Contact');
    end;

    [Test]
    procedure ExportSalesInvSellerContactFromSalesperson()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        Salesperson: Record "Salesperson/Purchaser";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 622979] Export posted sales invoice in PEPPOL BIS 3.0 DE format with seller contact (BG-6) from salesperson
        Initialize();

        // [GIVEN] Salesperson "S" with contact info
        CreateSalesperson(Salesperson);

        // [GIVEN] Sales Invoice "SI" with salesperson "S"
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithSalesperson("Sales Document Type"::Invoice, Salesperson.Code));

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Seller contact (BG-6) is populated from salesperson "S"
        VerifySellerContactFromSalesperson(TempXMLBuffer, '/Invoice/cac:AccountingSupplierParty/cac:Party/cac:Contact', Salesperson);
    end;

    [Test]
    procedure ExportSalesInvSellerContactExists()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 622979] Export posted sales invoice in PEPPOL BIS 3.0 DE format always contains seller contact element (DE-R-002 compliance)
        Initialize();

        // [GIVEN] Sales Invoice "SI"
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice));

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Contact element exists under AccountingSupplierParty
        VerifySellerContactExists(TempXMLBuffer, '/Invoice/cac:AccountingSupplierParty/cac:Party/cac:Contact');
    end;

    [Test]
    procedure ExportSalesInvEndpointIDSchemeIDPreserved()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 622979] Export posted sales invoice in PEPPOL BIS 3.0 DE format preserves schemeID attribute on EndpointID elements (BR-62, BR-63)
        Initialize();

        // [GIVEN] Sales Invoice "SI"
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice));

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Seller endpoint (BT-34) retains schemeID attribute
        Assert.AreNotEqual('', GetNodeByPath(TempXMLBuffer, '/Invoice/cac:AccountingSupplierParty/cac:Party/cbc:EndpointID/@schemeID'), StrSubstNo(IncorrectValueErr, 'BT-34 schemeID'));

        // [THEN] Buyer endpoint (BT-49) retains schemeID attribute
        Assert.AreNotEqual('', GetNodeByPath(TempXMLBuffer, '/Invoice/cac:AccountingCustomerParty/cac:Party/cbc:EndpointID/@schemeID'), StrSubstNo(IncorrectValueErr, 'BT-49 schemeID'));
    end;

    [Test]
    procedure ExportSalesInvoiceWithAlternativeVATCountry()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] German PEPPOL export preserves a German alternative VAT endpoint for an Italian buyer.
        Initialize();

        // [GIVEN] Invoice "SI" is posted with a German alternative VAT registration for Italian customer "C".
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithAlternativeVAT("Sales Document Type"::Invoice));
        VerifyBuyerVATCountries(SalesInvoiceHeader."Bill-to Country/Region Code", SalesInvoiceHeader."VAT Country/Region Code");

        // [WHEN] The invoice is exported through the German E-Document format.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The final XML retains scheme 9930, the German VAT identifier, and the Italian postal country.
        VerifyGermanBuyerVATWithItalianAddress(TempXMLBuffer, '/Invoice');
    end;

    [Test]
    procedure ExportSalesCreditMemoWithAlternativeVATCountry()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] German PEPPOL credit-note export uses the VAT country independently of the Italian buyer address.
        Initialize();

        // [GIVEN] Credit memo "SC" is posted with a German alternative VAT registration for Italian customer "C".
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithAlternativeVAT("Sales Document Type"::"Credit Memo"));
        VerifyBuyerVATCountries(SalesCrMemoHeader."Bill-to Country/Region Code", SalesCrMemoHeader."VAT Country/Region Code");

        // [WHEN] The credit memo is exported through the German E-Document format.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The final XML retains scheme 9930, the German VAT identifier, and the Italian postal country.
        VerifyGermanBuyerVATWithItalianAddress(TempXMLBuffer, '/CreditNote');
    end;

    [Test]
    procedure ExportSalesInvSupplierRegistrationNoAsFiscalCode()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        RegistrationNo: Text[20];
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 646793] PEPPOL exports Registration No. as the supplier fiscal code when GLN and VAT ID are unavailable
        Initialize();

        // [GIVEN] A valid buyer and a company configured to use only Registration No.
        Customer.Get(CreateCustomer());
        RegistrationNo := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(RegistrationNo));
        SetCompanyRegistrationNo(RegistrationNo);
        SalesHeader.Get("Sales Document Type"::Invoice, CreateSalesDocumentWithLineForCustomer("Sales Document Type"::Invoice, Customer."No."));
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Supplier tax and legal identifiers use the Registration No. and FC tax scheme
        Assert.AreEqual(RegistrationNo, GetNodeByPath(TempXMLBuffer, '/Invoice/cac:AccountingSupplierParty/cac:Party/cac:PartyTaxScheme/cbc:CompanyID'), StrSubstNo(IncorrectValueErr, 'BT-32'));
        Assert.AreEqual('FC', GetNodeByPath(TempXMLBuffer, '/Invoice/cac:AccountingSupplierParty/cac:Party/cac:PartyTaxScheme/cac:TaxScheme/cbc:ID'), StrSubstNo(IncorrectValueErr, 'BT-32 scheme'));
        Assert.AreEqual(RegistrationNo, GetNodeByPath(TempXMLBuffer, '/Invoice/cac:AccountingSupplierParty/cac:Party/cac:PartyLegalEntity/cbc:CompanyID'), StrSubstNo(IncorrectValueErr, 'BT-30'));
    end;

    [Test]
    procedure ExportSalesInvCustomerRegistrationNoAsLegalEntity()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        RegistrationNo: Text[50];
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 652557] PEPPOL exports the customer Registration No. as the buyer legal entity identifier when GLN and VAT ID are unavailable
        Initialize();

        // [GIVEN] A customer configured to use only a Registration No. longer than 20 characters
        RegistrationNo := CopyStr(LibraryUtility.GenerateRandomAlphabeticText(30, 0), 1, MaxStrLen(RegistrationNo));
        Customer.Get(CreateCustomerWithRegistrationNo(RegistrationNo));
        SalesHeader.Get("Sales Document Type"::Invoice, CreateSalesDocumentWithLineForCustomer("Sales Document Type"::Invoice, Customer."No."));
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Customer legal entity identifier uses the Registration No.
        Assert.AreEqual(RegistrationNo, GetNodeByPath(TempXMLBuffer, '/Invoice/cac:AccountingCustomerParty/cac:Party/cac:PartyLegalEntity/cbc:CompanyID'), StrSubstNo(IncorrectValueErr, 'BT-47'));
    end;

    [Test]
    procedure ExportSalesInvBuyerReferenceAsCustomerReference()
    var
        Customer: Record Customer;
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Export posted sales invoice in PEPPOL BIS 3.0 DE format with buyer reference (BT-10) from bill-to customer's E-Invoice Routing No.
        Initialize();

        // [GIVEN] Create and Post Sales Invoice with Customer X, E-Invoice Routing No. = XY
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice));

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Buyer Reference (BT-10) = Customer's E-Invoice Routing No.
        Customer.Get(SalesInvoiceHeader."Bill-to Customer No.");
        VerifyBuyerReference(Customer."E-Invoice Routing No.", TempXMLBuffer, '/Invoice');
    end;

    [Test]
    procedure ExportSalesInvBuyerReferenceAsYourReference()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Export posted sales invoice in PEPPOL BIS 3.0 DE format with buyer reference (BT-10) from Your Reference when no routing no.
        Initialize();

        // [GIVEN] Create and Post Sales Invoice for customer without routing no.
        SalesHeader.Get("Sales Document Type"::Invoice, CreateSalesDocumentWithLineForCustomer("Sales Document Type"::Invoice, CreateCustomerWithoutRoutingNo()));

        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Buyer Reference (BT-10) = document's Your Reference
        VerifyBuyerReference(SalesHeader."Your Reference", TempXMLBuffer, '/Invoice');
    end;

    [Test]
    procedure ExportSalesInvBuyerReferenceMandatoryError()
    var
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO] Buyer reference mandatory error when releasing sales invoice without routing no. and without Your Reference
        Initialize();

        // [GIVEN] Buyer Reference Mandatory is enabled
        SetBuyerReferenceMandatory();

        // [GIVEN] Sales Invoice for customer without routing no.
        SalesHeader.Get("Sales Document Type"::Invoice, CreateSalesDocumentWithLineForCustomer("Sales Document Type"::Invoice, CreateCustomerWithoutRoutingNo()));

        // [WHEN] Remove Your Reference
        SalesHeader.Validate("Your Reference", '');
        SalesHeader.Modify(false);

        // [THEN] Error is raised when checking the sales header
        asserterror CheckSalesHeader(SalesHeader);
    end;

    [Test]
    procedure ExportSalesInvFromShipmentsOnDifferentDatesOmitsActualDeliveryDate()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] A sales invoice that collects two shipments posted on different days exports no single actual delivery date
        Initialize();

        // [GIVEN] A sales order for an item, shipped in two parts on different posting dates
        // [GIVEN] A sales invoice that takes both shipments with Get Shipment Lines, posted on the work date
        SalesInvoiceHeader.Get(PostInvoiceFromTwoShipments(CalcDate('<-20D>', WorkDate()), CalcDate('<-10D>', WorkDate())));

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] No ActualDeliveryDate (BT-72) is exported
        VerifyActualDeliveryDateNotExported(TempXMLBuffer, '/Invoice');
    end;

    [Test]
    procedure ExportSalesInvFromShipmentsOnSameDateExportsShipmentPostingDate()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ShipmentDate: Date;
    begin
        // [SCENARIO] A sales invoice whose shipments were all posted on one day exports that day as the actual delivery date, not the invoice's Shipment Date
        Initialize();

        // [GIVEN] A sales order for an item, shipped in two parts on the same posting date
        // [GIVEN] A sales invoice that takes both shipments with Get Shipment Lines, posted on the work date
        ShipmentDate := CalcDate('<-15D>', WorkDate());
        SalesInvoiceHeader.Get(PostInvoiceFromTwoShipments(ShipmentDate, ShipmentDate));
        Assert.AreNotEqual(ShipmentDate, SalesInvoiceHeader."Shipment Date", 'The invoice Shipment Date must differ from the shipment posting date.');

        // [GIVEN] Another sales invoice for the customer, posted afterwards
        CreateAndPostSalesDocumentWithLineType("Sales Document Type"::Invoice, Enum::"Sales Line Type"::"G/L Account", SalesInvoiceHeader."Sell-to Customer No.");

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ActualDeliveryDate (BT-72) is the shipments' posting date
        VerifyActualDeliveryDate(TempXMLBuffer, '/Invoice', ShipmentDate);
    end;

    [Test]
    procedure ExportSalesInvOfOrderWithItemAndGLAccountShippedOnDifferentDatesOmitsActualDeliveryDate()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] A sales invoice of an order whose item and G/L account lines were shipped on different days exports no single actual delivery date
        Initialize();

        // [GIVEN] A sales order with an item line and a G/L account line
        // [GIVEN] The item line is shipped first, the G/L account line ten days later
        CreateSalesDocumentWithItemAndGLAccountLine(SalesHeader, SalesHeader."Document Type"::Order);
        PostItemAndGLAccountLineOnTwoDates(SalesHeader, CalcDate('<-20D>', WorkDate()), CalcDate('<-10D>', WorkDate()));

        // [GIVEN] The order is invoiced on the work date
        SalesInvoiceHeader.Get(PostSalesDocumentOnDate(SalesHeader, WorkDate(), false, true));

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] No ActualDeliveryDate (BT-72) is exported
        VerifyActualDeliveryDateNotExported(TempXMLBuffer, '/Invoice');
    end;

    [Test]
    procedure ExportSalesInvWithoutPostedDeliveryKeepsShipmentDate()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] A sales invoice whose lines cannot be traced to a posted shipment keeps the Shipment Date as actual delivery date
        Initialize();

        // [GIVEN] Posting a sales invoice does not create a shipment
        SetShipmentOnInvoice(false);

        // [GIVEN] Posted sales invoice with a G/L account line, and a header Shipment Date that differs from the posting date
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithLineType("Sales Document Type"::Invoice, Enum::"Sales Line Type"::"G/L Account"));
        SalesInvoiceHeader."Shipment Date" := CalcDate('<-3D>', SalesInvoiceHeader."Posting Date");
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ActualDeliveryDate (BT-72) is the header Shipment Date
        VerifyActualDeliveryDate(TempXMLBuffer, '/Invoice', SalesInvoiceHeader."Shipment Date");
    end;
    #endregion

    #region SalesCreditMemo
    [Test]
    procedure ExportSalesCrMemoSellerContactFromCompanyInfo()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 622979] Export posted sales credit memo in PEPPOL BIS 3.0 DE format with seller contact (BG-6) from company information when no salesperson is assigned
        Initialize();

        // [GIVEN] Sales Credit Memo "SCM" without salesperson
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithoutSalesperson("Sales Document Type"::"Credit Memo"));

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Seller contact (BG-6) is populated from company information
        VerifySellerContactFromCompanyInfo(TempXMLBuffer, '/CreditNote/cac:AccountingSupplierParty/cac:Party/cac:Contact');
    end;

    [Test]
    procedure ExportSalesCrMemoSellerContactFromSalesperson()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        Salesperson: Record "Salesperson/Purchaser";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 622979] Export posted sales credit memo in PEPPOL BIS 3.0 DE format with seller contact (BG-6) from salesperson
        Initialize();

        // [GIVEN] Salesperson "S" with contact info
        CreateSalesperson(Salesperson);

        // [GIVEN] Sales Credit Memo "SCM" with salesperson "S"
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithSalesperson("Sales Document Type"::"Credit Memo", Salesperson.Code));

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Seller contact (BG-6) is populated from salesperson "S"
        VerifySellerContactFromSalesperson(TempXMLBuffer, '/CreditNote/cac:AccountingSupplierParty/cac:Party/cac:Contact', Salesperson);
    end;

    [Test]
    procedure ExportSalesCrMemoSellerContactExists()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 622979] Export posted sales credit memo in PEPPOL BIS 3.0 DE format always contains seller contact element (DE-R-002 compliance)
        Initialize();

        // [GIVEN] Sales Credit Memo "SCM"
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo"));

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Contact element exists under AccountingSupplierParty
        VerifySellerContactExists(TempXMLBuffer, '/CreditNote/cac:AccountingSupplierParty/cac:Party/cac:Contact');
    end;

    [Test]
    procedure ExportSalesCrMemoEndpointIDSchemeIDPreserved()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 622979] Export posted sales credit memo in PEPPOL BIS 3.0 DE format preserves schemeID attribute on EndpointID elements (BR-62, BR-63)
        Initialize();

        // [GIVEN] Sales Credit Memo "SCM"
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo"));

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Seller endpoint (BT-34) retains schemeID attribute
        Assert.AreNotEqual('', GetNodeByPath(TempXMLBuffer, '/CreditNote/cac:AccountingSupplierParty/cac:Party/cbc:EndpointID/@schemeID'), StrSubstNo(IncorrectValueErr, 'BT-34 schemeID'));

        // [THEN] Buyer endpoint (BT-49) retains schemeID attribute
        Assert.AreNotEqual('', GetNodeByPath(TempXMLBuffer, '/CreditNote/cac:AccountingCustomerParty/cac:Party/cbc:EndpointID/@schemeID'), StrSubstNo(IncorrectValueErr, 'BT-49 schemeID'));
    end;

    [Test]
    procedure ExportSalesCrMemoBuyerReferenceAsCustomerReference()
    var
        Customer: Record Customer;
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Export posted sales credit memo in PEPPOL BIS 3.0 DE format with buyer reference (BT-10) from bill-to customer's E-Invoice Routing No.
        Initialize();

        // [GIVEN] Create and Post Sales Credit Memo with Customer X, E-Invoice Routing No. = XY
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo"));

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Buyer Reference (BT-10) = Customer's E-Invoice Routing No.
        Customer.Get(SalesCrMemoHeader."Bill-to Customer No.");
        VerifyBuyerReference(Customer."E-Invoice Routing No.", TempXMLBuffer, '/CreditNote');
    end;

    [Test]
    procedure ExportSalesCrMemoBuyerReferenceAsYourReference()
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Export posted sales credit memo in PEPPOL BIS 3.0 DE format with buyer reference (BT-10) from Your Reference when no routing no.
        Initialize();

        // [GIVEN] Create and Post Sales Credit Memo for customer without routing no.
        SalesHeader.Get("Sales Document Type"::"Credit Memo", CreateSalesDocumentWithLineForCustomer("Sales Document Type"::"Credit Memo", CreateCustomerWithoutRoutingNo()));

        SalesCrMemoHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Buyer Reference (BT-10) = document's Your Reference
        VerifyBuyerReference(SalesHeader."Your Reference", TempXMLBuffer, '/CreditNote');
    end;

    [Test]
    procedure ExportSalesCrMemoBuyerReferenceMandatoryError()
    var
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO] Buyer reference mandatory error when releasing sales credit memo without routing no. and without Your Reference
        Initialize();

        // [GIVEN] Buyer Reference Mandatory is enabled
        SetBuyerReferenceMandatory();

        // [GIVEN] Sales Credit Memo for customer without routing no.
        SalesHeader.Get("Sales Document Type"::"Credit Memo", CreateSalesDocumentWithLineForCustomer("Sales Document Type"::"Credit Memo", CreateCustomerWithoutRoutingNo()));

        // [WHEN] Remove Your Reference
        SalesHeader.Validate("Your Reference", '');
        SalesHeader.Modify(false);

        // [THEN] Error is raised when checking the sales header
        asserterror CheckSalesHeader(SalesHeader);
    end;

    [Test]
    procedure ExportSalesCrMemoOfReturnOrderReceivedOnOneDateExportsReceiptPostingDate()
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ReceiptDate: Date;
    begin
        // [SCENARIO] A sales credit memo of a return order received on one day exports the receipt's posting date as the actual delivery date, not the credit memo's Shipment Date
        Initialize();

        // [GIVEN] A sales return order for an item, received in two parts on the same posting date
        ReceiptDate := CalcDate('<-15D>', WorkDate());
        CreateSalesDocumentPostedInTwoParts(SalesHeader, SalesHeader."Document Type"::"Return Order", ReceiptDate, ReceiptDate);

        // [GIVEN] The return order is invoiced on the work date
        SalesCrMemoHeader.Get(PostSalesDocumentOnDate(SalesHeader, WorkDate(), false, true));
        Assert.AreNotEqual(ReceiptDate, SalesCrMemoHeader."Shipment Date", 'The credit memo Shipment Date must differ from the receipt posting date.');

        // [GIVEN] Another sales credit memo for the customer, posted afterwards
        CreateAndPostSalesDocumentWithLineType("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::"G/L Account", SalesCrMemoHeader."Sell-to Customer No.");

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] ActualDeliveryDate (BT-72) is the return receipts' posting date
        VerifyActualDeliveryDate(TempXMLBuffer, '/CreditNote', ReceiptDate);
    end;

    [Test]
    procedure ExportSalesCrMemoOfReturnOrderReceivedOnTwoDatesOmitsActualDeliveryDate()
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] A sales credit memo of a return order line received on two days exports no single actual delivery date
        Initialize();

        // [GIVEN] A sales return order for an item, received in two parts on different posting dates
        CreateSalesDocumentPostedInTwoParts(SalesHeader, SalesHeader."Document Type"::"Return Order", CalcDate('<-20D>', WorkDate()), CalcDate('<-10D>', WorkDate()));

        // [GIVEN] The return order is invoiced on the work date
        SalesCrMemoHeader.Get(PostSalesDocumentOnDate(SalesHeader, WorkDate(), false, true));

        // [WHEN] Export PEPPOL BIS 3.0 DE Electronic Document
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] No ActualDeliveryDate (BT-72) is exported
        VerifyActualDeliveryDateNotExported(TempXMLBuffer, '/CreditNote');
    end;
    #endregion

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"PEPPOL BIS XML Document Tests");
        if IsInitialized then begin
            RestoreCompanyIdentifiers();
            exit;
        end;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"PEPPOL BIS XML Document Tests");
        IsInitialized := true;

        CompanyInformation.Get();
        OriginalCompanyGLN := CompanyInformation.GLN;
        OriginalCompanyUsesGLN := CompanyInformation."Use GLN in Electronic Document";
        OriginalCompanyUsesRegistrationNo := CompanyInformation."Use Reg. No. in E-Document";
        OriginalCompanyVATRegistrationNo := CompanyInformation."VAT Registration No.";
        OriginalCompanyRegistrationNo := CompanyInformation."Registration No.";
        CompanyInformation.IBAN := LibraryUtility.GenerateMOD97CompliantCode();
        CompanyInformation."SWIFT Code" := LibraryUtility.GenerateGUID();
        CompanyInformation."E-Mail" := LibraryUtility.GenerateRandomEmail();
        CompanyInformation."Contact Person" := CopyStr(LibraryUtility.GenerateRandomText(50), 1, 50);
        CompanyInformation."Phone No." := CopyStr(LibraryUtility.GenerateRandomText(20), 1, 20);
        CompanyInformation.Modify();

        EDocumentService.DeleteAll();
        EDocumentService.Get(LibraryEdocument.CreateService("E-Document Format"::"PEPPOL BIS 3.0 DE", "Service Integration"::"No Integration"));
        Commit();

        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"PEPPOL BIS XML Document Tests");
    end;

    local procedure RestoreCompanyIdentifiers()
    begin
        CompanyInformation.Get();
        CompanyInformation.GLN := OriginalCompanyGLN;
        CompanyInformation."Use GLN in Electronic Document" := OriginalCompanyUsesGLN;
        CompanyInformation."Use Reg. No. in E-Document" := OriginalCompanyUsesRegistrationNo;
        CompanyInformation."VAT Registration No." := OriginalCompanyVATRegistrationNo;
        CompanyInformation."Registration No." := OriginalCompanyRegistrationNo;
        CompanyInformation.Modify();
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

    local procedure CreateAndPostSalesDocumentWithAlternativeVAT(DocumentType: Enum "Sales Document Type"): Code[20]
    var
        CountryRegion: Record "Country/Region";
        Customer: Record Customer;
        AltCustVATReg: Record "Alt. Cust. VAT Reg.";
        PostCode: Record "Post Code";
        SalesHeader: Record "Sales Header";
    begin
        Customer.Get(CreateCustomer());
        LibraryERM.CreateCountryRegion(CountryRegion);
        CountryRegion."ISO Code" := 'IT';
        CountryRegion."VAT Scheme" := '0097';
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
        CountryRegion."VAT Scheme" := '9930';
        CountryRegion.Modify(true);
        LibraryAltCustVATReg.CreateAlternativeCustVATReg(
            AltCustVATReg, Customer."No.", CountryRegion.Code, 'DE123456789',
            Customer."Gen. Bus. Posting Group", Customer."VAT Bus. Posting Group");
        CreateSalesHeader(SalesHeader, DocumentType, Customer."No.", PostCode);
        SalesHeader.SetHideValidationDialog(true);
        SalesHeader.Validate("VAT Country/Region Code", CountryRegion.Code);
        SalesHeader.Modify(true);
        CreateSalesLine(SalesHeader);
        VerifyBuyerVATCountries(SalesHeader."Bill-to Country/Region Code", SalesHeader."VAT Country/Region Code");
        Assert.IsTrue(SalesHeader."Alt. VAT Registration No.", 'The alternative VAT registration must be selected before posting.');
        Assert.AreEqual(AltCustVATReg."VAT Registration No.", SalesHeader."VAT Registration No.", 'The document must use the selected alternative VAT number.');
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure VerifyBuyerVATCountries(BillToCountryCode: Code[10]; VATCountryCode: Code[10])
    var
        CountryRegion: Record "Country/Region";
    begin
        CountryRegion.Get(BillToCountryCode);
        Assert.AreEqual('IT', CountryRegion."ISO Code", 'The document bill-to country must remain Italian.');
        CountryRegion.Get(VATCountryCode);
        Assert.AreEqual('DE', CountryRegion."ISO Code", 'The document VAT country must remain German.');
    end;

    local procedure VerifyGermanBuyerVATWithItalianAddress(var TempXMLBuffer: Record "XML Buffer" temporary; RootPath: Text)
    var
        PartyPath: Text;
    begin
        PartyPath := RootPath + '/cac:AccountingCustomerParty/cac:Party';
        Assert.AreEqual(
            'DE123456789', GetNodeByPath(TempXMLBuffer, PartyPath + '/cbc:EndpointID'),
            'The endpoint must use the German document VAT number.');
        Assert.AreEqual(
            '9930', GetNodeByPath(TempXMLBuffer, PartyPath + '/cbc:EndpointID/@schemeID'),
            'German post-processing must preserve the German endpoint scheme.');
        Assert.AreEqual(
            'DE123456789', GetNodeByPath(TempXMLBuffer, PartyPath + '/cac:PartyTaxScheme/cbc:CompanyID'),
            'The buyer tax identifier must use the VAT country.');
        Assert.AreEqual(
            'IT', GetNodeByPath(TempXMLBuffer, PartyPath + '/cac:PostalAddress/cac:Country/cbc:IdentificationCode'),
            'The buyer postal country must remain Italian.');
    end;

    local procedure CreateAndPostSalesDocument(DocumentType: Enum "Sales Document Type"): Code[20]
    var
        SalesHeader: Record "Sales Header";
    begin
        SalesHeader.Get(DocumentType, CreateSalesDocumentWithLine(DocumentType));
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostSalesDocumentWithoutSalesperson(DocumentType: Enum "Sales Document Type"): Code[20]
    var
        SalesHeader: Record "Sales Header";
    begin
        SalesHeader.Get(DocumentType, CreateSalesDocumentWithLine(DocumentType));
        SalesHeader.Validate("Salesperson Code", '');
        SalesHeader.Modify(true);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostSalesDocumentWithSalesperson(DocumentType: Enum "Sales Document Type"; SalespersonCode: Code[20]): Code[20]
    var
        SalesHeader: Record "Sales Header";
    begin
        SalesHeader.Get(DocumentType, CreateSalesDocumentWithLine(DocumentType));
        SalesHeader.Validate("Salesperson Code", SalespersonCode);
        SalesHeader.Modify(true);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateSalesDocumentWithLine(DocumentType: Enum "Sales Document Type"): Code[20]
    var
        SalesHeader: Record "Sales Header";
    begin
        CreateSalesHeader(SalesHeader, DocumentType);
        CreateSalesLine(SalesHeader);
        exit(SalesHeader."No.");
    end;

    local procedure CreateSalesHeader(var SalesHeader: Record "Sales Header"; DocumentType: Enum "Sales Document Type")
    begin
        CreateSalesHeader(SalesHeader, DocumentType, CreateCustomer());
    end;

    local procedure CreateSalesHeader(var SalesHeader: Record "Sales Header"; DocumentType: Enum "Sales Document Type"; CustomerNo: Code[20])
    var
        PostCode: Record "Post Code";
    begin
        LibraryERM.FindPostCode(PostCode);
        CreateSalesHeader(SalesHeader, DocumentType, CustomerNo, PostCode);
    end;

    local procedure CreateSalesHeader(var SalesHeader: Record "Sales Header"; DocumentType: Enum "Sales Document Type"; CustomerNo: Code[20]; PostCode: Record "Post Code")
    var
        PaymentTermsCode: Code[10];
    begin
        PaymentTermsCode := LibraryERM.FindPaymentTermsCode();
        LibrarySales.CreateSalesHeader(SalesHeader, DocumentType, CustomerNo);
        SalesHeader.Validate("Sell-to Contact", SalesHeader."No.");
        SalesHeader.Validate("Bill-to Address", LibraryUtility.GenerateGUID());
        SalesHeader.Validate("Bill-to City", PostCode.City);
        SalesHeader.Validate("Ship-to Address", LibraryUtility.GenerateGUID());
        SalesHeader.Validate("Ship-to City", PostCode.City);
        SalesHeader.Validate("Sell-to Address", LibraryUtility.GenerateGUID());
        SalesHeader.Validate("Sell-to City", PostCode.City);
        SalesHeader.Validate("Your Reference", LibraryUtility.GenerateRandomText(20));
        SalesHeader.Validate("Payment Terms Code", PaymentTermsCode);
        SalesHeader.Modify(true);
    end;

    local procedure CreateCustomer(): Code[20]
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
        exit(Customer."No.");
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

    local procedure CreateCustomerWithRegistrationNo(RegistrationNo: Text[50]): Code[20]
    var
        Customer: Record Customer;
    begin
        Customer.Get(CreateCustomer());
        Customer.GLN := '';
        Customer."Use GLN in Electronic Document" := false;
        Customer."VAT Registration No." := '';
        Customer."Registration Number" := RegistrationNo;
        Customer."Use Reg. No. in E-Document" := true;
        Customer.Modify(true);
        exit(Customer."No.");
    end;

    local procedure CreateSalesLine(SalesHeader: Record "Sales Header")
    begin
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item);
    end;

    local procedure CreateSalesLine(SalesHeader: Record "Sales Header"; LineType: Enum "Sales Line Type")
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
        SalesLine.Validate("Tax Category", LibraryRandom.RandText(2));
        SalesLine.Modify(true);
    end;

    local procedure CreateAndPostSalesDocumentWithLineType(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"): Code[20]
    begin
        exit(CreateAndPostSalesDocumentWithLineType(DocumentType, LineType, CreateCustomer()));
    end;

    local procedure CreateAndPostSalesDocumentWithLineType(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"; CustomerNo: Code[20]): Code[20]
    var
        SalesHeader: Record "Sales Header";
    begin
        CreateSalesHeader(SalesHeader, DocumentType, CustomerNo);
        CreateSalesLine(SalesHeader, LineType);
        exit(PostSalesDocumentOnDate(SalesHeader, WorkDate(), true, true));
    end;

    local procedure PostInvoiceFromTwoShipments(FirstShipmentDate: Date; SecondShipmentDate: Date): Code[20]
    var
        SalesHeader: Record "Sales Header";
        InvoiceSalesHeader: Record "Sales Header";
        SalesShipmentLine: Record "Sales Shipment Line";
        SalesGetShipment: Codeunit "Sales-Get Shipment";
    begin
        CreateSalesDocumentPostedInTwoParts(SalesHeader, SalesHeader."Document Type"::Order, FirstShipmentDate, SecondShipmentDate);
        CreateSalesHeader(InvoiceSalesHeader, InvoiceSalesHeader."Document Type"::Invoice, SalesHeader."Sell-to Customer No.");
        SalesShipmentLine.SetRange("Order No.", SalesHeader."No.");
        SalesGetShipment.SetSalesHeader(InvoiceSalesHeader);
        SalesGetShipment.CreateInvLines(SalesShipmentLine);
        exit(PostSalesDocumentOnDate(InvoiceSalesHeader, WorkDate(), false, true));
    end;

    local procedure CreateSalesDocumentPostedInTwoParts(var SalesHeader: Record "Sales Header"; DocumentType: Enum "Sales Document Type"; FirstPostingDate: Date; SecondPostingDate: Date)
    var
        SalesLine: Record "Sales Line";
    begin
        CreateSalesHeader(SalesHeader, DocumentType);
        CreateSalesLine(SalesHeader);
        LibrarySales.FindFirstSalesLine(SalesLine, SalesHeader);
        SalesLine.Validate(Quantity, 2);
        if DocumentType = DocumentType::"Return Order" then
            SalesLine.Validate("Return Qty. to Receive", 1)
        else
            SalesLine.Validate("Qty. to Ship", 1);
        SalesLine.Modify(true);
        PostSalesDocumentOnDate(SalesHeader, FirstPostingDate, true, false);
        PostSalesDocumentOnDate(SalesHeader, SecondPostingDate, true, false);
    end;

    local procedure CreateSalesDocumentWithItemAndGLAccountLine(var SalesHeader: Record "Sales Header"; DocumentType: Enum "Sales Document Type")
    begin
        CreateSalesHeader(SalesHeader, DocumentType);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::"G/L Account");
    end;

    local procedure PostItemAndGLAccountLineOnTwoDates(var SalesHeader: Record "Sales Header"; ItemPostingDate: Date; GLAccountPostingDate: Date)
    var
        SalesLine: Record "Sales Line";
    begin
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::"G/L Account");
        SalesLine.FindFirst();
        SalesLine.Validate("Qty. to Ship", 0);
        SalesLine.Modify(true);
        PostSalesDocumentOnDate(SalesHeader, ItemPostingDate, true, false);
        PostSalesDocumentOnDate(SalesHeader, GLAccountPostingDate, true, false);
    end;

    local procedure PostSalesDocumentOnDate(var SalesHeader: Record "Sales Header"; PostingDate: Date; Ship: Boolean; Invoice: Boolean): Code[20]
    var
        ReasonCode: Record "Reason Code";
    begin
        ResetPostingNoSeriesDateUsage();
        SalesHeader.Find();
        SalesHeader.Validate("Posting Date", PostingDate);
        SalesHeader.Validate("Document Date", PostingDate);
        if SalesHeader."Document Type" in [SalesHeader."Document Type"::"Credit Memo", SalesHeader."Document Type"::"Return Order"] then begin
            LibraryERM.CreateReasonCode(ReasonCode);
            SalesHeader.Validate("Reason Code", ReasonCode.Code);
        end;
        SalesHeader.Modify(true);
        exit(LibrarySales.PostSalesDocument(SalesHeader, Ship, Invoice));
    end;

    local procedure ResetPostingNoSeriesDateUsage()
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

    local procedure SetShipmentOnInvoice(ShipmentOnInvoice: Boolean)
    var
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
    begin
        SalesReceivablesSetup.Get();
        SalesReceivablesSetup.Validate("Shipment on Invoice", ShipmentOnInvoice);
        SalesReceivablesSetup.Modify(true);
    end;

    local procedure CreateSalesperson(var Salesperson: Record "Salesperson/Purchaser")
    begin
        Salesperson.Init();
        Salesperson.Validate(Code, LibraryUtility.GenerateRandomCode(Salesperson.FieldNo(Code), DATABASE::"Salesperson/Purchaser"));
        Salesperson.Validate(Name, CopyStr(LibraryUtility.GenerateRandomText(50), 1, 50));
        Salesperson.Validate("Phone No.", CopyStr(LibraryUtility.GenerateRandomText(20), 1, 20));
        Salesperson.Validate("E-Mail", LibraryUtility.GenerateRandomEmail());
        Salesperson.Insert(true);
    end;

    local procedure ExportInvoice(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        SalesInvoiceLine: Record "Sales Invoice Line";
        EDocument: Record "E-Document";
        TempBlob: Codeunit "Temp Blob";
        SourceDocumentHeader: RecordRef;
        SourceDocumentLines: RecordRef;
        FileInStream: InStream;
    begin
        SourceDocumentHeader.GetTable(SalesInvoiceHeader);
        SourceDocumentLines.GetTable(SalesInvoiceLine);
        EDocument."Document Type" := EDocument."Document Type"::"Sales Invoice";
        ExportPeppolBISFormat.Create(EDocumentService, EDocument, SourceDocumentHeader, SourceDocumentLines, TempBlob);
        TempBlob.CreateInStream(FileInStream);
        TempXMLBuffer.LoadFromStream(FileInStream);
    end;

    local procedure ExportCreditMemo(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        EDocument: Record "E-Document";
        TempBlob: Codeunit "Temp Blob";
        SourceDocumentHeader: RecordRef;
        SourceDocumentLines: RecordRef;
        FileInStream: InStream;
    begin
        SourceDocumentHeader.GetTable(SalesCrMemoHeader);
        SourceDocumentLines.GetTable(SalesCrMemoLine);
        EDocument."Document Type" := EDocument."Document Type"::"Sales Credit Memo";
        ExportPeppolBISFormat.Create(EDocumentService, EDocument, SourceDocumentHeader, SourceDocumentLines, TempBlob);
        TempBlob.CreateInStream(FileInStream);
        TempXMLBuffer.LoadFromStream(FileInStream);
    end;

    local procedure VerifySellerContactExists(var TempXMLBuffer: Record "XML Buffer" temporary; ContactPath: Text)
    var
        Path: Text;
    begin
        Path := ContactPath + '/cbc:Name';
        Assert.AreNotEqual('', GetNodeByPath(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifySellerContactFromCompanyInfo(var TempXMLBuffer: Record "XML Buffer" temporary; ContactPath: Text)
    var
        Path: Text;
    begin
        Path := ContactPath + '/cbc:Name';
        Assert.AreEqual(CompanyInformation."Contact Person", GetNodeByPath(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ContactPath + '/cbc:Telephone';
        Assert.AreEqual(CompanyInformation."Phone No.", GetNodeByPath(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ContactPath + '/cbc:ElectronicMail';
        Assert.AreEqual(CompanyInformation."E-Mail", GetNodeByPath(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifySellerContactFromSalesperson(var TempXMLBuffer: Record "XML Buffer" temporary; ContactPath: Text; Salesperson: Record "Salesperson/Purchaser")
    var
        Path: Text;
    begin
        Path := ContactPath + '/cbc:Name';
        Assert.AreEqual(Salesperson.Name, GetNodeByPath(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ContactPath + '/cbc:Telephone';
        Assert.AreEqual(Salesperson."Phone No.", GetNodeByPath(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ContactPath + '/cbc:ElectronicMail';
        Assert.AreEqual(Salesperson."E-Mail", GetNodeByPath(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure CreateSalesDocumentWithLineForCustomer(DocumentType: Enum "Sales Document Type"; CustomerNo: Code[20]): Code[20]
    var
        SalesHeader: Record "Sales Header";
    begin
        CreateSalesHeader(SalesHeader, DocumentType, CustomerNo);
        CreateSalesLine(SalesHeader);
        exit(SalesHeader."No.");
    end;

    local procedure SetBuyerReferenceMandatory()
    begin
        EDocumentService."Buyer Reference Mandatory" := true;
        EDocumentService.Modify();
    end;

    local procedure CheckSalesHeader(SalesHeader: Record "Sales Header")
    var
        SourceDocumentHeader: RecordRef;
    begin
        SourceDocumentHeader.GetTable(SalesHeader);
        ExportPeppolBISFormat.Check(SourceDocumentHeader, EDocumentService, "E-Document Processing Phase"::Release);
    end;

    local procedure VerifyBuyerReference(BuyerReference: Text[50]; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text)
    var
        Path: Text;
    begin
        Path := DocumentTok + '/cbc:BuyerReference';
        Assert.AreEqual(BuyerReference, GetNodeByPath(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyActualDeliveryDate(var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text; ActualDeliveryDate: Date)
    var
        Path: Text;
    begin
        Path := DocumentTok + '/cac:Delivery/cbc:ActualDeliveryDate';
        Assert.AreEqual(Format(ActualDeliveryDate, 0, 9), GetNodeByPath(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyActualDeliveryDateNotExported(var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text)
    var
        Path: Text;
    begin
        Path := DocumentTok + '/cac:Delivery/cbc:ActualDeliveryDate';
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Path, Path);
        Assert.RecordIsEmpty(TempXMLBuffer);
    end;

    local procedure GetNodeByPath(var TempXMLBuffer: Record "XML Buffer" temporary; XPath: Text): Text
    begin
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Path, XPath);
        if TempXMLBuffer.FindFirst() then
            exit(TempXMLBuffer.GetValue());
        exit('');
    end;
}
