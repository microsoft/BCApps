// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.AuditFileExport;

using Microsoft.Bank.BankAccount;
using Microsoft.Foundation.Company;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.History;
using System.Utilities;

codeunit 5285 "Audit Data Check SAF-T" implements "Audit File Export Data Check"
{
    Access = Internal;

    var
        FieldValueIsNotSpecifiedErr: label '%1 is not specified', Comment = '%1 - missed field caption';
        InvoiceLineAccountNotMappedErr: label 'G/L account %1 is exported as the account of line %2 of document %3 but is not mapped to a standard account in G/L account mapping %4.', Comment = '%1 - G/L account number, %2 - line number, %3 - document number, %4 - G/L account mapping code';
        InvoiceLineAccountMissingErr: label 'The G/L account of line %1 of document %2 cannot be determined, but it must be exported as the account of the line.', Comment = '%1 - line number, %2 - document number';

    procedure CheckDataToExport(var AuditFileExportHeader: Record "Audit File Export Header") DataCheckStatus: enum "Audit Data Check status"
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
        DataCheckMgtSAFT: Codeunit "Data Check Mgt. SAF-T";
        DataCheckSAFT: Interface DataCheckSAFT;
        DataCheckStatusForModification: Enum "Audit Data Check Status";
    begin
        DataCheckMgtSAFT.Run(AuditFileExportHeader);

        AuditFileExportSetup.Get();
        DataCheckSAFT := AuditFileExportSetup."SAF-T Modification";
        DataCheckStatusForModification := DataCheckSAFT.CheckAuditDocReadyToExport(AuditFileExportHeader);

        AuditFileExportHeader.Get(AuditFileExportHeader.ID);
        if (AuditFileExportHeader."Data check status" = Enum::"Audit Data Check Status"::Failed) or
           (DataCheckStatusForModification = Enum::"Audit Data Check Status"::Failed)
        then
            exit(Enum::"Audit Data Check Status"::Failed);

        DataCheckStatus := Enum::"Audit Data Check Status"::Passed;
    end;

    procedure CheckAuditDocReadyToExport(var AuditFileExportHeader: Record "Audit File Export Header") DataCheckStatus: enum "Audit Data Check Status"
    var
        CompanyInformation: Record "Company Information";
        AuditFileExportSetup: Record "Audit File Export Setup";
        GLAccountMappingHeader: Codeunit "Audit Mapping Helper";
        DataCheckMgtSAFT: Codeunit "Data Check Mgt. SAF-T";
        ErrorMessageManagement: Codeunit "Error Message Management";
        DataCheckSAFT: Interface DataCheckSAFT;
        DataCheckStatusForModification: Enum "Audit Data Check Status";
    begin
        AuditFileExportHeader.TestField("G/L Account Mapping Code");
        AuditFileExportHeader.TestField("Starting Date");
        AuditFileExportHeader.TestField("Ending Date");
        GLAccountMappingHeader.VerifyMappingIsDone(AuditFileExportHeader."G/L Account Mapping Code");
        CheckExtendedCategoryNoLengthNotExceed256Chars(AuditFileExportHeader."G/L Account Mapping Code");
        DataCheckMgtSAFT.VerifyDimensionsHaveAnalysisCode();
        DataCheckMgtSAFT.VerifySourceCodesHasSAFTCodes();
        CompanyInformation.Get();
        if CompanyInformation."Contact No. SAF-T" = '' then
            ErrorMessageManagement.LogErrorMessage(
                0, StrSubstNo(FieldValueIsNotSpecifiedErr, CompanyInformation.FieldCaption("Contact No. SAF-T")),
                CompanyInformation, CompanyInformation.FieldNo("Contact No. SAF-T"), '');

        AuditFileExportSetup.Get();
        CheckInvoiceLineAccountsMapped(AuditFileExportHeader, AuditFileExportSetup);
        DataCheckSAFT := AuditFileExportSetup."SAF-T Modification";
        DataCheckStatusForModification := DataCheckSAFT.CheckAuditDocReadyToExport(AuditFileExportHeader);

        if (ErrorMessageManagement.GetLastErrorID() <> 0) or
           (DataCheckStatusForModification = Enum::"Audit Data Check Status"::Failed)
        then
            exit(Enum::"Audit Data Check Status"::Failed);

        DataCheckStatus := Enum::"Audit Data Check Status"::Passed;
    end;

    local procedure CheckInvoiceLineAccountsMapped(var AuditFileExportHeader: Record "Audit File Export Header"; var AuditFileExportSetup: Record "Audit File Export Setup")
    var
        ExportOptions: Codeunit "Xml Helper SAF-T Public";
        ExportOptionsSAFT: Interface ExportOptionsSAFT;
        CheckedGLAccounts: List of [Code[20]];
    begin
        // The account of each invoice line is exported as AccountID, also when the line has no G/L entries, and it must be one of the exported G/L accounts
        ExportOptionsSAFT := AuditFileExportSetup."SAF-T Modification";
        ExportOptionsSAFT.GetExportOptions(AuditFileExportHeader, ExportOptions);
        if not ExportOptions.ExportInvoiceLineAccountID() then
            exit;

        if IsExportDataTypeEnabled(Enum::"Audit File Export Data Type"::SalesInvoices) then
            CheckSalesLineAccountsMapped(AuditFileExportHeader, CheckedGLAccounts);
        if IsExportDataTypeEnabled(Enum::"Audit File Export Data Type"::PurchaseInvoices) then
            CheckPurchaseLineAccountsMapped(AuditFileExportHeader, CheckedGLAccounts);
    end;

    local procedure IsExportDataTypeEnabled(ExportDataType: Enum "Audit File Export Data Type"): Boolean
    var
        AuditExportDataTypeSetup: Record "Audit Export Data Type Setup";
    begin
        AuditExportDataTypeSetup.SetLoadFields("Export Enabled");
        if not AuditExportDataTypeSetup.Get(Enum::"Audit File Export Format"::SAFT, ExportDataType) then
            exit(false);
        exit(AuditExportDataTypeSetup."Export Enabled");
    end;

    local procedure CheckSalesLineAccountsMapped(var AuditFileExportHeader: Record "Audit File Export Header"; var CheckedGLAccounts: List of [Code[20]])
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        SAFTDataMgt: Codeunit "SAF-T Data Mgt.";
    begin
        // Sales invoices and credit memos are exported in the SalesInvoices section
        SalesInvoiceHeader.SetLoadFields("No.", "Posting Date");
        SalesInvoiceLine.SetLoadFields("Document No.", "Line No.", Type, "No.", "Posting Group", "Gen. Bus. Posting Group", "Gen. Prod. Posting Group", "VAT Bus. Posting Group", "VAT Prod. Posting Group", "Dimension Set ID");
        SalesInvoiceHeader.SetRange("Posting Date", AuditFileExportHeader."Starting Date", AuditFileExportHeader."Ending Date");
        if SalesInvoiceHeader.FindSet() then
            repeat
                SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
                SalesInvoiceLine.SetFilter(Type, '<>%1', SalesInvoiceLine.Type::" ");
                if SalesInvoiceLine.FindSet() then
                    repeat
                        CheckInvoiceLineAccountMapped(
                            AuditFileExportHeader, SAFTDataMgt.GetSalesInvoiceLineAccount(SalesInvoiceLine, SalesInvoiceHeader."Posting Date"),
                            SalesInvoiceLine, SalesInvoiceLine."Line No.", SalesInvoiceHeader."No.", CheckedGLAccounts);
                    until SalesInvoiceLine.Next() = 0;
            until SalesInvoiceHeader.Next() = 0;

        SalesCrMemoHeader.SetLoadFields("No.", "Posting Date");
        SalesCrMemoLine.SetLoadFields("Document No.", "Line No.", Type, "No.", "Posting Group", "Gen. Bus. Posting Group", "Gen. Prod. Posting Group", "VAT Bus. Posting Group", "VAT Prod. Posting Group", "Dimension Set ID");
        SalesCrMemoHeader.SetRange("Posting Date", AuditFileExportHeader."Starting Date", AuditFileExportHeader."Ending Date");
        if SalesCrMemoHeader.FindSet() then
            repeat
                SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
                SalesCrMemoLine.SetFilter(Type, '<>%1', SalesCrMemoLine.Type::" ");
                if SalesCrMemoLine.FindSet() then
                    repeat
                        CheckInvoiceLineAccountMapped(
                            AuditFileExportHeader, SAFTDataMgt.GetSalesCrMemoLineAccount(SalesCrMemoLine, SalesCrMemoHeader."Posting Date"),
                            SalesCrMemoLine, SalesCrMemoLine."Line No.", SalesCrMemoHeader."No.", CheckedGLAccounts);
                    until SalesCrMemoLine.Next() = 0;
            until SalesCrMemoHeader.Next() = 0;
    end;

    local procedure CheckPurchaseLineAccountsMapped(var AuditFileExportHeader: Record "Audit File Export Header"; var CheckedGLAccounts: List of [Code[20]])
    var
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchInvLine: Record "Purch. Inv. Line";
        PurchCrMemoHdr: Record "Purch. Cr. Memo Hdr.";
        PurchCrMemoLine: Record "Purch. Cr. Memo Line";
        SAFTDataMgt: Codeunit "SAF-T Data Mgt.";
    begin
        // Purchase invoices and credit memos are exported in the PurchaseInvoices section
        PurchInvHeader.SetLoadFields("No.", "Posting Date");
        PurchInvLine.SetLoadFields("Document No.", "Line No.", Type, "No.", "Posting Group", "Gen. Bus. Posting Group", "Gen. Prod. Posting Group", "VAT Bus. Posting Group", "VAT Prod. Posting Group", "Dimension Set ID");
        PurchInvHeader.SetRange("Posting Date", AuditFileExportHeader."Starting Date", AuditFileExportHeader."Ending Date");
        if PurchInvHeader.FindSet() then
            repeat
                PurchInvLine.SetRange("Document No.", PurchInvHeader."No.");
                PurchInvLine.SetFilter(Type, '<>%1', PurchInvLine.Type::" ");
                if PurchInvLine.FindSet() then
                    repeat
                        CheckInvoiceLineAccountMapped(
                            AuditFileExportHeader, SAFTDataMgt.GetPurchInvLineAccount(PurchInvLine, PurchInvHeader."Posting Date"),
                            PurchInvLine, PurchInvLine."Line No.", PurchInvHeader."No.", CheckedGLAccounts);
                    until PurchInvLine.Next() = 0;
            until PurchInvHeader.Next() = 0;

        PurchCrMemoHdr.SetLoadFields("No.", "Posting Date");
        PurchCrMemoLine.SetLoadFields("Document No.", "Line No.", Type, "No.", "Posting Group", "Gen. Bus. Posting Group", "Gen. Prod. Posting Group", "VAT Bus. Posting Group", "VAT Prod. Posting Group", "Dimension Set ID");
        PurchCrMemoHdr.SetRange("Posting Date", AuditFileExportHeader."Starting Date", AuditFileExportHeader."Ending Date");
        if PurchCrMemoHdr.FindSet() then
            repeat
                PurchCrMemoLine.SetRange("Document No.", PurchCrMemoHdr."No.");
                PurchCrMemoLine.SetFilter(Type, '<>%1', PurchCrMemoLine.Type::" ");
                if PurchCrMemoLine.FindSet() then
                    repeat
                        CheckInvoiceLineAccountMapped(
                            AuditFileExportHeader, SAFTDataMgt.GetPurchCrMemoLineAccount(PurchCrMemoLine, PurchCrMemoHdr."Posting Date"),
                            PurchCrMemoLine, PurchCrMemoLine."Line No.", PurchCrMemoHdr."No.", CheckedGLAccounts);
                    until PurchCrMemoLine.Next() = 0;
            until PurchCrMemoHdr.Next() = 0;
    end;

    local procedure CheckInvoiceLineAccountMapped(var AuditFileExportHeader: Record "Audit File Export Header"; GLAccountNo: Code[20]; DocumentLine: Variant; LineNo: Integer; DocumentNo: Code[20]; var CheckedGLAccounts: List of [Code[20]])
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        ErrorMessageManagement: Codeunit "Error Message Management";
    begin
        if GLAccountNo = '' then begin
            ErrorMessageManagement.LogErrorMessage(0, StrSubstNo(InvoiceLineAccountMissingErr, LineNo, DocumentNo), DocumentLine, 0, '');
            exit;
        end;
        if CheckedGLAccounts.Contains(GLAccountNo) then
            exit;
        CheckedGLAccounts.Add(GLAccountNo);

        GLAccountMappingLine.SetRange("G/L Account Mapping Code", AuditFileExportHeader."G/L Account Mapping Code");
        GLAccountMappingLine.SetRange("G/L Account No.", GLAccountNo);
        GLAccountMappingLine.SetFilter("Standard Account No.", '<>%1', '');
        if GLAccountMappingLine.IsEmpty() then
            ErrorMessageManagement.LogErrorMessage(
                0, StrSubstNo(InvoiceLineAccountNotMappedErr, GLAccountNo, LineNo, DocumentNo, AuditFileExportHeader."G/L Account Mapping Code"),
                DocumentLine, 0, '');
    end;

    local procedure CheckExtendedCategoryNoLengthNotExceed256Chars(GLAccountMappingCode: Code[20])
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        StandardAccountCategory: Record "Standard Account Category";
        ExtendedNoMaxLengthErr: Label 'The Extended No. field cannot exceed 256 characters as per the SAF-T specification.';
    begin
        GLAccountMappingLine.SetRange("G/L Account Mapping Code", GLAccountMappingCode);
        GLAccountMappingLine.SetFilter("Standard Account Category No.", '<>%1', '');
        if not GLAccountMappingLine.FindSet() then
            exit;
        repeat
            StandardAccountCategory.Get(GLAccountMappingLine."Standard Account Type", GLAccountMappingLine."Standard Account Category No.");
            if StrLen(StandardAccountCategory."Extended No.") > 256 then
                Error(ExtendedNoMaxLengthErr);
        until GLAccountMappingLine.Next() = 0;
    end;

    procedure TestRequiredFields(var RecRef: RecordRef): enum "Audit Data Check status"
    var
        CompanyInformation: Record "Company Information";
        Customer: Record Customer;
        Vendor: Record Vendor;
        BankAccount: Record "Bank Account";
        CustomerBankAccount: Record "Customer Bank Account";
        VendorBankAccount: Record "Vendor Bank Account";
        DataCheckMgtSAFT: Codeunit "Data Check Mgt. SAF-T";
        ErrorsFound: Boolean;
    begin
        if RecRef.IsEmpty() then
            exit(Enum::"Audit Data Check Status"::" ");

        case RecRef.Number of
            Database::"Company Information":
                begin
                    RecRef.SetTable(CompanyInformation);
                    ErrorsFound := DataCheckMgtSAFT.ThrowNotificationIfCompanyInformationDataMissed(CompanyInformation);
                end;
            Database::Customer:
                begin
                    RecRef.SetTable(Customer);
                    ErrorsFound := DataCheckMgtSAFT.ThrowNotificationIfCustomerDataMissed(Customer);
                end;
            Database::Vendor:
                begin
                    RecRef.SetTable(Vendor);
                    ErrorsFound := DataCheckMgtSAFT.ThrowNotificationIfVendorDataMissed(Vendor);
                end;
            Database::"Bank Account":
                begin
                    RecRef.SetTable(BankAccount);
                    ErrorsFound := DataCheckMgtSAFT.ThrowNotificationIfBankAccountDataMissed(BankAccount);
                end;
            Database::"Customer Bank Account":
                begin
                    RecRef.SetTable(BankAccount);
                    ErrorsFound := DataCheckMgtSAFT.ThrowNotificationIfCustomerBankAccountDataMissed(CustomerBankAccount);
                end;
            Database::"Vendor Bank Account":
                begin
                    RecRef.SetTable(BankAccount);
                    ErrorsFound := DataCheckMgtSAFT.ThrowNotificationIfVendorBankAccountDataMissed(VendorBankAccount);
                end;
        end;

        if ErrorsFound then
            exit(Enum::"Audit Data Check Status"::Failed);

        exit(Enum::"Audit Data Check Status"::Passed);
    end;
}
