// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

enum 3340 "PA Source Type" implements "PA Source"
{
    Access = Internal;
    Extensible = false;

    value(0; Email)
    {
        Caption = 'Email';
        Implementation = "PA Source" = "PA Outlook Source";
    }
    value(1; Upload)
    {
        Caption = 'Upload';
        Implementation = "PA Source" = "PA Work Item Upload";
    }
}
