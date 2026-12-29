// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance;

enum 11749 "EET Service Error CZL"
{
    Access = Internal;
    Extensible = false;

    // Enum ordinals are internal identifiers, not the error codes of the service.
    value(0; Unknown)
    {
        Caption = 'Unknown';
    }
    value(1; "Temporary Technical Error")
    {
        Caption = 'Temporary Technical Error';
    }
    value(2; "Verification Succeeded")
    {
        Caption = 'Verification Succeeded';
    }
    value(3; "Invalid XML Encoding")
    {
        Caption = 'Invalid XML Encoding';
    }
    value(4; "XML Schema Validation Failed")
    {
        Caption = 'XML Schema Validation Failed';
    }
    value(5; "Invalid SOAP Signature")
    {
        Caption = 'Invalid SOAP Signature';
    }
    value(6; "Invalid Taxpayer ID Structure")
    {
        Caption = 'Invalid Taxpayer ID Structure';
    }
    value(7; "Message Too Large")
    {
        Caption = 'Message Too Large';
    }
    value(8; "Technical or Data Error")
    {
        Caption = 'Technical or Data Error';
    }
}