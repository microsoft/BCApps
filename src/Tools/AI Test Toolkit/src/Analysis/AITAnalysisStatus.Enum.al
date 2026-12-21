// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

enum 149036 "AIT Analysis Status"
{
    Extensible = false;

    value(0; Running) { Caption = 'Running'; }
    value(1; Completed) { Caption = 'Completed'; }
    value(2; Error) { Caption = 'Error'; }
}
