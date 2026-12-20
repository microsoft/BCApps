// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Finance.Core;
#if not CLEAN30
using Microsoft.Finance.GeneralLedger.Reports;
#endif
using Microsoft.Finance.VAT.Reporting;
using Microsoft.Foundation.Company;
using Microsoft.Foundation.Reporting;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Service.Document;
using System.Environment.Configuration;

codeunit 148175 "FI Company Documents Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        FICompanyDocumentsHandler: Codeunit "FI Company Feature Handler";
        FICompanyDocumentRouting: Codeunit "FI Company Document Routing";

    [Test]
    procedure RegistrationUsesFinnishIdentity()
    var
        CompanyInformation: Record "Company Information";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] Finnish registration values are distinct from the worldwide registration number.
        Initialize();

        // [GIVEN] Company "C" has different Finnish and worldwide registrations.
        CompanyInformation."Registration No." := 'WORLDWIDE';
        CompanyInformation.SetRegistrationInformation('1234567-8', 'Helsinki');

        // [WHEN] The shared registration getter is called.
        // [THEN] It returns the Finnish business identity and its field caption.
        Assert.AreEqual('1234567-8', CompanyInformation.GetRegistrationNumber(true), 'Incorrect Finnish registration.');
        Assert.AreEqual(GetIdentityCaption(CompanyInformation), CompanyInformation.GetRegistrationNumberLbl(), 'Incorrect registration caption.');
        ReleaseCompanyDocumentsFeature();
    end;

    [Test]
    procedure RegistrationInitializationPreservesBothFields()
    var
        CompanyInformation: Record "Company Information";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] Shared initialization populates both moved fields without replacing the postal city.
        Initialize();

        // [GIVEN] Company "C" has a postal city different from its registered office.
        CompanyInformation.City := 'Espoo';

        // [WHEN] Finnish registration information is initialized.
        CompanyInformation.SetRegistrationInformation('1234567-8', 'Helsinki');

        // [THEN] Both fields are validated without replacing the postal city.
        VerifyRegistrationInitialization(CompanyInformation);
        ReleaseCompanyDocumentsFeature();
    end;

#if not CLEAN30
    [Test]
    procedure LegacyRegistrationInitializationValidatesBothFields()
    var
        CompanyInformation: Record "Company Information";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] Legacy initialization preserves field validation when company documents are disabled.
        Initialize();

        // [GIVEN] Company "C" has a different postal city and company documents are disabled.
        CompanyInformation.City := 'Espoo';
        FICompanyDocumentsHandler.SetEnabled(false);

        // [WHEN] Legacy registration information is initialized.
        CompanyInformation.SetRegistrationInformation('1234567-8', 'Helsinki');

        // [THEN] Both fields are validated without replacing the postal city.
        VerifyRegistrationInitialization(CompanyInformation);
        ReleaseCompanyDocumentsFeature();
    end;

    [Test]
    procedure RegistrationProviderWorksWithDocumentsDisabled()
    var
        CompanyInformation: Record "Company Information";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] Shared Finnish identity remains available independently of company documents.
        Initialize();

        // [GIVEN] Company "C" has different worldwide registration and postal city values.
        CompanyInformation."Registration No." := 'WORLDWIDE';
        CompanyInformation.City := 'Espoo';

        // [GIVEN] Documents are disabled in FI Core; source routing stays enabled to bypass legacy initialization.
        FICompanyDocumentsHandler.SetCoreEnabled(false);

        // [WHEN] Finnish identity is initialized and validated through the extension provider.
        CompanyInformation.SetRegistrationInformation('1234567-8', 'Helsinki');
        CompanyInformation.TestRegistrationNumber(true);

        // [THEN] Both fields, registration getters and captions use Finnish identity.
        VerifyRegistrationProvider(CompanyInformation);
        ReleaseCompanyDocumentsFeature();
    end;

    [Test]
    procedure BlankIdentityFailsValidationWithDocumentsDisabled()
    var
        CompanyInformation: Record "Company Information";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] Disabling company documents does not bypass mandatory Finnish identity validation.
        Initialize();

        // [GIVEN] Company "C" has only a worldwide registration; source routing bypasses legacy validation.
        CompanyInformation."Registration No." := 'WORLDWIDE';
        FICompanyDocumentsHandler.SetCoreEnabled(false);
        CompanyInformation.SetRegistrationInformation('', 'Helsinki');

        // [WHEN] Mandatory registration is validated through the extension provider.
        asserterror CompanyInformation.TestRegistrationNumber(true);

        // [THEN] Validation identifies the missing business identity rather than a missing provider.
        Assert.ExpectedError('Business Identity Code');
        Assert.ExpectedErrorCode('TestField');
        ReleaseCompanyDocumentsFeature();
    end;
