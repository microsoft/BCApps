namespace Mirosoft.Integration.CompanyHub;

using Microsoft.Utilities;
using System.Environment;
using System.Environment.Configuration;
using System.Telemetry;
using System.Utilities;

codeunit 1151 "COHUB Core"
{
    TableNo = "COHUB Enviroment";
    Access = Internal;

    trigger OnRun()
    begin
    end;

    var
        ActivityDescriptionEnviromentFailTxt: Label 'Could not get fresh key performance data for enviroment %1.', Comment = '%1 = Enviroment Name';
        ActivityDescriptionCompanyFailTxt: Label 'Updating key performance indicator data failed for the company %1.', Comment = '%1 = Company name.';
        ActivityContextTxt: Label 'Company Hub';
        EnviromentLinkValidMsg: Label 'The link was successfully validated.';
        CRONUSCompanyNameTxt: Label 'CRONUS - SAMPLE', Comment = 'This is a mock sample company and should be translated.';
        UserTxt: Label '"USER ID:  %1.  "', Locked = true;
        ErrorTxt: Label '"ERROR:  %1.  "', Locked = true;
        COHUBTelemetryCategoryTxt: Label 'Company Hub', Locked = true;
        RequestFailedTelemetryTxt: Label 'Company Hub request failed.', Locked = true;
        COHUBTelemetryGoToCompanyTxt: Label '"EVENT:  Company Hub user logged into company.  "', Locked = true;
        COHUBTelemetryReloadCompaniesTxt: Label '"EVENT:  Company Hub user user reloaded all companies. Current number of enviroments:  "', Locked = true;
        CannotConnectToEnviromentErr: Label 'Failed to fetch the companies. Please verify if you can log in manually by using the following link: %1', Comment = '%1 will be replaced with a url.';

        EnvironmentLinkFormatErr: Label 'Edit the Environment Link. Use the Business Central address for this cloud, followed by the Microsoft Entra tenant ID or domain and, optionally, the environment name. For example: %1example.com/Production.', Comment = '%1 = Business Central client base URL ending in a slash';
        EnvironmentLinkTooLongErr: Label 'The environment link is too long after adding the signup parameter. Remove unnecessary query parameters and try again.';
        RedirectedFromSignupTok: Label 'redirectedfromsignup', Locked = true;
        ExportEnviromentsDialogLbl: Label 'Export';
        EnviromentsJsonFileNameTxt: Label 'EnviromentsList.json';
        ImportEnviromentsDialogLbl: Label 'Please specify the location of the file that contains the data that you want to import.';
        UnsupportedFieldValueTypeErr: Label 'Unsupported field found in the imported data. Field name: %1', Comment = '%1 is the name of the field', Locked = true;
        LoginToTargetCompanyToVerifyMsg: Label 'We recommend that you verify that you can access the target company so that we can verify your permissions, and you can provide consent if needed.\\Would you like us to open the company in a new window to verify your access?';
        LoginSuccessfulMsg: Label 'Was the login successful?';
        ProductionEnviromentTxt: Label 'Production', Locked = true;
        COHUBEnviromentExistsErr: Label 'An environment with the specified link already exists. Enviroment number %1, name %2.', Comment = '%1 No. field, %2 Name of enviroment';
        CompanyHubNotSupportedOnPremMsg: Label 'Company Hub extension is not supported in the On-Prem enviroment.';
        NoEnviromentsMsg: Label 'The company hub is empty. Go ahead and add the first environment.';
        EnterEnviromentsTxt: Label 'Setup';
        DontShowAgainTok: Label 'Don''t show again';
        DontShowAgainSetupCompanyHubNotificationTxt: Label 'Company Hub Setup Notification', MaxLength = 128;
        DontShowAgainSetupCompanyHubNotificationDescriptionTxt: Label 'This notification is raised to help set up the company hub if no enviroments have been added.';
        CompanyHubFeatureTelemetryNameTxt: Label 'Company Hub', Locked = true;

    procedure GoToCompany(COHUBEnviroment: Record "COHUB Enviroment"; Company: Text)
    var
        FeatureTelemetry: Codeunit "Feature Telemetry";
    begin
        FeatureTelemetry.LogUptake('0000IFM', GetFeatureTelemetryName(), Enum::"Feature Uptake Status"::Used);
        FeatureTelemetry.LogUsage('0000IFS', GetFeatureTelemetryName(), 'Opening company via link');

        if COHUBEnviroment.Link <> '' then begin
            HyperLink(GetCompanyLink(COHUBEnviroment.Link, Company));
            Session.LogMessage('0000163', COHUBTelemetryGoToCompanyTxt, Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', COHUBTelemetryCategoryTxt);
        end;
    end;

    procedure UpdateEnviromentCompany(EnviromentNumber: Code[20]; CompanyName: Text[50]; AssignedTo: Guid)
    var
        COHUBCompanyEndpoint: Record "COHUB Company Endpoint";
        COHUBCompUrlTaskManager: Codeunit "COHUB Comp. Url Task Manager";
        FeatureTelemetry: Codeunit "Feature Telemetry";
        SourceRecordRef: RecordRef;
    begin
        FeatureTelemetry.LogUptake('0000IFN', GetFeatureTelemetryName(), Enum::"Feature Uptake Status"::Used);
        FeatureTelemetry.LogUsage('0000IFT', GetFeatureTelemetryName(), 'Updating a single environment');

        if COHUBCompanyEndpoint.Get(EnviromentNumber, CompanyName, AssignedTo) then begin
            SourceRecordRef.GetTable(COHUBCompanyEndpoint);
            COHUBCompUrlTaskManager.GatherKPIData(COHUBCompanyEndpoint);
        end;
    end;

    procedure SetUserTaskComplete(UserTask: Record "COHUB User Task")
    var
        COHUBCompanyEndpoint: Record "COHUB Company Endpoint";
        COHUBCompUrlTaskManager: Codeunit "COHUB Comp. Url Task Manager";
        FeatureTelemetry: Codeunit "Feature Telemetry";
    begin
        if not COHUBCompanyEndpoint.Get(UserTask."Enviroment No.", UserTask."Company Name", UserTask."Assigned To") then
            exit;
        if not COHUBCompUrlTaskManager.SetTaskComplete(COHUBCompanyEndpoint, UserTask) then
            exit;

        FeatureTelemetry.LogUptake('0000IFO', GetFeatureTelemetryName(), Enum::"Feature Uptake Status"::Used);
        FeatureTelemetry.LogUsage('0000IFU', GetFeatureTelemetryName(), 'Setting User Task as completed');
    end;

    procedure ShowSetupCompanyHubNotification()
    var
        MyNotifications: Record "My Notifications";
        FeatureTelemetry: Codeunit "Feature Telemetry";
        NoEnviromentsEnteredNotification: Notification;
    begin
        if MyNotifications.Get(UserId, GetShowSetupCompanyHubNotificationId()) then
            if not MyNotifications.Enabled then
                exit;

        FeatureTelemetry.LogUptake('0000IFP', GetFeatureTelemetryName(), Enum::"Feature Uptake Status"::Discovered);

        NoEnviromentsEnteredNotification.Message(NoEnviromentsMsg);
        NoEnviromentsEnteredNotification.Id := GetShowSetupCompanyHubNotificationId();
        if NoEnviromentsEnteredNotification.Recall() then;
        NoEnviromentsEnteredNotification.Scope := NotificationScope::LocalScope;
        NoEnviromentsEnteredNotification.AddAction(EnterEnviromentsTxt, Codeunit::"COHUB Core", 'OpenEnviroment');
        NoEnviromentsEnteredNotification.AddAction(DontShowAgainTok, Codeunit::"COHUB Core", 'DontShowAgainSetupCompanyHubNotification');
        NoEnviromentsEnteredNotification.Send();
    end;

    local procedure GetShowSetupCompanyHubNotificationId(): Guid
    begin
        exit('896f743d-d47e-4193-a651-178209df33e3');
    end;

    procedure UpdateAllCompanies(UpdatateAsync: Boolean)
    var
        COHUBEnviroment: Record "COHUB Enviroment";
        FeatureTelemetry: Codeunit "Feature Telemetry";
    begin
        COHUBEnviroment.SetFilter(Link, '<> %1', '');
        COHUBEnviroment.SetFilter(Name, '<> %1', GetCRONUSEnviromentName());
        if COHUBEnviroment.FindSet() then begin
            FeatureTelemetry.LogUptake('0000IFQ', GetFeatureTelemetryName(), Enum::"Feature Uptake Status"::Used);
            FeatureTelemetry.LogUsage('0000IFV', GetFeatureTelemetryName(), 'Updating all companies');
            repeat
                if UpdatateAsync then
                    TaskScheduler.CreateTask(
                    Codeunit::"COHUB Url Task Manager", Codeunit::"COHUB Url Error Handler", true, CompanyName(), 0DT, COHUBEnviroment.RecordId())
                else
                    if not Codeunit.Run(Codeunit::"COHUB Url Task Manager", COHUBEnviroment) then
                        Codeunit.Run(Codeunit::"COHUB Url Error Handler", COHUBEnviroment);
            until COHUBEnviroment.Next() = 0;
        end;

        Session.LogMessage('0000164', COHUBTelemetryReloadCompaniesTxt + Format(COHUBEnviroment.Count()), Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', COHUBTelemetryCategoryTxt);
    end;

    procedure OpenEnviroment(NoClientsEnteredNotification: Notification)
    begin
        Page.Run(Page::"COHUB Enviroment List");
    end;

    procedure DontShowAgainSetupCompanyHubNotification(SetupCompanyHubNotification: Notification)
    var
        MyNotifications: Record "My Notifications";
    begin
        MyNotifications.InsertDefault(SetupCompanyHubNotification.Id, DontShowAgainSetupCompanyHubNotificationTxt,
                          DontShowAgainSetupCompanyHubNotificationDescriptionTxt, false);
    end;

    procedure ValidateEnviromentUrl(COHUBEnviroment: Record "COHUB Enviroment"): Boolean;
    var
        COHUBUrlTaskManager: Codeunit "COHUB Url Task Manager";
        EnviromentLink: Text[2048];
    begin
        EnviromentLink := COHUBEnviroment.Link;
        ValidateAndNormalizeEnvironmentLink(EnviromentLink);

        if GuiAllowed() then
            if Confirm(LoginToTargetCompanyToVerifyMsg) then begin
                Hyperlink(EnviromentLink);
                if not Confirm(LoginSuccessfulMsg) then
                    exit(false);
            end;

        if not (COHUBUrlTaskManager.FetchCompanies(COHUBEnviroment)) then
            Error(CannotConnectToEnviromentErr, EnviromentLink);

        Commit();
        if Codeunit.Run(Codeunit::"COHUB Group Summary Sync") then;

        if GuiAllowed then
            Message(EnviromentLinkValidMsg);

        exit(true);
    end;

    internal procedure ValidateAndNormalizeEnvironmentLink(var EnvironmentLink: Text[2048])
    var
        Tenant: Text;
        EnvironmentName: Text;
        NormalizedLink: Text;
    begin
        ParseEnvironmentLink(EnvironmentLink, GetFixedClientUrl(), Tenant, EnvironmentName);
        NormalizedLink := GetSignupLink(EnvironmentLink);
        if StrLen(NormalizedLink) > MaxStrLen(EnvironmentLink) then
            Error(EnvironmentLinkTooLongErr);
        EnvironmentLink := CopyStr(NormalizedLink, 1, MaxStrLen(EnvironmentLink));
    end;

    internal procedure GetSignupLink(EnvironmentLink: Text): Text
    var
        LegacySuffix: Text;
        Prefix: Text;
        Query: Text;
        Fragment: Text;
    begin
        EnvironmentLink := EnvironmentLink.Trim();
        if not (EnvironmentLink.Contains('?') or EnvironmentLink.Contains('#')) then
            EnvironmentLink := EnvironmentLink.TrimEnd('/');
        LegacySuffix := '?' + RedirectedFromSignupTok + '=1';
        // Older versions appended this literal even after a query or a bookmark.
        if EnvironmentLink.ToLower().EndsWith(LegacySuffix) then begin
            Prefix := CopyStr(EnvironmentLink, 1, StrLen(EnvironmentLink) - StrLen(LegacySuffix));
            Fragment := SplitOffSuffix(Prefix, '#');
            Query := SplitOffSuffix(Prefix, '?');
            if IsRecoverableSignupSuffix(Query, Fragment) then
                EnvironmentLink := Prefix + Query + Fragment;
        end;
        exit(SetLinkParameter(EnvironmentLink, RedirectedFromSignupTok, '1'));
    end;

    local procedure IsRecoverableSignupSuffix(Query: Text; Fragment: Text): Boolean
    var
        Regex: Codeunit Regex;
    begin
        if StrPos('&' + CopyStr(Query, 2).ToLower() + '&', '&' + RedirectedFromSignupTok + '=1&') <> 0 then
            exit(false);
        if Fragment <> '' then
            exit(Regex.IsMatch(Fragment, '\A#[a-zA-Z0-9_-]+\z'));

        // Unknown query values can themselves be absolute or relative URLs, even without a slash.
        exit(Regex.IsMatch(Query, '(?i)[?&](?:company=[a-z0-9 _-]+|(?:page|dc)=[0-9]+)\z') and
             (StrPos(CopyStr(Query, 2), '?') = 0));
    end;

    internal procedure GetCompanyLink(EnvironmentLink: Text[2048]; Company: Text): Text
    begin
        ValidateAndNormalizeEnvironmentLink(EnvironmentLink);
        exit(SetLinkParameter(EnvironmentLink, 'company', Company));
    end;

    internal procedure SetLinkParameter(Link: Text; ParameterName: Text; Value: Text): Text
    var
        Uri: Codeunit Uri;
        Parameters: List of [Text];
        Parameter: Text;
        NewParameter: Text;
        NewQuery: TextBuilder;
        Query: Text;
        Fragment: Text;
        Found: Boolean;
    begin
        Fragment := SplitOffSuffix(Link, '#');
        Query := SplitOffSuffix(Link, '?');
        Parameters := CopyStr(Query, 2).Split('&');
        NewParameter := ParameterName + '=' + Uri.EscapeDataString(Value);
        // Keep the order and escaping of unrelated parameters, including repeated keys.
        foreach Parameter in Parameters do
            if Uri.UnescapeDataString(Parameter.Split('=').Get(1)).ToLower() = ParameterName then begin
                if not Found then
                    NewQuery.Append(NewParameter + '&');
                Found := true;
            end else
                if Parameter <> '' then
                    NewQuery.Append(Parameter + '&');
        if not Found then
            NewQuery.Append(NewParameter);
        exit(Link + '?' + NewQuery.ToText().TrimEnd('&') + Fragment);
    end;

    local procedure SplitOffSuffix(var Value: Text; Delimiter: Text): Text
    var
        Position: Integer;
        Suffix: Text;
    begin
        Position := StrPos(Value, Delimiter);
        if Position = 0 then
            exit('');
        Suffix := CopyStr(Value, Position);
        Value := CopyStr(Value, 1, Position - 1);
        exit(Suffix);
    end;

    procedure VerifyForDuplicates(CurrentCOHUBEnviroment: Record "COHUB Enviroment")
    var
        COHUBEnviroment: Record "COHUB Enviroment";
        LinkToCompare: Text;
    begin
        LinkToCompare := GetLinkForComparison(CurrentCOHUBEnviroment.Link);
        COHUBEnviroment.SetLoadFields(COHUBEnviroment.Link, COHUBEnviroment.Name);
        COHUBEnviroment.SetFilter("No.", '<>%1', CurrentCOHUBEnviroment."No.");
        // Equivalent links contain the same route, even with legacy whitespace, casing or signup suffixes.
        COHUBEnviroment.SetFilter(Link, '%1', '@*' + LinkToCompare.Split('?').Get(1) + '*');
        if COHUBEnviroment.FindSet() then
            repeat
                if LinkToCompare = GetLinkForComparison(COHUBEnviroment.Link) then
                    Error(COHUBEnviromentExistsErr, COHUBEnviroment."No.", COHUBEnviroment.Name);
            until COHUBEnviroment.Next() = 0;
    end;

    local procedure GetLinkForComparison(Link: Text): Text
    var
        QueryAndFragment: Text;
    begin
        Link := GetSignupLink(Link);
        QueryAndFragment := SplitOffSuffix(Link, '?');
        if Link.EndsWith('/') then
            Link := CopyStr(Link, 1, StrLen(Link) - 1);
        exit(Link.ToLower() + QueryAndFragment);
    end;

    procedure GetCRONUSEnviromentName(): Text[50];
    begin
        exit(CopyStr(CRONUSCompanyNameTxt, 1, 50));
    end;

    procedure LogFailure(ErrorText: Text; SourceRecordRef: RecordRef)
    var
        ActivityLog: Record "Activity Log";
        COHUBEnviroment: Record "COHUB Enviroment";
        COHUBCompanyEndpoint: Record "COHUB Company Endpoint";
        ActivityDescription: Text;
        LogInformation: Text;
        UserInformation: Text;
    begin
        case SourceRecordRef.Number() of
            Database::"COHUB Enviroment":
                begin
                    SourceRecordRef.SetTable(COHUBEnviroment);
                    ActivityDescription := StrSubstNo(ActivityDescriptionEnviromentFailTxt, COHUBEnviroment.Name);
                end;
            Database::"COHUB Company Endpoint":
                begin
                    SourceRecordRef.SetTable(COHUBCompanyEndpoint);
                    ActivityDescription := StrSubstNo(ActivityDescriptionCompanyFailTxt, COHUBCompanyEndpoint."Company Name");
                end;
        end;

        UserInformation := StrSubstNo(UserTxt, UserId());
        LogInformation := StrSubstNo(ErrorTxt, ErrorText);
        ActivityLog.LogActivity(SourceRecordRef.RecordId(), ActivityLog.Status::Failed, CopyStr(ActivityContextTxt, 1, 30), ActivityDescription, UserInformation + LogInformation);
        Session.LogMessage('0000CPW', RequestFailedTelemetryTxt, Verbosity::Error, DataClassification::SystemMetadata, TelemetryScope::All, 'Category', COHUBTelemetryCategoryTxt);
    end;

    procedure IsPPE(): Boolean;
    var
        Url: Text;
    begin
        Url := LowerCase(GetUrl(ClientType::Web));
        exit((StrPos(Url, 'businesscentral.dynamics-tie.com') <> 0) or (StrPos(Url, 'localhost.businesscentral.dynamics-ppe.com') <> 0));
    end;

    procedure GetFixedWebServicesUrl(): Text;
    var
        Url: Text;
    begin
        if IsPPE() then
            exit('https://api.businesscentral.dynamics-tie.com/');


        Url := GetUrl(ClientType::ODataV4);

        // Should return something like https://api.businesscentral.dynamics.com
        // We supprot partner URL structure as well https://[application family].bc.dynamics.com[/environment]
        Url := Url.Remove(Url.IndexOf('.com/') + StrLen('.com/'));
        exit(Url);
    end;

    procedure GetFixedClientUrl(): Text;
    var
        URLHelper: Codeunit "Url Helper";
    begin
        if IsPPE() then
            exit('https://businesscentral.dynamics-tie.com/');

        exit(URLHelper.GetFixedClientEndpointBaseUrl());
    end;

    procedure GetResourceUrl(): Text;
    var
        ResourceURL: Text;
        Handled: Boolean;
    begin
        if IsPPE() then
            exit('https://api.businesscentral.dynamics-tie.com');

        OnGetResourceURL(ResourceURL, Handled);
        if Handled then
            exit(ResourceURL);

        exit('https://api.businesscentral.dynamics.com');
    end;

    procedure ExportEnviroments()
    var
        COHUBEnviroment: Record "COHUB Enviroment";
        TempBlob: Codeunit "Temp Blob";
        AllEnviromentsJsonObject: JsonObject;
        EnviromentsJsonArray: JsonArray;
        EnviromentJsonObject: JsonObject;
        JsonInStream: InStream;
        JsonOutStream: OutStream;
        EnviromentsJsonTxt: Text;
        FileName: Text;
    begin
        if not COHUBEnviroment.FindSet() then
            exit;

        repeat
            EnviromentJsonObject := EnviromentToJson(COHUBEnviroment);
            EnviromentsJsonArray.Add(EnviromentJsonObject);
        until COHUBEnviroment.Next() = 0;

        AllEnviromentsJsonObject.Add('values', EnviromentsJsonArray);
        AllEnviromentsJsonObject.WriteTo(EnviromentsJsonTxt);
        TempBlob.CreateOutStream(JsonOutStream);
        JsonOutStream.WriteText(EnviromentsJsonTxt);
        TempBlob.CreateInStream(JsonInStream);

        FileName := EnviromentsJsonFileNameTxt;
        DownloadFromStream(JsonInStream, ExportEnviromentsDialogLbl, '', '*.json', FileName);
    end;

    procedure ImportEnviroments()
    var
        COHUBEnviroment: Record "COHUB Enviroment";
        FeatureTelemetry: Codeunit "Feature Telemetry";
        EnviromentsJsonObject: JsonObject;
        CurrentEnviromentJsonToken: JsonToken;
        EnviromentsJToken: JsonToken;
        EnviromentsJsonArray: JsonArray;
        JsonInStream: InStream;
        EnviromentsJsonTxt: Text;
        FileName: Text;
        I: Integer;
    begin
        FileName := EnviromentsJsonFileNameTxt;

        if not UploadIntoStream(ImportEnviromentsDialogLbl, '', 'All Files (*.*)|*.*', FileName, JsonInStream) then
            exit;

        JsonInStream.ReadText(EnviromentsJsonTxt);
        EnviromentsJsonObject.ReadFrom(EnviromentsJsonTxt);
        EnviromentsJsonObject.Get('values', EnviromentsJToken);
        EnviromentsJsonArray := EnviromentsJToken.AsArray();
        for I := 0 to EnviromentsJsonArray.Count() - 1 do begin
            EnviromentsJsonArray.Get(I, CurrentEnviromentJsonToken);
            EnviromentFromJson(CurrentEnviromentJsonToken, COHUBEnviroment);
            COHUBEnviroment.Validate(Link);
            COHUBEnviroment.Insert();
        end;

        FeatureTelemetry.LogUptake('0000IFR', GetFeatureTelemetryName(), Enum::"Feature Uptake Status"::"Set up");
    end;

    procedure ShowNotSupportedOnPremNotification(): Boolean
    var
        EnvironmentInformation: Codeunit "Environment Information";
        NotSupportedOnPremNotification: Notification;
    begin
        if not EnvironmentInformation.IsOnPrem() then
            exit(false);

        NotSupportedOnPremNotification.Id := 'fcb734e8-9f28-438b-ae85-164a40ff4bf1';
        NotSupportedOnPremNotification.Scope := NotSupportedOnPremNotification.Scope::LocalScope;
        NotSupportedOnPremNotification.Message := CompanyHubNotSupportedOnPremMsg;
        NotSupportedOnPremNotification.Send();

        exit(true);
    end;

    procedure GetEnviromentManagementUrl(): Text;
    begin
        if IsPPE() then
            exit('https://tenantmanagement.smb.dynamics-tie.com/v3.0/tenant/')
        else
            exit('https://tenantmanagement.smb.dynamics.com/v3.0/tenant/');
    end;

    [TryFunction]
    internal procedure TryParseEnvironmentLink(EnvironmentLink: Text; ClientBaseUrl: Text; var Tenant: Text; var EnvironmentName: Text)
    begin
        ParseEnvironmentLink(EnvironmentLink, ClientBaseUrl, Tenant, EnvironmentName);
    end;

    local procedure ParseEnvironmentLink(EnvironmentLink: Text; ClientBaseUrl: Text; var Tenant: Text; var EnvironmentName: Text)
    var
        Regex: Codeunit Regex;
        Segments: List of [Text];
        Path: Text;
        TenantGuid: Guid;
    begin
        EnvironmentLink := EnvironmentLink.Trim();
        if not (ClientBaseUrl.ToLower().StartsWith('https://') and ClientBaseUrl.EndsWith('/') and
                EnvironmentLink.ToLower().StartsWith(ClientBaseUrl.ToLower())) then
            Error(EnvironmentLinkFormatErr, ClientBaseUrl);

        // Read the original segments: URI canonicalization could resolve a dot segment to a different tenant.
        Path := CopyStr(EnvironmentLink, StrLen(ClientBaseUrl) + 1);
        SplitOffSuffix(Path, '#');
        SplitOffSuffix(Path, '?');
        if (Path = '') or Path.StartsWith('/') or Path.Contains('//') then
            Error(EnvironmentLinkFormatErr, ClientBaseUrl);
        if Path.EndsWith('/') then
            Path := CopyStr(Path, 1, StrLen(Path) - 1);
        Segments := Path.Split('/');
        if Segments.Count() > 2 then
            Error(EnvironmentLinkFormatErr, ClientBaseUrl);

        Tenant := Segments.Get(1);
        if (StrLen(Tenant) = 36) and Evaluate(TenantGuid, Tenant) then begin
            if IsNullGuid(TenantGuid) or (Format(TenantGuid, 0, 4).ToLower() <> Tenant.ToLower()) then
                Error(EnvironmentLinkFormatErr, ClientBaseUrl);
        end else
            if (StrLen(Tenant) > 253) or not Regex.IsMatch(Tenant, '\A(?:[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\z') then
                Error(EnvironmentLinkFormatErr, ClientBaseUrl);

        EnvironmentName := ProductionEnviromentTxt;
        if Segments.Count() = 2 then begin
            EnvironmentName := Segments.Get(2);
            if not Regex.IsMatch(EnvironmentName, '\A[a-zA-Z0-9_-]+\z') then
                Error(EnvironmentLinkFormatErr, ClientBaseUrl);
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"COHUB Enviroment", 'OnAfterDeleteEvent', '', false, false)]
    local procedure OnAfterEnviromentDelete(var Rec: Record "COHUB Enviroment"; RunTrigger: Boolean)
    var
        COHUBCompanyKPI: Record "COHUB Company KPI";
        EnviromentCompanyEndpoint: Record "COHUB Company Endpoint";
        COHUBUserTask: Record "COHUB User Task";
    begin
        if Rec.IsTemporary() then
            exit;

        COHUBCompanyKPI.SetRange("Enviroment No.", Rec."No.");
        COHUBCompanyKPI.DeleteAll();

        EnviromentCompanyEndpoint.SetRange("Enviroment No.", Rec."No.");
        EnviromentCompanyEndpoint.DeleteAll();

        COHUBUserTask.SetRange("Enviroment No.", Rec."No.");
        COHUBUserTask.DeleteAll();
    end;

    local procedure EnviromentToJson(var COHUBEnviroment: Record "COHUB Enviroment"): JsonObject
    var
        COHUBEnviromentRecordRef: RecordRef;
        COHUBEnviromentFieldRef: FieldRef;
        EnviromentJsonObject: JsonObject;
        I: Integer;
    begin
        COHUBEnviromentRecordRef.GetTable(COHUBEnviroment);

        for I := 1 to COHUBEnviromentRecordRef.FieldCount() do begin
            COHUBEnviromentFieldRef := COHUBEnviromentRecordRef.FieldIndex(I);
            EnviromentJsonObject.Add(COHUBEnviromentFieldRef.Name, Format(COHUBEnviromentFieldRef.Value, 0, 9));
        end;

        exit(EnviromentJsonObject);
    end;

    local procedure EnviromentFromJson(EnviromentToken: JsonToken; var COHUBEnviroment: Record "COHUB Enviroment")
    var
        COHUBEnviromentRecordRef: RecordRef;
        COHUBEnviromentFieldRef: FieldRef;
        EnviromentJsonObject: JsonObject;
        FieldJsonToken: JsonToken;
        FieldTextValue: Text;
        I: Integer;
        BooleanValue: Boolean;
        UnsupportedValueErrorInfo: ErrorInfo;
    begin
        Clear(COHUBEnviroment);
        COHUBEnviromentRecordRef.GetTable(COHUBEnviroment);
        EnviromentJsonObject := EnviromentToken.AsObject();

        for I := 1 to COHUBEnviromentRecordRef.FieldCount() do begin
            COHUBEnviromentFieldRef := COHUBEnviromentRecordRef.FieldIndex(I);
            if EnviromentJsonObject.Get(COHUBEnviromentFieldRef.Name, FieldJsonToken) then
                case COHUBEnviromentFieldRef.Type of
                    COHUBEnviromentFieldRef.Type::Boolean:
                        begin
                            FieldJsonToken.WriteTo(FieldTextValue);
                            Evaluate(BooleanValue, FieldTextValue.Replace('"', ''), 9);
                            COHUBEnviromentFieldRef.Value := BooleanValue;
                        end;
                    COHUBEnviromentFieldRef.Type::Text, COHUBEnviromentFieldRef.Type::Code:
                        begin
                            FieldTextValue := FieldJsonToken.AsValue().AsText();
                            COHUBEnviromentFieldRef.Value := FieldTextValue;
                        end
                    else begin
                        UnsupportedValueErrorInfo.ErrorType := UnsupportedValueErrorInfo.ErrorType::Internal;
                        UnsupportedValueErrorInfo.Message := UnsupportedFieldValueTypeErr;
                        UnsupportedValueErrorInfo.Verbosity := UnsupportedValueErrorInfo.Verbosity::Error;
                        UnsupportedValueErrorInfo.DataClassification := UnsupportedValueErrorInfo.DataClassification::SystemMetadata;
                        Error(UnsupportedValueErrorInfo);
                    end;
                end;
        end;

        COHUBEnviromentRecordRef.SetTable(COHUBEnviroment);
    end;

    internal procedure GetFeatureTelemetryName(): Text
    begin
        exit(CompanyHubFeatureTelemetryNameTxt);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnGetResourceURL(var ResourceURL: Text; var Handled: Boolean)
    begin
    end;
}