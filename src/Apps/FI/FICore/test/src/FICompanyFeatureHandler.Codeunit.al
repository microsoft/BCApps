// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

#if not CLEAN30
using Microsoft.Finance.Core;
using Microsoft.Foundation.Company;
#endif

codeunit 148176 "FI Company Feature Handler"
{
    Access = Internal;
    EventSubscriberInstance = Manual;

#if not CLEAN30
    var
        IsFeatureEnabled: Boolean;
#endif

    procedure SetEnabled(Enabled: Boolean)
    begin
#if not CLEAN30
        IsFeatureEnabled := Enabled;
#endif
    end;

#if not CLEAN30
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"FI Core Feature Management", OnAfterIsEnabled, '', false, false)]
    local procedure SetCoreFeatureEnabled(FeatureId: Text[50]; var FeatureEnabled: Boolean)
    var
        FICoreFeatureManagement: Codeunit "FI Core Feature Management";
    begin
        if FeatureId = FICoreFeatureManagement.GetCompanyDocumentsFeatureKey() then
            FeatureEnabled := IsFeatureEnabled;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"FI Company Documents Feature", OnAfterIsEnabled, '', false, false)]
    local procedure SetSourceFeatureEnabled(var FeatureEnabled: Boolean)
    begin
        FeatureEnabled := IsFeatureEnabled;
    end;
#endif
}
