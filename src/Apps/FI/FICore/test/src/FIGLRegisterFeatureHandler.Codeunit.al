// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Reports;

#if not CLEAN30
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

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"FI G/L Register Feature", OnAfterIsEnabled, '', false, false)]
    local procedure SetFeatureEnabled(var FeatureEnabled: Boolean)
    begin
        FeatureEnabled := IsFeatureEnabled;
    end;
}
#endif
