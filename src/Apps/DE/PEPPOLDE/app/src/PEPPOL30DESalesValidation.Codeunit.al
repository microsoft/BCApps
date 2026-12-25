// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Peppol.DE;

using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Foundation.Company;
using Microsoft.Inventory.Location;
using Microsoft.Peppol;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using System.Reflection;

codeunit 37400 "PEPPOL30 DE Sales Validation" implements "PEPPOL30 Validation"
{
    TableNo = "Sales Header";
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    var
        PEPPOL30SalesValidation: Codeunit "PEPPOL30 Sales Validation";
        MissingCompInfIdentifierErr: Label 'You must specify either GLN, VAT Registration No., or Registration No. in %1.', Comment = '%1=Company Information';
        MissingCompInfIdentifierTitleErr: Label 'Company information is incomplete';
        MissingCompInfIdentifierDetailedErr: Label 'Specify a GLN, VAT Registration No., or Registration No. in Company Information, and then try again.';
        MissingCustGLNOrVATRegNoErr: Label 'You must specify either GLN or VAT Registration No. for Customer %1.', Comment = '%1 = Customer No.';
        ShowCompanyInformationLbl: Label 'Show Company Information';
        UnsupportedDocumentErr: Label 'The posted sales document type is not supported for PEPPOL 3.0 validation.';

    trigger OnRun()
    begin
        ValidateDocument(Rec);
        ValidateDocumentLines(Rec);
    end;

    procedure ValidateDocument(RecordVariant: Variant)
    var
        SalesHeader: Record "Sales Header";
    begin
        SalesHeader := RecordVariant;
        CheckSalesDocumentDE(SalesHeader);
    end;

    procedure ValidateDocumentLines(RecordVariant: Variant)
    begin
        PEPPOL30SalesValidation.ValidateDocumentLines(RecordVariant);
    end;

    procedure ValidateDocumentLine(RecordVariant: Variant)
    begin
        PEPPOL30SalesValidation.ValidateDocumentLine(RecordVariant);
    end;

    procedure ValidateLineTypeAndDescription(RecordVariant: Variant): Boolean
    begin
        exit(PEPPOL30SalesValidation.ValidateLineTypeAndDescription(RecordVariant));
    end;

    procedure ValidatePostedDocument(RecordVariant: Variant)
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesHeader: Record "Sales Header";
        DataTypeMgt: Codeunit "Data Type Management";
        RecordRef: RecordRef;
    begin
        if not DataTypeMgt.GetRecordRef(RecordVariant, RecordRef) then
            exit;

        case RecordRef.Number() of
            Database::"Sales Invoice Header":
                begin
                    SalesInvoiceHeader := RecordVariant;
                    SalesHeader.TransferFields(SalesInvoiceHeader);
                    SalesHeader."Document Type" := SalesHeader."Document Type"::Invoice;
                    CheckSalesDocumentDE(SalesHeader);
                    PEPPOL30SalesValidation.ValidateDocumentLines(SalesHeader);
                end;
            Database::"Sales Cr.Memo Header":
                begin
                    SalesCrMemoHeader := RecordVariant;
                    SalesHeader.TransferFields(SalesCrMemoHeader);
                    SalesHeader."Document Type" := SalesHeader."Document Type"::"Credit Memo";
                    CheckSalesDocumentDE(SalesHeader);
                    PEPPOL30SalesValidation.ValidateDocumentLines(SalesHeader);
                end;
            else
                Error(UnsupportedDocumentErr);
        end;
    end;

    /// <summary>
    /// DE-specific re-implementation of the W1 PEPPOL30 Sales Validation Impl.CheckSalesDocument.
    /// W1 helper procedures are reused where exposed; the rest mirrors W1 with DE deviations marked.
    /// </summary>
    local procedure CheckSalesDocumentDE(SalesHeader: Record "Sales Header")
    var
        CompanyInfo: Record "Company Information";
        Customer: Record Customer;
        GLSetup: Record "General Ledger Setup";
        ResponsibilityCenter: Record "Responsibility Center";
        DEContext: Codeunit "PEPPOL30 DE Context";
        MissingCompanyIdentifierError: ErrorInfo;
    begin
        CompanyInfo.Get();
        GLSetup.Get();

        PEPPOL30SalesValidation.CheckCurrencyCode(SalesHeader."Currency Code");

        if SalesHeader."Responsibility Center" <> '' then begin
            ResponsibilityCenter.Get(SalesHeader."Responsibility Center");
            ResponsibilityCenter.TestField(Name);
            ResponsibilityCenter.TestField(Address);
            ResponsibilityCenter.TestField(City);
            ResponsibilityCenter.TestField("Post Code");
            ResponsibilityCenter.TestField("Country/Region Code");
        end else begin
            CompanyInfo.TestField(Name);
            CompanyInfo.TestField(Address);
            CompanyInfo.TestField(City);
            CompanyInfo.TestField("Post Code");
        end;

        CompanyInfo.TestField("Country/Region Code");
        PEPPOL30SalesValidation.CheckCountryRegionCode(CompanyInfo."Country/Region Code");

        if (CompanyInfo.GLN + CompanyInfo."VAT Registration No." = '') and
           not (CompanyInfo."Use Reg. No. in E-Document" and (CompanyInfo."Registration No." <> ''))
        then begin
            MissingCompanyIdentifierError.Title := MissingCompInfIdentifierTitleErr;
            MissingCompanyIdentifierError.Message := StrSubstNo(MissingCompInfIdentifierErr, CompanyInfo.TableCaption());
            MissingCompanyIdentifierError.DetailedMessage := MissingCompInfIdentifierDetailedErr;
            MissingCompanyIdentifierError.RecordId := CompanyInfo.RecordId;
            MissingCompanyIdentifierError.PageNo := Page::"Company Information";
            MissingCompanyIdentifierError.AddNavigationAction(ShowCompanyInformationLbl);
            Error(MissingCompanyIdentifierError);
        end;

        SalesHeader.TestField("Bill-to Name");
        SalesHeader.TestField("Bill-to Address");
        SalesHeader.TestField("Bill-to City");
        SalesHeader.TestField("Bill-to Post Code");
        SalesHeader.TestField("Bill-to Country/Region Code");
        PEPPOL30SalesValidation.CheckCountryRegionCode(SalesHeader."Bill-to Country/Region Code");

        // DE deviation #1: skip the Customer GLN/VAT identifier check when the document carries a
        // routing number (a Leitweg-ID on the document Buyer Reference, or an E-Invoice Routing No.
        // on the bill-to customer). The flag is computed by "E-Document DE Helper".HasRoutingNo and
        // pushed by the EDocumentDE bridge before the W1 PEPPOL bridge runs.
        if not (DEContext.HasContext() and DEContext.GetSkipCustomerVATRegNoCheck()) then
            if (SalesHeader."Document Type" in [SalesHeader."Document Type"::Invoice, SalesHeader."Document Type"::Order, SalesHeader."Document Type"::"Credit Memo"]) and
               Customer.Get(SalesHeader."Bill-to Customer No.")
            then
                if ((Customer.GLN + Customer."VAT Registration No.") = '') and
                   not (Customer."Use Reg. No. in E-Document" and (Customer."Registration Number" <> ''))
                then
                    Error(MissingCustGLNOrVATRegNoErr, Customer."No.");

        if SalesHeader."Document Type" = SalesHeader."Document Type"::"Credit Memo" then
            if SalesHeader."Applies-to Doc. Type" = SalesHeader."Applies-to Doc. Type"::Invoice then
                SalesHeader.TestField("Applies-to Doc. No.");

        if SalesHeader."Document Type" in [SalesHeader."Document Type"::Invoice, SalesHeader."Document Type"::Order] then
            SalesHeader.TestField("Shipment Date");

        // DE deviation #2: omit SalesHeader.TestField("Your Reference") — Your Reference is not required for DE.

        PEPPOL30SalesValidation.CheckShipToAddress(SalesHeader);

        // DE deviation #3: a deliver-to address (BG-15) must have country, city and post code (BR-57, PEPPOL DE-R-010, DE-R-011).
        // A blank country is an error here, so the export does not silently write the company country.
        // Skipped when the EDocumentDE format (XRechnung, ZUGFeRD) omits an address without them from the file.
        if not (DEContext.HasContext() and DEContext.GetSkipDeliverToAddressCheck()) then
            CheckDeliverToCountryCityAndPostCode(SalesHeader);

        SalesHeader.TestField("Due Date");

        if CompanyInfo.IBAN = '' then
            CompanyInfo.TestField("Bank Account No.");
        CompanyInfo.TestField("Bank Branch No.");
        CompanyInfo.TestField("SWIFT Code");

        // DE deviation #4: additional Sell-to E-Mail check. Skipped when the EDocumentDE format
        // (XRechnung, ZUGFeRD) resolves the buyer e-mail and buyer electronic address (BT-49) itself.
        if not (DEContext.HasContext() and DEContext.GetSkipSellToEMailCheck()) then
            SalesHeader.TestField("Sell-to E-Mail");
    end;

    local procedure CheckDeliverToCountryCityAndPostCode(SalesHeader: Record "Sales Header")
    begin
        // Without any ship-to field no deliver-to address is exported.
        if (SalesHeader."Ship-to Address" = '') and
           (SalesHeader."Ship-to Address 2" = '') and
           (SalesHeader."Ship-to City" = '') and
           (SalesHeader."Ship-to Post Code" = '') and
           (SalesHeader."Ship-to County" = '') and
           (SalesHeader."Ship-to Country/Region Code" = '')
        then
            exit;

        SalesHeader.TestField("Ship-to Country/Region Code");
        SalesHeader.TestField("Ship-to City");
        SalesHeader.TestField("Ship-to Post Code");
    end;
}
