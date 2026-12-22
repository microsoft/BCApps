// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

table 3309 "PA Agent Feature Setup"
{
    Access = Internal;
    Extensible = false;
    Caption = 'Payables Agent Feature Setup';
    DataClassification = SystemMetadata;
    DataPerCompany = false;
    ReplicateData = false;
    InherentEntitlements = RIMDX;
    InherentPermissions = rimX;

    fields
    {
        field(1; "Agent User ID"; Guid)
        {
            Caption = 'Agent User ID';
            DataClassification = EndUserPseudonymousIdentifiers;
        }
        field(2; "Use Business IQ"; Boolean)
        {
            Caption = 'Use Business Skills';
        }
    }

    keys
    {
        key(PK; "Agent User ID")
        {
            Clustered = true;
        }
    }
}
