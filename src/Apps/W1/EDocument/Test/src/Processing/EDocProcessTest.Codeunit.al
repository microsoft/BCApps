// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument.Test;

using Microsoft.Bank.Reconciliation;
using Microsoft.eServices.EDocument;
using Microsoft.eServices.EDocument.Integration;
using Microsoft.eServices.EDocument.Processing;
using Microsoft.eServices.EDocument.Processing.Import;
using Microsoft.eServices.EDocument.Processing.Import.Purchase;
using Microsoft.eServices.EDocument.Processing.Import.Sales;
using Microsoft.eServices.EDocument.Processing.Message;
using Microsoft.Finance.Currency;
using Microsoft.Finance.Dimension;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.AuditCodes;
using Microsoft.Foundation.Company;
using Microsoft.Foundation.Enums;
using Microsoft.Foundation.UOM;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Item.Catalog;
using Microsoft.Inventory.Location;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using System.IO;
using System.TestLibraries.Utilities;
using System.Utilities;

codeunit 139883 "E-Doc Process Test"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;

    var
        Customer: Record Customer;
        Vendor: Record Vendor;
        EDocumentService: Record "E-Document Service";
        Assert: Codeunit Assert;
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibraryEDoc: Codeunit "Library - E-Document";
        EDocImplState: Codeunit "E-Doc. Impl. State";
        LibraryLowerPermission: Codeunit "Library - Lower Permissions";
        LibraryERM: Codeunit "Library - ERM";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryItemReference: Codeunit "Library - Item Reference";
        LibraryPurchase: Codeunit "Library - Purchase";
        IsInitialized: Boolean;


    [Test]
    procedure ProcessStructureReceivedData()
    var
        EDocument: Record "E-Document";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        EDocDataStorage: Record "E-Doc. Data Storage";
        EDocLogRecord: Record "E-Document Log";
        EDocImport: Codeunit "E-Doc. Import";
        EDocumentProcessing: Codeunit "E-Document Processing";
        EDocumentLog: Codeunit "E-Document Log";
        InStream: InStream;
        Text: Text;
    begin
        Initialize(Enum::"Service Integration"::"Mock");
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);

        EDocumentLog.SetBlob('Test', Enum::"E-Doc. File Format"::PDF, 'Data');
        EDocumentLog.SetFields(EDocument, EDocumentService);
        EDocLogRecord := EDocumentLog.InsertLog(Enum::"E-Document Service Status"::Imported, Enum::"Import E-Doc. Proc. Status"::Unprocessed);

        EDocument."Structure Data Impl." := "Structure Received E-Doc."::"PDF Mock";
        EDocument."Unstructured Data Entry No." := EDocLogRecord."E-Doc. Data Storage Entry No.";
        EDocument."File Name" := 'Test.pdf';
        EDocument.Modify();

        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::Unprocessed);
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Structure received data";

        EDocument.CalcFields("Import Processing Status");
        Assert.AreEqual(Enum::"Import E-Doc. Proc. Status"::Unprocessed, EDocument."Import Processing Status", 'The status should be updated to the one after the step executed.');
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);
        EDocument.CalcFields("Import Processing Status");
        Assert.AreEqual(Enum::"Import E-Doc. Proc. Status"::Readable, EDocument."Import Processing Status", 'The status should be updated to the one after the step executed.');
        EDocument.Get(EDocument."Entry No");
        EDocDataStorage.Get(EDocument."Structured Data Entry No.");
        EDocDataStorage.CalcFields("Data Storage");
        EDocDataStorage."Data Storage".CreateInStream(InStream);
        InStream.Read(Text);
        Assert.AreEqual('Mocked content', Text, 'The data should be read from the mock converter.');
        Assert.AreEqual(Enum::"E-Doc. File Format"::JSON, EDocDataStorage."File Format", 'The data type should be updated to JSON.');
    end;

    [Test]
    procedure ProcessingDoesSequenceOfSteps()
    var
        EDocument: Record "E-Document";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        EDocLogRecord: Record "E-Document Log";
        EDocImport: Codeunit "E-Doc. Import";
        EDocumentProcessing: Codeunit "E-Document Processing";
        EDocumentLog: Codeunit "E-Document Log";
        ImportEDocumentProcess: Codeunit "Import E-Document Process";
    begin
        Initialize(Enum::"Service Integration"::"Mock");
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);

        EDocumentLog.SetBlob('Test', Enum::"E-Doc. File Format"::PDF, 'Data');
        EDocumentLog.SetFields(EDocument, EDocumentService);
        EDocLogRecord := EDocumentLog.InsertLog(Enum::"E-Document Service Status"::Imported, Enum::"Import E-Doc. Proc. Status"::Unprocessed);

        EDocument."Unstructured Data Entry No." := EDocLogRecord."E-Doc. Data Storage Entry No.";
        EDocument."Structure Data Impl." := "Structure Received E-Doc."::"PDF Mock";
        EDocument."Read into Draft Impl." := "E-Doc. Read into Draft"::"PDF Mock";
        EDocument."File Name" := 'Test.pdf';
        EDocument.Modify();

        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::Unprocessed);
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);

        EDocument.CalcFields("Import Processing Status");
        Assert.AreEqual(ImportEDocumentProcess.GetStatusForStep(TempEDocImportParameters."Step to Run", false), EDocument."Import Processing Status", 'The status should be updated to the one after the step executed.');
    end;

    [Test]
    procedure ProcessingUndoesSteps()
    var
        EDocument: Record "E-Document";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        EDocLogRecord: Record "E-Document Log";
        EDocImport: Codeunit "E-Doc. Import";
        EDocumentProcessing: Codeunit "E-Document Processing";
        EDocumentLog: Codeunit "E-Document Log";
        ImportEDocumentProcess: Codeunit "Import E-Document Process";
    begin
        Initialize(Enum::"Service Integration"::"Mock");
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);

        EDocumentLog.SetBlob('Test', Enum::"E-Doc. File Format"::PDF, 'Data');
        EDocumentLog.SetFields(EDocument, EDocumentService);
        EDocLogRecord := EDocumentLog.InsertLog(Enum::"E-Document Service Status"::Imported, Enum::"Import E-Doc. Proc. Status"::Unprocessed);

        EDocument."Unstructured Data Entry No." := EDocLogRecord."E-Doc. Data Storage Entry No.";
        EDocument."Structure Data Impl." := "Structure Received E-Doc."::"PDF Mock";
        EDocument."Read into Draft Impl." := "E-Doc. Read into Draft"::"PDF Mock";
        EDocument."File Name" := 'Test.pdf';
        EDocument.Modify();

        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::Unprocessed);
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);

        EDocument.CalcFields("Import Processing Status");
        Assert.AreEqual(ImportEDocumentProcess.GetStatusForStep(TempEDocImportParameters."Step to Run", false), EDocument."Import Processing Status", 'The status should be updated to the one after the step executed.');

        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Structure received data";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);

        EDocument.CalcFields("Import Processing Status");
        Assert.AreEqual(ImportEDocumentProcess.GetStatusForStep(TempEDocImportParameters."Step to Run", false), EDocument."Import Processing Status", 'The status should be updated to the one after the step executed.');
    end;

    [Test]
    procedure PreparingPurchaseDraftFindsPurchaseOrderWhenSpecified()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        EDocLogRecord: Record "E-Document Log";
        PurchaseHeader: Record "Purchase Header";
        EDocumentLog: Codeunit "E-Document Log";
        EDocumentProcessing: Codeunit "E-Document Processing";
        EDocImport: Codeunit "E-Doc. Import";
    begin
        Initialize(Enum::"Service Integration"::"Mock");
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);

        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Order;
        PurchaseHeader."No." := 'EDOC-001';
        PurchaseHeader.Insert();
        EDocumentPurchaseHeader."E-Document Entry No." := EDocument."Entry No";
        EDocumentPurchaseHeader."Purchase Order No." := PurchaseHeader."No.";
        EDocumentPurchaseHeader."Vendor VAT Id" := '13124234';
        EDocumentPurchaseHeader.Insert();

        EDocumentLog.SetBlob('Test', Enum::"E-Doc. File Format"::PDF, 'Data');
        EDocumentLog.SetFields(EDocument, EDocumentService);
        EDocLogRecord := EDocumentLog.InsertLog(Enum::"E-Document Service Status"::Imported, Enum::"Import E-Doc. Proc. Status"::Unprocessed);

        EDocument."Unstructured Data Entry No." := EDocLogRecord."E-Doc. Data Storage Entry No.";
        EDocument.Modify();

        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::"Ready for draft");
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);

        EDocumentPurchaseHeader.SetRecFilter();
        EDocumentPurchaseHeader.FindFirst();
        Assert.AreEqual(PurchaseHeader."No.", EDocumentPurchaseHeader."[BC] Purchase Order No.", 'The purchase order should be found when explicitly specified in the E-Document.');
        EDocument.SetRecFilter();

        PurchaseHeader.SetRecFilter();
        PurchaseHeader.Delete();
    end;

    [Test]
    procedure PreparingPurchaseDraftFindsVendorByTaxId()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        Vendor2: Record Vendor;
        CompanyInformation: Record "Company Information";
        EDocumentProcessing: Codeunit "E-Document Processing";
        EDocImport: Codeunit "E-Doc. Import";
    begin
        Initialize(Enum::"Service Integration"::"Mock");
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);

        CompanyInformation.GetRecordOnce();
        Vendor2."Country/Region Code" := CompanyInformation."Country/Region Code";
        Vendor2."No." := 'EDOC001';
        Vendor2."VAT Registration No." := 'XXXXXXX001';
        Vendor2.Insert();
        EDocumentPurchaseHeader."E-Document Entry No." := EDocument."Entry No";
        EDocumentPurchaseHeader."Vendor VAT Id" := Vendor2."VAT Registration No.";
        EDocumentPurchaseHeader.Insert();

        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::"Ready for draft");
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);

        EDocumentPurchaseHeader.SetRecFilter();
        EDocumentPurchaseHeader.FindFirst();
        Assert.AreEqual(Vendor2."No.", EDocumentPurchaseHeader."[BC] Vendor No.", 'The vendor should be found when the tax id is specified and it matches the one in BC.');

        Vendor2.SetRecFilter();
        Vendor2.Delete();
    end;

    [Test]
    procedure PreparingPurchaseDraftFindsItemByExactDescription()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        Vendor2: Record Vendor;
        Item: Record Item;
        EDocumentProcessing: Codeunit "E-Document Processing";
        EDocImport: Codeunit "E-Doc. Import";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A draft line whose description exactly matches a single item resolves to that item
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] An item "I" and a vendor "V" resolvable by VAT id
        LibraryInventory.CreateItem(Item);
        Item.Description := 'Exact description item';
        Item.Modify();
        CreateVendorWithTaxId(Vendor2, 'XXXXXXX001');

        // [GIVEN] An inbound e-document from "V" with a line described exactly as "I"
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);
        EDocumentPurchaseHeader."E-Document Entry No." := EDocument."Entry No";
        EDocumentPurchaseHeader."Vendor VAT Id" := Vendor2."VAT Registration No.";
        EDocumentPurchaseHeader.Insert();
        EDocumentPurchaseLine."E-Document Entry No." := EDocument."Entry No";
        EDocumentPurchaseLine.Description := Item.Description;
        EDocumentPurchaseLine.Insert();

        // [WHEN] The draft is prepared
        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::"Ready for draft");
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);

        // [THEN] The line resolves to item "I"
        EDocumentPurchaseLine.SetRecFilter();
        EDocumentPurchaseLine.FindFirst();
        Assert.AreEqual("Purchase Line Type"::Item, EDocumentPurchaseLine."[BC] Purchase Line Type", 'The purchase line type should be set to Item.');
        Assert.AreEqual(Item."No.", EDocumentPurchaseLine."[BC] Purchase Type No.", 'The item with the exact description should be found.');

        Vendor2.Delete();
        Item.Delete();
    end;

    [Test]
    procedure PreparingPurchaseDraftFindsAccountConfiguredWithTextToAccountMapping()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        Vendor2: Record Vendor;
        CompanyInformation: Record "Company Information";
        GLAccount: Record "G/L Account";
        Item: Record Item;
        TextToAccountMapping: Record "Text-to-Account Mapping";
        EDocumentProcessing: Codeunit "E-Document Processing";
        EDocImport: Codeunit "E-Doc. Import";
    begin
        Initialize(Enum::"Service Integration"::"Mock");
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);
        GLAccount."No." := 'EDOC001';
        GLAccount.Insert();
        LibraryInventory.CreateItem(Item);
        Item.Description := 'Test description';
        Item.Modify();

        CompanyInformation.GetRecordOnce();
        Vendor2."Country/Region Code" := CompanyInformation."Country/Region Code";
        Vendor2."No." := 'EDOC001';
        Vendor2."VAT Registration No." := 'XXXXXXX001';
        Vendor2.Insert();

        TextToAccountMapping."Debit Acc. No." := GLAccount."No.";
        TextToAccountMapping."Vendor No." := Vendor2."No.";
        TextToAccountMapping."Mapping Text" := 'Test description';
        TextToAccountMapping.Insert();

        EDocumentPurchaseHeader."E-Document Entry No." := EDocument."Entry No";
        EDocumentPurchaseHeader."Vendor VAT Id" := Vendor2."VAT Registration No.";
        EDocumentPurchaseHeader.Insert();
        EDocumentPurchaseLine."E-Document Entry No." := EDocument."Entry No";
        EDocumentPurchaseLine.Description := 'Test description';
        EDocumentPurchaseLine.Insert();

        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::"Ready for draft");
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);

        EDocumentPurchaseLine.SetRecFilter();
        EDocumentPurchaseLine.FindFirst();

        EDocumentPurchaseHeader.SetRecFilter();
        EDocumentPurchaseHeader.FindFirst();
        Assert.AreEqual(Vendor2."No.", EDocumentPurchaseHeader."[BC] Vendor No.", 'The vendor should be found when the tax id is specified and it matches the one in BC.');
        Assert.AreEqual("Purchase Line Type"::"G/L Account", EDocumentPurchaseLine."[BC] Purchase Line Type", 'The purchase line type should be set to G/L Account.');
        Assert.AreEqual(GLAccount."No.", EDocumentPurchaseLine."[BC] Purchase Type No.", 'The configured Text-to-Account Mapping should take precedence over an item description match.');

        Vendor2.SetRecFilter();
        Vendor2.Delete();
        GLAccount.SetRecFilter();
        GLAccount.Delete();
        Item.Delete();
        TextToAccountMapping.SetRecFilter();
        TextToAccountMapping.Delete();
    end;

    [Test]
    procedure PurchaseLineProviderDoesNotMatchDuplicateItemDescriptions()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        Item: Record Item;
        Item2: Record Item;
        EDocProviders: Codeunit "E-Doc. Providers";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A draft line whose description matches more than one item is left unresolved
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] Two items "I1" and "I2" sharing the same description
        LibraryInventory.CreateItem(Item);
        Item.Description := 'Duplicate description';
        Item.Modify();
        LibraryInventory.CreateItem(Item2);
        Item2.Description := Item.Description;
        Item2.Modify();

        // [GIVEN] An inbound e-document line described the same as "I1" and "I2"
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);
        EDocumentPurchaseHeader.InsertForEDocument(EDocument);
        EDocumentPurchaseLine."E-Document Entry No." := EDocument."Entry No";
        EDocumentPurchaseLine.Description := Item.Description;
        EDocumentPurchaseLine.Insert();

        // [WHEN] The purchase line is resolved
        EDocProviders.GetPurchaseLine(EDocumentPurchaseLine);

        // [THEN] The line stays unresolved because the match is ambiguous
        Assert.AreEqual("Purchase Line Type"::" ", EDocumentPurchaseLine."[BC] Purchase Line Type", 'An ambiguous item description should not resolve the purchase line.');
        Assert.AreEqual('', EDocumentPurchaseLine."[BC] Purchase Type No.", 'An ambiguous item description should not assign an item number.');

        Item.Delete();
        Item2.Delete();
    end;

    [Test]
    procedure PurchaseLineProviderDoesNotMatchPurchasingBlockedItem()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        Item: Record Item;
        EDocProviders: Codeunit "E-Doc. Providers";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A draft line matching a purchasing-blocked item is left unresolved
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A purchasing-blocked item "I"
        LibraryInventory.CreateItem(Item);
        Item.Description := 'Purchasing blocked item';
        Item."Purchasing Blocked" := true;
        Item.Modify();

        // [GIVEN] An inbound e-document line described exactly as "I"
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);
        EDocumentPurchaseHeader.InsertForEDocument(EDocument);
        EDocumentPurchaseLine."E-Document Entry No." := EDocument."Entry No";
        EDocumentPurchaseLine.Description := Item.Description;
        EDocumentPurchaseLine.Insert();

        // [WHEN] The purchase line is resolved
        EDocProviders.GetPurchaseLine(EDocumentPurchaseLine);

        // [THEN] The line stays unresolved because the item cannot be purchased
        Assert.AreEqual("Purchase Line Type"::" ", EDocumentPurchaseLine."[BC] Purchase Line Type", 'A purchasing-blocked item should not resolve the purchase line.');

        Item.Delete();
    end;

    [Test]
    procedure FinishDraftCanBeUndone()
    var
        EDocument: Record "E-Document";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        PurchaseHeader: Record "Purchase Header";
        EDocLogRecord: Record "E-Document Log";
        EDocImport: Codeunit "E-Doc. Import";
        EDocumentLog: Codeunit "E-Document Log";
        EDocumentProcessing: Codeunit "E-Document Processing";
    begin
        Initialize(Enum::"Service Integration"::"Mock");
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);
        EDocument."Document Type" := "E-Document Type"::"Purchase Invoice";
        EDocument.Modify();
        EDocumentService."Import Process" := "E-Document Import Process"::"Version 2.0";
        EDocumentService.Modify();

        EDocumentLog.SetBlob('Test', Enum::"E-Doc. File Format"::XML, 'Data');
        EDocumentLog.SetFields(EDocument, EDocumentService);
        EDocLogRecord := EDocumentLog.InsertLog(Enum::"E-Document Service Status"::Imported, Enum::"Import E-Doc. Proc. Status"::Readable);

        EDocument."Structured Data Entry No." := EDocLogRecord."E-Doc. Data Storage Entry No.";
        EDocument.Modify();


        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::"Draft Ready");
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Finish draft";
        TempEDocImportParameters."Processing Customizations" := "E-Doc. Proc. Customizations"::"Mock Create Purchase Invoice";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);

        PurchaseHeader.SetRange("E-Document Link", EDocument.SystemId);
        PurchaseHeader.FindFirst();

        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Structure received data";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);

        Assert.RecordIsEmpty(PurchaseHeader);
    end;

    [Test]
    procedure FinishDraftFromReadyForDraftStateSucceeds()
    var
        EDocument: Record "E-Document";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        PurchaseHeader: Record "Purchase Header";
        EDocLogRecord: Record "E-Document Log";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        EDocImport: Codeunit "E-Doc. Import";
        EDocumentLog: Codeunit "E-Document Log";
        EDocumentProcessing: Codeunit "E-Document Processing";
    begin
        // [SCENARIO] When finalize action is invoked from Ready for draft state, the system should automatically run Prepare draft first and then Finish draft
        Initialize(Enum::"Service Integration"::"Mock");
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);
        EDocument."Document Type" := "E-Document Type"::"Purchase Invoice";
        EDocument.Modify();
        EDocumentService."Import Process" := "E-Document Import Process"::"Version 2.0";
        EDocumentService.Modify();

        EDocumentPurchaseHeader."E-Document Entry No." := EDocument."Entry No";
        EDocumentPurchaseHeader."Vendor VAT Id" := Vendor."VAT Registration No.";
        EDocumentPurchaseHeader.Insert();
        EDocumentPurchaseLine."E-Document Entry No." := EDocument."Entry No";
        EDocumentPurchaseLine."Product Code" := '1234';
        EDocumentPurchaseLine.Description := 'Test description';
        EDocumentPurchaseLine.Insert();

        EDocumentLog.SetBlob('Test', Enum::"E-Doc. File Format"::XML, 'Data');
        EDocumentLog.SetFields(EDocument, EDocumentService);
        EDocLogRecord := EDocumentLog.InsertLog(Enum::"E-Document Service Status"::Imported, Enum::"Import E-Doc. Proc. Status"::Readable);

        EDocument."Structured Data Entry No." := EDocLogRecord."E-Doc. Data Storage Entry No.";
        EDocument.Modify();

        // [GIVEN] E-Document is in Ready for draft state
        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::"Ready for draft");
        EDocument.CalcFields("Import Processing Status");
        Assert.AreEqual(Enum::"Import E-Doc. Proc. Status"::"Ready for draft", EDocument."Import Processing Status", 'The status should be Ready for draft before processing.');

        // [WHEN] Finish draft step is executed (simulating finalize action)
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Finish draft";
        TempEDocImportParameters."Processing Customizations" := "E-Doc. Proc. Customizations"::"Mock Create Purchase Invoice";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);

        // [THEN] The document is processed (the system ran Prepare draft automatically and then Finish draft)
        EDocument.CalcFields("Import Processing Status");
        Assert.AreEqual(Enum::"Import E-Doc. Proc. Status"::Processed, EDocument."Import Processing Status", 'The status should be Processed after finalize action from Ready for draft state.');

        PurchaseHeader.SetRange("E-Document Link", EDocument.SystemId);
        Assert.IsFalse(PurchaseHeader.IsEmpty(), 'The purchase header should be created.');
    end;

    [Test]
    procedure FinishDraftKeepsUnitOfMeasureOnGLAccountLine()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        GLAccount: Record "G/L Account";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        UnitOfMeasure: Record "Unit of Measure";
        VATPostingSetup: Record "VAT Posting Setup";
        EDocPurchDocHelper: Codeunit "E-Doc. Purch. Doc. Helper";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A G/L account draft line keeps its unit of measure when the draft is turned into a purchase line.

        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A purchase invoice and a unit of measure
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");
        LibraryInventory.CreateUnitOfMeasureCode(UnitOfMeasure);

        // [GIVEN] A draft line for a G/L account carrying that unit of measure
        VATPostingSetup.SetRange("VAT Bus. Posting Group", Vendor."VAT Bus. Posting Group");
        VATPostingSetup.FindFirst();
        LibraryERM.CreateGLAccount(GLAccount);
        GLAccount.Validate("Direct Posting", true);
        GLAccount.Validate("VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
        GLAccount.Modify(true);
        CreateDraftPurchaseLine(EDocumentPurchaseLine, EDocument, Enum::"Purchase Line Type"::"G/L Account", GLAccount."No.", UnitOfMeasure.Code, '');

        // [WHEN] The draft line is turned into a purchase line
        EDocPurchDocHelper.CreatePurchaseLineFromDraft(PurchaseHeader, EDocumentPurchaseLine, false, 10000);

        // [THEN] The purchase line carries the unit of measure from the draft
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        Assert.AreEqual(UnitOfMeasure.Code, PurchaseLine."Unit of Measure Code", 'The G/L account line should keep the unit of measure from the draft.');
    end;

    [Test]
    procedure FinishDraftKeepsUnitOfMeasureOnItemLine()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        Item: Record Item;
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        EDocPurchDocHelper: Codeunit "E-Doc. Purch. Doc. Helper";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] An item draft line keeps its unit of measure instead of falling back to the item default.

        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A purchase invoice and an item with a second unit of measure
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");
        LibraryEDoc.CreateItemWithStandardVAT(Item);
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, Item."No.", 12);

        // [GIVEN] A draft line for that item carrying the second unit of measure
        CreateDraftPurchaseLine(EDocumentPurchaseLine, EDocument, Enum::"Purchase Line Type"::Item, Item."No.", ItemUnitOfMeasure.Code, '');

        // [WHEN] The draft line is turned into a purchase line
        EDocPurchDocHelper.CreatePurchaseLineFromDraft(PurchaseHeader, EDocumentPurchaseLine, false, 10000);

        // [THEN] The purchase line carries the unit of measure from the draft and not the item default
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        Assert.AreEqual(ItemUnitOfMeasure.Code, PurchaseLine."Unit of Measure Code", 'The item line should keep the unit of measure from the draft.');

        // [THEN] The quantity conversion follows the unit of measure that was kept
        Assert.AreEqual(12, PurchaseLine."Qty. per Unit of Measure", 'The quantity per unit of measure should follow the unit of measure from the draft.');
    end;

    [Test]
    procedure FinishDraftKeepsVariantCodeOnItemLine()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        Item: Record Item;
        ItemVariant: Record "Item Variant";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        EDocPurchDocHelper: Codeunit "E-Doc. Purch. Doc. Helper";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] An item draft line keeps its variant code when the draft is turned into a purchase line.

        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A purchase invoice and an item with a variant
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");
        LibraryEDoc.CreateItemWithStandardVAT(Item);
        LibraryInventory.CreateItemVariant(ItemVariant, Item."No.");

        // [GIVEN] A draft line for that item carrying the variant
        CreateDraftPurchaseLine(EDocumentPurchaseLine, EDocument, Enum::"Purchase Line Type"::Item, Item."No.", '', ItemVariant.Code);

        // [WHEN] The draft line is turned into a purchase line
        EDocPurchDocHelper.CreatePurchaseLineFromDraft(PurchaseHeader, EDocumentPurchaseLine, false, 10000);

        // [THEN] The purchase line carries the variant from the draft
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        Assert.AreEqual(ItemVariant.Code, PurchaseLine."Variant Code", 'The item line should keep the variant code from the draft.');
    end;

    [Test]
    procedure FinishDraftPrefersDraftUnitOfMeasureOverItemReference()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        Item: Record Item;
        ItemReference: Record "Item Reference";
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        EDocPurchDocHelper: Codeunit "E-Doc. Purch. Doc. Helper";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The draft unit of measure wins over the one the item reference applies during validation.

        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A purchase invoice and an item with a second unit of measure
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");
        LibraryEDoc.CreateItemWithStandardVAT(Item);
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, Item."No.", 12);

        // [GIVEN] A vendor item reference that carries the base unit of measure instead
        LibraryItemReference.CreateItemReference(
            ItemReference, Item."No.", '', Item."Base Unit of Measure",
            "Item Reference Type"::Vendor, Vendor."No.", 'EDOCUOMREF');

        // [GIVEN] A draft line pointing at that reference but carrying the second unit of measure
        CreateDraftPurchaseLine(EDocumentPurchaseLine, EDocument, Enum::"Purchase Line Type"::Item, Item."No.", ItemUnitOfMeasure.Code, '');
        EDocumentPurchaseLine."[BC] Item Reference No." := ItemReference."Reference No.";
        EDocumentPurchaseLine.Modify();

        // [WHEN] The draft line is turned into a purchase line
        EDocPurchDocHelper.CreatePurchaseLineFromDraft(PurchaseHeader, EDocumentPurchaseLine, false, 10000);

        // [THEN] The purchase line keeps the draft unit of measure and not the item reference one
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        Assert.AreEqual(ItemUnitOfMeasure.Code, PurchaseLine."Unit of Measure Code", 'The draft unit of measure should win over the item reference unit of measure.');
    end;

    [Test]
    procedure FinishDraftWithoutUnitOfMeasureFallsBackToItemDefault()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        EDocPurchDocHelper: Codeunit "E-Doc. Purch. Doc. Helper";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A draft line without a unit of measure still gets the item default, so unresolved units are not turned into blanks.

        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A purchase invoice and an item
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");
        LibraryEDoc.CreateItemWithStandardVAT(Item);

        // [GIVEN] A draft line for that item without a unit of measure
        CreateDraftPurchaseLine(EDocumentPurchaseLine, EDocument, Enum::"Purchase Line Type"::Item, Item."No.", '', '');

        // [WHEN] The draft line is turned into a purchase line
        EDocPurchDocHelper.CreatePurchaseLineFromDraft(PurchaseHeader, EDocumentPurchaseLine, false, 10000);

        // [THEN] The purchase line falls back to the item unit of measure
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        Assert.AreEqual(Item."Base Unit of Measure", PurchaseLine."Unit of Measure Code", 'A draft line without a unit of measure should fall back to the item default.');
    end;

    [Test]
    procedure ReassigningDraftItemClearsUnitOfMeasureNotDefinedForNewItem()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        PreviousItem: Record Item;
        NewItem: Record Item;
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        EDocPurchDocHelper: Codeunit "E-Doc. Purch. Doc. Helper";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Reassigning a draft line to another item drops a unit of measure the new item does not have, so the purchase line falls back to the new item default.

        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A purchase invoice, an item with a second unit of measure and another item without it
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");
        LibraryEDoc.CreateItemWithStandardVAT(PreviousItem);
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, PreviousItem."No.", 12);
        LibraryEDoc.CreateItemWithStandardVAT(NewItem);

        // [GIVEN] A draft line for the first item carrying its second unit of measure
        CreateDraftPurchaseLine(EDocumentPurchaseLine, EDocument, Enum::"Purchase Line Type"::Item, PreviousItem."No.", ItemUnitOfMeasure.Code, '');

        // [WHEN] The draft line is reassigned to the other item
        EDocumentPurchaseLine.Validate("[BC] Purchase Type No.", NewItem."No.");
        EDocumentPurchaseLine.Modify();

        // [THEN] The unit of measure of the previous item is cleared from the draft line
        Assert.AreEqual('', EDocumentPurchaseLine."[BC] Unit of Measure", 'A unit of measure that the new item does not have should be cleared.');

        // [WHEN] The draft line is turned into a purchase line
        EDocPurchDocHelper.CreatePurchaseLineFromDraft(PurchaseHeader, EDocumentPurchaseLine, false, 10000);

        // [THEN] The purchase line uses the default unit of measure of the new item
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        Assert.AreEqual(NewItem."Base Unit of Measure", PurchaseLine."Unit of Measure Code", 'The purchase line should use the default unit of measure of the new item.');
    end;

    [Test]
    procedure ReassigningDraftItemKeepsUnitOfMeasureDefinedForNewItem()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        PreviousItem: Record Item;
        NewItem: Record Item;
        PreviousItemUnitOfMeasure: Record "Item Unit of Measure";
        NewItemUnitOfMeasure: Record "Item Unit of Measure";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        EDocPurchDocHelper: Codeunit "E-Doc. Purch. Doc. Helper";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Reassigning a draft line to another item keeps a unit of measure the new item also has.

        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A purchase invoice and two items that share a second unit of measure with different conversions
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");
        LibraryEDoc.CreateItemWithStandardVAT(PreviousItem);
        LibraryInventory.CreateItemUnitOfMeasureCode(PreviousItemUnitOfMeasure, PreviousItem."No.", 12);
        LibraryEDoc.CreateItemWithStandardVAT(NewItem);
        LibraryInventory.CreateItemUnitOfMeasure(NewItemUnitOfMeasure, NewItem."No.", PreviousItemUnitOfMeasure.Code, 6);

        // [GIVEN] A draft line for the first item carrying the shared unit of measure
        CreateDraftPurchaseLine(EDocumentPurchaseLine, EDocument, Enum::"Purchase Line Type"::Item, PreviousItem."No.", PreviousItemUnitOfMeasure.Code, '');

        // [WHEN] The draft line is reassigned to the other item
        EDocumentPurchaseLine.Validate("[BC] Purchase Type No.", NewItem."No.");
        EDocumentPurchaseLine.Modify();

        // [THEN] The shared unit of measure stays on the draft line
        Assert.AreEqual(PreviousItemUnitOfMeasure.Code, EDocumentPurchaseLine."[BC] Unit of Measure", 'A unit of measure that the new item also has should be kept.');

        // [WHEN] The draft line is turned into a purchase line
        EDocPurchDocHelper.CreatePurchaseLineFromDraft(PurchaseHeader, EDocumentPurchaseLine, false, 10000);

        // [THEN] The purchase line uses the shared unit of measure with the conversion of the new item
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        Assert.AreEqual(PreviousItemUnitOfMeasure.Code, PurchaseLine."Unit of Measure Code", 'The purchase line should keep the shared unit of measure.');
        Assert.AreEqual(6, PurchaseLine."Qty. per Unit of Measure", 'The quantity per unit of measure should follow the new item.');
    end;

    [Test]
    procedure ReassigningDraftItemClearsVariantOfPreviousItem()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        PreviousItem: Record Item;
        NewItem: Record Item;
        ItemVariant: Record "Item Variant";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        EDocPurchDocHelper: Codeunit "E-Doc. Purch. Doc. Helper";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Reassigning a draft line to another item drops the variant code of the previous item.

        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A purchase invoice, an item with a variant and another item
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");
        LibraryEDoc.CreateItemWithStandardVAT(PreviousItem);
        LibraryInventory.CreateItemVariant(ItemVariant, PreviousItem."No.");
        LibraryEDoc.CreateItemWithStandardVAT(NewItem);

        // [GIVEN] A draft line for the first item carrying its variant
        CreateDraftPurchaseLine(EDocumentPurchaseLine, EDocument, Enum::"Purchase Line Type"::Item, PreviousItem."No.", '', ItemVariant.Code);

        // [WHEN] The draft line is reassigned to the other item
        EDocumentPurchaseLine.Validate("[BC] Purchase Type No.", NewItem."No.");
        EDocumentPurchaseLine.Modify();

        // [THEN] The variant code of the previous item is cleared from the draft line
        Assert.AreEqual('', EDocumentPurchaseLine."[BC] Variant Code", 'The variant code of the previous item should be cleared.');

        // [WHEN] The draft line is turned into a purchase line
        EDocPurchDocHelper.CreatePurchaseLineFromDraft(PurchaseHeader, EDocumentPurchaseLine, false, 10000);

        // [THEN] The purchase line is created for the new item without a variant
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        Assert.AreEqual(NewItem."No.", PurchaseLine."No.", 'The purchase line should be created for the new item.');
        Assert.AreEqual('', PurchaseLine."Variant Code", 'The purchase line should not carry the variant of the previous item.');
    end;

    #region HistoricalMatchingTest

    [Test]
    procedure ProcessingInboundDocumentCreatesLinks()
    var
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        EDocRecordLink: Record "E-Doc. Record Link";
    begin
        // [SCENARIO] A incoming e-document purchase invoice is received and processed, links should be created between the e-document and the purchase header and lines.
        Initialize(Enum::"Service Integration"::"Mock");
        EDocumentService."Read into Draft Impl." := "E-Doc. Read into Draft"::PEPPOL;
        EDocumentService.Modify();

        EDocRecordLink.DeleteAll();

        // [GIVEN] An inbound e-document is received and fully processed
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Finish draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-invoice-0.xml', TempEDocImportParams), 'The e-document should be processed');

        EDocument.Get(EDocument."Entry No");
        PurchaseHeader.Get(EDocument."Document Record ID");

        // [THEN] The e-document is linked to the purchase header and lines
        EDocRecordLink.SetRange("Target Table No.", Database::"Purchase Header");
        EDocRecordLink.SetRange("Target SystemId", PurchaseHeader.SystemId);
        Assert.RecordCount(EDocRecordLink, 1);

        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.FindSet();
        repeat
            EDocRecordLink.SetRange("Target Table No.", Database::"Purchase Line");
            EDocRecordLink.SetRange("Target SystemId", PurchaseLine.SystemId);
            Assert.RecordCount(EDocRecordLink, 1);
        until PurchaseLine.Next() = 0;
    end;

    [Test]
    procedure PostingInboundDocumentCreatesHistoricalRecords()
    var
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        PurchaseHeader: Record "Purchase Header";
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
        EDocVendorAssignmentHistory: Record "E-Doc. Vendor Assign. History";
        EDocPurchaseLineHistory: Record "E-Doc. Purchase Line History";
        PurchaseInvoiceLine: Record "Purch. Inv. Line";
        EDocRecordLink: Record "E-Doc. Record Link";
    begin
        // [SCENARIO] A incoming e-document purchase invoice is received, processed, and posted. Historical records should be created.
        Initialize(Enum::"Service Integration"::"Mock");
        EDocumentService."Read into Draft Impl." := "E-Doc. Read into Draft"::PEPPOL;
        EDocumentService.Modify();

        // [GIVEN] An inbound e-document is received and fully processed
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Finish draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-invoice-0.xml', TempEDocImportParams), 'The e-document should be processed');

        EDocument.Get(EDocument."Entry No");
        PurchaseHeader.Get(EDocument."Document Record ID");
        // [GIVEN] The received purchase invoice is modified for posting
        LibraryEDoc.EditPurchaseDocumentFromEDocumentForPosting(PurchaseHeader, EDocument);

        // [WHEN] The received purchase invoice is posted
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        PurchaseInvoiceHeader.SetRange("Pre-Assigned No.", PurchaseHeader."No.");
        PurchaseInvoiceHeader.FindFirst();

        // [THEN] The historical records are created
        EDocVendorAssignmentHistory.SetRange("Purch. Inv. Header SystemId", PurchaseInvoiceHeader.SystemId);
        Assert.RecordCount(EDocVendorAssignmentHistory, 1);
        PurchaseInvoiceLine.SetRange("Document No.", PurchaseInvoiceHeader."No.");
        PurchaseInvoiceLine.FindSet();
        repeat
            EDocPurchaseLineHistory.SetRange("Purch. Inv. Line SystemId", PurchaseInvoiceLine.SystemId);
            Assert.RecordCount(EDocPurchaseLineHistory, 1);
        until PurchaseInvoiceLine.Next() = 0;
        // [THEN] The links should be deleted, these are there momentarily while the purchase invoice is not yet posted
        EDocRecordLink.SetRange("E-Document Entry No.", EDocument."Entry No");
        Assert.RecordCount(EDocRecordLink, 0);
    end;
    #endregion

    [Test]
    procedure DraftOfOtherServiceIsPreparedWithAndWithoutAgentDrivenLineMatching()
    var
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        PreparePurchaseEDocDraft: Codeunit "Prepare Purchase E-Doc. Draft";
    begin
        // [SCENARIO] Agent-driven line matching does not skip preparing drafts of e-documents of other services, such as PEPPOL invoices
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A PEPPOL invoice of the vendor read into a draft of a PEPPOL E-Document service
        ReadPEPPOLInvoiceIntoDraft(EDocument);

        // [WHEN] The draft is prepared with agent-driven line matching
        PreparePurchaseEDocDraft.PrepareDraft(EDocument, TempEDocImportParams, true);

        // [THEN] The vendor is assigned
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        Assert.AreEqual(Vendor."No.", EDocumentPurchaseHeader."[BC] Vendor No.", 'The draft of an e-document of another service must be prepared with agent-driven line matching.');

        // [GIVEN] Another PEPPOL invoice of the vendor read into a draft
        ReadPEPPOLInvoiceIntoDraft(EDocument);

        // [WHEN] The draft is prepared without agent-driven line matching
        PreparePurchaseEDocDraft.PrepareDraft(EDocument, TempEDocImportParams, false);

        // [THEN] The vendor is assigned
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        Assert.AreEqual(Vendor."No.", EDocumentPurchaseHeader."[BC] Vendor No.", 'The draft of an e-document of another service must be prepared without agent-driven line matching.');
    end;

    [Test]
    procedure DraftOfAgentServiceIsLeftToAgentOnlyWithAgentDrivenLineMatching()
    var
        AgentEDocumentService: Record "E-Document Service";
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        PreparePurchaseEDocDraft: Codeunit "Prepare Purchase E-Doc. Draft";
    begin
        // [SCENARIO] Only with agent-driven line matching, the drafts of the Payables Agent's e-documents are left to the agent to prepare
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A PEPPOL invoice of the vendor read into a draft of the Payables Agent's E-Document service
        ReadPEPPOLInvoiceIntoDraft(EDocument);
        if not AgentEDocumentService.Get('AGENT') then begin
            AgentEDocumentService.Code := 'AGENT';
            AgentEDocumentService.Insert();
        end;
        EDocument.Service := AgentEDocumentService.Code;

        // [WHEN] The draft is prepared with agent-driven line matching
        PreparePurchaseEDocDraft.PrepareDraft(EDocument, TempEDocImportParams, true);

        // [THEN] The draft is not prepared, so no vendor is assigned
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        Assert.AreEqual('', EDocumentPurchaseHeader."[BC] Vendor No.", 'The draft of the agent''s e-document must be left to the agent with agent-driven line matching.');

        // [WHEN] The draft is prepared without agent-driven line matching
        PreparePurchaseEDocDraft.PrepareDraft(EDocument, TempEDocImportParams, false);

        // [THEN] The vendor is assigned
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        Assert.AreEqual(Vendor."No.", EDocumentPurchaseHeader."[BC] Vendor No.", 'The draft of the agent''s e-document must be prepared without agent-driven line matching.');
    end;

    [Test]
    procedure AdditionalFieldsAreConsideredWhenCreatingPurchaseInvoice()
    var
        EDocPurchLineFieldSetup: Record "ED Purchase Line Field Setup";
        PurchaseLine: Record "Purchase Line";
        PurchaseInvoiceLine: Record "Purch. Inv. Line";
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        PurchaseHeader: Record "Purchase Header";
        EDocPurchLineField: Record "E-Document Line - Field";
        EDocPurchaseLine: Record "E-Document Purchase Line";
        Location: Record Location;
        EDocImport: Codeunit "E-Doc. Import";
    begin
        // [SCENARIO] Additional fields are configured for the e-document, and an incoming e-document is received. When creating a purchase invoice, the configured fields should be considered.
        Initialize(Enum::"Service Integration"::"Mock");
        EDocumentService."Read into Draft Impl." := "E-Doc. Read into Draft"::PEPPOL;
        EDocumentService.Modify();
        // [GIVEN] Additional fields are configured
        EDocPurchLineFieldSetup."Field No." := PurchaseInvoiceLine.FieldNo("Location Code");
        EDocPurchLineFieldSetup.Insert();
        EDocPurchLineFieldSetup."Field No." := PurchaseInvoiceLine.FieldNo("IC Partner Code");
        EDocPurchLineFieldSetup.Insert();
        // [GIVEN] An inbound e-document is received and a draft created
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-invoice-0.xml', TempEDocImportParams), 'The draft for the e-document should be created');

        // [WHEN] Storing custom values for the additional fields of the first line
        EDocPurchLineField."E-Document Entry No." := EDocument."Entry No";
        EDocPurchaseLine.SetRange("E-Document Entry No.", EDocument."Entry No");
        EDocPurchaseLine.FindFirst();
        EDocPurchLineField."Line No." := EDocPurchaseLine."Line No.";
        EDocPurchLineField."Field No." := PurchaseInvoiceLine.FieldNo("Location Code");
        Location.Code := 'TESTLOC';
        if Location.Insert() then;
        EDocPurchLineField."Code Value" := Location.Code;
        EDocPurchLineField.Insert();

        // [WHEN] Creating a purchase invoice from the draft
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Finish draft";
        Assert.IsTrue(EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParams), 'The e-document should be processed');

        // [THEN] The additional fields should be set on the purchase invoice line
        EDocument.Get(EDocument."Entry No");
        PurchaseHeader.Get(EDocument."Document Record ID");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.FindFirst();
        Assert.AreEqual(Location.Code, PurchaseLine."Location Code", 'The location code should be set on the purchase line.');
    end;

    [Test]
    procedure AdditionalFieldsShouldNotBeConsideredIfNotConfigured()
    var
        EDocPurchLineFieldSetup: Record "ED Purchase Line Field Setup";
        PurchaseLine: Record "Purchase Line";
        PurchaseInvoiceLine: Record "Purch. Inv. Line";
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        PurchaseHeader: Record "Purchase Header";
        EDocPurchLineField: Record "E-Document Line - Field";
        EDocPurchaseLine: Record "E-Document Purchase Line";
        Location: Record Location;
        EDocImport: Codeunit "E-Doc. Import";
    begin
        // [SCENARIO] Additional fields are configured for the e-document, but the general setup is not configured. When creating a purchase invoice, the configured fields should not be considered.
        Initialize(Enum::"Service Integration"::"Mock");
        EDocumentService."Read into Draft Impl." := "E-Doc. Read into Draft"::PEPPOL;
        EDocumentService.Modify();
        // [GIVEN] Additional fields are configured
        EDocPurchLineFieldSetup."Field No." := PurchaseInvoiceLine.FieldNo("Location Code");
        EDocPurchLineFieldSetup.Insert();
        EDocPurchLineFieldSetup."Field No." := PurchaseInvoiceLine.FieldNo("IC Partner Code");
        EDocPurchLineFieldSetup.Insert();
        // [GIVEN] An inbound e-document is received and a draft created
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-invoice-0.xml', TempEDocImportParams), 'The draft for the e-document should be created');

        // [GIVEN] Custom values for the additional fields of the first line are configured
        EDocPurchLineField."E-Document Entry No." := EDocument."Entry No";
        EDocPurchaseLine.SetRange("E-Document Entry No.", EDocument."Entry No");
        EDocPurchaseLine.FindFirst();
        EDocPurchLineField."Line No." := EDocPurchaseLine."Line No.";
        EDocPurchLineField."Field No." := PurchaseInvoiceLine.FieldNo("Location Code");
        Location.Code := 'TESTLOC';
        if Location.Insert() then;
        EDocPurchLineField."Code Value" := Location.Code;
        EDocPurchLineField.Insert();

        // [WHEN] Removing the general setup for the additional fields
        EDocPurchLineFieldSetup.DeleteAll();
        // [WHEN] Creating a purchase invoice from the draft
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Finish draft";
        Assert.IsTrue(EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParams), 'The e-document should be processed');

        // [THEN] The additional fields should not be set on the purchase invoice line
        EDocument.Get(EDocument."Entry No");
        PurchaseHeader.Get(EDocument."Document Record ID");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.FindFirst();
        Assert.AreNotEqual(Location.Code, PurchaseLine."Location Code", 'The location code should not be set on the purchase line.');
    end;

    [Test]
    procedure AdditionalFieldWithInvalidValueEnrichesErrorMessage()
    var
        EDocPurchLineFieldSetup: Record "ED Purchase Line Field Setup";
        PurchaseInvoiceLine: Record "Purch. Inv. Line";
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        PurchaseHeader: Record "Purchase Header";
        EDocPurchLineField: Record "E-Document Line - Field";
        EDocPurchaseLine: Record "E-Document Purchase Line";
        ErrorMessage: Record "Error Message";
        EDocImport: Codeunit "E-Doc. Import";
        EDocumentErrorHelper: Codeunit "E-Document Error Helper";
    begin
        // [SCENARIO] An additional field is configured with an invalid value that fails FieldRef.Validate.
        // The error message should contain the additional field name, ID, and value.
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] An additional field is configured for Location Code (Code[10])
        EDocPurchLineFieldSetup."Field No." := PurchaseInvoiceLine.FieldNo("Location Code");
        EDocPurchLineFieldSetup.Insert();

        // [GIVEN] An inbound e-document is received and a draft created
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-invoice-0.xml', TempEDocImportParams), 'The draft for the e-document should be created');

        // [GIVEN] A value that does not exist as a Location Code
        EDocPurchLineField."E-Document Entry No." := EDocument."Entry No";
        EDocPurchaseLine.SetRange("E-Document Entry No.", EDocument."Entry No");
        EDocPurchaseLine.FindFirst();
        EDocPurchLineField."Line No." := EDocPurchaseLine."Line No.";
        EDocPurchLineField."Field No." := PurchaseInvoiceLine.FieldNo("Location Code");
        EDocPurchLineField."Code Value" := 'INVALID';
        EDocPurchLineField.Insert();

        // [WHEN] Finalizing the draft
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Finish draft";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParams);

        // [THEN] The e-document should have an error
        EDocument.Get(EDocument."Entry No");
        Assert.IsTrue(EDocumentErrorHelper.HasErrors(EDocument), 'The e-document should have errors');

        // [THEN] The error message should reference the additional field name, ID, and value
        ErrorMessage.SetRange("Context Record ID", EDocument.RecordId());
        ErrorMessage.SetRange("Message Type", ErrorMessage."Message Type"::Error);
        ErrorMessage.FindFirst();
        Assert.ExpectedMessage('While applying additional field "Location Code"', ErrorMessage."Message");
        Assert.ExpectedMessage(Format(PurchaseInvoiceLine.FieldNo("Location Code")), ErrorMessage."Message");
        Assert.ExpectedMessage('INVALID', ErrorMessage."Message");

        // [THEN] No purchase invoice should have been created
        PurchaseHeader.SetRange("E-Document Link", EDocument.SystemId);
        Assert.RecordIsEmpty(PurchaseHeader);
    end;

    [Test]
    procedure AdditionalFieldValueExceedingFieldLengthEnrichesErrorMessage()
    var
        EDocPurchLineFieldSetup: Record "ED Purchase Line Field Setup";
        PurchaseInvoiceLine: Record "Purch. Inv. Line";
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        PurchaseHeader: Record "Purchase Header";
        EDocPurchLineField: Record "E-Document Line - Field";
        EDocPurchaseLine: Record "E-Document Purchase Line";
        ErrorMessage: Record "Error Message";
        EDocImport: Codeunit "E-Doc. Import";
        EDocumentErrorHelper: Codeunit "E-Document Error Helper";
        FieldValue: Code[2048];
    begin
        // [SCENARIO] An additional field is configured with a value that exceeds the target field's maximum length.
        // The error message should reference the additional field name, ID, and the overlong value.
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] An additional field is configured for Location Code (Code[10])
        EDocPurchLineFieldSetup."Field No." := PurchaseInvoiceLine.FieldNo("Location Code");
        EDocPurchLineFieldSetup.Insert();

        // [GIVEN] An inbound e-document is received and a draft created
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-invoice-0.xml', TempEDocImportParams), 'The draft for the e-document should be created');

        // [GIVEN] A value that exceeds the target field length (Code[10])
        FieldValue := 'LONGLOCCODE1'; // 12 characters, exceeds Code[10]
        EDocPurchLineField."E-Document Entry No." := EDocument."Entry No";
        EDocPurchaseLine.SetRange("E-Document Entry No.", EDocument."Entry No");
        EDocPurchaseLine.FindFirst();
        EDocPurchLineField."Line No." := EDocPurchaseLine."Line No.";
        EDocPurchLineField."Field No." := PurchaseInvoiceLine.FieldNo("Location Code");
        EDocPurchLineField."Code Value" := FieldValue;
        EDocPurchLineField.Insert();

        // [WHEN] Finalizing the draft
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Finish draft";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParams);

        // [THEN] The e-document should have an error
        EDocument.Get(EDocument."Entry No");
        Assert.IsTrue(EDocumentErrorHelper.HasErrors(EDocument), 'The e-document should have errors');

        // [THEN] The error message should reference the additional field name and value
        ErrorMessage.SetRange("Context Record ID", EDocument.RecordId());
        ErrorMessage.SetRange("Message Type", ErrorMessage."Message Type"::Error);
        ErrorMessage.FindFirst();
        Assert.ExpectedMessage('While applying additional field "Location Code"', ErrorMessage."Message");
        Assert.ExpectedMessage(FieldValue, ErrorMessage."Message");

        // [THEN] No purchase invoice should have been created
        PurchaseHeader.SetRange("E-Document Link", EDocument.SystemId);
        Assert.RecordIsEmpty(PurchaseHeader);
    end;

    [Test]
    procedure StandardFieldValidationFailureEnrichesErrorMessage()
    var
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        PurchaseHeader: Record "Purchase Header";
        ErrorMessage: Record "Error Message";
        EDocImport: Codeunit "E-Doc. Import";
        EDocumentErrorHelper: Codeunit "E-Document Error Helper";
    begin
        // [SCENARIO] A standard field validation fails during purchase invoice creation.
        // The error message should contain the field caption.
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] An inbound e-document is received and a draft created
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-invoice-0.xml', TempEDocImportParams), 'The draft for the e-document should be created');

        // [GIVEN] The draft has an invalid currency code
        EDocumentPurchaseHeader.GetFromEDocument(EDocument);
        EDocumentPurchaseHeader."Currency Code" := 'INVCURR';
        EDocumentPurchaseHeader.Modify();

        // [WHEN] Finalizing the draft
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Finish draft";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParams);

        // [THEN] The e-document should have an error
        EDocument.Get(EDocument."Entry No");
        Assert.IsTrue(EDocumentErrorHelper.HasErrors(EDocument), 'The e-document should have errors');

        // [THEN] The error message should reference the Currency Code field
        ErrorMessage.SetRange("Context Record ID", EDocument.RecordId());
        ErrorMessage.SetRange("Message Type", ErrorMessage."Message Type"::Error);
        ErrorMessage.FindFirst();
        Assert.ExpectedMessage('While validating field "Currency Code"', ErrorMessage."Message");

        // [THEN] No purchase invoice should have been created
        PurchaseHeader.SetRange("E-Document Link", EDocument.SystemId);
        Assert.RecordIsEmpty(PurchaseHeader);
    end;

    [Test]
    procedure SuccessfulImportWithAdditionalFieldsHasNoErrors()
    var
        EDocPurchLineFieldSetup: Record "ED Purchase Line Field Setup";
        PurchaseInvoiceLine: Record "Purch. Inv. Line";
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        PurchaseHeader: Record "Purchase Header";
        EDocPurchLineField: Record "E-Document Line - Field";
        EDocPurchaseLine: Record "E-Document Purchase Line";
        ErrorMessage: Record "Error Message";
        Location: Record Location;
        EDocImport: Codeunit "E-Doc. Import";
        EDocumentErrorHelper: Codeunit "E-Document Error Helper";
    begin
        // [SCENARIO] Additional fields are configured with valid values.
        // The import should succeed with no errors or warnings.
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] An additional field is configured for Location Code
        EDocPurchLineFieldSetup."Field No." := PurchaseInvoiceLine.FieldNo("Location Code");
        EDocPurchLineFieldSetup.Insert();

        // [GIVEN] A valid location exists
        Location.Code := 'VALIDLOC';
        if Location.Insert() then;

        // [GIVEN] An inbound e-document is received and a draft created
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-invoice-0.xml', TempEDocImportParams), 'The draft for the e-document should be created');

        // [GIVEN] The additional field has a valid value
        EDocPurchLineField."E-Document Entry No." := EDocument."Entry No";
        EDocPurchaseLine.SetRange("E-Document Entry No.", EDocument."Entry No");
        EDocPurchaseLine.FindFirst();
        EDocPurchLineField."Line No." := EDocPurchaseLine."Line No.";
        EDocPurchLineField."Field No." := PurchaseInvoiceLine.FieldNo("Location Code");
        EDocPurchLineField."Code Value" := 'VALIDLOC';
        EDocPurchLineField.Insert();

        // [WHEN] Finalizing the draft
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Finish draft";
        Assert.IsTrue(EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParams), 'The finalization should succeed');

        // [THEN] The e-document should have no errors
        EDocument.Get(EDocument."Entry No");
        Assert.IsFalse(EDocumentErrorHelper.HasErrors(EDocument), 'The e-document should not have errors');

        // [THEN] No error or warning messages should exist
        ErrorMessage.SetRange("Context Record ID", EDocument.RecordId());
        Assert.RecordIsEmpty(ErrorMessage);

        // [THEN] A purchase invoice should have been created
        PurchaseHeader.SetRange("E-Document Link", EDocument.SystemId);
        Assert.RecordIsNotEmpty(PurchaseHeader);
    end;

    [Test]
    procedure MultipleAdditionalFieldsFailureOnSecondHasCorrectContext()
    var
        EDocPurchLineFieldSetup: Record "ED Purchase Line Field Setup";
        PurchaseInvoiceLine: Record "Purch. Inv. Line";
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        PurchaseHeader: Record "Purchase Header";
        EDocPurchLineField: Record "E-Document Line - Field";
        EDocPurchaseLine: Record "E-Document Purchase Line";
        ErrorMessage: Record "Error Message";
        Location: Record Location;
        EDocImport: Codeunit "E-Doc. Import";
        EDocumentErrorHelper: Codeunit "E-Document Error Helper";
    begin
        // [SCENARIO] Two additional fields are configured. The first has a valid value, the second has an invalid value.
        // The error message should reference the second field, not the first.
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] Two additional fields configured: Location Code and Bin Code
        EDocPurchLineFieldSetup."Field No." := PurchaseInvoiceLine.FieldNo("Location Code");
        EDocPurchLineFieldSetup.Insert();
        Clear(EDocPurchLineFieldSetup);
        EDocPurchLineFieldSetup."Field No." := PurchaseInvoiceLine.FieldNo("Bin Code");
        EDocPurchLineFieldSetup.Insert();

        // [GIVEN] A valid location exists
        Location.Code := 'MULTILOC';
        if Location.Insert() then;

        // [GIVEN] An inbound e-document is received and a draft created
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-invoice-0.xml', TempEDocImportParams), 'The draft for the e-document should be created');

        // [GIVEN] First field (Location Code) has a valid value, second field (Bin Code) has an invalid value
        EDocPurchaseLine.SetRange("E-Document Entry No.", EDocument."Entry No");
        EDocPurchaseLine.FindFirst();

        EDocPurchLineField."E-Document Entry No." := EDocument."Entry No";
        EDocPurchLineField."Line No." := EDocPurchaseLine."Line No.";
        EDocPurchLineField."Field No." := PurchaseInvoiceLine.FieldNo("Location Code");
        EDocPurchLineField."Code Value" := 'MULTILOC';
        EDocPurchLineField.Insert();

        Clear(EDocPurchLineField);
        EDocPurchLineField."E-Document Entry No." := EDocument."Entry No";
        EDocPurchLineField."Line No." := EDocPurchaseLine."Line No.";
        EDocPurchLineField."Field No." := PurchaseInvoiceLine.FieldNo("Bin Code");
        EDocPurchLineField."Code Value" := 'INVALIDBIN';
        EDocPurchLineField.Insert();

        // [WHEN] Finalizing the draft
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Finish draft";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParams);

        // [THEN] The e-document should have an error
        EDocument.Get(EDocument."Entry No");
        Assert.IsTrue(EDocumentErrorHelper.HasErrors(EDocument), 'The e-document should have errors');

        // [THEN] The error message should reference the second field (Bin Code), not the first (Location Code)
        ErrorMessage.SetRange("Context Record ID", EDocument.RecordId());
        ErrorMessage.SetRange("Message Type", ErrorMessage."Message Type"::Error);
        ErrorMessage.FindFirst();
        Assert.ExpectedMessage('Bin Code', ErrorMessage."Message");
        Assert.ExpectedMessage('INVALIDBIN', ErrorMessage."Message");

        // [THEN] No purchase invoice should have been created
        PurchaseHeader.SetRange("E-Document Link", EDocument.SystemId);
        Assert.RecordIsEmpty(PurchaseHeader);
    end;

    [Test]
    procedure NoAdditionalFieldsStandardFieldFailureStillEnriched()
    var
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        PurchaseHeader: Record "Purchase Header";
        ErrorMessage: Record "Error Message";
        EDocImport: Codeunit "E-Doc. Import";
        EDocumentErrorHelper: Codeunit "E-Document Error Helper";
    begin
        // [SCENARIO] No additional fields are configured. A standard field validation fails.
        // The error message should still be enriched with the field context.
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] An inbound e-document is received and a draft created (no additional fields configured)
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-invoice-0.xml', TempEDocImportParams), 'The draft for the e-document should be created');

        // [GIVEN] The draft has an invalid currency code
        EDocumentPurchaseHeader.GetFromEDocument(EDocument);
        EDocumentPurchaseHeader."Currency Code" := 'BADCURR';
        EDocumentPurchaseHeader.Modify();

        // [WHEN] Finalizing the draft
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Finish draft";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParams);

        // [THEN] The e-document should have an error
        EDocument.Get(EDocument."Entry No");
        Assert.IsTrue(EDocumentErrorHelper.HasErrors(EDocument), 'The e-document should have errors');

        // [THEN] The error message should contain the Currency Code field context
        ErrorMessage.SetRange("Context Record ID", EDocument.RecordId());
        ErrorMessage.SetRange("Message Type", ErrorMessage."Message Type"::Error);
        ErrorMessage.FindFirst();
        Assert.ExpectedMessage('Currency Code', ErrorMessage."Message");

        // [THEN] No purchase invoice should have been created
        PurchaseHeader.SetRange("E-Document Link", EDocument.SystemId);
        Assert.RecordIsEmpty(PurchaseHeader);
    end;

    [Test]
    procedure PreparingPurchaseDraftFindsItemReference()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        Vendor2: Record Vendor;
        CompanyInformation: Record "Company Information";
        Item: Record Item;
        ItemReference: Record "Item Reference";
        EDocumentProcessing: Codeunit "E-Document Processing";
        EDocImport: Codeunit "E-Doc. Import";
    begin
        // [GIVEN] An E-Doc received with Product code as an existing Item Reference
        Initialize(Enum::"Service Integration"::"Mock");
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);

        CompanyInformation.GetRecordOnce();
        Vendor2."Country/Region Code" := CompanyInformation."Country/Region Code";
        Vendor2."No." := 'EDOC001';
        Vendor2."VAT Registration No." := 'XXXXXXX001';
        Vendor2.Insert();
        LibraryInventory.CreateItem(Item);
        ItemReference := CreateItemReference(Vendor2, Item);

        EDocumentPurchaseHeader."E-Document Entry No." := EDocument."Entry No";
        EDocumentPurchaseHeader."Vendor VAT Id" := Vendor2."VAT Registration No.";
        EDocumentPurchaseHeader.Insert();
        EDocumentPurchaseLine."E-Document Entry No." := EDocument."Entry No";
        EDocumentPurchaseLine."Product Code" := ItemReference."Reference No.";
        EDocumentPurchaseLine.Description := 'Test description';
        EDocumentPurchaseLine.Insert();

        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::"Ready for draft");
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Prepare draft";

        // [WHEN] Filling in the draft
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);

        EDocumentPurchaseLine.SetRecFilter();
        EDocumentPurchaseLine.FindFirst();

        EDocumentPurchaseHeader.SetRecFilter();
        EDocumentPurchaseHeader.FindFirst();

        // [THEN] The draft is populated with the information in the item reference
        Assert.AreEqual(Vendor2."No.", EDocumentPurchaseHeader."[BC] Vendor No.", 'The vendor should be found when the tax id is specified and it matches the one in BC.');
        Assert.AreEqual(Enum::"Purchase Line Type"::Item, EDocumentPurchaseLine."[BC] Purchase Line Type", 'The purchase line type should be set to Item.');
        Assert.AreEqual(Item."No.", EDocumentPurchaseLine."[BC] Purchase Type No.", 'The item configured in the item reference should be found.');

        Vendor2.SetRecFilter();
        if Vendor2.Delete() then;
        Item.SetRecFilter();
        if Item.Delete() then;
        ItemReference.SetRecFilter();
        if ItemReference.Delete() then;
    end;

    [Test]
    procedure ItemReferenceIsNotConsideredWhenOutsideOfDateValidity()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        Vendor2: Record Vendor;
        CompanyInformation: Record "Company Information";
        Item: Record Item;
        ItemReference: Record "Item Reference";
        EDocumentProcessing: Codeunit "E-Document Processing";
        EDocImport: Codeunit "E-Doc. Import";
    begin
        // [GIVEN] An E-Doc received with Product code as an existing Item Reference
        Initialize(Enum::"Service Integration"::"Mock");
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);

        CompanyInformation.GetRecordOnce();
        Vendor2."Country/Region Code" := CompanyInformation."Country/Region Code";
        Vendor2."No." := 'EDOC001';
        Vendor2."VAT Registration No." := 'XXXXXXX001';
        Vendor2.Insert();

        LibraryInventory.CreateItem(Item);

        ItemReference := CreateItemReference(Vendor2, Item);

        EDocumentPurchaseHeader."E-Document Entry No." := EDocument."Entry No";
        EDocumentPurchaseHeader."Vendor VAT Id" := Vendor2."VAT Registration No.";
        EDocumentPurchaseHeader.Insert();
        EDocumentPurchaseLine."E-Document Entry No." := EDocument."Entry No";
        EDocumentPurchaseLine."Product Code" := ItemReference."Reference No.";
        EDocumentPurchaseLine.Description := 'Test description';
        EDocumentPurchaseLine.Insert();

        // [GIVEN] The item reference is only valid in the future (not on the e-document's default posting date)
        ItemReference."Starting Date" := CalcDate('<+1D>', WorkDate());
        ItemReference.Modify();

        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::"Ready for draft");
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Prepare draft";

        // [WHEN] Filling in the draft
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);

        EDocumentPurchaseLine.SetRecFilter();
        EDocumentPurchaseLine.FindFirst();

        EDocumentPurchaseHeader.SetRecFilter();
        EDocumentPurchaseHeader.FindFirst();

        // [THEN] The line has no item match found
        Assert.AreEqual(Vendor2."No.", EDocumentPurchaseHeader."[BC] Vendor No.", 'The vendor should be found when the tax id is specified and it matches the one in BC.');
        Assert.AreNotEqual(Enum::"Purchase Line Type"::Item, EDocumentPurchaseLine."[BC] Purchase Line Type", 'The purchase line type should not be item (item reference doesn''t match).');

        Vendor2.SetRecFilter();
        if Vendor2.Delete() then;
        Item.SetRecFilter();
        if Item.Delete() then;
        ItemReference.SetRecFilter();
        if ItemReference.Delete() then;
    end;

    [Test]
    procedure FinishDraftCreditMemoCanBeUndone()
    var
        EDocument: Record "E-Document";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        PurchaseHeader: Record "Purchase Header";
        EDocLogRecord: Record "E-Document Log";
        EDocImport: Codeunit "E-Doc. Import";
        EDocumentLog: Codeunit "E-Document Log";
        EDocumentProcessing: Codeunit "E-Document Processing";
    begin
        // [SCENARIO] A credit memo created via FinishDraft can be reverted
        Initialize(Enum::"Service Integration"::"Mock");
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);
        EDocument."Document Type" := "E-Document Type"::"Purchase Credit Memo";
        EDocument.Modify();
        EDocumentService."Import Process" := "E-Document Import Process"::"Version 2.0";
        EDocumentService.Modify();

        EDocumentLog.SetBlob('Test', Enum::"E-Doc. File Format"::XML, 'Data');
        EDocumentLog.SetFields(EDocument, EDocumentService);
        EDocLogRecord := EDocumentLog.InsertLog(Enum::"E-Document Service Status"::Imported, Enum::"Import E-Doc. Proc. Status"::Readable);

        EDocument."Structured Data Entry No." := EDocLogRecord."E-Doc. Data Storage Entry No.";
        EDocument.Modify();

        // [GIVEN] A credit memo is created via FinishDraft
        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::"Draft Ready");
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Finish draft";
        TempEDocImportParameters."Processing Customizations" := "E-Doc. Proc. Customizations"::"Mock Create Purchase Invoice";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);

        PurchaseHeader.SetRange("E-Document Link", EDocument.SystemId);
        PurchaseHeader.FindFirst();
        Assert.AreEqual("Purchase Document Type"::"Credit Memo", PurchaseHeader."Document Type", 'The document type should be Credit Memo.');

        // [WHEN] Undo is performed
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Structure received data";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);

        // [THEN] The credit memo is removed
        Assert.RecordIsEmpty(PurchaseHeader);
    end;

    [Test]
    procedure FinishDraftInvoiceKeepsNetPricesForVendorWithPricesInclVAT()
    var
        EDocument: Record "E-Document";
        DraftVendor: Record Vendor;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 649811] Finishing an invoice draft keeps the draft's VAT-exclusive prices when the vendor uses prices including VAT
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A vendor with Prices Including VAT and a 10% VAT setup
        // [GIVEN] An invoice draft for that vendor with one line: quantity 1, unit price 100, sub total 100, VAT 10, total 110
        CreateNetPricedPurchaseDraft(EDocument, DraftVendor, "E-Document Type"::"Purchase Invoice", true);

        // [WHEN] The draft is finished
        FinishDraft(EDocument);

        // [THEN] The purchase invoice has direct unit cost 100, amount 100 and amount including VAT 110
        VerifyNetPricedPurchaseDocument(EDocument, "Purchase Document Type"::Invoice);
    end;

    [Test]
    procedure FinishDraftCreditMemoKeepsNetPricesForVendorWithPricesInclVAT()
    var
        EDocument: Record "E-Document";
        DraftVendor: Record Vendor;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 649811] Finishing a credit memo draft keeps the draft's VAT-exclusive prices when the vendor uses prices including VAT
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A vendor with Prices Including VAT and a 10% VAT setup
        // [GIVEN] A credit memo draft for that vendor with one line: quantity 1, unit price 100, sub total 100, VAT 10, total 110
        CreateNetPricedPurchaseDraft(EDocument, DraftVendor, "E-Document Type"::"Purchase Credit Memo", true);

        // [WHEN] The draft is finished
        FinishDraft(EDocument);

        // [THEN] The purchase credit memo has direct unit cost 100, amount 100 and amount including VAT 110
        VerifyNetPricedPurchaseDocument(EDocument, "Purchase Document Type"::"Credit Memo");
    end;

    [Test]
    procedure FinishDraftInvoiceKeepsNetPricesForVendorWithPricesExclVAT()
    var
        EDocument: Record "E-Document";
        DraftVendor: Record Vendor;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 649811] Finishing an invoice draft keeps the draft's VAT-exclusive prices when the vendor uses prices excluding VAT
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A vendor without Prices Including VAT and a 10% VAT setup
        // [GIVEN] An invoice draft for that vendor with one line: quantity 1, unit price 100, sub total 100, VAT 10, total 110
        CreateNetPricedPurchaseDraft(EDocument, DraftVendor, "E-Document Type"::"Purchase Invoice", false);

        // [WHEN] The draft is finished
        FinishDraft(EDocument);

        // [THEN] The purchase invoice has direct unit cost 100, amount 100 and amount including VAT 110
        VerifyNetPricedPurchaseDocument(EDocument, "Purchase Document Type"::Invoice);
    end;

    [Test]
    [HandlerFunctions('EditDimensionSetEntriesHandler')]
    procedure ManuallyAddedDimensionsOnDraftAreCarriedToPurchaseInvoice()
    var
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        EDocPurchaseLine: Record "E-Document Purchase Line";
        EDocPurchaseLineReread: Record "E-Document Purchase Line";
        DimensionValue: Record "Dimension Value";
        DimSetEntry: Record "Dimension Set Entry";
        LibraryDimension: Codeunit "Library - Dimension";
    begin
        // [SCENARIO] When the user edits dimensions on an e-document draft line via LookupDimensions,
        // the changes should be persisted to the database.
        Initialize(Enum::"Service Integration"::"Mock");
        EDocumentService."Read into Draft Impl." := "E-Doc. Read into Draft"::PEPPOL;
        EDocumentService.Modify();

        // [GIVEN] An inbound e-document is received and a draft is created
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-invoice-0.xml', TempEDocImportParams), 'The draft should be created');

        // [GIVEN] A dimension value to add via the Dimensions lookup
        LibraryDimension.CreateDimWithDimValue(DimensionValue);
        LibraryVariableStorage.Enqueue(DimensionValue."Dimension Code");
        LibraryVariableStorage.Enqueue(DimensionValue.Code);

        // [WHEN] LookupDimensions is called on the draft line (simulating the Dimensions page action)
        EDocPurchaseLine.SetRange("E-Document Entry No.", EDocument."Entry No");
        EDocPurchaseLine.FindFirst();
        EDocPurchaseLine.LookupDimensions(); // Opens modal handled by EditDimensionSetEntriesHandler

        // [THEN] The dimension should be persisted on the e-document purchase line when re-read from the database
        EDocPurchaseLineReread.Get(EDocPurchaseLine."E-Document Entry No.", EDocPurchaseLine."Line No.");

        DimSetEntry.SetRange("Dimension Set ID", EDocPurchaseLineReread."[BC] Dimension Set ID");
        DimSetEntry.SetRange("Dimension Code", DimensionValue."Dimension Code");
        DimSetEntry.SetRange("Dimension Value Code", DimensionValue.Code);
        Assert.RecordIsNotEmpty(DimSetEntry);
    end;

    [ModalPageHandler]
    procedure EditDimensionSetEntriesHandler(var EditDimensionSetEntries: TestPage "Edit Dimension Set Entries")
    var
        DimensionCode: Code[20];
        DimensionValueCode: Code[20];
    begin
        DimensionCode := CopyStr(LibraryVariableStorage.DequeueText(), 1, 20);
        DimensionValueCode := CopyStr(LibraryVariableStorage.DequeueText(), 1, 20);
        EditDimensionSetEntries.New();
        EditDimensionSetEntries."Dimension Code".SetValue(DimensionCode);
        EditDimensionSetEntries.DimensionValueCode.SetValue(DimensionValueCode);
        EditDimensionSetEntries.OK().Invoke();
    end;

    [Test]
    procedure ProcessingInboundCreditNoteCreatesCorrectDocumentType()
    var
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        EDocRecordLink: Record "E-Doc. Record Link";
    begin
        // [SCENARIO] A PEPPOL CreditNote processed through the full pipeline creates a Purchase Credit Memo with correct content
        Initialize(Enum::"Service Integration"::"Mock");
        EDocumentService."Read into Draft Impl." := "E-Doc. Read into Draft"::PEPPOL;
        EDocumentService.Modify();

        EDocRecordLink.DeleteAll();

        // [GIVEN] An inbound credit note e-document is received and fully processed
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Finish draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-creditnote-0.xml', TempEDocImportParams), 'The credit note e-document should be processed');

        // [THEN] The E-Document type is Purchase Credit Memo
        EDocument.Get(EDocument."Entry No");
        Assert.AreEqual("E-Document Type"::"Purchase Credit Memo", EDocument."Document Type", 'The document type should be Purchase Credit Memo.');

        // [THEN] A Purchase Credit Memo header is created with correct fields
        PurchaseHeader.Get(EDocument."Document Record ID");
        Assert.AreEqual("Purchase Document Type"::"Credit Memo", PurchaseHeader."Document Type", 'The purchase header document type should be Credit Memo.');
        Assert.AreEqual(EDocument.SystemId, PurchaseHeader."E-Document Link", 'The E-Document link should be set on the purchase header.');
        Assert.AreEqual('CN-5001', PurchaseHeader."Vendor Cr. Memo No.", 'The vendor credit memo number should match the CreditNote ID.');
        Assert.AreEqual(Vendor."No.", PurchaseHeader."Buy-from Vendor No.", 'The vendor should be resolved from the CreditNote.');
        Assert.AreEqual(2500, PurchaseHeader."Doc. Amount Incl. VAT", 'The document amount incl. VAT should match the CreditNote total.');
        Assert.AreEqual('5', PurchaseHeader."Vendor Order No.", 'The Vendor Order No. should match the OrderReference from the CreditNote.');

        // [THEN] The purchase credit memo has the correct number of lines
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        Assert.RecordCount(PurchaseLine, 1);

        // [THEN] Links are created between e-document and purchase records
        EDocRecordLink.SetRange("Target Table No.", Database::"Purchase Header");
        EDocRecordLink.SetRange("Target SystemId", PurchaseHeader.SystemId);
        Assert.RecordCount(EDocRecordLink, 1);
    end;

    [Test]
    procedure CreditNoteIsAppliedToOpenOriginalInvoice()
    var
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        PurchaseHeader: Record "Purchase Header";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        PostedInvoiceNo: Code[20];
    begin
        // [SCENARIO] A credit note that states the original invoice is applied to it
        Initialize(Enum::"Service Integration"::"Mock");
        EDocumentService."Read into Draft Impl." := "E-Doc. Read into Draft"::PEPPOL;
        EDocumentService.Modify();

        // [GIVEN] The vendor's invoice 103033 is really posted and still open
        PostedInvoiceNo := PostPurchaseInvoice(Vendor."No.", '103033', 'XYZ', 4000);

        // [WHEN] The PEPPOL credit note referencing invoice 103033 is processed to the draft
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-creditnote-0.xml', TempEDocImportParams), 'The credit note draft should be prepared');

        // [THEN] The draft already shows the invoice it will be applied to
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        Assert.AreEqual(PostedInvoiceNo, EDocumentPurchaseHeader."Applies-to Doc. No.", 'The draft must show the posted invoice to apply to.');

        // [WHEN] The draft is finalized
        FinishDraft(EDocument);

        // [THEN] The credit memo is applied to the posted invoice
        EDocument.Get(EDocument."Entry No");
        PurchaseHeader.Get(EDocument."Document Record ID");
        Assert.AreEqual(PurchaseHeader."Applies-to Doc. Type"::Invoice, PurchaseHeader."Applies-to Doc. Type", 'Applies-to Doc. Type must be Invoice.');
        Assert.AreEqual(PostedInvoiceNo, PurchaseHeader."Applies-to Doc. No.", 'Applies-to Doc. No. must be the posted invoice.');
    end;





    [Test]
    procedure PostedCreditMemoReducesRemainingAmountOfOriginalInvoice()
    var
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        PurchaseHeader: Record "Purchase Header";
        InvoiceLedgerEntry: Record "Vendor Ledger Entry";
        CreditMemoLedgerEntry: Record "Vendor Ledger Entry";
        PostedInvoiceNo: Code[20];
        PostedCreditMemoNo: Code[20];
        RemainingBeforeCredit: Decimal;
    begin
        // [SCENARIO] Posting the created credit memo applies it in the vendor ledger and reduces the invoice's remaining amount
        Initialize(Enum::"Service Integration"::"Mock");
        EDocumentService."Read into Draft Impl." := "E-Doc. Read into Draft"::PEPPOL;
        EDocumentService.Modify();

        // [GIVEN] The vendor's invoice 103033 is posted for real and is open
        PostedInvoiceNo := PostPurchaseInvoice(Vendor."No.", '103033', 'XYZ', 4000);
        GetVendorLedgerEntry(InvoiceLedgerEntry, PostedInvoiceNo, InvoiceLedgerEntry."Document Type"::Invoice);
        RemainingBeforeCredit := Abs(InvoiceLedgerEntry."Remaining Amount");
        Assert.IsTrue(InvoiceLedgerEntry.Open, 'The posted invoice must be open before the credit memo is posted.');
        Assert.AreNotEqual(0, RemainingBeforeCredit, 'The posted invoice must have a remaining amount.');

        // [WHEN] The credit note that states invoice 103033 is processed and finalized
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-creditnote-0.xml', TempEDocImportParams), 'The credit note draft should be prepared');
        FinishDraft(EDocument);

        EDocument.Get(EDocument."Entry No");
        PurchaseHeader.Get(EDocument."Document Record ID");
        Assert.AreEqual(PostedInvoiceNo, PurchaseHeader."Applies-to Doc. No.", 'The credit memo must be applied to the posted invoice.');

        // [GIVEN] The credit memo meets the posting requirements of the test company
        PrepareCreditMemoForPosting(PurchaseHeader);

        // [WHEN] The credit memo is posted
        PostedCreditMemoNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [THEN] The credit memo is applied, so it does not stay open
        GetVendorLedgerEntry(CreditMemoLedgerEntry, PostedCreditMemoNo, CreditMemoLedgerEntry."Document Type"::"Credit Memo");
        Assert.IsFalse(CreditMemoLedgerEntry.Open, 'The posted credit memo must be applied, not left open.');

        // [THEN] The invoice's remaining amount is reduced by the credit memo
        GetVendorLedgerEntry(InvoiceLedgerEntry, PostedInvoiceNo, InvoiceLedgerEntry."Document Type"::Invoice);
        Assert.AreEqual(
            RemainingBeforeCredit - Abs(CreditMemoLedgerEntry.Amount), Abs(InvoiceLedgerEntry."Remaining Amount"),
            'The invoice remaining amount must be reduced by the amount of the credit memo.');
    end;

    [Test]
    procedure UnappliedCreditMemoIsNotAppliedToOldestInvoiceOnPosting()
    var
        EDocument: Record "E-Document";
        PurchaseHeader: Record "Purchase Header";
        InvoiceLedgerEntry: Record "Vendor Ledger Entry";
        CreditMemoLedgerEntry: Record "Vendor Ledger Entry";
        UnrelatedInvoiceNo: Code[20];
        PostedCreditMemoNo: Code[20];
        RemainingBeforeCredit: Decimal;
    begin
        // [SCENARIO] A credit memo that is not applied to an invoice stays open when posted, even though the vendor's method is Apply to Oldest
        Initialize(Enum::"Service Integration"::"Mock");
        EDocumentService."Read into Draft Impl." := "E-Doc. Read into Draft"::PEPPOL;
        EDocumentService.Modify();

        // [GIVEN] The vendor applies credits to the oldest open invoices
        Vendor."Application Method" := Vendor."Application Method"::"Apply to Oldest";
        Vendor.Modify();

        // [GIVEN] An unrelated invoice 555001 of the vendor is posted and open; invoice 103033, which the credit note states, is not posted
        UnrelatedInvoiceNo := PostPurchaseInvoice(Vendor."No.", '555001', 'XYZ', 4000);
        GetVendorLedgerEntry(InvoiceLedgerEntry, UnrelatedInvoiceNo, InvoiceLedgerEntry."Document Type"::Invoice);
        RemainingBeforeCredit := InvoiceLedgerEntry."Remaining Amount";

        // [WHEN] The credit note is processed and finalized
        PrepareCreditNoteDraft(EDocument);
        FinishDraft(EDocument);

        // [THEN] The credit memo is not applied to an invoice, and its Applies-to ID keeps posting from choosing invoices itself
        PurchaseHeader.Get(EDocument."Document Record ID");
        Assert.AreEqual('', PurchaseHeader."Applies-to Doc. No.", 'The credit memo must not be applied to an invoice.');
        Assert.AreEqual(PurchaseHeader."No.", PurchaseHeader."Applies-to ID", 'Applies-to ID must keep posting from applying the credit memo to the oldest open invoices.');

        // [GIVEN] Without that, Apply to Oldest would pick the unrelated invoice: same vendor and currency, posted no later than the credit memo
        Assert.IsTrue(InvoiceLedgerEntry."Posting Date" <= PurchaseHeader."Posting Date", 'The unrelated invoice must be old enough for Apply to Oldest to pick it.');

        // [GIVEN] The credit memo meets the posting requirements of the test company
        PrepareCreditMemoForPosting(PurchaseHeader);

        // [WHEN] The credit memo is posted
        PostedCreditMemoNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [THEN] The credit memo stays open, without a leftover Applies-to ID
        GetVendorLedgerEntry(CreditMemoLedgerEntry, PostedCreditMemoNo, CreditMemoLedgerEntry."Document Type"::"Credit Memo");
        Assert.IsTrue(CreditMemoLedgerEntry.Open, 'The posted credit memo must stay open.');
        Assert.AreEqual('', CreditMemoLedgerEntry."Applies-to ID", 'The posted credit memo must not keep an Applies-to ID.');

        // [THEN] The unrelated invoice keeps its remaining amount
        GetVendorLedgerEntry(InvoiceLedgerEntry, UnrelatedInvoiceNo, InvoiceLedgerEntry."Document Type"::Invoice);
        Assert.AreEqual(RemainingBeforeCredit, InvoiceLedgerEntry."Remaining Amount", 'The unrelated invoice must not be reduced by the credit memo.');

        Vendor."Application Method" := Vendor."Application Method"::Manual;
        Vendor.Modify();
    end;

    [Test]
    procedure CreditNoteIsNotAppliedWhenOriginalInvoiceIsClosed()
    var
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        PurchaseHeader: Record "Purchase Header";
    begin
        // [SCENARIO] A credit note for an invoice that is already paid is created without being applied
        Initialize(Enum::"Service Integration"::"Mock");
        EDocumentService."Read into Draft Impl." := "E-Doc. Read into Draft"::PEPPOL;
        EDocumentService.Modify();

        // [GIVEN] The vendor's invoice 103033 is posted and already closed
        CreateVendorInvoiceEntry(Vendor."No.", 'PI-CN-2', '103033', 'XYZ', false);

        // [WHEN] The PEPPOL credit note is fully processed
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Finish draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-creditnote-0.xml', TempEDocImportParams), 'The credit note should be processed');

        // [THEN] The credit memo is created and not applied
        EDocument.Get(EDocument."Entry No");
        PurchaseHeader.Get(EDocument."Document Record ID");
        Assert.AreEqual("Purchase Document Type"::"Credit Memo", PurchaseHeader."Document Type", 'A credit memo must be created.');
        Assert.AreEqual('', PurchaseHeader."Applies-to Doc. No.", 'A closed invoice must not be applied to.');
    end;

    [Test]
    procedure CreditNoteWithClosedInvoiceOnDraftCannotBeFinalized()
    var
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        PurchaseHeader: Record "Purchase Header";
    begin
        // [SCENARIO] An invoice set on the draft that is no longer open blocks finalization with a clear reason
        Initialize(Enum::"Service Integration"::"Mock");
        EDocumentService."Read into Draft Impl." := "E-Doc. Read into Draft"::PEPPOL;
        EDocumentService.Modify();

        // [GIVEN] The credit memo draft is applied to open invoice PI-CN-3
        CreateVendorInvoiceEntry(Vendor."No.", 'PI-CN-3', '103033', 'XYZ', true);
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-creditnote-0.xml', TempEDocImportParams), 'The credit note draft should be prepared');
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        Assert.AreEqual('PI-CN-3', EDocumentPurchaseHeader."Applies-to Doc. No.", 'The draft must show the posted invoice to apply to.');

        // [GIVEN] The invoice is paid before the draft is finalized
        VendorLedgerEntry.SetRange("Document No.", 'PI-CN-3');
        VendorLedgerEntry.ModifyAll(Open, false);

        // [WHEN] The draft is finalized
        FinishDraft(EDocument);

        // [THEN] The e-document is not processed, no credit memo is left behind and the error names the invoice
        EDocument.CalcFields("Import Processing Status");
        Assert.AreNotEqual(Enum::"Import E-Doc. Proc. Status"::Processed, EDocument."Import Processing Status", 'A credit memo must not be applied to an invoice that is no longer open.');
        Assert.IsTrue(HasErrorContaining(EDocument, 'PI-CN-3'), 'The error must name the invoice that cannot be applied to.');
        PurchaseHeader.SetRange("E-Document Link", EDocument.SystemId);
        Assert.RecordIsEmpty(PurchaseHeader);
    end;

    [Test]
    procedure CreditNoteNotAppliedOnDraftStaysNotAppliedWhenInvoiceIsPostedLater()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        PurchaseHeader: Record "Purchase Header";
    begin
        // [SCENARIO] Finalizing creates exactly what was reviewed: a draft without an invoice to apply to is not applied, even if the invoice is posted in between
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A credit memo draft whose invoice 103033 is not posted yet
        PrepareCreditNoteDraft(EDocument);
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        Assert.AreEqual('', EDocumentPurchaseHeader."Applies-to Doc. No.", 'An invoice that is not posted must not be applied to.');

        // [GIVEN] The invoice is posted after the draft was reviewed
        CreateVendorInvoiceEntry(Vendor."No.", 'PI-CN-10', '103033', 'XYZ', true);

        // [WHEN] The draft is finalized
        FinishDraft(EDocument);

        // [THEN] The credit memo is created without applying it
        EDocument.Get(EDocument."Entry No");
        PurchaseHeader.Get(EDocument."Document Record ID");
        Assert.AreEqual('', PurchaseHeader."Applies-to Doc. No.", 'The credit memo must not be applied to an invoice the reviewed draft did not show.');
    end;

    [Test]
    procedure CreditNoteIsAppliedToTheInvoiceTheUserSelected()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        PurchaseHeader: Record "Purchase Header";
        EDocPrepareCrMemoDraft: Codeunit "EDoc Prepare Cr. Memo Draft";
    begin
        // [SCENARIO] The user can replace the suggested invoice with another open invoice of the vendor, and the credit memo is applied to that one
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] Two open invoices; the draft suggests PI-CN-11 because the credit note states 103033
        CreateVendorInvoiceEntry(Vendor."No.", 'PI-CN-11', '103033', 'XYZ', true);
        CreateVendorInvoiceEntry(Vendor."No.", 'PI-CN-12', '103099', 'XYZ', true);
        PrepareCreditNoteDraft(EDocument);
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        Assert.AreEqual('PI-CN-11', EDocumentPurchaseHeader."Applies-to Doc. No.", 'The draft must suggest the stated invoice.');

        // [WHEN] The user selects PI-CN-12 and the draft is finalized
        EDocumentPurchaseHeader."Applies-to Doc. No." := 'PI-CN-12';
        EDocPrepareCrMemoDraft.ValidateInvoiceToApplyTo(EDocumentPurchaseHeader);
        EDocumentPurchaseHeader.Modify();
        FinishDraft(EDocument);

        // [THEN] The credit memo is applied to the selected invoice
        PurchaseHeader.Get(EDocument."Document Record ID");
        Assert.AreEqual('PI-CN-12', PurchaseHeader."Applies-to Doc. No.", 'The credit memo must be applied to the invoice the user selected.');
    end;

    [Test]
    procedure SelectingAnInvoiceThatIsNotOpenIsRejected()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        EDocPrepareCrMemoDraft: Codeunit "EDoc Prepare Cr. Memo Draft";
    begin
        // [SCENARIO] The user cannot select an invoice that is closed or belongs to another vendor
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A credit memo draft and a closed invoice PI-CN-15 of the vendor
        CreateVendorInvoiceEntry(Vendor."No.", 'PI-CN-15', '103099', 'XYZ', false);
        PrepareCreditNoteDraft(EDocument);
        EDocumentPurchaseHeader.Get(EDocument."Entry No");

        // [WHEN] The user selects the closed invoice
        EDocumentPurchaseHeader."Applies-to Doc. No." := 'PI-CN-15';
        asserterror EDocPrepareCrMemoDraft.ValidateInvoiceToApplyTo(EDocumentPurchaseHeader);

        // [THEN] It is rejected with the reason
        Assert.ExpectedError('is not an open invoice');
    end;


    local procedure FinishDraft(var EDocument: Record "E-Document")
    var
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        EDocImport: Codeunit "E-Doc. Import";
    begin
        EDocument.Get(EDocument."Entry No");
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Finish draft";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParams);
        EDocument.Get(EDocument."Entry No");
    end;

    local procedure CreateVendorInvoiceEntry(VendorNo: Code[20]; DocumentNo: Code[20]; ExternalDocumentNo: Code[35]; CurrencyCode: Code[10]; IsOpen: Boolean)
    begin
        CreateVendorInvoiceEntry(VendorNo, DocumentNo, ExternalDocumentNo, CurrencyCode, IsOpen, 2500);
    end;

    local procedure PostPurchaseInvoice(VendorNo: Code[20]; VendorInvoiceNo: Code[35]; CurrencyCode: Code[10]; DirectUnitCost: Decimal): Code[20]
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Item: Record Item;
    begin
        LibraryEDoc.GetGenericItem(Item);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, Enum::"Purchase Document Type"::Invoice, VendorNo);
        PurchaseHeader.Validate("Currency Code", CurrencyCode);
        PurchaseHeader.Validate("Vendor Invoice No.", VendorInvoiceNo);
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", 1);
        PurchaseLine.Validate("Direct Unit Cost", DirectUnitCost);
        PurchaseLine.Modify(true);
        exit(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
    end;

    local procedure PrepareCreditMemoForPosting(var PurchaseHeader: Record "Purchase Header")
    var
        ReasonCode: Record "Reason Code";
    begin
        // Posting checks the document totals against the lines, and the fixture prints a VAT rate the test company does not use.
        // Some localizations, such as AU with GST adjustments mandatory, also require a reason code on credit memos.
        PurchaseHeader.CalcFields(Amount, "Amount Including VAT");
        PurchaseHeader."Doc. Amount Incl. VAT" := PurchaseHeader."Amount Including VAT";
        PurchaseHeader."Doc. Amount VAT" := PurchaseHeader."Amount Including VAT" - PurchaseHeader.Amount;
        LibraryERM.CreateReasonCode(ReasonCode);
        PurchaseHeader.Validate("Reason Code", ReasonCode.Code);
        PurchaseHeader.Modify();
    end;

    local procedure GetVendorLedgerEntry(var VendorLedgerEntry: Record "Vendor Ledger Entry"; DocumentNo: Code[20]; DocumentType: Enum "Gen. Journal Document Type")
    var
        NoLedgerEntryErr: Label 'A vendor ledger entry for %1 must exist.', Comment = '%1 = document number';
    begin
        VendorLedgerEntry.Reset();
        VendorLedgerEntry.SetRange("Document No.", DocumentNo);
        VendorLedgerEntry.SetRange("Document Type", DocumentType);
        Assert.IsTrue(VendorLedgerEntry.FindLast(), StrSubstNo(NoLedgerEntryErr, DocumentNo));
        VendorLedgerEntry.CalcFields("Remaining Amount", Amount);
    end;

    local procedure CreateVendorInvoiceEntry(VendorNo: Code[20]; DocumentNo: Code[20]; ExternalDocumentNo: Code[35]; CurrencyCode: Code[10]; IsOpen: Boolean; RemainingAmount: Decimal)
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
        EntryNo: Integer;
        DetailedEntryNo: Integer;
    begin
        // The normal posted-invoice path uses real posting - see PostPurchaseInvoice, used by
        // CreditNoteIsAppliedToOpenOriginalInvoice and PostedCreditMemoReducesRemainingAmountOfOriginalInvoice.
        // This helper exists only for ledger states that posting cannot produce on demand:
        //   - two open invoices sharing one vendor invoice number (posting rejects the duplicate),
        //   - a chosen posted Document No., needed when the reference must match ours and not the vendor's,
        //   - a closed invoice, or one with a specific remaining amount, without posting a payment as well.
        if VendorLedgerEntry.FindLast() then
            EntryNo := VendorLedgerEntry."Entry No.";
        VendorLedgerEntry.Init();
        VendorLedgerEntry."Entry No." := EntryNo + 1;
        VendorLedgerEntry."Vendor No." := VendorNo;
        VendorLedgerEntry."Document Type" := VendorLedgerEntry."Document Type"::Invoice;
        VendorLedgerEntry."Document No." := DocumentNo;
        VendorLedgerEntry."External Document No." := ExternalDocumentNo;
        VendorLedgerEntry."Currency Code" := CurrencyCode;
        VendorLedgerEntry.Open := IsOpen;
        VendorLedgerEntry.Insert();

        DetailedVendorLedgEntry.SetRange("Vendor Ledger Entry No.", VendorLedgerEntry."Entry No.");
        DetailedVendorLedgEntry.DeleteAll();
        DetailedVendorLedgEntry.Reset();
        if DetailedVendorLedgEntry.FindLast() then
            DetailedEntryNo := DetailedVendorLedgEntry."Entry No.";
        DetailedVendorLedgEntry.Init();
        DetailedVendorLedgEntry."Entry No." := DetailedEntryNo + 1;
        DetailedVendorLedgEntry."Vendor Ledger Entry No." := VendorLedgerEntry."Entry No.";
        DetailedVendorLedgEntry."Entry Type" := DetailedVendorLedgEntry."Entry Type"::"Initial Entry";
        DetailedVendorLedgEntry."Vendor No." := VendorNo;
        DetailedVendorLedgEntry."Document Type" := DetailedVendorLedgEntry."Document Type"::Invoice;
        DetailedVendorLedgEntry."Document No." := DocumentNo;
        DetailedVendorLedgEntry."Currency Code" := CurrencyCode;
        DetailedVendorLedgEntry.Amount := -RemainingAmount;
        DetailedVendorLedgEntry.Insert();
    end;

    local procedure PrepareCreditNoteDraft(var EDocument: Record "E-Document")
    var
        TempEDocImportParams: Record "E-Doc. Import Parameters";
    begin
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-creditnote-0.xml', TempEDocImportParams), 'The credit note draft should be prepared');
    end;

    local procedure ReadPEPPOLInvoiceIntoDraft(var EDocument: Record "E-Document")
    var
        TempEDocImportParams: Record "E-Doc. Import Parameters";
    begin
        Clear(EDocument);
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Read into Draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-invoice-0.xml', TempEDocImportParams), 'The invoice should be read into a draft');
        EDocument.Get(EDocument."Entry No");
    end;

    local procedure RunPrepareDraft(var EDocument: Record "E-Document")
    var
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        EDocImport: Codeunit "E-Doc. Import";
    begin
        EDocument.Get(EDocument."Entry No");
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Prepare draft";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParams);
        EDocument.Get(EDocument."Entry No");
    end;

    local procedure HasWarningContaining(EDocument: Record "E-Document"; ExpectedText: Text): Boolean
    var
        ErrorMessage: Record "Error Message";
    begin
        ErrorMessage.SetRange("Message Type", ErrorMessage."Message Type"::Warning);
        exit(HasMessageContaining(EDocument, ErrorMessage, ExpectedText));
    end;

    local procedure HasErrorContaining(EDocument: Record "E-Document"; ExpectedText: Text): Boolean
    var
        ErrorMessage: Record "Error Message";
    begin
        ErrorMessage.SetRange("Message Type", ErrorMessage."Message Type"::Error);
        exit(HasMessageContaining(EDocument, ErrorMessage, ExpectedText));
    end;

    local procedure HasMessageContaining(EDocument: Record "E-Document"; var ErrorMessage: Record "Error Message"; ExpectedText: Text): Boolean
    begin
        ErrorMessage.SetRange("Context Record ID", EDocument.RecordId());
        ErrorMessage.SetFilter("Message", '@*' + ExpectedText + '*');
        exit(not ErrorMessage.IsEmpty());
    end;

    [Test]
    procedure CreditNoteReferringToSeveralInvoicesIsNotAppliedWithWarning()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        EDocPrepareCrMemoDraft: Codeunit "EDoc Prepare Cr. Memo Draft";
    begin
        // [SCENARIO] A credit note that refers to several invoices is not applied, and the draft asks the user to select the invoice
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A credit memo draft for open invoice PI-CN-14 (vendor invoice 103033), read from a credit note that states several invoices
        CreateVendorInvoiceEntry(Vendor."No.", 'PI-CN-14', '103033', 'XYZ', true);
        PrepareCreditNoteDraft(EDocument);
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        EDocumentPurchaseHeader."Several Invoices Referenced" := true;
        EDocumentPurchaseHeader.Modify();

        // [WHEN] The invoice to apply to is derived again
        EDocPrepareCrMemoDraft.RefreshInvoiceToApplyTo(EDocument);

        // [THEN] No invoice is selected, and the draft warns that several invoices match
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        Assert.AreEqual('', EDocumentPurchaseHeader."Applies-to Doc. No.", 'No invoice must be selected when the credit note refers to several invoices.');
        Assert.AreEqual(1, EDocPrepareCrMemoDraft.GetInvoiceWarnings(EDocument).Count(), 'The draft must have one warning.');
        Assert.IsTrue(HasWarningContaining(EDocument, 'Multiple invoices match'), 'The warning must say that several invoices match.');

        // [WHEN] The user selects invoice PI-CN-14
        EDocumentPurchaseHeader."Applies-to Doc. No." := 'PI-CN-14';
        EDocumentPurchaseHeader.Modify();
        EDocPrepareCrMemoDraft.RefreshWarningsForSelectedInvoice(EDocument);

        // [THEN] The warning about several invoices is removed
        Assert.IsFalse(HasWarningContaining(EDocument, 'Multiple invoices match'), 'The warning must be removed once an invoice is selected.');
    end;


    [Test]
    procedure CreditNoteIsNotAppliedWhenReferenceMatchesTwoInvoicesThroughDifferentNumbers()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
    begin
        // [SCENARIO] A reference that is one invoice's posted number and another invoice's vendor number is ambiguous and is not applied
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] Open invoice 103033 (posted number) and open invoice PI-CN-13 whose vendor invoice number is 103033
        CreateVendorInvoiceEntry(Vendor."No.", '103033', 'V-OTHER', 'XYZ', true);
        CreateVendorInvoiceEntry(Vendor."No.", 'PI-CN-13', '103033', 'XYZ', true);

        // [WHEN] The credit note referencing 103033 is processed to the draft
        PrepareCreditNoteDraft(EDocument);

        // [THEN] Nothing is applied and the user is told the reference is ambiguous
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        Assert.AreEqual('', EDocumentPurchaseHeader."Applies-to Doc. No.", 'An ambiguous reference must not be applied to.');
        Assert.IsTrue(HasWarningContaining(EDocument, 'Multiple invoices match'), 'The warning must say the reference is ambiguous.');
    end;

    [Test]
    procedure CreditNoteReferenceChangedOnDraftRefreshesInvoiceAndWarnings()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        EDocPrepareCrMemoDraft: Codeunit "EDoc Prepare Cr. Memo Draft";
    begin
        // [SCENARIO] Changing Applies-to Vendor Inv. No. on the draft re-derives the invoice and replaces its warnings
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A credit memo draft applied to open invoice PI-CN-8, and invoice PI-CN-9 (vendor invoice 103099) with only 1000 left
        CreateVendorInvoiceEntry(Vendor."No.", 'PI-CN-8', '103033', 'XYZ', true);
        CreateVendorInvoiceEntry(Vendor."No.", 'PI-CN-9', '103099', 'XYZ', true, 1000);
        PrepareCreditNoteDraft(EDocument);

        // [WHEN] The user changes Applies-to Vendor Inv. No. to 103099
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        EDocumentPurchaseHeader."Vendor Invoice No." := '103099';
        EDocumentPurchaseHeader.Modify();
        EDocPrepareCrMemoDraft.RefreshInvoiceToApplyTo(EDocument);

        // [THEN] The draft applies to PI-CN-9 and warns that the credit memo exceeds the remaining amount
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        Assert.AreEqual('PI-CN-9', EDocumentPurchaseHeader."Applies-to Doc. No.", 'The draft must apply to the invoice the user entered.');
        Assert.IsTrue(HasWarningContaining(EDocument, 'exceeds the remaining amount'), 'A warning about the remaining amount must be shown.');

        // [WHEN] The user changes it back to 103033
        EDocumentPurchaseHeader."Vendor Invoice No." := '103033';
        EDocumentPurchaseHeader.Modify();
        EDocPrepareCrMemoDraft.RefreshInvoiceToApplyTo(EDocument);

        // [THEN] The draft applies to PI-CN-8 and the warning about PI-CN-9 is gone
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        Assert.AreEqual('PI-CN-8', EDocumentPurchaseHeader."Applies-to Doc. No.", 'The draft must apply to the invoice the user entered.');
        Assert.IsFalse(HasWarningContaining(EDocument, 'exceeds the remaining amount'), 'The warning about the previous invoice must be removed.');
    end;

    [Test]
    procedure CreditNoteDraftDropsInvoiceOfPreviousVendor()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        OtherVendor: Record Vendor;
    begin
        // [SCENARIO] When the vendor on a credit memo draft changes, the invoice of the previous vendor is no longer applied to
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A credit memo draft applied to open invoice PI-CN-4 of the vendor
        CreateVendorInvoiceEntry(Vendor."No.", 'PI-CN-4', '103033', 'XYZ', true);
        PrepareCreditNoteDraft(EDocument);
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        Assert.AreEqual('PI-CN-4', EDocumentPurchaseHeader."Applies-to Doc. No.", 'The draft must show the posted invoice to apply to.');

        // [WHEN] The user assigns another vendor, which prepares the draft again
        LibraryPurchase.CreateVendor(OtherVendor);
        EDocumentPurchaseHeader."[BC] Vendor No." := OtherVendor."No.";
        EDocumentPurchaseHeader.Modify();
        RunPrepareDraft(EDocument);

        // [THEN] The invoice of the previous vendor is cleared and the user is told why
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        Assert.AreEqual('', EDocumentPurchaseHeader."Applies-to Doc. No.", 'The invoice of another vendor must not be applied to.');
        Assert.IsTrue(HasWarningContaining(EDocument, '103033'), 'A warning must explain that invoice 103033 was not found for the new vendor.');
    end;

    [Test]
    procedure CreditNoteDraftWarnsWhenInvoiceRemainingIsLessThanCredit()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
    begin
        // [SCENARIO] A credit note larger than what is left on the invoice is still applied, with a warning that it won't be fully applied
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] Invoice PI-CN-5 has 1000 left, and the credit note credits 2500
        CreateVendorInvoiceEntry(Vendor."No.", 'PI-CN-5', '103033', 'XYZ', true, 1000);

        // [WHEN] The credit note is processed to the draft
        PrepareCreditNoteDraft(EDocument);

        // [THEN] The draft applies to the invoice and warns that the credit memo exceeds the remaining amount
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        Assert.AreEqual('PI-CN-5', EDocumentPurchaseHeader."Applies-to Doc. No.", 'The draft must show the posted invoice to apply to.');
        Assert.IsTrue(HasWarningContaining(EDocument, 'exceeds the remaining amount'), 'A warning about the remaining amount must be shown.');
    end;

    [Test]
    procedure CreditNoteDraftWarnsWhenAnotherCreditMemoAppliesToInvoice()
    var
        EDocument: Record "E-Document";
        PurchaseHeader: Record "Purchase Header";
    begin
        // [SCENARIO] The user is warned when an unposted credit memo already applies to the same invoice
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] Open invoice PI-CN-6 and an unposted credit memo already applied to it
        CreateVendorInvoiceEntry(Vendor."No.", 'PI-CN-6', '103033', 'XYZ', true);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::"Credit Memo", Vendor."No.");
        PurchaseHeader."Applies-to Doc. Type" := PurchaseHeader."Applies-to Doc. Type"::Invoice;
        PurchaseHeader."Applies-to Doc. No." := 'PI-CN-6';
        PurchaseHeader.Modify();

        // [WHEN] The credit note is processed to the draft
        PrepareCreditNoteDraft(EDocument);

        // [THEN] The draft warns about the other credit memo
        Assert.IsTrue(HasWarningContaining(EDocument, PurchaseHeader."No."), 'A warning must name the unposted credit memo that already applies to the invoice.');
    end;

    [Test]
    procedure CreditNoteNotAppliedWarningExplainsApplyToOldest()
    var
        EDocument: Record "E-Document";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
    begin
        // [SCENARIO] When the stated invoice is not found, the warning says the credit memo is not applied, even though the vendor's method is Apply to Oldest
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] The vendor applies payments and credits to the oldest open invoices, and invoice 103033 is not posted
        Vendor."Application Method" := Vendor."Application Method"::"Apply to Oldest";
        Vendor.Modify();

        // [WHEN] The credit note is processed to the draft
        PrepareCreditNoteDraft(EDocument);

        // [THEN] Nothing is applied and the warning explains that Apply to Oldest is not used either
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        Assert.AreEqual('', EDocumentPurchaseHeader."Applies-to Doc. No.", 'An invoice that is not posted must not be applied to.');
        Assert.IsTrue(HasWarningContaining(EDocument, 'even though the vendor'), 'The warning must explain that the credit memo is not applied to the oldest open invoices either.');
        Assert.IsTrue(HasWarningContaining(EDocument, 'Apply to Oldest'), 'The warning must name the vendor''s application method.');

        Vendor."Application Method" := Vendor."Application Method"::Manual;
        Vendor.Modify();
    end;

    [Test]
    procedure CreditNoteWithoutVendorSuggestsVendorOfReferencedInvoice()
    var
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        EDocumentProcessing: Codeunit "E-Document Processing";
    begin
        // [SCENARIO] When the vendor of a credit note cannot be identified, the vendor of the referenced invoice is suggested, never assigned
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] The vendor's invoice 103033 is posted
        CreateVendorInvoiceEntry(Vendor."No.", 'PI-CN-7', '103033', 'XYZ', true);

        // [GIVEN] A credit note read into a draft without any vendor information
        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Read into Draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-creditnote-0.xml', TempEDocImportParams), 'The credit note should be read');
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        EDocumentPurchaseHeader."Vendor Company Name" := '';
        EDocumentPurchaseHeader."Vendor Address" := '';
        EDocumentPurchaseHeader."Vendor VAT Id" := '';
        EDocumentPurchaseHeader."Vendor GLN" := '';
        EDocumentPurchaseHeader."Vendor External Id" := '';
        EDocumentPurchaseHeader.Modify();

        // [WHEN] The draft is prepared
        EDocument.Get(EDocument."Entry No");
        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::"Ready for draft");
        RunPrepareDraft(EDocument);

        // [THEN] No vendor is assigned, and the warning names the vendor of invoice 103033
        EDocumentPurchaseHeader.Get(EDocument."Entry No");
        Assert.AreEqual('', EDocumentPurchaseHeader."[BC] Vendor No.", 'The vendor must not be assigned from the referenced invoice.');
        Assert.AreEqual('', EDocumentPurchaseHeader."Applies-to Doc. No.", 'No invoice can be applied to without a vendor.');
        Assert.IsTrue(HasWarningContaining(EDocument, Vendor."No."), 'The warning must name the vendor of the referenced invoice.');
    end;

    [Test]
    procedure ProcessingInboundInvoiceStillCreatesCorrectDocumentType()
    var
        EDocument: Record "E-Document";
        TempEDocImportParams: Record "E-Doc. Import Parameters";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        // [SCENARIO] After the refactoring, a PEPPOL Invoice still creates a Purchase Invoice with correct content (regression check)
        Initialize(Enum::"Service Integration"::"Mock");
        EDocumentService."Read into Draft Impl." := "E-Doc. Read into Draft"::PEPPOL;
        EDocumentService.Modify();

        TempEDocImportParams."Step to Run" := "Import E-Document Steps"::"Finish draft";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-invoice-0.xml', TempEDocImportParams), 'The invoice e-document should be processed');

        // [THEN] The E-Document type is Purchase Invoice
        EDocument.Get(EDocument."Entry No");
        Assert.AreEqual("E-Document Type"::"Purchase Invoice", EDocument."Document Type", 'The document type should be Purchase Invoice.');

        // [THEN] A Purchase Invoice header is created with correct fields
        PurchaseHeader.Get(EDocument."Document Record ID");
        Assert.AreEqual("Purchase Document Type"::Invoice, PurchaseHeader."Document Type", 'The purchase header document type should be Invoice.');
        Assert.AreEqual('103033', PurchaseHeader."Vendor Invoice No.", 'The vendor invoice number should match the Invoice ID.');
        Assert.AreEqual('2', PurchaseHeader."Vendor Order No.", 'The vendor order number should match the OrderReference from the Invoice.');
        Assert.AreEqual(Vendor."No.", PurchaseHeader."Buy-from Vendor No.", 'The vendor should be resolved from the Invoice.');
        Assert.AreEqual(14140, PurchaseHeader."Doc. Amount Incl. VAT", 'The document amount incl. VAT should match the Invoice total.');

        // [THEN] The purchase invoice has the correct number of lines (2 from peppol-invoice-0.xml)
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        Assert.RecordCount(PurchaseLine, 2);
    end;

    #region FinishDraft Sales Order Tests

    [Test]
    procedure FinishDraftSalesOrder_CreatesSalesOrder()
    var
        EDocument: Record "E-Document";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO] A PEPPOL Order XML is imported through the full pipeline with a mock customization. FinishDraft creates a Sales Header with Document Type = Order.
        Initialize(Enum::"Service Integration"::"Mock");

        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Finish draft";
        TempEDocImportParameters."Processing Customizations" := "E-Doc. Proc. Customizations"::"Mock Create Sales Order";
        Assert.IsTrue(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-order-standard.xml', TempEDocImportParameters), 'The e-document should be fully processed.');
        EDocument.Get(EDocument."Entry No");

        // [THEN] The e-document reaches Processed state
        EDocument.CalcFields("Import Processing Status");
        Assert.AreEqual(Enum::"Import E-Doc. Proc. Status"::Processed, EDocument."Import Processing Status", 'The status should be Processed after FinishDraft.');

        // [THEN] A Sales Header is linked to the e-document with Document Type = Order
        SalesHeader.SetRange("E-Document Link", EDocument.SystemId);
        Assert.IsFalse(SalesHeader.IsEmpty(), 'A Sales Header should be linked to the e-document after FinishDraft.');
        SalesHeader.FindFirst();
        Assert.AreEqual("Sales Document Type"::Order, SalesHeader."Document Type", 'The Sales Header Document Type should be Order.');
    end;

    [Test]
    procedure UnmatchedInboundOrderResponseLeavesFailedEDocument()
    var
        EDocument: Record "E-Document";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        ErrorMessage: Record "Error Message";
        EDocumentErrorHelper: Codeunit "E-Document Error Helper";
    begin
        // [SCENARIO] An inbound Order Response whose OrderReference matches no outgoing E-Document is not discarded silently.
        Initialize(Enum::"Service Integration"::"Mock");

        // [WHEN] The Order Response is imported
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Read into Draft";
        Assert.IsFalse(LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-orderresponse-unmatched.xml', TempEDocImportParameters), 'The import should fail for an unmatched order response.');

        // [THEN] The inbound E-Document is kept in an error state
        Assert.IsTrue(EDocument.Get(EDocument."Entry No"), 'The inbound e-document should be kept for inspection.');
        Assert.AreEqual(Enum::"E-Document Status"::Error, EDocument.Status, 'The e-document should be in error status.');
        Assert.IsTrue(EDocumentErrorHelper.HasErrors(EDocument), 'The e-document should have errors.');

        // [THEN] The error explains that no outgoing e-document matches the order reference
        ErrorMessage.SetRange("Context Record ID", EDocument.RecordId());
        ErrorMessage.SetRange("Message Type", ErrorMessage."Message Type"::Error);
        ErrorMessage.FindFirst();
        Assert.ExpectedMessage('UNKNOWN-ORDER-999', ErrorMessage."Message");
    end;

    [Test]
    procedure RejectOrderActionReachableOnInboundSalesOrderDraft()
    var
        EDocument: Record "E-Document";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        EDocumentProcessing: Codeunit "E-Document Processing";
        EDocumentHelper: Codeunit "E-Document Helper";
        EDocumentSalesDraft: TestPage "E-Document Sales Draft";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Reject Order is reachable on the sales order draft page a seller opens for an inbound order.
        Initialize(Enum::"Service Integration"::"Mock");

        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Read into Draft";
        LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-order-standard.xml', TempEDocImportParameters);
        EDocument.Get(EDocument."Entry No");
        EDocument."Document Type" := "E-Document Type"::"Sales Order";
        EDocument.Modify();
        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::"Draft Ready");

        EDocumentSalesDraft.Trap();
        EDocumentHelper.OpenDraftPage(EDocument);

        Assert.IsTrue(EDocumentSalesDraft.RejectOrder.Visible(), 'Reject Order should be reachable on the inbound sales order draft page.');
        EDocumentSalesDraft.Close();
    end;

    [Test]
    [HandlerFunctions('RejectOrderConfirmHandler')]
    procedure RejectOrderFromInboundSalesOrderDraftCreatesRejectionResponse()
    var
        EDocument: Record "E-Document";
        EDocumentMessage: Record "E-Document Message";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        EDocumentProcessing: Codeunit "E-Document Processing";
        EDocumentHelper: Codeunit "E-Document Helper";
        EDocumentSalesDraft: TestPage "E-Document Sales Draft";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Rejecting an inbound order from the sales order draft creates an outgoing rejection response.
        Initialize(Enum::"Service Integration"::"Mock");

        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Read into Draft";
        LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-order-standard.xml', TempEDocImportParameters);
        EDocument.Get(EDocument."Entry No");
        EDocument."Document Type" := "E-Document Type"::"Sales Order";
        EDocument.Modify();
        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::"Draft Ready");
        EDocumentService."Document Format" := "E-Document Format"::"PEPPOL BIS 3.0";
        EDocumentService.Modify();

        EDocumentSalesDraft.Trap();
        EDocumentHelper.OpenDraftPage(EDocument);
        EDocumentSalesDraft.RejectOrder.Invoke();
        EDocumentSalesDraft.Close();

        EDocumentMessage.SetRange("E-Document Entry No.", EDocument."Entry No");
        EDocumentMessage.SetRange(Direction, "E-Document Direction"::Outgoing);
        EDocumentMessage.SetRange("Response Type", "E-Doc. Response Type"::Rejected);
        Assert.IsFalse(EDocumentMessage.IsEmpty(), 'Rejecting the order should create an outgoing rejection response.');
    end;

    [ConfirmHandler]
    procedure RejectOrderConfirmHandler(Question: Text; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [Test]
    procedure FinishDraftSalesOrder_CanBeUndone()
    var
        EDocument: Record "E-Document";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        SalesHeader: Record "Sales Header";
        EDocImport: Codeunit "E-Doc. Import";
    begin
        // [SCENARIO] After a PEPPOL Order XML is imported and a Sales Header created, requesting an earlier step undoes the FinishDraft and clears the Sales Header link.
        Initialize(Enum::"Service Integration"::"Mock");

        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Finish draft";
        TempEDocImportParameters."Processing Customizations" := "E-Doc. Proc. Customizations"::"Mock Create Sales Order";
        LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-order-standard.xml', TempEDocImportParameters);
        EDocument.Get(EDocument."Entry No");

        // [GIVEN] FinishDraft has created a Sales Header linked to the e-document
        SalesHeader.SetRange("E-Document Link", EDocument.SystemId);
        SalesHeader.FindFirst();

        // [WHEN] An earlier step is requested, causing FinishDraft to be undone
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Structure received data";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);

        // [THEN] The Sales Header is no longer linked to the e-document (E-Document Link cleared)
        Assert.RecordIsEmpty(SalesHeader);
    end;

    [Test]
    procedure FinishDraftSalesOrder_AnyOrderTypeCodeCreatesSalesOrder()
    var
        EDocument: Record "E-Document";
        EDocumentMessage: Record "E-Document Message";
        EDocSalesHeader: Record "E-Document Sales Header";
        EDocSalesLine: Record "E-Document Sales Line";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        SalesHeader: Record "Sales Header";
        Item: Record Item;
        EDocImport: Codeunit "E-Doc. Import";
        EDocumentProcessing: Codeunit "E-Document Processing";
    begin
        // [SCENARIO] A PEPPOL Order XML with OrderTypeCode=221 is imported. FinishDraft always produces a Sales Order regardless of OrderTypeCode.
        Initialize(Enum::"Service Integration"::"Mock");
        WorkDate(DMY2Date(1, 1, 2027));

        // [GIVEN] The XML is parsed into staging records (ReadIntoDraft sets OrderTypeCode = '221' from the XML)
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Read into Draft";
        LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-order-typecode-221.xml', TempEDocImportParameters);
        EDocument.Get(EDocument."Entry No");

        // [THEN] Reading the order into draft acknowledged it to the seller endpoint the order was addressed to
        EDocumentMessage.SetRange("E-Document Entry No.", EDocument."Entry No");
        EDocumentMessage.SetRange(Direction, "E-Document Direction"::Outgoing);
        EDocumentMessage.SetRange("Response Type", "E-Doc. Response Type"::Acknowledged);
        Assert.IsFalse(EDocumentMessage.IsEmpty(), 'Reading the order into draft should create an outgoing acknowledgement.');

        // [GIVEN] BC-resolved fields are set (customer + item), simulating what PrepareDraft would do
        LibraryEDoc.GetGenericItem(Item);
        EDocSalesHeader.GetFromEDocument(EDocument);
        EDocSalesHeader."[BC] Customer No." := Customer."No.";
        EDocSalesHeader.Modify();
        EDocSalesLine.SetRange("E-Document Entry No.", EDocument."Entry No");
        if EDocSalesLine.FindSet() then
            repeat
                EDocSalesLine."[BC] Sales Line Type" := "Sales Line Type"::Item;
                EDocSalesLine."[BC] Sales Line No." := Item."No.";
                EDocSalesLine.Modify();
            until EDocSalesLine.Next() = 0;

        EDocument."Document Type" := "E-Document Type"::"Sales Order";
        EDocument.Modify();
        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::"Draft Ready");

        // [WHEN] FinishDraft runs with the real EDocCreateSalesOrder implementation
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Finish draft";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);
        EDocument.Get(EDocument."Entry No");

        // [THEN] The e-document is Processed and the resulting Sales Header is a Sales Order (OrderTypeCode is ignored)
        EDocument.CalcFields("Import Processing Status");
        Assert.AreEqual(Enum::"Import E-Doc. Proc. Status"::Processed, EDocument."Import Processing Status", 'The status should be Processed after FinishDraft regardless of OrderTypeCode.');
        SalesHeader.Get(EDocument."Document Record ID");
        Assert.AreEqual("Sales Document Type"::Order, SalesHeader."Document Type", 'OrderTypeCode=221 should produce a Sales Order, not a Blanket Order.');
    end;

    [Test]
    procedure FinishDraftSalesOrder_LineRequestedDeliveryDateDoesNotLeakFromHeader()
    var
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        EDocRecordLink: Record "E-Doc. Record Link";
        EDocument: Record "E-Document";
        EDocSalesHeader: Record "E-Document Sales Header";
        EDocSalesLine: Record "E-Document Sales Line";
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        EDocImport: Codeunit "E-Doc. Import";
        EDocumentProcessing: Codeunit "E-Document Processing";
    begin
        // [SCENARIO] A PEPPOL Order XML has a header Requested Delivery Date, a first line with its own (different) Requested Delivery Date,
        // and a second line with no Delivery block at all. FinishDraft must not let the header's date leak onto the second line.
        Initialize(Enum::"Service Integration"::"Mock");
        // Work date must be on/after the 'XYZ' currency's exchange rate start (22-Jan-2026, set up in Initialize)
        // and on/before the XML's requested delivery dates (Feb 2026), or Sales Line validation blocks on a shipment date before work date.
        WorkDate(DMY2Date(22, 1, 2026));
        EDocRecordLink.DeleteAll();

        // [GIVEN] The XML is parsed into staging records (header RDD = 15-Feb-2026, line 1 RDD = 20-Feb-2026, line 2 has no Delivery block)
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Read into Draft";
        LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-order-standard.xml', TempEDocImportParameters);
        EDocument.Get(EDocument."Entry No");

        // [GIVEN] BC-resolved fields are set (customer + item), simulating what PrepareDraft would do
        LibraryEDoc.GetGenericItem(Item);
        EDocSalesHeader.GetFromEDocument(EDocument);
        EDocSalesHeader."[BC] Customer No." := Customer."No.";
        EDocSalesHeader.Modify();
        EDocSalesLine.SetRange("E-Document Entry No.", EDocument."Entry No");
        if EDocSalesLine.FindSet() then
            repeat
                EDocSalesLine."[BC] Sales Line Type" := "Sales Line Type"::Item;
                EDocSalesLine."[BC] Sales Line No." := Item."No.";
                EDocSalesLine.Modify();
            until EDocSalesLine.Next() = 0;

        EDocument."Document Type" := "E-Document Type"::"Sales Order";
        EDocument.Modify();
        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::"Draft Ready");

        // [WHEN] FinishDraft runs with the real EDocCreateSalesOrder implementation
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Finish draft";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);
        EDocument.Get(EDocument."Entry No");

        // [THEN] The Sales Header gets the header's Requested Delivery Date
        SalesHeader.Get(EDocument."Document Record ID");
        Assert.AreEqual(DMY2Date(15, 2, 2026), SalesHeader."Requested Delivery Date", 'Sales Header Requested Delivery Date should match the XML header value.');

        // [THEN] Line 1 (Widget A, E-Doc Line No. 10000) keeps its own, different Requested Delivery Date;
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.FindSet();
        repeat
            EDocRecordLink.SetRange("Target Table No.", Database::"Sales Line");
            EDocRecordLink.SetRange("Target SystemId", SalesLine.SystemId);
            EDocRecordLink.FindFirst();
            EDocSalesLine.GetBySystemId(EDocRecordLink."Source SystemId");

            case EDocSalesLine."Line No." of
                10000:
                    Assert.AreEqual(DMY2Date(20, 2, 2026), SalesLine."Requested Delivery Date", 'Line 1 Requested Delivery Date should match its own XML value, not the header.');
                20000:
                    Assert.AreEqual(0D, SalesLine."Requested Delivery Date", 'Line 2 Requested Delivery Date should stay blank, not leak the header value.');
            end;
        until SalesLine.Next() = 0;
    end;

    [Test]
    procedure FinishDraftSalesOrder_DuplicateOrderError()
    var
        EDocument: Record "E-Document";
        EDocSalesHeader: Record "E-Document Sales Header";
        EDocSalesLine: Record "E-Document Sales Line";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        ExistingSalesHeader: Record "Sales Header";
        Item: Record Item;
        EDocImport: Codeunit "E-Doc. Import";
        EDocumentProcessing: Codeunit "E-Document Processing";
    begin
        // [SCENARIO] A PEPPOL Order XML is imported. A Sales Order with the same customer and External Document No. already exists. FinishDraft detects the duplicate and logs an error.
        Initialize(Enum::"Service Integration"::"Mock");
        WorkDate(DMY2Date(1, 1, 2027));

        // [GIVEN] A Sales Order already exists for the same customer using the Order ID from the XML as its External Document No.
        // peppol-order-standard.xml has cbc:ID = 'ORD-1001', which maps to EDocSalesHeader."Buyer Order No."
        ExistingSalesHeader.Init();
        ExistingSalesHeader."Document Type" := ExistingSalesHeader."Document Type"::Order;
        ExistingSalesHeader."No." := 'EDOC-DUP-SO-001';
        ExistingSalesHeader."Sell-to Customer No." := Customer."No.";
        ExistingSalesHeader."External Document No." := 'ORD-1001';
        ExistingSalesHeader.Insert();

        // [GIVEN] The XML is parsed into staging records; Buyer Order No. = 'ORD-1001' matches the pre-existing order
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Read into Draft";
        LibraryEDoc.CreateInboundPEPPOLDocumentToState(EDocument, EDocumentService, 'peppol/peppol-order-standard.xml', TempEDocImportParameters);
        EDocument.Get(EDocument."Entry No");

        // [GIVEN] BC-resolved fields are set on the staging records
        LibraryEDoc.GetGenericItem(Item);
        EDocSalesHeader.GetFromEDocument(EDocument);
        EDocSalesHeader."[BC] Customer No." := Customer."No.";
        EDocSalesHeader.Modify();
        EDocSalesLine.SetRange("E-Document Entry No.", EDocument."Entry No");
        if EDocSalesLine.FindSet() then
            repeat
                EDocSalesLine."[BC] Sales Line Type" := "Sales Line Type"::Item;
                EDocSalesLine."[BC] Sales Line No." := Item."No.";
                EDocSalesLine.Modify();
            until EDocSalesLine.Next() = 0;

        EDocument."Document Type" := "E-Document Type"::"Sales Order";
        EDocument.Modify();
        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::"Draft Ready");

        // [WHEN] FinishDraft detects a duplicate — error is captured internally by the "if codeunit.run" pattern
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Finish draft";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);

        // [THEN] The e-document is NOT in Processed state
        EDocument.CalcFields("Import Processing Status");
        Assert.AreNotEqual(Enum::"Import E-Doc. Proc. Status"::Processed, EDocument."Import Processing Status", 'Duplicate detection should prevent the e-document from reaching Processed state.');

        // [Cleanup]
        ExistingSalesHeader.Get(ExistingSalesHeader."Document Type"::Order, 'EDOC-DUP-SO-001');
        ExistingSalesHeader.Delete();
    end;

    #endregion

    local procedure Initialize(Integration: Enum "Service Integration")
    var
        TransformationRule: Record "Transformation Rule";
        EDocument: Record "E-Document";
        EDocDataStorage: Record "E-Doc. Data Storage";
        EDocumentServiceStatus: Record "E-Document Service Status";
        EDocPurchLineFieldSetup: Record "ED Purchase Line Field Setup";
        PurchInvHeader: Record "Purch. Inv. Header";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        GLSetup: Record "General Ledger Setup";
        Currency: Record Currency;
    begin
        LibraryLowerPermission.SetOutsideO365Scope();
        LibraryVariableStorage.Clear();
        Clear(EDocImplState);
        EDocPurchLineFieldSetup.DeleteAll();

        PurchInvHeader.DeleteAll();
        VendorLedgerEntry.DeleteAll();

        if Vendor.Get(Vendor."No.") and (Vendor."Application Method" <> Vendor."Application Method"::Manual) then begin
            Vendor."Application Method" := Vendor."Application Method"::Manual;
            Vendor.Modify();
        end;

        if IsInitialized then
            exit;

        GLSetup.GetRecordOnce();
        GLSetup."VAT Reporting Date Usage" := GLSetup."VAT Reporting Date Usage"::Disabled;
        GLSetup.Modify();

        // Set a currency that can be used across all localizations
        Currency.Init();
        Currency.Validate(Code, 'XYZ');
        if Currency.Insert(true) then begin
            LibraryERM.CreateExchangeRate(Currency.Code, Today(), 1.0, 1.0);
            LibraryERM.CreateExchangeRate(Currency.Code, 20260122D, 1.0, 1.0);
        end;

        EDocument.DeleteAll();
        EDocumentServiceStatus.DeleteAll();
        EDocumentService.DeleteAll();
        EDocDataStorage.DeleteAll();

        LibraryEDoc.SetupStandardVAT();
        LibraryEDoc.SetupStandardSalesScenario(Customer, EDocumentService, Enum::"E-Document Format"::Mock, Integration);
        LibraryEDoc.SetupStandardPurchaseScenario(Vendor, EDocumentService, Enum::"E-Document Format"::Mock, Integration);
        EDocumentService."Import Process" := "E-Document Import Process"::"Version 2.0";
        EDocumentService."Read into Draft Impl." := "E-Doc. Read into Draft"::PEPPOL;
        EDocumentService.Modify();

        TransformationRule.DeleteAll();
        TransformationRule.CreateDefaultTransformations();

        IsInitialized := true;
    end;

    local procedure CreateNetPricedPurchaseDraft(var EDocument: Record "E-Document"; var DraftVendor: Record Vendor; DocumentType: Enum "E-Document Type"; PricesIncludingVAT: Boolean)
    var
        EDocumentPurchaseHeader: Record "E-Document Purchase Header";
        EDocumentPurchaseLine: Record "E-Document Purchase Line";
        VATPostingSetup: Record "VAT Posting Setup";
        GLAccountNo: Code[20];
    begin
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 10);
        GLAccountNo := LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, "General Posting Type"::Purchase);
        LibraryPurchase.CreateVendor(DraftVendor);
        DraftVendor.Validate("VAT Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group");
        DraftVendor.Validate("Prices Including VAT", PricesIncludingVAT);
        DraftVendor.Modify(true);

        LibraryEDoc.CreateInboundEDocument(EDocument, EDocumentService);
        EDocumentPurchaseHeader := LibraryEDoc.MockPurchaseDraftPrepared(EDocument);
        EDocument.Get(EDocument."Entry No");
        EDocument."Document Type" := DocumentType;
        EDocument.Modify();

        EDocumentPurchaseHeader."[BC] Vendor No." := DraftVendor."No.";
        EDocumentPurchaseHeader."Sales Invoice No." := Format(EDocument."Entry No");
        EDocumentPurchaseHeader."Sub Total" := 100;
        EDocumentPurchaseHeader."Total VAT" := 10;
        EDocumentPurchaseHeader.Total := 110;
        EDocumentPurchaseHeader.Modify();

        EDocumentPurchaseLine := LibraryEDoc.InsertPurchaseDraftLine(EDocument);
        EDocumentPurchaseLine."[BC] Purchase Line Type" := "Purchase Line Type"::"G/L Account";
        EDocumentPurchaseLine."[BC] Purchase Type No." := GLAccountNo;
        EDocumentPurchaseLine.Description := 'Draft line';
        EDocumentPurchaseLine.Quantity := 1;
        EDocumentPurchaseLine."Unit Price" := 100;
        EDocumentPurchaseLine."Sub Total" := 100;
        EDocumentPurchaseLine."VAT Rate" := 10;
        EDocumentPurchaseLine.Modify();
    end;

    local procedure VerifyNetPricedPurchaseDocument(EDocument: Record "E-Document"; DocumentType: Enum "Purchase Document Type")
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        EDocument.CalcFields("Import Processing Status");
        Assert.AreEqual("Import E-Doc. Proc. Status"::Processed, EDocument."Import Processing Status", 'The draft should be finished.');
        PurchaseHeader.Get(EDocument."Document Record ID");
        Assert.AreEqual(DocumentType, PurchaseHeader."Document Type", 'Finish draft should create the purchase document type of the draft.');

        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        Assert.RecordCount(PurchaseLine, 1);
        PurchaseLine.FindFirst();
        Assert.AreEqual(100, PurchaseLine."Direct Unit Cost", 'The direct unit cost should be the VAT-exclusive unit price of the draft line.');
        Assert.AreEqual(100, PurchaseLine.Amount, 'The line amount excluding VAT should be the sub total of the draft line.');
        Assert.AreEqual(110, PurchaseLine."Amount Including VAT", 'The line amount including VAT should add the VAT on top of the draft line sub total.');

        PurchaseHeader.CalcFields(Amount, "Amount Including VAT");
        Assert.AreEqual(100, PurchaseHeader.Amount, 'The document amount excluding VAT should be the sub total of the draft.');
        Assert.AreEqual(110, PurchaseHeader."Amount Including VAT", 'The document amount including VAT should be the total of the draft.');
    end;

