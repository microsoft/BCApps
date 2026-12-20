// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Payment;

using Microsoft.Bank.BankAccount;
using Microsoft.Bank.DirectDebit;
using Microsoft.Bank.Reports;
using Microsoft.Bank.Setup;
using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Foundation.Address;
using Microsoft.Foundation.Company;
using Microsoft.Foundation.NoSeries;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;
using System.TestLibraries.Reflection;
using System.TestLibraries.Utilities;
using System.Utilities;

codeunit 148234 "Banking FI SEPA Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        Assert: Codeunit Assert;
        LibraryBanking: Codeunit "Library - Banking FI";
        LibraryERM: Codeunit "Library - ERM";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibraryXPathXMLReader: Codeunit "Library - XPath XML Reader";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryReportDataset: Codeunit "Library - Report Dataset";
        CapturedBlob: Codeunit "Temp Blob";
        Subscribers: Codeunit "Banking FI SEPA Tests";
        CapturedXml: Text;
        CapturedDownloadCount: Integer;
        NothingToSendErr: Label 'There is nothing to send.';
        FileExportHasErrorsErr: Label 'The file export has one or more errors.';
        MissingBankFieldErr: Label '%1 %2 must have a value in %3.', Comment = '%1 = table caption, %2 = bank account code, %3 = field caption';
        ResendPaymentQst: Label 'Transactions have been transferred to bank file.\Do you wish to re-send this transaction?\Vendor No. =%1 Document No. = %2', Comment = '%1 = vendor number, %2 = posted invoice number';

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
        Payment: Record "Ref. Payment - Exported FI";
    begin
        EnableFeature();
        CreateExportFixture();
        Payment.Get(1);
        TempJournal.SetRange("Journal Template Name", 'FI-NONE');
        Codeunit.Run(Codeunit::"SEPA CT-Prepare Source", TempJournal);
        TempJournal.Reset();
        TempJournal.Get('', '', 1);
        Assert.AreEqual(Payment."Vendor No.", TempJournal."Account No.", 'The replacement exported payment must supply the vendor.');
        Assert.AreEqual('268745', TempJournal."Payment Message", 'The replacement remittance message must reach the temporary journal.');
        Assert.AreEqual(WorkDate(), TempJournal."Planned Payment Date", 'The payment date must survive temporary-source preparation.');
        DisableFeature();
    end;

    [Test]
    [HandlerFunctions('StandardSuggestionRequestPage')]
    procedure SEPAV3PaymentExported()
    var
        Payment: Record "Ref. Payment - Exported FI";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        JournalLine: Record "Gen. Journal Line";
        PaymentExportData: Record "Payment Export Data";
        SEPAFillExportBuffer: Codeunit "SEPA CT-Fill Export Buffer";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Standard SEPA export preserves the original fields and transfer state of suggested payment "P".
        Initialize();

        // [GIVEN] Invoice "I" is posted and the local suggestion creates SEPA payment "P".
        CreateStandardSEPAInvoice(VendorLedgerEntry, true);
        Commit();
        SuggestStandardSEPAPayment(Payment, VendorLedgerEntry);
        PrepareStandardSEPAJournal(JournalLine, VendorLedgerEntry);

        // [WHEN] The standard SEPA codeunit fills the real export buffer.
        SEPAFillExportBuffer.FillExportBuffer(JournalLine, PaymentExportData);

        // [THEN] All original sender, recipient, document, amount, date and batch assertions hold.
        VerifyStandardSEPAExport(Payment, PaymentExportData);
        LibraryVariableStorage.AssertEmpty();
        LibrarySetupStorage.Restore();
    end;

    [Test]
    [HandlerFunctions('StandardSuggestionRequestPage')]
    procedure SEPAV3PaymentExportWithErrors()
    var
        Payment: Record "Ref. Payment - Exported FI";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        JournalLine: Record "Gen. Journal Line";
        PaymentExportData: Record "Payment Export Data";
        SEPAFillExportBuffer: Codeunit "SEPA CT-Fill Export Buffer";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Standard SEPA export records the original missing beneficiary IBAN error without transferring "P".
        Initialize();

        // [GIVEN] Invoice "I" is posted and suggested with a beneficiary bank lacking its IBAN.
        CreateStandardSEPAInvoice(VendorLedgerEntry, false);
        Commit();
        SuggestStandardSEPAPayment(Payment, VendorLedgerEntry);
        PrepareStandardSEPAJournal(JournalLine, VendorLedgerEntry);
        Commit();

        // [WHEN] The standard SEPA codeunit validates its export buffer.
        asserterror SEPAFillExportBuffer.FillExportBuffer(JournalLine, PaymentExportData);

        // [THEN] The original single IBAN error is stored and the execution date remains empty.
        Assert.ExpectedError(FileExportHasErrorsErr);
        Assert.ExpectedErrorCode('Dialog');
        VerifyStandardSEPAIBANError(Payment);
        LibraryVariableStorage.AssertEmpty();
        LibrarySetupStorage.Restore();
    end;

    [Test]
    [HandlerFunctions('StandardSuggestionRequestPage')]
    procedure SEPAV3PaymentExportsLocalData()
    var
        Payment: Record "Ref. Payment - Exported FI";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The configured standard export facade validates replacement payment "P", not unrelated journal data.
        Initialize();

        // [GIVEN] Suggested payment "P" has no selected beneficiary bank and an unrelated journal line exists.
        CreateStandardSEPAInvoice(VendorLedgerEntry, true);
        CreateUnrelatedStandardSEPAJournal();
        Commit();
        SuggestStandardSEPAPayment(Payment, VendorLedgerEntry);
        Payment."Vendor Account" := '';
        Payment.Modify();
        Payment.Get(Payment."No.");
        BindSubscription(Subscribers);
        Commit();

        // [WHEN] The replacement table invokes the bank's actual configured export codeunit and XMLport.
        asserterror Payment.ExportToFile();

        // [THEN] The original file-export error is raised without transferring "P" or delivering XML.
        Assert.ExpectedError(FileExportHasErrorsErr);
        Assert.ExpectedErrorCode('Dialog');
        VerifyUnchangedPayment(Payment);
        VerifyNoDownload();
        LibraryVariableStorage.AssertEmpty();
        UnbindSubscription(Subscribers);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    [HandlerFunctions('StandardSuggestionRequestPage')]
    procedure VerifyApplicationOnCreditTransferEntry()
    var
        Payment: Record "Ref. Payment - Exported FI";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        JournalLine: Record "Gen. Journal Line";
        PaymentExportData: Record "Payment Export Data";
        SEPAFillExportBuffer: Codeunit "SEPA CT-Fill Export Buffer";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The real standard credit transfer for payment "P" applies to posted invoice "I".
        Initialize();

        // [GIVEN] Invoice "I" is genuinely posted and selected by the local payment suggestion.
        CreateStandardSEPAInvoice(VendorLedgerEntry, true);
        Commit();
        SuggestStandardSEPAPayment(Payment, VendorLedgerEntry);
        PrepareStandardSEPAJournal(JournalLine, VendorLedgerEntry);

        // [WHEN] The standard SEPA export creates its buffer and credit transfer entries.
        SEPAFillExportBuffer.FillExportBuffer(JournalLine, PaymentExportData);

        // [THEN] The new transfer in this exact batch refers to the original vendor ledger entry.
        VerifyStandardSEPAExport(Payment, PaymentExportData);
        VerifyStandardSEPAAppliesToEntry(Payment, PaymentExportData, VendorLedgerEntry);
        LibraryVariableStorage.AssertEmpty();
        LibrarySetupStorage.Restore();
    end;

    [Test]
    [HandlerFunctions('StandardSuggestionRequestPage,ConfirmSuggestedResend')]
    procedure VerifyWarningWhenReSending()
    var
        Payment: Record "Ref. Payment - Exported FI";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Suggesting an actually exported invoice "I" again asks for and accepts resend confirmation.
        Initialize();

        // [GIVEN] A genuinely posted invoice "I" has been suggested and exported through the configured .02 facade.
        CreateStandardSEPAInvoice(VendorLedgerEntry, true);
        Commit();
        SuggestStandardSEPAPayment(Payment, VendorLedgerEntry);
        ConfigureSuggestedLegacy02Export(Payment);
        BindSubscription(Subscribers);
        Payment.ExportToFile();
        Payment.Get(Payment."No.");
        VerifySuggestedLegacy02Export(Payment);
        Commit();

        // [WHEN] The local report suggests the same open invoice and the user accepts its resend question.
        SuggestExportedInvoiceAgain(Payment, VendorLedgerEntry);

        // [THEN] The original transfer is unchanged and a separate unsent suggestion refers to the same invoice.
        VerifySuggestedResend(Payment, VendorLedgerEntry);
        LibraryVariableStorage.AssertEmpty();
        UnbindSubscription(Subscribers);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure OriginalUnstructuredInvoiceExportPreservesFullXMLAndStructuredAddress()
    var
        Payments: array[5] of Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original invoice export preserves its full XML contract and structured initiating-party address.
        Initialize();

        // [GIVEN] Invoice "PI" is actually posted and locally suggested with unstructured remittance.
        CreateOriginalSuggestedPayments(Payments, 1, "Purchase Document Type"::Invoice, 2, false, true);

        // [WHEN] The real .02 report exports the suggested payment.
        RunGroupingExport(Report::"Export SEPA Payment File FI");

        // [THEN] All original group, debtor, creditor, amount, account, charge and address assertions hold.
        VerifyOriginalUnstructuredXML(Payments[1]);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure OriginalStructuredInvoiceExportPreservesPaddedReference()
    var
        Payments: array[5] of Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original structured remittance is preserved through purchase-invoice posting and local suggestion.
        Initialize();

        // [GIVEN] Invoice "PI" carries the original reference "268745".
        CreateOriginalSuggestedPayments(Payments, 1, "Purchase Document Type"::Invoice, 0, false, true);

        // [WHEN] Its actual suggested payment is exported.
        RunGroupingExport(Report::"Export SEPA Payment File FI");

        // [THEN] The original SCOR type and twenty-digit padded reference are retained.
        VerifyOriginalStructuredReference();
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure OriginalStructuredOrderExportPreservesPaddedReference()
    var
        Payments: array[5] of Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original structured remittance passes through actual purchase-order receipt and invoicing.
        Initialize();

        // [GIVEN] Order "PO" is received, invoiced and locally suggested with reference "268745".
        CreateOriginalSuggestedPayments(Payments, 1, "Purchase Document Type"::Order, 0, false, true);

        // [WHEN] Its actual suggested payment is exported.
        RunGroupingExport(Report::"Export SEPA Payment File FI");

        // [THEN] The original order path retains the structured reference.
        VerifyOriginalStructuredReference();
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure OriginalStructuredJournalExportPreservesPaddedReference()
    var
        Payments: array[5] of Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original structured remittance passes through actual vendor-journal posting.
        Initialize();

        // [GIVEN] Vendor invoice "VI" is posted through a bank-balanced journal with reference "268745".
        CreateOriginalSuggestedPayments(Payments, 1, "Purchase Document Type"::Invoice, 0, true, true);

        // [WHEN] Its locally suggested payment is exported.
        RunGroupingExport(Report::"Export SEPA Payment File FI");

        // [THEN] The original journal path retains the structured reference.
        VerifyOriginalStructuredReference();
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure OriginalNorwegianStructuredExportPreservesNOKAndReferredInvoice()
    var
        Payments: array[5] of Record "Ref. Payment - Exported FI";
        OriginalNorwegianCountry: Record "Country/Region";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original NO/NOK structured export retains its foreign currency and CINV invoice information.
        Initialize();

        // [GIVEN] Actual invoice "PI" is suggested and uses the original Norwegian beneficiary and NOK export currency.
        CreateOriginalSuggestedPayments(Payments, 1, "Purchase Document Type"::Invoice, 0, false, true);
        PrepareOriginalNorwegianPayment(Payments[1], OriginalNorwegianCountry);

        // [WHEN] The real .02 report exports that original foreign scenario.
        RunGroupingExport(Report::"Export SEPA Payment File FI");

        // [THEN] The original NOK amount, Norwegian bank identifiers and referred invoice survive.
        VerifyOriginalNorwegianXML(Payments[1]);
        RestoreOriginalNorwegianCountry(OriginalNorwegianCountry);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure OriginalPostedInvoicesShareOnePaymentInformationGroup()
    var
        Payments: array[5] of Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Two actually posted and suggested invoices retain their own identifiers in one payment group.
        Initialize();

        // [GIVEN] Two posted invoices for vendor "V" share their paying bank and payment date.
        CreateOriginalSuggestedPayments(Payments, 2, "Purchase Document Type"::Invoice, 2, false, true);

        // [WHEN] The real report exports their locally suggested payments.
        RunGroupingExport(Report::"Export SEPA Payment File FI");

        // [THEN] Both original end-to-end identifiers appear exactly once in the same payment group.
        VerifyOriginalPostedInvoiceGrouping(Payments[1], Payments[2]);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure OriginalBeneficiaryWithoutSwiftPreservesClearingAndAddress()
    var
        Payments: array[5] of Record "Ref. Payment - Exported FI";
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original no-SWIFT export retains its clearing identifier and complete beneficiary-bank address.
        Initialize();

        // [GIVEN] A real suggested invoice has beneficiary bank "B" without a SWIFT code.
        CreateOriginalSuggestedPayments(Payments, 1, "Purchase Document Type"::Invoice, 2, false, true);
        VendorBankAccount.Get(Payments[1]."Vendor No.", Payments[1]."Vendor Account");
        VendorBankAccount."SWIFT Code" := '';
        VendorBankAccount."Payment Clearing Code" := '123456';
        VendorBankAccount.Modify(true);

        // [WHEN] The .02 exporter uses its actual no-SWIFT branch.
        RunGroupingExport(Report::"Export SEPA Payment File FI");

        // [THEN] The original combined bank identification and all address fields are retained.
        VerifyOriginalBankWithoutSwiftXML(VendorBankAccount);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure OriginalBeneficiarySEPAFlagPreventsIneligibleSuggestionExport()
    var
        Payments: array[5] of Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original beneficiary-bank flag produces a non-SEPA suggestion with nothing eligible to export.
        Initialize();

        // [GIVEN] Vendor "V" has a real posted invoice but its preferred bank does not enable SEPA.
        CreateOriginalSuggestedPayments(Payments, 1, "Purchase Document Type"::Invoice, 2, false, false);
        Assert.IsFalse(Payments[1]."SEPA Payment", 'The original bank flag must propagate through actual suggestion.');
        Commit();

        // [WHEN] The original .02 exporter is called.
        asserterror RunGroupingExport(Report::"Export SEPA Payment File FI");

        // [THEN] It reports the original empty selection without transfer or download.
        Assert.ExpectedError(NothingToSendErr);
        Assert.ExpectedErrorCode('Dialog');
        VerifyUnchangedPayment(Payments[1]);
        VerifyNoDownload();
        UnbindSubscription(Subscribers);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure OriginalExportRetainsExcludedPostedInvoiceAndTransfersEligibleOne()
    var
        Payments: array[5] of Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original two-invoice export keeps the excluded row and transfers only the exact eligible invoice.
        Initialize();

        // [GIVEN] Two real invoices are suggested and the first is excluded from SEPA.
        CreateOriginalSuggestedPayments(Payments, 2, "Purchase Document Type"::Invoice, 2, false, true);
        Payments[1]."SEPA Payment" := false;
        Payments[1].Modify(true);

        // [WHEN] The actual .02 export selects eligible payments.
        RunGroupingExport(Report::"Export SEPA Payment File FI");

        // [THEN] Only the second invoice identifier is exported; both stored rows remain with correct transfer states.
        VerifyOriginalPostedInvoiceEligibility(Payments[1], Payments[2]);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    [HandlerFunctions('OriginalPaymentReportRequestPage')]
    procedure OriginalPaymentReportContainsPostedInvoiceVendorAndAmount()
    var
        Payments: array[5] of Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The actual replacement payment report retains the original posted invoice, vendor and amount row.
        Initialize();

        // [GIVEN] Real invoice "PI" has been posted and locally suggested.
        CreateOriginalSuggestedPayments(Payments, 1, "Purchase Document Type"::Invoice, 2, false, true);
        PrepareOriginalPaymentReport(Payments[1]);
        Commit();

        // [WHEN] The real payment report generates its dataset.
        Report.Run(Report::"Payment FI", true, false);

        // [THEN] Its sole row retains the original vendor, invoice and suggested amount.
        VerifyOriginalPaymentReport(Payments[1], Payments[1].Amount);
        LibraryReportDataset.AssertCurrentRowValueEquals('DocNo_RefPmtExported', Payments[1]."Document No.");
        LibraryVariableStorage.AssertEmpty();
        LibrarySetupStorage.Restore();
    end;

    [Test]
    [HandlerFunctions('OriginalPaymentReportRequestPage')]
    procedure OriginalCombinedPaymentReportContainsOneRowAndFullAmount()
    var
        Payments: array[5] of Record "Ref. Payment - Exported FI";
        PaymentManagement: Codeunit "Ref. Payment Management FI";
        TotalAmount: Decimal;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The actual payment report excludes combined source rows and retains their full original total.
        Initialize();

        // [GIVEN] Five actual invoices are suggested and combined through the production SEPA entry point.
        CreateOriginalSuggestedPayments(Payments, 5, "Purchase Document Type"::Invoice, 2, false, true);
        TotalAmount := GetOriginalSuggestedTotal(Payments[1]);
        PaymentManagement.CombineVendPmt(2);
        PrepareOriginalPaymentReport(Payments[1]);
        Commit();

        // [WHEN] The actual replacement payment report generates its dataset.
        Report.Run(Report::"Payment FI", true, false);

        // [THEN] One combined row retains the original vendor and full pre-combination amount.
        VerifyOriginalPaymentReport(Payments[1], TotalAmount);
        LibraryVariableStorage.AssertEmpty();
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure OriginalWebClientFacadePreservesDebtorIBANAndRawNoBOM()
    var
        Payments: array[5] of Record "Ref. Payment - Exported FI";
        BankAccount: Record "Bank Account";
        TestClientTypeSubscriber: Codeunit "Test Client Type Subscriber";
        TempBlob: Codeunit "Temp Blob";
        BlobInStream: InStream;
        FirstByte: Byte;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original Web-client action exports its actual debtor IBAN without UTF-8 BOM bytes.
        Initialize();

        // [GIVEN] A real suggested invoice is configured for the .02 facade and the client type is Web.
        CreateOriginalSuggestedPayments(Payments, 1, "Purchase Document Type"::Invoice, 2, false, true);
        BankAccount.Get(Payments[1]."Payment Account");
        TestClientTypeSubscriber.SetClientType(ClientType::Web);
        BindSubscription(TestClientTypeSubscriber);
        BindSubscription(Subscribers);

        // [WHEN] The real exported-payment action calls the configured public facade.
        Payments[1].ExportToFile();

        // [THEN] Its raw captured stream, not a decoded XML string, establishes the original no-BOM assertion.
        InitializeOriginalSEPAReader();
        VerifyOriginalSEPAValue('PmtInf/DbtrAcct/Id/IBAN', BankAccount.IBAN);
        Subscribers.GetCapturedBlob(TempBlob);
        Assert.IsTrue(TempBlob.Length() > 0, 'The actual Web-client export must produce a nonempty raw file.');
        TempBlob.CreateInStream(BlobInStream);
        BlobInStream.Read(FirstByte, 1);
        Assert.AreNotEqual(239, FirstByte, 'The original exported XML must not begin with a UTF-8 BOM.');
        UnbindSubscription(Subscribers);
        UnbindSubscription(TestClientTypeSubscriber);
        LibrarySetupStorage.Restore();
    end;

    local procedure Initialize()
    begin
        UnbindSubscription(Subscribers);
        UnbindSubscription(LibraryBanking);
        LibrarySetupStorage.Restore();
        Clear(LibrarySetupStorage);
        LibrarySetupStorage.SaveCompanyInformation();
        LibrarySetupStorage.SaveGeneralLedgerSetup();
        LibrarySetupStorage.SavePurchasesSetup();
        LibrarySetupStorage.SaveSalesSetup();
        LibrarySetupStorage.SaveServiceMgtSetup();
        LibraryBanking.InitializeCompanySetup();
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

    procedure GetCapturedBlob(var TempBlob: Codeunit "Temp Blob")
    var
        Input: InStream;
        Output: OutStream;
    begin
        Clear(TempBlob);
        CapturedBlob.CreateInStream(Input);
        TempBlob.CreateOutStream(Output);
        CopyStream(Output, Input);
    end;

    local procedure CreateOriginalSEPASetup(var BankAccount: Record "Bank Account"; var Vendor: Record Vendor; SEPAEnabled: Boolean)
    var
        CompanyInformation: Record "Company Information";
        VendorBankAccount: Record "Vendor Bank Account";
        ReferenceFileSetup: Record "Reference File Setup FI";
        BankExportImportSetup: Record "Bank Export/Import Setup";
        PostCode: Record "Post Code";
    begin
        if not PostCode.Get('00100', 'Helsinki') then begin
            PostCode.Code := '00100';
            PostCode.City := 'Helsinki';
            PostCode."Country/Region Code" := 'FI';
            PostCode.Insert(true);
        end;
        CompanyInformation.Get();
        CompanyInformation.Address := 'Test Street 1';
        CompanyInformation."Address 2" := 'Floor 2';
        CompanyInformation."Post Code" := PostCode.Code;
        CompanyInformation.City := PostCode.City;
        CompanyInformation.Modify(true);
        BankExportImportSetup.Code := LibraryUtility.GenerateRandomCode(BankExportImportSetup.FieldNo(Code), Database::"Bank Export/Import Setup");
        BankExportImportSetup.Direction := BankExportImportSetup.Direction::Export;
        BankExportImportSetup."Processing Codeunit ID" := Codeunit::"Export SEPA Payment File FI";
        BankExportImportSetup.Insert(true);
        LibraryERM.CreateBankAccount(BankAccount);
        BankAccount.Validate("Country/Region Code", 'FI');
        BankAccount.Validate(IBAN, 'FI2112345600000785');
        BankAccount."SWIFT Code" := 'NDEAFIHH';
        BankAccount.Validate("Payment Export Format", BankExportImportSetup.Code);
        BankAccount.Modify(true);
        ReferenceFileSetup."No." := BankAccount."No.";
        ReferenceFileSetup."Bank Party ID" := '12345678';
        ReferenceFileSetup."File Name" := 'original-sepa.xml';
        ReferenceFileSetup."Allow Comb. SEPA Pmts." := true;
        ReferenceFileSetup.Insert(true);
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate("Country/Region Code", 'FI');
        Vendor.Validate("Currency Code", '');
        Vendor.Validate("Payment Method Code", '');
        Vendor.Validate("Payment Terms Code", '');
        Vendor.Validate("Application Method", Vendor."Application Method"::Manual);
        Vendor.Address := 'Vendor Street 1';
        Vendor."Address 2" := 'Floor 3';
        Vendor."Post Code" := PostCode.Code;
        Vendor.City := PostCode.City;
        LibraryPurchase.CreateVendorBankAccount(VendorBankAccount, Vendor."No.");
        VendorBankAccount.Validate("Country/Region Code", 'FI');
        VendorBankAccount.Validate(IBAN, BankAccount.IBAN);
        VendorBankAccount."SWIFT Code" := BankAccount."SWIFT Code";
        VendorBankAccount.Name := 'Original beneficiary bank';
        VendorBankAccount.Address := 'Bank Street 1';
        VendorBankAccount."Address 2" := 'Floor 4';
        VendorBankAccount."Post Code" := PostCode.Code;
        VendorBankAccount.City := PostCode.City;
        VendorBankAccount."SEPA Payment Enabled" := SEPAEnabled;
        VendorBankAccount.Modify(true);
        Vendor.Validate("Preferred Bank Account Code", VendorBankAccount.Code);
        Vendor.Modify(true);
    end;

    local procedure CreateOriginalSuggestedPayments(var SourcePayments: array[5] of Record "Ref. Payment - Exported FI"; DocumentCount: Integer; DocumentType: Enum "Purchase Document Type"; MessageType: Integer; FromJournal: Boolean; SEPAEnabled: Boolean)
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorLedgerEntries: array[5] of Record "Vendor Ledger Entry";
        Payment: Record "Ref. Payment - Exported FI";
        Suggestion: Report "Suggest Bank Payments FI";
        Index: Integer;
    begin
        Payment.DeleteAll();
        CreateOriginalSEPASetup(BankAccount, Vendor, SEPAEnabled);
        for Index := 1 to DocumentCount do
            if FromJournal then
                PostOriginalSEPAJournal(VendorLedgerEntries[Index], Vendor, BankAccount)
            else
                PostOriginalSEPADocument(VendorLedgerEntries[Index], Vendor, DocumentType, MessageType);
        Vendor.SetRecFilter();
        Suggestion.SetTableView(Vendor);
        Suggestion.InitializeRequest(CalcDate('<1M>', VendorLedgerEntries[DocumentCount]."Due Date"), false, 0);
        Suggestion.UseRequestPage(false);
        Suggestion.RunModal();
        Payment.SetRange("Vendor No.", Vendor."No.");
        Assert.AreEqual(DocumentCount, Payment.Count(), 'Every actually posted source must produce one original local suggestion.');
        for Index := 1 to DocumentCount do begin
            Payment.SetRange("Entry No.", VendorLedgerEntries[Index]."Entry No.");
            Payment.FindFirst();
            Payment.Validate("Payment Account", BankAccount."No.");
            Payment.Modify(true);
            Assert.AreEqual(VendorLedgerEntries[Index]."Document No.", Payment."Document No.", 'Every local suggestion must retain its actual posted document.');
            Assert.AreEqual(MessageType, Payment."Message Type", 'The original message mode must pass through posting and suggestion.');
            SourcePayments[Index] := Payment;
        end;
    end;

    local procedure PostOriginalSEPADocument(var VendorLedgerEntry: Record "Vendor Ledger Entry"; Vendor: Record Vendor; DocumentType: Enum "Purchase Document Type"; MessageType: Integer)
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        DocumentNo: Code[20];
        PaymentDate: Date;
    begin
        PaymentDate := WorkDate();
        if PaymentDate < Today() then
            PaymentDate := Today();
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, DocumentType, Vendor."No.");
        PurchaseHeader.SetHideValidationDialog(true);
        PurchaseHeader.Validate("Due Date", PaymentDate);
        PurchaseHeader."Bank Message Type" := MessageType;
        if MessageType = PurchaseHeader."Bank Message Type"::"Reference No." then
            PurchaseHeader.Validate("Payment Message", '268745')
        else
            PurchaseHeader.Validate("Payment Message", PurchaseHeader."Vendor Invoice No.");
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, LibraryInventory.CreateItemNo(), 1);
        PurchaseLine.Validate("Direct Unit Cost", 1000);
        PurchaseLine.Modify(true);
        DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        LibraryERM.FindVendorLedgerEntry(VendorLedgerEntry, VendorLedgerEntry."Document Type"::Invoice, DocumentNo);
        Assert.IsTrue(VendorLedgerEntry.Open, 'The original SEPA fixture must have an actual open posted invoice.');
    end;

    local procedure PostOriginalSEPAJournal(var VendorLedgerEntry: Record "Vendor Ledger Entry"; Vendor: Record Vendor; BankAccount: Record "Bank Account")
    var
        JournalTemplate: Record "Gen. Journal Template";
        JournalBatch: Record "Gen. Journal Batch";
        JournalLine: Record "Gen. Journal Line";
    begin
        LibraryERM.CreateGenJournalTemplate(JournalTemplate);
        JournalTemplate.Validate(Type, JournalTemplate.Type::Payments);
        JournalTemplate.Modify(true);
        LibraryERM.CreateGenJournalBatch(JournalBatch, JournalTemplate.Name);
        JournalBatch."No. Series" := LibraryERM.CreateNoSeriesCode();
        JournalBatch.Modify(true);
        LibraryERM.CreateGeneralJnlLine(
            JournalLine, JournalTemplate.Name, JournalBatch.Name, JournalLine."Document Type"::Invoice,
            JournalLine."Account Type"::Vendor, Vendor."No.", -1000);
        JournalLine.Validate("Bal. Account Type", JournalLine."Bal. Account Type"::"Bank Account");
        JournalLine.Validate("Bal. Account No.", BankAccount."No.");
        JournalLine.Validate("External Document No.", CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(JournalLine."External Document No.")));
        JournalLine.Validate("Bank Message Type", JournalLine."Bank Message Type"::"Reference No");
        JournalLine.Validate("Payment Message", '268745');
        JournalLine.Validate("Due Date", WorkDate());
        JournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(JournalLine);
        LibraryERM.FindVendorLedgerEntry(VendorLedgerEntry, VendorLedgerEntry."Document Type"::Invoice, JournalLine."Document No.");
    end;

    local procedure InitializeOriginalSEPAReader()
    begin
        Assert.AreEqual(1, Subscribers.GetCapturedDownloadCount(), 'The real original scenario must capture exactly one export.');
        LibraryXPathXMLReader.InitializeXml(Subscribers.GetCapturedXml(), 'urn:iso:std:iso:20022:tech:xsd:pain.001.001.02');
    end;

    local procedure VerifyOriginalSEPAValue(RelativeXPath: Text; ExpectedValue: Text)
    var
        XPath: Text;
        AttributePosition: Integer;
    begin
        XPath := '/ns:Document/ns:pain.001.001.02/ns:' + RelativeXPath.Replace('/', '/ns:');
        XPath := XPath.Replace('/ns:@', '/@');
        AttributePosition := StrPos(XPath, '/@');
        if AttributePosition > 0 then
            LibraryXPathXMLReader.VerifyXmlAttributeValue(CopyStr(XPath, 1, AttributePosition - 1), CopyStr(XPath, AttributePosition + 2), ExpectedValue)
        else
            LibraryXPathXMLReader.VerifyXmlNodeValue(XPath, ExpectedValue);
    end;

    local procedure VerifyOriginalUnstructuredXML(Payment: Record "Ref. Payment - Exported FI")
    var
        CompanyInformation: Record "Company Information";
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        ReferenceFileSetup: Record "Reference File Setup FI";
    begin
        InitializeOriginalSEPAReader();
        CompanyInformation.Get();
        BankAccount.Get(Payment."Payment Account");
        Vendor.Get(Payment."Vendor No.");
        VendorBankAccount.Get(Payment."Vendor No.", Payment."Vendor Account");
        ReferenceFileSetup.Get(BankAccount."No.");
        VerifyOriginalSEPAValue('GrpHdr/NbOfTxs', '1');
        VerifyOriginalSEPAValue('GrpHdr/CtrlSum', Format(Payment.Amount, 0, 9));
        VerifyOriginalSEPAValue('GrpHdr/Grpg', 'MIXD');
        VerifyOriginalSEPAValue('GrpHdr/InitgPty/Nm', CompanyInformation.Name);
        VerifyOriginalSEPAValue('GrpHdr/InitgPty/PstlAdr/StrtNm', 'Test Street 1 Floor 2');
        VerifyOriginalSEPAValue('GrpHdr/InitgPty/PstlAdr/PstCd', '00100');
        VerifyOriginalSEPAValue('GrpHdr/InitgPty/PstlAdr/TwnNm', 'Helsinki');
        VerifyOriginalSEPAValue('GrpHdr/InitgPty/PstlAdr/Ctry', CompanyInformation."Country/Region Code");
        VerifyOriginalSEPAValue('GrpHdr/InitgPty/Id/OrgId/BkPtyId', ReferenceFileSetup."Bank Party ID");
        LibraryXPathXMLReader.VerifyXmlNodeCountByXPath('//ns:InitgPty/ns:PstlAdr/ns:AdrLine', 0);
        VerifyOriginalSEPAValue('PmtInf/PmtMtd', 'TRF');
        VerifyOriginalSEPAValue('PmtInf/ReqdExctnDt', Format(Payment."Payment Date", 0, 9));
        VerifyOriginalSEPAValue('PmtInf/Dbtr/Nm', CompanyInformation.Name);
        VerifyOriginalSEPAValue('PmtInf/Dbtr/PstlAdr/StrtNm', CompanyInformation.Address + ' ' + CompanyInformation."Address 2");
        VerifyOriginalSEPAValue('PmtInf/Dbtr/PstlAdr/PstCd', CompanyInformation."Post Code");
        VerifyOriginalSEPAValue('PmtInf/Dbtr/PstlAdr/TwnNm', CompanyInformation.City);
        VerifyOriginalSEPAValue('PmtInf/Dbtr/PstlAdr/Ctry', CompanyInformation."Country/Region Code");
        VerifyOriginalSEPAValue('PmtInf/Dbtr/Id/OrgId/BkPtyId', ReferenceFileSetup."Bank Party ID");
        VerifyOriginalSEPAValue('PmtInf/DbtrAcct/Id/IBAN', BankAccount.IBAN);
        VerifyOriginalSEPAValue('PmtInf/ChrgBr', 'SLEV');
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/PmtId/EndToEndId', Payment."Document No.");
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/Amt/InstdAmt', Format(Payment.Amount, 0, '<Precision,2:2><Standard Format,9>'));
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/Amt/InstdAmt/@Ccy', 'EUR');
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/CdtrAgt/FinInstnId/BIC', VendorBankAccount."SWIFT Code");
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/Cdtr/Nm', Payment."Description 2");
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/Cdtr/PstlAdr/StrtNm', Vendor.Address + ' ' + Vendor."Address 2");
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/Cdtr/PstlAdr/PstCd', Vendor."Post Code");
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/Cdtr/PstlAdr/TwnNm', Vendor.City);
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/Cdtr/PstlAdr/Ctry', Vendor."Country/Region Code");
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/CdtrAcct/Id/IBAN', VendorBankAccount.IBAN);
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/RmtInf/Ustrd', Payment."External Document No.");
    end;

    local procedure VerifyOriginalStructuredReference()
    begin
        InitializeOriginalSEPAReader();
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/RmtInf/Strd/CdtrRefInf/CdtrRefTp/Cd', 'SCOR');
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/RmtInf/Strd/CdtrRefInf/CdtrRef', '00000000000000268745');
    end;

    local procedure PrepareOriginalNorwegianPayment(var Payment: Record "Ref. Payment - Exported FI"; var OriginalCountry: Record "Country/Region")
    var
        Country: Record "Country/Region";
        Currency: Record Currency;
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        if Country.Get('NO') then
            OriginalCountry := Country
        else begin
            Country.Code := 'NO';
            Country.Insert(true);
        end;
        Country."SEPA Payments Allowed" := true;
        Country.Modify(true);
        if not Currency.Get('NOK') then begin
            Currency.Code := 'NOK';
            Currency.Insert(true);
        end;
        Vendor.Get(Payment."Vendor No.");
        Vendor.Validate("Country/Region Code", 'NO');
        Vendor.Modify(true);
        VendorBankAccount.Get(Payment."Vendor No.", Payment."Vendor Account");
        VendorBankAccount.Validate("Country/Region Code", 'NO');
        VendorBankAccount.Validate(IBAN, 'NO9386011117947');
        VendorBankAccount."SWIFT Code" := 'DNBANOKK';
        VendorBankAccount.Modify(true);
        Payment.Validate("Vendor Account", VendorBankAccount.Code);
        Payment."Currency Code" := 'NOK';
        Payment.Modify(true);
        Assert.IsTrue(Payment."Foreign Payment", 'The original Norwegian bank must select foreign referred-invoice remittance.');
    end;

    local procedure RestoreOriginalNorwegianCountry(OriginalCountry: Record "Country/Region")
    var
        Country: Record "Country/Region";
    begin
        if OriginalCountry.Code <> '' then begin
            Country.Get(OriginalCountry.Code);
            Country."SEPA Payments Allowed" := OriginalCountry."SEPA Payments Allowed";
            Country.Modify(true);
        end;
    end;

    local procedure VerifyOriginalNorwegianXML(Payment: Record "Ref. Payment - Exported FI")
    var
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        InitializeOriginalSEPAReader();
        VendorBankAccount.Get(Payment."Vendor No.", Payment."Vendor Account");
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/Amt/InstdAmt', Format(Payment.Amount, 0, '<Precision,2:2><Standard Format,9>'));
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/Amt/InstdAmt/@Ccy', 'NOK');
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/CdtrAgt/FinInstnId/BIC', VendorBankAccount."SWIFT Code");
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/Cdtr/PstlAdr/Ctry', 'NO');
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/CdtrAcct/Id/IBAN', VendorBankAccount.IBAN);
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/RmtInf/Strd/RfrdDocInf/RfrdDocTp/Cd', 'CINV');
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/RmtInf/Strd/RfrdDocInf/RfrdDocNb', Payment."External Document No.");
    end;

    local procedure VerifyOriginalPostedInvoiceGrouping(FirstPayment: Record "Ref. Payment - Exported FI"; SecondPayment: Record "Ref. Payment - Exported FI")
    begin
        InitializeOriginalSEPAReader();
        LibraryXPathXMLReader.VerifyXmlNodeCountByXPath('//ns:PmtInf', 1);
        LibraryXPathXMLReader.VerifyXmlNodeCountByXPath('//ns:CdtTrfTxInf', 2);
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf[1]/PmtId/EndToEndId', FirstPayment."Document No.");
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf[2]/PmtId/EndToEndId', SecondPayment."Document No.");
    end;

    local procedure VerifyOriginalBankWithoutSwiftXML(VendorBankAccount: Record "Vendor Bank Account")
    begin
        InitializeOriginalSEPAReader();
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/CdtrAgt/FinInstnId/CmbndId/ClrSysMmbId/Id', VendorBankAccount."Payment Clearing Code");
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/CdtrAgt/FinInstnId/CmbndId/Nm', VendorBankAccount.Name);
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/CdtrAgt/FinInstnId/CmbndId/PstlAdr/StrtNm', VendorBankAccount.Address + ' ' + VendorBankAccount."Address 2");
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/CdtrAgt/FinInstnId/CmbndId/PstlAdr/PstCd', VendorBankAccount."Post Code");
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/CdtrAgt/FinInstnId/CmbndId/PstlAdr/TwnNm', VendorBankAccount.City);
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/CdtrAgt/FinInstnId/CmbndId/PstlAdr/Ctry', VendorBankAccount."Country/Region Code");
    end;

    local procedure VerifyOriginalPostedInvoiceEligibility(ExcludedPayment: Record "Ref. Payment - Exported FI"; EligiblePayment: Record "Ref. Payment - Exported FI")
    var
        Payment: Record "Ref. Payment - Exported FI";
    begin
        InitializeOriginalSEPAReader();
        LibraryXPathXMLReader.VerifyXmlNodeCountByXPath('//ns:CdtTrfTxInf', 1);
        VerifyOriginalSEPAValue('PmtInf/CdtTrfTxInf/PmtId/EndToEndId', EligiblePayment."Document No.");
        Assert.AreEqual(2, Payment.Count(), 'Both original suggested invoice rows must remain stored.');
        VerifyUnchangedPayment(ExcludedPayment);
        Payment.Get(EligiblePayment."No.");
        Assert.IsTrue(Payment.Transferred, 'Only the actual eligible invoice must be marked transferred.');
    end;

    local procedure PrepareOriginalPaymentReport(Payment: Record "Ref. Payment - Exported FI")
    begin
        LibraryVariableStorage.Clear();
        LibraryReportDataset.Reset();
        LibraryVariableStorage.Enqueue(Payment."Payment Account");
        LibraryVariableStorage.Enqueue(Payment."Vendor No.");
    end;

    local procedure GetOriginalSuggestedTotal(Payment: Record "Ref. Payment - Exported FI"): Decimal
    var
        SuggestedPayment: Record "Ref. Payment - Exported FI";
    begin
        SuggestedPayment.SetRange("Payment Account", Payment."Payment Account");
        SuggestedPayment.SetRange("Vendor No.", Payment."Vendor No.");
        SuggestedPayment.CalcSums(Amount);
        exit(SuggestedPayment.Amount);
    end;

    local procedure VerifyOriginalPaymentReport(Payment: Record "Ref. Payment - Exported FI"; ExpectedAmount: Decimal)
    begin
        LibraryReportDataset.LoadDataSetFile();
        Assert.AreEqual(1, LibraryReportDataset.RowCount(), 'The original payment report must produce exactly one available row.');
        LibraryReportDataset.GetNextRow();
        LibraryReportDataset.AssertCurrentRowValueEquals('VendNo_RefPmtExported', Payment."Vendor No.");
        LibraryReportDataset.AssertCurrentRowValueEquals('Amt_RefPmtExported', ExpectedAmount);
    end;

    local procedure ConfigureSuggestedLegacy02Export(Payment: Record "Ref. Payment - Exported FI")
    var
        BankAccount: Record "Bank Account";
        BankExportImportSetup: Record "Bank Export/Import Setup";
    begin
        BankAccount.Get(Payment."Payment Account");
        BankExportImportSetup.Get(BankAccount."Payment Export Format");
        BankExportImportSetup.Validate("Processing Codeunit ID", Codeunit::"Export SEPA Payment File FI");
        BankExportImportSetup.Modify(true);
    end;

    local procedure VerifySuggestedLegacy02Export(Payment: Record "Ref. Payment - Exported FI")
    begin
        Assert.IsTrue(Payment.Transferred, 'The resend fixture must actually export the suggested payment first.');
        Assert.AreNotEqual('', Payment."Batch Code", 'The actual export must assign its transfer identity.');
        Assert.AreEqual(1, Subscribers.GetCapturedDownloadCount(), 'The actual .02 export must deliver one captured file.');
        Assert.IsTrue(
            StrPos(Subscribers.GetCapturedXml(), 'pain.001.001.02') > 0,
            'The configured public facade must execute the original .02 exporter.');
    end;

    local procedure SuggestExportedInvoiceAgain(Payment: Record "Ref. Payment - Exported FI"; VendorLedgerEntry: Record "Vendor Ledger Entry")
    var
        Suggestion: Report "Suggest Bank Payments FI";
    begin
        LibraryVariableStorage.Enqueue(Payment."Payment Account");
        LibraryVariableStorage.Enqueue(VendorLedgerEntry."Vendor No.");
        Suggestion.InitializeRequest(VendorLedgerEntry."Due Date", false, 0);
        Suggestion.UseRequestPage(true);
        Suggestion.RunModal();
    end;

    local procedure VerifySuggestedResend(OriginalPayment: Record "Ref. Payment - Exported FI"; VendorLedgerEntry: Record "Vendor Ledger Entry")
    var
        Payment: Record "Ref. Payment - Exported FI";
    begin
        Assert.AreEqual(
            StrSubstNo(ResendPaymentQst, VendorLedgerEntry."Vendor No.", VendorLedgerEntry."Document No."),
            StrSubstNo(LibraryVariableStorage.DequeueText(), VendorLedgerEntry."Vendor No.", VendorLedgerEntry."Document No."),
            'The second suggestion must ask the original invoice-specific resend question.');
        VerifyUnchangedPayment(OriginalPayment);
        Payment.SetRange("Entry No.", VendorLedgerEntry."Entry No.");
        Assert.AreEqual(2, Payment.Count(), 'Accepted resend must retain the transferred row and add a new suggestion.');
        Payment.SetRange(Transferred, false);
        Assert.AreEqual(1, Payment.Count(), 'Exactly one new suggestion must remain untransferred.');
        Payment.FindFirst();
        Assert.AreNotEqual(OriginalPayment.SystemId, Payment.SystemId, 'Resend must create a distinct payment identity.');
        Assert.AreEqual(VendorLedgerEntry."Vendor No.", Payment."Vendor No.", 'Resend must retain the posted vendor.');
        Assert.AreEqual(VendorLedgerEntry."Document No.", Payment."Document No.", 'Resend must select the same posted invoice.');
        Assert.AreEqual(OriginalPayment.Amount, Payment.Amount, 'Resend must preserve the genuinely unpaid invoice amount.');
        Assert.AreEqual(1, Subscribers.GetCapturedDownloadCount(), 'Suggestion must not itself export another file.');
    end;

    local procedure CreateStandardSEPAInvoice(var VendorLedgerEntry: Record "Vendor Ledger Entry"; HasBeneficiaryIBAN: Boolean)
    var
        BankAccount: Record "Bank Account";
        BankExportImportSetup: Record "Bank Export/Import Setup";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        ReferenceFileSetup: Record "Reference File Setup FI";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Payment: Record "Ref. Payment - Exported FI";
        PaymentExportData: Record "Payment Export Data";
        PostedInvoiceNo: Code[20];
        PaymentDate: Date;
    begin
        LibraryVariableStorage.Clear();
        Payment.DeleteAll();
        PaymentExportData.DeleteAll();
        BankExportImportSetup.Init();
        BankExportImportSetup.Code :=
            LibraryUtility.GenerateRandomCode(BankExportImportSetup.FieldNo(Code), Database::"Bank Export/Import Setup");
        BankExportImportSetup.Validate(Direction, BankExportImportSetup.Direction::Export);
        BankExportImportSetup.Validate("Processing Codeunit ID", Codeunit::"SEPA CT-Export File");
        BankExportImportSetup.Validate("Processing XMLport ID", Xmlport::"SEPA CT pain.001.001.03");
        BankExportImportSetup.Validate("Check Export Codeunit", Codeunit::"SEPA CT-Check Line");
        BankExportImportSetup.Insert(true);
        LibraryERM.CreateBankAccount(BankAccount);
        BankAccount.Validate("Country/Region Code", 'FI');
        BankAccount.Validate(IBAN, 'FI2112345600000785');
        BankAccount."SWIFT Code" := 'NDEAFIHH';
        BankAccount.Validate("Payment Export Format", BankExportImportSetup.Code);
        BankAccount.Validate("Credit Transfer Msg. Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        BankAccount.Modify(true);
        ReferenceFileSetup."No." := BankAccount."No.";
        ReferenceFileSetup."Bank Party ID" := '12345678';
        ReferenceFileSetup."File Name" := 'standard-sepa.xml';
        ReferenceFileSetup.Insert(true);
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate(Name, 'FI SEPA VENDOR');
        Vendor.Validate("Country/Region Code", 'FI');
        Vendor.Validate("Currency Code", '');
        Vendor.Validate("Payment Method Code", '');
        Vendor.Validate("Payment Terms Code", '');
        Vendor.Validate("Application Method", Vendor."Application Method"::Manual);
        LibraryPurchase.CreateVendorBankAccount(VendorBankAccount, Vendor."No.");
        VendorBankAccount.Name := Vendor.Name;
        VendorBankAccount.Validate("Country/Region Code", 'FI');
        VendorBankAccount."SWIFT Code" := BankAccount."SWIFT Code";
        if HasBeneficiaryIBAN then
            VendorBankAccount.Validate(IBAN, BankAccount.IBAN);
        VendorBankAccount."SEPA Payment Enabled" := true;
        VendorBankAccount.Modify(true);
        Vendor.Validate("Preferred Bank Account Code", VendorBankAccount.Code);
        Vendor.Modify(true);
        PaymentDate := WorkDate();
        if PaymentDate < Today() then
            PaymentDate := Today();
        LibraryPurchase.CreatePurchaseInvoiceForVendorNo(PurchaseHeader, Vendor."No.");
        PurchaseHeader.SetHideValidationDialog(true);
        PurchaseHeader.Validate("Currency Code", '');
        PurchaseHeader.Validate("Payment Discount %", 0);
        PurchaseHeader.Validate("Due Date", PaymentDate);
        PurchaseHeader.Validate("Bank Message Type", PurchaseHeader."Bank Message Type"::Message);
        PurchaseHeader.Validate("Payment Message", 'SEPA invoice settlement');
        PurchaseHeader.Modify(true);
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.FindFirst();
        PurchaseLine.Validate(Quantity, 1);
        PurchaseLine.Validate("Direct Unit Cost", 1000);
        PurchaseLine.Modify(true);
        PostedInvoiceNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        VendorLedgerEntry.SetRange("Vendor No.", Vendor."No.");
        VendorLedgerEntry.SetRange("Document Type", VendorLedgerEntry."Document Type"::Invoice);
        VendorLedgerEntry.SetRange("Document No.", PostedInvoiceNo);
        Assert.AreEqual(1, VendorLedgerEntry.Count(), 'The fixture must create one actual posted vendor invoice.');
        VendorLedgerEntry.FindFirst();
        VendorLedgerEntry.CalcFields("Remaining Amount");
        Assert.IsTrue(VendorLedgerEntry.Open, 'Suggestion must start from a real open posted invoice.');
        Assert.IsTrue(VendorLedgerEntry."Remaining Amount" < 0, 'The posted invoice must have a nonzero payable balance.');
        LibraryVariableStorage.Enqueue(BankAccount."No.");
        LibraryVariableStorage.Enqueue(Vendor."No.");
    end;

    local procedure SuggestStandardSEPAPayment(var Payment: Record "Ref. Payment - Exported FI"; VendorLedgerEntry: Record "Vendor Ledger Entry")
    var
        SuggestPayments: Report "Suggest Bank Payments FI";
    begin
        SuggestPayments.InitializeRequest(VendorLedgerEntry."Due Date", false, 0);
        SuggestPayments.RunModal();
        Assert.AreEqual(1, Payment.Count(), 'Local suggestion must create exactly one original SEPA payment.');
        Payment.FindFirst();
        Assert.AreEqual(VendorLedgerEntry."Entry No.", Payment."Entry No.", 'Suggestion must select the real posted vendor entry.');
        Assert.AreEqual(VendorLedgerEntry."Vendor No.", Payment."Vendor No.", 'Suggestion must preserve the posted vendor.');
        Assert.AreEqual(VendorLedgerEntry."Document No.", Payment."Document No.", 'Suggestion must preserve the posted invoice identity.');
        Assert.AreEqual(-VendorLedgerEntry."Remaining Amount", Payment.Amount, 'Suggestion must preserve the actual payable invoice amount.');
        Assert.AreEqual(VendorLedgerEntry."Due Date", Payment."Payment Date", 'The original transfer date must come from the posted invoice.');
        Assert.AreEqual('', Payment."Currency Code", 'The original standard-SEPA scenario uses EUR as LCY.');
        Assert.IsTrue(Payment."SEPA Payment", 'The real preferred beneficiary bank must enable SEPA.');
        Assert.IsFalse(Payment.Transferred, 'The suggested payment must not already be transferred.');
        Assert.AreEqual(0D, Payment."Payment Execution Date", 'The execution date must be empty before standard export.');
    end;

    local procedure PrepareStandardSEPAJournal(var JournalLine: Record "Gen. Journal Line"; VendorLedgerEntry: Record "Vendor Ledger Entry")
    begin
        JournalLine.SetRange("Journal Template Name", '');
        JournalLine.SetRange("Journal Batch Name", '');
        JournalLine.SetRange("Account Type", JournalLine."Account Type"::Vendor);
        JournalLine.SetRange("Account No.", VendorLedgerEntry."Vendor No.");
        Assert.IsTrue(JournalLine.IsEmpty(), 'The standard buffer must obtain its source from replacement payments, not journal rows.');
    end;

    local procedure CreateUnrelatedStandardSEPAJournal()
    var
        JournalTemplate: Record "Gen. Journal Template";
        JournalBatch: Record "Gen. Journal Batch";
        JournalLine: Record "Gen. Journal Line";
    begin
        LibraryERM.CreateGenJournalTemplate(JournalTemplate);
        LibraryERM.CreateGenJournalBatch(JournalBatch, JournalTemplate.Name);
        LibraryERM.CreateGeneralJnlLine(
            JournalLine, JournalTemplate.Name, JournalBatch.Name, JournalLine."Document Type"::" ",
            JournalLine."Account Type"::"G/L Account", LibraryERM.CreateGLAccountNo(), 0);
    end;

    local procedure VerifyStandardSEPAExport(OriginalPayment: Record "Ref. Payment - Exported FI"; PaymentExportData: Record "Payment Export Data")
    var
        Payment: Record "Ref. Payment - Exported FI";
        BankAccount: Record "Bank Account";
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        Assert.AreEqual(1, PaymentExportData.Count(), 'Standard export must produce exactly one buffer record.');
        PaymentExportData.FindFirst();
        Assert.AreNotEqual('', PaymentExportData."Message ID", 'Standard export must assign a real message identity.');
        Payment.SetRange(Transferred, true);
        Payment.SetRange("SEPA Payment", true);
        Assert.AreEqual(1, Payment.Count(), 'Exactly one replacement payment must be transferred in this batch.');
        Payment.FindFirst();
        Payment.TestField("Batch Code", PaymentExportData."Message ID");
        Assert.AreEqual(OriginalPayment.SystemId, Payment.SystemId, 'Standard export must transfer the actual suggested payment.');
        Assert.AreEqual(Payment."Payment Date", Payment."Payment Execution Date", 'The original execution date must match the payment date.');
        Assert.AreEqual(Payment."Payment Date", PaymentExportData."Transfer Date", 'Standard export must preserve the original transfer date.');
        Assert.AreEqual(Payment.Amount, PaymentExportData.Amount, 'Standard export must preserve the original payment amount.');
        Assert.AreEqual('EUR', PaymentExportData."Currency Code", 'Standard export must resolve the original LCY to EUR.');
        BankAccount.Get(Payment."Payment Account");
        Assert.AreEqual(BankAccount.IBAN, PaymentExportData."Sender Bank Account No.", 'Standard export must preserve the original sender IBAN.');
        Assert.AreEqual(BankAccount."SWIFT Code", PaymentExportData."Sender Bank BIC", 'Standard export must preserve the original sender BIC.');
        VendorBankAccount.Get(Payment."Vendor No.", Payment."Vendor Account");
        Assert.AreEqual(VendorBankAccount.IBAN, PaymentExportData."Recipient Bank Acc. No.", 'Standard export must preserve the original beneficiary IBAN.');
        Assert.AreEqual(VendorBankAccount."SWIFT Code", PaymentExportData."Recipient Bank BIC", 'Standard export must preserve the original beneficiary BIC.');
        Assert.AreEqual(Payment."Description 2", PaymentExportData."Recipient Name", 'Standard export must preserve the original beneficiary name.');
        Assert.AreEqual(Payment."Document No.", PaymentExportData."Document No.", 'Standard export must preserve the original invoice number.');
    end;

    local procedure VerifyStandardSEPAIBANError(OriginalPayment: Record "Ref. Payment - Exported FI")
    var
        Payment: Record "Ref. Payment - Exported FI";
        VendorBankAccount: Record "Vendor Bank Account";
        ExportError: Record "Payment Jnl. Export Error Text";
    begin
        VerifyUnchangedPayment(OriginalPayment);
        Assert.AreEqual(1, Payment.Count(), 'The invalid standard export must retain its single suggested payment.');
        Payment.Get(OriginalPayment."No.");
        Assert.AreEqual(0D, Payment."Payment Execution Date", 'The invalid payment must retain the original empty execution date.');
        VendorBankAccount.Get(Payment."Vendor No.", Payment."Vendor Account");
        ExportError.SetRange("Journal Template Name", '');
        ExportError.SetRange("Journal Batch Name", '');
        ExportError.SetRange("Journal Line No.", Payment."No.");
        ExportError.SetRange("Document No.", Payment."Document No.");
        Assert.AreEqual(1, ExportError.Count(), 'Only the original missing-IBAN error must be recorded.');
        ExportError.FindFirst();
        Assert.AreEqual(
            StrSubstNo(MissingBankFieldErr, VendorBankAccount.TableCaption(), VendorBankAccount.Code, VendorBankAccount.FieldCaption(IBAN)),
            ExportError."Error Text", 'Standard export must report the original beneficiary IBAN error.');
    end;

    local procedure VerifyStandardSEPAAppliesToEntry(Payment: Record "Ref. Payment - Exported FI"; PaymentExportData: Record "Payment Export Data"; VendorLedgerEntry: Record "Vendor Ledger Entry")
    var
        CreditTransferRegister: Record "Credit Transfer Register";
        CreditTransferEntry: Record "Credit Transfer Entry";
        RegisterNo: Integer;
        MatchCount: Integer;
    begin
        if CreditTransferRegister.FindSet() then
            repeat
                if (CreditTransferRegister.Identifier = PaymentExportData."Message ID") and
                   (CreditTransferRegister."From Bank Account No." = Payment."Payment Account")
                then begin
                    MatchCount += 1;
                    RegisterNo := CreditTransferRegister."No.";
                end;
            until CreditTransferRegister.Next() = 0;
        Assert.AreEqual(1, MatchCount, 'The standard export must create one register for this exact payment batch.');
        CreditTransferRegister.Get(RegisterNo);
        CreditTransferEntry.SetRange("Credit Transfer Register No.", CreditTransferRegister."No.");
        Assert.AreEqual(1, CreditTransferEntry.Count(), 'The actual standard export must create one matching vendor credit transfer.');
        CreditTransferEntry.FindFirst();
        CreditTransferEntry.TestField("Account Type", CreditTransferEntry."Account Type"::Vendor);
        CreditTransferEntry.TestField("Account No.", VendorLedgerEntry."Vendor No.");
        Assert.AreEqual(VendorLedgerEntry."Entry No.", CreditTransferEntry."Applies-to Entry No.", 'The credit transfer must apply to the real posted invoice entry.');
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
        Bank."No." := LibraryUtility.GenerateRandomCode(Bank.FieldNo("No."), Database::"Bank Account");
        Bank."Country/Region Code" := 'FI';
        Bank.IBAN := 'FI2112345600000785';
        Bank."SWIFT Code" := 'NDEAFIHH';
        Bank.Insert();
        Vendor."No." := LibraryUtility.GenerateRandomCode(Vendor.FieldNo("No."), Database::Vendor);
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

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"SEPA CT-Export File", 'OnBeforeBLOBExport', '', false, false)]
    local procedure CaptureStandardExport(var TempBlob: Codeunit "Temp Blob"; var FieldCreated: Boolean; var IsHandled: Boolean)
    begin
        Capture(TempBlob, IsHandled);
        FieldCreated := true;
    end;

    [EventSubscriber(ObjectType::Report, Report::"SEPA CT pain.001.001.09 FI", 'OnBeforeDownloadFromBlob', '', false, false)]
    local procedure Capture09(var TempBlob: Codeunit "Temp Blob"; var CancelDownload: Boolean)
    begin
        Capture(TempBlob, CancelDownload);
    end;

    local procedure Capture(var TempBlob: Codeunit "Temp Blob"; var CancelDownload: Boolean)
    var
        Input: InStream;
        Output: OutStream;
        Line: Text;
    begin
        CapturedDownloadCount += 1;
        Clear(CapturedBlob);
        CapturedBlob.CreateOutStream(Output);
        TempBlob.CreateInStream(Input);
        CopyStream(Output, Input);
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

    [RequestPageHandler]
    procedure OriginalPaymentReportRequestPage(var RequestPage: TestRequestPage "Payment FI")
    begin
        RequestPage."Bank Account".SetFilter("No.", LibraryVariableStorage.DequeueText());
        RequestPage."Ref. Payment - Exported".SetFilter("Vendor No.", LibraryVariableStorage.DequeueText());
        RequestPage.SaveAsXml(LibraryReportDataset.GetParametersFileName(), LibraryReportDataset.GetFileName());
    end;

    [ConfirmHandler]
    procedure ConfirmSuggestedResend(Question: Text[1024]; var Reply: Boolean)
    begin
        LibraryVariableStorage.Enqueue(Question);
        Reply := true;
    end;

    [RequestPageHandler]
    procedure StandardSuggestionRequestPage(var RequestPage: TestRequestPage "Suggest Bank Payments FI")
    begin
        RequestPage."Find Payment Discounts".SetValue(false);
        RequestPage.UsePmtDiscTolerance.SetValue(false);
        RequestPage."Payment Account".SetValue(LibraryVariableStorage.DequeueText());
        RequestPage.Vendor.SetFilter("No.", LibraryVariableStorage.DequeueText());
        RequestPage.Vendor.SetFilter("Payment Method Code", '');
        RequestPage.Vendor.SetFilter("Currency Filter", '');
        RequestPage.OK().Invoke();
    end;
}
