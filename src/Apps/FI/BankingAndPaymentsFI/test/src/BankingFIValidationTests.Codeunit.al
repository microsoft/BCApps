// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Payment;

using Microsoft.Bank.BankAccount;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Foundation.Address;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
#if not CLEAN30
using System.Environment.Configuration;
#endif

codeunit 148231 "Banking FI Validation Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        LibraryBanking: Codeunit "Library - Banking FI";
        LibraryERM: Codeunit "Library - ERM";
        LibrarySales: Codeunit "Library - Sales";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        Assert: Codeunit Assert;
        BankValidationCount: Integer;
        WrongBankFormatErr: Label 'Type account number in correct format with hyphen.';
        AccountTooLongErr: Label '%1 cannot exceed 15 characters.', Comment = '%1 = bank account number caption';
        EmptyBankAccountErr: Label 'Check account number for bank account %1.', Comment = '%1 = bank account code';
        ReferenceTooShortErr: Label 'Minimum length for a Reference is 2 characters.';
        ExpectedANSITxt: Label 'ÇüéâäàåçêëèïîìÄÅÉæÆôöòûùÖÜáíóúñÑÁÀÊËÈÍÎÏÌÓßÔÒõ', Locked = true;

    [Test]
    procedure DueDateInitializesEmptyPlannedPaymentDate()
    var
        Journal: Record "Gen. Journal Line";
    begin
        EnableFeature();
        Journal.Validate("Due Date", WorkDate() + 10);
        Assert.AreEqual(Journal."Due Date", Journal."Planned Payment Date", 'An empty planned date must be initialized from the due date.');
        DisableFeature();
    end;

    [Test]
    procedure DueDatePreservesScheduledPaymentDate()
    var
        Journal: Record "Gen. Journal Line";
    begin
        EnableFeature();
        Journal."Planned Payment Date" := WorkDate() + 5;
        Journal.Validate("Due Date", WorkDate() + 10);
        Assert.AreEqual(WorkDate() + 5, Journal."Planned Payment Date", 'Changing the due date must not overwrite an intentional payment schedule.');
        DisableFeature();
    end;

    [Test]
    procedure BankCountryRevalidatesNumberOnce()
    var
        Bank: Record "Bank Account";
        Observer: Codeunit "Banking FI Validation Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A country change validates a bank's domestic account exactly once after cutover.
        Initialize();

        // [GIVEN] Bank account "B" with a valid domestic account.
        BindSubscription(Observer);
        Bank."Bank Account No." := '159030-776';

        // [WHEN] The domestic country is validated.
        Bank.Validate("Country/Region Code", '');

        // [THEN] Only the replacement validation runs.
        Observer.AssertBankValidationCount(1);
        UnbindSubscription(Observer);
    end;

    [Test]
    procedure CustomerBankCountryRevalidatesNumberOnce()
    var
        Bank: Record "Customer Bank Account";
        Observer: Codeunit "Banking FI Validation Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A customer bank country change validates its domestic account exactly once after cutover.
        Initialize();

        // [GIVEN] Customer bank account "B" with a valid domestic account.
        BindSubscription(Observer);
        Bank."Bank Account No." := '159030-776';

        // [WHEN] The domestic country is validated.
        Bank.Validate("Country/Region Code", '');

        // [THEN] Only the replacement validation runs.
        Observer.AssertBankValidationCount(1);
        UnbindSubscription(Observer);
    end;

    [Test]
    procedure VendorBankCountryRevalidatesNumberOnce()
    var
        Bank: Record "Vendor Bank Account";
        Observer: Codeunit "Banking FI Validation Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A vendor bank country change validates its domestic account exactly once after cutover.
        Initialize();

        // [GIVEN] Vendor bank account "B" with a valid domestic account.
        BindSubscription(Observer);
        Bank."Bank Account No." := '159030-776';

        // [WHEN] The domestic country is validated.
        Bank.Validate("Country/Region Code", '');

        // [THEN] Only the replacement validation runs.
        Observer.AssertBankValidationCount(1);
        UnbindSubscription(Observer);
    end;

    [Test]
    procedure ExplicitFinnishCountryValidatesDomesticNumberOnce()
    var
        Bank: Record "Bank Account";
        Observer: Codeunit "Banking FI Validation Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Explicit FI and a blank domestic country use the same single-validation path.
        Initialize();

        // [GIVEN] Bank account "B" with a valid domestic account.
        EnsureCountryExists('FI');
        Bank."Bank Account No." := '159030-776';
        BindSubscription(Observer);

        // [WHEN] The country is changed to FI.
        Bank.Validate("Country/Region Code", 'FI');

        // [THEN] The domestic validation executes once.
        Observer.AssertBankValidationCount(1);
        UnbindSubscription(Observer);
    end;

    [Test]
    procedure EmptyCustomerBankNumberRemainsValidAfterCountryChange()
    var
        Bank: Record "Customer Bank Account";
        Observer: Codeunit "Banking FI Validation Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Changing the country must not require an account number that has not been entered.
        Initialize();

        // [GIVEN] Customer bank account "B" without a bank number.
        EnsureCountryExists('FI');
        BindSubscription(Observer);

        // [WHEN] The country is changed to FI.
        Bank.Validate("Country/Region Code", 'FI');

        // [THEN] The empty number remains valid and validation is not duplicated.
        Assert.AreEqual('', Bank."Bank Account No.", 'Country validation must not populate an empty bank number.');
        Observer.AssertBankValidationCount(1);
        UnbindSubscription(Observer);
    end;

    [Test]
    procedure FinnishVendorCountryRejectsInvalidAccountChecksum()
    var
        Bank: Record "Vendor Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A formerly foreign vendor account must pass the Finnish checksum when its country changes.
        Initialize();

        // [GIVEN] Vendor bank account "B" with an invalid domestic checksum.
        EnsureCountryExists('FI');
        Bank."Country/Region Code" := 'SE';
        Bank."Bank Account No." := '159030-777';

        // [WHEN] The country is changed to FI.
        asserterror Bank.Validate("Country/Region Code", 'FI');

        // [THEN] The replacement validator rejects the checksum.
        Assert.ExpectedError('Error in Bank Account number');
        Assert.ExpectedErrorCode('Dialog');
    end;

