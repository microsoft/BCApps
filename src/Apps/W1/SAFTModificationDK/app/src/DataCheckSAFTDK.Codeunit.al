// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.AuditFileExport;

using Microsoft.Bank.BankAccount;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Foundation.AuditCodes;
using Microsoft.Foundation.Company;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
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
