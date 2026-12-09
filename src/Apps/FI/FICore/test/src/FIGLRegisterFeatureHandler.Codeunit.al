// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Reports;

#if not CLEAN30
using Microsoft.Localization.FI;

codeunit 148173 "FI GLRegister Feature Handler"
{
    Access = Internal;
    EventSubscriberInstance = Manual;

    var
        IsFeatureEnabled: Boolean;

    procedure SetEnabled(NewIsFeatureEnabled: Boolean)
    begin
        IsFeatureEnabled := NewIsFeatureEnabled;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"FI Core Feature Management", OnAfterIsEnabled, '', false, false)]
    local procedure SetFeatureEnabled(FeatureId: Text[50]; var FeatureEnabled: Boolean)
    var
        FICoreFeatureManagement: Codeunit "FI Core Feature Management";
    begin
        if FeatureId = FICoreFeatureManagement.GetGLRegisterFeatureKey() then
            FeatureEnabled := IsFeatureEnabled;
    end;
}
#endif
