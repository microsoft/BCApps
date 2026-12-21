// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit.Evals;

using System.TestTools.AITestToolkit;

codeunit 149071 "AIT Analysis Evals Install"
{
    Subtype = Install;
    Access = Internal;

    trigger OnInstallAppPerCompany()
    var
        SuiteManagement: Codeunit "AIT AL Test Suite Mgt";
        Source: InStream;
    begin
        NavApp.GetResource('AnalysisCases.yaml', Source, TextEncoding::UTF8);
        SuiteManagement.ImportTestInputs('AnalysisCases.yaml', Source);
        NavApp.GetResource('configuration/AnalysisEvals.xml', Source, TextEncoding::UTF8);
        SuiteManagement.ImportAITestSuite(Source);
    end;
}
