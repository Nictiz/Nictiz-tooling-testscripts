<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" version="2.0"
    xmlns="http://hl7.org/fhir"
    xmlns:f="http://hl7.org/fhir"
    xmlns:xs="http://www.w3.org/2001/XMLSchema"
    xmlns:fn="http://www.w3.org/2005/xpath-functions"
    xmlns:nts="http://nictiz.nl/xsl/testscript"
    xmlns:nf="http://www.nictiz.nl/functions"
    exclude-result-prefixes="#all">
    <xsl:output method="xml" indent="yes"/>
    <xsl:strip-space elements="*"/>

    <!-- Fixed, but could be dependant on fhirVersion -->
    <xsl:variable name="simpleDataTypes" as="xs:string*">
        <xsl:choose>
            <xsl:when test="lower-case($fhirVersion) = 'stu3'">
                <xsl:sequence select="('boolean','integer','string','decimal','uri','base64Binary','instant','date','dateTime','time','code','oid','id','markdown','unsignedInt','positiveInt')"/>
            </xsl:when>
            <xsl:when test="lower-case($fhirVersion) = 'r4'">
                <xsl:sequence select="('boolean','integer','string','decimal','uri','url','canonical','base64Binary','instant','date','dateTime','time','code','oid','id','markdown','unsignedInt','positiveInt','uuid')"/>
            </xsl:when>
            <xsl:otherwise>
                <xsl:message terminate="yes">fhirVersion is not set. This parameter is required for generating content asserts.</xsl:message>
            </xsl:otherwise>
        </xsl:choose>
    </xsl:variable>
    <xsl:variable name="complexDataTypes" select="('Annotation','Attachment','Coding','CodeableConcept','Quantity','SimpleQuantity','Distance','Age','Count','Duration','Money','Range','Ratio','Period','SampledData','Identifier','HumanName','Address','ContactPoint','Timing','Signature','Reference','Narrative',(:'Extension',:)'Meta','Dosage')"/>
    <xsl:variable name="dataTypes" select="($simpleDataTypes, $complexDataTypes)"/>

    <xsl:param name="libPath" select="resolve-uri(concat('../StructureDefinitions/', lower-case($fhirVersion)), static-base-uri())"/>


    <xsl:template name="annotateFixture">
        <xsl:param name="fixture" as="element()" required="yes"/>
        <xsl:apply-templates select="$fixture" mode="fixtureMetadata">
            <xsl:with-param name="structureDefinition"
                select="document(concat($libPath, '/', local-name($fixture), '.xml'))" tunnel="yes"/>
        </xsl:apply-templates>
    </xsl:template>

    <!--
        Decorate an element in a FHIR fixture with the following information from the StructureDefinition:
        - nts:dataType: data type as string
        - nts:max: max cardinality as string, may be '*' or 'UNK'
        - nts:elementPath: the path of the element within its resource or complex data type StructureDefinition (as found in
          ElementDefinition.path)
        - nts:fhirPath: the FHIRPath expression to the element in the resource StructureDefintion. This expression
          might use '$_EXP' as a placeholder for selecting a specific instance of a repeating or polymorphic element.
        - nts:descriptionPath: the path to the element in the resource StructureDefintion

        The following parameters are recognized:
        - structureDefintion: the StructureDefinition corresponding with the fixture
        - parent*: the corresponding nts:* variables of the parent element (only if this template is called recursively)
        - parentResourceElementPath: the parent path in the resource StructureDefinition (only if this template is
          called recursively, usually the same as parentElementPath)
        - parentResourceDataType: the data type of the parent path in the resource StructureDefinition (only if this
          template is called recursively)
    -->
    <xsl:template match="f:*" mode="fixtureMetadata">
        <xsl:param name="structureDefinition" required="yes" tunnel="yes"/>
        <xsl:param name="parentElementPath" required="no"/>
        <xsl:param name="parentFhirPath" required="no"/>
        <xsl:param name="parentDescriptionPath" required="no"/>
        <xsl:param name="parentDataType" required="no"/>
        <xsl:param name="parentResourceElementPath" required="no"/>
        <xsl:param name="parentResourceDataType" required="no"/>

        <xsl:param name="keepRepeatedIdentifiers" select="false()" tunnel="yes"/>

        <!-- We need to assume what would be the polymorphicElementPath if the element is indeed polymorphic -->
        <xsl:variable name="polymorphicElementPath">
            <xsl:choose>
                <xsl:when test="string-length($parentResourceDataType) gt 0">
                    <xsl:value-of select="replace(concat($parentElementPath, '.', nf:get-element-base(local-name()), '[x]'), $parentResourceElementPath, $parentResourceDataType,'q')"/>
                </xsl:when>
                <xsl:otherwise>
                    <xsl:value-of select="concat($parentElementPath, '.',  nf:get-element-base(local-name()), '[x]')"/>
                </xsl:otherwise>
            </xsl:choose>
        </xsl:variable>

        <!-- If datatype, overrule structureDefinition -->
        <xsl:variable name="structureDefinition">
            <xsl:choose>
                <xsl:when test="$parentResourceDataType = $complexDataTypes and not($parentResourceDataType = 'Extension')">
                    <xsl:copy-of select="document(concat($libPath, '/', $parentResourceDataType, '.xml'))"/>
                </xsl:when>
                <xsl:otherwise>
                    <xsl:copy-of select="$structureDefinition"/>
                </xsl:otherwise>
            </xsl:choose>
        </xsl:variable>

        <!-- Determine this once and store in variable -->
        <xsl:variable name="isPolymorphic">
            <xsl:choose>
                <xsl:when test="$structureDefinition/f:StructureDefinition/f:snapshot/f:element/@id = $polymorphicElementPath or parent::f:extension or parent::f:modifierExtension">
                    <xsl:value-of select="true()"/>
                </xsl:when>
                <xsl:otherwise>
                    <xsl:value-of select="false()"/>
                </xsl:otherwise>
            </xsl:choose>
        </xsl:variable>

        <xsl:variable name="elementPath">
            <xsl:choose>
                <!-- Base resource -->
                <xsl:when test="string-length($parentElementPath) = 0">
                    <xsl:value-of select="local-name()"/>
                </xsl:when>
                <!-- Complex datatypes aren't included in snapshot, so we find them this way -->
                <xsl:when test="$parentResourceDataType = $complexDataTypes">
                    <!--<xsl:variable name="head">
                        <xsl:variable name="regexReplace">
                            <xsl:call-template name="substring-before-last">
                                <xsl:with-param name="input" select="concat($parentElementPath, '.', local-name())"/>
                                <xsl:with-param name="substr" select="'.'"/>
                            </xsl:call-template>
                        </xsl:variable>
                        <xsl:value-of select="replace($regexReplace,'((\]|\[))','\\$1')"/>
                    </xsl:variable>-->
                    <xsl:value-of select="replace(concat($parentElementPath, '.', local-name()), $parentResourceElementPath, $parentResourceDataType,'q')"/>
                </xsl:when>
                <xsl:when test="self::f:extension or self::f:modifierExtension">Extension</xsl:when>
                <xsl:when test="$isPolymorphic = true()">
                    <xsl:value-of select="$polymorphicElementPath"/>
                </xsl:when>
                <xsl:otherwise>
                    <xsl:value-of select="concat($parentElementPath, '.', local-name())"/>
                </xsl:otherwise>
            </xsl:choose>
        </xsl:variable>

        <xsl:variable name="polymorphicDataType" select="nf:datatype-case(substring-after(local-name(), nf:get-element-base(local-name())))"/>

        <!-- Extract the relevant ElementDefinition from the StructureDefinition -->
        <xsl:variable name="elementDefinition">
            <xsl:choose>
                <xsl:when test="self::f:extension or self::f:modifierExtension or parent::f:extension or parent::f:modifierExtension">
                    <!-- We don't need one -->
                </xsl:when>
                <xsl:when test="$structureDefinition/f:StructureDefinition/f:snapshot/f:element/@id = $elementPath">
                    <xsl:copy-of select="$structureDefinition/f:StructureDefinition/f:snapshot/f:element[@id = $elementPath]"/>
                </xsl:when>
                <xsl:when test="$isPolymorphic = true()">
                    <xsl:copy-of select="$structureDefinition/f:StructureDefinition/f:snapshot/f:element[@id = $polymorphicElementPath]"/>
                </xsl:when>
                <xsl:otherwise>
                    <xsl:message>Could not find ElementDefinition <xsl:value-of select="$elementPath"/></xsl:message>
                    <xsl:message>$parentResourceDataType        - <xsl:value-of select="$parentResourceDataType"/></xsl:message>
                    <xsl:message>$parentDataType                - <xsl:value-of select="$parentDataType"/></xsl:message>
                    <xsl:message>StrucDef.id                    - <xsl:value-of select="concat($structureDefinition/f:StructureDefinition/f:id/@value,'')"/></xsl:message>
                    <xsl:message>$isPolymorphic                 - <xsl:value-of select="$isPolymorphic"/></xsl:message>
                    <xsl:message>$polymorphicElementPath        - <xsl:value-of select="$polymorphicElementPath"/></xsl:message>
                    <xsl:message>$parentResourceElementPath     - <xsl:value-of select="$parentResourceElementPath"/></xsl:message>
                    <xsl:message>$parentElementPath             - <xsl:value-of select="$parentElementPath"/></xsl:message>
                </xsl:otherwise>
            </xsl:choose>
        </xsl:variable>

        <xsl:variable name="dataType">
            <xsl:choose>
                <xsl:when test="self::f:extension or self::f:modifierExtension">Extension</xsl:when>
                <xsl:when test="parent::f:extension or parent::f:modifierExtension">
                    <xsl:value-of select="$polymorphicDataType"/>
                </xsl:when>
                <xsl:when test="$elementDefinition/f:element/f:type/f:code/@value">
                    <xsl:choose>
                        <xsl:when test="count(distinct-values($elementDefinition/f:element/f:type/f:code/@value)) gt 1">
                            <xsl:value-of select="distinct-values($elementDefinition/f:element/f:type/f:code/@value[lower-case(.) = lower-case($polymorphicDataType)])"/>
                        </xsl:when>
                        <xsl:otherwise>
                            <xsl:value-of select="distinct-values($elementDefinition/f:element/f:type/f:code/@value)"/>
                        </xsl:otherwise>
                    </xsl:choose>
                </xsl:when>
                <xsl:when test="$structureDefinition/f:StructureDefinition[f:kind/@value = 'resource'][f:type/@value = $elementPath]">
                    <!-- Suppress message for base resource -->
                </xsl:when>
                <xsl:otherwise>
                    <xsl:message>Could not find datatype <xsl:value-of select="$elementPath"/></xsl:message>
                </xsl:otherwise>
            </xsl:choose>
        </xsl:variable>

        <xsl:variable name="max">
            <xsl:choose>
                <xsl:when test="$elementDefinition/f:element/f:max/@value">
                    <xsl:value-of select="$elementDefinition/f:element/f:max/@value"/>
                </xsl:when>
                <xsl:when test="self::f:extension or self::f:modifierExtension">
                    <xsl:variable name="url" select="@url"/>
                    <xsl:choose>
                        <xsl:when test="preceding-sibling::*[@url = $url] or following-sibling::*[@url = $url]">
                            <xsl:value-of select="'*'"/>
                        </xsl:when>
                        <xsl:otherwise>UNK</xsl:otherwise>
                    </xsl:choose>
                </xsl:when>
                <xsl:when test="parent::f:extension or parent::f:modifierExtension">1</xsl:when>
                <xsl:otherwise>
                    <xsl:message>Could not find max cardinality - <xsl:value-of select="$elementPath"/></xsl:message>
                </xsl:otherwise>
            </xsl:choose>
        </xsl:variable>

        <xsl:variable name="fhirPath">
            <xsl:choose>
                <xsl:when test="string-length($parentFhirPath) = 0">
                    <xsl:value-of select="local-name()"/>
                </xsl:when>
                <xsl:otherwise>
                    <xsl:variable name="addition">
                        <xsl:choose>
                            <xsl:when test="self::f:extension">
                                <xsl:value-of select="concat(local-name(), '(''', @url, ''')')"/>
                            </xsl:when>
                            <xsl:when test="self::f:modifierExtension">
                                <xsl:value-of select="concat(local-name(), '.where(url = ''', @url, ''')')"/>
                            </xsl:when>
                            <xsl:when test="$isPolymorphic = true() and not($dataType = 'Extension')">
                                <xsl:value-of select="concat(nf:get-element-base(local-name()), '.ofType(', $dataType, ')')"/>
                            </xsl:when>
                            <xsl:otherwise>
                                <xsl:value-of select="local-name()"/>
                            </xsl:otherwise>
                        </xsl:choose>
                        <xsl:if test="$max = '*'">
                            <xsl:value-of select="'.where({$_EXPR})'"/>
                        </xsl:if>
                    </xsl:variable>

                    <xsl:choose>
                        <xsl:when test="contains($parentFhirPath, '{$_EXPR}')">
                            <xsl:variable name="addition">
                                <xsl:choose>
                                    <xsl:when test="contains($addition, '{$_EXPR}')">
                                        <xsl:value-of select="$addition"/>
                                    </xsl:when>
                                    <xsl:otherwise>
                                        <xsl:value-of select="concat($addition, '.{$_EXPR}')"/>
                                    </xsl:otherwise>
                                </xsl:choose>
                            </xsl:variable>
                            <xsl:value-of select="replace($parentFhirPath, '{$_EXPR}', $addition, 'q')"/>
                        </xsl:when>
                        <xsl:otherwise>
                            <xsl:value-of select="concat($parentFhirPath, '.', $addition)"/>
                        </xsl:otherwise>
                    </xsl:choose>
                </xsl:otherwise>
            </xsl:choose>
        </xsl:variable>
        <xsl:variable name="descriptionPath">
            <xsl:choose>
                <xsl:when test="string-length($parentDescriptionPath) = 0">
                    <xsl:value-of select="local-name()"/>
                </xsl:when>
                <!-- Leaving this here for refactoring purposes, should be improved -->
                <xsl:when test="self::f:extension or self::f:modifierExtension">
                    <xsl:value-of select="concat($parentDescriptionPath, '.', local-name(), '(''', @url, ''')')"/>
                </xsl:when>
                <xsl:otherwise>
                    <xsl:value-of select="concat($parentDescriptionPath, '.', local-name())"/>
                </xsl:otherwise>
            </xsl:choose>
        </xsl:variable>

        <xsl:choose>
            <xsl:when test="not($keepRepeatedIdentifiers) and $dataType = 'Identifier' and preceding-sibling::*[local-name() = fn:current()/local-name()]">
                <xsl:message>Double Identifier detected: <xsl:value-of select="$elementPath"/> - Please check if this is a specific use case or not. If yes, it should be added to generateAsserts</xsl:message>
            </xsl:when>
            <xsl:otherwise>
                <xsl:copy>
                    <xsl:apply-templates select="@*" mode="#current"/>
                    <xsl:attribute name="nts:dataType" select="$dataType"/>
                    <xsl:attribute name="nts:max" select="$max"/>
                    <xsl:attribute name="nts:elementPath" select="$elementPath"/>
                    <xsl:attribute name="nts:fhirPath" select="$fhirPath"/>
                    <xsl:attribute name="nts:descriptionPath" select="$descriptionPath"/>

                    <xsl:if test="not($dataType = 'Narrative')">
                        <xsl:apply-templates select="node()" mode="#current">
                            <xsl:with-param name="parentElementPath" select="$elementPath"/>
                            <xsl:with-param name="parentFhirPath" select="$fhirPath"/>
                            <xsl:with-param name="parentDescriptionPath" select="$descriptionPath"/>
                            <xsl:with-param name="parentDataType" select="$dataType"/>
                            <xsl:with-param name="parentResourceElementPath">
                                <xsl:choose>
                                    <xsl:when test="$dataType = $complexDataTypes">
                                        <xsl:value-of select="$elementPath"/>
                                    </xsl:when>
                                    <xsl:otherwise>
                                        <xsl:value-of select="$parentElementPath"/>
                                    </xsl:otherwise>
                                </xsl:choose>
                            </xsl:with-param>
                            <xsl:with-param name="parentResourceDataType">
                                <xsl:choose>
                                    <xsl:when test="$dataType = $complexDataTypes">
                                        <xsl:value-of select="$dataType"/>
                                    </xsl:when>
                                    <xsl:otherwise>
                                        <xsl:value-of select="$parentDataType"/>
                                    </xsl:otherwise>
                                </xsl:choose>
                            </xsl:with-param>
                        </xsl:apply-templates>
                    </xsl:if>
                </xsl:copy>
            </xsl:otherwise>
        </xsl:choose>
    </xsl:template>

    <xsl:template match="node()|@*" mode="fixtureMetadata">
        <xsl:copy>
            <xsl:apply-templates select="node()|@*" mode="#current"/>
        </xsl:copy>
    </xsl:template>

    <!-- Cut off the data type from an element name in a fixture. -->
    <xsl:function name="nf:get-element-base" as="xs:string">
        <xsl:param name="localName"/>
        <xsl:variable name="output">
            <xsl:analyze-string select="$localName" regex="^[a-zA-Z][a-z]+(([A-Z][a-z]+)+)">
                <xsl:matching-substring>
                    <xsl:value-of select="substring-before($localName, regex-group(1))"/>
                    <xsl:choose>
                        <xsl:when test="index-of($dataTypes, regex-group(1), 'http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive') gt 0"/>
                        <xsl:otherwise>
                            <xsl:value-of select="nf:get-element-base(regex-group(1))"/>
                        </xsl:otherwise>
                    </xsl:choose>
                </xsl:matching-substring>
            </xsl:analyze-string>
        </xsl:variable>

        <!-- Always return _something_ -->
        <xsl:choose>
            <xsl:when test="string-length($output) gt 0">
                <xsl:value-of select="$output"/>
            </xsl:when>
            <xsl:otherwise>
                <xsl:value-of select="$localName"/>
            </xsl:otherwise>
        </xsl:choose>
    </xsl:function>

    <!-- Convert a datatype with arbitrary casing to the correct case. -->
    <xsl:function name="nf:datatype-case" as="xs:string">
        <xsl:param name="dataType"/>
        <xsl:choose>
            <xsl:when test="string-length($dataType) gt 0">
                <xsl:variable name="indices" select="fn:index-of($dataTypes, $dataType, 'http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive')"/>
                <xsl:choose>
                    <xsl:when test="count($indices) = 1">
                        <xsl:value-of select="$dataTypes[$indices]"/>
                    </xsl:when>
                    <xsl:otherwise>
                        <xsl:message select="concat('Encountered unknown datatype ', $dataType)"/>
                        <xsl:value-of select="$dataType"/>
                    </xsl:otherwise>
                </xsl:choose>
            </xsl:when>
            <xsl:otherwise>
                <xsl:value-of select="$dataType"/>
            </xsl:otherwise>
        </xsl:choose>
    </xsl:function>

</xsl:stylesheet>
