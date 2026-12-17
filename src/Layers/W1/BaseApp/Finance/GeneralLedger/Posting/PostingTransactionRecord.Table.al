// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Posting;

table 69 "Posting Transaction Record"
{
    Access = Internal;
    Caption = 'Posting Transaction Record';
    DataClassification = CustomerContent;
    DataPerCompany = false;
    Extensible = false;
    InherentEntitlements = RIMDX;
    InherentPermissions = rimd;
    ReplicateData = false;

    fields
    {
        field(1; "Scope ID"; Guid)
        {
            Caption = 'Scope ID';
            DataClassification = SystemMetadata;
        }
        field(2; "Company Name"; Text[30])
        {
            Caption = 'Company Name';
        }
        field(3; "Record ID"; RecordId)
        {
            Caption = 'Record ID';
        }
        field(4; "Must Exist"; Boolean)
        {
            Caption = 'Must Exist';
            DataClassification = SystemMetadata;
        }
        field(5; "G/L Register No."; BigInteger)
        {
            Caption = 'G/L Register No.';
        }
        field(6; "Transaction No."; BigInteger)
        {
            Caption = 'Transaction No.';
        }
    }

    keys
    {
        key(PK; "Scope ID", "Company Name", "Record ID")
        {
            Clustered = true;
        }
    }
}
