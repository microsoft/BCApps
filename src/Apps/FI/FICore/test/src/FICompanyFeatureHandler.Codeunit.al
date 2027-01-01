// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

#if not CLEAN30
using Microsoft.Finance.Core;
#endif
using Microsoft.Foundation.Company;

codeunit 148176 "FI Company Feature Handler"
{
    Access = Internal;
    EventSubscriberInstance = Manual;

    var
        BusinessIdentityCodeValidationCount: Integer;
        RegisteredHomeCityValidationCount: Integer;
#if not CLEAN30
        IsCoreFeatureEnabled: Boolean;
        IsSourceFeatureEnabled: Boolean;
#endif

    procedure SetEnabled(Enabled: Boolean)
    begin
#if not CLEAN30
        IsCoreFeatureEnabled := Enabled;
        IsSourceFeatureEnabled := Enabled;
#endif
    end;

#if not CLEAN30
    procedure SetCoreEnabled(Enabled: Boolean)
    begin
        IsCoreFeatureEnabled := Enabled;
    end;
#endif

    procedure GetValidationCounts(var BusinessIdentityCodeCount: Integer; var RegisteredHomeCityCount: Integer)
    begin
        BusinessIdentityCodeCount := BusinessIdentityCodeValidationCount;
        RegisteredHomeCityCount := RegisteredHomeCityValidationCount;
    end;

#if not CLEAN30
#pragma warning disable AL0801
#endif
    [EventSubscriber(ObjectType::Table, Database::"Company Information", OnAfterValidateEvent, 'Business Identity Code', false, false)]
    local procedure OnAfterValidateBusinessIdentityCode()
    begin
        BusinessIdentityCodeValidationCount += 1;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Company Information", OnAfterValidateEvent, 'Registered Home City', false, false)]
    local procedure OnAfterValidateRegisteredHomeCity()
    begin
        RegisteredHomeCityValidationCount += 1;
    end;
#if not CLEAN30
#pragma warning restore AL0801
#endif

#if not CLEAN30
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"FI Core Feature Management", OnAfterIsEnabled, '', false, false)]
    local procedure SetCoreFeatureEnabled(FeatureId: Text[50]; var FeatureEnabled: Boolean)
    var
        FICoreFeatureManagement: Codeunit "FI Core Feature Management";
    begin
        if FeatureId = FICoreFeatureManagement.GetCompanyDocumentsFeatureKey() then
            FeatureEnabled := IsCoreFeatureEnabled;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"FI Company Documents Feature", OnAfterIsEnabled, '', false, false)]
    local procedure SetSourceFeatureEnabled(var FeatureEnabled: Boolean)
    begin
        FeatureEnabled := IsSourceFeatureEnabled;
    end;
#endif
}
