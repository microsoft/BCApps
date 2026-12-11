// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// A line of a variant's composition: one of its controlled fixtures or run side effects, with the state of the
/// company now (see "PADev Scenario Composition").
/// </summary>
table 133301 "PADev Scenario Component"
{
    Access = Internal;
    Caption = 'Development Scenario Component';
    TableType = Temporary;
    DataClassification = SystemMetadata;

    fields
    {
        field(1; "Line No."; Integer)
        {
            Caption = 'Line No.';
        }
        field(2; "Component Type"; Option)
        {
            Caption = 'Type';
            OptionMembers = " ","Controlled Fixture","Run Side Effect";
            OptionCaption = ' ,Controlled fixture,Run side effect';
        }
        field(4; Description; Text[250])
        {
            Caption = 'Description';
        }
        /// <summary>The fixture's definition (blank for side effects).</summary>
        field(5; Details; Text[2048])
        {
            Caption = 'Details';
        }
        field(6; "Fixture Key"; Text[250])
        {
            Caption = 'Fixture Key';
        }
        field(7; Status; Text[100])
        {
            Caption = 'Now';
        }
        /// <summary>'Favorable' / 'Attention' / 'Subordinate' (StyleExpr).</summary>
        field(8; "Status Style"; Text[30])
        {
            Caption = 'Status Style';
        }
        /// <summary>The fixture's record, or the first leftover of a side effect.</summary>
        field(9; "Record Id"; RecordId)
        {
            Caption = 'Record';
        }
    }

    keys
    {
        key(PK; "Line No.")
        {
            Clustered = true;
        }
    }
}
