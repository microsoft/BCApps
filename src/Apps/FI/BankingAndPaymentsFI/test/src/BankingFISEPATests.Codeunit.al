// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Payment;

using Microsoft.Bank.BankAccount;
using Microsoft.Bank.DirectDebit;
using Microsoft.Bank.Setup;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Foundation.Address;
using Microsoft.Foundation.Company;
using Microsoft.Foundation.NoSeries;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;
using System.Utilities;

codeunit 148234 "Banking FI SEPA Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        CapturedXml: Text;
        Assert: Codeunit Assert;
        LibraryBanking: Codeunit "Library - Banking FI";
        LibraryERM: Codeunit "Library - ERM";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryXPathXMLReader: Codeunit "Library - XPath XML Reader";
        Subscribers: Codeunit "Banking FI SEPA Tests";
        CapturedDownloadCount: Integer;
        NothingToSendErr: Label 'There is nothing to send.';

    [Test]
    procedure Legacy02RequiresSEPABeneficiaryIBAN()
    var
        Payment: Record "Ref. Payment - Exported FI";
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The .02 exporter rejects SEPA beneficiary "V" without an IBAN even with a bank account number.
        Initialize();

        // [GIVEN] Payment "P" has beneficiary "V" with a bank account number but no IBAN.
        RemoveBeneficiaryIBAN(Payment, VendorBankAccount);
        Commit();

        // [WHEN] The production .02 report attempts to export "P".
        asserterror RunGroupingExport(Report::"Export SEPA Payment File FI");

        // [THEN] The beneficiary IBAN is required and "P" remains unchanged without a download.
        VerifyFieldValidationFailure(Payment, VendorBankAccount.TableCaption(), VendorBankAccount.FieldCaption(IBAN), 1);
        UnbindSubscription(Subscribers);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure Current09RequiresSEPABeneficiaryIBAN()
    var
        Payment: Record "Ref. Payment - Exported FI";
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The .09 exporter rejects SEPA beneficiary "V" without an IBAN even with a bank account number.
        Initialize();

        // [GIVEN] Payment "P" has beneficiary "V" with a bank account number but no IBAN.
        RemoveBeneficiaryIBAN(Payment, VendorBankAccount);
        Commit();

        // [WHEN] The production .09 report attempts to export "P".
        asserterror RunGroupingExport(Report::"SEPA CT pain.001.001.09 FI");

        // [THEN] The beneficiary IBAN is required and "P" remains unchanged without a download.
        VerifyFieldValidationFailure(Payment, VendorBankAccount.TableCaption(), VendorBankAccount.FieldCaption(IBAN), 1);
        UnbindSubscription(Subscribers);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure Legacy02RequiresNonSEPABeneficiaryAccount()
    var
        Payment: Record "Ref. Payment - Exported FI";
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The .02 exporter rejects non-SEPA beneficiary "V" without either account identifier.
        Initialize();

        // [GIVEN] Payment "P" has non-SEPA beneficiary "V" with neither IBAN nor bank account number.
        ConfigureNonSEPABeneficiary(Payment, VendorBankAccount);
        VendorBankAccount."Bank Account No." := '';
        VendorBankAccount.Modify();
        Commit();

        // [WHEN] The production .02 report attempts to export "P".
        asserterror RunGroupingExport(Report::"Export SEPA Payment File FI");

        // [THEN] The beneficiary account is required and "P" remains unchanged without a download.
        VerifyFieldValidationFailure(Payment, VendorBankAccount.TableCaption(), VendorBankAccount.FieldCaption("Bank Account No."), 1);
        UnbindSubscription(Subscribers);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure Current09RequiresNonSEPABeneficiaryAccount()
    var
        Payment: Record "Ref. Payment - Exported FI";
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The .09 exporter rejects non-SEPA beneficiary "V" without either account identifier.
        Initialize();

        // [GIVEN] Payment "P" has non-SEPA beneficiary "V" with neither IBAN nor bank account number.
        ConfigureNonSEPABeneficiary(Payment, VendorBankAccount);
        VendorBankAccount."Bank Account No." := '';
        VendorBankAccount.Modify();
        Commit();

        // [WHEN] The production .09 report attempts to export "P".
        asserterror RunGroupingExport(Report::"SEPA CT pain.001.001.09 FI");

        // [THEN] The beneficiary account is required and "P" remains unchanged without a download.
        VerifyFieldValidationFailure(Payment, VendorBankAccount.TableCaption(), VendorBankAccount.FieldCaption("Bank Account No."), 1);
        UnbindSubscription(Subscribers);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure Legacy02ExportsNonSEPABeneficiaryAccountNumber()
    var
        Payment: Record "Ref. Payment - Exported FI";
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The .02 exporter retains non-SEPA beneficiary "V" bank account number when no IBAN is supplied.
        Initialize();

        // [GIVEN] Payment "P" has non-SEPA beneficiary "V" with a bank account number and no IBAN.
        ConfigureNonSEPABeneficiary(Payment, VendorBankAccount);

        // [WHEN] The production .02 report exports "P".
        RunGroupingExport(Report::"Export SEPA Payment File FI");

        // [THEN] The creditor account contains the bank account number, not an empty or debtor IBAN.
        VerifyBeneficiaryAccount(
            Payment, VendorBankAccount."Bank Account No.",
            'urn:iso:std:iso:20022:tech:xsd:pain.001.001.02', 'BBAN');
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure Current09ExportsNonSEPABeneficiaryAccountNumber()
    var
        Payment: Record "Ref. Payment - Exported FI";
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The .09 exporter retains non-SEPA beneficiary "V" bank account number when no IBAN is supplied.
        Initialize();

        // [GIVEN] Payment "P" has non-SEPA beneficiary "V" with a bank account number and no IBAN.
        ConfigureNonSEPABeneficiary(Payment, VendorBankAccount);

        // [WHEN] The production .09 report exports "P".
        RunGroupingExport(Report::"SEPA CT pain.001.001.09 FI");

        // [THEN] The creditor account contains the bank account number, not an empty or debtor IBAN.
        VerifyBeneficiaryAccount(
            Payment, VendorBankAccount."Bank Account No.",
            'urn:iso:std:iso:20022:tech:xsd:pain.001.001.09', 'Othr/ns:Id');
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure Legacy02RejectsInvalidSecondPaymentWithoutTransfer()
    var
        FirstPayment: Record "Ref. Payment - Exported FI";
        SecondPayment: Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] An invalid second payment "P2" blocks the entire .02 export, including valid payment "P1".
        Initialize();

        // [GIVEN] Valid payment "P1" precedes payment "P2" without a document number.
        CreateInvalidSecondPayment(FirstPayment, SecondPayment);
        Commit();

        // [WHEN] The production .02 report attempts to export both payments.
        asserterror RunGroupingExport(Report::"Export SEPA Payment File FI");

        // [THEN] Neither payment changes and no file is offered for download.
        VerifyFieldValidationFailure(FirstPayment, SecondPayment.TableCaption(), SecondPayment.FieldCaption("Document No."), 2);
        VerifyUnchangedPayment(SecondPayment);
        UnbindSubscription(Subscribers);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure Current09RejectsInvalidSecondPaymentWithoutTransfer()
    var
        FirstPayment: Record "Ref. Payment - Exported FI";
        SecondPayment: Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] An invalid second payment "P2" blocks the entire .09 export, including valid payment "P1".
        Initialize();

        // [GIVEN] Valid payment "P1" precedes payment "P2" without a document number.
        CreateInvalidSecondPayment(FirstPayment, SecondPayment);
        Commit();

        // [WHEN] The production .09 report attempts to export both payments.
        asserterror RunGroupingExport(Report::"SEPA CT pain.001.001.09 FI");

        // [THEN] Neither payment changes and no file is offered for download.
        VerifyFieldValidationFailure(FirstPayment, SecondPayment.TableCaption(), SecondPayment.FieldCaption("Document No."), 2);
        VerifyUnchangedPayment(SecondPayment);
        UnbindSubscription(Subscribers);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure Legacy02RepeatExportDoesNotResendTransferredPayment()
    var
        Payment: Record "Ref. Payment - Exported FI";
        ExcludedPayment: Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Repeating the .02 export cannot resend transferred payment "P" or select non-SEPA payment "X".
        Initialize();

        // [GIVEN] Payment "P" was exported and non-SEPA payment "X" remains unsent.
        CreateExcludedPayment(ExcludedPayment);
        RunGroupingExport(Report::"Export SEPA Payment File FI");
        VerifyAndCaptureTransferredPayment(Payment);
        Clear(Subscribers);
        Commit();

        // [WHEN] The production .02 report is run again.
        asserterror RunGroupingExport(Report::"Export SEPA Payment File FI");

        // [THEN] Nothing is sent and the original transfer details and excluded row are preserved.
        VerifyRepeatExportRejected(Payment, ExcludedPayment);
        UnbindSubscription(Subscribers);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure Current09RepeatExportDoesNotResendTransferredPayment()
    var
        Payment: Record "Ref. Payment - Exported FI";
        ExcludedPayment: Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Repeating the .09 export cannot resend transferred payment "P" or select non-SEPA payment "X".
        Initialize();

        // [GIVEN] Payment "P" was exported and non-SEPA payment "X" remains unsent.
        CreateExcludedPayment(ExcludedPayment);
        RunGroupingExport(Report::"SEPA CT pain.001.001.09 FI");
        VerifyAndCaptureTransferredPayment(Payment);
        Clear(Subscribers);
        Commit();

        // [WHEN] The production .09 report is run again.
        asserterror RunGroupingExport(Report::"SEPA CT pain.001.001.09 FI");

        // [THEN] Nothing is sent and the original transfer details and excluded row are preserved.
        VerifyRepeatExportRejected(Payment, ExcludedPayment);
        UnbindSubscription(Subscribers);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure Legacy02GroupsSameDateAndSkipsIneligiblePayments()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The .02 exporter groups equal payment dates without re-exporting or applying excluded rows.
        Initialize();

        // [GIVEN] Two eligible payments for the same date and three ineligible payments.
        CreateGroupingPayments(WorkDate());

        // [WHEN] The production .02 report exports the payments.
        RunGroupingExport(Report::"Export SEPA Payment File FI");

        // [THEN] One payment group contains only the two eligible transfers.
        VerifyGroupingAndTransferStates('urn:iso:std:iso:20022:tech:xsd:pain.001.001.02', 1);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure Current09GroupsSameDateAndSkipsIneligiblePayments()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The .09 exporter groups equal payment dates without re-exporting or applying excluded rows.
        Initialize();

        // [GIVEN] Two eligible payments for the same date and three ineligible payments.
        CreateGroupingPayments(WorkDate());

        // [WHEN] The production .09 report exports the payments.
        RunGroupingExport(Report::"SEPA CT pain.001.001.09 FI");

        // [THEN] One payment group contains only the two eligible transfers.
        VerifyGroupingAndTransferStates('urn:iso:std:iso:20022:tech:xsd:pain.001.001.09', 1);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure Legacy02SeparatesDifferentPaymentDates()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Different scheduled dates must remain separate in the .02 bank file.
        Initialize();

        // [GIVEN] Two eligible payments with different dates and three ineligible payments.
        CreateGroupingPayments(WorkDate() + 1);

        // [WHEN] The production .02 report exports the payments.
        RunGroupingExport(Report::"Export SEPA Payment File FI");

        // [THEN] Each scheduled date has its own payment group.
        VerifyGroupingAndTransferStates('urn:iso:std:iso:20022:tech:xsd:pain.001.001.02', 2);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure Current09SeparatesDifferentPaymentDates()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Different scheduled dates must remain separate in the .09 bank file.
        Initialize();

        // [GIVEN] Two eligible payments with different dates and three ineligible payments.
        CreateGroupingPayments(WorkDate() + 1);

        // [WHEN] The production .09 report exports the payments.
        RunGroupingExport(Report::"SEPA CT pain.001.001.09 FI");

        // [THEN] Each scheduled date has its own payment group.
        VerifyGroupingAndTransferStates('urn:iso:std:iso:20022:tech:xsd:pain.001.001.09', 2);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure InitializedBankFormatsIncludeReplacement02Exporter()
    var
        ExportSetup: Record "Bank Export/Import Setup";
        CurrentExportSetup: Record "Bank Export/Import Setup";
        BeforeCurrentExportSetup: Record "Bank Export/Import Setup";
        Events: Codeunit "Banking Payments Events FI";
    begin
        EnableFeature();
        if ExportSetup.Get('SEPACT V02') then
            ExportSetup.Delete();
        if not CurrentExportSetup.Get('SEPACTPAIN00100109') then begin
            CurrentExportSetup.Init();
            CurrentExportSetup.Code := 'SEPACTPAIN00100109';
            CurrentExportSetup.Direction := CurrentExportSetup.Direction::Export;
            CurrentExportSetup."Processing Codeunit ID" := Codeunit::"SEPA CT-Export File";
            CurrentExportSetup."Processing XMLport ID" := XmlPort::"SEPA CT pain.001.001.09";
            CurrentExportSetup."Check Export Codeunit" := Codeunit::"SEPA CT-Check Line";
            CurrentExportSetup.Insert();
        end;
        BeforeCurrentExportSetup := CurrentExportSetup;

        Events.InitializeBankExportImportSetup();

        ExportSetup.Get('SEPACT V02');
        Assert.AreEqual(Codeunit::"Export SEPA Payment File FI", ExportSetup."Processing Codeunit ID", 'The existing .02 format must use the relocated .02 exporter, not W1 .03 or .09.');
        Assert.AreEqual(ExportSetup.Direction::Export, ExportSetup.Direction, 'The initialized format must remain an export.');
        Assert.AreEqual(0, ExportSetup."Processing XMLport ID", 'The .02 exporter must retain its report-based processing.');
        Assert.AreEqual(0, ExportSetup."Check Export Codeunit", 'Initialization must retain the existing .02 validation setup.');
        Assert.IsFalse(ExportSetup."Preserve Non-Latin Characters", 'Initialization must retain the existing .02 character setting.');
        CurrentExportSetup.Get(BeforeCurrentExportSetup.Code);
        Assert.AreEqual(BeforeCurrentExportSetup."Processing Codeunit ID", CurrentExportSetup."Processing Codeunit ID", 'The independent .09 format must not be redirected to the FI exporter.');
        Assert.AreEqual(BeforeCurrentExportSetup."Processing XMLport ID", CurrentExportSetup."Processing XMLport ID", 'The independent .09 XMLport must remain unchanged.');
        Assert.AreEqual(BeforeCurrentExportSetup."Check Export Codeunit", CurrentExportSetup."Check Export Codeunit", 'The independent .09 check codeunit must remain unchanged.');
        Assert.AreEqual(BeforeCurrentExportSetup.SystemModifiedAt, CurrentExportSetup.SystemModifiedAt, 'Initializing .02 must not write the existing .09 setup.');
        DisableFeature();
    end;

    [Test]
    procedure RepeatedBankFormatInitializationPreservesUserConfiguration()
    var
        ExportSetup: Record "Bank Export/Import Setup";
        Events: Codeunit "Banking Payments Events FI";
        OriginalSystemId: Guid;
        OriginalModifiedAt: DateTime;
    begin
        EnableFeature();
        if not ExportSetup.Get('SEPACT V02') then begin
            ExportSetup.Code := 'SEPACT V02';
            ExportSetup.Insert();
        end;
        ExportSetup.Name := 'Configured export';
        ExportSetup."Processing Codeunit ID" := Codeunit::"SEPA CT pain.001.001.09 FI";
        ExportSetup."Preserve Non-Latin Characters" := true;
        ExportSetup.Modify();
        OriginalSystemId := ExportSetup.SystemId;
        OriginalModifiedAt := ExportSetup.SystemModifiedAt;

        Events.InitializeBankExportImportSetup();
        Events.InitializeBankExportImportSetup();

        ExportSetup.Get('SEPACT V02');
        Assert.AreEqual('Configured export', ExportSetup.Name, 'Initialization must not reset a configured format.');
        Assert.AreEqual(Codeunit::"SEPA CT pain.001.001.09 FI", ExportSetup."Processing Codeunit ID", 'Initialization must not replace the user-selected exporter.');
        Assert.IsTrue(ExportSetup."Preserve Non-Latin Characters", 'Initialization must retain user-selected character handling.');
        Assert.AreEqual(OriginalSystemId, ExportSetup.SystemId, 'Initialization must not recreate configured setup.');
        Assert.AreEqual(OriginalModifiedAt, ExportSetup.SystemModifiedAt, 'Repeated initialization must not stamp configured setup.');
        DisableFeature();
    end;

