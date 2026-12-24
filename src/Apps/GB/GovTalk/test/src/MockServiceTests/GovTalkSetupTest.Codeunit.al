// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.GovTalk;

using Microsoft.Foundation.Company;
using Microsoft.Utilities;
using System.TestLibraries.Environment;
using System.TestLibraries.Utilities;

codeunit 144031 "GovTalk Setup Test"
{
    Subtype = Test;
    TestType = Uncategorized;

    trigger OnRun()
    begin
        // [FEATURE] [GovTalk] [Setup]
    end;

    var
        Assert: Codeunit Assert;
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        GovTalkSetupTok: Label 'GovTalk Setup', Locked = true;
        ThirdPartyNoticeMsg: Label 'You are accessing a third-party website and service. You should review the third-party''''s terms and privacy policy.';
        NoVatNoMsg: Label 'GovTalk needs to know which company the documents are for. Before you can submit documents, you must enter your company''s VAT registration number on the Company Information page.';
        GatewayURLTxt: Label 'https://transaction-engine.tax.service.gov.uk/submission', Locked = true;
        GatewayPollURLTxt: Label 'https://transaction-engine.tax.service.gov.uk/poll', Locked = true;
        TestGatewayURLTxt: Label 'https://test-transaction-engine.tax.service.gov.uk/submission', Locked = true;
        LocalTestServiceURLTxt: Label 'http://localhost:5665/LTS/LTSPostServlet', Locked = true;
        NotAllowedEndpointURLTxt: Label 'https://attacker.example/submission', Locked = true;
        EndpointNotAllowedErr: Label 'The GovTalk endpoint %1 is not allowed.', Comment = '%1 - the endpoint URL';

    [Test]
    [Scope('OnPrem')]
    procedure TestRegisteredInAssistedSetup()
    var
        TempServiceConnection: Record "Service Connection";
        GovTalkSetup: Record "Gov Talk Setup";
    begin
        // [GIVEN] No GovTalk Setup record exists, user has configuration permissions
        LibraryLowerPermissions.SetO365Setup();
        GovTalkSetup.DeleteAll();

        // [WHEN] All services for Service Connections page are gathered
        TempServiceConnection.OnRegisterServiceConnection(TempServiceConnection);
        TempServiceConnection.SetRange(Name, GovTalkSetupTok);

        // [THEN] GovTalk Setup exists there
        Assert.RecordCount(TempServiceConnection, 1);
        TempServiceConnection.DeleteAll(); // Cleanup
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure TestSetupPageSaveWithoutVATRegNo()
    var
        CompanyInformation: Record "Company Information";
        GovTalkSetup: TestPage "Gov Talk Setup";
    begin
        // [GIVEN] GovTalk Setup record exists and company does not have VAT setup up
        LibraryLowerPermissions.SetO365Setup();
        LibraryVariableStorage.Enqueue(NoVatNoMsg);
        LibraryVariableStorage.Enqueue(ThirdPartyNoticeMsg);
        Initialize();

        CompanyInformation."VAT Registration No." := '';
        CompanyInformation.Modify();

        // [WHEN] GovTalk Setup page is edited
        GovTalkSetup.OpenEdit();
        GovTalkSetup.Username.Value('Username');
        GovTalkSetup.Password.Value('PWD');
        GovTalkSetup.OK().Invoke();

        // [THEN] message is shown to also add VAT Reg. No. in Company Information.
        // If not, there is an error because of unused handler
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TestSetupPageCancelWithoutVATRegNo()
    var
        CompanyInformation: Record "Company Information";
        GovTalkSetup: TestPage "Gov Talk Setup";
    begin
        // [GIVEN] GovTalk Setup record exists and company does not have VAT setup up
        LibraryLowerPermissions.SetO365Setup();
        Initialize();

        CompanyInformation."VAT Registration No." := '';
        CompanyInformation.Modify();

        // [WHEN] GovTalk Setup page is edited
        GovTalkSetup.OpenEdit();
        GovTalkSetup.Username.Value('Username');
        GovTalkSetup.Password.Value('PWD');
        GovTalkSetup.Cancel().Invoke();

        // [THEN] page closes, no warnings or errors
        // If not, there is an error because of unused handler
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure TestSetupPageSaveRecordIsValid()
    var
        GovTalkSetupRecord: Record "Gov Talk Setup";
        GovTalkSetup: TestPage "Gov Talk Setup";
    begin
        // [GIVEN] GovTalk Setup record exists and company does not have VAT setup up
        LibraryLowerPermissions.SetO365Setup();
        LibraryVariableStorage.Enqueue(ThirdPartyNoticeMsg);
        Initialize();

        // [WHEN] GovTalk Setup page is edited
        GovTalkSetup.OpenEdit();
        GovTalkSetup.Username.Value('Username');
        GovTalkSetup.Password.Value('PWD');
        GovTalkSetup.OK().Invoke();

        // [THEN] All values are stored successfully, 3rd party notice message is shown.
        GovTalkSetupRecord.FindFirst();
        Assert.AreEqual('Username', GovTalkSetupRecord.Username, 'Username is not set correctly');
        Assert.AreEqual('PWD', GovTalkSetupRecord.GetPassword(), 'Password is not set correctly');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure EndpointAcceptsHMRCTransactionEngine()
    var
        GovTalkSetup: Record "Gov Talk Setup";
    begin
        // [SCENARIO] The endpoint can be set to the live or test HMRC Transaction Engine
        // [GIVEN] A GovTalk Setup record
        Initialize();
        GovTalkSetup.FindFirst();

        // [WHEN] The endpoint is set to the live and test HMRC Transaction Engine URLs, or cleared
        // [THEN] No error is thrown
        GovTalkSetup.Validate(Endpoint, GatewayURLTxt);
        GovTalkSetup.Validate(Endpoint, GatewayPollURLTxt);
        GovTalkSetup.Validate(Endpoint, TestGatewayURLTxt);
        GovTalkSetup.Validate(Endpoint, '');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure EndpointRejectsNotAllowedUrls()
    begin
        // [SCENARIO] The endpoint cannot be set to a URL outside of the HMRC Transaction Engine
        // [GIVEN] A GovTalk Setup record
        Initialize();

        // [WHEN] The endpoint is set to a URL on another host
        // [THEN] An error is thrown
        VerifyEndpointNotAllowed(NotAllowedEndpointURLTxt);
        // [THEN] Plain HTTP is not allowed
        VerifyEndpointNotAllowed('http://transaction-engine.tax.service.gov.uk/submission');
        // [THEN] A host that only starts with the HMRC host name is not allowed
        VerifyEndpointNotAllowed('https://transaction-engine.tax.service.gov.uk.attacker.example/submission');
        // [THEN] Localhost is not allowed outside of the HMRC Local Test Service path
        VerifyEndpointNotAllowed('http://localhost:8080/admin');
        VerifyEndpointNotAllowed('http://localhost:5665/LTS/../admin');
        // [THEN] A text that is not a URL is not allowed
        VerifyEndpointNotAllowed('transaction-engine.tax.service.gov.uk/submission');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure EndpointAcceptsLocalTestServiceOnPrem()
    var
        GovTalkSetup: Record "Gov Talk Setup";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
    begin
        // [SCENARIO] The endpoint can be set to the HMRC Local Test Service on-premises
        // [GIVEN] A GovTalk Setup record in an on-premises environment
        Initialize();
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
        GovTalkSetup.FindFirst();

        // [WHEN] The endpoint is set to the HMRC Local Test Service URL
        // [THEN] No error is thrown
        GovTalkSetup.Validate(Endpoint, LocalTestServiceURLTxt);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure EndpointRejectsLocalTestServiceInSaaS()
    var
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
    begin
        // [SCENARIO] The endpoint cannot be set to the HMRC Local Test Service online
        // [GIVEN] A GovTalk Setup record in an online environment
        Initialize();
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);

        // [WHEN] The endpoint is set to the HMRC Local Test Service URL
        // [THEN] An error is thrown
        VerifyEndpointNotAllowed(LocalTestServiceURLTxt);

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ResetNotAllowedEndpoints()
    var
        GovTalkSetup: Record "Gov Talk Setup";
        GovTalkSetupMgt: Codeunit "Gov Talk Setup";
    begin
        // [SCENARIO] An endpoint outside of the HMRC Transaction Engine, stored before the validation existed, is reset to the default endpoint
        // [GIVEN] A GovTalk Setup record with an endpoint on another host
        Initialize();
        GovTalkSetup.FindFirst();
        GovTalkSetup.Endpoint := NotAllowedEndpointURLTxt;
        GovTalkSetup.Modify();

        // [WHEN] Not allowed endpoints are reset
        GovTalkSetupMgt.ResetNotAllowedEndpoints();

        // [THEN] The endpoint is the default endpoint
        GovTalkSetup.Get(GovTalkSetup.Id);
        Assert.AreEqual(GovTalkSetupMgt.GetDefaultEndpoint(), GovTalkSetup.Endpoint, 'The endpoint must be reset to the default endpoint.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ResetNotAllowedEndpointsKeepsAllowedEndpoint()
    var
        GovTalkSetup: Record "Gov Talk Setup";
        GovTalkSetupMgt: Codeunit "Gov Talk Setup";
    begin
        // [SCENARIO] An allowed endpoint is not changed when not allowed endpoints are reset
        // [GIVEN] A GovTalk Setup record with the test HMRC Transaction Engine endpoint
        Initialize();
        GovTalkSetup.FindFirst();
        GovTalkSetup.Endpoint := TestGatewayURLTxt;
        GovTalkSetup.Modify();

        // [WHEN] Not allowed endpoints are reset
        GovTalkSetupMgt.ResetNotAllowedEndpoints();

        // [THEN] The endpoint is not changed
        GovTalkSetup.Get(GovTalkSetup.Id);
        Assert.AreEqual(TestGatewayURLTxt, GovTalkSetup.Endpoint, 'An allowed endpoint must not be changed.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SetupIsCreatedForBasicUser()
    var
        GovTalkSetup: Record "Gov Talk Setup";
        GovTalkSetupMgt: Codeunit "Gov Talk Setup";
    begin
        // [SCENARIO] The GovTalk setup is created with the default endpoint for a user with basic permissions
        // [GIVEN] No GovTalk Setup record exists and the user has basic permissions
        GovTalkSetup.DeleteAll();
        LibraryLowerPermissions.SetO365Basic();

        // [WHEN] The setup is initialized, as when the service connections are listed
        GovTalkSetupMgt.InitializeSetup(GovTalkSetup);

        // [THEN] The setup exists with the default endpoint
        GovTalkSetup.Get(GovTalkSetup.Id);
        Assert.AreEqual(GovTalkSetupMgt.GetDefaultEndpoint(), GovTalkSetup.Endpoint, 'The setup must have the default endpoint.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure BasicUserCanSavePasswordOnly()
    var
        GovTalkSetup: Record "Gov Talk Setup";
        GovTalkSetupMgt: Codeunit "Gov Talk Setup";
    begin
        // [SCENARIO] A user with basic permissions can save their GovTalk password without changing other setup fields
        // [GIVEN] A GovTalk Setup record with the test HMRC Transaction Engine endpoint, and a user with basic permissions
        Initialize();
        GovTalkSetup.FindFirst();
        GovTalkSetup.Endpoint := TestGatewayURLTxt;
        GovTalkSetup.Modify();
        LibraryLowerPermissions.SetO365Basic();

        // [WHEN] The password is saved while the record in memory has another endpoint
        GovTalkSetup.Endpoint := GatewayURLTxt;
        GovTalkSetupMgt.SavePassword(GovTalkSetup, 'PWD');

        // [THEN] The password is saved and the stored endpoint is not changed
        GovTalkSetup.Get(GovTalkSetup.Id);
        Assert.AreEqual('PWD', GovTalkSetup.GetPassword(), 'The password must be saved.');
        Assert.AreEqual(TestGatewayURLTxt, GovTalkSetup.Endpoint, 'The endpoint must not be changed.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure BasicUserCannotChangeEndpoint()
    var
        GovTalkSetup: Record "Gov Talk Setup";
    begin
        // [SCENARIO] A user with basic permissions cannot change the GovTalk endpoint
        // [GIVEN] A GovTalk Setup record and a user with basic permissions
        Initialize();
        LibraryLowerPermissions.SetO365Basic();
        GovTalkSetup.FindFirst();

        // [WHEN] The user changes the endpoint
        GovTalkSetup.Validate(Endpoint, TestGatewayURLTxt);
        asserterror GovTalkSetup.Modify();

        // [THEN] The change is not allowed
        Assert.ExpectedErrorCode('DB:ClientModifyDenied');
        Assert.ExpectedError(GovTalkSetup.TableName());
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure MessageHandler(Message: Text)
    begin
        Assert.AreEqual(LibraryVariableStorage.DequeueText(), Message, 'Invalid message text.');
    end;

    local procedure VerifyEndpointNotAllowed(EndpointUrl: Text)
    var
        GovTalkSetup: Record "Gov Talk Setup";
    begin
        GovTalkSetup.FindFirst();
        asserterror GovTalkSetup.Validate(Endpoint, CopyStr(EndpointUrl, 1, MaxStrLen(GovTalkSetup.Endpoint)));
        Assert.ExpectedError(StrSubstNo(EndpointNotAllowedErr, EndpointUrl));
    end;

    local procedure Initialize()
    var
        GovTalkSetup: Record "Gov Talk Setup";
        CompanyInformation: Record "Company Information";
    begin
        // Always recreate GovTalk Setup entry, to have clear values
        GovTalkSetup.DeleteAll();
        GovTalkSetup.Init();
        GovTalkSetup.Insert();

        CompanyInformation.DeleteAll();
        CompanyInformation.Init();
        CompanyInformation."VAT Registration No." := 'VAT NO';
        CompanyInformation.Insert();
    end;
}

