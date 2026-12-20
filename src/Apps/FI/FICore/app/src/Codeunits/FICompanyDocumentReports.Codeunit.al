// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Finance.Core;
using Microsoft.Foundation.Company;
using Microsoft.Inventory.Reports;
using Microsoft.Projects.Resources.Resource;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.FinanceCharge;
using Microsoft.Sales.History;
using Microsoft.Sales.Reminder;
using Microsoft.Sales.Setup;
using Microsoft.Service.Document;
using Microsoft.Service.History;
using Microsoft.Service.Reports;

codeunit 13545 "FI Company Document Reports"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "Company Information" = r;

    [EventSubscriber(ObjectType::Table, Database::"Company Information", OnSetRegistrationInformation, '', false, false)]
    local procedure SetRegistrationInformation(var CompanyInformation: Record "Company Information"; RegistrationNumber: Code[20]; RegisteredOffice: Text[50]; ValidateFields: Boolean)
    begin
        if not IsEnabled() then
            exit;

#if not CLEAN30
#pragma warning disable AL0801
#endif
        if ValidateFields then begin
            CompanyInformation.Validate("Business Identity Code", RegistrationNumber);
            CompanyInformation.Validate("Registered Home City", RegisteredOffice);
        end else begin
            CompanyInformation."Business Identity Code" := RegistrationNumber;
            CompanyInformation."Registered Home City" := RegisteredOffice;
        end;
#if not CLEAN30
#pragma warning restore AL0801
#endif
    end;

    [EventSubscriber(ObjectType::Table, Database::"Company Information", OnBeforeTestRegistrationNumber, '', false, false)]
    local procedure TestRegistrationNumber(sender: Record "Company Information"; var IsHandled: Boolean)
    begin
        if IsHandled or not IsEnabled() then
            exit;

#if not CLEAN30
#pragma warning disable AL0801
#endif
        sender.TestField("Business Identity Code");
#if not CLEAN30
#pragma warning restore AL0801
#endif
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Company Information", OnGetRegistrationNumber, '', false, false)]
    local procedure ProvideRegistrationNumber(CompanyInformation: Record "Company Information"; var Result: Text; var IsHandled: Boolean)
    begin
        if IsHandled or not IsEnabled() then
            exit;

#if not CLEAN30
#pragma warning disable AL0801
#endif
        Result := CompanyInformation."Business Identity Code";
#if not CLEAN30
#pragma warning restore AL0801
#endif
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Company Information", OnAfterGetRegistrationNumber, '', false, false)]
    local procedure GetRegistrationNumber(sender: Record "Company Information"; var Result: Text)
    begin
        if not IsEnabled() then
            exit;

#if not CLEAN30
#pragma warning disable AL0801
#endif
        Result := sender."Business Identity Code";
#if not CLEAN30
#pragma warning restore AL0801
#endif
    end;

    [EventSubscriber(ObjectType::Table, Database::"Company Information", OnAfterGetRegistrationNumberLbl, '', false, false)]
    local procedure GetRegistrationNumberCaption(sender: Record "Company Information"; var Result: Text)
    begin
        if not IsEnabled() then
            exit;

#if not CLEAN30
#pragma warning disable AL0801
#endif
        Result := sender.FieldCaption("Business Identity Code");
