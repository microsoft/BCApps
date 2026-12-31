// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Payment;

using Microsoft.Bank.Setup;

codeunit 13594 "Ref File Setup Navigation FI"
{
    Access = Internal;

    trigger OnRun()
#if not CLEAN30
    var
        Feature: Codeunit "Banking Payments Feature FI";
#endif
    begin
#if not CLEAN30
        if not Feature.IsEnabled() then begin
#pragma warning disable AL0432
            Page.Run(Page::"Bank Reference File Setup");
#pragma warning restore AL0432
            exit;
        end;
#endif
        Page.Run(Page::"Bank Reference File Setup FI");
    end;
}
