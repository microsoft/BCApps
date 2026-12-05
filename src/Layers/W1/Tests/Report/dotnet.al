// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

dotnet
{
    assembly("Microsoft.Dynamics.Nav.Types")
    {
        type("Microsoft.Dynamics.Nav.Types.Exceptions.NavNCLDialogException"; "LayoutValidationDialogException")
        {
        }
    }

    assembly("netstandard")
    {
        type("System.Security.SecurityElement"; "System.Security.SecurityElement")
        {
        }

    }

}

