#pragma warning disable AA0247
codeunit 139934 "MDM Test Paging Config"
{
    // Test hook: forces a small cross-environment page size so paging/resume can be exercised with a few records. It also
    // forces whether the cross-environment setup recommends a certificate (otherwise only in production online), and
    // captures public certificate downloads, because a test session has no client to download to.
    // SingleInstance so the flags the test sets are the ones the static subscribers read.
    SingleInstance = true;
    Access = Public;

    var
        Active: Boolean;
        PageSizeValue: Integer;
        InlineBytesActive: Boolean;
        InlineBytesValue: Integer;
        RecommendCertificateActive: Boolean;
        RecommendCertificateValue: Boolean;
        CaptureDownloadsActive: Boolean;
        DownloadedPublicCertificate: Text;
        DownloadedFileName: Text;
        DownloadCount: Integer;

    /// <summary>Activates a forced cross-environment page size for paging/resume tests.</summary>
    /// <param name="NewPageSize">The page size to force.</param>
    procedure Activate(NewPageSize: Integer)
    begin
        Active := true;
        PageSizeValue := NewPageSize;
    end;

    /// <summary>Activates a forced maximum inline-bytes cap so the over-cap media skip path can be exercised.</summary>
    /// <param name="NewMaxBytes">The maximum inline bytes to force.</param>
    procedure ActivateInlineBytes(NewMaxBytes: Integer)
    begin
        InlineBytesActive := true;
        InlineBytesValue := NewMaxBytes;
    end;

    /// <summary>Deactivates all forced paging, inline-bytes, and certificate overrides, and clears captured downloads.</summary>
    procedure Deactivate()
    begin
        Active := false;
        PageSizeValue := 0;
        InlineBytesActive := false;
        InlineBytesValue := 0;
        RecommendCertificateActive := false;
        RecommendCertificateValue := false;
        CaptureDownloadsActive := false;
        DownloadedPublicCertificate := '';
        DownloadedFileName := '';
        DownloadCount := 0;
    end;

    /// <summary>Forces whether the cross-environment setup recommends a certificate instead of a client secret.</summary>
    /// <param name="Recommend">True to simulate a production environment online.</param>
    procedure SetRecommendCertificate(Recommend: Boolean)
    begin
        RecommendCertificateActive := true;
        RecommendCertificateValue := Recommend;
    end;

    /// <summary>Captures public certificate downloads instead of sending them to the client.</summary>
    procedure CaptureDownloads()
    begin
        CaptureDownloadsActive := true;
        DownloadedPublicCertificate := '';
        DownloadedFileName := '';
        DownloadCount := 0;
    end;

    /// <summary>Gets the public certificate of the last captured download.</summary>
    /// <returns>The Base64-encoded public certificate.</returns>
    procedure GetDownloadedPublicCertificate(): Text
    begin
        exit(DownloadedPublicCertificate);
    end;

    /// <summary>Gets the file name of the last captured download.</summary>
    /// <returns>The file name.</returns>
    procedure GetDownloadedFileName(): Text
    begin
        exit(DownloadedFileName);
    end;

    /// <summary>Gets the number of captured downloads.</summary>
    /// <returns>The number of downloads.</returns>
    procedure GetDownloadCount(): Integer
    begin
        exit(DownloadCount);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Master Data Management Setup", 'OnAfterShouldRecommendCertificate', '', false, false)]
    local procedure HandleShouldRecommendCertificate(var Recommend: Boolean)
    begin
        if RecommendCertificateActive then
            Recommend := RecommendCertificateValue;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Master Data Management Setup", 'OnBeforeDownloadPublicCertificate', '', false, false)]
    local procedure HandleDownloadPublicCertificate(PublicCertificateBase64: Text; FileName: Text; var IsHandled: Boolean)
    begin
        if not CaptureDownloadsActive then
            exit;
        DownloadedPublicCertificate := PublicCertificateBase64;
        DownloadedFileName := FileName;
        DownloadCount += 1;
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"MDM Cross-Env Data Source", 'OnGetCrossEnvPageSize', '', false, false)]
    local procedure HandleGetCrossEnvPageSize(var PageSize: Integer)
    begin
        if Active then
            PageSize := PageSizeValue;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"MDM Cross-Env Source API", 'OnGetMaxPageInlineBytes', '', false, false)]
    local procedure HandleGetMaxPageInlineBytes(var MaxBytes: Integer)
    begin
        if InlineBytesActive then
            MaxBytes := InlineBytesValue;
    end;
}