#if not CLEAN30
    [Test]
    procedure DisabledFeatureRetainsSingleLegacyValidationForAllBankTypes()
    var
        Bank: Record "Bank Account";
        CustomerBank: Record "Customer Bank Account";
        VendorBank: Record "Vendor Bank Account";
        Observer: Codeunit "Banking FI Validation Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Before cutover, BaseApp remains responsible for bank-country validation.
        InitializeBeforeCutover();

        // [GIVEN] Bank accounts "B", "C" and "V" with valid domestic numbers.
        Bank."Bank Account No." := '159030-776';
        CustomerBank."Bank Account No." := Bank."Bank Account No.";
        VendorBank."Bank Account No." := Bank."Bank Account No.";
        BindSubscription(Observer);

        // [WHEN] Each domestic country is validated while the replacement is inactive.
        Bank.Validate("Country/Region Code", '');
        CustomerBank.Validate("Country/Region Code", '');
        VendorBank.Validate("Country/Region Code", '');

        // [THEN] Each legacy path validates once, without an additional extension validation.
        Observer.AssertBankValidationCount(3);
        UnbindSubscription(Observer);
        DisableFeature();
    end;
#endif

    [Test]
    procedure DomesticCountryRejectsPreviouslyForeignAccount()
    var
        Bank: Record "Bank Account";
    begin
        EnableFeature();
        Bank."Country/Region Code" := 'SE';
        Bank."Bank Account No." := '1234567890123456';
        asserterror Bank.Validate("Country/Region Code", '');
        Assert.ExpectedError('15');
        DisableFeature();
    end;

    [Test]
    procedure ForeignCountryAllowsForeignAccountLength()
    var
        Bank: Record "Bank Account";
        Country: Record "Country/Region";
    begin
        EnableFeature();
        if not Country.Get('SE') then begin
            Country.Code := 'SE';
            Country.Insert();
        end;
        Bank."Bank Account No." := '1234567890123456';
        Bank.Validate("Country/Region Code", Country.Code);
        DisableFeature();
    end;

    [Test]
    procedure ValidDomesticAccountAndReference()
    var
        Check: Codeunit "Bank Nos Check FI";
    begin
        EnableFeature();
        Assert.IsTrue(Check.CheckBankAccount('159030-776', ''), 'The legacy domestic account must remain valid.');
        Check.InvReferenceCheck('268745');
        DisableFeature();
    end;

    [Test]
    procedure InvalidChecksumRejected()
    var
        Check: Codeunit "Bank Nos Check FI";
    begin
        EnableFeature();
        asserterror Check.InvReferenceCheck('2687451');
        Assert.ExpectedError('Incorrect reference number.');
        DisableFeature();
    end;

    [Test]
    procedure ZeroReferenceRejected()
    var
        Check: Codeunit "Bank Nos Check FI";
    begin
        EnableFeature();
        asserterror Check.InvReferenceCheck('000000');
        Assert.ExpectedError('Reference number cannot contain only zeros.');
        DisableFeature();
    end;

    [Test]
    procedure CustomerAccountCannotBeTruncatedBeforeValidation()
    var
        CustomerBankAccount: Record "Customer Bank Account";
    begin
        EnableFeature();
        CustomerBankAccount."Country/Region Code" := 'FI';
        asserterror CustomerBankAccount.Validate("Bank Account No.", '159030-7761234567');
        Assert.ExpectedError('15');
        DisableFeature();
    end;

    [Test]
    procedure ReferenceLengthCheckedBeforeChecksum()
    var
        Journal: Record "Gen. Journal Line";
    begin
        EnableFeature();
        Journal."Bank Message Type" := Journal."Bank Message Type"::"Reference No";
        asserterror Journal.Validate("Payment Message", '123456789012345678901');
        Assert.ExpectedError('20');
        DisableFeature();
    end;

    [Test]
    procedure BankAccountRejectsMissingHyphen()
    var
        BankAccount: Record "Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original domestic bank-account validation rejects an account without a hyphen.
        Initialize();

        // [GIVEN] A real Finnish bank account "B".
        CreateLegacyBankAccount(BankAccount, 'FI');

        // [WHEN] The original malformed number is validated.
        asserterror BankAccount.Validate("Bank Account No.", '1234567890');

        // [THEN] The format branch, not the checksum branch, rejects it.
        VerifyLegacyBankFormatError();
    end;

    [Test]
    procedure ForeignBankAccountRejectsMalformedNumberOnFinnishCountryChange()
    var
        BankAccount: Record "Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original foreign bank number is accepted abroad and rejected when its country becomes FI.
        Initialize();

        // [GIVEN] Foreign bank account "B" accepts the original number without a hyphen.
        CreateLegacyBankAccount(BankAccount, 'GB');
        BankAccount.Validate("Bank Account No.", '1234567890');

        // [WHEN] Its country changes to Finland.
        asserterror BankAccount.Validate("Country/Region Code", 'FI');

        // [THEN] The replacement country trigger enforces the original domestic format.
        VerifyLegacyBankFormatError();
    end;

    [Test]
    procedure CustomerBankAccountRejectsMissingHyphen()
    var
        CustomerBankAccount: Record "Customer Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original customer-bank validation rejects an account without a hyphen.
        Initialize();

        // [GIVEN] A real Finnish customer bank account "B".
        CreateLegacyCustomerBankAccount(CustomerBankAccount, 'FI');

        // [WHEN] The original malformed number is validated.
        asserterror CustomerBankAccount.Validate("Bank Account No.", '1234567890');

        // [THEN] The customer-bank boundary rejects the format.
        VerifyLegacyBankFormatError();
    end;

    [Test]
    procedure ForeignCustomerBankRejectsMalformedNumberOnFinnishCountryChange()
    var
        CustomerBankAccount: Record "Customer Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A customer-bank number accepted abroad must satisfy Finnish format after a country change.
        Initialize();

        // [GIVEN] Foreign customer bank account "B" accepts the original malformed domestic number.
        CreateLegacyCustomerBankAccount(CustomerBankAccount, 'GB');
        CustomerBankAccount.Validate("Bank Account No.", '1234567890');

        // [WHEN] Its country changes to Finland.
        asserterror CustomerBankAccount.Validate("Country/Region Code", 'FI');

        // [THEN] Country validation rejects the original missing-hyphen format.
        VerifyLegacyBankFormatError();
    end;

    [Test]
    procedure VendorBankAccountRejectsMissingHyphen()
    var
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original vendor-bank validation rejects an account without a hyphen.
        Initialize();

        // [GIVEN] A real Finnish vendor bank account "B".
        CreateLegacyVendorBankAccount(VendorBankAccount, 'FI');

        // [WHEN] The original malformed number is validated.
        asserterror VendorBankAccount.Validate("Bank Account No.", '1234567890');

        // [THEN] The vendor-bank boundary rejects the format.
        VerifyLegacyBankFormatError();
    end;

    [Test]
    procedure ForeignVendorBankRejectsMalformedNumberOnFinnishCountryChange()
    var
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A vendor-bank number accepted abroad must satisfy Finnish format after a country change.
        Initialize();

        // [GIVEN] Foreign vendor bank account "B" accepts the original malformed domestic number.
        CreateLegacyVendorBankAccount(VendorBankAccount, 'GB');
        VendorBankAccount.Validate("Bank Account No.", '1234567890');

        // [WHEN] Its country changes to Finland.
        asserterror VendorBankAccount.Validate("Country/Region Code", 'FI');

        // [THEN] Country validation rejects the original missing-hyphen format.
        VerifyLegacyBankFormatError();
    end;

    [Test]
    procedure VendorBankAccountRejectsOriginalOverlengthNumber()
    var
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original 16-character domestic vendor account fails before number truncation or checksum.
        Initialize();

        // [GIVEN] A real Finnish vendor bank account "B".
        CreateLegacyVendorBankAccount(VendorBankAccount, 'FI');

        // [WHEN] The original overlength number is validated.
        asserterror VendorBankAccount.Validate("Bank Account No.", '1234567890123456');

        // [THEN] The full input reaches the vendor-bank length guard.
        Assert.ExpectedError(StrSubstNo(AccountTooLongErr, VendorBankAccount.FieldCaption("Bank Account No.")));
        Assert.ExpectedErrorCode('Dialog');
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure BankNumberCheckerRejectsOriginalMissingHyphen()
    var
        BankNosCheck: Codeunit "Bank Nos Check FI";
        BankAccountNo: Text[15];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original direct bank-number checker rejects its short missing-hyphen input.
        Initialize();

        // [GIVEN] The original malformed domestic number.
        BankAccountNo := '123';

        // [WHEN] The public checker is called directly.
        asserterror BankNosCheck.CheckBankAccount(BankAccountNo, '');

        // [THEN] It reports the original format error.
        Assert.ExpectedError(WrongBankFormatErr);
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    procedure EmptyBankNumberCannotBeConverted()
    var
        BankNosCheck: Codeunit "Bank Nos Check FI";
        BankAccountNo: Text[15];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original bank-number conversion rejects an empty account.
        Initialize();

        // [GIVEN] An empty bank account number.
        BankAccountNo := '';

        // [WHEN] The public converter is called.
        asserterror BankNosCheck.ConvertBankAcc(BankAccountNo, '');

        // [THEN] It requests the account number without inventing a conversion.
        Assert.ExpectedError(StrSubstNo(EmptyBankAccountErr, ''));
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    procedure FourPrefixBankNumberRetainsSevenDigitPrefixDuringConversion()
    var
        BankNosCheck: Codeunit "Bank Nos Check FI";
        BankAccountNo: Text[15];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original four-prefixed account is padded after its seven-digit prefix.
        Initialize();

        // [GIVEN] The original short account number.
        BankAccountNo := '4123456-12';

        // [WHEN] The public converter normalizes it.
        BankNosCheck.ConvertBankAcc(BankAccountNo, '');

        // [THEN] The original exact 14-digit result is preserved.
        Assert.AreEqual('41234560000012', BankAccountNo, 'The original seven-digit prefix conversion must be retained.');
    end;

    [Test]
    procedure OtherBankNumberRetainsSixDigitPrefixDuringConversion()
    var
        BankNosCheck: Codeunit "Bank Nos Check FI";
        BankAccountNo: Text[15];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original other-bank account is padded after its six-digit prefix.
        Initialize();

        // [GIVEN] The original bank account number.
        BankAccountNo := '212345-12';

        // [WHEN] The public converter normalizes it.
        BankNosCheck.ConvertBankAcc(BankAccountNo, '');

        // [THEN] The original exact 14-digit result is preserved.
        Assert.AreEqual('21234500000012', BankAccountNo, 'The original six-digit prefix conversion must be retained.');
    end;

    [Test]
    procedure SingleSpaceReferenceIsTooShort()
    var
        BankNosCheck: Codeunit "Bank Nos Check FI";
        PaymentReference: Text[70];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original reference validation rejects a single space, not just an empty input.
        Initialize();

        // [GIVEN] The original one-space payment reference.
        PaymentReference := ' ';

        // [WHEN] The public reference checker validates it.
        asserterror BankNosCheck.InvReferenceCheck(PaymentReference);

        // [THEN] The original minimum-length error is preserved.
        Assert.ExpectedError(ReferenceTooShortErr);
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    procedure ReferenceCheckerRejectsOriginalEmbeddedHyphen()
    var
        BankNosCheck: Codeunit "Bank Nos Check FI";
        PaymentReference: Text[70];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original reference validation rejects its nonnumeric embedded-hyphen input.
        Initialize();

        // [GIVEN] The original malformed reference.
        PaymentReference := '159030-776';

        // [WHEN] The public reference checker encounters its hyphen.
        asserterror BankNosCheck.InvReferenceCheck(PaymentReference);

        // [THEN] Numeric evaluation rejects that character.
        Assert.ExpectedError('-');
        Assert.ExpectedErrorCode('Evaluate');
    end;

    [Test]
    procedure OEMConversionPreservesOriginalCharacterMapping()
    var
        Payments: Codeunit "Ref. Payment Management FI";
        OEMString: Text[250];
        ANSIString: Text[250];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original characters 5 through 253 retain their original OEM-to-ANSI mapping.
        Initialize();

        // [GIVEN] The complete original character sweep.
        OEMString := CreateOriginalOEMString();

        // [WHEN] The public payment-management conversion is called.
        ANSIString := Payments.OEM2ANSI(OEMString);

        // [THEN] Every changed character agrees with the original independent mapping oracle.
        VerifyOriginalANSIMapping(OEMString, ANSIString);
    end;

    procedure AssertBankValidationCount(Expected: Integer)
    begin
        Assert.AreEqual(Expected, BankValidationCount, 'A country change must revalidate the account number exactly once.');
    end;

    local procedure Initialize()
    begin
        LibraryBanking.SetCompletedFeatureFixture();
    end;

