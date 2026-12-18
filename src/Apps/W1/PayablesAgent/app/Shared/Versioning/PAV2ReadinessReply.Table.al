// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

table 3310 "PA V2 Readiness Reply"
{
    Caption = 'Payables Agent V2 Readiness Reply', Comment = 'Payables Agent is a term, and should not be translated.';
    Access = Internal;
    InherentEntitlements = RIMDX;
    InherentPermissions = RIMDX;
    DataPerCompany = false;
    ReplicateData = false;
    Extensible = false;
    DataClassification = SystemMetadata;

    fields
    {
        field(1; "Request ID"; Guid)
        {
            Caption = 'Request ID';
            DataClassification = SystemMetadata;
        }
        field(2; "Company Name"; Text[30])
        {
            Caption = 'Company Name';
            DataClassification = SystemMetadata;
        }
        field(3; "User Security ID"; Guid)
        {
            Caption = 'User Security ID';
            DataClassification = SystemMetadata;
        }
        field(4; "Open Tasks"; Integer)
        {
            Caption = 'Open Tasks';
            DataClassification = SystemMetadata;
        }
        field(5; "Awaiting Attention"; Integer)
        {
            Caption = 'Awaiting Attention';
            DataClassification = SystemMetadata;
        }
    }

    keys
    {
        key(PK; "Request ID", "Company Name")
        {
            Clustered = true;
        }
        key(ByUserAndCreatedAt; "User Security ID", SystemCreatedAt)
        {
        }
    }
}
