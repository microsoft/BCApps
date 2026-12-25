// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument.Test;

using Microsoft.CRM.Contact;
using Microsoft.eServices.EDocument;
using Microsoft.eServices.EDocument.Integration;
using Microsoft.Foundation.Reporting;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using System.Email;
using System.IO;
using System.TestLibraries.Email;


codeunit 139746 "E-Doc. Email Tests"
{

    Subtype = Test;
    TestPermissions = Disabled;
    TestType = IntegrationTest;
    Access = Internal;

    var
        TempAccount: Record "Email Account";
        Customer: Record Customer;
        Vendor: Record Vendor;
        EDocument: Record "E-Document";
        EDocumentService: Record "E-Document Service";
        EDocumentServiceStatus: Record "E-Document Service Status";
        EmailConnectorMock: Codeunit "Connector Mock";
        LibraryEDoc: Codeunit "Library - E-Document";
        LibrarySales: Codeunit "Library - Sales";
        LibraryUtility: Codeunit "Library - Utility";
        EDocImplState: Codeunit "E-Doc. Impl. State";
        EmailScenario: Codeunit "Email Scenario";
        Assert: Codeunit Assert;



    [Test]
    [HandlerFunctions('PostAndSendConfirmationHandler')]
    procedure TestPostAndSendFromSalesInvoice()
    var
        SalesHeader: Record "Sales Header";
        SentEmails: Record "Sent Email";
        Contact: Record Contact;
        DocumentSendingProfile: Record "Document Sending Profile";
        ReportSelections: Record "Report Selections";
        DataCompression: Codeunit "Data Compression";
        EmailMessage: Codeunit "Email Message";
        SalesInvoicePage: TestPage "Sales Invoice";
        Instream: InStream;
        EntryList: List of [Text];
    begin
        // [FEATURE] [E-Document] [Processing]
        // [SCENARIO] Create customer with document sending profile setup to use e-document workflow.
        // From sales invoice, invoke Post and Send action and verify that email is send with e-document attached.
        EDocument.DeleteAll();
        EDocumentServiceStatus.DeleteAll();
        EDocumentService.DeleteAll();
        DocumentSendingProfile.DeleteAll();
        BindSubscription(EDocImplState);

        LibraryEDoc.SetupStandardVAT();
        LibraryEDoc.SetupStandardSalesScenario(Customer, EDocumentService, Enum::"E-Document Format"::Mock, Enum::"Service Integration"::Mock);
        LibraryEDoc.SetupStandardPurchaseScenario(Vendor, EDocumentService, Enum::"E-Document Format"::Mock, Enum::"Service Integration"::Mock);
        EDocumentService.Modify();

        DocumentSendingProfile.FindLast();
        DocumentSendingProfile."E-Mail" := DocumentSendingProfile."E-Mail"::"Yes (Use Default Settings)";
        DocumentSendingProfile."E-Mail Attachment" := DocumentSendingProfile."E-Mail Attachment"::"PDF & E-Document";
        DocumentSendingProfile.Modify();

        EmailConnectorMock.Initialize();
        EmailConnectorMock.AddAccount(TempAccount);
        EmailScenario.SetDefaultEmailAccount(TempAccount);

        Customer."E-Mail" := 'Test123@example.com';
        Customer.Modify();

        Customer.GetPrimaryContact(Customer."No.", Contact); // Some localizations require contact to have email address
        if Contact."No." <> '' then begin
            Contact."E-Mail" := Customer."E-Mail";
            Contact.Modify();
        end;

        ReportSelections.SetRange("Report ID", 31018); // CZ localization report rendering requires specific layout: Bug 609737
        if ReportSelections.FindSet() then
            repeat
                ReportSelections.Validate("Email Body Layout Name", 'SalesInvoicewithAdvEmail.docx');
                ReportSelections.Modify();
            until ReportSelections.Next() = 0;

        LibraryEDoc.CreateSalesHeaderWithItem(Customer, SalesHeader, Enum::"Sales Document Type"::Invoice);
        SalesInvoicePage.OpenView();
        SalesInvoicePage.GoToRecord(SalesHeader);

        SalesInvoicePage.PostAndSend.Invoke();

        SentEmails.FindLast();
        EmailMessage.Get(SentEmails.GetMessageId());
        EmailMessage.Attachments_First();
        EmailMessage.Attachments_GetContent(Instream);

        DataCompression.OpenZipArchive(Instream, false);
        DataCompression.GetEntryList(EntryList);

        Assert.AreEqual(2, EntryList.Count(), 'Number of attachments in the email is not as expected.');
        Assert.IsTrue(EntryList.Get(1).Contains('.xml'), 'First attachment is not e-document.');
        Assert.IsTrue(EntryList.Get(2).Contains('.pdf'), 'Second attachment is not PDF document.');

        UnbindSubscription(EDocImplState);
    end;

    [Test]
    [HandlerFunctions('SelectSendingOptionsHandler')]
    procedure TestSendFromPostedSalesInvoice()
    var
        SalesHeader: Record "Sales Header";
        SentEmails: Record "Sent Email";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        DocumentSendingProfile: Record "Document Sending Profile";
        DataCompression: Codeunit "Data Compression";
        EmailMessage: Codeunit "Email Message";
        SalesInvoicePage: TestPage "Posted Sales Invoice";
        Instream: InStream;
        EntryList: List of [Text];
    begin
        // [FEATURE] [E-Document] [Processing]
        // [SCENARIO] Create customer with document sending profile setup to use e-document workflow.
        // From posted sales invoice, invoke Send action and verify that email is send with e-document attached.
        EDocument.DeleteAll();
        EDocumentServiceStatus.DeleteAll();
        EDocumentService.DeleteAll();
        DocumentSendingProfile.DeleteAll();
        BindSubscription(EDocImplState);

        LibraryEDoc.SetupStandardVAT();
        LibraryEDoc.SetupStandardSalesScenario(Customer, EDocumentService, Enum::"E-Document Format"::Mock, Enum::"Service Integration"::Mock);
        LibraryEDoc.SetupStandardPurchaseScenario(Vendor, EDocumentService, Enum::"E-Document Format"::Mock, Enum::"Service Integration"::Mock);
        EDocumentService.Modify();


        DocumentSendingProfile.FindLast();
        DocumentSendingProfile."Electronic Document" := DocumentSendingProfile."Electronic Document"::No;
        DocumentSendingProfile.Modify();

        EmailConnectorMock.Initialize();
        EmailConnectorMock.AddAccount(TempAccount);
        EmailScenario.SetDefaultEmailAccount(TempAccount);

        Customer."E-Mail" := 'Test123@example.com';
        Customer.Modify();

        LibraryEDoc.CreateSalesHeaderWithItem(Customer, SalesHeader, Enum::"Sales Document Type"::Invoice);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, false, true));
        SalesInvoicePage.OpenView();
        SalesInvoicePage.GoToRecord(SalesInvoiceHeader);

        DocumentSendingProfile.FindLast();
        DocumentSendingProfile."Electronic Document" := DocumentSendingProfile."Electronic Document"::"Extended E-Document Service Flow";
        DocumentSendingProfile."E-Mail" := DocumentSendingProfile."E-Mail"::"Yes (Use Default Settings)";
        DocumentSendingProfile."E-Mail Attachment" := DocumentSendingProfile."E-Mail Attachment"::"PDF & E-Document";
        DocumentSendingProfile.Modify();

        SalesInvoicePage.SendCustom.Invoke();

        SentEmails.FindLast();
        EmailMessage.Get(SentEmails.GetMessageId());
        EmailMessage.Attachments_First();
        EmailMessage.Attachments_GetContent(Instream);

        DataCompression.OpenZipArchive(Instream, false);
        DataCompression.GetEntryList(EntryList);

        Assert.AreEqual(2, EntryList.Count(), 'Number of attachments in the email is not as expected.');
        Assert.IsTrue(EntryList.Get(1).Contains('.xml'), 'First attachment is not e-document.');
        Assert.IsTrue(EntryList.Get(2).Contains('.pdf'), 'Second attachment is not PDF document.');

        UnbindSubscription(EDocImplState);
    end;

    [Test]
    [HandlerFunctions('SelectSendingOptionsHandler')]
    procedure AttachmentNameCanBeChangedBySubscriber()
    var
        EDocEmailNameSubscriber: Codeunit "E-Doc. Email Name Subscriber";
        AttachmentName: Text;
    begin
        // [FEATURE] [E-Document] [Processing]
        // [SCENARIO] A subscriber of OnCreateAttachmentNameOnBeforeNormalizeAttachmentName changes the base name of the e-mail attachment.
        // [GIVEN] A subscriber that returns the name 'Custom Name'
        EDocEmailNameSubscriber.SetAttachmentName('Custom Name');

        // [WHEN] The posted sales invoice is sent by e-mail with the e-document as attachment
        AttachmentName := SendPostedSalesInvoiceWithEDocumentAttachment(EDocEmailNameSubscriber);

        // [THEN] The attachment name is the name of the subscriber, followed by the extension of the e-document
        Assert.AreEqual('Custom Name' + EDocumentService.GetDefaultFileExtension(), AttachmentName, 'The attachment name was not changed by the subscriber.');
        Assert.AreEqual(EDocumentService.GetDefaultFileExtension(), EDocEmailNameSubscriber.GetCapturedOuterFileExtension(), 'The event did not receive the extension of the attachment.');
    end;

    [Test]
    [HandlerFunctions('SelectSendingOptionsHandler')]
    procedure AttachmentNameFallsBackToDefaultWhenSubscriberReturnsEmptyName()
    var
        EDocEmailNameSubscriber: Codeunit "E-Doc. Email Name Subscriber";
        AttachmentName: Text;
    begin
        // [FEATURE] [E-Document] [Processing]
        // [SCENARIO] An empty name returned by a subscriber is replaced by the default name.
        // [GIVEN] A subscriber that returns an empty name
        EDocEmailNameSubscriber.SetAttachmentName('  ');

        // [WHEN] The posted sales invoice is sent by e-mail with the e-document as attachment
        AttachmentName := SendPostedSalesInvoiceWithEDocumentAttachment(EDocEmailNameSubscriber);

        // [THEN] The attachment name is the default name, followed by the extension of the e-document
        Assert.AreNotEqual('', EDocEmailNameSubscriber.GetCapturedDefaultName(), 'The event did not receive a default name.');
        Assert.AreEqual(EDocEmailNameSubscriber.GetCapturedDefaultName() + EDocumentService.GetDefaultFileExtension(), AttachmentName, 'The attachment name did not fall back to the default name.');
    end;

    [Test]
    [HandlerFunctions('SelectSendingOptionsHandler')]
    procedure AttachmentNameExtensionIsNotDuplicated()
    var
        EDocEmailNameSubscriber: Codeunit "E-Doc. Email Name Subscriber";
        AttachmentName: Text;
    begin
        // [FEATURE] [E-Document] [Processing]
        // [SCENARIO] An extension that a subscriber appends to the name is not added a second time.
        // [GIVEN] A subscriber that returns a name that already ends with the extension of the e-document
        EDocEmailNameSubscriber.SetAttachmentName('Custom Name' + UpperCase(EDocumentService.GetDefaultFileExtension()));

        // [WHEN] The posted sales invoice is sent by e-mail with the e-document as attachment
        AttachmentName := SendPostedSalesInvoiceWithEDocumentAttachment(EDocEmailNameSubscriber);

        // [THEN] The attachment name has the extension once
        Assert.AreEqual('Custom Name' + EDocumentService.GetDefaultFileExtension(), AttachmentName, 'The extension was added twice or changed.');
    end;

    [Test]
    [HandlerFunctions('SelectSendingOptionsHandler')]
    procedure AttachmentNameInvalidFileNameCharactersAreRemoved()
    var
        EDocEmailNameSubscriber: Codeunit "E-Doc. Email Name Subscriber";
        AttachmentName: Text;
    begin
        // [FEATURE] [E-Document] [Processing]
        // [SCENARIO] Characters that are not allowed in file names are removed from the name of a subscriber.
        // [GIVEN] A subscriber that returns a name with a slash
        EDocEmailNameSubscriber.SetAttachmentName('Custom/Name');

        // [WHEN] The posted sales invoice is sent by e-mail with the e-document as attachment
        AttachmentName := SendPostedSalesInvoiceWithEDocumentAttachment(EDocEmailNameSubscriber);

        // [THEN] The slash is removed from the attachment name
        Assert.AreEqual('CustomName' + EDocumentService.GetDefaultFileExtension(), AttachmentName, 'Invalid file name characters were not removed.');
    end;

    [Test]
    [HandlerFunctions('SelectSendingOptionsHandler')]
    procedure AttachmentNameInvalidCharacterDoesNotHideExtension()
    var
        EDocEmailNameSubscriber: Codeunit "E-Doc. Email Name Subscriber";
        AttachmentName: Text;
    begin
        // [FEATURE] [E-Document] [Processing]
        // [SCENARIO] An invalid character after the extension does not lead to a duplicated extension.
        // [GIVEN] A subscriber that returns a name that ends with the extension of the e-document followed by a slash
        EDocEmailNameSubscriber.SetAttachmentName('Custom' + EDocumentService.GetDefaultFileExtension() + '/');

        // [WHEN] The posted sales invoice is sent by e-mail with the e-document as attachment
        AttachmentName := SendPostedSalesInvoiceWithEDocumentAttachment(EDocEmailNameSubscriber);

        // [THEN] The attachment name has the extension once
        Assert.AreEqual('Custom' + EDocumentService.GetDefaultFileExtension(), AttachmentName, 'The extension was duplicated.');
    end;

    [Test]
    [HandlerFunctions('SelectSendingOptionsHandler')]
    procedure AttachmentNameIsNotChangedWhenSubscriberKeepsDefault()
    var
        EDocEmailNameSubscriber: Codeunit "E-Doc. Email Name Subscriber";
        AttachmentName: Text;
    begin
        // [FEATURE] [E-Document] [Processing]
        // [SCENARIO] The default name is used as it is when no subscriber changes it.
        // [GIVEN] A subscriber that does not change the name
        EDocEmailNameSubscriber.SetKeepDefaultName();

        // [WHEN] The posted sales invoice is sent by e-mail with the e-document as attachment
        AttachmentName := SendPostedSalesInvoiceWithEDocumentAttachment(EDocEmailNameSubscriber);

        // [THEN] The attachment name is the default name followed by the extension of the e-document
        Assert.AreEqual(EDocEmailNameSubscriber.GetCapturedDefaultName() + EDocumentService.GetDefaultFileExtension(), AttachmentName, 'The default name was changed.');
    end;

    [Test]
    [HandlerFunctions('SelectSendingOptionsHandler')]
    procedure DefaultAttachmentNameKeepsDocumentNoEndingWithExtension()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        EmailMessage: Codeunit "Email Message";
        ReportDistributionManagement: Codeunit "Report Distribution Management";
        PostingNo: Code[20];
        ExpectedName: Text;
    begin
        // [FEATURE] [E-Document] [Processing]
        // [SCENARIO] Without a subscriber the default name keeps a document number that ends with the extension of the e-document.
        // [GIVEN] A posted sales invoice with a number that ends with ".XML" and no subscriber that changes the name
        PostingNo := CopyStr(LibraryUtility.GenerateGUID() + EDocumentService.GetDefaultFileExtension(), 1, MaxStrLen(PostingNo));

        // [WHEN] The posted sales invoice is sent by e-mail with the e-document as attachment
        SendPostedSalesInvoice(SalesInvoiceHeader, EmailMessage, PostingNo, Enum::"Document Sending Profile Attachment Type"::"E-Document");

        // [THEN] The attachment name consists of the document type, the complete document number and the extension
        Assert.AreEqual(PostingNo, SalesInvoiceHeader."No.", 'The invoice was posted with a different number.');
        ExpectedName := ReportDistributionManagement.GetFullDocumentTypeText(SalesInvoiceHeader) + ' ' + PostingNo + EDocumentService.GetDefaultFileExtension();
        Assert.AreEqual(ExpectedName, EmailMessage.Attachments_GetName(), 'The default name was changed.');
    end;

    [Test]
    [HandlerFunctions('SelectSendingOptionsHandler')]
    procedure AttachmentNameFallsBackToDefaultWhenOnlyExtensionIsLeft()
    var
        EDocEmailNameSubscriber: Codeunit "E-Doc. Email Name Subscriber";
        AttachmentName: Text;
    begin
        // [FEATURE] [E-Document] [Processing]
        // [SCENARIO] A name that only consists of invalid characters and the extension is replaced by the default name.
        // [GIVEN] A subscriber that returns a slash followed by the extension of the e-document
        EDocEmailNameSubscriber.SetAttachmentName('/' + EDocumentService.GetDefaultFileExtension());

        // [WHEN] The posted sales invoice is sent by e-mail with the e-document as attachment
        AttachmentName := SendPostedSalesInvoiceWithEDocumentAttachment(EDocEmailNameSubscriber);

        // [THEN] The attachment name is the default name, followed by the extension of the e-document
        Assert.AreEqual(EDocEmailNameSubscriber.GetCapturedDefaultName() + EDocumentService.GetDefaultFileExtension(), AttachmentName, 'The attachment name did not fall back to the default name.');
    end;

    [Test]
    [HandlerFunctions('SelectSendingOptionsHandler')]
    procedure ZipAttachmentAndEntriesUseNameWithoutDuplicatedExtension()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        DataCompression: Codeunit "Data Compression";
        EDocEmailNameSubscriber: Codeunit "E-Doc. Email Name Subscriber";
        EmailMessage: Codeunit "Email Message";
        InStream: InStream;
        EntryList: List of [Text];
    begin
        // [FEATURE] [E-Document] [Processing]
        // [SCENARIO] The normalized name is used for the ZIP attachment and for the files in it.
        // [GIVEN] A subscriber that returns a name that ends with the extension of the e-document followed by a slash
        EDocEmailNameSubscriber.SetAttachmentName('Custom' + EDocumentService.GetDefaultFileExtension() + '/');

        // [WHEN] The posted sales invoice is sent by e-mail with the PDF and the e-document as attachment
        BindSubscription(EDocEmailNameSubscriber);
        SendPostedSalesInvoice(SalesInvoiceHeader, EmailMessage, '', Enum::"Document Sending Profile Attachment Type"::"PDF & E-Document");
        UnbindSubscription(EDocEmailNameSubscriber);

        // [THEN] The ZIP file, the e-document and the PDF have the name of the subscriber and one extension
        Assert.AreEqual('.zip', EDocEmailNameSubscriber.GetCapturedOuterFileExtension(), 'The event did not receive the extension of the ZIP file.');
        Assert.AreEqual('Custom.zip', EmailMessage.Attachments_GetName(), 'The name of the ZIP file is wrong.');
        EmailMessage.Attachments_GetContent(InStream);
        DataCompression.OpenZipArchive(InStream, false);
        DataCompression.GetEntryList(EntryList);
        Assert.AreEqual(2, EntryList.Count(), 'Number of files in the ZIP file is not as expected.');
        Assert.AreEqual('Custom' + EDocumentService.GetDefaultFileExtension(), EntryList.Get(1), 'The name of the e-document in the ZIP file is wrong.');
        Assert.AreEqual('Custom.pdf', EntryList.Get(2), 'The name of the PDF in the ZIP file is wrong.');
    end;

    local procedure SendPostedSalesInvoiceWithEDocumentAttachment(var EDocEmailNameSubscriber: Codeunit "E-Doc. Email Name Subscriber"): Text
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        EmailMessage: Codeunit "Email Message";
    begin
        BindSubscription(EDocEmailNameSubscriber);
        SendPostedSalesInvoice(SalesInvoiceHeader, EmailMessage, '', Enum::"Document Sending Profile Attachment Type"::"E-Document");
        UnbindSubscription(EDocEmailNameSubscriber);
        exit(EmailMessage.Attachments_GetName());
    end;

    local procedure SendPostedSalesInvoice(var SalesInvoiceHeader: Record "Sales Invoice Header"; var EmailMessage: Codeunit "Email Message"; PostingNo: Code[20]; AttachmentType: Enum "Document Sending Profile Attachment Type")
    var
        SalesHeader: Record "Sales Header";
        SentEmails: Record "Sent Email";
        DocumentSendingProfile: Record "Document Sending Profile";
        PostedSalesInvoicePage: TestPage "Posted Sales Invoice";
    begin
        EDocument.DeleteAll();
        EDocumentServiceStatus.DeleteAll();
        EDocumentService.DeleteAll();
        DocumentSendingProfile.DeleteAll();
        BindSubscription(EDocImplState);

        LibraryEDoc.SetupStandardVAT();
        LibraryEDoc.SetupStandardSalesScenario(Customer, EDocumentService, Enum::"E-Document Format"::Mock, Enum::"Service Integration"::Mock);
        LibraryEDoc.SetupStandardPurchaseScenario(Vendor, EDocumentService, Enum::"E-Document Format"::Mock, Enum::"Service Integration"::Mock);
        EDocumentService.Modify();

        DocumentSendingProfile.FindLast();
        DocumentSendingProfile."Electronic Document" := DocumentSendingProfile."Electronic Document"::No;
        DocumentSendingProfile.Modify();

        EmailConnectorMock.Initialize();
        EmailConnectorMock.AddAccount(TempAccount);
        EmailScenario.SetDefaultEmailAccount(TempAccount);

        Customer."E-Mail" := 'Test123@example.com';
        Customer.Modify();

        LibraryEDoc.CreateSalesHeaderWithItem(Customer, SalesHeader, Enum::"Sales Document Type"::Invoice);
        if PostingNo <> '' then begin
            SalesHeader."Posting No." := PostingNo;
            SalesHeader.Modify();
        end;
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, false, true));
        PostedSalesInvoicePage.OpenView();
        PostedSalesInvoicePage.GoToRecord(SalesInvoiceHeader);

        DocumentSendingProfile.FindLast();
        DocumentSendingProfile."Electronic Document" := DocumentSendingProfile."Electronic Document"::"Extended E-Document Service Flow";
        DocumentSendingProfile."E-Mail" := DocumentSendingProfile."E-Mail"::"Yes (Use Default Settings)";
        DocumentSendingProfile."E-Mail Attachment" := AttachmentType;
        DocumentSendingProfile.Modify();

        PostedSalesInvoicePage.SendCustom.Invoke();

        SentEmails.FindLast();
        EmailMessage.Get(SentEmails.GetMessageId());
        EmailMessage.Attachments_First();
        UnbindSubscription(EDocImplState);
    end;

    [ModalPageHandler]
    procedure PostAndSendConfirmationHandler(var PostAndSendConfirmation: TestPage "Post and Send Confirmation")
    begin
        PostAndSendConfirmation.Yes().Invoke();
    end;

    [ModalPageHandler]
    procedure SelectSendingOptionsHandler(var SelectSendingOptions: TestPage "Select Sending Options")
    begin
        SelectSendingOptions.OK().Invoke();
    end;




}
