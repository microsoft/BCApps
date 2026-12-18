// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.ElectronicFundsTransfer;

using System.IO;

codeunit 10326 "Exp. Mapping Head EFT US"
{
    TableNo = "Data Exch.";

    trigger OnRun()
    var
        ACHUSHeader: Record "ACH US Header";
        DataExch: Record "Data Exch.";
        DataExchLineDef: Record "Data Exch. Line Def";
        EFTExportMgt: Codeunit "EFT Export Mgt";
        ExportEFTACH: Codeunit "Export EFT (ACH)";
        RecordRef: RecordRef;
        LineNo: Integer;
    begin
        // Range through the Header record
        LineNo := 1;
        DataExchLineDef.Init();
        DataExchLineDef.SetRange("Data Exch. Def Code", Rec."Data Exch. Def Code");
        DataExchLineDef.SetRange("Line Type", DataExchLineDef."Line Type"::Header);
        if DataExchLineDef.FindFirst() then begin
            DataExch.SetRange("Entry No.", Rec."Entry No.");
            if DataExch.FindFirst() then
                if ACHUSHeader.Get(Rec."Entry No.") then begin
                    RecordRef.GetTable(ACHUSHeader);
                    EFTExportMgt.InsertDataExchLineForFlatFile(
                      DataExch,
                      LineNo,
                      RecordRef);
                    // Employee payments must use the PPD SEC code, regardless of the constant SEC code in the data exchange definition.
                    if ACHUSHeader."Standard Class Code" = ExportEFTACH.GetEmployeeStandardEntryClassCode() then
                        EFTExportMgt.SetColumnValueForMappedField(
                          DataExch, LineNo, ACHUSHeader.FieldNo("Standard Class Code"), ACHUSHeader."Standard Class Code");
                end;
        end;
    end;
}

