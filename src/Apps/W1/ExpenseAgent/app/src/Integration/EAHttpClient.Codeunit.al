// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.ExpenseAgent;

using System;
using System.Agents;
using System.Apps;
using System.Azure.Identity;
using System.Azure.KeyVault;
using System.Environment;
using System.Environment.Configuration;
using System.Reflection;
using System.Security.AccessControl;
using System.Security.Authentication;
using System.Security.Encryption;
using System.Telemetry;
using System.Utilities;

codeunit 6941 "EA Http Client"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    var
        FeatureTelemetry: Codeunit "Feature Telemetry";
        SubmitExpenseEndpointLbl: Label '/api/v1.0/expenses/process', Locked = true;
        RegisterErpConfigEndpointLbl: Label '/api/v1.0/erp/config', Locked = true;
        ContentTypeLbl: Label 'multipart/form-data; boundary=%1', Locked = true;
        ErpRegistrationFailedErr: Label 'Failed to register environment with Expense Agent service. Please try again or contact support.';
        ErpUnregistrationFailedErr: Label 'Failed to unregister environment from Expense Agent service. Please try again or contact support.';
        CouldNotGetAccessTokenErr: Label 'We couldn''t sign in to the Expense Agent service. Try again, and if the problem continues, contact your administrator.';
        ErpConfigServiceUnreachableErr: Label 'We couldn''t connect to the Expense Agent service. Try again, and if the problem continues, contact your administrator.';
        ErpConfigCanConfigureRequiredErr: Label 'You don''t have permission to set up Expense Agent. Ask an administrator to turn on Can Configure Agent for you in Agent Access Control in Expense Management Setup.';
        ErpConfigUserNotFoundErr: Label 'You don''t have permission to set up Expense Agent. Ask an administrator to add you to Agent Access Control in Expense Management Setup with Can Configure Agent turned on, and to make sure that the authentication email of your user matches the account you sign in with.';
        ErpConfigTenantMismatchErr: Label 'You can''t enable or disable Expense Agent because the Microsoft Entra organization you''re signed in with doesn''t match the organization of this Business Central environment. Sign in with an account from this organization. Guest users and external administrators can''t set up Expense Agent.';
        ErpConfigAppPermissionDeniedErr: Label 'The Expense Agent application doesn''t have the permissions it needs in Business Central. Ask your administrator to assign the missing permissions to the Expense Agent application in Microsoft Entra Applications. If another extension needs them, for example in code that runs when a company is opened, contact the developer of that extension to add the missing permissions to the extension or change its code.';
        ErpConfigAppPermissionDeniedDetailErr: Label 'The Expense Agent application doesn''t have %1 permission on table %2 %3 in Business Central. Ask your administrator to assign a permission set that includes it to the Expense Agent application in Microsoft Entra Applications. If another extension needs this permission, for example in code that runs when a company is opened, contact the developer of that extension to add the missing permission to the extension or change its code.', Comment = '%1 = permission, such as Read or Insert; %2 = table number; %3 = table name';
        ErpConfigAppEntitlementRequiredErr: Label 'The entitlements of the Expense Agent application don''t include the access it needs in Business Central, so assigning permission sets won''t fix this. If another extension needs this access, for example in code that runs when a company is opened, contact the developer of that extension. Otherwise, contact Microsoft support.';
        ErpConfigAppEntitlementRequiredDetailErr: Label 'The entitlements of the Expense Agent application don''t include %1 permission on table %2 %3 in Business Central, so assigning permission sets won''t fix this. If the table belongs to another extension or another extension needs this permission, for example in code that runs when a company is opened, contact the developer of that extension. Otherwise, contact Microsoft support.', Comment = '%1 = permission, such as Read or Insert; %2 = table number; %3 = table name';
        OpenExpenseAgentApplicationLbl: Label 'Open Expense Agent application';
        ErpConfigAccessDeniedErr: Label 'You don''t have access to set up Expense Agent. Contact your administrator.';
        ErpConfigTemporarilyUnavailableErr: Label 'The Expense Agent service couldn''t complete the request right now. Try again in a few minutes.';
        ErpConfigRetryAfterMinutesErr: Label 'The Expense Agent service couldn''t complete the request right now. Try again in %1 minutes.', Comment = '%1 = number of minutes to wait before trying again';
        ErpConfigRetryAfterDateTimeErr: Label 'The Expense Agent service couldn''t complete the request right now. Try again after %1.', Comment = '%1 = date and time after which to try again';
        HttpDateAsXmlDateTimeTok: Label '%1-%2-%3T%4Z', Locked = true;
        RetryAfterHeaderTok: Label 'Retry-After', Locked = true;
        ErpConfigFailureDetailsTxt: Label 'Operation: %1, HTTP status: %2, correlation ID: %3, time (UTC): %4', Comment = '%1 = HTTP method, such as POST or DELETE; %2 = HTTP status code or the text "No response"; %3 = correlation ID; %4 = UTC date and time';
        ErpConfigNoResponseTxt: Label 'No response';
        OpenExpenseManagementSetupLbl: Label 'Open Expense Management Setup';
        ErpConfigurePermissionRequiredCodeTok: Label 'ERP_CONFIGURE_PERMISSION_REQUIRED', Locked = true;
        ErpConfigureUserNotFoundCodeTok: Label 'ERP_CONFIGURE_USER_NOT_FOUND', Locked = true;
        ErpConfigureTenantMismatchCodeTok: Label 'ERP_CONFIGURE_TENANT_MISMATCH', Locked = true;
        ErpConfigureAppPermissionDeniedCodeTok: Label 'ERP_CONFIGURE_APP_PERMISSION_DENIED', Locked = true;
        ErpConfigureAppEntitlementRequiredCodeTok: Label 'ERP_CONFIGURE_APP_ENTITLEMENT_REQUIRED', Locked = true;
        AuthFailedCodeTok: Label 'AUTH_FAILED', Locked = true;
        ServiceParamsPropertyTok: Label 'params', Locked = true;
        ObjectTypeParamTok: Label 'objectType', Locked = true;
        ObjectIdParamTok: Label 'objectId', Locked = true;
        ObjectNameParamTok: Label 'objectName', Locked = true;
        PermissionParamTok: Label 'permission', Locked = true;
        TableDataObjectTypeTok: Label 'TableData', Locked = true;
        DigitsTok: Label '0123456789', Locked = true;
        KnownPermissionsTok: Label 'Read,Insert,Modify,Delete,Execute,IndirectRead,IndirectInsert,IndirectModify,IndirectDelete', Locked = true;
        ObjectNameForbiddenCharactersTok: Label '<>"%{}[]\/:;|`', Locked = true;
        ServiceErrorCodePropertyTok: Label 'errorCode', Locked = true;
        ServiceErrorCodeCharactersTok: Label 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_', Locked = true;
        HttpMethodDimensionTok: Label 'HttpMethod', Locked = true;
        HttpStatusCodeDimensionTok: Label 'HttpStatusCode', Locked = true;
        ServiceErrorCodeDimensionTok: Label 'ServiceErrorCode', Locked = true;
        AttachmentDispositionLbl: Label 'Content-Disposition: form-data; name="attachments"; filename="%1"', Locked = true;
        AttachmentContentTypeLbl: Label 'Content-Type: %1', Locked = true;
        FormFieldDispositionLbl: Label 'Content-Disposition: form-data; name="%1"', Locked = true;
        TextPlainUtf8Lbl: Label 'text/plain; charset=utf-8', Locked = true;
        SubmitExpenseSuccessTxt: Label 'Successfully submitted expense with attachments.', Locked = true;
        SubmitExpenseFailedTxt: Label 'Failed to submit expense with attachments.', Locked = true;
        OpenReportReminderEndpointLbl: Label '/api/v1.0/notifications/open-reports-reminder', Locked = true;
        OpenReportReminderSuccessTxt: Label 'Successfully sent open report reminder notification.', Locked = true;
        OpenReportReminderFailedTxt: Label 'Failed to send open report reminder notification.', Locked = true;
        ReimbursementEndpointLbl: Label '/api/v1.0/notifications/reimbursement', Locked = true;
        ReimbursementSuccessTxt: Label 'Successfully sent reimbursement notification.', Locked = true;
        ReimbursementFailedTxt: Label 'Failed to send reimbursement notification.', Locked = true;
        WelcomeEndpointLbl: Label '/api/v1.0/notifications/welcome', Locked = true;
        WelcomeSuccessTxt: Label 'Successfully sent welcome notification.', Locked = true;
        WelcomeFailedTxt: Label 'Failed to send welcome notification.', Locked = true;
        CorrelationIdHeaderLbl: Label 'X-Correlation-Id', Locked = true;
        CorrelationIdDimensionLbl: Label 'CorrelationId', Locked = true;
        ErpConfigRegisteredTxt: Label 'Successfully registered ERP configuration.', Locked = true;
        ErpConfigUnregisteredTxt: Label 'Successfully unregistered ERP configuration.', Locked = true;
        ErpConfigRequestFailedTxt: Label 'ERP configuration request failed. Method: %1', Locked = true;
        AccessTokenAcquiredTxt: Label 'Successfully acquired access token.', Locked = true;
        AccessTokenFailedTxt: Label 'Failed to acquire access token.', Locked = true;
        CanaryAllowlistEndpointTok: Label '/api/v1.0/canary/allowlist', Locked = true;
        ProdBaseUrlSecretNameTok: Label 'EABaseUrl', Locked = true;
        CanaryBaseUrlSecretNameTok: Label 'EABaseUrlCanary', Locked = true;
        ExpenseAgentSetupMissingTxt: Label 'Expense Agent setup is missing. The service request was not sent.', Locked = true;
        ExpenseAppBaseUrlOnPremTxt: Label 'http://localhost:5173/', Locked = true;
        ExpenseAppBaseUrlProdTxt: Label 'https://go.microsoft.com/fwlink/?LinkId=2365219', Locked = true;
        ExpenseAppBaseUrlTieTxt: Label 'https://go.microsoft.com/fwlink/?LinkId=2365220', Locked = true;
        ErpScopeHeaderTok: Label 'X-ERP-Scope', Locked = true;
        ErpScopeNamespaceHexTok: Label '7d8f2d5b0e565f2d9b396ce7f2f54844', Locked = true;
        ErpScopeErpCodeTok: Label 'business-central', Locked = true;
        ErpScopeTenantIdTok: Label 'tenant_id', Locked = true;
        ErpScopeEnvironmentNameTok: Label 'environment_name', Locked = true;
        ErpScopeCompanyIdTok: Label 'company_id', Locked = true;
        ErpScopeIdentityMissingErr: Label 'The request to the Expense Agent service was blocked because the company scope could not be calculated: the %1 value is missing. Make sure the environment is connected to Microsoft Entra ID and that you are working in an existing company, and then try again.', Comment = '%1 = name of the missing identity value, for example tenant_id, environment_name or company_id';
        ErpScopeInvalidTextErr: Label 'The request to the Expense Agent service was blocked because the company scope could not be calculated: an identity value contains invalid characters.';

    internal procedure GetExpenseAppBaseUrl(): Text
    var
        EnvironmentInfo: Codeunit "Environment Information";
        URLHelper: Codeunit "URL Helper";
    begin
        if EnvironmentInfo.IsOnPrem() then
            exit(ExpenseAppBaseUrlOnPremTxt);
        if not EnvironmentInfo.IsSaaSInfrastructure() then
            exit('');
        if URLHelper.IsTIE() or URLHelper.IsPPE() then
            exit(ExpenseAppBaseUrlTieTxt);

        exit(ExpenseAppBaseUrlProdTxt);
    end;

    [NonDebuggable]
    procedure SubmitExpenseWithAttachments(ConversationId: Text; Context: Text; OnBehalfUser: Text; var TempAttachment: Record "EA Email Attachment" temporary): Boolean
    var
        TempContentBuffer: Record "EA Email Attachment" temporary;
        ExpenseAgentSetup: Record "Expense Agent Setup";
        Client: HttpClient;
        RequestMessage: HttpRequestMessage;
        ResponseMessage: HttpResponseMessage;
        Content: HttpContent;
        Headers: HttpHeaders;
        BodyOutStream: OutStream;
        BodyInStream: InStream;
        TelemetryDimensions: Dictionary of [Text, Text];
        Url: Text;
        Boundary: Text;
        BaseUrl: SecretText;
        IsSuccess: Boolean;
    begin
        if not GetExpenseAgentBaseUrl(BaseUrl) then
            exit(false);
        Url := BaseUrl.Unwrap() + SubmitExpenseEndpointLbl;

        // Generate a unique boundary for this request
        Boundary := GenerateBoundary();

        // Build multipart/form-data body with attachments into a temporary blob
        TempContentBuffer."Entry No." := 1;
        TempContentBuffer.Insert();

        // Write the multipart body to the blob.
        // IMPORTANT: pass TextEncoding::UTF8 explicitly. The BLOB stream default is
        // TextEncoding::MSDos (OEM code page), which silently best-fit-encodes
        // characters like €, •, ° and Danish ø/å/æ to nonsense bytes.
        TempContentBuffer.Content.CreateOutStream(BodyOutStream, TextEncoding::UTF8);
        BuildMultipartFormDataWithAttachments(ConversationId, Context, TempAttachment, Boundary, BodyOutStream);
        TempContentBuffer.Modify(true);

        // Create input stream from the blob and set HTTP content.
        // UTF-8 here too for symmetry; HttpContent.WriteFrom reads raw bytes,
        // but keeping the encoding consistent avoids surprises if the read path changes.
        TempContentBuffer.CalcFields(Content);
        TempContentBuffer.Content.CreateInStream(BodyInStream, TextEncoding::UTF8);
        Content.WriteFrom(BodyInStream);

        Content.GetHeaders(Headers);
        Headers.Clear();
        Headers.Add('Content-Type', StrSubstNo(ContentTypeLbl, Boundary));

        RequestMessage.Method := 'POST';
        RequestMessage.SetRequestUri(Url);
        RequestMessage.Content := Content;

        // Add Accept header
        RequestMessage.GetHeaders(Headers);
        Headers.Add('Accept', 'application/json');
        Headers.Add('On-Behalf-Of', OnBehalfUser);
        AddErpScopeHeader(Headers);
        AddAuthHeaders(Headers);

        IsSuccess := Client.Send(RequestMessage, ResponseMessage);

        if not IsSuccess then begin
            // Transport-level failure: no HTTP response was received. A last-error call
            // stack is meaningful here, but HTTP status/reason are not available.
            TelemetryDimensions.Add('Endpoint', SubmitExpenseEndpointLbl);
            TelemetryDimensions.Add('SendFailure', 'true');
            TelemetryDimensions.Add('AttachmentCount', Format(TempAttachment.Count()));
            FeatureTelemetry.LogError('0000RIB', ExpenseAgentSetup.GetFeatureName(), SubmitExpenseFailedTxt, SubmitExpenseFailedTxt, GetLastErrorCallStack(), TelemetryDimensions);
            exit(false);
        end;

        if ResponseMessage.IsSuccessStatusCode() then begin
            FeatureTelemetry.LogUsage('0000RIF', ExpenseAgentSetup.GetFeatureName(), SubmitExpenseSuccessTxt);
            exit(true);
        end;

        // HTTP error response: no AL error was raised, so omit the (unrelated) call
        // stack and capture the HTTP status/reason instead.
        TelemetryDimensions.Add('Endpoint', SubmitExpenseEndpointLbl);
        TelemetryDimensions.Add('SendFailure', 'false');
        TelemetryDimensions.Add('HttpStatusCode', Format(ResponseMessage.HttpStatusCode()));
        TelemetryDimensions.Add('ReasonPhrase', ResponseMessage.ReasonPhrase());
        TelemetryDimensions.Add('AttachmentCount', Format(TempAttachment.Count()));
        FeatureTelemetry.LogError('0000RIB', ExpenseAgentSetup.GetFeatureName(), SubmitExpenseFailedTxt, SubmitExpenseFailedTxt, '', TelemetryDimensions);
        exit(false);
    end;

    [NonDebuggable]
    procedure SendOpenReportReminderNotification(OnBehalfUser: Text): Boolean
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        Client: HttpClient;
        RequestMessage: HttpRequestMessage;
        ResponseMessage: HttpResponseMessage;
        Headers: HttpHeaders;
        TelemetryDimensions: Dictionary of [Text, Text];
        CorrelationId: Guid;
        Url: Text;
        BaseUrl: SecretText;
        IsSuccess: Boolean;
    begin
        if not GetExpenseAgentBaseUrl(BaseUrl) then
            exit(false);
        Url := BaseUrl.Unwrap() + OpenReportReminderEndpointLbl;

        CorrelationId := CreateGuid();

        RequestMessage.Method := 'POST';
        RequestMessage.SetRequestUri(Url);

        RequestMessage.GetHeaders(Headers);
        Headers.Add('Accept', 'application/json');
        Headers.Add('On-Behalf-Of', OnBehalfUser);
        AddErpScopeHeader(Headers);
        AddCorrelationHeader(Headers, CorrelationId);
        AddAuthHeaders(Headers);

        IsSuccess := Client.Send(RequestMessage, ResponseMessage);

        if IsSuccess then
            IsSuccess := ResponseMessage.IsSuccessStatusCode();

        TelemetryDimensions.Add(CorrelationIdDimensionLbl, LowercaseGuid(CorrelationId));
        if IsSuccess then
            FeatureTelemetry.LogUsage('0000SJK', ExpenseAgentSetup.GetFeatureName(), OpenReportReminderSuccessTxt, TelemetryDimensions)
        else
            FeatureTelemetry.LogError('0000SJJ', ExpenseAgentSetup.GetFeatureName(), OpenReportReminderFailedTxt, OpenReportReminderFailedTxt, '', TelemetryDimensions);

        exit(IsSuccess);
    end;

    [NonDebuggable]
    procedure SendReimbursementNotification(OnBehalfUser: Text; PostedExpenseReportSystemId: Guid): Boolean
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        Client: HttpClient;
        RequestMessage: HttpRequestMessage;
        ResponseMessage: HttpResponseMessage;
        Content: HttpContent;
        Headers: HttpHeaders;
        TelemetryDimensions: Dictionary of [Text, Text];
        CorrelationId: Guid;
        JsonBody: Text;
        Url: Text;
        BaseUrl: SecretText;
        IsSuccess: Boolean;
    begin
        if not GetExpenseAgentBaseUrl(BaseUrl) then
            exit(false);

        Url := BaseUrl.Unwrap() + ReimbursementEndpointLbl;

        CorrelationId := CreateGuid();
        JsonBody := BuildReimbursementJson(PostedExpenseReportSystemId);

        Content.WriteFrom(JsonBody);
        Content.GetHeaders(Headers);
        Headers.Clear();
        Headers.Add('Content-Type', 'application/json');

        RequestMessage.Method := 'POST';
        RequestMessage.SetRequestUri(Url);
        RequestMessage.Content := Content;

        RequestMessage.GetHeaders(Headers);
        Headers.Add('Accept', 'application/json');
        Headers.Add('On-Behalf-Of', OnBehalfUser);
        AddErpScopeHeader(Headers);
        AddCorrelationHeader(Headers, CorrelationId);
        AddAuthHeaders(Headers);

        IsSuccess := Client.Send(RequestMessage, ResponseMessage);

        if IsSuccess then
            IsSuccess := ResponseMessage.IsSuccessStatusCode();

        TelemetryDimensions.Add(CorrelationIdDimensionLbl, LowercaseGuid(CorrelationId));
        if IsSuccess then
            FeatureTelemetry.LogUsage('0000TIL', ExpenseAgentSetup.GetFeatureName(), ReimbursementSuccessTxt, TelemetryDimensions)
        else
            FeatureTelemetry.LogError('0000TIJ', ExpenseAgentSetup.GetFeatureName(), ReimbursementFailedTxt, ReimbursementFailedTxt, '', TelemetryDimensions);

        exit(IsSuccess);
    end;

    [NonDebuggable]
    procedure SendWelcomeEmailNotification(OnBehalfUser: Text; CorrelationId: Guid): Boolean
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        Client: HttpClient;
        RequestMessage: HttpRequestMessage;
        ResponseMessage: HttpResponseMessage;
        Content: HttpContent;
        Headers: HttpHeaders;
        TelemetryDimensions: Dictionary of [Text, Text];
        Url: Text;
        BaseUrl: SecretText;
        IsSuccess: Boolean;
    begin
        if not GetExpenseAgentBaseUrl(BaseUrl) then
            exit(false);

        Url := BaseUrl.Unwrap() + WelcomeEndpointLbl;

        Content.WriteFrom('');
        Content.GetHeaders(Headers);
        Headers.Clear();
        Headers.Add('Content-Type', 'application/json');

        RequestMessage.Method := 'POST';
        RequestMessage.SetRequestUri(Url);
        RequestMessage.Content := Content;

        RequestMessage.GetHeaders(Headers);
        Headers.Add('Accept', 'application/json');
        Headers.Add('On-Behalf-Of', OnBehalfUser);
        AddErpScopeHeader(Headers);
        AddCorrelationHeader(Headers, CorrelationId);
        AddAuthHeaders(Headers);

        IsSuccess := Client.Send(RequestMessage, ResponseMessage);

        if IsSuccess then
            IsSuccess := ResponseMessage.IsSuccessStatusCode();

        TelemetryDimensions.Add(CorrelationIdDimensionLbl, LowercaseGuid(CorrelationId));
        if IsSuccess then
            FeatureTelemetry.LogUsage('0000TIM', ExpenseAgentSetup.GetFeatureName(), WelcomeSuccessTxt, TelemetryDimensions)
        else
            FeatureTelemetry.LogError('0000TIK', ExpenseAgentSetup.GetFeatureName(), WelcomeFailedTxt, WelcomeFailedTxt, '', TelemetryDimensions);

        exit(IsSuccess);
    end;

    local procedure BuildReimbursementJson(PostedExpenseReportSystemId: Guid): Text
    var
        JsonObj: JsonObject;
        JsonText: Text;
    begin
        JsonObj.Add('posted_expense_report_id', LowercaseGuid(PostedExpenseReportSystemId));
        JsonObj.WriteTo(JsonText);

        exit(JsonText);
    end;

    local procedure LowercaseGuid(SystemId: Guid): Text
    begin
        exit(LowerCase(DelChr(Format(SystemId), '=', '{}')));
    end;

    local procedure GenerateBoundary(): Text
    var
        BoundaryGuid: Guid;
    begin
        // Generate a unique boundary using a GUID (remove braces and dashes for cleaner format)
        BoundaryGuid := CreateGuid();
        exit('----Boundary' + DelChr(Format(BoundaryGuid), '=', '{}'));
    end;

    local procedure BuildMultipartFormDataWithAttachments(ConversationId: Text; Context: Text; var TempAttachment: Record "EA Email Attachment" temporary; Boundary: Text; var ContentOutStream: OutStream)
    var
        AttachmentInStream: InStream;
    begin
        // Add conversation_id field
        WriteFormField(ContentOutStream, Boundary, 'conversation_id', ConversationId);

        // Add context field. Tag it as UTF-8 so the receiver does not guess
        // a single-byte code page (default for form-data text parts is ambiguous).
        WriteFormField(ContentOutStream, Boundary, 'context', Context, TextPlainUtf8Lbl);

        // Add attachments with actual binary content
        if TempAttachment.FindSet() then
            repeat
                TempAttachment.CalcFields(Content);
                WriteTextToStream(ContentOutStream, StrSubstNo('--%1', Boundary));
                WriteTextToStream(ContentOutStream, GetCRLF());
                WriteTextToStream(ContentOutStream, StrSubstNo(AttachmentDispositionLbl, TempAttachment.FileName));
                WriteTextToStream(ContentOutStream, GetCRLF());
                WriteTextToStream(ContentOutStream, StrSubstNo(AttachmentContentTypeLbl, TempAttachment.ContentType));
                WriteTextToStream(ContentOutStream, GetCRLF());
                WriteTextToStream(ContentOutStream, GetCRLF());

                // Write actual binary content from attachment
                TempAttachment.Content.CreateInStream(AttachmentInStream);
                CopyStream(ContentOutStream, AttachmentInStream);

                WriteTextToStream(ContentOutStream, GetCRLF());
            until TempAttachment.Next() = 0;

        // Add closing boundary
        WriteTextToStream(ContentOutStream, StrSubstNo('--%1--', Boundary));
        WriteTextToStream(ContentOutStream, GetCRLF());
    end;

    local procedure WriteFormField(var ContentOutStream: OutStream; Boundary: Text; FieldName: Text; FieldValue: Text)
    begin
        WriteFormField(ContentOutStream, Boundary, FieldName, FieldValue, '');
    end;

    local procedure WriteFormField(var ContentOutStream: OutStream; Boundary: Text; FieldName: Text; FieldValue: Text; ContentType: Text)
    begin
        WriteTextToStream(ContentOutStream, StrSubstNo('--%1', Boundary));
        WriteTextToStream(ContentOutStream, GetCRLF());
        WriteTextToStream(ContentOutStream, StrSubstNo(FormFieldDispositionLbl, FieldName));
        WriteTextToStream(ContentOutStream, GetCRLF());
        if ContentType <> '' then begin
            WriteTextToStream(ContentOutStream, StrSubstNo(AttachmentContentTypeLbl, ContentType));
            WriteTextToStream(ContentOutStream, GetCRLF());
        end;
        WriteTextToStream(ContentOutStream, GetCRLF());
        WriteTextToStream(ContentOutStream, FieldValue);
        WriteTextToStream(ContentOutStream, GetCRLF());
    end;

    local procedure WriteTextToStream(var OutStream: OutStream; TextToWrite: Text)
    begin
        OutStream.WriteText(TextToWrite);
    end;

    local procedure GetCRLF(): Text
    var
        CRLF: Text;
    begin
        CRLF[1] := 13;  // CR (Carriage Return)
        CRLF[2] := 10;  // LF (Line Feed)
        exit(CRLF);
    end;

    internal procedure IsTenantOnCanaryAllowlist(): Boolean
    var
        EnvironmentInformation: Codeunit "Environment Information";
        Client: HttpClient;
        RequestMessage: HttpRequestMessage;
        ResponseMessage: HttpResponseMessage;
        Headers: HttpHeaders;
        ResponseJson: JsonObject;
        AllowedToken: JsonToken;
        ResponseText: Text;
        BaseUrl: SecretText;
        Allowed: Boolean;
    begin
        if not EnvironmentInformation.IsSaaSInfrastructure() then
            exit(false);

        if not GetProductionBaseUrl(BaseUrl) then
            exit(false);

        Client.Timeout := 5000;

        RequestMessage.Method := 'GET';
        RequestMessage.SetSecretRequestUri(SecretStrSubstNo('%1' + CanaryAllowlistEndpointTok, BaseUrl));
        RequestMessage.GetHeaders(Headers);
        Headers.Add('Accept', 'application/json');

        // Use the non-throwing auth path to avoid block the wizard from opening.
        if not TryAddAuthHeaders(Headers) then
            exit(false);

        if not Client.Send(RequestMessage, ResponseMessage) then
            exit(false);
        if not ResponseMessage.IsSuccessStatusCode() then
            exit(false);
        ResponseMessage.Content.ReadAs(ResponseText);
        if not ResponseJson.ReadFrom(ResponseText) then
            exit(false);
        if not ResponseJson.Get('allowed', AllowedToken) then
            exit(false);
        if not AllowedToken.IsValue() then
            exit(false);
        if not TryGetJsonBoolean(AllowedToken.AsValue(), Allowed) then
            exit(false);
        exit(Allowed);
    end;

    [TryFunction]
    internal procedure TryEnableHttpRequestForExpenseAgentApp()
    var
        ExtensionManagement: Codeunit "Extension Management";
        CallerModuleInfo: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(CallerModuleInfo);
        ExtensionManagement.ConfigureExtensionHttpClientRequestsAllowance(CallerModuleInfo.PackageId(), true);
    end;

    [TryFunction]
    local procedure TryGetJsonBoolean(JsonValue: JsonValue; var Value: Boolean)
    begin
        Value := JsonValue.AsBoolean();
    end;

    local procedure GetExpenseAgentBaseUrl(var BaseUrl: SecretText): Boolean
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        Clear(BaseUrl);
        if not ExpenseAgentSetup.Get() then begin
            FeatureTelemetry.LogError('0000VGO', ExpenseAgentSetup.GetFeatureName(), 'Resolve service endpoint', ExpenseAgentSetupMissingTxt);
            exit(false);
        end;

        exit(GetExpenseAgentBaseUrl(ExpenseAgentSetup."Use Canary Endpoint", BaseUrl));
    end;

    local procedure GetExpenseAgentBaseUrl(UseCanaryEndpoint: Boolean; var BaseUrl: SecretText): Boolean
    var
        AzureKeyVault: Codeunit "Azure Key Vault";
    begin
        if UseCanaryEndpoint then
            exit(AzureKeyVault.GetAzureKeyVaultSecret(CanaryBaseUrlSecretNameTok, BaseUrl));

        exit(GetProductionBaseUrl(BaseUrl));
    end;

    local procedure GetProductionBaseUrl(var BaseUrl: SecretText): Boolean
    var
        AzureKeyVault: Codeunit "Azure Key Vault";
    begin
        exit(AzureKeyVault.GetAzureKeyVaultSecret(ProdBaseUrlSecretNameTok, BaseUrl));
    end;

    [NonDebuggable]
    procedure RegisterErpConfiguration(UseCanaryEndpoint: Boolean): Boolean
    begin
        exit(SendErpConfigRequest('POST', UseCanaryEndpoint));
    end;

    [NonDebuggable]
    procedure UnregisterErpConfiguration(UseCanaryEndpoint: Boolean): Boolean
    begin
        exit(SendErpConfigRequest('DELETE', UseCanaryEndpoint));
    end;

    [NonDebuggable]
    local procedure SendErpConfigRequest(HttpMethod: Text; UseCanaryEndpoint: Boolean): Boolean
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        Client: HttpClient;
        RequestMessage: HttpRequestMessage;
        ResponseMessage: HttpResponseMessage;
        Content: HttpContent;
        Headers: HttpHeaders;
        TelemetryDimensions: Dictionary of [Text, Text];
        FailureErrorInfo: ErrorInfo;
        CorrelationId: Guid;
        JsonBody: Text;
        ResponseBody: Text;
        Url: Text;
        BaseUrl: SecretText;
    begin
        CorrelationId := CreateGuid();
        if not GetExpenseAgentBaseUrl(UseCanaryEndpoint, BaseUrl) then begin
            FailureErrorInfo := GetErpConfigFailureErrorInfo(HttpMethod, false, 0, '', CorrelationId);
            FailureErrorInfo.Message := GetErpConfigGenericFailureMessage(HttpMethod);
            Error(FailureErrorInfo);
        end;

        Url := BaseUrl.Unwrap() + RegisterErpConfigEndpointLbl;

        // Build JSON body
        JsonBody := BuildErpConfigJson();

        // Set content
        Content.WriteFrom(JsonBody);
        Content.GetHeaders(Headers);
        Headers.Clear();
        Headers.Add('Content-Type', 'application/json');

        // Configure request
        RequestMessage.Method := HttpMethod;
        RequestMessage.SetRequestUri(Url);
        RequestMessage.Content := Content;

        // Add headers
        RequestMessage.GetHeaders(Headers);
        Headers.Add('Accept', 'application/json');
        AddCorrelationHeader(Headers, CorrelationId);
        AddAuthHeaders(Headers);

        TelemetryDimensions.Add(CorrelationIdDimensionLbl, LowercaseGuid(CorrelationId));
        TelemetryDimensions.Add(HttpMethodDimensionTok, HttpMethod);

        // Send request
        if not Client.Send(RequestMessage, ResponseMessage) then begin
            FeatureTelemetry.LogError('0000RIC', ExpenseAgentSetup.GetFeatureName(), StrSubstNo(ErpConfigRequestFailedTxt, HttpMethod), StrSubstNo(ErpConfigRequestFailedTxt, HttpMethod), '', TelemetryDimensions);
            Error(GetErpConfigFailureErrorInfo(HttpMethod, false, 0, '', CorrelationId));
        end;

        if not ResponseMessage.IsSuccessStatusCode() then begin
            if not ResponseMessage.Content.ReadAs(ResponseBody) then
                ResponseBody := '';
            TelemetryDimensions.Add(HttpStatusCodeDimensionTok, Format(ResponseMessage.HttpStatusCode(), 0, 9));
            TelemetryDimensions.Add(ServiceErrorCodeDimensionTok, GetServiceErrorCode(ResponseBody));
            FeatureTelemetry.LogError('0000RID', ExpenseAgentSetup.GetFeatureName(), StrSubstNo(ErpConfigRequestFailedTxt, HttpMethod), StrSubstNo(ErpConfigRequestFailedTxt, HttpMethod), '', TelemetryDimensions);
            Error(GetErpConfigFailureErrorInfo(HttpMethod, true, ResponseMessage.HttpStatusCode(), ResponseBody, GetRetryAfterHeader(ResponseMessage), CorrelationId));
        end;

        if HttpMethod = 'POST' then
            FeatureTelemetry.LogUsage('0000RIG', ExpenseAgentSetup.GetFeatureName(), ErpConfigRegisteredTxt, TelemetryDimensions)
        else
            FeatureTelemetry.LogUsage('0000RIH', ExpenseAgentSetup.GetFeatureName(), ErpConfigUnregisteredTxt, TelemetryDimensions);

        exit(true);
    end;

    /// <summary>
    /// Builds the error shown when registering or unregistering the environment with the Expense Agent service fails.
    /// The message is chosen from the HTTP status and the service error code only; the service's own text is never shown.
    /// </summary>
    internal procedure GetErpConfigFailureErrorInfo(HttpMethod: Text; ResponseReceived: Boolean; HttpStatusCode: Integer; ResponseBody: Text; CorrelationId: Guid): ErrorInfo
    begin
        exit(GetErpConfigFailureErrorInfo(HttpMethod, ResponseReceived, HttpStatusCode, ResponseBody, '', CorrelationId));
    end;

    /// <summary>
    /// Builds the error shown when registering or unregistering the environment with the Expense Agent service fails.
    /// The message is chosen from the HTTP status, the service error code and a valid Retry-After value only; the service's own text is never shown.
    /// </summary>
    internal procedure GetErpConfigFailureErrorInfo(HttpMethod: Text; ResponseReceived: Boolean; HttpStatusCode: Integer; ResponseBody: Text; RetryAfter: Text; CorrelationId: Guid) FailureErrorInfo: ErrorInfo
    var
        StatusText: Text;
        RetryAfterMinutes: Integer;
        RetryAt: DateTime;
    begin
        FailureErrorInfo.ErrorType := ErrorType::Client;
        FailureErrorInfo.DataClassification := DataClassification::SystemMetadata;
        StatusText := ErpConfigNoResponseTxt;
        if ResponseReceived then
            StatusText := Format(HttpStatusCode, 0, 9);
        FailureErrorInfo.DetailedMessage := StrSubstNo(ErpConfigFailureDetailsTxt, HttpMethod, StatusText, LowercaseGuid(CorrelationId), Format(CurrentDateTime(), 0, 9));

        if not ResponseReceived then begin
            FailureErrorInfo.Message := ErpConfigServiceUnreachableErr;
            exit;
        end;

        case HttpStatusCode of
            401:
                FailureErrorInfo.Message := CouldNotGetAccessTokenErr;
            403:
                case GetServiceErrorCode(ResponseBody) of
                    ErpConfigurePermissionRequiredCodeTok:
                        SetErpConfigAccessControlError(FailureErrorInfo, ErpConfigCanConfigureRequiredErr);
                    ErpConfigureUserNotFoundCodeTok:
                        SetErpConfigAccessControlError(FailureErrorInfo, ErpConfigUserNotFoundErr);
                    ErpConfigureTenantMismatchCodeTok:
                        FailureErrorInfo.Message := ErpConfigTenantMismatchErr;
                    ErpConfigureAppPermissionDeniedCodeTok:
                        SetErpConfigAppPermissionError(FailureErrorInfo, ResponseBody);
                    ErpConfigureAppEntitlementRequiredCodeTok:
                        FailureErrorInfo.Message := GetErpConfigAppEntitlementMessage(ResponseBody);
                    AuthFailedCodeTok:
                        FailureErrorInfo.Message := CouldNotGetAccessTokenErr;
                    else
                        FailureErrorInfo.Message := ErpConfigAccessDeniedErr;
                end;
            429, 503:
                case true of
                    TryGetRetryAfterMinutes(RetryAfter, RetryAfterMinutes):
                        FailureErrorInfo.Message := StrSubstNo(ErpConfigRetryAfterMinutesErr, RetryAfterMinutes);
                    TryGetRetryAfterDateTime(RetryAfter, RetryAt):
                        FailureErrorInfo.Message := StrSubstNo(ErpConfigRetryAfterDateTimeErr, RetryAt);
                    else
                        FailureErrorInfo.Message := ErpConfigTemporarilyUnavailableErr;
                end;
            else
                FailureErrorInfo.Message := GetErpConfigGenericFailureMessage(HttpMethod);
        end;
    end;

    local procedure GetRetryAfterHeader(ResponseMessage: HttpResponseMessage): Text
    var
        ResponseHeaders: HttpHeaders;
        Values: List of [Text];
    begin
        ResponseHeaders := ResponseMessage.Headers();
        if not ResponseHeaders.Contains(RetryAfterHeaderTok) then
            exit('');
        if not ResponseHeaders.GetValues(RetryAfterHeaderTok, Values) then
            exit('');
        if Values.Count() = 0 then
            exit('');
        exit(Values.Get(1));
    end;

    local procedure TryGetRetryAfterMinutes(RetryAfter: Text; var RetryAfterMinutes: Integer): Boolean
    var
        RetryAfterSeconds: Integer;
    begin
        // Delta-seconds values longer than the generic "a few minutes" guidance and at most a day are shown in minutes.
        if not TryGetRetryAfterSeconds(RetryAfter, RetryAfterSeconds) then
            exit(false);
        if (RetryAfterSeconds <= 300) or (RetryAfterSeconds > 86400) then
            exit(false);
        RetryAfterMinutes := (RetryAfterSeconds + 59) div 60;
        exit(true);
    end;

    local procedure TryGetRetryAfterDateTime(RetryAfter: Text; var RetryAt: DateTime): Boolean
    var
        RetryAfterSeconds: Integer;
        WaitTime: Duration;
    begin
        // Longer delta-seconds values and HTTP-date values are shown as the time to try again.
        if TryGetRetryAfterSeconds(RetryAfter, RetryAfterSeconds) then begin
            if RetryAfterSeconds <= 86400 then
                exit(false);
            WaitTime := RetryAfterSeconds;
            RetryAt := CurrentDateTime() + WaitTime * 1000;
            exit(true);
        end;
        if not TryParseHttpDate(RetryAfter, RetryAt) then
            exit(false);
        exit(RetryAt - CurrentDateTime() > 300000);
    end;

    local procedure TryGetRetryAfterSeconds(RetryAfter: Text; var RetryAfterSeconds: Integer): Boolean
    begin
        RetryAfter := DelChr(RetryAfter, '<>', ' ');
        if (RetryAfter = '') or (DelChr(RetryAfter, '=', '0123456789') <> '') or (StrLen(RetryAfter) > 9) then
            exit(false);
        exit(Evaluate(RetryAfterSeconds, RetryAfter));
    end;

    local procedure TryParseHttpDate(RetryAfter: Text; var RetryAt: DateTime): Boolean
    var
        Parts: List of [Text];
        MonthNumber: Integer;
        DayNumber: Integer;
        YearNumber: Integer;
        TimeText: Text;
    begin
        // IMF-fixdate, for example "Wed, 21 Oct 2026 07:28:00 GMT".
        Parts := DelChr(RetryAfter, '<>', ' ').Split(' ');
        if Parts.Count() <> 6 then
            exit(false);
        if Parts.Get(6) <> 'GMT' then
            exit(false);
        MonthNumber := StrPos('JanFebMarAprMayJunJulAugSepOctNovDec', Parts.Get(3));
        if (StrLen(Parts.Get(3)) <> 3) or (MonthNumber = 0) or ((MonthNumber - 1) mod 3 <> 0) then
            exit(false);
        MonthNumber := (MonthNumber - 1) div 3 + 1;
        if not Evaluate(DayNumber, Parts.Get(2)) then
            exit(false);
        if not Evaluate(YearNumber, Parts.Get(4)) then
            exit(false);
        TimeText := Parts.Get(5);
        if (StrLen(TimeText) <> 8) or (DelChr(TimeText, '=', '0123456789:') <> '') then
            exit(false);
        exit(Evaluate(RetryAt, StrSubstNo(HttpDateAsXmlDateTimeTok, Format(YearNumber, 0, 9), PadNumber(MonthNumber), PadNumber(DayNumber), TimeText), 9));
    end;

    local procedure PadNumber(Number: Integer): Text
    begin
        if (Number >= 0) and (Number < 10) then
            exit('0' + Format(Number, 0, 9));
        exit(Format(Number, 0, 9));
    end;

    local procedure SetErpConfigAccessControlError(var FailureErrorInfo: ErrorInfo; Message: Text)
    var
        AgentSystemPermissions: Codeunit "Agent System Permissions";
    begin
        FailureErrorInfo.Message := Message;
        if AgentSystemPermissions.CurrentUserHasCanManageAllAgentsPermission() then begin
            FailureErrorInfo.PageNo := Page::"Expense Agent Setup";
            FailureErrorInfo.AddNavigationAction(OpenExpenseManagementSetupLbl);
        end;
    end;

    local procedure SetErpConfigAppPermissionError(var FailureErrorInfo: ErrorInfo; ResponseBody: Text)
    var
        AadApplication: Record "AAD Application";
        ExpenseAgentEntraApp: Codeunit "Expense Agent Entra App Mgt.";
        ObjectId: Text;
        ObjectName: Text;
        Permission: Text;
    begin
        if GetDeniedPermission(ResponseBody, ObjectId, ObjectName, Permission) then
            FailureErrorInfo.Message := StrSubstNo(ErpConfigAppPermissionDeniedDetailErr, Permission, ObjectId, ObjectName)
        else
            FailureErrorInfo.Message := ErpConfigAppPermissionDeniedErr;

        // Only users who can change the Expense Agent application get the action that opens it.
        if not (AadApplication.ReadPermission() and AadApplication.WritePermission()) then
            exit;
        if not AadApplication.Get(ExpenseAgentEntraApp.GetAadAppId()) then
            exit;
        FailureErrorInfo.PageNo := Page::"AAD Application Card";
        FailureErrorInfo.RecordId := AadApplication.RecordId();
        FailureErrorInfo.AddNavigationAction(OpenExpenseAgentApplicationLbl);
    end;

    local procedure GetErpConfigAppEntitlementMessage(ResponseBody: Text): Text
    var
        ObjectId: Text;
        ObjectName: Text;
        Permission: Text;
    begin
        if GetDeniedPermission(ResponseBody, ObjectId, ObjectName, Permission) then
            exit(StrSubstNo(ErpConfigAppEntitlementRequiredDetailErr, Permission, ObjectId, ObjectName));
        exit(ErpConfigAppEntitlementRequiredErr);
    end;

    /// <summary>
    /// Reads the denied table permission from the params of a problem response.
    /// Every part must be well-formed; otherwise nothing is returned so that free text never reaches the UI.
    /// </summary>
    local procedure GetDeniedPermission(ResponseBody: Text; var ObjectId: Text; var ObjectName: Text; var Permission: Text): Boolean
    var
        ObjectType: Text;
        ControlCharacters: Text;
    begin
        if not TryReadDeniedPermission(ResponseBody, ObjectType, ObjectId, ObjectName, Permission) then
            exit(false);
        if ObjectType <> TableDataObjectTypeTok then
            exit(false);
        if (ObjectId = '') or (StrLen(ObjectId) > 10) or (DelChr(ObjectId, '=', DigitsTok) <> '') then
            exit(false);
        if not IsKnownPermission(Permission) then
            exit(false);
        ObjectName := DelChr(ObjectName, '<>', ' ');
        if (ObjectName = '') or (StrLen(ObjectName) > 120) then
            exit(false);
        ControlCharacters := GetControlCharacters();
        if DelChr(ObjectName, '=', ObjectNameForbiddenCharactersTok + ControlCharacters) <> ObjectName then
            exit(false);
        exit(true);
    end;

    [TryFunction]
    local procedure TryReadDeniedPermission(ResponseBody: Text; var ObjectType: Text; var ObjectId: Text; var ObjectName: Text; var Permission: Text)
    var
        ResponseJson: JsonObject;
        ParamsToken: JsonToken;
        ParamsJson: JsonObject;
    begin
        ResponseJson.ReadFrom(ResponseBody);
        ResponseJson.Get(ServiceParamsPropertyTok, ParamsToken);
        ParamsJson := ParamsToken.AsObject();
        ObjectType := GetParamText(ParamsJson, ObjectTypeParamTok);
        ObjectId := GetParamText(ParamsJson, ObjectIdParamTok);
        ObjectName := GetParamText(ParamsJson, ObjectNameParamTok);
        Permission := GetParamText(ParamsJson, PermissionParamTok);
    end;

    local procedure GetParamText(ParamsJson: JsonObject; ParamName: Text): Text
    var
        ParamToken: JsonToken;
    begin
        if not ParamsJson.Get(ParamName, ParamToken) then
            exit('');
        if not ParamToken.IsValue() then
            exit('');
        if ParamToken.AsValue().IsNull() then
            exit('');
        exit(ParamToken.AsValue().AsText());
    end;

    local procedure IsKnownPermission(Permission: Text): Boolean
    begin
        exit(KnownPermissionsTok.Split(',').Contains(Permission));
    end;

    local procedure GetControlCharacters() ControlCharacters: Text
    var
        CharacterCode: Integer;
        Character: Char;
    begin
        for CharacterCode := 0 to 31 do begin
            Character := CharacterCode;
            ControlCharacters += Format(Character);
        end;
    end;

    local procedure GetErpConfigGenericFailureMessage(HttpMethod: Text): Text
    begin
        if HttpMethod = 'DELETE' then
            exit(ErpUnregistrationFailedErr);
        exit(ErpRegistrationFailedErr);
    end;

    /// <summary>
    /// Returns the errorCode of an RFC 9457 problem response, or an empty text when the body has no well-formed code.
    /// Only upper-case letters, digits and underscores are accepted so that free text from the body never reaches telemetry or the UI.
    /// </summary>
    local procedure GetServiceErrorCode(ResponseBody: Text): Text
    var
        ServiceErrorCode: Text;
    begin
        if ResponseBody = '' then
            exit('');
        if not TryReadServiceErrorCode(ResponseBody, ServiceErrorCode) then
            exit('');
        if (ServiceErrorCode = '') or (StrLen(ServiceErrorCode) > 100) then
            exit('');
        if DelChr(ServiceErrorCode, '=', ServiceErrorCodeCharactersTok) <> '' then
            exit('');
        exit(ServiceErrorCode);
    end;

    [TryFunction]
    local procedure TryReadServiceErrorCode(ResponseBody: Text; var ServiceErrorCode: Text)
    var
        ResponseJson: JsonObject;
        ErrorCodeToken: JsonToken;
    begin
        ServiceErrorCode := '';
        if not ResponseJson.ReadFrom(ResponseBody) then
            exit;
        if not ResponseJson.Get(ServiceErrorCodePropertyTok, ErrorCodeToken) then
            exit;
        if not ErrorCodeToken.IsValue() then
            exit;
        if ErrorCodeToken.AsValue().IsNull() then
            exit;
        ServiceErrorCode := ErrorCodeToken.AsValue().AsText();
    end;

    local procedure BuildErpConfigJson(): Text
    var
        Company: Record Company;
        AzureADTenant: Codeunit "Azure AD Tenant";
        EnvironmentInformation: Codeunit "Environment Information";
        NavTenantSettingsHelper: DotNet NavTenantSettingsHelper;
        RootJsonObj: JsonObject;
        ConfigDataJsonObj: JsonObject;
        JsonText: Text;
        IsEUDB: Boolean;
    begin
        // Get current company
        Company.Get(CompanyName());

        // Only the platform helper knows EUDB membership for SaaS environments;
        // on-prem/local dev defaults to false (mirrors FormatAzureRegion's SaaS gate).
        if EnvironmentInformation.IsSaaS() then
            IsEUDB := NavTenantSettingsHelper.GetAppServiceInEUDB();

        // Build configData object
        ConfigDataJsonObj.Add('tenant_id', AzureADTenant.GetAadTenantId());
        ConfigDataJsonObj.Add('environment_name', EnvironmentInformation.GetEnvironmentName());
        ConfigDataJsonObj.Add('company_id', Format(Company.Id, 0, 4));  // Format as lowercase without braces
        ConfigDataJsonObj.Add('location', FormatAzureRegion());
        ConfigDataJsonObj.Add('is_eudb', IsEUDB);

        // Build root object
        RootJsonObj.Add('erpCode', 'business-central');
        RootJsonObj.Add('configData', ConfigDataJsonObj);

        RootJsonObj.WriteTo(JsonText);
        exit(JsonText);
    end;

    local procedure AddCorrelationHeader(var Headers: HttpHeaders; CorrelationId: Guid)
    begin
        if IsNullGuid(CorrelationId) then
            exit;
        Headers.Add(CorrelationIdHeaderLbl, LowercaseGuid(CorrelationId));
    end;

    local procedure AddErpScopeHeader(var Headers: HttpHeaders)
    var
        ScopeId: Text;
    begin
        // Calculated before the header is touched so that a missing identity blocks the request.
        ScopeId := GetCurrentCompanyScopeId();
        if Headers.Contains(ErpScopeHeaderTok) then
            Headers.Remove(ErpScopeHeaderTok);
        Headers.Add(ErpScopeHeaderTok, ScopeId);
    end;

    /// <summary>
    /// Calculates the Expense Agent scope of the current tenant, environment and company on the fly.
    /// Uses the same identity values that are sent when the environment is registered with the service.
    /// </summary>
    internal procedure GetCurrentCompanyScopeId(): Text
    var
        Company: Record Company;
        AzureADTenant: Codeunit "Azure AD Tenant";
        EnvironmentInformation: Codeunit "Environment Information";
        CompanyId: Text;
    begin
        if Company.Get(CompanyName()) then
            if not IsNullGuid(Company.Id) then
                CompanyId := Format(Company.Id, 0, 4);

        exit(CalculateCompanyScopeId(AzureADTenant.GetAadTenantId(), EnvironmentInformation.GetEnvironmentName(), CompanyId));
    end;

    /// <summary>
    /// Calculates the scope as a name-based (version 5) UUID over the normalized, length-prefixed identity values.
    /// </summary>
    internal procedure CalculateCompanyScopeId(TenantId: Text; EnvironmentName: Text; CompanyId: Text): Text
    var
        ScopeName: Text;
    begin
        ScopeName := ErpScopeErpCodeTok +
            '|' + EncodeScopeComponent(NormalizeScopeComponent(TenantId, ErpScopeTenantIdTok)) +
            '|' + EncodeScopeComponent(NormalizeScopeComponent(EnvironmentName, ErpScopeEnvironmentNameTok)) +
            '|' + EncodeScopeComponent(CanonicalizeScopeCompanyId(NormalizeScopeComponent(CompanyId, ErpScopeCompanyIdTok)));

        exit(GenerateNameBasedUuid(ErpScopeNamespaceHexTok, ScopeName));
    end;

    local procedure NormalizeScopeComponent(Value: Text; ComponentName: Text): Text
    var
        Result: Text;
        WhitespaceCharacters: Text;
        WhitespaceCharacter: Char;
    begin
        WhitespaceCharacter := 9;
        WhitespaceCharacters := ' ' + Format(WhitespaceCharacter);
        WhitespaceCharacter := 10;
        WhitespaceCharacters += Format(WhitespaceCharacter);
        WhitespaceCharacter := 13;
        WhitespaceCharacters += Format(WhitespaceCharacter);
        Result := DelChr(Value, '<>', WhitespaceCharacters);
        if Result = '' then
            Error(ErpScopeIdentityMissingErr, ComponentName);
        exit(ConvertStr(Result, 'ABCDEFGHIJKLMNOPQRSTUVWXYZ', 'abcdefghijklmnopqrstuvwxyz'));
    end;

    local procedure CanonicalizeScopeCompanyId(NormalizedCompanyId: Text): Text
    var
        Remainder: Text;
        HexDigits: Text;
    begin
        Remainder := NormalizedCompanyId;
        while Remainder.StartsWith('urn:') or Remainder.StartsWith('uuid:') do
            if Remainder.StartsWith('urn:') then
                Remainder := CopyStr(Remainder, 5)
            else
                Remainder := CopyStr(Remainder, 6);

        Remainder := DelChr(Remainder, '<>', '{}');
        HexDigits := DelChr(Remainder, '=', '-');
        if (StrLen(HexDigits) <> 32) or (DelChr(HexDigits, '=', '0123456789abcdef') <> '') then
            exit(NormalizedCompanyId);

        exit(FormatHyphenatedUuid(HexDigits));
    end;

    local procedure EncodeScopeComponent(Value: Text): Text
    var
        Utf8Bytes: List of [Integer];
    begin
        AppendUtf8Bytes(Value, Utf8Bytes);
        exit(Format(Utf8Bytes.Count(), 0, 9) + ':' + Value);
    end;

    local procedure GenerateNameBasedUuid(NamespaceHex: Text; Name: Text): Text
    var
        TempBlob: Codeunit "Temp Blob";
        CryptographyManagement: Codeunit "Cryptography Management";
        TypeHelper: Codeunit "Type Helper";
        HashAlgorithmType: Option MD5,SHA1,SHA256,SHA384,SHA512;
        NameBytes: List of [Integer];
        ByteValue: Byte;
        ByteCode: Integer;
        HashOutStream: OutStream;
        HashInStream: InStream;
        Hash: Text;
        Index: Integer;
    begin
        // RFC 4122 version 5: SHA-1 over the namespace bytes (network order) followed by the UTF-8 name.
        for Index := 1 to StrLen(NamespaceHex) div 2 do
            NameBytes.Add(HexToInteger(CopyStr(NamespaceHex, Index * 2 - 1, 2)));
        AppendUtf8Bytes(Name, NameBytes);

        TempBlob.CreateOutStream(HashOutStream);
        foreach ByteCode in NameBytes do begin
            ByteValue := ByteCode;
            HashOutStream.Write(ByteValue);
        end;
        TempBlob.CreateInStream(HashInStream);

        Hash := CopyStr(LowerCase(CryptographyManagement.GenerateHash(HashInStream, HashAlgorithmType::SHA1)), 1, 32);
        if StrLen(Hash) <> 32 then
            Error(ErpScopeInvalidTextErr);

        // Set the version (5) and the RFC 4122 variant bits.
        Hash := CopyStr(Hash, 1, 12) +
            LowerCase(TypeHelper.IntToHex((HexToInteger(CopyStr(Hash, 13, 2)) mod 16) + 80)) +
            CopyStr(Hash, 15, 2) +
            LowerCase(TypeHelper.IntToHex((HexToInteger(CopyStr(Hash, 17, 2)) mod 64) + 128)) +
            CopyStr(Hash, 19);

        exit(FormatHyphenatedUuid(Hash));
    end;

    local procedure AppendUtf8Bytes(Value: Text; var Utf8Bytes: List of [Integer])
    var
        CodePoint: Integer;
        LowSurrogate: Integer;
        Index: Integer;
    begin
        Index := 1;
        while Index <= StrLen(Value) do begin
            CodePoint := Value[Index];
            if (CodePoint >= 55296) and (CodePoint <= 56319) then begin
                if Index = StrLen(Value) then
                    Error(ErpScopeInvalidTextErr);
                LowSurrogate := Value[Index + 1];
                if (LowSurrogate < 56320) or (LowSurrogate > 57343) then
                    Error(ErpScopeInvalidTextErr);
                CodePoint := 65536 + (CodePoint - 55296) * 1024 + (LowSurrogate - 56320);
                Index += 1;
            end else
                if (CodePoint >= 56320) and (CodePoint <= 57343) then
                    Error(ErpScopeInvalidTextErr);

            AppendUtf8CodePoint(CodePoint, Utf8Bytes);
            Index += 1;
        end;
    end;

    local procedure AppendUtf8CodePoint(CodePoint: Integer; var Utf8Bytes: List of [Integer])
    begin
        case true of
            CodePoint < 128:
                AddByte(Utf8Bytes, CodePoint);
            CodePoint < 2048:
                begin
                    AddByte(Utf8Bytes, 192 + CodePoint div 64);
                    AddByte(Utf8Bytes, 128 + CodePoint mod 64);
                end;
            CodePoint < 65536:
                begin
                    AddByte(Utf8Bytes, 224 + CodePoint div 4096);
                    AddByte(Utf8Bytes, 128 + (CodePoint div 64) mod 64);
                    AddByte(Utf8Bytes, 128 + CodePoint mod 64);
                end;
            else begin
                AddByte(Utf8Bytes, 240 + CodePoint div 262144);
                AddByte(Utf8Bytes, 128 + (CodePoint div 4096) mod 64);
                AddByte(Utf8Bytes, 128 + (CodePoint div 64) mod 64);
                AddByte(Utf8Bytes, 128 + CodePoint mod 64);
            end;
        end;
    end;

    local procedure AddByte(var Bytes: List of [Integer]; Value: Integer)
    begin
        Bytes.Add(Value);
    end;

    local procedure HexToInteger(HexText: Text): Integer
    var
        Result: Integer;
        Index: Integer;
    begin
        for Index := 1 to StrLen(HexText) do
            Result := Result * 16 + StrPos('0123456789abcdef', LowerCase(CopyStr(HexText, Index, 1))) - 1;
        exit(Result);
    end;

    local procedure FormatHyphenatedUuid(HexDigits: Text): Text
    begin
        exit(CopyStr(HexDigits, 1, 8) + '-' + CopyStr(HexDigits, 9, 4) + '-' + CopyStr(HexDigits, 13, 4) + '-' + CopyStr(HexDigits, 17, 4) + '-' + CopyStr(HexDigits, 21, 12));
    end;

    [NonDebuggable]
    local procedure AddAuthHeaders(var Headers: HttpHeaders)
    var
        EnvironmentInformation: Codeunit "Environment Information";
        AccessToken: SecretText;
    begin
        if not EnvironmentInformation.IsSaaS() then
            exit;

        if not TryGetAccessToken(AccessToken) then
            Error(CouldNotGetAccessTokenErr);
        if AccessToken.IsEmpty() then
            Error(CouldNotGetAccessTokenErr);
        Headers.Add('Authorization', SecretStrSubstNo('Bearer %1', AccessToken));
    end;

    [NonDebuggable]
    internal procedure IsCurrentUserGuestUser(): Boolean
    var
        User: Record User;
        EnvironmentInformation: Codeunit "Environment Information";
        TenantInformation: Codeunit "Tenant Information";
        OAuth2: Codeunit OAuth2;
        ObjectClaims: JsonObject;
        SingleClaim: JsonToken;
        AccessToken: SecretText;
        CurrentTenant: Guid;
    begin
        if not EnvironmentInformation.IsSaaS() then
            exit(false);

        // External users are stored in M365 with an authentication email that
        // looks like username_hometenant.onmicrosoft.com#EXT#@guesttenant.onmicrosoft.com;
        // the official recommendation is to check whether whe user is marked as usertype = Guest
        // instead, but to avoid a call to Graph, we limit the check to the email here.
        if User.ReadPermission() then
            if User.Get(UserSecurityId()) then
                if User."Authentication Email".Split('#EXT#@').Count > 1 then
                    exit(true);

        // We can also fall back to checking whether the current tenant is the
        // identity provider for the user tokens
        if Evaluate(CurrentTenant, TenantInformation.GetTenantId()) and not IsNullGuid(CurrentTenant) then
            if TryGetAccessToken(AccessToken) and not AccessToken.IsEmpty() then begin
                ObjectClaims := OAuth2.GetClaims(AccessToken);
                if ObjectClaims.Get('idp', SingleClaim) and SingleClaim.IsValue() then
                    if not SingleClaim.AsValue().IsNull() and not SingleClaim.AsValue().IsUndefined() then
                        if not LowerCase(SingleClaim.AsValue().AsText()).Contains(LowerCase(Format(CurrentTenant, 4))) then
                            // There is a idp claim and it does not match the current tenant,
                            // which is also indication of an external user
                            exit(true);
            end;

        exit(false);
    end;

    [TryFunction]
    local procedure TryAddAuthHeaders(var Headers: HttpHeaders)
    begin
        AddAuthHeaders(Headers);
    end;

    [TryFunction]
    [NonDebuggable]
    local procedure TryGetAccessToken(var AccessToken: SecretText)
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        AzureADMgt: Codeunit "Azure AD Mgt.";
        ExpenseAgentEntraApp: Codeunit "Expense Agent Entra App Mgt.";
        OAuth2: Codeunit OAuth2;
        Scopes: List of [Text];
        OAuthScope: Text;
        OAuthScopePatternLbl: Label 'api://%1/', Locked = true;
    begin
        OAuthScope := StrSubstNo(OAuthScopePatternLbl, ExpenseAgentEntraApp.GetAadAppId());
        Scopes.Add(OAuthScope + 'Expenses.ReadWrite.All');
        AccessToken := AzureADMgt.GetAccessTokenAsSecretText(OAuthScope, '', false);
        if AccessToken.IsEmpty() then begin
            if OAuth2.AcquireOnBehalfOfToken('', Scopes, AccessToken) then;
            if not AccessToken.IsEmpty() then
                FeatureTelemetry.LogUsage('0000UTW', ExpenseAgentSetup.GetFeatureName(), AccessTokenAcquiredTxt);
        end;
        if AccessToken.IsEmpty() then begin
            FeatureTelemetry.LogError('0000RIE', ExpenseAgentSetup.GetFeatureName(), AccessTokenFailedTxt, AccessTokenFailedTxt);
            Error(CouldNotGetAccessTokenErr);
        end;
    end;

    local procedure FormatAzureRegion(): Text
    var
        EnvironmentInformation: Codeunit "Environment Information";
        NavTenantSettingsHelper: DotNet NavTenantSettingsHelper;
        Location: Text;
    begin
        // Only get location from NavTenantSettingsHelper in SaaS environments
        if not EnvironmentInformation.IsSaaS() then
            exit('eastus');

        // Get location from NavTenantSettingsHelper (e.g., "Canada Central")
        Location := NavTenantSettingsHelper.GetAppServiceLocation();

        // Convert to lowercase and remove spaces (e.g., "canadacentral")
        Location := LowerCase(Location);
        Location := DelChr(Location, '=', ' ');

        exit(Location);
    end;
}
