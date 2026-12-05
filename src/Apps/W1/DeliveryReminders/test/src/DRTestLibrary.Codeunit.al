#if CLEAN30
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

codeunit 148859 "DR Test Library"
{
    Access = Internal;

    procedure Initialize()
    var
        Management: Codeunit "Delivery Reminders Mgt.";
        Migration: Codeunit "Delivery Reminders Migration";
    begin
        Migration.Migrate();
        Management.CheckEnabled();
    end;
}
#endif
