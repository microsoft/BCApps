// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument.Formats.Test;

using Microsoft.eServices.EDocument;
using Microsoft.eServices.EDocument.Formats;
using Microsoft.eServices.EDocument.Processing.Import;
using Microsoft.eServices.EDocument.Processing.Import.Purchase;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using System.Utilities;

codeunit 148149 "E-Doc. FR Struct. Import Tests"
{
    Subtype = Test;
    TestType = IntegrationTest;

    var
        Assert: Codeunit Assert;
        LibraryLowerPermission: Codeunit "Library - Lower Permissions";
        FacturXInvoiceTok: Label 'facturx/facturx-invoice-0.xml', Locked = true;
        FacturXCreditMemoTok: Label 'facturx/facturx-creditmemo-0.xml', Locked = true;
        PeppolBIS30FRInvoiceTok: Label 'peppolfr/peppol-bis-fr-invoice-0.xml', Locked = true;
        UnsupportedXmlTok: Label '<?xml version="1.0" encoding="UTF-8"?><SomethingElse xmlns="urn:test" />', Locked = true;

    #region Factur-X
    [Test]
    procedure FacturXInvoiceIsReadIntoDraft()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        EDocumentFacturXHandler: Codeunit "E-Document Factur-X Handler";
        ProcessDraft: Enum "E-Doc. Process Draft";
    begin
        // [FEATURE] [AI test]
        // [SCENARIO] A Factur-X invoice is read into a purchase invoice draft
        Initialize();

        // [GIVEN] A Factur-X CII invoice
        CreateEDocument(EDocument);

        // [WHEN] The document is read into draft
        ProcessDraft := EDocumentFacturXHandler.ReadIntoDraft(EDocument, GetResourceBlob(FacturXInvoiceTok));

        // [THEN] The draft is prepared as a purchase invoice
        Assert.AreEqual(Format("E-Doc. Process Draft"::"Purchase Invoice"), Format(ProcessDraft), 'The draft should be processed as a purchase invoice.');

        // [THEN] The header data is extracted from the Cross Industry Invoice
        EDocumentPurchaseHeader.GetFromEDocument(EDocument);
        Assert.AreEqual('FX-INV-3001', EDocumentPurchaseHeader."Sales Invoice No.", 'Wrong document number.');
        Assert.AreEqual('CMD-2024-9', EDocumentPurchaseHeader."Purchase Order No.", 'Wrong purchase order number.');
        Assert.AreEqual('Fournisseur SARL', EDocumentPurchaseHeader."Vendor Company Name", 'Wrong vendor name.');
        Assert.AreEqual('12 Rue de la Paix', EDocumentPurchaseHeader."Vendor Address", 'Wrong vendor address.');
        Assert.AreEqual('FR12345678901', EDocumentPurchaseHeader."Vendor VAT Id", 'Wrong vendor VAT registration number.');
        Assert.AreEqual('Acheteur SA', EDocumentPurchaseHeader."Customer Company Name", 'Wrong customer name.');
        Assert.AreEqual(20240301D, EDocumentPurchaseHeader."Document Date", 'Wrong document date.');
        Assert.AreEqual(20240331D, EDocumentPurchaseHeader."Due Date", 'Wrong due date.');
        Assert.AreEqual(360, EDocumentPurchaseHeader."Sub Total", 'Wrong sub total.');
        Assert.AreEqual(72, EDocumentPurchaseHeader."Total VAT", 'Wrong total VAT.');
        Assert.AreEqual(432, EDocumentPurchaseHeader.Total, 'Wrong total.');
        Assert.AreEqual(432, EDocumentPurchaseHeader."Amount Due", 'Wrong amount due.');

        // [THEN] The line data is extracted from the Cross Industry Invoice
        EDocumentPurchaseLine.SetRange("E-Document Entry No.", EDocument."Entry No");
        Assert.AreEqual(1, EDocumentPurchaseLine.Count(), 'Wrong number of draft lines.');
        EDocumentPurchaseLine.FindFirst();
        Assert.AreEqual('Chaise de bureau', EDocumentPurchaseLine.Description, 'Wrong line description.');
        Assert.AreEqual('ART-500', EDocumentPurchaseLine."Product Code", 'Wrong product code.');
        Assert.AreEqual(3, EDocumentPurchaseLine.Quantity, 'Wrong quantity.');
        Assert.AreEqual('H87', EDocumentPurchaseLine."Unit of Measure", 'Wrong unit of measure.');
        Assert.AreEqual(120, EDocumentPurchaseLine."Unit Price", 'Wrong unit price.');
        Assert.AreEqual(360, EDocumentPurchaseLine."Sub Total", 'Wrong line sub total.');
        Assert.AreEqual(20, EDocumentPurchaseLine."VAT Rate", 'Wrong VAT rate.');
    end;

    [Test]
    procedure FacturXCreditMemoIsReadIntoDraft()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        EDocumentFacturXHandler: Codeunit "E-Document Factur-X Handler";
        ProcessDraft: Enum "E-Doc. Process Draft";
    begin
        // [FEATURE] [AI test]
        // [SCENARIO] A Factur-X credit memo is read into a purchase credit memo draft
        Initialize();

        // [GIVEN] A Factur-X CII credit memo
        CreateEDocument(EDocument);

        // [WHEN] The document is read into draft
        ProcessDraft := EDocumentFacturXHandler.ReadIntoDraft(EDocument, GetResourceBlob(FacturXCreditMemoTok));

        // [THEN] The draft is prepared as a purchase credit memo referring to the original invoice
        Assert.AreEqual(Format("E-Doc. Process Draft"::"Purchase Credit Memo"), Format(ProcessDraft), 'The draft should be processed as a purchase credit memo.');
        EDocumentPurchaseHeader.GetFromEDocument(EDocument);
        Assert.AreEqual('FX-AVR-4001', EDocumentPurchaseHeader."Sales Invoice No.", 'Wrong document number.');
        Assert.AreEqual('FX-INV-3001', EDocumentPurchaseHeader."Vendor Invoice No.", 'Wrong applies-to external invoice number.');
    end;

    [Test]
    procedure FacturXUnsupportedRootElementFails()
    var
        EDocument: Record "E-Document";
        EDocumentFacturXHandler: Codeunit "E-Document Factur-X Handler";
    begin
        // [FEATURE] [AI test]
        // [SCENARIO] Reading a document that is not a Cross Industry Invoice fails with a clear error
        Initialize();

        // [GIVEN] An XML document with an unsupported root element
        CreateEDocument(EDocument);

        // [WHEN] The document is read into draft
        asserterror EDocumentFacturXHandler.ReadIntoDraft(EDocument, CreateBlob(UnsupportedXmlTok));

        // [THEN] The reader rejects the document
        Assert.ExpectedError('Unsupported XML root element');
    end;

    [Test]
    procedure FacturXInvoiceCanBeReadIntoDraftTwice()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        EDocumentFacturXHandler: Codeunit "E-Document Factur-X Handler";
    begin
        // [FEATURE] [AI test]
        // [SCENARIO] Re-running Read into Draft replaces the previous draft instead of duplicating it
        Initialize();

        // [GIVEN] A Factur-X invoice that has been read into draft
        CreateEDocument(EDocument);
        EDocumentFacturXHandler.ReadIntoDraft(EDocument, GetResourceBlob(FacturXInvoiceTok));

        // [WHEN] The document is read into draft again
        EDocumentFacturXHandler.ReadIntoDraft(EDocument, GetResourceBlob(FacturXInvoiceTok));

        // [THEN] The draft still contains a single line
        EDocumentPurchaseLine.SetRange("E-Document Entry No.", EDocument."Entry No");
        Assert.AreEqual(1, EDocumentPurchaseLine.Count(), 'Re-reading the document should not duplicate the draft lines.');
    end;

    [Test]
    procedure FacturXPriceForBasisQuantityIsReadAsUnitPrice()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        EDocumentFacturXHandler: Codeunit "E-Document Factur-X Handler";
    begin
        // [FEATURE] [Factur-X] [Import]
        // [SCENARIO] A net price that applies to a basis quantity is read into the draft as the price of one unit
        Initialize();

        // [GIVEN] A FacturX invoice with 100 pieces for a net price of 50 per 100 pieces
        CreateEDocument(EDocument);

        // [WHEN] The document is read into draft
        EDocumentFacturXHandler.ReadIntoDraft(EDocument, GetInvoiceBlobWithLinePrice('<ram:ChargeAmount>50.00</ram:ChargeAmount><ram:BasisQuantity unitCode="H87">100</ram:BasisQuantity>', '100', '50.00'));

        // [THEN] The draft line has 100 pieces for 0.50 each, which is the invoiced line amount of 50
        FindDraftLine(EDocumentPurchaseLine, EDocument);
        Assert.AreEqual(100, EDocumentPurchaseLine.Quantity, 'Wrong quantity.');
        Assert.AreEqual(0.5, EDocumentPurchaseLine."Unit Price", 'The unit price must be the net price divided by the basis quantity.');
        Assert.AreEqual(50, EDocumentPurchaseLine."Sub Total", 'Wrong line sub total.');
    end;

    [Test]
    procedure FacturXPriceWithZeroBasisQuantityIsReadPerUnit()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        EDocumentFacturXHandler: Codeunit "E-Document Factur-X Handler";
    begin
        // [FEATURE] [Factur-X] [Import]
        // [SCENARIO] A net price with a basis quantity of zero is read as the price of one unit
        Initialize();

        // [GIVEN] A FacturX invoice with 2 pieces for a net price of 50 and a basis quantity of 0
        CreateEDocument(EDocument);

        // [WHEN] The document is read into draft
        EDocumentFacturXHandler.ReadIntoDraft(EDocument, GetInvoiceBlobWithLinePrice('<ram:ChargeAmount>50.00</ram:ChargeAmount><ram:BasisQuantity unitCode="H87">0</ram:BasisQuantity>', '2', '100.00'));

        // [THEN] The draft line has a unit price of 50
        FindDraftLine(EDocumentPurchaseLine, EDocument);
        Assert.AreEqual(50, EDocumentPurchaseLine."Unit Price", 'A basis quantity of zero must be read as one unit.');
    end;

    [Test]
    procedure FacturXPriceWithUnreadableBasisQuantityIsReadPerUnit()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        EDocumentFacturXHandler: Codeunit "E-Document Factur-X Handler";
    begin
        // [FEATURE] [Factur-X] [Import]
        // [SCENARIO] A net price with a basis quantity that is not a number is read as the price of one unit
        Initialize();

        // [GIVEN] A FacturX invoice with 2 pieces for a net price of 50 and a basis quantity that is not a number
        CreateEDocument(EDocument);

        // [WHEN] The document is read into draft
        EDocumentFacturXHandler.ReadIntoDraft(EDocument, GetInvoiceBlobWithLinePrice('<ram:ChargeAmount>50.00</ram:ChargeAmount><ram:BasisQuantity unitCode="H87">piece</ram:BasisQuantity>', '2', '100.00'));

        // [THEN] The draft line has a unit price of 50
        FindDraftLine(EDocumentPurchaseLine, EDocument);
        Assert.AreEqual(50, EDocumentPurchaseLine."Unit Price", 'A basis quantity that is not a number must be read as one unit.');
    end;

    [Test]
    procedure FacturXPriceForBasisQuantityCreatesPurchaseLineWithInvoicedAmount()
    var
        EDocument: Record "E-Document";
        PurchaseLine: Record "Purchase Line";
        EDocumentFacturXHandler: Codeunit "E-Document Factur-X Handler";
    begin
        // [FEATURE] [Factur-X] [Import]
        // [SCENARIO] A purchase line created from a draft with a price per basis quantity has the invoiced line amount
        Initialize();

        // [GIVEN] A FacturX invoice with 100 pieces for a net price of 50 per 100 pieces
        CreateEDocument(EDocument);

        // [WHEN] The document is read into draft
        EDocumentFacturXHandler.ReadIntoDraft(EDocument, GetInvoiceBlobWithLinePrice('<ram:ChargeAmount>50.00</ram:ChargeAmount><ram:BasisQuantity unitCode="H87">100</ram:BasisQuantity>', '100', '50.00'));

        // [WHEN] The draft line is turned into a purchase line
        CreatePurchaseLineFromDraft(PurchaseLine, EDocument);

        // [THEN] The purchase line has 100 pieces for 0.50 each and a line amount of 50
        Assert.AreEqual(100, PurchaseLine.Quantity, 'Wrong quantity on the purchase line.');
        Assert.AreEqual(0.5, PurchaseLine."Direct Unit Cost", 'Wrong direct unit cost on the purchase line.');
        Assert.AreEqual(50, PurchaseLine."Line Amount", 'The purchase line must have the invoiced line amount.');
    end;

    [Test]
    procedure FacturXPriceThatCannotBeDividedEvenlyKeepsInvoicedAmount()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        PurchaseLine: Record "Purchase Line";
        EDocumentFacturXHandler: Codeunit "E-Document Factur-X Handler";
    begin
        // [FEATURE] [Factur-X] [Import]
        // [SCENARIO] A net price that cannot be divided evenly by its basis quantity is not rounded, so the invoiced line amount is kept for large quantities
        Initialize();

        // [GIVEN] A FacturX invoice with 30000 pieces for a net price of 10 per 3 pieces
        CreateEDocument(EDocument);

        // [WHEN] The document is read into draft
        EDocumentFacturXHandler.ReadIntoDraft(EDocument, GetInvoiceBlobWithLinePrice('<ram:ChargeAmount>10.00</ram:ChargeAmount><ram:BasisQuantity unitCode="H87">3</ram:BasisQuantity>', '30000', '100000.00'));

        // [THEN] Quantity and unit price of the draft line result in the invoiced line amount of 100000
        FindDraftLine(EDocumentPurchaseLine, EDocument);
        Assert.AreEqual(100000, Round(EDocumentPurchaseLine.Quantity * EDocumentPurchaseLine."Unit Price", 0.01), 'The draft line must result in the invoiced line amount.');

        // [THEN] So does the purchase line created from it
        CreatePurchaseLineFromDraft(PurchaseLine, EDocument);
        Assert.AreEqual(100000, PurchaseLine."Line Amount", 'The purchase line must have the invoiced line amount.');
    end;
    #endregion

    #region Peppol BIS 3.0 FR
    [Test]
    procedure PeppolBIS30FRInvoiceIsReadIntoDraft()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        EDocPeppolBIS30FRHandler: Codeunit "E-Doc. Peppol BIS 3.0 FR Hdlr";
        ProcessDraft: Enum "E-Doc. Process Draft";
    begin
        // [FEATURE] [AI test]
        // [SCENARIO] A Peppol BIS 3.0 FR invoice is read into a purchase invoice draft
        Initialize();

        // [GIVEN] A Peppol BIS 3.0 FR UBL invoice
        CreateEDocument(EDocument);

        // [WHEN] The document is read into draft
        ProcessDraft := EDocPeppolBIS30FRHandler.ReadIntoDraft(EDocument, GetResourceBlob(PeppolBIS30FRInvoiceTok));

        // [THEN] The draft is prepared as a purchase invoice
        Assert.AreEqual(Format("E-Doc. Process Draft"::"Purchase Invoice"), Format(ProcessDraft), 'The draft should be processed as a purchase invoice.');

        // [THEN] The header data, including the French party identification, is extracted
        EDocumentPurchaseHeader.GetFromEDocument(EDocument);
        Assert.AreEqual('PBIS-FR-6001', EDocumentPurchaseHeader."Sales Invoice No.", 'Wrong document number.');
        Assert.AreEqual('CMD-2026-4', EDocumentPurchaseHeader."Purchase Order No.", 'Wrong purchase order number.');
        Assert.AreEqual('Fournisseur SARL', EDocumentPurchaseHeader."Vendor Company Name", 'Wrong vendor name.');
        Assert.AreEqual('FR12345678901', EDocumentPurchaseHeader."Vendor VAT Id", 'Wrong vendor VAT registration number.');
        Assert.AreEqual('12345678901234', EDocumentPurchaseHeader."Vendor External Id", 'The French SIRET should be mapped from PartyIdentification.');
        Assert.AreEqual('Acheteur SA', EDocumentPurchaseHeader."Customer Company Name", 'Wrong customer name.');
        Assert.AreEqual('98765432109876', EDocumentPurchaseHeader."Customer Company Id", 'The French SIRET should be mapped from PartyIdentification.');
        Assert.AreEqual(360, EDocumentPurchaseHeader."Sub Total", 'Wrong sub total.');
        Assert.AreEqual(432, EDocumentPurchaseHeader.Total, 'Wrong total.');
        Assert.AreEqual(72, EDocumentPurchaseHeader."Total VAT", 'Wrong total VAT.');

        // [THEN] The line data is extracted
        EDocumentPurchaseLine.SetRange("E-Document Entry No.", EDocument."Entry No");
        Assert.AreEqual(1, EDocumentPurchaseLine.Count(), 'Wrong number of draft lines.');
        EDocumentPurchaseLine.FindFirst();
        Assert.AreEqual('Chaise de bureau', EDocumentPurchaseLine.Description, 'Wrong line description.');
        Assert.AreEqual('ART-500', EDocumentPurchaseLine."Product Code", 'Wrong product code.');
        Assert.AreEqual(3, EDocumentPurchaseLine.Quantity, 'Wrong quantity.');
        Assert.AreEqual(120, EDocumentPurchaseLine."Unit Price", 'Wrong unit price.');
        Assert.AreEqual(360, EDocumentPurchaseLine."Sub Total", 'Wrong line sub total.');
        Assert.AreEqual(20, EDocumentPurchaseLine."VAT Rate", 'Wrong VAT rate.');
    end;

    [Test]
    procedure PeppolBIS30FRUnsupportedRootElementFails()
    var
        EDocument: Record "E-Document";
        EDocPeppolBIS30FRHandler: Codeunit "E-Doc. Peppol BIS 3.0 FR Hdlr";
    begin
        // [FEATURE] [AI test]
        // [SCENARIO] Reading a document that is neither an Invoice nor a CreditNote fails with a clear error
        Initialize();

        // [GIVEN] An XML document with an unsupported root element
        CreateEDocument(EDocument);

        // [WHEN] The document is read into draft
        asserterror EDocPeppolBIS30FRHandler.ReadIntoDraft(EDocument, CreateBlob(UnsupportedXmlTok));

        // [THEN] The reader rejects the document
        Assert.ExpectedError('Unsupported XML root element');
    end;
    #endregion

    local procedure Initialize()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
    begin
        LibraryLowerPermission.SetOutsideO365Scope();
        EDocumentPurchaseLine.DeleteAll(false);
        EDocumentPurchaseHeader.DeleteAll(false);
        EDocument.DeleteAll(false);
    end;

    local procedure CreateEDocument(var EDocument: Record "E-Document")
    begin
        Clear(EDocument);
        EDocument.Direction := EDocument.Direction::Incoming;
        EDocument.Insert(true);
    end;

    local procedure GetInvoiceBlobWithLinePrice(NetPriceXml: Text; BilledQuantity: Text; LineTotalAmount: Text): Codeunit "Temp Blob"
    var
        XmlContent: Text;
    begin
        XmlContent := NavApp.GetResourceAsText(FacturXInvoiceTok, TextEncoding::UTF8);
        XmlContent := XmlContent.Replace('<ram:ChargeAmount>120.00</ram:ChargeAmount>', NetPriceXml);
        XmlContent := XmlContent.Replace('<ram:BilledQuantity unitCode="H87">3<', '<ram:BilledQuantity unitCode="H87">' + BilledQuantity + '<');
        XmlContent := XmlContent.Replace('<ram:LineTotalAmount>360.00<', '<ram:LineTotalAmount>' + LineTotalAmount + '<');
        exit(CreateBlob(XmlContent));
    end;

    local procedure FindDraftLine(var EDocumentPurchaseLine: Record "E-Document Purchase Line"; EDocument: Record "E-Document")
    begin
        EDocumentPurchaseLine.SetRange("E-Document Entry No.", EDocument."Entry No");
        EDocumentPurchaseLine.FindFirst();
    end;

    local procedure CreatePurchaseLineFromDraft(var PurchaseLine: Record "Purchase Line"; EDocument: Record "E-Document")
    var
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        GLAccount: Record "G/L Account";
        PurchaseHeader: Record "Purchase Header";
        PurchaseVendor: Record Vendor;
        EDocPurchDocHelper: Codeunit "E-Doc. Purch. Doc. Helper";
        LibraryERM: Codeunit "Library - ERM";
        LibraryPurchase: Codeunit "Library - Purchase";
    begin
        GLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        LibraryPurchase.CreateVendor(PurchaseVendor);
        PurchaseVendor.Validate("Gen. Bus. Posting Group", GLAccount."Gen. Bus. Posting Group");
        PurchaseVendor.Validate("VAT Bus. Posting Group", GLAccount."VAT Bus. Posting Group");
        PurchaseVendor.Modify(true);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, PurchaseVendor."No.");

        FindDraftLine(EDocumentPurchaseLine, EDocument);
        EDocumentPurchaseLine."[BC] Purchase Line Type" := "Purchase Line Type"::"G/L Account";
        EDocumentPurchaseLine."[BC] Purchase Type No." := GLAccount."No.";
        EDocPurchDocHelper.CreatePurchaseLineFromDraft(PurchaseHeader, EDocumentPurchaseLine, false, 10000);
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
    end;

    local procedure GetResourceBlob(FilePath: Text): Codeunit "Temp Blob"
    begin
        exit(CreateBlob(NavApp.GetResourceAsText(FilePath, TextEncoding::UTF8)));
    end;

    local procedure CreateBlob(Content: Text) TempBlob: Codeunit "Temp Blob"
    var
        OutStr: OutStream;
    begin
        TempBlob.CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText(Content);
    end;
}
