// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>The same services worded differently from the previous invoices and in another order; classic layout.</summary>
codeunit 133342 "PADev SvcHistory Reworded" implements "PADev Service History Variant"
{
    Access = Internal;

    procedure GetCaption(): Text
    begin
        exit('Services worded differently');
    end;

    procedure GetDescription(): Text
    begin
        exit('The same services worded differently from the previous invoices and in another order; classic layout.');
    end;

    procedure GetPdfResourceName(): Text
    begin
        exit('InvoiceServiceHistory.REWORDED.pdf'); // invoice KCS-2026-1002, the vendor's new wording
    end;
}
