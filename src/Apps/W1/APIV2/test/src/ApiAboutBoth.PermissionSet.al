// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

permissionset 139935 "API ABOUT A BOTH"
{
    Assignable = false;
    Caption = 'API fixture, not an About title';
    AboutTitle = 'API title';
    AboutText = @'Read the complete permission-set description without shortening it. This first paragraph deliberately extends beyond the historical five hundred character boundary so that a reader using a bounded text variable, a single line read, or a caption fallback cannot pass this scenario. The application must preserve every character returned by the runtime, including punctuation, paragraph boundaries, and text after the boundary. This sentence adds sufficient content to make truncation observable rather than relying on a short representative example.
Second paragraph: æøå 日本語 Ελληνικά. Plain text, not **Markdown** or <b>HTML</b>.';
}
