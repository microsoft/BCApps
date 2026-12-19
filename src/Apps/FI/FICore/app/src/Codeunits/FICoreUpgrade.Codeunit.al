// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.Core;

#if CLEAN30
using Microsoft.Foundation.Reporting;
#endif

codeunit 13522 "FI Core Upgrade"
{
    Access = Internal;
    Subtype = Upgrade;

    trigger OnUpgradePerCompany()
    begin
#if CLEAN30
        UpgradeGLRegister();
        UpgradeCompanyDocuments();
#endif
    end;

#if CLEAN30
    local procedure UpgradeCompanyDocuments()
    var
        FICompanyDocumentRouting: Codeunit "FI Company Document Routing";
        FICoreUpgradeTags: Codeunit "FI Core Upgrade Tags";
    begin
        FICompanyDocumentRouting.PrepareCompanyDocuments();
        FICoreUpgradeTags.SetUpgradeTag(FICoreUpgradeTags.GetCompanyDocumentsUpgradeTag());
    end;

    local procedure UpgradeGLRegister()
    var
        FICoreUpgradeTags: Codeunit "FI Core Upgrade Tags";
    begin
        FICoreUpgradeTags.SetUpgradeTag(FICoreUpgradeTags.GetGLRegisterUpgradeTag());
    end;
#endif
}
