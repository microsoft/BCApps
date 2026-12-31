// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Peppol.Test;

using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.VAT.Registration;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.Address;
using Microsoft.Foundation.Attachment;
using Microsoft.Foundation.Company;
using Microsoft.Foundation.Enums;
using Microsoft.Foundation.Reporting;
using Microsoft.Inventory.Item;
using Microsoft.Peppol;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Sales.Receivables;
using Microsoft.Service.Document;
using Microsoft.Service.History;
using Microsoft.Service.Setup;
using Microsoft.Service.Test;
using System.IO;
using System.Text;
using System.Utilities;


codeunit 139236 "PEPPOL BIS BillingTests"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [PEPPOL] [BIS Billing]
    end;

    var
        LibraryService: Codeunit "Library - Service";
        LibraryAltCustVATReg: Codeunit "Library - Alt. Cust. VAT Reg.";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySales: Codeunit "Library - Sales";
        LibraryERM: Codeunit "Library - ERM";
        LibraryRandom: Codeunit "Library - Random";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryXPathXMLReader: Codeunit "Library - XPath XML Reader";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        Assert: Codeunit Assert;
        IsInitialized: Boolean;
        AllowanceAmountXPathTok: Label '//cac:AllowanceCharge[cac:TaxCategory/cbc:ID="%1" and cbc:Amount=%2]', Comment = '%1 - Tax category, %2 - Amount', Locked = true;
        TaxSubtotalXPathTok: Label '//cac:TaxTotal/cac:TaxSubtotal[cac:TaxCategory/cbc:ID="%1"]', Comment = '%1 - Tax category', Locked = true;
        WrongFileNameErr: Label 'File name should be: %1', Comment = '%1 - Client File Name';
        InvoiceNamespaceTxt: Label 'urn:oasis:names:specification:ubl:schema:xsd:Invoice-2', Locked = true;
        CreditNoteNamespaceTxt: Label 'urn:oasis:names:specification:ubl:schema:xsd:CreditNote-2', Locked = true;
        OrderNamespaceTxt: Label 'urn:oasis:names:specification:ubl:schema:xsd:Order-2', Locked = true;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoiceVAT()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        Customer: Record Customer;
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Invoice with VAT Registration No. and "External Document No."
        Initialize();

        // [GIVEN] Posted Sales Invoice with "VAT Registration No." = 'BE1234567890' and "External Document No." = "INV01" and text line
        Customer.Get(CreateCustomerWithAddressAndVATRegNo());
        SalesInvoiceHeader.Get(
          CreatePostSalesDoc(Customer."No.", SalesHeader."Document Type"::Invoice));
        SalesInvoiceHeader."External Document No." := LibraryUtility.GenerateGUID();
        SalesInvoiceHeader.Modify();
        MockTextSalesInvoiceLine(SalesInvoiceHeader."No.");

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] PEPPOL BIS identifers are exported in <CustomizationID> and <ProfileID>
        // [THEN] <AccountingCustomerParty> has <CompanyID> = 'BE1234567890'
        // [THEN] <OrderReference> is "INV01"
        InitXPathXMLReaderForInvoice(TempBlob);
        VerifyPEPPOLBISIdentifiers('Invoice');
        LibraryXPathXMLReader.VerifyNodeValueByXPath('cac:AccountingCustomerParty//cbc:CompanyID', Customer."VAT Registration No.");
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:OrderReference/cbc:ID', SalesInvoiceHeader."External Document No.");
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cbc:DueDate', Format(SalesInvoiceHeader."Due Date", 0, 9));
        // [THEN] One node 'InvoiceLine' created
        LibraryXPathXMLReader.VerifyNodeCountByXPath('cac:InvoiceLine', 1);
        // [THEN] <EndpointID> exported as 'BE1234567890' with VAT schema ID (TFS 340767)
        VerifyCustomerEndpoint(Customer."VAT Registration No.", GetVATSchemaID(Customer."Country/Region Code"));
        // [THEN] <TaxCurrencyCode> is not exported, one <TaxTotal> node in XML (TFS 389982)
        VerifyTaxTotalNode('Invoice', 1);
    end;

    [Test]
    procedure ExportSalesInvoiceBeforeAndAfterAlternativeVATChange()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        AltCustVATReg: Record "Alt. Cust. VAT Reg.";
        TempBlob: Codeunit "Temp Blob";
        FormatCode: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A posted invoice retains its German VAT identity and Italian address after alternative setup changes.
        Initialize();

        // [GIVEN] Invoice "SI" selects the German alternative VAT registration of Italian customer "C" before posting.
        SalesInvoiceHeader.Get(CreatePostSalesDocWithAlternativeVAT("Sales Document Type"::Invoice, AltCustVATReg));
        SalesInvoiceHeader.SetRecFilter();
        FormatCode := CreateBISElectronicDocumentFormatSalesInvoice();

        // [WHEN] The invoice is exported as PEPPOL BIS.
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, FormatCode, TempBlob);

        // [THEN] The buyer endpoint and tax identifier are German while its postal country remains Italian.
        InitXPathXMLReaderForInvoice(TempBlob);
        VerifyGermanBuyerVATWithItalianAddress();

        // [GIVEN] The alternative VAT number changes after the invoice was posted.
        AltCustVATReg.Validate("VAT Registration No.", 'DE987654321');
        AltCustVATReg.Modify(true);

        // [WHEN] The posted invoice is exported again.
        Clear(TempBlob);
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, FormatCode, TempBlob);

        // [THEN] The original posted fiscal identifier and country are retained.
        InitXPathXMLReaderForInvoice(TempBlob);
        VerifyGermanBuyerVATWithItalianAddress();
    end;

    [Test]
    procedure ExportSalesCreditMemoWithAlternativeVATCountry()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        AltCustVATReg: Record "Alt. Cust. VAT Reg.";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A sales credit memo exports its alternative VAT country independently of the buyer postal country.
        Initialize();

        // [GIVEN] Credit memo "SC" selects a German alternative registration for Italian customer "C" before posting.
        SalesCrMemoHeader.Get(CreatePostSalesDocWithAlternativeVAT("Sales Document Type"::"Credit Memo", AltCustVATReg));
        SalesCrMemoHeader.SetRecFilter();

        // [WHEN] The credit memo is exported as PEPPOL BIS.
        PEPPOLXMLExportToBlob(SalesCrMemoHeader, CreateBISElectronicDocumentFormatSalesCrMemo(), TempBlob);

        // [THEN] The buyer endpoint and tax identifier are German while its postal country remains Italian.
        InitXPathXMLReaderForCreditNote(TempBlob);
        VerifyGermanBuyerVATWithItalianAddress();
    end;

    [Test]
    procedure ExportServiceInvoiceWithDifferentVATCountry()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Service invoice conversion preserves the document VAT country for PEPPOL buyer identification.
        Initialize();

        // [GIVEN] Service invoice "SI" is posted for Italian customer "C" with a German VAT country and number.
        ServiceInvoiceHeader.Get(CreatePostServiceDocWithDifferentVATCountry("Service Document Type"::Invoice));
        ServiceInvoiceHeader.SetRecFilter();

        // [WHEN] The service invoice is exported as PEPPOL BIS.
        PEPPOLXMLExportToBlob(ServiceInvoiceHeader, CreateBISElectronicDocumentFormatServiceInvoice(), TempBlob);

        // [THEN] The buyer endpoint and tax identifier are German while its postal country remains Italian.
        InitXPathXMLReaderForInvoice(TempBlob);
        VerifyGermanBuyerVATWithItalianAddress();
    end;

    [Test]
    procedure ExportServiceCreditMemoWithDifferentVATCountry()
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Service credit memo conversion preserves the document VAT country for PEPPOL buyer identification.
        Initialize();

        // [GIVEN] Service credit memo "SC" is posted for Italian customer "C" with a German VAT country and number.
        ServiceCrMemoHeader.Get(CreatePostServiceDocWithDifferentVATCountry("Service Document Type"::"Credit Memo"));
        ServiceCrMemoHeader.SetRecFilter();

        // [WHEN] The service credit memo is exported as PEPPOL BIS.
        PEPPOLXMLExportToBlob(ServiceCrMemoHeader, CreateBISElectronicDocumentFormatServiceCrMemo(), TempBlob);

        // [THEN] The buyer endpoint and tax identifier are German while its postal country remains Italian.
        InitXPathXMLReaderForCreditNote(TempBlob);
        VerifyGermanBuyerVATWithItalianAddress();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoiceGLN()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        Customer: Record Customer;
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Invoice with GLN where "External Document No." is blank
        Initialize();

        // [GIVEN] Posted Sales Invoice with "GLN" = '1234567890123' and "External Document No." = blank
        Customer.Get(CreateCustomerWithAddressAndGLN());
        SalesInvoiceHeader.Get(
          CreatePostSalesDoc(Customer."No.", SalesHeader."Document Type"::Invoice));
        SalesInvoiceHeader."External Document No." := '';
        SalesInvoiceHeader.Modify();

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] <AccountingCustomerParty> has <ID> = '1234567890123' with <SchemeID> = '0088'
        // [THEN] <OrderReference> is not exported
        InitXPathXMLReaderForInvoice(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('cac:AccountingCustomerParty//cac:PartyLegalEntity/cbc:CompanyID', Customer.GLN);
        LibraryXPathXMLReader.VerifyAttributeValue('cac:AccountingCustomerParty//cac:PartyLegalEntity/cbc:CompanyID', 'schemeID', GetGLNSchemeID());
        LibraryXPathXMLReader.VerifyNodeAbsence('//cac:OrderReference');
        // [THEN] <EndpointID> exported as '1234567890123' with GLN schema ID (TFS 340767)
        VerifyCustomerEndpoint(Customer.GLN, GetGLNSchemeID());
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoice_CompInfVAT()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        CompanyInformation: Record "Company Information";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Invoice when Company Information has VAT Registration No.
        Initialize();

        // [GIVEN] Company has "VAT Registration No." = 'NO1234567890'
        UpdateCompanyVATRegNo();

        // [GIVEN] Posted Sales Invoice
        SalesInvoiceHeader.Get(
          CreatePostSalesDoc(CreateCustomerWithAddressAndVATRegNo(), SalesHeader."Document Type"::Invoice));

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] <AccountingSupplierParty> has <CompanyID> = 'NO1234567890'
        // [THEN] <PartyTaxScheme> has <CompanyID> = 'NO1234567890'
        CompanyInformation.Get();
        InitXPathXMLReaderForInvoice(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          'cac:AccountingSupplierParty//cbc:CompanyID', GetCompanyVATRegNo(CompanyInformation));
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          '//cac:PartyTaxScheme/cbc:CompanyID', GetCompanyVATRegNo(CompanyInformation));
        // [THEN] <EndpointID> exported as 'NO1234567890' with VAT schema ID (TFS 340767)
        VerifySupplierEndpoint(
          GetCountryPrefix(CompanyInformation."Country/Region Code") + DelChr(CompanyInformation."VAT Registration No."),
          GetVATSchemaID(CompanyInformation."Country/Region Code"));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoice_CompInfGLN()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        CompanyInformation: Record "Company Information";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Invoice when Company Information has GLN
        Initialize();

        // [GIVEN] Company has GLN = '1234567890123'
        UpdateCompanyGLN();

        // [GIVEN] Posted Sales Invoice
        SalesInvoiceHeader.Get(
          CreatePostSalesDoc(CreateCustomerWithAddressAndVATRegNo(), SalesHeader."Document Type"::Invoice));

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] <PartyLegalEntity> of <AccountingCustomerParty> has <CompanyID> = '1234567890123' with <SchemeID> = '0088'
        // [THEN] <PartyTaxScheme> has <CompanyID> = 'NO1234567890'
        CompanyInformation.Get();
        InitXPathXMLReaderForInvoice(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:PartyLegalEntity/cbc:CompanyID', CompanyInformation.GLN);
        LibraryXPathXMLReader.VerifyAttributeValue('//cac:PartyLegalEntity/cbc:CompanyID', 'schemeID', GetGLNSchemeID());
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          '//cac:PartyTaxScheme/cbc:CompanyID', GetCompanyVATRegNo(CompanyInformation));
        // [THEN] <EndpointID> exported as '1234567890123' with GLN schema ID (TFS 340767)
        VerifySupplierEndpoint(CompanyInformation.GLN, GetGLNSchemeID());
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoice_TaxCategoryS()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempBlob: Codeunit "Temp Blob";
        Instream: Instream;
        Text: Text;
    begin
        // [FEATURE] [Invoice] [Tax Category]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Invoice with Tax Category 'S' - ordinary rate
        Initialize();

        // [GIVEN] Posted Sales Invoice with Tax Category 'S', VAT Percent = 10
        SalesInvoiceHeader.Get(
          CreatePostSalesDocWithTaxCategory(
            CreateCustomerWithAddressAndGLN(), SalesHeader."Document Type"::Invoice, GetTaxCategoryS(), LibraryRandom.RandIntInRange(10, 20)));

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        TempBlob.CreateInStream(Instream);
        Instream.Read(Text);

        // [THEN] <TaxCategory> has <ID> 'S', <Percent> = 10
        InitXPathXMLReaderForInvoice(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:ID', GetTaxCategoryS());
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:Percent', Format(GetVATPctPostedSalesInvoice(SalesInvoiceHeader)));

        // [THEN] 'schemeID' attriute is not exported for TaxCategory (TFS 388773)
        LibraryXPathXMLReader.VerifyNodeCountByXPath('//cac:TaxCategory[@schemeID]', 0);
        LibraryXPathXMLReader.VerifyNodeCountByXPath('//cac:ClassifiedTaxCategory[@schemeID]', 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoice_TaxCategoryE()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice] [Tax Category]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Invoice with Tax Category 'E' - VAT Exempt
        Initialize();

        // [GIVEN] Posted Sales Invoice with Tax Category 'E'
        SalesInvoiceHeader.Get(
          CreatePostSalesDocWithTaxCategory(CreateCustomerWithAddressAndGLN(), SalesHeader."Document Type"::Invoice, GetTaxCategoryE(), 0));

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] <TaxCategory> has <ID> 'E', <Percent> = 0
        // [THEN] <TaxCategory> has <TaxExemptionReason>
        InitXPathXMLReaderForInvoice(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:ID', GetTaxCategoryE());
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:Percent', Format(0));
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          '//cac:TaxCategory/cbc:TaxExemptionReason', GetExemptReasonPostedSalesInvoice(SalesInvoiceHeader));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoice_TaxCategoryO()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice] [Tax Category]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Invoice with Tax Category 'O' - no VAT
        Initialize();

        // [GIVEN] Posted Sales Invoice with Tax Category 'O', VAT Percent = 0
        SalesInvoiceHeader.Get(
          CreatePostSalesDocWithTaxCategory(CreateCustomerWithAddressAndGLN(), SalesHeader."Document Type"::Invoice, GetTaxCategoryO(), 0));

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] <TaxCategory> has <ID> 'O'
        // [THEN] <TaxCategory> has <TaxExemptionReason>
        // [THEN] <AccountingSupplierParty> does not contain <PartyTaxScheme>
        // [THEN] <ClassifiedTaxCategory> does not contain <Percent>
        InitXPathXMLReaderForInvoice(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:ID', GetTaxCategoryO());
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          '//cac:TaxCategory/cbc:TaxExemptionReason', GetExemptReasonPostedSalesInvoice(SalesInvoiceHeader));
        LibraryXPathXMLReader.VerifyNodeAbsence('//cbc:PartyTaxScheme');
        LibraryXPathXMLReader.VerifyNodeAbsence('//cac:ClassifiedTaxCategory/cbc:Percent');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoice_TaxCategoryZ()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice] [Tax Category]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Invoice with Tax Category 'Z' - VAT Exempt for goods not included in the VAT regulations
        Initialize();

        // [GIVEN] Posted Sales Invoice with Tax Category 'Z'
        SalesInvoiceHeader.Get(
          CreatePostSalesDocWithTaxCategory(CreateCustomerWithAddressAndGLN(), SalesHeader."Document Type"::Invoice, GetTaxCategoryZ(), 0));

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] <TaxCategory> has <ID> 'Z', <Percent> = 0
        // [THEN] <TaxExemptionReason> is not exported
        InitXPathXMLReaderForInvoice(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:ID', GetTaxCategoryZ());
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:Percent', Format(0));
        LibraryXPathXMLReader.VerifyNodeAbsence('//cbc:TaxExemptionReason');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoice_TaxCategoryAE()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice] [Tax Category]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Invoice with Tax Category 'AE' - Reverse charge
        Initialize();

        // [GIVEN] Posted Sales Invoice with Tax Category 'AE' and VAT% = 10
        SalesInvoiceHeader.Get(
          CreatePostSalesDocWithTaxCategoryReverseVAT(
            CreateCustomerWithAddressAndGLN(), SalesHeader."Document Type"::Invoice, GetTaxCategoryAE(), LibraryRandom.RandIntInRange(10, 20)));

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] <TaxCategory> has <ID> 'AE', <Percent> = 0
        // [THEN] <TaxCategory> has <TaxExemptionReason>
        InitXPathXMLReaderForInvoice(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:ID', GetTaxCategoryAE());
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:Percent', Format(0));
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          '//cac:TaxCategory/cbc:TaxExemptionReason', GetExemptReasonPostedSalesInvoice(SalesInvoiceHeader));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoice_TaxCategoryG()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice] [Tax Category]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Invoice with Tax Category 'G' - Export outside EU
        Initialize();

        // [GIVEN] Posted Sales Invoice with Tax Category 'G'
        SalesInvoiceHeader.Get(
          CreatePostSalesDocWithTaxCategory(
            CreateCustomerWithAddressAndGLN(), SalesHeader."Document Type"::Invoice, GetTaxCategoryG(), 0));

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] <TaxCategory> has <ID> 'G', <Percent> = 0
        // [THEN] <TaxCategory> has <TaxExemptionReason>
        InitXPathXMLReaderForInvoice(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:ID', GetTaxCategoryG());
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:Percent', Format(0));
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          '//cac:TaxCategory/cbc:TaxExemptionReason', GetExemptReasonPostedSalesInvoice(SalesInvoiceHeader));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoice_TaxCategoryL()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice] [Tax Category]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Invoice with Tax Category 'L' // IGIC
        Initialize();

        // [GIVEN] Posted Sales Invoice with Tax Category 'L', VAT Percent = 7
        SalesInvoiceHeader.Get(
          CreatePostSalesDocWithTaxCategory(
            CreateCustomerWithAddressAndGLN(), SalesHeader."Document Type"::Invoice, GetTaxCategoryL(), LibraryRandom.RandIntInRange(10, 20)));

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] <TaxCategory> has <ID> 'L', <Percent> = 7
        InitXPathXMLReaderForInvoice(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:ID', GetTaxCategoryL());
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:Percent', Format(GetVATPctPostedSalesInvoice(SalesInvoiceHeader)));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoice_TaxCategoryM()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice] [Tax Category]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Invoice with Tax Category 'M' // IPSI
        Initialize();

        // [GIVEN] Posted Sales Invoice with Tax Category 'M', VAT Percent = 4
        SalesInvoiceHeader.Get(
          CreatePostSalesDocWithTaxCategory(
            CreateCustomerWithAddressAndGLN(), SalesHeader."Document Type"::Invoice, GetTaxCategoryM(), LibraryRandom.RandIntInRange(10, 20)));

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] <TaxCategory> has <ID> 'M', <Percent> = 4
        InitXPathXMLReaderForInvoice(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:ID', GetTaxCategoryM());
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:Percent', Format(GetVATPctPostedSalesInvoice(SalesInvoiceHeader)));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoice_TaxCategoryK()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice] [Tax Category]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Invoice with Tax Category 'K' - intra-community supply
        Initialize();

        // [GIVEN] Posted Sales Invoice with Tax Category 'K', VAT Percent = 0
        SalesInvoiceHeader.Get(
          CreatePostSalesDocWithTaxCategory(CreateCustomerWithAddressAndVATRegNo(), SalesHeader."Document Type"::Invoice, GetTaxCategoryK(), 0));

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] <TaxCategory> has <ID> 'K'
        // [THEN] <TaxCategory> has <TaxExemptionReason>
        // [THEN] <AccountingSupplierParty> does not contain <PartyTaxScheme>
        // [THEN] <ClassifiedTaxCategory> does not contain <Percent>
        InitXPathXMLReaderForInvoice(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:ID', GetTaxCategoryK());
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          '//cac:TaxCategory/cbc:TaxExemptionReason', GetExemptReasonPostedSalesInvoice(SalesInvoiceHeader));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesCreditMemoVAT()
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        Customer: Record Customer;
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Credit Memo]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Credit Memo with VAT Registration No. and "External Document No."
        Initialize();

        // [GIVEN] Posted Sales Credit Memo with "VAT Registration No." = 'BE1234567890' and "External Document No." = "INV01" and text line
        Customer.Get(CreateCustomerWithAddressAndVATRegNo());
        SalesCrMemoHeader.Get(
          CreatePostSalesDoc(Customer."No.", SalesHeader."Document Type"::"Credit Memo"));
        SalesCrMemoHeader."External Document No." := LibraryUtility.GenerateGUID();
        SalesCrMemoHeader.Modify();
        MockTextSalesCrMemoLine(SalesCrMemoHeader."No.");

        // [WHEN] Export Sales Credit Memo with PEPPOL BIS3
        SetShipToAddressOnCreditMemo(SalesCrMemoHeader);
        SalesCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesCrMemoHeader, CreateBISElectronicDocumentFormatSalesCrMemo(), TempBlob);

        // [THEN] PEPPOL BIS identifers are exported in <CustomizationID> and <ProfileID>
        // [THEN] <AccountingCustomerParty> has <CompanyID> = 'BE1234567890'
        // [THEN] <OrderReference> is "INV01"
        InitXPathXMLReaderForCreditNote(TempBlob);
        VerifyPEPPOLBISIdentifiers('CreditNote');
        LibraryXPathXMLReader.VerifyNodeValueByXPath('cac:AccountingCustomerParty//cbc:CompanyID', Customer."VAT Registration No.");
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:OrderReference/cbc:ID', SalesCrMemoHeader."External Document No.");
        // [THEN] One node 'CreditNoteLine' created
        LibraryXPathXMLReader.VerifyNodeCountByXPath('cac:CreditNoteLine', 1);
        // [THEN] <EndpointID> exported as 'BE1234567890' with VAT schema ID (TFS 340767)
        VerifyCustomerEndpoint(Customer."VAT Registration No.", GetVATSchemaID(Customer."Country/Region Code"));
        // [THEN] <TaxCurrencyCode> is not exported, one <TaxTotal> node in XML (TFS 389982)
        VerifyTaxTotalNode('CreditNote', 1);
    end;

    [Test]
    procedure ExportXmlSalesCreditMemoBillingReference()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        Customer: Record Customer;
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A credit memo exports the number and posting date of the invoice it applies to.
        Initialize();

        // [GIVEN] Customer "C" has a posted invoice and a posted credit memo referring to it.
        Customer.Get(CreateCustomerWithAddressAndVATRegNo());
        SalesInvoiceHeader.Get(CreatePostSalesDoc(Customer."No.", SalesHeader."Document Type"::Invoice));
        SalesCrMemoHeader.Get(CreatePostSalesDoc(Customer."No.", SalesHeader."Document Type"::"Credit Memo"));
        SalesCrMemoHeader."Applies-to Doc. Type" := SalesCrMemoHeader."Applies-to Doc. Type"::Invoice;
        SalesCrMemoHeader."Applies-to Doc. No." := SalesInvoiceHeader."No.";
        SalesCrMemoHeader.Modify();
        SetShipToAddressOnCreditMemo(SalesCrMemoHeader);

        // [WHEN] The credit memo is exported as PEPPOL BIS 3.0.
        SalesCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesCrMemoHeader, CreateBISElectronicDocumentFormatSalesCrMemo(), TempBlob);

        // [THEN] The billing reference contains the invoice number and posting date.
        InitXPathXMLReaderForCreditNote(TempBlob);
        VerifyCreditMemoBillingReference(SalesInvoiceHeader."No.", SalesInvoiceHeader."Posting Date");
    end;

    [Test]
    procedure ExportXmlSalesCreditMemoWithoutBillingReference()
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        Customer: Record Customer;
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A credit memo without an invoice to apply to does not export a billing reference.
        Initialize();

        // [GIVEN] Customer "C" has a posted credit memo without an invoice reference.
        Customer.Get(CreateCustomerWithAddressAndVATRegNo());
        SalesCrMemoHeader.Get(CreatePostSalesDoc(Customer."No.", SalesHeader."Document Type"::"Credit Memo"));
        SalesCrMemoHeader."Applies-to Doc. Type" := SalesCrMemoHeader."Applies-to Doc. Type"::Invoice;
        SalesCrMemoHeader."Applies-to Doc. No." := '';
        SalesCrMemoHeader.Modify();
        SetShipToAddressOnCreditMemo(SalesCrMemoHeader);

        // [WHEN] The credit memo XML is generated without document validation.
        SalesCrMemoHeader.SetRecFilter();
        ExportCreditMemoWithFormatToBlob(SalesCrMemoHeader, Enum::"PEPPOL 3.0 Format"::"PEPPOL 3.0 - Sales", TempBlob);

        // [THEN] The XML does not contain a billing reference.
        InitXPathXMLReaderForCreditNote(TempBlob);
        LibraryXPathXMLReader.VerifyNodeAbsence('cac:BillingReference');
    end;

    [Test]
    procedure SalesCreditMemoBillingReferenceClearsPreviousValues()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        PEPPOL30: Codeunit "PEPPOL30";
        InvoiceDocRefID: Text;
        InvoiceDocRefIssueDate: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Resolving a sales credit memo without an invoice reference clears values from a previous lookup.
        Initialize();

        // [GIVEN] A credit memo buffer without an invoice reference and previously populated output values.
        SalesCrMemoHeader."Applies-to Doc. Type" := SalesCrMemoHeader."Applies-to Doc. Type"::Invoice;
        InvoiceDocRefID := 'PREVIOUS-INVOICE';
        InvoiceDocRefIssueDate := Format(WorkDate(), 0, 9);

        // [WHEN] The sales credit memo is passed to the sales overload.
        PEPPOL30.GetCrMemoBillingReferenceInfo(SalesCrMemoHeader, InvoiceDocRefID, InvoiceDocRefIssueDate);

        // [THEN] Neither the previous invoice number nor its date is retained.
        VerifyEmptyCreditMemoBillingReference(InvoiceDocRefID, InvoiceDocRefIssueDate);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesCreditMemoGLN()
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        Customer: Record Customer;
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Credit Memo]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Credit Memo with GLN where "External Document No." is blank
        Initialize();

        // [GIVEN] Posted Sales Credit Memo with "GLN" = '1234567890123' and "External Document No." = blank
        Customer.Get(CreateCustomerWithAddressAndGLN());
        SalesCrMemoHeader.Get(
          CreatePostSalesDoc(Customer."No.", SalesHeader."Document Type"::"Credit Memo"));
        SalesCrMemoHeader."External Document No." := '';
        SalesCrMemoHeader.Modify();

        // [WHEN] Export Sales Credit Memo with PEPPOL BIS3
        SetShipToAddressOnCreditMemo(SalesCrMemoHeader);
        SalesCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesCrMemoHeader, CreateBISElectronicDocumentFormatSalesCrMemo(), TempBlob);

        // [THEN] <AccountingCustomerParty> has <ID> = '1234567890123' with <SchemeID> = '0088'
        // [THEN] <OrderReference> is not exported
        InitXPathXMLReaderForCreditNote(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('cac:AccountingCustomerParty//cbc:ID', Customer.GLN);
        LibraryXPathXMLReader.VerifyAttributeValue('cac:AccountingCustomerParty//cbc:ID', 'schemeID', GetGLNSchemeID());
        LibraryXPathXMLReader.VerifyNodeAbsence('//cac:OrderReference');
        // [THEN] <EndpointID> exported as '1234567890123' with GLN schema ID (TFS 340767)
        VerifyCustomerEndpoint(Customer.GLN, GetGLNSchemeID());
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesCreditMemo_CompInfVAT()
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        CompanyInformation: Record "Company Information";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Credit Memo]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Credit Memo when Company Information has VAT Registration No.
        Initialize();

        // [GIVEN] Company has "VAT Registration No." = 'NO1234567890'
        UpdateCompanyVATRegNo();

        // [GIVEN] Posted Sales Credit Memo
        SalesCrMemoHeader.Get(
          CreatePostSalesDoc(CreateCustomerWithAddressAndVATRegNo(), SalesHeader."Document Type"::"Credit Memo"));

        // [WHEN] Export Sales Credit Memo with PEPPOL BIS3
        SetShipToAddressOnCreditMemo(SalesCrMemoHeader);
        SalesCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesCrMemoHeader, CreateBISElectronicDocumentFormatSalesCrMemo(), TempBlob);

        // [THEN] <AccountingSupplierParty> has <CompanyID> = 'NO1234567890'
        // [THEN] <PartyTaxScheme> has <CompanyID> = 'NO1234567890'
        CompanyInformation.Get();
        InitXPathXMLReaderForCreditNote(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          'cac:AccountingSupplierParty//cbc:CompanyID', GetCompanyVATRegNo(CompanyInformation));
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          '//cac:PartyTaxScheme/cbc:CompanyID', GetCompanyVATRegNo(CompanyInformation));
        // [THEN] <EndpointID> exported as 'NO1234567890' with VAT schema ID (TFS 340767)
        VerifySupplierEndpoint(
          GetCountryPrefix(CompanyInformation."Country/Region Code") + DelChr(CompanyInformation."VAT Registration No."),
          GetVATSchemaID(CompanyInformation."Country/Region Code"));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesCreditMemo_CompInfGLN()
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        CompanyInformation: Record "Company Information";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Credit Memo]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Credit Memo when Company Information has GLN
        Initialize();

        // [GIVEN] Company has GLN = '1234567890123'
        UpdateCompanyGLN();

        // [GIVEN] Posted Sales Credit Memo
        SalesCrMemoHeader.Get(
          CreatePostSalesDoc(CreateCustomerWithAddressAndVATRegNo(), SalesHeader."Document Type"::"Credit Memo"));

        // [WHEN] Export Sales Credit Memo with PEPPOL BIS3
        SetShipToAddressOnCreditMemo(SalesCrMemoHeader);
        SalesCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesCrMemoHeader, CreateBISElectronicDocumentFormatSalesCrMemo(), TempBlob);

        // [THEN] <PartyLegalEntity> of <AccountingCustomerParty> has <CompanyID> = '1234567890123' with <SchemeID> = '0088'
        // [THEN] <PartyTaxScheme> has <CompanyID> = 'NO1234567890'
        CompanyInformation.Get();
        InitXPathXMLReaderForCreditNote(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:PartyLegalEntity/cbc:CompanyID', CompanyInformation.GLN);
        LibraryXPathXMLReader.VerifyAttributeValue('//cac:PartyLegalEntity/cbc:CompanyID', 'schemeID', GetGLNSchemeID());
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          '//cac:PartyTaxScheme/cbc:CompanyID', GetCompanyVATRegNo(CompanyInformation));
        // [THEN] <EndpointID> exported as '1234567890123' with GLN schema ID (TFS 340767)
        VerifySupplierEndpoint(CompanyInformation.GLN, GetGLNSchemeID());
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesCreditMemo_TaxCategoryS()
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Credit Memo] [Tax Category]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Credit Memo with Tax Category 'S' - ordinary rate
        Initialize();

        // [GIVEN] Posted Sales Credit Memo with Tax Category 'S', VAT Percent = 10
        SalesCrMemoHeader.Get(
          CreatePostSalesDocWithTaxCategory(
            CreateCustomerWithAddressAndGLN(), SalesHeader."Document Type"::"Credit Memo", GetTaxCategoryS(), LibraryRandom.RandIntInRange(10, 20)));

        // [WHEN] Export Sales Credit Memo with PEPPOL BIS3
        SetShipToAddressOnCreditMemo(SalesCrMemoHeader);
        SalesCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesCrMemoHeader, CreateBISElectronicDocumentFormatSalesCrMemo(), TempBlob);

        // [THEN] <TaxCategory> has <ID> 'S', <Percent> = 10
        InitXPathXMLReaderForCreditNote(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:ID', GetTaxCategoryS());
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:Percent', Format(GetVATPctPostedSalesCrMemo(SalesCrMemoHeader)));

        // [THEN] 'schemeID' attirbute is not exported for TaxCategory (TFS 388773)
        LibraryXPathXMLReader.VerifyNodeCountByXPath('//cac:TaxTotal//cac:TaxCategory[@schemeID]', 0);
        LibraryXPathXMLReader.VerifyNodeCountByXPath('//cac:CreditNoteLine//cac:ClassifiedTaxCategory[@schemeID]', 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesCreditMemo_TaxCategoryE()
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Credit Memo] [Tax Category]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Credit Memo with Tax Category 'E' - VAT Exempt
        Initialize();

        // [GIVEN] Posted Sales Credit Memo with Tax Category 'E'
        SalesCrMemoHeader.Get(
          CreatePostSalesDocWithTaxCategory(CreateCustomerWithAddressAndGLN(), SalesHeader."Document Type"::"Credit Memo", GetTaxCategoryE(), 0));

        // [WHEN] Export Sales Credit Memo with PEPPOL BIS3
        SetShipToAddressOnCreditMemo(SalesCrMemoHeader);
        SalesCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesCrMemoHeader, CreateBISElectronicDocumentFormatSalesCrMemo(), TempBlob);

        // [THEN] <TaxCategory> has <ID> 'E', <Percent> = 0
        // [THEN] <TaxCategory> has <TaxExemptionReason>
        InitXPathXMLReaderForCreditNote(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:ID', GetTaxCategoryE());
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:Percent', Format(0));
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          '//cac:TaxCategory/cbc:TaxExemptionReason', GetExemptReasonPostedSalesCrMemo(SalesCrMemoHeader));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesCreditMemo_TaxCategoryO()
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Credit Memo] [Tax Category]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Credit Memo with Tax Category 'O' - no VAT
        Initialize();

        // [GIVEN] Posted Sales Credit Memo with Tax Category 'O', VAT Percent = 0
        SalesCrMemoHeader.Get(
          CreatePostSalesDocWithTaxCategory(CreateCustomerWithAddressAndGLN(), SalesHeader."Document Type"::"Credit Memo", GetTaxCategoryO(), 0));

        // [WHEN] Export Sales Credit Memo with PEPPOL BIS3
        SetShipToAddressOnCreditMemo(SalesCrMemoHeader);
        SalesCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesCrMemoHeader, CreateBISElectronicDocumentFormatSalesCrMemo(), TempBlob);

        // [THEN] <TaxCategory> has <ID> 'O'
        // [THEN] <TaxCategory> has <TaxExemptionReason>
        // [THEN] <AccountingSupplierParty> does not contain <PartyTaxScheme>
        // [THEN] <ClassifiedTaxCategory> does not contain <Percent>
        InitXPathXMLReaderForCreditNote(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:ID', GetTaxCategoryO());
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          '//cac:TaxCategory/cbc:TaxExemptionReason', GetExemptReasonPostedSalesCrMemo(SalesCrMemoHeader));
        LibraryXPathXMLReader.VerifyNodeAbsence('//cbc:PartyTaxScheme');
        LibraryXPathXMLReader.VerifyNodeAbsence('//cac:ClassifiedTaxCategory/cbc:Percent');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesCreditMemo_TaxCategoryZ()
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Credit Memo] [Tax Category]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Credit Memo with Tax Category 'Z' - VAT Exempt for goods not included in the VAT regulations
        Initialize();

        // [GIVEN] Posted Sales Credit Memo with Tax Category 'Z'
        SalesCrMemoHeader.Get(
          CreatePostSalesDocWithTaxCategory(CreateCustomerWithAddressAndGLN(), SalesHeader."Document Type"::"Credit Memo", GetTaxCategoryZ(), 0));

        // [WHEN] Export Sales Credit Memo with PEPPOL BIS3
        SetShipToAddressOnCreditMemo(SalesCrMemoHeader);
        SalesCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesCrMemoHeader, CreateBISElectronicDocumentFormatSalesCrMemo(), TempBlob);

        // [THEN] <TaxCategory> has <ID> 'Z', <Percent> = 0
        // [THEN] <TaxExemptionReason> is not exported
        InitXPathXMLReaderForCreditNote(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:ID', GetTaxCategoryZ());
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:Percent', Format(0));
        LibraryXPathXMLReader.VerifyNodeAbsence('//cbc:TaxExemptionReason');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesCreditMemo_TaxCategoryAE()
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Credit Memo] [Tax Category]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Credit Memo with Tax Category 'AE' - Reverse charge
        Initialize();

        // [GIVEN] Posted Sales Credit Memo with Tax Category 'AE' and VAT% = 10
        SalesCrMemoHeader.Get(
          CreatePostSalesDocWithTaxCategoryReverseVAT(
            CreateCustomerWithAddressAndGLN(), SalesHeader."Document Type"::"Credit Memo", GetTaxCategoryAE(),
            LibraryRandom.RandIntInRange(10, 20)));

        // [WHEN] Export Sales Credit Memo with PEPPOL BIS3
        SetShipToAddressOnCreditMemo(SalesCrMemoHeader);
        SalesCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesCrMemoHeader, CreateBISElectronicDocumentFormatSalesCrMemo(), TempBlob);

        // [THEN] <TaxCategory> has <ID> 'AE', <Percent> = 0
        // [THEN] <TaxCategory> has <TaxExemptionReason>
        InitXPathXMLReaderForCreditNote(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:ID', GetTaxCategoryAE());
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:Percent', Format(0));
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          '//cac:TaxCategory/cbc:TaxExemptionReason', GetExemptReasonPostedSalesCrMemo(SalesCrMemoHeader));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesCreditMemo_TaxCategoryG()
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Credit Memo] [Tax Category]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Credit Memo with Tax Category 'G' - Export outside EU
        Initialize();

        // [GIVEN] Posted Sales Credit Memo with Tax Category 'G'
        SalesCrMemoHeader.Get(
          CreatePostSalesDocWithTaxCategory(
            CreateCustomerWithAddressAndGLN(), SalesHeader."Document Type"::"Credit Memo", GetTaxCategoryG(), 0));

        // [WHEN] Export Sales Credit Memo with PEPPOL BIS3
        SetShipToAddressOnCreditMemo(SalesCrMemoHeader);
        SalesCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesCrMemoHeader, CreateBISElectronicDocumentFormatSalesCrMemo(), TempBlob);

        // [THEN] <TaxCategory> has <ID> 'G', <Percent> = 0
        // [THEN] <TaxCategory> has <TaxExemptionReason>
        InitXPathXMLReaderForCreditNote(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:ID', GetTaxCategoryG());
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:Percent', Format(0));
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          '//cac:TaxCategory/cbc:TaxExemptionReason', GetExemptReasonPostedSalesCrMemo(SalesCrMemoHeader));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesCreditMemo_TaxCategoryL()
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Credit Memo] [Tax Category]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Credit Memo with Tax Category 'L'
        Initialize();

        // [GIVEN] Posted Sales Credit Memo with Tax Category 'L', VAT Percent = 10
        SalesCrMemoHeader.Get(
          CreatePostSalesDocWithTaxCategory(
            CreateCustomerWithAddressAndGLN(), SalesHeader."Document Type"::"Credit Memo", GetTaxCategoryL(),
            LibraryRandom.RandIntInRange(10, 20)));

        // [WHEN] Export Sales Credit Memo with PEPPOL BIS3
        SetShipToAddressOnCreditMemo(SalesCrMemoHeader);
        SalesCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesCrMemoHeader, CreateBISElectronicDocumentFormatSalesCrMemo(), TempBlob);

        // [THEN] <TaxCategory> has <ID> 'L', <Percent> = 10
        InitXPathXMLReaderForCreditNote(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:ID', GetTaxCategoryL());
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:Percent', Format(GetVATPctPostedSalesCrMemo(SalesCrMemoHeader)));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesCreditMemo_TaxCategoryM()
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Credit Memo] [Tax Category]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Credit Memo with Tax Category 'M'
        Initialize();

        // [GIVEN] Posted Sales Credit Memo with Tax Category 'M', VAT Percent = 10
        SalesCrMemoHeader.Get(
          CreatePostSalesDocWithTaxCategory(
            CreateCustomerWithAddressAndGLN(), SalesHeader."Document Type"::"Credit Memo", GetTaxCategoryM(), LibraryRandom.RandIntInRange(10, 20)));

        // [WHEN] Export Sales Credit Memo with PEPPOL BIS3
        SetShipToAddressOnCreditMemo(SalesCrMemoHeader);
        SalesCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesCrMemoHeader, CreateBISElectronicDocumentFormatSalesCrMemo(), TempBlob);

        // [THEN] <TaxCategory> has <ID> 'M', <Percent> = 10
        InitXPathXMLReaderForCreditNote(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:ID', GetTaxCategoryM());
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:Percent', Format(GetVATPctPostedSalesCrMemo(SalesCrMemoHeader)));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesCreditMemo_TaxCategoryK()
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Credit Memo] [Tax Category]
        // [SCENARIO 281593] PEPPOL BIS3. Export Sales Credit Memo with Tax Category 'K' - intra-community supply
        Initialize();

        // [GIVEN] Posted Sales Credit Memo with Tax Category 'K', VAT Percent = 0
        SalesCrMemoHeader.Get(
          CreatePostSalesDocWithTaxCategory(
            CreateCustomerWithAddressAndVATRegNo(), SalesHeader."Document Type"::"Credit Memo", GetTaxCategoryK(), 0));

        // [WHEN] Export Sales Credit Memo with PEPPOL BIS3
        SetShipToAddressOnCreditMemo(SalesCrMemoHeader);
        SalesCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesCrMemoHeader, CreateBISElectronicDocumentFormatSalesCrMemo(), TempBlob);

        // [THEN] <TaxCategory> has <ID> 'K'
        // [THEN] <TaxCategory> has <TaxExemptionReason>
        // [THEN] <AccountingSupplierParty> does not contain <PartyTaxScheme>
        // [THEN] <ClassifiedTaxCategory> does not contain <Percent>
        InitXPathXMLReaderForCreditNote(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:ID', GetTaxCategoryK());
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          '//cac:TaxCategory/cbc:TaxExemptionReason', GetExemptReasonPostedSalesCrMemo(SalesCrMemoHeader));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_ServiceInvoice()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        Customer: Record Customer;
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Service] [Invoice]
        // [SCENARIO 281593] PEPPOL BIS3. Export Service Invoice
        Initialize();

        // [GIVEN] Posted Service Invoice for Customer with GLN = '1234567890123'
        CreatePostServiceInvoice(ServiceInvoiceHeader, '');
        Customer.Get(ServiceInvoiceHeader."Customer No.");

        // [WHEN] Export Service Credit Memo with PEPPOL BIS3
        ServiceInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(ServiceInvoiceHeader, CreateBISElectronicDocumentFormatServiceInvoice(), TempBlob);

        // [THEN] <AccountingCustomerParty> has <ID> = '1234567890123' with <SchemeID> = '0088'
        // [THEN] <OrderReference> is not exported
        InitXPathXMLReaderForInvoice(TempBlob);
        VerifyPEPPOLBISIdentifiers('Invoice');
        LibraryXPathXMLReader.VerifyNodeValueByXPath('cac:AccountingCustomerParty//cbc:ID', Customer.GLN);
        LibraryXPathXMLReader.VerifyAttributeValue('cac:AccountingCustomerParty//cbc:ID', 'schemeID', GetGLNSchemeID());
        LibraryXPathXMLReader.VerifyNodeAbsence('//cac:OrderReference');
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cbc:DueDate', Format(ServiceInvoiceHeader."Due Date", 0, 9));
        // [THEN] <EndpointID> exported as '1234567890123' with GLN schema ID (TFS 340767)
        VerifyCustomerEndpoint(Customer.GLN, GetGLNSchemeID());
    end;

    [Test]
    procedure ExportXmlServiceCreditMemoBillingReference()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A service credit memo exports the number and posting date of the service invoice it applies to.
        Initialize();

        // [GIVEN] Customer "C" has a posted service invoice and a posted service credit memo referring to it.
        CreateServiceCreditMemoWithInvoiceReference(ServiceCrMemoHeader, ServiceInvoiceHeader);

        // [WHEN] The service credit memo is exported as PEPPOL BIS 3.0.
        ServiceCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(ServiceCrMemoHeader, CreateBISElectronicDocumentFormatServiceCrMemo(), TempBlob);

        // [THEN] The billing reference contains the service invoice number and posting date.
        InitXPathXMLReaderForCreditNote(TempBlob);
        VerifyCreditMemoBillingReference(ServiceInvoiceHeader."No.", ServiceInvoiceHeader."Posting Date");
    end;

    [Test]
    procedure ExportXmlServiceCreditMemoUsesCustomBillingReference()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        PEPPOLTestDocumentProvider: Codeunit "PEPPOL Test Document Provider";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A legacy document provider supplies the service credit memo billing reference.
        Initialize();

        // [GIVEN] A service credit memo and a custom provider with a different invoice reference.
        CreateServiceCreditMemoWithInvoiceReference(ServiceCrMemoHeader, ServiceInvoiceHeader);
        PEPPOLTestDocumentProvider.SetBillingReference('CUSTOM-INVOICE', WorkDate());

        // [WHEN] The credit memo is exported using the custom provider.
        ExportServiceCreditMemoWithCustomProvider(ServiceCrMemoHeader, TempBlob);

        // [THEN] The billing reference comes from the custom provider.
        InitXPathXMLReaderForCreditNote(TempBlob);
        VerifyCreditMemoBillingReference('CUSTOM-INVOICE', WorkDate());
    end;

    [Test]
    procedure ExportXmlServiceCreditMemoProviderSuppressesBillingReference()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        PEPPOLTestDocumentProvider: Codeunit "PEPPOL Test Document Provider";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A legacy document provider can omit a valid service invoice reference.
        Initialize();

        // [GIVEN] A linked service credit memo and a custom provider returning no reference.
        CreateServiceCreditMemoWithInvoiceReference(ServiceCrMemoHeader, ServiceInvoiceHeader);
        PEPPOLTestDocumentProvider.SetBillingReference('', 0D);

        // [WHEN] The credit memo is exported using the custom provider.
        ExportServiceCreditMemoWithCustomProvider(ServiceCrMemoHeader, TempBlob);

        // [THEN] The provider suppresses the billing reference.
        InitXPathXMLReaderForCreditNote(TempBlob);
        LibraryXPathXMLReader.VerifyNodeAbsence('cac:BillingReference');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_ServiceCrMemo()
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        Customer: Record Customer;
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Service] [Credit Memo]
        // [SCENARIO 281593] PEPPOL BIS3. Export Service Credit Memo
        Initialize();

        // [GIVEN] Posted Service Credit Memo for Customer with GLN = '1234567890123'
        CreatePostServiceCrMemo(ServiceCrMemoHeader, '');
        Customer.Get(ServiceCrMemoHeader."Customer No.");

        // [WHEN] Export Service Credit Memo with PEPPOL BIS3
        SetShipToAddressOnCreditMemo(ServiceCrMemoHeader);
        ServiceCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(ServiceCrMemoHeader, CreateBISElectronicDocumentFormatServiceCrMemo(), TempBlob);


        // [THEN] <AccountingCustomerParty> has <ID> = '1234567890123' with <SchemeID> = '0088'
        // [THEN] <OrderReference> is not exported
        InitXPathXMLReaderForCreditNote(TempBlob);
        VerifyPEPPOLBISIdentifiers('CreditNote');
        LibraryXPathXMLReader.VerifyNodeValueByXPath('cac:AccountingCustomerParty//cbc:ID', Customer.GLN);
        LibraryXPathXMLReader.VerifyAttributeValue('cac:AccountingCustomerParty//cbc:ID', 'schemeID', GetGLNSchemeID());
        LibraryXPathXMLReader.VerifyNodeAbsence('//cac:OrderReference');
        // [THEN] A service credit memo without an invoice reference does not export a billing reference.
        LibraryXPathXMLReader.VerifyNodeAbsence('cac:BillingReference');
        // [THEN] <EndpointID> exported as '1234567890123' with GLN schema ID (TFS 340767)
        VerifyCustomerEndpoint(Customer.GLN, GetGLNSchemeID());
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoice_BlankFields()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice]
        // [SCENARIO 340475] Export PEPPOL BIS3 Sales Invoice when Salesperson and Payment Terms are not defined
        Initialize();

        // [GIVEN] Posted Sales Invoice with blank Salesperson and Payment Terms fields
        SalesInvoiceHeader.Get(
          CreatePostSalesDoc(CreateCustomerWithAddressAndVATRegNo(), SalesHeader."Document Type"::Invoice));
        SalesInvoiceHeader."Salesperson Code" := '';
        SalesInvoiceHeader."Payment Terms Code" := '';
        SalesInvoiceHeader.Modify();

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] 'Contact' node is not exported for 'AccountingSupplierParty'
        // [THEN] 'PaymentTerms' node is not generated
        InitXPathXMLReaderForInvoice(TempBlob);
        LibraryXPathXMLReader.VerifyNodeAbsence('//cac:AccountingSupplierParty/cac:Contact');
        LibraryXPathXMLReader.VerifyNodeAbsence('//cac:PaymentTerms');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesCreditMemo_BlankFields()
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Credit Memo]
        // [SCENARIO 340475] Export PEPPOL BIS3 Sales Credit Memo when Salesperson and Payment Terms are not defined
        Initialize();

        // [GIVEN] Posted Sales Credit Memo with blank Salesperson and Payment Terms fields
        SalesCrMemoHeader.Get(
          CreatePostSalesDoc(CreateCustomerWithAddressAndVATRegNo(), SalesHeader."Document Type"::"Credit Memo"));
        SalesCrMemoHeader."Salesperson Code" := '';
        SalesCrMemoHeader."Payment Terms Code" := '';
        SalesCrMemoHeader.Modify();

        // [WHEN] Export Sales Credit Memo with PEPPOL BIS3
        SetShipToAddressOnCreditMemo(SalesCrMemoHeader);
        SalesCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesCrMemoHeader, CreateBISElectronicDocumentFormatSalesCrMemo(), TempBlob);

        // [THEN] 'Contact' node is not exported for 'AccountingSupplierParty'
        // [THEN] 'PaymentTerms' node is not generated
        InitXPathXMLReaderForCreditNote(TempBlob);
        LibraryXPathXMLReader.VerifyNodeAbsence('//cac:AccountingSupplierParty/cac:Contact');
        LibraryXPathXMLReader.VerifyNodeAbsence('//cac:PaymentTerms');
    end;

    [Test]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoice_SameVATRateDifferentTaxCategories()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice] [Tax Category]
        // [SCENARIO 15844] A Sales Invoice with the same VAT rate and different Tax Categories is exported with one <TaxSubtotal> for each Tax Category
        Initialize();

        // [GIVEN] Posted Sales Invoice with VAT Percent = 0 and two lines: Tax Category 'E' with Amount = 100, Tax Category 'Z' with Amount = 50
        SalesInvoiceHeader.Get(CreatePostSalesDocWithTwoTaxCategories(SalesHeader."Document Type"::Invoice, GetTaxCategoryE(), 100, GetTaxCategoryZ(), 50));

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] Two <TaxSubtotal> are exported: 'E' with <TaxableAmount> = 100 and 'Z' with <TaxableAmount> = 50
        InitXPathXMLReaderForInvoice(TempBlob);
        VerifyTaxTotalNode('Invoice', 2);
        VerifyTaxableAmountOfTaxCategory(GetTaxCategoryE(), 100);
        VerifyTaxableAmountOfTaxCategory(GetTaxCategoryZ(), 50);

        // [THEN] Only 'E' has a <TaxExemptionReason>
        LibraryXPathXMLReader.VerifyNodeCountByXPath(StrSubstNo(TaxSubtotalXPathTok, GetTaxCategoryE()) + '/cac:TaxCategory/cbc:TaxExemptionReason', 1);
        LibraryXPathXMLReader.VerifyNodeCountByXPath(StrSubstNo(TaxSubtotalXPathTok, GetTaxCategoryZ()) + '/cac:TaxCategory/cbc:TaxExemptionReason', 0);
    end;

    [Test]
    procedure ExportXml_PEPPOL_BIS3_SalesCreditMemo_SameVATRateDifferentTaxCategories()
    var
        SalesHeader: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Credit Memo] [Tax Category]
        // [SCENARIO 15844] A Sales Credit Memo with the same VAT rate and different Tax Categories is exported with one <TaxSubtotal> for each Tax Category
        Initialize();

        // [GIVEN] Posted Sales Credit Memo with VAT Percent = 0 and two lines: Tax Category 'E' with Amount = 100, Tax Category 'Z' with Amount = 50
        SalesCrMemoHeader.Get(CreatePostSalesDocWithTwoTaxCategories(SalesHeader."Document Type"::"Credit Memo", GetTaxCategoryE(), 100, GetTaxCategoryZ(), 50));

        // [WHEN] Export Sales Credit Memo with PEPPOL BIS3
        SalesCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesCrMemoHeader, CreateBISElectronicDocumentFormatSalesCrMemo(), TempBlob);

        // [THEN] Two <TaxSubtotal> are exported: 'E' with <TaxableAmount> = 100 and 'Z' with <TaxableAmount> = 50
        InitXPathXMLReaderForCreditNote(TempBlob);
        VerifyTaxTotalNode('Credit Memo', 2);
        VerifyTaxableAmountOfTaxCategory(GetTaxCategoryE(), 100);
        VerifyTaxableAmountOfTaxCategory(GetTaxCategoryZ(), 50);

        // [THEN] Only 'E' has a <TaxExemptionReason>
        LibraryXPathXMLReader.VerifyNodeCountByXPath(StrSubstNo(TaxSubtotalXPathTok, GetTaxCategoryE()) + '/cac:TaxCategory/cbc:TaxExemptionReason', 1);
        LibraryXPathXMLReader.VerifyNodeCountByXPath(StrSubstNo(TaxSubtotalXPathTok, GetTaxCategoryZ()) + '/cac:TaxCategory/cbc:TaxExemptionReason', 0);
    end;

    [Test]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoice_SameVATRateAndTaxCategory()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice] [Tax Category]
        // [SCENARIO 15844] A Sales Invoice with two VAT posting setups of the same VAT rate and the same Tax Category is still exported with one <TaxSubtotal>
        Initialize();

        // [GIVEN] Posted Sales Invoice with VAT Percent = 0 and two lines: Tax Category 'Z' with Amount = 100 and Tax Category 'Z' with Amount = 50
        SalesInvoiceHeader.Get(CreatePostSalesDocWithTwoTaxCategories(SalesHeader."Document Type"::Invoice, GetTaxCategoryZ(), 100, GetTaxCategoryZ(), 50));

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] One <TaxSubtotal> is exported: 'Z' with <TaxableAmount> = 150
        InitXPathXMLReaderForInvoice(TempBlob);
        VerifyTaxTotalNode('Invoice', 1);
        VerifyTaxableAmountOfTaxCategory(GetTaxCategoryZ(), 150);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoiceFCY()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        Customer: Record Customer;
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice] [Currency]
        // [SCENARIO 389982] PEPPOL BIS3. Export Sales Invoice in FCY
        Initialize();

        // [GIVEN] Posted Sales Invoice in FCY
        Customer.Get(CreateCustomerWithAddressAndVATRegNo());
        CreateSalesDoc(SalesHeader, SalesLine, Customer."No.", SalesHeader."Document Type"::Invoice, CreateCurrencyCode());
        SalesInvoiceHeader.Get(
          LibrarySales.PostSalesDocument(SalesHeader, true, true));
        SalesInvoiceHeader."External Document No." := LibraryUtility.GenerateGUID();
        SalesInvoiceHeader.Modify();

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] <TaxCurrencyCode> is not exported, one <TaxTotal> node in XML (TFS 389982)
        InitXPathXMLReaderForInvoice(TempBlob);
        VerifyTaxTotalNode('Invoice', 1);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesCreditMemoFCY()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        Customer: Record Customer;
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Credit Memo] [Currency]
        // [SCENARIO 389982] PEPPOL BIS3. Export Sales Credit Memo in FCY
        Initialize();

        // [GIVEN] Posted Sales Credit Memo in FCY
        Customer.Get(CreateCustomerWithAddressAndVATRegNo());
        CreateSalesDoc(SalesHeader, SalesLine, Customer."No.", SalesHeader."Document Type"::"Credit Memo", CreateCurrencyCode());
        SalesCrMemoHeader.Get(
          LibrarySales.PostSalesDocument(SalesHeader, true, true));
        SalesCrMemoHeader."External Document No." := LibraryUtility.GenerateGUID();
        SalesCrMemoHeader.Modify();

        // [WHEN] Export Sales Credit Memo with PEPPOL BIS3
        SetShipToAddressOnCreditMemo(SalesCrMemoHeader);
        SalesCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesCrMemoHeader, CreateBISElectronicDocumentFormatSalesCrMemo(), TempBlob);

        // [THEN] <TaxCurrencyCode> is not exported, one <TaxTotal> node in XML (TFS 389982)
        InitXPathXMLReaderForCreditNote(TempBlob);
        VerifyTaxTotalNode('CreditNote', 1);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_ServiceInvoiceFCY()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        Customer: Record Customer;
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Service] [Invoice] [Currency]
        // [SCENARIO 281593] PEPPOL BIS3. Export Service Invoice in FCY
        Initialize();

        // [GIVEN] Posted Service Invoice in FCY
        CreatePostServiceInvoice(ServiceInvoiceHeader, CreateCurrencyCode());
        Customer.Get(ServiceInvoiceHeader."Customer No.");

        // [WHEN] Export Service Invoice with PEPPOL BIS3
        ServiceInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(ServiceInvoiceHeader, CreateBISElectronicDocumentFormatServiceInvoice(), TempBlob);

        // [THEN] <TaxCurrencyCode> is not exported, one <TaxTotal> node in XML (TFS 389982)
        InitXPathXMLReaderForInvoice(TempBlob);
        VerifyTaxTotalNode('Invoice', 1);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_ServiceCrMemoFCY()
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        Customer: Record Customer;
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Service] [Credit Memo] [FCY]
        // [SCENARIO 281593] PEPPOL BIS3. Export Service Credit Memo in FCY
        Initialize();

        // [GIVEN] Posted Service Credit Memo in FCY
        CreatePostServiceCrMemo(ServiceCrMemoHeader, CreateCurrencyCode());
        Customer.Get(ServiceCrMemoHeader."Customer No.");

        // [WHEN] Export Service Credit Memo with PEPPOL BIS3
        SetShipToAddressOnCreditMemo(ServiceCrMemoHeader);
        ServiceCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(ServiceCrMemoHeader, CreateBISElectronicDocumentFormatServiceCrMemo(), TempBlob);

        // [THEN] <TaxCurrencyCode> is not exported, one <TaxTotal> node in XML (TFS 389982)
        InitXPathXMLReaderForCreditNote(TempBlob);
        VerifyTaxTotalNode('CreditNote', 1);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_SalesInvoiceLCY_InvRounding_Positive()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        Customer: Record Customer;
        VATPostingSetup: Record "VAT Posting Setup";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice] [Invoice Rounding]
        // [SCENARIO 363865] PEPPOL BIS3. Export Sales Invoice with positive invoice rounding
        Initialize();
        // [GIVEN] Invoice Rounging = 0.05 in General Ledger Setup
        UpdateGLSetupInvoiceRounding(0.05);
        LibrarySales.SetInvoiceRounding(true);

        // [GIVEN] Posted Sales Invoice has two lines with Amount = 100.01 and 100.01, VAT% = 25, invoice rounding amount = 0.02.
        Customer.Get(CreateCustomerWithAddressAndVATRegNo());
        CreateSalesHeader(SalesHeader, Customer."No.", SalesHeader."Document Type"::Invoice, '');
        CreateVATPostingSetupWithTATCalcType(
          VATPostingSetup, SalesHeader."VAT Bus. Posting Group", GetTaxCategoryS(),
          25, VATPostingSetup."VAT Calculation Type"::"Normal VAT");
        CreateSalesLineWithVAT(SalesLine, SalesHeader, VATPostingSetup."VAT Prod. Posting Group", 100.01);
        CreateSalesLineWithVAT(SalesLine, SalesHeader, VATPostingSetup."VAT Prod. Posting Group", 100.01);
        SalesInvoiceHeader.Get(
          LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] 'TaxTotal' node has 'cbc:TaxableAmount' = 200.02
        // [THEN] Two 'InvoiceLine' nodes with 'cbc:LineExtensionAmount' = 100.01 and 100.01
        // [THEN] 'LegalMonetaryTotal' node with 'cbc:PayableRoundingAmount' = 0.02 and 'cbc:PayableAmount' = 250.05
        InitXPathXMLReaderForInvoice(TempBlob);
        VerifyTaxTotalNode('Invoice', 1);
        VerifyTaxTotalAmounts(200.02, 25, 0, 0);
        VerifyInvoiceLineAmounts(100.01, 25, 1, 1);
        VerifyInvoiceLineAmounts(100.01, 25, 2, 2);
        VerifyLegalMonetaryTotalAmounts(200.02, 200.02, 250.03, 0.02, 250.05);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_SalesInvoiceLCY_InvRounding_Negative()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        Customer: Record Customer;
        VATPostingSetup: Record "VAT Posting Setup";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice] [Invoice Rounding]
        // [SCENARIO 363865] PEPPOL BIS3. Export Sales Invoice with negative invoice rounding
        Initialize();
        // [GIVEN] Invoice Rounging = 0.05 in General Ledger Setup
        UpdateGLSetupInvoiceRounding(0.05);
        LibrarySales.SetInvoiceRounding(true);

        // [GIVEN] Posted Sales Invoice has line with Amount = 100.01, VAT% = 25, invoice rounding amount = -0.01.
        Customer.Get(CreateCustomerWithAddressAndVATRegNo());
        CreateSalesHeader(SalesHeader, Customer."No.", SalesHeader."Document Type"::Invoice, '');
        CreateVATPostingSetupWithTATCalcType(
          VATPostingSetup, SalesHeader."VAT Bus. Posting Group", GetTaxCategoryS(), 25, VATPostingSetup."VAT Calculation Type"::"Normal VAT");
        CreateSalesLineWithVAT(SalesLine, SalesHeader, VATPostingSetup."VAT Prod. Posting Group", 100.01);
        SalesInvoiceHeader.Get(
          LibrarySales.PostSalesDocument(SalesHeader, true, true));
        SalesInvoiceHeader.CalcFields("Amount Including VAT");

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] 'TaxTotal' node has 'cbc:TaxableAmount' = 100.01
        // [THEN] 'InvoiceLine' node with 'cbc:LineExtensionAmount' = 100.01
        // [THEN] 'LegalMonetaryTotal' node with 'cbc:PayableRoundingAmount' = -0.01 and 'cbc:PayableAmount' = 125
        InitXPathXMLReaderForInvoice(TempBlob);
        VerifyTaxTotalNode('Invoice', 1);
        VerifyTaxTotalAmounts(100.01, 25, 0, 0);
        VerifyInvoiceLineAmounts(100.01, 25, 0, 1);
        VerifyLegalMonetaryTotalAmounts(100.01, 100.01, 125.01, -0.01, 125);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_SalesInvoiceLCY_InvRounding_NegativeTwoDiffVAT()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        Customer: Record Customer;
        VATPostingSetup: Record "VAT Posting Setup";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice] [Invoice Rounding]
        // [SCENARIO 363865] PEPPOL BIS3. Export Sales Invoice 2 lines with negative invoice rounding
        Initialize();
        // [GIVEN] Invoice Rounging = 0.05 in General Ledger Setup
        UpdateGLSetupInvoiceRounding(0.05);
        LibrarySales.SetInvoiceRounding(true);

        // [GIVEN] Posted Sales Invoice has two lines: Amount = 100.01, VAT% = 25, Amount = 100.01, VAT% = 10, invoice rounding amount = -0.01.
        Customer.Get(CreateCustomerWithAddressAndVATRegNo());
        CreateSalesHeader(SalesHeader, Customer."No.", SalesHeader."Document Type"::Invoice, '');
        CreateVATPostingSetupWithTATCalcType(
          VATPostingSetup, SalesHeader."VAT Bus. Posting Group", GetTaxCategoryS(), 25, VATPostingSetup."VAT Calculation Type"::"Normal VAT");
        CreateSalesLineWithVAT(SalesLine, SalesHeader, VATPostingSetup."VAT Prod. Posting Group", 100.01);
        CreateVATPostingSetupWithTATCalcType(
          VATPostingSetup, SalesHeader."VAT Bus. Posting Group", GetTaxCategoryS(), 10, VATPostingSetup."VAT Calculation Type"::"Normal VAT");
        CreateSalesLineWithVAT(SalesLine, SalesHeader, VATPostingSetup."VAT Prod. Posting Group", 100.01);
        SalesInvoiceHeader.Get(
          LibrarySales.PostSalesDocument(SalesHeader, true, true));
        SalesInvoiceHeader.CalcFields("Amount Including VAT");

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] Two 'TaxTotal' nodes with 'cbc:TaxableAmount' = 100.01
        // [THEN] Two 'InvoiceLine' nodes with 'cbc:LineExtensionAmount' = 100.01 and 100.01
        // [THEN] 'LegalMonetaryTotal' node with 'cbc:PayableRoundingAmount' = -0.02 and 'cbc:PayableAmount' = 235
        InitXPathXMLReaderForInvoice(TempBlob);
        VerifyTaxTotalNode('Invoice', 2);
        VerifyTaxTotalAmounts(100.01, 10, 0, 0);
        VerifyTaxTotalAmounts(100.01, 25, 1, 1);
        VerifyInvoiceLineAmounts(100.01, 25, 1, 2);
        VerifyInvoiceLineAmounts(100.01, 10, 2, 3);
        VerifyLegalMonetaryTotalAmounts(200.02, 200.02, 235.02, -0.02, 235);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_SalesCrMemoLCY_InvRounding_Positive()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        Customer: Record Customer;
        VATPostingSetup: Record "VAT Posting Setup";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Credit Memo] [Invoice Rounding]
        // [SCENARIO 363865] PEPPOL BIS3. Export Sales Credit Memo with positive invoice rounding
        Initialize();
        // [GIVEN] Invoice Rounging = 0.05 in General Ledger Setup
        UpdateGLSetupInvoiceRounding(0.05);
        LibrarySales.SetInvoiceRounding(true);

        // [GIVEN] Posted Sales Credit Memo has two lines with Amount = 100.01 and 100.01, VAT% = 25, invoice rounding amount = 0.02.
        Customer.Get(CreateCustomerWithAddressAndVATRegNo());
        CreateSalesHeader(SalesHeader, Customer."No.", SalesHeader."Document Type"::"Credit Memo", '');
        CreateVATPostingSetupWithTATCalcType(
          VATPostingSetup, SalesHeader."VAT Bus. Posting Group", GetTaxCategoryS(), 25, VATPostingSetup."VAT Calculation Type"::"Normal VAT");
        CreateSalesLineWithVAT(SalesLine, SalesHeader, VATPostingSetup."VAT Prod. Posting Group", 100.01);
        CreateSalesLineWithVAT(SalesLine, SalesHeader, VATPostingSetup."VAT Prod. Posting Group", 100.01);
        SalesCrMemoHeader.Get(
          LibrarySales.PostSalesDocument(SalesHeader, true, true));
        SalesCrMemoHeader.CalcFields("Amount Including VAT");

        // [WHEN] Export Sales Credit Memo with PEPPOL BIS3
        SetShipToAddressOnCreditMemo(SalesCrMemoHeader);
        SalesCrMemoHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesCrMemoHeader, CreateBISElectronicDocumentFormatSalesCrMemo(), TempBlob);

        // [THEN] 'TaxTotal' node has 'cbc:TaxableAmount' = 200.02
        // [THEN] Two 'InvoiceLine' nodes with 'cbc:LineExtensionAmount' = 100.01 and 100.01
        // [THEN] 'LegalMonetaryTotal' node with 'cbc:PayableRoundingAmount' = 0.02 and 'cbc:PayableAmount' = 250.05
        InitXPathXMLReaderForCreditNote(TempBlob);
        VerifyTaxTotalNode('CreditNote', 1);
        VerifyTaxTotalAmounts(200.02, 25, 0, 0);
        VerifyInvoiceLineAmounts(100.01, 25, 1, 1);
        VerifyInvoiceLineAmounts(100.01, 25, 2, 2);
        VerifyLegalMonetaryTotalAmounts(200.02, 200.02, 250.03, 0.02, 250.05);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_ServiceInvoiceLCY_InvRounding_Positive()
    var
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        Customer: Record Customer;
        VATPostingSetup: Record "VAT Posting Setup";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice] [Invoice Rounding] [Service]
        // [SCENARIO 486744] PEPPOL BIS3. Export Service Invoice with positive invoice rounding
        Initialize();
        // [GIVEN] Invoice Rounging = 0.05 in General Ledger Setup
        UpdateGLSetupInvoiceRounding(0.05);
        LibrarySales.SetInvoiceRounding(true);

        // [GIVEN] Posted Service Invoice has two lines with Amount = 100.01 and 100.01, VAT% = 25, invoice rounding amount = 0.02.
        SetupServiceMgtSetupTemplates();

        Customer.Get(CreateCustomerWithAddressAndGLN());
        LibraryService.CreateServiceHeader(ServiceHeader, ServiceHeader."Document Type"::Invoice, Customer."No.");
        ServiceHeader.Validate("Due Date", LibraryRandom.RandDate(10));
        ServiceHeader.Validate("E-Mail", 'sellto@example.com');
        ServiceHeader.Modify(true);
        CreateVATPostingSetupWithTATCalcType(
          VATPostingSetup, ServiceHeader."VAT Bus. Posting Group", GetTaxCategoryS(),
          25, VATPostingSetup."VAT Calculation Type"::"Normal VAT");
        CreateServiceLineWithVAT(ServiceLine, ServiceHeader, VATPostingSetup."VAT Prod. Posting Group", 100.01);
        CreateServiceLineWithVAT(ServiceLine, ServiceHeader, VATPostingSetup."VAT Prod. Posting Group", 100.01);
        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);
