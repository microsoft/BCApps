// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Localization.FI;

using System.Environment.Configuration;

codeunit 13518 "FI Core Feature Management"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    var
#if not CLEAN30
        GLRegisterFeatureIdTok: Label 'FIGLRegister', Locked = true, MaxLength = 50;
#endif
        VIESDeclarationFeatureIdTok: Label 'FIVATVIESDeclaration', Locked = true, MaxLength = 50;

    procedure IsEnabled(FeatureId: Text[50]) FeatureEnabled: Boolean
    var
        FeatureManagementFacade: Codeunit "Feature Management Facade";
    begin
        FeatureEnabled := FeatureManagementFacade.IsEnabled(FeatureId, false);
        OnAfterIsEnabled(FeatureId, FeatureEnabled);
    end;

#if not CLEAN30
    procedure IsGLRegisterEnabled(): Boolean
    begin
        exit(IsEnabled(GetGLRegisterFeatureKey()));
    end;

    procedure GetGLRegisterFeatureKey(): Text[50]
    begin
        exit(GLRegisterFeatureIdTok);
    end;
#endif

    procedure IsVIESDeclarationEnabled(): Boolean
    begin
        exit(IsEnabled(GetVIESDeclarationFeatureKey()));
    end;

    procedure GetVIESDeclarationFeatureKey(): Text[50]
    begin
        exit(VIESDeclarationFeatureIdTok);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterIsEnabled(FeatureId: Text[50]; var FeatureEnabled: Boolean)
    begin
    end;
}
