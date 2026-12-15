// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

codeunit 133381 "PADev CreditMemo Base" implements "PADev Credit Memo Variant"
{
    Access = Internal;

    procedure GetCaption(): Text
    begin
        exit('Base');
    end;

    procedure GetDescription(): Text
    begin
        exit('Sunshine Office Supplies Ltd credits 2 damaged desk lamps of its posted invoice SOS-10180; classic layout.');
    end;
}
