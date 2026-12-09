// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Reporting;

using Microsoft.Localization.FI;

codeunit 13420 "FICore VIES Decl. Feature"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    procedure IsEnabled() FeatureEnabled: Boolean
    var
        FICoreFeatureManagement: Codeunit "FI Core Feature Management";
    begin
        FeatureEnabled := FICoreFeatureManagement.IsVIESDeclarationEnabled();
        OnAfterIsEnabled(FeatureEnabled);
    end;

    procedure GetFeatureKey(): Text[50]
    var
        FICoreFeatureManagement: Codeunit "FI Core Feature Management";
    begin
        exit(FICoreFeatureManagement.GetVIESDeclarationFeatureKey());
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterIsEnabled(var FeatureEnabled: Boolean)
    begin
    end;
}