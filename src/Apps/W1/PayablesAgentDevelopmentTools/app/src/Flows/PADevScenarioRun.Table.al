// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

table 133303 "PADev Scenario Run"
{
    Access = Internal;
    Caption = 'Development Scenario Run';
    DataClassification = SystemMetadata;
    InherentEntitlements = RIMDX;
    InherentPermissions = RIMDX;

    fields
    {
        field(1; "Entry No."; Integer)
        {
            AutoIncrement = true;
            Caption = 'Entry No.';
        }
        field(2; Scenario; Enum "PADev Scenario")
        {
            Caption = 'Scenario';
        }
        field(3; "Variant Code"; Code[20])
        {
            Caption = 'Variant';
        }
        field(4; "Agent Task ID"; BigInteger)
        {
            Caption = 'Agent Task ID';
        }
        field(5; "Launched At"; DateTime)
        {
            Caption = 'Launched At';
        }
        field(7; "Agent User Security ID"; Guid)
        {
            Caption = 'Agent User Security ID';
            DataClassification = EndUserPseudonymousIdentifiers;
        }
    }

    keys
    {
        key(PK; "Entry No.")
        {
            Clustered = true;
        }
        key(VariantHistory; Scenario, "Variant Code", "Launched At", "Entry No.") { }
    }
}
