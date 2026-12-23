codeunit 139010 "ADCS Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [ADCS] [UT]
    end;

    var
        Assert: Codeunit Assert;
        LoginNoInputNodeErrorInputTxt: Label '<ADCS><Header UseCaseCode="LOGIN" RunReturn="0"/></ADCS>', Locked = true;
        LoginNoInputNodeErrorOutputTxt: Label '<ADCS><Header UseCaseCode="LOGIN" RunReturn="0"><Comment>No input Node found.</Comment></Header></ADCS>', Locked = true;
        IncorrectValueReturnedErr: Label 'Incorrect value returned.';
        LoginErrorWithDeclarationOutputTxt: Label '<?xml version="1.0" encoding="utf-8"?><ADCS><Header UseCaseCode="LOGIN" RunReturn="0" Custom="a&amp;b&lt;c&gt;d&quot;e''f"><Comment>No input Node found.</Comment></Header></ADCS>', Locked = true;
        HelloWithCustomAttributeInputTxt: Label '<?xml version="1.0" encoding="utf-8"?><ADCS><Header UseCaseCode="HELLO" Custom="a&amp;b&lt;c&gt;d&quot;e''f" /></ADCS>', Locked = true;
        LoginWithCustomAttributeOutputTxt: Label '<ADCS><Header UseCaseCode="LOGIN" Custom="a&amp;b&lt;c&gt;d&quot;e''f" StackCode="" RunReturn="0" FormTypeOpt="Card" NoOfLines="4" InputIsHidden="0"><Comment /><Functions><Function>ESC</Function></Functions></Header><Lines><Header><Field Type="Text" MaxLen="7">Welcome</Field></Header><Body><Field FieldID="1" Type="Input" MaxLen="20" Descrip="User ID" /><Field FieldID="2" Type="OutPut" MaxLen="30" Descrip="Password" /></Body></Lines></ADCS>', Locked = true;
        UnexpectedOutputErr: Label 'The ADCS web service response is not identical to the expected response.';
        StringLengthExceededErr: Label 'StringLengthExceeded', Locked = true;

    [Test]
    [Scope('OnPrem')]
    procedure TestLoginMiniformWithMissingHeader()
    var
        ADCSWS: Codeunit "ADCS WS";
        WideIn: Text;
    begin
        WideIn := '<?xml version=''1.0'' encoding="utf-8" ?><ADCS></ADCS>';

        asserterror ADCSWS.ProcessDocument(WideIn);
        Assert.IsTrue(GetLastErrorText = 'The Node does not exist.', 'Unexpected error message: ' + GetLastErrorText);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TestLoginMiniformWithMissingUseCase()
    var
        ADCSWS: Codeunit "ADCS WS";
        WideIn: Text;
    begin
        WideIn := '<?xml version=''1.0'' encoding="utf-8" ?><ADCS><Header InvalidNode="HELLO" /></ADCS>';

        asserterror ADCSWS.ProcessDocument(WideIn);
        Assert.ExpectedErrorCannotFind(Database::"Miniform Header");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TestLoginMiniform()
    var
        ADCSWS: Codeunit "ADCS WS";
        WideIn: Text;
        WideOut: Text;
    begin
        WideIn := HelloInputText();
        WideOut := LoginOutputText();

        ADCSWS.ProcessDocument(WideIn);

        VerifyXmlInputOutput(WideIn, WideOut);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TestLoginMiniformGerman()
    var
        ADCSWS: Codeunit "ADCS WS";
        WideIn: Text;
        WideOut: Text;
        TempLanguage: Integer;
    begin
        WideIn := HelloInputText();
        WideOut := LoginOutputText();

        // Switch to German
        TempLanguage := GlobalLanguage;
        GlobalLanguage(1031);

        ADCSWS.ProcessDocument(WideIn);

        // Revert language
        GlobalLanguage(TempLanguage);

        VerifyXmlInputOutput(WideIn, WideOut);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TestADCSUserCalculatePasswordOnSetPassword()
    var
        ADCSUser: Record "ADCS User";
        UserName: Text[50];
        ClearTextPassword: Text[250];
    begin
        ADCSUser.Init();
        ClearTextPassword := CopyStr(Format(CreateGuid()), 1, 30);
        UserName := CopyStr('USER.' + ClearTextPassword, 1, MaxStrLen(ADCSUser.Name));
        ADCSUser.Name := UserName;
        ADCSUser.Password := ClearTextPassword;
        ADCSUser.Validate(Password);
        ADCSUser.Insert(true);

        Assert.AreEqual(ADCSUser.CalculatePassword(CopyStr(ClearTextPassword, 1, 30)), ADCSUser.Password, 'Unexpected password value');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TestADCSUserCalculatePasswordOnChangePassword()
    var
        ADCSUser: Record "ADCS User";
        UserName: Text[50];
        ClearTextPassword: Text[250];
        FirstPassword: Text[250];
    begin
        ADCSUser.Init();
        ClearTextPassword := CopyStr(Format(CreateGuid()), 1, 27);
        UserName := CopyStr('USER.' + ClearTextPassword, 1, 50);
        ADCSUser.Name := UserName;
        ADCSUser.Password := CopyStr('ONE' + ClearTextPassword, 1, MaxStrLen(ADCSUser.Password));
        ADCSUser.Validate(Password);
        ADCSUser.Insert(true);

        FirstPassword := ADCSUser.Password;

        ClearTextPassword := 'TWO' + ClearTextPassword;
        ADCSUser.Password := CopyStr(ClearTextPassword, 1, MaxStrLen(ADCSUser.Password));
        ADCSUser.Validate(Password);
        ADCSUser.Modify(true);

        Assert.AreNotEqual(FirstPassword, ADCSUser.Password, 'Unexpected password value');
        Assert.AreEqual(ADCSUser.CalculatePassword(CopyStr(ClearTextPassword, 1, 30)), ADCSUser.Password, 'Unexpected password value');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TestADCSUserRenameFail()
    var
        ADCSUser: Record "ADCS User";
        UserNameSfx: Text[50];
    begin
        UserNameSfx := Format(CreateGuid());
        ADCSUser.Init();
        ADCSUser.Name := CopyStr('USER1.' + UserNameSfx, 1, MaxStrLen(ADCSUser.Name));
        ADCSUser.Password := 'MyPassword';
        ADCSUser.Insert();

        asserterror ADCSUser.Rename(CopyStr('USER2.' + UserNameSfx, 1, MaxStrLen(ADCSUser.Name)));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure LoginMiniformError()
    var
        ADCSWS: Codeunit "ADCS WS";
        WideIn: Text;
    begin
        // [SCENARIO 375826] Send LOGIN header without details and get Error response. No error thrown
        WideIn := LoginNoInputNodeErrorInputTxt;

        ADCSWS.ProcessDocument(WideIn);

        VerifyXmlInputOutput(WideIn, LoginNoInputNodeErrorOutputTxt);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure GetFunctionKeyForLongInputValue()
    var
        ADCSCommunication: Codeunit "ADCS Communication";
        InputValue: Text[250];
    begin
        // [SCENARIO 381268] GetFunctionKey returns 0 when InputValue has max allowed length
        InputValue := PadStr('', MaxStrLen(InputValue), '0');
        Assert.AreEqual(0, ADCSCommunication.GetFunctionKey('', InputValue), IncorrectValueReturnedErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure GetFunctionKeyForExistingFunctionGroup()
    var
        MiniformFunctionGroup: Record "Miniform Function Group";
        MiniformFunction: Record "Miniform Function";
        ADCSCommunication: Codeunit "ADCS Communication";
    begin
        // [SCENARIO 381268] GetFunctionKey returns KeyDef of MiniformFunctionGroup when FunctionKey exists
        MiniformFunctionGroup.Init();
        MiniformFunctionGroup.Code := PadStr('', MaxStrLen(MiniformFunctionGroup.Code), '0');
        MiniformFunctionGroup.KeyDef := 2;
        MiniformFunctionGroup.Insert();
        MiniformFunction.Init();
        MiniformFunction."Miniform Code" := PadStr('', MaxStrLen(MiniformFunction."Miniform Code"), '0');
        MiniformFunction."Function Code" := MiniformFunctionGroup.Code;
        MiniformFunction.Insert();
        Assert.AreEqual(
          MiniformFunctionGroup.KeyDef,
          ADCSCommunication.GetFunctionKey(MiniformFunction."Miniform Code", MiniformFunctionGroup.Code),
          IncorrectValueReturnedErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure LoginMiniformErrorKeepsXmlDeclarationAndEscaping()
    var
        ADCSWS: Codeunit "ADCS WS";
        WideIn: Text;
    begin
        // [SCENARIO] An error response preserves the request's XML declaration and escaping.
        // [GIVEN] An indented request with a declaration, escaped characters and no input.
        WideIn := LoginErrorWithDeclarationIndentedInputText();

        // [WHEN] The handheld submits the request.
        ADCSWS.ProcessDocument(WideIn);

        // [THEN] The compact response retains the declaration and escaped attribute.
        Assert.AreEqual(LoginErrorWithDeclarationOutputTxt, WideIn, UnexpectedOutputErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure LoginMiniformErrorExactOutput()
    var
        ADCSWS: Codeunit "ADCS WS";
        WideIn: Text;
    begin
        // [SCENARIO] A login error does not introduce an XML declaration.
        // [GIVEN] A login request without an input node or declaration.
        WideIn := LoginNoInputNodeErrorInputTxt;

        // [WHEN] The handheld submits the request.
        ADCSWS.ProcessDocument(WideIn);

        // [THEN] Only the expected error comment is added.
        Assert.AreEqual(
          '<ADCS><Header UseCaseCode="LOGIN" RunReturn="0"><Comment>No input Node found.</Comment></Header></ADCS>', WideIn, UnexpectedOutputErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure LoginMiniformExactOutput()
    var
        ADCSWS: Codeunit "ADCS WS";
        WideIn: Text;
        TempLanguage: Integer;
    begin
        // [SCENARIO] The login miniform preserves the handheld's wire format.
        // [GIVEN] A HELLO request with an escaped custom header attribute.
        WideIn := HelloWithCustomAttributeInputTxt;
        TempLanguage := GlobalLanguage;
        GlobalLanguage(1033);

        // [WHEN] The handheld requests the login miniform.
        ADCSWS.ProcessDocument(WideIn);

        // [THEN] Attribute order, escaping and self-closing elements match the original response.
        GlobalLanguage(TempLanguage);
        Assert.AreEqual(LoginWithCustomAttributeOutputTxt, WideIn, UnexpectedOutputErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SaveShorterXMLinOverLongerXMLin()
    var
        MiniformHeader: Record "Miniform Header";
        LongXmlDocument: XmlDocument;
        ShortXmlDocument: XmlDocument;
        LoadedXmlDocument: XmlDocument;
        LoadedRootElement: XmlElement;
        XmlWriteOptions: XmlWriteOptions;
        LoadedText: Text;
    begin
        // [SCENARIO] Saving a shorter request leaves no trailing data in XMLin.
        // [GIVEN] The miniform already holds a longer request.
        XmlDocument.ReadFrom('<ADCS><Header UseCaseCode="PICK" StackCode="MAINMENU|PICKLIST|PICKLINES" RunReturn="0"><Input>LONG VALUE</Input></Header></ADCS>', LongXmlDocument);
        XmlDocument.ReadFrom('<ADCS><Header UseCaseCode="PICK" StackCode="" RunReturn="1" /></ADCS>', ShortXmlDocument);
        MiniformHeader.SaveXMLin(LongXmlDocument);

        // [WHEN] A shorter request replaces it on the same record.
        MiniformHeader.SaveXMLin(ShortXmlDocument);

        // [THEN] Only the shorter request is loaded.
        MiniformHeader.LoadXMLin(LoadedXmlDocument);
        LoadedXmlDocument.GetRoot(LoadedRootElement);
        XmlWriteOptions.PreserveWhitespace(true);
        LoadedRootElement.WriteTo(XmlWriteOptions, LoadedText);
        Assert.AreEqual('<ADCS><Header UseCaseCode="PICK" StackCode="" RunReturn="1" /></ADCS>', LoadedText, 'The XMLin BLOB must contain only the last saved request.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure RunPreviousMiniformRejectsOverlongCode()
    var
        ADCSCommunication: Codeunit "ADCS Communication";
        Document: XmlDocument;
    begin
        // [SCENARIO] The length limit applies to the popped code, not the entire stack.
        // [GIVEN] A stack ending in a 21-character miniform code.
        XmlDocument.ReadFrom('<ADCS><Header StackCode="MAINMENU|123456789012345678901" RunReturn="0" /></ADCS>', Document);

        // [WHEN] The previous miniform is requested.
        asserterror ADCSCommunication.RunPreviousMiniform(Document);

        // [THEN] The code overflows before a lookup of its 20-character prefix.
        Assert.ExpectedErrorCode(StringLengthExceededErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure RunPreviousMiniformLooksUpFullLengthCode()
    var
        ADCSCommunication: Codeunit "ADCS Communication";
        Document: XmlDocument;
    begin
        // [SCENARIO] A full-length miniform code is accepted even on a longer stack.
        // [GIVEN] A stack ending in a nonexistent 20-character miniform code.
        XmlDocument.ReadFrom('<ADCS><Header StackCode="MAINMENU|12345678901234567890" RunReturn="0" /></ADCS>', Document);

        // [WHEN] The previous miniform is requested.
        asserterror ADCSCommunication.RunPreviousMiniform(Document);

        // [THEN] The lookup is reached with the entire code.
        Assert.ExpectedErrorCannotFind(Database::"Miniform Header", '12345678901234567890');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure EncodeMiniFormRejectsOverlongHeaderAttributes()
    var
        MiniformHeader: Record "Miniform Header";
        ADCSCommunication: Codeunit "ADCS Communication";
        Document: XmlDocument;
        OverlongText: Text;
    begin
        // [SCENARIO] Copied custom attributes have the same length limits as named attributes.
        // [GIVEN] A 251-character attribute name or value.
        OverlongText := PadStr('', 251, 'X');

        // [WHEN] The encoder copies an oversized name.
        XmlDocument.ReadFrom('<ADCS><Header ' + OverlongText + '="X" /></ADCS>', Document);
        asserterror ADCSCommunication.EncodeMiniForm(MiniformHeader, '', Document, 0, '', '');
        // [THEN] The name is rejected rather than truncated.
        Assert.ExpectedErrorCode(StringLengthExceededErr);

        // [WHEN] The encoder copies an oversized value.
        XmlDocument.ReadFrom('<ADCS><Header Custom="' + OverlongText + '" /></ADCS>', Document);
        asserterror ADCSCommunication.EncodeMiniForm(MiniformHeader, '', Document, 0, '', '');
        // [THEN] The value is rejected rather than truncated.
        Assert.ExpectedErrorCode(StringLengthExceededErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure LoginPreservesFullLengthHeaderAttribute()
    var
        ADCSWS: Codeunit "ADCS WS";
        ADCSCommunication: Codeunit "ADCS Communication";
        Document: XmlDocument;
        HeaderNode: XmlNode;
        AttributeName: Text[250];
        AttributeValue: Text[250];
        WideIn: Text;
    begin
        // [SCENARIO] The login handler receives a full-length Unicode attribute through XMLin.
        // [GIVEN] A custom name and value at the limit, including a character outside the OEM code page.
        AttributeName := PadStr('', MaxStrLen(AttributeName), 'X');
        AttributeValue := PadStr('', MaxStrLen(AttributeValue), 'Y');
        AttributeValue[1] := 28450;
        WideIn := '<?xml version="1.0" encoding="utf-8"?><ADCS><Header UseCaseCode="HELLO" ' + AttributeName + '="' + AttributeValue + '" /></ADCS>';

        // [WHEN] The handheld requests the login miniform.
        ADCSWS.ProcessDocument(WideIn);

        // [THEN] The login response contains the complete custom attribute, not an echoed error request.
        XmlDocument.ReadFrom(WideIn, Document);
        Document.SelectSingleNode('/ADCS/Header', HeaderNode);
        Assert.AreEqual('LOGIN', ADCSCommunication.GetNodeAttribute(HeaderNode, 'UseCaseCode'), UnexpectedOutputErr);
        Assert.AreEqual(AttributeValue, ADCSCommunication.GetNodeAttribute(HeaderNode, AttributeName), UnexpectedOutputErr);
    end;

    local procedure VerifyXmlNodesAreEqual(Expected: XmlNode; Actual: XmlNode): Boolean
    var
        ExpectedChildren: XmlNodeList;
        ActualChildren: XmlNodeList;
        ExpectedChild: XmlNode;
        ActualChild: XmlNode;
        Index: Integer;
    begin
        if Expected.IsXmlElement() <> Actual.IsXmlElement() then
            exit(false);

        if not Expected.IsXmlElement() then
            exit(VerifyXmlValuesAreDefined(Expected, Actual));

        if Expected.AsXmlElement().Name() <> Actual.AsXmlElement().Name() then
            exit(false);

        if not VerifyXmlAttributesAreEqual(Expected.AsXmlElement(), Actual.AsXmlElement()) then
            exit(false);

        ExpectedChildren := Expected.AsXmlElement().GetChildNodes();
        ActualChildren := Actual.AsXmlElement().GetChildNodes();
        if ExpectedChildren.Count() <> ActualChildren.Count() then
            exit(false);

        for Index := 1 to ExpectedChildren.Count() do begin
            ExpectedChildren.Get(Index, ExpectedChild);
            ActualChildren.Get(Index, ActualChild);
            if not VerifyXmlNodesAreEqual(ExpectedChild, ActualChild) then
                exit(false);
        end;
        exit(true);
    end;

    local procedure VerifyXmlAttributesAreEqual(Expected: XmlElement; Actual: XmlElement): Boolean
    var
        ExpectedAttribute: XmlAttribute;
        ActualAttribute: XmlAttribute;
    begin
        if Expected.Attributes().Count() <> Actual.Attributes().Count() then
            exit(false);

        foreach ExpectedAttribute in Expected.Attributes() do begin
            if not Actual.Attributes().Get(ExpectedAttribute.Name(), ActualAttribute) then
                exit(false);

            // We don't validate the localized values
            if (ExpectedAttribute.Name() <> 'MaxLen') and (ExpectedAttribute.Name() <> 'Descrip') then
                if ExpectedAttribute.Value() <> ActualAttribute.Value() then
                    exit(false);
        end;
        exit(true);
    end;

    local procedure VerifyXmlValuesAreDefined(Expected: XmlNode; Actual: XmlNode): Boolean
    begin
        if Expected.IsXmlText() <> Actual.IsXmlText() then
            exit(false);

        if not Expected.IsXmlText() then
            exit(true);

        // Values are localized, we only verify that they are there
        exit((Expected.AsXmlText().Value() = '') = (Actual.AsXmlText().Value() = ''));
    end;

    local procedure LoginErrorWithDeclarationIndentedInputText(): Text
    var
        CRLF: Text[2];
    begin
        CRLF[1] := 13;
        CRLF[2] := 10;
        exit(
          '<?xml version=''1.0'' encoding="utf-8" ?>' + CRLF +
          '<ADCS>' + CRLF +
          '  <Header UseCaseCode="LOGIN" RunReturn="0" Custom="a&amp;b&lt;c&gt;d&quot;e''f">' + CRLF +
          '    <Comment>Old</Comment>' + CRLF +
          '  </Header>' + CRLF +
          '</ADCS>');
    end;

    local procedure HelloInputText(): Text
    begin
        exit('<?xml version=''1.0'' encoding="utf-8" ?><ADCS><Header UseCaseCode="HELLO" /></ADCS>');
    end;

    local procedure LoginOutputText(): Text
    var
        WideOut: Text;
    begin
        WideOut := '<ADCS>';
        WideOut :=
          WideOut + '<Header UseCaseCode="LOGIN" StackCode="" RunReturn="0" FormTypeOpt="Card" NoOfLines="4" InputIsHidden="0">';
        WideOut := WideOut + '<Comment/><Functions><Function>ESC</Function></Functions></Header>';
        WideOut := WideOut + '<Lines><Header><Field Type="Text" MaxLen="7">Welcome</Field></Header><Body>';
        WideOut := WideOut + '<Field FieldID="1" Type="Input" MaxLen="20" Descrip="User ID"/>';
        WideOut := WideOut + '<Field FieldID="2" Type="OutPut" MaxLen="30" Descrip="Password"/>';
        WideOut := WideOut + '</Body></Lines></ADCS>';
        exit(WideOut);
    end;

    local procedure VerifyXmlInputOutput(InputXml: Text; OutputXml: Text)
    var
        InputXmlDocument: XmlDocument;
        OutputXmlDocument: XmlDocument;
        InputRootElement: XmlElement;
        OutputRootElement: XmlElement;
    begin
        XmlDocument.ReadFrom(InputXml, InputXmlDocument);
        XmlDocument.ReadFrom(OutputXml, OutputXmlDocument);
        InputXmlDocument.GetRoot(InputRootElement);
        OutputXmlDocument.GetRoot(OutputRootElement);

        Assert.IsTrue(
          VerifyXmlNodesAreEqual(OutputRootElement.AsXmlNode(), InputRootElement.AsXmlNode()),
          StrSubstNo('Expected<%1>, Actual<%2>', OutputXml, InputXml));
    end;
}

