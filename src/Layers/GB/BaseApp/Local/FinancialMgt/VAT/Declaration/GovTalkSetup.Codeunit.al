#if not CLEAN27
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Reporting;

using Microsoft.Utilities;
using System.Environment;
using System.Utilities;

codeunit 10523 "GovTalk Setup"
{
    ObsoleteState = Pending;
    ObsoleteReason = 'Moved to GovTalk app';
    ObsoleteTag = '27.0';

    trigger OnRun()
    begin
    end;

    var
        GovTalkGatewayTok: Label 'https://transaction-engine.tax.service.gov.uk/submission', Locked = true;
        GovTalkGatewayTestTok: Label 'https://test-transaction-engine.tax.service.gov.uk/submission', Locked = true;
        GovTalkGatewayHostTok: Label 'transaction-engine.tax.service.gov.uk', Locked = true;
        GovTalkGatewayTestHostTok: Label 'test-transaction-engine.tax.service.gov.uk', Locked = true;
        LocalTestServicePathTok: Label '/lts/', Locked = true;
        GovTalkSetupLbl: Label 'GovTalk Setup';
        GovTalkVendorIdTok: Label '7572';
        GovTalkServiceNameTxt: Label 'GovTalk', Locked = true;
        EndpointNotAllowedErr: Label 'The GovTalk endpoint %1 is not allowed. The endpoint must be an HTTPS URL of the HMRC Transaction Engine, for example %2.', Comment = '%1 - the endpoint URL; %2 - the default HMRC endpoint URL';
        SecurityAuditEndpointResetTxt: Label 'GovTalk service endpoint %1 is not an allowed HMRC endpoint and was reset to %2.', Locked = true, Comment = '%1 - previous endpoint; %2 - new endpoint';

    [EventSubscriber(ObjectType::Table, Database::"Service Connection", 'OnRegisterServiceConnection', '', false, false)]
    local procedure RegisterServiceInServiceConnections(var ServiceConnection: Record "Service Connection")
    var
        GovTalkSetup: Record "GovTalk Setup";
    begin
        if not GovTalkSetup.FindFirst() then begin
            GovTalkSetup.Init();
            GovTalkSetup.Endpoint := GetDefaultEndpoint();
            GovTalkSetup.Insert();
            GovTalkSetup.SaveVendorID(GovTalkVendorIdTok);
        end;

        if (GovTalkSetup.Endpoint <> '') and (not IsNullGuid(GovTalkSetup.Password)) then
            ServiceConnection.Status := ServiceConnection.Status::Enabled
        else
            ServiceConnection.Status := ServiceConnection.Status::Disabled;

        ServiceConnection.InsertServiceConnection(ServiceConnection, GovTalkSetup.RecordId,
          GovTalkSetupLbl, '', PAGE::"GovTalk Setup");
    end;

    local procedure GetDefaultEndpoint(): Text[250]
    var
        Company: Record Company;
    begin
        Company.Get(CompanyName);
        if Company."Evaluation Company" then
            exit(GovTalkGatewayTestTok);

        exit(GovTalkGatewayTok);
    end;

    internal procedure CheckEndpoint(EndpointUrl: Text)
    begin
        if not IsEndpointAllowed(EndpointUrl) then
            Error(EndpointNotAllowedErr, EndpointUrl, GovTalkGatewayTok);
    end;

    internal procedure IsEndpointAllowed(EndpointUrl: Text) IsAllowed: Boolean
    var
        EnvironmentInformation: Codeunit "Environment Information";
        Uri: Codeunit Uri;
        Scheme: Text;
        Host: Text;
    begin
        if TryInitUri(EndpointUrl, Uri) then begin
            Scheme := LowerCase(Uri.GetScheme());
            Host := LowerCase(Uri.GetHost());
            if Scheme = 'https' then
                IsAllowed := (Host = GovTalkGatewayHostTok) or (Host = GovTalkGatewayTestHostTok);

            // HMRC Local Test Service, installed on the server for testing on-premises submissions.
            if not IsAllowed and not EnvironmentInformation.IsSaaS() then
                IsAllowed := (Scheme in ['http', 'https']) and (Host in ['localhost', '127.0.0.1']) and
                    LowerCase(Uri.GetAbsolutePath()).StartsWith(LocalTestServicePathTok);
        end;

        OnAfterIsEndpointAllowed(EndpointUrl, IsAllowed);
    end;

    internal procedure ResetNotAllowedEndpoints()
    var
        GovTalkSetup: Record "GovTalk Setup";
        DefaultEndpoint: Text[250];
    begin
        GovTalkSetup.SetFilter(Endpoint, '<>%1', '');
        if not GovTalkSetup.FindSet(true) then
            exit;

        DefaultEndpoint := GetDefaultEndpoint();
        repeat
            if not IsEndpointAllowed(GovTalkSetup.Endpoint) then begin
                Session.LogSecurityAudit(GovTalkServiceNameTxt, SecurityOperationResult::Success, StrSubstNo(SecurityAuditEndpointResetTxt, GovTalkSetup.Endpoint, DefaultEndpoint), AuditCategory::ApplicationManagement);
                GovTalkSetup.Endpoint := DefaultEndpoint;
                GovTalkSetup.Modify();
            end;
        until GovTalkSetup.Next() = 0;
    end;

    [TryFunction]
    local procedure TryInitUri(UriString: Text; var Uri: Codeunit Uri)
    begin
        Uri.Init(UriString);
    end;

    [InternalEvent(false)]
    internal procedure OnAfterIsEndpointAllowed(EndpointUrl: Text; var IsAllowed: Boolean)
    begin
    end;
}
#endif

