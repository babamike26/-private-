# start-test.ps1: set up a fresh local test copy of the place and start Rojo.
#
# Usage (from the repo folder, in PowerShell):
#   powershell -ExecutionPolicy Bypass -File tools\start-test.ps1
#   powershell -ExecutionPolicy Bypass -File tools\start-test.ps1 -Game ChariotDodge
#
# Two working folders share one Rojo port (34872), so only one can serve at a time:
#   C:\Users\jonat\Documents\roblox-game-naval   Naval Battle (git worktree, branch jon/naval-*)
#   C:\Users\jonat\Documents\roblox-game         other work (e.g. Gladiator Duels)
# Run this script from the folder whose code you want in Studio; stop the other folder's Rojo first (Ctrl+C).
#
# What it does:
#   1. Renames the old snapshots\test.rbxl to test-<yyyy-MM-dd-HHmm>.rbxl (keeps the newest 5 such backups).
#   2. Tells you how to download a fresh copy of the live place (the one step Studio can't script), then waits
#      and checks that the new test.rbxl is there.
#   3. Copies the Command Bar line that sets ServerStorage.ForceGame to the clipboard.
#   4. Starts "rojo serve default.project.json" in this window (Ctrl+C stops it).
# It never opens or changes the live place, never runs git, and never edits default.project.json.

param(
	[string]$Game = "NavalBattle",
	[string]$Snapshots = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) "snapshots")
)

$ErrorActionPreference = "Stop"
$startTime = Get-Date
$repo = Split-Path -Parent $PSScriptRoot
$testFile = Join-Path $Snapshots "test.rbxl"
$port = 34872

function Stop-WithMessage([string]$message) {
	Write-Host ""
	Write-Host "STOPPED: $message" -ForegroundColor Red
	exit 1
}

# --- 0. checks first, so nothing is renamed if Rojo can't start anyway ---
if (-not (Get-Command rojo -ErrorAction SilentlyContinue)) {
	Stop-WithMessage "rojo is not on PATH. Run 'rokit install' in the repo folder, then try again."
}
if (-not (Test-Path (Join-Path $repo "default.project.json"))) {
	Stop-WithMessage "default.project.json not found in $repo."
}
$listening = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue
if ($listening) {
	Stop-WithMessage "something is already listening on port $port (probably rojo serve in another window). Close it first."
}

# --- 1. back up the old test copy ---
if (-not (Test-Path $Snapshots)) {
	New-Item -ItemType Directory -Path $Snapshots | Out-Null
	Write-Host "Created $Snapshots"
}
if (Test-Path $testFile) {
	$stamp = (Get-Item $testFile).LastWriteTime.ToString("yyyy-MM-dd-HHmm")
	$backup = Join-Path $Snapshots "test-$stamp.rbxl"
	$n = 2
	while (Test-Path $backup) {
		$backup = Join-Path $Snapshots "test-$stamp-$n.rbxl"
		$n++
	}
	Rename-Item -Path $testFile -NewName (Split-Path -Leaf $backup)
	Write-Host "Old test copy saved as $(Split-Path -Leaf $backup)"
}
# keep the newest 5 backups; only files named exactly test-yyyy-MM-dd-HHmm.rbxl (or -N) are ever deleted
$pattern = '^test-\d{4}-\d{2}-\d{2}-\d{4}(-\d+)?\.rbxl$'
$backups = Get-ChildItem -Path $Snapshots -File | Where-Object { $_.Name -match $pattern } |
	Sort-Object LastWriteTime -Descending
if ($backups.Count -gt 5) {
	foreach ($old in $backups | Select-Object -Skip 5) {
		Remove-Item -Path $old.FullName
		Write-Host "Removed old backup $($old.Name)"
	}
}

# --- 2. the manual download ---
Write-Host ""
Write-Host "Download a fresh copy of the live place:" -ForegroundColor Cyan
Write-Host "  1. In Roblox Studio, open the live place (Baba's Mini Games)."
Write-Host "  2. File > Download a Copy... > save as:"
Write-Host "       $testFile"
Write-Host "  3. Close the live place tab. Never use Save to Roblox or Publish."
Write-Host "  4. Open $testFile in Studio."
Write-Host "  5. File > Version History: save a named version (optional but recommended)."
Write-Host ""
Read-Host "Press Enter when test.rbxl is saved and open"

if (-not (Test-Path $testFile)) {
	Stop-WithMessage "$testFile was not found. Download the copy to exactly that path and run this again."
}
if ((Get-Item $testFile).LastWriteTime -lt $startTime) {
	Stop-WithMessage "$testFile is older than this run. Download a fresh copy and run this again."
}
Write-Host "Fresh test copy found." -ForegroundColor Green

# --- 3. ForceGame line ---
$forceLine = "game:GetService(`"ServerStorage`"):SetAttribute(`"ForceGame`", `"$Game`")"
Set-Clipboard -Value $forceLine
Write-Host ""
Write-Host "Copied to the clipboard. Paste it into Studio's Command Bar (View > Command Bar) in the test.rbxl tab and press Enter:" -ForegroundColor Cyan
Write-Host "  $forceLine"
Write-Host "To clear it after testing:"
Write-Host "  game:GetService(`"ServerStorage`"):SetAttribute(`"ForceGame`", `"`")"

# --- 4. Rojo ---
Write-Host ""
Write-Host "Starting rojo serve on port $port. In Studio, click Connect in the Rojo plugin ONLY in the test.rbxl tab." -ForegroundColor Cyan
Write-Host "Press Ctrl+C here to stop Rojo when you are done (then disconnect in the plugin)."
Write-Host ""
Push-Location $repo
try {
	rojo serve default.project.json
} finally {
	Pop-Location
}
