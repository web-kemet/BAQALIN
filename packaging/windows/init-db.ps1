#Requires -Version 5.1
<#
.SYNOPSIS
    First-run setup for the portable BAQALIN install. Run by the installer; safe to run again.

.DESCRIPTION
    Once data\.initialized exists, the script does nothing.
    Otherwise it:
      1. creates the MariaDB data folder (mariadb-install-db)
      2. writes config\my.ini from the template
      3. starts MariaDB once with an init file that sets the root password and creates the
         'baqalin' database and user (accepted from 127.0.0.1 only)
      4. writes config\db-root.cnf (used to stop MariaDB) and app\.env (database settings)
      5. runs `php spark env:provision`, which generates the CodeIgniter encryption.key and throttle.key
    The app's own migrations create the tables on the first sign-in (the login page).

.PARAMETER AppRoot
    The BAQALIN install folder (the folder that contains app\, runtime\ and config\).
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$AppRoot
)

$ErrorActionPreference = 'Stop'

$AppRoot   = (Resolve-Path -LiteralPath $AppRoot).Path
$DataDir   = Join-Path $AppRoot 'data'
$LogFile   = Join-Path $DataDir 'setup.log'
$Marker    = Join-Path $DataDir '.initialized'
$MariaRoot = Join-Path $AppRoot 'runtime\mariadb'
$MariaBin  = Join-Path $MariaRoot 'bin'
$MariaData = Join-Path $DataDir 'mariadb'
$PhpDir    = Join-Path $AppRoot 'runtime\php'
$PhpExe    = Join-Path $PhpDir 'php.exe'
$PhpIni    = Join-Path $PhpDir 'php.ini'
$AppDir    = Join-Path $AppRoot 'app'
$ConfigDir = Join-Path $AppRoot 'config'
$DbPort    = 3307
$WebPort   = 8085
$DbName    = 'baqalin'
$DbUser    = 'baqalin'
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

New-Item -ItemType Directory -Force -Path $DataDir | Out-Null

function Write-Log([string]$Message) {
    $line = '{0} {1}' -f (Get-Date -Format 's'), $Message
    Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8
    Write-Host $line
}

function New-Secret([int]$Length) {
    # Letters and digits without look-alike characters.
    $alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789'
    $bytes = New-Object byte[] $Length
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $rng.GetBytes($bytes)
    $rng.Dispose()
    $chars = foreach ($b in $bytes) { $alphabet[$b % $alphabet.Length] }
    return -join $chars
}

function Test-Port([int]$Port) {
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $iar = $client.BeginConnect('127.0.0.1', $Port, $null, $null)
        if ($iar.AsyncWaitHandle.WaitOne(500)) {
            $client.EndConnect($iar)
            return $true
        }
        return $false
    }
    catch {
        return $false
    }
    finally {
        $client.Close()
    }
}

function Write-MyIni {
    $template = Get-Content -LiteralPath (Join-Path $ConfigDir 'my.ini.template') -Raw
    $base = $MariaRoot -replace '\\', '/'
    $data = $MariaData -replace '\\', '/'
    $logs = $DataDir -replace '\\', '/'
    $text = $template.Replace('{{BASEDIR}}', $base)
    $text = $text.Replace('{{DATADIR}}', $data)
    $text = $text.Replace('{{LOGDIR}}', $logs)
    [System.IO.File]::WriteAllText((Join-Path $ConfigDir 'my.ini'), $text, $Utf8NoBom)
}

function Invoke-Hidden([string]$Exe, [string[]]$Arguments, [string]$WorkDir) {
    $out = Join-Path $DataDir 'setup-tool.out.log'
    $err = Join-Path $DataDir 'setup-tool.err.log'
    $p = Start-Process -FilePath $Exe -ArgumentList $Arguments -WorkingDirectory $WorkDir `
        -WindowStyle Hidden -PassThru -Wait -RedirectStandardOutput $out -RedirectStandardError $err
    foreach ($f in $out, $err) {
        if (Test-Path -LiteralPath $f) {
            Get-Content -LiteralPath $f | ForEach-Object { Add-Content -LiteralPath $LogFile -Value ('  ' + $_) -Encoding UTF8 }
            Remove-Item -LiteralPath $f -Force
        }
    }
    if ($p.ExitCode -ne 0) {
        throw ([System.IO.Path]::GetFileName($Exe) + ' exited with code ' + $p.ExitCode)
    }
}

# ---------------------------------------------------------------------------
$exitCode    = 0
$mysqld      = $null
$createdData = $false
$initSql     = Join-Path $ConfigDir 'init.sql'

try {
    if (Test-Path -LiteralPath $Marker) {
        Write-Log 'Already initialized; nothing to do.'
    }
    else {
        Write-Log 'Starting first-run database setup.'

        foreach ($required in @($MariaBin, $PhpExe, $PhpIni, (Join-Path $AppDir 'spark'), (Join-Path $ConfigDir 'my.ini.template'))) {
            if (-not (Test-Path -LiteralPath $required)) { throw "Missing component: $required" }
        }

        $rootPw = New-Secret 24
        $appPw  = New-Secret 24

        Write-MyIni

        # 1. System tables. A data folder without the 'mysql' system schema is left over from an earlier failed run.
        $installDb = Join-Path $MariaBin 'mariadb-install-db.exe'
        if (-not (Test-Path -LiteralPath $installDb)) { $installDb = Join-Path $MariaBin 'mysql_install_db.exe' }
        if (-not (Test-Path -LiteralPath (Join-Path $MariaData 'mysql'))) {
            if (Test-Path -LiteralPath $MariaData) { Remove-Item -LiteralPath $MariaData -Recurse -Force }
            $createdData = $true
            Write-Log 'Creating MariaDB system tables.'
            # mariadb-install-db derives its base directory from its own location; it has no --basedir option.
            Invoke-Hidden $installDb @("--datadir=`"$MariaData`"") $MariaRoot
        }

        # 2. Root password, app database and app user. This file holds passwords and is deleted in 'finally'.
        $sql = @"
