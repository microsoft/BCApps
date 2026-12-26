// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Foundation.AuditCodes;

#pragma warning disable AS0125
tableextension 11800 SourceCodeSetupDACH extends "Source Code Setup"
{
    Caption = 'Source Code Setup';

    fields
    {
        field(11800; "Delivery Reminder DR"; Code[10])
        {
            Caption = 'Delivery Reminder';
            TableRelation = "Source Code";
            DataClassification = CustomerContent;
        }
    }
}