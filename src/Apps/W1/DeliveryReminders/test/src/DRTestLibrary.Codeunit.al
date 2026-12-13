// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

#if not CLEAN30
using System.Environment.Configuration;
#endif

codeunit 148859 "DR Test Library"
{
    Access = Internal;
    EventSubscriberInstance = Manual;

#if not CLEAN30
    var
        FeatureSubscriber: Codeunit "DR Test Library";
        SimulatedFeatureKey: Record "Feature Key";

    procedure EnableFeature()
    begin
        UnbindSubscription(FeatureSubscriber);
        BindSubscription(FeatureSubscriber);
        FeatureSubscriber.SetFeatureEnabled(true);
    end;

    procedure DisableFeature()
    begin
        UnbindSubscription(FeatureSubscriber);
        BindSubscription(FeatureSubscriber);
        FeatureSubscriber.SetFeatureEnabled(false);
    end;

    procedure RestoreFeature()
    begin
        UnbindSubscription(FeatureSubscriber);
        Clear(FeatureSubscriber);
    end;

    internal procedure SetFeatureEnabled(Enabled: Boolean)
    var
        OldFeatureKey: Record "Feature Key";
        Management: Codeunit "Delivery Reminders Mgt.";
    begin
        OldFeatureKey := SimulatedFeatureKey;
        SimulatedFeatureKey.Init();
        SimulatedFeatureKey.ID := Management.GetFeatureKeyId();
        SimulatedFeatureKey."Is One Way" := true;
        SimulatedFeatureKey."Data Update Required" := true;
        if Enabled then
            SimulatedFeatureKey.Enabled := SimulatedFeatureKey.Enabled::"All Users"
        else
            SimulatedFeatureKey.Enabled := SimulatedFeatureKey.Enabled::None;
        Management.HandleFeatureKeyChange(SimulatedFeatureKey, OldFeatureKey);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Delivery Reminders Mgt.", 'OnAfterGetFeatureKey', '', false, false)]
    local procedure SupplyFeatureKey(var FeatureKey: Record "Feature Key"; var Found: Boolean)
    begin
        FeatureKey := SimulatedFeatureKey;
        Found := true;
    end;
#endif

    procedure Initialize()
    var
        Management: Codeunit "Delivery Reminders Mgt.";
        Migration: Codeunit "Delivery Reminders Migration";
    begin
        Migration.Migrate();
        Management.CheckEnabled();
    end;
}
