<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" version="2.0"
    xmlns="http://hl7.org/fhir"
    xmlns:f="http://hl7.org/fhir"
    xmlns:xs="http://www.w3.org/2001/XMLSchema"
    xmlns:fn="http://www.w3.org/2005/xpath-functions"
    xmlns:array="http://www.w3.org/2005/xpath-functions/array"
    xmlns:map="http://www.w3.org/2005/xpath-functions/map"
    xmlns:nts="http://nictiz.nl/xsl/testscript"
    exclude-result-prefixes="#all">
    <xsl:output method="xml" indent="yes"/>
    <xsl:strip-space elements="*"/>
    
    <!-- This file contains all the templates needed for the expand step. All templates here have mode "expand". -->

    <!-- Include the machinery to resolve auth tokens from a JSON file. This adds the parameter tokensJSONFile, which
         should hold an URL. -->
    <xsl:include href="resolveAuthTokens.xsl"/>
    
    <!-- Expand a nts:origin element to a FHIR origin element -->
    <xsl:template match="nts:origin" mode="expand">
        <xsl:copy-of select="nts:addOriginOrDestination('origin', @index, ./@isSUT)"/>
    </xsl:template>

    <!-- Expand a nts:destination element to a FHIR destination element -->
    <xsl:template match="nts:destination" mode="expand">
        <xsl:copy-of select="nts:addOriginOrDestination('destination', @index, ./@isSUT)"/>
    </xsl:template>
    
    <!-- Expand a nts:profile element to a FHIR profile element -->
    <xsl:template match="nts:profile" mode="expand">
        <profile id="{@id}" value="{@value}"/>
    </xsl:template>
    
    <!-- Expand a nts:fixture element to a FHIR fixture element -->
    <xsl:template match="nts:fixture[@id and @href]" mode="expand">
        <xsl:param name="scenario" tunnel="yes"/>
        <xsl:param name="expectedResponseFormat" tunnel="yes"/>
        <xsl:param name="referenceBase" tunnel="yes"/>
        
        <xsl:variable name="href">
            <xsl:choose>
                <xsl:when test="$scenario = 'client' and contains(@href, '{$_FORMAT}')">
                    <xsl:message terminate="yes" select="'The use of parameter ''{$_FORMAT}'' has no meaning when the nts:scenario is ''client'''"/>
                </xsl:when>
                <xsl:otherwise>
                    <xsl:value-of select="replace(@href, '\{\$_FORMAT\}', $expectedResponseFormat)"/>
                </xsl:otherwise>
            </xsl:choose>
        </xsl:variable>
        
        <fixture id="{@id}">
            <autocreate value="false"/>
            <autodelete value="false"/>
            <resource>
                <reference value="{nts:constructFilePath($referenceBase, $href)}"/>
            </resource>
        </fixture>
    </xsl:template>
    
    <!-- An explicit assert needs the cardinality check as a sibling action. -->
    <xsl:template match="f:action[f:assert/nts:minimumId[@discriminator or nts:discriminator or @selector or @resourceIdVariable]]" mode="expand">
        <xsl:for-each select="f:assert/nts:minimumId[@discriminator or nts:discriminator or @selector or @resourceIdVariable]">
            <xsl:call-template name="checkSingleMinimumMatch">
                <xsl:with-param name="selection" select="nts:minimumSelection(.)"/>
            </xsl:call-template>
        </xsl:for-each>
        <xsl:next-match/>
    </xsl:template>

    <xsl:function name="nts:minimumSource" as="xs:string">
        <xsl:param name="minimum" as="element(nts:minimumId)"/>
        <xsl:variable name="source" select="string($minimum/@source)"/>
        <xsl:if test="not(ends-with($source, '.xml')) or tokenize($source, '/') = ('', '.', '..')
                      or matches($source, '[:\\?#%;]')">
            <xsl:message terminate="yes">nts:minimumId requires a relative XML fixture path in @source.</xsl:message>
        </xsl:if>
        <xsl:sequence select="$source"/>
    </xsl:function>

    <xsl:function name="nts:minimumSelection" as="xs:string">
        <xsl:param name="minimum" as="element(nts:minimumId)"/>
        <xsl:if test="$minimum/parent::f:assert/(f:expression | f:path)">
            <xsl:message terminate="yes">A minimumId discriminator supplies the assert expression. Remove the additional expression or path.</xsl:message>
        </xsl:if>
        <xsl:if test="$minimum/@selector and ($minimum/@discriminator or $minimum/nts:discriminator or not(normalize-space($minimum/@selector)))">
            <xsl:message terminate="yes">Supply a selector or a discriminator for minimumId.</xsl:message>
        </xsl:if>
        <xsl:sequence select="if ($minimum/@selector) then string($minimum/@selector)
                              else nts:bundleSelection(nts:minimumResourceType($minimum), nts:discriminatorFilter($minimum))"/>
    </xsl:function>

    <xsl:function name="nts:minimumResourceType" as="xs:string">
        <xsl:param name="minimum" as="element(nts:minimumId)"/>
        <xsl:variable name="source" select="nts:minimumSource($minimum)"/>
        <xsl:variable name="resource" select="doc(nts:constructXMLFilePath($referenceDir, $source))/f:*"/>
        <xsl:if test="not($resource)"><xsl:message terminate="yes">Expected a FHIR XML source fixture for the discriminator.</xsl:message></xsl:if>
        <xsl:sequence select="local-name($resource)"/>
    </xsl:function>

    <xsl:template name="checkSingleMinimumMatch">
        <xsl:param name="selection" as="xs:string" required="yes"/>
        <action>
            <assert nts:stopTestOnFail="true">
                <description value="The Bundle contains exactly one resource matching the minimum fixture discriminator."/>
                <direction value="{(../f:direction/@value, 'response')[1]}"/>
                <expression value="{$selection}.count() = 1"/>
                <xsl:copy-of select="../f:sourceId"/>
                <warningOnly value="false"/>
            </assert>
        </action>
        <xsl:if test="@resourceIdVariable">
            <xsl:if test="not(normalize-space(@responseId)) or not(normalize-space(@resourceIdVariable)) or ../f:direction[@value != 'response'] or ../f:sourceId[@value != current()/@responseId]">
                <xsl:message terminate="yes">A resourceIdVariable requires a variable name and responseId.</xsl:message>
            </xsl:if>
            <variable>
                <name value="{@resourceIdVariable}"/>
                <expression value="{$selection}.id"/>
                <sourceId value="{@responseId}"/>
            </variable>
            <action>
                <assert nts:stopTestOnFail="true">
                    <description value="The selected resource has an id."/>
                    <direction value="response"/>
                    <expression value="{$selection}.id.exists()"/>
                    <warningOnly value="false"/>
                </assert>
            </action>
        </xsl:if>
    </xsl:template>

    <!-- The generated path records both inputs so the fixture build can use the
         declarations that survive component expansion and target filtering. -->
    <xsl:template match="nts:minimumId" mode="expand">
        <xsl:param name="referenceBase" tunnel="yes"/>
        <xsl:variable name="mode" select="lower-case(@mode)"/>
        <xsl:variable name="source" select="nts:minimumSource(.)"/>
        <xsl:if test="parent::f:assert and count(../(f:minimumId | nts:minimumId)) != 1">
            <xsl:message terminate="yes">Use exactly one minimumId per assert.</xsl:message>
        </xsl:if>
        <xsl:if test="not(parent::f:assert or parent::f:test or parent::f:setup)">
            <xsl:message terminate="yes">Place nts:minimumId inside a test, setup or assert.</xsl:message>
        </xsl:if>
        <xsl:if test="@warningOnly and not(@warningOnly = ('true','false'))">
            <xsl:message terminate="yes">nts:minimumId/@warningOnly must be true or false.</xsl:message>
        </xsl:if>
        <xsl:if test="@warningOnly and ../f:warningOnly">
            <xsl:message terminate="yes">Specify warningOnly only once per assert.</xsl:message>
        </xsl:if>
        <xsl:if test="not($mode = ('checkcontent', 'fullcomparison'))">
            <xsl:message terminate="yes">nts:minimumId requires mode CheckContent or FullComparison.</xsl:message>
        </xsl:if>
        <xsl:variable name="id" select="concat('nts-minimum-', count(preceding::nts:minimumId) + 1)"/>
        <fixture id="{$id}">
            <autocreate value="false"/>
            <autodelete value="false"/>
            <resource>
                <reference value="{nts:constructFilePath($referenceBase, concat('minimum/generated/', $mode, '/', $source))}"/>
            </resource>
        </fixture>
        <xsl:variable name="selection" select="if (@discriminator or nts:discriminator or @selector or @resourceIdVariable) then nts:minimumSelection(.) else ()"/>
        <xsl:if test="$selection and not(parent::f:assert)">
            <xsl:call-template name="checkSingleMinimumMatch">
                <xsl:with-param name="selection" select="$selection"/>
            </xsl:call-template>
        </xsl:if>
        <xsl:variable name="comparison" as="element()+">
            <xsl:if test="$selection">
                <xsl:if test="not(parent::f:assert)"><direction value="response"/></xsl:if>
                <xsl:variable name="comparisonSelection" select="if (@resourceIdVariable)
                    then nts:bundleSelection(nts:minimumResourceType(.), concat(&quot;.where(id = '${&quot;, @resourceIdVariable, &quot;}')&quot;))
                    else $selection"/>
                <expression value="{$comparisonSelection}"/>
            </xsl:if>
            <minimumId value="{$id}"/>
            <xsl:if test="@warningOnly">
                <warningOnly value="{@warningOnly}"/>
            </xsl:if>
        </xsl:variable>
        <xsl:choose>
            <xsl:when test="parent::f:assert">
                <xsl:sequence select="$comparison"/>
            </xsl:when>
            <xsl:otherwise>
                <action>
                    <assert>
                        <xsl:if test="@label"><label value="{@label}"/></xsl:if>
                        <xsl:if test="@description"><description value="{@description}"/></xsl:if>
                        <xsl:sequence select="$comparison"/>
                    </assert>
                </action>
            </xsl:otherwise>
        </xsl:choose>
    </xsl:template>

    <!-- Handle the magic parameter $_FORMAT in contentType -->
    <xsl:template match="f:contentType/@value" mode="expand">
        <xsl:param name="scenario" tunnel="yes"/>
        <xsl:param name="expectedResponseFormat" tunnel="yes"/>

        <xsl:choose>
            <xsl:when test="$scenario = 'client' and contains(., '{$_FORMAT}')">
                <xsl:message terminate="yes" select="'The use of parameter ''{$_FORMAT}'' has no meaning when the nts:scenario is ''client'''"/>
            </xsl:when>
            <xsl:otherwise>
                <xsl:attribute name="value">
                    <xsl:value-of select="replace(., '\{\$_FORMAT\}', $expectedResponseFormat)"/>
                </xsl:attribute>
            </xsl:otherwise>
        </xsl:choose>
    </xsl:template>
    
    <!-- Expand an nts:authToken element. For server scripts, this will result in a variable with a default value which
         the tester can override. For client scripts, this doesn't result in any output (but the element is used 
         beforehand for finding the correct authorization token to use. -->
    <xsl:template match="nts:authToken[@patientResourceId]" mode="expand">
        <xsl:param name="scenario" tunnel="yes"/>
        <xsl:param name="authTokens" tunnel="yes"/>
        
        <xsl:if test="$scenario='server'">
            <variable>
                <name value="{if (.[@id]) then concat('patient-token-',@id) else concat('patient-token-',@patientResourceId)}"/>
                <defaultValue value="{$authTokens[@id = ./@id]/@token}"/>
                <description value="OAuth Token for patient '{if (.[@id]) then ./@id else @patientResourceId}'"/>
            </variable>
        </xsl:if>
    </xsl:template>
    
    <!-- Handle the magic parameter $_PATIENTTOKEN in operation.requestHeader, assert.value and assert.description -->
    <xsl:template match="f:requestHeader/f:value/@value[contains(., '{$_PATIENTTOKEN}')] | f:assert/f:value/@value[contains(., '{$_PATIENTTOKEN}')] | f:assert/f:description/@value[contains(., '{$_PATIENTTOKEN}')]" mode="expand">
        <xsl:param name="scenario" tunnel="yes"/>
        <xsl:param name="authTokens" tunnel="yes"/>
        
        <xsl:choose>
            <xsl:when test="count($authTokens) gt 1">
                <xsl:message terminate="yes" select="'Multiple ''nts:authToken'' elements found, cannot decide which patient id to use for ''{$_PATIENTTOKEN}'''"/>
            </xsl:when>
            <xsl:when test="$scenario='server'">
                <xsl:attribute name="value">
                    <xsl:value-of select="replace(., '\{\$_PATIENTTOKEN\}', concat('\${', $authTokens/@id,'}'))"/>
                </xsl:attribute>
            </xsl:when>
            <xsl:otherwise>
                <xsl:attribute name="value">
                    <xsl:value-of select="replace(., '\{\$_PATIENTTOKEN\}', $authTokens/@token)"/>
                </xsl:attribute>
            </xsl:otherwise>
        </xsl:choose>
    </xsl:template>
    
    <!-- Expand an nts:clAuthExtension element -->
    <xsl:template match="nts:clAuthExtension[@patientResourceId]" mode="expand">
        <xsl:param name="authTokens" tunnel="yes"/>
        <extension url="http://fhir.interoplab.eu/fhir/StructureDefinition/Interoplab-CL-ext-authentication">
            <extension url="display">
                <valueString value="{if (.[@id]) then ./@id else @patientResourceId}"/>
            </extension>
            <extension url="access-token">
                <valueString value="{substring-after($authTokens[@id = ./@id]/@token, 'Bearer ')}"/>
            </extension>
        </extension>
    </xsl:template>

    <!-- Expand the nts:includeDateT element -->
    <xsl:template match="nts:includeDateT" mode="expand">
        <xsl:variable name="value" as="xs:string">
            <xsl:apply-templates select="@value" mode="expand"/>
        </xsl:variable>
        <xsl:choose>
            <xsl:when test="$value = 'yes'">
                <variable>
                    <name value="T"/>
                    <defaultValue value="${{CURRENTDATE}}"/>
                    <description value="Date that data and queries are expected to be relative to."/>
                </variable>
            </xsl:when>
            <xsl:otherwise/>
        </xsl:choose>
    </xsl:template>
    
    <!--
        Expand a nts:rule element that declares a rule (which should go to the header section of the TestScript).
        Note: it is possible to use a single nts:rule element both for declaring and using a rule, hence this template
        matches first by setting a high priority and subsequently calls the 'use' template. A side effect that a 'use'
        output will be produced in the place where only a declaration is required, but this will be filtered out in the
        filter step.
    -->
    <xsl:template match="nts:rule[@id and @href]" mode="expand" priority="2">
        <xsl:param name="referenceBase" tunnel="yes"/>
        <!-- https://touchstone.aegis.net/touchstone/userguide/html/testscript-authoring/rule-authoring/basics.html -->
        <extension url="http://fhir.interoplab.eu/fhir/StructureDefinition/Interoplab-CL-ext-rule">
            <extension url="ruleId">
                <valueId value="{@id}"/>
            </extension>
            <extension url="path">
                <valueString value="{nts:constructFilePath($referenceBase, @href)}"/>
            </extension>
        </extension>
        <xsl:next-match/>
    </xsl:template>

    <!--
        Expand a nts:rule element that uses a rule (in an assert).
        Note: it is possible to use a single nts:rule element both for declaring and using a rule, hence this template
        matches first by setting a high priority and subsequently calls the 'use' template,
    -->
    <xsl:template match="nts:rule[@id]" mode="expand">
        <xsl:variable name="expandedRule">
            <extension url="http://fhir.interoplab.eu/fhir/StructureDefinition/Interoplab-CL-ext-assert-rule">
                <extension url="ruleId">
                    <valueId value="{@id}"/>
                </extension>
                <xsl:for-each select="./@*[not(local-name() = ('id', 'href'))]">
                    <extension url="param">
                        <extension url="name">
                            <valueString value="{local-name()}"/>
                        </extension>
                        <extension url="value">
                            <valueString value="{.}"/>
                        </extension>
                    </extension>
                </xsl:for-each>
                <xsl:apply-templates mode="expand" select="./nts:with-parameter"/>
                <xsl:apply-templates mode="expand" select="./nts:output"/>
            </extension>
        </xsl:variable>

        <xsl:apply-templates select="$expandedRule/(element()|comment())" mode="expand"/>
    </xsl:template>
    
    <!-- 
        Helper template to handle an nts:with-parameter element in nts:rule.
    -->
    <xsl:template match="nts:with-parameter[parent::nts:rule][@name and @value]" mode="expand">
        <extension url="param">
            <extension url="name">
                <valueString value="{./@name}"/>
            </extension>
            <extension url="value">
                <valueString value="{./@value}"/>
            </extension>
        </extension>
    </xsl:template>

    <!-- 
        Helper template to handle an nts:output element in nts:rule.
    -->
    <xsl:template match="nts:output[parent::nts:rule]" mode="expand">
        <xsl:param name="scenario" tunnel="yes"/>
        <xsl:param name="expectedResponseFormat" tunnel="yes"/>

        <extension url="output">
            <extension url="name">
                <valueString value="{./@name}"/>
            </extension>
            <xsl:if test="./@type">
                <extension url="type">
                    <valueString value="{./@type}"/>
                </extension>
            </xsl:if>
            <xsl:if test="./@contentType">
                <xsl:variable name="contentType">
                    <xsl:choose>
                        <xsl:when test="$scenario = 'client' and contains(./@contentType, '{$_FORMAT}')">
                            <xsl:message terminate="yes" select="'The use of parameter ''{$_FORMAT}'' has no meaning when the nts:scenario is ''client'''"/>
                        </xsl:when>
                        <xsl:otherwise>
                            <xsl:value-of select="replace(./@contentType, '\{\$_FORMAT\}', $expectedResponseFormat)"/>
                        </xsl:otherwise>
                    </xsl:choose>
                </xsl:variable>
                <extension url="contentType">
                    <valueString value="{$contentType}"/>
                </extension>
            </xsl:if>
        </extension>
    </xsl:template>
    
    <!-- Default template in the expand mode -->
    <xsl:template match="node()|@*" mode="expand">
        <xsl:copy>
            <xsl:apply-templates select="node()|@*" mode="expand"/>
        </xsl:copy>
    </xsl:template>
    
</xsl:stylesheet>