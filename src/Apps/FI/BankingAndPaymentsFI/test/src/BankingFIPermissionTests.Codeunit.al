// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Payment;

using Microsoft.Bank.BankAccount;
using Microsoft.Bank.Reports;
using Microsoft.Bank.Setup;
using Microsoft.Foundation.Address;
using Microsoft.Foundation.Company;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;
using System.Reflection;
using System.TestLibraries.Security.AccessControl;

codeunit 148240 "Banking FI Permission Tests"
{
    Subtype = Test;
    TestPermissions = NonRestrictive;

    var
        Assert: Codeunit Assert;
        LibraryBanking: Codeunit "Library - Banking FI";
        LibraryERM: Codeunit "Library - ERM";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryFileMgtHandler: Codeunit "Library - File Mgt Handler";
        PermissionsMock: Codeunit "Permissions Mock";

    [Test]
    procedure LocalReadCanInspectButCannotWritePaymentHistory()
    var
        Payment: Record "Ref. Payment - Exported FI";
        Affiliated: Record "Ref. Payment - Exported FI";
        Unrelated: Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] LOCAL READ includes replacement payment history without granting processing write access.
        Initialize();

        // [GIVEN] Payment "P", its affiliate "A" and unrelated payment "U".
        CreatePayments(Payment, Affiliated, Unrelated);

        // [WHEN] The user has LOCAL READ rather than SUPER or LOCAL.
        PermissionsMock.Set('LOCAL READ');

        // [THEN] Retained payment history is readable, but processing cannot write its transfer state.
        VerifyReadOnlyPayment(Payment);
        VerifyReadOnlyPayment(Affiliated);
        VerifyReadOnlyPayment(Unrelated);
    end;

    [Test]
    procedure LocalCanTransferAffiliatedPaymentsWithoutSuper()
    var
        Payment: Record "Ref. Payment - Exported FI";
        Affiliated: Record "Ref. Payment - Exported FI";
        Unrelated: Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] LOCAL supplies the replacement processing rights without relying on SUPER.
        Initialize();

        // [GIVEN] Payment "P", its affiliate "A" and unrelated payment "U".
        CreatePayments(Payment, Affiliated, Unrelated);
        PermissionsMock.Set('LOCAL');

        // [WHEN] Production processing propagates the successful transfer to affiliates.
        Payment.MarkAffiliatedAsTransferred();

        // [THEN] Only the affiliated payment is marked transferred.
        VerifyTransferStates(Affiliated, Unrelated);
    end;

    [Test]
    procedure LocalReadCannotTransferAffiliatedPayments()
    var
        Payment: Record "Ref. Payment - Exported FI";
        Affiliated: Record "Ref. Payment - Exported FI";
        Unrelated: Record "Ref. Payment - Exported FI";
        PaymentCount: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] LOCAL READ cannot update affiliated payment "A" through payment "P".
        Initialize();

        // [GIVEN] Transferred payment "P", unsent affiliate "A" and unrelated payment "U".
        CreatePayments(Payment, Affiliated, Unrelated);
        Payment.Get(Payment."No.");
        Affiliated.Get(Affiliated."No.");
        Unrelated.Get(Unrelated."No.");
        PaymentCount := Payment.Count();
        Commit();
        PermissionsMock.Set('LOCAL READ');

        // [WHEN] The read-only user invokes the real affiliation update.
        asserterror Payment.MarkAffiliatedAsTransferred();

        // [THEN] The payment write is denied and all three stored payments remain unchanged.
        Assert.ExpectedError(Payment.TableCaption());
        Assert.ExpectedErrorCode('DB:ClientModifyDenied');
        VerifyUnchangedPayment(Payment);
        VerifyUnchangedPayment(Affiliated);
        VerifyUnchangedPayment(Unrelated);
        VerifyPaymentCount(PaymentCount);
    end;

    [Test]
    procedure LocalReadCannotCombineDomesticPayments()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        FirstPayment: Record "Ref. Payment - Exported FI";
        SecondPayment: Record "Ref. Payment - Exported FI";
        Payments: Codeunit "Ref. Payment Management FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] LOCAL READ cannot combine otherwise eligible domestic payments "P1" and "P2".
        Initialize();

        // [GIVEN] Bank "B" allows combination and has two eligible payments for vendor "V".
        PrepareProcessing();
        CreateExportSetup(BankAccount, Vendor, VendorBankAccount);
        CreateExportPayment(FirstPayment, BankAccount, VendorBankAccount);
        CreateExportPayment(SecondPayment, BankAccount, VendorBankAccount);
        Commit();
        SetReadOnlyProcessingPermissions();

        // [WHEN] The read-only user invokes production domestic combination.
        asserterror Payments.CombineVendPmt(0);

        // [THEN] No combined row or source affiliation can be written.
        Assert.ExpectedError(FirstPayment.TableCaption());
        Assert.ExpectedErrorCode('DB:ClientModifyDenied');
        VerifyUnchangedPayment(FirstPayment);
        VerifyUnchangedPayment(SecondPayment);
        VerifyPaymentCount(2);
        RestoreProcessingSetup();
    end;

    [Test]
    procedure LocalReadCannotExportDomesticPayments()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        Payment: Record "Ref. Payment - Exported FI";
        ExportPayment: Report "Export Ref. Payment -  LMP FI";
        FileName: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] LOCAL READ cannot deliver an LMP file or mark eligible payment "P" as sent.
        Initialize();

        // [GIVEN] Eligible domestic payment "P" and a download interceptor, not a hidden file dialog.
        PrepareProcessing();
        CreateExportSetup(BankAccount, Vendor, VendorBankAccount);
        CreateExportPayment(Payment, BankAccount, VendorBankAccount);
        BankAccount.SetRecFilter();
        ExportPayment.SetTableView(BankAccount);
        ExportPayment.InitializeRequest(false);
        BindSubscription(LibraryFileMgtHandler);
        Commit();
        SetReadOnlyProcessingPermissions();

        // [WHEN] The read-only user runs the real LMP report.
        asserterror ExportPayment.RunModal();

        // [THEN] The payment write is denied before delivery, with no transfer or history changes.
        Assert.ExpectedError(Payment.TableCaption());
        Assert.ExpectedErrorCode('DB:ClientModifyDenied');
        FileName := ExportPayment.GetFileName();
        Clear(ExportPayment);
        VerifyDeniedExport(Payment, FileName);
    end;

    [Test]
    procedure LocalReadCannotExportForeignPayments()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        Payment: Record "Ref. Payment - Exported FI";
        ExportPayment: Report "Export Ref. Payment -  LUM FI";
        FileName: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] LOCAL READ cannot deliver a LUM file or mark eligible foreign payment "P" as sent.
        Initialize();

        // [GIVEN] Eligible foreign payment "P" with transaction dates and a download interceptor.
        PrepareProcessing();
        CreateExportSetup(BankAccount, Vendor, VendorBankAccount);
        SetForeignExportSetup(BankAccount, Vendor, VendorBankAccount);
        CreateExportPayment(Payment, BankAccount, VendorBankAccount);
        BankAccount.SetRecFilter();
        ExportPayment.SetTableView(BankAccount);
        ExportPayment.InitializeRequest(false);
        BindSubscription(LibraryFileMgtHandler);
        Commit();
        SetReadOnlyProcessingPermissions();

        // [WHEN] The read-only user runs the real LUM report.
        asserterror ExportPayment.RunModal();

        // [THEN] The payment write is denied before delivery, without changing its audit or transfer state.
        Assert.ExpectedError(Payment.TableCaption());
        Assert.ExpectedErrorCode('DB:ClientModifyDenied');
        FileName := ExportPayment.GetFileName();
        Clear(ExportPayment);
        VerifyDeniedExport(Payment, FileName);
    end;

    local procedure Initialize()
    begin
        if not PermissionsMock.IsStarted() then
            PermissionsMock.Start();
        PermissionsMock.ClearAssignments();
    end;

    local procedure PrepareProcessing()
    var
        Payment: Record "Ref. Payment - Exported FI";
    begin
        Clear(LibrarySetupStorage);
        LibrarySetupStorage.SavePurchasesSetup();
        LibrarySetupStorage.SaveCompanyInformation();
        LibraryBanking.SetCompletedFeatureFixture();
        Payment.DeleteAll(true);
        Clear(LibraryFileMgtHandler);
        LibraryFileMgtHandler.SetDownloadSubscriberActivated(true);
        LibraryFileMgtHandler.SetSaveFileActivated(true);
    end;

    local procedure SetReadOnlyProcessingPermissions()
    var
        Payment: Record "Ref. Payment - Exported FI";
    begin
        // Standard reads let processing reach the banking write instead of failing on unrelated setup.
        PermissionsMock.Set('LOCAL READ');
        PermissionsMock.Assign('D365 READ');
        Assert.IsFalse(Payment.WritePermission(), 'Standard read access must not grant payment processing writes.');
    end;

    local procedure RestoreProcessingSetup()
    begin
        PermissionsMock.ClearAssignments();
        LibrarySetupStorage.Restore();
    end;

    local procedure CreateExportSetup(var BankAccount: Record "Bank Account"; var Vendor: Record Vendor; var VendorBankAccount: Record "Vendor Bank Account")
    var
        ReferenceFileSetup: Record "Reference File Setup FI";
        PurchasesSetup: Record "Purchases & Payables Setup";
        CompanyInformation: Record "Company Information";
    begin
        LibraryERM.CreateBankAccount(BankAccount);
        BankAccount."Country/Region Code" := '';
        BankAccount."Bank Account No." := '2229018-7205';
        BankAccount.Modify(true);
        ReferenceFileSetup."No." := BankAccount."No.";
        ReferenceFileSetup."Allow Comb. Domestic Pmts." := true;
        ReferenceFileSetup."Due Date Handling" := ReferenceFileSetup."Due Date Handling"::Transaction;
        ReferenceFileSetup.Insert(true);
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate("Currency Code", '');
        Vendor.Modify(true);
        LibraryPurchase.CreateVendorBankAccount(VendorBankAccount, Vendor."No.");
        VendorBankAccount."Country/Region Code" := '';
        VendorBankAccount."Bank Account No." := '2229018-7206';
        VendorBankAccount."SEPA Payment Enabled" := false;
        VendorBankAccount.Modify(true);
        PurchasesSetup.Get();
        PurchasesSetup."Payment Batch Nos." := LibraryERM.CreateNoSeriesCode();
        PurchasesSetup.Modify(true);
        CompanyInformation.Get();
        CompanyInformation."Business Identity Code" := '1234567-1';
        CompanyInformation.Modify(true);
    end;

    local procedure SetForeignExportSetup(BankAccount: Record "Bank Account"; var Vendor: Record Vendor; var VendorBankAccount: Record "Vendor Bank Account")
    var
        CompanyInformation: Record "Company Information";
        CountryRegion: Record "Country/Region";
        ReferenceFileSetup: Record "Reference File Setup FI";
        CountryCode: Code[2];
    begin
        CompanyInformation.Get();
        CountryCode := 'GB';
        if CompanyInformation."Country/Region Code" = CountryCode then
            CountryCode := 'DE';
        if not CountryRegion.Get(CountryCode) then begin
            CountryRegion.Code := CountryCode;
            CountryRegion.Insert(true);
        end;
        Vendor.Validate("Country/Region Code", CountryCode);
        Vendor.Modify(true);
        VendorBankAccount.Validate("Country/Region Code", CountryCode);
        if CountryCode = 'GB' then
            VendorBankAccount.Validate(IBAN, 'GB82WEST12345698765432')
        else
            VendorBankAccount.Validate(IBAN, 'DE89370400440532013000');
        VendorBankAccount.Modify(true);
        EnsureForeignPaymentType('A', 0);
        EnsureForeignPaymentType('B', 1);
        ReferenceFileSetup.Get(BankAccount."No.");
        ReferenceFileSetup.Validate("Default Payment Method", 'A');
        ReferenceFileSetup.Validate("Default Service Fee Code", 'B');
        ReferenceFileSetup.Modify(true);
    end;

    local procedure EnsureForeignPaymentType(PaymentCode: Code[1]; CodeType: Option "Payment Method","Service Fee")
    var
        ForeignPaymentType: Record "Foreign Payment Types FI";
    begin
        if ForeignPaymentType.Get(PaymentCode, CodeType) then
            exit;
        ForeignPaymentType.Code := PaymentCode;
        ForeignPaymentType."Code Type" := CodeType;
        ForeignPaymentType.Insert(true);
    end;

    local procedure CreateExportPayment(var Payment: Record "Ref. Payment - Exported FI"; BankAccount: Record "Bank Account"; VendorBankAccount: Record "Vendor Bank Account")
    begin
        Payment.Init();
        Payment."No." := Payment.GetLastLineNo() + 1;
        Payment.Validate("Vendor No.", VendorBankAccount."Vendor No.");
        Payment.Validate("Payment Account", BankAccount."No.");
        Payment.Validate("Vendor Account", VendorBankAccount.Code);
        Payment.Validate("Payment Date", WorkDate());
        Payment."Document Type" := Payment."Document Type"::Invoice;
        Payment.Validate(Amount, 1000);
        Payment.Validate("Message Type", Payment."Message Type"::Message);
        Payment."Invoice Message" := 'Permission regression invoice';
        Payment.Insert(true);
        Payment.Get(Payment."No.");
    end;

    local procedure CreatePayments(var Payment: Record "Ref. Payment - Exported FI"; var Affiliated: Record "Ref. Payment - Exported FI"; var Unrelated: Record "Ref. Payment - Exported FI")
    var
        NextNo: Integer;
    begin
        Payment.LockTable();
        NextNo := 1;
        if Payment.FindLast() then
            NextNo := Payment."No." + 1;
        Payment.Init();
        Payment."No." := NextNo;
        Payment."Affiliated to Line" := Payment."No.";
        Payment.Transferred := true;
        Payment.Insert();

        Affiliated."No." := Payment."No." + 1;
        Affiliated."Affiliated to Line" := Payment."No.";
        Affiliated.Insert();

        Unrelated."No." := Affiliated."No." + 1;
        Unrelated.Insert();
    end;

    local procedure VerifyReadOnlyPayment(Payment: Record "Ref. Payment - Exported FI")
    begin
        Payment.Get(Payment."No.");
        Assert.IsTrue(Payment.ReadPermission(), 'LOCAL READ must retain access to replacement payment history.');
        Assert.IsFalse(Payment.WritePermission(), 'LOCAL READ must not acquire the write permissions needed for payment processing.');
    end;

    local procedure VerifyTransferStates(Affiliated: Record "Ref. Payment - Exported FI"; Unrelated: Record "Ref. Payment - Exported FI")
    begin
        Affiliated.Get(Affiliated."No.");
        Assert.IsTrue(Affiliated.Transferred, 'LOCAL must allow the production affiliation update without SUPER.');
        Unrelated.Get(Unrelated."No.");
        Assert.IsFalse(Unrelated.Transferred, 'The affiliation update must not transfer unrelated payments.');
    end;

    local procedure VerifyUnchangedPayment(ExpectedPayment: Record "Ref. Payment - Exported FI")
    var
        Payment: Record "Ref. Payment - Exported FI";
        TempIgnoredField: Record "Field" temporary;
        ExpectedRecord: RecordRef;
        ActualRecord: RecordRef;
    begin
        Payment.Get(ExpectedPayment."No.");
        ExpectedRecord.GetTable(ExpectedPayment);
        ActualRecord.GetTable(Payment);
        Assert.RecordsAreEqualExceptCertainFields(
            ExpectedRecord, ActualRecord, TempIgnoredField,
            'Denied processing must preserve every stored payment field, including identity and audit values.');
    end;

    local procedure VerifyPaymentCount(ExpectedCount: Integer)
    var
        Payment: Record "Ref. Payment - Exported FI";
    begin
        Assert.AreEqual(ExpectedCount, Payment.Count(), 'Denied processing must not insert or remove payment rows.');
    end;

    local procedure VerifyDeniedExport(Payment: Record "Ref. Payment - Exported FI"; FileName: Text)
    var
        DownloadFileName: Text;
    begin
        UnbindSubscription(LibraryFileMgtHandler);
        DownloadFileName := LibraryFileMgtHandler.GetServerTempFileName();
        if FileName <> '' then
            if Exists(FileName) then
                Erase(FileName);
        if DownloadFileName <> '' then
            if Exists(DownloadFileName) then
                Erase(DownloadFileName);
        Assert.AreEqual('', DownloadFileName, 'A read-only user must not receive a payment file.');
        VerifyUnchangedPayment(Payment);
        VerifyPaymentCount(1);
        RestoreProcessingSetup();
    end;
}
