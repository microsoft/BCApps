// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.Registration;

enum 7404 "Registration No. Resolution"
{
    Extensible = false;

    value(0; Pending)
    {
        Caption = 'Pending';
    }
    value(1; "Use Local")
    {
        Caption = 'Use Local';
    }
    value(2; "Keep W1")
    {
        Caption = 'W1 Value Is Intentional';
    }
}
