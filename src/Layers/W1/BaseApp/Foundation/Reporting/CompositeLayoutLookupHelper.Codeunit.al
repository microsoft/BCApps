// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.Reporting;

using System.Environment.Configuration;
using System.Reflection;

/// <summary>
/// Helper for looking up Composite Layout header/footer and theme parts and translating between the user-facing layout name and the platform composite reference format <c>&lt;AppId&gt;::&lt;LayoutName&gt;</c> used in Tenant Report Layout Selection and Tenant Report Layout Cfg.
/// </summary>
codeunit 9665 "Composite Layout Lookup Helper"
{
    Access = Internal;
    Permissions = tabledata "Tenant Report Layout Cfg" = RIMD,
                  tabledata "Tenant Report Layout Selection" = RIMD,
                  tabledata "Tenant Report Layout" = R;

    /// <summary>
    /// Chooses inheritance, an explicit None, or a shared part of the given subtype. Non-approved
    /// parts (Draft, Pending Approval, Retired) are shown so they can be reviewed, but only an approved part may be
    /// picked: selecting a non-approved part raises an error and nothing is returned. On a successful pick the part's
    /// composite reference is encoded and returned via <paramref name="Composite"/>.
    /// </summary>
    /// <param name="Subtype">The subtype to filter the lookup to.</param>
    /// <param name="Composite">The empty inheritance value, None sentinel, or encoded part reference on success.</param>
    /// <returns>True when a choice was made; false when the user cancelled.</returns>
    procedure LookupCompositePart(Subtype: Enum "Report Layout Subtype"; var Composite: Text): Boolean
    begin
        exit(this.LookupCompositePart(0, Subtype, Composite));
    end;

    /// <summary>
    /// Chooses inheritance, an explicit opt-out, or an approved shared or report-local part.
    /// </summary>
    internal procedure LookupCompositePart(ReportID: Integer; Subtype: Enum "Report Layout Subtype"; var Composite: Text): Boolean
    begin
        exit(this.LookupCompositePart(ReportID, CompanyName(), Subtype, Composite));
    end;

    internal procedure LookupCompositePart(ReportID: Integer; AssignmentCompany: Text; Subtype: Enum "Report Layout Subtype"; var Composite: Text): Boolean
    var
        Choice: Integer;
    begin
        Choice := StrMenu(PartChoicesTxt, 3);
        case Choice of
            1:
                Composite := '';
            2:
                Composite := '::none';
            3:
                exit(this.LookupPartReference(ReportID, AssignmentCompany, Subtype, Composite));
            else
                exit(false);
        end;
        exit(true);
    end;

    local procedure LookupPartReference(ReportID: Integer; AssignmentCompany: Text; Subtype: Enum "Report Layout Subtype"; var Composite: Text): Boolean
    var
        ReportLayoutList: Record "Report Layout List";
        ReportThemeHeaderFooter: Page "Report Theme and Header/Footer";
    begin
        ReportThemeHeaderFooter.SetLookupScope(ReportID, AssignmentCompany, Subtype);
        ReportThemeHeaderFooter.LookupMode(true);
        if ReportThemeHeaderFooter.RunModal() <> Action::LookupOK then
            exit(false);

        ReportThemeHeaderFooter.GetRecord(ReportLayoutList);
        if not this.IsPartInScope(ReportLayoutList, ReportID, AssignmentCompany, Subtype) then
            Error(PartOutOfScopeErr, ReportLayoutList.Name);

        // Draft and other non-approved parts are visible in the lookup so they can be reviewed, but only approved
        // parts may actually be assigned.
        if ReportLayoutList."Layout Status" <> ReportLayoutList."Layout Status"::Approved then
            Error(PartNotApprovedErr, ReportLayoutList.Name);

        Composite := this.EncodeCompositeName(ReportLayoutList."Application ID", ReportLayoutList.Name);
        exit(true);
    end;

    /// <summary>
    /// Filters parts to the shared registry and, for report-specific assignments, the exact report.
    /// </summary>
    internal procedure SetPartLookupScope(var ReportLayoutList: Record "Report Layout List"; ReportID: Integer; AssignmentCompany: Text; Subtype: Enum "Report Layout Subtype")
    var
        PreviousFilterGroup: Integer;
        UserView: Text;
    begin
        PreviousFilterGroup := ReportLayoutList.FilterGroup();
        ReportLayoutList.FilterGroup(2);
        if ReportID = 0 then
            ReportLayoutList.SetRange("Report ID", this.GetTenantReportDefaultsReportID())
        else
            ReportLayoutList.SetFilter("Report ID", '%1|%2', this.GetTenantReportDefaultsReportID(), ReportID);
        ReportLayoutList.SetRange("Layout Subtype", Subtype);
        ReportLayoutList.SetRange("Layout Format", ReportLayoutList."Layout Format"::Word);
        ReportLayoutList.FilterGroup(0);
        UserView := ReportLayoutList.GetView(false);
        ReportLayoutList.SetView('');
        ReportLayoutList.MarkedOnly(false);
        ReportLayoutList.ClearMarks();
        if ReportLayoutList.FindSet() then
            repeat
                ReportLayoutList.Mark(this.IsPartInScope(ReportLayoutList, ReportID, AssignmentCompany, Subtype));
            until ReportLayoutList.Next() = 0;
        ReportLayoutList.SetView(UserView);
        ReportLayoutList.MarkedOnly(true);
        ReportLayoutList.FilterGroup(PreviousFilterGroup);
    end;

    /// <summary>
    /// Checks the selected part against the assignment's report, subtype and company rather than the editing company.
    /// </summary>
    internal procedure IsPartInScope(Part: Record "Report Layout List"; ReportID: Integer; AssignmentCompany: Text; Subtype: Enum "Report Layout Subtype"): Boolean
    var
        TenantLayout: Record "Tenant Report Layout";
    begin
        if not (Part."Report ID" in [this.GetTenantReportDefaultsReportID(), ReportID]) or
           ((ReportID = 0) and (Part."Report ID" <> this.GetTenantReportDefaultsReportID())) or
           (Part."Layout Subtype" <> Subtype) or
           (Part."Layout Format" <> Part."Layout Format"::Word)
        then
            exit(false);
        if not Part."User Defined" then
            exit(true);

        TenantLayout.SetRange("Report ID", Part."Report ID");
        TenantLayout.SetRange(Name, Part.Name);
        TenantLayout.SetRange("App ID", Part."Runtime Package ID");
        TenantLayout.SetFilter("Company Name", '=%1|%2', AssignmentCompany, '');
        exit(not TenantLayout.IsEmpty());
    end;

    /// <summary>
    /// Finds a real part using its report scope and exact owning application, including tenant-owned parts.
    /// </summary>
    internal procedure FindPartReference(ReportID: Integer; Composite: Text; Subtype: Enum "Report Layout Subtype"; var ReportLayoutList: Record "Report Layout List"): Boolean
    begin
        exit(this.FindPartReference(ReportID, CompanyName(), Composite, Subtype, ReportLayoutList));
    end;

    internal procedure FindPartReference(ReportID: Integer; AssignmentCompany: Text; Composite: Text; Subtype: Enum "Report Layout Subtype"; var ReportLayoutList: Record "Report Layout List"): Boolean
    var
        TenantLayout: Record "Tenant Report Layout";
    begin
        if Composite in ['', '::none'] then
            exit(false);
        ReportLayoutList.Reset();
        if IsNullGuid(this.DecodeAppId(Composite)) then begin
            if ReportID = 0 then
                TenantLayout.SetRange("Report ID", this.GetTenantReportDefaultsReportID())
            else
                TenantLayout.SetFilter("Report ID", '%1|%2', this.GetTenantReportDefaultsReportID(), ReportID);
            TenantLayout.SetRange(Name, CopyStr(this.DecodeLayoutName(Composite), 1, MaxStrLen(TenantLayout.Name)));
            TenantLayout.SetRange("Layout Subtype", Subtype);
            TenantLayout.SetRange("Layout Format", TenantLayout."Layout Format"::Word);
            TenantLayout.SetFilter("Company Name", '=%1|%2', AssignmentCompany, '');
            if not TenantLayout.FindSet() then
                exit(false);

            // Report Layout List exposes only the session company's tenant layouts.
            ReportLayoutList.Init();
            ReportLayoutList."Report ID" := TenantLayout."Report ID";
            ReportLayoutList.Name := TenantLayout.Name;
            Clear(ReportLayoutList."Application ID");
            ReportLayoutList."Runtime Package ID" := TenantLayout."App ID";
            ReportLayoutList."User Defined" := true;
            ReportLayoutList."Layout Format" := TenantLayout."Layout Format";
            ReportLayoutList."Layout Subtype" := TenantLayout."Layout Subtype";
            ReportLayoutList."Layout Status" := TenantLayout."Layout Status";
            ReportLayoutList.IsObsolete := TenantLayout.IsObsolete;
            exit(TenantLayout.Next() = 0);
        end;

        if ReportID = 0 then
            ReportLayoutList.SetRange("Report ID", this.GetTenantReportDefaultsReportID())
        else
            ReportLayoutList.SetFilter("Report ID", '%1|%2', this.GetTenantReportDefaultsReportID(), ReportID);
        ReportLayoutList.SetRange(Name, CopyStr(this.DecodeLayoutName(Composite), 1, MaxStrLen(ReportLayoutList.Name)));
        ReportLayoutList.SetRange("Application ID", this.DecodeAppId(Composite));
        ReportLayoutList.SetRange("Layout Subtype", Subtype);
        ReportLayoutList.SetRange("Layout Format", ReportLayoutList."Layout Format"::Word);
        if not ReportLayoutList.FindFirst() then
            exit(false);
        exit(this.IsPartInScope(ReportLayoutList, ReportID, AssignmentCompany, Subtype));
    end;

    /// <summary>
    /// Returns the plain layout name embedded in a composite reference. Returns the input unchanged when no <c>::</c> separator is present so legacy or hand-edited values still display sensibly.
    /// </summary>
    procedure DecodeLayoutName(CompositeName: Text): Text
    var
        SeparatorPos: Integer;
    begin
        if CompositeName = '::none' then
            exit(NoneTxt);
        SeparatorPos := StrPos(CompositeName, '::');
        if SeparatorPos = 0 then
            exit(CompositeName);
        exit(CopyStr(CompositeName, SeparatorPos + 2));
    end;

    /// <summary>
    /// Displays inheritance distinctly from an explicit None or a named part.
    /// </summary>
    internal procedure PartAssignmentDisplay(Composite: Text): Text
    begin
        if Composite = '' then
            exit(InheritTxt);
        exit(this.DecodeLayoutName(Composite));
    end;

    /// <summary>
    /// Returns the application ID embedded in a composite reference (the <c>&lt;guid&gt;</c> before the <c>::</c>
    /// separator). Returns an empty GUID for a tenant-owned or legacy unqualified reference.
    /// </summary>
    internal procedure DecodeAppId(CompositeName: Text) AppId: Guid
    var
        SeparatorPos: Integer;
        GuidPart: Text;
    begin
        SeparatorPos := StrPos(CompositeName, '::');
        if SeparatorPos <= 1 then
            exit;
        GuidPart := CopyStr(CompositeName, 1, SeparatorPos - 1);
        // EncodeCompositeName writes the GUID in the dashed, braceless form; accept the braced form too in case a
        // value was hand-edited. On failure AppId stays the empty GUID.
        if Evaluate(AppId, GuidPart) then
            exit;
        if Evaluate(AppId, '{' + GuidPart + '}') then
            exit;
        Clear(AppId);
    end;

    /// <summary>
    /// Counts how many configuration and selection entries currently assign the given part (matched by its composite
    /// reference in the Header Part Name column for header/footer parts, or the Theme Part Name column for theme parts).
    /// </summary>
    /// <param name="PartLayout">The theme or header/footer part.</param>
    /// <returns>The number of configuration and selection rows that reference the part.</returns>
    procedure CountPartAssignments(PartLayout: Record "Report Layout List"): Integer
    begin
        exit(this.ProcessPartAssignments(PartLayout, false));
    end;

    /// <summary>
    /// Clears configuration and selection references to the exact part before it is deleted.
    /// </summary>
    procedure ClearPartAssignments(PartLayout: Record "Report Layout List"): Integer
    begin
        exit(this.ProcessPartAssignments(PartLayout, true));
    end;

    local procedure ProcessPartAssignments(PartLayout: Record "Report Layout List"; ClearReferences: Boolean): Integer
    var
        Cfg: Record "Tenant Report Layout Cfg";
        Selection: Record "Tenant Report Layout Selection";
        Composite: Text;
        AssignmentCount: Integer;
    begin
        Composite := this.EncodeCompositeName(PartLayout."Application ID", PartLayout.Name);
        if PartLayout."Report ID" <> this.GetTenantReportDefaultsReportID() then begin
            Cfg.SetRange("Report ID", PartLayout."Report ID");
            Selection.SetRange("Report ID", PartLayout."Report ID");
        end;
        case PartLayout."Layout Subtype" of
            PartLayout."Layout Subtype"::HeaderFooter:
                begin
                    Cfg.SetRange("Header Part Name", CopyStr(Composite, 1, MaxStrLen(Cfg."Header Part Name")));
                    Selection.SetRange("Header Part Name", CopyStr(Composite, 1, MaxStrLen(Selection."Header Part Name")));
                end;
            PartLayout."Layout Subtype"::Theme:
                begin
                    Cfg.SetRange("Theme Part Name", CopyStr(Composite, 1, MaxStrLen(Cfg."Theme Part Name")));
                    Selection.SetRange("Theme Part Name", CopyStr(Composite, 1, MaxStrLen(Selection."Theme Part Name")));
                end;
            else
                exit(0);
        end;
        if Cfg.FindSet(ClearReferences) then
            repeat
                if this.ReferenceTargetsPart(Cfg."Report ID", Cfg."Report ID" <> 0, PartLayout) then begin
                    AssignmentCount += 1;
                    if ClearReferences then begin
                        if PartLayout."Layout Subtype" = PartLayout."Layout Subtype"::HeaderFooter then
                            Cfg."Header Part Name" := ''
                        else
                            Cfg."Theme Part Name" := '';
                        Cfg.Modify();
                    end;
                end;
            until Cfg.Next() = 0;
        if Selection.FindSet(ClearReferences) then
            repeat
                if this.ReferenceTargetsPart(Selection."Report ID", true, PartLayout) then begin
                    AssignmentCount += 1;
                    if ClearReferences then begin
                        if PartLayout."Layout Subtype" = PartLayout."Layout Subtype"::HeaderFooter then
                            Selection."Header Part Name" := ''
                        else
                            Selection."Theme Part Name" := '';
                        Selection.Modify();
                    end;
                end;
            until Selection.Next() = 0;
        exit(AssignmentCount);
    end;

    local procedure ReferenceTargetsPart(ReportID: Integer; AllowLocal: Boolean; PartLayout: Record "Report Layout List"): Boolean
    var
        LocalPart: Record "Report Layout List";
    begin
        if PartLayout."Report ID" <> this.GetTenantReportDefaultsReportID() then
            exit(AllowLocal and (ReportID = PartLayout."Report ID"));
        if not AllowLocal then
            exit(true);
        if (ReportID = 0) or (ReportID = this.GetTenantReportDefaultsReportID()) then
            exit(true);
        if LocalPart.Get(ReportID, PartLayout.Name, PartLayout."Application ID") then
            exit(LocalPart."Layout Subtype" <> PartLayout."Layout Subtype");
        exit(true);
    end;

    /// <summary>
    /// Builds the canonical composite part reference (&lt;guid&gt;::&lt;layoutname&gt;) used to store and match header/footer and theme parts.
    /// </summary>
    /// <param name="AppId">The application ID of the layout part.</param>
    /// <param name="LayoutName">The name of the layout part.</param>
    /// <returns>The encoded composite reference.</returns>
    internal procedure EncodeCompositeName(AppId: Guid; LayoutName: Text): Text
    begin
        if LayoutName in ['', '::none'] then
            exit(LayoutName);
        // Mirrors CompositeLayoutPartName.Encode on the platform side: <guid>::<layoutname>, where the guid is the
        // canonical dashed form lowercased (the platform writes it lowercase via Guid.ToString("D")). Format(_, 0, 4)
        // on a Guid produces the dashed form in AL but uppercase, so lowercase it to match exactly.
        exit(LowerCase(Format(AppId, 0, 4)) + '::' + LayoutName);
    end;

    /// <summary>
    /// Returns the encoded key of a layout using its exact declaring application identity.
    /// </summary>
    /// <returns>The encoded layout key.</returns>
    procedure CompositeLayoutKey(LayoutRec: Record "Report Layout List"): Text
    begin
        exit(this.EncodeCompositeName(LayoutRec."Application ID", LayoutRec.Name));
    end;

    procedure IsBodyLayout(ReportID: Integer; LayoutName: Text): Boolean
    var
        ReportLayoutList: Record "Report Layout List";
        PlainWanted: Text;
    begin
        if LayoutName in ['', '::none'] then
            exit(false);
        PlainWanted := this.DecodeLayoutName(LayoutName);

        ReportLayoutList.SetRange("Report ID", ReportID);
        ReportLayoutList.SetRange("Layout Format", ReportLayoutList."Layout Format"::Word);
        ReportLayoutList.SetRange("Layout Subtype", ReportLayoutList."Layout Subtype"::Body);
        ReportLayoutList.SetRange(Name, CopyStr(PlainWanted, 1, MaxStrLen(ReportLayoutList.Name)));
        ReportLayoutList.SetRange("Application ID", this.DecodeAppId(LayoutName));

        exit(not ReportLayoutList.IsEmpty());
    end;

    internal procedure GetTenantReportDefaultsReportID(): Integer
    begin
        exit(2000000001); // The platform's virtual "Tenant Report Defaults" report.
    end;

    /// <summary>
    /// Resolves the header/footer and theme parts that effectively apply to a report layout and reports both the part
    /// name and where it resolved from using the same platform resolver as rendering.
    /// </summary>
    /// <param name="ReportID">The report.</param>
    /// <param name="LayoutName">The body layout name.</param>
    /// <param name="HeaderDisplay">Out: the resolved header/footer name, or 'None' when nothing applies.</param>
    /// <param name="HeaderSource">Out: where the header/footer resolved from, or blank when 'None'.</param>
    /// <param name="ThemeDisplay">Out: the resolved theme name, or 'None' when nothing applies.</param>
    /// <param name="ThemeSource">Out: where the theme resolved from, or blank when 'None'.</param>
    procedure GetResolvedPartDisplays(ReportID: Integer; LayoutName: Text; var HeaderDisplay: Text; var HeaderSource: Text; var ThemeDisplay: Text; var ThemeSource: Text)
    var
        HeaderPart: Text;
        ThemePart: Text;
        ResolvedHeaderSource: Enum "Composite Part Source";
        ResolvedThemeSource: Enum "Composite Part Source";
    begin
        ClearLastError();
        if not this.TryResolveParts(ReportID, LayoutName, HeaderPart, ThemePart, ResolvedHeaderSource, ResolvedThemeSource) then begin
            HeaderDisplay := StrSubstNo(ResolutionFailedErr, GetLastErrorText());
            ThemeDisplay := HeaderDisplay;
            Clear(HeaderSource);
            Clear(ThemeSource);
            exit;
        end;
        HeaderDisplay := this.ResolvedPartDisplay(HeaderPart);
        ThemeDisplay := this.ResolvedPartDisplay(ThemePart);
        HeaderSource := this.PartSourceDisplay(ResolvedHeaderSource);
        ThemeSource := this.PartSourceDisplay(ResolvedThemeSource);
    end;

    /// <summary>
    /// Returns effective selection or layout-level parts from the platform resolver.
    /// Other sources remain unresolved in this compatibility view; callers showing effective values should use GetResolvedPartDisplays.
    /// </summary>
    /// <param name="ReportID">The report.</param>
    /// <param name="LayoutName">The body layout name.</param>
    /// <param name="HeaderDisplay">Out: the resolved header/footer name, or 'None' when not assigned at the layout level.</param>
    /// <param name="HeaderSource">Out: where the header/footer resolved from, or blank when not assigned.</param>
    /// <param name="ThemeDisplay">Out: the resolved theme name, or 'None' when not assigned at the layout level.</param>
    /// <param name="ThemeSource">Out: where the theme resolved from, or blank when not assigned.</param>
    /// <param name="HeaderResolved">Out: true when the header/footer was assigned at the layout level.</param>
    /// <param name="ThemeResolved">Out: true when the theme was assigned at the layout level.</param>
    internal procedure GetLayoutLevelPartDisplays(ReportID: Integer; LayoutName: Text; var HeaderDisplay: Text; var HeaderSource: Text; var ThemeDisplay: Text; var ThemeSource: Text; var HeaderResolved: Boolean; var ThemeResolved: Boolean)
    var
        HeaderPart: Text;
        ThemePart: Text;
        ResolvedHeaderSource: Enum "Composite Part Source";
        ResolvedThemeSource: Enum "Composite Part Source";
    begin
        ClearLastError();
        if not this.TryResolveParts(ReportID, LayoutName, HeaderPart, ThemePart, ResolvedHeaderSource, ResolvedThemeSource) then begin
            HeaderDisplay := StrSubstNo(ResolutionFailedErr, GetLastErrorText());
            ThemeDisplay := HeaderDisplay;
            Clear(HeaderSource);
            Clear(ThemeSource);
            HeaderResolved := true;
            ThemeResolved := true;
            exit;
        end;
        HeaderResolved := ResolvedHeaderSource in [ResolvedHeaderSource::Selection, ResolvedHeaderSource::LayoutCompany, ResolvedHeaderSource::Layout, ResolvedHeaderSource::LayoutAL];
        ThemeResolved := ResolvedThemeSource in [ResolvedThemeSource::Selection, ResolvedThemeSource::LayoutCompany, ResolvedThemeSource::Layout, ResolvedThemeSource::LayoutAL];
        HeaderDisplay := NoneTxt;
        ThemeDisplay := NoneTxt;
        HeaderSource := '';
        ThemeSource := '';
        if HeaderResolved then begin
            HeaderDisplay := this.ResolvedPartDisplay(HeaderPart);
            HeaderSource := this.PartSourceDisplay(ResolvedHeaderSource);
        end;
        if ThemeResolved then begin
            ThemeDisplay := this.ResolvedPartDisplay(ThemePart);
            ThemeSource := this.PartSourceDisplay(ResolvedThemeSource);
        end;
    end;

    [TryFunction]
    local procedure TryResolveParts(ReportID: Integer; LayoutName: Text; var HeaderPart: Text; var ThemePart: Text; var HeaderSource: Enum "Composite Part Source"; var ThemeSource: Enum "Composite Part Source")
    var
        ReportLayoutParts: Codeunit "Report Layout Parts";
    begin
        ReportLayoutParts.Resolve(ReportID, LayoutName, HeaderPart, ThemePart, HeaderSource, ThemeSource);
    end;

    /// <summary>
    /// Resolves parts for the effective selected or default body layout of a report.
    /// </summary>
    /// <param name="ReportID">The report.</param>
    /// <param name="HeaderDisplay">Out: the resolved header/footer name, or 'None' when nothing applies.</param>
    /// <param name="HeaderSource">Out: where the header/footer resolved from, or blank when 'None'.</param>
    /// <param name="ThemeDisplay">Out: the resolved theme name, or 'None' when nothing applies.</param>
    /// <param name="ThemeSource">Out: where the theme resolved from, or blank when 'None'.</param>
    internal procedure GetReportLevelPartDisplays(ReportID: Integer; var HeaderDisplay: Text; var HeaderSource: Text; var ThemeDisplay: Text; var ThemeSource: Text)
    begin
        this.GetResolvedPartDisplays(ReportID, '', HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource);
    end;

    local procedure ResolvedPartDisplay(Part: Text): Text
    begin
        if Part = '' then
            exit(NoneTxt);
        exit(this.DecodeLayoutName(Part));
    end;

    /// <summary>
    /// Returns the localized source of a platform-resolved composite part.
    /// </summary>
    internal procedure PartSourceDisplay(Source: Enum "Composite Part Source"): Text
    begin
        case Source of
            Source::Selection:
                exit(SelectionTxt);
            Source::LayoutCompany:
                exit(LayoutCompanyTxt);
            Source::Layout:
                exit(ThisLayoutTxt);
            Source::ReportCompany:
                exit(ReportCompanyTxt);
            Source::Report:
                exit(ReportDefaultTxt);
            Source::Company:
                exit(CompanyTxt);
            Source::Global:
                exit(GlobalTxt);
            Source::LayoutAL:
                exit(LayoutALTxt);
            Source::ReportAL:
                exit(ReportALTxt);
            Source::ExtensionAL:
                exit(ExtensionALTxt);
        end;
        exit('');
    end;

    /// <summary>
    /// Returns the company-default assignments, displaying Inherit when no company assignment is configured.
    /// </summary>
    procedure GetCompanyDefaultDisplays(var HeaderDisplay: Text; var ThemeDisplay: Text)
    var
        Cfg: Record "Tenant Report Layout Cfg";
    begin
        HeaderDisplay := InheritTxt;
        ThemeDisplay := InheritTxt;
        if Cfg.Get(0, '', CopyStr(CompanyName(), 1, MaxStrLen(Cfg."Company Name"))) then begin
            HeaderDisplay := this.PartAssignmentDisplay(Cfg."Header Part Name");
            ThemeDisplay := this.PartAssignmentDisplay(Cfg."Theme Part Name");
        end;
    end;

    /// <summary>
    /// Prompts for inheritance, None, or a shared part and stores this company's assignment.
    /// </summary>
    procedure AssignCompanyDefaultPart(Subtype: Enum "Report Layout Subtype"; var Display: Text): Boolean
    var
        Cfg: Record "Tenant Report Layout Cfg";
        Composite: Text;
    begin
        if not this.LookupCompositePart(Subtype, Composite) then
            exit(false);

        if Composite = '' then begin
            this.ClearCompanyDefaultPart(Subtype);
            Display := InheritTxt;
            exit(true);
        end;
        this.GetOrCreateCompanyCfg(Cfg);
        if Subtype = Enum::"Report Layout Subtype"::HeaderFooter then
            Cfg."Header Part Name" := CopyStr(Composite, 1, MaxStrLen(Cfg."Header Part Name"))
        else
            Cfg."Theme Part Name" := CopyStr(Composite, 1, MaxStrLen(Cfg."Theme Part Name"));
        Cfg.Modify(true);

        Display := this.PartAssignmentDisplay(Composite);
        exit(true);
    end;

    /// <summary>
    /// Clears this company's default part of the given subtype, removing the configuration row when both parts are empty.
    /// </summary>
    procedure ClearCompanyDefaultPart(Subtype: Enum "Report Layout Subtype")
    var
        Cfg: Record "Tenant Report Layout Cfg";
    begin
        if not Cfg.Get(0, '', CopyStr(CompanyName(), 1, MaxStrLen(Cfg."Company Name"))) then
            exit;

        if Subtype = Enum::"Report Layout Subtype"::HeaderFooter then
            Cfg."Header Part Name" := ''
        else
            Cfg."Theme Part Name" := '';

        if (Cfg."Header Part Name" = '') and (Cfg."Theme Part Name" = '') then
            Cfg.Delete(true)
        else
            Cfg.Modify(true);
    end;

    local procedure GetOrCreateCompanyCfg(var Cfg: Record "Tenant Report Layout Cfg")
    begin
        if Cfg.Get(0, '', CopyStr(CompanyName(), 1, MaxStrLen(Cfg."Company Name"))) then
            exit;

        Cfg.Init();
        Cfg."Report ID" := 0;
        Cfg."Layout Name" := '';
        Cfg."Company Name" := CopyStr(CompanyName(), 1, MaxStrLen(Cfg."Company Name"));
        Cfg.Insert(true);
    end;

    var
        PartNotApprovedErr: Label 'The part %1 is not approved. Only approved themes and header/footer parts can be assigned. Approve it in Report themes and header-footer setup first.', Comment = '%1 = part name';
        PartOutOfScopeErr: Label 'The part %1 is not available for this report, company and part type.', Comment = '%1 = part name';
        ResolutionFailedErr: Label 'Unable to resolve layout parts: %1', Comment = '%1 = platform resolution error';
        PartChoicesTxt: Label 'Inherit,None,Select part', Comment = 'Comma-separated choices: inherit a less specific default, explicitly use no part, or select a layout part.';
        NoneTxt: Label 'None';
        InheritTxt: Label 'Inherit';
        SelectionTxt: Label 'Selection';
        LayoutCompanyTxt: Label 'This layout (company)';
        ReportCompanyTxt: Label 'Report default (company)';
        LayoutALTxt: Label 'Layout (AL)';
        ReportALTxt: Label 'Report (AL)';
        ExtensionALTxt: Label 'Report extension (AL)';
        ThisLayoutTxt: Label 'This layout';
        ReportDefaultTxt: Label 'Report default';
        CompanyTxt: Label 'Company';
        GlobalTxt: Label 'Global default';
}
