// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.CRM.Interaction;

using Microsoft.CRM.Contact;
using Microsoft.CRM.Opportunity;
using Microsoft.CRM.Team;

table 5106 "Interaction Merge Data"
{
    DataClassification = CustomerContent;

    fields
    {
        field(1; ID; Guid)
        {
        }

        field(2; "Contact No."; Code[20])
        {
            TableRelation = Contact."No.";
        }

        field(3; "Salesperson Code"; Code[20])
        {
            TableRelation = "Salesperson/Purchaser".Code;
        }

        field(4; "Log Entry Number"; BigInteger)
        {
            TableRelation = "Interaction Log Entry"."Entry No.";
        }

        field(5; "Opportunity No."; Code[20])
        {
            Caption = 'Opportunity No.';
            TableRelation = Opportunity."No.";
        }

        field(6; "Interaction Date"; Date)
        {
            Caption = 'Interaction Date';
        }
    }

    keys
    {
        key(PK; ID)
        {
            Clustered = true;
        }
    }

}
