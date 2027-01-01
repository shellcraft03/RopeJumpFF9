#Requires -Version 5.1

[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-AdbVersion {
    param([Parameter(Mandatory = $true)][string]$Executable)

    if (-not (Test-Path -LiteralPath $Executable -PathType Leaf)) {
        return $null
    }

    # A version check does not start the ADB server or contact a device.
    $process = New-Object System.Diagnostics.Process
    try {
        $process.StartInfo.FileName = $Executable
        $process.StartInfo.Arguments = 'version'
        $process.StartInfo.UseShellExecute = $false
        $process.StartInfo.CreateNoWindow = $true
        $process.StartInfo.RedirectStandardOutput = $true
        $process.StartInfo.RedirectStandardError = $true
        $null = $process.Start()
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit(10000)) {
            $process.Kill()
            $null = $process.WaitForExit(2000)
            return $null
        }
        $output = $stdout.GetAwaiter().GetResult()
        $null = $stderr.GetAwaiter().GetResult()
        if ($process.ExitCode -eq 0 -and $output -match 'Android Debug Bridge version') {
            return $output.Trim()
        }
    }
    catch {
        Write-Verbose "Could not run the ADB version check: $Executable"
    }
    finally {
        $process.Dispose()
    }
    return $null
}

function Get-PathWithAdb {
    param(
        [AllowNull()][AllowEmptyString()][string]$PathValue,
        [Parameter(Mandatory = $true)][string]$Directory
    )

    # Keep other entries unchanged, including entries containing variables.
    # Place one copy of the ADB directory first, ahead of any broken ADB copy.
    $entries = New-Object 'System.Collections.Generic.List[string]'
    $entries.Add($Directory)
    $comparison = $Directory.Replace('/', '\').TrimEnd('\')
    if (-not [string]::IsNullOrEmpty($PathValue)) {
        foreach ($entry in ($PathValue -split ';')) {
            $expanded = [Environment]::ExpandEnvironmentVariables($entry.Trim().Trim('"'))
            $normalized = $expanded.Replace('/', '\').TrimEnd('\')
            if (-not [string]::Equals($normalized, $comparison, [StringComparison]::OrdinalIgnoreCase)) {
                $entries.Add($entry)
            }
        }
    }
    return ($entries -join ';')
}

function Get-UserPath {
    # Read the original text without expanding entries such as %USERPROFILE%.
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment')
    if ($null -eq $key) {
        return $null
    }
    try {
        return $key.GetValue('Path', $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
    }
    finally {
        $key.Dispose()
    }
}

function Set-UserPath {
    param([Parameter(Mandatory = $true)][string]$Value)

    if ($null -eq ('RopeJumpFF9.EnvironmentNotification' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace RopeJumpFF9 {
    public static class EnvironmentNotification {
        [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        public static extern IntPtr SendMessageTimeout(
            IntPtr window, uint message, UIntPtr wParam, string lParam,
            uint flags, uint timeout, out UIntPtr result);
    }
}
'@
    }

    $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Environment')
    try {
        $key.SetValue('Path', $Value, [Microsoft.Win32.RegistryValueKind]::ExpandString)
    }
    finally {
        if ($null -ne $key) { $key.Dispose() }
    }

    # Notify Windows so newly opened terminals can inherit the updated PATH.
    try {
        $result = [UIntPtr]::Zero
        $notified = [RopeJumpFF9.EnvironmentNotification]::SendMessageTimeout(
            [IntPtr]0xffff, 0x001a, [UIntPtr]::Zero, 'Environment', 2, 5000, [ref]$result)
        if ($notified -eq [IntPtr]::Zero) {
            throw 'Environment change notification timed out.'
        }
    }
    catch {
        Write-Warning 'The user PATH was saved, but Windows could not be notified. If new terminals cannot find ADB, sign out and sign in again. This PowerShell session is ready.'
    }
}

function Enable-AdbPath {
    param([Parameter(Mandatory = $true)][string]$Directory)

    $previousSessionPath = $env:Path
    try {
        $previousUserPath = Get-UserPath
        $updatedUserPath = Get-PathWithAdb -PathValue $previousUserPath -Directory $Directory
        $env:Path = Get-PathWithAdb -PathValue $previousSessionPath -Directory $Directory
        $command = Get-Command -Name adb.exe -CommandType Application -ErrorAction SilentlyContinue
        $version = $null
        if ($null -ne $command) {
            $version = Get-AdbVersion -Executable $command.Source
        }
        if (-not $version) {
            throw 'The installed ADB could not be run through PATH.'
        }
        if ($updatedUserPath -cne $previousUserPath) {
            Set-UserPath -Value $updatedUserPath
        }
        return $version
    }
    catch {
        $env:Path = $previousSessionPath
        throw "Could not configure the user PATH. The session PATH was restored. $($_.Exception.Message)"
    }
}

function Install-Adb {
    if ($env:OS -ne 'Windows_NT') {
        throw 'This installer requires Windows.'
    }

    $command = Get-Command -Name adb.exe -CommandType Application -ErrorAction SilentlyContinue
    if ($null -ne $command) {
        $version = Get-AdbVersion -Executable $command.Source
        if ($version) {
            Write-Host "ADB is already working on PATH: $($command.Source)"
            Write-Host $version
            Write-Host 'No changes were made.'
            return
        }
        Write-Host 'The ADB found on PATH did not pass the version check.'
    }

    if ([string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        throw 'LOCALAPPDATA is not set. Run this script from your Windows user account.'
    }
    $androidDirectory = Join-Path $env:LOCALAPPDATA 'Android'
    $installDirectory = Join-Path $androidDirectory 'platform-tools'
    foreach ($directory in @($androidDirectory, $installDirectory)) {
        if ((Test-Path -LiteralPath $directory) -and -not (Test-Path -LiteralPath $directory -PathType Container)) {
            throw "Expected a directory at $directory, but found a file. Move or rename that file before running this installer again."
        }
    }
    $adbExecutable = Join-Path $installDirectory 'adb.exe'
    $version = Get-AdbVersion -Executable $adbExecutable
    if ($version) {
        Write-Host "Reusing the existing installation: $installDirectory"
        Write-Host (Enable-AdbPath -Directory $installDirectory)
        Write-Host 'ADB is ready. The user PATH and this PowerShell session are configured.'
        return
    }

    Write-Host ''
    Write-Host 'Android SDK Platform-Tools is provided by Google under the Android SDK License Agreement.'
    Write-Host 'Review the terms before downloading: https://developer.android.com/studio/terms'
    Write-Host "Installation directory: $installDirectory"
    $answer = Read-Host 'Do you accept the Google license terms and want to download Platform-Tools? [y/N]'
    if ($answer -notmatch '^\s*(y|yes)\s*$') {
        Write-Host 'Installation cancelled. No files or PATH entries were changed.'
        return
    }

    $temporaryDirectory = $null
    $temporaryCreated = $false
    $step = 'creating temporary files'
    try {
        $temporaryRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
        $temporaryDirectory = Join-Path $temporaryRoot ('RopeJumpFF9-adb-' + [Guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $temporaryDirectory
        $temporaryCreated = $true
        $archivePath = Join-Path $temporaryDirectory 'platform-tools.zip'
        $extractionDirectory = Join-Path $temporaryDirectory 'extracted'

        $step = 'downloading Platform-Tools from Google (check your connection and proxy settings)'
        Write-Host 'Downloading the latest Windows Platform-Tools from Google...'
        Invoke-WebRequest -UseBasicParsing -Uri 'https://dl.google.com/android/repository/platform-tools-latest-windows.zip' -OutFile $archivePath -TimeoutSec 300

        $step = 'extracting Platform-Tools'
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory($archivePath, $extractionDirectory)
        $extractedTools = Join-Path $extractionDirectory 'platform-tools'
        foreach ($requiredFile in @('adb.exe', 'AdbWinApi.dll', 'AdbWinUsbApi.dll')) {
            if (-not (Test-Path -LiteralPath (Join-Path $extractedTools $requiredFile) -PathType Leaf)) {
                throw "The downloaded archive is missing $requiredFile."
            }
        }

        $step = 'checking the downloaded ADB'
        if (-not (Get-AdbVersion -Executable (Join-Path $extractedTools 'adb.exe'))) {
            throw 'The downloaded ADB did not pass the version check.'
        }

        $step = 'copying Platform-Tools (close programs using ADB if a file is in use)'
        $null = New-Item -ItemType Directory -Path $androidDirectory -Force
        # Copy the whole package, including DLLs, utilities and license notices.
        Copy-Item -LiteralPath $extractedTools -Destination $androidDirectory -Recurse -Force

        $step = 'validating the installed ADB'
        if (-not (Get-AdbVersion -Executable $adbExecutable)) {
            throw 'The installed ADB did not pass the version check. Try running this installer again.'
        }

        $step = 'configuring PATH'
        Write-Host (Enable-AdbPath -Directory $installDirectory)
        Write-Host "ADB is ready at $installDirectory"
        Write-Host 'The user PATH and this PowerShell session are configured. You can now run adb directly.'
        Write-Host 'Enable USB debugging and install a manufacturer USB driver separately if needed.'
    }
    catch {
        throw "ADB installation failed while $step. $($_.Exception.Message)"
    }
    finally {
        # Only remove the unique temporary directory created by this run.
        if ($temporaryCreated -and (Test-Path -LiteralPath $temporaryDirectory)) {
            try {
                $resolvedDirectory = [IO.Path]::GetFullPath($temporaryDirectory)
                $parent = [IO.Path]::GetDirectoryName($resolvedDirectory)
                if ($parent.TrimEnd('\') -ine $temporaryRoot.TrimEnd('\')) {
                    throw 'The temporary directory is outside the expected location.'
                }
                Remove-Item -LiteralPath $resolvedDirectory -Recurse -Force
            }
            catch {
                Write-Warning "Could not remove temporary files at $temporaryDirectory. Remove this directory manually when it is no longer in use."
            }
        }
    }
}

Install-Adb
