// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

table 3313 "PA Retrieval Schedule"
{
    Access = Internal;
    Caption = 'Payables Agent Retrieval Schedule';
    Extensible = false;
    ReplicateData = false;
    DataClassification = SystemMetadata;
    InherentEntitlements = RIMDX;
    InherentPermissions = rX;

    fields
    {
        field(1; "Activation ID"; Guid)
        {
            Caption = 'Activation ID';
        }
        field(2; "Scheduled Task ID"; Guid)
        {
            Caption = 'Scheduled Task ID';
        }
        field(3; "Recovery Task ID"; Guid)
        {
            Caption = 'Recovery Task ID';
        }
    }

    keys
    {
        key(PK; "Activation ID")
        {
            Clustered = true;
        }
    }
}
