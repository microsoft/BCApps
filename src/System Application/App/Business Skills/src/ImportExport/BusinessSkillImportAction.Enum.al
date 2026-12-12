// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;
/// <summary>
/// The action to take for a file of an import package.
/// </summary>
enum 4161 "Business Skill Import Action"
{
    Access = Internal;
    Extensible = false;

    value(0; Skip)
    {
        Caption = 'Skip';
    }
    value(1; Import)
    {
        Caption = 'Import';
    }
    value(2; "Update Existing")
    {
        Caption = 'Update existing';
    }
    value(3; "Not Supported")
    {
        Caption = 'Not imported';
    }
}
