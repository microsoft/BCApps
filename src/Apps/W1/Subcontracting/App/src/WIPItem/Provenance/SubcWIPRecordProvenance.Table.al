// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

table 20581 "Subc. WIP Record Provenance"
{
    Access = Internal;
    AllowInCustomizations = AsReadOnly;
    DataPerCompany = true;
    Caption = 'Subcontracting WIP Record Provenance';
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Table ID"; Integer)
        {
            Caption = 'Table ID';
            DataClassification = SystemMetadata;
        }
        field(2; "Record SystemId"; Guid)
        {
            Caption = 'Record SystemId';
            DataClassification = SystemMetadata;
        }
        field(3; "Evidence State"; Enum "Subc. WIP Evidence State")
        {
            Caption = 'Evidence State';
            DataClassification = SystemMetadata;
        }
        field(4; "Generation ID"; Guid)
        {
            Caption = 'Generation ID';
            DataClassification = SystemMetadata;
        }
        field(5; "Policy Version"; Integer)
        {
            Caption = 'Policy Version';
            DataClassification = SystemMetadata;
        }
        field(6; "Parent Table ID"; Integer)
        {
            Caption = 'Parent Table ID';
            DataClassification = SystemMetadata;
        }
        field(7; "Parent SystemId"; Guid)
        {
            Caption = 'Parent SystemId';
            DataClassification = SystemMetadata;
        }
        field(8; "Root ID"; Guid)
        {
            Caption = 'Root ID';
            DataClassification = SystemMetadata;
        }
        field(9; "Prod. Order No."; Code[20]) { Caption = 'Production Order No.'; }
        field(10; "Prod. Order Line No."; Integer) { Caption = 'Production Order Line No.'; }
        field(11; "Routing Reference No."; Integer) { Caption = 'Routing Reference No.'; }
        field(12; "Routing No."; Code[20]) { Caption = 'Routing No.'; }
        field(13; "Operation No."; Code[10]) { Caption = 'Operation No.'; }
        field(14; "Document Type"; Integer) { Caption = 'Document Type'; }
        field(15; "Document No."; Code[20]) { Caption = 'Document No.'; }
        field(16; "Document Line No."; Integer) { Caption = 'Document Line No.'; }
        field(17; "Doc. No. Occurrence"; Integer) { Caption = 'Document No. Occurrence'; }
        field(18; "Version No."; Integer) { Caption = 'Version No.'; }
        field(19; "Evidence Code"; Code[30])
        {
            Caption = 'Evidence Code';
            DataClassification = SystemMetadata;
        }
        field(20; "Witness Table ID"; Integer)
        {
            Caption = 'Witness Table ID';
            DataClassification = SystemMetadata;
        }
        field(21; "Witness SystemId"; Guid)
        {
            Caption = 'Witness SystemId';
            DataClassification = SystemMetadata;
        }
        field(22; "Item No."; Code[20]) { Caption = 'Item No.'; }
        field(23; "Variant Code"; Code[10]) { Caption = 'Variant Code'; }
        field(24; "Work Center No."; Code[20]) { Caption = 'Work Center No.'; }
        field(25; "Source Operation No."; Code[10]) { Caption = 'Source Operation No.'; }
        field(26; "Source Used by Native WIP"; Boolean)
        {
            Caption = 'Source Used by Native WIP';
            DataClassification = SystemMetadata;
        }
    }

    keys
    {
        key(PK; "Table ID", "Record SystemId") { Clustered = true; }
        key(Operation; "Root ID", "Prod. Order Line No.", "Routing Reference No.", "Routing No.", "Operation No.") { }
        key(Document; "Table ID", "Document Type", "Document No.", "Document Line No.", "Doc. No. Occurrence", "Version No.") { }
    }
}
