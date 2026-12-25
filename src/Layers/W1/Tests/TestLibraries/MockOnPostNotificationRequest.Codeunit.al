codeunit 132496 MockOnPostNotificationRequest
{
    EventSubscriberInstance = Manual;
    SingleInstance = false;

    trigger OnRun()
    begin
    end;

    var
        ReturnType: Text;
        ReceivedErr: Label 'abc';

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Workflow Webhook Notification", 'OnPostNotificationRequest', '', false, false)]
    [TryFunction]
    [Normal]
    [Scope('OnPrem')]
    procedure MockOnPostNotificationRequest(var Sender: Codeunit "Workflow Webhook Notification"; DataID: Guid; WorkflowStepInstanceID: Guid; NotificationUrl: Text)
    begin
        case ReturnType of
            'NoErrorReceived':
                exit;
            'ErrorReceived', 'DotNetException':
                Error(ReceivedErr);
            'ErrorSuccess', 'WebException':
                if Sender.GetCurrentRetryCounter() = 1 then
                    Error(ReceivedErr);
        end;
    end;

    [Scope('OnPrem')]
    procedure SetReturnType(Value: Text)
    begin
        ReturnType := Value;
    end;

    [Scope('OnPrem')]
    procedure CreateNotificationRequest(DataID: Guid; WorkflowStepInstanceID: Guid; NotificationUrl: Text; RequestedByUserEmail: Text): HttpRequestMessage
    var
        WorkflowWebhookNotification: Codeunit "Workflow Webhook Notification";
    begin
        // TestHttpRequestMessage exposes the URL and method, but not headers or content.
        exit(WorkflowWebhookNotification.CreateNotificationRequest(DataID, WorkflowStepInstanceID, NotificationUrl, RequestedByUserEmail));
    end;
}

