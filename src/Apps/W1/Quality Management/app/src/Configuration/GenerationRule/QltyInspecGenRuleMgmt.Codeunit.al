// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.QualityManagement.Configuration.GenerationRule;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Item.Attribute;
using Microsoft.Manufacturing.Document;
using Microsoft.QualityManagement.Configuration.SourceConfiguration;
using Microsoft.QualityManagement.Document;
using Microsoft.QualityManagement.Utilities;

/// <summary>
/// Methods to assist with quality inspection generation rule management.
/// </summary>
codeunit 20405 "Qlty. Inspec. Gen. Rule Mgmt."
{
    Permissions =
        tabledata "Qlty. Inspection Gen. Rule" = ri,
        tabledata "Qlty. Inspect. Source Config." = r;

    var
        QltyConfigurationHelpers: Codeunit "Qlty. Configuration Helpers";
        QltyTraversal: Codeunit "Qlty. Traversal";
        UnexpectedAndNoDetailsErr: Label 'Something unexpected went wrong trying to find a matching quality inspection generation rule. Please review your Quality Inspection source table configuration.';
        CouldNotFindGenerationRuleErr: Label 'Could not find any compatible inspection generation rules for the template %1. Navigate to Quality Inspection Generation Rules and create a generation rule for the template %1', Comment = '%1=the template';
        CouldNotFindSourceErr: Label 'There are generation rules for the template %1, however there is no source configuration that describes how to connect control fields. Navigate to Quality Inspection Source Configuration list and create a source configuration for table(s) %2', Comment = '%1=the template, %2=the table';
        MissingTableErr: Label 'There are generation rules for the template %1, however the table is missing. Navigate to Quality Inspection Generation Rules page and ensure that table is populated for %2 rule.', Comment = '%1=the template, %2=the description';
        UnexpectedUnableWithADetailErr: Label 'Cannot find an inspection to create that will work with [%1]. Please review your Quality Inspection Source table configurations and your Quality Inspection Generation Rules.', Comment = '%1=the id/name';
        NoGenRuleErr: Label 'Cannot find an inspection to create that will work with [%1]. Please review your Quality Inspection Source table configurations and your Quality Inspection Generation Rules.', Comment = '%1=the id/name';
        NoCompatibleGenRuleQst: Label 'Could not find any compatible inspection generation rules for the template %1. Do you want to open the Quality Inspection Generation Rules page to create one?', Comment = '%1=the template code';

    /// <summary>
    /// Sets the filter on the target configuration to sources that could match the supplied template.
    /// Use this to restrict which possible sources exist based on the input record.
    /// </summary>
    /// <param name="TemplateCode">The template code used to find compatible generation rules.</param>
    /// <param name="QltyInspectSourceConfig">The source configuration record on which the applicable source table filter is set.</param>
    internal procedure SetFilterToApplicableTemplates(TemplateCode: Code[20]; var QltyInspectSourceConfig: Record "Qlty. Inspect. Source Config.")
    var
        TempSearchQltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule" temporary;
        TempAvailableQltyInspectSourceConfig: Record "Qlty. Inspect. Source Config." temporary;
        Filter: Text;
        KnownTableIds: List of [Integer];
        CanLoopDoTargets: Boolean;
        CanCreateInspectionDirectly: Boolean;
        TablesToConfigure: Text;
    begin
        if not FindAllCompatibleGenerationRules(TemplateCode, TempSearchQltyInspectionGenRule) then
            Error(CouldNotFindGenerationRuleErr, TemplateCode);

        TempSearchQltyInspectionGenRule.Reset();
        if TempSearchQltyInspectionGenRule.FindSet() then begin
            Filter := '0';
            repeat
                TempAvailableQltyInspectSourceConfig.Reset();
                TempAvailableQltyInspectSourceConfig.DeleteAll(false);

                CanLoopDoTargets := QltyTraversal.FindPossibleTargetsBasedOnConfigRecursive(TempSearchQltyInspectionGenRule."Source Table No.", TempAvailableQltyInspectSourceConfig);
                if not CanLoopDoTargets then begin
                    if StrLen(TablesToConfigure) > 0 then
                        TablesToConfigure += ', ' + Format(TempSearchQltyInspectionGenRule."Source Table No.")
                    else
                        TablesToConfigure := Format(TempSearchQltyInspectionGenRule."Source Table No.");
                end else begin
                    TempAvailableQltyInspectSourceConfig.Reset();
                    if TempAvailableQltyInspectSourceConfig.FindSet() then
                        repeat
                            if not KnownTableIds.Contains(TempAvailableQltyInspectSourceConfig."From Table No.") then begin
                                KnownTableIds.Add(TempAvailableQltyInspectSourceConfig."From Table No.");
                                Filter += '|';
                                Filter += Format(TempAvailableQltyInspectSourceConfig."From Table No.");
                                CanCreateInspectionDirectly := true;
                            end;
                        until TempAvailableQltyInspectSourceConfig.Next() = 0;
                end;
            until TempSearchQltyInspectionGenRule.Next() = 0;
            QltyInspectSourceConfig.SetFilter("From Table No.", Filter);
        end;
        if not CanCreateInspectionDirectly then
            if TablesToConfigure = '0' then
                Error(MissingTableErr, TemplateCode, TemplateCode)
            else
                Error(CouldNotFindSourceErr, TemplateCode, TablesToConfigure);
    end;

    /// <summary>
    /// Builds a filter containing every source and target table used by source configurations.
    /// Use this to restrict which possible sources exist based on the input record.
    /// </summary>
    /// <returns>A table number filter that includes the configured source and non-inspection target tables.</returns>
    internal procedure GetFilterForAvailableConfigurations() Filter: Text
    var
        AvailableQltyInspectSourceConfig: Record "Qlty. Inspect. Source Config.";
        KnownTableIds: List of [Integer];
    begin
        Filter := '0';
        AvailableQltyInspectSourceConfig.SetLoadFields("From Table No.", "To Table No.");
        if AvailableQltyInspectSourceConfig.FindSet() then
            repeat
                if not KnownTableIds.Contains(AvailableQltyInspectSourceConfig."From Table No.") then begin
                    KnownTableIds.Add(AvailableQltyInspectSourceConfig."From Table No.");
                    Filter += '|';
                    Filter += Format(AvailableQltyInspectSourceConfig."From Table No.");
                end;
                if not KnownTableIds.Contains(AvailableQltyInspectSourceConfig."To Table No.") and
                  (AvailableQltyInspectSourceConfig."To Table No." <> Database::"Qlty. Inspection Header") then begin
                    KnownTableIds.Add(AvailableQltyInspectSourceConfig."To Table No.");
                    Filter += '|';
                    Filter += Format(AvailableQltyInspectSourceConfig."To Table No.");
                end;
            until AvailableQltyInspectSourceConfig.Next() = 0;
    end;

    internal procedure InsertItemCategoryGenerationRule(EntryNo: Integer; SortOrder: Integer; Intent: Enum "Qlty. Gen. Rule Intent"; TemplateCode: Code[20]; SourceTableNo: Integer; ConditionFilter: Text[400]; Description: Text[100]; ActivationTrigger: Enum "Qlty. Gen. Rule Act. Trigger"; ItemCategoryCode: Code[20])
    var
        Item: Record Item;
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        ItemFilter: Text[2048];
    begin
        if QltyInspectionGenRule.Get(EntryNo) then
            exit;

        Item.SetRange("Item Category Code", ItemCategoryCode);
        ItemFilter := CopyStr(Item.GetView(false), 1, MaxStrLen(ItemFilter));

        QltyInspectionGenRule.Validate("Entry No.", EntryNo);
        QltyInspectionGenRule.Validate("Sort Order", SortOrder);
        QltyInspectionGenRule.Validate(Intent, Intent);
        QltyInspectionGenRule.Validate("Template Code", TemplateCode);
        QltyInspectionGenRule.Validate("Source Table No.", SourceTableNo);

        if ConditionFilter <> '' then
            QltyInspectionGenRule.Validate("Condition Filter", ConditionFilter);

        QltyInspectionGenRule.Validate("Item Filter", ItemFilter);

        if Description <> '' then
            QltyInspectionGenRule.Validate(Description, Description);

        QltyInspectionGenRule.Validate("Activation Trigger", ActivationTrigger);
        QltyInspectionGenRule.Insert(true);
    end;

    /// <summary>
    /// Finds first matching Generation Rule
    /// </summary>
    /// <param name="RaiseErrorIfNoRuleIsFound">specifies whether an error should be raised if no rule is found</param>
    /// <param name="TargetRecordRef">target recordref for rules search</param>
    /// <param name="OptionalItem">optional item to filter rules search</param>
    /// <param name="OptionalSpecificTemplate">Optional template to filter rules search</param>
    /// <param name="TempQltyInspectionGenRule">Returned Generation Rule</param>
    /// <returns>true if a matching Generation Rule was found</returns>
    procedure FindMatchingGenerationRule(RaiseErrorIfNoRuleIsFound: Boolean; var TargetRecordRef: RecordRef; var OptionalItem: Record Item; OptionalSpecificTemplate: Code[20]; var TempQltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule" temporary) Found: Boolean
    var
        RelatedProdOrderLine: Record "Prod. Order Line";
        DummyVariant: Variant;
    begin
        QltyTraversal.FindRelatedProdOrderLine(RelatedProdOrderLine, TargetRecordRef, DummyVariant, DummyVariant, DummyVariant);
        Found := FindMatchingGenerationRule(RaiseErrorIfNoRuleIsFound, TargetRecordRef, OptionalItem, OptionalSpecificTemplate, RelatedProdOrderLine, TempQltyInspectionGenRule);
    end;

    /// <summary>
    /// Finds first matching Generation Rule, using the related production order line when the source configuration leads to more
    /// than one production order line.
    /// </summary>
    /// <param name="RaiseErrorIfNoRuleIsFound">specifies whether an error should be raised if no rule is found</param>
    /// <param name="TargetRecordRef">target recordref for rules search</param>
    /// <param name="OptionalItem">optional item to filter rules search</param>
    /// <param name="OptionalSpecificTemplate">Optional template to filter rules search</param>
    /// <param name="RelatedProdOrderLine">The production order line to prefer, identified by its order and line number. A line number of zero means that no line is preferred.</param>
    /// <param name="TempQltyInspectionGenRule">Returned Generation Rule</param>
    /// <returns>true if a matching Generation Rule was found</returns>
    internal procedure FindMatchingGenerationRule(RaiseErrorIfNoRuleIsFound: Boolean; var TargetRecordRef: RecordRef; var OptionalItem: Record Item; OptionalSpecificTemplate: Code[20]; RelatedProdOrderLine: Record "Prod. Order Line"; var TempQltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule" temporary) Found: Boolean
    var
        TempAvailableQltyInspectSourceConfig: Record "Qlty. Inspect. Source Config." temporary;
        TempAlreadyConsideredsWhileSearchingQltyInspectSourceConfig: Record "Qlty. Inspect. Source Config." temporary;
    begin
        if not QltyTraversal.FindPossibleTargetsBasedOnConfigRecursive(TargetRecordRef.Number(), TempAvailableQltyInspectSourceConfig) then
            if RaiseErrorIfNoRuleIsFound then
                Error(UnexpectedUnableWithADetailErr, Format(TargetRecordRef.RecordId()));

        Found := FindFirstGenerationRuleAndRecordBasedOnRecursive(
            QltyConfigurationHelpers.GetArbitraryMaximumRecursion(),
                false,
                RaiseErrorIfNoRuleIsFound,
                TargetRecordRef,
                OptionalItem,
                TempAvailableQltyInspectSourceConfig,
                TempAlreadyConsideredsWhileSearchingQltyInspectSourceConfig,
                OptionalSpecificTemplate,
                RelatedProdOrderLine,
                TempQltyInspectionGenRule);
    end;

    /// <summary>
    /// Finds first matching Generation Rule, filtered by Generation Rule Activation Trigger
    /// </summary>
    /// <param name="RaiseErrorIfNoRuleIsFound">specifies whether an error should be raised if no rule is found</param>
    /// <param name="IsManualCreation">specifies whether to search for rules targeted at manual creation or automatic creation.</param>
    /// <param name="TargetRecordRef">target recordref for rules search</param>
    /// <param name="OptionalItem">optional item to filter rules search</param>
    /// <param name="OptionalSpecificTemplate">Optional template to filter rules search</param>
    /// <param name="TempQltyInspectionGenRule">Returned Generation Rule</param>
    /// <returns>true if a matching Generation Rule was found</returns>
    internal procedure FindMatchingGenerationRule(RaiseErrorIfNoRuleIsFound: Boolean; IsManualCreation: Boolean; var TargetRecordRef: RecordRef; var OptionalItem: Record Item; OptionalSpecificTemplate: Code[20]; var TempQltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule" temporary): Boolean
    var
        RelatedProdOrderLine: Record "Prod. Order Line";
        DummyVariant: Variant;
    begin
        QltyTraversal.FindRelatedProdOrderLine(RelatedProdOrderLine, TargetRecordRef, DummyVariant, DummyVariant, DummyVariant);
        exit(FindMatchingGenerationRule(RaiseErrorIfNoRuleIsFound, IsManualCreation, TargetRecordRef, OptionalItem, OptionalSpecificTemplate, RelatedProdOrderLine, TempQltyInspectionGenRule));
    end;

    /// <summary>
    /// Finds first matching Generation Rule, filtered by Generation Rule Activation Trigger, using the related production order
    /// line when the source configuration leads to more than one production order line.
    /// </summary>
    /// <param name="RaiseErrorIfNoRuleIsFound">specifies whether an error should be raised if no rule is found</param>
    /// <param name="IsManualCreation">specifies whether to search for rules targeted at manual creation or automatic creation.</param>
    /// <param name="TargetRecordRef">target recordref for rules search</param>
    /// <param name="OptionalItem">optional item to filter rules search</param>
    /// <param name="OptionalSpecificTemplate">Optional template to filter rules search</param>
    /// <param name="RelatedProdOrderLine">The production order line to prefer, identified by its order and line number. A line number of zero means that no line is preferred.</param>
    /// <param name="TempQltyInspectionGenRule">Returned Generation Rule</param>
    /// <returns>true if a matching Generation Rule was found</returns>
    internal procedure FindMatchingGenerationRule(RaiseErrorIfNoRuleIsFound: Boolean; IsManualCreation: Boolean; var TargetRecordRef: RecordRef; var OptionalItem: Record Item; OptionalSpecificTemplate: Code[20]; RelatedProdOrderLine: Record "Prod. Order Line"; var TempQltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule" temporary) Found: Boolean
    var
        TempAvailableQltyInspectSourceConfig: Record "Qlty. Inspect. Source Config." temporary;
        TempAlreadyConsideredsWhileSearchingQltyInspectSourceConfig: Record "Qlty. Inspect. Source Config." temporary;
    begin
        if not QltyTraversal.FindPossibleTargetsBasedOnConfigRecursive(TargetRecordRef.Number(), TempAvailableQltyInspectSourceConfig) then
            if RaiseErrorIfNoRuleIsFound then
                Error(NoGenRuleErr, Format(TargetRecordRef.RecordId()));

        Found := FindFirstGenerationRuleAndRecordBasedOnRecursive(
            QltyConfigurationHelpers.GetArbitraryMaximumRecursion(),
            true,
            IsManualCreation,
            TargetRecordRef,
            OptionalItem,
            TempAvailableQltyInspectSourceConfig,
            TempAlreadyConsideredsWhileSearchingQltyInspectSourceConfig,
            OptionalSpecificTemplate,
            RelatedProdOrderLine,
            TempQltyInspectionGenRule);
    end;

    /// <summary>
    /// Finds the first matching generation rule and record.
    /// Note that TempQltyInspectionGenRule can be used to supply optional input filters, however it will be replaced upon output.
    /// </summary>
    /// <param name="CurrentRecursionDepth">The remaining traversal depth before the search raises an error.</param>
    /// <param name="UseActivationFilter">Specifies whether rules are filtered by their activation trigger.</param>
    /// <param name="IsManualCreation">Specifies whether activation filtering selects rules available for manual creation.</param>
    /// <param name="TargetRecordRef">The current source record; updated to the record on which a rule is found.</param>
    /// <param name="OptionalItem">The optional item used to evaluate item and item attribute filters.</param>
    /// <param name="TempAvailableQltyInspectSourceConfig">The available source configurations used to traverse to related records.</param>
    /// <param name="TempAlreadySearchedsQltyInspectSourceConfig">The source configurations already traversed during this search.</param>
    /// <param name="OptionalSpecificTemplate">The template code to require, or blank to consider any template.</param>
    /// <param name="RelatedProdOrderLine">The production order line to prefer when the traversal leads to more than one production order line.</param>
    /// <param name="TempQltyInspectionGenRule">Filters are copied from the input, but will be replaced on output.</param>
    /// <returns>True if a matching generation rule and source record are found.</returns>
    local procedure FindFirstGenerationRuleAndRecordBasedOnRecursive(CurrentRecursionDepth: Integer; UseActivationFilter: Boolean; IsManualCreation: Boolean; var TargetRecordRef: RecordRef; var OptionalItem: Record Item; var TempAvailableQltyInspectSourceConfig: Record "Qlty. Inspect. Source Config." temporary; var TempAlreadySearchedsQltyInspectSourceConfig: Record "Qlty. Inspect. Source Config." temporary; OptionalSpecificTemplate: Code[20]; RelatedProdOrderLine: Record "Prod. Order Line"; var TempQltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule" temporary) Found: Boolean
    var
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        SearchItem: Record Item;
        FoundLinkRecordRef: RecordRef;
        TemporaryInspectionMatchRecordRef: RecordRef;
    begin
        CurrentRecursionDepth -= 1;
        if CurrentRecursionDepth <= 0 then
            Error(UnexpectedAndNoDetailsErr);

        QltyInspectionGenRule.CopyFilters(TempQltyInspectionGenRule);
        QltyInspectionGenRule.SetRange("Source Table No.", TargetRecordRef.Number());
        if OptionalSpecificTemplate <> '' then
            QltyInspectionGenRule.SetRange("Template Code", OptionalSpecificTemplate);

        if UseActivationFilter then
            if IsManualCreation then
                QltyInspectionGenRule.SetFilter("Activation Trigger", '%1|%2', QltyInspectionGenRule."Activation Trigger"::"Manual or Automatic", QltyInspectionGenRule."Activation Trigger"::"Manual only")
            else
                QltyInspectionGenRule.SetFilter("Activation Trigger", '%1|%2', QltyInspectionGenRule."Activation Trigger"::"Manual or Automatic", QltyInspectionGenRule."Activation Trigger"::"Automatic only");

        QltyInspectionGenRule.SetCurrentKey("Sort Order");
        QltyInspectionGenRule.Ascending(true);
        if QltyInspectionGenRule.FindSet() then
            repeat
                Clear(TemporaryInspectionMatchRecordRef);
                TemporaryInspectionMatchRecordRef.Open(TargetRecordRef.Number(), true);
                TemporaryInspectionMatchRecordRef.Copy(TargetRecordRef);
                TemporaryInspectionMatchRecordRef.Insert(false);
                TemporaryInspectionMatchRecordRef.Reset();
                TemporaryInspectionMatchRecordRef.SetView(QltyInspectionGenRule."Condition Filter");
                if TemporaryInspectionMatchRecordRef.FindFirst() then
                    if OptionalItem."No." = '' then begin
                        if (QltyInspectionGenRule."Item Filter" = '') and (QltyInspectionGenRule."Item Attribute Filter" = '') then begin
                            TempQltyInspectionGenRule := QltyInspectionGenRule;
                            Found := TempQltyInspectionGenRule.Insert();
                        end;
                    end else
                        if QltyInspectionGenRule."Item Filter" <> '' then begin
                            Clear(SearchItem);
                            SearchItem := OptionalItem;
                            SearchItem.SetRecFilter();
                            SearchItem.FilterGroup(20);
                            SearchItem.SetView(QltyInspectionGenRule."Item Filter");
                            if not SearchItem.IsEmpty() then
                                if DoesMatchItemAttributeFiltersOrNoFilter(QltyInspectionGenRule, OptionalItem) then begin
                                    TempQltyInspectionGenRule := QltyInspectionGenRule;
                                    Found := TempQltyInspectionGenRule.Insert();
                                end;

                            OptionalItem.FilterGroup(0);
                            SearchItem.FilterGroup(0);
                        end else
                            if QltyInspectionGenRule."Item Attribute Filter" <> '' then begin
                                if DoesMatchItemAttributeFiltersOrNoFilter(QltyInspectionGenRule, OptionalItem) then begin
                                    TempQltyInspectionGenRule := QltyInspectionGenRule;
                                    Found := TempQltyInspectionGenRule.Insert();
                                end;
                            end else begin
                                TempQltyInspectionGenRule := QltyInspectionGenRule;
                                Found := TempQltyInspectionGenRule.Insert();
                            end;
            until (QltyInspectionGenRule.Next() = 0) or (Found);

        if not Found then begin
            TempAvailableQltyInspectSourceConfig.Reset();
            TempAvailableQltyInspectSourceConfig.SetRange("To Table No.", TargetRecordRef.Number());
            if TempAvailableQltyInspectSourceConfig.FindSet() then
                repeat
                    TempAlreadySearchedsQltyInspectSourceConfig.Reset();
                    if not TempAlreadySearchedsQltyInspectSourceConfig.Get(TempAvailableQltyInspectSourceConfig.Code) then begin
                        TempAlreadySearchedsQltyInspectSourceConfig := TempAvailableQltyInspectSourceConfig;
                        TempAlreadySearchedsQltyInspectSourceConfig.Insert();
                        if QltyTraversal.FindFromTableLinkedRecordWithToTable(true, false, TempAvailableQltyInspectSourceConfig, TargetRecordRef, FoundLinkRecordRef, RelatedProdOrderLine) then
                            if FindFirstGenerationRuleAndRecordBasedOnRecursive(CurrentRecursionDepth, UseActivationFilter, IsManualCreation, FoundLinkRecordRef, OptionalItem, TempAvailableQltyInspectSourceConfig, TempAlreadySearchedsQltyInspectSourceConfig, OptionalSpecificTemplate, RelatedProdOrderLine, TempQltyInspectionGenRule) then begin
                                Found := true;
                                TargetRecordRef := FoundLinkRecordRef;
                            end;
                    end;
                until (TempAvailableQltyInspectSourceConfig.Next() = 0) or Found;
        end;
    end;

    /// <summary>
    /// If there is no item attribute filter, returns true.
    /// If there is an item attribute filter, then it must match.
    /// </summary>
    /// <param name="QltyInspectionGenRule">The generation rule whose item attribute filter is evaluated.</param>
    /// <param name="Item">The item to evaluate against the rule.</param>
    /// <returns>True if the item exists and either no attribute filter is set or the item matches it.</returns>
    internal procedure DoesMatchItemAttributeFiltersOrNoFilter(var QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule"; var Item: Record Item): Boolean
    var
        TempFilterItemAttributesBuffer: Record "Filter Item Attributes Buffer" temporary;
        TempsItem: Record Item temporary;
        QltyFilterHelpers: Codeunit "Qlty. Filter Helpers";
        ItemAttributeManagement: Codeunit "Item Attribute Management";
    begin
        if Item."No." = '' then
            exit(false);

        if QltyInspectionGenRule."Item Attribute Filter" = '' then
            exit(true);

        QltyFilterHelpers.DeserializeFilterIntoItemAttributesBuffer(QltyInspectionGenRule."Item Attribute Filter", TempFilterItemAttributesBuffer);
        QltyFilterHelpers.SetItemFilterForItemAttributeFilterSearching(Item."No.");
        BindSubscription(QltyFilterHelpers);
        ItemAttributeManagement.FindItemsByAttributes(TempFilterItemAttributesBuffer, TempsItem);
        UnbindSubscription(QltyFilterHelpers);
        QltyFilterHelpers.SetItemFilterForItemAttributeFilterSearching('');

        exit(not TempsItem.IsEmpty());
    end;

    /// <summary>
    /// Copies enabled generation rules for a template to a temporary record in sort order.
    /// </summary>
    /// <param name="TemplateCode">The template code for which compatible rules are selected.</param>
    /// <param name="TempQltyInspectionGenRule">The temporary record that receives the compatible generation rules.</param>
    /// <returns>True if at least one compatible generation rule is found.</returns>
    internal procedure FindAllCompatibleGenerationRules(TemplateCode: Code[20]; var TempQltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule" temporary) Found: Boolean
    var
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
    begin
        QltyInspectionGenRule.SetRange("Template Code", TemplateCode);
        QltyInspectionGenRule.SetFilter("Activation Trigger", '<>%1', QltyInspectionGenRule."Activation Trigger"::Disabled);
        QltyInspectionGenRule.SetCurrentKey("Sort Order");
        QltyInspectionGenRule.Ascending(true);
        if QltyInspectionGenRule.FindSet() then
            repeat
                TempQltyInspectionGenRule := QltyInspectionGenRule;
                if TempQltyInspectionGenRule.Insert() then;
                Found := true;
            until QltyInspectionGenRule.Next() = 0;
    end;

    /// <summary>
    /// Verifies that an enabled generation rule exists for a template and optionally opens the rule page to create one.
    /// </summary>
    /// <param name="TemplateCode">The template code to verify, or blank to skip the check.</param>
    /// <returns>True if the template is blank or a compatible generation rule exists after the optional user action.</returns>
    internal procedure EnsureCompatibleGenerationRuleExists(TemplateCode: Code[20]): Boolean
    var
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        TempCompatibleQltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule" temporary;
        QltyInspectionGenRules: Page "Qlty. Inspection Gen. Rules";
    begin
        if TemplateCode = '' then
            exit(true);

        if FindAllCompatibleGenerationRules(TemplateCode, TempCompatibleQltyInspectionGenRule) then
            exit(true);

        if not Confirm(NoCompatibleGenRuleQst, false, TemplateCode) then
            exit(false);

        QltyInspectionGenRule.SetRange("Template Code", TemplateCode);
        QltyInspectionGenRules.SetTableView(QltyInspectionGenRule);
        QltyInspectionGenRules.RunModal();

        exit(FindAllCompatibleGenerationRules(TemplateCode, TempCompatibleQltyInspectionGenRule));
    end;
}
