// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.AuditFileExport;

enum 13687 "SAF-T Version DK"
{
    Extensible = false;

    value(0; "SAF-T 1.0")
    {
        Caption = 'SAF-T 1.0 (until 2026)';
    }
    value(1; "SAF-T 2.1")
    {
        Caption = 'SAF-T 2.1 (from 2027)';
    }
}
