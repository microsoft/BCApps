// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.AuditFileExport;

using Microsoft.Bank.BankAccount;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Finance.VAT.Ledger;
using Microsoft.Finance.VAT.Setup;
using Microsoft.FixedAssets.FixedAsset;
using Microsoft.Foundation.AuditCodes;
using Microsoft.Foundation.Company;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.History;
using Microsoft.Sales.Receivables;
using System.Utilities;

codeunit 13697 "Data Check SAF-T DK" implements DataCheckSAFT
{
    Access = Internal;

    var
        FieldValueIsNotSpecifiedErr: label '%1 is not specified', Comment = '%1 - missed field caption';
        SAFTVersion21RequiredErr: label 'SAF-T 2.1 must be used because the fiscal year of the export period starts on %1.', Comment = '%1 - starting date of the fiscal year';
        DataTypeMustBeEnabledErr: label 'Export of %1 must be enabled because it is mandatory in SAF-T 2.1.', Comment = '%1 - export data type, for example General Ledger Accounts';
        StandardAccountTypeNotSupportedErr: label 'Standard account type %1 cannot be used with SAF-T 2.1. Use a Danish standard chart of accounts.', Comment = '%1 - standard account type';
        SourceCodeNotSupportedErr: label 'SAF-T source code %1 cannot be used with SAF-T 2.1. Map the source codes to one of the SAF-T source codes GL, AR, AP or A.', Comment = '%1 - SAF-T source code';
        GLAccountNotMappedErr: label 'G/L account %1 has entries in the export period but is not mapped to a standard account in G/L account mapping %2. SAF-T 2.1 requires all exported accounts to be mapped.', Comment = '%1 - G/L account number, %2 - G/L account mapping code';
        BankAccountSortCodeMissingErr: label 'Bank account %1 must have either an IBAN or both a bank account number and a bank branch number or bank clearing code in SAF-T 2.1.', Comment = '%1 - bank account number or name';
        ReferencedGLAccountNotMappedErr: label 'G/L account %1 of %2 %3 is exported in the audit file but is not mapped to a standard account in G/L account mapping %4. SAF-T 2.1 requires all exported accounts to be mapped.', Comment = '%1 - G/L account number, %2 - posting group table caption, %3 - posting group code, %4 - G/L account mapping code';
        VATPostingSetupMissingErr: label 'VAT posting setup %1 %2 does not exist. It is used by document %3, which has no VAT entries, so the tax totals of the document cannot be exported in SAF-T 2.1.', Comment = '%1 - VAT business posting group, %2 - VAT product posting group, %3 - document number';
        GeneralLedgerSourceCodeTxt: label 'GL', Locked = true;
        AccountReceivableSourceCodeTxt: label 'AR', Locked = true;
        AccountPayableSourceCodeTxt: label 'AP', Locked = true;
        AssortedSourceCodeTxt: label 'A', Locked = true;

    procedure CheckDataToExport(var AuditFileExportHeader: Record "Audit File Export Header") DataCheckStatus: enum "Audit Data Check status"
    begin
        DataCheckStatus := Enum::"Audit Data Check Status"::" ";
    end;

    procedure CheckAuditDocReadyToExport(var AuditFileExportHeader: Record "Audit File Export Header") DataCheckStatus: enum "Audit Data Check Status"
    var
        CompanyInformation: Record "Company Information";
        AuditFileExportSetup: Record "Audit File Export Setup";
        ErrorMessageManagement: Codeunit "Error Message Management";
        RecId: RecordId;
    begin
        CompanyInformation.Get();
        if CompanyInformation."Registration No." = '' then
            ErrorMessageManagement.LogErrorMessage(
                0, StrSubstNo(FieldValueIsNotSpecifiedErr, CompanyInformation.FieldCaption("Registration No.")),
                CompanyInformation, CompanyInformation.FieldNo("Registration No."), '');

        if AuditFileExportSetup.Get() then begin
            RecId := AuditFileExportSetup.RecordId;
            if AuditFileExportSetup."Default Payment Method Code" = '' then
                ErrorMessageManagement.LogErrorMessage(
                    0, StrSubstNo(FieldValueIsNotSpecifiedErr, AuditFileExportSetup.FieldCaption("Default Payment Method Code")),
                    AuditFileExportSetup, AuditFileExportSetup.FieldNo("Default Payment Method Code"), '');

            if AuditFileExportSetup."Default Post Code" = '' then
                ErrorMessageManagement.LogErrorMessage(
                    0, StrSubstNo(FieldValueIsNotSpecifiedErr, AuditFileExportSetup.FieldCaption("Default Post Code")),
                    AuditFileExportSetup, AuditFileExportSetup.FieldNo("Default Post Code"), '');
        end;

        CheckSAFTVersion(AuditFileExportHeader);
        if AuditFileExportHeader."SAF-T Version DK" = Enum::"SAF-T Version DK"::"SAF-T 2.1" then
            CheckSAFTVersion21Data(AuditFileExportHeader, CompanyInformation);

        if (ErrorMessageManagement.GetLastErrorID() <> 0) then
            exit(Enum::"Audit Data Check Status"::Failed);

        DataCheckStatus := Enum::"Audit Data Check Status"::Passed;
    end;

    local procedure CheckSAFTVersion(var AuditFileExportHeader: Record "Audit File Export Header")
    var
        ErrorMessageManagement: Codeunit "Error Message Management";
    begin
        if AuditFileExportHeader."SAF-T Version DK" <> Enum::"SAF-T Version DK"::"SAF-T 1.0" then
            exit;
        if not AuditFileExportHeader.IsSAFTVersion21RequiredDK() then
            exit;

        ErrorMessageManagement.LogErrorMessage(
            0, StrSubstNo(SAFTVersion21RequiredErr, AuditFileExportHeader.GetFiscalYearStartingDateDK(AuditFileExportHeader."Starting Date")),
            AuditFileExportHeader, AuditFileExportHeader.FieldNo("SAF-T Version DK"), '');
    end;

    local procedure CheckSAFTVersion21Data(var AuditFileExportHeader: Record "Audit File Export Header"; var CompanyInformation: Record "Company Information")
    begin
        CheckExportDataTypeEnabled(AuditFileExportHeader, Enum::"Audit File Export Data Type"::GeneralLedgerAccounts);
        CheckExportDataTypeEnabled(AuditFileExportHeader, Enum::"Audit File Export Data Type"::TaxTable);
        CheckStandardAccountType(AuditFileExportHeader);
        CheckSourceCodes();
        CheckGLAccountsMapped(AuditFileExportHeader);
        CheckReferencedGLAccountsMapped(AuditFileExportHeader);
        CheckVATPostingSetupsOfDocumentsWithoutVATEntries(AuditFileExportHeader);
        CheckBankAccounts(AuditFileExportHeader, CompanyInformation);
    end;

    local procedure CheckExportDataTypeEnabled(var AuditFileExportHeader: Record "Audit File Export Header"; ExportDataType: Enum "Audit File Export Data Type")
    var
        AuditExportDataTypeSetup: Record "Audit Export Data Type Setup";
        ErrorMessageManagement: Codeunit "Error Message Management";
    begin
        AuditExportDataTypeSetup.SetRange("Audit File Export Format", Enum::"Audit File Export Format"::SAFT);
        AuditExportDataTypeSetup.SetRange("Export Data Type", ExportDataType);
#pragma warning disable AA0210
        AuditExportDataTypeSetup.SetRange("Export Enabled", true);
#pragma warning restore AA0210
        if not AuditExportDataTypeSetup.IsEmpty() then
            exit;

        ErrorMessageManagement.LogErrorMessage(
            0, StrSubstNo(DataTypeMustBeEnabledErr, ExportDataType), AuditFileExportHeader, AuditFileExportHeader.FieldNo("SAF-T Version DK"), '');
    end;

    local procedure CheckStandardAccountType(var AuditFileExportHeader: Record "Audit File Export Header")
    var
        GLAccountMappingHeader: Record "G/L Account Mapping Header";
        XmlDataHandlingSAFTDK: Codeunit "Xml Data Handling SAF-T DK";
        ErrorMessageManagement: Codeunit "Error Message Management";
    begin
        if not GLAccountMappingHeader.Get(AuditFileExportHeader."G/L Account Mapping Code") then
            exit;
        if XmlDataHandlingSAFTDK.GetVersionOfStandardAccount(GLAccountMappingHeader."Standard Account Type") <> '' then
            exit;

        ErrorMessageManagement.LogErrorMessage(
            0, StrSubstNo(StandardAccountTypeNotSupportedErr, GLAccountMappingHeader."Standard Account Type"),
            GLAccountMappingHeader, GLAccountMappingHeader.FieldNo("Standard Account Type"), '');
    end;

    local procedure CheckSourceCodes()
    var
        SourceCodeSAFT: Record "Source Code SAF-T";
        SourceCode: Record "Source Code";
        ErrorMessageManagement: Codeunit "Error Message Management";
    begin
        if not SourceCodeSAFT.FindSet() then
            exit;

        repeat
            if not IsSupportedSourceCodeSAFT(SourceCodeSAFT.Code) then begin
                SourceCode.SetRange("Source Code SAF-T", SourceCodeSAFT.Code);
                if SourceCodeSAFT."Includes No Source Code" or not SourceCode.IsEmpty() then
                    ErrorMessageManagement.LogErrorMessage(
                        0, StrSubstNo(SourceCodeNotSupportedErr, SourceCodeSAFT.Code), SourceCodeSAFT, SourceCodeSAFT.FieldNo(Code), '');
            end;
        until SourceCodeSAFT.Next() = 0;
    end;

    local procedure IsSupportedSourceCodeSAFT(SourceCodeSAFT: Code[9]): Boolean
    begin
        case SourceCodeSAFT of
            GeneralLedgerSourceCodeTxt, AccountReceivableSourceCodeTxt, AccountPayableSourceCodeTxt, AssortedSourceCodeTxt:
                exit(true);
        end;
        exit(false);
    end;

    local procedure CheckGLAccountsMapped(var AuditFileExportHeader: Record "Audit File Export Header")
    var
        GLAccount: Record "G/L Account";
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        GLEntry: Record "G/L Entry";
        ErrorMessageManagement: Codeunit "Error Message Management";
    begin
        if AuditFileExportHeader."G/L Account Mapping Code" = '' then
            exit;

        GLAccount.SetRange("Account Type", GLAccount."Account Type"::Posting);
        if not GLAccount.FindSet() then
            exit;

        GLEntry.SetCurrentKey("G/L Account No.", "Posting Date");
        GLEntry.SetRange("Posting Date", AuditFileExportHeader."Starting Date", ClosingDate(AuditFileExportHeader."Ending Date"));
        repeat
            GLEntry.SetRange("G/L Account No.", GLAccount."No.");
            if not GLEntry.IsEmpty() then begin
                GLAccountMappingLine.SetRange("G/L Account Mapping Code", AuditFileExportHeader."G/L Account Mapping Code");
                GLAccountMappingLine.SetRange("G/L Account No.", GLAccount."No.");
                GLAccountMappingLine.SetFilter("Standard Account No.", '<>%1', '');
                if GLAccountMappingLine.IsEmpty() then
                    ErrorMessageManagement.LogErrorMessage(
                        0, StrSubstNo(GLAccountNotMappedErr, GLAccount."No.", AuditFileExportHeader."G/L Account Mapping Code"),
                        GLAccount, GLAccount.FieldNo("No."), '');
            end;
        until GLAccount.Next() = 0;
    end;

    local procedure CheckReferencedGLAccountsMapped(var AuditFileExportHeader: Record "Audit File Export Header")
    var
        Customer: Record Customer;
        CustomerPostingGroup: Record "Customer Posting Group";
        Vendor: Record Vendor;
        VendorPostingGroup: Record "Vendor Posting Group";
        BankAccount: Record "Bank Account";
        BankAccountPostingGroup: Record "Bank Account Posting Group";
        FixedAsset: Record "Fixed Asset";
        FAPostingGroup: Record "FA Posting Group";
        CheckedGLAccounts: List of [Code[20]];
    begin
        // The posting group accounts are exported as AccountID of customers, suppliers, payments and assets also without G/L entries in the period
        if AuditFileExportHeader."G/L Account Mapping Code" = '' then
            exit;

        if CustomerPostingGroup.FindSet() then
            repeat
                Customer.SetRange("Customer Posting Group", CustomerPostingGroup.Code);
                if not Customer.IsEmpty() then
                    CheckReferencedGLAccountMapped(
                        AuditFileExportHeader, CustomerPostingGroup."Receivables Account", CustomerPostingGroup.TableCaption(), CustomerPostingGroup.Code, CheckedGLAccounts);
            until CustomerPostingGroup.Next() = 0;

        if VendorPostingGroup.FindSet() then
            repeat
                Vendor.SetRange("Vendor Posting Group", VendorPostingGroup.Code);
                if not Vendor.IsEmpty() then
                    CheckReferencedGLAccountMapped(
                        AuditFileExportHeader, VendorPostingGroup."Payables Account", VendorPostingGroup.TableCaption(), VendorPostingGroup.Code, CheckedGLAccounts);
            until VendorPostingGroup.Next() = 0;

        if BankAccountPostingGroup.FindSet() then
            repeat
                BankAccount.SetRange("Bank Acc. Posting Group", BankAccountPostingGroup.Code);
                if not BankAccount.IsEmpty() then
                    CheckReferencedGLAccountMapped(
                        AuditFileExportHeader, BankAccountPostingGroup."G/L Account No.", BankAccountPostingGroup.TableCaption(), BankAccountPostingGroup.Code, CheckedGLAccounts);
            until BankAccountPostingGroup.Next() = 0;

        if FAPostingGroup.FindSet() then
            repeat
                FixedAsset.SetRange("FA Posting Group", FAPostingGroup.Code);
                if not FixedAsset.IsEmpty() then
                    CheckReferencedGLAccountMapped(
                        AuditFileExportHeader, FAPostingGroup."Acquisition Cost Account", FAPostingGroup.TableCaption(), FAPostingGroup.Code, CheckedGLAccounts);
            until FAPostingGroup.Next() = 0;
    end;

    local procedure CheckReferencedGLAccountMapped(var AuditFileExportHeader: Record "Audit File Export Header"; GLAccountNo: Code[20]; PostingGroupTableCaption: Text; PostingGroupCode: Code[20]; var CheckedGLAccounts: List of [Code[20]])
    var
        GLAccount: Record "G/L Account";
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        ErrorMessageManagement: Codeunit "Error Message Management";
    begin
        if (GLAccountNo = '') or CheckedGLAccounts.Contains(GLAccountNo) then
            exit;
        CheckedGLAccounts.Add(GLAccountNo);

        GLAccountMappingLine.SetRange("G/L Account Mapping Code", AuditFileExportHeader."G/L Account Mapping Code");
        GLAccountMappingLine.SetRange("G/L Account No.", GLAccountNo);
        GLAccountMappingLine.SetFilter("Standard Account No.", '<>%1', '');
        if not GLAccountMappingLine.IsEmpty() then
            exit;

        if not GLAccount.Get(GLAccountNo) then
            exit;
        ErrorMessageManagement.LogErrorMessage(
            0, StrSubstNo(ReferencedGLAccountNotMappedErr, GLAccountNo, PostingGroupTableCaption, PostingGroupCode, AuditFileExportHeader."G/L Account Mapping Code"),
            GLAccount, GLAccount.FieldNo("No."), '');
    end;

    local procedure CheckVATPostingSetupsOfDocumentsWithoutVATEntries(var AuditFileExportHeader: Record "Audit File Export Header")
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchInvLine: Record "Purch. Inv. Line";
        PurchCrMemoHdr: Record "Purch. Cr. Memo Hdr.";
        PurchCrMemoLine: Record "Purch. Cr. Memo Line";
    begin
        // The tax totals of documents without VAT entries are exported from the VAT posting setups of the document lines
        SalesInvoiceHeader.SetLoadFields("No.", "Posting Date");
        SalesInvoiceHeader.SetRange("Posting Date", AuditFileExportHeader."Starting Date", AuditFileExportHeader."Ending Date");
        if SalesInvoiceHeader.FindSet() then
            repeat
                if not VATEntriesExist(Enum::"Gen. Journal Document Type"::Invoice, SalesInvoiceHeader."No.", SalesInvoiceHeader."Posting Date") then begin
                    SalesInvoiceLine.SetLoadFields(Type, "VAT Bus. Posting Group", "VAT Prod. Posting Group");
                    SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
                    SalesInvoiceLine.SetFilter(Type, '<>%1', SalesInvoiceLine.Type::" ");
                    if SalesInvoiceLine.FindSet() then
                        repeat
                            CheckVATPostingSetupExists(SalesInvoiceLine."VAT Bus. Posting Group", SalesInvoiceLine."VAT Prod. Posting Group", SalesInvoiceHeader, SalesInvoiceHeader."No.");
                        until SalesInvoiceLine.Next() = 0;
                end;
            until SalesInvoiceHeader.Next() = 0;

        SalesCrMemoHeader.SetLoadFields("No.", "Posting Date");
        SalesCrMemoHeader.SetRange("Posting Date", AuditFileExportHeader."Starting Date", AuditFileExportHeader."Ending Date");
        if SalesCrMemoHeader.FindSet() then
            repeat
                if not VATEntriesExist(Enum::"Gen. Journal Document Type"::"Credit Memo", SalesCrMemoHeader."No.", SalesCrMemoHeader."Posting Date") then begin
                    SalesCrMemoLine.SetLoadFields(Type, "VAT Bus. Posting Group", "VAT Prod. Posting Group");
                    SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
                    SalesCrMemoLine.SetFilter(Type, '<>%1', SalesCrMemoLine.Type::" ");
                    if SalesCrMemoLine.FindSet() then
                        repeat
                            CheckVATPostingSetupExists(SalesCrMemoLine."VAT Bus. Posting Group", SalesCrMemoLine."VAT Prod. Posting Group", SalesCrMemoHeader, SalesCrMemoHeader."No.");
                        until SalesCrMemoLine.Next() = 0;
                end;
            until SalesCrMemoHeader.Next() = 0;

        PurchInvHeader.SetLoadFields("No.", "Posting Date");
        PurchInvHeader.SetRange("Posting Date", AuditFileExportHeader."Starting Date", AuditFileExportHeader."Ending Date");
        if PurchInvHeader.FindSet() then
            repeat
                if not VATEntriesExist(Enum::"Gen. Journal Document Type"::Invoice, PurchInvHeader."No.", PurchInvHeader."Posting Date") then begin
                    PurchInvLine.SetLoadFields(Type, "VAT Bus. Posting Group", "VAT Prod. Posting Group");
                    PurchInvLine.SetRange("Document No.", PurchInvHeader."No.");
                    PurchInvLine.SetFilter(Type, '<>%1', PurchInvLine.Type::" ");
                    if PurchInvLine.FindSet() then
                        repeat
                            CheckVATPostingSetupExists(PurchInvLine."VAT Bus. Posting Group", PurchInvLine."VAT Prod. Posting Group", PurchInvHeader, PurchInvHeader."No.");
                        until PurchInvLine.Next() = 0;
                end;
            until PurchInvHeader.Next() = 0;

        PurchCrMemoHdr.SetLoadFields("No.", "Posting Date");
        PurchCrMemoHdr.SetRange("Posting Date", AuditFileExportHeader."Starting Date", AuditFileExportHeader."Ending Date");
        if PurchCrMemoHdr.FindSet() then
            repeat
                if not VATEntriesExist(Enum::"Gen. Journal Document Type"::"Credit Memo", PurchCrMemoHdr."No.", PurchCrMemoHdr."Posting Date") then begin
                    PurchCrMemoLine.SetLoadFields(Type, "VAT Bus. Posting Group", "VAT Prod. Posting Group");
                    PurchCrMemoLine.SetRange("Document No.", PurchCrMemoHdr."No.");
                    PurchCrMemoLine.SetFilter(Type, '<>%1', PurchCrMemoLine.Type::" ");
                    if PurchCrMemoLine.FindSet() then
                        repeat
                            CheckVATPostingSetupExists(PurchCrMemoLine."VAT Bus. Posting Group", PurchCrMemoLine."VAT Prod. Posting Group", PurchCrMemoHdr, PurchCrMemoHdr."No.");
                        until PurchCrMemoLine.Next() = 0;
                end;
            until PurchCrMemoHdr.Next() = 0;
    end;

    local procedure VATEntriesExist(DocumentType: Enum "Gen. Journal Document Type"; DocumentNo: Code[20]; PostingDate: Date): Boolean
    var
        VATEntry: Record "VAT Entry";
    begin
        VATEntry.SetRange("Document Type", DocumentType);
        VATEntry.SetRange("Document No.", DocumentNo);
        VATEntry.SetRange("Posting Date", PostingDate);
        exit(not VATEntry.IsEmpty());
    end;

    local procedure CheckVATPostingSetupExists(VATBusPostingGroup: Code[20]; VATProdPostingGroup: Code[20]; DocumentRecord: Variant; DocumentNo: Code[20])
    var
        VATPostingSetup: Record "VAT Posting Setup";
        ErrorMessageManagement: Codeunit "Error Message Management";
    begin
        if VATPostingSetup.Get(VATBusPostingGroup, VATProdPostingGroup) then
            exit;
        ErrorMessageManagement.LogErrorMessage(
            0, StrSubstNo(VATPostingSetupMissingErr, VATBusPostingGroup, VATProdPostingGroup, DocumentNo), DocumentRecord, 0, '');
    end;

    local procedure CheckBankAccounts(var AuditFileExportHeader: Record "Audit File Export Header"; var CompanyInformation: Record "Company Information")
    var
        BankAccount: Record "Bank Account";
        CustomerBankAccount: Record "Customer Bank Account";
        VendorBankAccount: Record "Vendor Bank Account";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        ErrorMessageManagement: Codeunit "Error Message Management";
    begin
        if IsBankAccountMissingSortCode(CompanyInformation.IBAN, CompanyInformation."Bank Account No.", CompanyInformation."Bank Branch No.", '') then
            ErrorMessageManagement.LogErrorMessage(
                0, StrSubstNo(BankAccountSortCodeMissingErr, CompanyInformation."Bank Name"), CompanyInformation, CompanyInformation.FieldNo(IBAN), '');

        if BankAccount.FindSet() then
            repeat
                if IsBankAccountMissingSortCode(BankAccount.IBAN, BankAccount."Bank Account No.", BankAccount."Bank Branch No.", BankAccount."Bank Clearing Code") then
                    ErrorMessageManagement.LogErrorMessage(
                        0, StrSubstNo(BankAccountSortCodeMissingErr, BankAccount."No."), BankAccount, BankAccount.FieldNo(IBAN), '');
            until BankAccount.Next() = 0;

        CustLedgerEntry.SetCurrentKey("Customer No.", "Posting Date");
        CustLedgerEntry.SetRange("Posting Date", AuditFileExportHeader."Starting Date", ClosingDate(AuditFileExportHeader."Ending Date"));
        CustomerBankAccount.SetRange(IBAN, '');
        if CustomerBankAccount.FindSet() then
            repeat
                if IsBankAccountMissingSortCode(
                    CustomerBankAccount.IBAN, CustomerBankAccount."Bank Account No.", CustomerBankAccount."Bank Branch No.", CustomerBankAccount."Bank Clearing Code")
                then begin
                    CustLedgerEntry.SetRange("Customer No.", CustomerBankAccount."Customer No.");
                    if not CustLedgerEntry.IsEmpty() then
                        ErrorMessageManagement.LogErrorMessage(
                            0, StrSubstNo(BankAccountSortCodeMissingErr, CustomerBankAccount.Code), CustomerBankAccount, CustomerBankAccount.FieldNo(IBAN), '');
                end;
            until CustomerBankAccount.Next() = 0;

        VendorLedgerEntry.SetCurrentKey("Vendor No.", "Posting Date");
        VendorLedgerEntry.SetRange("Posting Date", AuditFileExportHeader."Starting Date", ClosingDate(AuditFileExportHeader."Ending Date"));
        VendorBankAccount.SetRange(IBAN, '');
        if VendorBankAccount.FindSet() then
            repeat
                if IsBankAccountMissingSortCode(
                    VendorBankAccount.IBAN, VendorBankAccount."Bank Account No.", VendorBankAccount."Bank Branch No.", VendorBankAccount."Bank Clearing Code")
                then begin
                    VendorLedgerEntry.SetRange("Vendor No.", VendorBankAccount."Vendor No.");
                    if not VendorLedgerEntry.IsEmpty() then
                        ErrorMessageManagement.LogErrorMessage(
                            0, StrSubstNo(BankAccountSortCodeMissingErr, VendorBankAccount.Code), VendorBankAccount, VendorBankAccount.FieldNo(IBAN), '');
                end;
            until VendorBankAccount.Next() = 0;
    end;

    local procedure IsBankAccountMissingSortCode(IBAN: Text; BankAccountNo: Text; BankBranchNo: Text; BankClearingCode: Text): Boolean
    begin
        if IBAN <> '' then
            exit(false);
        exit((BankAccountNo = '') or ((BankBranchNo = '') and (BankClearingCode = '')));
    end;
}
