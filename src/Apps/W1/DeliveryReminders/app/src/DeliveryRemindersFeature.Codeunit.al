#if not CLEAN30
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using System.Environment.Configuration;

codeunit 11822 "Delivery Reminders Feature" implements "Feature Data Update"
{
    Access = Internal;
    ObsoleteState = Pending;
    ObsoleteReason = 'Delivery Reminders becomes mandatory when CLEAN30 is enabled.';
    ObsoleteTag = '30.0';

    var
        TaskDescriptionLbl: Label 'Copy delivery reminder documents, setup, and report configuration to the Delivery Reminders app.';

    procedure IsDataUpdateRequired(): Boolean
    var
        Migration: Codeunit "Delivery Reminders Migration";
    begin
        // Setup and report configuration must be initialized even when there are no documents.
        exit(not Migration.IsComplete());
    end;

    procedure ReviewData()
    begin
    end;

    procedure UpdateData(FeatureDataUpdateStatus: Record "Feature Data Update Status")
    var
        Migration: Codeunit "Delivery Reminders Migration";
    begin
        // The framework calls this before setting the feature to All Users.
        Migration.Migrate();
    end;

    procedure AfterUpdate(FeatureDataUpdateStatus: Record "Feature Data Update Status")
    var
        Management: Codeunit "Delivery Reminders Mgt.";
    begin
        Management.RefreshApplicationAreas();
    end;

    procedure GetTaskDescription(): Text
    begin
        exit(TaskDescriptionLbl);
    end;
}
#endif