#if not CLEAN30
    [Test]
    procedure DisabledFeatureDoesNotInitializeReplacementBankFormat()
    var
        ExportSetup: Record "Bank Export/Import Setup";
        Events: Codeunit "Banking Payments Events FI";
    begin
        LibraryBanking.SetFeatureEnabled(false);
        BindSubscription(LibraryBanking);
        if ExportSetup.Get('SEPACT V02') then
            ExportSetup.Delete();

        Events.InitializeBankExportImportSetup();

        Assert.IsFalse(ExportSetup.Get('SEPACT V02'), 'The inactive extension must leave bank-format initialization to BaseApp.');
        UnbindSubscription(LibraryBanking);
    end;
#endif

    [Test]
    procedure Legacy02FormatRetainsNamespaceAndUtf8Text()
    var
        Xml: Text;
    begin
        EnableFeature();
        CreateExportFixture();
        BindSubscription(Subscribers);
        Report.Run(Report::"Export SEPA Payment File FI", false, false);
        Xml := Subscribers.GetCapturedXml();
        Assert.IsTrue(Xml.Contains('urn:iso:std:iso:20022:tech:xsd:pain.001.001.02'), 'The legacy .02 format must not become W1 .03.');
        VerifyPayload(Xml);
        UnbindSubscription(Subscribers);
        DisableFeature();
    end;

    [Test]
    procedure Current09FormatRetainsNamespaceAndUtf8Text()
    var
        Xml: Text;
    begin
        EnableFeature();
        CreateExportFixture();
        BindSubscription(Subscribers);
        Report.Run(Report::"SEPA CT pain.001.001.09 FI", false, false);
        Xml := Subscribers.GetCapturedXml();
        Assert.IsTrue(Xml.Contains('urn:iso:std:iso:20022:tech:xsd:pain.001.001.09'), 'The current Finnish format must remain .09.');
        VerifyPayload(Xml);
        UnbindSubscription(Subscribers);
        DisableFeature();
    end;

    [Test]
    procedure StandardSEPASourceUsesReplacementPayments()
    var
        TempJournal: Record "Gen. Journal Line" temporary;
    begin
        EnableFeature();
        CreateExportFixture();
        TempJournal.SetRange("Journal Template Name", 'FI-NONE');
        Codeunit.Run(Codeunit::"SEPA CT-Prepare Source", TempJournal);
        TempJournal.Reset();
        TempJournal.Get('', '', 1);
        Assert.AreEqual('FI-SEPA-TEST', TempJournal."Account No.", 'The replacement exported payment must supply the vendor.');
        Assert.AreEqual('268745', TempJournal."Payment Message", 'The replacement remittance message must reach the temporary journal.');
        Assert.AreEqual(WorkDate(), TempJournal."Planned Payment Date", 'The payment date must survive temporary-source preparation.');
        DisableFeature();
    end;

    local procedure Initialize()
    begin
        Clear(LibrarySetupStorage);
        LibrarySetupStorage.SaveCompanyInformation();
        LibrarySetupStorage.SaveGeneralLedgerSetup();
        LibrarySetupStorage.SavePurchasesSetup();
        Clear(Subscribers);
        LibraryBanking.SetCompletedFeatureFixture();
        CreateExportFixture();
    end;

    procedure GetCapturedXml(): Text
    begin
        exit(CapturedXml);
    end;

    procedure GetCapturedDownloadCount(): Integer
    begin
        exit(CapturedDownloadCount);
    end;

    local procedure RemoveBeneficiaryIBAN(var Payment: Record "Ref. Payment - Exported FI"; var VendorBankAccount: Record "Vendor Bank Account")
    begin
        Payment.Get(1);
        VendorBankAccount.Get(Payment."Vendor No.", Payment."Vendor Account");
        VendorBankAccount.IBAN := '';
        VendorBankAccount."Bank Account No." := '2229018-7206';
        VendorBankAccount.Modify();
    end;

    local procedure ConfigureNonSEPABeneficiary(var Payment: Record "Ref. Payment - Exported FI"; var VendorBankAccount: Record "Vendor Bank Account")
    var
        CountryRegion: Record "Country/Region";
    begin
        RemoveBeneficiaryIBAN(Payment, VendorBankAccount);
        LibraryERM.CreateCountryRegion(CountryRegion);
        CountryRegion."SEPA Payments Allowed" := false;
        CountryRegion.Modify(true);
        VendorBankAccount."Country/Region Code" := CountryRegion.Code;
        VendorBankAccount."Bank Account No." := '1234567890';
        VendorBankAccount.Modify();
    end;

    local procedure CreateInvalidSecondPayment(var FirstPayment: Record "Ref. Payment - Exported FI"; var SecondPayment: Record "Ref. Payment - Exported FI")
    begin
        FirstPayment.Get(1);
        SecondPayment := FirstPayment;
        SecondPayment."No." := 2;
        SecondPayment."Payment Date" := FirstPayment."Payment Date" + 1;
        SecondPayment."Document No." := '';
        SecondPayment.Insert();
        SecondPayment.Get(SecondPayment."No.");
    end;

    local procedure CreateExcludedPayment(var Payment: Record "Ref. Payment - Exported FI")
    begin
        Payment.Get(1);
        Payment."No." := 2;
        Payment."Document No." := 'NON-SEPA';
        Payment."SEPA Payment" := false;
        Payment.Insert();
        Payment.Get(Payment."No.");
    end;

    local procedure VerifyAndCaptureTransferredPayment(var Payment: Record "Ref. Payment - Exported FI")
    begin
        Payment.Get(1);
        Assert.IsTrue(Payment.Transferred, 'The fixture must exercise a payment exported by the production report.');
        Assert.AreNotEqual('', Payment."Batch Code", 'The first export must assign a real batch identity.');
        Assert.AreEqual(1, Subscribers.GetCapturedDownloadCount(), 'The first export must produce exactly one file.');
    end;

    local procedure VerifyFieldValidationFailure(OriginalPayment: Record "Ref. Payment - Exported FI"; ExpectedTableCaption: Text; ExpectedFieldCaption: Text; ExpectedPaymentCount: Integer)
    var
        Payment: Record "Ref. Payment - Exported FI";
    begin
        Assert.ExpectedError(ExpectedTableCaption);
        Assert.ExpectedError(ExpectedFieldCaption);
        Assert.ExpectedErrorCode('TestField');
        VerifyNoDownload();
        VerifyUnchangedPayment(OriginalPayment);
        Assert.AreEqual(ExpectedPaymentCount, Payment.Count(), 'A rejected export must not add or delete payments.');
    end;

    local procedure VerifyBeneficiaryAccount(OriginalPayment: Record "Ref. Payment - Exported FI"; ExpectedAccountNo: Text; Namespace: Text; AccountIdentifierPath: Text)
    var
        Payment: Record "Ref. Payment - Exported FI";
    begin
        LibraryXPathXMLReader.InitializeXml(Subscribers.GetCapturedXml(), Namespace);
        LibraryXPathXMLReader.VerifyXmlNodeCountByXPath('//ns:CdtTrfTxInf', 1);
        LibraryXPathXMLReader.VerifyXmlNodeValue('//ns:CdtrAcct/ns:Id/ns:' + AccountIdentifierPath, ExpectedAccountNo);
        LibraryXPathXMLReader.VerifyXmlNodeCountByXPath('//ns:CdtrAcct/ns:Id/ns:IBAN', 0);
        Assert.AreEqual(1, Subscribers.GetCapturedDownloadCount(), 'A successful export must offer exactly one file.');
        Payment.Get(OriginalPayment."No.");
        Assert.IsTrue(Payment.Transferred, 'The exported payment must be marked transferred.');
        Assert.AreEqual(OriginalPayment.Amount, Payment.Amount, 'Export must preserve the amount.');
        Assert.AreEqual(OriginalPayment."Vendor Account", Payment."Vendor Account", 'Export must preserve the beneficiary bank selection.');
        Assert.AreEqual(OriginalPayment."Payment Date", Payment."Payment Execution Date", 'Export must preserve the scheduled payment date.');
    end;

    local procedure VerifyRepeatExportRejected(OriginalPayment: Record "Ref. Payment - Exported FI"; ExcludedPayment: Record "Ref. Payment - Exported FI")
    var
        Payment: Record "Ref. Payment - Exported FI";
    begin
        Assert.ExpectedError(NothingToSendErr);
        Assert.ExpectedErrorCode('Dialog');
        VerifyNoDownload();
        VerifyUnchangedPayment(OriginalPayment);
        VerifyUnchangedPayment(ExcludedPayment);
        Assert.AreEqual(2, Payment.Count(), 'A repeat export must not create another payment.');
    end;

    local procedure VerifyNoDownload()
    begin
        Assert.AreEqual(0, Subscribers.GetCapturedDownloadCount(), 'A rejected export must not offer a file for download.');
        Assert.AreEqual('', Subscribers.GetCapturedXml(), 'A rejected export must not publish XML.');
    end;

    local procedure VerifyUnchangedPayment(OriginalPayment: Record "Ref. Payment - Exported FI")
    var
        Payment: Record "Ref. Payment - Exported FI";
    begin
        Payment.Get(OriginalPayment."No.");
        Assert.AreEqual(OriginalPayment.SystemId, Payment.SystemId, 'The payment identity must be preserved.');
        Assert.AreEqual(OriginalPayment.SystemModifiedAt, Payment.SystemModifiedAt, 'A rejected or excluded payment must not be modified.');
        Assert.AreEqual(OriginalPayment.Transferred, Payment.Transferred, 'The transfer status must be preserved.');
        Assert.AreEqual(OriginalPayment."Transfer Date", Payment."Transfer Date", 'The transfer date must be preserved.');
        Assert.AreEqual(OriginalPayment."Transfer Time", Payment."Transfer Time", 'The transfer time must be preserved.');
        Assert.AreEqual(OriginalPayment."Batch Code", Payment."Batch Code", 'The batch identity must be preserved.');
        Assert.AreEqual(OriginalPayment."File Name", Payment."File Name", 'The export file name must be preserved.');
        Assert.AreEqual(OriginalPayment."Payment Execution Date", Payment."Payment Execution Date", 'The execution date must be preserved.');
        Assert.AreEqual(OriginalPayment.Amount, Payment.Amount, 'The payment amount must be preserved.');
        Assert.AreEqual(OriginalPayment."Document No.", Payment."Document No.", 'The document number must be preserved.');
    end;

    local procedure CreateGroupingPayments(SecondPaymentDate: Date)
    var
        Payment: Record "Ref. Payment - Exported FI";
    begin
        Payment.Get(1);
        Payment."No." := 2;
        Payment."Document No." := 'INV-GROUP-2';
        Payment."Payment Date" := SecondPaymentDate;
        Payment.Insert();

        Payment."No." := 3;
        Payment."Document No." := 'INV-ALREADY-SENT';
        Payment.Transferred := true;
        Payment."Batch Code" := 'ORIGINAL-BATCH';
        Payment.Insert();

        Payment."No." := 4;
        Payment."Document No." := 'INV-APPLIED';
        Payment.Transferred := false;
        Payment."Batch Code" := '';
        Payment."Applied Payments" := true;
        Payment.Insert();

        Payment."No." := 5;
        Payment."Document No." := 'INV-NON-SEPA';
        Payment."Applied Payments" := false;
        Payment."SEPA Payment" := false;
        Payment.Insert();
    end;

    local procedure RunGroupingExport(ReportId: Integer)
    begin
        BindSubscription(Subscribers);
        Report.Run(ReportId, false, false);
        UnbindSubscription(Subscribers);
    end;

    local procedure VerifyGroupingAndTransferStates(Namespace: Text; ExpectedGroups: Integer)
    var
        Payment: Record "Ref. Payment - Exported FI";
    begin
        LibraryXPathXMLReader.InitializeXml(Subscribers.GetCapturedXml(), Namespace);
        LibraryXPathXMLReader.VerifyXmlNodeCountByXPath('//ns:PmtInf', ExpectedGroups);
        LibraryXPathXMLReader.VerifyXmlNodeCountByXPath('//ns:CdtTrfTxInf', 2);
        LibraryXPathXMLReader.VerifyXmlNodeValue('//ns:GrpHdr/ns:NbOfTxs', '2');
        Payment.Get(1);
        Assert.IsTrue(Payment.Transferred, 'The first eligible payment must be transferred.');
        Payment.Get(2);
        Assert.IsTrue(Payment.Transferred, 'The second eligible payment must be transferred.');
        Assert.AreEqual(Payment."Payment Date", Payment."Payment Execution Date", 'Export must retain the scheduled execution date.');
        Payment.Get(3);
        Assert.AreEqual('ORIGINAL-BATCH', Payment."Batch Code", 'An already transferred payment must not be re-exported.');
        Payment.Get(4);
        Assert.IsFalse(Payment.Transferred, 'An applied payment must not be exported.');
        Payment.Get(5);
        Assert.IsFalse(Payment.Transferred, 'A non-SEPA payment must not be exported by a SEPA report.');
    end;

    local procedure VerifyPayload(Xml: Text)
    var
        Exported: Record "Ref. Payment - Exported FI";
    begin
        Assert.IsTrue(Xml.Contains('Mäki &amp; Å'), 'UTF-8 characters and XML escaping must be preserved.');
        Assert.IsTrue(Xml.Contains('123.45'), 'The amount must be exported without locale-dependent formatting.');
        Assert.IsTrue(Xml.Contains('268745'), 'The remittance reference must be present.');
        Exported.Get(1);
        Assert.IsTrue(Exported.Transferred, 'Successfully exported payment rows must be marked transferred.');
    end;

    local procedure CreateExportFixture()
    var
        Country: Record "Country/Region";
        Company: Record "Company Information";
        GeneralLedgerSetup: Record "General Ledger Setup";
        PurchaseSetup: Record "Purchases & Payables Setup";
        Bank: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBank: Record "Vendor Bank Account";
        Setup: Record "Reference File Setup FI";
        Exported: Record "Ref. Payment - Exported FI";
        NoSeries: Record "No. Series";
        NoSeriesLine: Record "No. Series Line";
    begin
        if not Country.Get('FI') then begin
            Country.Code := 'FI';
            Country.Insert();
        end;
        Country."SEPA Payments Allowed" := true;
        Country.Modify();
        if not Company.Get() then
            Company.Insert();
        Company.Name := 'Mäki & Å';
        Company."Country/Region Code" := 'FI';
        Company.Modify();
        if not GeneralLedgerSetup.Get() then
            GeneralLedgerSetup.Insert();
        GeneralLedgerSetup."LCY Code" := 'EUR';
        GeneralLedgerSetup.Modify();
        LibraryUtility.CreateNoSeries(NoSeries, true, false, false);
        LibraryUtility.CreateNoSeriesLine(NoSeriesLine, NoSeries.Code, '000001', '999999');
        if not PurchaseSetup.Get() then
            PurchaseSetup.Insert();
        PurchaseSetup."Payment Batch Nos." := NoSeries.Code;
        PurchaseSetup.Modify();
        Bank."No." := 'FI-SEPA-TEST';
        Bank."Country/Region Code" := 'FI';
        Bank.IBAN := 'FI2112345600000785';
        Bank."SWIFT Code" := 'NDEAFIHH';
        Bank.Insert();
        Vendor."No." := 'FI-SEPA-TEST';
        Vendor.Name := 'Mäki & Å';
        Vendor."Country/Region Code" := 'FI';
        Vendor.Insert();
        VendorBank."Vendor No." := Vendor."No.";
        VendorBank.Code := 'TEST';
        VendorBank.Name := Vendor.Name;
        VendorBank."Country/Region Code" := 'FI';
        VendorBank.IBAN := Bank.IBAN;
        VendorBank."SWIFT Code" := Bank."SWIFT Code";
        VendorBank."SEPA Payment Enabled" := true;
        VendorBank.Insert();
        Setup."No." := Bank."No.";
        Setup."File Name" := 'payments.xml';
        Setup."Bank Party ID" := '12345678';
        Setup.Insert();
        Exported.DeleteAll();
        Exported."No." := 1;
        Exported."Vendor No." := Vendor."No.";
        Exported."Vendor Account" := VendorBank.Code;
        Exported."Description 2" := Vendor.Name;
        Exported."Payment Account" := Bank."No.";
        Exported."Payment Date" := WorkDate();
        Exported."Document No." := 'INV26874';
        Exported.Amount := 123.45;
        Exported."Message Type" := Exported."Message Type"::"Reference No.";
        Exported."Invoice Message" := '268745';
        Exported."SEPA Payment" := true;
        Exported.Insert();
    end;

    [EventSubscriber(ObjectType::Report, Report::"Export SEPA Payment File FI", 'OnBeforeDownloadFromBlob', '', false, false)]
    local procedure Capture02(var TempBlob: Codeunit "Temp Blob"; var CancelDownload: Boolean)
    begin
        Capture(TempBlob, CancelDownload);
    end;

    [EventSubscriber(ObjectType::Report, Report::"SEPA CT pain.001.001.09 FI", 'OnBeforeDownloadFromBlob', '', false, false)]
    local procedure Capture09(var TempBlob: Codeunit "Temp Blob"; var CancelDownload: Boolean)
    begin
        Capture(TempBlob, CancelDownload);
    end;

    local procedure Capture(var TempBlob: Codeunit "Temp Blob"; var CancelDownload: Boolean)
    var
        Input: InStream;
        Line: Text;
    begin
        CapturedDownloadCount += 1;
        TempBlob.CreateInStream(Input, TextEncoding::UTF8);
        Clear(CapturedXml);
        while not Input.EOS() do begin
            Input.ReadText(Line);
            CapturedXml += Line;
        end;
        CancelDownload := true;
    end;

    local procedure EnableFeature()
    begin
        LibraryBanking.SetCompletedFeatureFixture();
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