#pragma warning disable AA0244
    local procedure CreateItemReference(Vendor: Record Vendor; Item: Record Item) ItemReference: Record "Item Reference"
#pragma warning restore AA0244
    begin
        ItemReference."Item No." := Item."No.";
        ItemReference."Variant Code" := '';
        ItemReference."Unit of Measure" := '';
        ItemReference."Reference Type" := "Item Reference Type"::Vendor;
        ItemReference."Reference Type No." := Vendor."No.";
        ItemReference."Reference No." := 'TESTITMREFNO';
        ItemReference.Insert();
    end;

    local procedure CreateVendorWithTaxId(var NewVendor: Record Vendor; VatRegistrationNo: Code[20])
    var
        CompanyInformation: Record "Company Information";
    begin
        LibraryPurchase.CreateVendor(NewVendor);
        CompanyInformation.GetRecordOnce();
        NewVendor."Country/Region Code" := CompanyInformation."Country/Region Code";
        NewVendor."VAT Registration No." := VatRegistrationNo;
        NewVendor.Modify();
    end;

    local procedure CreateDraftPurchaseLine(var EDocumentPurchaseLine: Record "E-Document Purchase Line"; EDocument: Record "E-Document"; LineType: Enum "Purchase Line Type"; TypeNo: Code[20]; UnitOfMeasureCode: Code[20]; VariantCode: Code[10])
    begin
        EDocumentPurchaseLine := LibraryEDoc.InsertPurchaseDraftLine(EDocument);
        EDocumentPurchaseLine."[BC] Purchase Line Type" := LineType;
        EDocumentPurchaseLine."[BC] Purchase Type No." := TypeNo;
        EDocumentPurchaseLine."[BC] Unit of Measure" := UnitOfMeasureCode;
        EDocumentPurchaseLine."[BC] Variant Code" := VariantCode;
        EDocumentPurchaseLine.Description := 'Draft line';
        EDocumentPurchaseLine.Quantity := 2;
        EDocumentPurchaseLine."Unit Price" := 100;
        EDocumentPurchaseLine.Modify();
    end;

    [Test]
    procedure NewServiceDefaultsToImportProcessV2()
    var
        EDocumentService: Record "E-Document Service";
    begin
        // [WHEN] A new E-Document Service record is initialized
        EDocumentService.Init();
        // [THEN] Import Process defaults to Version 2.0
        Assert.AreEqual(
            EDocumentService."Import Process"::"Version 2.0", EDocumentService."Import Process",
            'New services must default to the v2 draft pipeline.');
    end;

    [Test]
    procedure DraftFormatSelectableForImportProcessV2()
    var
        EDocService: Record "E-Document Service";
        EDocServicePage: TestPage "E-Document Service";
    begin
        // [FEATURE] [E-Document] [Import]
        // [SCENARIO] The draft format ("Read into Draft Impl.") is selectable on the service card for Version 2.0 services
        if EDocService.Get('V2DRAFTFMT') then
            EDocService.Delete();

        // [GIVEN] An E-Document Service using import process Version 2.0
        EDocService.Init();
        EDocService.Code := 'V2DRAFTFMT';
        EDocService."Import Process" := EDocService."Import Process"::"Version 2.0";
        EDocService.Insert();

        // [WHEN] Opening the service card and selecting a draft format
        EDocServicePage.OpenEdit();
        EDocServicePage.GoToRecord(EDocService);
        // [THEN] The draft format field is available so the user can tell v2 how to read the incoming document
        Assert.IsTrue(EDocServicePage."Read into Draft Impl.".Editable(), 'Draft Format must be editable for Version 2.0 services.');
        EDocServicePage."Read into Draft Impl.".SetValue(Enum::"E-Doc. Read into Draft"::PEPPOL);
        EDocServicePage.Close();

        // [THEN] The selected format is persisted on the service
        EDocService.Find();
        Assert.AreEqual(
            Enum::"E-Doc. Read into Draft"::PEPPOL, EDocService."Read into Draft Impl.",
            'The selected draft format must be stored on the service.');
    end;

    #region New from file

    [Test]
    procedure NewFromFileStoresXmlFileAsXml()
    var
        EDocService: Record "E-Document Service";
        EDocument: Record "E-Document";
        EDocDataStorage: Record "E-Doc. Data Storage";
    begin
        // [FEATURE] [New from file]
        // [SCENARIO] A file uploaded with "New from file" is stored with its name, its content and the file format of its extension
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A service with import process Version 2.0
        CreateServiceWithImportProcess(EDocService, Enum::"E-Document Import Process"::"Version 2.0");

        // [WHEN] An XML file is uploaded as a new e-document
        UploadFileAsNewEDocument(EDocService, EDocument, 'Invoice.xml', '<Invoice/>');

        // [THEN] The stored file is an XML file with the uploaded name and content
        EDocDataStorage.Get(EDocument."Unstructured Data Entry No.");
        Assert.AreEqual(Enum::"E-Doc. File Format"::XML, EDocDataStorage."File Format", 'An uploaded .xml file must be stored as XML.');
        Assert.AreEqual('Invoice.xml', EDocDataStorage.Name, 'The uploaded file must be stored under its file name.');
        Assert.AreEqual('<Invoice/>', ReadDataStorage(EDocDataStorage), 'The uploaded content must be stored unchanged.');
    end;

    [Test]
    procedure NewFromFileStoresPdfFileWithUpperCaseExtensionAsPdf()
    var
        EDocService: Record "E-Document Service";
        EDocument: Record "E-Document";
        EDocDataStorage: Record "E-Doc. Data Storage";
    begin
        // [FEATURE] [New from file]
        // [SCENARIO] "New from file" recognizes a PDF file by its extension, regardless of its case
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A service with import process Version 2.0
        CreateServiceWithImportProcess(EDocService, Enum::"E-Document Import Process"::"Version 2.0");

        // [WHEN] A PDF file with an upper-case extension is uploaded as a new e-document
        UploadFileAsNewEDocument(EDocService, EDocument, 'Scan.PDF', 'PDF content');

        // [THEN] It is stored as PDF
        EDocDataStorage.Get(EDocument."Unstructured Data Entry No.");
        Assert.AreEqual(Enum::"E-Doc. File Format"::PDF, EDocDataStorage."File Format", 'An uploaded .PDF file must be stored as PDF.');
    end;

    [Test]
    procedure NewFromFileStoresJsonFileAsJson()
    var
        EDocService: Record "E-Document Service";
        EDocument: Record "E-Document";
        EDocDataStorage: Record "E-Doc. Data Storage";
    begin
        // [FEATURE] [New from file]
        // [SCENARIO] "New from file" recognizes a JSON file by its extension
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A service with import process Version 2.0
        CreateServiceWithImportProcess(EDocService, Enum::"E-Document Import Process"::"Version 2.0");

        // [WHEN] A JSON file is uploaded as a new e-document
        UploadFileAsNewEDocument(EDocService, EDocument, 'Data.json', '{}');

        // [THEN] It is stored as JSON
        EDocDataStorage.Get(EDocument."Unstructured Data Entry No.");
        Assert.AreEqual(Enum::"E-Doc. File Format"::JSON, EDocDataStorage."File Format", 'An uploaded .json file must be stored as JSON.');
    end;

    [Test]
    procedure NewFromFileStoresTextFileAsUnspecified()
    var
        EDocService: Record "E-Document Service";
        EDocument: Record "E-Document";
        EDocDataStorage: Record "E-Doc. Data Storage";
    begin
        // [FEATURE] [New from file]
        // [SCENARIO] "New from file" keeps the file format unspecified when the extension does not name a known format
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A service with import process Version 2.0
        CreateServiceWithImportProcess(EDocService, Enum::"E-Document Import Process"::"Version 2.0");

        // [WHEN] A .txt file is uploaded as a new e-document
        UploadFileAsNewEDocument(EDocService, EDocument, 'Notes.txt', 'Some text');

        // [THEN] It is stored with an unspecified file format
        EDocDataStorage.Get(EDocument."Unstructured Data Entry No.");
        Assert.AreEqual(Enum::"E-Doc. File Format"::Unspecified, EDocDataStorage."File Format", 'A .txt file must not get a file format.');
    end;

    [Test]
    procedure NewFromFileStoresFileWithoutExtensionAsUnspecified()
    var
        EDocService: Record "E-Document Service";
        EDocument: Record "E-Document";
        EDocDataStorage: Record "E-Doc. Data Storage";
    begin
        // [FEATURE] [New from file]
        // [SCENARIO] "New from file" keeps the file format unspecified when the file has no extension
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A service with import process Version 2.0
        CreateServiceWithImportProcess(EDocService, Enum::"E-Document Import Process"::"Version 2.0");

        // [WHEN] A file without extension is uploaded as a new e-document
        UploadFileAsNewEDocument(EDocService, EDocument, 'Invoice', 'Some text');

        // [THEN] It is stored with an unspecified file format
        EDocDataStorage.Get(EDocument."Unstructured Data Entry No.");
        Assert.AreEqual(Enum::"E-Doc. File Format"::Unspecified, EDocDataStorage."File Format", 'A file without extension must not get a file format.');
    end;

    [Test]
    procedure NewFromFileXmlIsStructuredByImportProcessV2()
    var
        EDocService: Record "E-Document Service";
        EDocument: Record "E-Document";
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        EDocImport: Codeunit "E-Doc. Import";
    begin
        // [FEATURE] [New from file]
        // [SCENARIO] An XML file uploaded with "New from file" passes the structuring step of import process Version 2.0
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A service with import process Version 2.0 and an XML file uploaded as a new e-document for it
        CreateServiceWithImportProcess(EDocService, Enum::"E-Document Import Process"::"Version 2.0");
        UploadFileAsNewEDocument(EDocService, EDocument, 'Invoice.xml', '<Invoice/>');

        // [WHEN] The received data is structured
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Structure received data";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);

        // [THEN] The e-document is readable and the uploaded XML is used as its structured data
        EDocument.CalcFields("Import Processing Status");
        Assert.AreEqual(Enum::"Import E-Doc. Proc. Status"::Readable, EDocument."Import Processing Status", 'An uploaded XML file must be structured by import process Version 2.0.');
        EDocument.Get(EDocument."Entry No");
        Assert.AreEqual(EDocument."Unstructured Data Entry No.", EDocument."Structured Data Entry No.", 'An uploaded XML file is already structured.');
    end;

    [Test]
    procedure ReplaceSourceDocumentStoresNewFileWithItsNameAndFormat()
    var
        EDocService: Record "E-Document Service";
        EDocument: Record "E-Document";
        EDocDataStorage: Record "E-Doc. Data Storage";
        EDocumentLog: Record "E-Document Log";
        FirstDataStorageEntryNo: Integer;
    begin
        // [FEATURE] [New from file]
        // [SCENARIO] Replacing the source document of an e-document stores the new file with its name and file format and links it to the e-document
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A service with import process Version 2.0 and an e-document created from an uploaded XML file
        CreateServiceWithImportProcess(EDocService, Enum::"E-Document Import Process"::"Version 2.0");
        UploadFileAsNewEDocument(EDocService, EDocument, 'Invoice.xml', '<Invoice/>');
        FirstDataStorageEntryNo := EDocument."Unstructured Data Entry No.";

        // [WHEN] A PDF file replaces the source document of the same e-document
        UploadFileAsNewEDocument(EDocService, EDocument, 'Scan.pdf', 'PDF content');

        // [THEN] The e-document points to a new stored file with the name and file format of the PDF
        Assert.AreNotEqual(FirstDataStorageEntryNo, EDocument."Unstructured Data Entry No.", 'The replaced source document must be stored as a new file.');
        EDocDataStorage.Get(EDocument."Unstructured Data Entry No.");
        Assert.AreEqual('Scan.pdf', EDocDataStorage.Name, 'The replacing file must be stored under its file name.');
        Assert.AreEqual(Enum::"E-Doc. File Format"::PDF, EDocDataStorage."File Format", 'The replacing .pdf file must be stored as PDF.');
        Assert.AreEqual('Scan.pdf', EDocument."File Name", 'The e-document must carry the name of the replacing file.');

        // [THEN] The new file is linked through an imported log entry of the e-document and its service
        EDocumentLog.SetRange("E-Doc. Entry No", EDocument."Entry No");
        EDocumentLog.SetRange("Service Code", EDocService.Code);
        EDocumentLog.SetRange(Status, Enum::"E-Document Service Status"::Imported);
        EDocumentLog.SetRange("E-Doc. Data Storage Entry No.", EDocument."Unstructured Data Entry No.");
        Assert.IsFalse(EDocumentLog.IsEmpty(), 'The replacing file must be logged as imported for the e-document and its service.');
    end;

    [Test]
    procedure ReplaceSourceDocumentClearsImplementationsChosenForPreviousFile()
    var
        EDocService: Record "E-Document Service";
        EDocument: Record "E-Document";
    begin
        // [FEATURE] [New from file]
        // [SCENARIO] The implementations that were chosen automatically for a PDF are not kept for the file that replaces it
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] An e-document whose uploaded PDF was structured by the preferred implementation of PDF files, which also decided how it is read into a draft
        CreateServiceWithImportProcess(EDocService, Enum::"E-Document Import Process"::"Version 2.0");
        UploadFileAsNewEDocument(EDocService, EDocument, 'Scan.pdf', 'PDF content');
        SetImplementations(EDocument, "Structure Received E-Doc."::MLLM, "E-Doc. Read into Draft"::MLLM);

        // [WHEN] An XML file replaces the source document
        UploadFileAsNewEDocument(EDocService, EDocument, 'Invoice.xml', '<Invoice/>');

        // [THEN] Both implementations are chosen again for the XML file
        Assert.AreEqual("Structure Received E-Doc."::Unspecified, EDocument."Structure Data Impl.", 'The structure implementation chosen for the previous file must not be kept.');
        Assert.AreEqual("E-Doc. Read into Draft"::Unspecified, EDocument."Read into Draft Impl.", 'The draft implementation chosen for the previous file must not be kept.');
    end;

    [Test]
    procedure ReplaceSourceDocumentClearsImplementationsOfFileStoredWithoutFileFormat()
    var
        EDocService: Record "E-Document Service";
        EDocument: Record "E-Document";
        EDocDataStorage: Record "E-Doc. Data Storage";
    begin
        // [FEATURE] [New from file]
        // [SCENARIO] The file name shows which implementation was chosen automatically for a file that was stored without its file format
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] An e-document with the preferred implementation of PDF files, whose PDF is stored without a file format
        CreateServiceWithImportProcess(EDocService, Enum::"E-Document Import Process"::"Version 2.0");
        UploadFileAsNewEDocument(EDocService, EDocument, 'Scan.pdf', 'PDF content');
        SetImplementations(EDocument, "Structure Received E-Doc."::MLLM, "E-Doc. Read into Draft"::MLLM);
        EDocDataStorage.Get(EDocument."Unstructured Data Entry No.");
        EDocDataStorage."File Format" := Enum::"E-Doc. File Format"::Unspecified;
        EDocDataStorage.Modify();

        // [WHEN] An XML file replaces the source document
        UploadFileAsNewEDocument(EDocService, EDocument, 'Invoice.xml', '<Invoice/>');

        // [THEN] The structure implementation is chosen again for the XML file
        Assert.AreEqual("Structure Received E-Doc."::Unspecified, EDocument."Structure Data Impl.", 'The structure implementation chosen for the previous file must not be kept.');
    end;

    [Test]
    procedure ReplaceSourceDocumentClearsPreferredImplementationIfExtensionChoosesAnother()
    var
        EDocService: Record "E-Document Service";
        EDocument: Record "E-Document";
        StructureDataImplChooser: Codeunit "E-Doc. Impl. State";
    begin
        // [FEATURE] [New from file]
        // [SCENARIO] The preferred implementation of PDF files counts as chosen automatically, also if an extension that was added later chooses another one for the file
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] An e-document whose uploaded PDF was structured by the preferred implementation of PDF files
        CreateServiceWithImportProcess(EDocService, Enum::"E-Document Import Process"::"Version 2.0");
        UploadFileAsNewEDocument(EDocService, EDocument, 'First.pdf', 'PDF content');
        SetImplementations(EDocument, "Structure Received E-Doc."::MLLM, "E-Doc. Read into Draft"::MLLM);

        // [GIVEN] An extension that now chooses the PDF mock implementation
        StructureDataImplChooser.SetStructureDataImplToChoose("Structure Received E-Doc."::"PDF Mock");
        BindSubscription(StructureDataImplChooser);

        // [WHEN] Another PDF replaces the source document
        UploadFileAsNewEDocument(EDocService, EDocument, 'Second.pdf', 'Other PDF content');
        UnbindSubscription(StructureDataImplChooser);

        // [THEN] The structure implementation is chosen again for the new PDF
        Assert.AreEqual("Structure Received E-Doc."::Unspecified, EDocument."Structure Data Impl.", 'The preferred implementation of the previous file must not be kept.');
    end;

    [Test]
    procedure ReplaceSourceDocumentKeepsExplicitStructureImplementation()
    var
        EDocService: Record "E-Document Service";
        EDocument: Record "E-Document";
    begin
        // [FEATURE] [New from file]
        // [SCENARIO] A structure implementation that was set on the e-document, and not chosen for its file, is kept when the source document is replaced
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] An e-document with an uploaded PDF and the PDF mock as its structure implementation, which no extension chooses for PDF files
        CreateServiceWithImportProcess(EDocService, Enum::"E-Document Import Process"::"Version 2.0");
        UploadFileAsNewEDocument(EDocService, EDocument, 'First.pdf', 'PDF content');
        SetImplementations(EDocument, "Structure Received E-Doc."::"PDF Mock", "E-Doc. Read into Draft"::Unspecified);

        // [WHEN] Another PDF replaces the source document
        UploadFileAsNewEDocument(EDocService, EDocument, 'Second.pdf', 'Other PDF content');

        // [THEN] The structure implementation is kept
        Assert.AreEqual("Structure Received E-Doc."::"PDF Mock", EDocument."Structure Data Impl.", 'A structure implementation that was set explicitly must be kept.');
    end;

    [Test]
    procedure ReplaceSourceDocumentKeepsExplicitDraftImplementation()
    var
        EDocService: Record "E-Document Service";
        EDocument: Record "E-Document";
    begin
        // [FEATURE] [New from file]
        // [SCENARIO] A draft implementation that was set on the e-document is kept when the source document is replaced, also when the structure implementation is chosen again
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] An e-document with an uploaded XML file that was structured automatically, and the PDF mock as its draft implementation
        CreateServiceWithImportProcess(EDocService, Enum::"E-Document Import Process"::"Version 2.0");
        UploadFileAsNewEDocument(EDocService, EDocument, 'First.xml', '<Invoice/>');
        SetImplementations(EDocument, "Structure Received E-Doc."::"Already Structured", "E-Doc. Read into Draft"::"PDF Mock");

        // [WHEN] Another XML file replaces the source document
        UploadFileAsNewEDocument(EDocService, EDocument, 'Second.xml', '<Invoice/>');

        // [THEN] The structure implementation is chosen again, but the draft implementation is kept
        Assert.AreEqual("Structure Received E-Doc."::Unspecified, EDocument."Structure Data Impl.", 'The structure implementation chosen for the previous file must not be kept.');
        Assert.AreEqual("E-Doc. Read into Draft"::"PDF Mock", EDocument."Read into Draft Impl.", 'A draft implementation that was set explicitly must be kept.');
    end;

    [Test]
    procedure ReplaceSourceDocumentKeepsImplementationWithoutPreviousFile()
    var
        EDocService: Record "E-Document Service";
        EDocument: Record "E-Document";
    begin
        // [FEATURE] [New from file]
        // [SCENARIO] The structure implementation of an e-document without a stored source document is kept, because it cannot have been chosen for a file
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] An e-document with a structure implementation, but without a stored source document
        CreateServiceWithImportProcess(EDocService, Enum::"E-Document Import Process"::"Version 2.0");
        UploadFileAsNewEDocument(EDocService, EDocument, 'First.pdf', 'PDF content');
        EDocument."Unstructured Data Entry No." := 0;
        SetImplementations(EDocument, "Structure Received E-Doc."::MLLM, "E-Doc. Read into Draft"::Unspecified);

        // [WHEN] A PDF is uploaded as its source document
        UploadFileAsNewEDocument(EDocService, EDocument, 'Second.pdf', 'Other PDF content');

        // [THEN] The structure implementation is kept
        Assert.AreEqual("Structure Received E-Doc."::MLLM, EDocument."Structure Data Impl.", 'A structure implementation that was not chosen for a file must be kept.');
    end;

    [Test]
    procedure XmlThatReplacesXmlIsStructured()
    var
        EDocService: Record "E-Document Service";
        EDocument: Record "E-Document";
    begin
        // [FEATURE] [New from file]
        // [SCENARIO] An XML file that replaces a structured XML file is structured as well
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] An e-document whose uploaded XML file is structured
        CreateServiceWithImportProcess(EDocService, Enum::"E-Document Import Process"::"Version 2.0");
        UploadFileAsNewEDocument(EDocService, EDocument, 'First.xml', '<Invoice/>');
        RunStructureReceivedDataStep(EDocument);
        EDocument.Get(EDocument."Entry No");

        // [WHEN] Another XML file replaces the source document and is structured
        UploadFileAsNewEDocument(EDocService, EDocument, 'Second.xml', '<CreditNote/>');
        RunStructureReceivedDataStep(EDocument);

        // [THEN] The e-document uses the new XML file as its structured data
        EDocument.Get(EDocument."Entry No");
        EDocument.CalcFields("Import Processing Status");
        Assert.AreEqual(Enum::"Import E-Doc. Proc. Status"::Readable, EDocument."Import Processing Status", 'The XML file that replaced the source document must be structured.');
        Assert.AreEqual(EDocument."Unstructured Data Entry No.", EDocument."Structured Data Entry No.", 'The XML file that replaced the source document must be used as structured data.');
    end;

    [Test]
    procedure NewFromFileLogsFileForImportProcessV1()
    var
        EDocService: Record "E-Document Service";
        EDocument: Record "E-Document";
        EDocumentLog: Codeunit "E-Document Log";
        TempBlob: Codeunit "Temp Blob";
        InStream: InStream;
        Content: Text;
    begin
        // [FEATURE] [New from file]
        // [SCENARIO] Import process Version 1.0 still finds the file uploaded with "New from file" in the log of the e-document
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A service with import process Version 1.0
        CreateServiceWithImportProcess(EDocService, Enum::"E-Document Import Process"::"Version 1.0");

        // [WHEN] An XML file is uploaded as a new e-document
        UploadFileAsNewEDocument(EDocService, EDocument, 'Invoice.xml', '<Invoice/>');

        // [THEN] The imported log entry of the e-document and its service holds the uploaded content
        Assert.IsTrue(EDocumentLog.GetDocumentBlobFromLog(EDocument, EDocService, TempBlob, Enum::"E-Document Service Status"::Imported), 'The uploaded file must be logged as imported for the e-document and its service.');
        TempBlob.CreateInStream(InStream, TextEncoding::UTF8);
        InStream.Read(Content);
        Assert.AreEqual('<Invoice/>', Content, 'The logged file must hold the uploaded content.');
    end;

    local procedure CreateServiceWithImportProcess(var EDocService: Record "E-Document Service"; ImportProcess: Enum "E-Document Import Process")
    begin
        EDocService.Get(LibraryEDoc.CreateService(Enum::"E-Document Format"::Mock, Enum::"Service Integration"::Mock, ImportProcess));
    end;

    local procedure SetImplementations(var EDocument: Record "E-Document"; StructureDataImpl: Enum "Structure Received E-Doc."; ReadIntoDraftImpl: Enum "E-Doc. Read into Draft")
    begin
        EDocument."Structure Data Impl." := StructureDataImpl;
        EDocument."Read into Draft Impl." := ReadIntoDraftImpl;
        EDocument.Modify();
    end;

    local procedure UploadFileAsNewEDocument(EDocService: Record "E-Document Service"; var EDocument: Record "E-Document"; FileName: Text; Content: Text)
    var
        EDocImport: Codeunit "E-Doc. Import";
        TempBlob: Codeunit "Temp Blob";
        OutStream: OutStream;
        InStream: InStream;
    begin
        TempBlob.CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText(Content);
        TempBlob.CreateInStream(InStream, TextEncoding::UTF8);
        EDocImport.UploadDocument(EDocument, EDocService, FileName, InStream);
        EDocument.Get(EDocument."Entry No");
        EDocument.TestField("Unstructured Data Entry No.");
    end;

    local procedure ReadDataStorage(EDocDataStorage: Record "E-Doc. Data Storage") Content: Text
    var
        InStream: InStream;
    begin
        EDocDataStorage.GetTempBlob().CreateInStream(InStream, TextEncoding::UTF8);
        InStream.Read(Content);
    end;

    #endregion

    #region Structure data implementation

    [Test]
    procedure StructuringPdfUsesImplementationChosenByExtension()
    var
        EDocService: Record "E-Document Service";
        EDocument: Record "E-Document";
        EDocDataStorage: Record "E-Doc. Data Storage";
        StructureDataImplChooser: Codeunit "E-Doc. Impl. State";
    begin
        // [FEATURE] [Structure received data]
        // [SCENARIO] An extension chooses how a received PDF is structured when the e-document does not specify it
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A service with import process Version 2.0 and a received PDF without a structure implementation
        CreateServiceWithImportProcess(EDocService, Enum::"E-Document Import Process"::"Version 2.0");
        CreateReceivedPdfEDocument(EDocService, EDocument, "Structure Received E-Doc."::Unspecified);

        // [GIVEN] An extension that chooses the PDF mock implementation
        StructureDataImplChooser.SetStructureDataImplToChoose("Structure Received E-Doc."::"PDF Mock");
        BindSubscription(StructureDataImplChooser);

        // [WHEN] The received data is structured
        RunStructureReceivedDataStep(EDocument);
        UnbindSubscription(StructureDataImplChooser);

        // [THEN] The e-document is structured by the implementation the extension chose
        EDocument.Get(EDocument."Entry No");
        Assert.AreEqual("Structure Received E-Doc."::"PDF Mock", EDocument."Structure Data Impl.", 'The structure implementation chosen by the extension must be used.');
        EDocument.CalcFields("Import Processing Status");
        Assert.AreEqual(Enum::"Import E-Doc. Proc. Status"::Readable, EDocument."Import Processing Status", 'The received PDF must be structured.');
        EDocDataStorage.Get(EDocument."Structured Data Entry No.");
        Assert.AreEqual('Mocked content', ReadDataStorage(EDocDataStorage), 'The structured data must come from the chosen implementation.');
    end;

    [Test]
    procedure ExtensionIsOfferedReceivedFileAndPreferredImplementation()
    var
        EDocService: Record "E-Document Service";
        EDocument: Record "E-Document";
        StructureDataImplChooser: Codeunit "E-Doc. Impl. State";
        RequestEDocumentEntryNo: Integer;
        RequestDataStorageEntryNo: Integer;
        OfferedStructureDataImpl: Enum "Structure Received E-Doc.";
    begin
        // [FEATURE] [Structure received data]
        // [SCENARIO] The extension that chooses the structure implementation sees the e-document, its received file and the preferred implementation of the file format
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A service with import process Version 2.0 and a received PDF without a structure implementation
        CreateServiceWithImportProcess(EDocService, Enum::"E-Document Import Process"::"Version 2.0");
        CreateReceivedPdfEDocument(EDocService, EDocument, "Structure Received E-Doc."::Unspecified);

        // [GIVEN] An extension that chooses the PDF mock implementation
        StructureDataImplChooser.SetStructureDataImplToChoose("Structure Received E-Doc."::"PDF Mock");
        BindSubscription(StructureDataImplChooser);

        // [WHEN] The received data is structured
        RunStructureReceivedDataStep(EDocument);
        UnbindSubscription(StructureDataImplChooser);

        // [THEN] The extension was asked once, for this e-document and its received file, with the PDF default MLLM
        Assert.AreEqual(1, StructureDataImplChooser.GetStructureDataImplRequest(RequestEDocumentEntryNo, RequestDataStorageEntryNo, OfferedStructureDataImpl), 'The extension must be asked once.');
        Assert.AreEqual(EDocument."Entry No", RequestEDocumentEntryNo, 'The extension must see the e-document being structured.');
        Assert.AreEqual(EDocument."Unstructured Data Entry No.", RequestDataStorageEntryNo, 'The extension must see the received file.');
        Assert.AreEqual("Structure Received E-Doc."::MLLM, OfferedStructureDataImpl, 'The extension must be offered the preferred implementation of the PDF file format.');
    end;

    [Test]
    procedure ExtensionIsNotAskedWhenStructureImplementationIsSet()
    var
        EDocService: Record "E-Document Service";
        EDocument: Record "E-Document";
        StructureDataImplChooser: Codeunit "E-Doc. Impl. State";
        RequestEDocumentEntryNo: Integer;
        RequestDataStorageEntryNo: Integer;
        OfferedStructureDataImpl: Enum "Structure Received E-Doc.";
    begin
        // [FEATURE] [Structure received data]
        // [SCENARIO] A structure implementation set on the e-document is kept and no extension is asked to choose one
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] A service with import process Version 2.0 and a received PDF whose structure implementation is the PDF mock
        CreateServiceWithImportProcess(EDocService, Enum::"E-Document Import Process"::"Version 2.0");
        CreateReceivedPdfEDocument(EDocService, EDocument, "Structure Received E-Doc."::"PDF Mock");

        // [GIVEN] An extension that would choose another implementation
        StructureDataImplChooser.SetStructureDataImplToChoose("Structure Received E-Doc."::"Already Structured");
        BindSubscription(StructureDataImplChooser);

        // [WHEN] The received data is structured
        RunStructureReceivedDataStep(EDocument);
        UnbindSubscription(StructureDataImplChooser);

        // [THEN] The extension was not asked and the implementation of the e-document structured it
        Assert.AreEqual(0, StructureDataImplChooser.GetStructureDataImplRequest(RequestEDocumentEntryNo, RequestDataStorageEntryNo, OfferedStructureDataImpl), 'The extension must not be asked when the e-document specifies the implementation.');
        EDocument.Get(EDocument."Entry No");
        Assert.AreEqual("Structure Received E-Doc."::"PDF Mock", EDocument."Structure Data Impl.", 'The structure implementation of the e-document must be kept.');
        EDocument.CalcFields("Import Processing Status");
        Assert.AreEqual(Enum::"Import E-Doc. Proc. Status"::Readable, EDocument."Import Processing Status", 'The received PDF must be structured.');
    end;

    [Test]
    procedure ExtensionIsAskedAgainForReplacedSourceDocument()
    var
        EDocService: Record "E-Document Service";
        EDocument: Record "E-Document";
        FirstStructureDataImplChooser: Codeunit "E-Doc. Impl. State";
        SecondStructureDataImplChooser: Codeunit "E-Doc. Impl. State";
        RequestEDocumentEntryNo: Integer;
        RequestDataStorageEntryNo: Integer;
        OfferedStructureDataImpl: Enum "Structure Received E-Doc.";
    begin
        // [FEATURE] [Structure received data]
        // [SCENARIO] The structure implementation chosen for a received PDF is not kept for the file that replaces it
        Initialize(Enum::"Service Integration"::"Mock");

        // [GIVEN] An e-document whose uploaded PDF was structured by the implementation that an extension chose
        CreateServiceWithImportProcess(EDocService, Enum::"E-Document Import Process"::"Version 2.0");
        UploadFileAsNewEDocument(EDocService, EDocument, 'First.pdf', 'PDF content');
        FirstStructureDataImplChooser.SetStructureDataImplToChoose("Structure Received E-Doc."::"PDF Mock");
        BindSubscription(FirstStructureDataImplChooser);
        RunStructureReceivedDataStep(EDocument);
        EDocument.Get(EDocument."Entry No");
        EDocument.TestField("Structure Data Impl.", "Structure Received E-Doc."::"PDF Mock");

        // [WHEN] Another PDF replaces the source document and is structured
        UploadFileAsNewEDocument(EDocService, EDocument, 'Second.pdf', 'Other PDF content');
        UnbindSubscription(FirstStructureDataImplChooser);
        SecondStructureDataImplChooser.SetStructureDataImplToChoose("Structure Received E-Doc."::"PDF Mock");
        BindSubscription(SecondStructureDataImplChooser);
        RunStructureReceivedDataStep(EDocument);
        UnbindSubscription(SecondStructureDataImplChooser);

        // [THEN] The extension was asked for the new file, with the preferred implementation of the PDF file format
        Assert.AreEqual(1, SecondStructureDataImplChooser.GetStructureDataImplRequest(RequestEDocumentEntryNo, RequestDataStorageEntryNo, OfferedStructureDataImpl), 'The extension must be asked for the file that replaced the source document.');
        Assert.AreEqual(EDocument."Unstructured Data Entry No.", RequestDataStorageEntryNo, 'The extension must see the file that replaced the source document.');
        Assert.AreEqual("Structure Received E-Doc."::MLLM, OfferedStructureDataImpl, 'The extension must be offered the preferred implementation of the PDF file format.');
    end;

    local procedure CreateReceivedPdfEDocument(EDocService: Record "E-Document Service"; var EDocument: Record "E-Document"; StructureDataImpl: Enum "Structure Received E-Doc.")
    var
        EDocLogRecord: Record "E-Document Log";
        EDocumentProcessing: Codeunit "E-Document Processing";
        EDocumentLog: Codeunit "E-Document Log";
    begin
        LibraryEDoc.CreateInboundEDocument(EDocument, EDocService);
        EDocumentLog.SetBlob('Test.pdf', Enum::"E-Doc. File Format"::PDF, 'Data');
        EDocumentLog.SetFields(EDocument, EDocService);
        EDocLogRecord := EDocumentLog.InsertLog(Enum::"E-Document Service Status"::Imported, Enum::"Import E-Doc. Proc. Status"::Unprocessed);
        EDocument."Structure Data Impl." := StructureDataImpl;
        EDocument."Unstructured Data Entry No." := EDocLogRecord."E-Doc. Data Storage Entry No.";
        EDocument."File Name" := 'Test.pdf';
        EDocument.Modify();
        EDocumentProcessing.ModifyEDocumentProcessingStatus(EDocument, "Import E-Doc. Proc. Status"::Unprocessed);
    end;

    local procedure RunStructureReceivedDataStep(var EDocument: Record "E-Document")
    var
        TempEDocImportParameters: Record "E-Doc. Import Parameters";
        EDocImport: Codeunit "E-Doc. Import";
    begin
        TempEDocImportParameters."Step to Run" := "Import E-Document Steps"::"Structure received data";
        EDocImport.ProcessIncomingEDocument(EDocument, TempEDocImportParameters);
    end;

    #endregion

}
