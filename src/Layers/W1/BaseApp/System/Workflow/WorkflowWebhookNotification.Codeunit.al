namespace System.Automation;

using System;
using System.Environment;
using System.Text;
using System.Utilities;

codeunit 1545 "Workflow Webhook Notification"
{
    // // Intended to be called from a Task (background session)

    EventSubscriberInstance = Manual;
    Permissions = TableData "Workflow Webhook Notification" = rimd;

    trigger OnRun()
    begin
    end;

    var
        RetryCounter: Integer;
        WaitTime: Integer;
        IsInitialized: Boolean;
        FailedHttpStatusCode: Integer;
        FailedHttpReasonPhrase: Text;
        NotInitializedErr: Label 'The code unit is not initialized.';
        RemoteServerErr: Label 'The remote server returned an error: (%1) %2.', Comment = '%1 = HTTP status code; %2 = HTTP reason phrase';
        RequestFailedErr: Label 'The workflow webhook request failed before a response was received.';
        HttpErrorDetailsLbl: Label '%1 - StatusCode: %2 - StatusDescription: %3', Locked = true;
        ArgumentNullErr: Label '%1 cannot be null.', Comment = '%1=Argument';
        ArgumentEmptyErr: Label '%1 cannot be empty.', Comment = '%1=Argument';
        DataIDTxt: Label 'DataID';
        WorkflowStepInstanceIDTxt: Label 'WorkflowStepInstanceID';
        NotificationUrlTxt: Label 'NotificationUrl';
        WorkflowWebhookCategoryLbl: Label 'AL Workflow Webhook', Locked = true;
        WorkflowWebhookCorrelationGuidTxt: Label 'Correlation GUID for workflow webhook notification created: %1', Locked = true;

    procedure Initialize(RetryCount: Integer; WaitTimeInMs: Integer)
    begin
        RetryCounter := RetryCount;
        WaitTime := WaitTimeInMs;
        IsInitialized := true;
    end;

    [Scope('OnPrem')]
    procedure SendNotification(DataID: Guid; WorkflowStepInstanceID: Guid; NotificationUrl: Text; RequestedByUserEmail: Text)
    var
        WorkflowWebhookNotificationTable: Record "Workflow Webhook Notification";
    begin
        if IsInitialized = false then
            Error(NotInitializedErr);

        if IsNullGuid(DataID) then
            Error(ArgumentNullErr, DataIDTxt);

        if IsNullGuid(WorkflowStepInstanceID) then
            Error(ArgumentNullErr, WorkflowStepInstanceIDTxt);

        if NotificationUrl = '' then
            Error(ArgumentEmptyErr, NotificationUrlTxt);

        GetNotificationRecord(WorkflowWebhookNotificationTable, WorkflowStepInstanceID);
        Notify(DataID, WorkflowStepInstanceID, NotificationUrl, RequestedByUserEmail, WorkflowWebhookNotificationTable);
    end;

    procedure StartNotification(WorkflowStepInstanceID: Guid)
    var
        WorkflowWebhookNotificationTable: Record "Workflow Webhook Notification";
    begin
        GetNotificationRecord(WorkflowWebhookNotificationTable, WorkflowStepInstanceID);
        WorkflowWebhookNotificationTable.Status := WorkflowWebhookNotificationTable.Status::Pending;
        WorkflowWebhookNotificationTable.Modify(true);
    end;

    local procedure Notify(DataID: Guid; WorkflowStepInstanceID: Guid; NotificationUrl: Text; RequestedByUserEmail: Text; var WorkflowWebhookNotification: Record "Workflow Webhook Notification")
    var
        Exception: DotNet Exception;
        Retry: Boolean;
        ErrorMessage: Text;
        ErrorDetails: Text;
    begin
        RetryCounter := RetryCounter - 1;
        Clear(FailedHttpStatusCode);
        Clear(FailedHttpReasonPhrase);
        if OnPostNotificationRequest(DataID, WorkflowStepInstanceID, NotificationUrl, RequestedByUserEmail) then begin
            WorkflowWebhookNotification.Status := WorkflowWebhookNotification.Status::Sent;
            WorkflowWebhookNotification.SetErrorMessage('');
            WorkflowWebhookNotification.SetErrorDetails('');
            WorkflowWebhookNotification.Modify(true);
            Commit();
        end else begin
            Exception := GetLastErrorObject();

            ErrorMessage := Exception.Message;
            ErrorDetails := Exception.StackTrace;

            if RetryCounter > 0 then
                Retry := ShouldRetryFailure(ErrorDetails);

            if Retry then begin
                Sleep(WaitTime);
                Notify(DataID, WorkflowStepInstanceID, NotificationUrl, RequestedByUserEmail, WorkflowWebhookNotification);
            end else begin
                WorkflowWebhookNotification.SetErrorMessage(ErrorMessage);
                WorkflowWebhookNotification.SetErrorDetails(ErrorDetails);
                WorkflowWebhookNotification.Status := WorkflowWebhookNotification.Status::Failed;
                WorkflowWebhookNotification.Modify(true);
                Commit();
            end;
        end;
    end;

    local procedure ShouldRetryFailure(var ErrorDetails: Text): Boolean
    var
        DotNetExceptionHandler: Codeunit "DotNet Exception Handler";
        HttpWebResponse: DotNet HttpWebResponse;
        WebException: DotNet WebException;
    begin
        if FailedHttpStatusCode <> 0 then begin
            ErrorDetails := StrSubstNo(HttpErrorDetailsLbl, ErrorDetails, FailedHttpStatusCode, FailedHttpReasonPhrase);
            exit(ShouldRetry(FailedHttpStatusCode, FailedHttpReasonPhrase));
        end;

        // Existing OnPrem subscribers can still raise a WebException with an HTTP response.
        DotNetExceptionHandler.Collect();
        if not DotNetExceptionHandler.CastToType(WebException, GetDotNetType(WebException)) then
            exit(true);
        HttpWebResponse := WebException.Response;
        if IsNull(HttpWebResponse) then
            exit(true);
        if IsNull(HttpWebResponse.StatusCode) then
            exit(true);
        ErrorDetails := StrSubstNo(HttpErrorDetailsLbl, ErrorDetails, Format(HttpWebResponse.StatusCode), HttpWebResponse.StatusDescription);
        exit(ShouldRetry(HttpWebResponse.StatusCode, HttpWebResponse.StatusDescription));
    end;

#pragma warning disable AL0547 // Accepted violation: turning off global variable access is a breaking change for existing subscribers of this published event.
    [TryFunction]
    [IntegrationEvent(true, true)]
    [Scope('OnPrem')]
    procedure OnPostNotificationRequest(DataID: Guid; WorkflowStepInstanceID: Guid; NotificationUrl: Text; RequestedByUserEmail: Text)
    begin
    end;
#pragma warning restore AL0547

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Workflow Webhook Notification", 'OnPostNotificationRequest', '', false, false)]
    [TryFunction]
    local procedure PostNotificationRequest(var Sender: Codeunit "Workflow Webhook Notification"; DataID: Guid; WorkflowStepInstanceID: Guid; NotificationUrl: Text; RequestedByUserEmail: Text)
    begin
        Sender.PostHttpRequest(DataID, WorkflowStepInstanceID, NotificationUrl, RequestedByUserEmail);
    end;

    [TryFunction]
    [Scope('OnPrem')]
    internal procedure PostHttpRequest(DataID: Guid; WorkflowStepInstanceID: Guid; NotificationUrl: Text; RequestedByUserEmail: Text)
    var
        HttpClient: HttpClient;
        HttpRequest: HttpRequestMessage;
        HttpResponse: HttpResponseMessage;
        TransportError: Text;
    begin
        HttpRequest := CreateNotificationRequest(DataID, WorkflowStepInstanceID, NotificationUrl, RequestedByUserEmail);
        ClearLastError();
        if not HttpClient.Send(HttpRequest, HttpResponse) then begin
            TransportError := GetLastErrorText();
            if TransportError = '' then
                Error(RequestFailedErr);
            Error(TransportError);
        end;

        if not HttpResponse.IsSuccessStatusCode() then begin
            FailedHttpStatusCode := HttpResponse.HttpStatusCode();
            FailedHttpReasonPhrase := HttpResponse.ReasonPhrase();
            Error(RemoteServerErr, FailedHttpStatusCode, FailedHttpReasonPhrase);
        end;
    end;

    internal procedure CreateNotificationRequest(DataID: Guid; WorkflowStepInstanceID: Guid; NotificationUrl: Text; RequestedByUserEmail: Text) HttpRequest: HttpRequestMessage
    var
        Encoding: Codeunit Encoding;
        RequestHeaders: HttpHeaders;
        Content: HttpContent;
        ContentHeaders: HttpHeaders;
        WebhookPayload: Text;
        CorrelationGuid: Text;
    begin
        HttpRequest.SetRequestUri(NotificationUrl);
        HttpRequest.Method('POST');
        CorrelationGuid := LowerCase(System.Format(CreateGuid(), 0, 4));
        HttpRequest.GetHeaders(RequestHeaders);
        RequestHeaders.Add('clientRequestId', CorrelationGuid);
        RequestHeaders.Add('x-ms-correlation-id', CorrelationGuid);

        Session.LogMessage('0000KX6', StrSubstNo(WorkflowWebhookCorrelationGuidTxt, CorrelationGuid), Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', WorkflowWebhookCategoryLbl);

        WebhookPayload := PrepareWebhookPayload(DataID, WorkflowStepInstanceID, RequestedByUserEmail);
        // Preserve the original ASCII writer's replacement of non-ASCII characters.
        Content.WriteFrom(Encoding.Convert(65001, 20127, WebhookPayload));
        Content.GetHeaders(ContentHeaders);
        ContentHeaders.Remove('Content-Type');
        ContentHeaders.Add('Content-Type', 'application/json');
        HttpRequest.Content := Content;
    end;

    local procedure PrepareWebhookPayload(DataID: Guid; WorkflowStepInstanceID: Guid; RequestedByUserEmail: Text) WebhookPayload: Text
    var
        Company: Record Company;
        EnvironmentInformation: Codeunit "Environment Information";
        JsonPayload: JsonObject;
    begin
        JsonPayload.Add('Row Id', LowerCase(Format(DataID, 0, 4)));
        JsonPayload.Add('Workflow Step Id', LowerCase(Format(WorkflowStepInstanceID, 0, 4)));
        JsonPayload.Add('Requested By User Email', RequestedByUserEmail);

        if Company.ReadPermission then
            if Company.Get(CompanyName()) then
                JsonPayload.Add('Company Id', LowerCase(Format(Company.Id, 0, 4)));

        if EnvironmentInformation.IsSaaS() then
            JsonPayload.Add('Environment Name', EnvironmentInformation.GetEnvironmentName());

        JsonPayload.WriteTo(WebhookPayload);
    end;

    local procedure FindNotificationRecord(var WorkflowWebhookNotificationTable: Record "Workflow Webhook Notification"; WorkflowStepInstanceID: Guid): Boolean
    begin
        // Fetch current notification record
        WorkflowWebhookNotificationTable.SetRange("Workflow Step Instance ID", WorkflowStepInstanceID);
        exit(WorkflowWebhookNotificationTable.FindFirst());
    end;

    local procedure GetNotificationRecord(var WorkflowWebhookNotificationTable: Record "Workflow Webhook Notification"; WorkflowStepInstanceID: Guid)
    begin
        if not FindNotificationRecord(WorkflowWebhookNotificationTable, WorkflowStepInstanceID) then begin
            // Create Notification Record
            WorkflowWebhookNotificationTable.Init();
            WorkflowWebhookNotificationTable."Workflow Step Instance ID" := WorkflowStepInstanceID;
            WorkflowWebhookNotificationTable.Status := WorkflowWebhookNotificationTable.Status::Pending;
            WorkflowWebhookNotificationTable.Insert(true);
            FindNotificationRecord(WorkflowWebhookNotificationTable, WorkflowStepInstanceID);
        end;
    end;

    procedure GetCurrentRetryCounter(): Integer
    begin
        exit(RetryCounter);
    end;

    procedure ShouldRetry(StatusCode: Integer; StatusDescription: Text): Boolean
    begin
        if StatusCode = 404 then
            if (StatusDescription = 'WorkflowNotFound') or (StatusDescription = 'WorkflowTriggerVersionNotFound') then
                exit(false);

        if (StatusCode = 400) and (StatusDescription = 'WorkflowTriggerIsNotEnabled') then
            exit(false);

        exit(true);
    end;
}

