// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

table 3314 "PA Receipt Resolution"
{
    Access = Internal;
    Caption = 'Payables Agent Receipt Resolution';
    DataClassification = CustomerContent;
    Extensible = false;
    InherentEntitlements = RIMDX;
    ReplicateData = false;

    fields
    {
        field(1; "Entry No."; BigInteger)
        {
            Caption = 'Entry No.';
            AutoIncrement = true;
            DataClassification = SystemMetadata;
        }
        field(2; "Source Id"; Guid)
        {
            Caption = 'Source ID';
            DataClassification = SystemMetadata;
        }
        field(3; "Item Id"; Text[2048])
        {
            Caption = 'Item ID';
        }
        field(4; "Resolved By"; Guid)
        {
            Caption = 'Resolved By';
            DataClassification = EndUserPseudonymousIdentifiers;
        }
        field(5; "Resolved At"; DateTime)
        {
            Caption = 'Resolved At';
            DataClassification = SystemMetadata;
        }
        field(6; Reason; Text[250])
        {
            Caption = 'Reason';
        }
    }

    keys
    {
        key(PK; "Entry No.") { Clustered = true; }
    }
}
