// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>BASE: everything is the interface's default.</summary>
codeunit 133371 "PADev UtilityBill Base" implements "PADev Utility Bill Variant"
{
    Access = Internal;

    procedure GetCaption(): Text
    begin
        exit('Base');
    end;

    procedure GetDescription(): Text
    begin
        exit('Northgrid Energy Ltd, October electricity: five charges on the bill, order PADEV-PO-1002 with one line for the net total; utility layout.');
    end;
}
