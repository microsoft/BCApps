// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

table 148307 "EA Approver Fixture Setup"
{
    Access = Internal;
    DataClassification = SystemMetadata;

    fields
    {
        field(1; "Coverage ID"; Guid)
        {
            Caption = 'Coverage ID';
        }
        field(2; "Allow Interim Approvers"; Boolean)
        {
            Caption = 'Allow Interim Approvers';
        }
        field(3; "Can Overwrite Interim Approver"; Boolean)
        {
            Caption = 'Can Overwrite Interim Approver';
        }
    }

    keys
    {
        key(PK; "Coverage ID")
        {
            Clustered = true;
        }
    }
}
