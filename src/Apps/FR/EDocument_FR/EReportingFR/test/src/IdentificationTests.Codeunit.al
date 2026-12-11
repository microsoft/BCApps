// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument.Formats.Test;

using Microsoft.eServices.EDocument.Formats;
using Microsoft.Foundation.Company;
using Microsoft.Foundation.Registration.Test;
using Microsoft.Sales.Customer;
using Microsoft.Sales.History;

codeunit 148146 "Identification Tests"
{
    Subtype = Test;
    Permissions = tabledata "Company Information" = rimd;

    trigger OnRun()
    begin
    end;

    var
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        Assert: Codeunit Assert;
        EDocHelpers: Codeunit "EDoc. Helpers";
        DialogErrorCodeTok: Label 'Dialog', Locked = true;
        IsInitialized: Boolean;

    [Test]
    procedure CheckSIRENNotEmptyRaisesErrorWhenEmpty()
    var
        CompanyInformation: Record "Company Information";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        // [FEATURE] [AI test]
        // [SCENARIO] CheckSIRENNotEmpty raises error when Registration No. is blank
        Initialize(LibraryRegistrationNo);

        // [GIVEN] Company Information with blank Registration No.
        CompanyInformation.Get();
        CompanyInformation."Registration No." := '';
        CompanyInformation.Modify();

        // [WHEN] CheckSIRENNotEmpty is called
        asserterror EDocHelpers.CheckSIRENNotEmpty();

        // [THEN] Error is raised
        AssertExpectedDialogError(EDocHelpers.GetSIRENRequiredError());
    end;

    [Test]
    procedure CheckSIRETNotEmptyRaisesErrorWhenEmpty()
    var
        CompanyInformation: Record "Company Information";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        // [FEATURE] [AI test]
        // [SCENARIO] CheckSIRETNotEmpty raises error when SIRET is blank
        Initialize(LibraryRegistrationNo);

        // [GIVEN] Company Information with blank SIRET No.
        CompanyInformation.Get();
        CompanyInformation."SIRET No." := '';
        CompanyInformation.Modify();

        // [WHEN] CheckSIRETNotEmpty is called
        asserterror EDocHelpers.CheckSIRETNotEmpty();

        // [THEN] Error is raised
        AssertExpectedDialogError(EDocHelpers.GetSIRETRequiredError());
    end;

    [Test]
    procedure CheckSIRENNotEmptyDoesNotErrorWhenRegistrationNoPresent()
    var
        CompanyInformation: Record "Company Information";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        // [FEATURE] [AI test]
        // [SCENARIO] CheckSIRENNotEmpty succeeds when Registration No. is set
        Initialize(LibraryRegistrationNo);

        // [GIVEN] Company Information with Registration No. set
        CompanyInformation.Get();
        CompanyInformation."Registration No." := '123456789';
        CompanyInformation.Modify();

        // [WHEN] CheckSIRENNotEmpty is called
        // [THEN] No error is raised
        EDocHelpers.CheckSIRENNotEmpty();
    end;

    [Test]
    procedure CheckSIRETNotEmptyDoesNotErrorWhenSIRETPresent()
    var
        CompanyInformation: Record "Company Information";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        // [FEATURE] [AI test]
        // [SCENARIO] CheckSIRETNotEmpty succeeds when SIRET No. is set
        Initialize(LibraryRegistrationNo);

        // [GIVEN] Company Information with SIRET No. set
        CompanyInformation.Get();
        CompanyInformation."SIRET No." := '12345678901234';
        CompanyInformation.Modify();

        // [WHEN] CheckSIRETNotEmpty is called
        // [THEN] No error is raised
        EDocHelpers.CheckSIRETNotEmpty();
    end;

    [Test]
    procedure BuyerSIRENPrefersRegistrationNumber()
    var
        Customer: Record Customer;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Legal registration takes precedence over routing and VAT identifiers.
        Initialize(LibraryRegistrationNo);

        // [GIVEN] Customer "C" with distinct registration, routing and VAT identifiers.
        Customer."Registration Number" := '012345678';
        Customer."FR Electronic Address" := '987654321_001';
        Customer."VAT Registration No." := 'FR12123456789';

        // [WHEN] Resolve the buyer SIREN.
        // [THEN] The registration number takes precedence and retains leading zeroes.
        Assert.AreEqual('012345678', EDocHelpers.GetBuyerSIREN(Customer),
            'The buyer SIREN must come from the registration number and retain leading zeroes.');
    end;

    [Test]
    procedure BuyerSIRENIsExtractedFromRegistrationSIRET()
    var
        Customer: Record Customer;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A registration number containing a SIRET supplies its first nine digits.
        Initialize(LibraryRegistrationNo);

        // [GIVEN] Customer "C" with a registration SIRET and a different routing SIREN.
        Customer."Registration Number" := '01234567800012';
        Customer."FR Electronic Address" := '987654321_001';

        // [WHEN] Resolve the buyer SIREN.
        // [THEN] The first nine registration digits take precedence over routing.
        Assert.AreEqual('012345678', EDocHelpers.GetBuyerSIREN(Customer),
            'A registration SIRET must supply the legal SIREN before routing is considered.');
    end;

    [Test]
    procedure BuyerSIRENFallsBackToElectronicAddress()
    var
        Customer: Record Customer;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] An unusable registration falls back to the routing SIREN without its suffix.
        Initialize(LibraryRegistrationNo);

        // [GIVEN] Customer "C" with an invalid registration and usable routing and VAT identifiers.
        Customer."Registration Number" := '12345678A';
        Customer."FR Electronic Address" := '012345678_001';
        Customer."VAT Registration No." := 'FR12987654321';

        // [WHEN] Resolve the buyer SIREN.
        // [THEN] Routing supplies the SIREN without its suffix and retains leading zeroes.
        Assert.AreEqual('012345678', EDocHelpers.GetBuyerSIREN(Customer),
            'The routing suffix must not be included in the legal SIREN.');
    end;

    [Test]
    procedure BuyerSIRENFallsBackToFrenchVAT()
    var
        Customer: Record Customer;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] French VAT supplies the SIREN when registration and routing cannot.
        Initialize(LibraryRegistrationNo);

        // [GIVEN] Customer "C" with invalid registration and routing and a lowercase, spaced French VAT.
        Customer."Registration Number" := '12345678';
        Customer."FR Electronic Address" := '12345678A_001';
        Customer."VAT Registration No." := 'fr 12 012345678';

        // [WHEN] Resolve the buyer SIREN.
        // [THEN] French VAT supplies the SIREN after normalization and retains leading zeroes.
        Assert.AreEqual('012345678', EDocHelpers.GetBuyerSIREN(Customer),
            'French VAT must supply the SIREN after removing spaces and accepting lowercase FR.');
    end;

    [Test]
    procedure BuyerSIRENIsEmptyWithoutUsableIdentifiers()
    var
        Customer: Record Customer;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Missing or unusable identifiers do not raise an error or produce a legal SIREN.
        Initialize(LibraryRegistrationNo);

        // [GIVEN] Customer "C" with no identifiers.

        // [WHEN] Resolve the buyer SIREN.
        // [THEN] No legal SIREN is returned.
        Assert.AreEqual('', EDocHelpers.GetBuyerSIREN(Customer),
            'An empty customer must not supply a legal SIREN.');

        // [GIVEN] Customer "C" with invalid registration and routing and a non-French VAT.
        Customer."Registration Number" := '12345678A';
        Customer."FR Electronic Address" := '12345678A_001';
        Customer."VAT Registration No." := 'DE12012345678';

        // [WHEN] Resolve the buyer SIREN.
        // [THEN] No legal SIREN is returned.
        Assert.AreEqual('', EDocHelpers.GetBuyerSIREN(Customer),
            'Unusable identifiers and non-French VAT must not supply a legal SIREN.');
    end;

    [Test]
    procedure GlobalBuyerSIRENDoesNotFallBackToRoutingOrVAT()
    var
        Customer: Record Customer;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        ElectronicAddress: Text[250];
    begin
        Initialize(LibraryRegistrationNo);
        LibraryRegistrationNo.SetFeatureEnabled(true);
        Customer."Registration Number" := '012 345 678';
        Customer."FR Electronic Address" := '987654321_001';
        Customer."VAT Registration No." := 'FR12123456789';
        Assert.AreEqual('012345678', EDocHelpers.GetBuyerSIREN(Customer), 'Legal export conversion must preserve leading zeroes.');

        Customer."Registration Number" := '';
        Assert.AreEqual('', EDocHelpers.GetBuyerSIREN(Customer), 'Blank global legal identity must not be inferred from tax or routing identity.');
        Assert.IsTrue(EDocHelpers.GetBuyerElectronicAddress(Customer, ElectronicAddress), 'Explicit routing must remain independent of legal registration.');
        Assert.AreEqual('987654321_001', ElectronicAddress, 'Explicit routing must not change.');
        Customer."Registration Number" := '01234567800012';
        asserterror EDocHelpers.GetBuyerSIREN(Customer);
        Assert.ExpectedError('nine-digit SIREN');
    end;

    [Test]
    procedure GlobalSellerSIRENDoesNotUseEstablishmentOrLegacyIdentity()
    var
        CompanyInformation: Record "Company Information";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        Initialize(LibraryRegistrationNo);
        LibraryRegistrationNo.SetFeatureEnabled(true);
        CompanyInformation.Get();
        CompanyInformation."Registration No." := '987654321';
        CompanyInformation."Registration Number" := '012 345 678';
        CompanyInformation."SIRET No." := '12345678900012';
        CompanyInformation.Modify(false);
        EDocHelpers.CheckSIRENNotEmpty();
        Assert.AreEqual(
            '012345678', EDocHelpers.GetSIRENNo(CompanyInformation.GetRegistrationNumber(), CompanyInformation."SIRET No."),
            'After activation, a different SIRET prefix must not override legal identity.');
        CompanyInformation.TestField("SIRET No.", '12345678900012');
        CompanyInformation.TestField("Registration No.", '987654321');
        CompanyInformation."Registration Number" := '';
        CompanyInformation.Modify(false);
        asserterror EDocHelpers.CheckSIRENNotEmpty();
        Assert.ExpectedError(CompanyInformation.FieldCaption("Registration Number"));
    end;

    [Test]
    procedure GlobalDocumentSIRENUsesStoredValuesIncludingBlanks()
    var
        TempSalesInvoiceHeader: Record "Sales Invoice Header" temporary;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        SourceDocument: RecordRef;
        SIRENNo: Text;
    begin
        Initialize(LibraryRegistrationNo);
        TempSalesInvoiceHeader."Registration Number" := '012 345 678';
        TempSalesInvoiceHeader."Company Registration No." := '001234567';
        SourceDocument.GetTable(TempSalesInvoiceHeader);
        Assert.IsFalse(EDocHelpers.TryGetDocumentSIREN(SourceDocument, false, SIRENNo), 'Disabled feature must preserve legacy format-specific readers.');

        LibraryRegistrationNo.SetFeatureEnabled(true);
        Assert.IsTrue(EDocHelpers.TryGetDocumentSIREN(SourceDocument, false, SIRENNo), 'The posted sales document must supply the buyer legal snapshot.');
        Assert.AreEqual('012345678', SIRENNo, 'Buyer conversion must preserve leading zeroes.');
        Assert.IsTrue(EDocHelpers.TryGetDocumentSIREN(SourceDocument, true, SIRENNo), 'The posted sales document must supply the seller legal snapshot.');
        Assert.AreEqual('001234567', SIRENNo, 'The seller snapshot must remain distinct from the buyer.');

        TempSalesInvoiceHeader."Registration Number" := '';
        TempSalesInvoiceHeader."Company Registration No." := '';
        SourceDocument.GetTable(TempSalesInvoiceHeader);
        Assert.IsTrue(EDocHelpers.TryGetDocumentSIREN(SourceDocument, false, SIRENNo), 'An empty buyer snapshot is still authoritative.');
        Assert.AreEqual('', SIRENNo, 'Empty historical buyer identity must not be filled from current master data.');
        Assert.IsTrue(EDocHelpers.TryGetDocumentSIREN(SourceDocument, true, SIRENNo), 'An empty seller snapshot is still authoritative.');
        Assert.AreEqual('', SIRENNo, 'Empty historical seller identity must not be filled from current master data.');
    end;

    local procedure AssertExpectedDialogError(ExpectedErrorText: Text)
    begin
        Assert.ExpectedError(ExpectedErrorText);
        Assert.ExpectedErrorCode(DialogErrorCodeTok);
    end;

    local procedure Initialize(var LibraryRegistrationNo: Codeunit "Library - Registration No.")
    begin
        LibraryRegistrationNo.SetFeatureEnabled(false);
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Identification Tests");
        LibrarySetupStorage.Restore();
        if IsInitialized then
            exit;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Identification Tests");
        LibrarySetupStorage.SaveCompanyInformation();
        IsInitialized := true;
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Identification Tests");
    end;
}
