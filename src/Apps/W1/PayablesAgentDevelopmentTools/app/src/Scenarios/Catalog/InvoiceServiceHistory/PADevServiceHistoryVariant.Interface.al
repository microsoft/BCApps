// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

interface "PADev Service History Variant"
{
    Access = Internal;

    procedure GetCaption(): Text;

    procedure GetDescription(): Text;

    procedure GetPdfResourceName(): Text
    begin
        exit('InvoiceServiceHistory.BASE.pdf');
    end;
}
