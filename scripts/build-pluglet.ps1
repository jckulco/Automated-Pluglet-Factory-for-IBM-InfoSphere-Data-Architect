<#
.SYNOPSIS
    Compiles an IDA pluglet Java source file using the IBM JRE bundled with IDA.

.DESCRIPTION
    Takes the generated .java file under .\generated\<PlugletName>\src\,
    compiles it against the IDA plugin JARs, and places the compiled .class
    in .\generated\<PlugletName>\bin\.

.PARAMETER PlugletName
    The class name of the pluglet (without .java extension), e.g. "MyCustomPluglet"

.PARAMETER Verbose
    Print the full javac command line.

.EXAMPLE
    .\scripts\build-pluglet.ps1 -PlugletName "UppercaseTablesPluglet"
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$PlugletName,

    [switch]$VerboseOutput
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
$IDA_HOME        = "C:\IBM\IDA9.2.0"
$SHARED_PLUGINS  = "C:\IBM\SDPShared\plugins"
$JAVA_HOME       = "$IDA_HOME\jdk"
$JAVAC           = "$JAVA_HOME\bin\javac.exe"

$ProjectRoot     = Split-Path -Parent $PSScriptRoot
$SourceDir       = "$ProjectRoot\generated\$PlugletName\src"
$BinDir          = "$ProjectRoot\generated\$PlugletName\bin"
$SourceFile      = "$SourceDir\$PlugletName.java"

# ---------------------------------------------------------------------------
# Validate inputs
# ---------------------------------------------------------------------------
if (-not (Test-Path $JAVAC)) {
    Write-Error "javac not found at: $JAVAC`nVerify that IDA is installed at $IDA_HOME"
}
if (-not (Test-Path $SourceFile)) {
    Write-Error "Source file not found: $SourceFile`nGenerate the pluglet first using IBM Bob."
}

# ---------------------------------------------------------------------------
# Build classpath from the required IDA plugin JARs
# ---------------------------------------------------------------------------
# ---------------------------------------------------------------------------
# Proven classpath — validated by test compilation of HelloWorldPluglet.
# com.ibm.datatools.core.ui is an *unpacked* plugin directory; its jar is
# nested inside it.
# ---------------------------------------------------------------------------
$coreUiDir = "$SHARED_PLUGINS\com.ibm.datatools.core.ui_*"
$coreUiDirResolved = (Get-ChildItem $coreUiDir -ErrorAction SilentlyContinue | Select-Object -First 1 | ForEach-Object { $_.FullName })

function Find-FirstJar($dir, $pattern) {
    $hit = Get-ChildItem "$dir\$pattern" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($hit) { return $hit.FullName }
    return $null
}

$requiredPluginPatterns = @(
    @{ Dir = $SHARED_PLUGINS; Pattern = "com.ibm.xtools.pluglets_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "com.ibm.datatools.pluglets.ui_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "com.ibm.datatools.pluglets.tasks_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "com.ibm.datatools.core_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "com.ibm.datatools.project.ui_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "com.ibm.datatools.project.core_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "com.ibm.datatools.logical_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "com.ibm.datatools.logical.ui_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "com.ibm.datatools.diagram.core_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "com.ibm.datatools.diagram.er_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "com.ibm.db.models.logical_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "com.ibm.db.models.db2_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "org.eclipse.datatools.modelbase.sql_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "org.eclipse.datatools.connectivity.sqm.core_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "org.eclipse.jface_3*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "org.eclipse.ui_3*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "org.eclipse.ui.workbench_3*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "org.eclipse.emf.ecore_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "org.eclipse.emf.ecore.xmi_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "org.eclipse.emf.common_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "org.eclipse.core.runtime_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "org.eclipse.equinox.common_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "org.eclipse.osgi_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "org.eclipse.core.resources_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "org.eclipse.core.jobs_*.jar" },
    @{ Dir = $SHARED_PLUGINS; Pattern = "org.eclipse.swt.win32.win32.x86_64_3*.jar" }
)

$classpathJars = @()

# The unpacked core.ui directory has its jar inside
if ($coreUiDirResolved) {
    $innerJar = "$coreUiDirResolved\datatools.core.ui.jar"
    if (Test-Path $innerJar) { $classpathJars += $innerJar }
    else { Write-Warning "core.ui inner jar not found at: $innerJar" }
} else {
    Write-Warning "com.ibm.datatools.core.ui directory not found in $SHARED_PLUGINS"
}

foreach ($entry in $requiredPluginPatterns) {
    $found = Find-FirstJar $entry.Dir $entry.Pattern
    if ($found) {
        $classpathJars += $found
    } else {
        Write-Warning "JAR not found: $($entry.Dir)\$($entry.Pattern)"
    }
}

$classpath = $classpathJars -join ";"

# ---------------------------------------------------------------------------
# Also look for the pluglets.xml to collect any extra imports
# ---------------------------------------------------------------------------
$plugletsXml = "$ProjectRoot\generated\$PlugletName\pluglets.xml"

# ---------------------------------------------------------------------------
# Compile
# ---------------------------------------------------------------------------
New-Item -ItemType Directory -Force -Path $BinDir | Out-Null

$javacArgs = @(
    "-source", "1.8",
    "-target", "1.8",
    "-encoding", "UTF-8",
    "-cp", $classpath,
    "-d", $BinDir,
    $SourceFile
)

if ($VerboseOutput) {
    Write-Host "Classpath JARs:"
    $classpathJars | ForEach-Object { Write-Host "  $_" }
    Write-Host ""
    Write-Host "javac command:"
    Write-Host "  $JAVAC $($javacArgs -join ' ')"
    Write-Host ""
}

Write-Host "Compiling $PlugletName..." -ForegroundColor Cyan
& $JAVAC @javacArgs

if ($LASTEXITCODE -ne 0) {
    Write-Error "Compilation failed. Check the errors above."
}

$classFiles = @(Get-ChildItem "$BinDir\*.class" -Recurse -ErrorAction SilentlyContinue)
Write-Host "Compilation successful. $($classFiles.Count) class file(s) in: $BinDir" -ForegroundColor Green
