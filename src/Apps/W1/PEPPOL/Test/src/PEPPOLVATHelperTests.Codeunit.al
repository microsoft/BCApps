// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Peppol.Test;

using Microsoft.Finance.VAT.Clause;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.Enums;
using Microsoft.Foundation.ExtendedText;
using Microsoft.Peppol;
using Microsoft.Sales.History;
using System.Globalization;

codeunit 139237 "PEPPOL VAT Helper Tests"
{
    Subtype = Test;
    TestType = UnitTest;

    var
        Assert: Codeunit Assert;
        LibraryRandom: Codeunit "Library - Random";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryERM: Codeunit "Library - ERM";

    [Test]
    procedure GetVATClauseInfoReturnsVATEXCodeAndDescription()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        VATClause: Record "VAT Clause";
        PEPPOLVATHelper: Codeunit "PEPPOL VAT Helper";
        DocumentHeader: RecordRef;
        VATEXCode: Text;
        VATClauseDescription: Text;
    begin
        // [SCENARIO] GetVATClauseInfo returns VATEX Code and Description when VAT Posting Setup and VAT Clause exist
        // [GIVEN] A VAT Posting Setup with a VAT Clause that has a VATEX Code
        CreateVATPostingSetupWithVATClause(VATPostingSetup, VATClause);
        GetSalesInvoiceHeader(DocumentHeader, '');

        // [WHEN] GetVATClauseInfo is called
        PEPPOLVATHelper.GetVATClauseInfo(VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group", DocumentHeader, VATEXCode, VATClauseDescription);

        // [THEN] VATEX Code and Description are returned, without a trailing space for the blank Description 2
        Assert.AreEqual(VATClause."VATEX Code", VATEXCode, 'VATEX Code mismatch');
        Assert.AreEqual(VATClause.Description, VATClauseDescription, 'VAT Clause Description mismatch');
    end;

    [Test]
    procedure GetVATClauseInfoReturnsEmptyWhenVATClauseCodeIsBlank()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PEPPOLVATHelper: Codeunit "PEPPOL VAT Helper";
        DocumentHeader: RecordRef;
        VATEXCode: Text;
        VATClauseDescription: Text;
    begin
        // [SCENARIO] GetVATClauseInfo returns empty when VAT Posting Setup exists but VAT Clause Code is blank
        // [GIVEN] A VAT Posting Setup with no VAT Clause Code
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, Enum::"Tax Calculation Type"::"Normal VAT", LibraryRandom.RandInt(25));
        GetSalesInvoiceHeader(DocumentHeader, '');

        // [WHEN] GetVATClauseInfo is called
        PEPPOLVATHelper.GetVATClauseInfo(VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group", DocumentHeader, VATEXCode, VATClauseDescription);

        // [THEN] Both values are empty
        Assert.AreEqual('', VATEXCode, 'VATEX Code should be empty');
        Assert.AreEqual('', VATClauseDescription, 'VAT Clause Description should be empty');
    end;

    [Test]
    procedure GetVATClauseInfoReturnsEmptyWhenVATClauseNotFound()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PEPPOLVATHelper: Codeunit "PEPPOL VAT Helper";
        DocumentHeader: RecordRef;
        VATEXCode: Text;
        VATClauseDescription: Text;
    begin
        // [SCENARIO] GetVATClauseInfo returns empty when VAT Clause record does not exist
        // [GIVEN] A VAT Posting Setup with a non-existing VAT Clause Code
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, Enum::"Tax Calculation Type"::"Normal VAT", LibraryRandom.RandInt(25));
        VATPostingSetup."VAT Clause Code" := CopyStr(LibraryUtility.GenerateRandomCode20(VATPostingSetup.FieldNo("VAT Clause Code"), Database::"VAT Posting Setup"), 1, MaxStrLen(VATPostingSetup."VAT Clause Code"));
        VATPostingSetup.Modify();
        GetSalesInvoiceHeader(DocumentHeader, '');

        // [WHEN] GetVATClauseInfo is called
        PEPPOLVATHelper.GetVATClauseInfo(VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group", DocumentHeader, VATEXCode, VATClauseDescription);

        // [THEN] Both values are empty
        Assert.AreEqual('', VATEXCode, 'VATEX Code should be empty');
        Assert.AreEqual('', VATClauseDescription, 'VAT Clause Description should be empty');
    end;

    [Test]
    procedure GetVATClauseInfoReturnsDescription2()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        VATClause: Record "VAT Clause";
        PEPPOLVATHelper: Codeunit "PEPPOL VAT Helper";
        DocumentHeader: RecordRef;
        VATEXCode: Text;
        VATClauseDescription: Text;
    begin
        // [SCENARIO 15855] GetVATClauseInfo returns both descriptions of the VAT Clause
        // [GIVEN] A VAT Posting Setup with a VAT Clause with Description "D1" and Description 2 "D2"
        CreateVATPostingSetupWithVATClause(VATPostingSetup, VATClause);
        SetDescription2(VATClause);

        // [GIVEN] A posted sales invoice
        GetSalesInvoiceHeader(DocumentHeader, '');

        // [WHEN] GetVATClauseInfo is called for the document
        PEPPOLVATHelper.GetVATClauseInfo(VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group", DocumentHeader, VATEXCode, VATClauseDescription);

        // [THEN] The text is "D1 D2"
        Assert.AreEqual(VATClause."VATEX Code", VATEXCode, 'VATEX Code mismatch');
        Assert.AreEqual(VATClause.Description + ' ' + VATClause."Description 2", VATClauseDescription, 'VAT Clause text mismatch');
    end;

    [Test]
    procedure GetVATClauseInfoReturnsTranslatedDescriptions()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        VATClause: Record "VAT Clause";
        VATClauseTranslation: Record "VAT Clause Translation";
        PEPPOLVATHelper: Codeunit "PEPPOL VAT Helper";
        DocumentHeader: RecordRef;
        VATEXCode: Text;
        VATClauseDescription: Text;
    begin
        // [SCENARIO 15855] GetVATClauseInfo returns both translated descriptions in the language of the document
        // [GIVEN] A VAT Posting Setup with a VAT Clause with Description "D1" and Description 2 "D2"
        CreateVATPostingSetupWithVATClause(VATPostingSetup, VATClause);
        SetDescription2(VATClause);

        // [GIVEN] A translation of the VAT Clause for language "L" with descriptions "T1" and "T2"
        CreateVATClauseTranslation(VATClauseTranslation, VATClause);

        // [GIVEN] A posted sales invoice with language "L"
        GetSalesInvoiceHeader(DocumentHeader, VATClauseTranslation."Language Code");

        // [WHEN] GetVATClauseInfo is called for the document
        PEPPOLVATHelper.GetVATClauseInfo(VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group", DocumentHeader, VATEXCode, VATClauseDescription);

        // [THEN] The text is "T1 T2"
        Assert.AreEqual(VATClause."VATEX Code", VATEXCode, 'VATEX Code mismatch');
        Assert.AreEqual(VATClauseTranslation.Description + ' ' + VATClauseTranslation."Description 2", VATClauseDescription, 'VAT Clause text mismatch');
    end;

    [Test]
    procedure GetVATClauseInfoReturnsTextByDocumentType()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        VATClause: Record "VAT Clause";
        VATClauseByDocType: Record "VAT Clause by Doc. Type";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        PEPPOLVATHelper: Codeunit "PEPPOL VAT Helper";
        DocumentHeader: RecordRef;
        VATEXCode: Text;
        VATClauseDescription: Text;
    begin
        // [SCENARIO 15855] GetVATClauseInfo returns the text from VAT Clauses by Document Type for the type of the document
        // [GIVEN] A VAT Posting Setup with a VAT Clause with Description "D1" and Description 2 "D2"
        CreateVATPostingSetupWithVATClause(VATPostingSetup, VATClause);
        SetDescription2(VATClause);

        // [GIVEN] A text for credit memos with descriptions "C1" and "C2"
        VATClauseByDocType."VAT Clause Code" := VATClause.Code;
        VATClauseByDocType."Document Type" := VATClauseByDocType."Document Type"::"Credit Memo";
        VATClauseByDocType.Description := GenerateDescription();
        VATClauseByDocType."Description 2" := GenerateDescription();
        VATClauseByDocType.Insert();

        // [GIVEN] A posted sales credit memo
        DocumentHeader.GetTable(SalesCrMemoHeader);

        // [WHEN] GetVATClauseInfo is called for the document
        PEPPOLVATHelper.GetVATClauseInfo(VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group", DocumentHeader, VATEXCode, VATClauseDescription);

        // [THEN] The text is "C1 C2"
        Assert.AreEqual(VATClause."VATEX Code", VATEXCode, 'VATEX Code mismatch');
        Assert.AreEqual(VATClauseByDocType.Description + ' ' + VATClauseByDocType."Description 2", VATClauseDescription, 'VAT Clause text mismatch');
    end;

    [Test]
    procedure GetVATClauseInfoReturnsExtendedText()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        VATClause: Record "VAT Clause";
        ExtendedTextHeader: Record "Extended Text Header";
        ExtendedTextLine: Record "Extended Text Line";
        PEPPOLVATHelper: Codeunit "PEPPOL VAT Helper";
        DocumentHeader: RecordRef;
        VATEXCode: Text;
        VATClauseDescription: Text;
    begin
        // [SCENARIO 15855] GetVATClauseInfo returns the extended text of the VAT Clause if there is one for the document
        // [GIVEN] A VAT Posting Setup with a VAT Clause with Description "D1" and Description 2 "D2"
        CreateVATPostingSetupWithVATClause(VATPostingSetup, VATClause);
        SetDescription2(VATClause);

        // [GIVEN] An extended text "E" of the VAT Clause for sales invoices
        ExtendedTextHeader."Table Name" := ExtendedTextHeader."Table Name"::"VAT Clause";
        ExtendedTextHeader."No." := VATClause.Code;
        ExtendedTextHeader."Text No." := 1;
        ExtendedTextHeader."All Language Codes" := true;
        ExtendedTextHeader."Sales Invoice" := true;
        ExtendedTextHeader.Insert();
        ExtendedTextLine."Table Name" := ExtendedTextHeader."Table Name";
        ExtendedTextLine."No." := ExtendedTextHeader."No.";
        ExtendedTextLine."Text No." := ExtendedTextHeader."Text No.";
        ExtendedTextLine."Line No." := 10000;
        ExtendedTextLine.Text := CopyStr(GenerateDescription(), 1, MaxStrLen(ExtendedTextLine.Text));
        ExtendedTextLine.Insert();

        // [GIVEN] A posted sales invoice
        GetSalesInvoiceHeader(DocumentHeader, '');

        // [WHEN] GetVATClauseInfo is called for the document
        PEPPOLVATHelper.GetVATClauseInfo(VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group", DocumentHeader, VATEXCode, VATClauseDescription);

        // [THEN] The text is "E"
        Assert.AreEqual(VATClause."VATEX Code", VATEXCode, 'VATEX Code mismatch');
        Assert.AreEqual(ExtendedTextLine.Text, VATClauseDescription, 'VAT Clause text mismatch');
    end;

#if not CLEAN30
    [Test]
    procedure GetVATClauseInfoWithLanguageCodeReturnsTranslatedDescription()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        VATClause: Record "VAT Clause";
        VATClauseTranslation: Record "VAT Clause Translation";
        PEPPOLVATHelper: Codeunit "PEPPOL VAT Helper";
        VATEXCode: Text;
        VATClauseDescription: Text;
    begin
        // [SCENARIO] GetVATClauseInfo returns translated description when a translation exists for the given language
        // [GIVEN] A VAT Posting Setup with a VAT Clause that has a translation
        CreateVATPostingSetupWithVATClause(VATPostingSetup, VATClause);
        CreateVATClauseTranslation(VATClauseTranslation, VATClause);

        // [WHEN] GetVATClauseInfo is called with the translation language
#pragma warning disable AL0432
        PEPPOLVATHelper.GetVATClauseInfo(VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group", VATClauseTranslation."Language Code", VATEXCode, VATClauseDescription);
#pragma warning restore AL0432

        // [THEN] Translated description is returned
        Assert.AreEqual(VATClause."VATEX Code", VATEXCode, 'VATEX Code mismatch');
        Assert.AreEqual(VATClauseTranslation.Description, VATClauseDescription, 'Should return translated description');
    end;
#endif

    local procedure CreateVATPostingSetupWithVATClause(var VATPostingSetup: Record "VAT Posting Setup"; var VATClause: Record "VAT Clause")
    begin
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, Enum::"Tax Calculation Type"::"Normal VAT", LibraryRandom.RandInt(25));
        VATClause.Init();
        VATClause.Code := CopyStr(LibraryUtility.GenerateRandomCode20(VATClause.FieldNo(Code), Database::"VAT Clause"), 1, MaxStrLen(VATClause.Code));
        VATClause.Description := CopyStr(LibraryUtility.GenerateRandomAlphabeticText(50, 0), 1, MaxStrLen(VATClause.Description));
        VATClause."VATEX Code" := CopyStr(LibraryUtility.GenerateRandomAlphabeticText(10, 0), 1, MaxStrLen(VATClause."VATEX Code"));
        VATClause.Insert();
        VATPostingSetup."VAT Clause Code" := VATClause.Code;
        VATPostingSetup.Modify();
    end;

    local procedure CreateVATClauseTranslation(var VATClauseTranslation: Record "VAT Clause Translation"; VATClause: Record "VAT Clause")
    var
        Language: Record Language;
    begin
        Language.Init();
        Language.Code := CopyStr(LibraryUtility.GenerateRandomCode(Language.FieldNo(Code), Database::Language), 1, MaxStrLen(Language.Code));
        Language.Name := Language.Code;
        Language.Insert();
        VATClauseTranslation.Init();
        VATClauseTranslation."VAT Clause Code" := VATClause.Code;
        VATClauseTranslation."Language Code" := Language.Code;
        VATClauseTranslation.Description := GenerateDescription();
        VATClauseTranslation."Description 2" := GenerateDescription();
        VATClauseTranslation.Insert();
    end;

    local procedure SetDescription2(var VATClause: Record "VAT Clause")
    begin
        VATClause."Description 2" := GenerateDescription();
        VATClause.Modify();
    end;

    local procedure GenerateDescription(): Text[50]
    begin
        exit(CopyStr(LibraryUtility.GenerateRandomAlphabeticText(50, 0), 1, 50));
    end;

    local procedure GetSalesInvoiceHeader(var DocumentHeader: RecordRef; LanguageCode: Code[10])
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        SalesInvoiceHeader."Language Code" := LanguageCode;
        DocumentHeader.GetTable(SalesInvoiceHeader);
    end;
}
