<#
.SYNOPSIS
    Cleans the Eclipse/IDA workspace state so that Project1 (which contains
    JdbcImportPluglet.java) is picked up correctly by Register Pluglets.

.DESCRIPTION
    Run this script ONLY while IDA is CLOSED.

    What it does:
    1. Removes the external "JdbcImportPluglet" project from Eclipse metadata
       (the project registered from Documents/..., which IDA cannot activate natures for).
    2. Deletes the JDT index cache so Eclipse re-resolves all classpath containers
       on the next startup (forces re-evaluation of requiredPlugins for Project1).
    3. Verifies that Project1 has the correct .project / .classpath / .java / pluglets.xml.
    4. Prints exactly what to do in IDA after restarting.
#>

$ws = "$env:USERPROFILE\IBM\rationalsdp\workspace"
$lock = "$ws\.metadata\.lock"

if (Test-Path $lock) {
    Write-Host "ERROR: IDA is still running (lock file exists)." -ForegroundColor Red
    Write-Host "       Close IDA completely and run this script again." -ForegroundColor Red
    exit 1
}

Write-Host "IDA is closed. Starting cleanup..." -ForegroundColor Green
Write-Host ""

# ---------------------------------------------------------------------------
# Step 1 — Remove the external JdbcImportPluglet project from Eclipse metadata
# (This removes only Eclipse's knowledge of it, NOT the source files)
# ---------------------------------------------------------------------------
$extProjMeta = "$ws\.metadata\.plugins\org.eclipse.core.resources\.projects\JdbcImportPluglet"
if (Test-Path $extProjMeta) {
    Remove-Item $extProjMeta -Recurse -Force
    Write-Host "[1] Removed external project metadata: $extProjMeta" -ForegroundColor Green
} else {
    Write-Host "[1] External project metadata not found (already clean)." -ForegroundColor Gray
}

# ---------------------------------------------------------------------------
# Step 2 — Delete JDT index cache so it re-resolves classpath on next startup
#           (forces requiredPlugins container to be re-evaluated for Project1)
# ---------------------------------------------------------------------------
$jdtCache = "$ws\.metadata\.plugins\org.eclipse.jdt.core"
$filesToDelete = @(
    "variablesAndContainers.dat",   # cached classpath container resolutions
    "savedIndexNames.txt",          # cached index file list
    "nonChainingJarsCache",
    "externalFilesCache",
    "externalLibsTimeStamps"
)
foreach ($f in $filesToDelete) {
    $path = "$jdtCache\$f"
    if (Test-Path $path) {
        Remove-Item $path -Force
        Write-Host "[2] Deleted JDT cache: $f" -ForegroundColor Green
    }
}
# Delete all .index files (JDT search indexes — will be rebuilt automatically)
$indexFiles = @(Get-ChildItem "$jdtCache\*.index" -ErrorAction SilentlyContinue)
if ($indexFiles.Count -gt 0) {
    Remove-Item "$jdtCache\*.index" -Force
    Write-Host "[2] Deleted $($indexFiles.Count) JDT index files" -ForegroundColor Green
}

# ---------------------------------------------------------------------------
# Step 3 — Verify Project1 has everything it needs
# ---------------------------------------------------------------------------
$p1 = "$ws\Project1"
Write-Host ""
Write-Host "[3] Verifying Project1..." -ForegroundColor Cyan

$ok = $true

# .project natures
$natures = ([xml](Get-Content "$p1\.project" -Encoding UTF8)).projectDescription.natures.nature
$needsPlugletsNature = $natures -notcontains "com.ibm.xtools.pluglets.core.PlugletsNature"
$needsJavaNature     = $natures -notcontains "org.eclipse.jdt.core.javanature"

if ($needsPlugletsNature -or $needsJavaNature) {
    Write-Host "    FIXING .project — missing natures" -ForegroundColor Yellow
    [xml]$projXml = Get-Content "$p1\.project" -Encoding UTF8
    if ($needsPlugletsNature) {
        $n = $projXml.CreateElement("nature")
        $n.InnerText = "com.ibm.xtools.pluglets.core.PlugletsNature"
        $projXml.projectDescription.natures.AppendChild($n) | Out-Null
    }
    if ($needsJavaNature) {
        $n = $projXml.CreateElement("nature")
        $n.InnerText = "org.eclipse.jdt.core.javanature"
        $projXml.projectDescription.natures.AppendChild($n) | Out-Null
    }
    $projXml.Save("$p1\.project")
    Write-Host "    .project updated" -ForegroundColor Green
} else {
    Write-Host "    .project natures: OK" -ForegroundColor Green
}

