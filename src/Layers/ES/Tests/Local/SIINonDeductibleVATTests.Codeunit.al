codeunit 147545 "SII Non-Deductible VAT Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Non-Deductible VAT]
    end;

    var
        LibraryNonDedVAT: Codeunit "Library - NonDeductible VAT";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryERM: Codeunit "Library - ERM";
        Assert: Codeunit Assert;
        LibrarySII: Codeunit "Library - SII";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryRandom: Codeunit "Library - Random";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        IsInitialized: Boolean;
        UploadType: Option Regular,Intracommunity,RetryAccepted;
        XPathPurchBaseImponibleTok: Label '//soapenv:Body/siiRL:SuministroLRFacturasRecibidas/siiRL:RegistroLRFacturasRecibidas/siiRL:FacturaRecibida/sii:DesgloseFactura/sii:DesgloseIVA/sii:DetalleIVA';
        IncorrectXMLDocErr: Label 'The XML document was not generated properly.';

    [Test]
    procedure PurchInvReportsLiteralFullAndDeductibleVATAmounts()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VATPostingSetup: Record "VAT Posting Setup";
        VATEntry: Record "VAT Entry";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        SIIXMLCreator: Codeunit "SII XML Creator";
        XMLDoc: DotNet XmlDocument;
        DocumentNo: Code[20];
    begin
        // [SCENARIO] SII reports full base/VAT separately from deductible VAT using independent fixed expectations.
        Initialize();

        // [GIVEN] A purchase invoice for 1000 has 25% VAT and 30% non-deductible VAT.
        LibraryNonDedVAT.CreateVATPostingSetupWithNonDeductibleDetail(VATPostingSetup, 25, 30);
        LibraryPurchase.CreatePurchHeader(
            PurchaseHeader, PurchaseHeader."Document Type"::Invoice,
            LibraryPurchase.CreateVendorWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group"));
        LibraryPurchase.CreatePurchaseLine(
            PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item,
            LibraryInventory.CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group"), 1);
        PurchaseLine.Validate("Direct Unit Cost", 1000);
        PurchaseLine.Modify(true);

        // [WHEN] The purchase document is received and invoiced.
        DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [THEN] The VAT entry separates deductible base/VAT of 700/175 from non-deductible base/VAT of 300/75.
        VATEntry.SetRange("Document No.", DocumentNo);
        VATEntry.FindFirst();
        VATEntry.TestField(Base, 700);
        VATEntry.TestField(Amount, 175);
        VATEntry.TestField("Non-Deductible VAT Base", 300);
        VATEntry.TestField("Non-Deductible VAT Amount", 75);

        // [WHEN] SII XML is generated for the posted vendor ledger entry.
        LibraryERM.FindVendorLedgerEntry(VendorLedgerEntry, VendorLedgerEntry."Document Type"::Invoice, DocumentNo);
        Assert.IsTrue(SIIXMLCreator.GenerateXml(VendorLedgerEntry, XMLDoc, UploadType::Regular, false), IncorrectXMLDocErr);

        // [THEN] The XML reports the full VAT base of 1000.
        LibrarySII.VerifyOneNodeWithValueByXPath(
            XMLDoc, XPathPurchBaseImponibleTok, '/sii:BaseImponible', SIIXMLCreator.FormatNumber(1000));

        // [THEN] The XML reports the full VAT amount of 250.
        LibrarySII.VerifyOneNodeWithValueByXPath(
            XMLDoc, XPathPurchBaseImponibleTok, '/sii:CuotaSoportada', SIIXMLCreator.FormatNumber(250));

        // [THEN] The XML reports deductible VAT of 175.
        LibrarySII.ValidateElementByName(XMLDoc, 'sii:CuotaDeducible', SIIXMLCreator.FormatNumber(175));
    end;

    [Test]
    procedure PurchInvWithNonDedVAT()
    var
        PurchaseLine: Record "Purchase Line";
        VendLedgEntry: Record "Vendor Ledger Entry";
        SIIXMLCreator: Codeunit "SII XML Creator";
        XMLDoc: DotNet XmlDocument;
    begin
        // [FEATURE] [Purchase]
        // [SCENARIO 483627] SII functionality considers Non-Deductible VAT for Purchase invoices

        Initialize();
        // [GIVEN] Posted purchase invoice with Non-Deductible VAT = 30%. Amount = 1000, VAT % = 25"
        // [GIVEN] VAT Entry has Base = 700, Non-Deductible VAT Base = 300, Amount = 175, Non-Deductible VAT Amount = 75
        LibraryERM.FindVendorLedgerEntry(
          VendLedgEntry, VendLedgEntry."Document Type"::Invoice,
          PostPurchaseDocument(PurchaseLine, PurchaseLine."Document Type"::Invoice, 0));

        // [WHEN] Create xml for the document
        Assert.IsTrue(SIIXMLCreator.GenerateXml(VendLedgEntry, XMLDoc, UploadType::Regular, false), IncorrectXMLDocErr);

        // [THEN] XML file has sii:BaseImponible node for the Full VAT base = 1000
        LibrarySII.VerifyOneNodeWithValueByXPath(
          XMLDoc, XPathPurchBaseImponibleTok, '/sii:BaseImponible', SIIXMLCreator.FormatNumber(PurchaseLine."VAT Base Amount"));

        // [THEN] XML file has sii:CuotaSoportada node for the Full VAT Amount = 250
        LibrarySII.VerifyOneNodeWithValueByXPath(
          XMLDoc, XPathPurchBaseImponibleTok, '/sii:CuotaSoportada', SIIXMLCreator.FormatNumber(PurchaseLine."Amount Including VAT" - PurchaseLine.Amount));
    end;

    [Test]
    procedure PurchCrMemoWithNonDedVAT()
    var
        PurchaseLine: Record "Purchase Line";
        VendLedgEntry: Record "Vendor Ledger Entry";
        SIIXMLCreator: Codeunit "SII XML Creator";
        XMLDoc: DotNet XmlDocument;
    begin
        // [FEATURE] [Purchase]
        // [SCENARIO 483627] SII functionality considers Non-Deductible VAT for Purchase credit memos

        Initialize();
        // [GIVEN] Posted credit memo invoice with Non-Deductible VAT = 30%. Amount = 1000, VAT % = 25"
        // [GIVEN] VAT Entry has Base = 700, Non-Deductible VAT Base = 300, Amount = 175, Non-Deductible VAT Amount = 75
        LibraryERM.FindVendorLedgerEntry(
          VendLedgEntry, VendLedgEntry."Document Type"::"Credit Memo",
          PostPurchaseDocument(PurchaseLine, PurchaseLine."Document Type"::"Credit Memo", 0));

        // [WHEN] Create xml for the document
        Assert.IsTrue(SIIXMLCreator.GenerateXml(VendLedgEntry, XMLDoc, UploadType::Regular, false), IncorrectXMLDocErr);

        // [THEN] XML file has sii:BaseImponible node for the Full VAT base = -1000
        LibrarySII.VerifyOneNodeWithValueByXPath(
          XMLDoc, XPathPurchBaseImponibleTok, '/sii:BaseImponible', SIIXMLCreator.FormatNumber(-PurchaseLine."VAT Base Amount"));

        // [THEN] XML file has sii:CuotaSoportada node for the Full VAT Amount = -250
        LibrarySII.VerifyOneNodeWithValueByXPath(
          XMLDoc, XPathPurchBaseImponibleTok, '/sii:CuotaSoportada', SIIXMLCreator.FormatNumber(-PurchaseLine."Amount Including VAT" + PurchaseLine.Amount));
    end;

    [Test]
    procedure PurchReplacementCrMemoWithNonDedVAT()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VendLedgEntry: Record "Vendor Ledger Entry";
        SIIXMLCreator: Codeunit "SII XML Creator";
        XMLDoc: DotNet XmlDocument;
    begin
        // [FEATURE] [Purchase]
        // [SCENARIO 483627] SII functionality considers Non-Deductible VAT for Purchase replacement credit memos

        Initialize();
        // [GIVEN] Posted replacement credit memo invoice with Non-Deductible VAT = 30%. Amount = 1000, VAT % = 25"
        // [GIVEN] VAT Entry has Base = 700, Non-Deductible VAT Base = 300, Amount = 175, Non-Deductible VAT Amount = 75
        LibraryERM.FindVendorLedgerEntry(
          VendLedgEntry, VendLedgEntry."Document Type"::"Credit Memo",
          PostPurchaseDocument(PurchaseLine, PurchaseLine."Document Type"::"Credit Memo", PurchaseHeader."Correction Type"::Replacement));

        // [WHEN] Create xml for the document
        Assert.IsTrue(SIIXMLCreator.GenerateXml(VendLedgEntry, XMLDoc, UploadType::Regular, false), IncorrectXMLDocErr);

        // [THEN] XML file has sii:BaseImponible node for the Full VAT base = -1000
        LibrarySII.VerifyOneNodeWithValueByXPath(
          XMLDoc, XPathPurchBaseImponibleTok, '/sii:BaseImponible', SIIXMLCreator.FormatNumber(-PurchaseLine."VAT Base Amount"));

        // [THEN] XML file has sii:CuotaSoportada node for the Full VAT Amount = -250
        LibrarySII.VerifyOneNodeWithValueByXPath(
          XMLDoc, XPathPurchBaseImponibleTok, '/sii:CuotaSoportada', SIIXMLCreator.FormatNumber(-PurchaseLine."Amount Including VAT" + PurchaseLine.Amount));
    end;

    local procedure Initialize()
    var
        VATSetup: Record "VAT Setup";
    begin
        LibrarySetupStorage.Restore();
        LibraryTestInitialize.OnTestInitialize(Codeunit::"SII Non-Deductible VAT Tests");
        if IsInitialized then
            exit;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"SII Non-Deductible VAT Tests");
        LibrarySII.InitSetup(true, false);
        LibrarySII.BindSubscriptionJobQueue();
        VATSetup."Enable Non-Deductible VAT" := true;
        VATSetup.Modify();
        LibrarySetupStorage.Save(Database::"VAT Setup");
        IsInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"SII Non-Deductible VAT Tests");
    end;

    local procedure PostPurchaseDocument(var PurchaseLine: Record "Purchase Line"; DocType: Enum "Purchase Document Type"; CorrType: Option): Code[20]
    var
        PurchaseHeader: Record "Purchase Header";
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        LibraryNonDedVAT.CreateNonDeductibleNormalVATPostingSetup(VATPostingSetup);
        LibraryPurchase.CreatePurchHeader(
          PurchaseHeader, DocType, LibraryPurchase.CreateVendorWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group"));
        PurchaseHeader.Validate("Correction Type", CorrType);
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(
          PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item,
          LibraryInventory.CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group"), LibraryRandom.RandInt(100));
        PurchaseLine.Validate("Direct Unit Cost", LibraryRandom.RandDec(100, 2));
        PurchaseLine.Modify(true);
        exit(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
    end;
}

