// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.Company;

tableextension 13543 "Company Information FI" extends "Company Information"
{
    fields
    {
#if CLEAN30
        field(13401; "Business Identity Code"; Code[20])
        {
            Caption = 'Business Identity Code';
            DataClassification = CustomerContent;
            MovedFrom = '437dbf0e-84ff-417a-965d-ed2bb9650972';
        }
        field(13402; "Registered Home City"; Text[50])
        {
            Caption = 'Registered Home City';
            DataClassification = CustomerContent;
            MovedFrom = '437dbf0e-84ff-417a-965d-ed2bb9650972';
        }
#endif
    }
}
