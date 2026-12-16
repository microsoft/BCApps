// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

codeunit 133362 "PADev OrderMatch No Reference" implements "PADev Order Match Variant"
{
    Access = Internal;

    procedure GetCaption(): Text
    begin
        exit('No order reference, own wording');
    end;

    procedure GetDescription(): Text
    begin
        exit('The same delivery invoiced without quoting the order, in the vendor''s own words and in another order; minimal layout.');
    end;

    procedure GetPdfResourceName(): Text
    begin
        exit('InvoiceOrderMatch.NO-REFERENCE.pdf');
    end;
}
