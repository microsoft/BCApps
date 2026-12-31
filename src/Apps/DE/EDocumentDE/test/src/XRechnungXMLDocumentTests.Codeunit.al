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
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Setup;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Sales.Setup;
using Microsoft.Service.Document;
using Microsoft.Service.History;
using Microsoft.Service.Setup;
using Microsoft.Service.Test;
using System.Globalization;
using System.IO;
using System.Text;
using System.Utilities;

codeunit 13918 "XRechnung XML Document Tests"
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
        // [FEATURE] [XRechnung E-document]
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
        ExportXRechnungFormat: Codeunit "XRechnung Format";
        DEXMLDocumentValidator: Codeunit "DE XML Document Validator";
        ExportXRechnungDocument: Codeunit "Export XRechnung Document";
        IncorrectValueErr: Label 'Incorrect value for %1', Locked = true;
        MissingCustomerIdentifierErr: Label 'You must specify either GLN or VAT Registration No. for Customer %1.', Locked = true;
        BuyerEndpointIDTok: Label '/ubl:Invoice/cac:AccountingCustomerParty/cac:Party/cbc:EndpointID', Locked = true;
        BuyerContactEMailTok: Label '/ubl:Invoice/cac:AccountingCustomerParty/cac:Party/cac:Contact/cbc:ElectronicMail', Locked = true;
        AttributeNotFoundErr: Label 'Attribute %1 not found for node: %2', Locked = true, Comment = '%1 = XML attribute name, %2 = XML element XPath';
        SellerContactReasonErr: Label 'must be filled in. It is required for the seller contact (BG-6) of the electronic document', Locked = true;
        UnexpectedNodeErr: Label 'Node %1 must not exist.', Locked = true;
        DocumentAllowanceChargeTok: Label '/ubl:Invoice/cac:AllowanceCharge', Locked = true;
        InvoiceLineTok: Label '/ubl:Invoice/cac:InvoiceLine', Locked = true;
        InvoiceNoteTok: Label '/ubl:Invoice/cbc:Note', Locked = true;
        CrMemoNoteTok: Label '/ns0:CreditNote/cbc:Note', Locked = true;
        InvoiceLineAllowanceChargeTok: Label '/ubl:Invoice/cac:InvoiceLine/cac:AllowanceCharge', Locked = true;
        LegalMonetaryTotalTok: Label '/ubl:Invoice/cac:LegalMonetaryTotal', Locked = true;
        TaxTotalPathTok: Label '/ubl:Invoice/cac:TaxTotal', Locked = true;
        CrMemoDocumentAllowanceChargeTok: Label '/ns0:CreditNote/cac:AllowanceCharge', Locked = true;
        CrMemoLineTok: Label '/ns0:CreditNote/cac:CreditNoteLine', Locked = true;
        CrMemoLineAllowanceChargeTok: Label '/ns0:CreditNote/cac:CreditNoteLine/cac:AllowanceCharge', Locked = true;
        CrMemoLegalMonetaryTotalTok: Label '/ns0:CreditNote/cac:LegalMonetaryTotal', Locked = true;
        CrMemoTaxTotalPathTok: Label '/ns0:CreditNote/cac:TaxTotal', Locked = true;
        TaxCategoryStandardTok: Label 'S', Locked = true;
        ItemChargeReasonTextTok: Label 'Freight surcharge', Locked = true;
        ItemChargeReasonCodeTok: Label 'ZZZ', Locked = true;
        UnitCodeOneTok: Label 'C62', Locked = true;
        UnitCodeHourTok: Label 'HUR', Locked = true;
        SupplierTaxSchemeTok: Label '/ubl:Invoice/cac:AccountingSupplierParty/cac:Party/cac:PartyTaxScheme', Locked = true;
        SupplierPartyIdTok: Label '/ubl:Invoice/cac:AccountingSupplierParty/cac:Party/cac:PartyIdentification/cbc:ID', Locked = true;
        SupplierLegalEntityIdTok: Label '/ubl:Invoice/cac:AccountingSupplierParty/cac:Party/cac:PartyLegalEntity/cbc:CompanyID', Locked = true;
        CustomerPartyIdTok: Label '/ubl:Invoice/cac:AccountingCustomerParty/cac:Party/cac:PartyIdentification/cbc:ID', Locked = true;
        CustomerLegalEntityIdTok: Label '/ubl:Invoice/cac:AccountingCustomerParty/cac:Party/cac:PartyLegalEntity/cbc:CompanyID', Locked = true;
        DeliveryLocationIdTok: Label '/ubl:Invoice/cac:Delivery/cac:DeliveryLocation/cbc:ID', Locked = true;
        CreditMemoCustomerPartyIdTok: Label '/ns0:CreditNote/cac:AccountingCustomerParty/cac:Party/cac:PartyIdentification/cbc:ID', Locked = true;
        CreditMemoCustomerLegalEntityIdTok: Label '/ns0:CreditNote/cac:AccountingCustomerParty/cac:Party/cac:PartyLegalEntity/cbc:CompanyID', Locked = true;
        CreditMemoDeliveryLocationIdTok: Label '/ns0:CreditNote/cac:Delivery/cac:DeliveryLocation/cbc:ID', Locked = true;
        InvoiceDeliveryTok: Label '/ubl:Invoice/cac:Delivery', Locked = true;
        InvoiceDueDateTok: Label '/ubl:Invoice/cbc:DueDate', Locked = true;
        InvoiceDeliveryAddressTok: Label '/ubl:Invoice/cac:Delivery/cac:DeliveryLocation/cac:Address', Locked = true;
        CreditMemoDeliveryTok: Label '/ns0:CreditNote/cac:Delivery', Locked = true;
        InvoiceOrderReferenceTok: Label '/ubl:Invoice/cac:OrderReference', Locked = true;
        CrMemoOrderReferenceTok: Label '/ns0:CreditNote/cac:OrderReference', Locked = true;
        NotApplicableOrderReferenceTok: Label 'NA', Locked = true;
        DeliveryPartyNamePathTok: Label '/cac:DeliveryParty/cac:PartyName/cbc:Name', Locked = true;
        IsInitialized: Boolean;
        OriginalCompanyGLN: Code[13];
        OriginalCompanyUsesGLN: Boolean;
        OriginalCompanyUsesRegistrationNo: Boolean;
        OriginalCompanyVATRegistrationNo: Text[20];
        OriginalCompanyRegistrationNo: Text[20];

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

        // [WHEN] Exporting "CM" through the XRechnung format.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The original invoice number occurs exactly once in BillingReference.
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

        // [WHEN] Exporting "CM".
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] No BillingReference is emitted.
        VerifyNodeDoesNotExist(TempXMLBuffer, '/ns0:CreditNote/cac:BillingReference');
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

        // [WHEN] Exporting "CM".
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] No BillingReference is emitted.
        VerifyNodeDoesNotExist(TempXMLBuffer, '/ns0:CreditNote/cac:BillingReference');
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

        // [WHEN] Exporting "CM".
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Export succeeds without BillingReference.
        VerifyNodeDoesNotExist(TempXMLBuffer, '/ns0:CreditNote/cac:BillingReference');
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

        // [WHEN] Exporting "CM".
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] No reference to the service invoice is emitted.
        VerifyNodeDoesNotExist(TempXMLBuffer, '/ns0:CreditNote/cac:BillingReference');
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

        // [WHEN] Exporting "CM" through the XRechnung format.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] The service invoice number occurs exactly once in BillingReference.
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

        // [WHEN] Exporting "CM".
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] No empty BillingReference is emitted.
        VerifyNodeDoesNotExist(TempXMLBuffer, '/ns0:CreditNote/cac:BillingReference');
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

        // [WHEN] Exporting "CM".
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] No BillingReference is emitted.
        VerifyNodeDoesNotExist(TempXMLBuffer, '/ns0:CreditNote/cac:BillingReference');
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

        // [WHEN] Exporting "CM".
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] Export succeeds without BillingReference.
        VerifyNodeDoesNotExist(TempXMLBuffer, '/ns0:CreditNote/cac:BillingReference');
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

        // [WHEN] Exporting "CM".
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] No reference to the sales invoice is emitted.
        VerifyNodeDoesNotExist(TempXMLBuffer, '/ns0:CreditNote/cac:BillingReference');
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

        // [WHEN] Exporting "CM".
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
        VerifyNodeDoesNotExist(TempXMLBuffer, '/ns0:CreditNote/cac:BillingReference');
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
        VerifyNodeDoesNotExist(TempXMLBuffer, '/ns0:CreditNote/cac:BillingReference');
    end;

    #region SalesInvoice
    [Test]
    procedure ExportSalesInvoiceWithoutUnitOfMeasureUsesFallbackUnitCode()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        Path: Text;
    begin
        Initialize();

        SalesInvoiceHeader.Get(PostGLSalesInvoiceWithUnitOfMeasure(''));

        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        Path := InvoiceLineTok + '/cbc:InvoicedQuantity';
        Assert.AreEqual(UnitCodeOneTok, GetAttributeByPathWithError(TempXMLBuffer, Path, 'unitCode'), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportSalesCreditMemoWithoutUnitOfMeasureUsesFallbackUnitCode()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        Path: Text;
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

        Path := CrMemoLineTok + '/cbc:CreditedQuantity';
        Assert.AreEqual(UnitCodeOneTok, GetAttributeByPathWithError(TempXMLBuffer, Path, 'unitCode'), StrSubstNo(IncorrectValueErr, Path));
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

        Assert.AreEqual(UnitCodeHourTok, ExportXRechnungDocument.GetUoMCode(UnitOfMeasure.Code), StrSubstNo(IncorrectValueErr, UnitOfMeasure.FieldCaption("International Standard Code")));
    end;

    [Test]
    procedure ExportSalesInvoiceWithAlternativeVATCountry()
    var
        Customer: Record Customer;
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] XRechnung uses the posted alternative VAT identity independently of the current customer.
        Initialize();

        // [GIVEN] Invoice "SI" is posted with a German alternative VAT registration for Italian customer "C".
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithAlternativeVAT("Sales Document Type"::Invoice));
        VerifyBuyerVATCountries(SalesInvoiceHeader."Bill-to Country/Region Code", SalesInvoiceHeader."VAT Country/Region Code", 'DE');

        // [GIVEN] The primary VAT registration of "C" changes after posting.
        Customer.Get(SalesInvoiceHeader."Sell-to Customer No.");
        Customer."VAT Registration No." := 'IT99999999999';
        Customer.Modify(true);

        // [WHEN] The posted invoice is exported.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The buyer uses the posted German VAT number and retains the Italian postal country and email endpoint.
        VerifyBuyerVATWithItalianAddress(TempXMLBuffer, '/ubl:Invoice', 'DE123456789', 'DE123456789');
    end;

    [Test]
    procedure ExportSalesCreditMemoWithAlternativeVATCountry()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] XRechnung credit notes use the posted alternative VAT registration.
        Initialize();

        // [GIVEN] Credit memo "SC" is posted with a German alternative VAT registration for Italian customer "C".
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithAlternativeVAT("Sales Document Type"::"Credit Memo"));
        VerifyBuyerVATCountries(SalesCrMemoHeader."Bill-to Country/Region Code", SalesCrMemoHeader."VAT Country/Region Code", 'DE');

        // [WHEN] The posted credit memo is exported.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The buyer has the German fiscal identity and Italian postal country.
        VerifyBuyerVATWithItalianAddress(TempXMLBuffer, '/ns0:CreditNote', 'DE123456789', 'DE123456789');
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

        // [THEN] The fiscal identity is formatted with DE, not the internal country code or postal country.
        VerifyBuyerVATWithItalianAddress(TempXMLBuffer, '/ubl:Invoice', 'DE123456789', 'DE123456789');
    end;

    [Test]
    procedure ExportServiceCreditMemoWithDifferentVATCountry()
    var
        ServiceHeader: Record "Service Header";
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] XRechnung service credit notes preserve separate fiscal and postal countries.
        Initialize();

        // [GIVEN] Service credit memo "SC" is posted with German VAT data for an Italian buyer.
        CreateServiceDocumentWithVATCountry(ServiceHeader, ServiceHeader."Document Type"::"Credit Memo");
        ServiceCrMemoHeader.Get(PostServiceCrMemoDocument(ServiceHeader));

        VerifyBuyerVATCountries(ServiceCrMemoHeader."Bill-to Country/Region Code", ServiceCrMemoHeader."VAT Country/Region Code", 'DE');

        // [WHEN] The posted service credit memo is exported.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] The buyer has the German fiscal identity and Italian postal country.
        VerifyBuyerVATWithItalianAddress(TempXMLBuffer, '/ns0:CreditNote', 'DE123456789', 'DE123456789');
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

        // [THEN] The buyer VAT number is prefixed with the bill-to country's ISO code.
        VerifyBuyerVATWithItalianAddress(TempXMLBuffer, '/ubl:Invoice', 'IT12345678901', 'IT12345678901');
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
        Customer.Get(SalesInvoiceHeader."Sell-to Customer No.");
        Customer.GLN := CustomerGLN();
        Customer."Use GLN in Electronic Document" := true;
        Customer.Modify(true);

        // [WHEN] The posted invoice is exported.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] GLN still identifies the party, while the tax identity uses the German document VAT number.
        VerifyBuyerVATWithItalianAddress(TempXMLBuffer, '/ubl:Invoice', 'DE123456789', CustomerGLN());
        VerifyGLNIdentifier(CustomerGLN(), TempXMLBuffer, CustomerPartyIdTok);
    end;

    [Test]
    procedure CheckSalesInvoiceInXRechnungFormatVATRegNoNotMandatoryWithCustomerReference();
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
    procedure CheckSalesInvoiceInXRechnungFormatVATRegNoMandatoryWithYourReference();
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
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyHeaderData();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales invoice creates electronic document in XRechnung format with header data from the document
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created
        VerifyHeaderData(SalesInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyIssueDateUsesDocumentDate();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        DocumentDate: Date;
        IssueDatePathTok: Label '/ubl:Invoice/cbc:IssueDate', Locked = true;
    begin
        // [SCENARIO 8904] Export posted sales invoice uses Document Date, not Posting Date, as IssueDate
        Initialize();

        // [GIVEN] Create and post Sales Invoice with a Document Date different from the Posting Date
        DocumentDate := CalcDate('<-10D>', WorkDate());
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithDocumentDate("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, DocumentDate));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] IssueDate equals the Document Date and not the Posting Date
        Assert.AreEqual(FormatDate(SalesInvoiceHeader."Document Date"), GetNodeByPathWithError(TempXMLBuffer, IssueDatePathTok), StrSubstNo(IncorrectValueErr, IssueDatePathTok));
        Assert.AreNotEqual(FormatDate(SalesInvoiceHeader."Posting Date"), GetNodeByPathWithError(TempXMLBuffer, IssueDatePathTok), 'IssueDate should not equal Posting Date');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyIssueDateUsesDocumentDate();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        DocumentDate: Date;
        IssueDatePathTok: Label '/ns0:CreditNote/cbc:IssueDate', Locked = true;
    begin
        // [SCENARIO 8904] Export posted sales credit memo uses Document Date, not Posting Date, as IssueDate
        Initialize();

        // [GIVEN] Create and post Sales Credit Memo with a Document Date different from the Posting Date
        DocumentDate := CalcDate('<-10D>', WorkDate());
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithDocumentDate("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, DocumentDate));

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] IssueDate equals the Document Date and not the Posting Date
        Assert.AreEqual(FormatDate(SalesCrMemoHeader."Document Date"), GetNodeByPathWithError(TempXMLBuffer, IssueDatePathTok), StrSubstNo(IncorrectValueErr, IssueDatePathTok));
        Assert.AreNotEqual(FormatDate(SalesCrMemoHeader."Posting Date"), GetNodeByPathWithError(TempXMLBuffer, IssueDatePathTok), 'IssueDate should not equal Posting Date');
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatVerifyIssueDateUsesDocumentDate();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        DocumentDate: Date;
        IssueDatePathTok: Label '/ubl:Invoice/cbc:IssueDate', Locked = true;
    begin
        // [SCENARIO 8904] Export posted service invoice uses Document Date, not Posting Date, as IssueDate
        Initialize();

        // [GIVEN] Create and post Service Invoice with a Document Date different from the Posting Date
        DocumentDate := CalcDate('<-10D>', WorkDate());
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocumentWithDocumentDate(DocumentDate));

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] IssueDate equals the Document Date and not the Posting Date
        Assert.AreEqual(FormatDate(ServiceInvoiceHeader."Document Date"), GetNodeByPathWithError(TempXMLBuffer, IssueDatePathTok), StrSubstNo(IncorrectValueErr, IssueDatePathTok));
        Assert.AreNotEqual(FormatDate(ServiceInvoiceHeader."Posting Date"), GetNodeByPathWithError(TempXMLBuffer, IssueDatePathTok), 'IssueDate should not equal Posting Date');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyBuyerReferenceAsCustomerReference();
    var
        Customer: Record Customer;
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales invoice creates electronic document in XRechnung format with customer reference
        Initialize();

        // [GIVEN] Create and Post Sales Invoice with Customer X, E-invoice routing no. = XY
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with buyer reference XY
        Customer.Get(SalesInvoiceHeader."Bill-to Customer No.");
        VerifyBuyerReference(Customer."E-Invoice Routing No.", TempXMLBuffer, '/ubl:Invoice');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyBuyerReferenceAsYourReference();
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales invoice creates electronic document in XRechnung format with your reference from the document
        Initialize();

        // [GIVEN] Create and Post Sales Invoice for customer without routing no.
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, CreateCustomerWithoutRoutingNo());
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with buyer reference XX
        VerifyBuyerReference(SalesInvoiceHeader."Your Reference", TempXMLBuffer, '/ubl:Invoice');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatMandateBuyerReferenceAsYourReference();
    var
        SalesHeader: Record "Sales Header";
    begin
        // Mandate buyer reference as your reference when releasing sales invoice for XRechnung format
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
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyAccountingSupplierParty();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales invoice creates electronic document in XRechnung format with company data as accounting supplier party
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with company data as accounting supplier party
        VerifyAccountingSupplierParty(TempXMLBuffer, '/ubl:Invoice/cac:AccountingSupplierParty/cac:Party');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyAccountingCustomerParty();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales invoice creates electronic document in XRechnung format with customer data as accounting customer party
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with customer data as accounting customer party
        VerifyAccountingCustomerParty(SalesInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyPaymentMeans();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales invoice creates electronic document in XRechnung format with bank informarion as payment means
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with bank informarion as payment means
        VerifyPaymentMeans(TempXMLBuffer, '/ubl:Invoice/cac:PaymentMeans', CompanyInformation.IBAN, CompanyInformation."SWIFT Code");
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyBankAccountPaymentMeans();
    var
        BankAccount: Record "Bank Account";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        BankAccountIBAN: Text[50];
        BankAccountSWIFT: Text[20];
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

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document uses Bank Account IBAN and SWIFT Code
        VerifyPaymentMeans(TempXMLBuffer, '/ubl:Invoice/cac:PaymentMeans', BankAccountIBAN, BankAccountSWIFT);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyDirectDebitPaymentMeans();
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

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Payment means contains the mandate reference (BT-89) and customer account as payer (BT-91), but no payee account (BR-DE-25-b)
        VerifyDirectDebitPaymentMeans(TempXMLBuffer, '/ubl:Invoice/cac:PaymentMeans', SEPADirectDebitMandate.ID, CustomerBankAccount.IBAN);

        // [THEN] Supplier party contains the bank assigned creditor identifier (BT-90)
        VerifyDirectDebitCreditorNo(TempXMLBuffer, '/ubl:Invoice/cac:AccountingSupplierParty/cac:Party', BankAccount."Creditor No.");
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyPaymentTerms();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales invoice creates electronic document in XRechnung format with payment terms
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with payment terms
        VerifyPaymentTerms(SalesInvoiceHeader."Payment Terms Code", TempXMLBuffer, '/ubl:Invoice/cac:PaymentTerms');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyTaxTotal();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales invoice creates electronic document in XRechnung format with different tax totals
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with different tax totals
        VerifyTaxTotals(SalesInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyLegalMonetaryTotal();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales invoice creates electronic document in XRechnung format with document totals
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with document totals
        VerifyLegalMonetaryTotal(SalesInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyInvoiceLine();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales invoice creates electronic document in XRechnung format with 2 invoice lines
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithTwoLines("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with 2 invoice lines
        VerifyInvoiceLine(SalesInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatIncludesGTIN()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        GTIN: Code[14];
        Path: Text;
    begin
        // [SCENARIO] Exported XRechnung item identification contains the item's GTIN and GS1 scheme
        Initialize();
        GTIN := '4006381333931';

        // [GIVEN] A posted item invoice where the item has a GTIN
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SetItemGTIN(SalesInvoiceHeader, GTIN);

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Standard item identification contains the GTIN with scheme 0160
        Path := '/ubl:Invoice/cac:InvoiceLine/cac:Item/cac:StandardItemIdentification/cbc:ID';
        Assert.AreEqual(GTIN, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual('0160', GetAttributeByPathWithError(TempXMLBuffer, Path, 'schemeID'), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatOmitsBlankGTIN()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        Path: Text;
    begin
        // [SCENARIO] Exported XRechnung item identification omits a blank GTIN
        Initialize();

        // [GIVEN] A posted item invoice where the item has no GTIN
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Standard item identification does not exist
        Path := '/ubl:Invoice/cac:InvoiceLine/cac:Item/cac:StandardItemIdentification/cbc:ID';
        Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, Path), StrSubstNo(UnexpectedNodeErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatOmitsGTINForNonItemLine()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        Path: Text;
    begin
        // [SCENARIO] Exported XRechnung item identification omits GTIN for a non-item line
        Initialize();

        // [GIVEN] A posted invoice with a non-item line
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::"G/L Account", false));

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Standard item identification does not exist
        Path := '/ubl:Invoice/cac:InvoiceLine/cac:Item/cac:StandardItemIdentification/cbc:ID';
        Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, Path), StrSubstNo(UnexpectedNodeErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyLongItemNameIsNotTruncated()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        Path: Text;
    begin
        // [SCENARIO 13602] Exported XRechnung invoice contains the full item name (BT-153) of a line description with the maximum length
        Initialize();

        // [GIVEN] A posted sales invoice with an item line whose Description has the maximum length of random characters
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithLongDescription("Sales Document Type"::Invoice));
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.FindFirst();
        Assert.AreEqual(MaxStrLen(SalesInvoiceLine.Description), StrLen(SalesInvoiceLine.Description), 'The scenario requires a line description with the maximum length.');

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The item name contains the complete Description of the invoice line
        Path := '/ubl:Invoice/cac:InvoiceLine/cac:Item/cbc:Name';
        Assert.AreEqual(SalesInvoiceLine.Description, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyInvoiceLineWithLineDiscount();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 575895] Export posted sales invoice creates electronic document in XRechnung format with 2 invoice lines, one line has line discount
        Initialize();

        // [GIVEN] Create and Post Sales Invoice with line discount
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithTwoLinesLineDiscount("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with 2 invoice lines and one line has line discount
        VerifyInvoiceLineWithDiscount(SalesInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyPDFEmbeddedToXML()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Export posted sales invoice creates electronic document in XRechnung format with embedded PDF
        Initialize();

        // [GIVEN] Enable Embedding of PDF in export
        SetEdocumentServiceEmbedPDFInExport(true);

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] PDF is embedded in the XML
        VerifyInvoicePDFEmbeddedToXML(TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceUsesTriggeringServiceWithoutPDFEmbedding()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 8414] Export uses the E-Document Service that triggered the export, not the last matching service by format
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [GIVEN] The triggering XRechnung service has PDF embedding disabled
        SetEdocumentServiceEmbedPDFInExport(false);
        // [GIVEN] A second XRechnung service that sorts last has PDF embedding enabled
        CreateTrailingXRechnungService(true);

        // [WHEN] Export XRechnung Electronic Document using the triggering service.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);
        RemoveTrailingXRechnungServices();

        // [THEN] PDF is not embedded in the XML because the triggering service disables it
        VerifyInvoicePDFNotEmbeddedToXML(TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceUsesTriggeringServiceWithPDFEmbedding()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 8414] Export uses the E-Document Service that triggered the export, not the last matching service by format
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [GIVEN] The triggering XRechnung service has PDF embedding enabled
        SetEdocumentServiceEmbedPDFInExport(true);
        // [GIVEN] A second XRechnung service that sorts last has PDF embedding disabled
        CreateTrailingXRechnungService(false);

        // [WHEN] Export XRechnung Electronic Document using the triggering service.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);
        RemoveTrailingXRechnungServices();

        // [THEN] PDF is embedded in the XML because the triggering service enables it
        VerifyInvoicePDFEmbeddedToXML(TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceLegacyPathStillUsesFindLastLookup()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempRecordExportBuffer: Record "Record Export Buffer" temporary;
        TempXMLBuffer: Record "XML Buffer" temporary;
        LegacyExportXRechnungDocument: Codeunit "Export XRechnung Document";
        FileInStream: InStream;
    begin
        // [SCENARIO 8414] A legacy caller that does not provide a service through SetEDocumentService
        // keeps the original behaviour: the service is still resolved with the FindLast lookup.
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [GIVEN] The first service has PDF embedding disabled, a trailing service has it enabled
        SetEdocumentServiceEmbedPDFInExport(false);
        CreateTrailingXRechnungService(true);

        // [WHEN] The export is invoked directly, without providing a service
        TempRecordExportBuffer.RecordID := SalesInvoiceHeader.RecordId();
        TempRecordExportBuffer."Electronic Document Format" := Format("E-Document Format"::XRechnung);
        TempRecordExportBuffer.Insert();
        LegacyExportXRechnungDocument.ExportSalesInvoice(TempRecordExportBuffer);
        RemoveTrailingXRechnungServices();

        // [THEN] The FindLast lookup selected the trailing service, so its PDF embedding applies
        TempRecordExportBuffer."File Content".CreateInStream(FileInStream);
        TempXMLBuffer.LoadFromStream(FileInStream);
        VerifyInvoicePDFEmbeddedToXML(TempXMLBuffer);
    end;

    [Test]
    procedure OnAfterFindEDocumentServiceFiresWithProvidedService()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 8414] The obsolete OnAfterFindEDocumentService event still fires during the
        // deprecation window and carries the service provided through SetEDocumentService.
        Initialize();

        // [GIVEN] Create and Post Sales Invoice and a trailing XRechnung service
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        CreateTrailingXRechnungService(false);

        // [WHEN] Export through the format, which provides the triggering service
        LibraryEDocDE.ClearCapturedEDocumentService();
        BindSubscription(LibraryEDocDE);
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);
        RemoveTrailingXRechnungServices();

        // [THEN] The event fired and carried the triggering service, not the trailing one
        Assert.AreEqual(1, LibraryEDocDE.GetEDocumentServiceEventCount(), 'OnAfterFindEDocumentService should be raised once');
        Assert.AreEqual(EDocumentService.Code, LibraryEDocDE.GetCapturedEDocumentServiceCode(), 'Event should carry the triggering service');
    end;

    [Test]
    procedure OnAfterFindEDocumentServiceFiresOnLegacyPath()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempRecordExportBuffer: Record "Record Export Buffer" temporary;
        LegacyExportXRechnungDocument: Codeunit "Export XRechnung Document";
        TrailingServiceCode: Code[20];
    begin
        // [SCENARIO 8414] On the legacy path (no service provided) the event still fires and carries the
        // service resolved by the FindLast lookup, exactly as before.
        Initialize();

        // [GIVEN] Create and Post Sales Invoice and a trailing XRechnung service
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        TrailingServiceCode := CreateTrailingXRechnungService(false);

        // [WHEN] The export is invoked directly, without providing a service
        LibraryEDocDE.ClearCapturedEDocumentService();
        BindSubscription(LibraryEDocDE);
        TempRecordExportBuffer.RecordID := SalesInvoiceHeader.RecordId();
        TempRecordExportBuffer."Electronic Document Format" := Format("E-Document Format"::XRechnung);
        TempRecordExportBuffer.Insert();
        LegacyExportXRechnungDocument.ExportSalesInvoice(TempRecordExportBuffer);
        UnbindSubscription(LibraryEDocDE);
        RemoveTrailingXRechnungServices();

        // [THEN] The event fired and carried the service found by FindLast
        Assert.AreEqual(1, LibraryEDocDE.GetEDocumentServiceEventCount(), 'OnAfterFindEDocumentService should be raised once');
        Assert.AreEqual(TrailingServiceCode, LibraryEDocDE.GetCapturedEDocumentServiceCode(), 'Event should carry the service resolved by FindLast');
    end;

    [Test]
    procedure ReusedInstanceResetsProvidedServiceBetweenExports()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempFirstRunExportBuffer: Record "Record Export Buffer" temporary;
        TempSecondRunExportBuffer: Record "Record Export Buffer" temporary;
        ReusedExportXRechnungDocument: Codeunit "Export XRechnung Document";
        TrailingServiceCode: Code[20];
    begin
        // [SCENARIO 8414] A reused Export XRechnung Document instance must not carry the service provided for
        // an earlier export into a later export that provides none: the per-instance state is reset after each
        // run, so a second export without a provided service falls back to the legacy FindLast lookup.
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [GIVEN] A trailing XRechnung service that sorts after the triggering service, which FindLast would resolve
        TrailingServiceCode := CreateTrailingXRechnungService(false);

        // [GIVEN] A first export on this instance provides the triggering service through SetEDocumentService
        TempFirstRunExportBuffer.RecordID := SalesInvoiceHeader.RecordId();
        TempFirstRunExportBuffer."Electronic Document Format" := Format("E-Document Format"::XRechnung);
        TempFirstRunExportBuffer.Insert();
        ReusedExportXRechnungDocument.SetEDocumentService(EDocumentService);
        ReusedExportXRechnungDocument.Run(TempFirstRunExportBuffer);

        // [WHEN] The same instance runs a second export without providing a service
        LibraryEDocDE.ClearCapturedEDocumentService();
        BindSubscription(LibraryEDocDE);
        TempSecondRunExportBuffer.RecordID := SalesInvoiceHeader.RecordId();
        TempSecondRunExportBuffer."Electronic Document Format" := Format("E-Document Format"::XRechnung);
        TempSecondRunExportBuffer.Insert();
        ReusedExportXRechnungDocument.Run(TempSecondRunExportBuffer);
        UnbindSubscription(LibraryEDocDE);
        RemoveTrailingXRechnungServices();

        // [THEN] The second run fell back to the FindLast lookup (trailing service), not the stale service
        // provided for the first export
        Assert.AreEqual(TrailingServiceCode, LibraryEDocDE.GetCapturedEDocumentServiceCode(), 'Reused instance must reset the provided service so the second export falls back to FindLast');
        Assert.AreNotEqual(EDocumentService.Code, LibraryEDocDE.GetCapturedEDocumentServiceCode(), 'Reused instance must not carry the previous triggering service into a later export');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifySellerAddressFromRespCenter();
    var
        ResponsibilityCenter: Record "Responsibility Center";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Export posted sales invoice creates electronic document in XRechnung format with seller info from responsibility center
        Initialize();

        // [GIVEN] Responsibility Center
        CreateResponsibilityCenter(ResponsibilityCenter);

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithRespCenter("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, ResponsibilityCenter.Code));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with company data as accounting supplier party
        VerifyAccountingSupplierParty(TempXMLBuffer, '/ubl:Invoice/cac:AccountingSupplierParty/cac:Party', ResponsibilityCenter);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyVATEXCodeAndExemptionReason();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        InvoiceTaxCategoryTok: Label '/ubl:Invoice/cac:TaxTotal/cac:TaxSubtotal/cac:TaxCategory', Locked = true;
        Path: Text;
    begin
        // [SCENARIO] Export posted sales invoice creates electronic document in XRechnung format with VATEX code and exemption reason from VAT Clause
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [GIVEN] VAT Clause with VATEX Code 'VATEX-EU-O' and Description 'Not subject to VAT' linked to the VAT Posting Setup
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.FindFirst();
        CreateVATClauseWithVATEXCode(SalesInvoiceLine."VAT Bus. Posting Group", SalesInvoiceLine."VAT Prod. Posting Group");

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] TaxExemptionReasonCode and TaxExemptionReason are exported with correct values
        Path := InvoiceTaxCategoryTok + '/cbc:TaxExemptionReasonCode';
        Assert.AreEqual('VATEX-EU-O', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := InvoiceTaxCategoryTok + '/cbc:TaxExemptionReason';
        Assert.AreEqual('Not subject to VAT', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure CheckSalesInvoiceInXRechnungFormatPartialShipToAddressFails()
    var
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO 9815] A partially filled deliver-to address must still be complete
        Initialize();

        // [GIVEN] Sales Invoice where only "Ship-to City" is filled
        SalesHeader.Get("Sales Document Type"::Invoice, CreateSalesDocumentWithLine("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        ClearShipToAddress(SalesHeader);
        SalesHeader."Ship-to City" := LibraryUtility.GenerateGUID();
        SalesHeader.Modify(false);

        // [WHEN] Check the Sales Invoice for XRechnung
        asserterror CheckSalesHeader(SalesHeader);

        // [THEN] "Ship-to Address" must have a value
        Assert.ExpectedTestFieldError(SalesHeader.FieldCaption("Ship-to Address"), '');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatWithShipmentDateOnlyOmitsDeliveryLocation()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 9815] A delivery with only a delivery date exports no empty DeliveryLocation
        Initialize();

        // [GIVEN] Posted Sales Invoice with "Shipment Date", without ship-to address and delivery GLN
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceHeader.TestField("Shipment Date");
        ClearShipToAddress(SalesInvoiceHeader);
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Delivery holds the ActualDeliveryDate and no DeliveryLocation
        Assert.AreEqual(
            FormatDate(SalesInvoiceHeader."Shipment Date"), GetNodeByPathWithError(TempXMLBuffer, InvoiceDeliveryTok + '/cbc:ActualDeliveryDate'),
            StrSubstNo(IncorrectValueErr, InvoiceDeliveryTok + '/cbc:ActualDeliveryDate'));
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceDeliveryTok + '/cac:DeliveryLocation');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatWithShipToCityOnlyOmitsEmptyAddressFields()
    var
        CompanyInfo: Record "Company Information";
        CountryRegion: Record "Country/Region";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 9815] A partially filled deliver-to address exports no empty StreetName or PostalZone
        Initialize();

        // [GIVEN] Posted Sales Invoice where only "Ship-to City" is filled
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        ClearShipToAddress(SalesInvoiceHeader);
        SalesInvoiceHeader."Ship-to City" := LibraryUtility.GenerateGUID();
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Address holds the CityName and the company country, and no empty StreetName or PostalZone
        Assert.AreEqual(
            SalesInvoiceHeader."Ship-to City", GetNodeByPathWithError(TempXMLBuffer, InvoiceDeliveryAddressTok + '/cbc:CityName'),
            StrSubstNo(IncorrectValueErr, InvoiceDeliveryAddressTok + '/cbc:CityName'));
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceDeliveryAddressTok + '/cbc:StreetName');
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceDeliveryAddressTok + '/cbc:PostalZone');
        CompanyInfo.Get();
        CountryRegion.Get(CompanyInfo."Country/Region Code");
        Assert.AreEqual(
            CountryRegion."ISO Code", GetNodeByPathWithError(TempXMLBuffer, InvoiceDeliveryAddressTok + '/cac:Country/cbc:IdentificationCode'),
            StrSubstNo(IncorrectValueErr, InvoiceDeliveryAddressTok + '/cac:Country/cbc:IdentificationCode'));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatAnyShipToFieldExportsDeliveryAddress()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ShipToFieldNo: Integer;
    begin
        // [SCENARIO 9815] Each ship-to address field on its own makes the delivery Address exported
        Initialize();

        // [GIVEN] Posted Sales Invoice without "Shipment Date", for a customer that does not use GLN
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceHeader."Shipment Date" := 0D;
        SalesInvoiceHeader.Modify(false);

        foreach ShipToFieldNo in GetShipToAddressFieldNos() do begin
            // [GIVEN] Only one ship-to address field is filled
            SetSingleShipToAddressField(SalesInvoiceHeader, ShipToFieldNo);

            // [WHEN] Export XRechnung Electronic Document
            TempXMLBuffer.Reset();
            TempXMLBuffer.DeleteAll();
            ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

            // [THEN] DeliveryLocation holds an Address without empty elements
            Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, InvoiceDeliveryAddressTok), StrSubstNo(IncorrectValueErr, InvoiceDeliveryAddressTok));
            VerifyNoEmptyDeliveryAddressElement(TempXMLBuffer);
        end;
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyDeliveryCountrySubentity()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 9815] The deliver-to country subdivision (BT-79) is exported from "Ship-to County"
        Initialize();

        // [GIVEN] Posted Sales Invoice with a ship-to address and a "Ship-to County"
        ResetPostingNoSeriesDateUsage();
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceHeader."Ship-to County" := LibraryUtility.GenerateGUID();
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The delivery Address holds the county in CountrySubentity
        Assert.AreEqual(
            SalesInvoiceHeader."Ship-to County", GetNodeByPathWithError(TempXMLBuffer, InvoiceDeliveryAddressTok + '/cbc:CountrySubentity'),
            StrSubstNo(IncorrectValueErr, InvoiceDeliveryAddressTok + '/cbc:CountrySubentity'));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatWithShipmentDateTodayExportsActualDeliveryDate()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 9815] A shipment on the current date is exported as the actual delivery date (BT-72)
        Initialize();

        // [GIVEN] Posted Sales Invoice with "Shipment Date" = today
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceHeader."Shipment Date" := Today();
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ActualDeliveryDate = today
        Assert.AreEqual(
            FormatDate(Today()), GetNodeByPathWithError(TempXMLBuffer, InvoiceDeliveryTok + '/cbc:ActualDeliveryDate'),
            StrSubstNo(IncorrectValueErr, InvoiceDeliveryTok + '/cbc:ActualDeliveryDate'));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatWithShipmentDateWorkDateExportsActualDeliveryDate()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 9815] A shipment on the work date is exported as the actual delivery date (BT-72)
        Initialize();

        // [GIVEN] Posted Sales Invoice with "Shipment Date" = work date
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceHeader."Shipment Date" := WorkDate();
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] ActualDeliveryDate = work date
        Assert.AreEqual(
            FormatDate(WorkDate()), GetNodeByPathWithError(TempXMLBuffer, InvoiceDeliveryTok + '/cbc:ActualDeliveryDate'),
            StrSubstNo(IncorrectValueErr, InvoiceDeliveryTok + '/cbc:ActualDeliveryDate'));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatWithDueDateTodayExportsDueDate()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] A due date on the current date is exported as the payment due date (BT-9)
        Initialize();

        // [GIVEN] Posted Sales Invoice with "Due Date" = today
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceHeader."Due Date" := Today();
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] DueDate = today
        Assert.AreEqual(FormatDate(Today()), GetNodeByPathWithError(TempXMLBuffer, InvoiceDueDateTok), StrSubstNo(IncorrectValueErr, InvoiceDueDateTok));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatWithDueDateWorkDateExportsDueDate()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] A due date on the work date is exported as the payment due date (BT-9)
        Initialize();

        // [GIVEN] Posted Sales Invoice with "Due Date" = work date
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceHeader."Due Date" := WorkDate();
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] DueDate = work date
        Assert.AreEqual(FormatDate(WorkDate()), GetNodeByPathWithError(TempXMLBuffer, InvoiceDueDateTok), StrSubstNo(IncorrectValueErr, InvoiceDueDateTok));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatWithoutDueDateOmitsDueDate()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] An empty due date is not exported as a payment due date (BT-9)
        Initialize();

        // [GIVEN] Posted Sales Invoice without a "Due Date"
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceHeader."Due Date" := 0D;
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] No DueDate is exported, and the invoice type code is still exported
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceDueDateTok);
        Assert.AreEqual('380', GetNodeByPathWithError(TempXMLBuffer, '/ubl:Invoice/cbc:InvoiceTypeCode'), StrSubstNo(IncorrectValueErr, '/ubl:Invoice/cbc:InvoiceTypeCode'));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyDeliveryPartyName()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 13179] The deliver-to party name (BT-70) is exported from "Ship-to Name", after the DeliveryLocation
        Initialize();

        // [GIVEN] Posted Sales Invoice with a ship-to address and a "Ship-to Name" that differs from the Sell-to name
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceHeader.TestField("Ship-to Address");
        SalesInvoiceHeader."Ship-to Name" := LibraryUtility.GenerateGUID();
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] DeliveryParty/PartyName/Name = "Ship-to Name", and DeliveryParty follows DeliveryLocation
        Assert.AreEqual(
            SalesInvoiceHeader."Ship-to Name", GetNodeByPathWithError(TempXMLBuffer, InvoiceDeliveryTok + DeliveryPartyNamePathTok),
            StrSubstNo(IncorrectValueErr, InvoiceDeliveryTok + DeliveryPartyNamePathTok));
        VerifyDeliveryPartyFollowsDeliveryLocation(TempXMLBuffer, InvoiceDeliveryTok);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatWithBlankShipToNameOmitsDeliveryParty()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 13179] A blank "Ship-to Name" exports no DeliveryParty, the delivery address is still exported
        Initialize();

        // [GIVEN] Posted Sales Invoice with a ship-to address and a blank "Ship-to Name"
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceHeader.TestField("Ship-to Address");
        SalesInvoiceHeader."Ship-to Name" := '';
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Delivery holds the DeliveryLocation and no DeliveryParty
        Assert.AreEqual(
            SalesInvoiceHeader."Ship-to Address", GetNodeByPathWithError(TempXMLBuffer, InvoiceDeliveryAddressTok + '/cbc:StreetName'),
            StrSubstNo(IncorrectValueErr, InvoiceDeliveryAddressTok + '/cbc:StreetName'));
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceDeliveryTok + '/cac:DeliveryParty');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatWithShipToNameOnlyExportsDeliveryParty()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 13179] A "Ship-to Name" on its own is content of the delivery information (BG-13)
        Initialize();

        // [GIVEN] Posted Sales Invoice with only "Ship-to Name" filled: no ship-to address, no "Shipment Date", for a customer that does not use GLN
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        ClearShipToAddress(SalesInvoiceHeader);
        SalesInvoiceHeader."Ship-to Name" := LibraryUtility.GenerateGUID();
        SalesInvoiceHeader."Shipment Date" := 0D;
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Delivery holds the DeliveryParty name, and neither an ActualDeliveryDate nor a DeliveryLocation
        Assert.AreEqual(
            SalesInvoiceHeader."Ship-to Name", GetNodeByPathWithError(TempXMLBuffer, InvoiceDeliveryTok + DeliveryPartyNamePathTok),
            StrSubstNo(IncorrectValueErr, InvoiceDeliveryTok + DeliveryPartyNamePathTok));
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceDeliveryTok + '/cbc:ActualDeliveryDate');
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceDeliveryTok + '/cac:DeliveryLocation');
    end;

    [Test]
    procedure ExportInvoiceFromShipmentsWithDifferentShipmentDatesExportsLineInvoicePeriodPerShipment()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        FirstShipmentDate: Date;
        SecondShipmentDate: Date;
        Path: Text;
    begin
        // [SCENARIO 661589] An invoice consolidating two partial shipments of one order line exports each shipment's date as the line invoice period (BG-26)
        Initialize();

        // [GIVEN] Sales order line shipped partially on date D1 and the rest on date D2 after changing its "Shipment Date"
        // [GIVEN] Posted sales invoice created with Get Shipment Lines from both shipments
        FirstShipmentDate := WorkDate();
        SecondShipmentDate := CalcDate('<+5D>', WorkDate());
        SalesInvoiceHeader.Get(CreateAndPostInvoiceFromTwoShipmentsWithDifferentShipmentDates(FirstShipmentDate, SecondShipmentDate));

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The first invoice line has invoice period D1 and the second invoice line has invoice period D2
        Path := InvoiceLineTok + '/cac:InvoicePeriod/cbc:StartDate';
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

        // [WHEN] Export XRechnung Electronic Document
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] No invoice line period is exported from the unrelated sales shipment
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceLineTok + '/cac:InvoicePeriod');
    end;

    #endregion

    #region ServiceInvoice
    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatVerifyHeaderData();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in XRechnung format with header data from the document
        Initialize();

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created
        VerifyHeaderData(ServiceInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatVerifyBuyerReferenceAsCustomerReference();
    var
        Customer: Record Customer;
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in XRechnung format with customer reference
        Initialize();

        // [GIVEN] Create and Post Service Invoice with Customer X, E-invoice routing no. = XY
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with buyer reference XY
        Customer.Get(ServiceInvoiceHeader."Customer No.");
        VerifyBuyerReference(Customer."E-Invoice Routing No.", TempXMLBuffer, '/ubl:Invoice');
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatVerifyBuyerReferenceAsYourReference();
    var
        ServiceHeader: Record "Service Header";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in XRechnung format with your reference from the document
        Initialize();

        // [GIVEN] Create and Post Service Invoice for customer without routing no.
        CreateServiceHeader(ServiceHeader, CreateCustomerWithoutRoutingNo());
        CreateServiceLine(ServiceHeader);
        ServiceInvoiceHeader.Get(PostServiceDocument(ServiceHeader));

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with buyer reference XX
        VerifyBuyerReference(ServiceInvoiceHeader."Your Reference", TempXMLBuffer, '/ubl:Invoice');
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatMandateBuyerReferenceAsYourReference();
    var
        ServiceHeader: Record "Service Header";
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Mandate buyer reference as your reference when releasing service invoice for XRechnung format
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
    procedure ExportPostedServiceInvoiceInXRechnungFormatVerifyAccountingSupplierParty();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in XRechnung format with company data as accounting supplier party
        Initialize();

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with company data as accounting supplier party
        VerifyAccountingSupplierParty(TempXMLBuffer, '/ubl:Invoice/cac:AccountingSupplierParty/cac:Party');
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatVerifyAccountingCustomerParty();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in XRechnung format with customer data as accounting customer party
        Initialize();

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with customer data as accounting customer party
        VerifyAccountingCustomerParty(ServiceInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatVerifyPaymentMeans();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in XRechnung format with bank information as payment means
        Initialize();

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with bank information as payment means
        VerifyPaymentMeans(TempXMLBuffer, '/ubl:Invoice/cac:PaymentMeans');
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatPassesServiceHeaderToPaymentMeansEvent();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] OnInsertPaymentMeansOnBeforeAddToRoot carries the posted service invoice, not the sales invoice header it is transferred to for the export
        Initialize();

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export XRechnung Electronic Document.
        BindSubscription(LibraryEDocDE);
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);

        // [THEN] The payment means event carried the posted service invoice
        Assert.AreEqual(ServiceInvoiceHeader.RecordId(), LibraryEDocDE.GetCapturedPaymentMeansHeaderRecordId(), 'The payment means event should carry the posted service invoice');
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatVerifyDirectDebitPaymentMeans();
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

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] Payment means contains the mandate reference (BT-89) and customer account as payer (BT-91), but no payee account (BR-DE-25-b)
        VerifyDirectDebitPaymentMeans(TempXMLBuffer, '/ubl:Invoice/cac:PaymentMeans', SEPADirectDebitMandate.ID, CustomerBankAccount.IBAN);

        // [THEN] Supplier party contains the bank assigned creditor identifier (BT-90)
        VerifyDirectDebitCreditorNo(TempXMLBuffer, '/ubl:Invoice/cac:AccountingSupplierParty/cac:Party', BankAccount."Creditor No.");
    end;

    [Test]
    procedure ExportPostedSalesInvoiceWithMandateWithoutPaymentMeansCodeInXRechnungFormatExportsDirectDebit();
    var
        SEPADirectDebitMandate: Record "SEPA Direct Debit Mandate";
        CustomerBankAccount: Record "Customer Bank Account";
        BankAccount: Record "Bank Account";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        CompanyBankAccountCode: Code[20];
    begin
        // [SCENARIO 662506] Posted sales invoice with a direct debit mandate and no payment means code on the payment method is exported as SEPA direct debit
        Initialize();

        // [GIVEN] Posted Sales Invoice with a Payment Method without Payment Means Code, a Direct Debit Mandate, and a company Bank Account with a Creditor No.
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithDirectDebit(LibraryEDocDE.CreatePaymentMethodWithMeansCode(''), SEPADirectDebitMandate, CustomerBankAccount, CompanyBankAccountCode));
        BankAccount.Get(CompanyBankAccountCode);

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Payment means code is 59 with the mandate reference (BT-89) and customer account as payer (BT-91)
        VerifyDirectDebitPaymentMeans(TempXMLBuffer, '/ubl:Invoice/cac:PaymentMeans', SEPADirectDebitMandate.ID, CustomerBankAccount.IBAN);

        // [THEN] Supplier party contains the bank assigned creditor identifier (BT-90)
        VerifyDirectDebitCreditorNo(TempXMLBuffer, '/ubl:Invoice/cac:AccountingSupplierParty/cac:Party', BankAccount."Creditor No.");
    end;

    [Test]
    procedure ExportPostedServiceInvoiceWithMandateWithoutPaymentMeansCodeInXRechnungFormatExportsDirectDebit();
    var
        SEPADirectDebitMandate: Record "SEPA Direct Debit Mandate";
        CustomerBankAccount: Record "Customer Bank Account";
        BankAccount: Record "Bank Account";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        CompanyBankAccountCode: Code[20];
    begin
        // [SCENARIO 662506] Posted service invoice with a direct debit mandate and no payment means code on the payment method is exported as SEPA direct debit
        Initialize();

        // [GIVEN] Posted Service Invoice with a Payment Method without Payment Means Code, a Direct Debit Mandate, and a company Bank Account with a Creditor No.
        ServiceInvoiceHeader.Get(CreateAndPostServiceInvoiceWithDirectDebit(LibraryEDocDE.CreatePaymentMethodWithMeansCode(''), SEPADirectDebitMandate, CustomerBankAccount, CompanyBankAccountCode));
        BankAccount.Get(CompanyBankAccountCode);

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] Payment means code is 59 with the mandate reference (BT-89) and customer account as payer (BT-91)
        VerifyDirectDebitPaymentMeans(TempXMLBuffer, '/ubl:Invoice/cac:PaymentMeans', SEPADirectDebitMandate.ID, CustomerBankAccount.IBAN);

        // [THEN] Supplier party contains the bank assigned creditor identifier (BT-90)
        VerifyDirectDebitCreditorNo(TempXMLBuffer, '/ubl:Invoice/cac:AccountingSupplierParty/cac:Party', BankAccount."Creditor No.");
    end;

    [Test]
    procedure ExportPostedSalesInvoiceWithMandateAndCreditTransferCodeInXRechnungFormatKeepsCreditTransfer();
    var
        SEPADirectDebitMandate: Record "SEPA Direct Debit Mandate";
        CustomerBankAccount: Record "Customer Bank Account";
        BankAccount: Record "Bank Account";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        CompanyBankAccountCode: Code[20];
    begin
        // [SCENARIO 662506] A payment means code configured on the payment method wins over the direct debit mandate fallback
        Initialize();

        // [GIVEN] Posted Sales Invoice with a Payment Method with Payment Means Code 58 and a Direct Debit Mandate
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithDirectDebit(LibraryEDocDE.CreatePaymentMethodWithMeansCode('58'), SEPADirectDebitMandate, CustomerBankAccount, CompanyBankAccountCode));
        BankAccount.Get(CompanyBankAccountCode);

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Payment means code is 58 with the company account as payee and without mandate data
        VerifyPaymentMeans(TempXMLBuffer, '/ubl:Invoice/cac:PaymentMeans', BankAccount.IBAN, '');
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, '/ubl:Invoice/cac:PaymentMeans/cac:PaymentMandate'), 'PaymentMandate must not be exported for credit transfer.');

        // [THEN] Supplier party does not contain the creditor identifier (BT-90)
        Assert.IsFalse(NodeValueExists(TempXMLBuffer, '/ubl:Invoice/cac:AccountingSupplierParty/cac:Party/cac:PartyIdentification/cbc:ID', BankAccount."Creditor No."), 'The creditor identifier must not be exported for credit transfer.');
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatVerifyPaymentTerms();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in XRechnung format with payment terms
        Initialize();

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with payment terms
        VerifyPaymentTerms(ServiceInvoiceHeader."Payment Terms Code", TempXMLBuffer, '/ubl:Invoice/cac:PaymentTerms');
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatVerifyTaxTotal();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in XRechnung format with different tax totals
        Initialize();

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with different tax totals
        VerifyTaxTotals(ServiceInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatVerifyLegalMonetaryTotal();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in XRechnung format with document totals
        Initialize();

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with document totals
        VerifyLegalMonetaryTotal(ServiceInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatVerifyInvoiceLine();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in XRechnung format with 2 invoice lines
        Initialize();

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocumentWithTwoLines());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with 2 invoice lines
        VerifyServiceInvoiceLine(ServiceInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatVerifyPDFEmbeddedToXML()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in XRechnung format with embedded PDF
        Initialize();

        // [GIVEN] Enable Embedding of PDF in export
        SetEdocumentServiceEmbedPDFInExport(true);

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] PDF is embedded in the XML
        VerifyInvoicePDFEmbeddedToXML(TempXMLBuffer);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure ExportPostedServiceInvoiceInXRechnungFormatVerifySellerAddressFromRespCenter();
    var
        ResponsibilityCenter: Record "Responsibility Center";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service invoice creates electronic document in XRechnung format with seller info from responsibility center
        Initialize();

        // [GIVEN] Responsibility Center
        CreateResponsibilityCenter(ResponsibilityCenter);

        // [GIVEN] Create and Post Service Invoice.
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocumentWithRespCenter(ResponsibilityCenter.Code));

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with company data as accounting supplier party
        VerifyAccountingSupplierParty(TempXMLBuffer, '/ubl:Invoice/cac:AccountingSupplierParty/cac:Party', ResponsibilityCenter);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatVerifyDocumentAttachments();
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        CSVText1: Text;
        CSVText2: Text;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO] Export posted service invoice creates electronic document in XRechnung format with document attachments embedded
        Initialize();

        // [GIVEN] Create and Post Service Invoice
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [GIVEN] Create two CSV document attachments
        CSVText1 := CreateCSVDocumentAttachment(ServiceInvoiceHeader, 'attachment.csv');
        CSVText2 := CreateCSVDocumentAttachment(ServiceInvoiceHeader, 'document.csv');

        // [WHEN] Export XRechnung Electronic Document
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document contains 2 AdditionalDocumentReference nodes
        VerifyCSVAttachments(TempXMLBuffer, 'attachment.csv', CSVText1, 'document.csv', CSVText2);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatWithoutShipToAddressOmitsDelivery()
    var
        ServiceHeader: Record "Service Header";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 9815] A service invoice without a deliver-to address is released, posted and exported without Delivery
        Initialize();

        // [GIVEN] Service Invoice without ship-to address, for a customer that does not use GLN
        ServiceHeader.Get(ServiceHeader."Document Type"::Invoice, CreateServiceDocumentWithLine());
        ClearShipToAddress(ServiceHeader);
        ServiceHeader.Modify(false);

        // [WHEN] Check the Service Invoice for release, post it and export XRechnung Electronic Document
        CheckServiceHeader(ServiceHeader);
        ResetPostingNoSeriesDateUsage();
        ServiceInvoiceHeader.Get(PostServiceDocument(ServiceHeader));
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] No Delivery is exported, the rest of the document is
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceDeliveryTok);
        VerifyHeaderData(ServiceInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatOmitsActualDeliveryDate()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 9815] A service document has no shipment date, so no actual delivery date (BT-72) is exported
        Initialize();

        // [GIVEN] Posted Service Invoice with a ship-to address
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export XRechnung Electronic Document
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] The delivery address is exported without an ActualDeliveryDate
        Assert.AreEqual(
            ServiceInvoiceHeader."Ship-to Address", GetNodeByPathWithError(TempXMLBuffer, InvoiceDeliveryAddressTok + '/cbc:StreetName'),
            StrSubstNo(IncorrectValueErr, InvoiceDeliveryAddressTok + '/cbc:StreetName'));
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceDeliveryTok + '/cbc:ActualDeliveryDate');
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatVerifyDeliveryPartyName()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 13179] The deliver-to party name (BT-70) of a service invoice is exported from its "Ship-to Name"
        Initialize();

        // [GIVEN] Posted Service Invoice with a ship-to address and a "Ship-to Name" that differs from the customer name
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());
        ServiceInvoiceHeader.TestField("Ship-to Address");
        ServiceInvoiceHeader."Ship-to Name" := LibraryUtility.GenerateGUID();
        ServiceInvoiceHeader.Modify(false);

        // [WHEN] Export XRechnung Electronic Document
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] DeliveryParty/PartyName/Name = "Ship-to Name", and DeliveryParty follows DeliveryLocation
        Assert.AreEqual(
            ServiceInvoiceHeader."Ship-to Name", GetNodeByPathWithError(TempXMLBuffer, InvoiceDeliveryTok + DeliveryPartyNamePathTok),
            StrSubstNo(IncorrectValueErr, InvoiceDeliveryTok + DeliveryPartyNamePathTok));
        VerifyDeliveryPartyFollowsDeliveryLocation(TempXMLBuffer, InvoiceDeliveryTok);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatWithBlankShipToNameOmitsDeliveryParty()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 13179] A blank "Ship-to Name" on a service invoice exports no DeliveryParty, the delivery address is still exported
        Initialize();

        // [GIVEN] Posted Service Invoice with a ship-to address and a blank "Ship-to Name"
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());
        ServiceInvoiceHeader.TestField("Ship-to Address");
        ServiceInvoiceHeader."Ship-to Name" := '';
        ServiceInvoiceHeader.Modify(false);

        // [WHEN] Export XRechnung Electronic Document
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] Delivery holds the DeliveryLocation and no DeliveryParty
        Assert.AreEqual(
            ServiceInvoiceHeader."Ship-to Address", GetNodeByPathWithError(TempXMLBuffer, InvoiceDeliveryAddressTok + '/cbc:StreetName'),
            StrSubstNo(IncorrectValueErr, InvoiceDeliveryAddressTok + '/cbc:StreetName'));
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceDeliveryTok + '/cac:DeliveryParty');
    end;

    #endregion

    #region SalesCreditMemo
    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyHeaderData();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales cr. memo creates electronic document in XRechnung format with header data from the document
        Initialize();

        // [GIVEN] Create and Post sales cr. memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created
        VerifyHeaderData(SalesCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoUsesTriggeringServiceWithPDFEmbedding()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 8414] On the non-invoice Sales Cr.Memo path the export also uses the E-Document Service
        // that triggered the export, not the last matching service by format.
        Initialize();

        // [GIVEN] Create and Post Sales Credit Memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [GIVEN] The triggering XRechnung service has PDF embedding enabled
        SetEdocumentServiceEmbedPDFInExport(true);
        // [GIVEN] A second XRechnung service that sorts last has PDF embedding disabled
        CreateTrailingXRechnungService(false);

        // [WHEN] Export XRechnung Electronic Document using the triggering service.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);
        RemoveTrailingXRechnungServices();

        // [THEN] PDF is embedded in the XML because the triggering service enables it, not the trailing one
        VerifyCrMemoPDFEmbeddedToXML(TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatIncludesGTIN()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        GTIN: Code[14];
        Path: Text;
    begin
        // [SCENARIO] Exported XRechnung credit-memo item identification contains the item's GTIN and GS1 scheme
        Initialize();
        GTIN := '4006381333931';

        // [GIVEN] A posted item credit memo where the item has a GTIN
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));
        SetItemGTIN(SalesCrMemoHeader, GTIN);

        // [WHEN] Export XRechnung Electronic Document
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Standard item identification contains the GTIN with scheme 0160
        Path := '/ns0:CreditNote/cac:CreditNoteLine/cac:Item/cac:StandardItemIdentification/cbc:ID';
        Assert.AreEqual(GTIN, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual('0160', GetAttributeByPathWithError(TempXMLBuffer, Path, 'schemeID'), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatOmitsBlankGTIN()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        Path: Text;
    begin
        // [SCENARIO] Exported XRechnung credit-memo item identification omits a blank GTIN
        Initialize();

        // [GIVEN] A posted item credit memo where the item has no GTIN
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Standard item identification does not exist
        Path := '/ns0:CreditNote/cac:CreditNoteLine/cac:Item/cac:StandardItemIdentification/cbc:ID';
        Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, Path), StrSubstNo(UnexpectedNodeErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatOmitsGTINForNonItemLine()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        Path: Text;
    begin
        // [SCENARIO] Exported XRechnung credit-memo item identification omits GTIN for a non-item line
        Initialize();

        // [GIVEN] A posted credit memo with a non-item line
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::"G/L Account", false));

        // [WHEN] Export XRechnung Electronic Document
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Standard item identification does not exist
        Path := '/ns0:CreditNote/cac:CreditNoteLine/cac:Item/cac:StandardItemIdentification/cbc:ID';
        Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, Path), StrSubstNo(UnexpectedNodeErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyLongItemNameIsNotTruncated()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        Path: Text;
    begin
        // [SCENARIO 13602] Exported XRechnung credit memo contains the full item name (BT-153) of a line description with the maximum length
        Initialize();

        // [GIVEN] A posted sales credit memo with an item line whose Description has the maximum length of random characters
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithLongDescription("Sales Document Type"::"Credit Memo"));
        SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesCrMemoLine.FindFirst();
        Assert.AreEqual(MaxStrLen(SalesCrMemoLine.Description), StrLen(SalesCrMemoLine.Description), 'The scenario requires a line description with the maximum length.');

        // [WHEN] Export XRechnung Electronic Document
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The item name contains the complete Description of the credit memo line
        Path := '/ns0:CreditNote/cac:CreditNoteLine/cac:Item/cbc:Name';
        Assert.AreEqual(SalesCrMemoLine.Description, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyBuyerReferenceAsCustomerReference();
    var
        Customer: Record Customer;
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales cr. memo creates electronic document in XRechnung format with customer reference
        Initialize();

        // [GIVEN] Create and Post sales cr. memo with Customer X, E-invoice routing no. = XY
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with buyer reference XY
        Customer.Get(SalesCrMemoHeader."Bill-to Customer No.");
        VerifyBuyerReference(Customer."E-Invoice Routing No.", TempXMLBuffer, '/ns0:CreditNote');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyBuyerReferenceAsYourReference();
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales cr. memo creates electronic document in XRechnung format with your reference from the document
        Initialize();

        // [GIVEN] Create and Post sales cr. memo for customer without routing no.
        CreateSalesHeader(SalesHeader, "Sales Document Type"::"Credit Memo", CreateCustomerWithoutRoutingNo());
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        SalesCrMemoHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with buyer reference XX
        VerifyBuyerReference(SalesCrMemoHeader."Your Reference", TempXMLBuffer, '/ns0:CreditNote');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatMandateBuyerReferenceAsYourReference();
    var
        SalesHeader: Record "Sales Header";
    begin
        // Mandate buyer reference as your reference when releasing sales credit memo for XRechnung format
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
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyAccountingSupplierParty();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales cr. memo creates electronic document in XRechnung format with company data as accounting supplier party
        Initialize();

        // [GIVEN] Create and Post sales cr. memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with company data as accounting supplier party
        VerifyAccountingSupplierParty(TempXMLBuffer, '/ns0:CreditNote/cac:AccountingSupplierParty/cac:Party');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyAccountingCustomerParty();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales cr. memo creates electronic document in XRechnung format with customer data as accounting customer party
        Initialize();

        // [GIVEN] Create and Post sales cr. memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with customer data as accounting customer party
        VerifyAccountingCustomerParty(SalesCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyPaymentMeans();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales cr. memo creates electronic document in XRechnung format with bank informarion as payment means
        Initialize();

        // [GIVEN] Create and Post sales cr. memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with bank informarion as payment means
        VerifyPaymentMeans(TempXMLBuffer, '/ns0:CreditNote/cac:PaymentMeans', CompanyInformation.IBAN, CompanyInformation."SWIFT Code");
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyBankAccountPaymentMeans();
    var
        BankAccount: Record "Bank Account";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        BankAccountIBAN: Text[50];
        BankAccountSWIFT: Text[20];
    begin
        // [SCENARIO 496414] Export posted sales cr. memo uses Bank Account IBAN and SWIFT Code when Company Bank Account Code is specified
        Initialize();

        // [GIVEN] Create Bank Account with specific IBAN and SWIFT Code
        BankAccountIBAN := LibraryUtility.GenerateMOD97CompliantCode();
        BankAccountSWIFT := LibraryUtility.GenerateGUID();
        LibraryERM.CreateBankAccount(BankAccount);
        BankAccount.IBAN := BankAccountIBAN;
        BankAccount."SWIFT Code" := BankAccountSWIFT;
        BankAccount.Modify(true);

        // [GIVEN] Create and Post sales cr. memo with Bank Account Code
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithBankAccount("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, BankAccount."No."));

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document uses Bank Account IBAN and SWIFT Code
        VerifyPaymentMeans(TempXMLBuffer, '/ns0:CreditNote/cac:PaymentMeans', BankAccountIBAN, BankAccountSWIFT);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyPaymentTerms();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales cr. memo creates electronic document in XRechnung format with payment terms
        Initialize();

        // [GIVEN] Create and Post sales cr. memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with payment terms
        VerifyPaymentTerms(SalesCrMemoHeader."Payment Terms Code", TempXMLBuffer, '/ns0:CreditNote/cac:PaymentTerms');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyTaxTotal();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales cr. memo creates electronic document in XRechnung format with different tax totals
        Initialize();

        // [GIVEN] Create and Post sales cr. memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with different tax totals
        VerifyTaxTotals(SalesCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyLegalMonetaryTotal();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales cr. memo creates electronic document in XRechnung format with document totals
        Initialize();

        // [GIVEN] Create and Post sales cr. memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with document totals
        VerifyLegalMonetaryTotal(SalesCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyCrMemoLine();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 496414] Export posted sales cr. memo creates electronic document in XRechnung format with 2 cr.memo lines
        Initialize();

        // [GIVEN] Create and Post sales cr. memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithTwoLines("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with 2 cr.memo lines
        VerifyCrMemoLine(SalesCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyPDFEmbeddedToXML()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Export posted sales cr. memo creates electronic document in XRechnung format with embedded PDF
        Initialize();

        // [GIVEN] Enable Embedding of PDF in export
        SetEdocumentServiceEmbedPDFInExport(true);

        // [GIVEN] Create and Post Sales Cr. Memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] PDF is embedded in the XML
        VerifyCrMemoPDFEmbeddedToXML(TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifySellerAddressFromRespCenter();
    var
        ResponsibilityCenter: Record "Responsibility Center";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Export posted sales credit memo creates electronic document in XRechnung format with seller info from responsibility center
        Initialize();

        // [GIVEN] Responsibility Center
        CreateResponsibilityCenter(ResponsibilityCenter);

        // [GIVEN] Create and Post Sales Invoice.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithRespCenter("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, ResponsibilityCenter.Code));

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with company data as accounting supplier party
        VerifyAccountingSupplierParty(TempXMLBuffer, '/ns0:CreditNote/cac:AccountingSupplierParty/cac:Party', ResponsibilityCenter);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyVATEXCodeAndExemptionReason();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        CrMemoTaxCategoryTok: Label '/ns0:CreditNote/cac:TaxTotal/cac:TaxSubtotal/cac:TaxCategory', Locked = true;
        Path: Text;
    begin
        // [SCENARIO] Export posted sales cr. memo creates electronic document in XRechnung format with VATEX code and exemption reason from VAT Clause
        Initialize();

        // [GIVEN] Create and Post Sales Credit Memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [GIVEN] VAT Clause with VATEX Code 'VATEX-EU-O' and Description 'Not subject to VAT' linked to the VAT Posting Setup
        SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesCrMemoLine.FindFirst();
        CreateVATClauseWithVATEXCode(SalesCrMemoLine."VAT Bus. Posting Group", SalesCrMemoLine."VAT Prod. Posting Group");

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] TaxExemptionReasonCode and TaxExemptionReason are exported with correct values
        Path := CrMemoTaxCategoryTok + '/cbc:TaxExemptionReasonCode';
        Assert.AreEqual('VATEX-EU-O', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := CrMemoTaxCategoryTok + '/cbc:TaxExemptionReason';
        Assert.AreEqual('Not subject to VAT', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyCompanyIBANInPaymentMeans();
    var
        Customer: Record Customer;
        CustomerBankAccount: Record "Customer Bank Account";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        CustomerIBAN: Text[50];
        Path: Text;
    begin
        // [SCENARIO] Export posted sales cr. memo uses the company IBAN (not the customer's) in PayeeFinancialAccount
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

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Payment means contains the company IBAN, not the customer's
        Path := '/ns0:CreditNote/cac:PaymentMeans/cac:PayeeFinancialAccount/cbc:ID';
        Assert.AreEqual(CompanyInformation.IBAN, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatWithoutShipToAddressOmitsDelivery()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesHeader: Record "Sales Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 9815] A sales credit memo without a deliver-to address is released, posted and exported without Delivery
        Initialize();

        // [GIVEN] Sales Credit Memo without ship-to address and "Shipment Date", for a customer that does not use GLN
        SalesHeader.Get("Sales Document Type"::"Credit Memo", CreateSalesDocumentWithLine("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));
        ClearShipToAddress(SalesHeader);
        SalesHeader."Shipment Date" := 0D;
        SalesHeader.Modify(false);

        // [WHEN] Check the Sales Credit Memo for release, post it and export XRechnung Electronic Document
        CheckSalesHeader(SalesHeader);
        ResetPostingNoSeriesDateUsage();
        SalesCrMemoHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] No Delivery is exported, the rest of the document is
        VerifyNodeDoesNotExist(TempXMLBuffer, CreditMemoDeliveryTok);
        VerifyHeaderData(SalesCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyDeliveryPartyName()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 13179] The deliver-to party name (BT-70) of a credit memo is exported from "Ship-to Name", after the DeliveryLocation
        Initialize();

        // [GIVEN] Posted Sales Credit Memo with a ship-to address and a "Ship-to Name" that differs from the Sell-to name
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));
        SalesCrMemoHeader.TestField("Ship-to Address");
        SalesCrMemoHeader."Ship-to Name" := LibraryUtility.GenerateGUID();
        SalesCrMemoHeader.Modify(false);

        // [WHEN] Export XRechnung Electronic Document
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] DeliveryParty/PartyName/Name = "Ship-to Name", and DeliveryParty follows DeliveryLocation
        Assert.AreEqual(
            SalesCrMemoHeader."Ship-to Name", GetNodeByPathWithError(TempXMLBuffer, CreditMemoDeliveryTok + DeliveryPartyNamePathTok),
            StrSubstNo(IncorrectValueErr, CreditMemoDeliveryTok + DeliveryPartyNamePathTok));
        VerifyDeliveryPartyFollowsDeliveryLocation(TempXMLBuffer, CreditMemoDeliveryTok);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatWithBlankShipToNameOmitsDeliveryParty()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 13179] A blank "Ship-to Name" on a credit memo exports no DeliveryParty, the delivery address is still exported
        Initialize();

        // [GIVEN] Posted Sales Credit Memo with a ship-to address and a blank "Ship-to Name"
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));
        SalesCrMemoHeader.TestField("Ship-to Address");
        SalesCrMemoHeader."Ship-to Name" := '';
        SalesCrMemoHeader.Modify(false);

        // [WHEN] Export XRechnung Electronic Document
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Delivery holds the DeliveryLocation and no DeliveryParty
        Assert.AreEqual(
            SalesCrMemoHeader."Ship-to Address", GetNodeByPathWithError(TempXMLBuffer, CreditMemoDeliveryTok + '/cac:DeliveryLocation/cac:Address/cbc:StreetName'),
            StrSubstNo(IncorrectValueErr, CreditMemoDeliveryTok + '/cac:DeliveryLocation/cac:Address/cbc:StreetName'));
        VerifyNodeDoesNotExist(TempXMLBuffer, CreditMemoDeliveryTok + '/cac:DeliveryParty');
    end;

    #endregion

    #region ServiceCreditMemo
    [Test]
    procedure ExportPostedServiceCrMemoInXRechnungFormatVerifyHeaderData();
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in XRechnung format with header data from the document
        Initialize();

        // [GIVEN] Create and Post service cr. memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created
        VerifyHeaderData(ServiceCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInXRechnungFormatVerifyBuyerReferenceAsCustomerReference();
    var
        Customer: Record Customer;
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in XRechnung format with customer reference
        Initialize();

        // [GIVEN] Create and Post service cr. memo with Customer X, E-invoice routing no. = XY
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with buyer reference XY
        Customer.Get(ServiceCrMemoHeader."Customer No.");
        VerifyBuyerReference(Customer."E-Invoice Routing No.", TempXMLBuffer, '/ns0:CreditNote');
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInXRechnungFormatVerifyBuyerReferenceAsYourReference();
    var
        ServiceHeader: Record "Service Header";
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in XRechnung format with your reference from the document
        Initialize();

        // [GIVEN] Create and Post service cr. memo for customer without routing no.
        CreateServiceCrMemoHeader(ServiceHeader, CreateCustomerWithoutRoutingNo());
        CreateServiceLine(ServiceHeader);
        ServiceCrMemoHeader.Get(PostServiceCrMemoDocument(ServiceHeader));

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with buyer reference XX
        VerifyBuyerReference(ServiceCrMemoHeader."Your Reference", TempXMLBuffer, '/ns0:CreditNote');
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInXRechnungFormatMandateBuyerReferenceAsYourReference();
    var
        ServiceHeader: Record "Service Header";
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Mandate buyer reference as your reference when releasing service credit memo for XRechnung format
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
    procedure ExportPostedServiceCrMemoInXRechnungFormatVerifyAccountingSupplierParty();
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in XRechnung format with company data as accounting supplier party
        Initialize();

        // [GIVEN] Create and Post service cr. memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with company data as accounting supplier party
        VerifyAccountingSupplierParty(TempXMLBuffer, '/ns0:CreditNote/cac:AccountingSupplierParty/cac:Party');
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInXRechnungFormatVerifyAccountingCustomerParty();
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in XRechnung format with customer data as accounting customer party
        Initialize();

        // [GIVEN] Create and Post service cr. memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with customer data as accounting customer party
        VerifyAccountingCustomerParty(ServiceCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInXRechnungFormatVerifyPaymentMeans();
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in XRechnung format with bank information as payment means
        Initialize();

        // [GIVEN] Create and Post service cr. memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with bank information as payment means
        VerifyPaymentMeans(TempXMLBuffer, '/ns0:CreditNote/cac:PaymentMeans', CompanyInformation.IBAN, CompanyInformation."SWIFT Code");
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInXRechnungFormatPassesServiceHeaderToPaymentMeansEvent();
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] OnInsertPaymentMeansOnBeforeAddToRoot carries the posted service cr. memo, not the sales cr. memo header it is transferred to for the export
        Initialize();

        // [GIVEN] Create and Post service cr. memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export XRechnung Electronic Document.
        BindSubscription(LibraryEDocDE);
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);

        // [THEN] The payment means event carried the posted service cr. memo
        Assert.AreEqual(ServiceCrMemoHeader.RecordId(), LibraryEDocDE.GetCapturedPaymentMeansHeaderRecordId(), 'The payment means event should carry the posted service cr. memo');
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInXRechnungFormatVerifyPaymentTerms();
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in XRechnung format with payment terms
        Initialize();

        // [GIVEN] Create and Post service cr. memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with payment terms
        VerifyPaymentTerms(ServiceCrMemoHeader."Payment Terms Code", TempXMLBuffer, '/ns0:CreditNote/cac:PaymentTerms');
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInXRechnungFormatVerifyTaxTotal();
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in XRechnung format with different tax totals
        Initialize();

        // [GIVEN] Create and Post service cr. memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with different tax totals
        VerifyTaxTotals(ServiceCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInXRechnungFormatVerifyLegalMonetaryTotal();
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in XRechnung format with document totals
        Initialize();

        // [GIVEN] Create and Post service cr. memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with document totals
        VerifyLegalMonetaryTotal(ServiceCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInXRechnungFormatVerifyCrMemoLine();
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in XRechnung format with 2 cr.memo lines
        Initialize();

        // [GIVEN] Create and Post service cr. memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocumentWithTwoLines());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with 2 cr.memo lines
        VerifyServiceCrMemoLine(ServiceCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInXRechnungFormatVerifyPDFEmbeddedToXML()
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service cr. memo creates electronic document in XRechnung format with embedded PDF
        Initialize();

        // [GIVEN] Enable Embedding of PDF in export
        SetEdocumentServiceEmbedPDFInExport(true);

        // [GIVEN] Create and Post Service Cr. Memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] PDF is embedded in the XML
        VerifyCrMemoPDFEmbeddedToXML(TempXMLBuffer);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure ExportPostedServiceCrMemoInXRechnungFormatVerifySellerAddressFromRespCenter();
    var
        ResponsibilityCenter: Record "Responsibility Center";
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 604872] Export posted service credit memo creates electronic document in XRechnung format with seller info from responsibility center
        Initialize();

        // [GIVEN] Responsibility Center
        CreateResponsibilityCenter(ResponsibilityCenter);

        // [GIVEN] Create and Post Service Credit Memo.
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocumentWithRespCenter(ResponsibilityCenter.Code));

        // [WHEN] Export XRechnung Electronic Document.
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with company data as accounting supplier party
        VerifyAccountingSupplierParty(TempXMLBuffer, '/ns0:CreditNote/cac:AccountingSupplierParty/cac:Party', ResponsibilityCenter);
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInXRechnungFormatWithoutShipToAddressOmitsDelivery()
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        ServiceHeader: Record "Service Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 9815] A service credit memo without a deliver-to address is released, posted and exported without Delivery
        Initialize();

        // [GIVEN] Service Credit Memo without ship-to address, for a customer that does not use GLN
        ServiceHeader.Get(ServiceHeader."Document Type"::"Credit Memo", CreateServiceCrMemoDocumentWithLine());
        ClearShipToAddress(ServiceHeader);
        ServiceHeader.Modify(false);

        // [WHEN] Check the Service Credit Memo for release, post it and export XRechnung Electronic Document
        CheckServiceHeader(ServiceHeader);
        ResetPostingNoSeriesDateUsage();
        ServiceCrMemoHeader.Get(PostServiceCrMemoDocument(ServiceHeader));
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] No Delivery is exported, the rest of the document is
        VerifyNodeDoesNotExist(TempXMLBuffer, CreditMemoDeliveryTok);
        VerifyHeaderData(ServiceCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInXRechnungFormatVerifyDeliveryPartyName()
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 13179] The deliver-to party name (BT-70) of a service credit memo is exported from its "Ship-to Name"
        Initialize();

        // [GIVEN] Posted Service Credit Memo with a ship-to address and a "Ship-to Name" that differs from the customer name
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());
        ServiceCrMemoHeader.TestField("Ship-to Address");
        ServiceCrMemoHeader."Ship-to Name" := LibraryUtility.GenerateGUID();
        ServiceCrMemoHeader.Modify(false);

        // [WHEN] Export XRechnung Electronic Document
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] DeliveryParty/PartyName/Name = "Ship-to Name", and DeliveryParty follows DeliveryLocation
        Assert.AreEqual(
            ServiceCrMemoHeader."Ship-to Name", GetNodeByPathWithError(TempXMLBuffer, CreditMemoDeliveryTok + DeliveryPartyNamePathTok),
            StrSubstNo(IncorrectValueErr, CreditMemoDeliveryTok + DeliveryPartyNamePathTok));
        VerifyDeliveryPartyFollowsDeliveryLocation(TempXMLBuffer, CreditMemoDeliveryTok);
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInXRechnungFormatWithBlankShipToNameOmitsDeliveryParty()
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 13179] A blank "Ship-to Name" on a service credit memo exports no DeliveryParty, the delivery address is still exported
        Initialize();

        // [GIVEN] Posted Service Credit Memo with a ship-to address and a blank "Ship-to Name"
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());
        ServiceCrMemoHeader.TestField("Ship-to Address");
        ServiceCrMemoHeader."Ship-to Name" := '';
        ServiceCrMemoHeader.Modify(false);

        // [WHEN] Export XRechnung Electronic Document
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] Delivery holds the DeliveryLocation and no DeliveryParty
        Assert.AreEqual(
            ServiceCrMemoHeader."Ship-to Address", GetNodeByPathWithError(TempXMLBuffer, CreditMemoDeliveryTok + '/cac:DeliveryLocation/cac:Address/cbc:StreetName'),
            StrSubstNo(IncorrectValueErr, CreditMemoDeliveryTok + '/cac:DeliveryLocation/cac:Address/cbc:StreetName'));
        VerifyNodeDoesNotExist(TempXMLBuffer, CreditMemoDeliveryTok + '/cac:DeliveryParty');
    end;

    #endregion

    #region Prepayment
    [Test]
    procedure FinalInvoiceReportsPrepaymentAsPaidAmount()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] A final invoice reports the full value of the sale, the deducted prepayment as paid amount and the remaining amount due
        Initialize();

        // [GIVEN] A final invoice over 1000 with 19 % VAT and 500 with 7 % VAT that deducts a 30 % prepayment
        CreateOrderWithTwoVATRates(SalesHeader, 30);
        SalesInvoiceHeader.Get(LibraryEDocDE.PostPrepaymentAndFinalInvoice(SalesHeader));

        // [WHEN] The invoice is exported
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The totals cover the full sale of 1725, the prepayment of 517.50 is paid and 1207.50 is due
        VerifyPrepaymentTotals(TempXMLBuffer, LegalMonetaryTotalTok, 1500, 1725, 517.5, 1207.5);

        // [THEN] The amount due is the amount of the posted invoice
        SalesInvoiceHeader.CalcFields("Amount Including VAT");
        SalesInvoiceHeader.TestField("Amount Including VAT", 1207.5);

        // [THEN] Only the two sold lines are exported and the VAT breakdown covers the full sale
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'The prepayment lines must not be exported.');
        Assert.AreEqual(1500, SumNodeValuesByPath(TempXMLBuffer, TaxTotalPathTok + '/cac:TaxSubtotal/cbc:TaxableAmount'), 'The VAT breakdown must cover the full sale.');
        Assert.AreEqual(225, SumNodeValuesByPath(TempXMLBuffer, TaxTotalPathTok + '/cac:TaxSubtotal/cbc:TaxAmount'), 'The VAT breakdown must carry the VAT of the full sale.');
    end;

    [Test]
    procedure FinalInvoiceNoteStatesPrepaymentPerVATRate()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] A final invoice states the net amount and the VAT of the deducted prepayment per VAT rate in the invoice note
        Initialize();

        // [GIVEN] A final invoice with two VAT rates that deducts a 30 % prepayment
        CreateOrderWithTwoVATRates(SalesHeader, 30);
        SalesInvoiceHeader.Get(LibraryEDocDE.PostPrepaymentAndFinalInvoice(SalesHeader));

        // [WHEN] The invoice is exported
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The note states the prepayment in total and per VAT rate
        VerifyPrepaymentNote(TempXMLBuffer, InvoiceNoteTok, 'Less prepayments: net 450.00 %1, VAT 67.50 %1, gross 517.50 %1. At 19 % VAT: net 300.00 %1, VAT 57.00 %1. At 7 % VAT: net 150.00 %1, VAT 10.50 %1.', GeneralLedgerSetup."LCY Code");
    end;

    [Test]
    procedure FullyPrepaidInvoiceHasNothingDue()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] A final invoice that is prepaid in full reports the whole amount as paid and nothing as due
        Initialize();

        // [GIVEN] A final invoice with two VAT rates that deducts a 100 % prepayment
        CreateOrderWithTwoVATRates(SalesHeader, 100);
        SalesInvoiceHeader.Get(LibraryEDocDE.PostPrepaymentAndFinalInvoice(SalesHeader));

        // [WHEN] The invoice is exported
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The whole amount is paid and nothing is due
        VerifyPrepaymentTotals(TempXMLBuffer, LegalMonetaryTotalTok, 1500, 1725, 1725, 0);
    end;

    [Test]
    procedure FinalInvoiceWithInvoiceDiscountReportsPrepayment()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        SalesCalcDiscountByType: Codeunit "Sales - Calc Discount By Type";
    begin
        // [SCENARIO] The invoice discount and the prepayment of a final invoice are reported separately
        Initialize();

        // [GIVEN] A final invoice over 1500 with an invoice discount of 150 that deducts a 30 % prepayment
        CreateOrderWithTwoVATRates(SalesHeader, 30);
        SalesCalcDiscountByType.ApplyInvDiscBasedOnAmt(150, SalesHeader);
        SalesInvoiceHeader.Get(LibraryEDocDE.PostPrepaymentAndFinalInvoice(SalesHeader));

        // [WHEN] The invoice is exported
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The totals cover the discounted sale of 1552.50, the prepayment of 465.75 is paid and 1086.75 is due
        VerifyPrepaymentTotals(TempXMLBuffer, LegalMonetaryTotalTok, 1350, 1552.5, 465.75, 1086.75);
        VerifyAmountNode(TempXMLBuffer, LegalMonetaryTotalTok + '/cbc:AllowanceTotalAmount', 150);
    end;

    [Test]
    procedure FinalInvoiceInForeignCurrencyReportsPrepaymentInThatCurrency()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] The prepayment of a final invoice in a foreign currency is reported in the invoice currency
        Initialize();

        // [GIVEN] A final invoice in a foreign currency that deducts a 30 % prepayment
        CreateOrderForPrepayment(SalesHeader);
        SalesHeader.Validate("Currency Code", LibraryEDocDE.CreateForeignCurrencyWithISOCode());
        SalesHeader.Modify(true);
        AddLinesWithTwoVATRates(SalesHeader, 30);
        SalesInvoiceHeader.Get(LibraryEDocDE.PostPrepaymentAndFinalInvoice(SalesHeader));

        // [WHEN] The invoice is exported
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The amounts and the note are stated in the invoice currency
        VerifyPrepaymentTotals(TempXMLBuffer, LegalMonetaryTotalTok, 1500, 1725, 517.5, 1207.5);
        VerifyPrepaymentNote(TempXMLBuffer, InvoiceNoteTok, 'Less prepayments: net 450.00 %1, VAT 67.50 %1, gross 517.50 %1. At 19 % VAT: net 300.00 %1, VAT 57.00 %1. At 7 % VAT: net 150.00 %1, VAT 10.50 %1.', SalesInvoiceHeader."Currency Code");
    end;

    [Test]
    procedure FinalInvoiceWithPricesInclVATReportsPrepayment()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        AccountNo: Code[20];
    begin
        // [SCENARIO] The prepayment of a final invoice with prices including VAT is reported with its net amount and VAT
        Initialize();

        // [GIVEN] A final invoice over 1190 including 19 % VAT that deducts a 30 % prepayment
        CreateOrderForPrepayment(SalesHeader);
        SalesHeader.Validate("Prices Including VAT", true);
        SalesHeader.Modify(true);
        AccountNo := LibraryEDocDE.CreateSalesAccountWithPrepaymentSetup(SalesHeader."Sell-to Customer No.", 19);
        LibraryEDocDE.CreateGLAccountSalesLine(SalesHeader, AccountNo, 1, 1190, 30);
        SalesInvoiceHeader.Get(LibraryEDocDE.PostPrepaymentAndFinalInvoice(SalesHeader));

        // [WHEN] The invoice is exported
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The prepayment of 357 is paid and 833 is due
        VerifyPrepaymentTotals(TempXMLBuffer, LegalMonetaryTotalTok, 1000, 1190, 357, 833);
        VerifyPrepaymentNote(TempXMLBuffer, InvoiceNoteTok, 'Less prepayments: net 300.00 %1, VAT 57.00 %1, gross 357.00 %1. At 19 % VAT: net 300.00 %1, VAT 57.00 %1.', GeneralLedgerSetup."LCY Code");
    end;

    [Test]
    procedure PrepaymentLinesWithTheSameVATRateAreSummed()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        AccountNo: Code[20];
    begin
        // [SCENARIO] Several prepayment lines with the same VAT rate are summed
        Initialize();

        // [GIVEN] A final invoice over two lines of 1000 and 500 with 19 % VAT that deducts a 30 % prepayment
        CreateOrderForPrepayment(SalesHeader);
        SalesHeader.Validate("Compress Prepayment", false);
        SalesHeader.Modify(true);
        AccountNo := LibraryEDocDE.CreateSalesAccountWithPrepaymentSetup(SalesHeader."Sell-to Customer No.", 19);
        LibraryEDocDE.CreateGLAccountSalesLine(SalesHeader, AccountNo, 1, 1000, 30);
        LibraryEDocDE.CreateGLAccountSalesLine(SalesHeader, AccountNo, 1, 500, 30);
        SalesInvoiceHeader.Get(LibraryEDocDE.PostPrepaymentAndFinalInvoice(SalesHeader));

        // [WHEN] The invoice is exported
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The prepayment of 535.50 is paid and stated once for the VAT rate
        VerifyPrepaymentTotals(TempXMLBuffer, LegalMonetaryTotalTok, 1500, 1785, 535.5, 1249.5);
        VerifyPrepaymentNote(TempXMLBuffer, InvoiceNoteTok, 'Less prepayments: net 450.00 %1, VAT 85.50 %1, gross 535.50 %1. At 19 % VAT: net 450.00 %1, VAT 85.50 %1.', GeneralLedgerSetup."LCY Code");
    end;

    [Test]
    procedure CompressedPrepaymentIsReportedLikeSeparateLines()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        AccountNo: Code[20];
    begin
        // [SCENARIO] A prepayment that is compressed into one line is reported like separate prepayment lines
        Initialize();

        // [GIVEN] A final invoice over two lines of 1000 and 500 with 19 % VAT that deducts a 30 % prepayment
        CreateOrderForPrepayment(SalesHeader);
        SalesHeader.Validate("Compress Prepayment", true);
        SalesHeader.Modify(true);
        AccountNo := LibraryEDocDE.CreateSalesAccountWithPrepaymentSetup(SalesHeader."Sell-to Customer No.", 19);
        LibraryEDocDE.CreateGLAccountSalesLine(SalesHeader, AccountNo, 1, 1000, 30);
        LibraryEDocDE.CreateGLAccountSalesLine(SalesHeader, AccountNo, 1, 500, 30);
        SalesInvoiceHeader.Get(LibraryEDocDE.PostPrepaymentAndFinalInvoice(SalesHeader));

        // [WHEN] The invoice is exported
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The prepayment of 535.50 is paid and stated once for the VAT rate
        VerifyPrepaymentTotals(TempXMLBuffer, LegalMonetaryTotalTok, 1500, 1785, 535.5, 1249.5);
        VerifyPrepaymentNote(TempXMLBuffer, InvoiceNoteTok, 'Less prepayments: net 450.00 %1, VAT 85.50 %1, gross 535.50 %1. At 19 % VAT: net 450.00 %1, VAT 85.50 %1.', GeneralLedgerSetup."LCY Code");
    end;

    [Test]
    procedure NegativeSalesLineIsNotReportedAsPrepayment()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        AccountNo: Code[20];
    begin
        // [SCENARIO] A negative line that is not a prepayment stays an invoice line of the final invoice
        Initialize();

        // [GIVEN] A final invoice with a line of 1000 that deducts a 30 % prepayment, and a deduction line of -200
        CreateOrderForPrepayment(SalesHeader);
        AccountNo := LibraryEDocDE.CreateSalesAccountWithPrepaymentSetup(SalesHeader."Sell-to Customer No.", 19);
        LibraryEDocDE.CreateGLAccountSalesLine(SalesHeader, AccountNo, 1, 1000, 30);
        LibraryEDocDE.CreateGLAccountSalesLine(SalesHeader, AccountNo, -1, 200, 0);
        SalesInvoiceHeader.Get(LibraryEDocDE.PostPrepaymentAndFinalInvoice(SalesHeader));

        // [WHEN] The invoice is exported
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The deduction line reduces the sale to 952 and only the prepayment of 357 is paid
        VerifyPrepaymentTotals(TempXMLBuffer, LegalMonetaryTotalTok, 800, 952, 357, 595);
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'The deduction line must be exported.');
    end;

    [Test]
    procedure CreditMemoForFinalInvoiceReportsPrepaymentAsPaidAmount()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] A credit memo applied to a final invoice reports the prepayment that it takes back as paid amount
        Initialize();

        // [GIVEN] A posted credit memo with two VAT rates that is applied to a final invoice with the same lines and a 30 % prepayment
        PostCreditMemoForFinalInvoice(SalesCrMemoHeader, 0);

        // [WHEN] The credit memo is exported
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The totals cover the full sale, the prepayment is paid and the remaining amount is due
        VerifyPrepaymentTotals(TempXMLBuffer, CrMemoLegalMonetaryTotalTok, 1500, 1725, 517.5, 1207.5);
        VerifyPrepaymentNote(TempXMLBuffer, CrMemoNoteTok, 'Less prepayments: net 450.00 %1, VAT 67.50 %1, gross 517.50 %1. At 19 % VAT: net 300.00 %1, VAT 57.00 %1. At 7 % VAT: net 150.00 %1, VAT 10.50 %1.', GeneralLedgerSetup."LCY Code");
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, CrMemoLineTok), 'The prepayment lines must not be exported.');
    end;

    [Test]
    procedure NegativeCreditMemoLineIsNotReportedAsPrepayment()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] A negative line that is not a prepayment stays a line of the credit memo
        Initialize();

        // [GIVEN] A posted credit memo over 1500 that takes back a 30 % prepayment, and a deduction line of -200 with 19 % VAT
        PostCreditMemoForFinalInvoice(SalesCrMemoHeader, 200);

        // [WHEN] The credit memo is exported
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The deduction line reduces the credit memo to 1487 and only the prepayment of 517.50 is paid
        VerifyPrepaymentTotals(TempXMLBuffer, CrMemoLegalMonetaryTotalTok, 1300, 1487, 517.5, 969.5);
        Assert.AreEqual(3, GetNodeCountByPath(TempXMLBuffer, CrMemoLineTok), 'The deduction line must be exported.');
    end;

    [Test]
    procedure PrepaymentIsNotCarriedOverToTheNextExportedCreditMemo()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesHeader: Record "Sales Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] The prepayment of one credit memo does not appear in the next credit memo exported by the same instance
        Initialize();

        // [GIVEN] A credit memo that takes back a prepayment, exported first
        PostCreditMemoForFinalInvoice(SalesCrMemoHeader, 0);
        ExportCreditMemoOnSameInstance(SalesCrMemoHeader, TempXMLBuffer);
        VerifyPrepaymentTotals(TempXMLBuffer, CrMemoLegalMonetaryTotalTok, 1500, 1725, 517.5, 1207.5);

        // [GIVEN] A posted sales credit memo without a prepayment
        CreateSalesHeader(SalesHeader, "Sales Document Type"::"Credit Memo");
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        LibraryEDocDE.ResetSalesPostingNoSeriesDateUsage();
        SalesCrMemoHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] The credit memo is exported by the same instance
        ExportCreditMemoOnSameInstance(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Nothing is reported as prepaid
        VerifyNoPrepayment(TempXMLBuffer, CrMemoLegalMonetaryTotalTok, CrMemoNoteTok);
    end;

    [Test]
    procedure PrepaidAmountFollowsTheTwoDecimalPlacesSetting()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempCrMemoXMLBuffer: Record "XML Buffer" temporary;
        TempXMLBuffer: Record "XML Buffer" temporary;
        TwoDecimalPlacesLibraryEDocDE: Codeunit "Library - E-Doc DE";
    begin
        // [SCENARIO] When an extension requests two decimal places for all amounts, the paid amount is written that way too
        Initialize();

        // [GIVEN] A final invoice that deducts a prepayment and a credit memo that takes back a prepayment
        CreateOrderWithTwoVATRates(SalesHeader, 30);
        SalesInvoiceHeader.Get(LibraryEDocDE.PostPrepaymentAndFinalInvoice(SalesHeader));
        PostCreditMemoForFinalInvoice(SalesCrMemoHeader, 0);

        // [WHEN] Both are exported while two decimal places are requested
        TwoDecimalPlacesLibraryEDocDE.SetAlwaysIncludeTwoDecimalPlaces(true);
        BindSubscription(TwoDecimalPlacesLibraryEDocDE);
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);
        ExportCreditMemo(SalesCrMemoHeader, TempCrMemoXMLBuffer);
        UnbindSubscription(TwoDecimalPlacesLibraryEDocDE);

        // [THEN] The paid amount has two decimal places
        Assert.AreEqual('517.50', GetNodeByPathWithError(TempXMLBuffer, LegalMonetaryTotalTok + '/cbc:PrepaidAmount'), StrSubstNo(IncorrectValueErr, LegalMonetaryTotalTok));
        Assert.AreEqual('517.50', GetNodeByPathWithError(TempCrMemoXMLBuffer, CrMemoLegalMonetaryTotalTok + '/cbc:PrepaidAmount'), StrSubstNo(IncorrectValueErr, CrMemoLegalMonetaryTotalTok));
    end;

    [Test]
    procedure InvoiceWithoutPrepaymentHasNoPrepaymentInformation()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] An invoice without a prepayment carries no paid amount and no prepayment note
        Initialize();

        // [GIVEN] A posted sales invoice without a prepayment
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        LibraryEDocDE.ResetSalesPostingNoSeriesDateUsage();
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] The invoice is exported
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Nothing is reported as prepaid
        VerifyNoPrepayment(TempXMLBuffer, LegalMonetaryTotalTok, InvoiceNoteTok);
    end;

    [Test]
    procedure CreditMemoWithoutPrepaymentHasNoPrepaymentInformation()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesHeader: Record "Sales Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] A credit memo without a prepayment carries no paid amount and no prepayment note
        Initialize();

        // [GIVEN] A posted sales credit memo without a prepayment
        CreateSalesHeader(SalesHeader, "Sales Document Type"::"Credit Memo");
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        LibraryEDocDE.ResetSalesPostingNoSeriesDateUsage();
        SalesCrMemoHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] The credit memo is exported
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Nothing is reported as prepaid
        VerifyNoPrepayment(TempXMLBuffer, CrMemoLegalMonetaryTotalTok, CrMemoNoteTok);
    end;

    [Test]
    procedure ServiceInvoiceHasNoPrepaymentInformation()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] A service invoice, which cannot have a prepayment, carries no paid amount and no prepayment note
        Initialize();

        // [GIVEN] A posted service invoice
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] The service invoice is exported
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] Nothing is reported as prepaid
        VerifyNoPrepayment(TempXMLBuffer, LegalMonetaryTotalTok, InvoiceNoteTok);
    end;

    [Test]
    procedure PrepaymentIsNotCarriedOverToTheNextExportedInvoice()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] The prepayment of one invoice does not appear in the next invoice exported by the same instance
        Initialize();

        // [GIVEN] A final invoice that deducts a prepayment, exported first
        CreateOrderWithTwoVATRates(SalesHeader, 30);
        SalesInvoiceHeader.Get(LibraryEDocDE.PostPrepaymentAndFinalInvoice(SalesHeader));
        ExportInvoiceOnSameInstance(SalesInvoiceHeader, TempXMLBuffer);
        VerifyPrepaymentTotals(TempXMLBuffer, LegalMonetaryTotalTok, 1500, 1725, 517.5, 1207.5);

        // [GIVEN] A posted sales invoice without a prepayment
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        LibraryEDocDE.ResetSalesPostingNoSeriesDateUsage();
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] The invoice is exported by the same instance
        ExportInvoiceOnSameInstance(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Nothing is reported as prepaid
        VerifyNoPrepayment(TempXMLBuffer, LegalMonetaryTotalTok, InvoiceNoteTok);
    end;

    [Test]
    procedure ExportOfPrepaymentKeepsTheSessionLanguage()
    var
        Language: Record Language;
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        SessionLanguageId: Integer;
    begin
        // [SCENARIO] The export of a final invoice in the language of the customer leaves the session language unchanged
        Initialize();

        // [GIVEN] A final invoice that deducts a prepayment, in a language that differs from the session language
        CreateOrderWithTwoVATRates(SalesHeader, 30);
        SalesInvoiceHeader.Get(LibraryEDocDE.PostPrepaymentAndFinalInvoice(SalesHeader));
        SessionLanguageId := GlobalLanguage();
        Language.SetFilter("Windows Language ID", '<>%1&<>0', SessionLanguageId);
        Language.FindFirst();
        SalesInvoiceHeader."Language Code" := Language.Code;

        // [WHEN] The invoice is exported by the same instance
        ExportInvoiceOnSameInstance(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The session language is unchanged
        Assert.AreEqual(SessionLanguageId, GlobalLanguage(), 'The export must restore the session language.');
    end;

    local procedure CreateOrderForPrepayment(var SalesHeader: Record "Sales Header")
    begin
        LibraryEDocDE.SetPostedPrepaymentInvoiceNos();
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Order);
    end;

    local procedure CreateOrderWithTwoVATRates(var SalesHeader: Record "Sales Header"; PrepaymentPct: Decimal)
    begin
        CreateOrderForPrepayment(SalesHeader);
        AddLinesWithTwoVATRates(SalesHeader, PrepaymentPct);
    end;

    local procedure PostCreditMemoForFinalInvoice(var SalesCrMemoHeader: Record "Sales Cr.Memo Header"; DeductionAmount: Decimal)
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ReducedAccountNo: Code[20];
        StandardAccountNo: Code[20];
    begin
        CreateOrderForPrepayment(SalesHeader);
        StandardAccountNo := LibraryEDocDE.CreateSalesAccountWithPrepaymentSetup(SalesHeader."Sell-to Customer No.", 19);
        ReducedAccountNo := LibraryEDocDE.CreateSalesAccountWithPrepaymentSetup(SalesHeader."Sell-to Customer No.", 7);
        LibraryEDocDE.CreateGLAccountSalesLine(SalesHeader, StandardAccountNo, 1, 1000, 30);
        LibraryEDocDE.CreateGLAccountSalesLine(SalesHeader, ReducedAccountNo, 1, 500, 30);
        SalesInvoiceHeader.Get(LibraryEDocDE.PostPrepaymentAndFinalInvoice(SalesHeader));

        CreateSalesHeader(SalesHeader, "Sales Document Type"::"Credit Memo", SalesInvoiceHeader."Sell-to Customer No.");
        LibraryEDocDE.CreateGLAccountSalesLine(SalesHeader, StandardAccountNo, 1, 1000, 0);
        LibraryEDocDE.CreateGLAccountSalesLine(SalesHeader, ReducedAccountNo, 1, 500, 0);
        if DeductionAmount <> 0 then
            LibraryEDocDE.CreateGLAccountSalesLine(SalesHeader, StandardAccountNo, -1, DeductionAmount, 0);
        SalesHeader.Validate("Applies-to Doc. Type", SalesHeader."Applies-to Doc. Type"::Invoice);
        SalesHeader.Validate("Applies-to Doc. No.", SalesInvoiceHeader."No.");
        SalesHeader.Modify(true);
        SalesCrMemoHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure AddLinesWithTwoVATRates(SalesHeader: Record "Sales Header"; PrepaymentPct: Decimal)
    begin
        LibraryEDocDE.CreateGLAccountSalesLine(SalesHeader, LibraryEDocDE.CreateSalesAccountWithPrepaymentSetup(SalesHeader."Sell-to Customer No.", 19), 1, 1000, PrepaymentPct);
        LibraryEDocDE.CreateGLAccountSalesLine(SalesHeader, LibraryEDocDE.CreateSalesAccountWithPrepaymentSetup(SalesHeader."Sell-to Customer No.", 7), 1, 500, PrepaymentPct);
    end;

    local procedure ExportInvoiceOnSameInstance(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        TempBlob: Codeunit "Temp Blob";
        XmlInStream: InStream;
        XmlOutStream: OutStream;
    begin
        TempBlob.CreateOutStream(XmlOutStream, TextEncoding::UTF8);
        ExportXRechnungDocument.CreateXML(SalesInvoiceHeader, XmlOutStream);
        TempBlob.CreateInStream(XmlInStream);
        DEXMLDocumentValidator.ValidateXRechnungInvoiceXML(XmlInStream);
        XmlInStream.ResetPosition();
        TempXMLBuffer.Reset();
        TempXMLBuffer.DeleteAll();
        TempXMLBuffer.LoadFromStream(XmlInStream);
    end;

    local procedure VerifyPrepaymentTotals(var TempXMLBuffer: Record "XML Buffer" temporary; TotalsPath: Text; ExpectedNetAmount: Decimal; ExpectedGrossAmount: Decimal; ExpectedPrepaidAmount: Decimal; ExpectedDueAmount: Decimal)
    begin
        VerifyAmountNode(TempXMLBuffer, TotalsPath + '/cbc:TaxExclusiveAmount', ExpectedNetAmount);
        VerifyAmountNode(TempXMLBuffer, TotalsPath + '/cbc:TaxInclusiveAmount', ExpectedGrossAmount);
        VerifyAmountNode(TempXMLBuffer, TotalsPath + '/cbc:PrepaidAmount', ExpectedPrepaidAmount);
        VerifyAmountNode(TempXMLBuffer, TotalsPath + '/cbc:PayableAmount', ExpectedDueAmount);
    end;

    local procedure VerifyAmountNode(var TempXMLBuffer: Record "XML Buffer" temporary; XPath: Text; ExpectedAmount: Decimal)
    var
        ActualAmount: Decimal;
    begin
        Evaluate(ActualAmount, GetNodeByPathWithError(TempXMLBuffer, XPath), 9);
        Assert.AreEqual(ExpectedAmount, ActualAmount, StrSubstNo(IncorrectValueErr, XPath));
    end;

    local procedure VerifyPrepaymentNote(var TempXMLBuffer: Record "XML Buffer" temporary; NotePath: Text; ExpectedNote: Text; CurrencyCode: Code[10])
    begin
        Assert.AreEqual(ExpectedNote.Replace('%1', CurrencyCode), GetNodeByPathWithError(TempXMLBuffer, NotePath), StrSubstNo(IncorrectValueErr, NotePath));
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, NotePath), 'The prepayment must be stated in one note.');
    end;

    local procedure VerifyNoPrepayment(var TempXMLBuffer: Record "XML Buffer" temporary; TotalsPath: Text; NotePath: Text)
    begin
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, TotalsPath + '/cbc:PrepaidAmount'), StrSubstNo(UnexpectedNodeErr, TotalsPath + '/cbc:PrepaidAmount'));
        Assert.AreEqual(GetNodeByPathWithError(TempXMLBuffer, TotalsPath + '/cbc:TaxInclusiveAmount'), GetNodeByPathWithError(TempXMLBuffer, TotalsPath + '/cbc:PayableAmount'), 'The whole amount must be due.');
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, NotePath), StrSubstNo(UnexpectedNodeErr, NotePath));
    end;
    #endregion

    #region InvoiceDiscount
    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyInvoiceWithInvoiceDiscounts();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 575895] Export posted sales invoice creates electronic document in XRechnung format with 2 invoice lines and invoice discount
        Initialize();

        // [GIVEN] Create and Post Sales Invoice with invoice discount
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithTwoLines("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, true));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with 2 invoice lines and invoice discount
        VerifyInvoiceWithInvDiscount(SalesInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyInvoiceWithInvoiceDiscountsAndLineDiscount();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 575895] Export posted sales invoice creates electronic document in XRechnung format with 2 invoice lines with discount and invoice discount
        Initialize();

        // [GIVEN] Create and Post Sales Invoice with invoice discount and line discount on one line
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithTwoLinesLineDiscount("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, true));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with 2 invoice lines with line discount and invoice discount
        VerifyInvoiceWithInvDiscount(SalesInvoiceHeader, TempXMLBuffer);
        VerifyInvoiceLineWithDiscount(SalesInvoiceHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyCrMemoWithInvoiceDiscounts();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 575895] Export posted sales cr. memo creates electronic document in XRechnung format with 2 lines and invoice discount
        Initialize();

        // [GIVEN] Create and Post Sales Invoice with invoice discount
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithTwoLines("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, true));

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with 2 lines and invoice discount
        VerifyCrMemoWithInvDiscount(SalesCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyCrMemoWithInvoiceDiscountsAndLineDiscount();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 575895] Export posted sales cr.memo creates electronic document in XRechnung format with 2 cr.memo lines with discount and invoice discount
        Initialize();

        // [GIVEN] Create and Post Sales Cr. Memo with invoice discount and line discount on one line
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithTwoLinesLineDiscount("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, true));

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] XRechnung Electronic Document is created with 2 lines with line discount and invoice discount
        VerifyCrMemoWithInvDiscount(SalesCrMemoHeader, TempXMLBuffer);
        VerifyCrMemoLineWithDiscounts(SalesCrMemoHeader, TempXMLBuffer);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyInvoiceDiscountMultiplierHasFiveDecimals();
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        SalesCalcDiscountByType: Codeunit "Sales - Calc Discount By Type";
        MultiplierFactorTok: Label '/ubl:Invoice/cac:AllowanceCharge/cbc:MultiplierFactorNumeric', Locked = true;
        ExpectedMultiplierFactor: Text;
    begin
        // [SCENARIO 588110] Document discount MultiplierFactorNumeric is exported with at most 5 decimal places
        Initialize();

        // [GIVEN] Create sales invoice with a deterministic invoice discount that results in a multiplier with > 2 decimals
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);

        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.FindSet();
        SalesLine.Validate(Quantity, 1);
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Modify(true);
        SalesLine.Next();
        SalesLine.Validate(Quantity, 1);
        SalesLine.Validate("Unit Price", 23.45);
        SalesLine.Modify(true);

        LibrarySales.SetCalcInvDiscount(true);
        SalesHeader.CalcFields(Amount);
        SalesCalcDiscountByType.ApplyInvDiscBasedOnAmt(10, SalesHeader);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] MultiplierFactorNumeric matches the exact five-decimal-formatted expected value (detects truncation to 2 decimals)
        SalesInvoiceHeader.CalcFields(Amount, "Invoice Discount Amount");
        ExpectedMultiplierFactor :=
            ExportXRechnungDocument.FormatFiveDecimal(
                100 * SalesInvoiceHeader."Invoice Discount Amount" / (SalesInvoiceHeader."Invoice Discount Amount" + SalesInvoiceHeader.Amount));
        Assert.AreEqual(ExpectedMultiplierFactor, GetNodeByPathWithError(TempXMLBuffer, MultiplierFactorTok), StrSubstNo(IncorrectValueErr, MultiplierFactorTok));
    end;
    #endregion

    #region GLN
    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifySupplierGLNWithSchemeID();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 588110] Supplier GLN is exported with schemeID 0088 in XRechnung format
        Initialize();

        // [GIVEN] Company is set up to use GLN in electronic documents
        SetCompanyGLN(SupplierGLN());

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Supplier PartyIdentification ID is the GLN with schemeID = 0088
        Assert.AreEqual(SupplierGLN(), GetNodeByPathWithError(TempXMLBuffer, SupplierPartyIdTok), StrSubstNo(IncorrectValueErr, SupplierPartyIdTok));
        Assert.AreEqual('0088', GetAttributeByPathWithError(TempXMLBuffer, SupplierPartyIdTok, 'schemeID'), StrSubstNo(IncorrectValueErr, SupplierPartyIdTok + '/@schemeID'));
        Assert.AreEqual(SupplierGLN(), GetNodeByPathWithError(TempXMLBuffer, SupplierLegalEntityIdTok), StrSubstNo(IncorrectValueErr, SupplierLegalEntityIdTok));
        Assert.AreEqual('0088', GetAttributeByPathWithError(TempXMLBuffer, SupplierLegalEntityIdTok, 'schemeID'), StrSubstNo(IncorrectValueErr, SupplierLegalEntityIdTok + '/@schemeID'));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyCustomerGLNWithSchemeID();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 588110] Customer GLN is exported with schemeID 0088 in XRechnung format
        Initialize();

        // [GIVEN] Create and Post Sales Invoice for a customer that uses GLN in electronic documents
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceForCustomerWithGLNAndShipToGLN(CustomerGLN(), ShipToGLN(), true));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Customer PartyIdentification ID is the GLN with schemeID = 0088
        Assert.AreEqual(CustomerGLN(), GetNodeByPathWithError(TempXMLBuffer, CustomerPartyIdTok), StrSubstNo(IncorrectValueErr, CustomerPartyIdTok));
        Assert.AreEqual('0088', GetAttributeByPathWithError(TempXMLBuffer, CustomerPartyIdTok, 'schemeID'), StrSubstNo(IncorrectValueErr, CustomerPartyIdTok + '/@schemeID'));
        Assert.AreEqual(CustomerGLN(), GetNodeByPathWithError(TempXMLBuffer, CustomerLegalEntityIdTok), StrSubstNo(IncorrectValueErr, CustomerLegalEntityIdTok));
        Assert.AreEqual('0088', GetAttributeByPathWithError(TempXMLBuffer, CustomerLegalEntityIdTok, 'schemeID'), StrSubstNo(IncorrectValueErr, CustomerLegalEntityIdTok + '/@schemeID'));
        Assert.AreEqual(ShipToGLN(), GetNodeByPathWithError(TempXMLBuffer, DeliveryLocationIdTok), StrSubstNo(IncorrectValueErr, DeliveryLocationIdTok));
        Assert.AreEqual('0088', GetAttributeByPathWithError(TempXMLBuffer, DeliveryLocationIdTok, 'schemeID'), StrSubstNo(IncorrectValueErr, DeliveryLocationIdTok + '/@schemeID'));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatFallsBackToCustomerGLNWhenShipToGLNIsBlank();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 646443] Customer GLN is used when the ship-to address GLN is blank
        Initialize();

        // [GIVEN] A customer with GLN and a ship-to address without GLN
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceForCustomerWithGLNAndShipToGLN(CustomerGLN(), '', true));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Delivery location uses the customer GLN with schemeID 0088
        VerifyGLNIdentifier(CustomerGLN(), TempXMLBuffer, DeliveryLocationIdTok);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatDoesNotExportCustomerGLNWhenDisabled();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 646443] Customer GLN is not exported in XRechnung format when GLN use is disabled
        Initialize();

        // [GIVEN] A customer and ship-to address with GLNs, but GLN use in electronic documents disabled
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceForCustomerWithGLNAndShipToGLN(CustomerGLN(), ShipToGLN(), false));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Customer party uses the VAT registration number and GLN identifiers are not exported
        Assert.AreEqual(
            GetBuyerVATRegistrationNo(SalesInvoiceHeader),
            GetNodeByPathWithError(TempXMLBuffer, CustomerPartyIdTok),
            StrSubstNo(IncorrectValueErr, CustomerPartyIdTok));
        VerifyNodeDoesNotExist(TempXMLBuffer, CustomerLegalEntityIdTok);
        VerifyNodeDoesNotExist(TempXMLBuffer, DeliveryLocationIdTok);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure ExportPostedSalesInvoiceInXRechnungFormatUsesSellToGLNForCustomerParty();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 646443] Sell-to GLN identifies the customer party and delivery
        Initialize();

        // [GIVEN] A posted sales invoice with different sell-to and bill-to customer GLNs
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithDifferentSellToAndBillToGLNs(CustomerGLN(), SupplierGLN()));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Customer party and delivery use sell-to GLN with schemeID 0088
        VerifyGLNIdentifier(CustomerGLN(), TempXMLBuffer, CustomerPartyIdTok);
        VerifyGLNIdentifier(CustomerGLN(), TempXMLBuffer, CustomerLegalEntityIdTok);
        VerifyGLNIdentifier(CustomerGLN(), TempXMLBuffer, DeliveryLocationIdTok);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifySupplierRegistrationNo()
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

        // [WHEN] Export XRechnung electronic document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Supplier tax identifier contains the Registration No. with FC tax scheme
        Assert.AreEqual(RegistrationNo, GetNodeByPathWithError(TempXMLBuffer, SupplierTaxSchemeTok + '/cbc:CompanyID'), StrSubstNo(IncorrectValueErr, SupplierTaxSchemeTok));
        Assert.AreEqual('FC', GetNodeByPathWithError(TempXMLBuffer, SupplierTaxSchemeTok + '/cac:TaxScheme/cbc:ID'), StrSubstNo(IncorrectValueErr, SupplierTaxSchemeTok));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyCustomerRegistrationNo()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        RegistrationNo: Text[50];
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 652557] Customer Registration No. is exported as the legal entity identifier when GLN and VAT ID are unavailable
        Initialize();

        // [GIVEN] A customer with a Registration No. longer than 20 characters but no GLN or VAT ID
        RegistrationNo := CopyStr(LibraryUtility.GenerateRandomAlphabeticText(30, 0), 1, MaxStrLen(RegistrationNo));
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceForCustomerWithRegistrationNo(RegistrationNo));

        // [WHEN] Export XRechnung electronic document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Customer legal entity identifier contains the Registration No.
        Assert.AreEqual(RegistrationNo, GetNodeByPathWithError(TempXMLBuffer, CustomerLegalEntityIdTok), StrSubstNo(IncorrectValueErr, CustomerLegalEntityIdTok));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceWithDirectDebitInXRechnungFormatVerifySupplierRegistrationNo()
    var
        SEPADirectDebitMandate: Record "SEPA Direct Debit Mandate";
        CustomerBankAccount: Record "Customer Bank Account";
        BankAccount: Record "Bank Account";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        CompanyBankAccountCode: Code[20];
        RegistrationNo: Text[20];
    begin
        // [SCENARIO] Supplier Registration No. is exported as the FC tax identifier for SEPA direct debit invoices when GLN and VAT ID are unavailable
        Initialize();

        // [GIVEN] Company "C" has a Registration No. but no GLN or VAT ID
        RegistrationNo := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(RegistrationNo));
        SetCompanyRegistrationNo(RegistrationNo);

        // [GIVEN] Posted Sales Invoice with a Payment Method for SEPA direct debit (59) and a company Bank Account with a Creditor No.
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithDirectDebit(SEPADirectDebitMandate, CustomerBankAccount, CompanyBankAccountCode));
        BankAccount.Get(CompanyBankAccountCode);

        // [WHEN] Export XRechnung electronic document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Supplier tax identifier contains the Registration No. with FC tax scheme
        Assert.AreEqual(RegistrationNo, GetNodeByPathWithError(TempXMLBuffer, SupplierTaxSchemeTok + '/cbc:CompanyID'), StrSubstNo(IncorrectValueErr, SupplierTaxSchemeTok));
        Assert.AreEqual('FC', GetNodeByPathWithError(TempXMLBuffer, SupplierTaxSchemeTok + '/cac:TaxScheme/cbc:ID'), StrSubstNo(IncorrectValueErr, SupplierTaxSchemeTok));

        // [THEN] Supplier party still contains the bank assigned creditor identifier (BT-90)
        VerifyDirectDebitCreditorNo(TempXMLBuffer, '/ubl:Invoice/cac:AccountingSupplierParty/cac:Party', BankAccount."Creditor No.");
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyCustomerGLNWithSchemeID();
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 588110] Customer GLN is exported with schemeID 0088 in XRechnung credit memo format
        Initialize();

        // [GIVEN] Create and Post Sales Cr. Memo for a customer that uses GLN in electronic documents
        SalesCrMemoHeader.Get(CreateAndPostSalesCrMemoForCustomerWithGLN(CustomerGLN()));

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] Customer and delivery identifiers contain the customer GLN with schemeID 0088
        Assert.AreEqual(CustomerGLN(), GetNodeByPathWithError(TempXMLBuffer, CreditMemoCustomerPartyIdTok), StrSubstNo(IncorrectValueErr, CreditMemoCustomerPartyIdTok));
        Assert.AreEqual('0088', GetAttributeByPathWithError(TempXMLBuffer, CreditMemoCustomerPartyIdTok, 'schemeID'), StrSubstNo(IncorrectValueErr, CreditMemoCustomerPartyIdTok + '/@schemeID'));
        Assert.AreEqual(CustomerGLN(), GetNodeByPathWithError(TempXMLBuffer, CreditMemoCustomerLegalEntityIdTok), StrSubstNo(IncorrectValueErr, CreditMemoCustomerLegalEntityIdTok));
        Assert.AreEqual('0088', GetAttributeByPathWithError(TempXMLBuffer, CreditMemoCustomerLegalEntityIdTok, 'schemeID'), StrSubstNo(IncorrectValueErr, CreditMemoCustomerLegalEntityIdTok + '/@schemeID'));
        Assert.AreEqual(CustomerGLN(), GetNodeByPathWithError(TempXMLBuffer, CreditMemoDeliveryLocationIdTok), StrSubstNo(IncorrectValueErr, CreditMemoDeliveryLocationIdTok));
        Assert.AreEqual('0088', GetAttributeByPathWithError(TempXMLBuffer, CreditMemoDeliveryLocationIdTok, 'schemeID'), StrSubstNo(IncorrectValueErr, CreditMemoDeliveryLocationIdTok + '/@schemeID'));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatWithGLNOnlyOmitsDeliveryAddress()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 9815] A delivery location with only a GLN exports the ID and no empty Address
        Initialize();

        // [GIVEN] Posted Sales Invoice for a customer that uses GLN, without ship-to address and "Shipment Date"
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceForCustomerWithGLNAndShipToGLN(CustomerGLN(), '', true));
        ClearShipToAddress(SalesInvoiceHeader);
        SalesInvoiceHeader."Shipment Date" := 0D;
        SalesInvoiceHeader.Modify(false);

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] DeliveryLocation holds the customer GLN, and neither an Address nor an ActualDeliveryDate is exported
        VerifyGLNIdentifier(CustomerGLN(), TempXMLBuffer, DeliveryLocationIdTok);
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceDeliveryAddressTok);
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceDeliveryTok + '/cbc:ActualDeliveryDate');
    end;

    #endregion

    #region ExtensibilityEvents
    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatUsesValuesFromBeforeInsertEvents()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        PartyName: Text[100];
        CustomerName: Text[100];
        ActualDeliveryDate: Date;
        DeliveryCity: Text[30];
        OrderReferenceID: Text[35];
        SalesOrderID: Code[20];
    begin
        // [SCENARIO] Values passed back by subscribers of the buyer, delivery and order reference events of a sales invoice are exported instead of the document values
        Initialize();

        // [GIVEN] Create and Post Sales Invoice.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));

        // [GIVEN] Subscribers pass back a buyer name, a registration name, an actual delivery date, a deliver-to city and the order references
        GenerateEventOverrideValues(SalesInvoiceHeader."Shipment Date", PartyName, CustomerName, ActualDeliveryDate, DeliveryCity, OrderReferenceID, SalesOrderID);
        LibraryEDocDE.ClearXRechnungOverrides();
        LibraryEDocDE.SetXRechnungValueOverrides(PartyName, CustomerName, ActualDeliveryDate, DeliveryCity, OrderReferenceID, SalesOrderID);

        // [WHEN] Export XRechnung Electronic Document.
        BindSubscription(LibraryEDocDE);
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);

        // [THEN] The values passed back by the subscribers are exported
        VerifyEventOverrideValues(TempXMLBuffer, '/ubl:Invoice', PartyName, CustomerName, ActualDeliveryDate, DeliveryCity, OrderReferenceID, SalesOrderID);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatKeepsElementsAddedByDeliveryAndOrderReferenceEvents()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        DeliveryPartyName: Text[100];
        DespatchDocumentID: Text[35];
    begin
        // [SCENARIO] A deliver-to party added to the delivery and a despatch advice reference added after the order reference of a sales invoice are exported at schema-valid positions
        Initialize();

        // [GIVEN] Create and Post Sales Invoice with a blank "Ship-to Name", so the export itself writes no deliver-to party.
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, Enum::"Sales Line Type"::Item, false));
        SalesInvoiceHeader."Ship-to Name" := '';
        SalesInvoiceHeader.Modify(false);

        // [GIVEN] Subscribers add a deliver-to party (BT-70) to the delivery and a despatch advice reference (BT-16) after the order reference
        DeliveryPartyName := CopyStr(LibraryUtility.GenerateRandomText(50), 1, MaxStrLen(DeliveryPartyName));
        DespatchDocumentID := LibraryUtility.GenerateGUID();
        LibraryEDocDE.ClearXRechnungOverrides();
        LibraryEDocDE.SetXRechnungAddedElements(DeliveryPartyName, DespatchDocumentID);

        // [WHEN] Export XRechnung Electronic Document, which validates it against the UBL schema.
        BindSubscription(LibraryEDocDE);
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);

        // [THEN] The deliver-to party is part of the delivery and the despatch advice reference directly follows the order reference
        VerifyEventAddedElements(TempXMLBuffer, '/ubl:Invoice', DeliveryPartyName, DespatchDocumentID);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatUsesValuesFromBeforeInsertEvents()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        PartyName: Text[100];
        CustomerName: Text[100];
        ActualDeliveryDate: Date;
        DeliveryCity: Text[30];
        OrderReferenceID: Text[35];
        SalesOrderID: Code[20];
    begin
        // [SCENARIO] Values passed back by subscribers of the buyer, delivery and order reference events of a sales cr. memo are exported instead of the document values
        Initialize();

        // [GIVEN] Create and Post sales cr. memo.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));

        // [GIVEN] Subscribers pass back a buyer name, a registration name, an actual delivery date, a deliver-to city and the order references
        GenerateEventOverrideValues(SalesCrMemoHeader."Shipment Date", PartyName, CustomerName, ActualDeliveryDate, DeliveryCity, OrderReferenceID, SalesOrderID);
        LibraryEDocDE.ClearXRechnungOverrides();
        LibraryEDocDE.SetXRechnungValueOverrides(PartyName, CustomerName, ActualDeliveryDate, DeliveryCity, OrderReferenceID, SalesOrderID);

        // [WHEN] Export XRechnung Electronic Document.
        BindSubscription(LibraryEDocDE);
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);

        // [THEN] The values passed back by the subscribers are exported
        VerifyEventOverrideValues(TempXMLBuffer, '/ns0:CreditNote', PartyName, CustomerName, ActualDeliveryDate, DeliveryCity, OrderReferenceID, SalesOrderID);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatKeepsElementsAddedByDeliveryAndOrderReferenceEvents()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        DeliveryPartyName: Text[100];
        DespatchDocumentID: Text[35];
    begin
        // [SCENARIO] A deliver-to party added to the delivery and a despatch advice reference added after the order reference of a sales cr. memo are exported at schema-valid positions
        Initialize();

        // [GIVEN] Create and Post sales cr. memo with a blank "Ship-to Name", so the export itself writes no deliver-to party.
        SalesCrMemoHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::"Credit Memo", Enum::"Sales Line Type"::Item, false));
        SalesCrMemoHeader."Ship-to Name" := '';
        SalesCrMemoHeader.Modify(false);

        // [GIVEN] Subscribers add a deliver-to party (BT-70) to the delivery and a despatch advice reference (BT-16) after the order reference
        DeliveryPartyName := CopyStr(LibraryUtility.GenerateRandomText(50), 1, MaxStrLen(DeliveryPartyName));
        DespatchDocumentID := LibraryUtility.GenerateGUID();
        LibraryEDocDE.ClearXRechnungOverrides();
        LibraryEDocDE.SetXRechnungAddedElements(DeliveryPartyName, DespatchDocumentID);

        // [WHEN] Export XRechnung Electronic Document, which validates it against the UBL schema.
        BindSubscription(LibraryEDocDE);
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);

        // [THEN] The deliver-to party is part of the delivery and the despatch advice reference directly follows the order reference
        VerifyEventAddedElements(TempXMLBuffer, '/ns0:CreditNote', DeliveryPartyName, DespatchDocumentID);
    end;
    #endregion

    #region PurchaseInvoice
    [Test]
    procedure ReleasePurchaseInvoiceInXRechnungFormat();
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        // [SCENARIO] Release purchase invoice regardless if XRechnung format is setup with customer reference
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
    procedure ReleasePurchaseCreditMemoInXRechnungFormat();
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        // [SCENARIO] Release purchase credit memo regardless if XRechnung format is setup with customer reference
        Initialize();

        // [GIVEN] Set Buyer reference = customer reference
        SetBuyerReferenceMandatory();

        // [WHEN] Create and release Purchase credit Memo
        CreatePurchDocument(PurchaseHeader, "Purchase Document Type"::"Credit Memo");
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);

        // [THEN] No error occurs
    end;
    #endregion

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyUnsupportedAttachmentIsSkipped();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        RecRef: RecordRef;
        CSVText: Text;
    begin
        // [SCENARIO] Attachments with unsupported MIME types are not exported in XRechnung format
        Initialize();

        // [GIVEN] Create and Post Sales Invoice
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, "Sales Line Type"::Item, false));
        RecRef.GetTable(SalesInvoiceHeader);

        // [GIVEN] Create one supported CSV attachment and one unsupported TXT attachment
        CSVText := CreateCSVDocumentAttachment(RecRef, 'data.csv');
        CreateDocumentAttachment(RecRef, 'report.txt', 'Some text content');

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Only the CSV attachment (supported) is present; TXT is skipped
        VerifyAdditionalDocumentReferenceCount(TempXMLBuffer, 1);
        VerifyCSVAttachmentInXML(TempXMLBuffer, 'data.csv', 'text/csv', CSVText);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatExportsOdsButSkipsXlsAndOtsAttachments();
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        Base64Convert: Codeunit "Base64 Convert";
        RecRef: RecordRef;
    begin
        // [SCENARIO] An .ods attachment is exported with the OpenDocument spreadsheet MIME code; .xls and .ots attachments are skipped
        Initialize();

        // [GIVEN] No PDF of the invoice is embedded in the export
        SetEdocumentServiceEmbedPDFInExport(false);

        // [GIVEN] Posted sales invoice with the attachments "sheet.ods", "legacy.xls" and "template.ots"
        SalesInvoiceHeader.Get(CreateAndPostSalesDocument("Sales Document Type"::Invoice, "Sales Line Type"::Item, false));
        RecRef.GetTable(SalesInvoiceHeader);
        CreateDocumentAttachment(RecRef, 'sheet.ods', 'ods content');
        CreateDocumentAttachmentWithExtension(SalesInvoiceHeader, 'legacy', 'xls', 'xls content');
        CreateDocumentAttachment(RecRef, 'template.ots', 'ots content');

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Only "sheet.ods" is present, with the OpenDocument spreadsheet MIME code
        VerifyAdditionalDocumentReferenceCount(TempXMLBuffer, 1);
        VerifyAttachmentInXML(TempXMLBuffer, 'sheet.ods', 'application/vnd.oasis.opendocument.spreadsheet', Base64Convert.ToBase64('ods content'));
    end;

    #region TwoDecimalPlaces
    [Test]
    procedure FormatDecimalWithTwoDecimalPlacesFlagReturnsTrailingZero();
    begin
        // [SCENARIO] FormatDecimal with IncludeDecimalPlaces = true always formats amount with exactly two decimal places
        Initialize();

        // [WHEN/THEN] A value with one significant decimal place gets the trailing zero
        Assert.AreEqual('1.10', ExportXRechnungDocument.FormatDecimal(1.1, true), 'FormatDecimal(1.1, true) should return ''1.10''');
        // [WHEN/THEN] A whole number gets two decimal zeros
        Assert.AreEqual('1.00', ExportXRechnungDocument.FormatDecimal(1, true), 'FormatDecimal(1, true) should return ''1.00''');
        // [WHEN/THEN] A value with two decimal places is unchanged
        Assert.AreEqual('1.23', ExportXRechnungDocument.FormatDecimal(1.23, true), 'FormatDecimal(1.23, true) should return ''1.23''');
    end;

    [Test]
    procedure FormatDecimalWithoutTwoDecimalPlacesFlagNoTrailingZero();
    begin
        // [SCENARIO] FormatDecimal with IncludeDecimalPlaces = false uses the default format without trailing zeros
        Initialize();

        // [WHEN/THEN] A value with one significant decimal place has no trailing zero
        Assert.AreEqual('1.1', ExportXRechnungDocument.FormatDecimal(1.1, false), 'FormatDecimal(1.1, false) should return ''1.1''');
        // [WHEN/THEN] A whole number has no decimal places
        Assert.AreEqual('1', ExportXRechnungDocument.FormatDecimal(1, false), 'FormatDecimal(1, false) should return ''1''');
        // [WHEN/THEN] A value with two decimal places is unchanged
        Assert.AreEqual('1.23', ExportXRechnungDocument.FormatDecimal(1.23, false), 'FormatDecimal(1.23, false) should return ''1.23''');
    end;

    [Test]
    procedure FormatDecimalUnlimitedWithMinTwoDecimalsReturnsTrailingZero();
    begin
        // [SCENARIO] FormatDecimalUnlimited with IncludeMinTwoDecimals = true ensures minimum two decimal places while preserving extended precision
        Initialize();

        // [WHEN/THEN] A value with one significant decimal place gets the trailing zero
        Assert.AreEqual('1.10', ExportXRechnungDocument.FormatDecimalUnlimited(1.1, true), 'FormatDecimalUnlimited(1.1, true) should return ''1.10''');
        // [WHEN/THEN] A whole number gets two decimal zeros
        Assert.AreEqual('1.00', ExportXRechnungDocument.FormatDecimalUnlimited(1, true), 'FormatDecimalUnlimited(1, true) should return ''1.00''');
        // [WHEN/THEN] A value with two decimal places is unchanged
        Assert.AreEqual('1.23', ExportXRechnungDocument.FormatDecimalUnlimited(1.23, true), 'FormatDecimalUnlimited(1.23, true) should return ''1.23''');
        // [WHEN/THEN] A value with extended decimal places preserves full precision
        Assert.AreEqual('5.12345', ExportXRechnungDocument.FormatDecimalUnlimited(5.12345, true), 'FormatDecimalUnlimited(5.12345, true) should return ''5.12345''');
    end;

    [Test]
    procedure FormatDecimalUnlimitedWithoutMinTwoDecimalsUnbounded();
    begin
        // [SCENARIO] FormatDecimalUnlimited with IncludeMinTwoDecimals = false uses unlimited precision without minimum decimal places
        Initialize();

        // [WHEN/THEN] A value with one significant decimal place has no trailing zero
        Assert.AreEqual('1.1', ExportXRechnungDocument.FormatDecimalUnlimited(1.1, false), 'FormatDecimalUnlimited(1.1, false) should return ''1.1''');
        // [WHEN/THEN] A whole number has no decimal places
        Assert.AreEqual('1', ExportXRechnungDocument.FormatDecimalUnlimited(1, false), 'FormatDecimalUnlimited(1, false) should return ''1''');
        // [WHEN/THEN] A value with two decimal places is unchanged
        Assert.AreEqual('1.23', ExportXRechnungDocument.FormatDecimalUnlimited(1.23, false), 'FormatDecimalUnlimited(1.23, false) should return ''1.23''');
        // [WHEN/THEN] A value with extended decimal places preserves full precision
        Assert.AreEqual('5.12345', ExportXRechnungDocument.FormatDecimalUnlimited(5.12345, false), 'FormatDecimalUnlimited(5.12345, false) should return ''5.12345''');
    end;
    #endregion

    #region SellerContact
    [Test]
    procedure CheckSalesInvoiceInXRechnungFormatSalespersonWithoutName();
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
    procedure CheckSalesInvoiceInXRechnungFormatSalespersonWithoutPhoneNo();
    var
        SalespersonPurchaser: Record "Salesperson/Purchaser";
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO 8416] Posting is blocked when the assigned salesperson has no Phone No.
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
    procedure CheckSalesInvoiceInXRechnungFormatSalespersonWithoutEmail();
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
    procedure CheckSalesInvoiceInXRechnungFormatSalespersonWithCompleteContact();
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
    procedure CheckSalesInvoiceInXRechnungFormatNoSalespersonCompanyInfoWithoutContactPerson();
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
    procedure CheckSalesInvoiceInXRechnungFormatNoSalespersonCompanyInfoWithoutPhoneNo();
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
    procedure CheckSalesInvoiceInXRechnungFormatCompanyInfoWithoutEmail();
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
    procedure CheckSalesInvoiceInXRechnungFormatNoSalespersonCompanyInfoComplete();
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
    procedure CheckSalesInvoiceInXRechnungFormatDeletedSalespersonFallsBackToCompanyInfo();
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
    procedure CheckServiceInvoiceInXRechnungFormatSalespersonWithoutPhoneNo();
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

    [Test]
    procedure CheckServiceInvoiceInXRechnungFormatNoSalespersonCompanyInfoWithoutPhoneNo();
    var
        CompanyInfo: Record "Company Information";
        ServiceHeader: Record "Service Header";
    begin
        // [SCENARIO 8416] The seller contact check also applies to service documents without a salesperson.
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
    #endregion

    #region ItemCharge
    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyDocumentLevelItemChargeAllowanceCharge()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ChargeSalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] An item charge classified as a document level allowance/charge is exported as cac:AllowanceCharge under the invoice instead of as an invoice line
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales invoice with two item lines and one item charge assigned to both of them
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithItemCharge(2, 2, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeInvoiceLine(SalesInvoiceHeader, ChargeSalesInvoiceLine);

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] A document level charge is exported with the amount and the VAT category of the item charge
        Path := DocumentAllowanceChargeTok + '/cbc:ChargeIndicator';
        Assert.AreEqual('true', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentAllowanceChargeTok + '/cbc:Amount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentAllowanceChargeTok + '/cac:TaxCategory/cbc:ID';
        Assert.AreEqual(TaxCategoryStandardTok, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentAllowanceChargeTok + '/cac:TaxCategory/cbc:Percent';
        Assert.AreEqual(ExportXRechnungDocument.FormatFiveDecimal(ChargeSalesInvoiceLine."VAT %"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The item charge is no longer exported as an invoice line
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'Only the item lines must be exported as invoice lines.');
        Assert.IsFalse(NodeValueExists(TempXMLBuffer, InvoiceLineTok + '/cac:Item/cac:SellersItemIdentification/cbc:ID', ItemChargeNo), 'The item charge must not be exported as an invoice line.');

        // [THEN] The charge is not repeated as a line level allowance/charge
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, InvoiceLineAllowanceChargeTok), 'A document level charge must not be exported inside an invoice line.');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyDocumentLevelItemChargeReason()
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

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The reason code and the reason text of the item charge are exported
        Path := DocumentAllowanceChargeTok + '/cbc:AllowanceChargeReasonCode';
        Assert.AreEqual(ItemChargeReasonCodeTok, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentAllowanceChargeTok + '/cbc:AllowanceChargeReason';
        Assert.AreEqual(ItemChargeReasonTextTok, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyDocumentLevelItemChargeReasonFallsBackToDescription()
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

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The description of the item charge line is exported as the reason
        Path := DocumentAllowanceChargeTok + '/cbc:AllowanceChargeReason';
        Assert.AreEqual(ChargeSalesInvoiceLine.Description, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] No empty reason code is exported
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, DocumentAllowanceChargeTok + '/cbc:AllowanceChargeReasonCode'), 'An item charge without a reason code must not export an empty reason code.');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyDocumentLevelItemChargeReasonFallsBackToItemChargeNo()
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

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The code of the item charge is exported as the reason
        Path := DocumentAllowanceChargeTok + '/cbc:AllowanceChargeReason';
        Assert.AreEqual(ItemChargeNo, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyDocumentLevelItemChargeWithReasonCodeOnlyKeepsTheReasonCode()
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

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The reason code of the item charge is exported
        Path := DocumentAllowanceChargeTok + '/cbc:AllowanceChargeReasonCode';
        Assert.AreEqual(ItemChargeReasonCodeTok, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The code of the item charge is not exported as the reason
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, DocumentAllowanceChargeTok + '/cbc:AllowanceChargeReason'), 'An item charge with a reason code must not fall back to the item charge code as the reason.');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyLineLevelItemChargeAllowanceCharge()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ChargeSalesInvoiceLine: Record "Sales Invoice Line";
        ItemSalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] An item charge classified as a line level allowance/charge is exported inside the invoice line it is assigned to
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales invoice with one item line and an item charge with the same VAT assigned to that line
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithItemCharge(1, 1, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeInvoiceLine(SalesInvoiceHeader, ChargeSalesInvoiceLine);
        GetItemInvoiceLine(SalesInvoiceHeader, ItemSalesInvoiceLine);

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The charge is exported inside the invoice line of the assigned line
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'The item charge must not be exported as a separate invoice line.');
        Path := InvoiceLineTok + '/cbc:ID';
        Assert.AreEqual(Format(ItemSalesInvoiceLine."Line No."), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := InvoiceLineAllowanceChargeTok + '/cbc:ChargeIndicator';
        Assert.AreEqual('true', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := InvoiceLineAllowanceChargeTok + '/cbc:Amount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The line level allowance/charge carries no VAT category, because the VAT category of the invoice line applies
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, InvoiceLineAllowanceChargeTok + '/cac:TaxCategory/cbc:ID'), 'A line level allowance/charge must not carry its own VAT category.');

        // [THEN] The charge is not repeated as a document level allowance/charge
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, DocumentAllowanceChargeTok), 'A line level charge must not be exported as a document level allowance/charge.');

        // [THEN] The net amount of the invoice line includes the charge
        Path := InvoiceLineTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(ItemSalesInvoiceLine.Amount + ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyLineLevelItemChargeOnlyAffectsTheAssignedLine()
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

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] Exactly one invoice line carries the allowance/charge
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'The item charge must not be exported as a separate invoice line.');
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, InvoiceLineAllowanceChargeTok), 'The charge must be exported in the assigned invoice line only.');

        // [THEN] Only the assigned invoice line reports the charge in its net amount
        Path := InvoiceLineTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(AssignedLineAmount + ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(UnassignedLineAmount), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyItemChargeInvoiceLineUsesFallbackQuantityAndUnitCode()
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

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The item charge is exported as an invoice line
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'The item charge must be exported as an invoice line.');
        Path := InvoiceLineTok + '/cbc:ID';
        Assert.AreEqual(Format(ChargeSalesInvoiceLine."Line No."), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The invoice line of the item charge carries quantity 1 and the unit code C62
        Path := InvoiceLineTok + '/cbc:InvoicedQuantity';
        Assert.AreEqual('1', GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(UnitCodeOneTok, GetLastAttributeByPathWithError(TempXMLBuffer, Path, 'unitCode'), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The unit price of the invoice line matches the net amount, so that quantity times price stays the net amount of the line
        Path := InvoiceLineTok + '/cac:Price/cbc:PriceAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(ChargeSalesInvoiceLine.Amount), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The item line keeps its own quantity and unit code
        Path := InvoiceLineTok + '/cbc:InvoicedQuantity';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(ItemSalesInvoiceLine.Quantity), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(ExportXRechnungDocument.GetUoMCode(ItemSalesInvoiceLine."Unit of Measure Code"), GetAttributeByPathWithError(TempXMLBuffer, Path, 'unitCode'), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyItemChargeInvoiceLineUsesUnitCodeOfItemCharge()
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

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The invoice line of the item charge carries the unit code of the item charge
        Path := InvoiceLineTok + '/cbc:InvoicedQuantity';
        Assert.AreEqual(UnitCodeHourTok, GetLastAttributeByPathWithError(TempXMLBuffer, Path, 'unitCode'), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyNegativeItemChargeInvoiceLineUsesNegativeQuantity()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ChargeSalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] A negative item charge exported as a regular invoice line reports a negative quantity and a positive unit price, so that the exported document satisfies BR-27
        Initialize();

        // [GIVEN] A service that forces item charges into an invoice line with a unit code
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::"Line with Unit Code");

        // [GIVEN] A posted sales invoice with one item line and a negative item charge assigned to that line
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithItemCharge(1, 2, -LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeInvoiceLine(SalesInvoiceHeader, ChargeSalesInvoiceLine);
        Assert.IsTrue(ChargeSalesInvoiceLine.Amount < 0, 'The scenario requires a negative item charge amount.');

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The item charge is exported as an invoice line
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'The item charge must be exported as an invoice line.');
        Path := InvoiceLineTok + '/cbc:ID';
        Assert.AreEqual(Format(ChargeSalesInvoiceLine."Line No."), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The invoice line of the item charge reports the negative fallback quantity with the fallback unit code
        Path := InvoiceLineTok + '/cbc:InvoicedQuantity';
        Assert.AreEqual('-1', GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(UnitCodeOneTok, GetLastAttributeByPathWithError(TempXMLBuffer, Path, 'unitCode'), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The unit price of the invoice line is not negative, because the item net price must never be negative
        Path := InvoiceLineTok + '/cac:Price/cbc:PriceAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(-ChargeSalesInvoiceLine.Amount), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The net amount of the invoice line stays negative
        Path := InvoiceLineTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(ChargeSalesInvoiceLine.Amount), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The quantity of the invoice line times its unit price stays the net amount of the line
        VerifyLastLineAmountMatchesQuantityTimesPrice(
            TempXMLBuffer, InvoiceLineTok + '/cbc:InvoicedQuantity', InvoiceLineTok + '/cac:Price/cbc:PriceAmount', InvoiceLineTok + '/cbc:LineExtensionAmount');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyNegativeItemChargeIsExportedAsAllowance()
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

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The charge is exported as an allowance with a positive amount
        Path := DocumentAllowanceChargeTok + '/cbc:ChargeIndicator';
        Assert.AreEqual('false', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentAllowanceChargeTok + '/cbc:Amount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(-ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The allowance is reported in the allowance total and not in the charge total
        SalesInvoiceHeader.CalcFields(Amount, "Amount Including VAT");
        Path := LegalMonetaryTotalTok + '/cbc:AllowanceTotalAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(-ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, LegalMonetaryTotalTok + '/cbc:ChargeTotalAmount'), 'A negative item charge must not be reported as a charge total.');

        // [THEN] The totals stay consistent
        Path := LegalMonetaryTotalTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesInvoiceHeader.Amount - ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := LegalMonetaryTotalTok + '/cbc:TaxExclusiveAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesInvoiceHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyForcedLineLevelItemChargeWithoutTargetLineIsDocumentLevel()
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

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The charge is exported at document level instead of inside an invoice line
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, InvoiceLineAllowanceChargeTok), 'An unresolved line level charge must not be exported inside an invoice line.');
        Path := DocumentAllowanceChargeTok + '/cbc:Amount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The charge is not exported as an invoice line either
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'Only the item lines must be exported as invoice lines.');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyChargeOnlyInvoiceKeepsInvoiceLine()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
    begin
        // [SCENARIO] A posted sales invoice whose only line is an item charge keeps that line as an invoice line even when the service forces a document level allowance/charge, so that the exported document satisfies BR-16
        Initialize();

        // [GIVEN] A service that forces item charges into a document level allowance/charge
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::"Document Allowance/Charge");

        // [GIVEN] A posted sales invoice that only contains an item charge assigned to an earlier shipment
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithShipmentChargeOnly(ItemChargeNo));

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The charge is exported as the only invoice line
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'The item charge must be exported as an invoice line, so that the document keeps at least one invoice line.');
        Assert.IsTrue(NodeValueExists(TempXMLBuffer, InvoiceLineTok + '/cac:Item/cac:SellersItemIdentification/cbc:ID', ItemChargeNo), 'The exported invoice line must be the item charge.');

        // [THEN] The charge is not exported as an allowance/charge
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, DocumentAllowanceChargeTok), 'The item charge must not be exported as a document level allowance/charge.');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyTotalsWithDocumentLevelItemCharge()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ChargeSalesInvoiceLine: Record "Sales Invoice Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] Moving an item charge out of the invoice lines keeps the document totals and the tax subtotals consistent
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales invoice with two item lines and one item charge assigned to both of them
        SalesInvoiceHeader.Get(CreateAndPostSalesInvoiceWithItemCharge(2, 2, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeInvoiceLine(SalesInvoiceHeader, ChargeSalesInvoiceLine);
        SalesInvoiceHeader.CalcFields(Amount, "Amount Including VAT");

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The sum of the invoice lines no longer contains the charge and the charge is reported as the charge total
        Path := LegalMonetaryTotalTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesInvoiceHeader.Amount - ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := LegalMonetaryTotalTok + '/cbc:ChargeTotalAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(ChargeSalesInvoiceLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, LegalMonetaryTotalTok + '/cbc:AllowanceTotalAmount'), 'A positive item charge must not be reported as an allowance total.');

        // [THEN] The exported invoice lines add up to the reported line extension amount
        Assert.AreEqual(
            SalesInvoiceHeader.Amount - ChargeSalesInvoiceLine.Amount, SumNodeValuesByPath(TempXMLBuffer, InvoiceLineTok + '/cbc:LineExtensionAmount'),
            'The exported invoice lines must add up to the reported line extension amount.');

        // [THEN] The remaining document totals are unchanged
        Path := LegalMonetaryTotalTok + '/cbc:TaxExclusiveAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesInvoiceHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := LegalMonetaryTotalTok + '/cbc:TaxInclusiveAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesInvoiceHeader."Amount Including VAT"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := LegalMonetaryTotalTok + '/cbc:PayableAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesInvoiceHeader."Amount Including VAT"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The tax subtotal still covers the charge
        Path := TaxTotalPathTok + '/cbc:TaxAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesInvoiceHeader."Amount Including VAT" - SalesInvoiceHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := TaxTotalPathTok + '/cac:TaxSubtotal/cbc:TaxableAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesInvoiceHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyTotalsWithLineLevelItemCharge()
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

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The charge is exported inside the invoice line it is assigned to
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'The item charge must not be exported as a separate invoice line.');
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, InvoiceLineAllowanceChargeTok), 'The item charge must be exported as a line level allowance/charge.');

        // [THEN] The line extension amount still contains the charge and no charge total is reported
        Path := LegalMonetaryTotalTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesInvoiceHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, LegalMonetaryTotalTok + '/cbc:ChargeTotalAmount'), 'A line level charge must not be reported as a charge total.');
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, LegalMonetaryTotalTok + '/cbc:AllowanceTotalAmount'), 'A line level charge must not be reported as an allowance total.');

        // [THEN] The exported invoice lines add up to the reported line extension amount
        Assert.AreEqual(
            SalesInvoiceHeader.Amount, SumNodeValuesByPath(TempXMLBuffer, InvoiceLineTok + '/cbc:LineExtensionAmount'),
            'The exported invoice lines must add up to the reported line extension amount.');

        // [THEN] The remaining document totals are unchanged
        Path := LegalMonetaryTotalTok + '/cbc:TaxExclusiveAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesInvoiceHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := LegalMonetaryTotalTok + '/cbc:PayableAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesInvoiceHeader."Amount Including VAT"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The tax subtotal still covers the charge
        Path := TaxTotalPathTok + '/cac:TaxSubtotal/cbc:TaxableAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesInvoiceHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyDocumentLevelItemChargeAllowanceCharge()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] An item charge of a posted sales credit memo classified as a document level allowance/charge is exported as cac:AllowanceCharge under the credit note instead of as a credit note line
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales credit memo with two item lines and one item charge assigned to both of them
        SalesCrMemoHeader.Get(CreateAndPostSalesCrMemoWithItemCharge(2, 2, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeCrMemoLine(SalesCrMemoHeader, ChargeSalesCrMemoLine);

        // [THEN] The item charge line of the credit memo carries a positive amount, so that a charge on a credit note keeps the charge indicator of an invoice
        Assert.IsTrue(ChargeSalesCrMemoLine.Amount > 0, 'The scenario requires a positive item charge amount on the credit memo.');

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] A document level charge is exported with the amount and the VAT category of the item charge
        Path := CrMemoDocumentAllowanceChargeTok + '/cbc:ChargeIndicator';
        Assert.AreEqual('true', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := CrMemoDocumentAllowanceChargeTok + '/cbc:Amount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(ChargeSalesCrMemoLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := CrMemoDocumentAllowanceChargeTok + '/cac:TaxCategory/cbc:ID';
        Assert.AreEqual(TaxCategoryStandardTok, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := CrMemoDocumentAllowanceChargeTok + '/cac:TaxCategory/cbc:Percent';
        Assert.AreEqual(ExportXRechnungDocument.FormatFiveDecimal(ChargeSalesCrMemoLine."VAT %"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The reason text and the reason code of the item charge line are exported
        Path := CrMemoDocumentAllowanceChargeTok + '/cbc:AllowanceChargeReason';
        Assert.AreEqual(ChargeSalesCrMemoLine.Description, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The item charge is no longer exported as a credit note line
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, CrMemoLineTok), 'Only the item lines must be exported as credit note lines.');
        Assert.IsFalse(NodeValueExists(TempXMLBuffer, CrMemoLineTok + '/cac:Item/cac:SellersItemIdentification/cbc:ID', ItemChargeNo), 'The item charge must not be exported as a credit note line.');

        // [THEN] The charge is not repeated as a line level allowance/charge
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, CrMemoLineAllowanceChargeTok), 'A document level charge must not be exported inside a credit note line.');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyDocumentLevelItemChargeReasonFallsBackToItemChargeNo()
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

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The code of the item charge is exported as the reason
        Path := CrMemoDocumentAllowanceChargeTok + '/cbc:AllowanceChargeReason';
        Assert.AreEqual(ItemChargeNo, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyDocumentLevelItemChargeWithReasonCodeOnlyKeepsTheReasonCode()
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

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The reason code of the item charge is exported
        Path := CrMemoDocumentAllowanceChargeTok + '/cbc:AllowanceChargeReasonCode';
        Assert.AreEqual(ItemChargeReasonCodeTok, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The code of the item charge is not exported as the reason
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, CrMemoDocumentAllowanceChargeTok + '/cbc:AllowanceChargeReason'), 'An item charge with a reason code must not fall back to the item charge code as the reason.');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyLineLevelItemChargeAllowanceCharge()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line";
        ItemSalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] An item charge of a posted sales credit memo classified as a line level allowance/charge is exported inside the credit note line it is assigned to
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales credit memo with one item line and an item charge with the same VAT assigned to that line
        SalesCrMemoHeader.Get(CreateAndPostSalesCrMemoWithItemCharge(1, 1, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeCrMemoLine(SalesCrMemoHeader, ChargeSalesCrMemoLine);
        GetItemCrMemoLine(SalesCrMemoHeader, ItemSalesCrMemoLine);

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The charge is exported inside the credit note line of the assigned line
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, CrMemoLineTok), 'The item charge must not be exported as a separate credit note line.');
        Path := CrMemoLineTok + '/cbc:ID';
        Assert.AreEqual(Format(ItemSalesCrMemoLine."Line No."), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := CrMemoLineAllowanceChargeTok + '/cbc:ChargeIndicator';
        Assert.AreEqual('true', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := CrMemoLineAllowanceChargeTok + '/cbc:Amount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(ChargeSalesCrMemoLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The line level allowance/charge carries no VAT category, because the VAT category of the credit note line applies
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, CrMemoLineAllowanceChargeTok + '/cac:TaxCategory/cbc:ID'), 'A line level allowance/charge must not carry its own VAT category.');

        // [THEN] The charge is not repeated as a document level allowance/charge
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, CrMemoDocumentAllowanceChargeTok), 'A line level charge must not be exported as a document level allowance/charge.');

        // [THEN] The net amount of the credit note line includes the charge
        Path := CrMemoLineTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(ItemSalesCrMemoLine.Amount + ChargeSalesCrMemoLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyItemChargeCrMemoLineUsesFallbackQuantityAndUnitCode()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] An item charge of a posted sales credit memo exported as a regular credit note line carries quantity 1 and the unit code C62, never an empty unit code
        Initialize();

        // [GIVEN] A service that forces item charges into a document line with a unit code
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::"Line with Unit Code");

        // [GIVEN] A posted sales credit memo with one item line and an item charge of quantity 2 assigned to that line
        SalesCrMemoHeader.Get(CreateAndPostSalesCrMemoWithItemCharge(1, 2, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeCrMemoLine(SalesCrMemoHeader, ChargeSalesCrMemoLine);
        Assert.AreEqual(2, ChargeSalesCrMemoLine.Quantity, 'The scenario requires an item charge quantity that differs from the fallback quantity.');
        Assert.AreEqual('', ChargeSalesCrMemoLine."Unit of Measure Code", 'The scenario requires an item charge line without a unit of measure.');

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The item charge is exported as a credit note line
        Assert.AreEqual(2, GetNodeCountByPath(TempXMLBuffer, CrMemoLineTok), 'The item charge must be exported as a credit note line.');
        Path := CrMemoLineTok + '/cbc:ID';
        Assert.AreEqual(Format(ChargeSalesCrMemoLine."Line No."), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The credit note line of the item charge carries quantity 1 and the unit code C62
        Path := CrMemoLineTok + '/cbc:CreditedQuantity';
        Assert.AreEqual('1', GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(UnitCodeOneTok, GetLastAttributeByPathWithError(TempXMLBuffer, Path, 'unitCode'), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The unit price of the credit note line matches the net amount, so that quantity times price stays the net amount of the line
        Path := CrMemoLineTok + '/cac:Price/cbc:PriceAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(ChargeSalesCrMemoLine.Amount), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] No allowance/charge is exported for the item charge
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, CrMemoDocumentAllowanceChargeTok), 'An item charge exported as a credit note line must not be exported as an allowance/charge.');
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, CrMemoLineAllowanceChargeTok), 'An item charge exported as a credit note line must not be exported as an allowance/charge.');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyNegativeItemChargeCrMemoLineUsesNegativeQuantity()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] A negative item charge of a posted sales credit memo exported as a regular credit note line reports a negative quantity and a positive unit price, so that the exported document satisfies BR-27
        Initialize();

        // [GIVEN] A service that forces item charges into a document line with a unit code
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::"Line with Unit Code");

        // [GIVEN] A posted sales credit memo with one item line and a negative item charge assigned to that line
        SalesCrMemoHeader.Get(CreateAndPostSalesCrMemoWithItemCharge(1, 2, -LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeCrMemoLine(SalesCrMemoHeader, ChargeSalesCrMemoLine);
        Assert.IsTrue(ChargeSalesCrMemoLine.Amount < 0, 'The scenario requires a negative item charge amount.');

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The credit note line of the item charge reports the negative fallback quantity with the fallback unit code
        Path := CrMemoLineTok + '/cbc:CreditedQuantity';
        Assert.AreEqual('-1', GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(UnitCodeOneTok, GetLastAttributeByPathWithError(TempXMLBuffer, Path, 'unitCode'), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The unit price of the credit note line is not negative, because the item net price must never be negative
        Path := CrMemoLineTok + '/cac:Price/cbc:PriceAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(-ChargeSalesCrMemoLine.Amount), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The quantity of the credit note line times its unit price stays the net amount of the line
        VerifyLastLineAmountMatchesQuantityTimesPrice(
            TempXMLBuffer, CrMemoLineTok + '/cbc:CreditedQuantity', CrMemoLineTok + '/cac:Price/cbc:PriceAmount', CrMemoLineTok + '/cbc:LineExtensionAmount');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyNegativeItemChargeIsExportedAsAllowance()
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

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The charge is exported as an allowance with a positive amount
        Path := CrMemoDocumentAllowanceChargeTok + '/cbc:ChargeIndicator';
        Assert.AreEqual('false', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := CrMemoDocumentAllowanceChargeTok + '/cbc:Amount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(-ChargeSalesCrMemoLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The allowance is reported in the allowance total and not in the charge total
        SalesCrMemoHeader.CalcFields(Amount, "Amount Including VAT");
        Path := CrMemoLegalMonetaryTotalTok + '/cbc:AllowanceTotalAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(-ChargeSalesCrMemoLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, CrMemoLegalMonetaryTotalTok + '/cbc:ChargeTotalAmount'), 'A negative item charge must not be reported as a charge total.');

        // [THEN] The totals stay consistent
        Path := CrMemoLegalMonetaryTotalTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesCrMemoHeader.Amount - ChargeSalesCrMemoLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := CrMemoLegalMonetaryTotalTok + '/cbc:TaxExclusiveAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesCrMemoHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyTotalsWithDocumentLevelItemCharge()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        ChargeSalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] Moving an item charge out of the credit note lines keeps the document totals and the tax subtotals consistent
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales credit memo with two item lines and one item charge assigned to both of them
        SalesCrMemoHeader.Get(CreateAndPostSalesCrMemoWithItemCharge(2, 2, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        GetChargeCrMemoLine(SalesCrMemoHeader, ChargeSalesCrMemoLine);
        SalesCrMemoHeader.CalcFields(Amount, "Amount Including VAT");

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The sum of the credit note lines no longer contains the charge and the charge is reported as the charge total
        Path := CrMemoLegalMonetaryTotalTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesCrMemoHeader.Amount - ChargeSalesCrMemoLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := CrMemoLegalMonetaryTotalTok + '/cbc:ChargeTotalAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(ChargeSalesCrMemoLine.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, CrMemoLegalMonetaryTotalTok + '/cbc:AllowanceTotalAmount'), 'A positive item charge must not be reported as an allowance total.');

        // [THEN] The exported credit note lines add up to the reported line extension amount
        Assert.AreEqual(
            SalesCrMemoHeader.Amount - ChargeSalesCrMemoLine.Amount, SumNodeValuesByPath(TempXMLBuffer, CrMemoLineTok + '/cbc:LineExtensionAmount'),
            'The exported credit note lines must add up to the reported line extension amount.');

        // [THEN] The remaining document totals are unchanged
        Path := CrMemoLegalMonetaryTotalTok + '/cbc:TaxExclusiveAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesCrMemoHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := CrMemoLegalMonetaryTotalTok + '/cbc:TaxInclusiveAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesCrMemoHeader."Amount Including VAT"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := CrMemoLegalMonetaryTotalTok + '/cbc:PayableAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesCrMemoHeader."Amount Including VAT"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The tax subtotal still covers the charge
        Path := CrMemoTaxTotalPathTok + '/cbc:TaxAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesCrMemoHeader."Amount Including VAT" - SalesCrMemoHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := CrMemoTaxTotalPathTok + '/cac:TaxSubtotal/cbc:TaxableAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesCrMemoHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyTotalsWithLineLevelItemCharge()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] A line level allowance/charge on a posted sales credit memo stays inside the sum of the credit note lines and leaves the document totals untouched
        Initialize();

        // [GIVEN] A service that maps item charges automatically
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::Automatic);

        // [GIVEN] A posted sales credit memo with one item line and an item charge with the same VAT assigned to that line
        SalesCrMemoHeader.Get(CreateAndPostSalesCrMemoWithItemCharge(1, 1, LibraryRandom.RandDecInRange(10, 50, 2), ItemChargeNo));
        SalesCrMemoHeader.CalcFields(Amount, "Amount Including VAT");

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The charge is exported inside the credit note line it is assigned to
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, CrMemoLineTok), 'The item charge must not be exported as a separate credit note line.');
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, CrMemoLineAllowanceChargeTok), 'The item charge must be exported as a line level allowance/charge.');

        // [THEN] The line extension amount still contains the charge and no charge total is reported
        Path := CrMemoLegalMonetaryTotalTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesCrMemoHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, CrMemoLegalMonetaryTotalTok + '/cbc:ChargeTotalAmount'), 'A line level charge must not be reported as a charge total.');
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, CrMemoLegalMonetaryTotalTok + '/cbc:AllowanceTotalAmount'), 'A line level charge must not be reported as an allowance total.');

        // [THEN] The exported credit note lines add up to the reported line extension amount
        Assert.AreEqual(
            SalesCrMemoHeader.Amount, SumNodeValuesByPath(TempXMLBuffer, CrMemoLineTok + '/cbc:LineExtensionAmount'),
            'The exported credit note lines must add up to the reported line extension amount.');

        // [THEN] The remaining document totals are unchanged
        Path := CrMemoLegalMonetaryTotalTok + '/cbc:TaxExclusiveAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesCrMemoHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := CrMemoLegalMonetaryTotalTok + '/cbc:PayableAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesCrMemoHeader."Amount Including VAT"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The tax subtotal still covers the charge
        Path := CrMemoTaxTotalPathTok + '/cac:TaxSubtotal/cbc:TaxableAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesCrMemoHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatVerifyChargeKeepsInvoiceLineWhenTheOnlyItemLineIsNotExported()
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

        // [WHEN] Export XRechnung Electronic Document.
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] The item charge is exported as the only invoice line
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, InvoiceLineTok), 'The item charge must be exported as an invoice line, so that the document keeps at least one invoice line.');
        Assert.IsTrue(NodeValueExists(TempXMLBuffer, InvoiceLineTok + '/cac:Item/cac:SellersItemIdentification/cbc:ID', ItemChargeNo), 'The exported invoice line must be the item charge.');

        // [THEN] The invoice line of the item charge carries the fallback quantity and the unit code C62
        Path := InvoiceLineTok + '/cbc:InvoicedQuantity';
        Assert.AreEqual('1', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(UnitCodeOneTok, GetAttributeByPathWithError(TempXMLBuffer, Path, 'unitCode'), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The charge is not exported as a document level allowance/charge
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, DocumentAllowanceChargeTok), 'The item charge must not be exported as a document level allowance/charge.');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatVerifyChargeKeepsCrMemoLineWhenTheOnlyItemLineIsNotExported()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        ItemSalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ItemChargeNo: Code[20];
        Path: Text;
    begin
        // [SCENARIO] A posted sales credit memo whose only item line is skipped by the export keeps the item charge as a credit note line even when the service forces a document level allowance/charge, so that the exported document satisfies BR-16
        Initialize();

        // [GIVEN] A service that forces item charges into a document level allowance/charge
        SetServiceItemChargeMapping(EDocumentService."Item Charge E-Invoice Mapping"::"Document Allowance/Charge");

        // [GIVEN] A posted sales credit memo with an item charge assigned to an earlier return receipt and one item line without a quantity, which the export skips
        SalesCrMemoHeader.Get(CreateAndPostSalesCrMemoWithChargeAndZeroQuantityLine(ItemChargeNo));
        GetItemCrMemoLine(SalesCrMemoHeader, ItemSalesCrMemoLine);
        Assert.AreEqual(0, ItemSalesCrMemoLine.Quantity, 'The scenario requires an item line without a quantity.');

        // [WHEN] Export XRechnung Electronic Document.
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] The item charge is exported as the only credit note line
        Assert.AreEqual(1, GetNodeCountByPath(TempXMLBuffer, CrMemoLineTok), 'The item charge must be exported as a credit note line, so that the document keeps at least one credit note line.');
        Assert.IsTrue(NodeValueExists(TempXMLBuffer, CrMemoLineTok + '/cac:Item/cac:SellersItemIdentification/cbc:ID', ItemChargeNo), 'The exported credit note line must be the item charge.');

        // [THEN] The credit note line of the item charge carries the fallback quantity and the unit code C62
        Path := CrMemoLineTok + '/cbc:CreditedQuantity';
        Assert.AreEqual('1', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(UnitCodeOneTok, GetAttributeByPathWithError(TempXMLBuffer, Path, 'unitCode'), StrSubstNo(IncorrectValueErr, Path));

        // [THEN] The charge is not exported as a document level allowance/charge
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, CrMemoDocumentAllowanceChargeTok), 'The item charge must not be exported as a document level allowance/charge.');
    end;

    #endregion

    #region OrderReference
    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatWithoutOrderReferencesOmitsOrderReference()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 13178] A sales invoice entered directly without External Document No. has no order reference
        Initialize();

        // [GIVEN] Sales invoice entered directly (not from a sales order) with blank External Document No. is posted
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithExternalDocumentNo("Sales Document Type"::Invoice, ''));
        Assert.AreEqual('', SalesInvoiceHeader."Order No.", 'The posted invoice must not refer to a sales order.');
        Assert.AreNotEqual('', SalesInvoiceHeader."Pre-Assigned No.", 'The posted invoice must have a Pre-Assigned No.');

        // [WHEN] Export XRechnung Electronic Document (validated against the UBL schema)
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] cac:OrderReference is omitted, neither the invoice no. nor the Pre-Assigned No. stands in for it
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceOrderReferenceTok);
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatWithExternalDocumentNoOnlyExportsPurchaseOrderReference()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ExternalDocumentNo: Code[35];
    begin
        // [SCENARIO 13178] A sales invoice entered directly with External Document No. exports BT-13 without BT-14
        Initialize();

        // [GIVEN] Sales invoice entered directly with External Document No. "X" is posted
        ExternalDocumentNo := LibraryUtility.GenerateGUID();
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithExternalDocumentNo("Sales Document Type"::Invoice, ExternalDocumentNo));

        // [WHEN] Export XRechnung Electronic Document (validated against the UBL schema)
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] cbc:ID (BT-13) is "X" and cbc:SalesOrderID (BT-14) is omitted
        VerifyOrderReference(TempXMLBuffer, InvoiceOrderReferenceTok, ExternalDocumentNo, '');
    end;

    [Test]
    procedure ExportPostedSalesInvoiceFromOrderInXRechnungFormatWithoutExternalDocumentNoExportsNAAsPurchaseOrderReference()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 13178] A sales invoice posted from a sales order without External Document No. exports BT-14 and NA as BT-13
        Initialize();

        // [GIVEN] Sales order "SO" with blank External Document No. is shipped and invoiced
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithExternalDocumentNo("Sales Document Type"::Order, ''));
        Assert.AreNotEqual('', SalesInvoiceHeader."Order No.", 'The posted invoice must refer to the sales order.');

        // [WHEN] Export XRechnung Electronic Document (validated against the UBL schema)
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] cbc:ID (BT-13) is NA and cbc:SalesOrderID (BT-14) is "SO"
        VerifyOrderReference(TempXMLBuffer, InvoiceOrderReferenceTok, NotApplicableOrderReferenceTok, SalesInvoiceHeader."Order No.");
    end;

    [Test]
    procedure ExportPostedSalesInvoiceFromOrderInXRechnungFormatWithExternalDocumentNoExportsBothOrderReferences()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ExternalDocumentNo: Code[35];
    begin
        // [SCENARIO 13178] A sales invoice posted from a sales order with External Document No. exports BT-13 and BT-14
        Initialize();

        // [GIVEN] Sales order "SO" with External Document No. "X" is shipped and invoiced
        ExternalDocumentNo := LibraryUtility.GenerateGUID();
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithExternalDocumentNo("Sales Document Type"::Order, ExternalDocumentNo));

        // [WHEN] Export XRechnung Electronic Document (validated against the UBL schema)
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] cbc:ID (BT-13) is "X" and cbc:SalesOrderID (BT-14) is "SO"
        VerifyOrderReference(TempXMLBuffer, InvoiceOrderReferenceTok, ExternalDocumentNo, SalesInvoiceHeader."Order No.");
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatKeepsOrderReferenceAddedBySubscriber()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        OrderReferenceId: Text;
    begin
        // [SCENARIO 13178] A subscriber can still fill the order reference when the document has none
        Initialize();

        // [GIVEN] Sales invoice entered directly with blank External Document No. is posted
        SalesInvoiceHeader.Get(CreateAndPostSalesDocumentWithExternalDocumentNo("Sales Document Type"::Invoice, ''));

        // [GIVEN] A subscriber of OnInsertOrderReferenceOnBeforeInsertSalesInvoiceElement adds cbc:ID "R"
        OrderReferenceId := LibraryUtility.GenerateGUID();
        LibraryEDocDE.SetOrderReferenceIdToAdd(OrderReferenceId);

        // [WHEN] Export XRechnung Electronic Document (validated against the UBL schema)
        BindSubscription(LibraryEDocDE);
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);
        LibraryEDocDE.SetOrderReferenceIdToAdd('');

        // [THEN] cac:OrderReference is exported with cbc:ID "R"
        VerifyOrderReference(TempXMLBuffer, InvoiceOrderReferenceTok, OrderReferenceId, '');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatWithoutOrderReferencesOmitsOrderReference()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 13178] A sales credit memo entered directly without External Document No. has no order reference
        Initialize();

        // [GIVEN] Sales credit memo entered directly (not from a return order) with blank External Document No. is posted
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithExternalDocumentNo("Sales Document Type"::"Credit Memo", ''));
        Assert.AreEqual('', SalesCrMemoHeader."Return Order No.", 'The posted credit memo must not refer to a return order.');
        Assert.AreNotEqual('', SalesCrMemoHeader."Pre-Assigned No.", 'The posted credit memo must have a Pre-Assigned No.');

        // [WHEN] Export XRechnung Electronic Document (validated against the UBL schema)
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] cac:OrderReference is omitted, neither the credit memo no. nor the Pre-Assigned No. stands in for it
        VerifyNodeDoesNotExist(TempXMLBuffer, CrMemoOrderReferenceTok);
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatWithExternalDocumentNoOnlyExportsPurchaseOrderReference()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ExternalDocumentNo: Code[35];
    begin
        // [SCENARIO 13178] A sales credit memo entered directly with External Document No. exports BT-13 without BT-14
        Initialize();

        // [GIVEN] Sales credit memo entered directly with External Document No. "X" is posted
        ExternalDocumentNo := LibraryUtility.GenerateGUID();
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithExternalDocumentNo("Sales Document Type"::"Credit Memo", ExternalDocumentNo));

        // [WHEN] Export XRechnung Electronic Document (validated against the UBL schema)
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] cbc:ID (BT-13) is "X" and cbc:SalesOrderID (BT-14) is omitted
        VerifyOrderReference(TempXMLBuffer, CrMemoOrderReferenceTok, ExternalDocumentNo, '');
    end;

    [Test]
    procedure ExportPostedSalesCrMemoFromReturnOrderInXRechnungFormatWithoutExternalDocumentNoExportsNAAsPurchaseOrderReference()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 13178] A sales credit memo posted from a return order without External Document No. exports BT-14 and NA as BT-13
        Initialize();

        // [GIVEN] Sales return order "RO" with blank External Document No. is received and invoiced
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithExternalDocumentNo("Sales Document Type"::"Return Order", ''));
        Assert.AreNotEqual('', SalesCrMemoHeader."Return Order No.", 'The posted credit memo must refer to the return order.');

        // [WHEN] Export XRechnung Electronic Document (validated against the UBL schema)
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] cbc:ID (BT-13) is NA and cbc:SalesOrderID (BT-14) is "RO"
        VerifyOrderReference(TempXMLBuffer, CrMemoOrderReferenceTok, NotApplicableOrderReferenceTok, SalesCrMemoHeader."Return Order No.");
    end;

    [Test]
    procedure ExportPostedSalesCrMemoFromReturnOrderInXRechnungFormatWithExternalDocumentNoExportsBothOrderReferences()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ExternalDocumentNo: Code[35];
    begin
        // [SCENARIO 13178] A sales credit memo posted from a return order with External Document No. exports BT-13 and BT-14
        Initialize();

        // [GIVEN] Sales return order "RO" with External Document No. "X" is received and invoiced
        ExternalDocumentNo := LibraryUtility.GenerateGUID();
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithExternalDocumentNo("Sales Document Type"::"Return Order", ExternalDocumentNo));

        // [WHEN] Export XRechnung Electronic Document (validated against the UBL schema)
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);

        // [THEN] cbc:ID (BT-13) is "X" and cbc:SalesOrderID (BT-14) is "RO"
        VerifyOrderReference(TempXMLBuffer, CrMemoOrderReferenceTok, ExternalDocumentNo, SalesCrMemoHeader."Return Order No.");
    end;

    [Test]
    procedure ExportPostedSalesCrMemoInXRechnungFormatKeepsOrderReferenceAddedBySubscriber()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        OrderReferenceId: Text;
    begin
        // [SCENARIO 13178] A subscriber can still fill the order reference when the credit memo has none
        Initialize();

        // [GIVEN] Sales credit memo entered directly with blank External Document No. is posted
        SalesCrMemoHeader.Get(CreateAndPostSalesDocumentWithExternalDocumentNo("Sales Document Type"::"Credit Memo", ''));

        // [GIVEN] A subscriber of OnInsertOrderReferenceOnBeforeInsertSalesCrMemoElement adds cbc:ID "R"
        OrderReferenceId := LibraryUtility.GenerateGUID();
        LibraryEDocDE.SetOrderReferenceIdToAdd(OrderReferenceId);

        // [WHEN] Export XRechnung Electronic Document (validated against the UBL schema)
        BindSubscription(LibraryEDocDE);
        ExportCreditMemo(SalesCrMemoHeader, TempXMLBuffer);
        UnbindSubscription(LibraryEDocDE);
        LibraryEDocDE.SetOrderReferenceIdToAdd('');

        // [THEN] cac:OrderReference is exported with cbc:ID "R"
        VerifyOrderReference(TempXMLBuffer, CrMemoOrderReferenceTok, OrderReferenceId, '');
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatWithoutOrderReferencesOmitsOrderReference()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 13178] A service invoice entered directly without External Document No. has no order reference
        Initialize();

        // [GIVEN] Service invoice entered directly (not from a service order) with blank External Document No. is posted
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocumentWithExternalDocumentNo("Service Document Type"::Invoice, ''));
        Assert.AreEqual('', ServiceInvoiceHeader."Order No.", 'The posted service invoice must not refer to a service order.');
        Assert.AreNotEqual('', ServiceInvoiceHeader."Pre-Assigned No.", 'The posted service invoice must have a Pre-Assigned No.');

        // [WHEN] Export XRechnung Electronic Document (validated against the UBL schema)
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] cac:OrderReference is omitted, neither the invoice no. nor the Pre-Assigned No. stands in for it
        VerifyNodeDoesNotExist(TempXMLBuffer, InvoiceOrderReferenceTok);
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatWithExternalDocumentNoOnlyExportsPurchaseOrderReference()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ExternalDocumentNo: Code[35];
    begin
        // [SCENARIO 13178] A service invoice entered directly with External Document No. exports BT-13 without BT-14
        Initialize();

        // [GIVEN] Service invoice entered directly with External Document No. "X" is posted
        ExternalDocumentNo := LibraryUtility.GenerateGUID();
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocumentWithExternalDocumentNo("Service Document Type"::Invoice, ExternalDocumentNo));

        // [WHEN] Export XRechnung Electronic Document (validated against the UBL schema)
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] cbc:ID (BT-13) is "X" and cbc:SalesOrderID (BT-14) is omitted
        VerifyOrderReference(TempXMLBuffer, InvoiceOrderReferenceTok, ExternalDocumentNo, '');
    end;

    [Test]
    procedure ExportPostedServiceInvoiceFromOrderInXRechnungFormatWithoutExternalDocumentNoExportsNAAsPurchaseOrderReference()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 13178] A service invoice posted from a service order without External Document No. exports BT-14 and NA as BT-13
        Initialize();

        // [GIVEN] Service order "SO" with blank External Document No. is shipped and invoiced
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocumentWithExternalDocumentNo("Service Document Type"::Order, ''));
        Assert.AreNotEqual('', ServiceInvoiceHeader."Order No.", 'The posted service invoice must refer to the service order.');

        // [WHEN] Export XRechnung Electronic Document (validated against the UBL schema)
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] cbc:ID (BT-13) is NA and cbc:SalesOrderID (BT-14) is "SO"
        VerifyOrderReference(TempXMLBuffer, InvoiceOrderReferenceTok, NotApplicableOrderReferenceTok, ServiceInvoiceHeader."Order No.");
    end;

    [Test]
    procedure ExportPostedServiceInvoiceFromOrderInXRechnungFormatWithExternalDocumentNoExportsBothOrderReferences()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ExternalDocumentNo: Code[35];
    begin
        // [SCENARIO 13178] A service invoice posted from a service order with External Document No. exports BT-13 and BT-14
        Initialize();

        // [GIVEN] Service order "SO" with External Document No. "X" is shipped and invoiced
        ExternalDocumentNo := LibraryUtility.GenerateGUID();
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocumentWithExternalDocumentNo("Service Document Type"::Order, ExternalDocumentNo));

        // [WHEN] Export XRechnung Electronic Document (validated against the UBL schema)
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] cbc:ID (BT-13) is "X" and cbc:SalesOrderID (BT-14) is "SO"
        VerifyOrderReference(TempXMLBuffer, InvoiceOrderReferenceTok, ExternalDocumentNo, ServiceInvoiceHeader."Order No.");
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInXRechnungFormatWithoutOrderReferencesOmitsOrderReference()
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO 13178] A service credit memo without External Document No. has no order reference
        Initialize();

        // [GIVEN] Service credit memo with blank External Document No. is posted
        ServiceCrMemoHeader.Get(CreateAndPostServiceDocumentWithExternalDocumentNo("Service Document Type"::"Credit Memo", ''));
        Assert.AreNotEqual('', ServiceCrMemoHeader."Pre-Assigned No.", 'The posted service credit memo must have a Pre-Assigned No.');

        // [WHEN] Export XRechnung Electronic Document (validated against the UBL schema)
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] cac:OrderReference is omitted, neither the credit memo no. nor the Pre-Assigned No. stands in for it
        VerifyNodeDoesNotExist(TempXMLBuffer, CrMemoOrderReferenceTok);
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInXRechnungFormatWithExternalDocumentNoOnlyExportsPurchaseOrderReference()
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ExternalDocumentNo: Code[35];
    begin
        // [SCENARIO 13178] A service credit memo with External Document No. exports BT-13 without BT-14
        Initialize();

        // [GIVEN] Service credit memo with External Document No. "X" is posted
        ExternalDocumentNo := LibraryUtility.GenerateGUID();
        ServiceCrMemoHeader.Get(CreateAndPostServiceDocumentWithExternalDocumentNo("Service Document Type"::"Credit Memo", ExternalDocumentNo));

        // [WHEN] Export XRechnung Electronic Document (validated against the UBL schema)
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);

        // [THEN] cbc:ID (BT-13) is "X" and cbc:SalesOrderID (BT-14) is omitted, a service credit memo has no return order
        VerifyOrderReference(TempXMLBuffer, CrMemoOrderReferenceTok, ExternalDocumentNo, '');
    end;

    local procedure CreateAndPostSalesDocumentWithExternalDocumentNo(DocumentType: Enum "Sales Document Type"; ExternalDocumentNo: Code[35]): Code[20]
    var
        SalesHeader: Record "Sales Header";
    begin
        LibrarySales.SetExtDocNo(false);
        CreateSalesHeader(SalesHeader, DocumentType);
        SalesHeader.Validate("External Document No.", ExternalDocumentNo);
        SalesHeader.Modify(true);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostServiceDocumentWithExternalDocumentNo(DocumentType: Enum "Service Document Type"; ExternalDocumentNo: Code[35]): Code[20]
    var
        ServiceHeader: Record "Service Header";
        ServiceItemLine: Record "Service Item Line";
    begin
        CreateServiceHeader(ServiceHeader, DocumentType, CreateCustomer());
        ServiceHeader.Validate("External Document No.", ExternalDocumentNo);
        ServiceHeader.Modify(true);
        if DocumentType = DocumentType::Order then
            LibraryService.CreateServiceItemLine(ServiceItemLine, ServiceHeader, '');
        CreateServiceLine(ServiceHeader, ServiceItemLine."Line No.");
        case DocumentType of
            DocumentType::"Credit Memo":
                exit(PostServiceCrMemoDocument(ServiceHeader));
            DocumentType::Order:
                exit(PostServiceOrderDocument(ServiceHeader));
        end;
        exit(PostServiceDocument(ServiceHeader));
    end;

    local procedure PostServiceOrderDocument(var ServiceHeader: Record "Service Header"): Code[20]
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        ServiceOrderNo: Code[20];
    begin
        // An invoice posted from a service order carries the order in "Order No.", not in "Pre-Assigned No."
        ServiceOrderNo := ServiceHeader."No.";
        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);
        ServiceInvoiceHeader.SetRange("Order No.", ServiceOrderNo);
        ServiceInvoiceHeader.FindFirst();
        exit(ServiceInvoiceHeader."No.");
    end;

    local procedure VerifyOrderReference(var TempXMLBuffer: Record "XML Buffer" temporary; OrderReferencePath: Text; ExpectedPurchaseOrderReference: Text; ExpectedSalesOrderReference: Text)
    var
        Path: Text;
    begin
        Path := OrderReferencePath + '/cbc:ID';
        Assert.AreEqual(ExpectedPurchaseOrderReference, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := OrderReferencePath + '/cbc:SalesOrderID';
        if ExpectedSalesOrderReference = '' then
            VerifyNodeDoesNotExist(TempXMLBuffer, Path)
        else
            Assert.AreEqual(ExpectedSalesOrderReference, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    #endregion

    #region ServiceSetup
    [Test]
    procedure SelectingXRechnungFormatSetsXRechnungDraftFormat()
    var
        NewEDocumentService: Record "E-Document Service";
    begin
        // [SCENARIO] Choosing XRechnung as the document format of a service also chooses XRechnung as its draft format
        Initialize();

        // [GIVEN] A new e-document service without a draft format
        CreateServiceWithoutDraftFormat(NewEDocumentService);

        // [WHEN] XRechnung is chosen as the document format
        NewEDocumentService.Validate("Document Format", NewEDocumentService."Document Format"::XRechnung);

        // [THEN] The draft format is XRechnung, so import process Version 2.0 can read the received documents into a draft
        Assert.AreEqual("E-Doc. Read into Draft"::XRechnung, NewEDocumentService."Read into Draft Impl.", 'Choosing XRechnung as the document format must choose XRechnung as the draft format.');
    end;

    [Test]
    procedure SelectingXRechnungFormatKeepsChosenDraftFormat()
    var
        NewEDocumentService: Record "E-Document Service";
    begin
        // [SCENARIO] Choosing XRechnung as the document format keeps a draft format that was already chosen
        Initialize();

        // [GIVEN] A new e-document service whose draft format is PEPPOL
        CreateServiceWithoutDraftFormat(NewEDocumentService);
        NewEDocumentService."Read into Draft Impl." := "E-Doc. Read into Draft"::PEPPOL;
        NewEDocumentService.Modify();

        // [WHEN] XRechnung is chosen as the document format
        NewEDocumentService.Validate("Document Format", NewEDocumentService."Document Format"::XRechnung);

        // [THEN] The chosen draft format is kept
        Assert.AreEqual("E-Doc. Read into Draft"::PEPPOL, NewEDocumentService."Read into Draft Impl.", 'Choosing XRechnung as the document format must keep the chosen draft format.');
    end;

    [Test]
    procedure SwitchingFromZUGFeRDToXRechnungSetsXRechnungDraftFormat()
    var
        NewEDocumentService: Record "E-Document Service";
    begin
        // [SCENARIO] Switching the document format from ZUGFeRD to XRechnung also switches the draft format to XRechnung
        Initialize();

        // [GIVEN] A service whose document format is ZUGFeRD, with the draft format that ZUGFeRD chose
        CreateServiceWithoutDraftFormat(NewEDocumentService);
        NewEDocumentService.Validate("Document Format", NewEDocumentService."Document Format"::ZUGFeRD);

        // [WHEN] The document format is switched to XRechnung
        NewEDocumentService.Validate("Document Format", NewEDocumentService."Document Format"::XRechnung);

        // [THEN] The draft format follows the new document format
        Assert.AreEqual("E-Doc. Read into Draft"::XRechnung, NewEDocumentService."Read into Draft Impl.", 'Switching the document format must replace the draft format of the previous document format.');
    end;

    [Test]
    procedure SwitchingDocumentFormatKeepsHandPickedDraftFormat()
    var
        NewEDocumentService: Record "E-Document Service";
    begin
        // [SCENARIO] Switching the document format keeps a draft format the user picked by hand
        Initialize();

        // [GIVEN] A ZUGFeRD service whose draft format was changed by hand to PEPPOL
        CreateServiceWithoutDraftFormat(NewEDocumentService);
        NewEDocumentService.Validate("Document Format", NewEDocumentService."Document Format"::ZUGFeRD);
        NewEDocumentService.Validate("Read into Draft Impl.", "E-Doc. Read into Draft"::PEPPOL);

        // [WHEN] The document format is switched to XRechnung
        NewEDocumentService.Validate("Document Format", NewEDocumentService."Document Format"::XRechnung);

        // [THEN] The hand-picked draft format is kept
        Assert.AreEqual("E-Doc. Read into Draft"::PEPPOL, NewEDocumentService."Read into Draft Impl.", 'Switching the document format must keep a hand-picked draft format.');
    end;

    #endregion

    local procedure CreateServiceWithoutDraftFormat(var NewEDocumentService: Record "E-Document Service")
    begin
        NewEDocumentService.Get(LibraryEdocument.CreateService(Enum::"E-Document Format"::Mock, Enum::"Service Integration"::"No Integration"));
    end;

    #region BuyerElectronicAddress
    [Test]
    procedure CheckSalesInvoiceInXRechnungFormatWithoutSellToEMail()
    var
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO] The XRechnung check does not require the Sell-to E-Mail when the buyer e-mail comes from the bill-to customer.
        Initialize();

        // [GIVEN] Sales invoice for a customer with an e-mail address, the Sell-to E-Mail of the document is blank
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, CreateCustomerWithBuyerAddresses(true, false));
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        SalesHeader."Sell-to E-Mail" := '';
        SalesHeader.Modify(false);

        // [WHEN] Check the document
        CheckSalesHeader(SalesHeader);

        // [THEN] No error is raised
    end;

    [Test]
    procedure CheckSalesInvoiceInXRechnungFormatWithRoutingNoWithoutEMail()
    var
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO] The XRechnung check accepts the E-Invoice Routing No. as buyer electronic address (BT-49) when no e-mail exists.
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
    procedure CheckSalesInvoiceInXRechnungFormatWithoutBuyerElectronicAddress()
    var
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO] The XRechnung check fails when no buyer electronic address (BT-49) can be resolved.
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
    procedure CheckSalesInvoiceInXRechnungFormatBuyerReferenceAlwaysMandatory()
    var
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO] XRechnung requires the buyer reference (BT-10, BR-DE-15) even when "Buyer Reference Mandatory" is off.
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
    procedure ExportPostedSalesInvoiceInXRechnungFormatBuyerEndpointFromCustomerEMail()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Without a Sell-to E-Mail the bill-to customer's e-mail is exported as buyer electronic address (BT-49) and contact e-mail (BT-58).
        Initialize();

        // [GIVEN] Posted sales invoice for a customer with an e-mail address, the Sell-to E-Mail is blank
        Customer.Get(CreateCustomerWithBuyerAddresses(true, true));
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, Customer."No.");
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        SalesHeader."Sell-to E-Mail" := '';
        SalesHeader.Modify(false);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] EndpointID is the customer e-mail with schemeID EM, the contact e-mail is the customer e-mail
        VerifyBuyerEndpoint(TempXMLBuffer, Customer."E-Mail", 'EM');
        Assert.AreEqual(Customer."E-Mail", GetNodeByPathWithError(TempXMLBuffer, BuyerContactEMailTok), StrSubstNo(IncorrectValueErr, BuyerContactEMailTok));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatBuyerEndpointFromRoutingNo()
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

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] EndpointID is the E-Invoice Routing No. with schemeID 0204, no contact e-mail is exported
        VerifyBuyerEndpoint(TempXMLBuffer, Customer."E-Invoice Routing No.", '0204');
        Assert.IsFalse(NodeExistsByPath(TempXMLBuffer, BuyerContactEMailTok), StrSubstNo(UnexpectedNodeErr, BuyerContactEMailTok));
    end;

    [Test]
    procedure ExportPostedSalesInvoiceInXRechnungFormatBuyerEndpointFromGLN()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
    begin
        // [SCENARIO] Without e-mail and E-Invoice Routing No. the customer GLN is exported as buyer electronic address (BT-49) with schemeID 0088.
        Initialize();

        // [GIVEN] Posted sales invoice for a customer that uses its GLN in electronic documents, without e-mail and E-Invoice Routing No.
        Customer.Get(CreateCustomerWithBuyerAddresses(false, false));
        Customer.GLN := CustomerGLN();
        Customer."Use GLN in Electronic Document" := true;
        Customer.Modify(true);
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, Customer."No.");
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        SalesHeader."Sell-to E-Mail" := '';
        SalesHeader.Modify(false);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export XRechnung Electronic Document
        ExportInvoice(SalesInvoiceHeader, TempXMLBuffer);

        // [THEN] EndpointID is the customer GLN with schemeID 0088
        VerifyBuyerEndpoint(TempXMLBuffer, CustomerGLN(), '0088');
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatBuyerEndpointFromSubscriber()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        EDocDEBuyerAddressHandler: Codeunit "E-Doc. DE Buyer Addr. Handler";
    begin
        // [SCENARIO] The export passes the posted service invoice, not a copied sales invoice, to OnAfterGetBuyerElectronicAddress.
        Initialize();

        // [GIVEN] A subscriber that sets the buyer electronic address (BT-49) only for service documents
        BindSubscription(EDocDEBuyerAddressHandler);

        // [GIVEN] Posted service invoice
        ServiceInvoiceHeader.Get(CreateAndPostServiceDocument());

        // [WHEN] Export XRechnung Electronic Document
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);
        UnbindSubscription(EDocDEBuyerAddressHandler);

        // [THEN] EndpointID is the address and scheme from the subscriber
        VerifyBuyerEndpoint(TempXMLBuffer, EDocDEBuyerAddressHandler.GetServiceEndpointID(), EDocDEBuyerAddressHandler.GetServiceSchemeID());
    end;

    [Test]
    procedure ExportPostedServiceCrMemoInXRechnungFormatBuyerEndpointFromSubscriber()
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        EDocDEBuyerAddressHandler: Codeunit "E-Doc. DE Buyer Addr. Handler";
        CrMemoBuyerEndpointIDTok: Label '/ns0:CreditNote/cac:AccountingCustomerParty/cac:Party/cbc:EndpointID', Locked = true;
    begin
        // [SCENARIO] The export passes the posted service credit memo, not a copied sales credit memo, to OnAfterGetBuyerElectronicAddress.
        Initialize();

        // [GIVEN] A subscriber that sets the buyer electronic address (BT-49) only for service documents
        BindSubscription(EDocDEBuyerAddressHandler);

        // [GIVEN] Posted service credit memo
        ServiceCrMemoHeader.Get(CreateAndPostServiceCrMemoDocument());

        // [WHEN] Export XRechnung Electronic Document
        ExportServiceCreditMemo(ServiceCrMemoHeader, TempXMLBuffer);
        UnbindSubscription(EDocDEBuyerAddressHandler);

        // [THEN] EndpointID is the address and scheme from the subscriber
        Assert.AreEqual(EDocDEBuyerAddressHandler.GetServiceEndpointID(), GetNodeByPathWithError(TempXMLBuffer, CrMemoBuyerEndpointIDTok), StrSubstNo(IncorrectValueErr, CrMemoBuyerEndpointIDTok));
        Assert.AreEqual(EDocDEBuyerAddressHandler.GetServiceSchemeID(), GetAttributeByPathWithError(TempXMLBuffer, CrMemoBuyerEndpointIDTok, 'schemeID'), StrSubstNo(IncorrectValueErr, CrMemoBuyerEndpointIDTok + '/@schemeID'));
    end;

    [Test]
    procedure ExportPostedServiceInvoiceInXRechnungFormatBuyerEMailFromServiceDocumentLayout()
    var
        Customer: Record Customer;
        ServiceHeader: Record "Service Header";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempXMLBuffer: Record "XML Buffer" temporary;
        ServiceInvoiceEMail: Text[200];
    begin
        // [SCENARIO] For service documents the buyer e-mail comes from the "Service Invoice" document layout (usage SM.Invoice),
        // the same setup Business Central uses when it e-mails the service invoice.
        Initialize();

        // [GIVEN] Customer with an e-mail address and a document layout for "Service Invoice" with its own "Send To Email"
        Customer.Get(CreateCustomerWithBuyerAddresses(true, false));
        ServiceInvoiceEMail := CopyStr(LibraryUtility.GenerateRandomEmail(), 1, MaxStrLen(ServiceInvoiceEMail));
        CreateCustomReportSelectionWithSendToEmail(Customer."No.", "Report Selection Usage"::"SM.Invoice", 5911, ServiceInvoiceEMail); // 5911 = report "Service - Invoice"

        // [GIVEN] Posted service invoice for this customer
        CreateServiceHeader(ServiceHeader, Customer."No.");
        CreateServiceLine(ServiceHeader);
        ServiceInvoiceHeader.Get(PostServiceDocument(ServiceHeader));

        // [WHEN] Export XRechnung Electronic Document
        ExportServiceInvoice(ServiceInvoiceHeader, TempXMLBuffer);

        // [THEN] EndpointID and contact e-mail are the "Send To Email" of the service invoice layout, not the customer e-mail
        VerifyBuyerEndpoint(TempXMLBuffer, ServiceInvoiceEMail, 'EM');
        Assert.AreEqual(ServiceInvoiceEMail, GetNodeByPathWithError(TempXMLBuffer, BuyerContactEMailTok), StrSubstNo(IncorrectValueErr, BuyerContactEMailTok));
    end;
    #endregion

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

    local procedure CreateAndPostSalesInvoiceWithShipmentChargeOnly(var ItemChargeNo: Code[20]): Code[20]
    var
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        ChargeSalesLine: Record "Sales Line";
        CustomerNo: Code[20];
        ShipmentNo: Code[20];
    begin
        PrepareItemChargePosting();
        LibraryInventory.CreateItem(Item);
        CustomerNo := CreateCustomer();
        ShipmentNo := CreateAndPostShipmentOnly(CustomerNo, Item);

        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, CustomerNo);
        ItemChargeNo := CreateItemChargeForItem(Item);
        LibrarySales.CreateSalesLine(ChargeSalesLine, SalesHeader, ChargeSalesLine.Type::"Charge (Item)", ItemChargeNo, 1);
        ChargeSalesLine.Validate("Unit Price", LibraryRandom.RandDecInRange(10, 50, 2));
        ChargeSalesLine.Validate("Tax Category", TaxCategoryStandardTok);
        ChargeSalesLine.Modify(true);
        AssignItemChargeToShipment(ChargeSalesLine, ShipmentNo);

        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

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

    local procedure GetItemInvoiceLine(SalesInvoiceHeader: Record "Sales Invoice Header"; var SalesInvoiceLine: Record "Sales Invoice Line")
    begin
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.SetRange(Type, SalesInvoiceLine.Type::Item);
        SalesInvoiceLine.FindFirst();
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

    local procedure GetBuyerVATRegistrationNo(SalesInvoiceHeader: Record "Sales Invoice Header"): Text
    var
        Customer: Record Customer;
        VATCountryCode: Code[10];
    begin
        VATCountryCode := SalesInvoiceHeader."VAT Country/Region Code";
        if VATCountryCode = '' then
            VATCountryCode := SalesInvoiceHeader."Bill-to Country/Region Code";
        if VATCountryCode = '' then
            VATCountryCode := CompanyInformation."Country/Region Code";
        exit(Customer.FormatVATRegistrationNo(SalesInvoiceHeader."VAT Registration No.", VATCountryCode));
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

    local procedure VerifyBuyerVATWithItalianAddress(var TempXMLBuffer: Record "XML Buffer" temporary; RootPath: Text; ExpectedVATRegistrationNo: Text; ExpectedPartyID: Text)
    var
        PartyPath: Text;
    begin
        PartyPath := RootPath + '/cac:AccountingCustomerParty/cac:Party';
        Assert.AreEqual(
            ExpectedVATRegistrationNo, GetNodeByPathWithError(TempXMLBuffer, PartyPath + '/cac:PartyTaxScheme/cbc:CompanyID'),
            'The buyer tax identifier must use the posted VAT number and fiscal country.');
        Assert.AreEqual(
            ExpectedPartyID, GetNodeByPathWithError(TempXMLBuffer, PartyPath + '/cac:PartyIdentification/cbc:ID'),
            'The buyer party identifier must retain GLN priority or use the posted fiscal identity.');
        Assert.AreEqual(
            'IT', GetNodeByPathWithError(TempXMLBuffer, PartyPath + '/cac:PostalAddress/cac:Country/cbc:IdentificationCode'),
            'The buyer postal country must remain Italian.');
        Assert.AreEqual(
            'EM', GetAttributeByPathWithError(TempXMLBuffer, PartyPath + '/cbc:EndpointID', 'schemeID'),
            'The email endpoint scheme must remain unchanged.');
    end;

    local procedure VerifyBuyerVATWithCompanyCountry(var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        CountryRegion: Record "Country/Region";
        PartyPath: Text;
    begin
        CountryRegion.Get(CompanyInformation."Country/Region Code");
        PartyPath := '/ubl:Invoice/cac:AccountingCustomerParty/cac:Party';
        Assert.AreEqual(
            CountryRegion."ISO Code" + '123456789', GetNodeByPathWithError(TempXMLBuffer, PartyPath + '/cac:PartyTaxScheme/cbc:CompanyID'),
            'The existing domestic buyer VAT prefix must be retained.');
        Assert.AreEqual(
            CountryRegion."ISO Code", GetNodeByPathWithError(TempXMLBuffer, PartyPath + '/cac:PostalAddress/cac:Country/cbc:IdentificationCode'),
            'The existing domestic buyer postal country must be retained.');
    end;

    local procedure CreateAndPostSalesDocument(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"; InvoiceDiscount: Boolean): Code[20];
    var
        SalesHeader: Record "Sales Header";
    begin
        SalesHeader.Get(DocumentType, CreateSalesDocumentWithLine(DocumentType, LineType, InvoiceDiscount));
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostSalesDocumentWithLongDescription(DocumentType: Enum "Sales Document Type"): Code[20];
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        CreateSalesHeader(SalesHeader, DocumentType);
        CreateSalesLine(SalesHeader, Enum::"Sales Line Type"::Item, false);
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.FindFirst();
        // Assigning Description directly because validating it on an item line would look up another item by description.
        SalesLine.Description := CopyStr(LibraryUtility.GenerateRandomAlphabeticText(MaxStrLen(SalesLine.Description), 0), 1, MaxStrLen(SalesLine.Description));
        SalesLine.Modify(true);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostServiceDocument(): Code[20];
    var
        ServiceHeader: Record "Service Header";
    begin
        ServiceHeader.Get(ServiceHeader."Document Type"::Invoice, CreateServiceDocumentWithLine());
        exit(PostServiceDocument(ServiceHeader));
    end;

    local procedure CreateAndPostServiceDocumentWithDocumentDate(DocumentDate: Date): Code[20];
    var
        ServiceHeader: Record "Service Header";
    begin
        ServiceHeader.Get(ServiceHeader."Document Type"::Invoice, CreateServiceDocumentWithLine());
        ServiceHeader.Validate("Document Date", DocumentDate);
        ServiceHeader.Modify(true);
        exit(PostServiceDocument(ServiceHeader));
    end;

    local procedure CreateAndPostServiceDocumentWithTwoLines(): Code[20];
    var
        ServiceHeader: Record "Service Header";
    begin
        ServiceHeader.Get(ServiceHeader."Document Type"::Invoice, CreateServiceDocumentWithTwoLines());
        exit(PostServiceDocument(ServiceHeader));
    end;

    local procedure CreateAndPostServiceDocumentWithRespCenter(RespCenterCode: Code[10]): Code[20];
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

    local procedure CreateAndPostSalesDocumentWithTwoLines(DocumentType: Enum "Sales Document Type"; LineType: Enum "Sales Line Type"; InvoiceDiscount: Boolean): Code[20];
    var
        SalesHeader: Record "Sales Header";
    begin
        SalesHeader.Get(DocumentType, CreateSalesDocumentWithTwoLine(DocumentType, LineType, InvoiceDiscount));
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
        BankAccount.Validate("Creditor No.", LibraryUtility.GenerateRandomCode(BankAccount.FieldNo("Creditor No."), Database::"Bank Account"));
        BankAccount.Modify(true);
        exit(BankAccount."No.");
    end;

    local procedure CreateAndPostSalesInvoiceWithDirectDebit(var SEPADirectDebitMandate: Record "SEPA Direct Debit Mandate"; var CustomerBankAccount: Record "Customer Bank Account"; var CompanyBankAccountCode: Code[20]): Code[20]
    begin
        exit(CreateAndPostSalesInvoiceWithDirectDebit(LibraryEDocDE.CreateDirectDebitPaymentMethod(), SEPADirectDebitMandate, CustomerBankAccount, CompanyBankAccountCode));
    end;

    local procedure CreateAndPostSalesInvoiceWithDirectDebit(PaymentMethodCode: Code[10]; var SEPADirectDebitMandate: Record "SEPA Direct Debit Mandate"; var CustomerBankAccount: Record "Customer Bank Account"; var CompanyBankAccountCode: Code[20]): Code[20]
    var
        SalesHeader: Record "Sales Header";
        CustomerNo: Code[20];
    begin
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
    begin
        exit(CreateAndPostServiceInvoiceWithDirectDebit(LibraryEDocDE.CreateDirectDebitPaymentMethod(), SEPADirectDebitMandate, CustomerBankAccount, CompanyBankAccountCode));
    end;

    local procedure CreateAndPostServiceInvoiceWithDirectDebit(PaymentMethodCode: Code[10]; var SEPADirectDebitMandate: Record "SEPA Direct Debit Mandate"; var CustomerBankAccount: Record "Customer Bank Account"; var CompanyBankAccountCode: Code[20]): Code[20]
    var
        ServiceHeader: Record "Service Header";
        CustomerNo: Code[20];
    begin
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
        SalesCalcDiscountByType.ApplyInvDiscBasedOnAmt(SalesHeader.Amount * LibraryRandom.RandDecInRange(40, 60, 5) / 100, SalesHeader);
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

    local procedure CreateAndPostSalesInvoiceWithDifferentSellToAndBillToGLNs(SellToGLN: Code[13]; BillToGLN: Code[13]): Code[20]
    var
        BillToCustomer: Record Customer;
        SalesHeader: Record "Sales Header";
    begin
        CreateSalesHeader(SalesHeader, "Sales Document Type"::Invoice, CreateCustomerWithGLN(SellToGLN, true));
        LibrarySales.CreateCustomer(BillToCustomer);
        BillToCustomer.GLN := BillToGLN;
        BillToCustomer."Use GLN in Electronic Document" := true;
        BillToCustomer.Modify(true);
        SalesHeader.Validate("Bill-to Customer No.", BillToCustomer."No.");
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

    local procedure SetCompanyGLN(GLN: Code[13])
    begin
        CompanyInformation.Get();
        CompanyInformation.GLN := GLN;
        CompanyInformation."Use GLN in Electronic Document" := true;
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

    local procedure SupplierGLN(): Code[13]
    begin
        exit('5018404000002');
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
    begin
        CreateServiceHeader(ServiceHeader, ServiceHeader."Document Type"::Invoice, CustomerNo);
    end;

    local procedure CreateServiceHeader(var ServiceHeader: Record "Service Header"; DocumentType: Enum "Service Document Type"; CustomerNo: Code[20])
    var
        PostCode: Record "Post Code";
    begin
        LibraryERM.FindPostCode(PostCode);
        CreateServiceHeader(ServiceHeader, DocumentType, CustomerNo, PostCode);
    end;

    local procedure CreateServiceHeader(var ServiceHeader: Record "Service Header"; CustomerNo: Code[20]; PostCode: Record "Post Code")
    begin
        CreateServiceHeader(ServiceHeader, ServiceHeader."Document Type"::Invoice, CustomerNo, PostCode);
    end;

    local procedure CreateServiceHeader(var ServiceHeader: Record "Service Header"; DocumentType: Enum "Service Document Type"; CustomerNo: Code[20]; PostCode: Record "Post Code")
    var
        PaymentTermsCode: Code[10];
    begin
        PaymentTermsCode := LibraryERM.FindPaymentTermsCode();
        LibraryService.CreateServiceHeader(ServiceHeader, DocumentType, CustomerNo);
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
    begin
        CreateServiceLine(ServiceHeader, 0);
    end;

    local procedure CreateServiceLine(ServiceHeader: Record "Service Header"; ServiceItemLineNo: Integer)
    var
        ServiceLine: Record "Service Line";
        UnitOfMeasure: Record "Unit of Measure";
    begin
        LibraryInventory.CreateUnitOfMeasureCode(UnitOfMeasure);
        UnitOfMeasure."International Standard Code" := LibraryUtility.GenerateGUID();
        UnitOfMeasure.Modify(true);
        LibraryService.CreateServiceLine(ServiceLine, ServiceHeader, ServiceLine.Type::Item, LibraryInventory.CreateItemNo());
        if ServiceItemLineNo <> 0 then
            ServiceLine.Validate("Service Item Line No.", ServiceItemLineNo);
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
        ExportXRechnungFormat.Check(SourceDocumentHeader, EDocumentService, "E-Document Processing Phase"::Release);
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
        ExportXRechnungFormat.Check(SourceDocumentHeader, EDocumentService, "E-Document Processing Phase"::Release);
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

    local procedure ExportInvoice(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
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
        ExportXRechnungFormat.Create(EDocumentService, EDocument, SourceDocumentHeader, SourceDocumentLines, TempBlob);
        TempBlob.CreateInStream(FileInStream);
        DEXMLDocumentValidator.ValidateXRechnungInvoiceXML(FileInStream);
        FileInStream.ResetPosition();
        TempXMLBuffer.LoadFromStream(FileInStream);
    end;

    local procedure ExportServiceInvoice(ServiceInvoiceHeader: Record "Service Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ServiceInvoiceLine: Record "Service Invoice Line";
        EDocument: Record "E-Document";
        TempBlob: Codeunit "Temp Blob";
        SourceDocumentHeader: RecordRef;
        SourceDocumentLines: RecordRef;
        FileInStream: InStream;
    begin
        SourceDocumentHeader.GetTable(ServiceInvoiceHeader);
        SourceDocumentLines.GetTable(ServiceInvoiceLine);
        ExportXRechnungFormat.Create(EDocumentService, EDocument, SourceDocumentHeader, SourceDocumentLines, TempBlob);
        TempBlob.CreateInStream(FileInStream);
        DEXMLDocumentValidator.ValidateXRechnungInvoiceXML(FileInStream);
        FileInStream.ResetPosition();
        TempXMLBuffer.LoadFromStream(FileInStream);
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

    local procedure VerifyOriginalInvoiceReference(var TempXMLBuffer: Record "XML Buffer" temporary; ExpectedInvoiceNo: Code[20])
    begin
        Assert.AreEqual(ExpectedInvoiceNo, GetNodeByPathWithError(TempXMLBuffer, '/ns0:CreditNote/cac:BillingReference/cac:InvoiceDocumentReference/cbc:ID'), 'The original invoice number must be exported.');
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Path, '/ns0:CreditNote/cac:BillingReference');
        Assert.RecordCount(TempXMLBuffer, 1);
        TempXMLBuffer.SetRange(Path, '/ns0:CreditNote/cac:BillingReference/cac:InvoiceDocumentReference/cbc:ID');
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
        ExportXRechnungDocument.CreateXML(SalesCrMemoHeader, XmlOutStream);
        TempBlob.CreateInStream(XmlInStream);
        DEXMLDocumentValidator.ValidateXRechnungCreditNoteXML(XmlInStream);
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
        ExportXRechnungDocument.CreateXML(ServiceCrMemoHeader, XmlOutStream);
        TempBlob.CreateInStream(XmlInStream);
        DEXMLDocumentValidator.ValidateXRechnungCreditNoteXML(XmlInStream);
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
        SourceDocumentHeader: RecordRef;
        SourceDocumentLines: RecordRef;
        FileInStream: InStream;
    begin
        SourceDocumentHeader.GetTable(SalesCrMemoHeader);
        SourceDocumentLines.GetTable(SalesCrMemoLine);
        ExportXRechnungFormat.Create(EDocumentService, EDocument, SourceDocumentHeader, SourceDocumentLines, TempBlob);
        TempBlob.CreateInStream(FileInStream);
        DEXMLDocumentValidator.ValidateXRechnungCreditNoteXML(FileInStream);
        FileInStream.ResetPosition();
        TempXMLBuffer.LoadFromStream(FileInStream);
    end;

    local procedure ExportServiceCreditMemo(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ServiceCrMemoLine: Record "Service Cr.Memo Line";
        EDocument: Record "E-Document";
        TempBlob: Codeunit "Temp Blob";
        SourceDocumentHeader: RecordRef;
        SourceDocumentLines: RecordRef;
        FileInStream: InStream;
    begin
        SourceDocumentHeader.GetTable(ServiceCrMemoHeader);
        SourceDocumentLines.GetTable(ServiceCrMemoLine);
        ExportXRechnungFormat.Create(EDocumentService, EDocument, SourceDocumentHeader, SourceDocumentLines, TempBlob);
        TempBlob.CreateInStream(FileInStream);
        DEXMLDocumentValidator.ValidateXRechnungCreditNoteXML(FileInStream);
        FileInStream.ResetPosition();
        TempXMLBuffer.LoadFromStream(FileInStream);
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

    local procedure VerifyDeliveryPartyFollowsDeliveryLocation(var TempXMLBuffer: Record "XML Buffer" temporary; DeliveryXPath: Text)
    var
        DeliveryLocationEntryNo: Integer;
    begin
        // The UBL DeliveryType sequence requires DeliveryParty after DeliveryLocation
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Type, TempXMLBuffer.Type::Element);
        TempXMLBuffer.SetRange(Path, DeliveryXPath + '/cac:DeliveryLocation');
        TempXMLBuffer.FindFirst();
        DeliveryLocationEntryNo := TempXMLBuffer."Entry No.";
        TempXMLBuffer.SetRange(Path, DeliveryXPath + '/cac:DeliveryParty');
        TempXMLBuffer.FindFirst();
        Assert.IsTrue(TempXMLBuffer."Entry No." > DeliveryLocationEntryNo, StrSubstNo(IncorrectValueErr, DeliveryXPath + '/cac:DeliveryParty'));
    end;

    local procedure VerifyHeaderData(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        DocumentTok: Label '/ubl:Invoice', Locked = true;
        Path: Text;
    begin
        Path := DocumentTok + '/cbc:InvoiceTypeCode';
        Assert.AreEqual('380', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:ID';
        Assert.AreEqual(SalesInvoiceHeader."No.", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:IssueDate';
        Assert.AreEqual(FormatDate(SalesInvoiceHeader."Document Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:DocumentCurrencyCode';
        Assert.AreEqual(GetCurrencyCode(SalesInvoiceHeader."Currency Code"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyHeaderData(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        DocumentCreditNoteTok: Label '/ns0:CreditNote', Locked = true;
        Path: Text;
    begin
        Path := DocumentCreditNoteTok + '/cbc:CreditNoteTypeCode';
        Assert.AreEqual('381', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentCreditNoteTok + '/cbc:ID';
        Assert.AreEqual(SalesCrMemoHeader."No.", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentCreditNoteTok + '/cbc:IssueDate';
        Assert.AreEqual(FormatDate(SalesCrMemoHeader."Document Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentCreditNoteTok + '/cbc:DocumentCurrencyCode';
        Assert.AreEqual(GetCurrencyCode(SalesCrMemoHeader."Currency Code"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyHeaderData(ServiceInvoiceHeader: Record "Service Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ServiceDocumentTok: Label '/ubl:Invoice', Locked = true;
        Path: Text;
    begin
        Path := ServiceDocumentTok + '/cbc:InvoiceTypeCode';
        Assert.AreEqual('380', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentTok + '/cbc:ID';
        Assert.AreEqual(ServiceInvoiceHeader."No.", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentTok + '/cbc:IssueDate';
        Assert.AreEqual(FormatDate(ServiceInvoiceHeader."Document Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentTok + '/cbc:DocumentCurrencyCode';
        Assert.AreEqual(GetCurrencyCode(ServiceInvoiceHeader."Currency Code"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyHeaderData(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ServiceDocumentCreditNoteTok: Label '/ns0:CreditNote', Locked = true;
        Path: Text;
    begin
        Path := ServiceDocumentCreditNoteTok + '/cbc:CreditNoteTypeCode';
        Assert.AreEqual('381', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentCreditNoteTok + '/cbc:ID';
        Assert.AreEqual(ServiceCrMemoHeader."No.", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentCreditNoteTok + '/cbc:IssueDate';
        Assert.AreEqual(FormatDate(ServiceCrMemoHeader."Document Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentCreditNoteTok + '/cbc:DocumentCurrencyCode';
        Assert.AreEqual(GetCurrencyCode(ServiceCrMemoHeader."Currency Code"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyBuyerReference(BuyerReference: Text[50]; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text);
    var
        Path: Text;
    begin
        Path := DocumentTok + '/cbc:BuyerReference';
        Assert.AreEqual(BuyerReference, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyAccountingSupplierParty(var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text)
    begin
        VerifyAccountingSupplierParty(TempXMLBuffer, DocumentTok, CompanyInformation.Address, CompanyInformation."Post Code", CompanyInformation.City);
    end;

    local procedure VerifyAccountingSupplierParty(var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text; ResponsibilityCenter: Record "Responsibility Center")
    begin
        VerifyAccountingSupplierParty(TempXMLBuffer, DocumentTok, ResponsibilityCenter.Address, ResponsibilityCenter."Post Code", ResponsibilityCenter.City);
    end;

    local procedure VerifyAccountingSupplierParty(var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text; Address: Text; PostCode: Code[20]; City: Text[30])
    var
        Path: Text;
    begin
        Path := DocumentTok + '/cac:PostalAddress/cbc:StreetName';
        Assert.AreEqual(Address, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:PostalAddress/cbc:CityName';
        Assert.AreEqual(City, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:PostalAddress/cbc:PostalZone';
        Assert.AreEqual(PostCode, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));

        Path := DocumentTok + '/cac:PartyTaxScheme/cbc:CompanyID';
        Assert.AreEqual(GetVATRegistrationNo(CompanyInformation."VAT Registration No.", CompanyInformation."Country/Region Code"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyAccountingCustomerParty(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        SalesDocumentPartyTok: Label '/ubl:Invoice/cac:AccountingCustomerParty/cac:Party', Locked = true;
        Path: Text;
    begin
        Path := SalesDocumentPartyTok + '/cbc:EndpointID';
        Assert.AreEqual(SalesInvoiceHeader."Sell-to E-Mail", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := SalesDocumentPartyTok + '/cac:PostalAddress/cbc:StreetName';
        Assert.AreEqual(SalesInvoiceHeader."Bill-to Address", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := SalesDocumentPartyTok + '/cac:PostalAddress/cbc:CityName';
        Assert.AreEqual(SalesInvoiceHeader."Bill-to City", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyAccountingCustomerParty(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        DocumentAccountingCustomerPartyTok: Label '/ns0:CreditNote/cac:AccountingCustomerParty/cac:Party', Locked = true;
        Path: Text;
    begin
        Path := DocumentAccountingCustomerPartyTok + '/cbc:EndpointID';
        Assert.AreEqual(SalesCrMemoHeader."Sell-to E-Mail", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentAccountingCustomerPartyTok + '/cac:PostalAddress/cbc:StreetName';
        Assert.AreEqual(SalesCrMemoHeader."Bill-to Address", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentAccountingCustomerPartyTok + '/cac:PostalAddress/cbc:CityName';
        Assert.AreEqual(SalesCrMemoHeader."Bill-to City", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyAccountingCustomerParty(ServiceInvoiceHeader: Record "Service Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        DocumentServicePartyTok: Label '/ubl:Invoice/cac:AccountingCustomerParty/cac:Party', Locked = true;
        Path: Text;
    begin
        Path := DocumentServicePartyTok + '/cbc:EndpointID';
        Assert.AreEqual(ServiceInvoiceHeader."E-Mail", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentServicePartyTok + '/cac:PostalAddress/cbc:StreetName';
        Assert.AreEqual(ServiceInvoiceHeader."Bill-to Address", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentServicePartyTok + '/cac:PostalAddress/cbc:CityName';
        Assert.AreEqual(ServiceInvoiceHeader."Bill-to City", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyAccountingCustomerParty(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ServiceDocumentAccountingCustomerPartyTok: Label '/ns0:CreditNote/cac:AccountingCustomerParty/cac:Party', Locked = true;
        Path: Text;
    begin
        Path := ServiceDocumentAccountingCustomerPartyTok + '/cbc:EndpointID';
        Assert.AreEqual(ServiceCrMemoHeader."E-Mail", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentAccountingCustomerPartyTok + '/cac:PostalAddress/cbc:StreetName';
        Assert.AreEqual(ServiceCrMemoHeader."Bill-to Address", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentAccountingCustomerPartyTok + '/cac:PostalAddress/cbc:CityName';
        Assert.AreEqual(ServiceCrMemoHeader."Bill-to City", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure GenerateEventOverrideValues(DocumentShipmentDate: Date; var PartyName: Text[100]; var CustomerName: Text[100]; var ActualDeliveryDate: Date; var DeliveryCity: Text[30]; var OrderReferenceID: Text[35]; var SalesOrderID: Code[20])
    begin
        PartyName := CopyStr(LibraryUtility.GenerateRandomText(50), 1, MaxStrLen(PartyName));
        CustomerName := CopyStr(LibraryUtility.GenerateRandomText(50), 1, MaxStrLen(CustomerName));
        // Always later than the document's shipment date, so the export can only contain it if the event override was applied
        if DocumentShipmentDate = 0D then
            DocumentShipmentDate := WorkDate();
        ActualDeliveryDate := DocumentShipmentDate + LibraryRandom.RandInt(30);
        DeliveryCity := CopyStr(LibraryUtility.GenerateRandomText(20), 1, MaxStrLen(DeliveryCity));
        OrderReferenceID := LibraryUtility.GenerateGUID();
        SalesOrderID := LibraryUtility.GenerateGUID();
    end;

    local procedure VerifyEventOverrideValues(var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text; PartyName: Text; CustomerName: Text; ActualDeliveryDate: Date; DeliveryCity: Text; OrderReferenceID: Text; SalesOrderID: Text)
    var
        Path: Text;
    begin
        Path := DocumentTok + '/cac:AccountingCustomerParty/cac:Party/cac:PartyName/cbc:Name';
        Assert.AreEqual(PartyName, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:AccountingCustomerParty/cac:Party/cac:PartyLegalEntity/cbc:RegistrationName';
        Assert.AreEqual(CustomerName, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Delivery/cbc:ActualDeliveryDate';
        Assert.AreEqual(FormatDate(ActualDeliveryDate), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Delivery/cac:DeliveryLocation/cac:Address/cbc:CityName';
        Assert.AreEqual(DeliveryCity, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:OrderReference/cbc:ID';
        Assert.AreEqual(OrderReferenceID, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:OrderReference/cbc:SalesOrderID';
        Assert.AreEqual(SalesOrderID, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyEventAddedElements(var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text; DeliveryPartyName: Text; DespatchDocumentID: Text)
    var
        Path: Text;
    begin
        Path := DocumentTok + '/cac:Delivery/cac:DeliveryParty/cac:PartyName/cbc:Name';
        Assert.AreEqual(DeliveryPartyName, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:DespatchDocumentReference/cbc:ID';
        Assert.AreEqual(DespatchDocumentID, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:DespatchDocumentReference';
        Assert.AreEqual(Path, GetNextSiblingPath(TempXMLBuffer, DocumentTok + '/cac:OrderReference'), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure GetNextSiblingPath(var TempXMLBuffer: Record "XML Buffer" temporary; XPath: Text): Text
    var
        ParentEntryNo: Integer;
        EntryNo: Integer;
    begin
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Type, TempXMLBuffer.Type::Element);
        TempXMLBuffer.SetRange(Path, XPath);
        if not TempXMLBuffer.FindFirst() then
            Error('Node not found: %1', XPath);
        ParentEntryNo := TempXMLBuffer."Parent Entry No.";
        EntryNo := TempXMLBuffer."Entry No.";

        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Type, TempXMLBuffer.Type::Element);
        TempXMLBuffer.SetRange("Parent Entry No.", ParentEntryNo);
        TempXMLBuffer.SetFilter("Entry No.", '>%1', EntryNo);
        if not TempXMLBuffer.FindFirst() then
            Error('Node %1 has no following sibling', XPath);
        exit(TempXMLBuffer.Path);
    end;

    local procedure VerifyPaymentMeans(var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text);
    var
        Path: Text;
    begin
        Path := DocumentTok + '/cbc:PaymentMeansCode';
        Assert.AreEqual('58', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyPaymentMeans(var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text; ExpectedIBAN: Text; ExpectedSWIFT: Text);
    var
        Path: Text;
    begin
        VerifyPaymentMeans(TempXMLBuffer, DocumentTok);
        Path := DocumentTok + '/cac:PayeeFinancialAccount/cbc:ID';
        Assert.AreEqual(ExpectedIBAN, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        if ExpectedSWIFT <> '' then begin
            Path := DocumentTok + '/cac:PayeeFinancialAccount/cac:FinancialInstitutionBranch/cbc:ID';
            Assert.AreEqual(ExpectedSWIFT, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        end;
    end;

    local procedure VerifyDirectDebitPaymentMeans(var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text; ExpectedMandateID: Code[35]; ExpectedPayerIBAN: Text)
    var
        Path: Text;
    begin
        Path := DocumentTok + '/cbc:PaymentMeansCode';
        Assert.AreEqual('59', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:PaymentMandate/cbc:ID';
        Assert.AreEqual(ExpectedMandateID, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual(0, GetNodeCountByPath(TempXMLBuffer, DocumentTok + '/cac:PayeeFinancialAccount'), 'BG-17 PayeeFinancialAccount must not be exported for direct debit (BR-DE-25-b).');
        Path := DocumentTok + '/cac:PaymentMandate/cac:PayerFinancialAccount/cbc:ID';
        Assert.AreEqual(ExpectedPayerIBAN, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyDirectDebitCreditorNo(var TempXMLBuffer: Record "XML Buffer" temporary; PartyTok: Text; ExpectedCreditorNo: Code[35])
    var
        Path: Text;
    begin
        Path := PartyTok + '/cac:PartyIdentification/cbc:ID';
        Assert.AreEqual(ExpectedCreditorNo, GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Assert.AreEqual('SEPA', GetLastAttributeByPathWithError(TempXMLBuffer, Path, 'schemeID'), StrSubstNo(IncorrectValueErr, Path + '/@schemeID'));
    end;

    local procedure VerifyPaymentTerms(PaymentTermsCode: Code[10]; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text);
    var
        PaymentTerms: Record "Payment Terms";
        Path: Text;
    begin
        PaymentTerms.Get(PaymentTermsCode);
        Path := DocumentTok + '/cbc:Note';
        Assert.AreEqual(PaymentTerms.Description, GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyTaxTotals(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        DocumentTaxTotalTok: Label '/ubl:Invoice/cac:TaxTotal', Locked = true;
        Path: Text;
    begin
        Path := DocumentTaxTotalTok + '/cbc:TaxAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(GetTotalTaxAmount(SalesInvoiceHeader)), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyTaxTotals(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        DocumentTaxTotalsTok: Label '/ns0:CreditNote/cac:TaxTotal', Locked = true;
        Path: Text;
    begin
        Path := DocumentTaxTotalsTok + '/cbc:TaxAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(GetTotalTaxAmount(SalesCrMemoHeader)), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyTaxTotals(ServiceInvoiceHeader: Record "Service Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ServiceDocumentTaxTotalTok: Label '/ubl:Invoice/cac:TaxTotal', Locked = true;
        Path: Text;
    begin
        Path := ServiceDocumentTaxTotalTok + '/cbc:TaxAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(GetTotalTaxAmount(ServiceInvoiceHeader)), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyTaxTotals(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ServiceDocumentTaxTotalsTok: Label '/ns0:CreditNote/cac:TaxTotal', Locked = true;
        Path: Text;
    begin
        Path := ServiceDocumentTaxTotalsTok + '/cbc:TaxAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(GetTotalTaxAmount(ServiceCrMemoHeader)), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyLegalMonetaryTotal(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        LineAmounts: Dictionary of [Text, Decimal];
        DocumentLegalMonetaryTotalTok: Label '/ubl:Invoice/cac:LegalMonetaryTotal', Locked = true;
        Path: Text;
    begin
        CalculateLineAmounts(SalesInvoiceHeader, LineAmounts);
        Path := DocumentLegalMonetaryTotalTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(LineAmounts.Get(SalesInvoiceHeader.FieldName(Amount))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentLegalMonetaryTotalTok + '/cbc:TaxExclusiveAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(LineAmounts.Get(SalesInvoiceHeader.FieldName(Amount))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentLegalMonetaryTotalTok + '/cbc:TaxInclusiveAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(LineAmounts.Get(SalesInvoiceHeader.FieldName("Amount Including VAT"))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentLegalMonetaryTotalTok + '/cbc:PayableAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(LineAmounts.Get(SalesInvoiceHeader.FieldName("Amount Including VAT"))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyLegalMonetaryTotal(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        LineAmounts: Dictionary of [Text, Decimal];
        DocumentLegalMonetaryTotalsTok: Label '/ns0:CreditNote/cac:LegalMonetaryTotal', Locked = true;
        Path: Text;
    begin
        CalculateLineAmounts(SalesCrMemoHeader, LineAmounts);
        Path := DocumentLegalMonetaryTotalsTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(LineAmounts.Get(SalesCrMemoHeader.FieldName(Amount))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentLegalMonetaryTotalsTok + '/cbc:TaxExclusiveAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(LineAmounts.Get(SalesCrMemoHeader.FieldName(Amount))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentLegalMonetaryTotalsTok + '/cbc:TaxInclusiveAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(LineAmounts.Get(SalesCrMemoHeader.FieldName("Amount Including VAT"))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentLegalMonetaryTotalsTok + '/cbc:PayableAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(LineAmounts.Get(SalesCrMemoHeader.FieldName("Amount Including VAT"))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyLegalMonetaryTotal(ServiceInvoiceHeader: Record "Service Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        LineAmounts: Dictionary of [Text, Decimal];
        ServiceDocumentLegalMonetaryTotalTok: Label '/ubl:Invoice/cac:LegalMonetaryTotal', Locked = true;
        Path: Text;
    begin
        CalculateLineAmounts(ServiceInvoiceHeader, LineAmounts);
        Path := ServiceDocumentLegalMonetaryTotalTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(LineAmounts.Get(ServiceInvoiceHeader.FieldName(Amount))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentLegalMonetaryTotalTok + '/cbc:TaxExclusiveAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(LineAmounts.Get(ServiceInvoiceHeader.FieldName(Amount))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentLegalMonetaryTotalTok + '/cbc:TaxInclusiveAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(LineAmounts.Get(ServiceInvoiceHeader.FieldName("Amount Including VAT"))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentLegalMonetaryTotalTok + '/cbc:PayableAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(LineAmounts.Get(ServiceInvoiceHeader.FieldName("Amount Including VAT"))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyLegalMonetaryTotal(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        LineAmounts: Dictionary of [Text, Decimal];
        ServiceDocumentLegalMonetaryTotalsTok: Label '/ns0:CreditNote/cac:LegalMonetaryTotal', Locked = true;
        Path: Text;
    begin
        CalculateLineAmounts(ServiceCrMemoHeader, LineAmounts);
        Path := ServiceDocumentLegalMonetaryTotalsTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(LineAmounts.Get(ServiceCrMemoHeader.FieldName(Amount))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentLegalMonetaryTotalsTok + '/cbc:TaxExclusiveAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(LineAmounts.Get(ServiceCrMemoHeader.FieldName(Amount))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentLegalMonetaryTotalsTok + '/cbc:TaxInclusiveAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(LineAmounts.Get(ServiceCrMemoHeader.FieldName("Amount Including VAT"))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := ServiceDocumentLegalMonetaryTotalsTok + '/cbc:PayableAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(LineAmounts.Get(ServiceCrMemoHeader.FieldName("Amount Including VAT"))), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyInvoiceLine(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        SalesInvoiceLine: Record "Sales Invoice Line";
        DocumentTok: Label '/ubl:Invoice/cac:InvoiceLine', Locked = true;
    begin
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.FindSet();
        VerifyFirstInvoiceLine(SalesInvoiceLine, TempXMLBuffer, DocumentTok);
        SalesInvoiceLine.Next();
        VerifySecondInvoiceLine(SalesInvoiceLine, TempXMLBuffer, DocumentTok);
    end;

    local procedure VerifyServiceInvoiceLine(ServiceInvoiceHeader: Record "Service Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ServiceInvoiceLine: Record "Service Invoice Line";
        DocumentTok: Label '/ubl:Invoice/cac:InvoiceLine', Locked = true;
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
        Path := DocumentTok + '/cbc:ID';
        Assert.AreEqual(Format(ServiceInvoiceLine."Line No."), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:InvoicedQuantity';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(ServiceInvoiceLine."Quantity"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(ServiceInvoiceLine."Amount"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cbc:Name';
        Assert.AreEqual(ServiceInvoiceLine."Description", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cac:SellersItemIdentification/cbc:ID';
        Assert.AreEqual(ServiceInvoiceLine."No.", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Price/cbc:PriceAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(ServiceInvoiceLine."Unit Price"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifySecondServiceInvoiceLine(ServiceInvoiceLine: Record "Service Invoice Line"; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text)
    var
        Path: Text;
    begin
        Path := DocumentTok + '/cbc:ID';
        Assert.AreEqual(Format(ServiceInvoiceLine."Line No."), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:InvoicedQuantity';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(ServiceInvoiceLine."Quantity"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(ServiceInvoiceLine."Amount"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cbc:Name';
        Assert.AreEqual(ServiceInvoiceLine."Description", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cac:SellersItemIdentification/cbc:ID';
        Assert.AreEqual(ServiceInvoiceLine."No.", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Price/cbc:PriceAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(ServiceInvoiceLine."Unit Price"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyServiceCrMemoLine(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ServiceCrMemoLine: Record "Service Cr.Memo Line";
        DocumentTok: Label '/ns0:CreditNote/cac:CreditNoteLine', Locked = true;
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
        Path := DocumentTok + '/cbc:ID';
        Assert.AreEqual(Format(ServiceCrMemoLine."Line No."), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:CreditedQuantity ';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(ServiceCrMemoLine."Quantity"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(ServiceCrMemoLine."Amount"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cbc:Name';
        Assert.AreEqual(ServiceCrMemoLine."Description", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cac:SellersItemIdentification/cbc:ID';
        Assert.AreEqual(ServiceCrMemoLine."No.", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Price/cbc:PriceAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(ServiceCrMemoLine."Unit Price"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifySecondServiceCrMemoLine(ServiceCrMemoLine: Record "Service Cr.Memo Line"; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text)
    var
        Path: Text;
    begin
        Path := DocumentTok + '/cbc:ID';
        Assert.AreEqual(Format(ServiceCrMemoLine."Line No."), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:CreditedQuantity ';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(ServiceCrMemoLine."Quantity"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(ServiceCrMemoLine."Amount"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cbc:Name';
        Assert.AreEqual(ServiceCrMemoLine."Description", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cac:SellersItemIdentification/cbc:ID';
        Assert.AreEqual(ServiceCrMemoLine."No.", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Price/cbc:PriceAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(ServiceCrMemoLine."Unit Price"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyFirstInvoiceLine(SalesInvoiceLine: Record "Sales Invoice Line"; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text);
    var
        Path: Text;
    begin
        Path := DocumentTok + '/cbc:ID';
        Assert.AreEqual(Format(SalesInvoiceLine."Line No."), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:InvoicedQuantity';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(SalesInvoiceLine."Quantity"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesInvoiceLine."Amount"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cbc:Name';
        Assert.AreEqual(SalesInvoiceLine."Description", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cac:SellersItemIdentification/cbc:ID';
        Assert.AreEqual(SalesInvoiceLine."No.", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Price/cbc:PriceAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(SalesInvoiceLine."Unit Price"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cac:ClassifiedTaxCategory/cbc:ID';
        Assert.AreEqual(SalesInvoiceLine."Tax Category", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:InvoicePeriod/cbc:StartDate';
        Assert.AreEqual(FormatDate(SalesInvoiceLine."Shipment Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:InvoicePeriod/cbc:EndDate';
        Assert.AreEqual(FormatDate(SalesInvoiceLine."Shipment Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifySecondInvoiceLine(SalesInvoiceLine: Record "Sales Invoice Line"; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text);
    var
        Path: Text;
    begin
        Path := DocumentTok + '/cbc:ID';
        Assert.AreEqual(Format(SalesInvoiceLine."Line No."), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:InvoicedQuantity';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(SalesInvoiceLine."Quantity"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesInvoiceLine."Amount"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cbc:Name';
        Assert.AreEqual(SalesInvoiceLine."Description", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cac:SellersItemIdentification/cbc:ID';
        Assert.AreEqual(SalesInvoiceLine."No.", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Price/cbc:PriceAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(SalesInvoiceLine."Unit Price"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cac:ClassifiedTaxCategory/cbc:ID';
        Assert.AreEqual(SalesInvoiceLine."Tax Category", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:InvoicePeriod/cbc:StartDate';
        Assert.AreEqual(FormatDate(SalesInvoiceLine."Shipment Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:InvoicePeriod/cbc:EndDate';
        Assert.AreEqual(FormatDate(SalesInvoiceLine."Shipment Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyInvoiceLineWithDiscount(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        SalesInvoiceLine: Record "Sales Invoice Line";
        DocumentTok: Label '/ubl:Invoice/cac:InvoiceLine/cac:AllowanceCharge', Locked = true;
        Path: Text;
    begin
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.FindLast();
        Path := DocumentTok + '/cbc:AllowanceChargeReason';
        Assert.AreEqual('LineDiscount', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:MultiplierFactorNumeric';
        Assert.AreEqual(ExportXRechnungDocument.FormatFiveDecimal(SalesInvoiceLine."Line Discount %"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:Amount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesInvoiceLine."Line Discount Amount"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:BaseAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesInvoiceLine."Unit Price" * SalesInvoiceLine.Quantity), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyInvoiceWithInvDiscount(SalesInvoiceHeader: Record "Sales Invoice Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        DocumentTok: Label '/ubl:Invoice/cac:AllowanceCharge', Locked = true;
        Path: Text;
    begin
        SalesInvoiceHeader.CalcFields(Amount, "Invoice Discount Amount");
        Path := DocumentTok + '/cbc:AllowanceChargeReason';
        Assert.AreEqual('Document discount', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:MultiplierFactorNumeric';
        Assert.AreEqual(ExportXRechnungDocument.FormatFiveDecimal(100 * SalesInvoiceHeader."Invoice Discount Amount" / (SalesInvoiceHeader."Invoice Discount Amount" + SalesInvoiceHeader.Amount)), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:Amount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesInvoiceHeader."Invoice Discount Amount"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:BaseAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesInvoiceHeader."Invoice Discount Amount" + SalesInvoiceHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyCrMemoLine(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        DocumentTok: Label '/ns0:CreditNote/cac:CreditNoteLine', Locked = true;
    begin
        SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesCrMemoLine.FindSet();
        VerifyFirstCrMemoLine(SalesCrMemoLine, TempXMLBuffer, DocumentTok);
        SalesCrMemoLine.Next();
        VerifySecondCrMemoLine(SalesCrMemoLine, TempXMLBuffer, DocumentTok);
    end;

    local procedure VerifyFirstCrMemoLine(SalesCrMemoLine: Record "Sales Cr.Memo Line"; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text)
    var
        Path: Text;
    begin
        Path := DocumentTok + '/cbc:ID';
        Assert.AreEqual(Format(SalesCrMemoLine."Line No."), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:CreditedQuantity ';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(SalesCrMemoLine."Quantity"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesCrMemoLine."Amount"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cbc:Name';
        Assert.AreEqual(SalesCrMemoLine."Description", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cac:SellersItemIdentification/cbc:ID';
        Assert.AreEqual(SalesCrMemoLine."No.", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Price/cbc:PriceAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(SalesCrMemoLine."Unit Price"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cac:ClassifiedTaxCategory/cbc:ID';
        Assert.AreEqual(SalesCrMemoLine."Tax Category", GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:InvoicePeriod/cbc:StartDate';
        Assert.AreEqual(FormatDate(SalesCrMemoLine."Shipment Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:InvoicePeriod/cbc:EndDate';
        Assert.AreEqual(FormatDate(SalesCrMemoLine."Shipment Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifySecondCrMemoLine(SalesCrMemoLine: Record "Sales Cr.Memo Line"; var TempXMLBuffer: Record "XML Buffer" temporary; DocumentTok: Text)
    var
        Path: Text;
    begin
        Path := DocumentTok + '/cbc:ID';
        Assert.AreEqual(Format(SalesCrMemoLine."Line No."), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:CreditedQuantity ';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(SalesCrMemoLine."Quantity"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:LineExtensionAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesCrMemoLine."Amount"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cbc:Name';
        Assert.AreEqual(SalesCrMemoLine."Description", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cac:SellersItemIdentification/cbc:ID';
        Assert.AreEqual(SalesCrMemoLine."No.", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Price/cbc:PriceAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimalUnlimited(SalesCrMemoLine."Unit Price"), GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:Item/cac:ClassifiedTaxCategory/cbc:ID';
        Assert.AreEqual(SalesCrMemoLine."Tax Category", GetLastNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:InvoicePeriod/cbc:StartDate';
        Assert.AreEqual(FormatDate(SalesCrMemoLine."Shipment Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cac:InvoicePeriod/cbc:EndDate';
        Assert.AreEqual(FormatDate(SalesCrMemoLine."Shipment Date"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyCrMemoLineWithDiscounts(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        DocumentTok: Label '/ns0:CreditNote/cac:CreditNoteLine/cac:AllowanceCharge', Locked = true;
        Path: Text;
    begin
        SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesCrMemoLine.FindLast();
        Path := DocumentTok + '/cbc:AllowanceChargeReason';
        Assert.AreEqual('LineDiscount', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:MultiplierFactorNumeric';
        Assert.AreEqual(ExportXRechnungDocument.FormatFiveDecimal(SalesCrMemoLine."Line Discount %"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:Amount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesCrMemoLine."Line Discount Amount"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:BaseAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesCrMemoLine."Unit Price" * SalesCrMemoLine.Quantity), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyCrMemoWithInvDiscount(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var TempXMLBuffer: Record "XML Buffer" temporary);
    var
        DocumentTok: Label '/ns0:CreditNote/cac:AllowanceCharge', Locked = true;
        Path: Text;
    begin
        SalesCrMemoHeader.CalcFields(Amount, "Invoice Discount Amount");
        Path := DocumentTok + '/cbc:AllowanceChargeReason';
        Assert.AreEqual('Document discount', GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:MultiplierFactorNumeric';
        Assert.AreEqual(ExportXRechnungDocument.FormatFiveDecimal(100 * SalesCrMemoHeader."Invoice Discount Amount" / (SalesCrMemoHeader."Invoice Discount Amount" + SalesCrMemoHeader.Amount)), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:Amount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesCrMemoHeader."Invoice Discount Amount"), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
        Path := DocumentTok + '/cbc:BaseAmount';
        Assert.AreEqual(ExportXRechnungDocument.FormatDecimal(SalesCrMemoHeader."Invoice Discount Amount" + SalesCrMemoHeader.Amount), GetNodeByPathWithError(TempXMLBuffer, Path), StrSubstNo(IncorrectValueErr, Path));
    end;

    local procedure VerifyInvoicePDFEmbeddedToXML(var TempXMLBuffer: Record "XML Buffer" temporary)
    begin
        TempXMLBuffer.SetRange(Path, '/ubl:Invoice/cac:AdditionalDocumentReference/cac:Attachment/cbc:EmbeddedDocumentBinaryObject');
        Assert.RecordIsNotEmpty(TempXMLBuffer, '');
    end;

    local procedure VerifyInvoicePDFNotEmbeddedToXML(var TempXMLBuffer: Record "XML Buffer" temporary)
    begin
        TempXMLBuffer.SetRange(Path, '/ubl:Invoice/cac:AdditionalDocumentReference/cac:Attachment/cbc:EmbeddedDocumentBinaryObject');
        Assert.RecordIsEmpty(TempXMLBuffer);
    end;

    local procedure VerifyCrMemoPDFEmbeddedToXML(var TempXMLBuffer: Record "XML Buffer" temporary)
    begin
        TempXMLBuffer.SetRange(Path, '/ns0:CreditNote/cac:AdditionalDocumentReference/cac:Attachment/cbc:EmbeddedDocumentBinaryObject');
        Assert.RecordIsNotEmpty(TempXMLBuffer, '');
    end;

    local procedure VerifyCSVAttachments(var TempXMLBuffer: Record "XML Buffer" temporary; FileName1: Text; CSVText1: Text; FileName2: Text; CSVText2: Text)
    begin
        // [THEN] XRechnung Electronic Document contains 2 AdditionalDocumentReference nodes
        VerifyAdditionalDocumentReferenceCount(TempXMLBuffer, 2);

        // [THEN] First attachment is verified in XML with correct ID, MIME type, and content
        VerifyCSVAttachmentInXML(TempXMLBuffer, FileName1, 'text/csv', CSVText1);

        // [THEN] Second attachment is verified in XML with correct ID, MIME type, and content
        VerifyCSVAttachmentInXML(TempXMLBuffer, FileName2, 'text/csv', CSVText2);
    end;


    local procedure VerifyAdditionalDocumentReferenceCount(var TempXMLBuffer: Record "XML Buffer" temporary; ExpectedCount: Integer)
    begin
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Type, TempXMLBuffer.Type::Element);
        TempXMLBuffer.SetRange(Path, '/ubl:Invoice/cac:AdditionalDocumentReference');
        Assert.AreEqual(ExpectedCount, TempXMLBuffer.Count, 'Incorrect number of AdditionalDocumentReference nodes');
    end;

    local procedure VerifyCSVAttachmentInXML(var TempXMLBuffer: Record "XML Buffer" temporary; AttachmentID: Text; ExpectedMIMEType: Text; ExpectedCSVText: Text)
    var
        Base64Convert: Codeunit "Base64 Convert";
        Base64EncodedContent: Text;
    begin
        Base64EncodedContent := Base64Convert.ToBase64(ExpectedCSVText);
        VerifyAttachmentInXML(TempXMLBuffer, AttachmentID, ExpectedMIMEType, Base64EncodedContent);
    end;

    local procedure VerifyAttachmentInXML(var TempXMLBuffer: Record "XML Buffer" temporary; AttachmentID: Text; ExpectedMIMEType: Text; ExpectedBase64Content: Text)
    var
        TempXMLBufferAttachment: Record "XML Buffer" temporary;
        TempXMLBufferChild: Record "XML Buffer" temporary;
        EncodedContent: Text;
        ExpectedDescription: Text;
        AttachmentEntryNo: Integer;
        EmbeddedDocEntryNo: Integer;
    begin
        // Find the AdditionalDocumentReference node with matching ID
        if not FindAttachmentByID(TempXMLBuffer, AttachmentID, TempXMLBufferAttachment) then
            Error('AdditionalDocumentReference with ID %1 not found', AttachmentID);

        // Extract file name without extension for DocumentDescription verification
        ExpectedDescription := CopyStr(AttachmentID, 1, StrPos(AttachmentID, '.') - 1);

        // Verify DocumentDescription (should match file name without extension)
        TempXMLBufferChild.Copy(TempXMLBuffer, true);
        TempXMLBufferChild.Reset();
        TempXMLBufferChild.SetRange("Parent Entry No.", TempXMLBufferAttachment."Entry No.");
        TempXMLBufferChild.SetRange(Type, TempXMLBufferChild.Type::Element);
        TempXMLBufferChild.SetRange(Name, 'DocumentDescription');
        if TempXMLBufferChild.FindFirst() then
            Assert.AreEqual(ExpectedDescription, TempXMLBufferChild.Value, 'Incorrect DocumentDescription');

        // Find the Attachment child node
        TempXMLBufferChild.Reset();
        TempXMLBufferChild.SetRange("Parent Entry No.", TempXMLBufferAttachment."Entry No.");
        TempXMLBufferChild.SetRange(Type, TempXMLBufferChild.Type::Element);
        TempXMLBufferChild.SetRange(Name, 'Attachment');
        if TempXMLBufferChild.FindFirst() then begin
            AttachmentEntryNo := TempXMLBufferChild."Entry No.";

            // Find EmbeddedDocumentBinaryObject under Attachment
            TempXMLBufferChild.Reset();
            TempXMLBufferChild.SetRange("Parent Entry No.", AttachmentEntryNo);
            TempXMLBufferChild.SetRange(Type, TempXMLBufferChild.Type::Element);
            TempXMLBufferChild.SetRange(Name, 'EmbeddedDocumentBinaryObject');
            if TempXMLBufferChild.FindFirst() then begin
                EncodedContent := TempXMLBufferChild.GetValue();
                EmbeddedDocEntryNo := TempXMLBufferChild."Entry No.";

                // Get mimeCode attribute
                TempXMLBufferChild.Reset();
                TempXMLBufferChild.SetRange("Parent Entry No.", EmbeddedDocEntryNo);
                TempXMLBufferChild.SetRange(Type, TempXMLBufferChild.Type::Attribute);
                TempXMLBufferChild.SetRange(Name, 'mimeCode');
                if TempXMLBufferChild.FindFirst() then
                    Assert.AreEqual(ExpectedMIMEType, TempXMLBufferChild.Value, 'Incorrect MIME type');

                if ExpectedBase64Content <> '' then
                    Assert.AreEqual(ExpectedBase64Content, EncodedContent, 'Attachment content does not match original value');
            end else
                Error('EmbeddedDocumentBinaryObject not found for attachment %1', AttachmentID);
        end else
            Error('Attachment node not found for attachment %1', AttachmentID);
    end;

    local procedure FindAttachmentByID(var TempXMLBuffer: Record "XML Buffer" temporary; AttachmentID: Text; var TempXMLBufferResult: Record "XML Buffer" temporary): Boolean
    var
        TempXMLBufferID: Record "XML Buffer" temporary;
    begin
        // Find all AdditionalDocumentReference nodes
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Type, TempXMLBuffer.Type::Element);
        TempXMLBuffer.SetRange(Path, '/ubl:Invoice/cac:AdditionalDocumentReference');
        if TempXMLBuffer.FindSet() then
            repeat
                // Check if this node has the matching ID child
                TempXMLBufferID.Copy(TempXMLBuffer, true);
                TempXMLBufferID.Reset();
                TempXMLBufferID.SetRange("Parent Entry No.", TempXMLBuffer."Entry No.");
                TempXMLBufferID.SetRange(Type, TempXMLBufferID.Type::Element);
                TempXMLBufferID.SetRange(Name, 'ID');
                if TempXMLBufferID.FindFirst() then
                    if TempXMLBufferID.Value = AttachmentID then begin
                        TempXMLBufferResult := TempXMLBuffer;
                        exit(true);
                    end;
            until TempXMLBuffer.Next() = 0;
        exit(false);
    end;

    local procedure GetCurrencyCode(CurrencyCode: Code[10]): Code[10];
    begin
        if CurrencyCode <> '' then
            exit(CurrencyCode);

        exit(GeneralLedgerSetup."LCY Code");
    end;

    local procedure SetEdocumentServiceEmbedPDFInExport(NewEmbedPDFInExport: Boolean);
    begin
        EDocumentService."Embed PDF in export" := NewEmbedPDFInExport;
        EDocumentService.Modify();
    end;

    local procedure CreateTrailingXRechnungService(EmbedPDFInExport: Boolean): Code[20]
    var
        TrailingEDocumentService: Record "E-Document Service";
    begin
        // Insert a second XRechnung service whose Code sorts strictly after the triggering service,
        // so that a FindLast() lookup by format would select this one instead of the triggering service.
        RemoveTrailingXRechnungServices();
        TrailingEDocumentService := EDocumentService;
        TrailingEDocumentService.Code := CopyStr(CopyStr(EDocumentService.Code, 1, MaxStrLen(TrailingEDocumentService.Code) - 1) + 'Z', 1, MaxStrLen(TrailingEDocumentService.Code));
        TrailingEDocumentService."Embed PDF in export" := EmbedPDFInExport;
        TrailingEDocumentService.Insert();
        exit(TrailingEDocumentService.Code);
    end;

    local procedure RemoveTrailingXRechnungServices()
    var
        TrailingEDocumentService: Record "E-Document Service";
    begin
        // The export path commits under codeunit-level test isolation, so remove the extra
        // service explicitly to keep the single-service assumption for the rest of the suite.
        TrailingEDocumentService.SetFilter(Code, '<>%1', EDocumentService.Code);
        TrailingEDocumentService.DeleteAll();
    end;

    local procedure SetBuyerReferenceMandatory()
    begin
        EDocumentService."Buyer Reference Mandatory" := true;
        EDocumentService.Modify();
    end;

    local procedure GetNodeByPathWithError(var TempXMLBuffer: Record "XML Buffer" temporary; XPath: Text): Text
    begin
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Type, TempXMLBuffer.Type::Element);
        TempXMLBuffer.SetRange(Path, XPath);
        if TempXMLBuffer.FindFirst() then
            exit(TempXMLBuffer.Value);
        Error('Node not found: %1', XPath);
    end;

    local procedure NodeExistsByPath(var TempXMLBuffer: Record "XML Buffer" temporary; XPath: Text): Boolean
    begin
        TempXMLBuffer.Reset();
        TempXMLBuffer.SetRange(Type, TempXMLBuffer.Type::Element);
        TempXMLBuffer.SetRange(Path, XPath);
        exit(TempXMLBuffer.FindFirst());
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

    local procedure GetVATRegistrationNo(VATRegistrationNo: Text[20]; CountryRegionCode: Code[10]): Text[30];
    begin
        if CopyStr(VATRegistrationNo, 1, 2) <> CountryRegionCode then
            exit(CountryRegionCode + VATRegistrationNo);
        exit(VATRegistrationNo);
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
        ServiceInvLine: Record "Service Invoice Line";
        Currency: Record Currency;
    begin
        GetCurrencyCode(ServiceInvoiceHeader."Currency Code", Currency);
        ServiceInvLine.SetRange("Document No.", ServiceInvoiceHeader."No.");
        ServiceInvLine.FindSet();
        if ServiceInvoiceHeader."Prices Including VAT" then
            repeat
                ServiceInvLine."Line Discount Amount" := Round(ServiceInvLine."Line Discount Amount" / (1 + ServiceInvLine."VAT %" / 100), Currency."Amount Rounding Precision");
                ServiceInvLine."Inv. Discount Amount" := Round(ServiceInvLine."Inv. Discount Amount" / (1 + ServiceInvLine."VAT %" / 100), Currency."Amount Rounding Precision");
                ServiceInvLine."Unit Price" := Round(ServiceInvLine."Unit Price" / (1 + ServiceInvLine."VAT %" / 100), Currency."Amount Rounding Precision");
                ServiceInvLine.Modify(true);
            until ServiceInvLine.Next() = 0;

        ServiceInvLine.CalcSums(Amount, "Amount Including VAT", "Inv. Discount Amount");

        if not LineAmounts.ContainsKey(ServiceInvLine.FieldName(Amount)) then
            LineAmounts.Add(ServiceInvLine.FieldName(Amount), ServiceInvLine.Amount);
        if not LineAmounts.ContainsKey(ServiceInvLine.FieldName("Amount Including VAT")) then
            LineAmounts.Add(ServiceInvLine.FieldName("Amount Including VAT"), ServiceInvLine."Amount Including VAT");
        if not LineAmounts.ContainsKey(ServiceInvLine.FieldName("Inv. Discount Amount")) then
            LineAmounts.Add(ServiceInvLine.FieldName("Inv. Discount Amount"), ServiceInvLine."Inv. Discount Amount");
    end;

    local procedure CalculateLineAmounts(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var LineAmounts: Dictionary of [Text, Decimal])
    var
        ServiceCrMemoLine: Record "Service Cr.Memo Line";
        Currency: Record Currency;
    begin
        GetCurrencyCode(ServiceCrMemoHeader."Currency Code", Currency);
        ServiceCrMemoLine.SetRange("Document No.", ServiceCrMemoHeader."No.");
        ServiceCrMemoLine.FindSet();
        if ServiceCrMemoHeader."Prices Including VAT" then
            repeat
                ServiceCrMemoLine."Line Discount Amount" := Round(ServiceCrMemoLine."Line Discount Amount" / (1 + ServiceCrMemoLine."VAT %" / 100), Currency."Amount Rounding Precision");
                ServiceCrMemoLine."Inv. Discount Amount" := Round(ServiceCrMemoLine."Inv. Discount Amount" / (1 + ServiceCrMemoLine."VAT %" / 100), Currency."Amount Rounding Precision");
                ServiceCrMemoLine."Unit Price" := Round(ServiceCrMemoLine."Unit Price" / (1 + ServiceCrMemoLine."VAT %" / 100), Currency."Amount Rounding Precision");
                ServiceCrMemoLine.Modify(true);
            until ServiceCrMemoLine.Next() = 0;

        ServiceCrMemoLine.CalcSums(Amount, "Amount Including VAT", "Inv. Discount Amount");

        if not LineAmounts.ContainsKey(ServiceCrMemoLine.FieldName(Amount)) then
            LineAmounts.Add(ServiceCrMemoLine.FieldName(Amount), ServiceCrMemoLine.Amount);
        if not LineAmounts.ContainsKey(ServiceCrMemoLine.FieldName("Amount Including VAT")) then
            LineAmounts.Add(ServiceCrMemoLine.FieldName("Amount Including VAT"), ServiceCrMemoLine."Amount Including VAT");
        if not LineAmounts.ContainsKey(ServiceCrMemoLine.FieldName("Inv. Discount Amount")) then
            LineAmounts.Add(ServiceCrMemoLine.FieldName("Inv. Discount Amount"), ServiceCrMemoLine."Inv. Discount Amount");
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
        ServiceInvLine: Record "Service Invoice Line";
    begin
        ServiceInvLine.SetRange("Document No.", ServiceInvoiceHeader."No.");
        ServiceInvLine.SetFilter(
          "VAT Calculation Type", '%1|%2|%3',
          ServiceInvLine."VAT Calculation Type"::"Normal VAT",
          ServiceInvLine."VAT Calculation Type"::"Full VAT",
          ServiceInvLine."VAT Calculation Type"::"Reverse Charge VAT");
        ServiceInvLine.CalcSums(Amount, "Amount Including VAT");
        ServiceInvLine.SetRange("VAT Calculation Type");
        exit(ServiceInvLine."Amount Including VAT" - ServiceInvLine.Amount);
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



    local procedure CreateCSVDocumentAttachment(ServiceInvoiceHeader: Record "Service Invoice Header"; FileName: Text): Text
    var
        RecRef: RecordRef;
    begin
        RecRef.GetTable(ServiceInvoiceHeader);
        exit(CreateCSVDocumentAttachment(RecRef, FileName));
    end;

    local procedure CreateCSVDocumentAttachment(RecRef: RecordRef; FileName: Text): Text
    var
        DocumentAttachment: Record "Document Attachment";
        TempBlob: Codeunit "Temp Blob";
        TextBuilder: TextBuilder;
        OutStream: OutStream;
        CSVText: Text;
    begin
        // Build CSV content using TextBuilder
        TextBuilder.AppendLine('Name,Value');
        TextBuilder.Append('Item1,100');
        CSVText := TextBuilder.ToText();

        // Create blob with CSV content
        TempBlob.CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText(CSVText);

        // Save attachment to the document
        DocumentAttachment.SaveAttachment(RecRef, FileName, TempBlob);

        exit(CSVText);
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

    local procedure FormatDate(VarDate: Date): Text[20];
    begin
        if VarDate = 0D then
            exit('1753-01-01');
        exit(Format(VarDate, 0, '<Year4>-<Month,2>-<Day,2>'));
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

    local procedure ClearShipToAddress(var ServiceHeader: Record "Service Header")
    begin
        ServiceHeader."Ship-to Code" := '';
        ServiceHeader."Ship-to Name" := '';
        ServiceHeader."Ship-to Address" := '';
        ServiceHeader."Ship-to Address 2" := '';
        ServiceHeader."Ship-to City" := '';
        ServiceHeader."Ship-to Post Code" := '';
        ServiceHeader."Ship-to County" := '';
        ServiceHeader."Ship-to Country/Region Code" := '';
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
        CountryRegion: Record "Country/Region";
        SalesInvoiceHeaderRecRef: RecordRef;
    begin
        ClearShipToAddress(SalesInvoiceHeader);
        SalesInvoiceHeader.Modify(false);
        SalesInvoiceHeaderRecRef.GetTable(SalesInvoiceHeader);
        if ShipToFieldNo = SalesInvoiceHeader.FieldNo("Ship-to Country/Region Code") then begin
#pragma warning disable AA0210
            CountryRegion.SetFilter("ISO Code", '<>%1', '');
#pragma warning restore AA0210
            CountryRegion.FindFirst();
            SalesInvoiceHeaderRecRef.Field(ShipToFieldNo).Value := CountryRegion.Code;
        end else
            SalesInvoiceHeaderRecRef.Field(ShipToFieldNo).Value := LibraryUtility.GenerateGUID();
        SalesInvoiceHeaderRecRef.Modify(false);
        SalesInvoiceHeaderRecRef.SetTable(SalesInvoiceHeader);
    end;

    local procedure VerifyNoEmptyDeliveryAddressElement(var TempXMLBuffer: Record "XML Buffer" temporary)
    var
        ElementName: Text;
    begin
        foreach ElementName in '/cbc:StreetName,/cbc:AdditionalStreetName,/cbc:CityName,/cbc:PostalZone,/cbc:CountrySubentity'.Split(',') do
            if NodeExistsByPath(TempXMLBuffer, InvoiceDeliveryAddressTok + ElementName) then
                Assert.AreNotEqual('', GetNodeByPathWithError(TempXMLBuffer, InvoiceDeliveryAddressTok + ElementName), StrSubstNo(IncorrectValueErr, InvoiceDeliveryAddressTok + ElementName));
    end;

    local procedure ResetPostingNoSeriesDateUsage()
    var
        NoSeriesLine: Record "No. Series Line";
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
        ServiceMgtSetup: Record "Service Mgt. Setup";
    begin
        SalesReceivablesSetup.Get();
        ServiceMgtSetup.Get();
        NoSeriesLine.SetFilter(
            "Series Code", '%1|%2|%3|%4|%5|%6',
            SalesReceivablesSetup."Posted Shipment Nos.", SalesReceivablesSetup."Posted Invoice Nos.",
            SalesReceivablesSetup."Posted Credit Memo Nos.", SalesReceivablesSetup."Posted Return Receipt Nos.",
            ServiceMgtSetup."Posted Service Invoice Nos.", ServiceMgtSetup."Posted Serv. Credit Memo Nos.");
        NoSeriesLine.ModifyAll("Last Date Used", 0D);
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

    local procedure CreateCustomReportSelectionWithSendToEmail(CustomerNo: Code[20]; ReportUsage: Enum "Report Selection Usage"; ReportID: Integer; SendToEmail: Text[200])
    var
        CustomReportSelection: Record "Custom Report Selection";
    begin
        LibrarySales.CreateCustomerDocumentLayout(CustomerNo, ReportUsage, ReportID, '', SendToEmail);

        // Business Central only uses the "Send To Email" of a document layout when the layout is used for the e-mail body.
        CustomReportSelection.SetRange("Source Type", Database::Customer);
        CustomReportSelection.SetRange("Source No.", CustomerNo);
        CustomReportSelection.SetRange(Usage, ReportUsage);
        CustomReportSelection.FindFirst();
        CustomReportSelection.Validate("Use for Email Body", true);
        CustomReportSelection.Modify(true);
    end;

    local procedure VerifyBuyerEndpoint(var TempXMLBuffer: Record "XML Buffer" temporary; ExpectedEndpointID: Text; ExpectedSchemeID: Text)
    begin
        Assert.AreEqual(ExpectedEndpointID, GetNodeByPathWithError(TempXMLBuffer, BuyerEndpointIDTok), StrSubstNo(IncorrectValueErr, BuyerEndpointIDTok));
        Assert.AreEqual(ExpectedSchemeID, GetAttributeByPathWithError(TempXMLBuffer, BuyerEndpointIDTok, 'schemeID'), StrSubstNo(IncorrectValueErr, BuyerEndpointIDTok + '/@schemeID'));
    end;

    local procedure Initialize();
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"XRechnung XML Document Tests");
        // LibraryEDocDE is a global instance shared by all tests of this codeunit: reset what earlier tests
        // passed to its subscribers, so a test that binds it does not inherit e.g. an added deliver-to party.
        LibraryEDocDE.ClearXRechnungOverrides();
        LibraryEDocDE.SetOrderReferenceIdToAdd('');
        if IsInitialized then begin
            // Self-heal: a prior test that asserted (and possibly failed) after inserting a trailing
            // service leaves it behind under codeunit-level isolation. Remove it so every test starts
            // from the single-service fixture regardless of a previous failure.
            RemoveTrailingXRechnungServices();
            RestoreCompanyIdentifiers();
            exit;
        end;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"XRechnung XML Document Tests");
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
        CompanyInformation."Contact Person" := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(CompanyInformation."Contact Person"));
        CompanyInformation."Phone No." := Format(LibraryRandom.RandIntInRange(1000000, 9999999));
        CompanyInformation.Modify();

        GeneralLedgerSetup.Get();

        EDocumentService.DeleteAll();
        EDocumentService.Get(LibraryEdocument.CreateService("E-Document Format"::XRechnung, "Service Integration"::"No Integration"));
        Commit();

        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"XRechnung XML Document Tests");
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

    [ConfirmHandler]
    procedure ConfirmHandlerYes(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;
}