#pragma warning disable AA0210
        ServiceInvoiceHeader.SetRange("Pre-Assigned No.", ServiceHeader."No.");
#pragma warning restore AA0210
        ServiceInvoiceHeader.FindFirst();

        // [WHEN] Export Service Invoice with PEPPOL BIS3
        ServiceInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(ServiceInvoiceHeader, CreateBISElectronicDocumentFormatServiceInvoice(), TempBlob);

        // [THEN] 'TaxTotal' node has 'cbc:TaxableAmount' = 200.02
        // [THEN] Two 'InvoiceLine' nodes with 'cbc:LineExtensionAmount' = 100.01 and 100.01
        // [THEN] 'LegalMonetaryTotal' node with 'cbc:PayableRoundingAmount' = 0.02 and 'cbc:PayableAmount' = 250.05
        InitXPathXMLReaderForInvoice(TempBlob);
        VerifyTaxTotalNode('Invoice', 1);
        VerifyTaxTotalAmounts(200.02, 25, 0, 0);
        VerifyInvoiceLineAmounts(100.01, 25, 1, 1);
        VerifyInvoiceLineAmounts(100.01, 25, 2, 2);
        VerifyLegalMonetaryTotalAmounts(200.02, 200.02, 250.03, 0.02, 250.05);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXmlToVerifyFileName()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        Customer: Record Customer;
        FileMgt: Codeunit "File Management";
        ActualClientFileName: Text;
        ExpectedClientFileName: Text;
    begin
        // [SCENARIO 435433] To verify if file name with Electronic Document option from Posted Sales Invoice is following a nomenclature : CompanyName - Invoice Document No.xml
        Initialize();

        // [GIVEN] Create a Posted Sales Invoice document.
        Customer.Get(CreateCustomerWithAddressAndVATRegNo());
        SalesInvoiceHeader.Get(
          CreatePostSalesDoc(Customer."No.", SalesHeader."Document Type"::Invoice));
        SalesInvoiceHeader."External Document No." := LibraryUtility.GenerateGUID();
        SalesInvoiceHeader."Your Reference" := CopyStr(LibraryRandom.RandText(35), 1, 35);
        SalesInvoiceHeader.Modify();
        MockTextSalesInvoiceLine(SalesInvoiceHeader."No.");
        ExpectedClientFileName := CopyStr(
            StrSubstNo('%1 - %2 %3.%4', FileMgt.StripNotsupportChrInFileName(CompanyName), Format("Sales Document Type"::Invoice), SalesInvoiceHeader."No.", 'xml'), 1, 250);

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        ActualClientFileName := GetXMLExportFileName(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice());

        // [THEN] Client File Name should be CompanyName - Invoice Document No.xml
        Assert.AreEqual(ExpectedClientFileName, ActualClientFileName, StrSubstNo(WrongFileNameErr, ExpectedClientFileName));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure GetAccountingSupplierPartyLegalEntity_VATRegNo_DK()
    var
        CompanyInfo: Record "Company Information";
        CountryRegion: Record "Country/Region";
        PEPPOLMgt: Codeunit PEPPOL30;
        PartyLegalEntityRegName: Text;
        PartyLegalEntityCompanyID: Text;
        PartyLegalEntitySchemeID: Text;
        SupplierRegAddrCityName: Text;
        SupplierRegAddrCountryIdCode: Text;
        SupplRegAddrCountryIdListId: Text;
    begin
        // [FEATURE] [UT]
        // [SCENARIO 533311] DK VAT Registration No. always should have a prefix in Supplier Legal Entity.
        Initialize();

        // [GIVEN] Company Information with DK VAT Registration No. = '12345678'
        CompanyInfo.Get();
        CompanyInfo.GLN := '';
        CompanyInfo."Use GLN in Electronic Document" := true;
        CompanyInfo.Validate("Country/Region Code", GetISOCountryCodeDK());
        CompanyInfo."VAT Registration No." := Format(LibraryRandom.RandIntInRange(10000000, 99999999));
        CompanyInfo.Modify();

        // [WHEN] Get Accounting Supplier Party Legal Entity
        PEPPOLMgt.GetAccountingSupplierPartyLegalEntityBIS(
          PartyLegalEntityRegName, PartyLegalEntityCompanyID, PartyLegalEntitySchemeID, SupplierRegAddrCityName,
          SupplierRegAddrCountryIdCode, SupplRegAddrCountryIdListId);

        // [THEN] VAT Registration No. should have a prefix, , SchemaID is taken from CountryRegion (0184)
        CountryRegion.Get(CompanyInfo."Country/Region Code");
        Assert.AreEqual(CompanyInfo.Name, PartyLegalEntityRegName, '');
        Assert.AreEqual(GetISOCountryCodeDK() + CompanyInfo."VAT Registration No.", PartyLegalEntityCompanyID, '');
        Assert.AreEqual(CountryRegion."VAT Scheme", PartyLegalEntitySchemeID, '');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure GetAccountingCustomerPartyLegalEntity_VATRegNo_DK()
    var
        SalesHeader: Record "Sales Header";
        Customer: Record Customer;
        CountryRegion: Record "Country/Region";
        PEPPOLMgt: Codeunit PEPPOL30;
        CustPartyLegalEntityRegName: Text;
        CustPartyLegalEntityCompanyID: Text;
        CustPartyLegalEntityIDSchemeID: Text;
    begin
        // [FEATURE] [UT]
        // [SCENARIO 533311] DK VAT Registration No. always should have a prefix in Customer Legal Entity.
        Initialize();

        // [GIVEN] Customer with DK VAT Registration No. = '12345678'
        LibrarySales.CreateCustomer(Customer);
        Customer."Country/Region Code" := GetISOCountryCodeDK();
        Customer."VAT Registration No." := Format(LibraryRandom.RandIntInRange(10000000, 99999999));
        Customer.GLN := '';
        Customer."Use GLN in Electronic Document" := true;
        Customer.Modify();

        SalesHeader.Validate("Bill-to Customer No.", Customer."No.");
        SalesHeader.Validate("VAT Registration No.", Customer."VAT Registration No.");

        // [WHEN] Get Accounting Customer Party Legal Entity
        PEPPOLMgt.GetAccountingCustomerPartyLegalEntityBIS(
          SalesHeader, CustPartyLegalEntityRegName, CustPartyLegalEntityCompanyID, CustPartyLegalEntityIDSchemeID);

        // [THEN] VAT Registration No. should have a prefix, SchemaID is taken from CountryRegion (0184)
        CountryRegion.Get(Customer."Country/Region Code");
        Assert.AreEqual(Customer.Name, CustPartyLegalEntityRegName, '');
        Assert.AreEqual(GetISOCountryCodeDK() + Customer."VAT Registration No.", CustPartyLegalEntityCompanyID, '');
        Assert.AreEqual(CountryRegion."VAT Scheme", CustPartyLegalEntityIDSchemeID, '');
    end;

    [Test]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoiceDocumentAttachment()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        DocumentAttachment: Record "Document Attachment";
        TempBlob: Codeunit "Temp Blob";
        TempBlobXML: Codeunit "Temp Blob";
        Base64Convert: Codeunit "Base64 Convert";
        RecordRef: RecordRef;
        InStream: InStream;
        OutStream: OutStream;
    begin
        // [FEATURE] [Invoice] [Document Attachment]
        //
        Initialize();

        // [GIVEN] Posted Sales Invoice
        SalesInvoiceHeader.Get(
          CreatePostSalesDocWithTaxCategory(
            CreateCustomerWithAddressAndGLN(), SalesHeader."Document Type"::Invoice, GetTaxCategoryS(), LibraryRandom.RandIntInRange(10, 20)));

        TempBlob.CreateOutStream(OutStream);
        OutStream.WriteText('Test');
        TempBlob.CreateInStream(InStream);
        RecordRef.GetTable(SalesInvoiceHeader);
        DocumentAttachment.SaveAttachmentFromStream(InStream, RecordRef, 'Test.pdf');

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlobXML);

        // [THEN]
        InitXPathXMLReaderForInvoice(TempBlobXML);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:AdditionalDocumentReference/cbc:ID', SalesInvoiceHeader."No.");
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:Attachment/cbc:EmbeddedDocumentBinaryObject', Base64Convert.ToBase64('Test'));
    end;

    [Test]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoice_CheckTaxTotalWhenUnitPriceZero()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesLine: Record "Sales Line";
        TempBlob: Codeunit "Temp Blob";
        VatPer: Decimal;
    begin
        // [SCENARIO 580032] Peppol invoice with zero amount not generated correctly and does not pass validation.
        Initialize();

        // [GIVEN] Posted Sales Invoice.
        Customer.Get(CreateCustomerWithAddressAndVATRegNo());
        CreateSalesDocWithItemAndZeroUnitOrice(SalesHeader, SalesLine, Customer."No.", SalesHeader."Document Type"::Invoice, CreateCurrencyCode());
        VatPer := SalesLine."VAT %";
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] Verify Tax Total Amounts
        InitXPathXMLReaderForInvoice(TempBlob);
        VerifyTaxTotalAmounts(0, VatPer, 0, 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoice_TaxCategoryEZeroValue()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        CompanyInformation: Record "Company Information";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice] [Tax Category]
        // [SCENARIO 633222] PEPPOL BIS3. Export zero-value Sales Invoice with Tax Category 'E' - VAT Exempt still exports Seller VAT Identifier
        Initialize();

        // [GIVEN] Company has "VAT Registration No." = 'NO1234567890'
        UpdateCompanyVATRegNo();

        // [GIVEN] Posted Sales Invoice with Tax Category 'E' and a fully discounted (zero-value) line
        SalesInvoiceHeader.Get(
          CreatePostSalesDocWithTaxCategoryAndFullLineDiscount(
            CreateCustomerWithAddressAndVATRegNo(), SalesHeader."Document Type"::Invoice, GetTaxCategoryE(), 0));

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] <PartyTaxScheme> with Seller VAT Identifier <CompanyID> is exported even though the invoice total is zero
        CompanyInformation.Get();
        InitXPathXMLReaderForInvoice(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          '//cac:PartyTaxScheme/cbc:CompanyID', GetCompanyVATRegNo(CompanyInformation));
        // [THEN] <TaxCategory> has <ID> 'E'
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:TaxCategory/cbc:ID', GetTaxCategoryE());
    end;

    [Test]
    procedure ExportXml_PEPPOL_BIS3_PurchaseOrder()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        TempBlob: Codeunit "Temp Blob";
        Quantity: Decimal;
        UnitCost: Decimal;
    begin
        // [FEATURE] [Purchase Order]
        // [SCENARIO] PEPPOL BIS3. Export an unposted Purchase Order to PEPPOL 3.0 Order XML
        // [SCENARIO] and verify the general header identifiers, party info and a single order line are produced.
        Initialize();

        // [GIVEN] A vendor identified by GLN, and a Purchase Order with one item line
        CreateVendorWithAddressAndGLN(Vendor);
        Quantity := LibraryRandom.RandIntInRange(2, 10);
        UnitCost := LibraryRandom.RandDecInRange(10, 100, 2);
        CreatePurchaseOrderWithItemLine(PurchaseHeader, PurchaseLine, Vendor."No.", Quantity, UnitCost);
        PurchaseHeader.Validate("Vendor Order No.", LibraryUtility.GenerateGUID());
        PurchaseHeader.Validate("Your Reference", LibraryUtility.GenerateGUID());
        PurchaseHeader.Modify(true);

        // [WHEN] The Purchase Order is exported with the PEPPOL 3.0 Purchase format
        ExportPurchaseOrderToBlob(PurchaseHeader, TempBlob);

        // [THEN] The PEPPOL Ordering 3.0 identifiers, order id, issue date, sales order id and buyer reference are exported
        InitXPathXMLReaderForOrder(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cbc:CustomizationID', 'urn:fdc:peppol.eu:poacc:trns:order:3');
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cbc:ProfileID', 'urn:fdc:peppol.eu:poacc:bis:ordering:3');
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cbc:ID', PurchaseHeader."No.");
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cbc:IssueDate', Format(PurchaseHeader."Document Date", 0, 9));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cbc:SalesOrderID', PurchaseHeader."Vendor Order No.");
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cbc:CustomerReference', PurchaseHeader."Your Reference");

        // [THEN] <SellerSupplierParty> has <EndpointID> = vendor's GLN with GLN schemeID
        LibraryXPathXMLReader.VerifyNodeValueByXPath('cac:SellerSupplierParty//cbc:EndpointID', Vendor.GLN);
        LibraryXPathXMLReader.VerifyAttributeValue('cac:SellerSupplierParty//cbc:EndpointID', 'schemeID', GetGLNSchemeID());
        LibraryXPathXMLReader.VerifyNodeValueByXPath('cac:SellerSupplierParty//cac:PartyIdentification/cbc:ID', Vendor."No.");

        // [THEN] Exactly one <OrderLine> is created for the single purchase line, with quantity and price
        LibraryXPathXMLReader.VerifyNodeCountByXPath('cac:OrderLine', 1);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('cac:OrderLine/cac:LineItem/cbc:Quantity', Format(Quantity, 0, 9));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('cac:OrderLine/cac:LineItem/cac:Price/cbc:PriceAmount', Format(UnitCost, 0, 9));

        // [THEN] <AnticipatedMonetaryTotal>/<PayableAmount> equals the purchase line's own Amount Including VAT
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:AnticipatedMonetaryTotal/cbc:PayableAmount', Format(PurchaseLine."Amount Including VAT", 0, 9));
    end;

    [Test]
    procedure ExportXml_PEPPOL_BIS3_PurchOrder_NoCompanyVATRegNo()
    var
        CompanyInformation: Record "Company Information";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Purchase Order]
        // [SCENARIO] PEPPOL BIS3. A company that identifies by GLN only must not export an empty
        // [SCENARIO] <PartyTaxScheme><CompanyID>, because <CompanyID> is mandatory inside the optional block.
        Initialize();

        // [GIVEN] Company Information identified by GLN only, "VAT Registration No." is blank
        CompanyInformation.Get();
        CompanyInformation."VAT Registration No." := '';
        CompanyInformation.Modify();

        // [GIVEN] A Purchase Order with one item line
        CreateVendorWithAddressAndGLN(Vendor);
        CreatePurchaseOrderWithItemLine(
          PurchaseHeader, PurchaseLine, Vendor."No.", LibraryRandom.RandIntInRange(1, 5), LibraryRandom.RandDecInRange(10, 100, 2));

        // [WHEN] The Purchase Order is exported with the PEPPOL 3.0 Purchase format
        ExportPurchaseOrderToBlob(PurchaseHeader, TempBlob);

        // [THEN] <BuyerCustomerParty> has no <PartyTaxScheme> at all
        InitXPathXMLReaderForOrder(TempBlob);
        LibraryXPathXMLReader.VerifyNodeAbsence('//cac:BuyerCustomerParty/cac:Party/cac:PartyTaxScheme');

        // [THEN] The buyer is still identified by the company GLN in <PartyLegalEntity><CompanyID>
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          '//cac:BuyerCustomerParty/cac:Party/cac:PartyLegalEntity/cbc:CompanyID', CompanyInformation.GLN);
    end;

    [Test]
    procedure ExportXml_PEPPOL_BIS3_PurchOrder_CompanyVATRegNo()
    var
        CompanyInformation: Record "Company Information";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Purchase Order]
        // [SCENARIO] PEPPOL BIS3. A company with a VAT Registration No. keeps exporting <PartyTaxScheme>.
        Initialize();

        // [GIVEN] Company Information with a "VAT Registration No."
        CompanyInformation.Get();

        // [GIVEN] A Purchase Order with one item line
        CreateVendorWithAddressAndGLN(Vendor);
        CreatePurchaseOrderWithItemLine(
          PurchaseHeader, PurchaseLine, Vendor."No.", LibraryRandom.RandIntInRange(1, 5), LibraryRandom.RandDecInRange(10, 100, 2));

        // [WHEN] The Purchase Order is exported with the PEPPOL 3.0 Purchase format
        ExportPurchaseOrderToBlob(PurchaseHeader, TempBlob);

        // [THEN] <PartyTaxScheme> has the company VAT Registration No. as <CompanyID> and <TaxScheme><ID> = 'VAT'
        InitXPathXMLReaderForOrder(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          '//cac:BuyerCustomerParty/cac:Party/cac:PartyTaxScheme/cbc:CompanyID', GetCompanyVATRegNo(CompanyInformation));
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          '//cac:BuyerCustomerParty/cac:Party/cac:PartyTaxScheme/cac:TaxScheme/cbc:ID', 'VAT');
    end;

    [Test]
    procedure ExportXml_PEPPOL_BIS3_PurchaseOrder_RequestedDeliveryPeriod()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchaseLine2: Record "Purchase Line";
        Vendor: Record Vendor;
        TempBlob: Codeunit "Temp Blob";
        HeaderRequestedReceiptDate: Date;
        Line1RequestedReceiptDate: Date;
    begin
        // [FEATURE] [Purchase Order]
        // [SCENARIO] PEPPOL BIS3. Export a Purchase Order where the header has a Requested Receipt Date (which Business Central
        // [SCENARIO] propagates to all lines by default) and the first line is then given its own, different date.
        // [SCENARIO] Each line must export its own Requested Receipt Date, not the header's.
        Initialize();

        // [GIVEN] A Purchase Order with two item lines
        CreateVendorWithAddressAndGLN(Vendor);
        CreatePurchaseOrderWithItemLine(PurchaseHeader, PurchaseLine, Vendor."No.", LibraryRandom.RandIntInRange(1, 5), LibraryRandom.RandDecInRange(10, 100, 2));
        LibraryPurchase.CreatePurchaseLine(
          PurchaseLine2, PurchaseHeader, PurchaseLine2.Type::Item, LibraryInventory.CreateItemNo(), LibraryRandom.RandIntInRange(1, 5));
        PurchaseLine2.Validate("Direct Unit Cost", LibraryRandom.RandDecInRange(10, 100, 2));
        PurchaseLine2.Modify(true);

        // [GIVEN] The header's Requested Receipt Date is set, which Business Central propagates to both lines
        HeaderRequestedReceiptDate := CalcDate('<10D>', WorkDate());
        Line1RequestedReceiptDate := CalcDate('<20D>', WorkDate());
        PurchaseHeader.Validate("Requested Receipt Date", HeaderRequestedReceiptDate);
        PurchaseHeader.Modify(true);

        // [GIVEN] Line 1 is then given its own, different Requested Receipt Date; line 2 keeps the propagated header date
        PurchaseLine.Validate("Requested Receipt Date", Line1RequestedReceiptDate);
        PurchaseLine.Modify(true);

        // [WHEN] The Purchase Order is exported with the PEPPOL 3.0 Purchase format
        ExportPurchaseOrderToBlob(PurchaseHeader, TempBlob);

        // [THEN] The header-level <Delivery><RequestedDeliveryPeriod> uses the header's own Requested Receipt Date
        InitXPathXMLReaderForOrder(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('cac:Delivery/cac:RequestedDeliveryPeriod/cbc:StartDate', Format(HeaderRequestedReceiptDate, 0, 9));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('cac:Delivery/cac:RequestedDeliveryPeriod/cbc:EndDate', Format(HeaderRequestedReceiptDate, 0, 9));

        // [THEN] Line 1's <Delivery><RequestedDeliveryPeriod> uses its own Requested Receipt Date, not the header's
        LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex(
          'cac:OrderLine/cac:LineItem/cac:Delivery/cac:RequestedDeliveryPeriod/cbc:StartDate', Format(Line1RequestedReceiptDate, 0, 9), 0);
        LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex(
          'cac:OrderLine/cac:LineItem/cac:Delivery/cac:RequestedDeliveryPeriod/cbc:EndDate', Format(Line1RequestedReceiptDate, 0, 9), 0);

        // [THEN] Line 2 exports the header's Requested Receipt Date, which it inherited and never overrode
        LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex(
          'cac:OrderLine/cac:LineItem/cac:Delivery/cac:RequestedDeliveryPeriod/cbc:StartDate', Format(HeaderRequestedReceiptDate, 0, 9), 1);
        LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex(
          'cac:OrderLine/cac:LineItem/cac:Delivery/cac:RequestedDeliveryPeriod/cbc:EndDate', Format(HeaderRequestedReceiptDate, 0, 9), 1);

        // [THEN] Both lines get a <Delivery> block
        LibraryXPathXMLReader.VerifyNodeCountByXPath('cac:OrderLine/cac:LineItem/cac:Delivery', 2);
    end;

    [Test]
    procedure ExportXml_PEPPOL_BIS3_PurchaseOrder_RequestedDeliveryPeriodBlank()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Purchase Order]
        // [SCENARIO] PEPPOL BIS3. Export a Purchase Order whose header and line have no Requested Receipt Date.
        // [SCENARIO] The <RequestedDeliveryPeriod> element must not be exported at all.
        Initialize();

        // [GIVEN] A Purchase Order with one item line and no Requested Receipt Date anywhere
        CreateVendorWithAddressAndGLN(Vendor);
        CreatePurchaseOrderWithItemLine(PurchaseHeader, PurchaseLine, Vendor."No.", LibraryRandom.RandIntInRange(1, 5), LibraryRandom.RandDecInRange(10, 100, 2));
        Assert.AreEqual(0D, PurchaseHeader."Requested Receipt Date", 'Test setup expects a blank header Requested Receipt Date.');
        Assert.AreEqual(0D, PurchaseLine."Requested Receipt Date", 'Test setup expects a blank line Requested Receipt Date.');

        // [WHEN] The Purchase Order is exported with the PEPPOL 3.0 Purchase format
        ExportPurchaseOrderToBlob(PurchaseHeader, TempBlob);

        // [THEN] No <RequestedDeliveryPeriod> element is exported, at header or line level
        InitXPathXMLReaderForOrder(TempBlob);
        LibraryXPathXMLReader.VerifyNodeAbsence('//cac:RequestedDeliveryPeriod');
    end;

    local procedure Initialize()
    var
        CompanyInfo: Record "Company Information";
        GLSetup: Record "General Ledger Setup";
        CustLedgerEntries: Record "Cust. Ledger Entry";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        ServiceCreditMemoHeader: Record "Service Cr.Memo Header";
        ServiceInvLine: Record "Service Invoice Line";
        ServiceCrMemoHeader: Record "Service Cr.Memo Line";
        VATRegistrationNoFormat: Record "VAT Registration No. Format";
        PEPPOLSetup: Record "PEPPOL 3.0 Setup";
    begin
        LibrarySetupStorage.Restore();
        LibraryTestInitialize.OnTestInitialize(Codeunit::"PEPPOL BIS BillingTests");

        CustLedgerEntries.DeleteAll();
        ServiceInvoiceHeader.DeleteAll();
        ServiceCreditMemoHeader.DeleteAll();
        ServiceInvLine.DeleteAll();
        ServiceCrMemoHeader.DeleteAll();
        VATRegistrationNoFormat.DeleteAll();

        if not CompanyInfo.Get() then
            CompanyInfo.Insert();

        CompanyInfo.Validate(IBAN, 'GB29NWBK60161331926819');
        CompanyInfo.Validate("SWIFT Code", 'MIDLGB22Z0K');
        CompanyInfo.Validate("Bank Branch No.", '1234');
        CompanyInfo.Name := 'Test';
        CompanyInfo.Address := 'Test';
        CompanyInfo.City := 'Test';
        CompanyInfo."Post Code" := '1234';
        CompanyInfo."Country/Region Code" := 'DK';
        PEPPOLSetup.GetSetup();

        if not IsInitialized then begin
            LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"PEPPOL BIS BillingTests");

            if CompanyInfo."VAT Registration No." = '' then
                CompanyInfo."VAT Registration No." := LibraryERM.GenerateVATRegistrationNo(CompanyInfo."Country/Region Code");
            CompanyInfo.Validate("Use GLN in Electronic Document", true);
            CompanyInfo.Modify(true);

            GLSetup.GetRecordOnce();
            GLSetup."VAT Reporting Date Usage" := GLSetup."VAT Reporting Date Usage"::Disabled;
            GLSetup.Modify(false);

            AddCompPEPPOLIdentifier();

            LibraryERMCountryData.CreateVATData();
            LibraryERMCountryData.UpdateGeneralLedgerSetup();
            LibraryERMCountryData.UpdateGeneralPostingSetup();
            LibraryERMCountryData.UpdateSalesReceivablesSetup();
            LibraryERMCountryData.UpdateLocalData();
            UpdateElectronicDocumentFormatSetup();
            LibraryService.SetupServiceMgtNoSeries();
            LibrarySetupStorage.Save(DATABASE::"Company Information");
            LibrarySetupStorage.Save(DATABASE::"General Ledger Setup");
            LibrarySetupStorage.Save(Database::"PEPPOL 3.0 Setup");

            IsInitialized := true;
            LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"PEPPOL BIS BillingTests");
        end;

        PEPPOLSetup."PEPPOL 3.0 Sales Format" := Enum::"PEPPOL 3.0 Format"::"PEPPOL 3.0 - Sales";
        PEPPOLSetup."PEPPOL 3.0 Service Format" := Enum::"PEPPOL 3.0 Format"::"PEPPOL 3.0 - Service";
        PEPPOLSetup.Modify();
        ConfigureVATPostingSetup();
    end;

    local procedure AddCustPEPPOLIdentifier(CustNo: Code[20])
    var
        Cust: Record Customer;
    begin
        Cust.Get(CustNo);
        Cust.Validate(GLN, '1234567891231');
        Cust.Modify(true);
    end;

    local procedure CreateCurrencyCode(): Code[10]
    var
        Currency: Record Currency;
    begin
        Currency.Init();
        Currency.Validate(Code, LibraryUtility.GenerateRandomAlphabeticText(3, 0));
        if not Currency.Insert(true) then
            exit(Currency.Code);
        LibraryERM.CreateRandomExchangeRate(Currency.Code);
        exit(Currency.Code);
    end;

    local procedure CreateElectronicDocumentFormatSetup(NewCode: Code[20]; NewUsage: Enum "Electronic Document Format Usage"; NewCodeunitID: Integer): Code[20]
    var
        ElectronicDocumentFormat: Record "Electronic Document Format";
    begin
        ElectronicDocumentFormat.Init();
        ElectronicDocumentFormat.Code := NewCode;
        ElectronicDocumentFormat.Usage := NewUsage;
        ElectronicDocumentFormat."Codeunit ID" := NewCodeunitID;
        if ElectronicDocumentFormat.Insert() then;
        exit(ElectronicDocumentFormat.Code);
    end;

    local procedure CreateBISElectronicDocumentFormatSalesInvoice(): Code[20]
    begin
        exit(
          CreateElectronicDocumentFormatSetup(
            LibraryUtility.GenerateGUID(), "Electronic Document Format Usage"::"Sales Invoice", CODEUNIT::"Exp. Sales Inv. PEPPOL30"));
    end;

    local procedure CreateBISElectronicDocumentFormatSalesCrMemo(): Code[20]
    begin
        exit(
          CreateElectronicDocumentFormatSetup(
            LibraryUtility.GenerateGUID(), "Electronic Document Format Usage"::"Sales Credit Memo", CODEUNIT::"Exp. Sales CrM. PEPPOL30"));
    end;

    local procedure CreateBISElectronicDocumentFormatServiceInvoice(): Code[20]
    begin
        exit(
          CreateElectronicDocumentFormatSetup(
            LibraryUtility.GenerateGUID(), "Electronic Document Format Usage"::"Service Invoice", CODEUNIT::"Exp. Serv.Inv. PEPPOL30"));
    end;

    local procedure CreateBISElectronicDocumentFormatServiceCrMemo(): Code[20]
    begin
        exit(
          CreateElectronicDocumentFormatSetup(
            LibraryUtility.GenerateGUID(), "Electronic Document Format Usage"::"Service Credit Memo", CODEUNIT::"Exp. Serv.CrM. PEPPOL30"));
    end;

    local procedure ConfigureVATPostingSetup()
    var
        CustomerPostingGroup: Record "Customer Posting Group";
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        VATPostingSetup.SetRange("Tax Category", '');
        VATPostingSetup.ModifyAll("Tax Category", 'AA');

        CustomerPostingGroup.DeleteAll();
        LibrarySales.CreateCustomerPostingGroup(CustomerPostingGroup);
    end;

    local procedure AddCompPEPPOLIdentifier()
    var
        CompanyInfo: Record "Company Information";
    begin
        CompanyInfo.Get();
        CompanyInfo.Validate(GLN, '1234567891231');
        CompanyInfo.Modify(true);
    end;

    local procedure CreatePostSalesDocWithAlternativeVAT(DocumentType: Enum "Sales Document Type"; var AltCustVATReg: Record "Alt. Cust. VAT Reg."): Code[20]
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        VATCountryCode: Code[10];
    begin
        CreateItalianCustomerWithGermanVATCountry(Customer, VATCountryCode);
        LibraryAltCustVATReg.CreateAlternativeCustVATReg(
            AltCustVATReg, Customer."No.", VATCountryCode, 'DE123456789',
            Customer."Gen. Bus. Posting Group", Customer."VAT Bus. Posting Group");
        CreateSalesDoc(SalesHeader, SalesLine, Customer."No.", DocumentType, '');
        SalesHeader.SetHideValidationDialog(true);
        SalesHeader.Validate("VAT Country/Region Code", VATCountryCode);
        SalesHeader.Modify(true);
        Assert.IsTrue(SalesHeader."Alt. VAT Registration No.", 'The alternative registration must be selected before posting.');
        Assert.AreEqual('DE123456789', SalesHeader."VAT Registration No.", 'The selected alternative VAT number must be copied to the document.');
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreatePostServiceDocWithDifferentVATCountry(DocumentType: Enum "Service Document Type"): Code[20]
    var
        Customer: Record Customer;
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        VATCountryCode: Code[10];
    begin
        SetupServiceMgtSetupTemplates();
        CreateItalianCustomerWithGermanVATCountry(Customer, VATCountryCode);
        LibraryService.CreateServiceHeader(ServiceHeader, DocumentType, Customer."No.");
        ServiceHeader.Validate("Due Date", LibraryRandom.RandDate(10));
        ServiceHeader.Validate("E-Mail", 'sellto@example.com');
        ServiceHeader.Validate("VAT Country/Region Code", VATCountryCode);
        ServiceHeader."VAT Registration No." := 'DE123456789';
        ServiceHeader.Modify(true);
        LibraryService.CreateServiceLineWithQuantity(
            ServiceLine, ServiceHeader, ServiceLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup(), 1);
        ServiceLine.Validate("Unit Price", 1000);
        ServiceLine.Modify(true);
        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);
        if ServiceHeader."Last Posting No." <> '' then
            exit(ServiceHeader."Last Posting No.");
        exit(ServiceHeader."No.");
    end;

    local procedure CreateItalianCustomerWithGermanVATCountry(var Customer: Record Customer; var VATCountryCode: Code[10])
    var
        CountryRegion: Record "Country/Region";
    begin
        LibrarySales.CreateCustomerWithAddress(Customer);
        LibraryERM.CreateCountryRegion(CountryRegion);
        CountryRegion."ISO Code" := 'IT';
        CountryRegion."VAT Scheme" := '0097';
        CountryRegion.Modify(true);
        Customer."Country/Region Code" := CountryRegion.Code;
        Customer."VAT Registration No." := 'IT12345678901';
        Customer.GLN := '';
        Customer."Use GLN in Electronic Document" := false;
        Customer.Modify(true);

        Clear(CountryRegion);
        LibraryERM.CreateCountryRegion(CountryRegion);
        CountryRegion."ISO Code" := 'DE';
        CountryRegion."VAT Scheme" := '9930';
        CountryRegion.Modify(true);
        VATCountryCode := CountryRegion.Code;
    end;

    local procedure VerifyGermanBuyerVATWithItalianAddress()
    begin
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
            'cac:AccountingCustomerParty/cac:Party/cbc:EndpointID', 'DE123456789');
        LibraryXPathXMLReader.VerifyAttributeValue(
            'cac:AccountingCustomerParty/cac:Party/cbc:EndpointID', 'schemeID', '9930');
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
            'cac:AccountingCustomerParty/cac:Party/cac:PartyTaxScheme/cbc:CompanyID', 'DE123456789');
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
            'cac:AccountingCustomerParty/cac:Party/cac:PostalAddress/cac:Country/cbc:IdentificationCode', 'IT');
    end;

    local procedure CreatePostSalesDoc(CustomerNo: Code[20]; DocumentType: Enum "Sales Document Type"): Code[20]
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        CreateSalesDoc(SalesHeader, SalesLine, CustomerNo, DocumentType, '');
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateSalesDoc(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; CustomerNo: Code[20]; DocumentType: Enum "Sales Document Type"; CurrencyCode: Code[10])
    begin
        CreateSalesHeader(SalesHeader, CustomerNo, DocumentType, CurrencyCode);
        LibrarySales.CreateSalesLine(
          SalesLine, SalesHeader, SalesLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup(), 1);
        SalesLine.Validate("Unit Price", LibraryRandom.RandDec(1000, 2));
        SalesLine.Modify(true);
    end;

    local procedure CreateSalesHeader(var SalesHeader: Record "Sales Header"; CustomerNo: Code[20]; DocumentType: Enum "Sales Document Type"; CurrencyCode: Code[10])
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, DocumentType, CustomerNo);
        SalesHeader.Validate("Your Reference",
          LibraryUtility.GenerateRandomCode(SalesHeader.FieldNo("Your Reference"), DATABASE::"Sales Header"));
        SalesHeader.Validate("Shipment Date", LibraryRandom.RandDate(10));
        SalesHeader.Validate("Currency Code", CurrencyCode);
        SalesHeader.Validate("Sell-to E-Mail", 'sellto@example.com');
        SalesHeader.Modify(true);
    end;

    local procedure CreateSalesLineWithVAT(var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header"; VATProdPostingGroup: Code[20]; UnitPrice: Decimal)
    begin
        LibrarySales.CreateSalesLine(
          SalesLine, SalesHeader, SalesLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup(), 1);
        SalesLine.Validate("Unit Price", UnitPrice);
        SalesLine.Validate("VAT Prod. Posting Group", VATProdPostingGroup);
        SalesLine.Modify(true);
    end;

    local procedure CreateServiceLineWithVAT(var ServiceLine: Record "Service Line"; ServiceHeader: Record "Service Header"; VATProdPostingGroup: Code[20]; UnitPrice: Decimal)
    begin
        LibraryService.CreateServiceLineWithQuantity(
          ServiceLine, ServiceHeader, ServiceLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup(), 1);
        ServiceLine.Validate("Unit Price", UnitPrice);
        ServiceLine.Validate("VAT Prod. Posting Group", VATProdPostingGroup);
        ServiceLine.Modify(true);
    end;

    [Test]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoice_TaxCategoriesAEAndG_ExemptionReasons()
    begin
        // [FEATURE] [Invoice] [Tax Category]
        // [SCENARIO 15844] A Sales Invoice with reverse charge and export lines is exported with one <TaxSubtotal> per Tax Category, each with its own exemption reason
        VerifyExemptionReasonsOfTwoTaxCategories(GetTaxCategoryAE(), GetTaxCategoryG());
    end;

    [Test]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoice_TaxCategoriesAEAndK_ExemptionReasons()
    begin
        // [FEATURE] [Invoice] [Tax Category]
        // [SCENARIO 15844] A Sales Invoice with reverse charge and intra-community lines is exported with one <TaxSubtotal> per Tax Category, each with its own exemption reason
        VerifyExemptionReasonsOfTwoTaxCategories(GetTaxCategoryAE(), GetTaxCategoryK());
    end;

    [Test]
    procedure ExportXml_PEPPOL_BIS3_SalesInvoice_TaxCategoriesEAndZ_InvoiceDiscount()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesCalcDiscountByType: Codeunit "Sales - Calc Discount By Type";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Invoice] [Tax Category]
        // [SCENARIO 15844] The invoice discount of a Sales Invoice with two Tax Categories of the same VAT rate is exported with one <AllowanceCharge> per Tax Category
        Initialize();

        // [GIVEN] Posted Sales Invoice with VAT Percent = 0, a line with Tax Category 'E' and Amount = 100, a line with Tax Category 'Z' and Amount = 50, and an invoice discount of 15
        CreateSalesHeader(SalesHeader, CreateCustomerWithAddressAndGLN(), SalesHeader."Document Type"::Invoice, '');
        CreateSalesLineWithTaxCategoryAndInvDiscAllowed(SalesHeader, GetTaxCategoryE(), 100);
        CreateSalesLineWithTaxCategoryAndInvDiscAllowed(SalesHeader, GetTaxCategoryZ(), 50);
        SalesCalcDiscountByType.ApplyInvDiscBasedOnAmt(15, SalesHeader);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] Two <AllowanceCharge> are exported: 'E' with <Amount> = 10 and 'Z' with <Amount> = 5
        InitXPathXMLReaderForInvoice(TempBlob);
        LibraryXPathXMLReader.VerifyNodeCountByXPath('//cac:AllowanceCharge', 2);
        VerifyAllowanceAmountOfTaxCategory(GetTaxCategoryE(), 10);
        VerifyAllowanceAmountOfTaxCategory(GetTaxCategoryZ(), 5);

        // [THEN] Two <TaxSubtotal> are exported: 'E' with <TaxableAmount> = 90 and 'Z' with <TaxableAmount> = 45
        VerifyTaxTotalNode('Invoice', 2);
        VerifyTaxableAmountOfTaxCategory(GetTaxCategoryE(), 90);
        VerifyTaxableAmountOfTaxCategory(GetTaxCategoryZ(), 45);
    end;

    local procedure CreateSalesLineWithTaxCategoryAndInvDiscAllowed(SalesHeader: Record "Sales Header"; TaxCategory: Code[10]; Amount: Decimal)
    var
        GeneralPostingSetup: Record "General Posting Setup";
        SalesLine: Record "Sales Line";
    begin
        CreateSalesLineWithVAT(
          SalesLine, SalesHeader, CreateVATPostingSetupWithTaxCategory(SalesHeader."VAT Bus. Posting Group", TaxCategory, 0), Amount);
        SalesLine.Validate("Allow Invoice Disc.", true);
        SalesLine.Modify(true);
        GeneralPostingSetup.Get(SalesLine."Gen. Bus. Posting Group", SalesLine."Gen. Prod. Posting Group");
        GeneralPostingSetup.Validate("Sales Inv. Disc. Account", LibraryERM.CreateGLAccountNo());
        GeneralPostingSetup.Modify(true);
    end;

    local procedure CreatePostSalesDocWithTwoTaxCategories(DocumentType: Enum "Sales Document Type"; TaxCategory1: Code[10]; Amount1: Decimal; TaxCategory2: Code[10]; Amount2: Decimal): Code[20]
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        CreateSalesHeader(SalesHeader, CreateCustomerWithAddressAndGLN(), DocumentType, '');
        CreateSalesLineWithVAT(
          SalesLine, SalesHeader, CreateVATPostingSetupWithTaxCategory(SalesHeader."VAT Bus. Posting Group", TaxCategory1, 0), Amount1);
        CreateSalesLineWithVAT(
          SalesLine, SalesHeader, CreateVATPostingSetupWithTaxCategory(SalesHeader."VAT Bus. Posting Group", TaxCategory2, 0), Amount2);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreatePostSalesDocWithTaxCategory(CustomerNo: Code[20]; DocumentType: Enum "Sales Document Type"; TaxCategory: Code[10]; VATPct: Decimal): Code[20]
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        CreateSalesDoc(SalesHeader, SalesLine, CustomerNo, DocumentType, '');
        SalesLine.Validate(
          "VAT Prod. Posting Group", CreateVATPostingSetupWithTaxCategory(SalesHeader."VAT Bus. Posting Group", TaxCategory, VATPct));
        SalesLine.Modify(true);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreatePostSalesDocWithTaxCategoryAndFullLineDiscount(CustomerNo: Code[20]; DocumentType: Enum "Sales Document Type"; TaxCategory: Code[10]; VATPct: Decimal): Code[20]
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        CreateSalesDoc(SalesHeader, SalesLine, CustomerNo, DocumentType, '');
        SalesLine.Validate(
          "VAT Prod. Posting Group", CreateVATPostingSetupWithTaxCategory(SalesHeader."VAT Bus. Posting Group", TaxCategory, VATPct));
        SalesLine.Validate("Line Discount %", 100);
        SalesLine.Modify(true);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreatePostSalesDocWithTaxCategoryReverseVAT(CustomerNo: Code[20]; DocumentType: Enum "Sales Document Type"; TaxCategory: Code[10]; VATPct: Decimal): Code[20]
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        CreateSalesDoc(SalesHeader, SalesLine, CustomerNo, DocumentType, '');
        SalesLine.Validate(
          "VAT Prod. Posting Group",
          CreateVATPostingSetupWithTaxCategoryReverseVAT(SalesHeader."VAT Bus. Posting Group", TaxCategory, VATPct));
        SalesLine.Modify(true);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateServiceCreditMemoWithInvoiceReference(var ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var ServiceInvoiceHeader: Record "Service Invoice Header")
    begin
        CreatePostServiceInvoice(ServiceInvoiceHeader, '');
        LibraryService.FindServiceCrMemoHeader(
          ServiceCrMemoHeader,
          CreatePostServiceDoc(Enum::"Service Document Type"::"Credit Memo", '', ServiceInvoiceHeader."Customer No."));
        ServiceCrMemoHeader."Applies-to Doc. Type" := ServiceCrMemoHeader."Applies-to Doc. Type"::Invoice;
        ServiceCrMemoHeader."Applies-to Doc. No." := ServiceInvoiceHeader."No.";
        ServiceCrMemoHeader.Modify();
        SetShipToAddressOnCreditMemo(ServiceCrMemoHeader);
    end;

    local procedure ExportServiceCreditMemoWithCustomProvider(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var TempBlob: Codeunit "Temp Blob")
    begin
        ServiceCrMemoHeader.SetRecFilter();
        ExportCreditMemoWithFormatToBlob(ServiceCrMemoHeader, Enum::"PEPPOL 3.0 Format"::"PEPPOL Test Service", TempBlob);
    end;

    local procedure ExportCreditMemoWithFormatToBlob(CreditMemo: Variant; PEPPOLFormat: Enum "PEPPOL 3.0 Format"; var TempBlob: Codeunit "Temp Blob")
    var
        SalesCrMemoPEPPOL30: XmlPort "Sales Cr.Memo - PEPPOL30";
        XMLOutStream: OutStream;
    begin
        TempBlob.CreateOutStream(XMLOutStream);
        SalesCrMemoPEPPOL30.Initialize(CreditMemo, PEPPOLFormat);
        SalesCrMemoPEPPOL30.SetDestination(XMLOutStream);
        SalesCrMemoPEPPOL30.Export();
    end;

    local procedure CreatePostServiceInvoice(var ServiceInvoiceHeader: Record "Service Invoice Header"; CurrencyCode: Code[10])
    var
        DummyServiceHeader: Record "Service Header";
    begin
        ServiceInvoiceHeader.SetRange(
          "Pre-Assigned No.", CreatePostServiceDoc(DummyServiceHeader."Document Type"::Invoice, CurrencyCode));
        ServiceInvoiceHeader.FindFirst();
    end;

    local procedure CreatePostServiceCrMemo(var ServiceCrMemoHeader: Record "Service Cr.Memo Header"; CurrencyCode: Code[10])
    var
        DummyServiceHeader: Record "Service Header";
    begin
        ServiceCrMemoHeader.SetRange(
          "Pre-Assigned No.", CreatePostServiceDoc(DummyServiceHeader."Document Type"::"Credit Memo", CurrencyCode));
        ServiceCrMemoHeader.FindFirst();
    end;

    local procedure CreatePostServiceDoc(DocumentType: Enum "Service Document Type"; CurrencyCode: Code[10]): Code[20]
    begin
        exit(CreatePostServiceDoc(DocumentType, CurrencyCode, CreateCustomerWithAddressAndGLN()));
    end;

    local procedure CreatePostServiceDoc(DocumentType: Enum "Service Document Type"; CurrencyCode: Code[10]; CustomerNo: Code[20]): Code[20]
    var
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
    begin
        SetupServiceMgtSetupTemplates();

        LibraryService.CreateServiceHeader(ServiceHeader, DocumentType, CustomerNo);
        ServiceHeader.Validate("Due Date", LibraryRandom.RandDate(10));
        ServiceHeader.Validate("E-Mail", 'sellto@example.com');
        ServiceHeader.Validate("Currency Code", CurrencyCode);
        ServiceHeader.Modify(true);
        LibraryService.CreateServiceLineWithQuantity(
          ServiceLine, ServiceHeader, ServiceLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup(), 1);
        ServiceLine.Validate("Unit Price", LibraryRandom.RandDecInRange(1000, 2000, 2));
        ServiceLine.Modify(true);
        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);
        exit(ServiceHeader."No.");
    end;

    local procedure CreateCustomerWithAddressAndGLN(): Code[20]
    var
        Customer: Record Customer;
    begin
        Customer.Get(CreateCustomerWithAddressAndVATRegNo());
        AddCustPEPPOLIdentifier(Customer."No.");
        exit(Customer."No.");
    end;

    local procedure CreateVendorWithAddressAndGLN(var Vendor: Record Vendor)
    var
        CompanyInformation: Record "Company Information";
    begin
        CompanyInformation.Get();
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate(Address, LibraryUtility.GenerateGUID());
        Vendor.Validate(City, LibraryUtility.GenerateGUID());
        Vendor.Validate("Country/Region Code", CompanyInformation."Country/Region Code");
        Vendor.Validate(GLN, GetGNLID());
        Vendor.Modify(true);
    end;

    local procedure CreatePurchaseOrderWithItemLine(var PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line"; VendorNo: Code[20]; Quantity: Decimal; UnitCost: Decimal)
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, VendorNo);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, LibraryInventory.CreateItemNo(), Quantity);
        PurchaseLine.Validate("Direct Unit Cost", UnitCost);
        PurchaseLine.Modify(true);
    end;

    local procedure CreateCustomerWithAddressAndVATRegNo(): Code[20]
    var
        CountryRegion: Record "Country/Region";
        ShipToAddress: Record "Ship-to Address";
        Customer: Record Customer;
    begin
        LibrarySales.CreateCustomerWithAddress(Customer);

        ShipToAddress."Customer No." := Customer."No.";
        ShipToAddress.Code := LibraryUtility.GenerateRandomCode(ShipToAddress.FieldNo(Code), DATABASE::"Ship-to Address");
        ShipToAddress.Address := Customer.Address;
        ShipToAddress.City := Customer.City;
        ShipToAddress."Post Code" := Customer."Post Code";
        ShipToAddress."Country/Region Code" := Customer."Country/Region Code";
        ShipToAddress.Validate(Name, Customer.Name);
        if ShipToAddress.Insert() then;

        // Generate VAT Registration No. with country ISO prefix to match PEPPOL BIS formatting expectations
        if CountryRegion.Get(Customer."Country/Region Code") and (CountryRegion."ISO Code" <> '') then
            Customer."VAT Registration No." := CountryRegion."ISO Code" + LibraryUtility.GenerateGUID()
        else
            Customer."VAT Registration No." := LibraryERM.GenerateVATRegistrationNo(Customer."Country/Region Code");
        Customer."Use GLN in Electronic Document" := true;
        Customer."Ship-to Code" := ShipToAddress.Code;
        Customer.Modify();
        exit(Customer."No.");
    end;

    local procedure CreateVATPostingSetupWithTaxCategory(VATBusPostGr: Code[20]; TaxCategory: Code[10]; VATPct: Decimal): Code[20]
    var
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        CreateVATPostingSetupWithTATCalcType(
          VATPostingSetup, VATBusPostGr, TaxCategory, VATPct, VATPostingSetup."VAT Calculation Type"::"Normal VAT");
        exit(VATPostingSetup."VAT Prod. Posting Group");
    end;

    local procedure CreateVATPostingSetupWithTaxCategoryReverseVAT(VATBusPostGr: Code[20]; TaxCategory: Code[10]; VATPct: Decimal): Code[20]
    var
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        CreateVATPostingSetupWithTATCalcType(
          VATPostingSetup, VATBusPostGr, TaxCategory, VATPct, VATPostingSetup."VAT Calculation Type"::"Reverse Charge VAT");
        exit(VATPostingSetup."VAT Prod. Posting Group");
    end;

    local procedure CreateVATPostingSetupWithTATCalcType(var VATPostingSetup: Record "VAT Posting Setup"; VATBusPostGr: Code[20]; TaxCategory: Code[10]; VATPct: Decimal; VATCalcType: Enum "Tax Calculation Type"): Code[20]
    var
        VATProductPostingGroup: Record "VAT Product Posting Group";
    begin
        LibraryERM.CreateVATProductPostingGroup(VATProductPostingGroup);
        LibraryERM.CreateVATPostingSetup(VATPostingSetup, VATBusPostGr, VATProductPostingGroup.Code);
        VATPostingSetup."VAT Identifier" := LibraryUtility.GenerateGUID(); // skip check relation
        VATPostingSetup.Validate("VAT Calculation Type", VATCalcType);
        VATPostingSetup.Validate("Tax Category", TaxCategory);
        VATPostingSetup.Validate("VAT %", VATPct);
        VATPostingSetup.Validate("Sales VAT Account", LibraryERM.CreateGLAccountNo());
        VATPostingSetup.Modify(true);
        exit(VATProductPostingGroup.Code);
    end;

    local procedure GetISOCountryCodeDK(): Code[10]
    begin
        exit('DK');
    end;

    local procedure GetCompanyVATRegNo(CompanyInformation: Record "Company Information"): Text
    begin
        exit(CompanyInformation."Country/Region Code" + DelChr(CompanyInformation."VAT Registration No."));
    end;

    local procedure GetGLNSchemeID(): Text
    begin
        exit('0088');
    end;

    local procedure GetGNLID(): Code[13]
    begin
        exit('0399999000208');
    end;

    local procedure GetVATPctPostedSalesInvoice(SalesInvoiceHeader: Record "Sales Invoice Header"): Decimal
    var
        SalesInvoiceLine: Record "Sales Invoice Line";
    begin
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.FindFirst();
        exit(SalesInvoiceLine."VAT %");
    end;

    local procedure GetVATPctPostedSalesCrMemo(SalesCrMemoHeader: Record "Sales Cr.Memo Header"): Decimal
    var
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
    begin
        SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesCrMemoLine.FindFirst();
        exit(SalesCrMemoLine."VAT %");
    end;

    local procedure GetExemptReasonPostedSalesInvoice(SalesInvoiceHeader: Record "Sales Invoice Header"): Text
    var
        SalesInvoiceLine: Record "Sales Invoice Line";
        VATProductPostingGroup: Record "VAT Product Posting Group";
    begin
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.FindFirst();
        VATProductPostingGroup.Get(SalesInvoiceLine."VAT Prod. Posting Group");
        exit(VATProductPostingGroup.Description);
    end;

    local procedure GetExemptReasonPostedSalesCrMemo(SalesCrMemoHeader: Record "Sales Cr.Memo Header"): Text
    var
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        VATProductPostingGroup: Record "VAT Product Posting Group";
    begin
        SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesCrMemoLine.FindFirst();
        VATProductPostingGroup.Get(SalesCrMemoLine."VAT Prod. Posting Group");
        exit(VATProductPostingGroup.Description);
    end;

    local procedure GetTaxCategoryS(): Text[10]
    begin
        exit('S');
    end;

    local procedure GetTaxCategoryE(): Text[10]
    begin
        exit('E');
    end;

    local procedure GetTaxCategoryK(): Text[10]
    begin
        exit('K');
    end;

    local procedure GetTaxCategoryL(): Text[10]
    begin
        exit('L');
    end;

    local procedure GetTaxCategoryM(): Text[10]
    begin
        exit('M');
    end;

    local procedure GetTaxCategoryO(): Text[10]
    begin
        exit('O');
    end;

    local procedure GetTaxCategoryZ(): Text[10]
    begin
        exit('Z');
    end;

    local procedure GetTaxCategoryAE(): Text[10]
    begin
        exit('AE');
    end;

    local procedure GetTaxCategoryG(): Text[10]
    begin
        exit('G');
    end;

    local procedure GetVATSchemaID(CountryCode: Code[20]): Code[10]
    var
        CountryRegion: Record "Country/Region";
    begin
        CountryRegion.Get(CountryCode);
        exit(CountryRegion."VAT Scheme");
    end;

    local procedure MockTextSalesInvoiceLine(DocumentNo: Code[20])
    var
        SalesInvoiceLine: Record "Sales Invoice Line";
    begin
        SalesInvoiceLine.Init();
        SalesInvoiceLine."Document No." := DocumentNo;
        SalesInvoiceLine."Line No." := LibraryUtility.GetNewRecNo(SalesInvoiceLine, SalesInvoiceLine.FieldNo("Line No."));
        SalesInvoiceLine.Description := LibraryUtility.GenerateGUID();
        SalesInvoiceLine.Insert();
    end;

    local procedure MockTextSalesCrMemoLine(DocumentNo: Code[20])
    var
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
    begin
        SalesCrMemoLine.Init();
        SalesCrMemoLine."Document No." := DocumentNo;
        SalesCrMemoLine."Line No." := LibraryUtility.GetNewRecNo(SalesCrMemoLine, SalesCrMemoLine.FieldNo("Line No."));
        SalesCrMemoLine.Description := LibraryUtility.GenerateGUID();
        SalesCrMemoLine.Insert();
    end;

    local procedure PEPPOLXMLExportToBlob(DocumentVariant: Variant; FormatCode: Code[20]; var TempBlob: Codeunit "Temp Blob")
    var
        ElectronicDocumentFormat: Record "Electronic Document Format";
        ClientFileName: Text[250];
    begin
        ElectronicDocumentFormat.SendElectronically(TempBlob, ClientFileName, DocumentVariant, FormatCode);
    end;

    local procedure ExportPurchaseOrderToBlob(PurchaseHeader: Record "Purchase Header"; var TempBlob: Codeunit "Temp Blob")
    var
        PurchaseOrderExport: Codeunit "Export Purchase Order PEPPOL30";
    begin
        PurchaseOrderExport.SetFormat(Enum::"PEPPOL 3.0 Purchase"::"PEPPOL 3.0 - Purchase");
        PurchaseOrderExport.Run(PurchaseHeader);
        PurchaseOrderExport.GetPurchaseOrderXML(TempBlob);
    end;

    local procedure UpdateCompanyGLN()
    var
        CompanyInformation: Record "Company Information";
    begin
        CompanyInformation.Get();
        CompanyInformation."VAT Registration No." := LibraryUtility.GenerateGUID();
        CompanyInformation.GLN := GetGNLID();
        CompanyInformation.Modify();
    end;

    local procedure UpdateCompanyVATRegNo()
    var
        CompanyInformation: Record "Company Information";
    begin
        CompanyInformation.Get();
        CompanyInformation."VAT Registration No." := LibraryUtility.GenerateGUID();
        CompanyInformation.GLN := '';
        CompanyInformation.Modify();
    end;

    local procedure UpdateGLSetupInvoiceRounding(InvoiceRounding: Decimal)
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup.Validate("Inv. Rounding Type (LCY)", GeneralLedgerSetup."Inv. Rounding Type (LCY)"::Nearest);
        GeneralLedgerSetup.Validate("Inv. Rounding Precision (LCY)", InvoiceRounding);
        GeneralLedgerSetup.Modify(true);
    end;

    local procedure UpdateElectronicDocumentFormatSetup()
    var
        ElectronicDocumentFormat: Record "Electronic Document Format";
    begin
        CreateElectronicDocumentFormatSetup(
          'PEPPOL BIS3', ElectronicDocumentFormat.Usage::"Sales Invoice", CODEUNIT::"Exp. Sales Inv. PEPPOL30");
        CreateElectronicDocumentFormatSetup(
          'PEPPOL BIS3', ElectronicDocumentFormat.Usage::"Sales Credit Memo", CODEUNIT::"Exp. Sales CrM. PEPPOL30");
        CreateElectronicDocumentFormatSetup(
          'PEPPOL BIS3', ElectronicDocumentFormat.Usage::"Service Invoice", CODEUNIT::"Exp. Serv.Inv. PEPPOL30");
        CreateElectronicDocumentFormatSetup(
          'PEPPOL BIS3', ElectronicDocumentFormat.Usage::"Service Credit Memo", CODEUNIT::"Exp. Serv.CrM. PEPPOL30");
    end;

    local procedure VerifyPEPPOLBISIdentifiers(RootNode: Text)
    begin
        // Parameter RootNode kept for future use when migrating remaining tests
        if RootNode = '' then;
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cbc:CustomizationID', 'urn:cen.eu:en16931:2017#compliant#urn:fdc:peppol.eu:2017:poacc:billing:3.0');
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cbc:ProfileID', 'urn:fdc:peppol.eu:2017:poacc:billing:01:1.0');
    end;

    local procedure VerifySupplierEndpoint(EndpointID: Text; schemeID: Text)
    begin
        LibraryXPathXMLReader.VerifyNodeValueByXPath('cac:AccountingSupplierParty//cbc:EndpointID', EndpointID);
        LibraryXPathXMLReader.VerifyAttributeValue('cac:AccountingSupplierParty//cbc:EndpointID', 'schemeID', schemeID);
    end;

    local procedure VerifyCustomerEndpoint(EndpointID: Text; schemeID: Text)
    begin
        LibraryXPathXMLReader.VerifyNodeValueByXPath('cac:AccountingCustomerParty//cbc:EndpointID', EndpointID);
        LibraryXPathXMLReader.VerifyAttributeValue('cac:AccountingCustomerParty//cbc:EndpointID', 'schemeID', schemeID);
    end;

    local procedure VerifyExemptionReasonsOfTwoTaxCategories(TaxCategory1: Code[10]; TaxCategory2: Code[10])
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempBlob: Codeunit "Temp Blob";
        ExemptionReason1: Text;
        ExemptionReason2: Text;
    begin
        Initialize();

        // [GIVEN] Posted Sales Invoice with VAT Percent = 0 and a line with Amount = 100 and Amount = 50 for each Tax Category
        SalesInvoiceHeader.Get(CreatePostSalesDocWithTwoTaxCategories(SalesHeader."Document Type"::Invoice, TaxCategory1, 100, TaxCategory2, 50));

        // [GIVEN] The VAT Product Posting Groups of the lines have the exemption reasons "R1" and "R2" as Description
        ExemptionReason1 := SetVATProdPostingGroupDescription(SalesInvoiceHeader."No.", TaxCategory1);
        ExemptionReason2 := SetVATProdPostingGroupDescription(SalesInvoiceHeader."No.", TaxCategory2);

        // [WHEN] Export Sales Invoice with PEPPOL BIS3
        SalesInvoiceHeader.SetRecFilter();
        PEPPOLXMLExportToBlob(SalesInvoiceHeader, CreateBISElectronicDocumentFormatSalesInvoice(), TempBlob);

        // [THEN] Each Tax Category has its own <TaxSubtotal> with its own <TaxableAmount> and <TaxExemptionReason>
        InitXPathXMLReaderForInvoice(TempBlob);
        VerifyTaxTotalNode('Invoice', 2);
        VerifyTaxableAmountOfTaxCategory(TaxCategory1, 100);
        VerifyTaxableAmountOfTaxCategory(TaxCategory2, 50);
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          StrSubstNo(TaxSubtotalXPathTok, TaxCategory1) + '/cac:TaxCategory/cbc:TaxExemptionReason', ExemptionReason1);
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          StrSubstNo(TaxSubtotalXPathTok, TaxCategory2) + '/cac:TaxCategory/cbc:TaxExemptionReason', ExemptionReason2);
    end;

    local procedure SetVATProdPostingGroupDescription(DocumentNo: Code[20]; TaxCategory: Code[10]): Text
    var
        SalesInvoiceLine: Record "Sales Invoice Line";
        VATPostingSetup: Record "VAT Posting Setup";
        VATProductPostingGroup: Record "VAT Product Posting Group";
    begin
        SalesInvoiceLine.SetRange("Document No.", DocumentNo);
        SalesInvoiceLine.FindSet();
        repeat
            VATPostingSetup.Get(SalesInvoiceLine."VAT Bus. Posting Group", SalesInvoiceLine."VAT Prod. Posting Group");
            if VATPostingSetup."Tax Category" = TaxCategory then begin
                VATProductPostingGroup.Get(SalesInvoiceLine."VAT Prod. Posting Group");
                VATProductPostingGroup.Validate(Description, LibraryUtility.GenerateGUID());
                VATProductPostingGroup.Modify(true);
                exit(VATProductPostingGroup.Description);
            end;
        until SalesInvoiceLine.Next() = 0;
    end;

    local procedure VerifyAllowanceAmountOfTaxCategory(TaxCategory: Code[10]; ExpectedAmount: Decimal)
    begin
        LibraryXPathXMLReader.VerifyNodeCountByXPath(StrSubstNo(AllowanceAmountXPathTok, TaxCategory, Format(ExpectedAmount, 0, 9)), 1);
    end;

    local procedure VerifyTaxableAmountOfTaxCategory(TaxCategory: Code[10]; ExpectedAmount: Decimal)
    begin
        LibraryXPathXMLReader.VerifyNodeCountByXPath(
          StrSubstNo(TaxSubtotalXPathTok, TaxCategory) + '[cbc:TaxableAmount=' + Format(ExpectedAmount, 0, 9) + ']', 1);
    end;

    local procedure VerifyTaxTotalNode(DocumentType: Text; SubTotalQty: Integer)
    begin
        // Parameter DocumentType kept for future use when migrating remaining tests
        if DocumentType = '' then;
        LibraryXPathXMLReader.VerifyNodeAbsence('//cbc:TaxCurrencyCode');
        LibraryXPathXMLReader.VerifyNodeCountByXPath('//cac:TaxTotal', 1);
        LibraryXPathXMLReader.VerifyNodeCountByXPath('//cac:TaxSubtotal', SubTotalQty);
    end;

    local procedure VerifyTaxTotalAmounts(TaxableAmount: Decimal; VATPct: Decimal; IdxAmount: Integer; IdxPct: Integer)
    begin
        Assert.AreEqual(Format(TaxableAmount), LibraryXPathXMLReader.GetNodeInnerTextByXPathWithIndex('//cbc:TaxableAmount', IdxAmount), '');
        Assert.AreEqual(Format(VATPct), LibraryXPathXMLReader.GetNodeInnerTextByXPathWithIndex('//cbc:Percent', IdxPct), '');
    end;

    local procedure VerifyInvoiceLineAmounts(LineExtensionAmount: Decimal; VATPct: Decimal; IdxAmount: Integer; IdxPct: Integer)
    begin
        Assert.AreEqual(Format(LineExtensionAmount), LibraryXPathXMLReader.GetNodeInnerTextByXPathWithIndex('//cbc:LineExtensionAmount', IdxAmount), '');
        Assert.AreEqual(Format(VATPct), LibraryXPathXMLReader.GetNodeInnerTextByXPathWithIndex('//cbc:Percent', IdxPct), '');
    end;

    local procedure VerifyLegalMonetaryTotalAmounts(LineExtensionAmount: Decimal; TaxExclusiveAmount: Decimal; TaxInclusiveAmount: Decimal; PayableRoundingAmount: Decimal; PayableAmount: Decimal)
    begin
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:LegalMonetaryTotal/cbc:LineExtensionAmount', Format(LineExtensionAmount));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:LegalMonetaryTotal/cbc:TaxExclusiveAmount', Format(TaxExclusiveAmount));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:LegalMonetaryTotal/cbc:TaxInclusiveAmount', Format(TaxInclusiveAmount));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:LegalMonetaryTotal/cbc:PayableRoundingAmount', Format(PayableRoundingAmount));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('//cac:LegalMonetaryTotal/cbc:PayableAmount', Format(PayableAmount));
    end;

    local procedure GetCountryPrefix(CountryCode: Code[10]): Text
    var
        CountryRegion: Record "Country/Region";
    begin
        if not CountryRegion.Get(CountryCode) then
            exit('');
        if CountryRegion."ISO Code" = 'DK' then
            exit('DK');
        exit('');
    end;

    local procedure GetXMLExportFileName(DocumentVariant: Variant; FormatCode: Code[20]): Text
    var
        ElectronicDocumentFormat: Record "Electronic Document Format";
        TempBlob: Codeunit "Temp Blob";
        ClientFileName: Text[250];
    begin
        ElectronicDocumentFormat.SendElectronically(TempBlob, ClientFileName, DocumentVariant, FormatCode);
        exit(ClientFileName);
    end;

    local procedure CreateSalesDocWithItemAndZeroUnitOrice(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; CustomerNo: Code[20]; DocumentType: Enum "Sales Document Type"; CurrencyCode: Code[10])
    var
        Item: Record Item;
    begin
        LibraryInventory.CreateItem(Item);
        CreateSalesHeader(SalesHeader, CustomerNo, DocumentType, CurrencyCode);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", 1);
        SalesLine.Validate("Unit Price", 0);
        SalesLine.Modify(true);
    end;

    local procedure InitXPathXMLReaderForInvoice(TempBlob: Codeunit "Temp Blob")
    begin
        InitXPathXMLReader(TempBlob, InvoiceNamespaceTxt);
    end;

    local procedure InitXPathXMLReaderForCreditNote(TempBlob: Codeunit "Temp Blob")
    begin
        InitXPathXMLReader(TempBlob, CreditNoteNamespaceTxt);
    end;

    local procedure InitXPathXMLReaderForOrder(TempBlob: Codeunit "Temp Blob")
    begin
        InitXPathXMLReader(TempBlob, OrderNamespaceTxt);
    end;

    local procedure InitXPathXMLReader(TempBlob: Codeunit "Temp Blob"; NamespaceTxt: Text)
    begin
        LibraryXPathXMLReader.InitializeWithBlob(TempBlob, NamespaceTxt);
        LibraryXPathXMLReader.SetDefaultNamespaceUsage(false);
        LibraryXPathXMLReader.AddAdditionalNamespace('cac', 'urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2');
        LibraryXPathXMLReader.AddAdditionalNamespace('cbc', 'urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2');
    end;

    local procedure VerifyCreditMemoBillingReference(InvoiceNo: Code[20]; PostingDate: Date)
    begin
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          'cac:BillingReference/cac:InvoiceDocumentReference/cbc:ID', InvoiceNo);
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
          'cac:BillingReference/cac:InvoiceDocumentReference/cbc:IssueDate', Format(PostingDate, 0, 9));
    end;

    local procedure VerifyEmptyCreditMemoBillingReference(InvoiceDocRefID: Text; InvoiceDocRefIssueDate: Text)
    begin
        Assert.AreEqual('', InvoiceDocRefID, 'An unlinked credit memo must not retain an invoice number.');
        Assert.AreEqual('', InvoiceDocRefIssueDate, 'An unlinked credit memo must not retain an invoice date.');
    end;

    local procedure SetShipToAddressOnCreditMemo(var SalesCrMemoHeader: Record "Sales Cr.Memo Header")
    var
        Customer: Record Customer;
        ShipToAddress: Record "Ship-to Address";
    begin
        Customer.Get(SalesCrMemoHeader."Sell-to Customer No.");
        if ShipToAddress.Get(Customer."No.", Customer."Ship-to Code") then begin
            SalesCrMemoHeader."Ship-to Code" := ShipToAddress.Code;
            SalesCrMemoHeader."Ship-to Name" := ShipToAddress.Name;
            SalesCrMemoHeader."Ship-to Address" := ShipToAddress.Address;
            SalesCrMemoHeader."Ship-to City" := ShipToAddress.City;
            SalesCrMemoHeader."Ship-to Post Code" := ShipToAddress."Post Code";
            SalesCrMemoHeader."Ship-to Country/Region Code" := ShipToAddress."Country/Region Code";
            SalesCrMemoHeader.Modify();
        end;
    end;

    local procedure SetShipToAddressOnCreditMemo(var ServiceCrMemoHeader: Record "Service Cr.Memo Header")
    var
        Customer: Record Customer;
        ShipToAddress: Record "Ship-to Address";
    begin
        Customer.Get(ServiceCrMemoHeader."Customer No.");
        if ShipToAddress.Get(Customer."No.", Customer."Ship-to Code") then begin
            ServiceCrMemoHeader."Ship-to Code" := ShipToAddress.Code;
            ServiceCrMemoHeader."Ship-to Name" := ShipToAddress.Name;
            ServiceCrMemoHeader."Ship-to Address" := ShipToAddress.Address;
            ServiceCrMemoHeader."Ship-to City" := ShipToAddress.City;
            ServiceCrMemoHeader."Ship-to Post Code" := ShipToAddress."Post Code";
            ServiceCrMemoHeader."Ship-to Country/Region Code" := ShipToAddress."Country/Region Code";
            ServiceCrMemoHeader.Modify();
        end;
    end;

    local procedure SetupServiceMgtSetupTemplates()
    var
        ServMgtSetup: Record "Service Mgt. Setup";
        GenJournalTemplate: Record "Gen. Journal Template";
    begin
        LibraryERM.FindGenJournalTemplate(GenJournalTemplate);
        GenJournalTemplate."Posting No. Series" := LibraryERM.CreateNoSeriesCode();
        GenJournalTemplate.Modify(false);
        ServMgtSetup.GetRecordOnce();
        ServMgtSetup."Serv. Inv. Template Name" := GenJournalTemplate.Name;
        ServMgtSetup."Serv. Cr. Memo Templ. Name" := GenJournalTemplate.Name;
        ServMgtSetup.Modify(false);
    end;
}
