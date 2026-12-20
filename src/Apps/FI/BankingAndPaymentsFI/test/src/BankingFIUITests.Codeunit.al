// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Payment;

using Microsoft.Bank.BankAccount;
using Microsoft.Bank.Setup;
using Microsoft.Finance.RoleCenters;
using Microsoft.Foundation.Company;
using Microsoft.Foundation.PaymentTerms;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;
using Microsoft.Service.Document;
using Microsoft.Service.History;
using Microsoft.Service.Setup;
using Microsoft.Service.Test;
#if not CLEAN30
using System.Environment.Configuration;
#endif
using System.TestLibraries.Utilities;

codeunit 148237 "Banking FI UI Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        LibraryBankingFixture: Codeunit "Library - Banking FI";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryService: Codeunit "Library - Service";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryAssert: Codeunit Assert;
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        ZeroReferenceErr: Label 'Reference number cannot contain only zeros.';

    [Test]
    [HandlerFunctions('BankPaymentsPageHandler,ReferenceSetupPageHandler,PaymentMethodsPageHandler')]
    procedure BankingNavigationRoutesReplacementPagesAfterCutover()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Shared banking navigation routes open replacement pages after cutover.
        Initialize();

        // [WHEN] Each shared banking navigation route is invoked.
        VerifyBankingNavigationRoutes();

        // [THEN] Each route opens its replacement page and the legacy activity is hidden.
        VerifyRoutedPages(Page::"Bank Payments to send FI", Page::"Bank Reference File Setup FI", Page::"Payment Method Codes FI");
        LibraryVariableStorage.AssertEmpty();
        LibrarySetupStorage.Restore();
    end;

#if not CLEAN30
    [Test]
    [HandlerFunctions('LegacyBankPaymentsPageHandler,LegacyReferenceSetupPageHandler,LegacyPaymentMethodsPageHandler')]
    procedure BankingNavigationRoutesLegacyPagesBeforeCutover()
    var
        FeatureKey: Record "Feature Key";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Shared banking navigation routes preserve legacy pages before cutover.
        // [GIVEN] Banking has not migrated and the feature is disabled.
        FeatureKey.Get('BankingAndPaymentsFI');
        FeatureKey.TestField(Enabled, FeatureKey.Enabled::None);
        Initialize(false);

        // [WHEN] Each shared banking navigation route is invoked.
        VerifyBankingNavigationRoutes();

        // [THEN] Each route opens its legacy page and the duplicate legacy activity is hidden.
#pragma warning disable AL0432
        VerifyRoutedPages(Page::"Bank Payments to send", Page::"Bank Reference File Setup", Page::"Payment Method Codes");
#pragma warning restore AL0432
        LibraryVariableStorage.AssertEmpty();
        LibrarySetupStorage.Restore();
    end;
#endif

    [Test]
    procedure PostedServiceInvoiceShowsReplacementReference()
    var
        Header: Record "Service Invoice Header";
#if not CLEAN30
        LibraryBanking: Codeunit "Library - Banking FI";
#endif
        Assert: Codeunit Assert;
        Invoice: TestPage "Posted Service Invoice";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A genuinely posted service invoice shows the replacement reference after cutover.
        Initialize();

        // [GIVEN] Invoice "SI" is created through the standard service posting library.
        LibrarySetupStorage.SaveSalesSetup();
        LibrarySetupStorage.SaveServiceMgtSetup();
        LibraryBankingFixture.SetInvoiceReferenceSetup();
#if not CLEAN30
        LibraryBanking.SetFeatureEnabled(true);
        BindSubscription(LibraryBanking);
#endif
        CreatePostedServiceInvoice(Header);
        LibraryAssert.AreNotEqual('', Header."Payment Reference No.", 'The posted fixture must carry a generated payment reference.');

        // [WHEN] The posted invoice page displays invoice "SI".
        Invoice.OpenView();
        Invoice.GoToRecord(Header);

        // [THEN] The replacement reference is visible and agrees with the posted invoice.
        Assert.IsTrue(Invoice."Payment Reference No.".Visible(), 'The replacement service reference must be visible after cutover.');
        Invoice."Payment Reference No.".AssertEquals(Header."Payment Reference No.");
#if not CLEAN30
#pragma warning disable AL0432
        Assert.IsFalse(Invoice."Reference No.".Visible(), 'The stale legacy reference must be hidden after cutover.');
#pragma warning restore AL0432
#endif
        Invoice.Close();
#if not CLEAN30
        UnbindSubscription(LibraryBanking);
#endif
        LibrarySetupStorage.Restore();
    end;

