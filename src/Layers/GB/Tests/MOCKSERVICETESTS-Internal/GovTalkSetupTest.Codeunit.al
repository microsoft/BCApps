#if not CLEAN27
codeunit 144523 "GovTalk Setup Test"
{
    Subtype = Test;
    ObsoleteState = Pending;
    ObsoleteReason = 'Moved to GovTalk app';
    ObsoleteTag = '27.0';

    trigger OnRun()
    begin
        // [FEATURE] [GovTalk] [Setup]
    end;

    var
        GovTalkSetupTok: Label 'GovTalk Setup', Locked = true;
        Assert: Codeunit Assert;
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        ThirdPartyNoticeMsg: Label 'You are accessing a third-party website and service. You should review the third-party''''s terms and privacy policy.';
        NoVatNoMsg: Label 'GovTalk needs to know which company the documents are for. Before you can submit documents, you must enter your company''s VAT registration number on the Company Information page.';
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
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
        GovTalkSetup: Record "GovTalk Setup";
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
        GovTalkSetup: TestPage "GovTalk Setup";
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
        GovTalkSetup: TestPage "GovTalk Setup";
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
        GovTalkSetupRecord: Record "GovTalk Setup";
        GovTalkSetup: TestPage "GovTalk Setup";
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
        GovTalkSetup: Record "GovTalk Setup";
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
        GovTalkSetup: Record "GovTalk Setup";
    begin
        // [SCENARIO] The endpoint can be set to the HMRC Local Test Service on-premises
        // [GIVEN] A GovTalk Setup record
        Initialize();
        GovTalkSetup.FindFirst();

        // [WHEN] The endpoint is set to the HMRC Local Test Service URL
        // [THEN] No error is thrown
        GovTalkSetup.Validate(Endpoint, LocalTestServiceURLTxt);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ResetNotAllowedEndpoints()
    var
        GovTalkSetup: Record "GovTalk Setup";
        GovTalkSetupMgt: Codeunit "GovTalk Setup";
    begin
        // [SCENARIO] An endpoint outside of the HMRC Transaction Engine, stored before the validation existed, is reset to the default endpoint
        // [GIVEN] A GovTalk Setup record with an endpoint on another host
        Initialize();
        GovTalkSetup.FindFirst();
        GovTalkSetup.Endpoint := NotAllowedEndpointURLTxt;
        GovTalkSetup.Modify();

        // [WHEN] Not allowed endpoints are reset
        GovTalkSetupMgt.ResetNotAllowedEndpoints();

        // [THEN] The endpoint is reset to an allowed endpoint
        GovTalkSetup.Get(GovTalkSetup.Id);
        Assert.AreNotEqual(NotAllowedEndpointURLTxt, GovTalkSetup.Endpoint, 'The endpoint must be reset.');
        Assert.IsTrue(GovTalkSetupMgt.IsEndpointAllowed(GovTalkSetup.Endpoint), 'The endpoint must be reset to an allowed endpoint.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ResetNotAllowedEndpointsKeepsAllowedEndpoint()
    var
        GovTalkSetup: Record "GovTalk Setup";
        GovTalkSetupMgt: Codeunit "GovTalk Setup";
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

    [MessageHandler]
    [Scope('OnPrem')]
    procedure MessageHandler(Message: Text)
    begin
        Assert.AreEqual(LibraryVariableStorage.DequeueText(), Message, 'Invalid message text.');
    end;

    local procedure VerifyEndpointNotAllowed(EndpointUrl: Text)
    var
        GovTalkSetup: Record "GovTalk Setup";
    begin
        GovTalkSetup.FindFirst();
        asserterror GovTalkSetup.Validate(Endpoint, CopyStr(EndpointUrl, 1, MaxStrLen(GovTalkSetup.Endpoint)));
        Assert.ExpectedError(StrSubstNo(EndpointNotAllowedErr, EndpointUrl));
    end;

    local procedure Initialize()
    var
        GovTalkSetup: Record "GovTalk Setup";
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
#endif

