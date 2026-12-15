namespace Microsoft.HumanResources.Tests;

using Microsoft.Bank.BankAccount;
using Microsoft.Bank.Payment;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.HumanResources.Employee;
using Microsoft.HumanResources.Payables;
using Microsoft.Purchases.Vendor;

codeunit 134248 "ERM Employee Bank Account"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Employee] [Employee Bank Account]
        isInitialized := false;
    end;

    var
        LibraryERM: Codeunit "Library - ERM";
        LibraryHumanResource: Codeunit "Library - Human Resource";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryRandom: Codeunit "Library - Random";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        Assert: Codeunit Assert;
        isInitialized: Boolean;
        BankAccDeleteErr: Label 'You cannot delete this bank account because it is associated with one or more open ledger entries.';

    [Test]
    procedure JournalUsesChangedPreferredEmployeeBankAccount()
    var
        Employee: Record Employee;
        EmployeeBankAccount: array[2] of Record "Employee Bank Account";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [SCENARIO 638371] The preferred bank account of the employee is used by default for payments to the employee
        Initialize();

        // [GIVEN] Employee "E" with bank accounts "B1" and "B2"
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount[1], Employee."No.");
        CreateEmployeeBankAccount(EmployeeBankAccount[2], Employee."No.");

        // [GIVEN] "Preferred Bank Account Code" of "E" is set to "B2"
        Employee.Find();
        Employee.Validate("Preferred Bank Account Code", EmployeeBankAccount[2].Code);
        Employee.Modify(true);

        // [WHEN] A journal line for "E" is created
        CreateEmployeeJournalLine(GenJournalLine, Employee."No.", LibraryRandom.RandDecInRange(100, 1000, 2));

        // [THEN] "B2" is the recipient bank account
        GenJournalLine.TestField("Recipient Bank Account Code", EmployeeBankAccount[2].Code);
    end;

    [Test]
    procedure JournalDoesNotDefaultBankAccountWithoutPreferred()
    var
        Employee: Record Employee;
        EmployeeBankAccount: Record "Employee Bank Account";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [SCENARIO 638371] An employee bank account is not selected when the employee has no preferred bank account
        Initialize();

        // [GIVEN] Employee "E" with bank account "B" and blank "Preferred Bank Account Code"
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount, Employee."No.");
        Employee.Find();
        Employee.Validate("Preferred Bank Account Code", '');
        Employee.Modify(true);

        // [WHEN] A journal line for "E" is created
        CreateEmployeeJournalLine(GenJournalLine, Employee."No.", LibraryRandom.RandDecInRange(100, 1000, 2));

        // [THEN] The recipient bank account is blank
        GenJournalLine.TestField("Recipient Bank Account Code", '');
    end;

    [Test]
    procedure JournalBalancingEmployeeDoesNotDefaultBankAccountWithoutPreferred()
    var
        Employee: Record Employee;
        EmployeeBankAccount: Record "Employee Bank Account";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [SCENARIO 638371] A balancing employee's bank account is not selected when there is no preferred bank account
        Initialize();

        // [GIVEN] Employee "E" has a bank account but no preferred bank account
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount, Employee."No.");
        Employee.Get(Employee."No.");
        Employee.Validate("Preferred Bank Account Code", '');
        Employee.Modify(true);

        // [WHEN] A journal line is created with "E" as the balancing account
        CreateJournalBatch(GenJournalBatch, false);
        LibraryERM.CreateGeneralJnlLineWithBalAcc(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, GenJournalLine."Document Type"::Payment,
          GenJournalLine."Account Type"::"G/L Account", LibraryERM.CreateGLAccountNoWithDirectPosting(),
          GenJournalLine."Bal. Account Type"::Employee, Employee."No.", -LibraryRandom.RandDecInRange(100, 1000, 2));

        // [THEN] The recipient bank account is blank
        GenJournalLine.TestField("Recipient Bank Account Code", '');
    end;

    [Test]
    procedure CreditTransferUsesSelectedEmployeeBankAccount()
    var
        CreditTransferEntry: Record "Credit Transfer Entry";
        Employee: Record Employee;
        EmployeeBankAccount: array[2] of Record "Employee Bank Account";
    begin
        // [SCENARIO 638371] A credit transfer uses the selected employee bank account
        Initialize();

        // [GIVEN] An employee with two bank accounts and a credit transfer selecting the second account
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount[1], Employee."No.");
        CreateEmployeeBankAccount(EmployeeBankAccount[2], Employee."No.");
        CreditTransferEntry."Account Type" := CreditTransferEntry."Account Type"::Employee;
        CreditTransferEntry."Account No." := Employee."No.";
        CreditTransferEntry."Recipient Bank Acc. No." := EmployeeBankAccount[2].Code;

        // [WHEN] The recipient data is filled
        CreditTransferEntry.FillRecipientData();

        // [THEN] The selected bank account number is used
        CreditTransferEntry.TestField("Recipient Bank Account No.", EmployeeBankAccount[2]."Bank Account No.");
    end;

    [Test]
    procedure CreditTransferDoesNotUseDefaultWhenSelectedEmployeeBankAccountIsMissing()
    var
        CreditTransferEntry: Record "Credit Transfer Entry";
        Employee: Record Employee;
        EmployeeBankAccount: Record "Employee Bank Account";
    begin
        // [SCENARIO 638371] A credit transfer does not use a default employee bank account when no account is selected
        Initialize();

        // [GIVEN] An employee with a bank account and a credit transfer without a selected bank account
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount, Employee."No.");
        CreditTransferEntry."Account Type" := CreditTransferEntry."Account Type"::Employee;
        CreditTransferEntry."Account No." := Employee."No.";
        CreditTransferEntry."Recipient Bank Acc. No." := '';

        // [WHEN] The recipient data is filled
        CreditTransferEntry.FillRecipientData();

        // [THEN] The recipient bank account number and IBAN remain blank
        CreditTransferEntry.TestField("Recipient Bank Account No.", '');
        CreditTransferEntry.TestField("Recipient IBAN", '');
    end;

    [Test]
    procedure DeletePreferredEmployeeBankAccountClearsPreferredBankAccountCode()
    var
        Employee: Record Employee;
        EmployeeBankAccount: Record "Employee Bank Account";
    begin
        // [SCENARIO 638371] Deleting the preferred bank account of an employee clears "Preferred Bank Account Code" on the employee, like for vendors
        Initialize();

        // [GIVEN] Employee "E" with preferred bank account "B"
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount, Employee."No.");
        Employee.Find();
        Employee.TestField("Preferred Bank Account Code", EmployeeBankAccount.Code);

        // [WHEN] "B" is deleted
        EmployeeBankAccount.Delete(true);

        // [THEN] "Preferred Bank Account Code" of "E" is blank
        Employee.Find();
        Employee.TestField("Preferred Bank Account Code", '');
    end;

    [Test]
    procedure DeleteEmployeeDeletesEmployeeBankAccounts()
    var
        Employee: Record Employee;
        EmployeeBankAccount: Record "Employee Bank Account";
    begin
        // [SCENARIO 638371] The bank accounts of an employee are deleted together with the employee
        Initialize();

        // [GIVEN] Employee "E" with a bank account
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount, Employee."No.");

        // [WHEN] "E" is deleted
        Employee.Find();
        Employee.Delete(true);

        // [THEN] The bank accounts of "E" are deleted
        EmployeeBankAccount.Reset();
        EmployeeBankAccount.SetRange("Employee No.", Employee."No.");
        Assert.RecordIsEmpty(EmployeeBankAccount);
    end;

    [Test]
    procedure GenJnlLineEmployeeUsesPreferredEmployeeBankAccount()
    var
        Employee: Record Employee;
        EmployeeBankAccount: Record "Employee Bank Account";
        PaymentMethod: Record "Payment Method";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [Journal]
        // [SCENARIO 638371] The preferred bank account and payment method of the employee are used when an employee is selected on a journal line
        Initialize();

        // [GIVEN] Employee "E" with preferred bank account "B" and payment method "PM"
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccountWithPaymentMethod(EmployeeBankAccount, PaymentMethod, Employee."No.");

        // [WHEN] Journal line for "E" is created
        CreateEmployeeJournalLine(GenJournalLine, Employee."No.", LibraryRandom.RandDecInRange(100, 1000, 2));

        // [THEN] "Recipient Bank Account Code" is "B" and "Payment Method Code" is "PM"
        GenJournalLine.TestField("Recipient Bank Account Code", EmployeeBankAccount.Code);
        GenJournalLine.TestField("Payment Method Code", PaymentMethod.Code);
    end;

    [Test]
    procedure GenJnlLineEmployeeWithoutBankAccountHasNoRecipientBankAccount()
    var
        Employee: Record Employee;
        PaymentMethod: Record "Payment Method";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [Journal]
        // [SCENARIO 638371] The employee's payment method is used even without a bank account
        Initialize();

        // [GIVEN] Employee "E" has payment method "PM" and no bank accounts
        LibraryHumanResource.CreateEmployee(Employee);
        LibraryERM.CreatePaymentMethod(PaymentMethod);
        Employee.Validate("Payment Method Code", PaymentMethod.Code);
        Employee.Modify(true);

        // [WHEN] Journal line for "E" is created
        CreateEmployeeJournalLine(GenJournalLine, Employee."No.", LibraryRandom.RandDecInRange(100, 1000, 2));

        // [THEN] "Recipient Bank Account Code" is blank and "Payment Method Code" is "PM"
        GenJournalLine.TestField("Recipient Bank Account Code", '');
        GenJournalLine.TestField("Payment Method Code", PaymentMethod.Code);
    end;

    [Test]
    procedure GenJnlLineBalAccountEmployeeUsesPreferredEmployeeBankAccount()
    var
        Employee: Record Employee;
        EmployeeBankAccount: Record "Employee Bank Account";
        PaymentMethod: Record "Payment Method";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [Journal]
        // [SCENARIO 638371] The preferred bank account and payment method of the employee are used when an employee is selected as the balancing account on a journal line
        Initialize();

        // [GIVEN] Employee "E" with preferred bank account "B" and payment method "PM"
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccountWithPaymentMethod(EmployeeBankAccount, PaymentMethod, Employee."No.");

        // [WHEN] Journal line with "Bal. Account Type" = Employee and "Bal. Account No." = "E" is created
        CreateJournalBatch(GenJournalBatch, false);
        LibraryERM.CreateGeneralJnlLineWithBalAcc(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, GenJournalLine."Document Type"::Payment,
          GenJournalLine."Account Type"::"G/L Account", LibraryERM.CreateGLAccountNoWithDirectPosting(),
          GenJournalLine."Bal. Account Type"::Employee, Employee."No.", -LibraryRandom.RandDecInRange(100, 1000, 2));

        // [THEN] "Recipient Bank Account Code" is "B" and "Payment Method Code" is "PM"
        GenJournalLine.TestField("Recipient Bank Account Code", EmployeeBankAccount.Code);
        GenJournalLine.TestField("Payment Method Code", PaymentMethod.Code);
    end;

    [Test]
    procedure GenJnlLineEmployeeRecipientBankAccountCodeDoesNotChangePaymentMethod()
    var
        Employee: Record Employee;
        EmployeeBankAccount: array[2] of Record "Employee Bank Account";
        PaymentMethod: array[2] of Record "Payment Method";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [Journal]
        // [SCENARIO 638371] Selecting another employee bank account does not change the journal payment method
        Initialize();

        // [GIVEN] Employee "E" with payment method "PM", preferred bank account "B1", and bank account "B2"
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount[1], Employee."No.");
        CreateEmployeeBankAccountWithPaymentMethod(EmployeeBankAccount[2], PaymentMethod[1], Employee."No.");

        // [GIVEN] Journal line for "E" with "Recipient Bank Account Code" = "B1" and payment method "PM"
        CreateEmployeeJournalLine(GenJournalLine, Employee."No.", LibraryRandom.RandDecInRange(100, 1000, 2));
        GenJournalLine.TestField("Recipient Bank Account Code", EmployeeBankAccount[1].Code);
        GenJournalLine.TestField("Payment Method Code", PaymentMethod[1].Code);

        // [GIVEN] A different payment method is selected on the journal line
        LibraryERM.CreatePaymentMethod(PaymentMethod[2]);
        GenJournalLine.Validate("Payment Method Code", PaymentMethod[2].Code);

        // [WHEN] "Recipient Bank Account Code" is changed to "B2"
        GenJournalLine.Validate("Recipient Bank Account Code", EmployeeBankAccount[2].Code);

        // [THEN] The manually selected payment method remains unchanged
        GenJournalLine.TestField("Payment Method Code", PaymentMethod[2].Code);
    end;

    [Test]
    procedure GenJnlLineRecipientBankAccountCodeIsClearedForNonEmployeeAccount()
    var
        Employee: Record Employee;
        EmployeeBankAccount: Record "Employee Bank Account";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [Journal]
        // [SCENARIO 638371] "Recipient Bank Account Code" is cleared when the journal line no longer pays an employee
        Initialize();

        // [GIVEN] Journal line for employee "E" with a preferred bank account
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount, Employee."No.");
        CreateEmployeeJournalLine(GenJournalLine, Employee."No.", LibraryRandom.RandDecInRange(100, 1000, 2));
        GenJournalLine.TestField("Recipient Bank Account Code", EmployeeBankAccount.Code);

        // [WHEN] The account of the line is changed to a G/L account
        GenJournalLine.Validate("Account Type", GenJournalLine."Account Type"::"G/L Account");
        GenJournalLine.Validate("Account No.", LibraryERM.CreateGLAccountNoWithDirectPosting());

        // [THEN] "Recipient Bank Account Code" is blank
        GenJournalLine.TestField("Recipient Bank Account Code", '');
    end;

    [Test]
    procedure PostEmployeePaymentCopiesRecipientBankAccountCode()
    var
        Employee: Record Employee;
        EmployeeBankAccount: Record "Employee Bank Account";
        EmployeeLedgerEntry: Record "Employee Ledger Entry";
        PostedGenJournalLine: Record "Posted Gen. Journal Line";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [Post]
        // [SCENARIO 638371] "Recipient Bank Account Code" of a posted employee payment is copied to the employee ledger entry and to the posted journal line
        Initialize();

        // [GIVEN] Employee "E" with preferred bank account "B"
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount, Employee."No.");

        // [GIVEN] Payment journal line for "E" in a batch that copies posted journal lines
        CreateJournalBatch(GenJournalBatch, true);
        CreateEmployeePaymentLine(GenJournalLine, GenJournalBatch, Employee."No.", LibraryRandom.RandDecInRange(100, 1000, 2));
        GenJournalLine.TestField("Recipient Bank Account Code", EmployeeBankAccount.Code);

        // [WHEN] Post the payment
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // [THEN] The employee ledger entry of the payment has "Recipient Bank Account" = "B"
        EmployeeLedgerEntry.SetRange("Employee No.", Employee."No.");
        EmployeeLedgerEntry.SetRange("Document No.", GenJournalLine."Document No.");
        EmployeeLedgerEntry.FindFirst();
        EmployeeLedgerEntry.TestField("Recipient Bank Account", EmployeeBankAccount.Code);

        // [THEN] The posted journal line has "Recipient Bank Account Code" = "B"
        PostedGenJournalLine.SetRange("Journal Template Name", GenJournalBatch."Journal Template Name");
        PostedGenJournalLine.SetRange("Journal Batch Name", GenJournalBatch.Name);
        PostedGenJournalLine.SetRange("Document No.", GenJournalLine."Document No.");
        PostedGenJournalLine.FindFirst();
        PostedGenJournalLine.TestField("Recipient Bank Account Code", EmployeeBankAccount.Code);
    end;

    [Test]
    procedure EmployeeBankAccountCodeCanBeChangedOnOpenEmployeeLedgerEntry()
    var
        Employee: Record Employee;
        EmployeeBankAccount: array[2] of Record "Employee Bank Account";
        EmployeeLedgerEntry: Record "Employee Ledger Entry";
        ExpenseDocumentNo: Code[20];
    begin
        // [SCENARIO 638371] The recipient bank account can be changed on an open employee ledger entry
        Initialize();

        // [GIVEN] Employee "E" with bank accounts "B1" and "B2", and an open expense entry
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount[1], Employee."No.");
        CreateEmployeeBankAccount(EmployeeBankAccount[2], Employee."No.");
        ExpenseDocumentNo := PostEmployeeExpense(Employee."No.", LibraryRandom.RandDecInRange(100, 1000, 2));
        EmployeeLedgerEntry.SetRange("Employee No.", Employee."No.");
        EmployeeLedgerEntry.SetRange("Document No.", ExpenseDocumentNo);
        EmployeeLedgerEntry.FindFirst();

        // [WHEN] The recipient bank account is changed
        EmployeeLedgerEntry.Validate("Recipient Bank Account", EmployeeBankAccount[2].Code);
        CODEUNIT.Run(CODEUNIT::"Empl. Entry-Edit", EmployeeLedgerEntry);

        // [THEN] The updated recipient bank account is persisted
        EmployeeLedgerEntry.Get(EmployeeLedgerEntry."Entry No.");
        EmployeeLedgerEntry.TestField("Recipient Bank Account", EmployeeBankAccount[2].Code);
    end;

    [Test]
    procedure EmployeeBankAccountCodeCannotBeChangedOnClosedEmployeeLedgerEntry()
    var
        Employee: Record Employee;
        EmployeeBankAccount: array[2] of Record "Employee Bank Account";
        EmployeeLedgerEntry: Record "Employee Ledger Entry";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        ExpenseDocumentNo: Code[20];
        Amount: Decimal;
    begin
        // [SCENARIO 638371] The recipient bank account cannot be changed on a closed employee ledger entry
        Initialize();

        // [GIVEN] Employee "E" with bank accounts "B1" and "B2", and a closed expense entry paid using "B1"
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount[1], Employee."No.");
        CreateEmployeeBankAccount(EmployeeBankAccount[2], Employee."No.");
        Amount := LibraryRandom.RandDecInRange(100, 1000, 2);
        ExpenseDocumentNo := PostEmployeeExpense(Employee."No.", Amount);
        CreateJournalBatch(GenJournalBatch, false);
        CreateEmployeePaymentLine(GenJournalLine, GenJournalBatch, Employee."No.", Amount);
        GenJournalLine.Validate("Applies-to Doc. No.", ExpenseDocumentNo);
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
        EmployeeLedgerEntry.SetRange("Employee No.", Employee."No.");
        EmployeeLedgerEntry.SetRange("Document No.", ExpenseDocumentNo);
        EmployeeLedgerEntry.FindFirst();
        EmployeeLedgerEntry.TestField(Open, false);

        // [WHEN] The recipient bank account is changed
        EmployeeLedgerEntry.Validate("Recipient Bank Account", EmployeeBankAccount[2].Code);
        CODEUNIT.Run(CODEUNIT::"Empl. Entry-Edit", EmployeeLedgerEntry);

        // [THEN] The original recipient bank account remains unchanged
        EmployeeLedgerEntry.Get(EmployeeLedgerEntry."Entry No.");
        EmployeeLedgerEntry.TestField("Recipient Bank Account", EmployeeBankAccount[1].Code);
    end;

    [Test]
    procedure CannotDeleteEmployeeBankAccountUsedByOpenEmployeeLedgerEntry()
    var
        Employee: Record Employee;
        EmployeeBankAccount: Record "Employee Bank Account";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [SCENARIO 638371] An employee bank account that is used by an open employee ledger entry cannot be deleted
        Initialize();

        // [GIVEN] Employee "E" with preferred bank account "B"
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount, Employee."No.");

        // [GIVEN] Posted payment to "E" using "B" that is not applied, so the employee ledger entry is open
        CreateJournalBatch(GenJournalBatch, false);
        CreateEmployeePaymentLine(GenJournalLine, GenJournalBatch, Employee."No.", LibraryRandom.RandDecInRange(100, 1000, 2));
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // [WHEN] "B" is deleted
        EmployeeBankAccount.Find();
        asserterror EmployeeBankAccount.Delete(true);

        // [THEN] An error is shown
        Assert.ExpectedError(BankAccDeleteErr);
    end;

    [Test]
    procedure DeleteEmployeeBankAccountUsedByClosedEmployeeLedgerEntry()
    var
        Employee: Record Employee;
        EmployeeBankAccount: Record "Employee Bank Account";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        ExpenseDocumentNo: Code[20];
        Amount: Decimal;
    begin
        // [SCENARIO 638371] An employee bank account that is only used by closed employee ledger entries can be deleted
        Initialize();

        // [GIVEN] Employee "E" with preferred bank account "B" and posted expense with amount "A"
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount, Employee."No.");
        Amount := LibraryRandom.RandDecInRange(100, 1000, 2);
        ExpenseDocumentNo := PostEmployeeExpense(Employee."No.", Amount);

        // [GIVEN] Posted payment to "E" using "B" that fully applies to the expense, so the employee ledger entries are closed
        CreateJournalBatch(GenJournalBatch, false);
        CreateEmployeePaymentLine(GenJournalLine, GenJournalBatch, Employee."No.", Amount);
        GenJournalLine.Validate("Applies-to Doc. No.", ExpenseDocumentNo);
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // [WHEN] "B" is deleted
        EmployeeBankAccount.Find();
        EmployeeBankAccount.Delete(true);

        // [THEN] "B" no longer exists
        EmployeeBankAccount.SetRange("Employee No.", EmployeeBankAccount."Employee No.");
        EmployeeBankAccount.SetRange(Code, EmployeeBankAccount.Code);
        Assert.RecordIsEmpty(EmployeeBankAccount);
    end;

    local procedure Initialize()
    var
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"ERM Employee Bank Account");

        if isInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"ERM Employee Bank Account");

        LibraryERMCountryData.CreateVATData();
        LibraryERMCountryData.UpdateGeneralPostingSetup();
        LibraryERMCountryData.UpdateGenJournalTemplate();
        LibraryERMCountryData.UpdateGeneralLedgerSetup();
        isInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"ERM Employee Bank Account");
    end;

    local procedure CreateEmployeeBankAccount(var EmployeeBankAccount: Record "Employee Bank Account"; EmployeeNo: Code[20])
    var
        Employee: Record Employee;
    begin
        EmployeeBankAccount.Init();
        EmployeeBankAccount.Validate("Employee No.", EmployeeNo);
        EmployeeBankAccount.Validate(Code, LibraryUtility.GenerateRandomCode(EmployeeBankAccount.FieldNo(Code), Database::"Employee Bank Account"));
        EmployeeBankAccount.Validate("Bank Account No.", LibraryUtility.GenerateGUID());
        EmployeeBankAccount.Insert(true);

        // The first bank account of the employee becomes the preferred bank account.
        Employee.Get(EmployeeNo);
        if Employee."Preferred Bank Account Code" = '' then begin
            Employee.Validate("Preferred Bank Account Code", EmployeeBankAccount.Code);
            Employee.Modify(true);
        end;
    end;

    local procedure CreateEmployeeBankAccountWithPaymentMethod(var EmployeeBankAccount: Record "Employee Bank Account"; var PaymentMethod: Record "Payment Method"; EmployeeNo: Code[20])
    var
        Employee: Record Employee;
    begin
        CreateEmployeeBankAccount(EmployeeBankAccount, EmployeeNo);
        LibraryERM.CreatePaymentMethod(PaymentMethod);
        Employee.Get(EmployeeNo);
        Employee.Validate("Payment Method Code", PaymentMethod.Code);
        Employee.Modify(true);
    end;

    local procedure CreateJournalBatch(var GenJournalBatch: Record "Gen. Journal Batch"; CopyToPostedJnlLines: Boolean)
    var
        GenJournalTemplate: Record "Gen. Journal Template";
    begin
        LibraryERM.CreateGenJournalTemplate(GenJournalTemplate);
        GenJournalTemplate.Validate("Copy to Posted Jnl. Lines", CopyToPostedJnlLines);
        GenJournalTemplate.Modify(true);
        LibraryERM.CreateGenJournalBatch(GenJournalBatch, GenJournalTemplate.Name);
        if CopyToPostedJnlLines then begin
            GenJournalBatch.Validate("Copy to Posted Jnl. Lines", true);
            GenJournalBatch.Modify(true);
        end;
    end;

    local procedure CreateEmployeeJournalLine(var GenJournalLine: Record "Gen. Journal Line"; EmployeeNo: Code[20]; Amount: Decimal)
    var
        GenJournalBatch: Record "Gen. Journal Batch";
    begin
        CreateJournalBatch(GenJournalBatch, false);
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, GenJournalLine."Document Type"::Payment,
          GenJournalLine."Account Type"::Employee, EmployeeNo, Amount);
    end;

    local procedure CreateEmployeePaymentLine(var GenJournalLine: Record "Gen. Journal Line"; GenJournalBatch: Record "Gen. Journal Batch"; EmployeeNo: Code[20]; Amount: Decimal)
    begin
        LibraryERM.CreateGeneralJnlLineWithBalAcc(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, GenJournalLine."Document Type"::Payment,
          GenJournalLine."Account Type"::Employee, EmployeeNo,
          GenJournalLine."Bal. Account Type"::"G/L Account", LibraryERM.CreateGLAccountNoWithDirectPosting(), Amount);
    end;

    local procedure PostEmployeeExpense(EmployeeNo: Code[20]; Amount: Decimal): Code[20]
    var
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        CreateJournalBatch(GenJournalBatch, false);
        LibraryERM.CreateGeneralJnlLineWithBalAcc(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, GenJournalLine."Document Type"::" ",
          GenJournalLine."Account Type"::Employee, EmployeeNo,
          GenJournalLine."Bal. Account Type"::"G/L Account", LibraryERM.CreateGLAccountNoWithDirectPosting(), -Amount);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
        exit(GenJournalLine."Document No.");
    end;
}