#if not CLEAN30
#pragma warning restore AL0801
#endif
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Header", OnAfterGetLegalStatement, '', false, false)]
    local procedure GetSalesLegalStatement(SalesHeader: Record "Sales Header"; var Result: Text)
    begin
        if not IsEnabled() then
            exit;

        Result := '';
        if SalesHeader."EU 3-Party Trade" then
            Result := SalesHeader.FieldCaption("EU 3-Party Trade");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Invoice Header", OnAfterGetLegalStatement, '', false, false)]
    local procedure GetPostedSalesLegalStatement(SalesInvoiceHeader: Record "Sales Invoice Header"; var Result: Text)
    begin
        if not IsEnabled() then
            exit;

        Result := '';
        if SalesInvoiceHeader."EU 3-Party Trade" then
            Result := SalesInvoiceHeader.FieldCaption("EU 3-Party Trade");
    end;

    [EventSubscriber(ObjectType::Report, Report::"Price List", OnGetCompanyIdentity, '', false, false)]
    local procedure PriceListIdentity(CompanyInformation: Record "Company Information"; var BusinessIdentityCode: Text; var RegisteredHomeCity: Text; var BusinessIdentityCodeCaption: Text; var RegisteredHomeCityCaption: Text)
    begin
        AssignCompanyIdentity(CompanyInformation, BusinessIdentityCode, RegisteredHomeCity, BusinessIdentityCodeCaption, RegisteredHomeCityCaption);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Resource - Price List", OnGetCompanyIdentity, '', false, false)]
    local procedure ResourcePriceListIdentity(CompanyInformation: Record "Company Information"; var BusinessIdentityCode: Text; var RegisteredHomeCity: Text; var BusinessIdentityCodeCaption: Text; var RegisteredHomeCityCaption: Text)
    begin
        AssignCompanyIdentity(CompanyInformation, BusinessIdentityCode, RegisteredHomeCity, BusinessIdentityCodeCaption, RegisteredHomeCityCaption);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Blanket Purchase Order", OnGetCompanyIdentity, '', false, false)]
    local procedure BlanketPurchaseOrderIdentity(CompanyInformation: Record "Company Information"; var BusinessIdentityCode: Text; var RegisteredHomeCity: Text; var BusinessIdentityCodeCaption: Text; var RegisteredHomeCityCaption: Text)
    begin
        AssignCompanyIdentity(CompanyInformation, BusinessIdentityCode, RegisteredHomeCity, BusinessIdentityCodeCaption, RegisteredHomeCityCaption);
    end;

    [EventSubscriber(ObjectType::Report, Report::Order, OnGetCompanyIdentity, '', false, false)]
    local procedure PurchaseOrderIdentity(CompanyInformation: Record "Company Information"; var BusinessIdentityCode: Text; var RegisteredHomeCity: Text; var BusinessIdentityCodeCaption: Text; var RegisteredHomeCityCaption: Text)
    begin
        AssignCompanyIdentity(CompanyInformation, BusinessIdentityCode, RegisteredHomeCity, BusinessIdentityCodeCaption, RegisteredHomeCityCaption);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Purchase - Quote", OnGetCompanyIdentity, '', false, false)]
    local procedure PurchaseQuoteIdentity(CompanyInformation: Record "Company Information"; var BusinessIdentityCode: Text; var RegisteredHomeCity: Text; var BusinessIdentityCodeCaption: Text; var RegisteredHomeCityCaption: Text)
    begin
        AssignCompanyIdentity(CompanyInformation, BusinessIdentityCode, RegisteredHomeCity, BusinessIdentityCodeCaption, RegisteredHomeCityCaption);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Purchase - Credit Memo", OnGetCompanyIdentity, '', false, false)]
    local procedure PurchaseCreditMemoIdentity(CompanyInformation: Record "Company Information"; var BusinessIdentityCode: Text; var RegisteredHomeCity: Text; var BusinessIdentityCodeCaption: Text; var RegisteredHomeCityCaption: Text)
    begin
        AssignCompanyIdentity(CompanyInformation, BusinessIdentityCode, RegisteredHomeCity, BusinessIdentityCodeCaption, RegisteredHomeCityCaption);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Purchase - Invoice", OnGetCompanyIdentity, '', false, false)]
    local procedure PurchaseInvoiceIdentity(CompanyInformation: Record "Company Information"; var BusinessIdentityCode: Text; var RegisteredHomeCity: Text; var BusinessIdentityCodeCaption: Text; var RegisteredHomeCityCaption: Text)
    begin
        AssignCompanyIdentity(CompanyInformation, BusinessIdentityCode, RegisteredHomeCity, BusinessIdentityCodeCaption, RegisteredHomeCityCaption);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Purchase - Receipt", OnGetCompanyIdentity, '', false, false)]
    local procedure PurchaseReceiptIdentity(CompanyInformation: Record "Company Information"; var BusinessIdentityCode: Text; var RegisteredHomeCity: Text; var BusinessIdentityCodeCaption: Text; var RegisteredHomeCityCaption: Text)
    begin
        AssignCompanyIdentity(CompanyInformation, BusinessIdentityCode, RegisteredHomeCity, BusinessIdentityCodeCaption, RegisteredHomeCityCaption);
    end;

    [EventSubscriber(ObjectType::Report, Report::Statement, OnGetCompanyIdentity, '', false, false)]
    local procedure StatementIdentity(CompanyInformation: Record "Company Information"; var BusinessIdentityCode: Text; var RegisteredHomeCity: Text; var BusinessIdentityCodeCaption: Text; var RegisteredHomeCityCaption: Text)
    begin
        AssignCompanyIdentity(CompanyInformation, BusinessIdentityCode, RegisteredHomeCity, BusinessIdentityCodeCaption, RegisteredHomeCityCaption);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Blanket Sales Order", OnGetCompanyIdentity, '', false, false)]
    local procedure BlanketSalesOrderIdentity(CompanyInformation: Record "Company Information"; var BusinessIdentityCode: Text; var RegisteredHomeCity: Text; var BusinessIdentityCodeCaption: Text; var RegisteredHomeCityCaption: Text)
    begin
        AssignCompanyIdentity(CompanyInformation, BusinessIdentityCode, RegisteredHomeCity, BusinessIdentityCodeCaption, RegisteredHomeCityCaption);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Finance Charge Memo", OnGetCompanyIdentity, '', false, false)]
    local procedure FinanceChargeMemoIdentity(CompanyInformation: Record "Company Information"; var BusinessIdentityCode: Text; var RegisteredHomeCity: Text; var BusinessIdentityCodeCaption: Text; var RegisteredHomeCityCaption: Text)
    begin
        AssignCompanyIdentity(CompanyInformation, BusinessIdentityCode, RegisteredHomeCity, BusinessIdentityCodeCaption, RegisteredHomeCityCaption);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Sales - Shipment", OnGetCompanyIdentity, '', false, false)]
    local procedure SalesShipmentIdentity(CompanyInformation: Record "Company Information"; var BusinessIdentityCode: Text; var RegisteredHomeCity: Text; var BusinessIdentityCodeCaption: Text; var RegisteredHomeCityCaption: Text)
    begin
        AssignCompanyIdentity(CompanyInformation, BusinessIdentityCode, RegisteredHomeCity, BusinessIdentityCodeCaption, RegisteredHomeCityCaption);
    end;

    [EventSubscriber(ObjectType::Report, Report::Reminder, OnGetCompanyIdentity, '', false, false)]
    local procedure ReminderIdentity(CompanyInformation: Record "Company Information"; var BusinessIdentityCode: Text; var RegisteredHomeCity: Text; var BusinessIdentityCodeCaption: Text; var RegisteredHomeCityCaption: Text)
    begin
        AssignCompanyIdentity(CompanyInformation, BusinessIdentityCode, RegisteredHomeCity, BusinessIdentityCodeCaption, RegisteredHomeCityCaption);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Service Order", OnGetCompanyIdentity, '', false, false)]
    local procedure ServiceOrderIdentity(CompanyInformation: Record "Company Information"; var BusinessIdentityCode: Text; var RegisteredHomeCity: Text; var BusinessIdentityCodeCaption: Text; var RegisteredHomeCityCaption: Text)
    begin
        AssignCompanyIdentity(CompanyInformation, BusinessIdentityCode, RegisteredHomeCity, BusinessIdentityCodeCaption, RegisteredHomeCityCaption);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Service Quote", OnGetCompanyIdentity, '', false, false)]
    local procedure ServiceQuoteIdentity(CompanyInformation: Record "Company Information"; var BusinessIdentityCode: Text; var RegisteredHomeCity: Text; var BusinessIdentityCodeCaption: Text; var RegisteredHomeCityCaption: Text)
    begin
        AssignCompanyIdentity(CompanyInformation, BusinessIdentityCode, RegisteredHomeCity, BusinessIdentityCodeCaption, RegisteredHomeCityCaption);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Service - Invoice", OnGetCompanyIdentity, '', false, false)]
    local procedure ServiceInvoiceIdentity(CompanyInformation: Record "Company Information"; var BusinessIdentityCode: Text; var RegisteredHomeCity: Text; var BusinessIdentityCodeCaption: Text; var RegisteredHomeCityCaption: Text)
    begin
        AssignCompanyIdentity(CompanyInformation, BusinessIdentityCode, RegisteredHomeCity, BusinessIdentityCodeCaption, RegisteredHomeCityCaption);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Service Contract", OnGetCompanyIdentity, '', false, false)]
    local procedure ServiceContractIdentity(CompanyInformation: Record "Company Information"; var BusinessIdentityCode: Text; var RegisteredHomeCity: Text; var BusinessIdentityCodeCaption: Text; var RegisteredHomeCityCaption: Text)
    begin
        AssignCompanyIdentity(CompanyInformation, BusinessIdentityCode, RegisteredHomeCity, BusinessIdentityCodeCaption, RegisteredHomeCityCaption);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Service Contract Quote", OnGetCompanyIdentity, '', false, false)]
    local procedure ServiceContractQuoteIdentity(CompanyInformation: Record "Company Information"; var BusinessIdentityCode: Text; var RegisteredHomeCity: Text; var BusinessIdentityCodeCaption: Text; var RegisteredHomeCityCaption: Text)
    begin
        AssignCompanyIdentity(CompanyInformation, BusinessIdentityCode, RegisteredHomeCity, BusinessIdentityCodeCaption, RegisteredHomeCityCaption);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Service - Invoice", OnGetPaymentReference, '', false, false)]
    local procedure ServicePaymentReference(ServiceInvoiceHeader: Record "Service Invoice Header"; var PaymentReference: Text; var PaymentReferenceCaption: Text)
    var
        SalesSetup: Record "Sales & Receivables Setup";
    begin
        if not IsEnabled() then
            exit;

        PaymentReference := '';
        PaymentReferenceCaption := '';
        SalesSetup.Get();
        if (ServiceInvoiceHeader."Reference No." = '') or not SalesSetup."Print Reference No." then
            exit;

        PaymentReference := ServiceInvoiceHeader."Reference No.";
        PaymentReferenceCaption := ServiceInvoiceHeader.FieldCaption("Reference No.");
    end;

    local procedure AssignCompanyIdentity(CompanyInformation: Record "Company Information"; var BusinessIdentityCode: Text; var RegisteredHomeCity: Text; var BusinessIdentityCodeCaption: Text; var RegisteredHomeCityCaption: Text)
    begin
        if not IsEnabled() then
            exit;

#if not CLEAN30
#pragma warning disable AL0801
#endif
        BusinessIdentityCode := CompanyInformation."Business Identity Code";
        RegisteredHomeCity := CompanyInformation."Registered Home City";
        BusinessIdentityCodeCaption := CompanyInformation.FieldCaption("Business Identity Code");
        RegisteredHomeCityCaption := CompanyInformation.FieldCaption("Registered Home City");
#if not CLEAN30
#pragma warning restore AL0801
#endif
    end;

    local procedure IsEnabled(): Boolean
    var
        FICoreFeatureManagement: Codeunit "FI Core Feature Management";
    begin
        exit(FICoreFeatureManagement.IsCompanyDocumentsEnabled());
    end;
}
