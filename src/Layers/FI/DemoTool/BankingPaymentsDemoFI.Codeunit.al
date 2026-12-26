// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.DemoData.Bank;

codeunit 160901 "Banking Payments Demo FI"
{
    procedure IsEnabled(): Boolean
#if not CLEAN30
    var
        FeatureManagementFacade: Codeunit System.Environment.Configuration."Feature Management Facade";
#endif
    begin
#if not CLEAN30
        exit(FeatureManagementFacade.IsEnabled('BankingAndPaymentsFI'));
#else
        exit(true);
#endif
    end;
}
