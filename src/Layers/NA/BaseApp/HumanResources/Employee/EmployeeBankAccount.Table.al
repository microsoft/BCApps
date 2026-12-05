// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.HumanResources.Employee;

using Microsoft.Bank.BankAccount;
using Microsoft.Bank.Payment;
using Microsoft.Bank.Setup;
using Microsoft.Finance.Currency;
using Microsoft.Foundation.Company;
using Microsoft.HumanResources.Payables;

/// <summary>
/// Stores the bank accounts that an employee can be paid to, for example for expense reimbursements.
/// One bank account per employee can be marked as preferred and is used for employee payments.
/// </summary>
table 5227 "Employee Bank Account"
{
    Caption = 'Employee Bank Account';
    DataCaptionFields = "Employee No.", "Code", Name;
    DrillDownPageID = "Employee Bank Account List";
    LookupPageID = "Employee Bank Account List";
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Employee No."; Code[20])
        {
            Caption = 'Employee No.';
            ToolTip = 'Specifies the number of the employee that the bank account belongs to.';
            NotBlank = true;
            TableRelation = Employee;
        }
        field(2; "Code"; Code[20])
        {
            Caption = 'Code';
            ToolTip = 'Specifies a code to identify this employee bank account.';
            NotBlank = true;
        }
        field(3; Name; Text[100])
        {
            Caption = 'Name';
            ToolTip = 'Specifies the name of the bank where the employee has this bank account.';
        }
        field(10; "Bank Account No."; Text[30])
        {
            Caption = 'Bank Account No.';
            ToolTip = 'Specifies the number used by the bank for the bank account.';
            MaskType = Concealed;
        }
        field(11; IBAN; Code[50])
        {
            Caption = 'IBAN';
            ToolTip = 'Specifies the bank account''s international bank account number.';
            MaskType = Concealed;

            trigger OnValidate()
            var
                CompanyInformation: Record "Company Information";
            begin
                CompanyInformation.CheckIBAN(IBAN);
            end;
        }
        field(12; "SWIFT Code"; Code[20])
        {
            Caption = 'SWIFT Code';
            ToolTip = 'Specifies the SWIFT code (international bank identifier code) of the bank where the employee has the account.';
            TableRelation = "SWIFT Code";
            ValidateTableRelation = false;
        }
        field(13; "Currency Code"; Code[10])
        {
            Caption = 'Currency Code';
            ToolTip = 'Specifies the relevant currency code for the bank account.';
            TableRelation = Currency;
        }
        field(14; Preferred; Boolean)
        {
            Caption = 'Preferred';
            ToolTip = 'Specifies if this is the bank account that is used for payments to the employee. Only one bank account per employee can be preferred.';

            trigger OnValidate()
            begin
                if Preferred then
                    ClearOtherPreferredBankAccounts();
            end;
        }
        field(15; "Payment Method Code"; Code[10])
        {
            Caption = 'Payment Method Code';
            ToolTip = 'Specifies the payment method that is used to pay the employee to this bank account.';
            TableRelation = "Payment Method";

            trigger OnValidate()
            var
                PaymentMethod: Record "Payment Method";
            begin
                if "Payment Method Code" = '' then
                    exit;
                PaymentMethod.Get("Payment Method Code");
                PaymentMethod.CheckAllowEmployeePayments();
            end;
        }
        field(16; "Use for Electronic Payments"; Boolean)
        {
            Caption = 'Use for Electronic Payments';
            ToolTip = 'Specifies if the bank account can be used for electronic payments to the employee.';
        }
        field(10000; "Transit No."; Text[20])
        {
            Caption = 'Transit No.';
            ToolTip = 'Specifies the nine-digit ABA routing number of the employee''s bank for US ACH payments.';
            MaskType = Concealed;

            trigger OnValidate()
            begin
                CheckTransitNo();
            end;
        }
        field(10001; "Bank Account Type"; Enum "Employee Bank Account Type")
        {
            Caption = 'Bank Account Type';
            ToolTip = 'Specifies whether the employee''s bank account is a checking or a savings account. This determines the ACH transaction code.';
        }
    }

    keys
    {
        key(Key1; "Employee No.", "Code")
        {
            Clustered = true;
        }
    }

    fieldgroups
    {
        fieldgroup(DropDown; "Code", Name, Preferred)
        {
        }
        fieldgroup(Brick; "Code", Name, Preferred)
        {
        }
    }

    trigger OnDelete()
    var
        EmployeeLedgerEntry: Record "Employee Ledger Entry";
    begin
        EmployeeLedgerEntry.SetRange("Employee No.", "Employee No.");
        EmployeeLedgerEntry.SetRange("Employee Bank Account Code", Code);
        EmployeeLedgerEntry.SetRange(Open, true);
        OnDeleteOnAfterSetFilters(Rec, EmployeeLedgerEntry);
        if not EmployeeLedgerEntry.IsEmpty() then
            Error(BankAccDeleteErr);
    end;

    trigger OnInsert()
    begin
        if not Preferred then
            Preferred := not PreferredBankAccountExists();
        if Preferred then
            ClearOtherPreferredBankAccounts();
    end;

    var
        InvalidTransitNoLengthErr: Label 'The routing number must consist of exactly 9 digits.';
        InvalidTransitNoErr: Label 'The routing number %1 is not valid.', Comment = '%1 = the routing (transit) number';
        BankAccDeleteErr: Label 'You cannot delete this bank account because it is associated with one or more open ledger entries.';

    /// <summary>
    /// Finds the preferred bank account of the specified employee.
    /// </summary>
    /// <param name="EmployeeNo">The number of the employee.</param>
    /// <returns>True if the employee has a preferred bank account; otherwise, false.</returns>
    procedure GetPreferredBankAccount(EmployeeNo: Code[20]): Boolean
    begin
        Reset();
        SetRange("Employee No.", EmployeeNo);
        SetRange(Preferred, true);
        exit(FindFirst());
    end;

    /// <summary>
    /// Finds the specified bank account of the employee or, if no bank account code is specified, the preferred bank account of the employee.
    /// </summary>
    /// <param name="EmployeeNo">The number of the employee.</param>
    /// <param name="BankAccountCode">The code of the employee bank account, or an empty code to use the preferred bank account.</param>
    /// <returns>True if the bank account is found; otherwise, false.</returns>
    procedure GetEmployeeBankAccount(EmployeeNo: Code[20]; BankAccountCode: Code[20]): Boolean
    begin
        if BankAccountCode = '' then
            exit(GetPreferredBankAccount(EmployeeNo));
        Reset();
        exit(Get(EmployeeNo, BankAccountCode));
    end;

    /// <summary>
    /// Returns the code of the preferred bank account of the specified employee.
    /// </summary>
    /// <param name="EmployeeNo">The number of the employee.</param>
    /// <returns>The bank account code, or an empty code if the employee has no preferred bank account.</returns>
    procedure GetPreferredBankAccountCode(EmployeeNo: Code[20]): Code[20]
    var
        EmployeeBankAccount: Record "Employee Bank Account";
    begin
        if EmployeeBankAccount.GetPreferredBankAccount(EmployeeNo) then
            exit(EmployeeBankAccount.Code);
        exit('');
    end;

    /// <summary>
    /// Returns the payment method of the preferred bank account of the specified employee.
    /// </summary>
    /// <param name="EmployeeNo">The number of the employee.</param>
    /// <returns>The payment method code, or an empty code if the employee has no preferred bank account.</returns>
    procedure GetPreferredPaymentMethodCode(EmployeeNo: Code[20]): Code[10]
    var
        EmployeeBankAccount: Record "Employee Bank Account";
    begin
        if EmployeeBankAccount.GetPreferredBankAccount(EmployeeNo) then
            exit(EmployeeBankAccount."Payment Method Code");
        exit('');
    end;

    /// <summary>
    /// Returns the IBAN of the bank account or, if no IBAN is specified, the bank account number.
    /// </summary>
    procedure GetBankAccountNo(): Text
    begin
        if IBAN <> '' then
            exit(DelChr(IBAN, '=<>'));
        exit("Bank Account No.");
    end;

    local procedure CheckTransitNo()
    var
        Employee: Record Employee;
        CompanyInformation: Record "Company Information";
        ExportPaymentsACH: Codeunit "Export Payments (ACH)";
        CountryRegionCode: Code[10];
    begin
        if "Transit No." = '' then
            exit;

        if Employee.Get("Employee No.") then
            CountryRegionCode := Employee."Country/Region Code";
        if CountryRegionCode = '' then
            if CompanyInformation.Get() then
                CountryRegionCode := CompanyInformation."Country/Region Code";
        if CountryRegionCode <> 'US' then
            exit;

        if (StrLen("Transit No.") <> 9) or (DelChr("Transit No.", '=', '0123456789') <> '') then
            Error(InvalidTransitNoLengthErr);
        if not ExportPaymentsACH.CheckDigit("Transit No.") then
            Error(InvalidTransitNoErr, "Transit No.");
    end;

    local procedure PreferredBankAccountExists(): Boolean
    var
        EmployeeBankAccount: Record "Employee Bank Account";
    begin
        EmployeeBankAccount.SetRange("Employee No.", "Employee No.");
        EmployeeBankAccount.SetFilter(Code, '<>%1', Code);
        EmployeeBankAccount.SetRange(Preferred, true);
        exit(not EmployeeBankAccount.IsEmpty());
    end;

    local procedure ClearOtherPreferredBankAccounts()
    var
        EmployeeBankAccount: Record "Employee Bank Account";
    begin
        EmployeeBankAccount.SetRange("Employee No.", "Employee No.");
        EmployeeBankAccount.SetFilter(Code, '<>%1', Code);
        EmployeeBankAccount.SetRange(Preferred, true);
        EmployeeBankAccount.ModifyAll(Preferred, false);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnDeleteOnAfterSetFilters(var EmployeeBankAccount: Record "Employee Bank Account"; var EmployeeLedgerEntry: Record "Employee Ledger Entry")
    begin
    end;
}
