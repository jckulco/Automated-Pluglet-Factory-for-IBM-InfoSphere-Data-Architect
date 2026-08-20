<#
.SYNOPSIS
    Deploys a generated IDA pluglet into an Eclipse project that IDA can
    find and register via "Run Pluglet > Register Pluglets...".

.DESCRIPTION
    IDA's pluglet engine only scans Eclipse projects that are ALREADY in the
    workspace resource tree (.metadata). It cannot discover new project
    directories placed in the workspace folder without Eclipse importing them.

    This script works around that by injecting the pluglet into an existing
    project (default: "Project1") and enriching its .project file with
    PlugletsNature + JavaNature so the pluglet engine finds it.

    Files written into <IDAWorkspace>\<TargetProject>\:
      .project      - Updated with PlugletsNature + JavaNature (preserves existing natures)
      .classpath    - JDT classpath with requiredPlugins container
      pluglets.xml  - Plugin dependency list
      <Name>.java   - Pluglet source

.PARAMETER PlugletName
    Java class name of the pluglet (no .java extension).

.PARAMETER IDAWorkspace
    Full path to the IDA Eclipse workspace folder.
    Default: C:\Users\<user>\IBM\rationalsdp\workspace

.PARAMETER TargetProject
    Name of an existing, Eclipse-registered project to inject the pluglet into.
    Default: Project1

.EXAMPLE
    .\scripts\deploy-pluglet.ps1 -PlugletName "JdbcImportPluglet"
    .\scripts\deploy-pluglet.ps1 -PlugletName "MyPluglet" -TargetProject "MyDataProject"
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$PlugletName,

    [string]$IDAWorkspace = "$env:USERPROFILE\IBM\rationalsdp\workspace",

    [string]$TargetProject = "Project1"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
$ProjectRoot  = Split-Path -Parent $PSScriptRoot
$GenDir       = "$ProjectRoot\generated\$PlugletName"
$SourceFile   = "$GenDir\src\$PlugletName.java"
$PlugletsXml  = "$GenDir\pluglets.xml"
$DestProject  = "$IDAWorkspace\$TargetProject"
$DotProject   = "$DestProject\.project"

# ---------------------------------------------------------------------------
# Validate
# ---------------------------------------------------------------------------
if (-not (Test-Path $SourceFile)) {
    Write-Error "Source not found: $SourceFile"
}
if (-not (Test-Path $PlugletsXml)) {
    Write-Error "pluglets.xml not found: $PlugletsXml"
}
if (-not (Test-Path $DestProject)) {
    Write-Error "Target project not found: $DestProject`nMake sure IDA has been started at least once and the project exists."
}
if (-not (Test-Path $DotProject)) {
    Write-Error ".project file not found in $DestProject`nThis doesn't look like an Eclipse project."
}

# ---------------------------------------------------------------------------
# Read current .project XML and add missing natures + builder
# ---------------------------------------------------------------------------
[xml]$xml = Get-Content $DotProject -Encoding UTF8

# Helper: check if a nature already exists
function Has-Nature($xml, $id) {
    $xml.projectDescription.natures.nature | Where-Object { $_ -eq $id }
}

# Add PlugletsNature if missing
if (-not (Has-Nature $xml "com.ibm.xtools.pluglets.core.PlugletsNature")) {
    $n = $xml.CreateElement("nature")
    $n.InnerText = "com.ibm.xtools.pluglets.core.PlugletsNature"
    $xml.projectDescription.natures.AppendChild($n) | Out-Null
    Write-Host "Added nature: com.ibm.xtools.pluglets.core.PlugletsNature"
}

# Add JavaNature if missing
if (-not (Has-Nature $xml "org.eclipse.jdt.core.javanature")) {
    $n = $xml.CreateElement("nature")
    $n.InnerText = "org.eclipse.jdt.core.javanature"
    $xml.projectDescription.natures.AppendChild($n) | Out-Null
    Write-Host "Added nature: org.eclipse.jdt.core.javanature"
}

# Add javabuilder if missing
$hasBuilder = $xml.projectDescription.buildSpec.buildCommand |
    Where-Object { $_.name -eq "org.eclipse.jdt.core.javabuilder" }
if (-not $hasBuilder) {
    $bc  = $xml.CreateElement("buildCommand")
    $nm  = $xml.CreateElement("name")
    $nm.InnerText = "org.eclipse.jdt.core.javabuilder"
    $arg = $xml.CreateElement("arguments")
    $bc.AppendChild($nm)  | Out-Null
    $bc.AppendChild($arg) | Out-Null
    $xml.projectDescription.buildSpec.AppendChild($bc) | Out-Null
    Write-Host "Added builder: org.eclipse.jdt.core.javabuilder"
}

# Save updated .project (preserve existing content)
$xml.Save($DotProject)
Write-Host "Updated .project: $DotProject" -ForegroundColor Green

# ---------------------------------------------------------------------------
# Create / update .classpath
# ---------------------------------------------------------------------------
$classPathContent = @'
<?xml version="1.0" encoding="UTF-8"?>
<classpath>
	<classpathentry kind="src" path=""/>
	<classpathentry kind="con" path="com.ibm.xtools.pluglets.core.requiredPlugins"/>
	<classpathentry kind="con" path="org.eclipse.jdt.launching.JRE_CONTAINER"/>
	<classpathentry kind="output" path="bin"/>
</classpath>
'@

Set-Content -Path "$DestProject\.classpath" -Value $classPathContent -Encoding UTF8
Write-Host "Created .classpath: $DestProject\.classpath" -ForegroundColor Green

# ---------------------------------------------------------------------------
# Copy pluglet files into the project root
# ---------------------------------------------------------------------------
Copy-Item -Force $SourceFile  "$DestProject\$PlugletName.java"
Write-Host "Copied source:      $DestProject\$PlugletName.java" -ForegroundColor Green

Copy-Item -Force $PlugletsXml "$DestProject\pluglets.xml"
Write-Host "Copied pluglets.xml: $DestProject\pluglets.xml" -ForegroundColor Green

# ---------------------------------------------------------------------------
# Done
# ---------------------------------------------------------------------------
Write-Host ""
Write-Host "==========================================================" -ForegroundColor Green
Write-Host "  Pluglet deployed into project: $TargetProject" -ForegroundColor Green
Write-Host "  Location: $DestProject" -ForegroundColor Green
Write-Host "==========================================================" -ForegroundColor Green
Write-Host ""
Write-Host "Next steps in IDA:" -ForegroundColor Yellow
Write-Host "  1. RESTART IBM InfoSphere Data Architect."
Write-Host "     IDA must reload the project to see the new natures."
Write-Host ""
Write-Host "  2. Switch to the Data Perspective."
Write-Host ""
Write-Host "  3. Right-click any Physical Data Model in Data Project Explorer."
Write-Host ""
Write-Host "  4. Choose:  Run Pluglet > Register Pluglets...  -> OK"
Write-Host "     IDA will compile JdbcImportPluglet.java and register it."
Write-Host ""
Write-Host "  5. Pluglet appears under:"
Write-Host "     Run Pluglet > Model Tasks > Import from JDBC Driver..."
