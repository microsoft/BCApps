// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using Microsoft.Inventory.Location;
using Microsoft.Purchases.Archive;
using Microsoft.Purchases.Document;

tableextension 20511 "Subc. Purchase Header Arch" extends "Purchase Header Archive"
{
    AllowInCustomizations = AsReadOnly;
    fields
    {
        field(20520; "Subc. Location Code"; Code[10])
        {
            Caption = 'Subcontracting Location Code';
            DataClassification = CustomerContent;
            TableRelation = Location where("Use As In-Transit" = const(false));
            ;
        }
        field(20521; "Subc. Order"; Boolean)
        {
            CalcFormula = exist("Purchase Line Archive" where("Document Type" = field("Document Type"),
                                                       "Document No." = field("No."),
                                                       "Doc. No. Occurrence" = field("Doc. No. Occurrence"),
                                                       "Version No." = field("Version No."),
                                                       "Subc. Purchase Line Type" = filter(<> None)));
            Caption = 'Subcontracting Order';
            Editable = false;
            FieldClass = FlowField;
        }
    }
}
