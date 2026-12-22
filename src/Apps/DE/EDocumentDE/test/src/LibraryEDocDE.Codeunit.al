// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument.Formats;

using Microsoft.Bank.BankAccount;
using Microsoft.Bank.DirectDebit;
using Microsoft.Foundation.Attachment;
#if not CLEAN30
using Microsoft.eServices.EDocument;
#endif
using Microsoft.Sales.Customer;
using Microsoft.Sales.Setup;
using System.IO;
using System.Reflection;
using System.Text;
using System.Utilities;

codeunit 13925 "Library - E-Doc DE"
{
    Access = Internal;
    EventSubscriberInstance = Manual;

    var
        LibraryERM: Codeunit "Library - ERM";
        LibrarySales: Codeunit "Library - Sales";
        LibraryUtility: Codeunit "Library - Utility";
        CapturedPaymentMeansHeaderRecordId: RecordId;
        CustomerVATRegNoCheckRecordId: RecordId;
        DefaultCoarseRoutingTxt: Label '99', Locked = true;
        SEPADirectDebitMeansCodeTok: Label '59', Locked = true;
        ExcludedAttachmentFileName: Text[250];
        AddedContractID: Text[35];
        AddedProjectID: Text[35];
        RAMNamespaceTxt: Label 'urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100', Locked = true;
        CapturedEDocumentServiceCode: Code[20];
        EDocumentServiceEventCount: Integer;
        CustomerVATRegNoCheckServiceCode: Code[20];
        CustomerVATRegNoCheckPhase: Enum "E-Document Processing Phase";
        SkipCustomerVATRegNoCheckValue: Boolean;
        CapturedSkipCustomerVATRegNoCheck: Boolean;
        EmbeddedZUGFeRDXml: Text;
        EmbeddedZUGFeRDAttachmentName: Text;
        EmbeddedZUGFeRDAttachmentContent: Text;
        AddedPdfAttachmentName: Text;
        AddedPdfAttachmentContent: Text;
        PdfPassword: SecretText;



    /// <summary>
    /// Resets the OnAfterFindEDocumentService capture state. Bind this codeunit with
    /// BindSubscription before the export and unbind afterwards.
    /// </summary>
    procedure ClearCapturedEDocumentService()
    begin
        Clear(CapturedEDocumentServiceCode);
        Clear(EDocumentServiceEventCount);
    end;



    /// <summary>
    /// Returns the Code of the E-Document Service carried by the last OnAfterFindEDocumentService event.
    /// </summary>
    /// <returns>The Code of the E-Document Service carried by the last captured event.</returns>
    procedure GetCapturedEDocumentServiceCode(): Code[20]
    begin
        exit(CapturedEDocumentServiceCode);
    end;



    /// <summary>
    /// Returns how many times OnAfterFindEDocumentService was raised while bound.
    /// </summary>
    /// <returns>The number of OnAfterFindEDocumentService events captured while the subscriber was bound.</returns>
    procedure GetEDocumentServiceEventCount(): Integer
    begin
        exit(EDocumentServiceEventCount);
    end;



#if not CLEAN30
#pragma warning disable AL0432, AS0105
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export XRechnung Document", 'OnAfterFindEDocumentService', '', false, false)]
    local procedure CaptureXRechnungOnAfterFindEDocumentService(var EDocumentService: Record "E-Document Service"; EDocumentFormat: Code[20])
    begin
        CapturedEDocumentServiceCode := EDocumentService.Code;
        EDocumentServiceEventCount += 1;
    end;



    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export ZUGFeRD Document", 'OnAfterFindEDocumentService', '', false, false)]
    local procedure CaptureZUGFeRDOnAfterFindEDocumentService(var EDocumentService: Record "E-Document Service")
    begin
        CapturedEDocumentServiceCode := EDocumentService.Code;
        EDocumentServiceEventCount += 1;
    end;


#pragma warning restore AL0432, AS0105
#endif

    /// <summary>
    /// Returns the record ID of the header carried by the last payment means event of the XRechnung or
    /// ZUGFeRD export. Bind this codeunit with BindSubscription before the export and unbind afterwards.
    /// </summary>
    /// <returns>The record ID of the header carried by the last captured payment means event.</returns>
    procedure GetCapturedPaymentMeansHeaderRecordId(): RecordId
    begin
        exit(CapturedPaymentMeansHeaderRecordId);
    end;



    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export XRechnung Document", OnInsertPaymentMeansOnBeforeAddToRoot, '', false, false)]
    local procedure CaptureXRechnungOnInsertPaymentMeansOnBeforeAddToRoot(var PaymentMeansElement: XmlElement; HeaderRecRef: RecordRef)
    begin
        CapturedPaymentMeansHeaderRecordId := HeaderRecRef.RecordId();
    end;



    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export ZUGFeRD Document", OnInsertPaymentMethodOnBeforeAddToRoot, '', false, false)]
    local procedure CaptureZUGFeRDOnInsertPaymentMethodOnBeforeAddToRoot(var PaymentMethodElement: XmlElement; HeaderRecRef: RecordRef)
    begin
        CapturedPaymentMeansHeaderRecordId := HeaderRecRef.RecordId();
    end;



    /// <summary>
    /// Makes the bound subscriber exclude document attachments with the given file name from the ZUGFeRD export.
    /// Bind this codeunit with BindSubscription before the export and unbind afterwards.
    /// </summary>
    /// <param name="FileName">The file name, without extension, of the attachments to exclude.</param>
    procedure SetExcludedAttachmentFileName(FileName: Text[250])
    begin
        ExcludedAttachmentFileName := FileName;
    end;



    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export ZUGFeRD Document", OnInsertAttachmentOnAfterSetFilters, '', false, false)]
    local procedure ExcludeZUGFeRDAttachmentOnInsertAttachmentOnAfterSetFilters(TableNo: Integer; DocumentNo: Code[20]; var DocumentAttachment: Record "Document Attachment")
    begin
        if ExcludedAttachmentFileName <> '' then
            DocumentAttachment.SetFilter("File Name", '<>%1', ExcludedAttachmentFileName);
    end;



    /// <summary>
    /// Makes the bound subscriber append a contract reference (BT-12) and a project reference (BT-11) to the ZUGFeRD header trade agreement.
    /// Bind this codeunit with BindSubscription before the export and unbind afterwards.
    /// </summary>
    /// <param name="ContractID">The contract reference to append.</param>
    /// <param name="ProjectID">The project reference to append.</param>
    procedure SetZUGFeRDAddedAgreementReferences(ContractID: Text[35]; ProjectID: Text[35])
    begin
        AddedContractID := ContractID;
        AddedProjectID := ProjectID;
    end;



    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export ZUGFeRD Document", OnAfterInsertApplicableHeaderTradeAgreement, '', false, false)]
    local procedure AddZUGFeRDReferencesOnAfterInsertApplicableHeaderTradeAgreement(var HeaderTradeAgreementElement: XmlElement; HeaderRecordRef: RecordRef)
    var
        ContractReferencedDocumentElement: XmlElement;
        SpecifiedProcuringProjectElement: XmlElement;
    begin
        if AddedContractID <> '' then begin
            ContractReferencedDocumentElement := XmlElement.Create('ContractReferencedDocument', RAMNamespaceTxt);
            ContractReferencedDocumentElement.Add(XmlElement.Create('IssuerAssignedID', RAMNamespaceTxt, AddedContractID));
            HeaderTradeAgreementElement.Add(ContractReferencedDocumentElement);
        end;
        if AddedProjectID <> '' then begin
            SpecifiedProcuringProjectElement := XmlElement.Create('SpecifiedProcuringProject', RAMNamespaceTxt);
            SpecifiedProcuringProjectElement.Add(XmlElement.Create('ID', RAMNamespaceTxt, AddedProjectID));
            SpecifiedProcuringProjectElement.Add(XmlElement.Create('Name', RAMNamespaceTxt, AddedProjectID));
            HeaderTradeAgreementElement.Add(SpecifiedProcuringProjectElement);
        end;
    end;



    /// <summary>
    /// Creates a payment method with the SEPA direct debit payment means code '59'.
    /// </summary>
    /// <returns>The Code of the new payment method.</returns>
    procedure CreateDirectDebitPaymentMethod(): Code[10]
    begin
        exit(CreatePaymentMethodWithMeansCode(SEPADirectDebitMeansCodeTok));
    end;



    /// <summary>
    /// Creates a payment method with the given UNCL4461 payment means code.
    /// </summary>
    /// <param name="PaymentMeansCode">The payment means code to set up on the payment method.</param>
    /// <returns>The Code of the new payment method.</returns>
    procedure CreatePaymentMethodWithMeansCode(PaymentMeansCode: Code[3]): Code[10]
    var
        PaymentMethod: Record "Payment Method";
    begin
        LibraryERM.CreatePaymentMethod(PaymentMethod);
        PaymentMethod.Validate("Payment Means Code", PaymentMeansCode);
        PaymentMethod.Modify(true);
        exit(PaymentMethod.Code);
    end;



    /// <summary>
    /// Creates a customer with a bank account with an IBAN and a SEPA direct debit mandate for it.
    /// </summary>
    /// <param name="SEPADirectDebitMandate">Returns the new mandate.</param>
    /// <param name="CustomerBankAccount">Returns the new customer bank account the mandate refers to.</param>
    /// <param name="PaymentMethodCode">The payment method to set on the customer.</param>
    /// <returns>The No. of the new customer.</returns>
    procedure CreateCustomerWithDirectDebitMandate(var SEPADirectDebitMandate: Record "SEPA Direct Debit Mandate"; var CustomerBankAccount: Record "Customer Bank Account"; PaymentMethodCode: Code[10]): Code[20]
    var
        Customer: Record Customer;
    begin
        LibrarySales.CreateCustomer(Customer);
        exit(AddDirectDebitMandateToCustomer(SEPADirectDebitMandate, CustomerBankAccount, Customer."No.", PaymentMethodCode));
    end;



    /// <summary>
    /// Gives an existing customer a bank account with an IBAN and a SEPA direct debit mandate for it.
    /// Use this when the test needs a customer built by its own suite, for example one with the
    /// address and VAT data a format requires.
    /// </summary>
    /// <param name="SEPADirectDebitMandate">Returns the new mandate.</param>
    /// <param name="CustomerBankAccount">Returns the new customer bank account the mandate refers to.</param>
    /// <param name="CustomerNo">The customer that gets the bank account and the mandate.</param>
    /// <param name="PaymentMethodCode">The payment method to set on the customer.</param>
    /// <returns>The No. of the customer.</returns>
    procedure AddDirectDebitMandateToCustomer(var SEPADirectDebitMandate: Record "SEPA Direct Debit Mandate"; var CustomerBankAccount: Record "Customer Bank Account"; CustomerNo: Code[20]; PaymentMethodCode: Code[10]): Code[20]
    var
        Customer: Record Customer;
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
    begin
        LibraryUtility.UpdateSetupNoSeriesCode(Database::"Sales & Receivables Setup", SalesReceivablesSetup.FieldNo("Direct Debit Mandate Nos."));
        Customer.Get(CustomerNo);
        Customer.Validate("Payment Method Code", PaymentMethodCode);
        Customer.Modify(true);
        LibrarySales.CreateCustomerBankAccount(CustomerBankAccount, Customer."No.");
        CustomerBankAccount.IBAN := LibraryUtility.GenerateMOD97CompliantCode();
        CustomerBankAccount.Modify(true);
        LibrarySales.CreateCustomerMandate(SEPADirectDebitMandate, Customer."No.", CustomerBankAccount.Code, WorkDate(), CalcDate('<1Y>', WorkDate()));
        Customer.Validate("Preferred Bank Account Code", CustomerBankAccount.Code);
        Customer.Modify(true);
        exit(Customer."No.");
    end;



    procedure CreateValidRoutingNo(): Text[50]
    var
        FineRouting: Text[20];
        CheckDigit: Text[2];
    begin
        FineRouting := GenerateAlphanumFineRouting();
        CheckDigit := ComputeCheckDigit(DefaultCoarseRoutingTxt, FineRouting);
        exit(CopyStr(DefaultCoarseRoutingTxt + '-' + FineRouting + '-' + CheckDigit, 1, 50));
    end;



    local procedure GenerateAlphanumFineRouting(): Text[20]
    begin
        // CreateGuid() produces hex chars (0-9, A-F) which are valid alphanumeric fine routing characters
        exit(CopyStr(DelChr(Format(CreateGuid()), '=', '{-}'), 1, 20));
    end;



    local procedure ComputeCheckDigit(CoarseRouting: Text; FineRouting: Text): Text[2]
    var
        NumericString: Text;
        Remainder: Integer;
        CheckDigitValue: Integer;
    begin
        NumericString := ConvertToNumericString(CoarseRouting + FineRouting) + '00';
        Remainder := ComputeMod97(NumericString);
        CheckDigitValue := 98 - Remainder;
        if CheckDigitValue < 10 then
            exit(CopyStr('0' + Format(CheckDigitValue), 1, 2));
        exit(CopyStr(Format(CheckDigitValue), 1, 2));
    end;



    local procedure ConvertToNumericString(Input: Text): Text
    var
        TypeHelper: Codeunit "Type Helper";
        UpperInput: Text;
        Result: Text;
        Ch: Char;
        i: Integer;
    begin
        UpperInput := UpperCase(Input);
        for i := 1 to StrLen(UpperInput) do begin
            Ch := UpperInput[i];
            if TypeHelper.IsLatinLetter(Ch) then
                Result += Format(Ch - 55)
            else
                Result += Format(Ch - 48);
        end;
        exit(Result);
    end;



    local procedure ComputeMod97(NumericString: Text): Integer
    var
        Remainder: Integer;
        DigitValue: Integer;
        i: Integer;
    begin
        Remainder := 0;
        for i := 1 to StrLen(NumericString) do begin
            Evaluate(DigitValue, CopyStr(NumericString, i, 1));
            Remainder := (Remainder * 10 + DigitValue) mod 97;
        end;
        exit(Remainder);
    end;



    /// <summary>
    /// Configures the customer identifier check override for a matching document, service and processing phase,
    /// and resets the captured skip flag. Bind this codeunit with BindSubscription before validation and unbind afterwards.
    /// </summary>
    /// <param name="HeaderRecordId">The source document header record ID to match.</param>
    /// <param name="ServiceCode">The E-Document Service code to match.</param>
    /// <param name="ProcessingPhase">The E-Document processing phase to match.</param>
    /// <param name="SkipCheck">True to skip the customer identifier check; false to require it.</param>
    procedure SetCustomerVATRegNoCheckOverride(HeaderRecordId: RecordId; ServiceCode: Code[20]; ProcessingPhase: Enum "E-Document Processing Phase"; SkipCheck: Boolean)
    begin
        CustomerVATRegNoCheckRecordId := HeaderRecordId;
        CustomerVATRegNoCheckServiceCode := ServiceCode;
        CustomerVATRegNoCheckPhase := ProcessingPhase;
        SkipCustomerVATRegNoCheckValue := SkipCheck;
        Clear(CapturedSkipCustomerVATRegNoCheck);
    end;



    /// <summary>
    /// Returns the incoming skip flag captured by the last matching customer identifier check event, before the override.
    /// </summary>
    /// <returns>The captured skip flag, or false if no matching event has been captured since configuring the override.</returns>
    procedure GetCapturedSkipCustomerVATRegNoCheck(): Boolean
    begin
        exit(CapturedSkipCustomerVATRegNoCheck);
    end;



    [EventSubscriber(ObjectType::Codeunit, Codeunit::"XRechnung Format", OnCheckOnBeforeSetSkipCustomerVATRegNoCheck, '', false, false)]
    local procedure OverrideXRechnungCustomerVATRegNoCheck(SourceDocumentHeader: RecordRef; EDocumentService: Record "E-Document Service"; EDocumentProcessingPhase: Enum "E-Document Processing Phase"; var SkipCustomerVATRegNoCheck: Boolean)
    begin
        OverrideCustomerVATRegNoCheck(SourceDocumentHeader, EDocumentService, EDocumentProcessingPhase, SkipCustomerVATRegNoCheck);
    end;



    [EventSubscriber(ObjectType::Codeunit, Codeunit::"ZUGFeRD Format", OnCheckOnBeforeSetSkipCustomerVATRegNoCheck, '', false, false)]
    local procedure OverrideZUGFeRDCustomerVATRegNoCheck(SourceDocumentHeader: RecordRef; EDocumentService: Record "E-Document Service"; EDocumentProcessingPhase: Enum "E-Document Processing Phase"; var SkipCustomerVATRegNoCheck: Boolean)
    begin
        OverrideCustomerVATRegNoCheck(SourceDocumentHeader, EDocumentService, EDocumentProcessingPhase, SkipCustomerVATRegNoCheck);
    end;



    local procedure OverrideCustomerVATRegNoCheck(SourceDocumentHeader: RecordRef; EDocumentService: Record "E-Document Service"; EDocumentProcessingPhase: Enum "E-Document Processing Phase"; var SkipCustomerVATRegNoCheck: Boolean)
    begin
        if (SourceDocumentHeader.RecordId() = CustomerVATRegNoCheckRecordId) and
           (EDocumentService.Code = CustomerVATRegNoCheckServiceCode) and
           (EDocumentProcessingPhase = CustomerVATRegNoCheckPhase)
        then begin
            CapturedSkipCustomerVATRegNoCheck := SkipCustomerVATRegNoCheck;
            SkipCustomerVATRegNoCheck := SkipCustomerVATRegNoCheckValue;
        end;
    end;


    /// <summary>
    /// Sets the XML that the ZUGFeRD export of a sales invoice embeds into the PDF instead of the ZUGFeRD invoice.
    /// Bind this codeunit with BindSubscription before the export and unbind afterwards.
    /// </summary>
    /// <param name="XmlContent">The XML to embed.</param>
    procedure SetEmbeddedZUGFeRDXml(XmlContent: Text)
    begin
        EmbeddedZUGFeRDXml := XmlContent;
    end;


    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export ZUGFeRD Document", OnCreateXMLOnBeforeSalesInvXmlDocumentWriteToFile, '', false, false)]
    local procedure ReplaceEmbeddedXmlOnCreateXMLOnBeforeSalesInvXmlDocumentWriteToFile(var XMLDoc: XmlDocument)
    begin
        if EmbeddedZUGFeRDXml <> '' then
            XmlDocument.ReadFrom(EmbeddedZUGFeRDXml, XMLDoc);
    end;


    /// <summary>
    /// Adds an attachment to the embedded ZUGFeRD invoice XML without depending on document attachment export.
    /// Bind this codeunit with BindSubscription before the export and unbind afterwards.
    /// </summary>
    /// <param name="AttachmentName">The name of the embedded file.</param>
    /// <param name="AttachmentContent">The content of the embedded file.</param>
    procedure SetEmbeddedZUGFeRDAttachment(AttachmentName: Text; AttachmentContent: Text)
    begin
        EmbeddedZUGFeRDAttachmentName := AttachmentName;
        EmbeddedZUGFeRDAttachmentContent := AttachmentContent;
    end;


    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Export ZUGFeRD Document", OnAfterInsertApplicableHeaderTradeAgreement, '', false, false)]
    local procedure AddEmbeddedAttachmentOnAfterInsertApplicableHeaderTradeAgreement(var HeaderTradeAgreementElement: XmlElement)
    var
        Base64Convert: Codeunit "Base64 Convert";
        AdditionalReferencedDocumentElement: XmlElement;
        XmlNamespaceRAM: Text;
    begin
        if EmbeddedZUGFeRDAttachmentName = '' then
            exit;

        XmlNamespaceRAM := HeaderTradeAgreementElement.NamespaceUri();
        AdditionalReferencedDocumentElement := XmlElement.Create('AdditionalReferencedDocument', XmlNamespaceRAM);
        AdditionalReferencedDocumentElement.Add(XmlElement.Create('IssuerAssignedID', XmlNamespaceRAM, EmbeddedZUGFeRDAttachmentName));
        AdditionalReferencedDocumentElement.Add(XmlElement.Create('TypeCode', XmlNamespaceRAM, '916'));
        AdditionalReferencedDocumentElement.Add(XmlElement.Create('AttachmentBinaryObject', XmlNamespaceRAM,
            XmlAttribute.Create('mimeCode', 'text/csv'),
            XmlAttribute.Create('filename', EmbeddedZUGFeRDAttachmentName),
            Base64Convert.ToBase64(EmbeddedZUGFeRDAttachmentContent)));
        HeaderTradeAgreementElement.Add(AdditionalReferencedDocumentElement);
    end;


    /// <summary>
    /// Sets a file that report "ZUGFeRD Custom Sales Invoice" embeds into the PDF before the ZUGFeRD invoice.
    /// Bind this codeunit with BindSubscription before printing and unbind afterwards.
    /// </summary>
    /// <param name="AttachmentName">The name of the embedded file.</param>
    /// <param name="AttachmentContent">The content of the embedded file.</param>
    procedure SetAddedPdfAttachment(AttachmentName: Text; AttachmentContent: Text)
    begin
        AddedPdfAttachmentName := AttachmentName;
        AddedPdfAttachmentContent := AttachmentContent;
    end;


    /// <summary>
    /// Sets the password that report "ZUGFeRD Custom Sales Invoice" protects the PDF with.
    /// Bind this codeunit with BindSubscription before printing and unbind afterwards.
    /// </summary>
    /// <param name="NewPdfPassword">The password needed to open the PDF.</param>
    procedure SetPdfPassword(NewPdfPassword: SecretText)
    begin
        PdfPassword := NewPdfPassword;
    end;


    [EventSubscriber(ObjectType::Report, Report::"ZUGFeRD Custom Sales Invoice", OnBeforeAddXMLAttachment, '', false, false)]
    local procedure ChangePdfOnBeforeAddXMLAttachment(var RenderingPayload: JsonObject)
    var
        PDFDocument: Codeunit "PDF Document";
        TempBlob: Codeunit "Temp Blob";
        AttachmentOutStream: OutStream;
    begin
        if (AddedPdfAttachmentName = '') and PdfPassword.IsEmpty() then
            exit;

        PDFDocument.Initialize();
        if AddedPdfAttachmentName <> '' then begin
            TempBlob.CreateOutStream(AttachmentOutStream, TextEncoding::UTF8);
            AttachmentOutStream.WriteText(AddedPdfAttachmentContent);
            PDFDocument.AddAttachment(AddedPdfAttachmentName, Enum::"PDF Attach. Data Relationship"::Supplement, 'text/xml', TempBlob.CreateInStream(), AddedPdfAttachmentName, false);
        end;
        if not PdfPassword.IsEmpty() then
            PDFDocument.ProtectDocument(PdfPassword, PdfPassword);
        RenderingPayload := PDFDocument.ToJson(RenderingPayload);
    end;
}
