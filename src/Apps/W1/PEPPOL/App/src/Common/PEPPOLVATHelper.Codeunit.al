// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Peppol;

using Microsoft.Finance.VAT.Clause;
using Microsoft.Finance.VAT.Setup;

codeunit 37222 "PEPPOL VAT Helper"
{
    /// <summary>
    /// Resolves VAT Bus./Prod. Posting Group to VATEX Code and the VAT Clause text of the document.
    /// The text is the same as on the printed document: Description and Description 2, translated to the language of the document,
    /// or the text from VAT Clauses by Document Type or the extended texts of the VAT Clause.
    /// </summary>
    /// <param name="VATBusPostingGroup">The VAT Business Posting Group code.</param>
    /// <param name="VATProductPostingGroup">The VAT Product Posting Group code.</param>
    /// <param name="DocumentHeader">The header of the document that is exported, for example a posted sales invoice.</param>
    /// <param name="VATEXCode">Return value: the VATEX exemption reason code from the VAT Clause.</param>
    /// <param name="VATClauseText">Return value: the text of the VAT Clause for the document.</param>
    procedure GetVATClauseInfo(VATBusPostingGroup: Code[20]; VATProductPostingGroup: Code[20]; DocumentHeader: RecordRef; var VATEXCode: Text; var VATClauseText: Text)
    var
        VATClause: Record "VAT Clause";
    begin
        VATEXCode := '';
        VATClauseText := '';
        if not FindVATClause(VATBusPostingGroup, VATProductPostingGroup, VATClause) then
            exit;
        VATEXCode := VATClause."VATEX Code";
        VATClauseText := VATClause.GetDescriptionText(DocumentHeader).Trim();
    end;

#if not CLEAN30
    /// <summary>
    /// Resolves VAT Bus./Prod. Posting Group to VATEX Code and VAT Clause Description.
    /// If a translation exists for the given language code, the translated description is returned.
    /// </summary>
    /// <param name="VATBusPostingGroup">The VAT Business Posting Group code.</param>
    /// <param name="VATProductPostingGroup">The VAT Product Posting Group code.</param>
    /// <param name="LanguageCode">The language code for VAT Clause description translation. Empty for default.</param>
    /// <param name="VATEXCode">Return value: the VATEX exemption reason code from the VAT Clause.</param>
    /// <param name="VATClauseDescription">Return value: the VAT Clause description, translated if available.</param>
    [Obsolete('Use GetVATClauseInfo with the document header instead. It returns the same text as the printed document, including Description 2.', '30.0')]
    procedure GetVATClauseInfo(VATBusPostingGroup: Code[20]; VATProductPostingGroup: Code[20]; LanguageCode: Code[10]; var VATEXCode: Text; var VATClauseDescription: Text)
    var
        VATClause: Record "VAT Clause";
    begin
        VATEXCode := '';
        VATClauseDescription := '';
        if not FindVATClause(VATBusPostingGroup, VATProductPostingGroup, VATClause) then
            exit;
        VATClause.TranslateDescription(LanguageCode);
        VATEXCode := VATClause."VATEX Code";
        VATClauseDescription := VATClause.Description;
    end;
#endif

    local procedure FindVATClause(VATBusPostingGroup: Code[20]; VATProductPostingGroup: Code[20]; var VATClause: Record "VAT Clause"): Boolean
    var
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        if not VATPostingSetup.Get(VATBusPostingGroup, VATProductPostingGroup) then
            exit(false);
        if VATPostingSetup."VAT Clause Code" = '' then
            exit(false);
        exit(VATClause.Get(VATPostingSetup."VAT Clause Code"));
    end;
}
