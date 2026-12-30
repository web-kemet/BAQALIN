# Windows installer (offline, per-user)

This builds `BAQALIN-Setup.exe`, a single installer that copies the app, PHP, MariaDB and the launcher to
`%LOCALAPPDATA%\BAQALIN`. It needs no administrator rights and no internet connection at install time.
Copy the `.exe` to a USB drive and run it on a store PC.

> **Status:** the scripts and configuration are written and checked by reading only. The build and install
> have not been run on Windows yet. Run the first build on a Windows machine and test an install
> before using it in a store.

## What the installer contains

| Part | Source | Installed to |
|---|---|---|
| Production app | `dist\app` (built from this repo) | `{app}\app` (web root `{app}\app\public`) |
| PHP 8.2+ | your PHP ZIP | `{app}\runtime\php` |
| MariaDB 10.6+ | your MariaDB ZIP | `{app}\runtime\mariadb` |
| Launcher | `BAQALIN.exe` (C#) | `{app}\BAQALIN.exe` |
| First-run setup | `packaging\windows\init-db.ps1` | `{app}\tools\` |
| Data (created at install) | MariaDB files, logs, browser profile | `{app}\data\` |

Ports used locally (both on 127.0.0.1 only): **3307** for MariaDB and **8085** for the web app.

## Step 1: Put the runtime ZIPs in the right folder

Download these two ZIPs on the build machine and copy them to `packaging\windows\runtime-src\`:

1. **PHP 8.2 or newer, NTS x64.** From <https://windows.php.net/download/>, the ZIP named like
   `php-8.3.x-nts-Win32-vs16-x64.zip`. Use the **non-thread-safe** build (`nts`). PHP 8.2 security
   support ends at the end of 2026, so PHP 8.3 or 8.4 is the better choice.
2. **MariaDB 10.6 or newer, Windows x64 ZIP.** From <https://mariadb.org/download/>, the file named like
   `mariadb-10.11.x-winx64.zip`. Use the ZIP, not the MSI. MariaDB 10.6 is past its end-of-life date, so
   prefer 10.11 or 11.4 LTS.

The folder should look like this (the ZIPs are not committed to Git):

```
packaging\windows\runtime-src\
    README.txt
    php-8.3.x-nts-Win32-vs16-x64.zip
    mariadb-10.11.x-winx64.zip
```

The PHP ZIP must include the extensions listed in `packaging\windows\php.ini`. The default Windows ZIP does.

## Step 2: Build the installer

Install these on the build machine (one time):

- Node.js 22 or newer (<https://nodejs.org/>)
- Composer 2 (<https://getcomposer.org/>)
- Inno Setup 6 (<https://jrsoftware.org/isinfo.php>)
- .NET Framework 4.x is already part of Windows 10 and 11 (it provides `csc.exe` for the launcher)

Then, from the repository root, run:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\build-windows-bundle.ps1
```

The script:

1. runs `composer install --no-dev --optimize-autoloader`
2. runs `npm ci` (uses `package-lock.json` for exact versions)
3. regenerates `public\css\custom-pos-rtl.css` from `custom-pos.css` with rtlcss
4. runs the gulp production build (`npm run build`)
5. fails if any CSS, JS, font or HTML file still loads from an external host
6. copies the production files to `dist\app` (no tests, `node_modules`, `.git`, Docker files, docs, or `.env`)
7. checks the PHP version and extensions, and the MariaDB version
8. builds `BAQALIN.exe` and the icon, then compiles the installer

Output:

- `dist\app\` — the production app
- `dist\BAQALIN-Setup.exe` — copy this file to the USB drive

To rebuild only the app, add `-SkipInstaller`. To set the version, add `-Version 3.4.4-baqalin`.

## Step 3: Install on a store PC

1. Run `BAQALIN-Setup.exe` (no administrator rights needed). Keep the default folder.
2. The installer creates the database and generates the security keys. This takes about a minute.
3. Open BAQALIN from the desktop or Start Menu shortcut. The app opens in its own window.
4. On the first sign-in, follow the setup page to create the admin account. Change the default password.

Closing the BAQALIN window stops the database and the web server, so the database is never left running
in the background.

## Where things are

| What | Where |
|---|---|
| Setup log | `%LOCALAPPDATA%\BAQALIN\data\setup.log` |
| Launcher log | `%LOCALAPPDATA%\BAQALIN\data\launcher.log` |
| Database errors | `%LOCALAPPDATA%\BAQALIN\data\mariadb\*.err` and `data\mariadb-error.log` |
| PHP errors | `%LOCALAPPDATA%\BAQALIN\app\writable\logs\` |
| Database and sales data | `%LOCALAPPDATA%\BAQALIN\data\mariadb\` |
| Database passwords | `config\db-root.cnf` (root) and `app\.env` (app user). Keep both private. |

## Uninstall

Use **Settings → Apps → BAQALIN → Uninstall**. The uninstaller stops BAQALIN and removes the program files
and shortcuts. It **keeps the `data` folder** so sales data survives a reinstall. Delete that folder by hand
if you no longer need it.

## Troubleshooting

- **The window does not open.** Check `data\launcher.log`. Make sure Microsoft Edge or Google Chrome is installed.
- **"The database did not start".** Check whether port 3307 is in use (`netstat -ano | findstr :3307`), then
  check `data\mariadb\*.err`.
- **"The web server did not respond".** Check whether port 8085 is in use.
- **Setup failed.** Read `data\setup.log`, then run `BAQALIN.exe` again. Setup retries from the start.
  If the data folder was partly created, setup deletes it and starts over.
- **Windows SmartScreen warns about an unknown publisher.** The installer and launcher are not code-signed.
  Choose "More info" → "Run anyway", or sign the files with a code-signing certificate before distribution.

## Known limits

- Built for **one PC running one store**. The web server is PHP's built-in server. It is not hardened for
  public or multi-network use, and it serves plain HTTP on localhost only.
- The database and web server bind to 127.0.0.1, so other PCs cannot reach them.
- The installer is English only.
- Runtime behavior has not been tested on Windows yet. Some steps depend on details that need a real
  run to confirm: the MariaDB init-file path, `spark env:provision` on an empty database, and the first-run
  migration page.
