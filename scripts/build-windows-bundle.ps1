<#
.SYNOPSIS
    Builds the offline Windows bundle (dist\app) and the installer (dist\BAQALIN-Setup.exe).

.DESCRIPTION
    Run on a Windows build machine from anywhere. Requirements:
      - Node.js 22+ and npm on PATH
      - Composer 2 on PATH
      - Inno Setup 6 (ISCC.exe) installed
      - PHP 8.2+ NTS x64 ZIP and MariaDB 10.6+ winx64 ZIP in packaging\windows\runtime-src\
        (see docs\WINDOWS_INSTALLER.md)

    Steps: composer (no-dev) -> npm ci -> rtlcss -> gulp build -> external-URL check ->
    dist\app assembly -> PHP/MariaDB staging and version checks -> launcher and icon -> Inno Setup.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts\build-windows-bundle.ps1
#>
[CmdletBinding()]
param(
    [string]$Version,
    [switch]$SkipInstaller
)

$ErrorActionPreference = 'Stop'

$Root       = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $Root
$Pkg        = Join-Path $Root 'packaging\windows'
$RuntimeSrc = Join-Path $Pkg 'runtime-src'
$Build      = Join-Path $Root 'build\windows'
$Stage      = Join-Path $Build 'stage'
$Dist       = Join-Path $Root 'dist'
$DistApp    = Join-Path $Dist 'app'

function Write-Step([string]$Text) {
    Write-Host ''
    Write-Host ('==> ' + $Text) -ForegroundColor Cyan
}

function Invoke-Native([string]$Exe, [string[]]$Arguments) {
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw ("'" + $Exe + ' ' + ($Arguments -join ' ') + "' failed with exit code " + $LASTEXITCODE)
    }
}

function Require-Tool([string]$Name) {
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "Required tool not found on PATH: $Name"
    }
}

function New-IconFromPng([string]$PngPath, [string]$IcoPath) {
    # Writes a single 256x256 PNG-compressed ICO (supported on Windows Vista and later).
    Add-Type -AssemblyName System.Drawing
    $src = [System.Drawing.Image]::FromFile((Resolve-Path -LiteralPath $PngPath).Path)
    try {
        $bmp = New-Object -TypeName System.Drawing.Bitmap -ArgumentList 256, 256
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.Clear([System.Drawing.Color]::Transparent)
        $g.DrawImage($src, 0, 0, 256, 256)
        $g.Dispose()
        $ms = New-Object -TypeName System.IO.MemoryStream
        $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
        $png = $ms.ToArray()
        $ms.Dispose()
        $bmp.Dispose()
    }
    finally {
        $src.Dispose()
    }

    $fs = [System.IO.File]::Create($IcoPath)
    $bw = New-Object -TypeName System.IO.BinaryWriter -ArgumentList $fs
    $bw.Write([uint16]0)              # reserved
    $bw.Write([uint16]1)              # type: icon
    $bw.Write([uint16]1)              # image count
    $bw.Write([byte]0)                # width  (0 = 256)
    $bw.Write([byte]0)                # height (0 = 256)
    $bw.Write([byte]0)                # palette
    $bw.Write([byte]0)                # reserved
    $bw.Write([uint16]1)              # color planes
    $bw.Write([uint16]32)             # bits per pixel
    $bw.Write([uint32]$png.Length)    # image size
    $bw.Write([uint32]22)             # image offset (6 + 16)
    $bw.Write($png)
    $bw.Close()
    $fs.Close()
}

# ---------------------------------------------------------------------------
Write-Step 'Checking tools'
Require-Tool 'node'
Require-Tool 'npm'
Require-Tool 'composer'

$nodeVersion = (& node --version)
$nodeMajor = [int]($nodeVersion.TrimStart('v').Split('.')[0])
if ($nodeMajor -lt 22) { throw "Node.js 22 or newer is required (found $nodeVersion)." }

if (-not $Version) {
    $pkgJson = Get-Content -LiteralPath (Join-Path $Root 'package.json') -Raw | ConvertFrom-Json
    if ($pkgJson.version) { $Version = [string]$pkgJson.version } else { $Version = '1.0.0' }
}
Write-Host "Version: $Version"