#if not CLEAN30
    [Test]
    procedure PostedServiceInvoiceRetainsLegacyReferenceWhenDisabled()
    var
        LibraryBanking: Codeunit "Library - Banking FI";
        Assert: Codeunit Assert;
        Invoice: TestPage "Posted Service Invoice";
    begin
        ApplicationArea('');
        LibraryBanking.SetFeatureEnabled(false);
        BindSubscription(LibraryBanking);
        Invoice.OpenView();
        Assert.IsFalse(Invoice."Payment Reference No.".Visible(), 'The replacement service reference must be hidden while disabled.');
#pragma warning disable AL0432
        Assert.IsTrue(Invoice."Reference No.".Visible(), 'The original service control must remain available before cutover.');
#pragma warning restore AL0432
        Invoice.Close();
        UnbindSubscription(LibraryBanking);
    end;
#endif

    [Test]
    procedure SharedCompanyIdentityEditableWhenBankingEnabled()
#if not CLEAN30
    var
        LibraryBanking: Codeunit "Library - Banking FI";
#endif
    begin
#if not CLEAN30
        LibraryBanking.SetFeatureEnabled(true);
        BindSubscription(LibraryBanking);
#endif
        VerifySharedCompanyIdentityEditable();
#if not CLEAN30
        UnbindSubscription(LibraryBanking);
#endif
    end;

#if not CLEAN30
    [Test]
    procedure SharedCompanyIdentityEditableWhenBankingDisabled()
    var
        LibraryBanking: Codeunit "Library - Banking FI";
    begin
        LibraryBanking.SetFeatureEnabled(false);
        BindSubscription(LibraryBanking);
        VerifySharedCompanyIdentityEditable();
        UnbindSubscription(LibraryBanking);
    end;
#endif

    [Test]
    procedure PaymentTermsReplacementVisibleWhenEnabled()
    var
#if not CLEAN30
        LibraryBanking: Codeunit "Library - Banking FI";
#endif
        Assert: Codeunit Assert;
        Terms: TestPage "Payment Terms";
    begin
#if not CLEAN30
        LibraryBanking.SetFeatureEnabled(true);
        BindSubscription(LibraryBanking);
#endif
        Terms.OpenView();
        Assert.IsTrue(Terms."Disreg. Full Payment Discount".Visible(), 'The replacement discount policy must be visible when enabled.');
#if not CLEAN30
#pragma warning disable AL0432
        Assert.IsFalse(Terms."Disreg. Pmt. Disc. at Full Pmt".Visible(), 'The legacy and replacement controls must not be visible together.');
#pragma warning restore AL0432
#endif
        Terms.Close();
#if not CLEAN30
        UnbindSubscription(LibraryBanking);
#endif
    end;

#if not CLEAN30
    [Test]
    procedure PaymentTermsReplacementHiddenWhenDisabled()
    var
        LibraryBanking: Codeunit "Library - Banking FI";
        Assert: Codeunit Assert;
        Terms: TestPage "Payment Terms";
    begin
        LibraryBanking.SetFeatureEnabled(false);
        BindSubscription(LibraryBanking);
        Terms.OpenView();
        Assert.IsFalse(Terms."Disreg. Full Payment Discount".Visible(), 'The replacement control must be hidden when disabled.');
#pragma warning disable AL0432
        Assert.IsTrue(Terms."Disreg. Pmt. Disc. at Full Pmt".Visible(), 'The legacy control must remain accessible while disabled.');
#pragma warning restore AL0432
        Terms.Close();
        UnbindSubscription(LibraryBanking);
    end;
