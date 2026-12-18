// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using Microsoft.Manufacturing.Document;

table 20584 "Subc. WIP Status Transfer"
{
    Access = Internal;
    TableType = Temporary;
    Caption = 'Subcontracting WIP Status Transfer';
    DataClassification = SystemMetadata;

    fields
    {
        field(1; "Destination ID"; Guid) { Caption = 'Destination ID'; }
        field(2; "Source ID"; Guid) { Caption = 'Source ID'; }
        field(3; "Source Status"; Enum "Production Order Status") { Caption = 'Source Status'; }
        field(4; "Source No."; Code[20])
        {
            Caption = 'Source No.';
            DataClassification = CustomerContent;
        }
        field(5; "Destination Status"; Enum "Production Order Status") { Caption = 'Destination Status'; }
        field(6; "Destination No."; Code[20])
        {
            Caption = 'Destination No.';
            DataClassification = CustomerContent;
        }
        field(7; "Root ID"; Guid) { Caption = 'Root ID'; }
        field(8; Consumed; Boolean) { Caption = 'Consumed'; }
    }

    keys
    {
        key(PK; "Destination ID")
        {
            Clustered = true;
        }
    }
}