# ---------------------------------------------------------------------------
Write-Step 'Composer: production dependencies only'
Invoke-Native 'composer' @('install', '--no-dev', '--optimize-autoloader', '--no-interaction', '--prefer-dist')

Write-Step 'npm: install from package-lock.json (exact versions)'
if (Test-Path -LiteralPath (Join-Path $Root 'package-lock.json')) {
    Invoke-Native 'npm' @('ci')
}
else {
    Invoke-Native 'npm' @('install')
}

Write-Step 'Generate the RTL stylesheet with rtlcss'
Invoke-Native 'npx' @('--yes', 'rtlcss@4', 'public/css/custom-pos.css', 'public/css/custom-pos-rtl.css')

Write-Step 'Gulp production build (CSS/JS bundles injected into the views)'
Invoke-Native 'npm' @('run', 'build')

# ---------------------------------------------------------------------------
Write-Step 'Checking for external (CDN) references in the runtime files'
$scanDirs = @('app\Views', 'public\css', 'public\js', 'public\resources', 'public\assets\vendor') |
    ForEach-Object { Join-Path $Root $_ } |
    Where-Object { Test-Path -LiteralPath $_ }
# Two rules, so JavaScript APIs such as new URL('https://...') are not reported:
#   - HTML tags that load a resource (PHP views and JS strings that build HTML)
#   - CSS url(...) and @import that load a remote resource (CSS files only)
$tagPattern = '<(script|link|img|iframe|source|video|audio)[^>]*\b(src|href)\s*=\s*["'']?https?://'
$cssPattern = 'url\(\s*["'']?https?://|@import\s+(url\()?\s*["'']?https?://'
$hits = @()
$hits += Get-ChildItem -Path $scanDirs -Recurse -File -Include *.php, *.js |
    Select-String -Pattern $tagPattern
$hits += Get-ChildItem -Path $scanDirs -Recurse -File -Include *.css |
    Select-String -Pattern $cssPattern
if ($hits.Count -gt 0) {
    $hits | Select-Object -First 20 | ForEach-Object {
        $snippet = $_.Line.Trim()
        if ($snippet.Length -gt 180) { $snippet = $snippet.Substring(0, 180) }
        $rel = $_.Path.Replace($Root, '')
        Write-Host ("::error::CDN reference {0}:{1} {2}" -f $rel, $_.LineNumber, $snippet) -ForegroundColor Red
    }
    throw 'External CDN references found. Vendor them under public\assets\vendor and rebuild.'
}
Write-Host 'No external asset references found.'

# ---------------------------------------------------------------------------
Write-Step 'Assembling dist\app (production files only)'
if (Test-Path -LiteralPath $Dist) { Remove-Item -LiteralPath $Dist -Recurse -Force }
New-Item -ItemType Directory -Force -Path $DistApp | Out-Null

# Root-level folders are excluded by full path so that public\resources is not hit by name.
# .github and tests are excluded by name everywhere (vendor packages ship CI files and test suites).
$excludeDirs = @(
    (Join-Path $Root '.git'), (Join-Path $Root 'node_modules'), (Join-Path $Root 'tests'),
    (Join-Path $Root 'docker'), (Join-Path $Root 'docker-config'), (Join-Path $Root 'build'),
    (Join-Path $Root 'dist'), (Join-Path $Root 'docs'), (Join-Path $Root 'design'),
    (Join-Path $Root 'design-preview'), (Join-Path $Root 'resources'), (Join-Path $Root 'tools'),
    (Join-Path $Root 'scripts'), (Join-Path $Root 'branding'), (Join-Path $Root 'packaging'),
    (Join-Path $Root 'writable'), (Join-Path $Root 'tests'), '.github'
)
$excludeDirs = $excludeDirs | Sort-Object -Unique
$excludeFiles = @(
    '.env', '.env.*', 'package.json', 'package-lock.json', 'gulpfile.js', 'phpunit.xml.dist',
    'rector.php', 'docker-compose*.yml', 'Dockerfile', '.dockerignore', '.gitignore',
    '.gitattributes', '*.md', '.editorconfig', '.php-cs-fixer*', '.php_cs*', 'cliff.toml'
)

& robocopy $Root $DistApp /E /NFL /NDL /NJH /NJS /NP /R:1 /W:1 /XD $excludeDirs /XF $excludeFiles | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy failed with exit code $LASTEXITCODE" }
$global:LASTEXITCODE = 0