#if not CLEAN30
    local procedure InitializeBeforeCutover()
    var
        FeatureManagementFacade: Codeunit "Feature Management Facade";
    begin
        Assert.IsFalse(FeatureManagementFacade.IsEnabled('BankingAndPaymentsFI'), 'Feature-off integration tests require an inactive installation, not a migrated company.');
        LibraryBanking.SetFeatureEnabled(false);
        BindSubscription(LibraryBanking);
    end;
#endif

    local procedure EnsureCountryExists(CountryCode: Code[10])
    var
        Country: Record "Country/Region";
    begin
        if Country.Get(CountryCode) then
            exit;
        Country.Code := CountryCode;
        Country.Insert();
    end;

    local procedure CreateOriginalOEMString() OEMString: Text[250]
    var
        OEMCharacter: Text[1];
        CharacterNo: Integer;
    begin
        for CharacterNo := 5 to 253 do begin
            OEMCharacter[1] := CharacterNo;
            OEMString += OEMCharacter;
        end;
    end;

    local procedure VerifyOriginalANSIMapping(OEMString: Text[250]; ANSIString: Text[250])
    var
        ExpectedANSIText: Text;
        Position: Integer;
        ExpectedPosition: Integer;
    begin
        Assert.AreEqual(StrLen(OEMString), StrLen(ANSIString), 'The original conversion must retain the input length.');
        ExpectedANSIText := ExpectedANSITxt;
        ExpectedPosition := 1;
        for Position := 1 to StrLen(ANSIString) do
            if OEMString[Position] <> ANSIString[Position] then begin
                Assert.AreEqual(ExpectedANSIText[ExpectedPosition], ANSIString[Position], 'A converted character must agree with the original ANSI oracle.');
                ExpectedPosition += 1;
            end;
        Assert.AreEqual(StrLen(ExpectedANSITxt), ExpectedPosition - 1, 'The complete original conversion oracle must be exercised.');
    end;

    local procedure CreateLegacyBankAccount(var BankAccount: Record "Bank Account"; CountryCode: Code[10])
    begin
        SaveLegacyBankSetup();
        EnsureCountryExists('FI');
        EnsureCountryExists(CountryCode);
        LibraryERM.CreateBankAccount(BankAccount);
        BankAccount."Bank Account No." := '';
        BankAccount.Validate("Country/Region Code", CountryCode);
        BankAccount.Modify(true);
    end;

    local procedure CreateLegacyCustomerBankAccount(var CustomerBankAccount: Record "Customer Bank Account"; CountryCode: Code[10])
    var
        Customer: Record Customer;
    begin
        SaveLegacyBankSetup();
        EnsureCountryExists('FI');
        EnsureCountryExists(CountryCode);
        LibrarySales.CreateCustomer(Customer);
        LibrarySales.CreateCustomerBankAccount(CustomerBankAccount, Customer."No.");
        CustomerBankAccount."Bank Account No." := '';
        CustomerBankAccount.Validate("Country/Region Code", CountryCode);
        CustomerBankAccount.Modify(true);
    end;

    local procedure CreateLegacyVendorBankAccount(var VendorBankAccount: Record "Vendor Bank Account"; CountryCode: Code[10])
    var
        Vendor: Record Vendor;
    begin
        SaveLegacyBankSetup();
        EnsureCountryExists('FI');
        EnsureCountryExists(CountryCode);
        LibraryPurchase.CreateVendor(Vendor);
        LibraryPurchase.CreateVendorBankAccount(VendorBankAccount, Vendor."No.");
        VendorBankAccount."Bank Account No." := '';
        VendorBankAccount.Validate("Country/Region Code", CountryCode);
        VendorBankAccount.Modify(true);
    end;

    local procedure SaveLegacyBankSetup()
    begin
        Clear(LibrarySetupStorage);
        LibrarySetupStorage.SaveSalesSetup();
        LibrarySetupStorage.SavePurchasesSetup();
        LibrarySetupStorage.SaveGeneralLedgerSetup();
    end;

    local procedure VerifyLegacyBankFormatError()
    begin
        Assert.ExpectedError(WrongBankFormatErr);
        Assert.ExpectedErrorCode('Dialog');
        LibrarySetupStorage.Restore();
    end;

    [EventSubscriber(ObjectType::Table, Database::"Bank Account", 'OnAfterValidateEvent', 'Bank Account No.', false, false)]
    local procedure CountBankValidation()
    begin
        BankValidationCount += 1;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Customer Bank Account", 'OnAfterValidateEvent', 'Bank Account No.', false, false)]
    local procedure CountCustomerBankValidation()
    begin
        BankValidationCount += 1;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Vendor Bank Account", 'OnAfterValidateEvent', 'Bank Account No.', false, false)]
    local procedure CountVendorBankValidation()
    begin
        BankValidationCount += 1;
    end;

    local procedure EnableFeature()
    begin
#if not CLEAN30
        LibraryBanking.SetFeatureEnabled(true);
        BindSubscription(LibraryBanking);
#endif
    end;

    local procedure DisableFeature()
    begin
#if not CLEAN30
        UnbindSubscription(LibraryBanking);
#endif
    end;
}
