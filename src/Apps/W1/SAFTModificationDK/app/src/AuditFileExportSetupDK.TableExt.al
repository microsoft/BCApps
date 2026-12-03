// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.AuditFileExport;

tableextension 13687 "Audit File Export Setup DK" extends "Audit File Export Setup"
{
    fields
    {
        field(13687; "SAF-T Version DK"; Enum "SAF-T Version DK")
        {
            Caption = 'SAF-T Version';
            DataClassification = CustomerContent;
        }
    }
}
