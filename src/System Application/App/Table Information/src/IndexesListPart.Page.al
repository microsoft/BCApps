// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.DataAdministration;

using System.Database;
using System.Diagnostics;
using System.Environment;
using System.Reflection;

/// <summary>
/// Shows more detailed information about indexes and provides actions to manage them.
/// </summary>
page 8704 "Indexes List Part"
{
    Caption = 'Indexes';
    PageType = ListPart;
    AdditionalSearchTerms = 'Database,Size,Storage';
    ApplicationArea = All;
    SourceTable = "Database Index";
    SourceTableTemporary = true;
    InsertAllowed = false;
    DeleteAllowed = false;
    Permissions = tabledata "Key" = r,
                  tabledata "Database Index" = r;

    layout
    {
        area(Content)
        {
            repeater(Indexes)
            {
                FreezeColumn = "Index Fields";
                field(Enabled; IndexEnabled)
                {
                    Editable = IndexEnabledEditable;
                    Caption = 'Enabled in Database';
                    ToolTip = 'Specifies whether the index is enabled in the database. Clear the check box to turn the index off. For indexes that are not defined in AL, this cannot be undone. Select the check box to enqueue an AL-defined index to be turned on in the subsequent maintenance window.';
                    StyleExpr = IndexStyleExpr;

                    trigger OnValidate()
                    begin
                        SetIndex(IndexEnabled);
                    end;
                }
                field("AL defined"; Rec."Metadata Defined")
                {
                    Editable = false;
                    Caption = 'AL Defined';
                    ToolTip = 'Specifies whether the index is defined as an AL key or automatically created to improve performance.';
                    StyleExpr = IndexStyleExpr;
                }
                field("Unique"; Rec.Unique)
                {
                    Editable = false;
                    Caption = 'Unique';
                    ToolTip = 'Specifies whether the index is defined as unique in AL.';
                    StyleExpr = IndexStyleExpr;
                }
                field("Index name"; Rec."Index Name")
                {
                    Editable = false;
                    Width = 30;
                    Caption = 'Index Name';
                    ToolTip = 'Specifies the name of the index.';
                    StyleExpr = IndexStyleExpr;
                }
                field("Index Type"; Rec."Index Type")
                {
                    Editable = false;
                    Visible = false;
                    Caption = 'Index Type';
                    ToolTip = 'Specifies whether the row represents a regular database index or a SIFT structure.';
                    StyleExpr = IndexStyleExpr;
                }
                field("Index Fields"; Rec."Column Names")
                {
                    Editable = false;
                    Width = 40;
                    Caption = 'Index Fields';
                    ToolTip = 'Specifies the fields that are part of the index.';
                    StyleExpr = IndexStyleExpr;
                }
                field("Maintain SIFT"; MaintainVSIFT)
                {
                    Caption = 'Maintain SIFT';
                    ToolTip = 'Specifies whether the SIFT index for this key exists in the database for the selected company. Select the check box to enqueue the SIFT index to be turned on in the subsequent maintenance window, or clear it to turn the SIFT index off.';
                    Editable = SIFTEditable;
                    StyleExpr = IndexStyleExpr;

                    trigger OnValidate()
                    begin
                        SetSIFTIndex(MaintainVSIFT);
                    end;
                }
                field("AL Enabled"; ALKeyEnabled)
                {
                    Editable = false;
                    Visible = false;
                    Caption = 'AL Enabled';
                    ToolTip = 'Specifies the value of the Enabled property of the key as defined in AL. Compare with Enabled in Database to see whether the index has been changed at runtime.';
                    StyleExpr = IndexStyleExpr;
                }
                field("AL Maintain SIFT"; ALMaintainSIFT)
                {
                    Editable = false;
                    Visible = false;
                    Caption = 'AL Maintain SIFT';
                    ToolTip = 'Specifies the value of the MaintainSIFTIndex property of the key as defined in AL. Compare with Maintain SIFT to see whether the SIFT index has been changed at runtime.';
                    StyleExpr = IndexStyleExpr;
                }
                field("SIFT Fields"; VSIFTFields)
                {
                    Editable = false;
                    Width = 40;
                    Caption = 'SIFT Fields';
                    ToolTip = 'Specifies the fields maintained in SIFT (Sum Index Field Technology) for aggregation purposes.';
                    StyleExpr = IndexStyleExpr;
                }
                field("Included Columns"; Rec."Included Fields")
                {
                    Editable = false;
                    Width = 40;
                    Caption = 'Included Columns';
                    ToolTip = 'Specifies the non-key fields included in the index for covering queries.';
                    StyleExpr = IndexStyleExpr;
                }
                field("Fragmentation"; Rec."Fragmentation %")
                {
                    Editable = false;
                    Caption = 'Fragmentation (%)';
                    ToolTip = 'Specifies the percentage of fragmentation in the index.';
                    AutoFormatType = 0;
                    DecimalPlaces = 0;
                    StyleExpr = IndexStyleExpr;
                }
                field("Index size in KB"; Rec."Index Size (KB)")
                {
                    Editable = false;
                    Caption = 'Index Size (kB)';
                    ToolTip = 'Specifies the size of the index in kilobytes.';
                    StyleExpr = IndexStyleExpr;
                }
                field("User seeks"; Rec."User seeks")
                {
                    Editable = false;
                    Width = 10;
                    Caption = 'Seeks';
                    ToolTip = 'Specifies the number of user seeks on this index since the database was last started.';
                    StyleExpr = IndexStyleExpr;
                }
                field("User scans"; Rec."User scans")
                {
                    Editable = false;
                    Width = 10;
                    Caption = 'Scans';
                    ToolTip = 'Specifies the number of user scans on this index since the database was last started.';
                    StyleExpr = IndexStyleExpr;
                }
                field("User lookups"; Rec."User lookups")
                {
                    Editable = false;
                    Width = 10;
                    Caption = 'Lookups';
                    ToolTip = 'Specifies the number of user lookups on this index since the database was last started.';
                    StyleExpr = IndexStyleExpr;
                }
                field("User updates"; Rec."User updates")
                {
                    Editable = false;
                    Width = 10;
                    Caption = 'Updates';
                    ToolTip = 'Specifies the number of user updates on this index since the database was last started.';
                    StyleExpr = IndexStyleExpr;
                }
                field("Read/Write Ratio"; ReadWriteRatio)
                {
                    Editable = false;
                    Width = 10;
                    Caption = 'Reads/Writes';
                    ToolTip = 'Specifies the ratio of reads (seeks + scans + lookups) to writes (updates). A higher value indicates the index is more read-heavy.';
                    AutoFormatType = 0;
                    DecimalPlaces = 2;
                    StyleExpr = IndexStyleExpr;
                }
                field("Last seek"; LastSeekText)
                {
                    Editable = false;
                    Caption = 'Last Seek';
                    ToolTip = 'Specifies the timestamp of the last user seek on this index since the database was last started.';
                    StyleExpr = IndexStyleExpr;
                }
                field("Last scan"; LastScanText)
                {
                    Editable = false;
                    Caption = 'Last Scan';
                    ToolTip = 'Specifies the timestamp of the last user scan on this index since the database was last started.';
                    StyleExpr = IndexStyleExpr;
                }
                field("Last lookup"; LastLookupText)
                {
                    Editable = false;
                    Caption = 'Last Lookup';
                    ToolTip = 'Specifies the timestamp of the last user lookup on this index since the database was last started.';
                    StyleExpr = IndexStyleExpr;
                }
                field("Last Update"; LastUpdateText)
                {
                    Editable = false;
                    Caption = 'Last Update';
                    ToolTip = 'Specifies the timestamp of the last user update on this index since the database was last started.';
                    StyleExpr = IndexStyleExpr;
                }
                field("Stat updated at"; FormatDateTime(Rec."Statistics rebuild at"))
                {
                    Editable = false;
                    Caption = 'Statistics updated at';
                    ToolTip = 'Specifies the last time the index''s corresponding statistics was rebuild. Statistics are updated automatically by the database engine based on certain thresholds of data changes, or when an index is re-enabled.';
                    StyleExpr = IndexStyleExpr;
                }
                field("Table ID"; Rec.TableId)
                {
                    Editable = false;
                    Visible = false;
                    Caption = 'Table ID';
                    ToolTip = 'Specifies the ID of the table that the index belongs to.';
                    StyleExpr = IndexStyleExpr;
                }
                field("Company Name"; Rec."Company Name")
                {
                    Editable = false;
                    Visible = false;
                    Caption = 'Company Name';
                    ToolTip = 'Specifies the name of the company that the index belongs to.';
                    StyleExpr = IndexStyleExpr;
                }
                field("Source App ID"; Rec."Source App ID")
                {
                    Editable = false;
                    Visible = false;
                    Caption = 'Source App ID';
                    ToolTip = 'Specifies the ID of the app that defines the index.';
                    StyleExpr = IndexStyleExpr;
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(UpdateIndexStatistics)
            {
                Caption = 'Update index statistics';
                Enabled = Rec.Enabled and (Rec."Index Type" = Rec."Index Type"::Index);
                Image = Refresh;
                ToolTip = 'Update the database statistics for the selected index in the selected company. SIFT indexes are not supported.';

                trigger OnAction()
                var
                    IndexManagement: Codeunit "Index Management";
                    IndexName: Text;
                begin
                    IndexName := Rec."Index Name";
                    if not Dialog.Confirm(UpdateIndexStatisticsQst, false, IndexName) then
                        exit;

                    IndexManagement.UpdateIndexStatistics(Rec);

                    RefreshIndexList();
                    Message(UpdateIndexStatisticsCompletedMsg, IndexName);
                end;
            }
#if not CLEAN30
            action(TurnIndexOff)
            {
                Caption = 'Turn index off';
                Enabled = Rec.Enabled and not Rec.Unique;
                Image = Delete;
                ToolTip = 'Turn off the index in the database. For non-AL defined indexes, this action cannot be undone, for AL-defined indexes, the index can be re-created by enabling it again.';
                Visible = false;
                ObsoleteReason = 'Indexes are turned on and off with the Enabled in Database field.';
                ObsoleteState = Pending;
                ObsoleteTag = '30.0';

                trigger OnAction()
                var
                    IndexManagement: Codeunit "Index Management";
                begin
                    if not ConfirmTurnIndexOff() then
                        exit;

                    IndexManagement.DisableIndex(Rec);

                    RefreshIndexList();
                end;
            }
            action(TurnIndexOffInAllCompanies)
            {
                Caption = 'Turn index off (all companies)';
                Enabled = Rec.Enabled and not Rec.Unique;
                Image = Delete;
                ToolTip = 'Turn off the index in the database in all companies. For non-AL defined indexes, this action cannot be undone, for AL-defined indexes, the index can be re-created by enabling it again.';
                Visible = false;
                ObsoleteReason = 'Indexes are turned on and off with the Enabled in Database field.';
                ObsoleteState = Pending;
                ObsoleteTag = '30.0';

                trigger OnAction()
                var
                    Company: Record Company;
                    DatabaseIndex: Record "Database Index";
                    IndexManagement: Codeunit "Index Management";
                begin
                    if not ConfirmTurnIndexOff() then
                        exit;

                    if Company.FindSet() then
                        repeat
                            if DatabaseIndex.Get(Rec.TableId, Rec."Index Name", Company.Name, Rec."Source App ID", Rec."Index Type") then
                                IndexManagement.DisableIndex(DatabaseIndex);
                        until Company.Next() = 0;

                    RefreshIndexList();
                end;
            }
            action(TurnOnIndex)
            {
                Caption = 'Turn index on';
                Enabled = not Rec.Enabled and Rec."Metadata Defined" and not Rec.Unique;
                Image = Add;
                ToolTip = 'Enqueues the index to be turned on in the subsequent maintenance window.';
                Visible = false;
                ObsoleteReason = 'Indexes are turned on and off with the Enabled in Database field.';
                ObsoleteState = Pending;
                ObsoleteTag = '30.0';

                trigger OnAction()
                var
                    KeyRec: Record "Key";
                begin
                    if FindKeyFromDatabaseIndex(Rec, KeyRec) then
                        EnableIndex(KeyRec, Rec."Company Name");

                    Message(TurnOnIndexQueueInfoMsg);
                end;
            }
            action(TurnOnIndexAllCompanies)
            {
                Caption = 'Turn index on (all companies)';
                Enabled = not Rec.Enabled and Rec."Metadata Defined" and not Rec.Unique;
                Image = Add;
                ToolTip = 'Enqueues the index to be turned on for all companies in the subsequent maintenance window.';
                Visible = false;
                ObsoleteReason = 'Indexes are turned on and off with the Enabled in Database field.';
                ObsoleteState = Pending;
                ObsoleteTag = '30.0';

                trigger OnAction()
                var
                    Company: Record Company;
                    KeyRec: Record "Key";
                begin
                    if not FindKeyFromDatabaseIndex(Rec, KeyRec) then
                        exit;

                    if Company.FindSet() then
                        repeat
                            EnableIndex(KeyRec, Company.Name);
                        until Company.Next() = 0;

                    Message(TurnOnIndexQueueInfoMsg);
                end;
            }
#endif
        }
    }

    trigger OnAfterGetRecord()
    var
        KeyRec: Record "Key";
    begin
        if Rec.Enabled then
            IndexStyleExpr := 'Standard'
        else
            IndexStyleExpr := 'Subordinate';

        IndexEnabled := Rec.Enabled;
        IndexEnabledEditable := not Rec.Unique and (Rec.Enabled or Rec."Metadata Defined");

        if FindKeyFromDatabaseIndex(Rec, KeyRec) then begin
            // The primary key index cannot be turned off; its SIFT index can still be managed.
            if IsPrimaryKey(KeyRec) then
                IndexEnabledEditable := false;
            VSIFTFields := KeyRec.SumIndexFields;
            MaintainVSIFT := EnabledSIFTIndexes.ContainsKey(GetSIFTIndexLookupKey(Rec."Source App ID", GetKeyIndexName(KeyRec, true)));
            ALKeyEnabled := KeyRec.Enabled;
            ALMaintainSIFT := KeyRec.MaintainSIFTIndex;
            // The SIFT index is managed independently of the key's index and of the AL definition (Enabled, MaintainSIFTIndex),
            // including for the primary key. Only keys with SIFT fields can have a SIFT index.
            SIFTEditable := VSIFTFields <> '';
        end else begin
            MaintainVSIFT := false;
            VSIFTFields := '';
            SIFTEditable := false;
            ALKeyEnabled := false;
            ALMaintainSIFT := false;
        end;

        if Rec."User seeks" <> 0 then
            LastSeekText := Format(Rec."Last seek")
        else
            LastSeekText := '';

        if Rec."User scans" <> 0 then
            LastScanText := Format(Rec."Last scan")
        else
            LastScanText := '';

        if Rec."User lookups" <> 0 then
            LastLookupText := Format(Rec."Last lookup")
        else
            LastLookupText := '';

        if Rec."User updates" <> 0 then
            LastUpdateText := Format(Rec."Last update")
        else
            LastUpdateText := '';

        if Rec."User updates" <> 0 then
            ReadWriteRatio := (Rec."User seeks" + Rec."User scans" + Rec."User lookups") / Rec."User updates"
        else
            ReadWriteRatio := (Rec."User seeks" + Rec."User scans" + Rec."User lookups") / 1;
    end;

    trigger OnFindRecord(Which: Text): Boolean
    var
        LinkTableId: Integer;
        PrevFilterGroup: Integer;
    begin
        // After calling a action this method gets called again, ensure we don't double insert records into the temporary table.
        if Rec.Count() <> 0 then
            exit(Rec.Find(Which));

        PrevFilterGroup := Rec.FilterGroup;
        Rec.FilterGroup := 4; // Link group.
        if not Evaluate(LinkTableId, Rec.GetFilter("TableId")) then begin
            Rec.FilterGroup := PrevFilterGroup;
            exit(false);
        end;

        Rec.FilterGroup := PrevFilterGroup;

        BuildInMemoryList(LinkTableId);

        exit(Rec.Find(Which));
    end;

    local procedure BuildInMemoryList(LinkTableId: Integer)
    var
        DatabaseIndex: Record "Database Index";
        KeyRec: Record "Key";
        IndexName: Text[128];
    begin
        // Combines the indexes from "Database Index" and "Key" virtual tables. "Database Index" contains all indexes currently in the database,
        // including those automatically created by the database engine, while "Key" contains all metadata defined keys.
        // SIFT structures are not listed as separate rows; their state is shown through the "Maintain SIFT" field of the key they belong to.
        Clear(EnabledSIFTIndexes);

        DatabaseIndex.SetRange(DatabaseIndex.TableId, LinkTableId);
        DatabaseIndex.SetRange(DatabaseIndex."Company Name", SetCompanyName);

        if DatabaseIndex.FindSet() then
            repeat
                if DatabaseIndex."Index Type" = DatabaseIndex."Index Type"::SIFT then begin
                    if DatabaseIndex.Enabled then
                        EnabledSIFTIndexes.Set(GetSIFTIndexLookupKey(DatabaseIndex."Source App ID", DatabaseIndex."Index Name"), true);
                end else begin
                    Rec.TransferFields(DatabaseIndex);
                    Rec.Insert();
                end;
            until DatabaseIndex.Next() = 0;

        KeyRec.SetRange(KeyRec.TableNo, LinkTableId);
        KeyRec.SetRange(KeyRec.SQLIndex);
        if KeyRec.FindSet() then
            repeat
                // Keys with SIFT fields are always listed, so that their SIFT index can be managed even when no SQL index is maintained.
                if KeyRec.MaintainSQLIndex or not KeyRec.Enabled or (KeyRec.SumIndexFields <> '') then begin
                    IndexName := GetKeyIndexName(KeyRec, false);
                    if not Rec.Get(LinkTableId, IndexName, SetCompanyName, KeyRec."Source App ID", Rec."Index Type"::Index) then
                        InsertDisabledIndex(KeyRec);
                end;
            until KeyRec.Next() = 0;
    end;

    local procedure RefreshIndexList()
    var
        CurrentPosition: RecordId;
        CurrentTableId: Integer;
    begin
        CurrentPosition := Rec.RecordId;
        CurrentTableId := Rec.TableId;

        Rec.DeleteAll();
        BuildInMemoryList(CurrentTableId);

        // Return to the previous position if the index is still listed (e.g. a dropped non-AL index is not), otherwise go to the first index, if any.
        if not Rec.Get(CurrentPosition) then
            if Rec.FindFirst() then;

        CurrPage.Update(false);
    end;

    local procedure ConfirmTurnIndexOff(): Boolean
    begin
        if Rec."Metadata Defined" then
            exit(true);

        exit(Dialog.Confirm(TurnOffIndexWarningQst));
    end;

    local procedure InsertDisabledIndex(KeyRec: Record "Key")
    begin
        Clear(Rec);

        Rec.TableId := KeyRec.TableNo;
        Rec."Column Names" := CopyStr(KeyRec."Key", 1, MaxStrLen(Rec."Column Names"));
        Rec."Company Name" := CopyStr(SetCompanyName, 1, MaxStrLen(Rec."Company Name"));
        Rec.Unique := KeyRec.Unique;
        Rec.Enabled := false;
        Rec."Metadata Defined" := true;
        Rec."Index Name" := GetKeyIndexName(KeyRec, false);
        Rec."Source App ID" := KeyRec."Source App ID";
        Rec."Index Type" := Rec."Index Type"::Index;

        Rec.Insert();
    end;

    local procedure SetIndex(Enable: Boolean)
    var
        Company: Record Company;
        DatabaseIndex: Record "Database Index";
        KeyRec: Record "Key";
        IndexManagement: Codeunit "Index Management";
        AllCompanies: Boolean;
        KeyFound: Boolean;
    begin
        KeyFound := FindKeyFromDatabaseIndex(Rec, KeyRec);
        if Enable and not KeyFound then begin
            IndexEnabled := not Enable;
            exit;
        end;

        if KeyFound and IsPrimaryKey(KeyRec) then begin
            IndexEnabled := Rec.Enabled;
            exit;
        end;

        if not Enable then
            if not ConfirmTurnIndexOff() then begin
                IndexEnabled := not Enable;
                exit;
            end;

        if not SelectIndexCompanyScope(Enable, AllCompanies) then begin
            IndexEnabled := not Enable;
            exit;
        end;

        if AllCompanies then begin
            if Company.FindSet() then
                repeat
                    if Enable then
                        EnableIndex(KeyRec, Company.Name)
                    else
                        if DatabaseIndex.Get(Rec.TableId, Rec."Index Name", Company.Name, Rec."Source App ID", Rec."Index Type") then
                            IndexManagement.DisableIndex(DatabaseIndex);
                until Company.Next() = 0;
        end else
            if Enable then
                EnableIndex(KeyRec, Rec."Company Name")
            else
                IndexManagement.DisableIndex(Rec);

        if Enable then
            Message(TurnOnIndexQueueInfoMsg);

        RefreshIndexList();
    end;

    local procedure SetSIFTIndex(Enable: Boolean)
    var
        Company: Record Company;
        KeyRec: Record "Key";
        AllCompanies: Boolean;
    begin
        if not FindKeyFromDatabaseIndex(Rec, KeyRec) then
            exit;

        if not SelectSIFTCompanyScope(Enable, AllCompanies) then begin
            MaintainVSIFT := not Enable;
            exit;
        end;

        if AllCompanies then begin
            if Company.FindSet() then
                repeat
                    SetSIFTIndexForCompany(KeyRec, Company.Name, Enable);
                until Company.Next() = 0;
        end else
            SetSIFTIndexForCompany(KeyRec, Rec."Company Name", Enable);

        if Enable then
            Message(TurnOnIndexQueueInfoMsg);

        RefreshIndexList();
    end;

    /// <summary>
    /// Asks whether the index is turned on or off in the current company or in all companies. Returns false if the user cancels.
    /// </summary>
    local procedure SelectIndexCompanyScope(Enable: Boolean; var AllCompanies: Boolean): Boolean
    var
        Selection: Integer;
    begin
        AllCompanies := false;
        // Tables that are not per company have no company scope.
        if Rec."Company Name" = '' then
            exit(true);

        if Enable then
            Selection := Dialog.StrMenu(TurnOnIndexOptionsTxt, 1, StrSubstNo(TurnOnIndexScopeLbl, Rec."Index Name"))
        else
            Selection := Dialog.StrMenu(TurnOffIndexOptionsTxt, 1, StrSubstNo(TurnOffIndexScopeLbl, Rec."Index Name"));

        AllCompanies := Selection = 2;
        exit(Selection <> 0);
    end;

    /// <summary>
    /// Asks whether the SIFT index is turned on or off in the current company or in all companies. Returns false if the user cancels.
    /// </summary>
    local procedure SelectSIFTCompanyScope(Enable: Boolean; var AllCompanies: Boolean): Boolean
    var
        Selection: Integer;
    begin
        AllCompanies := false;
        // Tables that are not per company have no company scope.
        if Rec."Company Name" = '' then
            exit(true);

        if Enable then
            Selection := Dialog.StrMenu(TurnOnSIFTOptionsTxt, 1, StrSubstNo(TurnOnSIFTScopeLbl, Rec."Index Name"))
        else
            Selection := Dialog.StrMenu(TurnOffSIFTOptionsTxt, 1, StrSubstNo(TurnOffSIFTScopeLbl, Rec."Index Name"));

        AllCompanies := Selection = 2;
        exit(Selection <> 0);
    end;

    local procedure SetSIFTIndexForCompany(KeyRec: Record "Key"; CompanyName: Text[30]; Enable: Boolean)
    var
        SIFTDatabaseIndex: Record "Database Index";
        IndexManagement: Codeunit "Index Management";
    begin
        if Enable then
            IndexManagement.EnableSiftKey(KeyRec, CompanyName)
        else
            if SIFTDatabaseIndex.Get(Rec.TableId, GetKeyIndexName(KeyRec, true), CompanyName, Rec."Source App ID", SIFTDatabaseIndex."Index Type"::SIFT) then
                if SIFTDatabaseIndex.Enabled then
                    IndexManagement.DisableIndex(SIFTDatabaseIndex);
    end;

    local procedure IsPrimaryKey(KeyRec: Record "Key"): Boolean
    begin
        exit(KeyRec."No." = 1);
    end;

    local procedure GetSIFTIndexLookupKey(SourceAppId: Guid; IndexName: Text): Text
    begin
        exit(Format(SourceAppId) + IndexName);
    end;

    procedure SetCompanyFilter(NewCompanyName: Text)
    begin
        SetCompanyName := NewCompanyName;

        // Clear the temporary table to make sure only indexes for the selected company is shown.
        Rec.DeleteAll();
    end;

    local procedure FindKeyFromDatabaseIndex(DatabaseIndex: Record "Database Index"; var KeyRec: Record "Key"): Boolean
    var
        IsSift: Boolean;
    begin
        KeyRec.SetRange(KeyRec.TableNo, DatabaseIndex.TableId);
        KeyRec.SetRange(KeyRec."Source App ID", DatabaseIndex."Source App ID");
        IsSift := DatabaseIndex."Index Type" = DatabaseIndex."Index Type"::SIFT;
        if KeyRec.FindSet() then
            repeat
                if GetKeyIndexName(KeyRec, IsSift) = DatabaseIndex."Index Name" then
                    exit(true);
            until KeyRec.Next() = 0;

        exit(false);
    end;

    local procedure GetKeyIndexName(KeyRec: Record "Key"; IsSift: Boolean): Text[128]
    var
        IndexManagement: Codeunit "Index Management";
    begin
        if KeyRec."Key name" <> '' then
            exit(KeyRec."Key name");

        exit(IndexManagement.GetKeyIndexName(KeyRec, IsSift));
    end;

    local procedure FormatDateTime(DateTimeValue: DateTime): Text
    begin
        if (DateTimeValue = 0DT) or (DateTimeValue = CreateDateTime(00000101D, 0T)) then
            exit(NoDateTimeValueLbl);

        exit(Format(DateTimeValue));
    end;

    local procedure EnableIndex(KeyRec: Record "Key"; CompanyName: Text[30])
    var
        IndexManagement: Codeunit "Index Management";
    begin
        IndexManagement.EnableKey(KeyRec, CompanyName);
    end;

    var
        EnabledSIFTIndexes: Dictionary of [Text, Boolean];
        SetCompanyName: Text;
        IndexStyleExpr: Text;
        VSIFTFields: Text;
        LastSeekText: Text;
        LastScanText: Text;
        LastLookupText: Text;
        LastUpdateText: Text;
        ReadWriteRatio: Decimal;
        MaintainVSIFT: Boolean;
        SIFTEditable: Boolean;
        ALKeyEnabled: Boolean;
        ALMaintainSIFT: Boolean;
        IndexEnabled: Boolean;
        IndexEnabledEditable: Boolean;
        NoDateTimeValueLbl: Label '-', Locked = true;
        TurnOffIndexWarningQst: Label 'Turning a non-AL defined index off cannot be undone. Please confirm.';
        TurnOnIndexQueueInfoMsg: Label 'The index has been enqueued to be turned on. It will be attempted during the subsequent maintenance window (overnight local time).';
        TurnOnIndexOptionsTxt: Label 'Turn on the index in the current company,Turn on the index in all companies';
        TurnOffIndexOptionsTxt: Label 'Turn off the index in the current company,Turn off the index in all companies';
        TurnOnIndexScopeLbl: Label 'You are turning on index %1. The index will be enqueued to be turned on in the subsequent maintenance window.', Comment = '%1 = index name';
        TurnOffIndexScopeLbl: Label 'You are turning off index %1.', Comment = '%1 = index name';
        TurnOnSIFTOptionsTxt: Label 'Turn on SIFT in the current company,Turn on SIFT in all companies';
        TurnOffSIFTOptionsTxt: Label 'Turn off SIFT in the current company,Turn off SIFT in all companies';
        TurnOnSIFTScopeLbl: Label 'You are turning on the SIFT index for key %1. The SIFT index will be enqueued to be turned on in the subsequent maintenance window.', Comment = '%1 = index name';
        TurnOffSIFTScopeLbl: Label 'You are turning off the SIFT index for key %1. Sums and FlowFields based on this key will be calculated from the base table.', Comment = '%1 = index name';
        UpdateIndexStatisticsQst: Label 'Updating statistics may temporarily affect database performance. Do you want to update statistics for index %1?', Comment = '%1 = index name';
        UpdateIndexStatisticsCompletedMsg: Label 'Database statistics for index %1 were updated.', Comment = '%1 = index name';
}
