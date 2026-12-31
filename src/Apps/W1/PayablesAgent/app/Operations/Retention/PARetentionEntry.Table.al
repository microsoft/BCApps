// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

table 3315 "PA Retention Entry"
{
    Access = Internal;
    Caption = 'Payables Agent Retention Entry';
    DataClassification = SystemMetadata;
    Extensible = false;
    InherentEntitlements = RIMDX;
    InherentPermissions = rimdX;
    ReplicateData = false;

    fields
    {
        field(1; "Entry No."; BigInteger)
        {
            Caption = 'Entry No.';
            AutoIncrement = true;
        }
        field(2; "Retention Type"; Enum "PA Retention Type")
        {
            Caption = 'Retention Type';
        }
        field(3; "Linked Record"; RecordId)
        {
            Caption = 'Linked Record';
            DataClassification = CustomerContent;
        }
        field(4; "Retention Starts At"; DateTime)
        {
            Caption = 'Retention Starts At';
        }
    }
    keys
    {
        key(PK; "Entry No.") { Clustered = true; }
        key(Content; "Retention Type", "Linked Record") { Unique = true; }
    }
}