#endif

    [Test]
    procedure BlankIdentityFailsRegistrationValidation()
    var
        CompanyInformation: Record "Company Information";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] A worldwide registration number cannot satisfy mandatory Finnish business identity.
        Initialize();

        // [GIVEN] Company "C" has only a worldwide registration.
        CompanyInformation."Registration No." := 'WORLDWIDE';
        CompanyInformation.SetRegistrationInformation('', 'Helsinki');

        // [WHEN] Mandatory registration is validated.
        asserterror CompanyInformation.TestRegistrationNumber(true);

        // [THEN] Validation identifies the missing business identity.
        Assert.ExpectedError('Business Identity Code');
        Assert.ExpectedErrorCode('TestField');
        ReleaseCompanyDocumentsFeature();
    end;

    [Test]
    procedure SalesLegalStatementForThreePartyTrade()
    var
        SalesHeader: Record "Sales Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] An open three-party document prints the Finnish legal statement.
        Initialize();

        // [GIVEN] Document "D" is an EU three-party trade.
        SalesHeader."EU 3-Party Trade" := true;

        // [WHEN] Its legal statement is requested.
        // [THEN] The document field caption is returned.
        Assert.AreEqual(SalesHeader.FieldCaption("EU 3-Party Trade"), SalesHeader.GetLegalStatement(), 'Incorrect legal statement.');
        ReleaseCompanyDocumentsFeature();
    end;

    [Test]
    procedure SalesLegalStatementBlankForOrdinaryTrade()
    var
        SalesHeader: Record "Sales Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] An ordinary open document does not print the three-party legal statement.
        Initialize();

        // [GIVEN] Document "D" is not an EU three-party trade.
        SalesHeader."EU 3-Party Trade" := false;

        // [WHEN] Its legal statement is requested.
        // [THEN] No legal statement is returned.
        Assert.AreEqual('', SalesHeader.GetLegalStatement(), 'Unexpected legal statement.');
        ReleaseCompanyDocumentsFeature();
    end;

    [Test]
    procedure PostedLegalStatementForThreePartyTrade()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] A posted three-party invoice prints the Finnish legal statement.
        Initialize();

        // [GIVEN] Invoice "I" is an EU three-party trade.
        SalesInvoiceHeader."EU 3-Party Trade" := true;

        // [WHEN] Its legal statement is requested.
        // [THEN] The invoice field caption is returned.
        Assert.AreEqual(SalesInvoiceHeader.FieldCaption("EU 3-Party Trade"), SalesInvoiceHeader.GetLegalStatement(), 'Incorrect posted legal statement.');
        ReleaseCompanyDocumentsFeature();
    end;

    [Test]
    procedure PostedLegalStatementBlankForOrdinaryTrade()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] An ordinary posted invoice has no Finnish legal statement.
        Initialize();

        // [GIVEN] Invoice "I" is not an EU three-party trade.
        SalesInvoiceHeader."EU 3-Party Trade" := false;

        // [WHEN] Its legal statement is requested.
        // [THEN] No legal statement is returned.
        Assert.AreEqual('', SalesInvoiceHeader.GetLegalStatement(), 'Unexpected posted legal statement.');
        ReleaseCompanyDocumentsFeature();
    end;

    [Test]
    procedure LegacyDefaultUsesStandardServiceReport()
    var
        ReportSelections: Record "Report Selections";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] An uncustomized legacy service quote routes to the standard report and Finnish layout.
        Initialize();

        // [GIVEN] The default quote selection uses the legacy report.
        CreateQuoteSelection(ReportSelections, '1', 13414);

        // [WHEN] Company documents are prepared.
        FICompanyDocumentRouting.PrepareCompanyDocuments();

        // [THEN] The standard report uses the FI Core rendering layout.
        ReportSelections.Get(ReportSelections.Usage::"SM.Quote", '1');
        Assert.AreEqual(Report::"Service Quote", ReportSelections."Report ID", 'Legacy report was not replaced.');
        Assert.AreEqual('FIServiceQuote', ReportSelections."Report Layout Name", 'Incorrect service layout.');
        Assert.AreEqual(GetFICoreAppId(), ReportSelections."Report Layout AppID", 'Incorrect layout owner.');
        ReleaseCompanyDocumentsFeature();
    end;

    [Test]
    procedure CustomerReportSelectionIsPreserved()
    var
        ReportSelections: Record "Report Selections";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] Preparation does not replace a customer's nonlegacy report choice.
        Initialize();

        // [GIVEN] A customer selected another installed report.
        CreateQuoteSelection(ReportSelections, '1', Report::"Service Order");

        // [WHEN] Company documents are prepared.
        FICompanyDocumentRouting.PrepareCompanyDocuments();

        // [THEN] The customer's report remains selected.
        ReportSelections.Get(ReportSelections.Usage::"SM.Quote", '1');
        Assert.AreEqual(Report::"Service Order", ReportSelections."Report ID", 'Customer report was replaced.');
        ReleaseCompanyDocumentsFeature();
    end;

    [Test]
    procedure ExplicitServiceLayoutIsPreserved()
    var
        ReportSelections: Record "Report Selections";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] Preparation preserves an explicitly selected service rendering layout.
        Initialize();

        // [GIVEN] The standard service quote has an explicit layout choice.
        CreateQuoteSelection(ReportSelections, '1', Report::"Service Quote");
        ReportSelections."Report Layout Name" := 'CustomerServiceQuote';
        ReportSelections.Modify();

        // [WHEN] Company documents are prepared.
        FICompanyDocumentRouting.PrepareCompanyDocuments();

        // [THEN] The explicit layout is not overwritten.
        ReportSelections.Get(ReportSelections.Usage::"SM.Quote", '1');
        Assert.AreEqual('CustomerServiceQuote', ReportSelections."Report Layout Name", 'Customer layout was overwritten.');
        ReleaseCompanyDocumentsFeature();
    end;

    [Test]
    procedure ExplicitEmailBodyIsPreserved()
    var
        ReportSelections: Record "Report Selections";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] Preparation preserves a service email-body layout.
        Initialize();

        // [GIVEN] The standard service quote has an explicit email-body choice.
        CreateQuoteSelection(ReportSelections, '1', Report::"Service Quote");
        ReportSelections."Email Body Layout Name" := 'CustomerEmailBody';
        ReportSelections.Modify();

        // [WHEN] Company documents are prepared.
        FICompanyDocumentRouting.PrepareCompanyDocuments();

        // [THEN] The email-body layout is not overwritten.
        ReportSelections.Get(ReportSelections.Usage::"SM.Quote", '1');
        Assert.AreEqual('CustomerEmailBody', ReportSelections."Email Body Layout Name", 'Email layout was overwritten.');
        ReleaseCompanyDocumentsFeature();
    end;

    [Test]
    procedure RepeatedPreparationIsIdempotent()
    var
        ReportSelections: Record "Report Selections";
        TenantReportLayoutSelection: Record "Tenant Report Layout Selection";
        EmptyGuid: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] Repeating preparation neither duplicates defaults nor changes the migrated selection.
        Initialize();

        // [GIVEN] A legacy default is prepared once.
        CreateQuoteSelection(ReportSelections, '1', 13414);
        FICompanyDocumentRouting.PrepareCompanyDocuments();

        // [WHEN] Preparation runs again.
        FICompanyDocumentRouting.PrepareCompanyDocuments();

        // [THEN] The standard report and one default layout remain.
        ReportSelections.Get(ReportSelections.Usage::"SM.Quote", '1');
        Assert.AreEqual(Report::"Service Quote", ReportSelections."Report ID", 'Repeated preparation changed routing.');
        TenantReportLayoutSelection.Get(Report::"Service Quote", CompanyName(), EmptyGuid);
        Assert.AreEqual('FIServiceQuote', TenantReportLayoutSelection."Layout Name", 'Repeated preparation changed the default.');
        ReleaseCompanyDocumentsFeature();
    end;

    [Test]
    procedure MissingSelectionIsNotInvented()
    var
        ReportSelections: Record "Report Selections";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] Preparation does not invent a report selection that a company has removed.
        Initialize();

        // [GIVEN] Company "C" has no default service quote selection.
        // [WHEN] Company documents are prepared.
        FICompanyDocumentRouting.PrepareCompanyDocuments();

        // [THEN] No default selection is inserted.
        Assert.IsFalse(ReportSelections.Get(ReportSelections.Usage::"SM.Quote", '1'), 'Missing selection was recreated.');
        ReleaseCompanyDocumentsFeature();
    end;

    [Test]
    procedure ExplicitTenantDefaultIsPreserved()
    var
        TenantReportLayoutSelection: Record "Tenant Report Layout Selection";
        EmptyGuid: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] An explicitly selected tenant layout takes precedence over Finnish defaults.
        Initialize();

        // [GIVEN] Company "C" already has an explicit price-list layout.
        TenantReportLayoutSelection."Report ID" := 715;
        TenantReportLayoutSelection."Company Name" := CompanyName();
        TenantReportLayoutSelection."Layout Name" := 'CustomerPriceList';
        TenantReportLayoutSelection.Insert();

        // [WHEN] Company documents are prepared.
        FICompanyDocumentRouting.PrepareCompanyDocuments();

        // [THEN] The explicit tenant layout is preserved.
        TenantReportLayoutSelection.Get(715, CompanyName(), EmptyGuid);
        Assert.AreEqual('CustomerPriceList', TenantReportLayoutSelection."Layout Name", 'Tenant default was overwritten.');
        ReleaseCompanyDocumentsFeature();
    end;

