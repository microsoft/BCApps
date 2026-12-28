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
using Microsoft.FixedAssets.Ledger;
using Microsoft.Foundation.AuditCodes;
using Microsoft.Foundation.Company;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.History;
using Microsoft.Sales.Receivables;
using System.Reflection;
using System.Utilities;

codeunit 13697 "Data Check SAF-T DK" implements DataCheckSAFT
{
    Access = Internal;

    var
        FieldValueIsNotSpecifiedErr: label '%1 is not specified', Comment = '%1 - missed field caption';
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
        SAFTVersionOfExportDiffersErr: label 'The audit files of export %1 were generated in SAF-T %2, but SAF-T %3 is selected in the Audit File Export Setup. To restart single audit files, select SAF-T %2 in the setup. To generate all audit files in SAF-T %3, start the export again.', Comment = '%1 - ID of the audit file export document, %2 - SAF-T version of the generated audit files, %3 - SAF-T version selected in the setup, e.g. 2.1';
        AuditFileVersionTagTxt: label 'AuditFileVersion>', Locked = true;
        TaxCodeDescriptionMissingErr: label 'VAT posting setup %1 %2 must have a description, because the description of its tax codes is mandatory in SAF-T 2.1.', Comment = '%1 - VAT business posting group, %2 - VAT product posting group';
        TaxCodeMissingErr: label 'VAT posting setup %1 %2 must have a %3, because the tax code is mandatory in the tax information of SAF-T 2.1.', Comment = '%1 - VAT business posting group, %2 - VAT product posting group, %3 - field caption, for example Sales Tax Code SAF-T';
        AddressFieldMissingErr: label '%1 must be specified for %2 %3, because the street name and the city of the exported addresses are mandatory in SAF-T 2.1.', Comment = '%1 - field caption, for example City, %2 - table caption, for example Customer, %3 - number or name of the record';

    procedure CheckDataToExport(var AuditFileExportHeader: Record "Audit File Export Header") DataCheckStatus: enum "Audit Data Check status"
    begin
        DataCheckStatus := Enum::"Audit Data Check Status"::" ";
    end;

    procedure CheckAuditDocReadyToExport(var AuditFileExportHeader: Record "Audit File Export Header") DataCheckStatus: enum "Audit Data Check Status"
    var
        CompanyInformation: Record "Company Information";
        AuditFileExportSetup: Record "Audit File Export Setup";
        ErrorMessageManagement: Codeunit "Error Message Management";
        XmlDataHandlingSAFTDK: Codeunit "Xml Data Handling SAF-T DK";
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

        if XmlDataHandlingSAFTDK.IsSAFTVersion21() then
            CheckSAFTVersion21Data(AuditFileExportHeader, CompanyInformation);

        if (ErrorMessageManagement.GetLastErrorID() <> 0) then
            exit(Enum::"Audit Data Check Status"::Failed);

        DataCheckStatus := Enum::"Audit Data Check Status"::Passed;
    end;

    local procedure CheckSAFTVersion21Data(var AuditFileExportHeader: Record "Audit File Export Header"; var CompanyInformation: Record "Company Information")
    begin
        CheckExportDataTypeEnabled(AuditFileExportHeader, Enum::"Audit File Export Data Type"::GeneralLedgerAccounts);
        CheckExportDataTypeEnabled(AuditFileExportHeader, Enum::"Audit File Export Data Type"::TaxTable);
        CheckStandardAccountType(AuditFileExportHeader);
        if IsExportDataTypeEnabled(Enum::"Audit File Export Data Type"::GeneralLedgerEntries) then
            CheckSourceCodes();
        CheckGLAccountsMapped(AuditFileExportHeader);
        CheckReferencedGLAccountsMapped(AuditFileExportHeader);
        CheckVATPostingSetupsOfDocumentsWithoutVATEntries(AuditFileExportHeader);
        CheckBankAccounts(AuditFileExportHeader, CompanyInformation);
        CheckVATPostingSetupTaxCodes();
        CheckExportedAddresses(AuditFileExportHeader, CompanyInformation);
    end;

    local procedure CheckVATPostingSetupTaxCodes()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        ErrorMessageManagement: Codeunit "Error Message Management";
    begin
        // Each VAT posting setup with a VAT account is exported as tax code details, which must have a description.
        // The tax information of entries and documents is exported with the tax codes of their VAT posting setup, and the tax code is mandatory there.
        VATPostingSetup.SetLoadFields(
            "VAT Bus. Posting Group", "VAT Prod. Posting Group", Description, "Sales VAT Account", "Purchase VAT Account", "Sales Tax Code SAF-T", "Purchase Tax Code SAF-T");
        if not VATPostingSetup.FindSet() then
            exit;
        repeat
            if (VATPostingSetup.Description = '') and
               ((VATPostingSetup."Sales VAT Account" <> '') or (VATPostingSetup."Purchase VAT Account" <> ''))
            then
                ErrorMessageManagement.LogErrorMessage(
                    0, StrSubstNo(TaxCodeDescriptionMissingErr, VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group"),
                    VATPostingSetup, VATPostingSetup.FieldNo(Description), '');
            if VATPostingSetup."Sales Tax Code SAF-T" = '' then
                LogTaxCodeMissing(VATPostingSetup, VATPostingSetup.FieldNo("Sales Tax Code SAF-T"), VATPostingSetup.FieldCaption("Sales Tax Code SAF-T"));
            if VATPostingSetup."Purchase Tax Code SAF-T" = '' then
                LogTaxCodeMissing(VATPostingSetup, VATPostingSetup.FieldNo("Purchase Tax Code SAF-T"), VATPostingSetup.FieldCaption("Purchase Tax Code SAF-T"));
        until VATPostingSetup.Next() = 0;
    end;

    local procedure LogTaxCodeMissing(var VATPostingSetup: Record "VAT Posting Setup"; TaxCodeFieldNo: Integer; TaxCodeFieldCaption: Text)
    var
        ErrorMessageManagement: Codeunit "Error Message Management";
    begin
        ErrorMessageManagement.LogErrorMessage(
            0, StrSubstNo(TaxCodeMissingErr, VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group", TaxCodeFieldCaption),
            VATPostingSetup, TaxCodeFieldNo, '');
    end;

    local procedure CheckExportedAddresses(var AuditFileExportHeader: Record "Audit File Export Header"; var CompanyInformation: Record "Company Information")
    var
        Customer: Record Customer;
        Vendor: Record Vendor;
    begin
        // The street name and the city are mandatory in the exported addresses of the company and of the customers and suppliers with entries in the period.
        // Posted documents with an incomplete address are exported with the address of the customer or vendor, so only the master data is checked.
        CheckAddress(
            CompanyInformation, CompanyInformation.Address, CompanyInformation."Address 2", CompanyInformation.City,
            CompanyInformation.FieldNo(Address), CompanyInformation.FieldNo(City), CompanyInformation.TableCaption(), CompanyInformation.Name);

        // Only the customers and vendors with an incomplete address are read, because there can be many of them without entries in the period.
        // Their addresses are exported in the master data and as the billing address of their invoices and credit memos.
        if IsExportDataTypeEnabled(Enum::"Audit File Export Data Type"::Customers) or
           IsExportDataTypeEnabled(Enum::"Audit File Export Data Type"::SalesInvoices)
        then begin
            Customer.SetLoadFields("No.", Address, "Address 2", City);
            Customer.FilterGroup(-1);
            Customer.SetRange(Address, '');
            Customer.SetRange(City, '');
            if Customer.FindSet() then
                repeat
                    if CustomerHasEntriesInPeriod(Customer."No.", AuditFileExportHeader) then
                        CheckAddress(
                            Customer, Customer.Address, Customer."Address 2", Customer.City,
                            Customer.FieldNo(Address), Customer.FieldNo(City), Customer.TableCaption(), Customer."No.");
                until Customer.Next() = 0;
        end;

        if not (IsExportDataTypeEnabled(Enum::"Audit File Export Data Type"::Suppliers) or
                IsExportDataTypeEnabled(Enum::"Audit File Export Data Type"::PurchaseInvoices))
        then
            exit;
        Vendor.SetLoadFields("No.", Address, "Address 2", City);
        Vendor.FilterGroup(-1);
        Vendor.SetRange(Address, '');
        Vendor.SetRange(City, '');
        if Vendor.FindSet() then
            repeat
                if VendorHasEntriesInPeriod(Vendor."No.", AuditFileExportHeader) then
                    CheckAddress(
                        Vendor, Vendor.Address, Vendor."Address 2", Vendor.City,
                        Vendor.FieldNo(Address), Vendor.FieldNo(City), Vendor.TableCaption(), Vendor."No.");
            until Vendor.Next() = 0;
    end;

    local procedure CustomerHasEntriesInPeriod(CustomerNo: Code[20]; var AuditFileExportHeader: Record "Audit File Export Header"): Boolean
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
    begin
        CustLedgerEntry.SetCurrentKey("Customer No.", "Posting Date");
        CustLedgerEntry.SetRange("Customer No.", CustomerNo);
        CustLedgerEntry.SetRange("Posting Date", AuditFileExportHeader."Starting Date", ClosingDate(AuditFileExportHeader."Ending Date"));
        exit(not CustLedgerEntry.IsEmpty());
    end;

    local procedure VendorHasEntriesInPeriod(VendorNo: Code[20]; var AuditFileExportHeader: Record "Audit File Export Header"): Boolean
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        VendorLedgerEntry.SetCurrentKey("Vendor No.", "Posting Date");
        VendorLedgerEntry.SetRange("Vendor No.", VendorNo);
        VendorLedgerEntry.SetRange("Posting Date", AuditFileExportHeader."Starting Date", ClosingDate(AuditFileExportHeader."Ending Date"));
        exit(not VendorLedgerEntry.IsEmpty());
    end;
    local procedure CheckAddress(RecordVariant: Variant; Address: Text; Address2: Text; City: Text; AddressFieldNo: Integer; CityFieldNo: Integer; TableCaption: Text; RecordDescription: Text)
    var
        DataTypeManagement: Codeunit "Data Type Management";
        ErrorMessageManagement: Codeunit "Error Message Management";
        RecRef: RecordRef;
    begin
        DataTypeManagement.GetRecordRef(RecordVariant, RecRef);
        if (Address = '') and (Address2 = '') then
            ErrorMessageManagement.LogErrorMessage(
                0, StrSubstNo(AddressFieldMissingErr, RecRef.Field(AddressFieldNo).Caption(), TableCaption, RecordDescription),
                RecordVariant, AddressFieldNo, '');
        if City = '' then
            ErrorMessageManagement.LogErrorMessage(
                0, StrSubstNo(AddressFieldMissingErr, RecRef.Field(CityFieldNo).Caption(), TableCaption, RecordDescription),
                RecordVariant, CityFieldNo, '');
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
            0, StrSubstNo(DataTypeMustBeEnabledErr, ExportDataType), AuditFileExportHeader, AuditFileExportHeader.FieldNo("Audit File Export Format"), '');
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
        CheckedGLAccounts: List of [Code[20]];
    begin
        // The posting group accounts are exported as AccountID of customers, suppliers, invoices, payments and assets also without G/L entries in the period
        if AuditFileExportHeader."G/L Account Mapping Code" = '' then
            exit;

        if IsExportDataTypeEnabled(Enum::"Audit File Export Data Type"::Customers) or
           IsExportDataTypeEnabled(Enum::"Audit File Export Data Type"::SalesInvoices) or
           IsExportDataTypeEnabled(Enum::"Audit File Export Data Type"::Payments)
        then
            CheckReceivablesAccountsMapped(AuditFileExportHeader, CheckedGLAccounts);
        if IsExportDataTypeEnabled(Enum::"Audit File Export Data Type"::Suppliers) or
           IsExportDataTypeEnabled(Enum::"Audit File Export Data Type"::PurchaseInvoices) or
           IsExportDataTypeEnabled(Enum::"Audit File Export Data Type"::Payments)
        then
            CheckPayablesAccountsMapped(AuditFileExportHeader, CheckedGLAccounts);
        CheckAcquisitionCostAccountsMapped(AuditFileExportHeader, CheckedGLAccounts);
    end;

    local procedure CheckReceivablesAccountsMapped(var AuditFileExportHeader: Record "Audit File Export Header"; var CheckedGLAccounts: List of [Code[20]])
    var
        Customer: Record Customer;
        CustomerPostingGroup: Record "Customer Posting Group";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        CheckedCustomers: Dictionary of [Code[20], Boolean];
        PostingGroups: List of [Code[20]];
        PostingGroupCode: Code[20];
    begin
        // Only customers with entries in the period are exported, with the receivables account of their posting group.
        // Invoices and payments are exported with the receivables account of the posting group of their entries.
        CustLedgerEntry.SetLoadFields("Customer No.", "Customer Posting Group");
        CustLedgerEntry.SetRange("Posting Date", AuditFileExportHeader."Starting Date", ClosingDate(AuditFileExportHeader."Ending Date"));
        if not CustLedgerEntry.FindSet() then
            exit;
        repeat
            AddCodeToList(PostingGroups, CustLedgerEntry."Customer Posting Group");
            if not CheckedCustomers.ContainsKey(CustLedgerEntry."Customer No.") then begin
                CheckedCustomers.Add(CustLedgerEntry."Customer No.", true);
                Customer.SetLoadFields("Customer Posting Group");
                if Customer.Get(CustLedgerEntry."Customer No.") then
                    AddCodeToList(PostingGroups, Customer."Customer Posting Group");
            end;
        until CustLedgerEntry.Next() = 0;

        foreach PostingGroupCode in PostingGroups do
            if CustomerPostingGroup.Get(PostingGroupCode) then
                CheckReferencedGLAccountMapped(
                    AuditFileExportHeader, CustomerPostingGroup."Receivables Account", CustomerPostingGroup.TableCaption(), CustomerPostingGroup.Code, CheckedGLAccounts);
    end;

    local procedure CheckPayablesAccountsMapped(var AuditFileExportHeader: Record "Audit File Export Header"; var CheckedGLAccounts: List of [Code[20]])
    var
        Vendor: Record Vendor;
        VendorPostingGroup: Record "Vendor Posting Group";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        CheckedVendors: Dictionary of [Code[20], Boolean];
        PostingGroups: List of [Code[20]];
        PostingGroupCode: Code[20];
    begin
        // Only vendors with entries in the period are exported, with the payables account of their posting group.
        // Invoices and payments are exported with the payables account of the posting group of their entries.
        VendorLedgerEntry.SetLoadFields("Vendor No.", "Vendor Posting Group");
        VendorLedgerEntry.SetRange("Posting Date", AuditFileExportHeader."Starting Date", ClosingDate(AuditFileExportHeader."Ending Date"));
        if not VendorLedgerEntry.FindSet() then
            exit;
        repeat
            AddCodeToList(PostingGroups, VendorLedgerEntry."Vendor Posting Group");
            if not CheckedVendors.ContainsKey(VendorLedgerEntry."Vendor No.") then begin
                CheckedVendors.Add(VendorLedgerEntry."Vendor No.", true);
                Vendor.SetLoadFields("Vendor Posting Group");
                if Vendor.Get(VendorLedgerEntry."Vendor No.") then
                    AddCodeToList(PostingGroups, Vendor."Vendor Posting Group");
            end;
        until VendorLedgerEntry.Next() = 0;

        foreach PostingGroupCode in PostingGroups do
            if VendorPostingGroup.Get(PostingGroupCode) then
                CheckReferencedGLAccountMapped(
                    AuditFileExportHeader, VendorPostingGroup."Payables Account", VendorPostingGroup.TableCaption(), VendorPostingGroup.Code, CheckedGLAccounts);
    end;

    local procedure CheckAcquisitionCostAccountsMapped(var AuditFileExportHeader: Record "Audit File Export Header"; var CheckedGLAccounts: List of [Code[20]])
    var
        FixedAsset: Record "Fixed Asset";
        FAPostingGroup: Record "FA Posting Group";
        FALedgerEntry: Record "FA Ledger Entry";
    begin
        // Only fixed assets with acquisition cost are exported in SAF-T 2.1, with the acquisition cost account of their posting group.
        // The account is only exported in the Assets section.
        if not IsExportDataTypeEnabled(Enum::"Audit File Export Data Type"::Assets) then
            exit;
        FixedAsset.SetLoadFields("No.", "FA Posting Group");
        FixedAsset.SetFilter("FA Posting Group", '<>%1', '');
        if not FixedAsset.FindSet() then
            exit;
        repeat
            FALedgerEntry.SetRange("FA No.", FixedAsset."No.");
            FALedgerEntry.SetRange("FA Posting Type", FALedgerEntry."FA Posting Type"::"Acquisition Cost");
            if not FALedgerEntry.IsEmpty() then
                if FAPostingGroup.Get(FixedAsset."FA Posting Group") then
                    CheckReferencedGLAccountMapped(
                        AuditFileExportHeader, FAPostingGroup."Acquisition Cost Account", FAPostingGroup.TableCaption(), FAPostingGroup.Code, CheckedGLAccounts);
        until FixedAsset.Next() = 0;
    end;

    local procedure AddCodeToList(var Codes: List of [Code[20]]; CodeToAdd: Code[20])
    begin
        if (CodeToAdd <> '') and not Codes.Contains(CodeToAdd) then
            Codes.Add(CodeToAdd);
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
        SalesInvoicesExported: Boolean;
        PurchaseInvoicesExported: Boolean;
    begin
        // The tax totals of documents without VAT entries are exported from the VAT posting setups of the document lines.
        // Only the documents of the exported sections are checked; credit memos are exported in the same section as invoices.
        SalesInvoicesExported := IsExportDataTypeEnabled(Enum::"Audit File Export Data Type"::SalesInvoices);
        PurchaseInvoicesExported := IsExportDataTypeEnabled(Enum::"Audit File Export Data Type"::PurchaseInvoices);
        SalesInvoiceHeader.SetLoadFields("No.", "Posting Date");
        SalesInvoiceHeader.SetRange("Posting Date", AuditFileExportHeader."Starting Date", AuditFileExportHeader."Ending Date");
        if SalesInvoicesExported and SalesInvoiceHeader.FindSet() then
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
        if SalesInvoicesExported and SalesCrMemoHeader.FindSet() then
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
        if PurchaseInvoicesExported and PurchInvHeader.FindSet() then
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
        if PurchaseInvoicesExported and PurchCrMemoHdr.FindSet() then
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

    local procedure IsExportDataTypeEnabled(ExportDataType: Enum "Audit File Export Data Type"): Boolean
    var
        AuditExportDataTypeSetup: Record "Audit Export Data Type Setup";
    begin
        AuditExportDataTypeSetup.SetLoadFields("Export Enabled");
        if not AuditExportDataTypeSetup.Get(Enum::"Audit File Export Format"::SAFT, ExportDataType) then
            exit(false);
        exit(AuditExportDataTypeSetup."Export Enabled");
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

        // The bank accounts of customers and vendors are only exported in their master data
        if IsExportDataTypeEnabled(Enum::"Audit File Export Data Type"::Customers) then begin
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
        end;

        if not IsExportDataTypeEnabled(Enum::"Audit File Export Data Type"::Suppliers) then
            exit;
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

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Audit File Export Mgt.", 'OnBeforeRestartTaskOnExportLine', '', false, false)]
    local procedure CheckSAFTVersionOnBeforeRestartTaskOnExportLine(var AuditFileExportLine: Record "Audit File Export Line")
    var
        SelectedAuditFileExportLine: Record "Audit File Export Line";
        GeneratedAuditFileExportLine: Record "Audit File Export Line";
        AuditFileExportHeader: Record "Audit File Export Header";
        XmlDataHandlingSAFTDK: Codeunit "Xml Data Handling SAF-T DK";
        SelectedAuditFileVersion: Text;
        GeneratedAuditFileVersion: Text;
    begin
        // All audit files of an export must have the same SAF-T version, so single audit files can only be restarted in the version of the generated files
        SelectedAuditFileExportLine.Copy(AuditFileExportLine);
        if not SelectedAuditFileExportLine.FindFirst() then
            exit;
        if not IsSAFTExportDK(SelectedAuditFileExportLine.ID, AuditFileExportHeader) then
            exit;

        SelectedAuditFileVersion := XmlDataHandlingSAFTDK.GetSelectedAuditFileVersion();
        GeneratedAuditFileExportLine.SetRange(ID, AuditFileExportHeader.ID);
        GeneratedAuditFileExportLine.SetRange(Status, GeneratedAuditFileExportLine.Status::Completed);
        if not GeneratedAuditFileExportLine.FindSet() then
            exit;
        repeat
            GeneratedAuditFileVersion := GetAuditFileVersion(GeneratedAuditFileExportLine);
            if (GeneratedAuditFileVersion <> '') and (GeneratedAuditFileVersion <> SelectedAuditFileVersion) then
                Error(SAFTVersionOfExportDiffersErr, AuditFileExportHeader.ID, GeneratedAuditFileVersion, SelectedAuditFileVersion);
        until GeneratedAuditFileExportLine.Next() = 0;
    end;

    local procedure IsSAFTExportDK(AuditFileExportHeaderID: Integer; var AuditFileExportHeader: Record "Audit File Export Header"): Boolean
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
    begin
        AuditFileExportHeader.SetLoadFields(ID, "Audit File Export Format");
        if not AuditFileExportHeader.Get(AuditFileExportHeaderID) then
            exit(false);
        if AuditFileExportHeader."Audit File Export Format" <> Enum::"Audit File Export Format"::SAFT then
            exit(false);
        AuditFileExportSetup.SetLoadFields("SAF-T Modification");
        if not AuditFileExportSetup.Get() then
            exit(false);
        exit(AuditFileExportSetup."SAF-T Modification" in [Enum::"SAF-T Modification"::DK, Enum::"SAF-T Modification"::"DK 2.1"]);
    end;

    local procedure GetAuditFileVersion(var AuditFileExportLine: Record "Audit File Export Line"): Text
    var
        AuditFileInStream: InStream;
        FileStart: Text;
        VersionStart: Integer;
        VersionLength: Integer;
    begin
        // The header with the audit file version is at the start of each audit file
        AuditFileExportLine.CalcFields("Audit File Content");
        if not AuditFileExportLine."Audit File Content".HasValue() then
            exit('');
        AuditFileExportLine."Audit File Content".CreateInStream(AuditFileInStream, TextEncoding::UTF8);
        AuditFileInStream.Read(FileStart, 4096);
        VersionStart := StrPos(FileStart, AuditFileVersionTagTxt);
        if VersionStart = 0 then
            exit('');
        VersionStart += StrLen(AuditFileVersionTagTxt);
        VersionLength := StrPos(CopyStr(FileStart, VersionStart), '<') - 1;
        if VersionLength <= 0 then
            exit('');
        exit(CopyStr(FileStart, VersionStart, VersionLength));
    end;
}