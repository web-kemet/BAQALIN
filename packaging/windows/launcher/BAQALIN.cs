// BAQALIN.exe - desktop launcher for the offline BAQALIN point-of-sale.
//
// 1. Runs first-time database setup (tools\init-db.ps1) if it has not run yet.
// 2. Writes config\my.ini from its template (paths follow the install folder).
// 3. Starts MariaDB (127.0.0.1:3307) and the PHP web server (127.0.0.1:8085) hidden, if they are not already up.
// 4. Opens the app in an app-style Edge window (Chrome as fallback) with its own profile.
// 5. When that window closes, stops only the MariaDB and PHP processes this launcher started.
//
// Compiled by scripts\build-windows-bundle.ps1 with csc.exe from .NET Framework 4 (no SDK needed).

using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Management;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Threading;
using System.Windows.Forms;

internal static class BaqalinLauncher
{
    private const string DbHost = "127.0.0.1";
    private const int DbPort = 3307;
    private const int WebPort = 8085;
    private const string AppUrl = "http://127.0.0.1:8085/";
    private const string MutexName = @"Local\BAQALIN-Launcher";

    private static string Root;
    private static string LogFile;

    // Only processes started by this launcher are stopped on exit. Servers already running are left alone.
    private static Process MysqlProcess;
    private static Process PhpProcess;

