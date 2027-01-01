// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Reporting;

#if CLEANSCHEMA33
enumextension 11600 "VAT Report Configuration AU" extends "VAT Report Configuration"
{
    value(11600; "BAS Report AU")
    {
        Caption = 'BAS Report';
    }
}
#endif
