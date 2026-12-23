// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Email;

using Microsoft.Integration.Dataverse;

permissionset 139765 "SMTP Test Trigger"
{
    Assignable = true;
    Permissions = tabledata "CDS Connection Setup" = r;
}
