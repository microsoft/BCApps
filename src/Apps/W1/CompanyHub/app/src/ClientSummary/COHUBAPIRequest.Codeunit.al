namespace Mirosoft.Integration.CompanyHub;

using System.Azure.Identity;

codeunit 1164 "COHUB API Request"
{
    Access = Internal;

    var
        ErrorAcquiringTokenTxt: Label 'Could not get an access token. This is required to get the data from the companies in Dynamics 365. Tenant: %1', Locked = true;
        ActivityCuesSuffixParmsTxt: Label '/AccountantPortalActivityCues', Locked = true;
        FinanceCuesSuffixParmsTxt: Label '/AccountantPortalFinanceCues', Locked = true;
        UserTasksSuffixParmsTxt: Label '/AccountantPortalUserTasks', Locked = true;
        UserTaskCompleteLbl: Label '/UserTaskSetComplete(%1)/NAV.SetComplete', Locked = true;
        TaskSourceChangedErr: Label 'Refresh the company tasks before marking this task complete. Its saved source is missing or no longer matches the environment link.';
        RefreshTasksLbl: Label 'Refresh company tasks';


    trigger OnRun()
    begin

    end;

    [Scope('OnPrem')]
    procedure InvokePostUserTaskComplete(var COHUBCompanyEndpoint: Record "COHUB Company Endpoint"; var APIResponse: Text; UserTask: Record "COHUB User Task"): Boolean
    var
        COHUBEnviroment: Record "COHUB Enviroment";
        COHUBCore: Codeunit "COHUB Core";
        CompanyEndpointRecordRef: RecordRef;
        EntityBaseUrl: Text;
        AccessToken: SecretText;
        Tenant: Text;
        UserTaskUrl: Text;
    begin
        CompanyEndpointRecordRef.GetTable(COHUBCompanyEndpoint);
        COHUBEnviroment.Get(COHUBCompanyEndpoint."Enviroment No.");
        if not GetCompanyAPIUrl(COHUBEnviroment, CompanyEndpointRecordRef, Tenant, EntityBaseUrl) then
            exit(false);
        UserTaskUrl := GetTaskCompletionUrl(GetEntityBaseUrl(EntityBaseUrl, COHUBCompanyEndpoint."Company Name"), UserTask);

        if not GetGuestAccessToken(COHUBCore.GetResourceUrl(), Tenant, AccessToken, CompanyEndpointRecordRef) then
            exit(false);

        exit(InvokeSecuredWebApiPostRequest(UserTaskUrl, AccessToken, APIResponse, CompanyEndpointRecordRef))
    end;


    [Scope('OnPrem')]
    procedure InvokeGetCompanies(var COHUBEnviroment: Record "COHUB Enviroment"; var APIResponse: Text; var CompanyAPIUrl: Text): Boolean
    var
        COHUBCore: Codeunit "COHUB Core";
        COHUBEnvironmentRecordRef: RecordRef;
        AccessToken: SecretText;
        Tenant: Text;
    begin
        COHUBEnvironmentRecordRef.GetTable(COHUBEnviroment);
        if not GetCompanyAPIUrl(COHUBEnviroment, COHUBEnvironmentRecordRef, Tenant, CompanyAPIUrl) then
            exit(false);
        if not GetGuestAccessToken(COHUBCore.GetResourceUrl(), Tenant, AccessToken, COHUBEnvironmentRecordRef) then
            exit(false);

        exit(InvokeSecuredWebApiGetRequest(CompanyAPIUrl, AccessToken, APIResponse, COHUBEnvironmentRecordRef));
    end;

    internal procedure GetTaskCompletionUrl(CurrentCompanyUrl: Text; UserTask: Record "COHUB User Task"): Text
    var
        TaskError: ErrorInfo;
    begin
        if (UserTask."Source Company Hash" = '') or (UserTask."Source Company Hash" <> UserTask.GetSourceCompanyHash(CurrentCompanyUrl)) then begin
            TaskError.Message := TaskSourceChangedErr;
            TaskError.ErrorType := ErrorType::Client;
            if not IsNullGuid(UserTask.SystemId) then begin
                TaskError.RecordId := UserTask.RecordId();
                TaskError.SystemId := UserTask.SystemId;
                TaskError.AddAction(RefreshTasksLbl, Codeunit::"COHUB Comp. Url Task Manager", 'RefreshTasksFromError');
            end;
            Error(TaskError);
        end;
        exit(CurrentCompanyUrl + StrSubstNo(UserTaskCompleteLbl, UserTask.ID));
    end;

    [Scope('OnPrem')]
    procedure InvokeActivityCuesAPI(var COHUBCompanyEndpoint: Record "COHUB Company Endpoint"; var APIResponse: Text): Boolean
    var
        CompanyUrl: Text;
    begin
        exit(InvokeAPI(COHUBCompanyEndpoint, ActivityCuesSuffixParmsTxt, APIResponse, CompanyUrl));
    end;

    [Scope('OnPrem')]
    procedure InvokeFinanceCuesAPI(var COHUBCompanyEndpoint: Record "COHUB Company Endpoint"; var APIResponse: Text): Boolean
    var
        CompanyUrl: Text;
    begin
        exit(InvokeAPI(COHUBCompanyEndpoint, FinanceCuesSuffixParmsTxt, APIResponse, CompanyUrl));
    end;

    [Scope('OnPrem')]
    procedure InvokeUserTasksAPI(var COHUBCompanyEndpoint: Record "COHUB Company Endpoint"; var APIResponse: Text; var CompanyUrl: Text): Boolean
    begin
        exit(InvokeAPI(COHUBCompanyEndpoint, UserTasksSuffixParmsTxt, APIResponse, CompanyUrl));
    end;

    [Scope('OnPrem')]
    local procedure InvokeAPI(var COHUBCompanyEndpoint: Record "COHUB Company Endpoint"; CueAPISuffix: Text; var APIResponse: Text; var CompanyUrl: Text): Boolean
    var
        COHUBEnviroment: Record "COHUB Enviroment";
        COHUBCore: Codeunit "COHUB Core";
        COHUBCompanyEndpointRecordRef: RecordRef;
        EntityBaseUrl: Text;
        AccessToken: SecretText;
        Tenant: Text;
    begin
        COHUBCompanyEndpointRecordRef.GetTable(COHUBCompanyEndpoint);
        COHUBEnviroment.Get(COHUBCompanyEndpoint."Enviroment No.");
        if not GetCompanyAPIUrl(COHUBEnviroment, COHUBCompanyEndpointRecordRef, Tenant, EntityBaseUrl) then
            exit(false);
        CompanyUrl := GetEntityBaseUrl(EntityBaseUrl, COHUBCompanyEndpoint."Company Name");

        if not GetGuestAccessToken(COHUBCore.GetResourceUrl(), Tenant, AccessToken, COHUBCompanyEndpointRecordRef) then
            exit(false);

        exit(InvokeSecuredWebApiGetRequest(CompanyUrl + CueAPISuffix, AccessToken, APIResponse, COHUBCompanyEndpointRecordRef));
    end;

    [Scope('OnPrem')]
    local procedure InvokeSecuredWebApiGetRequest(Url: Text; AccessToken: SecretText; var ResponseContent: Text; SourceRecordRef: RecordRef): Boolean;
    var
        RequestHttpClient: HttpClient;
    begin
        GetHttpClient(RequestHttpClient);
        RequestHttpClient.DefaultRequestHeaders().Add('Authorization', SecretStrSubstNo('Bearer %1', AccessToken));
        exit(InvokeWebApiGetRequestAndLogErrors(RequestHttpClient, Url, ResponseContent, SourceRecordRef));
    end;

    [Scope('OnPrem')]
    local procedure InvokeSecuredWebApiPostRequest(Url: Text; AccessToken: SecretText; var ResponseContent: Text; SourceRecordRef: RecordRef): Boolean;
    var
        RequestHttpClient: HttpClient;
    begin
        GetHttpClient(RequestHttpClient);
        RequestHttpClient.DefaultRequestHeaders().Add('Authorization', SecretStrSubstNo('Bearer %1', AccessToken));
        exit(InvokeWebApiPostRequestAndLogErrors(RequestHttpClient, Url, ResponseContent, SourceRecordRef));
    end;

    [Scope('OnPrem')]
    local procedure TryInvokeWebApiGetRequest(WebRequestHttpClient: HttpClient; Url: Text; var ResponseContent: Text; var WasSuccessful: Boolean): Boolean;
    var
        WebHttpResponseMessage: HttpResponseMessage;
        IsGetSuccess: Boolean;
    begin
        IsGetSuccess := WebRequestHttpClient.Get(Url, WebHttpResponseMessage);
        if IsGetSuccess then begin
            WebHttpResponseMessage.Content().ReadAs(ResponseContent);
            WasSuccessful := WebHttpResponseMessage.IsSuccessStatusCode();
        end;

        exit(IsGetSuccess);
    end;

    [Scope('OnPrem')]
    local procedure TryInvokeWebApiPostRequest(WebRequestHttpClient: HttpClient; Url: Text; var ResponseContent: Text; var WasSuccessful: Boolean): Boolean;
    var
        WebHttpRequestMessage: HttpRequestMessage;
        WebHttpContent: HttpContent;
        ContentHeaders: HttpHeaders;
        WebRequestHttpResponseMessage: HttpResponseMessage;
        WasRequestSuccessful: Boolean;
    begin
        WebHttpContent.GetHeaders(ContentHeaders);
        WebHttpContent.Clear();
        ContentHeaders.Clear();
        ContentHeaders.Add('Content-Type', 'application/json');
        WebHttpRequestMessage.Method('POST');
        WebHttpRequestMessage.SetRequestUri(Url);
        WasRequestSuccessful := WebRequestHttpClient.Send(WebHttpRequestMessage, WebRequestHttpResponseMessage);

        if WasRequestSuccessful then begin
            WebRequestHttpResponseMessage.Content().ReadAs(ResponseContent);
            WasSuccessful := WebRequestHttpResponseMessage.IsSuccessStatusCode();
        end;

        exit(WasRequestSuccessful);
    end;

    [Scope('OnPrem')]
    local procedure InvokeWebApiGetRequestAndLogErrors(WebRequestHttpClient: HttpClient; Url: Text; var ResponseContent: Text; SourceRecordRef: RecordRef): Boolean;
    var
        COHUBCore: Codeunit "COHUB Core";
        WasSuccessful: Boolean;
    begin
        if TryInvokeWebApiGetRequest(WebRequestHttpClient, Url, ResponseContent, WasSuccessful) then
            if WasSuccessful then
                exit(true)
            else
                COHUBCore.LogFailure(ResponseContent, SourceRecordRef)
        else begin
            COHUBCore.LogFailure(GetLastErrorText(), SourceRecordRef);
            ClearLastError();
        end;

        exit(false);
    end;

    [Scope('OnPrem')]
    local procedure InvokeWebApiPostRequestAndLogErrors(WebRequestHttpClient: HttpClient; Url: Text; var ResponseContent: Text; SourceRecordRef: RecordRef): Boolean;
    var
        COHUBCore: Codeunit "COHUB Core";
        WasSuccessful: Boolean;
    begin
        if TryInvokeWebApiPostRequest(WebRequestHttpClient, Url, ResponseContent, WasSuccessful) then
            if WasSuccessful then
                exit(true)
            else
                COHUBCore.LogFailure(ResponseContent, SourceRecordRef)
        else begin
            COHUBCore.LogFailure(GetLastErrorText(), SourceRecordRef);
            ClearLastError();
        end;

        exit(false);
    end;

    [Scope('OnPrem')]
    local procedure GetHttpClient(var WebRequestHttpClient: HttpClient)
    begin
        WebRequestHttpClient.DefaultRequestHeaders().Clear();
    end;

    [Scope('OnPrem')]
    local procedure GetCompanyAPIUrl(COHUBEnviroment: Record "COHUB Enviroment"; SourceRecordRef: RecordRef; var Tenant: Text; var CompanyAPIUrl: Text): Boolean
    var
        COHUBCore: Codeunit "COHUB Core";
        EnvironmentName: Text;
    begin
        if not COHUBCore.TryParseEnvironmentLink(COHUBEnviroment.Link, COHUBCore.GetFixedClientUrl(), Tenant, EnvironmentName) then begin
            COHUBCore.LogFailure(GetLastErrorText(), SourceRecordRef);
            ClearLastError();
            exit(false);
        end;

        CompanyAPIUrl := COHUBCore.GetFixedWebServicesUrl() + 'v2.0/' + Tenant + '/' + EnvironmentName + '/ODataV4/Company';
        exit(true);
    end;

    local procedure GetEntityBaseUrl(CompanyAPIUrl: Text; CompanyName: Text): Text
    begin
        exit(CompanyAPIUrl + '(''' + CompanyName.Replace('''', '''''') + ''')');
    end;

    [Scope('OnPrem')]
    local procedure GetGuestAccessToken(ResourceUrl: Text; Tenant: Text; var AccessToken: SecretText; SourceRecordRef: RecordRef): Boolean
    var
        AzureADMgt: Codeunit "Azure AD Mgt.";
        COHUBCore: Codeunit "COHUB Core";
    begin
        AccessToken := AzureADMgt.GetGuestAccessToken(ResourceUrl, Tenant);
        if AccessToken.IsEmpty() then begin
            COHUBCore.LogFailure(StrSubstNo(ErrorAcquiringTokenTxt, Tenant), SourceRecordRef);
            exit(false);
        end;

        exit(true);
    end;
}