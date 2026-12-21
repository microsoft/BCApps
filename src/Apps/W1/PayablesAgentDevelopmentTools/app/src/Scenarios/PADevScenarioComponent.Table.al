// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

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
        field(8; "Status Style"; Text[30])
        {
            Caption = 'Status Style';
        }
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