#if CLEAN30
    [Test]
    procedure CustomLegacySelectionBlocksCleanUpgrade()
    var
        ReportSelections: Record "Report Selections";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] CLEAN upgrade rejects rather than silently discards a customized legacy selection.
        Initialize();

        // [GIVEN] A legacy service quote has a customer layout.
        CreateQuoteSelection(ReportSelections, '1', 13414);
        ReportSelections."Report Layout Name" := 'CustomerLegacyQuote';
        ReportSelections.Modify();

        // [WHEN] Company documents are prepared.
        asserterror FICompanyDocumentRouting.PrepareCompanyDocuments();

        // [THEN] Upgrade requests explicit migration of the legacy selection.
        Assert.ExpectedError('still uses legacy Finnish service report');
        Assert.ExpectedErrorCode('Dialog');
        ReleaseCompanyDocumentsFeature();
    end;

    [Test]
    procedure SecondaryLegacySelectionBlocksCleanUpgrade()
    var
        ReportSelections: Record "Report Selections";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] CLEAN upgrade detects legacy selections outside the default sequence.
        Initialize();

        // [GIVEN] A secondary service quote selection still uses the legacy report.
        CreateQuoteSelection(ReportSelections, '2', 13414);

        // [WHEN] Company documents are prepared.
        asserterror FICompanyDocumentRouting.PrepareCompanyDocuments();

        // [THEN] The secondary legacy selection is reported.
        Assert.ExpectedError('sequence 2');
        Assert.ExpectedErrorCode('Dialog');
        ReleaseCompanyDocumentsFeature();
    end;
