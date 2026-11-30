// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.SalesOrderAgent.Tests;

using System.Email;

enumextension 149982 "SOA Setup Test Connector" extends "Email Connector"
{
    value(149982; "SOA Setup Test Connector")
    {
        Caption = 'SOA setup test connector';
        Implementation = "Email Connector" = "SOA Setup Test Connector";
    }
}
