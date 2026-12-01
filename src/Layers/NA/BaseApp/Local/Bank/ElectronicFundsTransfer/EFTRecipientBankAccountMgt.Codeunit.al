// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.ElectronicFundsTransfer;

using Microsoft.Bank.BankAccount;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.HumanResources.Employee;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;

codeunit 10200 "EFT Recipient Bank Account Mgt"
{
    var
        NotVendorAccountErr: Label 'The account type or balance account type should be vendor on the following General Journal Line: Journal Template Name = %1, Line No. = %2.', Comment = '%1=Journal Template Name, %2=Line Number';
        NotCustomerAccountErr: Label 'The account type or balance account type should be customer on the following General Journal Line: Journal Template Name = %1, Line No. = %2.', Comment = '%1=Journal Template Name, %2=Line Number';
        NotEmployeeAccountErr: Label 'The account type or balance account type should be employee on the following General Journal Line: Journal Template Name = %1, Line No. = %2.', Comment = '%1=Journal Template Name, %2=Line Number';
        EmptyRecipientBankAccountErr: Label 'The recepient bank account cannot be empty on the following General Journal Line: Journal Batch Name: %1, Journal Template Name: %2, Line No.: %3.', Comment = '%1=Journal Batch Name, %2=Journal Template Name, %3=Line Number';
        InvalidRecepientBankAccountErr: Label 'Invalid recepient bank account on the following General Journal Line: Journal Template Name = %1, Line No. = %2.', Comment = '%1=Journal Template Name, %2=Line Number';
        InvalidVendorBankAccountErr: Label 'This vendor bank account cannot be used for electronic payments: Vendor No. = %1, Code = %2.', Comment = '%1=Vendor Number, %2=Code property';
        InvalidCustomerBankAccountErr: Label 'This customer bank account cannot be used for electronic payments: Customer No. = %1, Code = %2.', Comment = '%1=Customer Number, %2=Code property';
        NoPreferredEmployeeBankAccountErr: Label 'Employee %1 does not have a preferred bank account. Set up a bank account for the employee and select the Preferred check box.', Comment = '%1=Employee Number';
        EmployeeBankAccountNotFoundErr: Label 'The employee bank account %1 does not exist for employee %2.', Comment = '%1=Employee Bank Account Code, %2=Employee Number';
        EmployeeRecipientBankAccountMismatchErr: Label 'The recipient bank account %1 does not match employee %2 on the following General Journal Line: Journal Template Name = %3, Line No. = %4. For employee payments, the recipient bank account must be the employee number.', Comment = '%1=Recipient Bank Account, %2=Employee Number, %3=Journal Template Name, %4=Line Number';
        InvalidEmployeeBankAccountErr: Label 'This employee bank account cannot be used for electronic payments: Employee No. = %1, Code = %2.', Comment = '%1=Employee Number, %2=Code property';
        GenJnlLineDoesNotExistErr: Label 'The General Journal Line with Journal Template Name %1, Journal Batch Name %2 and Line No. %3 does not exist.', Comment = '%1=Journal Template Name, %2=Journal Batch Name, %3=Line Number';

    procedure GetRecipientVendorBankAccount(var VendBankAccount: Record "Vendor Bank Account"; var TempEFTExportWorkset: Record "EFT Export Workset" temporary; VendorNo: Code[20])
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        GetGenJournalLine(GenJournalLine, TempEFTExportWorkset);

        GetRecipientVendorBankAccount(VendBankAccount, GenJournalLine, VendorNo);
    end;

    procedure GetRecipientVendorBankAccount(var VendBankAccount: Record "Vendor Bank Account"; GenJnlLine: Record "Gen. Journal Line"; VendorNo: Code[20])
    var
        PaymentMethod: Record "Payment Method";
    begin
        ValidateAccountType(GenJnlLine, GenJnlLine."Account Type"::Vendor, NotVendorAccountErr);

        if GenJnlLine."Payment Method Code" <> '' then
            if PaymentMethod.Get(GenJnlLine."Payment Method Code") then
                PaymentMethod.CheckAllowVendorPayments();

        ValidateRecipientBankAccount(GenJnlLine);

        if not VendBankAccount.Get(VendorNo, GenJnlLine."Recipient Bank Account") then
            Error(InvalidRecepientBankAccountErr, GenJnlLine."Journal Template Name", GenJnlLine."Line No.");

        if not VendBankAccount."Use for Electronic Payments" then
            Error(InvalidVendorBankAccountErr, VendBankAccount."Vendor No.", VendBankAccount.Code);
    end;

    procedure GetRecipientCustomerBankAccount(var CustBankAccount: Record "Customer Bank Account"; var TempEFTExportWorkset: Record "EFT Export Workset" temporary; CustomerNo: Code[20])
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        GetGenJournalLine(GenJournalLine, TempEFTExportWorkset);

        GetRecipientCustomerBankAccount(CustBankAccount, GenJournalLine, CustomerNo);
    end;

    procedure GetRecipientCustomerBankAccount(var CustBankAccount: Record "Customer Bank Account"; GenJnlLine: Record "Gen. Journal Line"; CustomerNo: Code[20])
    var
        PaymentMethod: Record "Payment Method";
    begin
        ValidateAccountType(GenJnlLine, GenJnlLine."Account Type"::Customer, NotCustomerAccountErr);

        if GenJnlLine."Payment Method Code" <> '' then
            if PaymentMethod.Get(GenJnlLine."Payment Method Code") then
                PaymentMethod.CheckAllowCustomerPayments();

        ValidateRecipientBankAccount(GenJnlLine);

        if not CustBankAccount.Get(CustomerNo, GenJnlLine."Recipient Bank Account") then
            Error(InvalidRecepientBankAccountErr, GenJnlLine."Journal Template Name", GenJnlLine."Line No.");

        if not CustBankAccount."Use for Electronic Payments" then
            Error(InvalidCustomerBankAccountErr, CustBankAccount."Customer No.", CustBankAccount.Code);
    end;

    procedure GetRecipientEmployee(var Employee: Record Employee; var EmployeeBankAccount: Record "Employee Bank Account"; var TempEFTExportWorkset: Record "EFT Export Workset" temporary; EmployeeNo: Code[20])
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        GetGenJournalLine(GenJournalLine, TempEFTExportWorkset);

        GetRecipientEmployee(Employee, EmployeeBankAccount, GenJournalLine, EmployeeNo);
    end;

    procedure GetRecipientEmployee(var Employee: Record Employee; var EmployeeBankAccount: Record "Employee Bank Account"; GenJnlLine: Record "Gen. Journal Line"; EmployeeNo: Code[20])
    var
        PaymentMethod: Record "Payment Method";
    begin
        ValidateAccountType(GenJnlLine, GenJnlLine."Account Type"::Employee, NotEmployeeAccountErr);

        if GenJnlLine."Payment Method Code" <> '' then
            if PaymentMethod.Get(GenJnlLine."Payment Method Code") then
                PaymentMethod.CheckAllowEmployeePayments();

        ValidateRecipientBankAccount(GenJnlLine);

        if not Employee.Get(EmployeeNo) then
            Error(InvalidRecepientBankAccountErr, GenJnlLine."Journal Template Name", GenJnlLine."Line No.");
        if GenJnlLine."Recipient Bank Account" <> EmployeeNo then
            Error(EmployeeRecipientBankAccountMismatchErr, GenJnlLine."Recipient Bank Account", EmployeeNo, GenJnlLine."Journal Template Name", GenJnlLine."Line No.");

        if not EmployeeBankAccount.GetEmployeeBankAccount(EmployeeNo, GenJnlLine."Employee Bank Account Code") then
            if GenJnlLine."Employee Bank Account Code" = '' then
                Error(NoPreferredEmployeeBankAccountErr, EmployeeNo)
            else
                Error(EmployeeBankAccountNotFoundErr, GenJnlLine."Employee Bank Account Code", EmployeeNo);

        if not EmployeeBankAccount."Use for Electronic Payments" then
            Error(InvalidEmployeeBankAccountErr, EmployeeBankAccount."Employee No.", EmployeeBankAccount.Code);
    end;

    /// <summary>
    /// Specifies whether the EFT export line pays an employee, either as account or as balancing account.
    /// </summary>
    procedure IsEmployeePayment(var TempEFTExportWorkset: Record "EFT Export Workset" temporary): Boolean
    begin
        exit(
          (TempEFTExportWorkset."Account Type" = TempEFTExportWorkset."Account Type"::Employee) or
          (TempEFTExportWorkset."Bal. Account Type" = TempEFTExportWorkset."Bal. Account Type"::Employee));
    end;

    /// <summary>
    /// Returns the number of the employee that is paid by the EFT export line.
    /// </summary>
    procedure GetEmployeeNo(var TempEFTExportWorkset: Record "EFT Export Workset" temporary): Code[20]
    begin
        if TempEFTExportWorkset."Account Type" = TempEFTExportWorkset."Account Type"::Employee then
            exit(TempEFTExportWorkset."Account No.");

        if TempEFTExportWorkset."Bal. Account Type" = TempEFTExportWorkset."Bal. Account Type"::Employee then
            exit(TempEFTExportWorkset."Bal. Account No.");

        exit('');
    end;

    local procedure ValidateAccountType(GenJnlLine: Record "Gen. Journal Line"; AccountType: Enum "Gen. Journal Account Type"; ErrorMsg: Text)
    begin
        if (GenJnlLine."Account Type" <> AccountType) and (GenJnlLine."Bal. Account Type" <> AccountType) then
            Error(ErrorMsg, GenJnlLine."Journal Template Name", GenJnlLine."Line No.");
    end;

    local procedure ValidateRecipientBankAccount(GenJnlLine: Record "Gen. Journal Line")
    begin
        if GenJnlLine."Recipient Bank Account" = '' then
            Error(EmptyRecipientBankAccountErr, GenJnlLine."Journal Batch Name",
                GenJnlLine."Journal Template Name", GenJnlLine."Line No.");
    end;

    local procedure GetGenJournalLine(var GenJournalLine: Record "Gen. Journal Line"; var TempEFTExportWorkset: Record "EFT Export Workset" temporary)
    begin
        GenJournalLine.SetRange("Journal Template Name", TempEFTExportWorkset."Journal Template Name");
        GenJournalLine.SetRange("Journal Batch Name", TempEFTExportWorkset."Journal Batch Name");
        GenJournalLine.SetRange("Line No.", TempEFTExportWorkset."Line No.");

        if not GenJournalLine.FindFirst() then
            Error(GenJnlLineDoesNotExistErr, TempEFTExportWorkset."Journal Template Name",
                TempEFTExportWorkset."Journal Batch Name", TempEFTExportWorkset."Line No.");
    end;

}
