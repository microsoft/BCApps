// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.Registration.Test;

using Microsoft.CRM.BusinessRelation;
using Microsoft.CRM.Contact;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.VAT.Registration;
using Microsoft.Foundation.Address;
using Microsoft.Foundation.Company;
using Microsoft.Foundation.Registration;
using Microsoft.Purchases.Archive;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Archive;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Utilities;
using System.Environment.Configuration;

codeunit 134292 "Registration No. Foundation"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        Assert: Codeunit Assert;
        LibraryERM: Codeunit "Library - ERM";
        LibraryMarketing: Codeunit "Library - Marketing";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySales: Codeunit "Library - Sales";
        RegistrationNoMgt: Codeunit "Registration No. Mgt.";
        HandledDuplicateRecordId: RecordId;
        AfterDuplicateRecordId: RecordId;
        AppendLegacyCompanySuffix: Boolean;
        ExportRegistrationRequired: Boolean;
        ExportSchemeRequired: Boolean;
        ExportScheme: Text;
        ExportMaximumLength: Integer;
        DuplicateSearchHandled: Boolean;

    [Test]
    procedure MastersPreserveFiftyCharacters()
    var
        TempCustomer: Record Customer temporary;
        TempVendor: Record Vendor temporary;
        TempContact: Record Contact temporary;
        TempCompanyInformation: Record "Company Information" temporary;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        RegistrationNo: Text[50];
    begin
        LibraryRegistrationNo.SetFeatureEnabled(true);
        RegistrationNo := PadStr('Ab 0012-/ ', 50, 'x');

        TempCustomer.Validate("Registration Number", RegistrationNo);
        TempVendor.Validate("Registration Number", RegistrationNo);
        TempContact.Validate("Registration Number", RegistrationNo);
        TempCompanyInformation.Validate("Registration Number", RegistrationNo);

        Assert.AreEqual(RegistrationNo, TempCustomer."Registration Number", 'Customer registration number was changed.');
        Assert.AreEqual(RegistrationNo, TempVendor."Registration Number", 'Vendor registration number was changed.');
        Assert.AreEqual(RegistrationNo, TempContact."Registration Number", 'Contact registration number was changed.');
        Assert.AreEqual(RegistrationNo, TempCompanyInformation."Registration Number", 'Company registration number was changed.');
        Assert.AreEqual(RegistrationNo, TempCustomer.GetRegistrationNumber(), 'The customer getter must preserve the current value.');
        Assert.AreEqual(RegistrationNo, TempVendor.GetRegistrationNumber(), 'The vendor getter must preserve the current value.');
        Assert.AreEqual(RegistrationNo, TempContact.GetRegistrationNumber(), 'The contact getter must preserve the current value.');
    end;

    [Test]
    procedure CompanyRegistrationFieldsRemainIndependent()
    var
        TempCompanyInformation: Record "Company Information" temporary;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        LegacyRegistrationNo: Text;
        RegistrationNo: Text[50];
    begin
        LibraryRegistrationNo.SetFeatureEnabled(false);
        TempCompanyInformation."Registration No." := 'LEGACY 0012-/';
        LegacyRegistrationNo := TempCompanyInformation.GetRegistrationNumber();
        RegistrationNo := PadStr('Global 0012-/ ', 50, 'x');

        TempCompanyInformation.Validate("Registration Number", RegistrationNo);

        TempCompanyInformation.TestField("Registration No.", 'LEGACY 0012-/');
        TempCompanyInformation.TestField("Registration Number", RegistrationNo);
        Assert.AreEqual(LegacyRegistrationNo, TempCompanyInformation.GetRegistrationNumber(), 'The disabled feature must retain the legacy company identity.');

        LibraryRegistrationNo.SetFeatureEnabled(true);

        Assert.AreEqual(RegistrationNo, TempCompanyInformation.GetRegistrationNumber(), 'The enabled feature must use the separate 50-character company field.');
        TempCompanyInformation.TestField("Registration No.", 'LEGACY 0012-/');
    end;

    [Test]
    procedure CompanyLegacyRegistrationRequiresExplicitMigration()
    var
        CompanyInformation: Record "Company Information";
        Migration: Record "Registration No. Migration";
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        RegistrationNoFeature: Codeunit "Registration No. Feature";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        LibraryRegistrationNo.SetFeatureEnabled(false);
        CompanyInformation.Get();
        CompanyInformation."Registration No." := 'LEGACY 0012-/';
        CompanyInformation."Registration Number" := '';
        CompanyInformation.Modify(false);

        RegistrationNoFeature.RefreshMigration();

        Migration.SetRange("Record ID", CompanyInformation.RecordId);
        Migration.FindFirst();
        Assert.AreEqual(Migration.Resolution::Pending, Migration.Resolution, 'A legacy company number must require an explicit migration decision.');
        Migration.Reset();
        Migration.ModifyAll(Resolution, Migration.Resolution::"Keep W1");
        Migration.SetRange("Record ID", CompanyInformation.RecordId);
        Migration.FindFirst();
        Migration.Resolution := Migration.Resolution::"Use Local";
        Migration.Modify();
        FeatureDataUpdateStatus."Feature Key" := RegistrationNoFeature.GetFeatureKey();
        FeatureDataUpdateStatus."Task Id" := CreateGuid();

        RegistrationNoFeature.UpdateData(FeatureDataUpdateStatus);

        CompanyInformation.Get();
        CompanyInformation.TestField("Registration Number", Migration."Local Registration No.");
        CompanyInformation.TestField("Registration No.", 'LEGACY 0012-/');
    end;

    [Test]
    procedure MasterGettersResolveWithoutChangingStorage()
    var
        TempCustomer: Record Customer temporary;
        TempVendor: Record Vendor temporary;
        TempContact: Record Contact temporary;
        TempCompanyInformation: Record "Company Information" temporary;
        RegistrationNoFoundation: Codeunit "Registration No. Foundation";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        StoredRegistrationNo: Text[50];
        ResolvedRegistrationNo: Text[50];
        CompanyRegistrationNo: Text;
    begin
        LibraryRegistrationNo.SetFeatureEnabled(true);
        StoredRegistrationNo := PadStr('Stored 0012-/ ', 50, 's');
        ResolvedRegistrationNo := PadStr('Resolved 0012-/ ', 50, 'r');
        TempCustomer."Registration Number" := StoredRegistrationNo;
        TempCustomer."Country/Region Code" := 'ZZ';
        TempVendor."Registration Number" := StoredRegistrationNo;
        TempVendor."Country/Region Code" := 'ZZ';
        TempContact."Registration Number" := StoredRegistrationNo;
        TempContact."Country/Region Code" := 'ZZ';
        TempCompanyInformation."Registration Number" := StoredRegistrationNo;
        TempCompanyInformation."Country/Region Code" := 'ZZ';
        RegistrationNoFoundation.SetAppendLegacyCompanySuffix(true);
        BindSubscription(RegistrationNoFoundation);

        Assert.AreEqual(ResolvedRegistrationNo, TempCustomer.GetRegistrationNumber(), 'The customer must use the shared resolver.');
        Assert.AreEqual(ResolvedRegistrationNo, TempVendor.GetRegistrationNumber(), 'The vendor must use the shared resolver.');
        Assert.AreEqual(ResolvedRegistrationNo, TempContact.GetRegistrationNumber(), 'The contact must use the shared resolver.');
        CompanyRegistrationNo := TempCompanyInformation.GetRegistrationNumber();
        Assert.AreEqual(
            ResolvedRegistrationNo, CopyStr(CompanyRegistrationNo, 1, StrLen(ResolvedRegistrationNo)),
            'The company must use the shared resolver before its existing local after-get behavior.');
        if CompanyRegistrationNo <> ResolvedRegistrationNo then
            Assert.AreEqual(
                ResolvedRegistrationNo + ' legacy suffix', CompanyRegistrationNo,
                'The existing company event must still support more than 50 characters.');
        Assert.AreEqual(StoredRegistrationNo, TempCustomer."Registration Number", 'Resolving must not change customer storage.');
        Assert.AreEqual(StoredRegistrationNo, TempVendor."Registration Number", 'Resolving must not change vendor storage.');
        Assert.AreEqual(StoredRegistrationNo, TempContact."Registration Number", 'Resolving must not change contact storage.');
        Assert.AreEqual(StoredRegistrationNo, TempCompanyInformation."Registration Number", 'Resolving must not change company storage.');

        UnbindSubscription(RegistrationNoFoundation);
    end;

    [Test]
    procedure DocumentGettersPreserveStoredAndBlankSnapshots()
    var
        CountryRegion: Record "Country/Region";
        Customer: Record Customer;
        TempSalesHeader: Record "Sales Header" temporary;
        TempSalesInvoiceHeader: Record "Sales Invoice Header" temporary;
        TempSalesCrMemoHeader: Record "Sales Cr.Memo Header" temporary;
        TempPurchInvHeader: Record "Purch. Inv. Header" temporary;
        TempPurchCrMemoHeader: Record "Purch. Cr. Memo Hdr." temporary;
        RegistrationNoFoundation: Codeunit "Registration No. Foundation";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        SnapshotRegistrationNo: Text[50];
    begin
        LibraryRegistrationNo.SetFeatureEnabled(true);
        if not CountryRegion.Get('ZZ') then begin
            LibraryERM.CreateCountryRegion(CountryRegion);
            CountryRegion.Rename('ZZ');
        end;
        CreateCustomer(Customer, 'ZZ', PadStr('Stored 0012-/ ', 50, 's'));
        BindSubscription(RegistrationNoFoundation);
        SnapshotRegistrationNo := Customer.GetRegistrationNumber();
        TempSalesHeader."Sell-to Customer No." := Customer."No.";
        TempSalesHeader."Bill-to Customer No." := Customer."No.";
        TempSalesHeader."Registration Number" := SnapshotRegistrationNo;
        TempSalesInvoiceHeader."Sell-to Customer No." := Customer."No.";
        TempSalesInvoiceHeader."Bill-to Customer No." := Customer."No.";
        TempSalesInvoiceHeader."Registration Number" := SnapshotRegistrationNo;
        TempSalesCrMemoHeader."Sell-to Customer No." := Customer."No.";
        TempSalesCrMemoHeader."Bill-to Customer No." := Customer."No.";
        TempSalesCrMemoHeader."Registration Number" := SnapshotRegistrationNo;

        Customer."Registration Number" := 'Changed after the snapshot';
        Customer.Modify(false);

        Assert.AreEqual(SnapshotRegistrationNo, TempSalesHeader.GetRegistrationNumber(), 'The sales document must use its snapshot.');
        Assert.AreEqual(SnapshotRegistrationNo, TempSalesInvoiceHeader.GetRegistrationNumber(), 'The invoice must use its snapshot.');
        Assert.AreEqual(SnapshotRegistrationNo, TempSalesCrMemoHeader.GetRegistrationNumber(), 'The credit memo must use its snapshot.');

        TempSalesHeader."Registration Number" := '';
        TempSalesInvoiceHeader."Registration Number" := '';
        TempSalesCrMemoHeader."Registration Number" := '';

        Assert.AreEqual('', TempSalesHeader.GetRegistrationNumber(), 'A blank document snapshot must not resolve current master data.');
        Assert.AreEqual('', TempSalesInvoiceHeader.GetRegistrationNumber(), 'A blank invoice snapshot must not resolve current master data.');
        Assert.AreEqual('', TempSalesCrMemoHeader.GetRegistrationNumber(), 'A blank credit memo snapshot must not resolve current master data.');
        Assert.AreEqual('', TempSalesInvoiceHeader.GetCompanyRegistrationNumber(), 'A missing invoice company snapshot must remain blank.');
        Assert.AreEqual('', TempSalesCrMemoHeader.GetCompanyRegistrationNumber(), 'A missing credit memo company snapshot must remain blank.');
        Assert.AreEqual('', TempPurchInvHeader.GetCompanyRegistrationNumber(), 'A missing purchase invoice company snapshot must remain blank.');
        Assert.AreEqual('', TempPurchCrMemoHeader.GetCompanyRegistrationNumber(), 'A missing purchase credit memo company snapshot must remain blank.');

        UnbindSubscription(RegistrationNoFoundation);
    end;

    [Test]
    procedure PostingTransferPreservesRegistrationRolesAndWidths()
    var
        CompanyInformation: Record "Company Information";
        TempSalesHeader: Record "Sales Header" temporary;
        TempSalesInvoiceHeader: Record "Sales Invoice Header" temporary;
        TempSalesCrMemoHeader: Record "Sales Cr.Memo Header" temporary;
        TempSalesShipmentHeader: Record "Sales Shipment Header" temporary;
        TempReturnReceiptHeader: Record "Return Receipt Header" temporary;
        TempPurchaseHeader: Record "Purchase Header" temporary;
        TempPurchInvHeader: Record "Purch. Inv. Header" temporary;
        TempPurchCrMemoHeader: Record "Purch. Cr. Memo Hdr." temporary;
        TempPurchRcptHeader: Record "Purch. Rcpt. Header" temporary;
        TempReturnShipmentHeader: Record "Return Shipment Header" temporary;
        RegistrationNoFoundation: Codeunit "Registration No. Foundation";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        LibraryRegistrationNo.SetFeatureEnabled(true);
        CompanyInformation.Get();
        CompanyInformation."Country/Region Code" := 'ZZ';
        CompanyInformation.Modify(false);
        TempSalesHeader."Registration Number" := PadStr('Counterparty 0012-/ ', 50, 'n');
        TempSalesHeader."Registration Country/Region" := 'AA';
        TempPurchaseHeader."Registration Number" := TempSalesHeader."Registration Number";
        TempPurchaseHeader."Registration Country/Region" := TempSalesHeader."Registration Country/Region";
        BindSubscription(RegistrationNoFoundation);

        TempSalesInvoiceHeader.TransferFields(TempSalesHeader);
        TempSalesInvoiceHeader.InitCompanyRegistrationSnapshot();
        TempSalesCrMemoHeader.TransferFields(TempSalesHeader);
        TempSalesCrMemoHeader.InitCompanyRegistrationSnapshot();
        TempSalesShipmentHeader.TransferFields(TempSalesHeader);
        TempSalesShipmentHeader.InitCompanyRegistrationSnapshot();
        TempReturnReceiptHeader.TransferFields(TempSalesHeader);
        TempReturnReceiptHeader.InitCompanyRegistrationSnapshot();
        TempPurchInvHeader.TransferFields(TempPurchaseHeader);
        TempPurchInvHeader.InitCompanyRegistrationSnapshot();
        TempPurchCrMemoHeader.TransferFields(TempPurchaseHeader);
        TempPurchCrMemoHeader.InitCompanyRegistrationSnapshot();
        TempPurchRcptHeader.TransferFields(TempPurchaseHeader);
        TempPurchRcptHeader.InitCompanyRegistrationSnapshot();
        TempReturnShipmentHeader.TransferFields(TempPurchaseHeader);
        TempReturnShipmentHeader.InitCompanyRegistrationSnapshot();

        AssertPostedRegistrationSnapshot(TempSalesInvoiceHeader, TempSalesInvoiceHeader.FieldNo("Registration Number"));
        AssertPostedRegistrationSnapshot(TempSalesCrMemoHeader, TempSalesCrMemoHeader.FieldNo("Registration Number"));
        AssertPostedRegistrationSnapshot(TempSalesShipmentHeader, TempSalesShipmentHeader.FieldNo("Registration Number"));
        AssertPostedRegistrationSnapshot(TempReturnReceiptHeader, TempReturnReceiptHeader.FieldNo("Registration Number"));
        AssertPostedRegistrationSnapshot(TempPurchInvHeader, TempPurchInvHeader.FieldNo("Registration Number"));
        AssertPostedRegistrationSnapshot(TempPurchCrMemoHeader, TempPurchCrMemoHeader.FieldNo("Registration Number"));
        AssertPostedRegistrationSnapshot(TempPurchRcptHeader, TempPurchRcptHeader.FieldNo("Registration Number"));
        AssertPostedRegistrationSnapshot(TempReturnShipmentHeader, TempReturnShipmentHeader.FieldNo("Registration Number"));
        UnbindSubscription(RegistrationNoFoundation);

        CompanyInformation."Registration Number" := 'Changed after posting';
        CompanyInformation."Country/Region Code" := 'YY';
        CompanyInformation.Modify(false);
        Assert.AreEqual(PadStr('Resolved 0012-/ ', 50, 'r'), TempSalesInvoiceHeader.GetCompanyRegistrationNumber(), 'The invoice must not reread company data.');
        Assert.AreEqual('ZZ', TempSalesInvoiceHeader.GetCompanyRegistrationCountryCode(), 'The invoice company country must remain frozen.');
        Assert.AreEqual(PadStr('Resolved 0012-/ ', 50, 'r'), TempPurchInvHeader.GetCompanyRegistrationNumber(), 'The purchase invoice must not reread company data.');
        Assert.AreEqual('ZZ', TempPurchInvHeader.GetCompanyRegistrationCountryCode(), 'The purchase invoice company country must remain frozen.');
    end;

    [Test]
    procedure ArchivesFreezeBothRegistrationParties()
    var
        CompanyInformation: Record "Company Information";
        SalesHeader: Record "Sales Header";
        SalesHeaderArchive: Record "Sales Header Archive";
        PurchaseHeader: Record "Purchase Header";
        PurchaseHeaderArchive: Record "Purchase Header Archive";
        ArchiveManagement: Codeunit ArchiveManagement;
        RegistrationNoFoundation: Codeunit "Registration No. Foundation";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        LibraryRegistrationNo.SetFeatureEnabled(true);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, '');
        CompanyInformation.Get();
        CompanyInformation."Country/Region Code" := 'ZZ';
        CompanyInformation.Modify(false);
        SalesHeader."Registration Number" := PadStr('Counterparty 0012-/ ', 50, 'n');
        SalesHeader."Registration Country/Region" := 'AA';
        SalesHeader."Bill-to Registration No." := PadStr('Bill-to 0012-/ ', 50, 'b');
        SalesHeader."Bill-to Reg. Country/Region" := 'BB';
        SalesHeader.Modify(false);
        PurchaseHeader."Registration Number" := SalesHeader."Registration Number";
        PurchaseHeader."Registration Country/Region" := SalesHeader."Registration Country/Region";
        PurchaseHeader.Modify(false);
        BindSubscription(RegistrationNoFoundation);

        ArchiveManagement.StoreSalesDocument(SalesHeader, false);
        ArchiveManagement.StorePurchDocument(PurchaseHeader, false);
        UnbindSubscription(RegistrationNoFoundation);

        SalesHeaderArchive.SetRange("Document Type", SalesHeader."Document Type");
        SalesHeaderArchive.SetRange("No.", SalesHeader."No.");
        SalesHeaderArchive.FindFirst();
        PurchaseHeaderArchive.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseHeaderArchive.SetRange("No.", PurchaseHeader."No.");
        PurchaseHeaderArchive.FindFirst();
        CompanyInformation."Registration Number" := 'Changed after archiving';
        CompanyInformation."Country/Region Code" := 'YY';
        CompanyInformation.Modify(false);

        Assert.AreEqual(SalesHeader."Registration Number", SalesHeaderArchive.GetRegistrationNumber(), 'Archiving must retain all 50 customer characters.');
        Assert.AreEqual('AA', SalesHeaderArchive.GetRegistrationCountryCode(), 'The archived customer country must remain frozen.');
        Assert.AreEqual(SalesHeader."Bill-to Registration No.", SalesHeaderArchive."Bill-to Registration No.", 'Archiving must retain the separate bill-to legal number.');
        Assert.AreEqual('BB', SalesHeaderArchive."Bill-to Reg. Country/Region", 'Archiving must retain the bill-to country.');
        Assert.AreEqual(PurchaseHeader."Registration Number", PurchaseHeaderArchive.GetRegistrationNumber(), 'Archiving must retain all 50 vendor characters.');
        Assert.AreEqual('AA', PurchaseHeaderArchive.GetRegistrationCountryCode(), 'The archived vendor country must remain frozen.');
        Assert.AreEqual(PadStr('Resolved 0012-/ ', 50, 'r'), SalesHeaderArchive.GetCompanyRegistrationNumber(), 'The sales archive must use its company snapshot.');
        Assert.AreEqual('ZZ', SalesHeaderArchive.GetCompanyRegistrationCountryCode(), 'The sales archive company country must remain frozen.');
        Assert.AreEqual(PadStr('Resolved 0012-/ ', 50, 'r'), PurchaseHeaderArchive.GetCompanyRegistrationNumber(), 'The purchase archive must use its company snapshot.');
        Assert.AreEqual('ZZ', PurchaseHeaderArchive.GetCompanyRegistrationCountryCode(), 'The purchase archive company country must remain frozen.');
    end;

    [Test]
    procedure BillToRegistrationSnapshotDoesNotReplaceSellTo()
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        SellToCustomer: Record Customer;
        BillToCustomer: Record Customer;
        SalesHeader: Record "Sales Header";
        TempSalesInvoiceHeader: Record "Sales Invoice Header" temporary;
        TempSalesHeaderArchive: Record "Sales Header Archive" temporary;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        BillToRegistrationNo: Text[50];
    begin
        LibraryRegistrationNo.SetFeatureEnabled(true);
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."Bill-to/Sell-to VAT Calc." := GeneralLedgerSetup."Bill-to/Sell-to VAT Calc."::"Bill-to/Pay-to No.";
        GeneralLedgerSetup.Modify();
        LibrarySales.CreateCustomer(SellToCustomer);
        LibrarySales.CreateCustomer(BillToCustomer);
        SellToCustomer."Registration Number" := 'SELL-TO LEGAL';
        SellToCustomer.Modify();
        BillToRegistrationNo := PadStr('Bill-to 0012-/ ', 50, 'b');
        BillToCustomer."Registration Number" := BillToRegistrationNo;
        BillToCustomer.Modify();
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, SellToCustomer."No.");

        SalesHeader.SetHideValidationDialog(true);
        SalesHeader.Validate("Bill-to Customer No.", BillToCustomer."No.");
        BillToCustomer."Registration Number" := 'Changed after capture';
        BillToCustomer.Modify();
        TempSalesInvoiceHeader.TransferFields(SalesHeader);
        TempSalesHeaderArchive.TransferFields(SalesHeader);

        Assert.AreEqual('SELL-TO LEGAL', SalesHeader.GetRegistrationNumber(), 'The existing snapshot must remain sell-to.');
        Assert.AreEqual(BillToRegistrationNo, SalesHeader."Bill-to Registration No.", 'Billing validation must capture the bill-to legal identity.');
        Assert.AreEqual(BillToCustomer."Country/Region Code", SalesHeader."Bill-to Reg. Country/Region", 'Billing validation must capture the bill-to country.');
        Assert.AreEqual(BillToRegistrationNo, TempSalesInvoiceHeader."Bill-to Registration No.", 'Posting transfer must preserve the bill-to snapshot.');
        Assert.AreEqual(BillToRegistrationNo, TempSalesHeaderArchive."Bill-to Registration No.", 'Archiving transfer must preserve the bill-to snapshot.');
    end;

    [Test]
    procedure DisabledFeatureRetainsBillToRegistrationCopy()
    var
        TempSalesHeader: Record "Sales Header" temporary;
        BillToCustomer: Record Customer;
        AltCustVATRegFacade: Codeunit "Alt. Cust. VAT. Reg. Facade";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        LibraryRegistrationNo.SetFeatureEnabled(false);
        TempSalesHeader."Registration Number" := 'SELL-TO LEGAL';
        TempSalesHeader."Registration Country/Region" := 'AA';
        LibrarySales.CreateCustomer(BillToCustomer);
        BillToCustomer."Registration Number" := 'BILL-TO LEGAL';
        BillToCustomer."Country/Region Code" := 'BB';
        BillToCustomer.Modify();

        AltCustVATRegFacade.CopyBillToCustomerToSalesHeader(TempSalesHeader, BillToCustomer);

        Assert.AreEqual(BillToCustomer.GetRegistrationNumber(), TempSalesHeader."Registration Number", 'The disabled feature must preserve the legacy bill-to override.');
        Assert.AreEqual('BB', TempSalesHeader."Registration Country/Region", 'The legacy registration country must follow bill-to.');
    end;

    [Test]
    procedure ExportUsesOriginalDocumentAndExplicitPartyRoles()
    var
        TempSalesInvoiceHeader: Record "Sales Invoice Header" temporary;
        TempPurchInvHeader: Record "Purch. Inv. Header" temporary;
        RegistrationNoExport: Codeunit "Registration No. Export";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        Document: RecordRef;
        Identifier: Text;
        SchemeID: Text;
    begin
        LibraryRegistrationNo.SetFeatureEnabled(true);
        TempSalesInvoiceHeader."Registration Number" := 'SELL-TO';
        TempSalesInvoiceHeader."Bill-to Registration No." := PadStr('BILL-TO /- ', 50, 'b');
        TempSalesInvoiceHeader."Company Registration No." := 'SALES COMPANY SNAPSHOT';
        Document.GetTable(TempSalesInvoiceHeader);
        RegistrationNoExport.ApplyLegalIdentity(Document, "Registration No. Party Role"::"Sales Bill-to", '', Identifier, SchemeID);
        Assert.AreEqual(TempSalesInvoiceHeader."Bill-to Registration No.", Identifier, 'BT-47 must use bill-to, not sell-to.');
        RegistrationNoExport.ApplyLegalIdentity(Document, "Registration No. Party Role"::Company, '', Identifier, SchemeID);
        Assert.AreEqual(TempSalesInvoiceHeader."Company Registration No.", Identifier, 'BT-30 must use the original company snapshot.');

        TempPurchInvHeader."Registration Number" := PadStr('BUY-FROM /- ', 50, 'v');
        TempPurchInvHeader."Company Registration No." := 'PURCHASE COMPANY SNAPSHOT';
        Document.GetTable(TempPurchInvHeader);
        RegistrationNoExport.ApplyLegalIdentity(Document, "Registration No. Party Role"::"Purchase Buy-from", '', Identifier, SchemeID);
        Assert.AreEqual(TempPurchInvHeader."Registration Number", Identifier, 'A self-billed seller is buy-from, not the company or pay-to.');
        RegistrationNoExport.ApplyLegalIdentity(Document, "Registration No. Party Role"::Company, '', Identifier, SchemeID);
        Assert.AreEqual(TempPurchInvHeader."Company Registration No.", Identifier, 'A self-billed buyer is the company.');
    end;

    [Test]
    procedure ExportOmitsMissingHistoricalSnapshotsAndHonorsMandatoryProfiles()
    var
        TempSalesInvoiceHeader: Record "Sales Invoice Header" temporary;
        CompanyInformation: Record "Company Information";
        RegistrationNoFoundation: Codeunit "Registration No. Foundation";
        RegistrationNoExport: Codeunit "Registration No. Export";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        Document: RecordRef;
        Identifier: Text;
        SchemeID: Text;
    begin
        LibraryRegistrationNo.SetFeatureEnabled(true);
        CompanyInformation.Get();
        CompanyInformation."Registration Number" := 'TODAYS COMPANY';
        CompanyInformation.Modify();
        TempSalesInvoiceHeader."Registration Number" := 'HISTORICAL SELL-TO';
        Document.GetTable(TempSalesInvoiceHeader);
        Identifier := 'LEGACY VAT';
        SchemeID := 'VAT SCHEME';
        RegistrationNoExport.ApplyLegalIdentity(Document, "Registration No. Party Role"::Company, '', Identifier, SchemeID);
        Assert.AreEqual('', Identifier, 'A historical company snapshot must not be backfilled.');
        Assert.AreEqual('', SchemeID, 'An omitted identifier must not retain a VAT scheme.');
        RegistrationNoExport.ApplyLegalIdentity(Document, "Registration No. Party Role"::"Sales Bill-to", '', Identifier, SchemeID);
        Assert.AreEqual('', Identifier, 'A missing bill-to snapshot must not reuse sell-to.');

        RegistrationNoFoundation.SetExportPolicy(true, false, '', 50);
        BindSubscription(RegistrationNoFoundation);
        asserterror RegistrationNoExport.ApplyLegalIdentity(Document, "Registration No. Party Role"::Company, 'REGISTRATION-TEST', Identifier, SchemeID);
        Assert.ExpectedError('legal registration snapshot is missing');
        UnbindSubscription(RegistrationNoFoundation);
    end;

    [Test]
    procedure ExportRegistrySchemeAndLengthComeFromTheProfile()
    var
        TempSalesInvoiceHeader: Record "Sales Invoice Header" temporary;
        RegistrationNoFoundation: Codeunit "Registration No. Foundation";
        RegistrationNoExport: Codeunit "Registration No. Export";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        Document: RecordRef;
        Identifier: Text;
        SchemeID: Text;
    begin
        LibraryRegistrationNo.SetFeatureEnabled(true);
        TempSalesInvoiceHeader."Bill-to Registration No." := PadStr('Raw 0012-/ ', 50, 'r');
        Document.GetTable(TempSalesInvoiceHeader);
        RegistrationNoFoundation.SetExportPolicy(false, true, '0208', 50);
        BindSubscription(RegistrationNoFoundation);
        RegistrationNoExport.ApplyLegalIdentity(Document, "Registration No. Party Role"::"Sales Bill-to", 'REGISTRATION-TEST', Identifier, SchemeID);
        Assert.AreEqual(TempSalesInvoiceHeader."Bill-to Registration No.", Identifier, 'Export must preserve the original representation.');
        Assert.AreEqual('0208', SchemeID, 'Only the profile/registry resolver may select a legal scheme.');
        RegistrationNoFoundation.SetExportPolicy(false, true, '0208', 20);
        asserterror RegistrationNoExport.ApplyLegalIdentity(Document, "Registration No. Party Role"::"Sales Bill-to", 'REGISTRATION-TEST', Identifier, SchemeID);
        Assert.ExpectedError('exceeds the maximum length of 20');
        UnbindSubscription(RegistrationNoFoundation);
    end;

    [Test]
    procedure ExportRetainsLegacyValuesWhenFeatureDisabled()
    var
        TempSalesInvoiceHeader: Record "Sales Invoice Header" temporary;
        RegistrationNoExport: Codeunit "Registration No. Export";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        Document: RecordRef;
        Identifier: Text;
        SchemeID: Text;
    begin
        LibraryRegistrationNo.SetFeatureEnabled(false);
        TempSalesInvoiceHeader."Bill-to Registration No." := 'NEW SNAPSHOT';
        Document.GetTable(TempSalesInvoiceHeader);
        Identifier := 'LEGACY VAT';
        SchemeID := 'LEGACY SCHEME';

        RegistrationNoExport.ApplyLegalIdentity(Document, "Registration No. Party Role"::"Sales Bill-to", '', Identifier, SchemeID);

        Assert.AreEqual('LEGACY VAT', Identifier, 'The disabled feature must preserve provider behavior.');
        Assert.AreEqual('LEGACY SCHEME', SchemeID, 'The disabled feature must preserve the existing scheme.');
    end;

    procedure SetExportPolicy(RegistrationRequired: Boolean; SchemeRequired: Boolean; SchemeID: Text; MaximumLength: Integer)
    begin
        ExportRegistrationRequired := RegistrationRequired;
        ExportSchemeRequired := SchemeRequired;
        ExportScheme := SchemeID;
        ExportMaximumLength := MaximumLength;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Registration No. Export", 'OnApplyLegalIdentityOnBeforeResolveProfileRequirements', '', false, false)]
    local procedure ResolveExportPolicy(Document: RecordRef; PartyRole: Enum "Registration No. Party Role"; Profile: Text; RegistrationNo: Text[50]; CountryCode: Code[10]; var SchemeID: Text; var RegistrationRequired: Boolean; var SchemeRequired: Boolean; var MaximumLength: Integer)
    begin
        if Profile <> 'REGISTRATION-TEST' then
            exit;
        SchemeID := ExportScheme;
        RegistrationRequired := ExportRegistrationRequired;
        SchemeRequired := ExportSchemeRequired;
        MaximumLength := ExportMaximumLength;
    end;

    [Test]
    procedure MasksSupportAsciiAndEscapedLiterals()
    var
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        UnicodeLetter: Char;
        UnicodeDigit: Char;
    begin
        LibraryRegistrationNo.SetFeatureEnabled(true);
        UnicodeLetter := 233;
        UnicodeDigit := 1633;

        Assert.IsTrue(RegistrationNoMgt.MatchesFormat('Ab 0012-/', '@@ ####-?'), 'ASCII letters and separators must match.');
        Assert.IsFalse(RegistrationNoMgt.MatchesFormat(Format(UnicodeLetter), '@'), 'The letter placeholder must accept ASCII letters only.');
        Assert.IsFalse(RegistrationNoMgt.MatchesFormat('1', '@'), 'The letter placeholder must not accept digits.');
        Assert.IsTrue(RegistrationNoMgt.MatchesFormat(Format(UnicodeLetter), '?'), 'The wildcard must still accept non-ASCII characters.');
        Assert.IsTrue(RegistrationNoMgt.MatchesFormat('#@?\', '\#\@\?\\'), 'Escaped placeholders must be literal characters.');
        Assert.IsFalse(RegistrationNoMgt.MatchesFormat('ab12', 'Ab##'), 'Literal characters must be case-sensitive.');
        Assert.IsFalse(RegistrationNoMgt.MatchesFormat('00123', '####'), 'A pattern must match the complete identifier.');
        Assert.IsFalse(RegistrationNoMgt.MatchesFormat(Format(UnicodeDigit), '#'), 'The digit placeholder must accept ASCII digits only.');

        asserterror RegistrationNoMgt.ValidateFormat('@@\');
        Assert.ExpectedError('must not end with an unescaped backslash');
    end;

    [Test]
    procedure AnyConfiguredFormatMayMatch()
    var
        CountryRegion: Record "Country/Region";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        SourceRecordId: RecordId;
    begin
        LibraryRegistrationNo.SetFeatureEnabled(true);
        LibraryERM.CreateCountryRegion(CountryRegion);
        CreateFormat(CountryRegion.Code, 10000, '####');
        CreateFormat(CountryRegion.Code, 20000, '@@ ####');

        RegistrationNoMgt.ValidateRegistrationNo('0012', CountryRegion.Code, SourceRecordId);
        RegistrationNoMgt.ValidateRegistrationNo('Ab 0012', CountryRegion.Code, SourceRecordId);
        RegistrationNoMgt.ValidateRegistrationNo('', CountryRegion.Code, SourceRecordId);

        asserterror RegistrationNoMgt.ValidateRegistrationNo('Ab-0012', CountryRegion.Code, SourceRecordId);
        Assert.ExpectedError('does not match an accepted format');
    end;

    [Test]
    procedure BlankCountryDoesNotUseCompanyFormats()
    var
        CountryRegion: Record "Country/Region";
        CompanyInformation: Record "Company Information";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        SourceRecordId: RecordId;
    begin
        LibraryRegistrationNo.SetFeatureEnabled(true);
        LibraryERM.CreateCountryRegion(CountryRegion);
        CompanyInformation.Get();
        CompanyInformation."Country/Region Code" := CountryRegion.Code;
        CompanyInformation.Modify(false);
        CreateFormat(CountryRegion.Code, 10000, '####');

        RegistrationNoMgt.ValidateRegistrationNo('Ab-0012', '', SourceRecordId);
    end;

    [Test]
    procedure CountryChangeRevalidatesRegistrationNumber()
    var
        CountryRegion: Record "Country/Region";
        TempCustomer: Record Customer temporary;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        LibraryRegistrationNo.SetFeatureEnabled(true);
        TempCustomer.Validate("Registration Number", 'Ab 0012');
        LibraryERM.CreateCountryRegion(CountryRegion);
        CreateFormat(CountryRegion.Code, 10000, '####');

        asserterror TempCustomer.Validate("Country/Region Code", CountryRegion.Code);
        Assert.ExpectedError('does not match an accepted format');
    end;

    [Test]
    procedure DuplicateDiscoveryUsesCompleteNumberAndCountry()
    var
        CountryRegion: Record "Country/Region";
        OtherCountryRegion: Record "Country/Region";
        SourceCustomer: Record Customer;
        MatchingCustomer: Record Customer;
        DifferentNumberCustomer: Record Customer;
        ForeignCustomer: Record Customer;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        Duplicates: List of [RecordId];
        RegistrationNo: Text[50];
    begin
        // [SCENARIO] Duplicate discovery matches the complete registration number within the same country.
        // [GIVEN] Customers share either the full number and country, only the number, or only its first 49 characters.
        LibraryRegistrationNo.SetFeatureEnabled(true);
        LibraryERM.CreateCountryRegion(CountryRegion);
        LibraryERM.CreateCountryRegion(OtherCountryRegion);
        RegistrationNo := PadStr('0012-ab/ ', 49, 'x') + 'A';
        CreateCustomer(SourceCustomer, CountryRegion.Code, RegistrationNo);
        CreateCustomer(MatchingCustomer, CountryRegion.Code, RegistrationNo);
        CreateCustomer(DifferentNumberCustomer, CountryRegion.Code, CopyStr(RegistrationNo, 1, 49) + 'B');
        CreateCustomer(ForeignCustomer, OtherCountryRegion.Code, RegistrationNo);

        // [WHEN] Duplicates are discovered for the source customer's complete number and country.
        RegistrationNoMgt.FindDuplicates(RegistrationNo, CountryRegion.Code, SourceCustomer.RecordId, Duplicates);

        // [THEN] Only the other customer with the complete matching identity is returned.
        Assert.AreEqual(1, Duplicates.Count(), 'Only a complete number in the same country must match.');
        Assert.IsTrue(Duplicates.Contains(MatchingCustomer.RecordId), 'The matching customer was not returned.');
    end;

    [Test]
    procedure DuplicateDiscoveryIgnoresBlankCountry()
    var
        SourceCustomer: Record Customer;
        MatchingCustomer: Record Customer;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        Duplicates: List of [RecordId];
        RegistrationNo: Text[50];
    begin
        // [SCENARIO] A blank country prevents duplicate discovery even when stored identities would match.
        // [GIVEN] Two customers share a registration number and have no country, and an earlier result is present.
        LibraryRegistrationNo.SetFeatureEnabled(true);
        RegistrationNo := PadStr('0012-ab/ ', 49, 'x') + 'A';
        CreateCustomer(SourceCustomer, '', RegistrationNo);
        CreateCustomer(MatchingCustomer, '', RegistrationNo);
        Duplicates.Add(MatchingCustomer.RecordId);

        // [WHEN] Duplicates are discovered without a country.
        RegistrationNoMgt.FindDuplicates(RegistrationNo, '', SourceCustomer.RecordId, Duplicates);

        // [THEN] No duplicates are returned and the earlier result is cleared.
        Assert.AreEqual(0, Duplicates.Count(), 'Blank countries must not produce duplicate matches.');
    end;

    [Test]
    procedure DuplicateDiscoveryIgnoresBlankRegistrationNumber()
    var
        CountryRegion: Record "Country/Region";
        SourceCustomer: Record Customer;
        MatchingCustomer: Record Customer;
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        Duplicates: List of [RecordId];
    begin
        // [SCENARIO] A blank registration number prevents duplicate discovery even when stored identities would match.
        // [GIVEN] Two customers in the same country have no registration number, and an earlier result is present.
        LibraryRegistrationNo.SetFeatureEnabled(true);
        LibraryERM.CreateCountryRegion(CountryRegion);
        CreateCustomer(SourceCustomer, CountryRegion.Code, '');
        CreateCustomer(MatchingCustomer, CountryRegion.Code, '');
        Duplicates.Add(MatchingCustomer.RecordId);

        // [WHEN] Duplicates are discovered without a registration number.
        RegistrationNoMgt.FindDuplicates('', CountryRegion.Code, SourceCustomer.RecordId, Duplicates);

        // [THEN] No duplicates are returned and the earlier result is cleared.
        Assert.AreEqual(0, Duplicates.Count(), 'Blank registration numbers must not match.');
    end;

    [Test]
    procedure DuplicateNotificationRejectsUnsupportedSourceTables()
    var
        DuplicateNotification: Notification;
    begin
        // [SCENARIO] Notification data cannot select a table outside the supported registration masters.
        // [GIVEN] A notification names an unrelated table.
        DuplicateNotification.SetData('RegistrationNo', 'Ab 0012');
        DuplicateNotification.SetData('CountryCode', 'ZZ');
        DuplicateNotification.SetData('SourceTableNo', Format(Database::"Country/Region"));
        DuplicateNotification.SetData('SourcePosition', '');

        // [WHEN] The duplicate notification action is invoked.
        asserterror RegistrationNoMgt.ShowDuplicates(DuplicateNotification);

        // [THEN] The table is rejected before the source record is opened or positioned.
        Assert.ExpectedError('is not supported for registration number duplicate discovery');
    end;

    [Test]
    procedure DuplicateNotificationRejectsInvalidSourceTableNo()
    var
        DuplicateNotification: Notification;
    begin
        // [SCENARIO] Notification data cannot select an invalid table number.
        // [GIVEN] A notification names table zero.
        DuplicateNotification.SetData('RegistrationNo', 'Ab 0012');
        DuplicateNotification.SetData('CountryCode', 'ZZ');
        DuplicateNotification.SetData('SourceTableNo', Format(0));
        DuplicateNotification.SetData('SourcePosition', '');

        // [WHEN] The duplicate notification action is invoked.
        asserterror RegistrationNoMgt.ShowDuplicates(DuplicateNotification);

        // [THEN] The invalid table number is rejected before the source record is opened or positioned.
        Assert.ExpectedError('is not supported for registration number duplicate discovery');
    end;

    [Test]
    procedure HandledDuplicateSearchStillRaisesAfterEvent()
    var
        CountryRegion: Record "Country/Region";
        Customer: array[2] of Record Customer;
        RegistrationNoFoundation: Codeunit "Registration No. Foundation";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        Duplicates: List of [RecordId];
    begin
        // [SCENARIO] Handling duplicate discovery skips the default scan but still allows after-event processing.
        LibraryRegistrationNo.SetFeatureEnabled(true);

        // [GIVEN] A subscriber supplies a duplicate that the default scan would also find.
        LibraryERM.CreateCountryRegion(CountryRegion);
        CreateCustomer(Customer[1], CountryRegion.Code, 'Handled 0012');
        CreateCustomer(Customer[2], CountryRegion.Code, Customer[1]."Registration Number");
        RegistrationNoFoundation.SetHandledDuplicateSearch(Customer[2].RecordId, Customer[1].RecordId);
        BindSubscription(RegistrationNoFoundation);

        // [WHEN] Duplicate discovery is handled by the subscriber.
        RegistrationNoMgt.FindDuplicates(Customer[1]."Registration Number", CountryRegion.Code, Customer[1].RecordId, Duplicates);
        UnbindSubscription(RegistrationNoFoundation);

        // [THEN] The supplied duplicate and after-event addition are returned without a second default-scan match.
        Assert.AreEqual(2, Duplicates.Count(), 'The handled search must skip the default scan and still raise the after-event.');
        Assert.IsTrue(Duplicates.Contains(Customer[2].RecordId), 'The before-event result must be preserved.');
        Assert.IsTrue(Duplicates.Contains(Customer[1].RecordId), 'The after-event must be able to extend a handled result.');
    end;

    [Test]
    procedure LinkedRecordsRepresentOneOrganization()
    var
        CountryRegion: Record "Country/Region";
        Customer: Record Customer;
        Vendor: Record Vendor;
        Contact: Record Contact;
        ContactBusinessRelation: Record "Contact Business Relation";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        EmptySourceRecordId: RecordId;
        Duplicates: List of [RecordId];
    begin
        LibraryRegistrationNo.SetFeatureEnabled(true);
        LibraryERM.CreateCountryRegion(CountryRegion);
        CreateCustomer(Customer, CountryRegion.Code, 'Ab 0012');
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate("Country/Region Code", CountryRegion.Code);
        Vendor.Validate("Registration Number", Customer."Registration Number");
        Vendor.Modify(false);
        LibraryMarketing.CreateCompanyContact(Contact);
        Contact.Validate("Country/Region Code", CountryRegion.Code);
        Contact.Validate("Registration Number", Customer."Registration Number");
        Contact.Modify(false);

        // Replace any automatically created CRM links with the shared contact for this organization.
        if ContactBusinessRelation.FindByRelation(ContactBusinessRelation."Link to Table"::Customer, Customer."No.") then
            ContactBusinessRelation.Delete(true);
        if ContactBusinessRelation.FindByRelation(ContactBusinessRelation."Link to Table"::Vendor, Vendor."No.") then
            ContactBusinessRelation.Delete(true);
        ContactBusinessRelation.Reset();
        LibraryMarketing.CreateBusinessRelationBetweenContactAndCustomer(ContactBusinessRelation, Contact."No.", Customer."No.");
        LibraryMarketing.CreateBusinessRelationBetweenContactAndVendor(ContactBusinessRelation, Contact."No.", Vendor."No.");

        RegistrationNoMgt.FindDuplicates('Ab 0012', CountryRegion.Code, EmptySourceRecordId, Duplicates);
        Assert.AreEqual(1, Duplicates.Count(), 'Linked customer, vendor, and contact must count as one organization.');

        RegistrationNoMgt.FindDuplicates('Ab 0012', CountryRegion.Code, Customer.RecordId, Duplicates);
        Assert.AreEqual(0, Duplicates.Count(), 'All linked representations of the source must be excluded.');
    end;

    [Test]
    procedure DuplicateDiscoveryHandlesLiteralMasterNumbers()
    var
        CountryRegion: Record "Country/Region";
        Customer: Record Customer;
        FirstCustomer: Record Customer;
        LastCustomer: Record Customer;
        Vendor: Record Vendor;
        Contact: Record Contact;
        ContactBusinessRelation: Record "Contact Business Relation";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        EmptySourceRecordId: RecordId;
        Duplicates: List of [RecordId];
        CustomerNo: Code[20];
        CandidateIndex: Integer;
    begin
        // [SCENARIO] Relationship discovery treats master numbers literally and preserves linked-source exclusion.
        LibraryRegistrationNo.SetFeatureEnabled(true);

        // [GIVEN] Many matching customers with filter metacharacters in their numbers.
        LibraryERM.CreateCountryRegion(CountryRegion);
        for CandidateIndex := 1 to 101 do begin
            CreateCustomer(Customer, CountryRegion.Code, 'Batched 0012');
            CustomerNo := CopyStr(CountryRegion.Code + Format(CandidateIndex, 0, '<Integer,3><Filler Character,0>') + '|''*?', 1, MaxStrLen(CustomerNo));
            Customer.Rename(CustomerNo);
            if CandidateIndex = 1 then
                FirstCustomer := Customer;
        end;
        LastCustomer := Customer;

        // [GIVEN] The last customer shares a contact with a vendor whose number equals the first customer's number.
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Rename(FirstCustomer."No.");
        Vendor.Validate("Country/Region Code", CountryRegion.Code);
        Vendor.Validate("Registration Number", LastCustomer."Registration Number");
        Vendor.Modify(false);
        LibraryMarketing.CreateCompanyContact(Contact);
        Contact.Validate("Country/Region Code", CountryRegion.Code);
        Contact.Validate("Registration Number", LastCustomer."Registration Number");
        Contact.Modify(false);
        if ContactBusinessRelation.FindByRelation(ContactBusinessRelation."Link to Table"::Customer, LastCustomer."No.") then
            ContactBusinessRelation.Delete(true);
        if ContactBusinessRelation.FindByRelation(ContactBusinessRelation."Link to Table"::Vendor, Vendor."No.") then
            ContactBusinessRelation.Delete(true);
        ContactBusinessRelation.Reset();
        LibraryMarketing.CreateBusinessRelationBetweenContactAndCustomer(ContactBusinessRelation, Contact."No.", LastCustomer."No.");
        LibraryMarketing.CreateBusinessRelationBetweenContactAndVendor(ContactBusinessRelation, Contact."No.", Vendor."No.");

        // [WHEN] All matching organizations are discovered.
        RegistrationNoMgt.FindDuplicates(LastCustomer."Registration Number", CountryRegion.Code, EmptySourceRecordId, Duplicates);

        // [THEN] All customers are retained, without additional vendor or contact representations.
        Assert.AreEqual(101, Duplicates.Count(), 'Relationship discovery must preserve every distinct customer organization.');
        Assert.IsTrue(Duplicates.Contains(FirstCustomer.RecordId), 'The first customer must be retained.');
        Assert.IsTrue(Duplicates.Contains(LastCustomer.RecordId), 'The last customer must be retained.');
        Assert.IsFalse(Duplicates.Contains(Vendor.RecordId), 'The linked vendor must not add another organization.');
        Assert.IsFalse(Duplicates.Contains(Contact.RecordId), 'The linked contact must not add another organization.');

        // [WHEN] The linked vendor is the source.
        RegistrationNoMgt.FindDuplicates(LastCustomer."Registration Number", CountryRegion.Code, Vendor.RecordId, Duplicates);

        // [THEN] Its linked customer is excluded, not the unrelated customer with the same master number.
        Assert.AreEqual(100, Duplicates.Count(), 'The source organization must be excluded from relationship discovery.');
        Assert.IsFalse(Duplicates.Contains(LastCustomer.RecordId), 'The linked source organization must be excluded.');
        Assert.IsTrue(Duplicates.Contains(FirstCustomer.RecordId), 'Customer and vendor relationships must remain separate.');
    end;

    [Test]
    procedure DeletingCountryRemovesItsFormats()
    var
        CountryRegion: Record "Country/Region";
        RegistrationNoFormat: Record "Registration No. Format";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
    begin
        LibraryRegistrationNo.SetFeatureEnabled(true);
        LibraryERM.CreateCountryRegion(CountryRegion);
        CreateFormat(CountryRegion.Code, 10000, '####');

        CountryRegion.Delete(true);

        RegistrationNoFormat.SetRange("Country/Region Code", CountryRegion.Code);
        Assert.IsTrue(RegistrationNoFormat.IsEmpty(), 'Deleting a country must remove its registration formats.');
    end;

    [Test]
    procedure DisabledFeaturePreservesLegacyResolutionAndValidation()
    var
        TempCustomer: Record Customer temporary;
        CountryRegion: Record "Country/Region";
        RegistrationNoFoundation: Codeunit "Registration No. Foundation";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        StoredRegistrationNo: Text[50];
    begin
        LibraryRegistrationNo.SetFeatureEnabled(false);
        StoredRegistrationNo := PadStr('Stored 0012-/ ', 50, 's');
        TempCustomer."Registration Number" := StoredRegistrationNo;
        TempCustomer."Country/Region Code" := 'ZZ';
        BindSubscription(RegistrationNoFoundation);

        Assert.AreEqual(StoredRegistrationNo, TempCustomer.GetRegistrationNumber(), 'Disabled features must not invoke the new resolver.');
        LibraryERM.CreateCountryRegion(CountryRegion);
        CreateFormat(CountryRegion.Code, 10000, '####');
        RegistrationNoMgt.ValidateRegistrationNo('Not digits', CountryRegion.Code, TempCustomer.RecordId);
        UnbindSubscription(RegistrationNoFoundation);

        LibraryRegistrationNo.SetFeatureEnabled(true);
        asserterror RegistrationNoMgt.ValidateRegistrationNo('Not digits', CountryRegion.Code, TempCustomer.RecordId);
        Assert.ExpectedError('does not match an accepted format');
    end;

    [Test]
    procedure ReportsCutOverOnlyAfterCompanyMigrationCompletes()
    var
        CompanyInformation: Record "Company Information";
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        RegistrationNoFeature: Codeunit "Registration No. Feature";
        LibraryRegistrationNo: Codeunit "Library - Registration No.";
        SnapshotNo: Text[50];
        SnapshotCountry: Code[10];
        LegacyCompanyNo: Text;
    begin
        LibraryRegistrationNo.SetFeatureEnabled(true);
        FeatureDataUpdateStatus.Get(RegistrationNoFeature.GetFeatureKey(), CompanyName());
        FeatureDataUpdateStatus."Feature Status" := FeatureDataUpdateStatus."Feature Status"::Pending;
        FeatureDataUpdateStatus.Modify();
        CompanyInformation.Get();
        LegacyCompanyNo := CompanyInformation.GetRegistrationNumber();

        Assert.IsFalse(RegistrationNoFeature.IsEnabled(), 'Enabling the environment key must not bypass company migration.');
        Assert.AreEqual(LegacyCompanyNo, RegistrationNoMgt.GetCompanyRegistrationForReport('Historical', CompanyInformation), 'Pending companies must keep the legacy report behavior.');
        Assert.AreEqual('Local snapshot', RegistrationNoMgt.GetDocumentRegistrationForReport('W1 snapshot', 'Local snapshot'), 'Pending companies must keep localized document values.');
        RegistrationNoMgt.GetCompanyRegistrationSnapshot(SnapshotNo, SnapshotCountry);
        Assert.AreEqual(LegacyCompanyNo, SnapshotNo, 'Snapshot capture must remain active before cutover.');
        Assert.AreEqual(CompanyInformation."Country/Region Code", SnapshotCountry, 'Capture must retain the company country before cutover.');

        LibraryRegistrationNo.SetFeatureEnabled(true);
        Assert.AreEqual('Historical', RegistrationNoMgt.GetCompanyRegistrationForReport('Historical', CompanyInformation), 'Completed companies must use stored company snapshots.');
        Assert.AreEqual('', RegistrationNoMgt.GetCompanyRegistrationForReport('', CompanyInformation), 'An enabled report must not fill a missing historical snapshot.');
        Assert.AreEqual('W1 snapshot', RegistrationNoMgt.GetDocumentRegistrationForReport('W1 snapshot', 'Local snapshot'), 'Completed companies must use global document snapshots.');
    end;

    procedure SetHandledDuplicateSearch(DuplicateRecordId: RecordId; AdditionalDuplicateRecordId: RecordId)
    begin
        DuplicateSearchHandled := true;
        HandledDuplicateRecordId := DuplicateRecordId;
        AfterDuplicateRecordId := AdditionalDuplicateRecordId;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Registration No. Mgt.", 'OnBeforeFindDuplicates', '', false, false)]
    local procedure HandleDuplicateSearch(RegistrationNumber: Text[50]; CountryCode: Code[10]; SourceRecordId: RecordId; var Duplicates: List of [RecordId]; var IsHandled: Boolean)
    begin
        if IsHandled or not DuplicateSearchHandled then
            exit;
        Duplicates.Add(HandledDuplicateRecordId);
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Registration No. Mgt.", 'OnAfterFindDuplicates', '', false, false)]
    local procedure ExtendHandledDuplicateSearch(RegistrationNumber: Text[50]; CountryCode: Code[10]; SourceRecordId: RecordId; var Duplicates: List of [RecordId])
    begin
        if DuplicateSearchHandled then
            Duplicates.Add(AfterDuplicateRecordId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Registration No. Mgt.", 'OnAfterGetRegistrationNo', '', false, false)]
    local procedure ResolveRegistrationNo(RegistrationNumber: Text[50]; CountryCode: Code[10]; SourceRecordId: RecordId; var ResolvedRegistrationNumber: Text[50])
    begin
        if SourceRecordId.TableNo <> Database::"Company Information" then
            Assert.AreEqual(PadStr('Stored 0012-/ ', 50, 's'), RegistrationNumber, 'The resolver must receive the current stored value.');
        Assert.AreEqual('ZZ', CountryCode, 'The resolver must receive the source country.');
        Assert.IsTrue(
            SourceRecordId.TableNo in [Database::Customer, Database::Vendor, Database::Contact, Database::"Company Information"],
            'Only master records may use live registration resolution.');
        ResolvedRegistrationNumber := PadStr('Resolved 0012-/ ', 50, 'r');
    end;

    [EventSubscriber(ObjectType::Table, Database::"Company Information", 'OnAfterGetRegistrationNumber', '', false, false)]
    local procedure AppendLegacyCompanyRegistrationSuffix(var Result: Text)
    begin
        if not AppendLegacyCompanySuffix then
            exit;
        Assert.AreEqual(PadStr('Resolved 0012-/ ', 50, 'r'), Result, 'The existing company event must run after shared resolution.');
        Result += ' legacy suffix';
    end;

    procedure SetAppendLegacyCompanySuffix(NewAppendLegacyCompanySuffix: Boolean)
    begin
        AppendLegacyCompanySuffix := NewAppendLegacyCompanySuffix;
    end;

    local procedure AssertPostedRegistrationSnapshot(PostedDocument: Variant; RegistrationFieldNo: Integer)
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        PostedDocumentRef: RecordRef;
    begin
        PostedDocumentRef.GetTable(PostedDocument);
        Assert.AreEqual(PadStr('Counterparty 0012-/ ', 50, 'n'), Format(PostedDocumentRef.Field(RegistrationFieldNo).Value), 'The complete counterparty registration must survive posting transfer.');
        Assert.AreEqual('AA', Format(PostedDocumentRef.Field(SalesInvoiceHeader.FieldNo("Registration Country/Region")).Value), 'The counterparty country must survive posting transfer.');
        Assert.AreEqual(PadStr('Resolved 0012-/ ', 50, 'r'), Format(PostedDocumentRef.Field(SalesInvoiceHeader.FieldNo("Company Registration No.")).Value), 'The company snapshot must use the shared resolver.');
        Assert.AreEqual('ZZ', Format(PostedDocumentRef.Field(SalesInvoiceHeader.FieldNo("Company Reg. Country/Region")).Value), 'The company snapshot must use its own country.');
    end;

    local procedure CreateFormat(CountryCode: Code[10]; LineNo: Integer; RegistrationFormat: Text[50])
    var
        RegistrationNoFormat: Record "Registration No. Format";
    begin
        RegistrationNoFormat.Validate("Country/Region Code", CountryCode);
        RegistrationNoFormat."Line No." := LineNo;
        RegistrationNoFormat.Validate(Format, RegistrationFormat);
        RegistrationNoFormat.Insert(true);
    end;

    local procedure CreateCustomer(var Customer: Record Customer; CountryCode: Code[10]; RegistrationNo: Text[50])
    begin
        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("Country/Region Code", CountryCode);
        // Duplicate-discovery fixtures must not invoke localized duplicate-validation UI.
        Customer."Registration Number" := RegistrationNo;
        Customer.Modify(false);
    end;
}
