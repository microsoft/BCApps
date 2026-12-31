// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Registration;

using System.Utilities;

/// <summary>
/// Configuration settings for VAT registration number validation service integration.
/// Controls service enablement, endpoint configuration, and default validation template selection.
/// </summary>
table 248 "VAT Reg. No. Srv Config"
{
    Caption = 'VAT Reg. No. Srv Config';
    DataClassification = CustomerContent;

    fields
    {
        /// <summary>
        /// Primary key entry number for the configuration record.
        /// </summary>
        field(1; "Entry No."; BigInteger)
        {
            Caption = 'Entry No.';
        }
        /// <summary>
        /// Indicates whether VAT registration number validation service is active.
        /// </summary>
        field(2; Enabled; Boolean)
        {
            Caption = 'Enabled';
            ToolTip = 'Specifies if the service is enabled.';
        }
        /// <summary>
        /// URL endpoint for the VAT registration number validation service (typically VIES).
        /// </summary>
        field(3; "Service Endpoint"; Text[250])
        {
            Caption = 'Service Endpoint';
            ToolTip = 'Specifies the endpoint of the VAT registration number validation service.';

            trigger OnValidate()
            begin
                CheckEUVIESServiceEndpointIsSecure();
            end;
        }
        /// <summary>
        /// Default validation template used when no specific template is found for validation requests.
        /// </summary>
        field(10; "Default Template Code"; Code[20])
        {
            Caption = 'Default Template Code';
            TableRelation = "VAT Reg. No. Srv. Template";
            ToolTip = 'Specifies the default template for validation of additional company information.';
        }
    }

    keys
    {
        key(Key1; "Entry No.")
        {
            Clustered = true;
        }
    }

    fieldgroups
    {
    }

    trigger OnInsert()
    begin
        if not IsEmpty() then
            Error(CannotInsertMultipleSettingsErr);
    end;

    var
        VATRegNoVIESSettingIsNotEnabledErr: Label 'VAT Reg. No. Validation Setup is not enabled.';
        CannotInsertMultipleSettingsErr: Label 'You cannot insert multiple settings.';
        ServiceEndpointNotSecureErr: Label '%1 must start with https:// when it points to the EU VAT registration number validation service (VIES).', Comment = '%1 - field caption';
        EUVIESServiceHostTxt: Label 'ec.europa.eu', Locked = true;
        SecureUriSchemeTxt: Label 'https', Locked = true;

    /// <summary>
    /// Determines whether VAT registration number validation service is currently enabled.
    /// </summary>
    /// <returns>True if service is enabled and configured</returns>
    procedure VATRegNoSrvIsEnabled(): Boolean
    var
        VATRegNoSrvConfig: Record "VAT Reg. No. Srv Config";
    begin
        VATRegNoSrvConfig.SetRange(Enabled, true);
        exit(VATRegNoSrvConfig.FindFirst() and VATRegNoSrvConfig.Enabled);
    end;

    /// <summary>
    /// Retrieves the configured VAT registration number validation service endpoint URL.
    /// </summary>
    /// <returns>Service endpoint URL for VAT number validation</returns>
    procedure GetVATRegNoURL(): Text
    var
        VATRegNoSrvConfig: Record "VAT Reg. No. Srv Config";
    begin
        VATRegNoSrvConfig.SetRange(Enabled, true);
        if not VATRegNoSrvConfig.FindFirst() then
            Error(VATRegNoVIESSettingIsNotEnabledErr);

        VATRegNoSrvConfig.TestField("Service Endpoint");

        exit(ConvertEUVIESServiceEndpointToHttps(VATRegNoSrvConfig."Service Endpoint"));
    end;

    /// <summary>
    /// Determines whether the service endpoint points to the EU VAT registration number validation service (VIES) host.
    /// </summary>
    /// <param name="ServiceEndpoint">Service endpoint URL to check</param>
    /// <returns>True if the host of the service endpoint is the VIES host</returns>
    internal procedure IsEUVIESServiceEndpoint(ServiceEndpoint: Text): Boolean
    var
        Uri: Codeunit Uri;
    begin
        if not Uri.IsValidUri(ServiceEndpoint) then
            exit(false);

        Uri.Init(ServiceEndpoint);
        exit(DelChr(LowerCase(Uri.GetHost()), '>', '.') = EUVIESServiceHostTxt);
    end;

    /// <summary>
    /// Replaces the http:// scheme with https:// in service endpoints that point to the EU VAT registration number validation service (VIES).
    /// Custom service endpoints are not changed.
    /// </summary>
    internal procedure UpgradeServiceEndpointToSecureEUVIESUrl()
    var
        VATRegNoSrvConfig: Record "VAT Reg. No. Srv Config";
        SecureServiceEndpoint: Text;
    begin
        if not VATRegNoSrvConfig.FindSet(true) then
            exit;

        repeat
            if IsNonSecureEUVIESServiceEndpoint(VATRegNoSrvConfig."Service Endpoint") then begin
                SecureServiceEndpoint := ConvertEUVIESServiceEndpointToHttps(VATRegNoSrvConfig."Service Endpoint");
                // An endpoint that does not fit the field after the conversion is kept; GetVATRegNoURL converts it when the request is sent.
                if StrLen(SecureServiceEndpoint) <= MaxStrLen(VATRegNoSrvConfig."Service Endpoint") then begin
                    VATRegNoSrvConfig."Service Endpoint" := CopyStr(SecureServiceEndpoint, 1, MaxStrLen(VATRegNoSrvConfig."Service Endpoint"));
                    VATRegNoSrvConfig.Modify();
                end;
            end;
        until VATRegNoSrvConfig.Next() = 0;
    end;

    local procedure CheckEUVIESServiceEndpointIsSecure()
    begin
        if IsNonSecureEUVIESServiceEndpoint("Service Endpoint") then
            Error(ServiceEndpointNotSecureErr, FieldCaption("Service Endpoint"));
    end;

    local procedure IsNonSecureEUVIESServiceEndpoint(ServiceEndpoint: Text): Boolean
    var
        Uri: Codeunit Uri;
    begin
        if not IsEUVIESServiceEndpoint(ServiceEndpoint) then
            exit(false);

        Uri.Init(ServiceEndpoint);
        exit(Uri.GetScheme() <> SecureUriSchemeTxt);
    end;

    local procedure ConvertEUVIESServiceEndpointToHttps(ServiceEndpoint: Text): Text
    var
        Uri: Codeunit Uri;
        UriBuilder: Codeunit "Uri Builder";
    begin
        if not IsNonSecureEUVIESServiceEndpoint(ServiceEndpoint) then
            exit(ServiceEndpoint);

        UriBuilder.Init(ServiceEndpoint);
        UriBuilder.SetScheme(SecureUriSchemeTxt);
        // -1 selects the default port of the https scheme instead of keeping the http port.
        UriBuilder.SetPort(-1);
        UriBuilder.GetUri(Uri);
        exit(Uri.GetAbsoluteUri());
    end;
}

