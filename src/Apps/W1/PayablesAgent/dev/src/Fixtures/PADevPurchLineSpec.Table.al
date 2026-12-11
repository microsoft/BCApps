// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Purchases.Document;

/// <summary>
/// A line of a purchase document fixture (purchase order, posted invoice), by fixture: the item or G/L account is
/// found by its fixture key when the document is created. See "PADev Purch. Doc. Builder".
/// </summary>
table 133302 "PADev Purch. Line Spec"
{
    Access = Internal;
    Caption = 'Development Purchase Line Spec';
    TableType = Temporary;
    DataClassification = SystemMetadata;

    fields
    {
        field(1; "Line No."; Integer)
        {
            Caption = 'Line No.';
        }
        /// <summary>Item or G/L Account.</summary>
        field(2; Type; Enum "Purchase Line Type")
        {
            Caption = 'Type';
        }
        field(3; "Fixture Key"; Text[250])
        {
            Caption = 'Fixture Key';
        }
        /// <summary>The fixture's Describe(), for GetDetails.</summary>
        field(4; "Fixture Description"; Text[250])
        {
            Caption = 'Fixture Description';
        }
        /// <summary>Blank = the description of the item or account.</summary>
        field(5; Description; Text[100])
        {
            Caption = 'Description';
        }
        field(6; Quantity; Decimal)
        {
            Caption = 'Quantity';
        }
        field(7; "Unit Cost"; Decimal)
        {
            Caption = 'Unit Cost';
        }
    }

    keys
    {
        key(PK; "Line No.")
        {
            Clustered = true;
        }
    }

    procedure AddLine(NewType: Enum "Purchase Line Type"; FixtureKey: Text[250]; FixtureDescription: Text; NewDescription: Text[100]; NewQuantity: Decimal; NewUnitCost: Decimal)
    var
        TempExisting: Record "PADev Purch. Line Spec" temporary;
    begin
        TempExisting.Copy(Rec, true);
        TempExisting.Reset();
        Rec.Init();
        Rec."Line No." := 10000;
        if TempExisting.FindLast() then
            Rec."Line No." := TempExisting."Line No." + 10000;
        Rec.Type := NewType;
        Rec."Fixture Key" := FixtureKey;
        Rec."Fixture Description" := CopyStr(FixtureDescription, 1, MaxStrLen(Rec."Fixture Description"));
        Rec.Description := NewDescription;
        Rec.Quantity := NewQuantity;
        Rec."Unit Cost" := NewUnitCost;
        Rec.Insert();
    end;
}