    [STAThread]
    private static int Main()
    {
        Root = AppDomain.CurrentDomain.BaseDirectory.TrimEnd(Path.DirectorySeparatorChar);
        Directory.CreateDirectory(Path.Combine(Root, "data"));
        LogFile = Path.Combine(Root, "data", "launcher.log");

        bool firstInstance;
        using (var mutex = new Mutex(true, MutexName, out firstInstance))
        {
            if (!firstInstance)
            {
                // Another launcher already runs the servers. Just open another window on the same profile.
                OpenBrowserOnly();
                return 0;
            }

            try
            {
                Run();
                return 0;
            }
            catch (Exception ex)
            {
                Log("ERROR: " + ex);
                MessageBox.Show(
                    "BAQALIN could not start.\n\n" + ex.Message + "\n\nDetails are in:\n" + LogFile,
                    "BAQALIN", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 1;
            }
            finally
            {
                StopServices();
            }
        }
    }

    private static void Run()
    {
        string phpDir = Path.Combine(Root, "runtime", "php");
        string php = Path.Combine(phpDir, "php.exe");
        string mariaDir = Path.Combine(Root, "runtime", "mariadb");
        string mysqld = Path.Combine(mariaDir, "bin", "mysqld.exe");

        if (!File.Exists(php) || !File.Exists(mysqld))
        {
            throw new InvalidOperationException("The PHP or MariaDB runtime is missing. Reinstall BAQALIN.");
        }

        if (!File.Exists(Path.Combine(Root, "data", ".initialized")))
        {
            Log("First run: setting up the database.");
            int code = RunHidden("powershell.exe",
                "-NoProfile -ExecutionPolicy Bypass -File \"" + Path.Combine(Root, "tools", "init-db.ps1") +
                "\" -AppRoot \"" + Root + "\"",
                Root, 600000);
            if (code != 0)
            {
                throw new InvalidOperationException("Database setup failed (exit code " + code + "). See data\\setup.log.");
            }
        }

        WriteMyIni();

        if (!IsPortOpen(DbHost, DbPort))
        {
            Log("Starting MariaDB.");
            MysqlProcess = StartHidden(mysqld,
                "--defaults-file=\"" + Path.Combine(Root, "config", "my.ini") + "\"", mariaDir);
            if (!WaitForPort(DbHost, DbPort, 60))
            {
                throw new InvalidOperationException("The database did not start. See data\\mariadb\\*.err and data\\mariadb-error.log.");
            }
        }

        if (!IsPortOpen("127.0.0.1", WebPort))
        {
            Log("Starting the web server.");
            string args =
                "-c \"" + Path.Combine(phpDir, "php.ini") + "\" " +
                "-S 127.0.0.1:" + WebPort + " " +
                "-t \"" + Path.Combine(Root, "app", "public") + "\" " +
                "\"" + Path.Combine(Root, "router.php") + "\"";
            PhpProcess = StartHidden(php, args, phpDir);
            if (!WaitForHttp(AppUrl, 60))
            {
                throw new InvalidOperationException("The web server did not respond on port " + WebPort + ".");
            }
        }

        OpenBrowserAndWait();
    }

    // ---- browser ---------------------------------------------------------------------------

    private static void OpenBrowserOnly()
    {
        string profile = ProfileDir();
        string browser = FindBrowser();
        if (browser == null)
        {
            Process.Start(AppUrl);
            return;
        }
        Process.Start(new ProcessStartInfo(browser, AppArgs(profile)) { UseShellExecute = false });
    }

    private static void OpenBrowserAndWait()
    {
        string profile = ProfileDir();
        string browser = FindBrowser();

        if (browser == null)
        {
            // No Edge or Chrome: use the default browser. Keep the servers up until the user clicks OK.
            Log("No Edge or Chrome found; opening the default browser.");
            Process.Start(AppUrl);
            MessageBox.Show(
                "BAQALIN is running at " + AppUrl + ".\n\nClick OK to stop BAQALIN when you are finished.",
                "BAQALIN", MessageBoxButtons.OK, MessageBoxIcon.Information);
            return;
        }

        Log("Opening " + browser + " in app mode.");
        using (Process window = Process.Start(new ProcessStartInfo(browser, AppArgs(profile)) { UseShellExecute = false }))
        {
            window.WaitForExit();
        }

        // Edge and Chrome can hand the window to a running copy and exit early. Wait until no window uses our profile.
        while (BrowserUsesProfile(profile))
        {
            Thread.Sleep(2000);
        }
        Log("App window closed.");
    }

    private static string ProfileDir()
    {
        string profile = Path.Combine(Root, "data", "browser-profile");
        Directory.CreateDirectory(profile);
        return profile;
    }

    private static string AppArgs(string profile)
    {
        return "--app=" + AppUrl + " --user-data-dir=\"" + profile + "\" --no-first-run --no-default-browser-check";
    }

    private static string FindBrowser()
    {
        string[] candidates =
        {
            Combine(Environment.GetEnvironmentVariable("ProgramFiles(x86)"), @"Microsoft\Edge\Application\msedge.exe"),
            Combine(Environment.GetEnvironmentVariable("ProgramFiles"), @"Microsoft\Edge\Application\msedge.exe"),
            Combine(Environment.GetEnvironmentVariable("ProgramFiles"), @"Google\Chrome\Application\chrome.exe"),
            Combine(Environment.GetEnvironmentVariable("ProgramFiles(x86)"), @"Google\Chrome\Application\chrome.exe"),
            Combine(Environment.GetEnvironmentVariable("LOCALAPPDATA"), @"Google\Chrome\Application\chrome.exe")
        };
        foreach (string c in candidates)
        {
            if (c != null && File.Exists(c)) return c;
        }
        return null;
    }

    private static string Combine(string baseDir, string relative)
    {
        return string.IsNullOrEmpty(baseDir) ? null : Path.Combine(baseDir, relative);
    }

    private static bool BrowserUsesProfile(string profile)
    {
        try
        {
            using (var searcher = new ManagementObjectSearcher(
                "SELECT CommandLine FROM Win32_Process WHERE Name = 'msedge.exe' OR Name = 'chrome.exe'"))
            {
                foreach (ManagementObject item in searcher.Get())
                {
                    object cmd = item["CommandLine"];
                    if (cmd != null && cmd.ToString().IndexOf(profile, StringComparison.OrdinalIgnoreCase) >= 0)
                    {
                        return true;
                    }
                }
            }
        }
        catch (Exception ex)
        {
            Log("Window check failed: " + ex.Message);
        }
        return false;
    }

    // ---- services --------------------------------------------------------------------------

    private static void StopServices()
    {
        try
        {
            if (PhpProcess != null && !PhpProcess.HasExited)
            {
                Log("Stopping the web server.");
                PhpProcess.Kill();
                PhpProcess.WaitForExit(5000);
            }
        }
        catch (Exception ex)
        {
            Log("Stopping the web server failed: " + ex.Message);
        }

        try
        {
            if (MysqlProcess != null && !MysqlProcess.HasExited)
            {
                Log("Stopping MariaDB.");
                string admin = Path.Combine(Root, "runtime", "mariadb", "bin", "mariadb-admin.exe");
                if (!File.Exists(admin))
                {
                    admin = Path.Combine(Root, "runtime", "mariadb", "bin", "mysqladmin.exe");
                }
                if (File.Exists(admin))
                {
                    RunHidden(admin,
                        "--defaults-extra-file=\"" + Path.Combine(Root, "config", "db-root.cnf") + "\" shutdown",
                        Root, 30000);
                }
                // Clean shutdown first. Force-stop only if MariaDB is still running after 30 seconds.
                if (!MysqlProcess.WaitForExit(30000))
                {
                    Log("MariaDB did not stop in time; forcing it. InnoDB recovers on the next start.");
                    MysqlProcess.Kill();
                }
            }
        }
        catch (Exception ex)
        {
            Log("Stopping MariaDB failed: " + ex.Message);
        }
    }

    // ---- helpers ---------------------------------------------------------------------------

    private static void WriteMyIni()
    {
        string template = File.ReadAllText(Path.Combine(Root, "config", "my.ini.template"));
        string text = template
            .Replace("{{BASEDIR}}", Slash(Path.Combine(Root, "runtime", "mariadb")))
            .Replace("{{DATADIR}}", Slash(Path.Combine(Root, "data", "mariadb")))
            .Replace("{{LOGDIR}}", Slash(Path.Combine(Root, "data")));
        File.WriteAllText(Path.Combine(Root, "config", "my.ini"), text, new UTF8Encoding(false));
    }

    private static string Slash(string path)
    {
        return path.Replace('\\', '/');
    }

    private static Process StartHidden(string exe, string args, string workDir)
    {
        var psi = new ProcessStartInfo(exe, args)
        {
            WorkingDirectory = workDir,
            UseShellExecute = false,
            CreateNoWindow = true,
            WindowStyle = ProcessWindowStyle.Hidden
        };
        return Process.Start(psi);
    }

    private static int RunHidden(string exe, string args, string workDir, int timeoutMs)
    {
        using (Process p = StartHidden(exe, args, workDir))
        {
            if (!p.WaitForExit(timeoutMs))
            {
                p.Kill();
                return -1;
            }
            return p.ExitCode;
        }
    }

    private static bool IsPortOpen(string host, int port)
    {
        try
        {
            using (var client = new TcpClient())
            {
                IAsyncResult ar = client.BeginConnect(host, port, null, null);
                if (ar.AsyncWaitHandle.WaitOne(500))
                {
                    client.EndConnect(ar);
                    return client.Connected;
                }
                return false;
            }
        }
        catch
        {
            return false;
        }
    }

    private static bool WaitForPort(string host, int port, int seconds)
    {
        DateTime end = DateTime.UtcNow.AddSeconds(seconds);
        while (DateTime.UtcNow < end)
        {
            if (IsPortOpen(host, port)) return true;
            Thread.Sleep(500);
        }
        return false;
    }

    private static bool WaitForHttp(string url, int seconds)
    {
        DateTime end = DateTime.UtcNow.AddSeconds(seconds);
        while (DateTime.UtcNow < end)
        {
            try
            {
                var req = (HttpWebRequest)WebRequest.Create(url);
                req.Proxy = null;
                req.Timeout = 3000;
                req.AllowAutoRedirect = false;
                using (var resp = (HttpWebResponse)req.GetResponse())
                {
                    return true; // any HTTP answer means the server is up
                }
            }
            catch (WebException ex)
            {
                if (ex.Response != null) return true;
            }
            catch
            {
                // not up yet
            }
            Thread.Sleep(500);
        }
        return false;
    }

    private static void Log(string message)
    {
        try
        {
            File.AppendAllText(LogFile, DateTime.Now.ToString("s") + " " + message + Environment.NewLine);
        }
        catch
        {
            // logging must never stop the launcher
        }
    }
}
