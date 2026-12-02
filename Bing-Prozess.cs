using System;
using System.Collections.Concurrent;
using System.Diagnostics;
using System.IO;
using System.Text;

public sealed class BingProzess : IDisposable
{
    private readonly Process process;
    private readonly string prefix;
    private readonly ConcurrentQueue<string> output = new ConcurrentQueue<string>();

    public BingProzess(string arguments, string directory) : this(arguments, directory, "")
    {
    }

    public BingProzess(string arguments, string directory, string linePrefix)
    {
        prefix = linePrefix;
        process = new Process();
        process.StartInfo = new ProcessStartInfo
        {
            FileName = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe"),
            Arguments = arguments,
            WorkingDirectory = directory,
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            StandardOutputEncoding = Encoding.UTF8,
            StandardErrorEncoding = Encoding.UTF8
        };
        process.OutputDataReceived += RecordLine;
        process.ErrorDataReceived += RecordLine;
        try
        {
            process.Start();
            process.BeginOutputReadLine();
            process.BeginErrorReadLine();
        }
        catch
        {
            process.Dispose();
            throw;
        }
    }

    private void RecordLine(object sender, DataReceivedEventArgs entry)
    {
        if (entry.Data != null)
            output.Enqueue(prefix + entry.Data);
    }

    public string ReadOutput()
    {
        var text = new StringBuilder();
        string line;
        while (output.TryDequeue(out line))
            text.AppendLine(line);
        return text.ToString();
    }

    public bool HasExited { get { return process.HasExited; } }

    public int Finish()
    {
        // Wait for the final lines on both redirected streams.
        process.WaitForExit();
        return process.ExitCode;
    }

    public void Dispose()
    {
        process.Dispose();
    }
}