#else
    [Test]
    procedure DisabledFeatureKeepsLegacyRegistration()
    var
        CompanyInformation: Record "Company Information";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] Disabling the independent key preserves the legacy registration getter.
        Initialize();

        // [GIVEN] Company "C" has Finnish registration data and the feature is disabled.
        CompanyInformation.SetRegistrationInformation('1234567-8', 'Helsinki');
        FICompanyDocumentsHandler.SetEnabled(false);

        // [WHEN] Its registration is requested.
        // [THEN] The legacy Finnish value is still available.
        Assert.AreEqual('1234567-8', CompanyInformation.GetRegistrationNumber(), 'Legacy registration changed.');
        ReleaseCompanyDocumentsFeature();
    end;

    [Test]
    procedure CompanyDocumentsOverrideDoesNotEnableGLRegister()
    var
        FICoreFeatureManagement: Codeunit "FI Core Feature Management";
        FIGLRegisterFeatureHandler: Codeunit "FI GLRegister Feature Handler";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] Enabling company documents does not enable the independent G/L Register feature.
        Initialize();

        // [GIVEN] The independent G/L Register feature is disabled.
        FIGLRegisterFeatureHandler.SetEnabled(false);
        BindSubscription(FIGLRegisterFeatureHandler);

        // [WHEN] Both features are queried.
        // [THEN] Only company documents are enabled.
        Assert.IsTrue(FICoreFeatureManagement.IsCompanyDocumentsEnabled(), 'Company documents were not enabled.');
        Assert.IsFalse(FICoreFeatureManagement.IsGLRegisterEnabled(), 'G/L Register was incorrectly enabled.');
        UnbindSubscription(FIGLRegisterFeatureHandler);
        ReleaseCompanyDocumentsFeature();
    end;
