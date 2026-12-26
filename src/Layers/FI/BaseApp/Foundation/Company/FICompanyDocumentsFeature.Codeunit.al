#if not CLEAN30
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.Company;

using System.Environment.Configuration;

codeunit 13549 "FI Company Documents Feature"
{
    Access = Public;
    InherentEntitlements = X;
    InherentPermissions = X;
    ObsoleteState = Pending;
    ObsoleteReason = 'Finnish company documents will be enabled by default in version 30.0.';
    ObsoleteTag = '30.0';

    procedure IsEnabled() FeatureEnabled: Boolean
    var
        FeatureManagementFacade: Codeunit "Feature Management Facade";
        FeatureIdTok: Label 'FICompanyLegalDocuments', Locked = true, MaxLength = 50;
    begin
        FeatureEnabled := FeatureManagementFacade.IsEnabled(FeatureIdTok, false);
        OnAfterIsEnabled(FeatureEnabled);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterIsEnabled(var FeatureEnabled: Boolean)
    begin
    end;
}
#endif