#endif

    [Test]
    procedure PurchaseInvoicePageRejectsOriginalAllZeroReference()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseInvoice: TestPage "Purchase Invoice";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original purchase-page validation rejects an all-zero reference through the replacement control.
        Initialize();

        // [GIVEN] Purchase invoice "PI" uses reference-number message mode.
        CreateReferencePurchaseInvoice(PurchaseHeader);
        PurchaseInvoice.OpenEdit();
        PurchaseInvoice.GoToRecord(PurchaseHeader);

        // [WHEN] The original all-zero value is entered on the actual invoice page.
        asserterror PurchaseInvoice."Payment Message".SetValue('00000000');

        // [THEN] The page preserves the original reference error and validation boundary.
        LibraryAssert.ExpectedError(ZeroReferenceErr);
        LibraryAssert.ExpectedErrorCode('TestValidation');
        PurchaseInvoice.Close();
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure PurchaseInvoicePageRetainsOriginalNonzeroReference()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseInvoice: TestPage "Purchase Invoice";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original purchase-page validation accepts and stores its valid nonzero reference.
        Initialize();

        // [GIVEN] Purchase invoice "PI" uses reference-number message mode.
        CreateReferencePurchaseInvoice(PurchaseHeader);
        PurchaseInvoice.OpenEdit();
        PurchaseInvoice.GoToRecord(PurchaseHeader);

        // [WHEN] The original valid value is entered and the actual page is closed.
        PurchaseInvoice."Payment Message".SetValue('10000003');
        PurchaseInvoice.Close();

        // [THEN] The original value is stored in the replacement field.
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        LibraryAssert.AreEqual('10000003', PurchaseHeader."Payment Message", 'The purchase page must retain the original valid reference.');
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure PurchaseInvoiceShowsOriginalBankingFieldsAsMandatory()
    var
        Vendor: Record Vendor;
        PurchaseInvoice: TestPage "Purchase Invoice";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original invoice mandatory-field coverage includes both replacement banking controls.
        Initialize();

        // [GIVEN] Vendor "V" is available for a new purchase invoice.
        LibraryPurchase.CreateVendor(Vendor);

        // [WHEN] The original invoice page selects that vendor.
        PurchaseInvoice.OpenNew();
        PurchaseInvoice."Buy-from Vendor Name".SetValue(Vendor."No.");

        // [THEN] Both original banking-field requirements remain visible on their replacement controls.
        LibraryAssert.IsTrue(PurchaseInvoice."Bank Message Type".ShowMandatory(), 'The replacement invoice message type must retain the original mandatory indicator.');
        LibraryAssert.IsTrue(PurchaseInvoice."Payment Message".ShowMandatory(), 'The replacement invoice message must retain the original mandatory indicator.');
        PurchaseInvoice.Close();
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure PurchaseOrderShowsOriginalBankingFieldsAsMandatory()
    var
        Vendor: Record Vendor;
        PurchaseOrder: TestPage "Purchase Order";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original order mandatory-field coverage includes both replacement banking controls.
        Initialize();

        // [GIVEN] Vendor "V" is available for a new purchase order.
        LibraryPurchase.CreateVendor(Vendor);

        // [WHEN] The original purchase-order page is opened and its vendor is selected.
        PurchaseOrder.OpenNew();
        PurchaseOrder."Buy-from Vendor Name".SetValue(Vendor."No.");

        // [THEN] Both original banking-field requirements remain visible on their replacement controls.
        LibraryAssert.IsTrue(PurchaseOrder."Bank Message Type".ShowMandatory(), 'The replacement order message type must retain the original mandatory indicator.');
        LibraryAssert.IsTrue(PurchaseOrder."Payment Message".ShowMandatory(), 'The replacement order message must retain the original mandatory indicator.');
        PurchaseOrder.Close();
        LibrarySetupStorage.Restore();
    end;

    local procedure Initialize()
    begin
        Initialize(true);
    end;

    local procedure Initialize(CompleteCutover: Boolean)
    var
        PurchasesSetup: Record "Purchases & Payables Setup";
    begin
        ApplicationArea('');
        Clear(LibrarySetupStorage);
        LibraryVariableStorage.Clear();
        LibrarySetupStorage.SavePurchasesSetup();
        LibrarySetupStorage.SaveSalesSetup();
        LibrarySetupStorage.SaveServiceMgtSetup();
        LibraryBankingFixture.InitializeCompanySetup();
        if CompleteCutover then
            LibraryBankingFixture.SetCompletedFeatureFixture();
        PurchasesSetup.Get();
        PurchasesSetup."Ext. Doc. No. Mandatory" := true;
        PurchasesSetup.Modify();
    end;

    local procedure CreatePostedServiceInvoice(var Invoice: Record "Service Invoice Header")
    var
        ServiceHeader: Record "Service Header";
        ServiceSetup: Record "Service Mgt. Setup";
    begin
        ServiceSetup.Get();
        ServiceSetup."Posted Service Invoice Nos." := LibraryBankingFixture.CreatePostingNoSeries();
        ServiceSetup.Modify();
        LibraryService.CreateServiceDocumentWithItemServiceLine(ServiceHeader, ServiceHeader."Document Type"::Invoice);
        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);
        Invoice.SetRange("Customer No.", ServiceHeader."Customer No.");
        Invoice.FindFirst();
    end;

    local procedure CreateReferencePurchaseInvoice(var PurchaseHeader: Record "Purchase Header")
    begin
        LibraryPurchase.CreatePurchaseInvoice(PurchaseHeader);
        PurchaseHeader.Validate("Bank Message Type", PurchaseHeader."Bank Message Type"::"Reference No.");
        PurchaseHeader.Modify(true);
    end;

    local procedure VerifyBankingNavigationRoutes()
    var
        PurchasesSetup: Record "Purchases & Payables Setup";
