// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using System.Security.AccessControl;

permissionsetextension 20503 "D365 Purch Doc Edit - Subc." extends "D365 PURCH DOC, EDIT"
{
    Permissions = tabledata "Subc. WIP Record Provenance" = i;
}
