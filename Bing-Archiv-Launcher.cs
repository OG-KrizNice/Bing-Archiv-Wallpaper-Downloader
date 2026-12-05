using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Security.Cryptography;
using System.Windows.Forms;

[assembly: AssemblyFileVersion("1.0.2.0")]
[assembly: AssemblyInformationalVersion("1.0.2")]

internal static class Launcher
{
    [STAThread]
    private static int Main(string[] args)
    {
        try
        {
            var assembly = Assembly.GetExecutingAssembly();
            if (args.Length == 1 && args[0] == "--self-test")
            {
                return assembly.GetManifestResourceInfo("Bing-Locale.json") != null
                    && assembly.GetManifestResourceInfo("Bing-Locale.ps1") != null
                    && assembly.GetManifestResourceInfo("Bing-Archiv.ico") != null ? 0 : 1;
            }
            var appFolder = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "Bing-Archiv");
            string version;
            using (var file = File.OpenRead(assembly.Location))
            using (var hash = SHA256.Create())
                version = BitConverter.ToString(hash.ComputeHash(file)).Replace("-", "");

            var scripts = Path.Combine(appFolder, "Programm", version);
            Directory.CreateDirectory(scripts);
            foreach (var name in assembly.GetManifestResourceNames())
            {
                var target = Path.Combine(scripts, name);
                var temporary = target + "." + Guid.NewGuid().ToString("N") + ".tmp";
                try
                {
                    using (var source = assembly.GetManifestResourceStream(name))
                    using (var output = File.Create(temporary))
                        source.CopyTo(output);
                    if (File.Exists(target))
                        File.Replace(temporary, target, null);
                    else
                        File.Move(temporary, target);
                }
                finally
                {
                    File.Delete(temporary);
                }
            }

            var start = new ProcessStartInfo
            {
                FileName = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe"),
                Arguments = "-NoProfile -STA -ExecutionPolicy Bypass -File " +
                    Quote(Path.Combine(scripts, "Bing-Archiv-Fenster.ps1")) +
                    " -InstallationsOrdner " + Quote(Path.GetDirectoryName(assembly.Location)) +
                    " -LauncherDatei " + Quote(assembly.Location),
                WorkingDirectory = scripts,
                UseShellExecute = false,
                CreateNoWindow = true
            };
            using (Process.Start(start)) { }
            return 0;
        }
        catch (Exception error)
        {
            MessageBox.Show(error.Message, "Bing-Archiv", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }

    private static string Quote(string path)
    {
        return "\"" + (path.EndsWith(@"\") ? path + @"\" : path) + "\"";
    }
}
