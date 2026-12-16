// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Payment;

using Microsoft.Bank.Setup;

#if not CLEAN30
#pragma warning disable AL0432
tableextension 148248 "Banking FI Legacy Setup Test" extends "Reference File Setup"
{
    fields
    {
        field(148248; "Migration Test Value"; Text[50])
        {
            Caption = 'Migration Test Value';
            DataClassification = CustomerContent;
        }
    }
}
#pragma warning restore AL0432
#endif
