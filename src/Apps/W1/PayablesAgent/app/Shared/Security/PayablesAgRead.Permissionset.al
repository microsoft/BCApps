// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

permissionset 3305 "Payables Ag. - Read"
{
    Caption = 'Payables Agent - Read', Comment = 'Payables Agent is a term, and should not be translated.';
    Assignable = true;
    Permissions =
        tabledata "Payables Agent Company Setup" = R,
        tabledata "Payables Agent Vendor Setup" = R,
        page "Payables Agent Company Setup" = X,
        page "Payables Agent Vendor Setup" = X,
        tabledata "Payables Agent Setup" = R,
        tabledata "PA Known Sender" = R;
}