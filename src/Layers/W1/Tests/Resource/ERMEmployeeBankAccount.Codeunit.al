namespace Microsoft.HumanResources.Tests;

using Microsoft.Bank.BankAccount;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.HumanResources.Employee;
using Microsoft.HumanResources.Payables;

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
    procedure FirstEmployeeBankAccountIsPreferred()
    var
        Employee: Record Employee;
        EmployeeBankAccount: array[2] of Record "Employee Bank Account";
    begin
        // [SCENARIO 638371] The first bank account of an employee becomes the preferred bank account
        Initialize();
        LibraryHumanResource.CreateEmployee(Employee);

        // [WHEN] Bank accounts "B1" and "B2" are created for employee "E"
        CreateEmployeeBankAccount(EmployeeBankAccount[1], Employee."No.");
        CreateEmployeeBankAccount(EmployeeBankAccount[2], Employee."No.");

        // [THEN] "B1" is preferred and "B2" is not
        EmployeeBankAccount[1].Find();
        EmployeeBankAccount[1].TestField(Preferred, true);
        EmployeeBankAccount[2].Find();
        EmployeeBankAccount[2].TestField(Preferred, false);
    end;

    [Test]
    procedure OnlyOneEmployeeBankAccountCanBePreferred()
    var
        Employee: Record Employee;
        EmployeeBankAccount: array[2] of Record "Employee Bank Account";
        PreferredEmployeeBankAccount: Record "Employee Bank Account";
    begin
        // [SCENARIO 638371] Marking a bank account of an employee as preferred removes the mark from the other bank accounts of the employee
        Initialize();

        // [GIVEN] Employee "E" with preferred bank account "B1" and bank account "B2"
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount[1], Employee."No.");
        CreateEmployeeBankAccount(EmployeeBankAccount[2], Employee."No.");

        // [WHEN] "B2" is marked as preferred
        EmployeeBankAccount[2].Find();
        EmployeeBankAccount[2].Validate(Preferred, true);
        EmployeeBankAccount[2].Modify(true);

        // [THEN] "B2" is the only preferred bank account of "E"
        EmployeeBankAccount[1].Find();
        EmployeeBankAccount[1].TestField(Preferred, false);
        PreferredEmployeeBankAccount.GetPreferredBankAccount(Employee."No.");
        PreferredEmployeeBankAccount.TestField(Code, EmployeeBankAccount[2].Code);
        Assert.RecordCount(PreferredEmployeeBankAccount, 1);
    end;

    [Test]
    procedure EmployeeBankAccountRejectsPaymentMethodNotAllowedForEmployees()
    var
        Employee: Record Employee;
        EmployeeBankAccount: Record "Employee Bank Account";
        PaymentMethod: Record "Payment Method";
    begin
        // [FEATURE] [Payment Method]
        // [SCENARIO 638371] A payment method that does not allow employee payments cannot be used on an employee bank account
        Initialize();
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount, Employee."No.");

        // [GIVEN] Payment method "PM" where "Allow Employee Payments" = false
        LibraryERM.CreatePaymentMethod(PaymentMethod);
        PaymentMethod.Validate("Allow Employee Payments", false);
        PaymentMethod.Modify(true);

        // [WHEN] "PM" is used on the employee bank account
        asserterror EmployeeBankAccount.Validate("Payment Method Code", PaymentMethod.Code);

        // [THEN] An error is shown
        Assert.ExpectedError(PaymentMethod.FieldCaption("Allow Employee Payments"));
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
        // [SCENARIO 638371] The preferred bank account of the employee and its payment method are used when an employee is selected on a journal line
        Initialize();

        // [GIVEN] Employee "E" with preferred bank account "B" that has payment method "PM"
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccountWithPaymentMethod(EmployeeBankAccount, PaymentMethod, Employee."No.");

        // [WHEN] Journal line for "E" is created
        CreateEmployeeJournalLine(GenJournalLine, Employee."No.", LibraryRandom.RandDecInRange(100, 1000, 2));

        // [THEN] "Employee Bank Account Code" is "B", "Payment Method Code" is "PM" and "Recipient Bank Account" is "E"
        GenJournalLine.TestField("Employee Bank Account Code", EmployeeBankAccount.Code);
        GenJournalLine.TestField("Payment Method Code", PaymentMethod.Code);
        GenJournalLine.TestField("Recipient Bank Account", Employee."No.");
    end;

    [Test]
    procedure GenJnlLineEmployeeWithoutBankAccountHasEmployeeAsRecipient()
    var
        Employee: Record Employee;
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [Journal]
        // [SCENARIO 638371] The employee is the recipient on a journal line even when the employee has no bank account
        Initialize();

        // [GIVEN] Employee "E" without bank accounts
        LibraryHumanResource.CreateEmployee(Employee);

        // [WHEN] Journal line for "E" is created
        CreateEmployeeJournalLine(GenJournalLine, Employee."No.", LibraryRandom.RandDecInRange(100, 1000, 2));

        // [THEN] "Recipient Bank Account" is "E" and "Employee Bank Account Code" is blank
        GenJournalLine.TestField("Recipient Bank Account", Employee."No.");
        GenJournalLine.TestField("Employee Bank Account Code", '');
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
        // [SCENARIO 638371] The preferred bank account of the employee and its payment method are used when an employee is selected as the balancing account on a journal line
        Initialize();

        // [GIVEN] Employee "E" with preferred bank account "B" that has payment method "PM"
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccountWithPaymentMethod(EmployeeBankAccount, PaymentMethod, Employee."No.");

        // [WHEN] Journal line with "Bal. Account Type" = Employee and "Bal. Account No." = "E" is created
        CreateJournalBatch(GenJournalBatch, false);
        LibraryERM.CreateGeneralJnlLineWithBalAcc(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, GenJournalLine."Document Type"::Payment,
          GenJournalLine."Account Type"::"G/L Account", LibraryERM.CreateGLAccountNoWithDirectPosting(),
          GenJournalLine."Bal. Account Type"::Employee, Employee."No.", -LibraryRandom.RandDecInRange(100, 1000, 2));

        // [THEN] "Employee Bank Account Code" is "B" and "Payment Method Code" is "PM"
        GenJournalLine.TestField("Employee Bank Account Code", EmployeeBankAccount.Code);
        GenJournalLine.TestField("Payment Method Code", PaymentMethod.Code);
    end;

    [Test]
    procedure GenJnlLineEmployeeBankAccountCodeUpdatesPaymentMethod()
    var
        Employee: Record Employee;
        EmployeeBankAccount: array[2] of Record "Employee Bank Account";
        PaymentMethod: Record "Payment Method";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [Journal]
        // [SCENARIO 638371] Selecting another employee bank account on a journal line uses the payment method of that bank account
        Initialize();

        // [GIVEN] Employee "E" with preferred bank account "B1" and bank account "B2" that has payment method "PM"
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount[1], Employee."No.");
        CreateEmployeeBankAccountWithPaymentMethod(EmployeeBankAccount[2], PaymentMethod, Employee."No.");

        // [GIVEN] Journal line for "E" with "Employee Bank Account Code" = "B1"
        CreateEmployeeJournalLine(GenJournalLine, Employee."No.", LibraryRandom.RandDecInRange(100, 1000, 2));
        GenJournalLine.TestField("Employee Bank Account Code", EmployeeBankAccount[1].Code);

        // [WHEN] "Employee Bank Account Code" is changed to "B2"
        GenJournalLine.Validate("Employee Bank Account Code", EmployeeBankAccount[2].Code);

        // [THEN] "Payment Method Code" is "PM"
        GenJournalLine.TestField("Payment Method Code", PaymentMethod.Code);
    end;

    [Test]
    procedure GenJnlLineEmployeeBankAccountCodeIsClearedForNonEmployeeAccount()
    var
        Employee: Record Employee;
        EmployeeBankAccount: Record "Employee Bank Account";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [Journal]
        // [SCENARIO 638371] "Employee Bank Account Code" is cleared when the journal line no longer pays an employee
        Initialize();

        // [GIVEN] Journal line for employee "E" with a preferred bank account
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount, Employee."No.");
        CreateEmployeeJournalLine(GenJournalLine, Employee."No.", LibraryRandom.RandDecInRange(100, 1000, 2));
        GenJournalLine.TestField("Employee Bank Account Code", EmployeeBankAccount.Code);

        // [WHEN] The account of the line is changed to a G/L account
        GenJournalLine.Validate("Account Type", GenJournalLine."Account Type"::"G/L Account");
        GenJournalLine.Validate("Account No.", LibraryERM.CreateGLAccountNoWithDirectPosting());

        // [THEN] "Employee Bank Account Code" is blank
        GenJournalLine.TestField("Employee Bank Account Code", '');
    end;

    [Test]
    procedure PostEmployeePaymentCopiesEmployeeBankAccountCode()
    var
        Employee: Record Employee;
        EmployeeBankAccount: Record "Employee Bank Account";
        EmployeeLedgerEntry: Record "Employee Ledger Entry";
        PostedGenJournalLine: Record "Posted Gen. Journal Line";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [Post]
        // [SCENARIO 638371] "Employee Bank Account Code" of a posted employee payment is copied to the employee ledger entry and the posted journal line
        Initialize();

        // [GIVEN] Employee "E" with preferred bank account "B"
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount, Employee."No.");

        // [GIVEN] Payment journal line for "E" in a batch that copies posted journal lines
        CreateJournalBatch(GenJournalBatch, true);
        CreateEmployeePaymentLine(GenJournalLine, GenJournalBatch, Employee."No.", LibraryRandom.RandDecInRange(100, 1000, 2));
        GenJournalLine.TestField("Employee Bank Account Code", EmployeeBankAccount.Code);

        // [WHEN] Post the payment
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // [THEN] The employee ledger entry of the payment has "Employee Bank Account Code" = "B"
        EmployeeLedgerEntry.SetRange("Employee No.", Employee."No.");
        EmployeeLedgerEntry.SetRange("Document No.", GenJournalLine."Document No.");
        EmployeeLedgerEntry.FindFirst();
        EmployeeLedgerEntry.TestField("Employee Bank Account Code", EmployeeBankAccount.Code);

        // [THEN] The posted journal line has "Employee Bank Account Code" = "B"
        PostedGenJournalLine.SetRange("Journal Template Name", GenJournalBatch."Journal Template Name");
        PostedGenJournalLine.SetRange("Journal Batch Name", GenJournalBatch.Name);
        PostedGenJournalLine.SetRange("Document No.", GenJournalLine."Document No.");
        PostedGenJournalLine.FindFirst();
        PostedGenJournalLine.TestField("Employee Bank Account Code", EmployeeBankAccount.Code);
    end;

    [Test]
    procedure EmployeeBankAccountCodeCanBeChangedOnOpenEmployeeLedgerEntry()
    var
        Employee: Record Employee;
        EmployeeBankAccount: array[2] of Record "Employee Bank Account";
        EmployeeLedgerEntry: Record "Employee Ledger Entry";
        ExpenseDocumentNo: Code[20];
    begin
        // [SCENARIO 638371] The employee bank account code can be changed on an open employee ledger entry
        Initialize();

        // [GIVEN] Employee "E" with bank accounts "B1" and "B2", and an open expense entry
        LibraryHumanResource.CreateEmployee(Employee);
        CreateEmployeeBankAccount(EmployeeBankAccount[1], Employee."No.");
        CreateEmployeeBankAccount(EmployeeBankAccount[2], Employee."No.");
        ExpenseDocumentNo := PostEmployeeExpense(Employee."No.", LibraryRandom.RandDecInRange(100, 1000, 2));
        EmployeeLedgerEntry.SetRange("Employee No.", Employee."No.");
        EmployeeLedgerEntry.SetRange("Document No.", ExpenseDocumentNo);
        EmployeeLedgerEntry.FindFirst();

        // [WHEN] The employee bank account code is changed
        EmployeeLedgerEntry.Validate("Employee Bank Account Code", EmployeeBankAccount[2].Code);
        CODEUNIT.Run(CODEUNIT::"Empl. Entry-Edit", EmployeeLedgerEntry);

        // [THEN] The updated bank account code is persisted
        EmployeeLedgerEntry.Get(EmployeeLedgerEntry."Entry No.");
        EmployeeLedgerEntry.TestField("Employee Bank Account Code", EmployeeBankAccount[2].Code);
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
        // [SCENARIO 638371] The employee bank account code cannot be changed on a closed employee ledger entry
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

        // [WHEN] The employee bank account code is changed
        EmployeeLedgerEntry.Validate("Employee Bank Account Code", EmployeeBankAccount[2].Code);
        CODEUNIT.Run(CODEUNIT::"Empl. Entry-Edit", EmployeeLedgerEntry);

        // [THEN] The original bank account code remains unchanged
        EmployeeLedgerEntry.Get(EmployeeLedgerEntry."Entry No.");
        EmployeeLedgerEntry.TestField("Employee Bank Account Code", EmployeeBankAccount[1].Code);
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
    begin
        EmployeeBankAccount.Init();
        EmployeeBankAccount.Validate("Employee No.", EmployeeNo);
        EmployeeBankAccount.Validate(Code, LibraryUtility.GenerateRandomCode(EmployeeBankAccount.FieldNo(Code), Database::"Employee Bank Account"));
        EmployeeBankAccount.Validate("Bank Account No.", LibraryUtility.GenerateGUID());
        EmployeeBankAccount.Insert(true);
    end;

    local procedure CreateEmployeeBankAccountWithPaymentMethod(var EmployeeBankAccount: Record "Employee Bank Account"; var PaymentMethod: Record "Payment Method"; EmployeeNo: Code[20])
    begin
        CreateEmployeeBankAccount(EmployeeBankAccount, EmployeeNo);
        LibraryERM.CreatePaymentMethod(PaymentMethod);
        EmployeeBankAccount.Validate("Payment Method Code", PaymentMethod.Code);
        EmployeeBankAccount.Modify(true);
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
