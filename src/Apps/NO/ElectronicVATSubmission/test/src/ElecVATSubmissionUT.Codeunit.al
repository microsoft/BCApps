codeunit 148134 "Elec. VAT Submission UT"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        LibraryElecVATSubmission: Codeunit "Library - Elec. VAT Submission";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        ElecVATOAuthMgt: Codeunit "Elec. VAT OAuth Mgt.";
        Assert: Codeunit Assert;
        IsInitialized: Boolean;
        TokenResponseTok: Label 'inert-token-response-for-logging-test', Locked = true;

    trigger OnRun()
    begin
        // [FEATURE] [Electronic VAT Submission] [UT]
    end;

    [Test]
    procedure ValidateVATStatementSignWithVATCodeDependentOnOtherCode()
    var
        VATReportHeader: Record "VAT Report Header";
        VATStatementReportLine: Record "VAT Statement Report Line";
        VATReportingCode: Record "VAT Reporting Code";
    begin
        // [FEATURE] [UI]
        // [SCENARIO 422655] Stan can validate VAT statement with the VAT Code that has "SAF-T Code" specified

        Initialize();
        LibraryElecVATSubmission.InsertElecVATReportHeader(VATReportHeader);
        VATReportingCode.Get(LibraryElecVATSubmission.CreateSimpleVATCode());
        VATReportingCode.Validate("SAF-T VAT Code", '1');
        VATReportingCode.Modify(true);
        LibraryElecVATSubmission.InsertVATStatementReportLineWithBoxNo(VATStatementReportLine, VATReportHeader, VATReportingCode.Code);
        VATStatementReportLine.Validate(Amount, -1);
        VATStatementReportLine.Modify(true);
        Codeunit.Run(Codeunit::"Elec. VAT Validate Return", VATReportHeader);
    end;

    [Test]
    [HandlerFunctions('PlainTextTokenResponseHandler')]
    procedure PlainTextTokenExchangeResponseIsMasked()
    var
        ElecVATSetup: Record "Elec. VAT Setup";
        ResponseJson: Text;
        HttpLogError: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 666462] Plain-text token exchange responses remain available to the caller but are masked in Activity Log.
        Initialize();

        // [GIVEN] Electronic VAT submission is configured for a mocked token exchange.
        SetupTokenExchange(ElecVATSetup);

        // [WHEN] The exchange returns a plain-text token.
        Assert.IsTrue(
            ElecVATOAuthMgt.InvokeGetRequest(ResponseJson, HttpLogError, ElecVATSetup."Exchange ID-Porten Token Url", '', '', 'Token exchange'),
            'The token exchange should succeed.');

        // [THEN] The caller receives the token and the new log contains only masked content.
        VerifyTokenExchangeResponse(ResponseJson, 'ContentText', 'ContentText');
    end;

    [Test]
    [HandlerFunctions('JsonTokenResponseHandler')]
    procedure JsonTokenExchangeResponseIsMasked()
    var
        ElecVATSetup: Record "Elec. VAT Setup";
        ResponseJson: Text;
        HttpLogError: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 666462] JSON token exchange responses remain available to the caller but are masked in Activity Log.
        Initialize();

        // [GIVEN] Electronic VAT submission is configured for a mocked token exchange.
        SetupTokenExchange(ElecVATSetup);

        // [WHEN] The exchange returns a JSON token response.
        Assert.IsTrue(
            ElecVATOAuthMgt.InvokeGetRequest(ResponseJson, HttpLogError, ElecVATSetup."Exchange ID-Porten Token Url", '', '', 'Token exchange'),
            'The token exchange should succeed.');

        // [THEN] The caller receives the token and the new log contains only masked content.
        VerifyTokenExchangeResponse(ResponseJson, 'Content.access_token', 'Content');
    end;

    [Test]
    [HandlerFunctions('JsonTokenErrorResponseHandler')]
    procedure JsonTokenExchangeErrorResponseIsMasked()
    var
        ElecVATSetup: Record "Elec. VAT Setup";
        ResponseJson: Text;
        HttpLogError: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 666462] JSON token exchange failures preserve HTTP diagnostics without exposing response content in Activity Log.
        Initialize();

        // [GIVEN] Electronic VAT submission is configured for a mocked token exchange.
        SetupTokenExchange(ElecVATSetup);

        // [WHEN] The exchange returns an error description containing an inert credential sentinel.
        Assert.IsFalse(
            ElecVATOAuthMgt.InvokeGetRequest(ResponseJson, HttpLogError, ElecVATSetup."Exchange ID-Porten Token Url", '', '', 'Token exchange'),
            'The token exchange should fail.');

        // [THEN] The original response remains available and the logged error retains only the HTTP status and reason.
        VerifyTokenExchangeErrorResponse(ResponseJson, HttpLogError);
    end;

    local procedure Initialize()
    begin
        Clear(ElecVATOAuthMgt);
        LibrarySetupStorage.Restore();
        Clear(LibrarySetupStorage);
        LibraryTestInitialize.OnTestInitialize(CODEUNIT::"Elec. VAT Submission UT");
        if IsInitialized then
            exit;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(CODEUNIT::"Elec. VAT Submission UT");
        IsInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(CODEUNIT::"Elec. VAT Submission UT");
    end;

    local procedure SetupTokenExchange(var ElecVATSetup: Record "Elec. VAT Setup")
    begin
        LibraryElecVATSubmission.SetupEnabledEnvironmentForSubmission('');
        LibrarySetupStorage.Save(Database::"Elec. VAT Setup");
        ElecVATSetup.Get();
        ElecVATSetup."Exchange ID-Porten Token Url" := 'https://token-exchange.example.invalid/';
        ElecVATSetup.Modify();
    end;

    local procedure VerifyTokenExchangeResponse(ResponseJson: Text; ResponseTokenPath: Text; LoggedContentProperty: Text)
    var
        OAuth20Setup: Record "OAuth 2.0 Setup";
        ActivityLog: Record "Activity Log";
        ResponseObject: JsonObject;
        LogObject: JsonObject;
        JsonToken: JsonToken;
        DetailsStream: InStream;
        LogDetails: Text;
    begin
        Assert.IsTrue(ResponseObject.ReadFrom(ResponseJson), 'The response should be valid JSON.');
        Assert.IsTrue(ResponseObject.SelectToken(ResponseTokenPath, JsonToken), 'The original response content should be available.');
        Assert.AreEqual(TokenResponseTok, JsonToken.AsValue().AsText(), 'Logging must not change the functional response.');
        LibraryElecVATSubmission.GetOAuthSetup(OAuth20Setup);
        ActivityLog.Get(OAuth20Setup."Activity Log ID");
        ActivityLog.CalcFields("Detailed Info");
        ActivityLog."Detailed Info".CreateInStream(DetailsStream);
        DetailsStream.ReadText(LogDetails);
        Assert.AreEqual(0, StrPos(LogDetails, TokenResponseTok), 'Log details must not contain response credentials.');
        Assert.AreEqual(0, StrPos(ActivityLog."Activity Message", TokenResponseTok), 'Log messages must not contain response credentials.');
        Assert.IsTrue(LogObject.ReadFrom(LogDetails), 'Log details should retain their JSON structure.');
        Assert.IsTrue(LogObject.SelectToken('Response.' + LoggedContentProperty, JsonToken), 'The masked response should be logged.');
        Assert.AreEqual('***', JsonToken.AsValue().AsText(), 'The response content should be masked.');
    end;

    local procedure VerifyTokenExchangeErrorResponse(ResponseJson: Text; HttpLogError: Text)
    var
        OAuth20Setup: Record "OAuth 2.0 Setup";
        ActivityLog: Record "Activity Log";
    begin
        VerifyTokenExchangeResponse(ResponseJson, 'Content.error_description', 'Content');
        Assert.AreEqual('HTTP error 400 (Bad Request)', HttpLogError, 'The logged error must retain only the HTTP status and reason.');
        LibraryElecVATSubmission.GetOAuthSetup(OAuth20Setup);
        ActivityLog.Get(OAuth20Setup."Activity Log ID");
        Assert.AreEqual(HttpLogError, ActivityLog."Activity Message", 'The activity message must retain the sanitized HTTP error.');
    end;

    [HttpClientHandler]
    internal procedure PlainTextTokenResponseHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    begin
        Response.HttpStatusCode := 200;
        Response.Content.WriteFrom(TokenResponseTok);
        exit(false);
    end;

    [HttpClientHandler]
    internal procedure JsonTokenResponseHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        ResponseObject: JsonObject;
        ResponseText: Text;
    begin
        ResponseObject.Add('access_token', TokenResponseTok);
        ResponseObject.WriteTo(ResponseText);
        Response.HttpStatusCode := 200;
        Response.Content.WriteFrom(ResponseText);
        exit(false);
    end;

    [HttpClientHandler]
    internal procedure JsonTokenErrorResponseHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        ResponseObject: JsonObject;
        ResponseText: Text;
    begin
        ResponseObject.Add('error_description', TokenResponseTok);
        ResponseObject.WriteTo(ResponseText);
        Response.HttpStatusCode := 400;
        Response.ReasonPhrase := 'Bad Request';
        Response.Content.WriteFrom(ResponseText);
        exit(false);
    end;
}