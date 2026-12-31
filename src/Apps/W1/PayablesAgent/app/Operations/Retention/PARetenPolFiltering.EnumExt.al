// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.DataAdministration;

enumextension 3305 "PA Reten. Pol. Filtering" extends "Reten. Pol. Filtering"
{
    value(3305; "PA Retention")
    {
        Caption = 'Payables Agent';
        Implementation = "Reten. Pol. Filtering" = "PA Retention";
    }
}
