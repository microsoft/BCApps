// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.EServices.EDocumentConnector.Logiq;

using System.Utilities;

table 6430 "Logiq Connection Setup"
{
    Caption = 'Logiq Connection Setup';
    DataClassification = CustomerContent;
    ReplicateData = false;
    Access = Internal;

    fields
    {
        field(1; PK; Code[20])
        {
            DataClassification = SystemMetadata;
        }
        field(21; "Authentication URL"; Text[100])
        {
            Caption = 'Authorization URL';
            ToolTip = 'Specifies the Authorization URL.';
            Editable = false;
        }
        field(22; "Base URL"; Text[100])
        {
            Caption = 'Base URL';
            ToolTip = 'Specifies the Base URL.';
            Editable = false;
        }
        field(25; "File List Endpoint"; Text[100])
        {
            Caption = 'File List Endpoint';
            ToolTip = 'Specifies the Endpoint to list available files.';
        }
        field(26; Environment; Enum "Logiq Environment")
        {
            Caption = 'Environment';
            ToolTip = 'Specifies the environment to connect.';

            trigger OnValidate()
            begin
                case Rec.Environment of
                    Environment::Pilot:
                        begin
                            Rec."Authentication URL" := this.PilotAuthenticationUrlTok;
                            Rec."Base URL" := this.PilotBaseUrlTok;
                        end;
                    Environment::Production:
                        begin
                            Rec."Authentication URL" := this.ProdAuthenticationUrlTok;
                            Rec."Base URL" := this.ProdBaseUrlTok;
                        end;
                end;
            end;
        }
        field(31; "Client ID"; Text[100])
        {
            Caption = 'Client ID';
            ToolTip = 'Specifies the client ID token.';
            DataClassification = CustomerContent;
        }
    }

    keys
    {
        key(PK; PK)
        {
            Clustered = true;
        }
    }

    trigger OnInsert()
    begin
        Rec."Authentication URL" := this.PilotAuthenticationUrlTok;
        Rec."File List Endpoint" := this.FileListTok;
        Rec."Base URL" := this.PilotBaseUrlTok;
    end;

    internal procedure GetValidatedAuthenticationUrl(): Text
    begin
        exit(this.GetTrustedURL(Rec."Authentication URL", this.GetExpectedAuthenticationUrl()));
    end;

    internal procedure GetValidatedBaseUrl(): Text
    begin
        exit(this.GetTrustedURL(Rec."Base URL", this.GetExpectedBaseUrl()));
    end;

    local procedure GetExpectedAuthenticationUrl(): Text
    begin
        if Rec.Environment = Rec.Environment::Production then
            exit(this.ProdAuthenticationUrlTok);
        exit(this.PilotAuthenticationUrlTok);
    end;

    local procedure GetExpectedBaseUrl(): Text
    begin
        if Rec.Environment = Rec.Environment::Production then
            exit(this.ProdBaseUrlTok);
        exit(this.PilotBaseUrlTok);
    end;

    // The stored URL is used only if its scheme, host and port match the expected Logiq URL; otherwise the expected URL is used.
    local procedure GetTrustedURL(StoredURL: Text; ExpectedURL: Text): Text
    var
        Scheme, Host, ExpectedScheme, ExpectedHost : Text;
        Port, ExpectedPort : Integer;
    begin
        if not this.TryGetURLParts(StoredURL, Scheme, Host, Port) then
            exit(ExpectedURL);
        if not this.TryGetURLParts(ExpectedURL, ExpectedScheme, ExpectedHost, ExpectedPort) then
            exit(ExpectedURL);
        if (Scheme = ExpectedScheme) and (Host = ExpectedHost) and (Port = ExpectedPort) then
            exit(StoredURL);
        exit(ExpectedURL);
    end;

    [TryFunction]
    local procedure TryGetURLParts(URL: Text; var Scheme: Text; var Host: Text; var Port: Integer)
    var
        Uri: Codeunit Uri;
    begin
        Uri.Init(URL);
        Scheme := Uri.GetScheme().ToLower();
        Host := Uri.GetHost().ToLower();
        Port := Uri.GetPort();
    end;

    var
        PilotAuthenticationUrlTok: Label 'https://pilot-sso.logiq.no/auth/realms/connect-api/protocol/openid-connect/token', Locked = true;
        PilotBaseUrlTok: Label 'https://pilot-api.logiq.no/edi/connect/', Locked = true;
        ProdAuthenticationUrlTok: Label 'https://sso.logiq.no/auth/realms/connect-api/protocol/openid-connect/token', Locked = true;
        ProdBaseUrlTok: Label 'https://api.logiq.no/edi/connect/', Locked = true;
        FileListTok: Label '1.0/listfiles', Locked = true;


}
