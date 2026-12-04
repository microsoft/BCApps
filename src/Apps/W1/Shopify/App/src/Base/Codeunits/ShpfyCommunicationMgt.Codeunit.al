// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify;

using System.Azure.KeyVault;
using System.Environment;
using System.Telemetry;

/// <summary>
/// Codeunit Shpfy Communication Mgt. (ID 30103).
/// </summary>
codeunit 30103 "Shpfy Communication Mgt."
{
    Access = Internal;
    SingleInstance = true;

    var
        Shop: Record "Shpfy Shop";
        GraphQLQueries: Codeunit "Shpfy GraphQL Queries";
        NextExecutionTime: DateTime;
        VersionTok: Label '2026-07', Locked = true;
        OutgoingRequestsNotEnabledConfirmLbl: Label 'Importing data to your Shopify shop is not enabled, do you want to go to shop card to enable?';
        OutgoingRequestsNotEnabledErr: Label 'Importing data to your Shopify shop is not enabled, navigate to shop card to enable.';
        CategoryTok: Label 'Shopify Integration', Locked = true;
        QueryParamTooLongTxt: Label 'Query param length exceeded 50000.', Locked = true;
        QueryParamTooLongErr: Label 'Request length exceeded Shopify API limit.';
        ProductCreateQueryParamTooLongErr: Label 'Request length exceeded Shopify API limit. This may be due to longer marketing text or embed images.';
        RequestTelemetryLbl: Label '%1 request with ID %2 has been made to Shopify.', Comment = '%1 - method, %2 - request ID', Locked = true;
        AccessTokenRejectedErr: Label 'Shopify rejected the access token for store "%1" after token acquisition. Contact your administrator.', Comment = '%1 = Store';
        NoAccessTokenErr: Label 'No Access token for the store "%1".\Please request an access token for this store.', Comment = '%1 = Store';
        ChangedScopeErr: Label 'The application scope is changed, please request a new access token for the store "%1".', Comment = '%1 = Store';
        ApiVersionOutOfSupportErr: Label 'The Shopify Admin API used by your current Shopify connector is no longer supported. To continue using the Shopify connector, please upgrade the Shopify connector and your Business Central environment.';
        ApiVersionOutOfSupportTxt: Label 'Shopify API version %1 is out of support, expiry date was %2', Comment = '%1 - api version, %2 - expiry date', Locked = true;
        MissingApiVersionExpiryDateTxt: Label 'The api version expiry date has not been initialized.', Locked = true;
        ApiVersionExpiryDateAKVSecretNameLbl: Label 'ShopifyApiVersionExpiryDate', Locked = true;
        CannotParseParametersTxt: Label 'Cannot parse parameters.', Locked = true;
        ApiVersionNotFoundTxt: Label 'Api version %1 is not found.', Comment = '%1 - api version', Locked = true;
        GraphQLThrottledTxt: Label 'Shopify GraphQL request %1 was throttled.', Comment = '%1 - request ID', Locked = true;

    /// <summary> 
    /// Create Web Request URL.
    /// </summary>
    /// <param name="UrlPath">Parameter of type Text.</param>
    /// <returns>Return value of type Text.</returns>
    internal procedure CreateWebRequestURL(UrlPath: Text): Text
    begin
        exit(CreateWebRequestURL(UrlPath, ApiVersion()))
    end;

    /// <summary> 
    /// Create Web Request URL.
    /// </summary>
    /// <param name="UrlPath">Parameter of type Text.</param>
    /// <param name="Version">Parameter of type Text.</param>
    /// <returns>Return value of type Text.</returns>
    internal procedure CreateWebRequestURL(UrlPath: Text; Version: Text): Text
    var
        AuthenticationMgt: Codeunit "Shpfy Authentication Mgt.";
    begin
        Shop.TestField("Shopify URL");
        AuthenticationMgt.AssertValidShopUrl(Shop."Shopify URL");

        if UrlPath.StartsWith('gift_cards') then
            if Shop."Shopify URL".EndsWith('/') then
                exit(Shop."Shopify URL" + 'admin/' + UrlPath)
            else
                exit(Shop."Shopify URL" + '/admin/' + UrlPath)
        else
            if Shop."Shopify URL".EndsWith('/') then
                exit(Shop."Shopify URL" + 'admin/api/' + Version + '/' + UrlPath)
            else
                exit(Shop."Shopify URL" + '/admin/api/' + Version + '/' + UrlPath);
    end;

    /// <summary> 
    /// Description for ExecuteGraphQL.
    /// </summary>
    /// <param name="GraphQLType">Parameter of type Enum "Shopify GraphQL Type".</param>
    /// <returns>Return variable "JsonToken".</returns>
    internal procedure ExecuteGraphQL(GraphQLType: Enum "Shpfy GraphQL Type"): JsonToken
    var
        Parameters: Dictionary of [Text, Text];
    begin
        exit(ExecuteGraphQL(GraphQLType, Parameters));
    end;

    /// <summary> 
    /// Description for ExecuteGraphQL.
    /// </summary>
    /// <param name="GraphQLType">Parameter of type Enum "Shopify GraphQL Type".</param>
    /// <param name="Parameters">Parameter of type Dictionary of [Text, Text].</param>
    /// <returns>Return variable "JsonToken".</returns>
    internal procedure ExecuteGraphQL(GraphQLType: Enum "Shpfy GraphQL Type"; Parameters: Dictionary of [Text, Text]): JsonToken
    begin
        exit(ExecuteGraphQL(GraphQLType, Parameters, true));
    end;

    /// <summary> 
    /// Execute GraphQL.
    /// </summary>
    /// <param name="GraphQLType">Parameter of type Enum "Shopify GraphQL Type".</param>
    /// <param name="Parameters">Parameter of type Dictionary of [Text, Text].</param>
    /// <param name="CheckOutgoingRequest">Parameter of type Boolean.</param>
    /// <returns>Return variable "JsonToken".</returns>
    internal procedure ExecuteGraphQL(GraphQLType: Enum "Shpfy GraphQL Type"; Parameters: Dictionary of [Text, Text]; CheckOutgoingRequest: Boolean): JsonToken
    var
        ExpectedCost: Integer;
        GraphQLQuery: Text;
        ResponseHeaders: HttpHeaders;
    begin
        GraphQLQuery := GraphQLQueries.GetQuery(GraphQLType, Parameters, ExpectedCost);
        exit(ExecuteGraphQL(GraphQLQuery, ResponseHeaders, ExpectedCost, CheckOutgoingRequest, GraphQLQueries.GetGraphQLTypeName(GraphQLType)));
    end;

    internal procedure CheckGraphQLAccess(GraphQLType: Enum "Shpfy GraphQL Type"; FieldName: Text): Boolean
    var
        ResponseHeaders: HttpHeaders;
        ExpectedCost: Integer;
        GraphQLQuery: Text;
        JResponse: JsonToken;
        JField: JsonToken;
        InvalidAccessCheckResponseErr: Label 'The response from Shopify did not contain the expected %1 data.', Comment = '%1 = GraphQL field name';
    begin
        GraphQLQuery := GraphQLQueries.GetQueryWithCost(GraphQLType, ExpectedCost);
        JResponse := ExecuteGraphQL(GraphQLQuery, ResponseHeaders, ExpectedCost, true, GraphQLQueries.GetGraphQLTypeName(GraphQLType), FieldName);
        if JResponse.AsObject().Contains('errors') then
            exit(false);

        if not JResponse.SelectToken('data.' + FieldName, JField) then
            Error(InvalidAccessCheckResponseErr, FieldName);
        if not JField.IsObject() then
            Error(InvalidAccessCheckResponseErr, FieldName);
        exit(true);
    end;

    /// <summary> 
    /// Execute GraphQL.
    /// </summary>
    /// <param name="GraphQLQuery">Parameter of type Text.</param>
    /// <returns>Return value of type JsonToken.</returns>
    internal procedure ExecuteGraphQL(GraphQLQuery: Text): JsonToken
    begin
        exit(ExecuteGraphQL(GraphQLQuery, 10));
    end;

    /// <summary> 
    /// Description for ExecuteGraphQL.
    /// </summary>
    /// <param name="GraphQLQuery">Parameter of type Text.</param>
    /// <param name="ExpectedCost">Parameter of type Decimal.</param>
    /// <returns>Return variable "JsonToken".</returns>
    internal procedure ExecuteGraphQL(GraphQLQuery: Text; ExpectedCost: Decimal): JsonToken
    var
        ResponseHeaders: HttpHeaders;
    begin
        exit(ExecuteGraphQL(GraphQLQuery, ResponseHeaders, ExpectedCost, true));
    end;

    /// <summary> 
    /// Description for ExecuteGraphQL.
    /// </summary>
    /// <param name="GraphQLQuery">Parameter of type Text.</param>
    /// <param name="ResponseHeaders">Parameter of type HttpHeaders.</param>
    /// <param name="ExpectedCost">Parameter of type Decimal.</param>
    /// <returns>Return variable JResponse of type JsonToken.</returns>
    internal procedure ExecuteGraphQL(GraphQLQuery: Text; var ResponseHeaders: HttpHeaders; ExpectedCost: Decimal; CheckOutgoingRequest: Boolean) JResponse: JsonToken
    begin
        exit(ExecuteGraphQL(GraphQLQuery, ResponseHeaders, ExpectedCost, CheckOutgoingRequest, ''));
    end;

    local procedure ExecuteGraphQL(GraphQLQuery: Text; var ResponseHeaders: HttpHeaders; ExpectedCost: Decimal; CheckOutgoingRequest: Boolean; GraphQLTypeName: Text): JsonToken
    begin
        exit(ExecuteGraphQL(GraphQLQuery, ResponseHeaders, ExpectedCost, CheckOutgoingRequest, GraphQLTypeName, ''));
    end;

    local procedure ExecuteGraphQL(GraphQLQuery: Text; var ResponseHeaders: HttpHeaders; ExpectedCost: Decimal; CheckOutgoingRequest: Boolean; GraphQLTypeName: Text; AccessCheckField: Text) JResponse: JsonToken
    var
        ShpfyGraphQLRateLimit: Codeunit "Shpfy GraphQL Rate Limit";
        ShpfyJsonHelper: Codeunit "Shpfy Json Helper";
        ReceivedData: Text;
        ErrorOnShopifyErr: Label 'Error(s) on Shopify:\ \%1', Comment = '%1 = Errors from json structure.';
        NoJsonErr: Label 'The response from Shopify contains no JSON. \Requested: %1 \Response: %2', Comment = '%1 = The request = %2 = Received data';
    begin
        CheckQueryLength(GraphQLQuery);
        ShpfyGraphQLRateLimit.WaitForRequestAvailable(ExpectedCost);
        ReceivedData := ExecuteWebRequest(CreateWebRequestURL('graphql.json'), 'POST', GraphQLQuery, ResponseHeaders, 3, CheckOutgoingRequest, GraphQLTypeName);
        if JResponse.ReadFrom(ReceivedData) then begin
            ShpfyGraphQLRateLimit.SetQueryCost(ShpfyJsonHelper.GetJsonToken(JResponse, 'extensions.cost.throttleStatus'));
            while JResponse.AsObject().Contains('errors') and Format(JResponse).Contains('THROTTLED') do begin
                LogGraphQLThrottledTelemetry(JResponse, ExpectedCost, ResponseHeaders);
                ShpfyGraphQLRateLimit.WaitForRequestAvailable(ExpectedCost);
                if JResponse.ReadFrom(ExecuteWebRequest(CreateWebRequestURL('graphql.json'), 'POST', GraphQLQuery, ResponseHeaders, 3, CheckOutgoingRequest, GraphQLTypeName)) then
                    ShpfyGraphQLRateLimit.SetQueryCost(ShpfyJsonHelper.GetJsonToken(JResponse, 'extensions.cost.throttleStatus'));
            end;
            if JResponse.AsObject().Contains('errors') then
                if not IsAccessDeniedForField(JResponse, AccessCheckField) then
                    Error(ErrorOnShopifyErr, Format(ShpfyJsonHelper.GetJsonToken(JResponse, 'errors')));
        end else
            Error(NoJsonErr, GraphQLQuery, ReceivedData);
    end;

    local procedure IsAccessDeniedForField(JResponse: JsonToken; FieldName: Text): Boolean
    var
        JsonHelper: Codeunit "Shpfy Json Helper";
        JErrors: JsonArray;
        JPath: JsonArray;
        JError: JsonToken;
        JField: JsonToken;
    begin
        if FieldName = '' then
            exit(false);
        if not JsonHelper.GetJsonArray(JResponse, JErrors, 'errors') then
            exit(false);
        if JErrors.Count() = 0 then
            exit(false);

        foreach JError in JErrors do begin
            if not JError.IsObject() then
                exit(false);
            if JsonHelper.GetValueAsText(JError, 'extensions.code') <> 'ACCESS_DENIED' then
                exit(false);
            if not JsonHelper.GetJsonArray(JError, JPath, 'path') then
                exit(false);
            if JPath.Count() <> 1 then
                exit(false);
            JPath.Get(0, JField);
            if JsonHelper.GetValueAsText(JField, '') <> FieldName then
                exit(false);
        end;
        exit(true);
    end;

    /// <summary> 
    /// Execute Web Request.
    /// </summary>
    /// <param name="Url">Parameter of type Text.</param>
    /// <param name="Method">Parameter of type Text.</param>
    /// <param name="Request">Parameter of type Text.</param>
    /// <returns>Return value of type Text.</returns>
    internal procedure ExecuteWebRequest(Url: Text; Method: Text; Request: Text): Text
    var
        ResponseHeaders: HttpHeaders;
    begin
        exit(ExecuteWebRequest(Url, Method, Request, ResponseHeaders));
    end;

    /// <summary> 
    /// Execute Web Request.
    /// </summary>
    /// <param name="Url">Parameter of type Text.</param>
    /// <param name="Method">Parameter of type Text.</param>
    /// <param name="Request">Parameter of type Text.</param>
    /// <param name="ResponseHeaders">Parameter of type HttpHeaders.</param>
    /// <returns>Return variable "Response" of type Text.</returns>
    internal procedure ExecuteWebRequest(Url: Text; Method: Text; Request: Text; var ResponseHeaders: HttpHeaders) Response: Text
    begin
        exit(ExecuteWebRequest(Url, Method, Request, ResponseHeaders, 5, true));
    end;

    /// <summary>
    /// ExecuteWebRequest.
    /// </summary>
    /// <param name="Url">Text.</param>
    /// <param name="Method">Text.</param>
    /// <param name="Request">Text.</param>
    /// <param name="ResponseHeaders">VAR HttpHeaders.</param>
    /// <param name="MaxRetries">Integer.</param>
    /// <param name="CheckOutgoingRequest">Boolean.</param>
    /// <returns>Return variable Response of type Text.</returns>
    internal procedure ExecuteWebRequest(Url: Text; Method: Text; Request: Text; var ResponseHeaders: HttpHeaders; MaxRetries: Integer; CheckOutgoingRequest: Boolean) Response: Text
    begin
        exit(ExecuteWebRequest(Url, Method, Request, ResponseHeaders, MaxRetries, CheckOutgoingRequest, ''));
    end;

    local procedure ExecuteWebRequest(Url: Text; Method: Text; Request: Text; var ResponseHeaders: HttpHeaders; MaxRetries: Integer; CheckOutgoingRequest: Boolean; GraphQLTypeName: Text) Response: Text
    var
        AuthenticationMgt: Codeunit "Shpfy Authentication Mgt.";
        FeatureTelemetry: Codeunit "Feature Telemetry";
        Wait: Duration;
        HttpClient: HttpClient;
        HttpRequestMessage: HttpRequestMessage;
        HttpResponseMessage: HttpResponseMessage;
        RetryCounter: Integer;
        Sent: Boolean;
        AuthenticationRetried: Boolean;
        UsedTokenGeneration: Guid;
    begin
        FeatureTelemetry.LogUptake('0000HUV', 'Shopify', Enum::"Feature Uptake Status"::Used);
        if CheckOutgoingRequest then
            CheckOutgoingRequests(Url, Method, Request);

        CreateHttpRequestMessage(Url, Method, Request, HttpRequestMessage, UsedTokenGeneration);

        Wait := 100;

        if Format(NextExecutionTime) = '' then
            NextExecutionTime := CurrentDateTime - Wait;

        if CurrentDateTime < (NextExecutionTime) then begin
            Wait := (NextExecutionTime - CurrentDateTime);
            if Wait > 0 then
                Sleep(Wait);
        end;

        Sent := HttpClient.Send(HttpRequestMessage, HttpResponseMessage);
        while Sent and not HttpResponseMessage.IsBlockedByEnvironment() do begin
            if HttpResponseMessage.HttpStatusCode() = 401 then begin
                if AuthenticationRetried then
                    break;
                if not HandleUnauthorizedResponse(HttpResponseMessage, UsedTokenGeneration) then
                    break;
                AuthenticationRetried := true;
            end else begin
                if (RetryCounter >= MaxRetries) or not EvaluateResponse(HttpResponseMessage) then
                    break;
                RetryCounter += 1;
                Sleep(1000);
                LogShopifyRequest(Url, Method, Request, HttpResponseMessage, Response, RetryCounter, GraphQLTypeName);
            end;
            Clear(HttpClient);
            Clear(HttpRequestMessage);
            Clear(HttpResponseMessage);
            CreateHttpRequestMessage(Url, Method, Request, HttpRequestMessage, UsedTokenGeneration);
            Sent := HttpClient.Send(HttpRequestMessage, HttpResponseMessage);
        end;
        if Sent and (HttpResponseMessage.HttpStatusCode() = 401) then begin
            AuthenticationMgt.InvalidateAccessToken(Shop.GetStoreName(), UsedTokenGeneration);
            Error(AccessTokenRejectedErr, Shop.GetStoreName());
        end;
        if GetContent(HttpResponseMessage, Response) then;
        ResponseHeaders := HttpResponseMessage.Headers();
        LogShopifyRequest(Url, Method, Request, HttpResponseMessage, Response, RetryCounter, GraphQLTypeName);
        Commit();
    end;

    [NonDebuggable]
    internal procedure Post(var Client: HttpClient; Url: Text; Content: HttpContent; var Response: HttpResponseMessage)
    begin
        Client.Post(Url, Content, Response);
    end;

    [NonDebuggable]
    internal procedure Get(var Client: HttpClient; Url: Text; var Response: HttpResponseMessage)
    begin
        Client.Get(Url, Response);
    end;

    [TryFunction]
    local procedure GetContent(HttpResponseMsg: HttpResponseMessage; var Response: Text)
    begin
        HttpResponseMsg.Content.ReadAs(Response);
    end;

    /// <summary> 
    /// Get Id Of GId.
    /// </summary>
    /// <param name="GId">Parameter of type Text.</param>
    /// <returns>Return variable "Result" of type BigInteger.</returns>
    internal procedure GetIdOfGId(GId: Text) Result: BigInteger
    var
        Parts: List of [Text];
    begin
        GId.Split('?').Get(1, GId);
        Parts := GId.Split('/');
        GId := Parts.Get(Parts.Count);
        if Evaluate(Result, GId) then;
    end;

    /// <summary> 
    /// Set Shop.
    /// </summary>
    /// <param name="ShopifyShop">Parameter of type Record "Shopify Shop".</param>
    internal procedure SetShop(ShopifyShop: Record "Shpfy Shop")
    begin
        Shop := ShopifyShop;
    end;

    /// <summary> 
    /// Api Version.
    /// </summary>
    /// <returns>Return value of type Text.</returns>
    local procedure ApiVersion(): Text
    begin
        CheckApiVersion();
        exit(VersionTok);
    end;

    /// <summary> 
    /// Description for ConvertToCleanOptionValue.
    /// </summary>
    /// <param name="Data">Parameter of type Text.</param>
    /// <returns>Return variable "Text".</returns>
    internal procedure ConvertToCleanOptionValue(Data: Text): Text
    var
        Words: List of [Text];
        Word: Text;
        Result: TextBuilder;
    begin
        Words := Data.Split('::');
        Words := Words.Get(Words.Count).Replace('_', ' ').Split(' ');
        foreach Word in Words do
            if Word <> '' then begin
                Result.Append(Word.Substring(1, 1).ToUpper());
                Result.Append(Word.Substring(2).ToLower());
                Result.Append(' ');
            end;
        exit(Result.ToText().TrimEnd());
    end;

    [NonDebuggable]
    /// <summary> 
    /// Create Http Request Message.
    /// </summary>
    /// <param name="Url">Parameter of type text.</param>
    /// <param name="Method">Parameter of type Text.</param>
    /// <param name="Request">Parameter of type Text.</param>
    /// <param name="HttpRequestMsg">Parameter of type HttpRequestMessage.</param>
    /// <param name="UsedTokenGeneration">Generation of the access token used by this request.</param>
    local procedure CreateHttpRequestMessage(Url: text; Method: Text; Request: Text; var HttpRequestMsg: HttpRequestMessage; var UsedTokenGeneration: Guid)
    var
        HttpContent: HttpContent;
        ContentHttpHeaders: HttpHeaders;
        HttpHeaders: HttpHeaders;
        AccessToken: SecretText;
    begin
        HttpRequestMsg.SetRequestUri(url);
        HttpRequestMsg.GetHeaders(HttpHeaders);

        AccessToken := GetAccessToken(Shop, UsedTokenGeneration);

        HttpHeaders.Add('X-Shopify-Access-Token', AccessToken);
        HttpRequestMsg.Method := Method;

        if Method in ['POST', 'PUT'] then begin
            HttpContent.WriteFrom(Request);
            HttpContent.GetHeaders(ContentHttpHeaders);
            if ContentHttpHeaders.Contains('Content-Type') then
                ContentHttpHeaders.Remove('Content-Type');
            ContentHttpHeaders.Add('Content-Type', 'application/json');
            HttpRequestMsg.Content(HttpContent);
        end;
    end;

    local procedure GetAccessToken(var ShopifyShop: Record "Shpfy Shop"; var UsedTokenGeneration: Guid): SecretText
    var
        Store: Text;
    begin
        ShopifyShop.Testfield(Enabled, true);
        Store := ShopifyShop.GetStoreName();
        if Store <> '' then
            exit(GetAccessToken(Store, UsedTokenGeneration));
    end;

    local procedure GetAccessToken(Store: Text; var UsedTokenGeneration: Guid): SecretText
    var
        RegisteredStoreNew: Record "Shpfy Registered Store New";
        AuthenticationMgt: Codeunit "Shpfy Authentication Mgt.";
        AccessToken: SecretText;
    begin
        AuthenticationMgt.EnsureValidAccessToken(Store);
        if RegisteredStoreNew.Get(Store) then
            if AuthenticationMgt.HasRequiredScopes(RegisteredStoreNew."Actual Scope") then begin
                AccessToken := RegisteredStoreNew.GetAccessToken();
                UsedTokenGeneration := RegisteredStoreNew."Token Generation";
                if not AccessToken.IsEmpty() then
                    exit(AccessToken)
                else
                    Error(NoAccessTokenErr, Store);
            end else
                Error(ChangedScopeErr, Store);
        Error(NoAccessTokenErr, Store);
    end;

    /// <summary> 
    /// Create Shopify Log Entry.
    /// </summary>
    /// <param name="Url">Parameter of type text.</param>
    /// <param name="Method">Parameter of type text.</param>
    /// <param name="Request">Parameter of type Text.</param>
    /// <param name="HttpResponseMessage">Parameter of type HttpResponseMessage.</param>
    /// <param name="Response">Parameter of type text.</param>
    local procedure LogShopifyRequest(Url: Text; Method: Text; Request: Text; var HttpResponseMessage: HttpResponseMessage; Response: Text; RetryCount: Integer; GraphQLTypeName: Text)
    begin
        case Shop."Logging Mode" of
            Shop."Logging Mode"::All:
                CreateShopifyLogEntry(Url, Method, Request, HttpResponseMessage, Response, RetryCount);
            Shop."Logging Mode"::"Error Only":
                if not HttpResponseMessage.IsSuccessStatusCode or Response.Contains('"errors":') or ResponseHasUserError(Response) then
                    CreateShopifyLogEntry(Url, Method, Request, HttpResponseMessage, Response, RetryCount);
        end;

        LogShopifyRequestTelemetry(Url, Method, HttpResponseMessage, RetryCount, GraphQLTypeName);
    end;

    local procedure CreateShopifyLogEntry(Url: text; Method: Text; Request: Text; var HttpResponseMessage: HttpResponseMessage; Response: Text; RetryCount: Integer)
    var
        ShopifyLogEntry: Record "Shpfy Log Entry";
        Values: array[10] of Text;
    begin
        ShopifyLogEntry.Init();
        ShopifyLogEntry."Date and Time" := CurrentDateTime;
        ShopifyLogEntry.Time := TIME;
        ShopifyLogEntry."User ID" := CopyStr(UserId, 1, MaxStrLen(ShopifyLogEntry."User ID"));
        ShopifyLogEntry.URL := CopyStr(Url, 1, MaxStrLen(ShopifyLogEntry.URL));
        ShopifyLogEntry.Method := CopyStr(Method, 1, MaxStrLen(ShopifyLogEntry.Method));
        ShopifyLogEntry."Status Code" := CopyStr(Format(HttpResponseMessage.HttpStatusCode), 1, MaxStrLen(ShopifyLogEntry."Status Code"));
        ShopifyLogEntry."Status Description" := CopyStr(HttpResponseMessage.ReasonPhrase, 1, MaxStrLen(ShopifyLogEntry."Status Description"));
        ShopifyLogEntry."Has Error" := not HttpResponseMessage.IsSuccessStatusCode or Response.Contains('"errors":') or ResponseHasUserError(Response);
        ShopifyLogEntry."Retry Count" := RetryCount;
        ShopifyLogEntry."Query Cost" := GetQueryCost(Response);
        if HttpResponseMessage.Headers().GetValues('X-Request-ID', Values) then
            ShopifyLogEntry."Shpfy Request Id" := Values[1];
        ShopifyLogEntry.Insert();
        if Request <> '' then
            ShopifyLogEntry.SetRequest(Request);
        if Response <> '' then
            ShopifyLogEntry.SetResponse(Response);
    end;

    local procedure ResponseHasUserError(Response: Text): Boolean;
    begin
        if Response.Contains('"userErrors":') or Response.Contains('"orderCancelUserErrors":') or Response.Contains('"mediaUserErrors":') then
            if not Response.Contains('"userErrors":[]') and not Response.Contains('"orderCancelUserErrors":[]') and not Response.Contains('"mediaUserErrors":[]') then
                exit(true);
    end;

    local procedure LogShopifyRequestTelemetry(Url: Text; Method: Text; var HttpResponseMessage: HttpResponseMessage; RetryCount: Integer; GraphQLTypeName: Text)
    var
        CustomDimensions: Dictionary of [Text, Text];
        Values: array[10] of Text;
        RequestId: Text;
    begin
        CustomDimensions.Add('Category', CategoryTok);
        CustomDimensions.Add('Url', Url);
        CustomDimensions.Add('Response Code', Format(HttpResponseMessage.HttpStatusCode));
        CustomDimensions.Add('Retry Count', Format(RetryCount));
        CustomDimensions.Add('GraphQL Type', GraphQLTypeName);
        if HttpResponseMessage.Headers().GetValues('X-Request-ID', Values) then
            RequestId := Values[1];
        Session.LogMessage('0000K8W', StrSubstNo(RequestTelemetryLbl, Method, RequestId), Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, CustomDimensions);
    end;

    local procedure LogGraphQLThrottledTelemetry(JResponse: JsonToken; ExpectedCost: Decimal; ResponseHeaders: HttpHeaders)
    var
        ShpfyJsonHelper: Codeunit "Shpfy Json Helper";
        CustomDimensions: Dictionary of [Text, Text];
        Values: array[10] of Text;
        AvailableTokens: Decimal;
        RestoreRate: Decimal;
        MaxAvailable: Decimal;
        RequestedCost: Decimal;
        ActualCost: Decimal;
        RequestId: Text;
    begin
        AvailableTokens := ShpfyJsonHelper.GetValueAsDecimal(JResponse, 'extensions.cost.throttleStatus.currentlyAvailable');
        RestoreRate := ShpfyJsonHelper.GetValueAsDecimal(JResponse, 'extensions.cost.throttleStatus.restoreRate');
        MaxAvailable := ShpfyJsonHelper.GetValueAsDecimal(JResponse, 'extensions.cost.throttleStatus.maximumAvailable');
        RequestedCost := ShpfyJsonHelper.GetValueAsDecimal(JResponse, 'extensions.cost.requestedQueryCost');
        ActualCost := ShpfyJsonHelper.GetValueAsDecimal(JResponse, 'extensions.cost.actualQueryCost');
        if ResponseHeaders.GetValues('X-Request-ID', Values) then
            RequestId := Values[1];

        CustomDimensions.Add('Category', CategoryTok);
        CustomDimensions.Add('ShopId', Format(Shop."Shop Id"));
        CustomDimensions.Add('RequestId', RequestId);
        CustomDimensions.Add('ExpectedCost', Format(ExpectedCost, 0, 9));
        CustomDimensions.Add('RequestedCost', Format(RequestedCost, 0, 9));
        CustomDimensions.Add('ActualCost', Format(ActualCost, 0, 9));
        CustomDimensions.Add('AvailableTokens', Format(AvailableTokens, 0, 9));
        CustomDimensions.Add('MaxAvailable', Format(MaxAvailable, 0, 9));
        CustomDimensions.Add('RestoreRate', Format(RestoreRate, 0, 9));

        Session.LogMessage('0000QWH', StrSubstNo(GraphQLThrottledTxt, RequestId), Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, CustomDimensions);
    end;

    local procedure GetQueryCost(Response: Text): Integer
    var
        JsonHelper: Codeunit "Shpfy Json Helper";
        JResponse: JsonToken;
        Cost: Integer;
    begin
        if JResponse.ReadFrom(Response) then
            Cost := JsonHelper.GetValueAsDecimal(JsonHelper.GetJsonToken(JResponse, 'extensions.cost'), 'actualQueryCost');

        exit(Cost);
    end;

    internal procedure EscapeGraphQLData(Data: Text): Text
    begin
        exit(Data.Replace('\', '\\\\').Replace('"', '\\\"'));
    end;

    /// <summary> 
    /// Evaluate Response.
    /// </summary>
    /// <param name="HttpResponseMessage">Parameter of type HttpResponseMessage.</param>
    /// <returns>Return variable "Retry" of type Boolean.</returns>
    local procedure EvaluateResponse(HttpResponseMessage: HttpResponseMessage) Retry: Boolean
    var
        Status: Integer;
    begin
        Status := HttpResponseMessage.HttpStatusCode();
        case Status of
            429:
                begin
                    Sleep(2000);
                    Retry := true;
                end;
            500 .. 599:
                begin
                    Sleep(10000);
                    Retry := true;
                end;
        end;
    end;

    local procedure HandleUnauthorizedResponse(HttpResponseMessage: HttpResponseMessage; UsedTokenGeneration: Guid): Boolean
    var
        AuthenticationMgt: Codeunit "Shpfy Authentication Mgt.";
        Store: Text;
    begin
        if HttpResponseMessage.HttpStatusCode() <> 401 then
            exit(false);
        Store := Shop.GetStoreName();
        if Store = '' then
            exit(false);
        exit(AuthenticationMgt.ReacquireAccessToken(Store, UsedTokenGeneration));
    end;

    /// <summary> 
    /// Description for SetShop.
    /// </summary>
    /// <param name="ShopCode">Parameter of type Code[20].</param>
    internal procedure SetShop(ShopCode: Code[20])
    var
        FeatureTelemetry: Codeunit "Feature Telemetry";
        Dimensions: Dictionary of [Text, Text];
    begin
        Clear(Shop);
        Shop.Get(ShopCode);
        Dimensions.Add('ShopId', Format(Shop."Shop Id"));
        FeatureTelemetry.LogUsage('0000JW7', 'Shopify', 'A shop is set', Dimensions);
    end;

    internal procedure GetShopRecord() ShopifyShop: Record "Shpfy Shop";
    begin
        if not ShopifyShop.Get(Shop.Code) then
            Clear(ShopifyShop);
    end;

    internal procedure CheckOutgoingRequests(Url: Text; Method: Text; Request: Text)
    begin
        if Method in ['POST', 'PUT'] then begin
            if Request.Contains('"query"') then
                if not Request.Contains('"mutation') then
                    exit;

            if not Shop."Allow Outgoing Requests" then
                if GuiAllowed then begin
                    if Confirm(OutgoingRequestsNotEnabledConfirmLbl) then
                        Page.Run(Page::"Shpfy Shop Card", Shop);
                    Error('');
                end else
                    Error(OutgoingRequestsNotEnabledErr);
        end;
    end;

    local procedure CheckQueryLength(GraphQLQuery: Text)
    begin
        if StrLen(GraphQLQuery) > GetGraphQueryLengthThreshold() then begin
            Session.LogMessage('0000K18', QueryParamTooLongTxt, Verbosity::Error, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok);
            if GraphQLQuery.Contains('productCreate') then
                Error(ProductCreateQueryParamTooLongErr);
            Error(QueryParamTooLongErr);
        end;
    end;

    [NonDebuggable]
    local procedure CheckApiVersion()
    var
        ApiVersionExpiryDate: DateTime;
    begin
        ApiVersionExpiryDate := GetApiVersionExpiryDate();

        if CurrentDateTime() > ApiVersionExpiryDate then begin
            Session.LogMessage('0000KO1', StrSubstNo(ApiVersionOutOfSupportTxt, VersionTok, ApiVersionExpiryDate), Verbosity::Error, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok);
            Error(ApiVersionOutOfSupportErr);
        end;
    end;

    internal procedure GetApiVersion(): Text
    begin
        exit(VersionTok);
    end;

    [NonDebuggable]
    internal procedure GetApiVersionExpiryDate(): DateTime
    var
        Day: Integer;
        Month: Integer;
        Year: Integer;
        ApiVersionExpiryDate: DateTime;
        Result: Text;
        ResultList: List of [Text];
    begin
        if not GetApiVersionCache(ApiVersionExpiryDate) then begin
            Result := GetApiVersionExpiryDateFromAKV();
            ResultList := Result.Split('-');
            if ResultList.Count <> 3 then
                ApiVersionExpiryDate := CreateDateTime(CalcDate('<+1Y>', Today()), 0T)
            else begin
                Evaluate(Day, ResultList.Get(3));
                Evaluate(Month, ResultList.Get(2));
                Evaluate(Year, ResultList.Get(1));
                ApiVersionExpiryDate := CreateDateTime(DMY2Date(Day, Month, Year), 0T);
            end;
            SetApiVersionCache(Result);
        end;

        exit(ApiVersionExpiryDate);
    end;

    [NonDebuggable]
    local procedure SetApiVersionCache(ApiVersionExpiryDate: Text)
    begin
        IsolatedStorage.Set('ApiVersionExpiryDate(' + VersionTok + ')', ApiVersionExpiryDate, DataScope::Module);
        IsolatedStorage.Set('ApiVersionCache(' + VersionTok + ')', Format(CurrentDateTime(), 0, 9), DataScope::Module);
    end;

    [NonDebuggable]
    local procedure GetApiVersionCache(var ApiVersionExpiryDate: DateTime): Boolean
    var
        Day: Integer;
        Month: Integer;
        Year: Integer;
        Result: Text;
        ResultList: List of [Text];
        ApiVersionCache: DateTime;
    begin
        if IsolatedStorage.Get('ApiVersionExpiryDate(' + VersionTok + ')', DataScope::Module, Result) then begin
            ResultList := Result.Split('-');
            if ResultList.Count <> 3 then
                exit(false);
            if not Evaluate(Day, ResultList.Get(3)) then
                exit(false);
            if not Evaluate(Month, ResultList.Get(2)) then
                exit(false);
            if not Evaluate(Year, ResultList.Get(1)) then
                exit(false);
            ApiVersionExpiryDate := CreateDateTime(DMY2Date(Day, Month, Year), 0T);
            if IsolatedStorage.Get('ApiVersionCache(' + VersionTok + ')', DataScope::Module, Result) then
                if Evaluate(ApiVersionCache, Result, 9) then
                    if Round((CurrentDateTime() - ApiVersionCache) / 1000 / 3600 / 24, 1) <= 10 then // 10 days lifetime for cache
                        exit(true);
        end;
    end;

    [NonDebuggable]
    internal procedure ClearApiVersionCache()
    begin
        if IsolatedStorage.Contains('ApiVersionExpiryDate(' + VersionTok + ')', DataScope::Module) then
            IsolatedStorage.Delete('ApiVersionExpiryDate(' + VersionTok + ')', DataScope::Module);

        if IsolatedStorage.Contains('ApiVersionCache(' + VersionTok + ')', DataScope::Module) then
            IsolatedStorage.Delete('ApiVersionCache(' + VersionTok + ')', DataScope::Module);
    end;

    [NonDebuggable]
    local procedure GetApiVersionExpiryDateFromAKV(): Text
    var
        AzureKeyVault: Codeunit "Azure Key Vault";
        EnvironmentInformation: Codeunit "Environment Information";
        ApiVersionJsonTxt: Text;
        Result: Text;
        JObject: JsonObject;
    begin
        if not EnvironmentInformation.IsSaaS() then
            exit(Format(CalcDate('<+1M>', Today()), 0, 9));

        if not AzureKeyVault.GetAzureKeyVaultSecret(ApiVersionExpiryDateAKVSecretNameLbl, ApiVersionJsonTxt) then begin
            Session.LogMessage('0000KO2', MissingApiVersionExpiryDateTxt, Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok);
            exit;
        end;

        if not JObject.ReadFrom(ApiVersionJsonTxt) then begin
            Session.LogMessage('0000KO3', CannotParseParametersTxt, Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok);
            exit;
        end;

        if not GetJsonPropertyValue(JObject, VersionTok, Result) then begin
            Session.LogMessage('0000KO4', StrSubstNo(ApiVersionNotFoundTxt, VersionTok), Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok);
            exit;
        end;

        exit(Result);
    end;

    local procedure GetJsonPropertyValue(JObject: JsonObject; PropertyPath: Text; var PropertyValue: Text): Boolean
    var
        JToken: JsonToken;
    begin
        if not JObject.SelectToken(PropertyPath, JToken) then
            exit(false);

        PropertyValue := JToken.AsValue().AsText();
        exit(true);
    end;

    internal procedure ConvertBooleanToText(Value: Boolean): Text
    begin
        if Value then
            exit('true')
        else
            exit('false');
    end;

    internal procedure GetGraphQueryLengthThreshold(): Integer
    begin
        exit(50000);
    end;
}
