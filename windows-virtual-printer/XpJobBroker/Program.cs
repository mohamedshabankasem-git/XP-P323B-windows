using System.Diagnostics;
using System.Text.Json;
using Microsoft.Win32;

internal static class Program
{
    private const string RegistryKeyPath = @"Software\XP-P323B\Windows";

    private static int Main()
    {
        try
        {
            var localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            var packageRoot = Path.Combine(localAppData, "Packages");
            if (!Directory.Exists(packageRoot))
                throw new DirectoryNotFoundException($"Windows package data directory was not found: {packageRoot}");

            // A machine can retain package folders from previous MSIX versions.
            // Select the package folder that actually contains the newest pending job,
            // rather than whichever directory enumeration happens to return first.
            var packageJobs = Directory.GetDirectories(packageRoot, "XP323B.VirtualPrinter_*")
                .Select(path => Path.Combine(path, "LocalState", "VirtualPrinterJobs"))
                .Where(Directory.Exists)
                .Select(path => new
                {
                    Path = path,
                    LatestJob = Directory.EnumerateFiles(path, "*.json")
                        .Select(file => new FileInfo(file))
                        .OrderByDescending(file => file.LastWriteTimeUtc)
                        .FirstOrDefault()
                })
                .Where(item => item.LatestJob is not null)
                .OrderByDescending(item => item.LatestJob!.LastWriteTimeUtc)
                .FirstOrDefault()?.Path;

            if (packageJobs is null)
                return 0;

            var appExe = Registry.GetValue(
                $@"HKEY_CURRENT_USER\{RegistryKeyPath}",
                "AppExePath",
                null) as string;
            if (string.IsNullOrWhiteSpace(appExe) || !File.Exists(appExe))
                throw new FileNotFoundException(
                    "The installed XP-P323B application executable was not found. Repair the application installation.",
                    appExe);

            var staging = Path.Combine(localAppData, "XP-P323B", "VirtualPrinterJobs");
            Directory.CreateDirectory(staging);
            RemoveExpiredFiles(staging);
            RemoveExpiredFiles(packageJobs);

            foreach (var metadataPath in Directory.EnumerateFiles(packageJobs, "*.json"))
            {
                var claimPath = metadataPath + ".processing";
                try
                {
                    File.Move(metadataPath, claimPath);
                }
                catch (IOException)
                {
                    continue;
                }

                try
                {
                    using var document = JsonDocument.Parse(File.ReadAllText(claimPath));
                    var root = document.RootElement;
                    var id = root.GetProperty("id").GetString();
                    var convertedFile = root.GetProperty("convertedFile").GetString();
                    if (string.IsNullOrWhiteSpace(id) || !Guid.TryParseExact(id, "N", out _) ||
                        string.IsNullOrWhiteSpace(convertedFile))
                        throw new InvalidDataException("The print job metadata is incomplete or invalid.");

                    var safeFileName = Path.GetFileName(convertedFile);
                    if (string.IsNullOrWhiteSpace(safeFileName) ||
                        !string.Equals(safeFileName, convertedFile, StringComparison.Ordinal))
                        throw new InvalidDataException("The converted PDF filename is invalid.");

                    var sourcePath = Path.Combine(packageJobs, safeFileName);
                    if (!File.Exists(sourcePath))
                        throw new FileNotFoundException("The converted PDF is missing from the active package job folder.", sourcePath);

                    var sourceInfo = new FileInfo(sourcePath);
                    if (sourceInfo.Length <= 0 || sourceInfo.Length > 256L * 1024 * 1024)
                        throw new InvalidDataException("The converted PDF is empty or exceeds the 256 MB job limit.");

                    var targetPath = Path.Combine(staging, id + ".pdf");
                    File.Copy(sourcePath, targetPath, overwrite: true);
                    if (!File.Exists(targetPath) || new FileInfo(targetPath).Length != sourceInfo.Length)
                        throw new IOException($"The PDF could not be staged completely: {targetPath}");

                    var paperWidth = root.TryGetProperty("paperWidth", out var widthElement) &&
                        widthElement.TryGetInt32(out var selectedWidth) &&
                        (selectedWidth == 384 || selectedWidth == 400 || selectedWidth == 576)
                            ? selectedWidth
                            : 384;

                    var directPrint = Convert.ToInt32(Registry.GetValue(
                        $@"HKEY_CURRENT_USER\{RegistryKeyPath}", "DirectPrintOnOpen", 0) ?? 0) != 0;
                    var start = new ProcessStartInfo(appExe)
                    {
                        UseShellExecute = false,
                        CreateNoWindow = directPrint,
                        WindowStyle = directPrint ? ProcessWindowStyle.Hidden : ProcessWindowStyle.Normal,
                        WorkingDirectory = Path.GetDirectoryName(appExe)!
                    };
                    if (directPrint)
                    {
                        start.ArgumentList.Add("--direct-print-hidden");
                        start.ArgumentList.Add("--paper-width=" + paperWidth);
                    }
                    start.ArgumentList.Add(targetPath);

                    var launched = Process.Start(start);
                    if (launched is null)
                        throw new InvalidOperationException("Windows did not start the XP-P323B desktop application.");

                    File.WriteAllText(Path.Combine(staging, id + ".dispatched"), DateTimeOffset.UtcNow.ToString("O"));
                    File.Delete(claimPath);
                }
                catch
                {
                    if (File.Exists(claimPath) && !File.Exists(metadataPath))
                        File.Move(claimPath, metadataPath);
                    throw;
                }
            }

            return 0;
        }
        catch (Exception exception)
        {
            var logDirectory = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "XP-P323B", "Logs");
            Directory.CreateDirectory(logDirectory);
            File.AppendAllText(Path.Combine(logDirectory, "virtual-printer-broker.log"),
                $"[{DateTimeOffset.UtcNow:O}] {exception}{Environment.NewLine}");
            return 1;
        }
    }

    private static void RemoveExpiredFiles(string directory)
    {
        foreach (var file in Directory.EnumerateFiles(directory))
        {
            try
            {
                if (DateTime.UtcNow - File.GetLastWriteTimeUtc(file) > TimeSpan.FromHours(24))
                    File.Delete(file);
            }
            catch
            {
                // An in-use document is left for a later cleanup pass.
            }
        }
    }
}