#endif

    [Test]
    procedure CompanyDocumentsOverrideDoesNotEnableVIES()
    var
        FICoreFeatureManagement: Codeunit "FI Core Feature Management";
        FICoreVIESDeclarationFeature: Codeunit "FICore VIES Decl. Feature";
        FIVIESFeatureHandler: Codeunit "FI VIES Feature Handler";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] Enabling company documents does not enable the independent VAT-VIES feature.
        Initialize();

        // [GIVEN] The VAT-VIES feature is disabled.
        FIVIESFeatureHandler.SetEnabled(false);

        // [WHEN] Both features are queried.
        // [THEN] Only company documents are enabled.
        Assert.IsTrue(FICoreFeatureManagement.IsCompanyDocumentsEnabled(), 'Company documents were not enabled.');
        Assert.IsFalse(FICoreVIESDeclarationFeature.IsEnabled(), 'VAT-VIES was incorrectly enabled.');
        ReleaseCompanyDocumentsFeature();
    end;

    local procedure Initialize()
    var
        ReportSelections: Record "Report Selections";
        TenantReportLayoutSelection: Record "Tenant Report Layout Selection";
        ReportLayoutSelection: Record "Report Layout Selection";
    begin
        Clear(FICompanyDocumentsHandler);
        FICompanyDocumentsHandler.SetEnabled(true);
        BindSubscription(FICompanyDocumentsHandler);
        ReportSelections.SetRange(Usage, ReportSelections.Usage::"SM.Quote");
        ReportSelections.DeleteAll();
        TenantReportLayoutSelection.SetFilter("Report ID", '715|13414|5902');
        TenantReportLayoutSelection.SetFilter("Company Name", '%1|%2', CompanyName(), '');
        TenantReportLayoutSelection.DeleteAll();
        ReportLayoutSelection.SetFilter("Report ID", '715|13414|5902');
        ReportLayoutSelection.SetRange("Company Name", CompanyName());
        ReportLayoutSelection.DeleteAll();
    end;

    local procedure ReleaseCompanyDocumentsFeature()
    begin
        UnbindSubscription(FICompanyDocumentsHandler);
    end;

#if not CLEAN30
    local procedure VerifyRegistrationProvider(CompanyInformation: Record "Company Information")
    begin
        VerifyRegistrationInitialization(CompanyInformation);
        Assert.AreEqual('1234567-8', CompanyInformation.GetRegistrationNumber(true), 'Incorrect provider registration.');
        Assert.AreEqual('1234567-8', CompanyInformation.GetRegistrationNumber(), 'Incorrect shared registration.');
        Assert.AreEqual(GetIdentityCaption(CompanyInformation), CompanyInformation.GetRegistrationNumberLbl(), 'Incorrect registration caption.');
    end;
#endif

    local procedure VerifyRegistrationInitialization(CompanyInformation: Record "Company Information")
    var
        CompanyInformationRef: RecordRef;
        IdentityField: FieldRef;
        CityField: FieldRef;
        BusinessIdentityCodeValidationCount: Integer;
        RegisteredHomeCityValidationCount: Integer;
    begin
        CompanyInformationRef.GetTable(CompanyInformation);
        IdentityField := CompanyInformationRef.Field(13401);
        CityField := CompanyInformationRef.Field(13402);
        Assert.AreEqual('1234567-8', Format(IdentityField.Value), 'Incorrect business identity.');
        Assert.AreEqual('Helsinki', Format(CityField.Value), 'Incorrect registered office.');
        Assert.AreEqual('Espoo', CompanyInformation.City, 'Postal city was replaced.');
        FICompanyDocumentsHandler.GetValidationCounts(BusinessIdentityCodeValidationCount, RegisteredHomeCityValidationCount);
        Assert.AreEqual(1, BusinessIdentityCodeValidationCount, 'Business identity field was not validated exactly once.');
        Assert.AreEqual(1, RegisteredHomeCityValidationCount, 'Registered office field was not validated exactly once.');
    end;

    local procedure CreateQuoteSelection(var ReportSelections: Record "Report Selections"; Sequence: Code[10]; ReportId: Integer)
    begin
        ReportSelections.Init();
        ReportSelections.Usage := ReportSelections.Usage::"SM.Quote";
        ReportSelections.Sequence := Sequence;
        ReportSelections."Report ID" := ReportId;
        ReportSelections.Insert();
    end;

    local procedure GetIdentityCaption(CompanyInformation: Record "Company Information"): Text
    var
        CompanyInformationRef: RecordRef;
        IdentityField: FieldRef;
    begin
        CompanyInformationRef.GetTable(CompanyInformation);
        IdentityField := CompanyInformationRef.Field(13401);
        exit(IdentityField.Caption());
    end;

    local procedure GetFICoreAppId(): Guid
    begin
        exit('8038abf4-6fc9-4212-ac03-1137b06ca8ca');
    end;
}