# Writable folders are created empty; runtime data never ships with the build.
foreach ($d in 'backup', 'cache', 'debugbar', 'logs', 'session', 'uploads') {
    New-Item -ItemType Directory -Force -Path (Join-Path $DistApp "writable\$d") | Out-Null
}
Copy-Item -LiteralPath (Join-Path $Root 'writable\index.html') -Destination (Join-Path $DistApp 'writable\index.html') -Force

# Clear any user uploads that are present in the source tree.
$uploads = Join-Path $DistApp 'public\uploads'
if (Test-Path -LiteralPath $uploads) {
    Get-ChildItem -LiteralPath $uploads -Recurse -File |
        Where-Object { $_.Name -notin @('.gitkeep', 'index.html') } |
        Remove-Item -Force
}

if (Test-Path -LiteralPath (Join-Path $DistApp '.env')) { throw 'A .env file ended up in dist\app. Remove it before building.' }
$count = (Get-ChildItem -LiteralPath $DistApp -Recurse -File | Measure-Object).Count
$sizeMb = [math]::Round(((Get-ChildItem -LiteralPath $DistApp -Recurse -File | Measure-Object -Property Length -Sum).Sum / 1MB), 1)
Write-Host "dist\app: $count files, $sizeMb MB"

# ---------------------------------------------------------------------------
Write-Step 'Staging the PHP and MariaDB runtimes'
if (Test-Path -LiteralPath $Stage) { Remove-Item -LiteralPath $Stage -Recurse -Force }
New-Item -ItemType Directory -Force -Path (Join-Path $Stage 'runtime\php'), (Join-Path $Stage 'runtime\mariadb'), (Join-Path $Stage 'config') | Out-Null

$phpZip = Get-ChildItem -LiteralPath $RuntimeSrc -Filter 'php-8.*-nts-Win32-vs*-x64.zip' -ErrorAction SilentlyContinue |
    Sort-Object Name -Descending | Select-Object -First 1
if (-not $phpZip) { throw "PHP ZIP not found in $RuntimeSrc (expected php-8.x-nts-Win32-vs16-x64.zip)." }
$mariaZip = Get-ChildItem -LiteralPath $RuntimeSrc -Filter 'mariadb-*winx64*.zip' -ErrorAction SilentlyContinue |
    Sort-Object Name -Descending | Select-Object -First 1
if (-not $mariaZip) { throw "MariaDB ZIP not found in $RuntimeSrc (expected mariadb-10.x-winx64.zip)." }

Write-Host ('PHP:     ' + $phpZip.Name)
Write-Host ('MariaDB: ' + $mariaZip.Name)

Expand-Archive -LiteralPath $phpZip.FullName -DestinationPath (Join-Path $Stage 'runtime\php') -Force

$mariaTmp = Join-Path $Build 'mariadb-extract'
if (Test-Path -LiteralPath $mariaTmp) { Remove-Item -LiteralPath $mariaTmp -Recurse -Force }
Expand-Archive -LiteralPath $mariaZip.FullName -DestinationPath $mariaTmp -Force
$mariaInner = Get-ChildItem -LiteralPath $mariaTmp -Directory | Select-Object -First 1
if (-not $mariaInner) { throw 'MariaDB ZIP has an unexpected layout.' }
Copy-Item -Path (Join-Path $mariaInner.FullName '*') -Destination (Join-Path $Stage 'runtime\mariadb') -Recurse -Force
Remove-Item -LiteralPath $mariaTmp -Recurse -Force

Copy-Item -LiteralPath (Join-Path $Pkg 'php.ini') -Destination (Join-Path $Stage 'runtime\php\php.ini') -Force
Copy-Item -LiteralPath (Join-Path $Pkg 'my.ini.template') -Destination (Join-Path $Stage 'config\my.ini.template') -Force

