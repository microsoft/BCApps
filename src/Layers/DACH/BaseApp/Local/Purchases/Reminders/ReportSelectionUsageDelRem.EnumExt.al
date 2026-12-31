#if not CLEAN30
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.Reporting;

#pragma warning disable AL0659 // Accepted: renaming the enum is a breaking change
enumextension 26101 "Report Selection Usage Del. Rem." extends "Report Selection Usage"
#pragma warning restore AL0659
{
    value(5005272; "Delivery Reminder Test") { ObsoleteState = Pending; ObsoleteReason = 'Moved to the Delivery Reminders app.'; ObsoleteTag = '30.0'; Caption = 'Delivery Reminder Test'; }
    value(5005273; "Issued Delivery Reminder") { ObsoleteState = Pending; ObsoleteReason = 'Moved to the Delivery Reminders app.'; ObsoleteTag = '30.0'; Caption = 'Issued Delivery Reminder'; }
}
#endif
