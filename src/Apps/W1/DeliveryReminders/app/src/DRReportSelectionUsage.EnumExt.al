// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Foundation.Reporting;

enumextension 11800 "DR Report Selection Usage" extends "Report Selection Usage"
{
    value(11800; "Delivery Reminder Test DR") { Caption = 'Purchase Delivery Reminder Test'; }
    value(11801; "Issued Delivery Reminder DR") { Caption = 'Issued Purchase Delivery Reminder'; }
}