// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.HumanResources.Employee;

using Microsoft.Bank.Payment;
using Microsoft.Bank.Setup;
using Microsoft.Finance.Currency;
using Microsoft.Foundation.Address;
using Microsoft.Foundation.Company;
using Microsoft.HumanResources.Payables;
using System.Email;
using System.Globalization;

/// <summary>
/// Stores the bank accounts that an employee can be paid to, for example for expense reimbursements.
/// The bank account that is used by default for payments is specified in the Preferred Bank Account Code field on the employee.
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
        field(5; "Name 2"; Text[50])
        {
            Caption = 'Name 2';
        }
        field(6; Address; Text[100])
        {
            Caption = 'Address';
            ToolTip = 'Specifies the address of the bank where the employee has the bank account.';
        }
        field(7; "Address 2"; Text[50])
        {
            Caption = 'Address 2';
            ToolTip = 'Specifies additional address information.';
        }
        field(8; City; Text[30])
        {
            Caption = 'City';
            ToolTip = 'Specifies the city of the bank where the employee has the bank account.';
            TableRelation = if ("Country/Region Code" = const('')) "Post Code".City
            else
            if ("Country/Region Code" = filter(<> '')) "Post Code".City where("Country/Region Code" = field("Country/Region Code"));
            ValidateTableRelation = false;

            trigger OnLookup()
            begin
#pragma warning disable AA0139
                PostCode.LookupPostCode(City, "Post Code", County, "Country/Region Code");
#pragma warning restore AA0139
            end;

            trigger OnValidate()
            var
                IsHandled: Boolean;
            begin
                IsHandled := false;
                OnBeforeValidateCity(Rec, PostCode, CurrFieldNo, IsHandled);
                if not IsHandled then
                    PostCode.ValidateCity(City, "Post Code", County, "Country/Region Code", (CurrFieldNo <> 0) and GuiAllowed);
            end;
        }
        field(9; "Post Code"; Code[20])
        {
            Caption = 'Post Code';
            ToolTip = 'Specifies the postal code.';
            TableRelation = if ("Country/Region Code" = const('')) "Post Code"
            else
            if ("Country/Region Code" = filter(<> '')) "Post Code" where("Country/Region Code" = field("Country/Region Code"));
            ValidateTableRelation = false;

            trigger OnLookup()
            begin
#pragma warning disable AA0139
                PostCode.LookupPostCode(City, "Post Code", County, "Country/Region Code");
#pragma warning restore AA0139
            end;

            trigger OnValidate()
            var
                IsHandled: Boolean;
            begin
                IsHandled := false;
                OnBeforeValidatePostCode(Rec, PostCode, CurrFieldNo, IsHandled);
                if not IsHandled then
                    PostCode.ValidatePostCode(City, "Post Code", County, "Country/Region Code", (CurrFieldNo <> 0) and GuiAllowed);
            end;
        }
        field(10; Contact; Text[100])
        {
            Caption = 'Contact';
            ToolTip = 'Specifies the name of the bank employee regularly contacted in connection with this bank account.';
        }
        field(11; "Phone No."; Text[30])
        {
            Caption = 'Phone No.';
            ToolTip = 'Specifies the telephone number of the bank where the employee has the bank account.';
            ExtendedDatatype = PhoneNo;
        }
        field(12; "Telex No."; Text[20])
        {
            Caption = 'Telex No.';
        }
        field(13; "Bank Branch No."; Text[20])
        {
            Caption = 'Bank Branch No.';
            ToolTip = 'Specifies the number of the bank branch.';
        }
        field(14; "Bank Account No."; Text[30])
        {
            Caption = 'Bank Account No.';
            ToolTip = 'Specifies the number used by the bank for the bank account.';
            MaskType = Concealed;
        }
        field(15; "Transit No."; Text[20])
        {
            Caption = 'Transit No.';
            ToolTip = 'Specifies the nine-digit ABA routing number of the employee''s bank for US ACH payments.';
            MaskType = Concealed;

            trigger OnValidate()
            begin
                CheckTransitNo();
            end;
        }
        field(16; "Currency Code"; Code[10])
        {
            Caption = 'Currency Code';
            ToolTip = 'Specifies the relevant currency code for the bank account.';
            TableRelation = Currency;
        }
        field(17; "Country/Region Code"; Code[10])
        {
            Caption = 'Country/Region Code';
            ToolTip = 'Specifies the country/region of the address.';
            TableRelation = "Country/Region";

            trigger OnValidate()
            begin
#pragma warning disable AA0139
                PostCode.CheckClearPostCodeCityCounty(City, "Post Code", County, "Country/Region Code", xRec."Country/Region Code");
#pragma warning restore AA0139
            end;
        }
        field(18; County; Text[30])
        {
            CaptionClass = '5,1,' + "Country/Region Code";
            Caption = 'County';
            ToolTip = 'Specifies the state, province or county as a part of the address.';
        }
        field(19; "Fax No."; Text[30])
        {
            Caption = 'Fax No.';
            ToolTip = 'Specifies the fax number associated with the address.';
        }
        field(20; "Telex Answer Back"; Text[20])
        {
            Caption = 'Telex Answer Back';
        }
        field(21; "Language Code"; Code[10])
        {
            Caption = 'Language Code';
            ToolTip = 'Specifies the language that is used when translating specified text on documents to foreign business partner, such as an item description on an order confirmation.';
            TableRelation = Language;
        }
        field(22; "E-Mail"; Text[80])
        {
            Caption = 'Email';
            ToolTip = 'Specifies the email address associated with the bank account.';
            ExtendedDatatype = EMail;

            trigger OnValidate()
            var
                MailManagement: Codeunit "Mail Management";
            begin
#pragma warning disable AA0139
                MailManagement.ValidateEmailAddressField("E-Mail");
#pragma warning restore AA0139
            end;
        }
        field(23; "Home Page"; Text[255])
        {
            Caption = 'Home Page';
            ToolTip = 'Specifies the bank web site.';
            ExtendedDatatype = URL;
        }
        field(24; IBAN; Code[50])
        {
            Caption = 'IBAN';
            ToolTip = 'Specifies the bank account''s international bank account number.';
            MaskType = Concealed;

            trigger OnValidate()
            var
                CompanyInfo: Record "Company Information";
                IsHandled: Boolean;
            begin
                IsHandled := false;
                OnBeforeValidateIBAN(Rec, xRec, IsHandled);
                if IsHandled then
                    exit;

                CompanyInfo.CheckIBAN(IBAN);
            end;
        }
        field(25; "SWIFT Code"; Code[20])
        {
            Caption = 'SWIFT Code';
            ToolTip = 'Specifies the SWIFT code (international bank identifier code) of the bank where the employee has the account.';
            TableRelation = "SWIFT Code";
            ValidateTableRelation = false;
        }
        field(31; "Use for Electronic Payments"; Boolean)
        {
            Caption = 'Use for Electronic Payments';
            ToolTip = 'Specifies if the bank account can be used for electronic payments to the employee.';
        }
        field(1211; "Bank Clearing Code"; Text[50])
        {
            Caption = 'Bank Clearing Code';
            ToolTip = 'Specifies the code for bank clearing that is required according to the format standard you selected in the Bank Clearing Standard field.';
        }
        field(1212; "Bank Clearing Standard"; Text[50])
        {
            Caption = 'Bank Clearing Standard';
            ToolTip = 'Specifies the format standard to be used in bank transfers if you use the Bank Clearing Code field to identify you as the sender.';
            TableRelation = "Bank Clearing Standard";
        }
        field(10000; "Bank Account Type"; Enum "Employee Bank Account Type")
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
        fieldgroup(DropDown; "Code", Name)
        {
        }
        fieldgroup(Brick; "Code", Name, "Phone No.", Contact)
        {
        }
    }

    trigger OnDelete()
    var
        EmployeeLedgerEntry: Record "Employee Ledger Entry";
        Employee: Record Employee;
    begin
        EmployeeLedgerEntry.SetRange("Employee No.", "Employee No.");
        EmployeeLedgerEntry.SetRange("Recipient Bank Account", Code);
        EmployeeLedgerEntry.SetRange(Open, true);
        OnDeleteOnAfterSetFilters(Rec, EmployeeLedgerEntry);
        if not EmployeeLedgerEntry.IsEmpty() then
            Error(BankAccDeleteErr);
        if Employee.Get("Employee No.") and (Employee."Preferred Bank Account Code" = Code) then begin
            Employee."Preferred Bank Account Code" := '';
            Employee.Modify();
        end;
    end;

    var
        PostCode: Record "Post Code";
        BankAccIdentifierIsEmptyErr: Label 'You must specify either a Bank Account No. or an IBAN.';
        BankAccDeleteErr: Label 'You cannot delete this bank account because it is associated with one or more open ledger entries.';
        InvalidTransitNoLengthErr: Label 'The routing number must consist of exactly 9 digits.';
        InvalidTransitNoErr: Label 'The routing number %1 is not valid.', Comment = '%1 = the routing (transit) number';

    procedure GetBankAccountNoWithCheck() AccountNo: Text
    begin
        AccountNo := GetBankAccountNo();
        if AccountNo = '' then
            Error(BankAccIdentifierIsEmptyErr);
    end;

    /// <summary>
    /// Returns the IBAN of the bank account or, if no IBAN is specified, the bank account number.
    /// </summary>
    procedure GetBankAccountNo(): Text
    var
        Handled: Boolean;
        ResultBankAccountNo: Text;
    begin
        OnGetBankAccount(Handled, Rec, ResultBankAccountNo);

        if Handled then
            exit(ResultBankAccountNo);

        if IBAN <> '' then
            exit(DelChr(IBAN, '=<>'));

        if "Bank Account No." <> '' then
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

    [IntegrationEvent(false, false)]
    local procedure OnBeforeValidateIBAN(var EmployeeBankAccount: Record "Employee Bank Account"; var xEmployeeBankAccount: Record "Employee Bank Account"; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnGetBankAccount(var Handled: Boolean; EmployeeBankAccount: Record "Employee Bank Account"; var ResultBankAccountNo: Text)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeValidateCity(var EmployeeBankAccount: Record "Employee Bank Account"; var PostCodeRec: Record "Post Code"; CurrentFieldNo: Integer; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeValidatePostCode(var EmployeeBankAccount: Record "Employee Bank Account"; var PostCodeRec: Record "Post Code"; CurrentFieldNo: Integer; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnDeleteOnAfterSetFilters(var EmployeeBankAccount: Record "Employee Bank Account"; var EmployeeLedgerEntry: Record "Employee Ledger Entry")
    begin
    end;
}
