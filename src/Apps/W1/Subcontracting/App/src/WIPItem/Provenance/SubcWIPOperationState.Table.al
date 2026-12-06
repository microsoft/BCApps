// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

table 20582 "Subc. WIP Operation State"
{
    Access = Internal;
    AllowInCustomizations = AsReadOnly;
    DataPerCompany = true;
    Caption = 'Subcontracting WIP Operation State';
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Root ID"; Guid)
        {
            Caption = 'Root ID';
            DataClassification = SystemMetadata;
        }
        field(2; Scope; Option)
        {
            Caption = 'Scope';
            OptionMembers = Exact,Line,Root;
            OptionCaption = 'Exact,Line,Root';
            DataClassification = SystemMetadata;
        }
        field(3; "Prod. Order Line No."; Integer) { Caption = 'Production Order Line No.'; }
        field(4; "Routing Reference No."; Integer) { Caption = 'Routing Reference No.'; }
        field(5; "Routing No."; Code[20]) { Caption = 'Routing No.'; }
        field(6; "Operation No."; Code[10]) { Caption = 'Operation No.'; }
        field(7; "Generation ID"; Guid)
        {
            Caption = 'Generation ID';
            DataClassification = SystemMetadata;
        }
        field(8; "Policy Version"; Integer)
        {
            Caption = 'Policy Version';
            DataClassification = SystemMetadata;
        }
        field(9; "Has Execution"; Boolean)
        {
            Caption = 'Has Execution';
            DataClassification = SystemMetadata;
        }
        field(10; "Has Legacy WIP"; Boolean)
        {
            Caption = 'Has Legacy WIP';
            DataClassification = SystemMetadata;
        }
        field(11; "Has Unproven History"; Boolean)
        {
            Caption = 'Has Unproven History';
            DataClassification = SystemMetadata;
        }
        field(12; "Has Legacy Non-WIP"; Boolean)
        {
            Caption = 'Has Legacy Non-WIP';
            DataClassification = SystemMetadata;
        }
        field(13; "Has Native WIP"; Boolean)
        {
            Caption = 'Has Native WIP';
            DataClassification = SystemMetadata;
        }
        field(14; "Unused Capability at Capture"; Boolean)
        {
            Caption = 'Unused Capability at Capture';
            DataClassification = SystemMetadata;
        }
        field(15; "Item No."; Code[20]) { Caption = 'Item No.'; }
        field(16; "Variant Code"; Code[10]) { Caption = 'Variant Code'; }
        field(17; "Work Center No."; Code[20]) { Caption = 'Work Center No.'; }
        field(18; "Routing Link Code"; Code[10]) { Caption = 'Routing Link Code'; }
        field(19; "Previous Operation No."; Code[30]) { Caption = 'Previous Operation No.'; }
        field(20; "Next Operation No."; Code[30]) { Caption = 'Next Operation No.'; }
        field(21; "Witness Table ID"; Integer)
        {
            Caption = 'Witness Table ID';
            DataClassification = SystemMetadata;
        }
        field(22; "Witness SystemId"; Guid)
        {
            Caption = 'Witness SystemId';
            DataClassification = SystemMetadata;
        }
        field(23; "Evidence Code"; Code[30])
        {
            Caption = 'Evidence Code';
            DataClassification = SystemMetadata;
        }
    }

    keys
    {
        key(PK; "Root ID", Scope, "Prod. Order Line No.", "Routing Reference No.", "Routing No.", "Operation No.")
        {
            Clustered = true;
        }
    }
}
