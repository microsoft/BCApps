// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Posting;

table 68 "Posting Transaction State"
{
    Access = Internal;
    Caption = 'Posting Transaction State';
    DataClassification = SystemMetadata;
    DataPerCompany = false;
    Extensible = false;
    InherentEntitlements = RIMDX;
    InherentPermissions = rimd;
    ReplicateData = false;

    fields
    {
        field(1; "Server Instance ID"; Integer)
        {
            Caption = 'Server Instance ID';
        }
        field(2; "Session ID"; Integer)
        {
            Caption = 'Session ID';
            DataClassification = EndUserPseudonymousIdentifiers;
        }
        field(3; "Scope ID"; Guid)
        {
            Caption = 'Scope ID';
        }
        field(4; "Operation ID"; Guid)
        {
            Caption = 'Operation ID';
        }
        field(5; "Parent Scope ID"; Guid)
        {
            Caption = 'Parent Scope ID';
        }
        field(6; Depth; Integer)
        {
            Caption = 'Depth';
        }
        field(7; "Owner Object ID"; Integer)
        {
            Caption = 'Owner Object ID';
        }
        field(8; Phase; Text[30])
        {
            Caption = 'Phase';
        }
        field(9; "Concurrent G/L Posting"; Boolean)
        {
            Caption = 'Concurrent G/L Posting';
        }
    }

    keys
    {
        key(PK; "Server Instance ID", "Session ID", "Scope ID")
        {
            Clustered = true;
        }
        key(SessionDepth; "Server Instance ID", "Session ID", Depth)
        {
        }
    }
}
