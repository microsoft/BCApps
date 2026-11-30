namespace Microsoft.Security.AccessControl.Test;

using System.Security.AccessControl;

permissionset 135802 "ABOUT READER BOTH"
{
    Assignable = false;
    Caption = 'Caption is not the About title';
    Permissions = page "Permission Set About" = X;
    AboutTitle = 'About reader title';
    AboutText = @'Read the complete permission-set description without shortening it. This first paragraph deliberately extends beyond the historical five hundred character boundary so that a reader using a bounded text variable, a single line read, or a caption fallback cannot pass this scenario. The application must preserve every character returned by the runtime, including punctuation, paragraph boundaries, and text after the boundary. This sentence adds sufficient content to make truncation observable rather than relying on a short representative example.
Second paragraph: æøå 日本語 Ελληνικά. Plain text, not **Markdown** or <b>HTML</b>.';
}
