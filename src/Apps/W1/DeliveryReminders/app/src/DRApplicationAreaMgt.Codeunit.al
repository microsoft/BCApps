// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using System.Environment.Configuration;

codeunit 11809 "DR Application Area Mgt."
{
    Access = Internal;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Application Area Mgmt. Facade", 'OnGetBasicExperienceAppAreas', '', false, false)]
    local procedure SetBasicApplicationArea(var TempApplicationAreaSetup: Record "Application Area Setup" temporary)
    begin
        SetApplicationArea(TempApplicationAreaSetup);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Application Area Mgmt. Facade", 'OnGetEssentialExperienceAppAreas', '', false, false)]
    local procedure SetEssentialApplicationArea(var TempApplicationAreaSetup: Record "Application Area Setup" temporary)
    begin
        SetApplicationArea(TempApplicationAreaSetup);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Application Area Mgmt. Facade", 'OnGetPremiumExperienceAppAreas', '', false, false)]
    local procedure SetPremiumApplicationArea(var TempApplicationAreaSetup: Record "Application Area Setup" temporary)
    begin
        SetApplicationArea(TempApplicationAreaSetup);
    end;

    local procedure SetApplicationArea(var TempApplicationAreaSetup: Record "Application Area Setup" temporary)
    var
        DeliveryRemindersMgt: Codeunit "Delivery Reminders Mgt.";
    begin
        TempApplicationAreaSetup.DeliveryReminders := DeliveryRemindersMgt.IsEnabled();
    end;
}
