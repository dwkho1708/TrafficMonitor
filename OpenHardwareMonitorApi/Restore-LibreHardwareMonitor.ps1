param(
    [Parameter(Mandatory = $true)]
    [string] $ArchivePath,
    [Parameter(Mandatory = $true)]
    [string] $OutputDirectory
)

$ErrorActionPreference = 'Stop'
$releaseUrl = 'https://github.com/LibreHardwareMonitor/LibreHardwareMonitor/releases/download/v0.9.6/LibreHardwareMonitor.zip'
$releaseSha256 = '086d9f1b5a99e643edc2cfaaac16051685b551e4c5ac0b32a57c58c0e529c001'

# Managed dependency closure of LibreHardwareMonitorLib.dll in the .NET Framework release.
$runtimeFiles = @(
    'LibreHardwareMonitorLib.dll',
    'BlackSharp.Core.dll',
    'DiskInfoToolkit.dll',
    'HidSharp.dll',
    'RAMSPDToolkit-NDD.dll',
    'System.Buffers.dll',
    'System.Memory.dll',
    'System.Numerics.Vectors.dll',
    'System.Runtime.CompilerServices.Unsafe.dll'
)

function Get-ArchiveSha256([IO.Stream] $Stream) {
    $sha256 = [Security.Cryptography.SHA256]::Create()
    try {
        return [BitConverter]::ToString($sha256.ComputeHash($Stream)).Replace('-', '')
    }
    finally {
        $sha256.Dispose()
    }
}

$archivePath = [IO.Path]::GetFullPath($ArchivePath)
$outputPath = [IO.Path]::GetFullPath($OutputDirectory)
if (-not (Test-Path -LiteralPath $archivePath -PathType Leaf)) {
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($archivePath)) | Out-Null
    $pendingArchive = "$archivePath.$PID.download"
    try {
        $client = [Net.WebClient]::new()
        try {
            $client.DownloadFile($releaseUrl, $pendingArchive)
        }
        finally {
            $client.Dispose()
        }
        $pendingStream = [IO.File]::OpenRead($pendingArchive)
        try {
            if ((Get-ArchiveSha256 $pendingStream) -ne $releaseSha256) {
                throw 'The LibreHardwareMonitor download does not match the official release hash.'
            }
        }
        finally {
            $pendingStream.Dispose()
        }
        try {
            [IO.File]::Move($pendingArchive, $archivePath)
        }
        catch [IO.IOException] {
            if (-not [IO.File]::Exists($archivePath)) { throw }
        }
    }
    finally {
        [IO.File]::Delete($pendingArchive)
    }
}

[Reflection.Assembly]::Load('System.IO.Compression, Version=4.0.0.0, Culture=neutral, PublicKeyToken=b77a5c561934e089') | Out-Null
[Reflection.Assembly]::Load('System.IO.Compression.FileSystem, Version=4.0.0.0, Culture=neutral, PublicKeyToken=b77a5c561934e089') | Out-Null
$archiveStream = [IO.File]::Open($archivePath, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
try {
    if ((Get-ArchiveSha256 $archiveStream) -ne $releaseSha256) {
        throw "The LibreHardwareMonitor release hash does not match. Check '$archivePath'."
    }
    $archiveStream.Position = 0
    [IO.Directory]::CreateDirectory($outputPath) | Out-Null
    $archive = [IO.Compression.ZipArchive]::new($archiveStream, [IO.Compression.ZipArchiveMode]::Read, $true)
    try {
        foreach ($fileName in $runtimeFiles) {
            $entry = $archive.GetEntry($fileName)
            if ($null -eq $entry) {
                throw "The verified LibreHardwareMonitor release is missing '$fileName'."
            }
            $destination = Join-Path $outputPath $fileName
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $destination, $true)
        }
    }
    finally {
        $archive.Dispose()
    }
}
finally {
    $archiveStream.Dispose()
}
