<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns="http://hl7.org/fhir" xmlns:f="http://hl7.org/fhir"
    xmlns:nts="http://nictiz.nl/xsl/testscript" exclude-result-prefixes="#all">
    <xsl:import href="_fixtureMetadata.xsl"/>
    <xsl:param name="minimumMode" select="''"/>
    <xsl:param name="fhirVersion" required="yes"/>
    <xsl:variable name="instruction" select="'http://fhir.interoplab.eu/fhir/StructureDefinition/Interoplab-CL-ext-minimumId-'"/>

    <xsl:param name="referenceRoot" select="''"/>

    <xsl:template name="generateRequestedFixtures">
        <xsl:for-each select="/requests/fixture">
            <xsl:variable name="path" select="string(@path)"/>
            <xsl:variable name="relative" select="substring-after($path, 'minimum/generated/')"/>
            <xsl:variable name="mode" select="substring-before($relative, '/')"/>
            <xsl:variable name="source" select="substring-after($relative, '/')"/>
            <xsl:if test="not($mode = ('checkcontent','fullcomparison')) or
                          not(ends-with($source,'.xml')) or tokenize($source,'/') = ('', '.', '..') or matches($source,'[:\\?#%;]')">
                <xsl:message terminate="yes">Invalid generated minimum fixture path: <xsl:value-of select="$path"/></xsl:message>
            </xsl:if>
            <xsl:variable name="destination" select="resolve-uri(iri-to-uri($path), $referenceRoot)"/>
            <xsl:if test="not(doc-available($destination))">
                <xsl:variable name="input" select="resolve-uri(iri-to-uri($source), $referenceRoot)"/>
                <xsl:if test="not(doc-available($input))">
                    <xsl:message terminate="yes">Missing minimumId source fixture: <xsl:value-of select="$source"/></xsl:message>
                </xsl:if>
                <xsl:result-document href="{$destination}">
                    <xsl:apply-templates select="doc($input)">
                        <xsl:with-param name="mode" select="$mode"/>
                    </xsl:apply-templates>
                </xsl:result-document>
            </xsl:if>
        </xsl:for-each>
    </xsl:template>

    <xsl:template match="/">
        <xsl:param name="mode" select="$minimumMode"/>
        <xsl:if test="not(f:*) or not(lower-case($fhirVersion) = ('stu3','r4'))">
            <xsl:message terminate="yes">Minimum fixture generation requires a STU3 or R4 FHIR XML resource.</xsl:message>
        </xsl:if>
        <xsl:if test=".//nts:includeFixture">
            <xsl:message terminate="yes">Resolve nts:includeFixture before generating a minimum fixture.</xsl:message>
        </xsl:if>
        <xsl:variable name="typed">
            <xsl:call-template name="annotateFixture">
                <xsl:with-param name="fixture" select="*"/>
                <xsl:with-param name="keepRepeatedIdentifiers" select="$mode = 'fullcomparison'" tunnel="yes"/>
            </xsl:call-template>
        </xsl:variable>
        <xsl:choose>
            <xsl:when test="$mode = 'checkcontent'">
                <xsl:variable name="minimum">
                    <xsl:apply-templates select="$typed/*" mode="checkcontent">
                        <xsl:with-param name="comparisonMode" select="$mode" tunnel="yes"/>
                    </xsl:apply-templates>
                </xsl:variable>
                <xsl:apply-templates select="$minimum/*" mode="distinctChecks"/>
            </xsl:when>
            <xsl:when test="$mode = 'fullcomparison'">
                <xsl:apply-templates select="$typed/*" mode="fullcomparison">
                    <xsl:with-param name="comparisonMode" select="$mode" tunnel="yes"/>
                </xsl:apply-templates>
            </xsl:when>
            <xsl:otherwise><xsl:message terminate="yes">Unknown minimum fixture mode.</xsl:message></xsl:otherwise>
        </xsl:choose>
    </xsl:template>

    <xsl:template match="f:*[parent::f:contained or parent::f:resource or parent::f:outcome][matches(local-name(),'^[A-Z]')]"
                  mode="fixtureMetadata">
        <xsl:next-match>
            <xsl:with-param name="structureDefinition" select="document(concat($libPath,'/',local-name(),'.xml'))" tunnel="yes"/>
            <xsl:with-param name="parentElementPath" select="''"/>
            <xsl:with-param name="parentFhirPath" select="''"/>
            <xsl:with-param name="parentDescriptionPath" select="''"/>
            <xsl:with-param name="parentDataType" select="''"/>
            <xsl:with-param name="parentResourceElementPath" select="''"/>
            <xsl:with-param name="parentResourceDataType" select="''"/>
        </xsl:next-match>
    </xsl:template>

    <xsl:template name="flag">
        <xsl:param name="name" select="'exists'"/>
        <extension url="{concat($instruction,$name)}"><valueBoolean value="true"/></extension>
    </xsl:template>

    <xsl:template match="f:*" mode="checkcontent fullcomparison">
        <xsl:copy copy-namespaces="no">
            <xsl:copy-of select="@url | @value"/>
            <xsl:call-template name="optional-extension"/>
            <xsl:apply-templates select="f:*" mode="#current"/>
        </xsl:copy>
    </xsl:template>

    <xsl:template name="optional-extension">
        <xsl:if test="parent::f:extension[@url='http://nictiz.nl/fhir/StructureDefinition/code-specification'] and starts-with(local-name(),'value')">
            <xsl:call-template name="flag"><xsl:with-param name="name" select="'optional'"/></xsl:call-template>
        </xsl:if>
    </xsl:template>

    <!-- Logical ids and generated narrative do not identify expected scenario content. -->
    <xsl:template match="f:*/f:id[parent::*[matches(local-name(),'^[A-Z]')]] |
                         f:*/f:text[parent::*[matches(local-name(),'^[A-Z]')]]" mode="checkcontent fullcomparison" priority="3"/>

    <xsl:template match="f:*[@value]" mode="checkcontent">
        <xsl:copy copy-namespaces="no">
            <xsl:choose>
                <!-- UCUM annotations can vary between otherwise equivalent codes. -->
                <xsl:when test="self::f:code and ../@nts:dataType='Quantity' and contains(@value,'{') and contains(@value,'}')">
                    <xsl:call-template name="flag"><xsl:with-param name="name" select="'existsWithValue'"/></xsl:call-template>
                </xsl:when>
                <xsl:when test="@nts:dataType=('boolean','integer','decimal','code') or
                                (@nts:dataType=('uri','canonical') and ../@nts:dataType=('Coding','Quantity','Meta'))">
                    <xsl:copy-of select="@value"/>
                </xsl:when>
                <xsl:otherwise>
                    <xsl:call-template name="flag">
                        <xsl:with-param name="name" select="if (@nts:dataType='string' and not(../@nts:dataType=('Coding','Quantity','Attachment'))) then 'existsWithValue' else 'exists'"/>
                    </xsl:call-template>
                </xsl:otherwise>
            </xsl:choose>
            <xsl:call-template name="optional-extension"/>
            <xsl:apply-templates select="f:*" mode="#current"/>
        </xsl:copy>
    </xsl:template>

    <!-- An Attachment may carry its content inline or by URL. -->
    <xsl:template match="f:*[@nts:dataType='Attachment']" mode="checkcontent">
        <xsl:copy copy-namespaces="no">
            <xsl:call-template name="optional-extension"/>
            <xsl:apply-templates select="f:extension | f:modifierExtension" mode="#current"/>
            <xsl:if test="f:data or f:url">
                <extension url="{concat($instruction,'choice')}">
                    <extension url="option"><valueAttachment><data><xsl:call-template name="flag"/></data></valueAttachment></extension>
                    <extension url="option"><valueAttachment><url><xsl:call-template name="flag"/></url></valueAttachment></extension>
                </extension>
            </xsl:if>
            <xsl:for-each select="f:* except (f:data | f:url | f:extension | f:modifierExtension)">
                <xsl:copy copy-namespaces="no"><xsl:call-template name="flag"/></xsl:copy>
            </xsl:for-each>
        </xsl:copy>
    </xsl:template>

    <xsl:template match="f:*[@nts:dataType='Identifier']" mode="checkcontent">
        <xsl:copy copy-namespaces="no">
            <xsl:call-template name="optional-extension"/>
            <xsl:for-each select="(f:system,f:type)[1]">
                <xsl:copy copy-namespaces="no"><xsl:call-template name="flag"/></xsl:copy>
            </xsl:for-each>
            <value><xsl:call-template name="flag"/></value>
        </xsl:copy>
    </xsl:template>

    <!-- Repeated source values can reduce to the same CheckContent expectation. -->
    <xsl:template match="f:*" mode="distinctChecks">
        <xsl:variable name="children">
            <xsl:apply-templates select="f:*" mode="#current"/>
        </xsl:variable>
        <xsl:copy copy-namespaces="no">
            <xsl:copy-of select="@*"/>
            <xsl:copy-of select="$children/*[not(some $prior in preceding-sibling::* satisfies deep-equal(., $prior))]"/>
        </xsl:copy>
    </xsl:template>

    <xsl:template match="f:Patient/f:birthDate[f:extension[@url='http://hl7.org/fhir/StructureDefinition/patient-birthTime']]" mode="checkcontent" priority="2">
        <birthDate><xsl:apply-templates select="f:*" mode="#current"/></birthDate>
    </xsl:template>

    <xsl:param name="rulesUri" select="''"/>
    <xsl:variable name="rules" select="if ($rulesUri != '') then doc($rulesUri)/minimumFixtureRules else ()"/>
    <xsl:variable name="identifierSystems" select="$rules/identifierSystem/@uri"/>
    <xsl:variable name="codeSpecification" select="'http://nictiz.nl/fhir/StructureDefinition/code-specification'"/>

    <xsl:function name="nts:codingGroup" as="element(codingGroup)?">
        <xsl:param name="concept" as="element()"/>
        <xsl:variable name="field" select="$concept/../.."/>
        <xsl:sequence select="$rules/codingGroup[@datatype=$field/../@nts:dataType and @element=local-name($field)]
            [some $candidate in coding satisfies
                exists($concept/f:coding[f:system/@value=$candidate/@system and f:code/@value=$candidate/@code])][1]"/>
    </xsl:function>

    <xsl:template match="f:*[f:extension[@url=$codeSpecification]/f:valueCodeableConcept[nts:codingGroup(.)]]"
                  mode="checkcontent fullcomparison" priority="2">
        <xsl:copy copy-namespaces="no">
            <xsl:call-template name="flag"><xsl:with-param name="name" select="'existsWithValue'"/></xsl:call-template>
            <xsl:apply-templates select="f:*" mode="#current"/>
        </xsl:copy>
    </xsl:template>

    <xsl:template match="f:extension[@url=$codeSpecification]/f:valueCodeableConcept[nts:codingGroup(.)]"
                  mode="checkcontent fullcomparison">
        <xsl:variable name="source" select="."/>
        <xsl:variable name="group" select="nts:codingGroup(.)"/>
        <xsl:variable name="alternatives">
            <xsl:for-each select="$group/coding">
                <xsl:variable name="candidate" select="."/>
                <xsl:if test="not($source/f:coding[f:system/@value=$candidate/@system and f:code/@value=$candidate/@code])">
                    <coding nts:dataType="Coding">
                        <system value="{@system}" nts:dataType="uri"/>
                        <code value="{@code}" nts:dataType="code"/>
                        <xsl:if test="@display"><display value="{@display}" nts:dataType="string"/></xsl:if>
                    </coding>
                </xsl:if>
            </xsl:for-each>
        </xsl:variable>
        <valueCodeableConcept>
            <xsl:for-each select="(f:*, $alternatives/f:coding)">
                <xsl:variable name="coding" select="."/>
                <xsl:choose>
                    <xsl:when test="self::f:coding and $group/coding[@system=$coding/f:system/@value and @code=$coding/f:code/@value]">
                        <coding>
                            <xsl:call-template name="flag"><xsl:with-param name="name" select="'optional'"/></xsl:call-template>
                            <xsl:apply-templates select="f:*" mode="#current"/>
                        </coding>
                    </xsl:when>
                    <xsl:otherwise><xsl:apply-templates select="." mode="#current"/></xsl:otherwise>
                </xsl:choose>
            </xsl:for-each>
        </valueCodeableConcept>
    </xsl:template>

    <xsl:template match="f:*[@nts:dataType='Identifier']/f:system[@value=$identifierSystems]" mode="fullcomparison" priority="2">
        <system><xsl:copy-of select="@value"/><xsl:apply-templates select="f:*" mode="#current"/></system>
    </xsl:template>

    <xsl:template match="f:*[@nts:dataType='Identifier']/f:system | f:*[@nts:dataType='Identifier']/f:value |
                         f:*[@nts:dataType='Attachment']/f:url[@value]" mode="fullcomparison">
        <xsl:copy copy-namespaces="no">
            <xsl:call-template name="flag"><xsl:with-param name="name" select="if (@value) then 'existsWithValue' else 'exists'"/></xsl:call-template>
        </xsl:copy>
    </xsl:template>

    <xsl:template match="f:*[@nts:dataType='Reference']" mode="checkcontent fullcomparison">
        <xsl:param name="comparisonMode" tunnel="yes"/>
        <xsl:copy copy-namespaces="no">
            <xsl:call-template name="optional-extension"/>
            <xsl:if test="$comparisonMode='checkcontent' or f:reference or f:identifier">
                <extension url="{concat($instruction,'choice')}">
                    <extension url="option"><valueReference><reference>
                        <xsl:call-template name="flag"><xsl:with-param name="name" select="if ($comparisonMode='checkcontent') then 'exists' else 'existsWithValue'"/></xsl:call-template>
                    </reference></valueReference></extension>
                    <extension url="option"><valueReference><identifier>
                        <xsl:choose>
                            <xsl:when test="$comparisonMode='checkcontent'"><xsl:call-template name="flag"/></xsl:when>
                            <xsl:otherwise>
                                <system><xsl:call-template name="flag"><xsl:with-param name="name" select="'existsWithValue'"/></xsl:call-template></system>
                                <value><xsl:call-template name="flag"><xsl:with-param name="name" select="'existsWithValue'"/></xsl:call-template></value>
                            </xsl:otherwise>
                        </xsl:choose>
                    </identifier></valueReference></extension>
                </extension>
            </xsl:if>
            <xsl:choose>
                <xsl:when test="$comparisonMode='checkcontent'">
                    <xsl:apply-templates select="f:extension | f:modifierExtension" mode="#current"/>
                    <display><xsl:call-template name="flag"/></display>
                </xsl:when>
                <xsl:otherwise><xsl:apply-templates select="f:* except (f:reference | f:identifier)" mode="#current"/></xsl:otherwise>
            </xsl:choose>
        </xsl:copy>
    </xsl:template>
</xsl:stylesheet>
