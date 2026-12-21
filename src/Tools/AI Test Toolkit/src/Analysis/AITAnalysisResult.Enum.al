// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

enum 149035 "AIT Analysis Result"
{
    Extensible = false;

    value(0; "Not Analyzed") { Caption = 'Not analyzed'; }
    value(1; Pass) { Caption = 'Pass'; }
    value(2; Fail) { Caption = 'Fail'; }
    value(3; Inconclusive) { Caption = 'Inconclusive'; }
}
