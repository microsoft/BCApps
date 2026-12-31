// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Email;

using System.Email;

permissionset 139764 "SMTP Test Delete"
{
    Assignable = true;
    Permissions = tabledata "SMTP Account" = Rd;
}
