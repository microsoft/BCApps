// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.DataMigration.Tests;

dotnet
{
    assembly("Microsoft.Dynamics.Nav.Types")
    {
        Culture = 'neutral';
        PublicKeyToken = '31bf3856ad364e35';
        type("Microsoft.Dynamics.Nav.Types.DataError"; "MigrationFixtureDataError")
        {
        }
    }

    assembly("Microsoft.Dynamics.Nav.Ncl")
    {
        Culture = 'neutral';
        PublicKeyToken = '31bf3856ad364e35';
        type("Microsoft.Dynamics.Nav.Runtime.NavCurrentThread"; "MigrationFixtureCurrentThread")
        {
        }
        type("Microsoft.Dynamics.Nav.Runtime.NavRecord"; "MigrationFixtureRecord")
        {
        }
        type("Microsoft.Dynamics.Nav.Runtime.NavText"; "MigrationFixtureText")
        {
        }
        type("Microsoft.Dynamics.Nav.Runtime.NavInteger"; "MigrationFixtureInteger")
        {
        }
        type("Microsoft.Dynamics.Nav.Runtime.NavBigInteger"; "MigrationFixtureBigInteger")
        {
        }
        type("Microsoft.Dynamics.Nav.Runtime.NavBoolean"; "MigrationFixtureBoolean")
        {
        }
    }
}
