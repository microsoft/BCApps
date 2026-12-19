// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.EServices.EDocumentConnector.Logiq;

using Microsoft.eServices.EDocument;
using Microsoft.eServices.EDocument.Integration;
using Microsoft.eServices.EDocument.Service;
using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.Company;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using System.Threading;
using System.Utilities;

codeunit 139780 "Integration Tests"
{

    Subtype = Test;
    TestType = IntegrationTest;
    RequiredTestIsolation = Disabled;
    Permissions = tabledata "Logiq Connection Setup" = rimd,
                  tabledata "Logiq Connection User Setup" = rimd,
                  tabledata "E-Document" = rd;
    TestHttpRequestPolicy = AllowOutboundFromHandler;

    [Test]
    [HandlerFunctions('HttpSubmitHandler')]
    procedure CreateLogiqUserSetup()
    var
        ConnectionUserSetup: Record "Logiq Connection User Setup";
    begin
        this.Initialize(false);

        //[When] Change password in Connection User Setup page
        this.EnterUserCredentials();

        //[Then] Check if access token is updated correctly
        ConnectionUserSetup.Get(UserId());
        this.Assert.AreNotEqual('', ConnectionUserSetup."Access Token - Key", 'Access token is not updated');
        this.Assert.AreNotEqual('', ConnectionUserSetup."Refresh Token - Key", 'Refresh token is not updated');
        this.Assert.AreNotEqual(0DT, ConnectionUserSetup."Access Token Expiration", 'Access token expiration date time is not updated');
        this.Assert.AreNotEqual(0DT, ConnectionUserSetup."Refresh Token Expiration", 'Refresh token expiration date time is not updated');

        this.TearDown();
    end;

    [Test]
    [HandlerFunctions('HttpSubmitHandler')]
    procedure ChangeLogiqCredentials()
    var
        ConnectionUserSetup: Record "Logiq Connection User Setup";
        OldAccessTokenExpires: DateTime;
        OldRefreshTokenExpires: DateTime;
    begin
        this.Initialize(true);
        //[Given] Get old tokens expiration date time
        ConnectionUserSetup.Get(UserId());
        OldAccessTokenExpires := ConnectionUserSetup."Access Token Expiration";
        OldRefreshTokenExpires := ConnectionUserSetup."Refresh Token Expiration";

        //[When] Change password in Connection User Setup page
        this.EnterUserCredentials();

        //[Then] Check if access token is updated correctly
        ConnectionUserSetup.Get(UserId());
        this.Assert.AreNotEqual(OldAccessTokenExpires, ConnectionUserSetup."Access Token Expiration", 'Access token expiration date time is not updated');
        this.Assert.AreNotEqual(OldRefreshTokenExpires, ConnectionUserSetup."Refresh Token Expiration", 'Refresh token expiration date time is not updated');

        this.TearDown();
    end;

    [Test]
    procedure DeleteLogiqUserSetup()
    var
        ConnectionUserSetup: Record "Logiq Connection User Setup";
        OldAccessTokenGuid: Guid;
        OldRefreshTokenGuid: Guid;
    begin
        this.Initialize(true);

        //[Given] Delete
        ConnectionUserSetup.Get(UserId());
        OldAccessTokenGuid := ConnectionUserSetup."Access Token - Key";
        OldRefreshTokenGuid := ConnectionUserSetup."Refresh Token - Key";

        //[When] Delete Connection User Setup page
        ConnectionUserSetup.Delete(true);

        //[Then] Check if access tokens were deleted
        this.Assert.AreEqual(false, IsolatedStorage.Contains(OldAccessTokenGuid), 'Access token is not deleted');
        this.Assert.AreEqual(false, IsolatedStorage.Contains(OldRefreshTokenGuid), 'Refresh token is not deleted');

        this.TearDown();
    end;

    [Test]
    [HandlerFunctions('HttpSubmitHandler')]
    procedure SendDocumentToLogiq()
    var
        EDocument: Record "E-Document";
        JobQueueEntry: Record "Job Queue Entry";
        EDocumentPage: TestPage "E-Document";
    begin
        this.Initialize(true);

        // [Given] Team member 
        LibraryPermission.SetTeamMember();

        // [When] Post an invoice and E-Document is created
        this.LibraryEDocument.PostInvoice(this.Customer);
        EDocument.FindLast();
        LibraryEDocument.RunEDocumentJobQueue(EDocument);

        // [Then] Re-query the record to get updated information
        EDocument.FindLast();
        // [Then] Check if external document ID is updated correctly
        this.Assert.AreEqual(this.GetMockDocumentId(), EDocument."Logiq External Document Id", 'Document ID is not correct');

        EDocumentPage.OpenView();
        EDocumentPage.GoToRecord(EDocument);

        //[Then] Check if e-document status is processed and e-document service status is "Pending Response"
        this.Assert.AreEqual(Format(EDocument.Status::"In Progress"), EDocumentPage."Electronic Document Status".Value(), 'E-Document status is not correct');
        VerifyOutboundFactboxValuesForSingleService(EDocument, Enum::"E-Document Service Status"::"Pending Response", 2);
        this.Assert.AreEqual('1', EDocumentPage."Outbound E-Doc. Factbox".HttpLog.Value(), this.IncorrectValueErr);

        EDocumentPage.Close();
        //[When] Get the document status
        this.SetReturnedStatus(DocumentStatus::Distributed);
        JobQueueEntry.FindJobQueueEntry(JobQueueEntry."Object Type to Run"::Codeunit, Codeunit::"E-Document Get Response");
        LibraryJobQueue.RunJobQueueDispatcher(JobQueueEntry);

        EDocument.FindLast();
        EDocumentPage.OpenView();
        EDocumentPage.GoToRecord(EDocument);

        //[Then] Check if status is updated correctly
        this.Assert.AreEqual(Format(EDocument.Status::Processed), EDocumentPage."Electronic Document Status".Value(), 'E-Document status is not correct');
        VerifyOutboundFactboxValuesForSingleService(EDocument, Enum::"E-Document Service Status"::Sent, 3);
        this.Assert.AreEqual('2', EDocumentPage."Outbound E-Doc. Factbox".HttpLog.Value(), this.IncorrectValueErr);

        // [Then] Check if E-Document Errors and Warnings has correct status
        this.Assert.AreEqual('', EDocumentPage.ErrorMessagesPart."Message Type".Value(), this.IncorrectValueErr);
        this.Assert.AreEqual('', EDocumentPage.ErrorMessagesPart.Description.Value(), this.IncorrectValueErr);
        EDocumentPage.Close();

        this.TearDown();
    end;

    [Test]
    [HandlerFunctions('HttpSubmitHandler')]
    procedure SendDocumentToLogiqInProgress()
    var
        EDocument: Record "E-Document";
        EDocumentServiceStatus: Record "E-Document Service Status";
        JobQueueEntry: Record "Job Queue Entry";
        EDocumentPage: TestPage "E-Document";
    begin
        this.Initialize(true);

        //[When] Post an invoice and E-Document is created
        this.LibraryEDocument.PostInvoice(this.Customer);
        EDocument.FindLast();
        LibraryEDocument.RunEDocumentJobQueue(EDocument);

        //[Then] Re-query the record to get updated information
        EDocument.FindLast();
        EDocumentPage.OpenView();
        EDocumentPage.GoToRecord(EDocument);

        //[Then] Check if external document ID is updated correctly
        this.Assert.AreEqual(this.GetMockDocumentId(), EDocument."Logiq External Document Id", 'Document ID is not correct');

        //[Then] Check if e-document status is in progress and e-document service status is pending response
        this.Assert.AreEqual(Format(EDocument.Status::"In Progress"), EDocumentPage."Electronic Document Status".Value(), 'E-Document status is not correct');
        VerifyOutboundFactboxValuesForSingleService(EDocument, Enum::"E-Document Service Status"::"Pending Response", 2);
        this.Assert.AreEqual('1', EDocumentPage."Outbound E-Doc. Factbox".HttpLog.Value(), this.IncorrectValueErr);
        EDocumentPage.Close();

        //[When] Get the failed document status
        this.SetReturnedStatus(DocumentStatus::Received);
        JobQueueEntry.FindJobQueueEntry(JobQueueEntry."Object Type to Run"::Codeunit, Codeunit::"E-Document Get Response");
        LibraryJobQueue.RunJobQueueDispatcher(JobQueueEntry);

        EDocument.FindLast();
        EDocumentPage.OpenView();
        EDocumentPage.GoToRecord(EDocument);

        //[Then] Check if status is updated correctly
        this.Assert.AreEqual(Format(EDocument.Status::"In Progress"), EDocumentPage."Electronic Document Status".Value(), 'E-Document status is not correct');
        VerifyOutboundFactboxValuesForSingleService(EDocument, Enum::"E-Document Service Status"::"Pending Response", 3);
        this.Assert.AreEqual('2', EDocumentPage."Outbound E-Doc. Factbox".HttpLog.Value(), this.IncorrectValueErr);

        // Tear down
        EDocumentServiceStatus.Get(EDocument."Entry No", EDocumentService.Code);
        EDocumentServiceStatus.Delete();

        this.TearDown();
    end;

    [Test]
    [HandlerFunctions('HttpSubmitHandler')]
    procedure SendDocumentToLogiqFailed()
    var
        EDocument: Record "E-Document";
        JobQueueEntry: Record "Job Queue Entry";
        EDocumentPage: TestPage "E-Document";
    begin
        this.Initialize(true);

        //[When] Post an invoice and E-Document is created
        this.LibraryEDocument.PostInvoice(this.Customer);
        EDocument.FindLast();
        LibraryEDocument.RunEDocumentJobQueue(EDocument);

        //[Then] re-query the record to get updated information
        EDocument.FindLast();
        EDocumentPage.OpenView();
        EDocumentPage.GoToRecord(EDocument);

        //[Then] Check if external document ID is updated correctly
        this.Assert.AreEqual(this.GetMockDocumentId(), EDocument."Logiq External Document Id", 'Document ID is not correct');

        //[Then] Check if e-document status is in progress and e-document service status is pending response
        this.Assert.AreEqual(Format(EDocument.Status::"In Progress"), EDocumentPage."Electronic Document Status".Value(), 'E-Document status is not correct');
        VerifyOutboundFactboxValuesForSingleService(EDocument, Enum::"E-Document Service Status"::"Pending Response", 2);
        this.Assert.AreEqual('1', EDocumentPage."Outbound E-Doc. Factbox".HttpLog.Value(), this.IncorrectValueErr);
        EDocumentPage.Close();

        //[When] Get the failed document status
        this.SetReturnedStatus(DocumentStatus::Failed);
        JobQueueEntry.FindJobQueueEntry(JobQueueEntry."Object Type to Run"::Codeunit, Codeunit::"E-Document Get Response");
        LibraryJobQueue.RunJobQueueDispatcher(JobQueueEntry);

        //[Then] re-query the record to get updated information
        EDocument.FindLast();
        EDocumentPage.OpenView();
        EDocumentPage.GoToRecord(EDocument);

        //[Then] Check if status is updated correctly
        this.Assert.AreEqual(Format(EDocument.Status::Error), EDocumentPage."Electronic Document Status".Value(), 'E-Document status is not correct');
        VerifyOutboundFactboxValuesForSingleService(EDocument, Enum::"E-Document Service Status"::"Sending Error", 3);
        this.Assert.AreEqual('2', EDocumentPage."Outbound E-Doc. Factbox".HttpLog.Value(), this.IncorrectValueErr);

        // [Then] Check if E-Document Errors and Warnings has correct status
        this.Assert.AreEqual('Error', EDocumentPage.ErrorMessagesPart."Message Type".Value(), this.IncorrectValueErr);
        this.Assert.AreEqual('Logiq rejected the sent file', EDocumentPage.ErrorMessagesPart.Description.Value(), this.IncorrectValueErr);
        EDocumentPage.Close();

        this.TearDown();
    end;

    [Test]
    [HandlerFunctions('ServerDownHandler')]
    procedure SendDocumentToLogiqServerDown()
    var
        EDocument: Record "E-Document";
        EDocumentPage: TestPage "E-Document";
    begin
        this.Initialize(true);

        //[When] Post an invoice and E-Document is created
        this.LibraryEDocument.PostInvoice(this.Customer);
        EDocument.FindLast();
        LibraryEDocument.RunEDocumentJobQueue(EDocument);

        //[Then] re-query the record to get updated information
        EDocument.FindLast();
        EDocumentPage.OpenView();
        EDocumentPage.GoToRecord(EDocument);

        //[Then] Check if external document ID is empty
        this.Assert.AreEqual('', EDocument."Logiq External Document Id", 'Document ID is not correct');

        //[Then] Check if e-document status is error and e-document service status is sending error
        this.Assert.AreEqual(Format(EDocument.Status::Error), EDocumentPage."Electronic Document Status".Value(), 'E-Document status is not correct');
        VerifyOutboundFactboxValuesForSingleService(EDocument, Enum::"E-Document Service Status"::"Sending Error", 2);
        this.Assert.AreEqual('1', EDocumentPage."Outbound E-Doc. Factbox".HttpLog.Value(), this.IncorrectValueErr);

        //[Then] Check if correct error is shown in E-Document page
        this.Assert.AreEqual('Error', EDocumentPage.ErrorMessagesPart."Message Type".Value(), 'Error message type is not correct');
        this.Assert.AreEqual('Sending document failed with HTTP Status code 500. Error message: Internal Server Error', EDocumentPage.ErrorMessagesPart.Description.Value(), 'Error message is not correct');

        this.TearDown();
    end;

    [Test]
    [HandlerFunctions('DownloadSingleDocumentHandler')]
    procedure DownloadOneDocument()
    var
        EDocument: Record "E-Document";
        PurchaseHeader: Record "Purchase Header";
        EDocServicePage: TestPage "E-Document Service";
    begin
        this.Initialize(true);

        //[Then] Open E-Doc page and receive file
        EDocServicePage.OpenView();
        EDocServicePage.GoToRecord(this.EDocumentService);
        EDocServicePage.Receive.Invoke();
        EDocServicePage.Close();

        //[Then] Assert that e-document is created
        this.Assert.TableIsNotEmpty(Database::"E-Document");

        //[Then] Assert that we have Purchase Invoice created
        EDocument.FindLast();
        PurchaseHeader.Get(EDocument."Document Record ID");
        this.Assert.AreEqual(this.Vendor."No.", PurchaseHeader."Buy-from Vendor No.", 'Wrong Vendor');

        this.TearDown();
    end;

    [Test]
    [HandlerFunctions('DownloadNoDocumentsHandler')]
    procedure DownloadNoDocumentsReturns204()
    var
        EDocument: Record "E-Document";
        EDocServicePage: TestPage "E-Document Service";
    begin
        // Bug 623004: Logiq's /listfiles endpoint returns 204 No Content with
        // an empty body when there are no files. The connector must treat that
        // as "no documents" rather than failing while parsing an empty JSON.
        this.Initialize(true);

        //[Then] Open E-Doc page and invoke Receive against an empty response
        EDocServicePage.OpenView();
        EDocServicePage.GoToRecord(this.EDocumentService);
        EDocServicePage.Receive.Invoke();
        EDocServicePage.Close();

        //[Then] No E-Document is created and no error is raised
        EDocument.SetRange(Direction, EDocument.Direction::Incoming);
        this.Assert.RecordIsEmpty(EDocument);

        this.TearDown();
    end;

    [Test]
    [HandlerFunctions('DownloadMultipleDocumentsHandler')]
    procedure DownloadMultipleDocuments()
    var
        EDocument: Record "E-Document";
        PurchaseHeader: Record "Purchase Header";
        EDocServicePage: TestPage "E-Document Service";
    begin
        this.Initialize(true);

        //[Then] Open E-Doc page and receive 2 files
        EDocServicePage.OpenView();
        EDocServicePage.GoToRecord(this.EDocumentService);
        EDocServicePage.Receive.Invoke();
        EDocServicePage.Close();

        //[Then] Assert that 2 e-documents are created
        EDocument.FindSet();
        this.Assert.AreEqual(2, EDocument.Count, 'Not all documents were downloaded');

        //[Then] Assert that we have Purchase Invoices created
        repeat
            PurchaseHeader.Get(EDocument."Document Record ID");
            this.Assert.AreEqual(this.Vendor."No.", PurchaseHeader."Buy-from Vendor No.", 'Wrong Vendor');
        until EDocument.Next() = 0;

        this.TearDown();
    end;

    local procedure VerifyOutboundFactboxValuesForSingleService(EDocument: Record "E-Document"; Status: Enum "E-Document Service Status"; Logs: Integer);
    var
        EDocumentServiceStatus: Record "E-Document Service Status";
        Factbox: TestPage "Outbound E-Doc. Factbox";
    begin
        EDocumentServiceStatus.SetRange("E-Document Entry No", EDocument."Entry No");
        EDocumentServiceStatus.FindSet();
        // This function is for single service, so we expect only one record
        Assert.RecordCount(EDocumentServiceStatus, 1);

        Factbox.OpenView();
        Factbox.GoToRecord(EDocumentServiceStatus);

        Assert.AreEqual(EDocumentService.Code, Factbox."E-Document Service".Value(), IncorrectValueErr);
        Assert.AreEqual(Format(Status), Factbox.SingleStatus.Value(), IncorrectValueErr);
        Assert.AreEqual(Format(Logs), Factbox.Log.Value(), IncorrectValueErr);
    end;

    //Setup mock values
    local procedure Initialize(CreateUserCredentials: Boolean)
    var
        Currency: Record Currency;
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        this.LibraryPermission.SetOutsideO365Scope();
        this.LibraryEDocument.DeleteInProcessEDocumentJobQueueEntries();

        //reset setup with every test
        this.SetMockConnectionSetups(CreateUserCredentials);
        //clear E-Documents table for every run
        this.ClearEDocuments();

        GeneralLedgerSetup.Get();
        this.PrevVATReportingDateValue := GeneralLedgerSetup."VAT Reporting Date Usage";
        GeneralLedgerSetup."VAT Reporting Date Usage" := Enum::"VAT Reporting Date Usage"::Disabled;
        GeneralLedgerSetup.Modify();

        this.CompanyInformation.Get();
        this.CompanyInformation."VAT Registration No." := 'NO 777 777 778';
        this.CompanyInformation.Name := 'Logiq Test Company';
        this.CompanyInformation.Modify();

        if this.IsInitialized then
            exit;

        this.LibraryEDocument.SetupStandardVAT();
        this.LibraryEDocument.SetupStandardSalesScenario(this.Customer, this.EDocumentService, Enum::"E-Document Format"::"PEPPOL BIS 3.0", Enum::"Service Integration"::Logiq);
        this.LibraryEDocument.SetupStandardPurchaseScenario(this.Vendor, this.EDocumentService, Enum::"E-Document Format"::"PEPPOL BIS 3.0", Enum::"Service Integration"::Logiq);

        this.Vendor."VAT Registration No." := 'NO 777 777 777';
        this.Vendor."Receive E-Document To" := Enum::"E-Document Type"::"Purchase Invoice";
        this.Vendor.Modify();

        Currency.Get(this.CurrencyTok);
        CurrencyExchangeRate.SetCurrentCurrencyFactor(Currency.Code, 1.0);
        if CurrencyExchangeRate.Get(Currency.Code, Today()) then
            CurrencyExchangeRate.Rename(Currency.Code, 0D);

        this.IsInitialized := true;
    end;

    local procedure TearDown()
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        this.CompanyInformation.Get();
        this.CompanyInformation."VAT Registration No." := '';
        this.CompanyInformation.Name := '';
        this.CompanyInformation.Modify();

        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."VAT Reporting Date Usage" := this.PrevVATReportingDateValue;
        GeneralLedgerSetup.Modify();
    end;

    local procedure GetMockDocumentId(): Text
    begin
        exit('12345678');
    end;

    local procedure GetRandomSecret(Length: Integer): SecretText
    var
        Random: Codeunit "Library - Random";
    begin
        exit(Random.RandText(Length));
    end;

    local procedure SetMockConnectionSetups(CreateUserCredentials: Boolean)
    var
        ConnectionSetup: Record "Logiq Connection Setup";
        ConnectionUserSetup: Record "Logiq Connection User Setup";
        Auth: Codeunit "Logiq Auth";
        IsolatedStorageKey: Guid;
    begin
        //recreate setup for every test
        if ConnectionSetup.Get() then
            ConnectionSetup.Delete(true);

        ConnectionSetup.Init();
        ConnectionSetup.Insert(true);
        ConnectionSetup."Client ID" := 'ClientID';
        IsolatedStorageKey := Auth.GetConnectionSetupClientSecretKey();
        Auth.SetIsolatedStorageValue(IsolatedStorageKey, this.GetRandomSecret(30), DataScope::Company);
        ConnectionSetup.Modify(true);

        //recreate setup for every test
        if ConnectionUserSetup.Get(UserId()) then
            ConnectionUserSetup.Delete(true);

        ConnectionUserSetup.Init();
        ConnectionUserSetup.Validate("User ID", UserId());
        ConnectionUserSetup.Insert(true);

        ConnectionUserSetup.Validate("API Engine", ConnectionUserSetup."API Engine"::"Engine 1");
        ConnectionUserSetup.Modify(true);

        if CreateUserCredentials then begin
            ConnectionUserSetup.Username := 'user';
            Auth.SetIsolatedStorageValue(ConnectionUserSetup."Password - Key", this.GetRandomSecret(20), DataScope::User);
            Auth.SetIsolatedStorageValue(ConnectionUserSetup."Access Token - Key", this.GetRandomSecret(50), DataScope::User);
            ConnectionUserSetup."Access Token Expiration" := CurrentDateTime + 3000 * 1000;
            Auth.SetIsolatedStorageValue(ConnectionUserSetup."Refresh Token - Key", this.GetRandomSecret(50), DataScope::User);
            ConnectionUserSetup."Refresh Token Expiration" := CurrentDateTime + 3000 * 1000;
            ConnectionUserSetup.Modify(true);
        end;
    end;

    local procedure ClearEDocuments()
    var
        EDocument: Record "E-Document";
    begin
        if EDocument.FindSet() then
            EDocument.DeleteAll();
    end;

    local procedure EnterUserCredentials()
    var
        ConnectionUserSetup: Record "Logiq Connection User Setup";
        ConnectionUserSetupPage: TestPage "Logiq Connection User Setup";
    begin
        ConnectionUserSetup.Get(UserId());

        ConnectionUserSetupPage.OpenView();

        ConnectionUserSetupPage.GoToRecord(ConnectionUserSetup);
        ConnectionUserSetupPage.Username.Value := 'user';
        ConnectionUserSetupPage.Password.Value := 'password';
        ConnectionUserSetupPage.Close();
    end;

    local procedure SetReturnedStatus(NewDocumentStatus: Option Distributed,Received,Failed)
    begin
        this.DocumentStatus := NewDocumentStatus;
    end;

    [ModalPageHandler]
    procedure EDocumentServiceSelectionHandler(var EDocumentServices: TestPage "E-Document Services")
    begin
        EDocumentServices.GoToRecord(this.EDocumentService);
        EDocumentServices.OK().Invoke();
    end;

    [HttpClientHandler]
    internal procedure HttpSubmitHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        Regex: Codeunit Regex;
        DocumentSentFileTok: Label 'DocumentSent.txt', Locked = true;
    begin
        case true of
            Regex.IsMatch(Request.Path, 'https?://.+/auth/realms/connect-api/protocol/openid-connect/token'):
                LoadResourceIntoHttpResponse(AccessTokenFileTok, Response);

            Regex.IsMatch(Request.Path, 'https?://.+/edi/connect/2.0/transfer-status/externalId/\d+'):
                this.GetTransferStatus(Response);

            Regex.IsMatch(Request.Path, 'https?://.+/edi/connect/2.0/transfer'):
                LoadResourceIntoHttpResponse(DocumentSentFileTok, Response);
        end;
    end;

    [HttpClientHandler]
    internal procedure ServerDownHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        Regex: Codeunit Regex;
    begin
        case true of
            Regex.IsMatch(Request.Path, 'https?://.+/auth/realms/connect-api/protocol/openid-connect/token'):
                LoadResourceIntoHttpResponse(AccessTokenFileTok, Response);

            Regex.IsMatch(Request.Path, 'https?://.+/edi/connect/2.0/transfer'):
                begin
                    LoadResourceIntoHttpResponse('ServerError.txt', Response);
                    Response.HttpStatusCode := 500;
                end;
        end;
    end;

    [HttpClientHandler]
    internal procedure DownloadSingleDocumentHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        Regex: Codeunit Regex;
    begin
        case true of
            Regex.IsMatch(Request.Path, 'https?://.+/edi/connect/1.0/listfiles'):
                LoadResourceIntoHttpResponse('OneDocumentResponse.txt', Response);

            Regex.IsMatch(Request.Path, 'https?://.+/logiq/1.0/getfile/testfile1.xml'):
                LoadResourceIntoHttpResponse(TestFile1Tok, Response);
        end;
    end;

    [HttpClientHandler]
    internal procedure DownloadNoDocumentsHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        Regex: Codeunit Regex;
    begin
        case true of
            Regex.IsMatch(Request.Path, 'https?://.+/edi/connect/1.0/listfiles'):
                Response.HttpStatusCode := 204;
        end;
    end;

    [HttpClientHandler]
    internal procedure DownloadMultipleDocumentsHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        Regex: Codeunit Regex;
    begin
        case true of
            Regex.IsMatch(Request.Path, 'https?://.+/edi/connect/1.0/listfiles'):
                LoadResourceIntoHttpResponse(MultipleDocumentsResponseFileTok, Response);

            Regex.IsMatch(Request.Path, 'https?://.+/logiq/1.0/getfile/testfile1.xml'):
                LoadResourceIntoHttpResponse(TestFile1Tok, Response);

            Regex.IsMatch(Request.Path, 'https?://.+/logiq/1.0/getfile/testfile2.xml'):
                LoadResourceIntoHttpResponse(TestFile2Tok, Response);
        end;
    end;

    local procedure LoadResourceIntoHttpResponse(ResourceText: Text; var Response: TestHttpResponseMessage)
    begin
        Response.Content.WriteFrom(NavApp.GetResourceAsText(ResourceText, TextEncoding::UTF8));
    end;

    local procedure GetTransferStatus(var Response: TestHttpResponseMessage)
    begin
        case this.DocumentStatus of
            DocumentStatus::Distributed:
                LoadResourceIntoHttpResponse('DocumentStatusDistributed.txt', Response);

            DocumentStatus::Received:
                LoadResourceIntoHttpResponse('DocumentStatusReceived.txt', Response);

            DocumentStatus::Failed:
                LoadResourceIntoHttpResponse('DocumentStatusFailed.txt', Response);
        end;
    end;

    #region URL validation tests

    [Test]
    procedure ProductionAuthUrlSameHostIsKept()
    var
        Setup: Record "Logiq Connection Setup";
    begin
        // [GIVEN] Production environment and an Authentication URL on the production Logiq host
        Setup.Init();
        Setup.Environment := Setup.Environment::Production;
        Setup."Authentication URL" := 'https://sso.logiq.no/auth/realms/other/token';

        // [THEN] The same-host value is returned unchanged
        Assert.AreEqual('https://sso.logiq.no/auth/realms/other/token', Setup.GetValidatedAuthenticationUrl(), SameHostMsg);
    end;

    [Test]
    procedure ProductionAuthUrlForeignHostFallsBack()
    var
        Setup: Record "Logiq Connection Setup";
    begin
        // [GIVEN] Production environment and a tampered Authentication URL on a foreign host
        Setup.Init();
        Setup.Environment := Setup.Environment::Production;
        Setup."Authentication URL" := 'https://malicious.example.com/token';

        // [THEN] Validation falls back to the hardcoded production authentication URL
        Assert.AreEqual('https://sso.logiq.no/auth/realms/connect-api/protocol/openid-connect/token', Setup.GetValidatedAuthenticationUrl(), FallbackMsg);
    end;

    [Test]
    procedure PilotEnvironmentRejectsProductionHost()
    var
        Setup: Record "Logiq Connection Setup";
    begin
        // [GIVEN] Pilot environment but an Authentication URL pointing at the production host
        Setup.Init();
        Setup.Environment := Setup.Environment::Pilot;
        Setup."Authentication URL" := 'https://sso.logiq.no/auth/realms/connect-api/protocol/openid-connect/token';

        // [THEN] Validation falls back to the pilot authentication URL (host does not match the pilot host)
        Assert.AreEqual('https://pilot-sso.logiq.no/auth/realms/connect-api/protocol/openid-connect/token', Setup.GetValidatedAuthenticationUrl(), FallbackMsg);
    end;

    [Test]
    procedure BaseUrlSchemeDowngradeFallsBack()
    var
        Setup: Record "Logiq Connection Setup";
    begin
        // [GIVEN] Production environment and a Base URL downgraded to http on the correct host
        Setup.Init();
        Setup.Environment := Setup.Environment::Production;
        Setup."Base URL" := 'http://api.logiq.no/edi/connect/';

        // [THEN] Validation falls back to the hardcoded https base URL instead of allowing cleartext
        Assert.AreEqual('https://api.logiq.no/edi/connect/', Setup.GetValidatedBaseUrl(), DowngradeMsg);
    end;

    [Test]
    procedure ProductionBaseUrlSameHostIsKept()
    var
        Setup: Record "Logiq Connection Setup";
    begin
        // [GIVEN] Production environment and a Base URL on the production host
        Setup.Init();
        Setup.Environment := Setup.Environment::Production;
        Setup."Base URL" := 'https://api.logiq.no/edi/connect/v2/';

        // [THEN] The same-host value is returned unchanged
        Assert.AreEqual('https://api.logiq.no/edi/connect/v2/', Setup.GetValidatedBaseUrl(), SameHostMsg);
    end;

    [Test]
    procedure BaseUrlForeignHostFallsBack()
    var
        Setup: Record "Logiq Connection Setup";
    begin
        // [GIVEN] Pilot environment and a tampered Base URL on a foreign host
        Setup.Init();
        Setup.Environment := Setup.Environment::Pilot;
        Setup."Base URL" := 'https://malicious.example.com/edi/connect/';

        // [THEN] Validation falls back to the hardcoded pilot base URL
        Assert.AreEqual('https://pilot-api.logiq.no/edi/connect/', Setup.GetValidatedBaseUrl(), FallbackMsg);
    end;

    [Test]
    procedure AuthUrlOtherPortFallsBack()
    var
        Setup: Record "Logiq Connection Setup";
    begin
        // [GIVEN] Production environment and an Authentication URL on the production host but a different port
        Setup.Init();
        Setup.Environment := Setup.Environment::Production;
        Setup."Authentication URL" := 'https://sso.logiq.no:8443/auth/realms/connect-api/protocol/openid-connect/token';

        // [THEN] Validation falls back to the hardcoded production authentication URL
        Assert.AreEqual('https://sso.logiq.no/auth/realms/connect-api/protocol/openid-connect/token', Setup.GetValidatedAuthenticationUrl(), FallbackMsg);
    end;

    [Test]
    procedure MalformedBaseUrlFallsBack()
    var
        Setup: Record "Logiq Connection Setup";
    begin
        // [GIVEN] Production environment and a malformed Base URL
        Setup.Init();
        Setup.Environment := Setup.Environment::Production;
        Setup."Base URL" := 'not a url';

        // [THEN] Validation falls back to the hardcoded production base URL instead of raising an error
        Assert.AreEqual('https://api.logiq.no/edi/connect/', Setup.GetValidatedBaseUrl(), FallbackMsg);
    end;
    #endregion

    var
        CompanyInformation: Record "Company Information";
        Customer: Record Customer;
        EDocumentService: Record "E-Document Service";
        Vendor: Record Vendor;
        Assert: Codeunit Assert;
        LibraryEDocument: Codeunit "Library - E-Document";
        LibraryPermission: Codeunit "Library - Lower Permissions";
        LibraryJobQueue: Codeunit "Library - Job Queue";
        IsInitialized: Boolean;
        IncorrectValueErr: Label 'Wrong value';
        SameHostMsg: Label 'A same-host URL should be returned unchanged.';
        FallbackMsg: Label 'A different-host URL should fall back to the hardcoded value.';
        DowngradeMsg: Label 'An http downgrade should fall back to the hardcoded https URL.';
        AccessTokenFileTok: Label 'AccessToken.txt', Locked = true;
        MultipleDocumentsResponseFileTok: Label 'MultipleDocumentsResponse.txt', Locked = true;
        TestFile1Tok: Label 'testfile1.xml', Locked = true;
        TestFile2Tok: Label 'testfile2.xml', Locked = true;
        // currency code must be matched with the one used in the mocked responses
        CurrencyTok: Label 'RSD', Locked = true;
        PrevVATReportingDateValue: Enum "VAT Reporting Date Usage";
        DocumentStatus: Option Distributed,Received,Failed;
}