# .classpath
if (-not (Test-Path "$p1\.classpath")) {
    Write-Host "    CREATING .classpath" -ForegroundColor Yellow
    @'
<?xml version="1.0" encoding="UTF-8"?>
<classpath>
	<classpathentry kind="src" path=""/>
	<classpathentry kind="con" path="com.ibm.xtools.pluglets.core.requiredPlugins"/>
	<classpathentry kind="con" path="org.eclipse.jdt.launching.JRE_CONTAINER"/>
	<classpathentry kind="output" path="bin"/>
</classpath>
'@ | Set-Content "$p1\.classpath" -Encoding UTF8
    Write-Host "    .classpath created" -ForegroundColor Green
} else {
    $cpEntries = ([xml](Get-Content "$p1\.classpath")).classpath.classpathentry.path
    if ($cpEntries -notcontains "com.ibm.xtools.pluglets.core.requiredPlugins") {
        Write-Host "    FIXING .classpath — missing requiredPlugins container" -ForegroundColor Yellow
        @'
<?xml version="1.0" encoding="UTF-8"?>
<classpath>
	<classpathentry kind="src" path=""/>
	<classpathentry kind="con" path="com.ibm.xtools.pluglets.core.requiredPlugins"/>
	<classpathentry kind="con" path="org.eclipse.jdt.launching.JRE_CONTAINER"/>
	<classpathentry kind="output" path="bin"/>
</classpath>
'@ | Set-Content "$p1\.classpath" -Encoding UTF8
        Write-Host "    .classpath fixed" -ForegroundColor Green
    } else {
        Write-Host "    .classpath: OK" -ForegroundColor Green
    }
}

# Java source file
if (-not (Test-Path "$p1\JdbcImportPluglet.java")) {
    Write-Host "    COPYING JdbcImportPluglet.java..." -ForegroundColor Yellow
    $src = "$PSScriptRoot\..\generated\JdbcImportPluglet\src\JdbcImportPluglet.java"
    if (Test-Path $src) {
        Copy-Item $src "$p1\JdbcImportPluglet.java"
        Write-Host "    JdbcImportPluglet.java copied" -ForegroundColor Green
    } else {
        Write-Host "    ERROR: source not found at $src" -ForegroundColor Red
        $ok = $false
    }
} else {
    Write-Host "    JdbcImportPluglet.java: OK" -ForegroundColor Green
}

# pluglets.xml
if (-not (Test-Path "$p1\pluglets.xml")) {
    Write-Host "    COPYING pluglets.xml..." -ForegroundColor Yellow
    $src = "$PSScriptRoot\..\generated\JdbcImportPluglet\pluglets.xml"
    if (Test-Path $src) {
        Copy-Item $src "$p1\pluglets.xml"
        Write-Host "    pluglets.xml copied" -ForegroundColor Green
    } else {
        Write-Host "    ERROR: pluglets.xml not found at $src" -ForegroundColor Red
        $ok = $false
    }
} else {
    Write-Host "    pluglets.xml: OK" -ForegroundColor Green
}

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
Write-Host ""
if ($ok) {
    Write-Host "==========================================================" -ForegroundColor Green
    Write-Host "  Cleanup complete. Project1 is ready." -ForegroundColor Green
    Write-Host "==========================================================" -ForegroundColor Green
} else {
    Write-Host "==========================================================" -ForegroundColor Red
    Write-Host "  Cleanup done but some files were missing. Check above." -ForegroundColor Red
    Write-Host "==========================================================" -ForegroundColor Red
}

Write-Host ""
Write-Host "WHAT TO DO NEXT IN IDA:" -ForegroundColor Yellow
Write-Host ""
Write-Host "  1. Start IBM InfoSphere Data Architect."
Write-Host "     (JDT will rebuild indexes on startup -- this takes ~30 seconds)"
Write-Host ""
Write-Host "  2. Stay in the DATA PERSPECTIVE."
Write-Host "     DO NOT switch to Java Perspective."
Write-Host ""
Write-Host "  3. In the Data Project Explorer, expand Project1."
Write-Host "     You should see 'Physical Data Model.dbm' listed."
Write-Host "     Right-click on it."
Write-Host ""
Write-Host "  4. Run Pluglet > Register Pluglets... > OK"
Write-Host "     Expected: '1 new pluglet(s) have been registered.'"
Write-Host ""
Write-Host "  5. Run Pluglet > Model Tasks > Import from JDBC Driver..."
