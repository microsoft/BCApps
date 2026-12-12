// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;
/// <summary>
/// The outcome of importing a file of an import package.
/// </summary>
enum 4162 "Business Skill Import Result"
{
    Access = Internal;
    Extensible = false;

    value(0; " ")
    {
        Caption = ' ', Locked = true;
    }
    value(1; Imported)
    {
        Caption = 'Imported';
    }
    value(2; Warning)
    {
        Caption = 'Imported with warning';
    }
    value(3; Failed)
    {
        Caption = 'Failed';
    }
    value(4; Skipped)
    {
        Caption = 'Skipped';
    }
    value(5; "Not Imported")
    {
        Caption = 'Not imported';
    }
}
