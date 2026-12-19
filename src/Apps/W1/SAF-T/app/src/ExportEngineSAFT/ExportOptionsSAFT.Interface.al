// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.AuditFileExport;

interface ExportOptionsSAFT
{
    /// <summary>
    /// Defines the options which control the content of the SAF-T xml file generated for the audit file export document.
    /// The options are requested once for every generated xml file, before the file content is created.
    /// </summary>
    /// <param name="AuditFileExportHeader">The audit file export document for which the xml file is generated.</param>
    /// <param name="ExportOptions">The export options, set by the Set procedures of the codeunit. All options are disabled by default.</param>
    procedure GetExportOptions(AuditFileExportHeader: Record "Audit File Export Header"; var ExportOptions: Codeunit "Xml Helper SAF-T Public")
}
