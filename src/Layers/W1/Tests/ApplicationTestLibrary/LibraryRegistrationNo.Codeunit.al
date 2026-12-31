// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Foundation.Registration.Test;

using Microsoft.Foundation.Registration;
using System.Environment.Configuration;

codeunit 131012 "Library - Registration No."
{
    EventSubscriberInstance = Manual;
    Permissions = tabledata "Feature Data Update Status" = rim;

    var
        RegistrationFeatureMock: Codeunit "Library - Registration No.";
        FeatureKeyEnabled: Boolean;

    // Keep this library local to the test or scenario helper that owns the mock subscription.
    procedure SetFeatureEnabled(Enabled: Boolean)
    var
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        Feature: Codeunit "Registration No. Feature";
    begin
        UnbindSubscription(RegistrationFeatureMock);
        RegistrationFeatureMock.SetFeatureKeyEnabled(Enabled);
        BindSubscription(RegistrationFeatureMock);

        if not FeatureDataUpdateStatus.Get(Feature.GetFeatureKey(), CompanyName()) then begin
            FeatureDataUpdateStatus."Feature Key" := Feature.GetFeatureKey();
            FeatureDataUpdateStatus."Company Name" := CopyStr(CompanyName(), 1, MaxStrLen(FeatureDataUpdateStatus."Company Name"));
            FeatureDataUpdateStatus.Insert();
        end;
        FeatureDataUpdateStatus."Data Update Required" := true;
        FeatureDataUpdateStatus."Feature Status" := FeatureDataUpdateStatus."Feature Status"::Disabled;
        if Enabled then
            FeatureDataUpdateStatus."Feature Status" := FeatureDataUpdateStatus."Feature Status"::Complete;
        FeatureDataUpdateStatus.Modify();
    end;

    procedure SetFeatureKeyEnabled(Enabled: Boolean)
    begin
        FeatureKeyEnabled := Enabled;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Registration No. Feature", 'OnAfterIsFeatureKeyEnabled', '', false, false)]
    local procedure OverrideFeatureKeyEnabled(var Enabled: Boolean)
    begin
        Enabled := FeatureKeyEnabled;
    end;
}
