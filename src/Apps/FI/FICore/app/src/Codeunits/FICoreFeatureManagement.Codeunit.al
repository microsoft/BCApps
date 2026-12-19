// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.Core;

using System.Environment.Configuration;

codeunit 13518 "FI Core Feature Management"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    var
#if not CLEAN30
        GLRegisterFeatureIdTok: Label 'FIGLRegister', Locked = true, MaxLength = 50;
        GLRegisterFeatureDisabledErr: Label 'Enable the Finnish G/L register feature on the Feature Management page before running this report.';
        OpenFeatureManagementLbl: Label 'Open Feature Management';
#endif
        VIESDeclarationFeatureIdTok: Label 'FIVATVIESDeclaration', Locked = true, MaxLength = 50;
#if not CLEAN30
        CompanyDocumentsFeatureIdTok: Label 'FICompanyLegalDocuments', Locked = true, MaxLength = 50;
#endif

    procedure IsCompanyDocumentsEnabled(): Boolean
    begin
#if CLEAN30
        exit(true);
#else
        exit(IsEnabled(GetCompanyDocumentsFeatureKey()));
#endif
    end;

#if not CLEAN30
    procedure GetCompanyDocumentsFeatureKey(): Text[50]
    begin
        exit(CompanyDocumentsFeatureIdTok);
    end;
#endif

    local procedure IsEnabled(FeatureId: Text[50]) FeatureEnabled: Boolean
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

    procedure GetGLRegisterDisabledErrorInfo() FeatureDisabledErrorInfo: ErrorInfo
    begin
        FeatureDisabledErrorInfo := ErrorInfo.Create(GLRegisterFeatureDisabledErr, false);
        FeatureDisabledErrorInfo.PageNo := Page::"Feature Management";
        FeatureDisabledErrorInfo.AddNavigationAction(OpenFeatureManagementLbl);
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
