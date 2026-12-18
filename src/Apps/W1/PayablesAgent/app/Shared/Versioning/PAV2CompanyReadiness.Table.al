// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

table 3309 "PA V2 Company Readiness"
{
    Caption = 'Payables Agent V2 Company Readiness', Comment = 'Payables Agent is a term, and should not be translated.';
    Access = Internal;
    InherentEntitlements = RIMDX;
    InherentPermissions = RIMDX;
    Extensible = false;
    TableType = Temporary;
    DataClassification = SystemMetadata;

    fields
    {
        field(1; "Company Name"; Text[30])
        {
            Caption = 'Company Name';
        }
        field(2; "Open Tasks"; Integer)
        {
            Caption = 'Open Tasks';
        }
        field(3; "Awaiting Attention"; Integer)
        {
            Caption = 'Awaiting Attention';
        }
        field(4; "Active Agents"; Integer)
        {
            Caption = 'Active Agents';
        }
    }

    keys
    {
        key(PK; "Company Name")
        {
            Clustered = true;
        }
    }
}
