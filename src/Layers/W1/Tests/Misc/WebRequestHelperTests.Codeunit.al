#if not CLEAN30
namespace System.Integration.Test;

using System.Integration;

codeunit 134296 "Web Request Helper Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    TestHttpRequestPolicy = BlockOutboundRequests;
    ObsoleteState = Pending;
    ObsoleteReason = 'The codeunit under test, Web Request Helper, is obsolete. Use the native HttpClient data types instead.';
    ObsoleteTag = '30.0';

    trigger OnRun()
    begin
        // [FEATURE] [Web Request Helper] [HttpClient]
    end;

    var
        Assert: Codeunit Assert;
        MockStatusCode: Integer;
        MockReasonPhrase: Text;
        MockBody: Text;
        MockContentType: Text;
        MockTransportFailure: Boolean;
        ReceivedRequestType: HttpRequestType;
        ReceivedPath: Text;
        RequestCount: Integer;
        ServiceUrlTxt: Label 'https://webrequesthelper.test/environments?api-version=1', Locked = true;
        FileUrlTxt: Label 'file:///c:/temp/environments.json', Locked = true;
        AccessTokenTxt: Label 'test-access-token', Locked = true;
        Utf8FirstLineTxt: Label 'Grüße', Locked = true;
        Utf8SecondLineTxt: Label 'aus Köln', Locked = true;
        PlainBodyTxt: Label '{"value":[]}', Locked = true;
        NotFoundErr: Label 'The remote server returned an error: (404) Not Found.', Locked = true;
        FileSchemeNotAllowedErr: Label 'The file scheme is not allowed.', Locked = true;
        ConnectionErr: Label 'Connection to the remote service could not be established.', Locked = true;

    [Test]
    [HandlerFunctions('MockHttpClientHandler')]
    [Scope('OnPrem')]
    procedure GetResponseTextUsingCharsetDecodesUtf8Charset()
    var
        WebRequestHelper: Codeunit "Web Request Helper";
        LineFeed: Text[1];
        ResponseText: Text;
    begin
        // [SCENARIO] A response with a quoted, upper-case utf-8 charset is decoded as UTF-8 and all lines are read.
        Initialize();

        // [GIVEN] The service returns 200 with a two-line body containing non-ASCII characters and charset "UTF-8".
        LineFeed[1] := 10;
        MockResponse(200, 'OK', Utf8FirstLineTxt + LineFeed + Utf8SecondLineTxt, 'application/json; charset="UTF-8"');

        // [WHEN] The response text is requested with GET.
        Assert.IsTrue(WebRequestHelper.GetResponseTextUsingCharset('GET', ServiceUrlTxt, GetAccessToken(), ResponseText), GetLastErrorText());

        // [THEN] One GET request was sent to the service path.
        Assert.AreEqual(1, RequestCount, 'Exactly one request should be sent.');
        Assert.IsTrue(ReceivedRequestType = HttpRequestType::GET, 'The request method should be passed through.');
        Assert.AreEqual('https://webrequesthelper.test/environments', ReceivedPath, 'The request should be sent to the service URL.');

        // [THEN] The body is decoded as UTF-8 and the lines are concatenated.
        Assert.AreEqual(Utf8FirstLineTxt + Utf8SecondLineTxt, ResponseText, 'The response should be decoded as UTF-8.');
    end;

    [Test]
    [HandlerFunctions('MockHttpClientHandler')]
    [Scope('OnPrem')]
    procedure GetResponseTextUsingCharsetFallsBackForUnsupportedCharset()
    var
        WebRequestHelper: Codeunit "Web Request Helper";
        ResponseText: Text;
    begin
        // [SCENARIO] A response whose charset is not utf-8 is still read, using the default encoding.
        Initialize();

        // [GIVEN] The service returns 200 with charset iso-8859-1.
        MockResponse(200, 'OK', PlainBodyTxt, 'application/json; charset=iso-8859-1');

        // [WHEN] The response text is requested.
        Assert.IsTrue(WebRequestHelper.GetResponseTextUsingCharset('GET', ServiceUrlTxt, GetAccessToken(), ResponseText), GetLastErrorText());

        // [THEN] The body is returned.
        Assert.AreEqual(PlainBodyTxt, ResponseText, 'The response should be read with the default encoding.');
    end;

    [Test]
    [HandlerFunctions('MockHttpClientHandler')]
    [Scope('OnPrem')]
    procedure GetResponseTextUsingCharsetFailsOnErrorStatus()
    var
        WebRequestHelper: Codeunit "Web Request Helper";
        ResponseText: Text;
    begin
        // [SCENARIO] A non-success status code makes the call fail with the status in the error message.
        Initialize();

        // [GIVEN] The service returns 404 Not Found.
        MockResponse(404, 'Not Found', PlainBodyTxt, 'application/json; charset=utf-8');

        // [WHEN] The response text is requested.
        // [THEN] The call fails with the status code and reason phrase, and no text is returned.
        Assert.IsFalse(WebRequestHelper.GetResponseTextUsingCharset('GET', ServiceUrlTxt, GetAccessToken(), ResponseText), 'A 404 response should fail.');
        Assert.AreEqual(NotFoundErr, GetLastErrorText(), 'Unexpected error for a non-success status.');
        Assert.AreEqual('', ResponseText, 'No response text should be returned for a failed request.');
    end;

    [Test]
    [HandlerFunctions('MockHttpClientHandler')]
    [Scope('OnPrem')]
    procedure GetResponseTextUsingCharsetFailsWhenRequestCannotBeSent()
    var
        WebRequestHelper: Codeunit "Web Request Helper";
        ResponseText: Text;
    begin
        // [SCENARIO] A transport failure makes the call fail.
        Initialize();

        // [GIVEN] The request cannot be sent.
        MockTransportFailure := true;

        // [WHEN] The response text is requested.
        // [THEN] The call fails with the connection error and no text is returned.
        Assert.IsFalse(WebRequestHelper.GetResponseTextUsingCharset('GET', ServiceUrlTxt, GetAccessToken(), ResponseText), 'A failed send should fail.');
        Assert.IsTrue(GetLastErrorText().StartsWith(ConnectionErr), 'A failed send should report the connection error.');
        Assert.AreEqual('', ResponseText, 'No response text should be returned for a failed request.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure GetResponseTextUsingCharsetRejectsFileScheme()
    var
        WebRequestHelper: Codeunit "Web Request Helper";
        ResponseText: Text;
    begin
        // [SCENARIO] A file URL is rejected before any request is sent.
        Initialize();

        // [WHEN] The response text is requested for a file URL.
        // [THEN] The call fails because the file scheme is not allowed.
        Assert.IsFalse(WebRequestHelper.GetResponseTextUsingCharset('GET', FileUrlTxt, GetAccessToken(), ResponseText), 'A file URL should be rejected.');
        Assert.AreEqual(FileSchemeNotAllowedErr, GetLastErrorText(), 'Unexpected error for a file URL.');
    end;

    local procedure Initialize()
    begin
        ClearLastError();
        MockStatusCode := 0;
        MockReasonPhrase := '';
        MockBody := '';
        MockContentType := '';
        MockTransportFailure := false;
        Clear(ReceivedRequestType);
        ReceivedPath := '';
        RequestCount := 0;
    end;

    local procedure MockResponse(StatusCode: Integer; ReasonPhrase: Text; Body: Text; ContentType: Text)
    begin
        MockStatusCode := StatusCode;
        MockReasonPhrase := ReasonPhrase;
        MockBody := Body;
        MockContentType := ContentType;
    end;

    local procedure GetAccessToken(): SecretText
    begin
        exit(SecretStrSubstNo(AccessTokenTxt));
    end;

    [HttpClientHandler]
    internal procedure MockHttpClientHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        ContentHeaders: HttpHeaders;
    begin
        RequestCount += 1;
        ReceivedRequestType := Request.RequestType();
        ReceivedPath := Request.Path();

        if MockTransportFailure then begin
            Response.IsSuccessfulRequest(false);
            exit(false);
        end;

        Response.HttpStatusCode(MockStatusCode);
        Response.ReasonPhrase(MockReasonPhrase);
        Response.Content.WriteFrom(MockBody);
        Response.Content.GetHeaders(ContentHeaders);
        if ContentHeaders.Contains('Content-Type') then
            ContentHeaders.Remove('Content-Type');
        ContentHeaders.Add('Content-Type', MockContentType);
        exit(false);
    end;
}

#endif
