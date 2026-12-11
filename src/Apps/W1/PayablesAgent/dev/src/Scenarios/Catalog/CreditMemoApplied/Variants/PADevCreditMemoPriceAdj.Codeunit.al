// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>Sunshine credits a price difference on the A4 paper of the same posted invoice (charged 4.50, agreed 4.00); minimal layout.</summary>
codeunit 133382 "PADev CreditMemo Price Adj." implements "PADev Credit Memo Variant"
{
    Access = Internal;

    procedure GetCaption(): Text
    begin
        exit('Price adjustment');
    end;

    procedure GetDescription(): Text
    begin
        exit('Sunshine credits a price difference on the A4 paper of the same posted invoice (charged 4.50, agreed 4.00); minimal layout.');
    end;

    procedure GetPdfResourceName(): Text
    begin
        exit('CreditMemoApplied.PRICE-ADJUSTMENT.pdf'); // credit note SOS-CN-0043 for invoice SOS-10180: 20 x 0.50 price adjustment
    end;
}
