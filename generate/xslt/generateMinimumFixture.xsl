<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns="http://hl7.org/fhir" xmlns:f="http://hl7.org/fhir"
    xmlns:nts="http://nictiz.nl/xsl/testscript" exclude-result-prefixes="#all">
    <xsl:import href="_generateContentAsserts.xsl"/>
    <xsl:param name="minimumMode" required="yes"/>
    <xsl:param name="fhirVersion" required="yes"/>
    <!-- Used only by the TestScript templates in the imported stylesheet. -->
    <xsl:param name="referenceDir" select="''"/>
    <xsl:variable name="instruction" select="'http://fhir.interoplab.eu/fhir/StructureDefinition/Interoplab-CL-ext-minimumId-'"/>

    <xsl:template match="/">
        <xsl:if test="not(f:*) or not(lower-case($fhirVersion) = ('stu3','r4'))">
            <xsl:message terminate="yes">Minimum fixture generation requires a STU3 or R4 FHIR XML resource.</xsl:message>
        </xsl:if>
        <xsl:if test=".//nts:includeFixture">
            <xsl:message terminate="yes">Resolve nts:includeFixture before generating a minimum fixture.</xsl:message>
        </xsl:if>
        <xsl:choose>
            <xsl:when test="$minimumMode = 'checkcontent'">
                <xsl:variable name="typed">
                    <xsl:apply-templates select="*" mode="generateContentAsserts.addMetaData">
                        <xsl:with-param name="structureDefinition" select="document(concat($libPath,'/',local-name(*),'.xml'))" tunnel="yes"/>
                    </xsl:apply-templates>
                </xsl:variable>
                <xsl:apply-templates select="$typed/*" mode="checkcontent"/>
            </xsl:when>
            <xsl:when test="$minimumMode = 'fullcomparison'">
                <xsl:apply-templates select="*" mode="fullcomparison"/>
            </xsl:when>
            <xsl:otherwise><xsl:message terminate="yes">Unknown minimum fixture mode.</xsl:message></xsl:otherwise>
        </xsl:choose>
    </xsl:template>

    <xsl:template match="f:*[parent::f:contained or parent::f:resource or parent::f:outcome][matches(local-name(),'^[A-Z]')]"
                  mode="generateContentAsserts.addMetaData">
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

    <xsl:template match="f:*[@nts:dataType='Reference']" mode="checkcontent">
        <xsl:copy copy-namespaces="no">
            <xsl:call-template name="optional-extension"/>
            <xsl:apply-templates select="f:extension|f:modifierExtension" mode="#current"/>
            <extension url="{concat($instruction,'choice')}">
                <extension url="option"><valueReference><reference><xsl:call-template name="flag"/></reference></valueReference></extension>
                <extension url="option"><valueReference><identifier><xsl:call-template name="flag"/></identifier></valueReference></extension>
            </extension>
            <display><xsl:call-template name="flag"/></display>
        </xsl:copy>
    </xsl:template>
</xsl:stylesheet>
