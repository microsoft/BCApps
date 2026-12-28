#pragma warning disable AA0247
#pragma warning disable AS0011 // Accepted: renaming this existing object to add the mandatory affix would break references. Tracked by AB#640773.
codeunit 139757 "Library - Master Data Mgt."
#pragma warning restore AS0011
{
    Access = Public;

    /// <summary>Synchronizes a single record through the master data synchronization entry point.</summary>
    /// <param name="IntegrationTableMapping">The mapping to synchronize.</param>
    /// <param name="SourceID">The source record ID or integration SystemId.</param>
    /// <returns>The synchronization job ID.</returns>
    procedure SynchRecord(IntegrationTableMapping: Record "Integration Table Mapping"; SourceID: Variant): Guid
    var
        IntegrationMasterDataSynch: Codeunit "Integration Master Data Synch.";
    begin
        exit(IntegrationMasterDataSynch.SynchRecord(IntegrationTableMapping, SourceID, false, false));
    end;

    /// <summary>Invokes the field-transfer subscriber logic that resolves the value to synchronize for a field.</summary>
    /// <param name="SourceFieldRef">The source field being transferred.</param>
    /// <param name="DestinationFieldRef">The destination field receiving the value.</param>
    /// <param name="NewValue">Returns the value to apply to the destination field.</param>
    /// <param name="IsValueFound">Returns true when the subscriber resolved the value.</param>
    /// <param name="NeedsConversion">Returns whether the resolved value still needs type conversion.</param>
    procedure HandleOnTransferFieldData(SourceFieldRef: FieldRef; DestinationFieldRef: FieldRef; var NewValue: Variant; var IsValueFound: Boolean; var NeedsConversion: Boolean)
    begin
        MasterDataMgtSubscribers.HandleOnTransferFieldData(SourceFieldRef, DestinationFieldRef, NewValue, IsValueFound, NeedsConversion);
    end;

    /// <summary>Invokes the after-transfer subscriber that restores a skipped over-cap Blob to the destination's exact bytes.</summary>
    /// <param name="SourceRecordRef">The source (temp) record being synchronized.</param>
    /// <param name="DestinationRecordRef">The destination record whose skipped blob fields are restored byte-exact.</param>
    procedure HandleOnAfterTransferRecordFields(SourceRecordRef: RecordRef; var DestinationRecordRef: RecordRef)
    begin
        MasterDataMgtSubscribers.HandleOnAfterTransferRecordFields(SourceRecordRef, DestinationRecordRef);
    end;

    /// <summary>Invokes the before-is-field-modified subscriber that reports a skipped over-cap Blob as unchanged.</summary>
    /// <param name="SourceFieldRef">The source Blob field being evaluated.</param>
    /// <param name="Result">Returns whether the field is considered modified.</param>
    /// <param name="IsHandled">Returns true when the subscriber resolved the comparison.</param>
    procedure HandleOnBeforeIsFieldModified(var SourceFieldRef: FieldRef; var Result: Boolean; var IsHandled: Boolean)
    begin
        MasterDataMgtSubscribers.HandleOnBeforeIsFieldModified(SourceFieldRef, Result, IsHandled);
    end;

    /// <summary>Invokes the deletion-conflict subscriber logic that resolves or fails a coupled-to-deleted-record conflict.</summary>
    /// <param name="IntegrationTableMapping">The integration table mapping being synchronized.</param>
    /// <param name="SourceRecordRef">The source record whose coupled record was deleted.</param>
    /// <param name="DeletionConflictHandled">Returns whether the conflict was resolved.</param>
    procedure HandleOnDeletionConflictDetected(var IntegrationTableMapping: Record "Integration Table Mapping"; var SourceRecordRef: RecordRef; var DeletionConflictHandled: Boolean)
    begin
        MasterDataManagement.HandleOnDeletionConflictDetected(IntegrationTableMapping, SourceRecordRef, DeletionConflictHandled);
    end;

    /// <summary>Renames the destination record before modification when the source primary key has changed.</summary>
    /// <param name="IntegrationTableMapping">The integration table mapping being synchronized.</param>
    /// <param name="SourceRecordRef">The source record providing the new primary key.</param>
    /// <param name="DestinationRecordRef">The destination record to rename in place.</param>
    procedure RenameIfNeededOnBeforeModifyRecord(IntegrationTableMapping: Record "Integration Table Mapping"; SourceRecordRef: RecordRef; var DestinationRecordRef: RecordRef)
    begin
        MasterDataMgtSubscribers.RenameIfNeededOnBeforeModifyRecord(IntegrationTableMapping, SourceRecordRef, DestinationRecordRef);
    end;

    /// <summary>Determines whether the source record was modified after the last synchronization.</summary>
    /// <param name="IntegrationTableConnectionType">The connection type of the integration table.</param>
    /// <param name="IntegrationTableMapping">The integration table mapping being synchronized.</param>
    /// <param name="SourceRecordRef">The source record to evaluate.</param>
    /// <param name="SourceWasChanged">Returns true when the source record changed since the last synch.</param>
    /// <param name="IsHandled">Returns true when the subscriber handled the evaluation.</param>
    procedure HandleOnWasModifiedAfterLastSynch(IntegrationTableConnectionType: TableConnectionType; IntegrationTableMapping: Record "Integration Table Mapping"; var SourceRecordRef: RecordRef; var SourceWasChanged: Boolean; var IsHandled: Boolean)
    begin
        MasterDataMgtSubscribers.HandleOnWasModifiedAfterLastSynch(IntegrationTableConnectionType, IntegrationTableMapping, SourceRecordRef, SourceWasChanged, IsHandled);
    end;

    /// <summary>Resolves the local record ID coupled to an integration SystemId, synchronizing it first if needed.</summary>
    /// <param name="IntegrationSystemId">The SystemId of the integration record.</param>
    /// <param name="TableId">The table ID to resolve against.</param>
    /// <param name="LocalRecordID">Returns the coupled local record ID.</param>
    /// <param name="IsHandled">Returns true when the subscriber handled the resolution.</param>
    procedure HandleOnFindAndSynchRecordIDFromIntegrationSystemId(IntegrationSystemId: Guid; TableId: Integer; var LocalRecordID: RecordID; var IsHandled: Boolean)
    begin
        MasterDataMgtSubscribers.HandleOnFindAndSynchRecordIDFromIntegrationSystemId(IntegrationSystemId, TableId, LocalRecordID, IsHandled);
    end;

    /// <summary>Evaluates whether a data-synchronization job queue entry needs to run.</summary>
    /// <param name="Sender">The job queue entry being evaluated.</param>
    /// <param name="Result">Returns true when the job needs to run.</param>
    procedure HandleOnFindingIfJobNeedsToBeRun(var Sender: Record "Job Queue Entry"; var Result: Boolean)
    begin
        MasterDataMgtSubscribers.HandleOnFindingIfJobNeedsToBeRun(Sender, Result);
    end;

    /// <summary>Runs the post-run handling for a data-synchronization job queue entry.</summary>
    /// <param name="JobQueueEntry">The job queue entry that finished running.</param>
    procedure HandleOnAfterJobQueueEntryRun(var JobQueueEntry: Record "Job Queue Entry")
    begin
        MasterDataMgtSubscribers.HandleOnAfterJobQueueEntryRun(JobQueueEntry);
    end;

    /// <summary>Finds the tables related to a synchronization table, as offered when adding it to the setup.</summary>
    /// <param name="ExistingSynchTableNos">The tables already in the synchronization setup.</param>
    /// <param name="RelatedTablesToAdd">Returns the related table IDs proposed for adding.</param>
    /// <param name="RelatedTablesToAddText">Returns the display text for the proposed related tables.</param>
    /// <param name="TableId">The table whose related tables are resolved.</param>
    procedure FindRelatedTables(var ExistingSynchTableNos: List of [Integer]; var RelatedTablesToAdd: List of [Integer]; var RelatedTablesToAddText: Text; TableId: Integer)
    var
        MasterDataSynchTables: Page "Master Data Synch. Tables";
    begin
        MasterDataSynchTables.FindRelatedTables(ExistingSynchTableNos, RelatedTablesToAdd, RelatedTablesToAddText, TableId);
    end;

    /// <summary>Sets the source company on Master Data Management Setup to the current company.</summary>
    procedure SetSourceCompanyToCurrent()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
    begin
        MasterDataManagementSetup.Get();
        MasterDataManagementSetup."Company Name" := CopyStr(CompanyName(), 1, MaxStrLen(MasterDataManagementSetup."Company Name"));
        MasterDataManagementSetup.Modify(false);
    end;

    /// <summary>Finds the enabled Master Data Management mapping whose source table holds the coupling's integration record, respecting the mapping's integration table filter.</summary>
    /// <param name="IntegrationTableMapping">Returns the matched mapping.</param>
    /// <param name="MasterDataMgtCoupling">The coupling whose integration record is resolved.</param>
    /// <returns>True if an enabled mapping holds the record within its integration table filter; otherwise false.</returns>
    procedure FindMappingByIntegrationRecordId(var IntegrationTableMapping: Record "Integration Table Mapping"; var MasterDataMgtCoupling: Record "Master Data Mgt. Coupling"): Boolean
    begin
        exit(MasterDataManagement.FindMappingByIntegrationRecordId(IntegrationTableMapping, MasterDataMgtCoupling));
    end;

    /// <summary>Gets the integration record reference for a coupling.</summary>
    /// <param name="IntegrationTableID">The integration table ID to resolve.</param>
    /// <param name="MasterDataMgtCoupling">The coupling whose integration record is requested.</param>
    /// <param name="RecRef">Returns the resolved integration record reference.</param>
    /// <returns>True if the integration record was found; otherwise false.</returns>
    procedure GetIntegrationRecordRefByCoupling(IntegrationTableID: Integer; var MasterDataMgtCoupling: Record "Master Data Mgt. Coupling"; var RecRef: RecordRef): Boolean
    begin
        exit(MasterDataManagement.GetIntegrationRecordRef(IntegrationTableID, MasterDataMgtCoupling, RecRef));
    end;

    /// <summary>Creates a Master Data Mgt. coupling via the table's InsertRecord (used to exercise duplicate-coupling resilience).</summary>
    /// <param name="IntegrationSystemId">The source record SystemId.</param>
    /// <param name="LocalSystemId">The local record SystemId.</param>
    /// <param name="TableId">The coupled local table ID.</param>
    procedure InsertCoupling(IntegrationSystemId: Guid; LocalSystemId: Guid; TableId: Integer)
    var
        MasterDataMgtCoupling: Record "Master Data Mgt. Coupling";
    begin
        MasterDataMgtCoupling.InsertRecord(IntegrationSystemId, LocalSystemId, TableId);
    end;

    /// <summary>Gets the integration record reference identified by a coupling ID.</summary>
    /// <param name="IntegrationTableMapping">The integration table mapping to resolve against.</param>
    /// <param name="ID">The coupling ID to resolve.</param>
    /// <param name="RecRef">Returns the resolved integration record reference.</param>
    /// <returns>True if the integration record was found; otherwise false.</returns>
    procedure GetIntegrationRecordRefById(var IntegrationTableMapping: Record "Integration Table Mapping"; ID: Variant; var RecRef: RecordRef): Boolean
    begin
        exit(MasterDataManagement.GetIntegrationRecordRef(IntegrationTableMapping, ID, RecRef));
    end;

    /// <summary>Gets the set of modified source records for a table mapping from the configured data source.</summary>
    /// <param name="IntegrationTableMapping">The integration table mapping to read.</param>
    /// <param name="TableFilter">The source table filter to apply.</param>
    /// <param name="SourceRecordRef">Returns the record reference positioned on the modified set.</param>
    /// <returns>True if any modified records were found; otherwise false.</returns>
    procedure DataSourceGetModifiedSet(IntegrationTableMapping: Record "Integration Table Mapping"; TableFilter: Text; var SourceRecordRef: RecordRef): Boolean
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
    begin
        MasterDataManagementSetup.Get();
        exit(MasterDataManagementSetup.GetDataSource().GetModifiedSet(IntegrationTableMapping, TableFilter, SourceRecordRef));
    end;

    /// <summary>Gets source records matching a UID filter from the configured data source.</summary>
    /// <param name="IntegrationTableMapping">The integration table mapping to read.</param>
    /// <param name="UidFilter">The UID filter to apply.</param>
    /// <param name="SourceRecordRef">Returns the record reference positioned on the matching set.</param>
    /// <returns>True if any matching records were found; otherwise false.</returns>
    procedure DataSourceGetByUidFilter(IntegrationTableMapping: Record "Integration Table Mapping"; UidFilter: Text; var SourceRecordRef: RecordRef): Boolean
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
    begin
        MasterDataManagementSetup.Get();
        exit(MasterDataManagementSetup.GetDataSource().GetByUidFilter(IntegrationTableMapping, UidFilter, SourceRecordRef));
    end;

    /// <summary>Gets a single source record by its coupling ID (SystemId as GUID or text) from the configured data source.</summary>
    /// <param name="IntegrationTableMapping">The integration table mapping to read.</param>
    /// <param name="ID">The record ID (SystemId as a GUID or its text form).</param>
    /// <param name="SourceRecordRef">Returns the record reference positioned on the found record.</param>
    /// <returns>True if the record was found; otherwise false.</returns>
    procedure DataSourceGetById(IntegrationTableMapping: Record "Integration Table Mapping"; ID: Variant; var SourceRecordRef: RecordRef): Boolean
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
    begin
        MasterDataManagementSetup.Get();
        exit(MasterDataManagementSetup.GetDataSource().GetById(IntegrationTableMapping, ID, SourceRecordRef));
    end;

    /// <summary>Gets source records matching a table filter from the configured data source.</summary>
    /// <param name="IntegrationTableMapping">The integration table mapping to read.</param>
    /// <param name="TableFilter">The source table filter to apply.</param>
    /// <param name="SourceRecordRef">Returns the record reference positioned on the matching set.</param>
    /// <returns>True if any matching records were found; otherwise false.</returns>
    procedure DataSourceGetByFilter(IntegrationTableMapping: Record "Integration Table Mapping"; TableFilter: Text; var SourceRecordRef: RecordRef): Boolean
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
    begin
        MasterDataManagementSetup.Get();
        exit(MasterDataManagementSetup.GetDataSource().GetByFilter(IntegrationTableMapping, TableFilter, SourceRecordRef));
    end;

    /// <summary>Gets the count of integration records for a table mapping.</summary>
    /// <param name="IntegrationTableMapping">The integration table mapping to count.</param>
    /// <returns>The number of integration records.</returns>
    procedure GetIntegrationRecRefCount(IntegrationTableMapping: Record "Integration Table Mapping"): Integer
    begin
        exit(MasterDataManagement.GetIntegrationRecRefCount(IntegrationTableMapping));
    end;

    /// <summary>Gets a single source record by its SystemId from the configured data source.</summary>
    /// <param name="IntegrationTableId">The integration table ID to read.</param>
    /// <param name="SystemId">The SystemId of the source record.</param>
    /// <param name="SourceRecordRef">Returns the record reference positioned on the found record.</param>
    /// <returns>True if the record was found; otherwise false.</returns>
    procedure DataSourceGetBySystemId(IntegrationTableId: Integer; SystemId: Guid; var SourceRecordRef: RecordRef): Boolean
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
    begin
        MasterDataManagementSetup.Get();
        exit(MasterDataManagementSetup.GetDataSource().GetBySystemId(IntegrationTableId, SystemId, SourceRecordRef));
    end;

    /// <summary>Gets a cursor-paged batch of modified source records from the cross-environment data source.</summary>
    /// <param name="IntegrationTableMapping">The integration table mapping to read.</param>
    /// <param name="TableFilter">The source table filter to apply.</param>
    /// <param name="StartCursor">The cursor to resume from; empty starts a new scan.</param>
    /// <param name="MaxPages">The maximum number of pages to fetch in this call.</param>
    /// <param name="SourceRecordRef">Returns the record reference positioned on the fetched batch.</param>
    /// <param name="EndCursor">Returns the cursor to resume from on the next call.</param>
    /// <param name="HasMore">Returns true if more records remain beyond this batch.</param>
    /// <returns>True if any records were fetched; otherwise false.</returns>
    procedure DataSourceGetModifiedBatch(IntegrationTableMapping: Record "Integration Table Mapping"; TableFilter: Text; StartCursor: Text; MaxPages: Integer; var SourceRecordRef: RecordRef; var EndCursor: Text; var HasMore: Boolean): Boolean
    var
        CrossEnvDataSource: Codeunit "MDM Cross-Env Data Source";
    begin
        exit(CrossEnvDataSource.GetModifiedBatch(IntegrationTableMapping, TableFilter, StartCursor, MaxPages, SourceRecordRef, EndCursor, HasMore));
    end;

    /// <summary>Reads a related source table narrowed by a row filter from the cross-environment data source.</summary>
    /// <param name="TableId">The source table ID to read.</param>
    /// <param name="RowFilter">The source row filter (view) restricting which records are returned.</param>
    /// <param name="SourceRecordRef">Returns the record reference positioned on the materialized set.</param>
    /// <returns>True if any matching records were found; otherwise false.</returns>
    procedure DataSourceGetRecordsByFilter(TableId: Integer; RowFilter: Text; var SourceRecordRef: RecordRef): Boolean
    var
        CrossEnvDataSource: Codeunit "MDM Cross-Env Data Source";
    begin
        exit(CrossEnvDataSource.GetSourceRecordsByFilter(TableId, RowFilter, SourceRecordRef));
    end;

    // Setting a Source Environment Name routes GetDataSource() to the cross-environment implementation.
    /// <summary>Sets the source environment name, routing the data source to the cross-environment implementation.</summary>
    /// <param name="EnvironmentName">The source environment name to set.</param>
    procedure SetSourceEnvironmentName(EnvironmentName: Text)
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
    begin
        MasterDataManagementSetup.Get();
        MasterDataManagementSetup."Source Environment Name" := CopyStr(EnvironmentName, 1, MaxStrLen(MasterDataManagementSetup."Source Environment Name"));
        MasterDataManagementSetup.Modify(false);
    end;

    /// <summary>Stores a client secret for the cross-environment connection, replacing any stored certificate.</summary>
    /// <param name="ClientSecret">The client secret to store.</param>
    [NonDebuggable]
    procedure SetSourceClientSecret(ClientSecret: SecretText)
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
    begin
        MasterDataManagementSetup.Get();
        MasterDataManagementSetup.SetSourceClientSecret(ClientSecret);
#pragma warning disable AA0214 // SetSourceClientSecret modifies the record's credential fields
        MasterDataManagementSetup.Modify(false);
#pragma warning restore AA0214
    end;

    /// <summary>Validates and stores a client certificate for the cross-environment connection, replacing any stored client secret.</summary>
    /// <param name="CertificateBase64">The Base64-encoded, password-protected .pfx or .p12 certificate.</param>
    /// <param name="CertificatePassword">The password of the certificate.</param>
    [NonDebuggable]
    procedure SetSourceClientCertificate(CertificateBase64: Text; CertificatePassword: SecretText)
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
    begin
        MasterDataManagementSetup.Get();
        MasterDataManagementSetup.SetSourceClientCertificate(CertificateBase64, CertificatePassword);
#pragma warning disable AA0214 // SetSourceClientCertificate modifies the record's credential fields
        MasterDataManagementSetup.Modify(false);
#pragma warning restore AA0214
    end;

    /// <summary>Creates a self-signed certificate the way the cross-environment setup does, without storing it.</summary>
    /// <param name="CertificateBase64">Returns the Base64-encoded, password-protected .pfx certificate.</param>
    /// <param name="CertificatePassword">Returns the generated password of the certificate.</param>
    /// <param name="PublicCertificateBase64">Returns the Base64-encoded public part of the certificate.</param>
    /// <param name="Thumbprint">Returns the thumbprint of the certificate.</param>
    [NonDebuggable]
    procedure CreateSourceClientCertificate(var CertificateBase64: Text; var CertificatePassword: SecretText; var PublicCertificateBase64: Text; var Thumbprint: Text)
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        ExpirationDate: DateTime;
    begin
        MasterDataManagementSetup.CreateSourceClientCertificate(CertificateBase64, CertificatePassword, PublicCertificateBase64, Thumbprint, ExpirationDate);
    end;

    /// <summary>Gets the public part of the stored client certificate.</summary>
    /// <returns>The Base64-encoded public certificate, or an empty text if none is stored.</returns>
    procedure GetSourcePublicCertificate(): Text
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
    begin
        MasterDataManagementSetup.Get();
        exit(MasterDataManagementSetup.GetSourcePublicCertificate());
    end;

    /// <summary>Checks whether the public part of a certificate is stored in the app's Isolated Storage.</summary>
    /// <param name="CertificateKey">The Isolated Storage key of the certificate, as stored on the setup record.</param>
    /// <returns>True if the public part of the certificate is stored.</returns>
    procedure IsSourcePublicCertificateStored(CertificateKey: Guid): Boolean
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
    begin
        exit(MasterDataManagementSetup.IsSourcePublicCertificateStored(CertificateKey));
    end;

    /// <summary>Checks whether the cross-environment connection authenticates with a client certificate.</summary>
    /// <returns>True if a client certificate is stored for the connection.</returns>
    procedure UsesSourceClientCertificate(): Boolean
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
    begin
        MasterDataManagementSetup.Get();
        exit(MasterDataManagementSetup.UsesSourceClientCertificate());
    end;

    /// <summary>Clears the cross-environment connection details and removes the stored credentials from Isolated Storage.</summary>
    procedure ClearCrossEnvConnection()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
    begin
        if not MasterDataManagementSetup.Get() then
            exit;
        MasterDataManagementSetup.ClearCrossEnvConnection();
#pragma warning disable AA0214 // ClearCrossEnvConnection modifies the record's connection and credential fields
        MasterDataManagementSetup.Modify(false);
#pragma warning restore AA0214
    end;

    /// <summary>Checks whether a cross-environment credential entry exists in the app's Isolated Storage, without reading its value.</summary>
    /// <param name="CredentialKey">The Isolated Storage key of the credential, as stored on the setup record.</param>
    /// <returns>True if an Isolated Storage entry exists for the key.</returns>
    procedure IsSourceCredentialStored(CredentialKey: Guid): Boolean
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
    begin
        exit(MasterDataManagementSetup.IsSourceCredentialStored(CredentialKey));
    end;

    /// <summary>Checks whether the cross-environment connection details, including a credential, are complete.</summary>
    /// <returns>True if the cross-environment connection is configured.</returns>
    procedure IsCrossEnvConnectionConfigured(): Boolean
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
    begin
        MasterDataManagementSetup.Get();
        exit(MasterDataManagementSetup.IsCrossEnvConnectionConfigured());
    end;

    /// <summary>Runs the cross-environment change detector once.</summary>
    procedure RunChangeDetector()
    var
        MDMCrossEnvChangeDetector: Codeunit "MDM Cross-Env Change Detector";
    begin
        MDMCrossEnvChangeDetector.DetectChanges();
    end;

    /// <summary>Returns the object ID of the cross-environment change detector codeunit, which its job queue entry runs.</summary>
    /// <returns>The codeunit ID of "MDM Cross-Env Change Detector".</returns>
    procedure ChangeDetectorCodeunitId(): Integer
    begin
        exit(Codeunit::"MDM Cross-Env Change Detector");
    end;

    /// <summary>Validates a source environment URL against the HTTP transport's host allow-list; errors if it is not a valid Business Central endpoint.</summary>
    /// <param name="BaseUrl">The source environment base URL to validate.</param>
    procedure ValidateHttpTransportSourceHost(BaseUrl: Text)
    var
        MDMHttpSourceTransport: Codeunit "MDM Http Source Transport";
    begin
        MDMHttpSourceTransport.ValidateSourceHostUrl(BaseUrl);
    end;

    /// <summary>Returns the base URL that the HTTP transport builds for the current setup, without calling the source.</summary>
    /// <returns>The source API base URL, built from this environment's tenant and the source environment name.</returns>
    procedure GetHttpTransportSourceApiBaseUrl(): Text
    var
        MDMHttpSourceTransport: Codeunit "MDM Http Source Transport";
    begin
        exit(MDMHttpSourceTransport.GetSourceApiBaseUrlForTest());
    end;

    /// <summary>Returns the custom dimensions that the HTTP transport adds to cross-environment audit entries and telemetry.</summary>
    /// <returns>The dimensions, such as the client ID and credential type of the Microsoft Entra application.</returns>
    procedure GetHttpTransportConnectionDimensions(): Dictionary of [Text, Text]
    var
        MDMHttpSourceTransport: Codeunit "MDM Http Source Transport";
    begin
        exit(MDMHttpSourceTransport.GetConnectionDimensionsForTest());
    end;

    /// <summary>Unwraps the ODataV4 action envelope the HTTP transport receives, returning the inner value (or the raw body).</summary>
    /// <param name="ResponseBody">The raw response body to unwrap.</param>
    /// <returns>The inner OData value, or the body unchanged if it is not a value-envelope.</returns>
    procedure UnwrapHttpTransportODataValue(ResponseBody: Text): Text
    var
        MDMHttpSourceTransport: Codeunit "MDM Http Source Transport";
    begin
        exit(MDMHttpSourceTransport.UnwrapODataValueForTest(ResponseBody));
    end;

    /// <summary>Classifies a failed source response the way the HTTP transport does, using the saved connection details.</summary>
    /// <param name="StatusCode">The HTTP status code of the failed response.</param>
    /// <param name="ResponseBody">The raw response body.</param>
    /// <param name="FailureReason">Returns the reason token the transport logs to telemetry.</param>
    /// <returns>The message the user sees.</returns>
    procedure DescribeHttpTransportFailure(StatusCode: Integer; ResponseBody: Text; var FailureReason: Text): Text
    var
        MDMHttpSourceTransport: Codeunit "MDM Http Source Transport";
    begin
        exit(MDMHttpSourceTransport.DescribeRequestFailureForTest(StatusCode, ResponseBody, FailureReason));
    end;

    /// <summary>Checks whether the inline media cache holds an entry for a record field.</summary>
    /// <param name="SystemId">The SystemId of the source record.</param>
    /// <param name="FieldNo">The field number of the media/blob field.</param>
    /// <returns>True if the cache contains the entry; otherwise false.</returns>
    procedure InlineMediaCacheContains(SystemId: Guid; FieldNo: Integer): Boolean
    var
        InlineMedia: Codeunit "MDM Inline Media";
    begin
        exit(InlineMedia.Contains(SystemId, FieldNo));
    end;

    /// <summary>Checks whether an inline media field was marked cleared (empty on the source) for destination removal.</summary>
    /// <param name="SystemId">The SystemId of the source record.</param>
    /// <param name="FieldNo">The field number of the media field.</param>
    /// <returns>True if the field was marked cleared; otherwise false.</returns>
    procedure InlineMediaIsCleared(SystemId: Guid; FieldNo: Integer): Boolean
    var
        InlineMedia: Codeunit "MDM Inline Media";
    begin
        exit(InlineMedia.IsCleared(SystemId, FieldNo));
    end;

    /// <summary>Clears the per-batch inline media/blob cache.</summary>
    procedure InlineMediaReset()
    var
        InlineMedia: Codeunit "MDM Inline Media";
    begin
        InlineMedia.Reset();
    end;

    /// <summary>Caches inline media content for a source field (materialization path).</summary>
    /// <param name="SystemId">The SystemId of the source record.</param>
    /// <param name="FieldNo">The field number of the media field.</param>
    /// <param name="FileName">The media file name.</param>
    /// <param name="MimeType">The media MIME type.</param>
    /// <param name="ContentBase64">The base64-encoded media content.</param>
    procedure InlineMediaPut(SystemId: Guid; FieldNo: Integer; FileName: Text; MimeType: Text; ContentBase64: Text)
    var
        InlineMedia: Codeunit "MDM Inline Media";
    begin
        InlineMedia.Put(SystemId, FieldNo, FileName, MimeType, ContentBase64);
    end;

    /// <summary>Marks an inline media field as cleared (empty on the source) for the same materialization path.</summary>
    /// <param name="SystemId">The SystemId of the source record.</param>
    /// <param name="FieldNo">The field number of the media field.</param>
    procedure InlineMediaPutCleared(SystemId: Guid; FieldNo: Integer)
    var
        InlineMedia: Codeunit "MDM Inline Media";
    begin
        InlineMedia.PutCleared(SystemId, FieldNo);
    end;

    /// <summary>Drops any cached content/cleared state for a media field (the skip = leave-unchanged transition).</summary>
    /// <param name="SystemId">The SystemId of the source record.</param>
    /// <param name="FieldNo">The field number of the media field.</param>
    procedure InlineMediaClearMediaState(SystemId: Guid; FieldNo: Integer)
    var
        InlineMedia: Codeunit "MDM Inline Media";
    begin
        InlineMedia.ClearMediaState(SystemId, FieldNo);
    end;

    /// <summary>Marks an inline blob field as skipped (over the inline cap) so the transfer keeps the destination blob.</summary>
    /// <param name="SystemId">The SystemId of the source record.</param>
    /// <param name="FieldNo">The field number of the blob field.</param>
    procedure InlineBlobPutSkipped(SystemId: Guid; FieldNo: Integer)
    var
        InlineMedia: Codeunit "MDM Inline Media";
    begin
        InlineMedia.PutBlobSkipped(SystemId, FieldNo);
    end;

    /// <summary>Checks whether an inline blob field was marked skipped (over the inline cap) during materialization.</summary>
    /// <param name="SystemId">The SystemId of the source record.</param>
    /// <param name="FieldNo">The field number of the blob field.</param>
    /// <returns>True if the field was marked skipped; otherwise false.</returns>
    procedure InlineBlobIsSkipped(SystemId: Guid; FieldNo: Integer): Boolean
    var
        InlineMedia: Codeunit "MDM Inline Media";
    begin
        exit(InlineMedia.IsBlobSkipped(SystemId, FieldNo));
    end;

    /// <summary>Reads the source SystemModifiedAt watermark cached during cross-environment materialization.</summary>
    /// <param name="SystemId">The SystemId of the source record.</param>
    /// <param name="ModifiedAt">Returns the cached source SystemModifiedAt.</param>
    /// <returns>True if the watermark was cached; otherwise false.</returns>
    procedure TryGetSourceWatermark(SystemId: Guid; var ModifiedAt: DateTime): Boolean
    var
        SourceWatermark: Codeunit "MDM Source Watermark";
    begin
        exit(SourceWatermark.TryGet(SystemId, ModifiedAt));
    end;

    /// <summary>Returns the registered privacy-notice ID that gates cross-environment synchronization.</summary>
    /// <returns>The privacy-notice ID code.</returns>
    procedure PrivacyNoticeId(): Code[50]
    var
        MDMPrivacyNotice: Codeunit "MDM Privacy Notice";
    begin
        exit(MDMPrivacyNotice.GetPrivacyNoticeId());
    end;

    /// <summary>Returns whether the cross-environment privacy notice is currently approved.</summary>
    /// <returns>True if the notice is approved; otherwise false.</returns>
    procedure PrivacyNoticeIsApproved(): Boolean
    var
        MDMPrivacyNotice: Codeunit "MDM Privacy Notice";
    begin
        exit(MDMPrivacyNotice.IsApproved());
    end;

    /// <summary>Runs the fail-closed transport gate; errors when the privacy notice is not approved.</summary>
    procedure PrivacyNoticeCheckApproved()
    var
        MDMPrivacyNotice: Codeunit "MDM Privacy Notice";
    begin
        MDMPrivacyNotice.CheckApproved();
    end;

    /// <summary>Removes any recorded approval for the cross-env privacy notice, resetting it to Not set.</summary>
    procedure PrivacyNoticeResetApproval()
    var
        PrivacyNoticeApproval: Record "Privacy Notice Approval";
        MDMPrivacyNotice: Codeunit "MDM Privacy Notice";
    begin
        PrivacyNoticeApproval.SetRange(ID, MDMPrivacyNotice.GetPrivacyNoticeId());
        PrivacyNoticeApproval.DeleteAll();
    end;

    /// <summary>Records approval for the cross-env privacy notice (for tests exercising the consent-gated source API).</summary>
    procedure ApproveCrossEnvPrivacyNotice()
    var
        PrivacyNotice: Codeunit "Privacy Notice";
        MDMPrivacyNotice: Codeunit "MDM Privacy Notice";
    begin
        PrivacyNotice.SetApprovalState(MDMPrivacyNotice.GetPrivacyNoticeId(), "Privacy Notice Approval State"::Agreed);
    end;

    var
        MasterDataMgtSubscribers: Codeunit "Master Data Mgt. Subscribers";
        MasterDataManagement: Codeunit "Master Data Management";
}
