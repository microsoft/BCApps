codeunit 134217 "WFWH Notifications Tests"
{
    Permissions = TableData "Workflow Webhook Notification" = rimd;
    Subtype = Test;
    TestHttpRequestPolicy = BlockOutboundRequests;
    TestPermissions = NonRestrictive;

    trigger OnRun()
    begin
        // [FEATURE] [Workflow] [Webhook] [Notification]
    end;

    var
        WorkflowWebhookNotificationTable: Record "Workflow Webhook Notification";
        WorkflowWebhookNotification: Codeunit "Workflow Webhook Notification";
        Assert: Codeunit Assert;
        MockOnPostNotificationRequest: Codeunit MockOnPostNotificationRequest;
        WorkflowStepInstanceID: Guid;
        RetryCount: Integer;
        EmptyText: Text;
        RequestCount: Integer;
        RequestWasPost: Boolean;
        RequestPath: Text;
        NotificationUrlLbl: Label 'https://workflow.example.invalid/notify', Locked = true;

    [Test]
    [Scope('OnPrem')]
    procedure WhenErrorReceived_StatusMustBeFailed()
    begin
        Initialize('ErrorReceived');
        WorkflowWebhookNotification.SendNotification(CreateGuid(), WorkflowStepInstanceID, 'abc', '');
        FindNotificationRecord();
        Assert.AreEqual(WorkflowWebhookNotificationTable.Status,
          WorkflowWebhookNotificationTable.Status::Failed, 'The notification status must be failed.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MultipleRetries_OnlyOneRecordMustExist()
    begin
        Initialize('ErrorReceived');
        WorkflowWebhookNotification.SendNotification(CreateGuid(), WorkflowStepInstanceID, 'abc', '');
        WorkflowWebhookNotificationTable.SetCurrentKey("Workflow Step Instance ID");
        WorkflowWebhookNotificationTable.SetRange("Workflow Step Instance ID", WorkflowStepInstanceID);
        Assert.AreEqual(WorkflowWebhookNotificationTable.Count, 1, 'There must be just one record for given WorkflowStepInstanceID');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure WhenNoErrorReceived_StatusMustBeSent()
    begin
        Initialize('NoErrorReceived');
        WorkflowWebhookNotification.SendNotification(CreateGuid(), WorkflowStepInstanceID, 'abc', '');
        FindNotificationRecord();
        Assert.AreEqual(WorkflowWebhookNotificationTable.Status, WorkflowWebhookNotificationTable.Status::Sent,
          'The notification status must be sent.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure WhenDataIDIsNull_ThrowError()
    var
        TmpGuid: Guid;
    begin
        WorkflowWebhookNotification.Initialize(RetryCount, 1);
        TmpGuid := CreateGuid();
        Clear(TmpGuid);
        asserterror WorkflowWebhookNotification.SendNotification(TmpGuid, CreateGuid(), 'dd', '');
        Assert.AreEqual(GetLastErrorText, 'DataID cannot be null.', 'Invalid error message.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure WhenWorkflowStepInstanceIDIsNull_ThrowError()
    var
        TmpGuid: Guid;
    begin
        WorkflowWebhookNotification.Initialize(RetryCount, 1);
        TmpGuid := CreateGuid();
        Clear(TmpGuid);
        asserterror WorkflowWebhookNotification.SendNotification(CreateGuid(), TmpGuid, 'dd', '');
        Assert.AreEqual(GetLastErrorText, 'WorkflowStepInstanceID cannot be null.', 'Invalid error message.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure WhenNotificationUrlIsNull_ThrowError()
    begin
        WorkflowWebhookNotification.Initialize(RetryCount, 1);
        asserterror WorkflowWebhookNotification.SendNotification(CreateGuid(), CreateGuid(), '', '');
        Assert.AreEqual(GetLastErrorText, 'NotificationUrl cannot be empty.', 'Invalid error message.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure WhenErrorReceived_ErrorFieldsMustNotBeBlank()
    begin
        Initialize('ErrorReceived');
        WorkflowWebhookNotification.SendNotification(CreateGuid(), WorkflowStepInstanceID, 'abc', '');
        FindNotificationRecord();
        Assert.AreNotEqual(EmptyText, WorkflowWebhookNotificationTable.GetErrorDetails(), 'The error details must not be emtpy.');
        Assert.AreEqual('abc', WorkflowWebhookNotificationTable."Error Message", 'The error message must not be emtpy.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure WhenErrorThanSuccessReceived_StatusMustBeSuccess()
    begin
        Initialize('ErrorSuccess');
        WorkflowWebhookNotification.SendNotification(CreateGuid(), WorkflowStepInstanceID, 'abc', '');
        FindNotificationRecord();
        Assert.AreEqual(WorkflowWebhookNotificationTable.Status, WorkflowWebhookNotificationTable.Status::Sent,
          'The notification status must be sent.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure WhenDotNetException_StatusMustBeFail()
    begin
        Initialize('DotNetException');
        WorkflowWebhookNotification.SendNotification(CreateGuid(), WorkflowStepInstanceID, 'abc', '');
        FindNotificationRecord();
        Assert.AreEqual(WorkflowWebhookNotificationTable.Status, WorkflowWebhookNotificationTable.Status::Failed,
          'The notification status must be failed.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure WhenWebException_Retry()
    begin
        Initialize('WebException');
        WorkflowWebhookNotification.SendNotification(CreateGuid(), WorkflowStepInstanceID, 'abc', '');
        FindNotificationRecord();
        Assert.AreEqual(WorkflowWebhookNotificationTable.Status, WorkflowWebhookNotificationTable.Status::Sent,
          'The notification status must be sent.');
        Assert.AreEqual(EmptyText, WorkflowWebhookNotificationTable."Error Message",
          'The error message must be emtpy.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SetGetErrorDetails()
    begin
        Initialize(EmptyText);
        WorkflowWebhookNotificationTable.Init();
        WorkflowWebhookNotificationTable."Workflow Step Instance ID" := WorkflowStepInstanceID;
        WorkflowWebhookNotificationTable.SetErrorDetails('asdf');
        WorkflowWebhookNotificationTable.Insert(true);
        FindNotificationRecord();
        Assert.AreEqual(WorkflowWebhookNotificationTable.GetErrorDetails(), 'asdf', 'Invalid error details');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure When400AndWorkflowTriggerIsNotEnabled_DoNotRetry()
    begin
        Assert.IsFalse(WorkflowWebhookNotification.ShouldRetry(400, 'WorkflowTriggerIsNotEnabled'), 'Retry not required.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure When404AndWorkflowNotFound_DoNotRetry()
    begin
        Assert.IsFalse(WorkflowWebhookNotification.ShouldRetry(404, 'WorkflowNotFound'), 'Retry not required.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure When404AndWorkflowTriggerVersionNotFound_DoNotRetry()
    begin
        Assert.IsFalse(WorkflowWebhookNotification.ShouldRetry(404, 'WorkflowTriggerVersionNotFound'), 'Retry not required.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure When400AndOther_AllowRetry()
    begin
        Assert.IsTrue(WorkflowWebhookNotification.ShouldRetry(400, 'othererror'), 'Retry required.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure When404AndOther_AllowRetry()
    begin
        Assert.IsTrue(WorkflowWebhookNotification.ShouldRetry(404, 'othererror'), 'Retry required.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure NotificationRequestPreservesAsciiPayloadAndCorrelationHeaders()
    var
        Request: HttpRequestMessage;
        Headers: HttpHeaders;
        Values: List of [Text];
        Payload: JsonObject;
        Body: Text;
        Email: Text;
        DataID: Guid;
        CorrelationID: Guid;
    begin
        // [SCENARIO] The webhook keeps its JSON format and ASCII wire encoding.
        // [GIVEN] An email containing a non-ASCII character.
        DataID := CreateGuid();
        WorkflowStepInstanceID := CreateGuid();
        Email := 'user@example.invalid';
        Email[1] := 252;

        // [WHEN] The notification request is built.
        Request := MockOnPostNotificationRequest.CreateNotificationRequest(DataID, WorkflowStepInstanceID, NotificationUrlLbl, Email);

        // [THEN] Both headers carry the same lower-case GUID and the JSON uses ASCII replacement.
        Request.GetHeaders(Headers);
        Headers.GetValues('clientRequestId', Values);
        Evaluate(CorrelationID, Values.Get(1));
        Assert.IsFalse(IsNullGuid(CorrelationID), 'Expected a correlation ID.');
        Assert.AreEqual(LowerCase(Format(CorrelationID, 0, 4)), Values.Get(1), 'Unexpected client request ID.');
        Clear(Values);
        Headers.GetValues('x-ms-correlation-id', Values);
        Assert.AreEqual(LowerCase(Format(CorrelationID, 0, 4)), Values.Get(1), 'Unexpected correlation ID.');
        Request.Content.GetHeaders(Headers);
        Clear(Values);
        Headers.GetValues('Content-Type', Values);
        Assert.AreEqual('application/json', Values.Get(1), 'Unexpected content type.');
        Request.Content.ReadAs(Body);
        Payload.ReadFrom(Body);
        Assert.AreEqual(LowerCase(Format(DataID, 0, 4)), Payload.GetText('Row Id'), 'Unexpected row ID.');
        Assert.AreEqual(LowerCase(Format(WorkflowStepInstanceID, 0, 4)), Payload.GetText('Workflow Step Id'), 'Unexpected step ID.');
        Assert.AreEqual('?ser@example.invalid', Payload.GetText('Requested By User Email'), 'Unexpected email encoding.');
    end;

    [Test]
    [HandlerFunctions('WorkflowNotFoundHandler')]
    [Scope('OnPrem')]
    procedure WorkflowNotFoundFailsWithoutRetry()
    begin
        // [SCENARIO] The reason phrase of a received HTTP response decides whether to retry.
        // [GIVEN] A workflow that no longer exists and two available attempts.
        WorkflowStepInstanceID := CreateGuid();
        BindHttpNotification();

        // [WHEN] The endpoint returns 404 WorkflowNotFound.
        WorkflowWebhookNotification.SendNotification(CreateGuid(), WorkflowStepInstanceID, NotificationUrlLbl, '');

        // [THEN] The notification fails immediately with the HTTP status and reason.
        FindNotificationRecord();
        Assert.AreEqual(1, RequestCount, 'A missing workflow must not be retried.');
        Assert.AreEqual(WorkflowWebhookNotificationTable.Status::Failed, WorkflowWebhookNotificationTable.Status, 'Expected failed notification.');
        Assert.IsTrue(WorkflowWebhookNotificationTable."Error Message".Contains('404'), 'Missing HTTP status.');
        Assert.IsTrue(WorkflowWebhookNotificationTable."Error Message".Contains('WorkflowNotFound'), 'Missing HTTP reason.');
        Assert.AreNotEqual('', WorkflowWebhookNotificationTable.GetErrorDetails(), 'Missing failure details.');
    end;

    [Test]
    [HandlerFunctions('RetryThenSuccessHandler')]
    [Scope('OnPrem')]
    procedure RetryableHttpResponseThenSuccessClearsFailure()
    begin
        // [SCENARIO] A retryable HTTP response is not mistaken for a successful send.
        // [GIVEN] A previously failed notification.
        Initialize('ErrorReceived');
        WorkflowWebhookNotification.SendNotification(CreateGuid(), WorkflowStepInstanceID, 'abc', '');
        BindHttpNotification();

        // [WHEN] The endpoint returns 404 with a different reason, then accepts the request.
        WorkflowWebhookNotification.SendNotification(CreateGuid(), WorkflowStepInstanceID, NotificationUrlLbl, '');

        // [THEN] The same notification is sent on retry and its earlier errors are cleared.
        FindNotificationRecord();
        Assert.AreEqual(2, RequestCount, 'Expected a retry.');
        Assert.IsTrue(RequestWasPost, 'Expected POST.');
        Assert.AreEqual(Format(NotificationUrlLbl), RequestPath, 'Unexpected notification URL.');
        Assert.AreEqual(1, WorkflowWebhookNotificationTable.Count(), 'Expected one notification.');
        Assert.AreEqual(WorkflowWebhookNotificationTable.Status::Sent, WorkflowWebhookNotificationTable.Status, WorkflowWebhookNotificationTable."Error Message");
        Assert.AreEqual('', WorkflowWebhookNotificationTable."Error Message", 'Unexpected error message.');
        Assert.AreEqual('', WorkflowWebhookNotificationTable.GetErrorDetails(), 'Unexpected error details.');
    end;

    [Test]
    [HandlerFunctions('TransportFailureHandler')]
    [Scope('OnPrem')]
    procedure TransportFailureExhaustsRetries()
    begin
        // [SCENARIO] A transport failure has no HTTP status to classify.
        // [GIVEN] A notification with two available attempts.
        WorkflowStepInstanceID := CreateGuid();
        BindHttpNotification();

        // [WHEN] Neither attempt receives a response.
        WorkflowWebhookNotification.SendNotification(CreateGuid(), WorkflowStepInstanceID, NotificationUrlLbl, '');

        // [THEN] Both attempts fail and diagnostics are retained.
        FindNotificationRecord();
        Assert.AreEqual(2, RequestCount, 'Expected both attempts.');
        Assert.AreEqual(WorkflowWebhookNotificationTable.Status::Failed, WorkflowWebhookNotificationTable.Status, 'Expected failed notification.');
        Assert.AreNotEqual('', WorkflowWebhookNotificationTable."Error Message", 'Missing transport error.');
        Assert.IsFalse(WorkflowWebhookNotificationTable."Error Message".Contains('(200)'), 'A failed send has no HTTP response.');
        Assert.AreNotEqual('', WorkflowWebhookNotificationTable.GetErrorDetails(), 'Missing transport details.');
    end;

    local procedure BindHttpNotification()
    begin
        RequestCount := 0;
        UnbindSubscription(MockOnPostNotificationRequest);
        UnbindSubscription(WorkflowWebhookNotification);
        BindSubscription(WorkflowWebhookNotification);
        WorkflowWebhookNotification.Initialize(2, 1);
    end;

    [HttpClientHandler]
    internal procedure WorkflowNotFoundHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    begin
        RequestCount += 1;
        Response.HttpStatusCode := 404;
        Response.ReasonPhrase := 'WorkflowNotFound';
        exit(false);
    end;

    [HttpClientHandler]
    internal procedure RetryThenSuccessHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    begin
        RequestCount += 1;
        RequestWasPost := Request.RequestType = HttpRequestType::POST;
        RequestPath := Request.Path;
        if RequestCount = 1 then begin
            Response.HttpStatusCode := 404;
            Response.ReasonPhrase := 'Not Found';
        end else
            Response.HttpStatusCode := 202;
        exit(false);
    end;

    [HttpClientHandler]
    internal procedure TransportFailureHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    begin
        RequestCount += 1;
        // A default success status must not take precedence over a failed Send.
        Response.HttpStatusCode := 200;
        Response.IsSuccessfulRequest := false;
        exit(false);
    end;

    [Normal]
    local procedure Initialize(ReturnType: Text)
    begin
        RetryCount := 2;
        EmptyText := '';
        WorkflowWebhookNotification.Initialize(RetryCount, 1);
        WorkflowWebhookNotificationTable.DeleteAll();
        WorkflowStepInstanceID := '{BE62A3E0-0518-498D-A27D-023E2736E9E1}';
        UnbindSubscription(WorkflowWebhookNotification);
        UnbindSubscription(MockOnPostNotificationRequest);
        BindSubscription(MockOnPostNotificationRequest);
        MockOnPostNotificationRequest.SetReturnType(ReturnType);
    end;

    [Normal]
    local procedure FindNotificationRecord()
    begin
        WorkflowWebhookNotificationTable.SetCurrentKey("Workflow Step Instance ID");
        WorkflowWebhookNotificationTable.SetRange("Workflow Step Instance ID", WorkflowStepInstanceID);
        WorkflowWebhookNotificationTable.FindFirst();
    end;
}

