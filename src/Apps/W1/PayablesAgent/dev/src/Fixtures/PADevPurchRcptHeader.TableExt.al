// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Purchases.History;

tableextension 133304 "PADev Purch. Rcpt. Header" extends "Purch. Rcpt. Header"
{
    fields
    {
        field(133300; "PADev Fixture Key"; Text[250])
        {
            Caption = 'Development Fixture Key';
            DataClassification = SystemMetadata;
            Editable = false;
        }
    }
    keys
    {
        key(PADevFixtureKey; "PADev Fixture Key") { }
    }
}
