// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;

codeunit 148350 "EA ERP Config Error Test"
{
    Subtype = Test;
    TestType = UnitTest;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        ErpRegistrationFailedErr: Label 'Failed to register environment with Expense Agent service. Please try again or contact support.';
        ErpUnregistrationFailedErr: Label 'Failed to unregister environment from Expense Agent service. Please try again or contact support.';
        SignInFailedErr: Label 'We couldn''t sign in to the Expense Agent service. Try again, and if the problem continues, contact your administrator.';
        ServiceUnreachableErr: Label 'We couldn''t connect to the Expense Agent service. Try again, and if the problem continues, contact your administrator.';
        CanConfigureRequiredErr: Label 'You don''t have permission to set up Expense Agent. Ask an administrator to turn on Can Configure Agent for you in Agent Access Control in Expense Management Setup.';
        AccessDeniedErr: Label 'You don''t have access to set up Expense Agent. Contact your administrator.';
        TemporarilyUnavailableErr: Label 'The Expense Agent service couldn''t complete the request right now. Try again in a few minutes.';

    [Test]
    procedure CanConfigureCodeShowsCanConfigureAgentGuidance()
    var
        EAHttpClient: Codeunit "EA Http Client";
        FailureErrorInfo: ErrorInfo;
        CorrelationId: Guid;
    begin
        // [SCENARIO 659672] A 403 carrying the Can Configure Agent error code tells the user how to get the permission
        // [GIVEN] The service rejects registration with HTTP 403 and errorCode ERP_CONFIGURE_PERMISSION_REQUIRED
        CorrelationId := CreateGuid();
        // [WHEN] The registration failure error is built
        FailureErrorInfo := EAHttpClient.GetErpConfigFailureErrorInfo('POST', true, 403, '{"status":403,"detail":"x","retryable":false,"errorCode":"ERP_CONFIGURE_PERMISSION_REQUIRED"}', CorrelationId);
        // [THEN] The message points to Can Configure Agent in Agent Access Control, any action opens Expense Management Setup, and the details carry the support context
        Assert.ExpectedMessage(CanConfigureRequiredErr, FailureErrorInfo.Message);
        if FailureErrorInfo.PageNo <> 0 then
            Assert.AreEqual(Page::"Expense Agent Setup", FailureErrorInfo.PageNo, 'The recovery action must open Expense Management Setup.');
        Assert.IsSubstring(FailureErrorInfo.DetailedMessage, '403');
        Assert.IsSubstring(FailureErrorInfo.DetailedMessage, LowerCase(Format(CorrelationId, 0, 4)));
    end;

    [Test]
    procedure OtherForbiddenShowsGenericAccessDenied()
    var
        EAHttpClient: Codeunit "EA Http Client";
        FailureErrorInfo: ErrorInfo;
    begin
        // [SCENARIO 659672] A 403 without the Can Configure Agent code is not reported as a missing Can Configure Agent permission
        // [GIVEN] The service rejects registration with HTTP 403 and only a detail text
        // [WHEN] The registration failure error is built
        FailureErrorInfo := EAHttpClient.GetErpConfigFailureErrorInfo('POST', true, 403, '{"detail":"Only expense administrators can manage ERP configurations. You need the ''Can Configure Agent'' permission in Business Central."}', CreateGuid());
        // [THEN] A generic access message without a recovery action is shown and the service text is not repeated
        Assert.ExpectedMessage(AccessDeniedErr, FailureErrorInfo.Message);
        Assert.AreEqual(0, FailureErrorInfo.PageNo, 'No recovery action is expected for an unclassified 403.');

        // [GIVEN] The service rejects registration with HTTP 403 and another error code
        // [WHEN] The registration failure error is built
        FailureErrorInfo := EAHttpClient.GetErpConfigFailureErrorInfo('POST', true, 403, '{"errorCode":"PERMISSION_DENIED","detail":"Access denied"}', CreateGuid());
        // [THEN] The generic access message is shown
        Assert.ExpectedMessage(AccessDeniedErr, FailureErrorInfo.Message);
    end;

    [Test]
    procedure StatusCodesMapToGenericMessages()
    begin
        // [SCENARIO 659672] Authentication, availability and transport failures get their own generic messages
        // [GIVEN] Failed registration responses
        // [WHEN] The registration failure errors are built
        // [THEN] Each status maps to its message
        Assert.ExpectedMessage(SignInFailedErr, GetFailureMessage('POST', true, 401, '{"detail":"Missing or invalid token"}'));
        Assert.ExpectedMessage(TemporarilyUnavailableErr, GetFailureMessage('POST', true, 503, '{"detail":"Unable to verify Business Central permissions."}'));
        Assert.ExpectedMessage(TemporarilyUnavailableErr, GetFailureMessage('DELETE', true, 429, ''));
        Assert.ExpectedMessage(ServiceUnreachableErr, GetFailureMessage('POST', false, 0, ''));
    end;

    [Test]
    procedure UnexpectedResponsesKeepRegistrationFailureMessage()
    begin
        // [SCENARIO 659672] Unexpected or malformed responses fall back to the registration or unregistration failure message
        // [GIVEN] Failed responses with server errors, non-JSON, empty, array-valued detail and malformed errorCode bodies
        // [WHEN] The failure errors are built
        // [THEN] Parsing never fails and the generic message of the operation is used
        Assert.ExpectedMessage(ErpRegistrationFailedErr, GetFailureMessage('POST', true, 500, '{"detail":"Failed to add ERP configuration"}'));
        Assert.ExpectedMessage(ErpRegistrationFailedErr, GetFailureMessage('POST', true, 422, '{"detail":[{"loc":["body","erpCode"],"msg":"bad"}]}'));
        Assert.ExpectedMessage(ErpRegistrationFailedErr, GetFailureMessage('POST', true, 502, '<html>Bad gateway</html>'));
        Assert.ExpectedMessage(AccessDeniedErr, GetFailureMessage('POST', true, 403, '{"errorCode":{"value":"ERP_CONFIGURE_PERMISSION_REQUIRED"}}'));
        Assert.ExpectedMessage(ErpUnregistrationFailedErr, GetFailureMessage('DELETE', true, 500, ''));
    end;

    local procedure GetFailureMessage(HttpMethod: Text; ResponseReceived: Boolean; HttpStatusCode: Integer; ResponseBody: Text): Text
    var
        EAHttpClient: Codeunit "EA Http Client";
        FailureErrorInfo: ErrorInfo;
    begin
        FailureErrorInfo := EAHttpClient.GetErpConfigFailureErrorInfo(HttpMethod, ResponseReceived, HttpStatusCode, ResponseBody, CreateGuid());
        exit(FailureErrorInfo.Message);
    end;
}
