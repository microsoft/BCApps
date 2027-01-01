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
using System.Automation;
using System.Email;
using System.IO;
using System.TestLibraries.Email;
using System.Utilities;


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
        EDocImplState: Codeunit "E-Doc. Impl. State";
        EmailScenario: Codeunit "Email Scenario";
        Assert: Codeunit Assert;
        ServiceExportContentTxt: Label '<Service>%1</Service>', Locked = true;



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
    procedure TestSendAfterRecreateWithOtherServiceAttachesOnlySelectedFlowServices()
    begin
        VerifyEmailAttachmentAfterWorkflowChange(true);
    end;

    [Test]
    [HandlerFunctions('SelectSendingOptionsHandler')]
    procedure TestWorkflowEmailUsesStoredWorkflowAfterProfileChanges()
    begin
        VerifyEmailAttachmentAfterWorkflowChange(false);
    end;

    local procedure VerifyEmailAttachmentAfterWorkflowChange(ManualSend: Boolean)
    var
        SalesHeader: Record "Sales Header";
        SentEmails: Record "Sent Email";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        DocumentSendingProfile: Record "Document Sending Profile";
        OtherDocumentSendingProfile: Record "Document Sending Profile";
        OtherEDocumentService: Record "E-Document Service";
        WorkflowStepInstance: Record "Workflow Step Instance";
        EDocExport: Codeunit "E-Doc. Export";
        EDocumentWorkflowProcessing: Codeunit "E-Document WorkFlow Processing";
        DataCompression: Codeunit "Data Compression";
        EmailMessage: Codeunit "Email Message";
        AttachmentBlob: Codeunit "Temp Blob";
        EDocumentRef: RecordRef;
        SalesInvoicePage: TestPage "Posted Sales Invoice";
        Instream: InStream;
        AttachmentOutstream: OutStream;
        EntryList: List of [Text];
        AttachmentContent: Text;
        ExpectedServiceCode: Code[20];
    begin
        // [FEATURE] [E-Document] [Processing]
        // [SCENARIO] E-document is exported by the flow service and recreated with a service outside the flow.
        // Sending by email with E-Document attachment must only attach the export of the selected flow's service.
        EDocument.DeleteAll();
        EDocumentServiceStatus.DeleteAll();
        EDocumentService.DeleteAll();
        DocumentSendingProfile.DeleteAll();
        BindSubscription(EDocImplState);

        // [GIVEN] Flow with service A on the customer's document sending profile and a service B not in the flow
        LibraryEDoc.SetupStandardVAT();
        LibraryEDoc.SetupStandardSalesScenario(Customer, EDocumentService, Enum::"E-Document Format"::Mock, Enum::"Service Integration"::Mock);
        OtherEDocumentService.Get(LibraryEDoc.CreateService(Enum::"E-Document Format"::Mock, Enum::"Service Integration"::Mock));

        DocumentSendingProfile.FindLast();
        DocumentSendingProfile."Electronic Document" := DocumentSendingProfile."Electronic Document"::No;
        DocumentSendingProfile.Modify();

        EmailConnectorMock.Initialize();
        EmailConnectorMock.AddAccount(TempAccount);
        EmailScenario.SetDefaultEmailAccount(TempAccount);

        LibraryEDoc.CreateSalesHeaderWithItem(Customer, SalesHeader, Enum::"Sales Document Type"::Invoice);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, false, true));

        DocumentSendingProfile.FindLast();
        DocumentSendingProfile."Electronic Document" := DocumentSendingProfile."Electronic Document"::"Extended E-Document Service Flow";
        DocumentSendingProfile."E-Mail" := DocumentSendingProfile."E-Mail"::"Yes (Use Default Settings)";
        DocumentSendingProfile."E-Mail Attachment" := DocumentSendingProfile."E-Mail Attachment"::"PDF & E-Document";
        DocumentSendingProfile.Modify();

        // [GIVEN] E-document is created and exported with service A
        SalesInvoicePage.OpenView();
        SalesInvoicePage.GoToRecord(SalesInvoiceHeader);
        SalesInvoicePage.SendCustom.Invoke();
        SalesInvoicePage.Close();

        // [GIVEN] Workflow has completed and the e-document is recreated with service B
        EDocument.FindLast();
        EDocument."Workflow Step Instance ID" := CreateGuid();
        EDocument.Modify();
        EDocExport.Recreate(EDocument, OtherEDocumentService);
        InsertServiceExport(EDocumentService);
        InsertServiceExport(OtherEDocumentService);

        LibraryEDoc.CreateDocSendingProfile(OtherDocumentSendingProfile);
        DocumentSendingProfile."Electronic Service Flow" := LibraryEDoc.CreateFlowWithService(OtherDocumentSendingProfile.Code, OtherEDocumentService.Code);
        DocumentSendingProfile.Modify();
        Assert.AreNotEqual(EDocument."Workflow Code", DocumentSendingProfile."Electronic Service Flow", 'The selected and stored workflows must differ.');

        if ManualSend then begin
            ExpectedServiceCode := OtherEDocumentService.Code;
            SalesInvoicePage.OpenView();
            SalesInvoicePage.GoToRecord(SalesInvoiceHeader);
            SalesInvoicePage.SendCustom.Invoke();
            SalesInvoicePage.Close();
        end else begin
            ExpectedServiceCode := EDocumentService.Code;
            WorkflowStepInstance.ID := EDocument."Workflow Step Instance ID";
            WorkflowStepInstance."Workflow Code" := EDocument."Workflow Code";
            EDocumentRef.GetTable(EDocument);
            EDocumentWorkflowProcessing.SendEDocFromEmail(EDocumentRef, WorkflowStepInstance, Enum::"Document Sending Profile Attachment Type"::"PDF & E-Document");
        end;

        SentEmails.FindLast();
        EmailMessage.Get(SentEmails.GetMessageId());
        EmailMessage.Attachments_First();
        EmailMessage.Attachments_GetContent(Instream);

        DataCompression.OpenZipArchive(Instream, false);
        DataCompression.GetEntryList(EntryList);

        Assert.AreEqual(2, EntryList.Count(), 'Only the e-document of the selected flow service and the PDF must be attached.');
        Assert.IsTrue(EntryList.Get(1).Contains('.xml'), 'First attachment is not e-document.');
        Assert.IsTrue(EntryList.Get(2).Contains('.pdf'), 'Second attachment is not PDF document.');

        AttachmentBlob.CreateOutStream(AttachmentOutstream, TextEncoding::UTF8);
        DataCompression.ExtractEntry(EntryList.Get(1), AttachmentOutstream);
        DataCompression.CloseZipArchive();
        AttachmentBlob.CreateInStream(Instream, TextEncoding::UTF8);
        Instream.ReadText(AttachmentContent);
        Assert.AreEqual(StrSubstNo(ServiceExportContentTxt, ExpectedServiceCode), AttachmentContent, 'The attachment must contain the export of the expected workflow service.');

        UnbindSubscription(EDocImplState);
    end;

    local procedure InsertServiceExport(Service: Record "E-Document Service")
    var
        EDocumentLog: Codeunit "E-Document Log";
    begin
        EDocumentLog.SetFields(EDocument, Service);
        EDocumentLog.SetBlob('export.xml', Enum::"E-Doc. File Format"::XML, StrSubstNo(ServiceExportContentTxt, Service.Code));
        EDocumentLog.InsertLog(Enum::"E-Document Service Status"::Exported);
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
