// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.TestRunner;

interface "Test Codeunit Scope"
{
    Access = Internal;

    procedure BindSubscribers();
    procedure UnbindSubscribers();
}
