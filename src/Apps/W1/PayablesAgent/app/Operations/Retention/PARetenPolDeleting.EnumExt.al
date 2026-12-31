// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.DataAdministration;

enumextension 3306 "PA Reten. Pol. Deleting" extends "Reten. Pol. Deleting"
{
    value(3306; "PA Retention")
    {
        Caption = 'Payables Agent';
        Implementation = "Reten. Pol. Deleting" = "PA Retention";
    }
}
