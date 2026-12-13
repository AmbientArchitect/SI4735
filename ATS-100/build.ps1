<#
.SYNOPSIS
  Builds, and optionally flashes, the ATS-100 version of the Si473x V4.1 firmware
  (TTGO_T-Display/Si473x_Rotary_Encoder_Interface_V4.1).

.DESCRIPTION
  The toolchain (arduino-cli, ESP32 core, libraries) is kept in -ToolsDir, outside this repository.
  If it is missing, it is installed automatically. -Setup forces a reinstall.
  Needs git and esptool (pip install esptool) on PATH.

.EXAMPLE
  .\build.ps1                  # compile and write ATS100-V4.1-merged.bin next to this script
.EXAMPLE
  .\build.ps1 -Flash           # compile, then flash the radio on COM3
.EXAMPLE
  .\build.ps1 -Flash -Port COM5
#>
param(
    [switch]$Setup,
    [switch]$Flash,
    [string]$Port = 'COM3',
    [string]$ToolsDir = (Join-Path $env:USERPROFILE 'ats100-build'),
    [string]$OutFile = (Join-Path $PSScriptRoot 'ATS100-V4.1-merged.bin')
)
$ErrorActionPreference = 'Stop'

$RepoRoot   = Split-Path -Parent $PSScriptRoot
$SketchName = 'Si473x_Rotary_Encoder_Interface_V4.1'
$Sketch     = Join-Path $RepoRoot "TTGO_T-Display\$SketchName"
$Cli        = Join-Path $ToolsDir 'tools\arduino-cli.exe'
$Config     = Join-Path $ToolsDir 'arduino-cli.yaml'
$BuildDir   = Join-Path $ToolsDir 'out'
$Libraries  = Join-Path $ToolsDir 'sketchbook\libraries'
$CoreVer    = '2.0.17'
$Fqbn       = 'esp32:esp32:esp32:PartitionScheme=huge_app,FlashSize=4M,FlashMode=dio,FlashFreq=80,CPUFreq=240'

function Invoke-Native([string]$Exe, [string[]]$Arguments) {
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Exe $($Arguments[0..2] -join ' ') ... failed (exit code $LASTEXITCODE)" }
}

function Install-Toolchain {
    Write-Host "== Installing toolchain in $ToolsDir" -ForegroundColor Cyan
    New-Item -ItemType Directory -Force (Join-Path $ToolsDir 'tools') | Out-Null

    if (-not (Test-Path $Cli)) {
        $zip = Join-Path $ToolsDir 'tools\arduino-cli.zip'
        Invoke-WebRequest 'https://downloads.arduino.cc/arduino-cli/arduino-cli_latest_Windows_64bit.zip' -OutFile $zip -UseBasicParsing
        Expand-Archive $zip -DestinationPath (Join-Path $ToolsDir 'tools') -Force
    }

    # Keep every download inside $ToolsDir rather than the user profile
    $d = $ToolsDir -replace '\\', '/'
    $yaml = "board_manager:`n  additional_urls:`n    - https://espressif.github.io/arduino-esp32/package_esp32_index.json`n" +
            "directories:`n  data: $d/arduino15`n  downloads: $d/arduino15/staging`n  user: $d/sketchbook`n"
    [IO.File]::WriteAllText($Config, $yaml)

    Invoke-Native $Cli @('--config-file', $Config, 'core', 'update-index')
    Invoke-Native $Cli @('--config-file', $Config, 'core', 'install', "esp32:esp32@$CoreVer")
    Invoke-Native $Cli @('--config-file', $Config, 'lib', 'update-index')
    Invoke-Native $Cli @('--config-file', $Config, 'lib', 'install', 'PU2CLR SI4735@2.1.8', 'TFT_eSPI@2.5.43')

    # Battery18650Stats is not in the Arduino library index
    $battery = Join-Path $Libraries 'Battery18650Stats'
    if (-not (Test-Path $battery)) {
        Invoke-Native git @('clone', '-q', 'https://github.com/danilopinotti/Battery18650Stats.git', $battery)
        Invoke-Native git @('-C', $battery, 'checkout', '-q', '9680141ada5f6f42a1dd0783f6f830937387065d')
    }

    # Point TFT_eSPI at the TTGO T-Display setup (ST7789, 135x240), which matches the ATS-100 screen
    $select = Join-Path $Libraries 'TFT_eSPI\User_Setup_Select.h'
    $text = [IO.File]::ReadAllText($select)
    $text = $text -replace '(?m)^#include <User_Setup\.h>', '//#include <User_Setup.h>'
    $text = $text -replace '(?m)^//#include <User_Setups/Setup25_TTGO_T_Display\.h>', '#include <User_Setups/Setup25_TTGO_T_Display.h>'
    [IO.File]::WriteAllText($select, $text)
}

if ($ToolsDir.Length -gt 40) {
    # The ESP32 link command lists every object file with its full path; a long ToolsDir
    # pushes it past Windows' 32k command-line limit ("The filename or extension is too long").
    Write-Warning "ToolsDir '$ToolsDir' is long; the compile may fail. Use a short path such as C:\ats100-build."
}
if (-not (Get-Command esptool -ErrorAction SilentlyContinue)) {
    throw 'esptool not found on PATH. Install it with: python -m pip install esptool'
}
if ($Setup -or -not (Test-Path $Cli) -or -not (Test-Path (Join-Path $Libraries 'Battery18650Stats'))) {
    Install-Toolchain
}

Write-Host "== Compiling $SketchName" -ForegroundColor Cyan
Invoke-Native $Cli @('--config-file', $Config, 'compile', '--fqbn', $Fqbn, '--output-dir', $BuildDir, $Sketch)

Write-Host "== Merging into $OutFile" -ForegroundColor Cyan
$bin = Join-Path $BuildDir "$SketchName.ino"
$bootApp0 = Join-Path $ToolsDir "arduino15\packages\esp32\hardware\esp32\$CoreVer\tools\partitions\boot_app0.bin"
Invoke-Native esptool @('--chip', 'esp32', 'merge-bin', '-o', $OutFile,
    '--flash-mode', 'dio', '--flash-freq', '80m', '--flash-size', '4MB',
    '0x1000', "$bin.bootloader.bin", '0x8000', "$bin.partitions.bin", '0xe000', $bootApp0, '0x10000', "$bin.bin")

if ($Flash) {
    Write-Host "== Flashing radio on $Port" -ForegroundColor Cyan
    Invoke-Native esptool @('--chip', 'esp32', '--port', $Port, '--baud', '460800', 'write-flash', '0x0', $OutFile)
}
Write-Host '== Done' -ForegroundColor Green