#if not CLEAN30
        Assert: Codeunit Assert;
#endif
        PayablesActivities: TestPage "Acc. Payables Activities";
    begin
        ApplicationArea('');
        PurchasesSetup.Get();
        PurchasesSetup."Payment Batch Nos." := LibraryBankingFixture.CreatePostingNoSeries();
#if not CLEAN30
#pragma warning disable AL0432
        PurchasesSetup."Bank Batch Nos." := PurchasesSetup."Payment Batch Nos.";
#pragma warning restore AL0432
#endif
        PurchasesSetup.Modify();
        // TestPage does not expose Role Center Sections or extension cue actions; verify their menus in the Web client.
        Codeunit.Run(Codeunit::"Bank Payments Navigation FI");
        Codeunit.Run(Codeunit::"Ref File Setup Navigation FI");
        Codeunit.Run(Codeunit::"Payment Methods Navigation FI");
        PayablesActivities.OpenView();
#if not CLEAN30
#pragma warning disable AL0432
        Assert.IsFalse(PayablesActivities."Edit Bank Payment to send".Visible(), 'The duplicate banking activity must be hidden.');
#pragma warning restore AL0432
#endif
        PayablesActivities.Close();
    end;

    local procedure VerifyRoutedPages(PaymentsPageId: Integer; SetupPageId: Integer; MethodsPageId: Integer)
    begin
        LibraryAssert.AreEqual(PaymentsPageId, LibraryVariableStorage.DequeueInteger(), 'The payments navigation route must use the correct banking owner.');
        LibraryAssert.AreEqual(SetupPageId, LibraryVariableStorage.DequeueInteger(), 'The reference setup navigation route must use the correct banking owner.');
        LibraryAssert.AreEqual(MethodsPageId, LibraryVariableStorage.DequeueInteger(), 'The payment-method navigation route must use the correct banking owner.');
    end;

    local procedure VerifySharedCompanyIdentityEditable()
    var
        CompanyInformation: Record "Company Information";
        Assert: Codeunit Assert;
        CompanyInformationPage: TestPage "Company Information";
    begin
        if not CompanyInformation.Get() then
            CompanyInformation.Insert();

        CompanyInformationPage.OpenEdit();
        Assert.IsTrue(CompanyInformationPage."Business Identity Code".Visible(), 'The shared company identifier must remain available independently of banking activation.');
        CompanyInformationPage."Business Identity Code".SetValue('FI-UI-IDENTITY');
        CompanyInformationPage.Close();

        CompanyInformation.Get();
        Assert.AreEqual('FI-UI-IDENTITY', CompanyInformation."Business Identity Code", 'The existing page must continue editing the shared field, not a banking-specific copy.');
    end;

    [PageHandler]
    procedure BankPaymentsPageHandler(var Payments: TestPage "Bank Payments to send FI")
    begin
        LibraryVariableStorage.Enqueue(Page::"Bank Payments to send FI");
        Payments.Close();
    end;

    [PageHandler]
    procedure ReferenceSetupPageHandler(var Setup: TestPage "Bank Reference File Setup FI")
    begin
        LibraryVariableStorage.Enqueue(Page::"Bank Reference File Setup FI");
        Setup.Close();
    end;

    [PageHandler]
    procedure PaymentMethodsPageHandler(var Methods: TestPage "Payment Method Codes FI")
    begin
        LibraryVariableStorage.Enqueue(Page::"Payment Method Codes FI");
        Methods.Close();
    end;

#if not CLEAN30
#pragma warning disable AL0432
    [PageHandler]
    procedure LegacyBankPaymentsPageHandler(var Payments: TestPage "Bank Payments to send")
    begin
        LibraryVariableStorage.Enqueue(Page::"Bank Payments to send");
        Payments.Close();
    end;

    [PageHandler]
    procedure LegacyReferenceSetupPageHandler(var Setup: TestPage "Bank Reference File Setup")
    begin
        LibraryVariableStorage.Enqueue(Page::"Bank Reference File Setup");
        Setup.Close();
    end;

    [PageHandler]
    procedure LegacyPaymentMethodsPageHandler(var Methods: TestPage "Payment Method Codes")
    begin
        LibraryVariableStorage.Enqueue(Page::"Payment Method Codes");
        Methods.Close();
    end;
#pragma warning restore AL0432
#endif
}