ALTER USER 'root'@'localhost' IDENTIFIED BY '$rootPw';
CREATE USER IF NOT EXISTS 'root'@'127.0.0.1' IDENTIFIED BY '$rootPw';
ALTER USER 'root'@'127.0.0.1' IDENTIFIED BY '$rootPw';
CREATE DATABASE IF NOT EXISTS $DbName CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '$DbUser'@'127.0.0.1' IDENTIFIED BY '$appPw';
ALTER USER '$DbUser'@'127.0.0.1' IDENTIFIED BY '$appPw';
GRANT ALL PRIVILEGES ON $DbName.* TO '$DbUser'@'127.0.0.1';
FLUSH PRIVILEGES;
"@
        [System.IO.File]::WriteAllText($initSql, $sql, $Utf8NoBom)

        Write-Log 'Starting MariaDB once to set passwords and create the database.'
        $mysqldPath = Join-Path $MariaBin 'mysqld.exe'
        $mysqld = Start-Process -FilePath $mysqldPath `
            -ArgumentList @("--defaults-file=`"$(Join-Path $ConfigDir 'my.ini')`"", "--init-file=`"$initSql`"") `
            -WorkingDirectory $MariaRoot -WindowStyle Hidden -PassThru

        $up = $false
        for ($i = 0; $i -lt 120 -and -not $up; $i++) {
            if ($mysqld.HasExited) { break }
            $up = Test-Port $DbPort
            if (-not $up) { Start-Sleep -Milliseconds 500 }
        }
        if (-not $up) { throw 'MariaDB did not start during setup. See data\mariadb\*.err' }

        # 3. Credentials for the launcher to stop MariaDB later, then a clean shutdown.
        $rootCnf = Join-Path $ConfigDir 'db-root.cnf'
        $cnfText = "[client]`r`nuser=root`r`npassword=$rootPw`r`nhost=127.0.0.1`r`nport=$DbPort`r`n"
        [System.IO.File]::WriteAllText($rootCnf, $cnfText, $Utf8NoBom)

        $admin = Join-Path $MariaBin 'mariadb-admin.exe'
        if (-not (Test-Path -LiteralPath $admin)) { $admin = Join-Path $MariaBin 'mysqladmin.exe' }
        Invoke-Hidden $admin @("--defaults-extra-file=`"$rootCnf`"", 'shutdown') $MariaRoot
        if (-not $mysqld.WaitForExit(30000)) { throw 'MariaDB did not stop after setup.' }
        Write-Log 'MariaDB configured and stopped.'

        # 4. Database settings for the app. DBPrefix stays 'ospos_' so the existing migrations and table names apply.
        $envText = @"
CI_ENVIRONMENT = production
app.baseURL = 'http://127.0.0.1:$WebPort/'
app.allowedHostnames = '127.0.0.1,localhost'
database.default.hostname = '127.0.0.1'
database.default.port = $DbPort
database.default.database = '$DbName'
database.default.username = '$DbUser'
database.default.password = '$appPw'
database.default.DBDriver = 'MySQLi'
database.default.DBPrefix = 'ospos_'
"@
        [System.IO.File]::WriteAllText((Join-Path $AppDir '.env'), $envText, $Utf8NoBom)
        Write-Log 'Wrote app\.env.'

        # 5. Encryption and throttle keys. Runs from the PHP folder so the relative extension_dir resolves.
        # Diagnostics for PHP extension loading (logged to setup.log).
        $extDir = Join-Path $PhpDir 'ext'
        if (Test-Path -LiteralPath $extDir) {
            Get-ChildItem -LiteralPath $extDir -Filter 'php_*.dll' | ForEach-Object { Write-Log ('ext: ' + $_.Name + ' (' + $_.Length + ' bytes)') }
        }
        else { Write-Log 'WARNING: runtime\php\ext is missing.' }
        Invoke-Hidden $PhpExe @('-c', "`"$PhpIni`"", '-m') $PhpDir

        Write-Log 'Generating encryption and throttle keys (spark env:provision).'
        # display_errors=stderr makes PHP fatal errors show up in setup.log (php.ini keeps them off for the web runtime).
        Invoke-Hidden $PhpExe @('-c', "`"$PhpIni`"", '-d', 'display_errors=stderr', '-d', 'display_startup_errors=1', "`"$(Join-Path $AppDir 'spark')`"", 'env:provision') $PhpDir

        New-Item -ItemType File -Force -Path $Marker | Out-Null
        Write-Log 'Setup complete. Sign in to BAQALIN to create the tables and the first admin account.'
    }
}
catch {
    Write-Log ('ERROR: ' + $_.Exception.Message)
    $phpLog = Join-Path $AppDir 'writable\logs\php-errors.log'
    if (Test-Path -LiteralPath $phpLog) {
        Write-Log 'Last lines of php-errors.log:'
        Get-Content -LiteralPath $phpLog -Tail 40 | ForEach-Object { Write-Log ('  ' + $_) }
    }
    $exitCode = 1
    if ($createdData -and -not (Test-Path -LiteralPath $Marker)) {
        # Remove a half-built data folder so the next run starts clean.
        Remove-Item -LiteralPath $MariaData -Recurse -Force -ErrorAction SilentlyContinue
    }
}
finally {
    Remove-Item -LiteralPath $initSql -Force -ErrorAction SilentlyContinue
    if ($mysqld -and -not $mysqld.HasExited) { $mysqld.Kill() }
}

exit $exitCode