# Version and extension checks. PHP is run from its own folder because extension_dir is relative.
$phpDir = Join-Path $Stage 'runtime\php'
$phpExe = Join-Path $phpDir 'php.exe'
$phpIni = Join-Path $phpDir 'php.ini'
Push-Location -LiteralPath $phpDir
try {
    $phpVersion = (& $phpExe -c $phpIni -r 'echo PHP_VERSION;') | Select-Object -Last 1
    if ([version]($phpVersion -replace '[^0-9.].*$', '') -lt [version]'8.2.0') {
        throw "PHP 8.2 or newer is required (found $phpVersion)."
    }
    Write-Host "PHP version $phpVersion"

    # The DLLs must exist in the stage, not only load from this folder.
    foreach ($ext in 'bcmath', 'xml', 'intl', 'mysqli', 'pdo_mysql', 'mbstring', 'gd', 'curl', 'openssl', 'fileinfo') {
        if (-not (Test-Path -LiteralPath (Join-Path $phpDir ("ext\php_$ext.dll")))) { throw "ext\php_$ext.dll is missing from the PHP ZIP." }
    }

    $loaded = (& $phpExe -c $phpIni -m) | ForEach-Object { $_.Trim().ToLower() }
    $required = 'intl', 'mysqli', 'pdo_mysql', 'mbstring', 'gd', 'curl', 'openssl', 'fileinfo', 'bcmath', 'xml', 'json'
    $missing = $required | Where-Object { $loaded -notcontains $_ }
    if ($missing) { throw ('PHP is missing required extensions: ' + ($missing -join ', ')) }
    Write-Host 'Required PHP extensions are loaded.'
}
finally {
    Pop-Location
}

$mysqld = Join-Path $Stage 'runtime\mariadb\bin\mysqld.exe'
if (-not (Test-Path -LiteralPath $mysqld)) { throw 'mysqld.exe not found in the MariaDB ZIP.' }
$mariaVersion = (& $mysqld --version) -join ' '
if ($mariaVersion -notmatch 'Ver (\d+)\.(\d+)') { throw "Could not read the MariaDB version: $mariaVersion" }
$mMaj = [int]$Matches[1]; $mMin = [int]$Matches[2]
if ($mMaj -lt 10 -or ($mMaj -eq 10 -and $mMin -lt 6)) { throw "MariaDB 10.6 or newer is required (found $mMaj.$mMin)." }
Write-Host "MariaDB version $mMaj.$mMin"
if (-not ((Test-Path (Join-Path $Stage 'runtime\mariadb\bin\mariadb-install-db.exe')) -or (Test-Path (Join-Path $Stage 'runtime\mariadb\bin\mysql_install_db.exe')))) {
    throw 'The MariaDB ZIP does not include mariadb-install-db.exe.'
}

# ---------------------------------------------------------------------------
Write-Step 'Building the icon and the BAQALIN.exe launcher'
New-Item -ItemType Directory -Force -Path $Build | Out-Null
$icon = Join-Path $Build 'app.ico'
New-IconFromPng -PngPath (Join-Path $Root 'branding\baqalin-mark.png') -IcoPath $icon

$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $csc)) { throw "csc.exe not found at $csc (.NET Framework 4 is required)." }
$launcherExe = Join-Path $Stage 'BAQALIN.exe'
Invoke-Native $csc @(
    '/nologo', '/target:winexe', '/optimize+', '/platform:x64',
    ('/win32icon:' + $icon),
    '/reference:System.Windows.Forms.dll', '/reference:System.Management.dll',
    ('/out:' + $launcherExe),
    (Join-Path $Pkg 'launcher\BAQALIN.cs')
)


# ---------------------------------------------------------------------------
if ($SkipInstaller) {
    Write-Step 'Skipping the installer (-SkipInstaller)'
    Write-Host "Bundle ready: $DistApp"
    exit 0
}

Write-Step 'Compiling BAQALIN-Setup.exe with Inno Setup'
$isccCandidates = @(
    (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'),
    (Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe'),
    (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe')
) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }
if (-not $isccCandidates) { throw 'Inno Setup 6 (ISCC.exe) not found. Install it from https://jrsoftware.org/isinfo.php' }
$iscc = @($isccCandidates)[0]

Invoke-Native $iscc @(
    ('/DAppVersion=' + $Version),
    ('/DStageDir=' + $Stage),
    ('/DAppDir=' + $DistApp),
    (Join-Path $Pkg 'installer.iss')
)

$setup = Join-Path $Dist 'BAQALIN-Setup.exe'
Write-Step 'Done'
Write-Host "Installer: $setup"
Write-Host "Bundle:    $DistApp"
