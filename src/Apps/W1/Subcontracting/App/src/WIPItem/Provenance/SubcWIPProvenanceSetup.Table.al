// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

table 20583 "Subc. WIP Provenance Setup"
{
    Access = Internal;
    AllowInCustomizations = AsReadOnly;
    DataPerCompany = true;
    Caption = 'Subcontracting WIP Provenance Setup';
    DataClassification = SystemMetadata;

    fields
    {
        field(1; "Primary Key"; Code[10]) { Caption = 'Primary Key'; }
        field(2; "Generation ID"; Guid) { Caption = 'Generation ID'; }
        field(3; "Policy Version"; Integer) { Caption = 'Policy Version'; }
        field(4; State; Option)
        {
            Caption = 'State';
            OptionMembers = Capturing,Complete;
            OptionCaption = 'Capturing,Complete';
        }
        field(5; "Completed At"; DateTime) { Caption = 'Completed At'; }
    }

    keys
    {
        key(PK; "Primary Key") { Clustered = true; }
    }
}
