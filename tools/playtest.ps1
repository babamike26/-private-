# playtest.ps1: one command to set up (and tear down) a local Studio playtest for one mode.
#
# Usage (PowerShell, from any checkout that has this script):
#   powershell -ExecutionPolicy Bypass -File tools\playtest.ps1 -Mode naval            # Start (default)
#   powershell -ExecutionPolicy Bypass -File tools\playtest.ps1 -Mode naval -Action Stop
#   powershell -ExecutionPolicy Bypass -File tools\playtest.ps1 -Action Status
#   powershell -ExecutionPolicy Bypass -File tools\playtest.ps1 -Mode naval -Action Logs
#   powershell -ExecutionPolicy Bypass -File tools\playtest.ps1 -Action SetBaseMap -From <place.rbxl>
#
# Modes, worktrees, test copies and ForceGame values are in tools\playtest-modes.json.
#
# Start does, in this order:
#   1. Takes the local playtest lock (<snapshots>\playtest-lock.json). Another mode holds it = STOP (-Force to take it).
#   2. Stops every other "rojo serve" and anything else on the Rojo port.
#   3. Builds a clean test copy: base map (<snapshots>\base-map.rbxl) + "rojo build" of the mode's worktree, with
#      ForceGame and the mode's attributes set in the file. The old test copy is kept as a dated backup (newest 5).
#   4. Installs or updates the PlaytestGuard Studio plugin (tools\studio-plugins).
#   5. Starts "rojo serve" from the mode's worktree in the background (log: <worktree>\builds\rojo-serve.log).
#   6. Opens the test copy in Studio.
#   The human (or Claude) then clicks Connect in the Rojo plugin and presses Play.
# Stop: stops that Rojo, saves the Studio logs (see Logs) and releases the lock.
# Logs: copies the Studio log lines (print, warn, errors) since Start to <worktree>\playtest-logs\.
#
# It never opens or changes the live place, never runs git, never edits default.project.json and never
# changes the base map (except SetBaseMap, which keeps a backup).

param(
	[ValidateSet("Start", "Stop", "Status", "Logs", "SetBaseMap")]
	[string]$Action = "Start",
	[string]$Mode,
	[string[]]$Attr = @(),
	[string]$Owner = "",
	[string]$From,
	[switch]$NoBuild,
	[switch]$NoStudio,
	[switch]$Force,
	[string]$Snapshots = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) "snapshots")
)

$ErrorActionPreference = "Stop"
$toolsDir = $PSScriptRoot
$repo = Split-Path -Parent $toolsDir
$config = Get-Content -Raw -Path (Join-Path $toolsDir "playtest-modes.json") | ConvertFrom-Json
$port = [int]$config.rojoPort
$lockFile = Join-Path $Snapshots "playtest-lock.json"
$baseMap = Join-Path $Snapshots $config.baseMap
$pluginSource = Join-Path $toolsDir "studio-plugins\PlaytestGuard.server.lua"
$pluginTarget = Join-Path $env:LOCALAPPDATA "Roblox\Plugins\PlaytestGuard.lua"
$studioLogs = Join-Path $env:LOCALAPPDATA "Roblox\logs"

function Stop-WithMessage([string]$message) {
	Write-Host ""
	Write-Host "STOPPED: $message" -ForegroundColor Red
	exit 1
}

function Step([string]$message) {
	Write-Host "-> $message" -ForegroundColor Cyan
}

function Get-ModeConfig([string]$name) {
	if (-not $name) {
		$names = ($config.modes.PSObject.Properties | ForEach-Object { $_.Name }) -join ", "
		Stop-WithMessage "give -Mode <name>. Modes: $names"
	}
	$m = $config.modes.$name
	if (-not $m) {
		$names = ($config.modes.PSObject.Properties | ForEach-Object { $_.Name }) -join ", "
		Stop-WithMessage "unknown mode '$name'. Modes: $names (add new ones in tools\playtest-modes.json)"
	}
	return [pscustomobject]@{
		Name      = $name
		Worktree  = [Environment]::ExpandEnvironmentVariables($m.worktree)
		TestCopy  = Join-Path $Snapshots $m.testCopy
		ForceGame = $m.forceGame
		Qa        = $m.qa
		Attrs     = $m.attributes
	}
}

function Read-Lock {
	if (Test-Path $lockFile) {
		return Get-Content -Raw -Path $lockFile | ConvertFrom-Json
	}
	return $null
}

function Get-RojoServe {
	Get-CimInstance Win32_Process -Filter "Name='rojo.exe'" -ErrorAction SilentlyContinue |
		Where-Object { $_.CommandLine -match '\bserve\b' }
}

# One server per entry: the rokit launcher (.rokit\bin\rojo.exe) starts the real rojo.exe as its child.
function Get-RojoServers {
	$all = @(Get-RojoServe)
	$ids = $all | ForEach-Object { $_.ProcessId }
	$all | Where-Object { $ids -notcontains $_.ParentProcessId }
}

function Stop-AllRojo {
	foreach ($p in @(Get-RojoServe)) {
		Write-Host "   stopping rojo serve (PID $($p.ProcessId)): $($p.CommandLine)"
		Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
	}
	$listeners = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue
	foreach ($l in @($listeners)) {
		$proc = Get-Process -Id $l.OwningProcess -ErrorAction SilentlyContinue
		if ($proc -and $proc.ProcessName -eq "rojo") {
			Write-Host "   stopping rojo on port $port (PID $($proc.Id))"
			Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
		} elseif ($proc) {
			Stop-WithMessage "port $port is used by $($proc.ProcessName) (PID $($proc.Id)), not rojo. Close it by hand."
		}
	}
	Start-Sleep -Milliseconds 500
	if (Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue) {
		Stop-WithMessage "port $port is still in use after stopping rojo."
	}
}

function Get-StudioWindowsWith([string]$fileName) {
	Get-Process -Name "RobloxStudioBeta" -ErrorAction SilentlyContinue |
		Where-Object { $_.MainWindowTitle -like "*$fileName*" }
}

function Save-Logs($m, [datetime]$since) {
	$outDir = Join-Path $m.Worktree "playtest-logs"
	if (-not (Test-Path $outDir)) {
		New-Item -ItemType Directory -Path $outDir | Out-Null
	}
	if (-not (Test-Path $studioLogs)) {
		Write-Host "   no Studio log folder at $studioLogs"
		return $null
	}
	$files = Get-ChildItem -Path $studioLogs -Filter "*.log" -File |
		Where-Object { $_.Name -match 'Studio' -and $_.LastWriteTime -ge $since } |
		Sort-Object LastWriteTime
	# Log lines start with a UTC time stamp, e.g. 2026-12-14T05:51:02.123Z. ISO strings compare as text.
	$sinceUtc = $since.ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ss")
	$stamp = (Get-Date).ToString("yyyy-MM-dd-HHmm")
	$out = Join-Path $outDir "$($m.Name)-$stamp.txt"
	$lines = New-Object System.Collections.Generic.List[string]
	$lines.Add("# Studio Output for mode $($m.Name), since $($since.ToString('yyyy-MM-dd HH:mm:ss'))")
	foreach ($f in $files) {
		$lines.Add("")
		$lines.Add("## $($f.Name)")
		# Studio may still have the file open: read with shared access.
		$stream = [System.IO.File]::Open($f.FullName, 'Open', 'Read', 'ReadWrite')
		$reader = New-Object System.IO.StreamReader($stream)
		while ($null -ne ($line = $reader.ReadLine())) {
			# Game and plugin output (print, warn, script errors) is tagged FLog::CreatorOutput / CreatorWarning /
			# CreatorError. Plain FLog::Error lines are Studio engine messages and are left out.
			if ($line -match '\[FLog::Creator(Output|Warning|Error)\]') {
				if ($line.Length -ge 19 -and $line.Substring(0, 19) -lt $sinceUtc) { continue }
				$lines.Add($line)
			}
		}
		$reader.Close()
	}
	Set-Content -Path $out -Value $lines -Encoding UTF8
	$errors = @($lines | Where-Object { $_ -match '\[FLog::CreatorError\]' }).Count
	$warns = @($lines | Where-Object { $_ -match '\[FLog::CreatorWarning\]' }).Count
	Write-Host "   $($files.Count) Studio log file(s), $errors error line(s), $warns warning line(s)"
	Write-Host "   saved: $out"
	return $out
}

# ------------------------------------------------------------------ Status
if ($Action -eq "Status") {
	$lock = Read-Lock
	if ($lock) {
		Write-Host "Lock: mode $($lock.mode), owner '$($lock.owner)', since $($lock.since), rojo PID $($lock.rojoPid)"
	} else {
		Write-Host "Lock: free"
	}
	$rojos = @(Get-RojoServers)
	if ($rojos.Count -eq 0) { Write-Host "Rojo serve: none" }
	foreach ($p in $rojos) { Write-Host "Rojo serve: PID $($p.ProcessId) $($p.CommandLine)" }
	foreach ($s in @(Get-Process -Name "RobloxStudioBeta" -ErrorAction SilentlyContinue)) {
		Write-Host "Studio: PID $($s.Id) '$($s.MainWindowTitle)'"
	}
	Write-Host "Base map: $(if (Test-Path $baseMap) { (Get-Item $baseMap).LastWriteTime } else { 'MISSING' })"
	exit 0
}

# ------------------------------------------------------------------ SetBaseMap
if ($Action -eq "SetBaseMap") {
	if (-not $From -or -not (Test-Path $From)) {
		Stop-WithMessage "give -From <place.rbxl> (a Download a Copy of the live place)."
	}
	if (Test-Path $baseMap) {
		$backup = Join-Path $Snapshots ("base-map-" + (Get-Item $baseMap).LastWriteTime.ToString("yyyy-MM-dd-HHmm") + ".rbxl")
		Copy-Item -Path $baseMap -Destination $backup -Force
		Write-Host "Old base map kept as $(Split-Path -Leaf $backup)"
	}
	Copy-Item -Path $From -Destination $baseMap -Force
	Write-Host "Base map set from $From" -ForegroundColor Green
	Write-Host "Scripts in Rojo-mapped folders and test attributes are removed at each build, not here."
	exit 0
}

$m = Get-ModeConfig $Mode

# ------------------------------------------------------------------ Logs
if ($Action -eq "Logs") {
	$lock = Read-Lock
	$since = (Get-Date).AddHours(-2)
	if ($lock -and $lock.mode -eq $m.Name) { $since = [datetime]$lock.since }
	Save-Logs $m $since | Out-Null
	exit 0
}

# ------------------------------------------------------------------ Stop
if ($Action -eq "Stop") {
	$lock = Read-Lock
	if ($lock -and $lock.mode -ne $m.Name -and -not $Force) {
		Stop-WithMessage "the lock is held by mode $($lock.mode), not $($m.Name). Use -Force to stop anyway."
	}
	Step "Stopping Rojo"
	Stop-AllRojo
	if ($lock) {
		Step "Saving Studio logs"
		Save-Logs $m ([datetime]$lock.since) | Out-Null
		Remove-Item -Path $lockFile -Force
	}
	Write-Host "Playtest for $($m.Name) stopped; lock released. Close Studio by hand if it is still open." -ForegroundColor Green
	exit 0
}

# ------------------------------------------------------------------ Start
if (-not (Test-Path (Join-Path $m.Worktree "default.project.json"))) {
	Stop-WithMessage "no default.project.json in $($m.Worktree) (worktree for $($m.Name))."
}
if (-not (Get-Command rojo -ErrorAction SilentlyContinue)) {
	Stop-WithMessage "rojo is not on PATH. Run 'rokit install' in $repo."
}
if (-not $NoBuild) {
	if (-not (Test-Path $baseMap)) {
		Stop-WithMessage "no base map at $baseMap. Make one once: Download a Copy of the live place, then run -Action SetBaseMap -From <file>."
	}
	Push-Location $repo
	try { $hasLune = [bool](Get-Command lune -ErrorAction SilentlyContinue) } finally { Pop-Location }
	if (-not $hasLune) {
		Stop-WithMessage "lune is not on PATH. Run 'rokit install' in $repo."
	}
}
if (-not (Test-Path $Snapshots)) {
	New-Item -ItemType Directory -Path $Snapshots | Out-Null
}

# Checks that must pass before anything is stopped or changed.
$fileName = Split-Path -Leaf $m.TestCopy
if (-not $NoBuild -and @(Get-StudioWindowsWith $fileName).Count -gt 0) {
	Stop-WithMessage "Studio has $fileName open. Close that tab (do not save) and run this again, or use -NoBuild to keep it."
}

# 1. lock
Step "Playtest lock"
$lock = Read-Lock
if ($lock -and $lock.mode -ne $m.Name) {
	if (-not $Force) {
		Stop-WithMessage "mode $($lock.mode) holds the playtest lock (owner '$($lock.owner)', since $($lock.since)). Ask first; -Force takes it."
	}
	Write-Host "   taking the lock from mode $($lock.mode) (-Force)"
}
$startTime = Get-Date
$newLock = [ordered]@{ mode = $m.Name; owner = $Owner; since = $startTime.ToString("o"); rojoPid = $null; testCopy = $m.TestCopy }
$newLock | ConvertTo-Json | Set-Content -Path $lockFile -Encoding UTF8

# 2. rojo
Step "Stopping other Rojo servers"
Stop-AllRojo

# 3. test copy
if (-not $NoBuild) {
	Step "Building a clean test copy: $($m.TestCopy)"
	$buildDir = Join-Path $m.Worktree "builds"
	if (-not (Test-Path $buildDir)) { New-Item -ItemType Directory -Path $buildDir | Out-Null }
	$codeFile = Join-Path $buildDir "playtest-code.rbxl"
	Push-Location $m.Worktree
	try {
		& rojo build default.project.json -o $codeFile
		if ($LASTEXITCODE -ne 0) { Stop-WithMessage "rojo build failed in $($m.Worktree)." }
	} finally { Pop-Location }

	if (Test-Path $m.TestCopy) {
		$stem = [IO.Path]::GetFileNameWithoutExtension($fileName)
		$stamp = (Get-Item $m.TestCopy).LastWriteTime.ToString("yyyy-MM-dd-HHmm")
		$backup = Join-Path $Snapshots "$stem-$stamp.rbxl"
		Copy-Item -Path $m.TestCopy -Destination $backup -Force
		$pattern = '^' + [regex]::Escape($stem) + '-\d{4}-\d{2}-\d{2}-\d{4}\.rbxl$'
		Get-ChildItem -Path $Snapshots -File | Where-Object { $_.Name -match $pattern } |
			Sort-Object LastWriteTime -Descending | Select-Object -Skip 5 |
			ForEach-Object { Remove-Item -Path $_.FullName; Write-Host "   removed old backup $($_.Name)" }
	}

	$attrArgs = @()
	if ($m.ForceGame) { $attrArgs += "ForceGame=$($m.ForceGame)" }
	if ($m.Attrs) {
		foreach ($p in $m.Attrs.PSObject.Properties) { $attrArgs += "$($p.Name)=$($p.Value)" }
	}
	$attrArgs += $Attr
	$project = Join-Path $m.Worktree "default.project.json"
	Push-Location $repo
	try {
		& lune run (Join-Path $toolsDir "lune\build-test-copy.luau") $baseMap $codeFile $m.TestCopy $project @attrArgs
		if ($LASTEXITCODE -ne 0) { Stop-WithMessage "building the test copy failed." }
	} finally { Pop-Location }
} else {
	Step "Using the existing test copy (-NoBuild); ForceGame is NOT set by this script"
}

# 4. plugin
Step "PlaytestGuard plugin"
$pluginDir = Split-Path -Parent $pluginTarget
if (-not (Test-Path $pluginDir)) { New-Item -ItemType Directory -Path $pluginDir | Out-Null }
$needCopy = -not (Test-Path $pluginTarget)
if (-not $needCopy) {
	$needCopy = (Get-FileHash $pluginSource).Hash -ne (Get-FileHash $pluginTarget).Hash
}
if ($needCopy) {
	Copy-Item -Path $pluginSource -Destination $pluginTarget -Force
	Write-Host "   installed $pluginTarget (Studio loads it on the next place open)"
} else {
	Write-Host "   up to date"
}

# 5. rojo serve
Step "Starting rojo serve from $($m.Worktree)"
$rojoLog = Join-Path $m.Worktree "builds\rojo-serve.log"
$rojoErr = Join-Path $m.Worktree "builds\rojo-serve.err.log"
$rojoExe = (Get-Command rojo).Source
$proc = Start-Process -FilePath $rojoExe -ArgumentList @("serve", "default.project.json", "--port", "$port") `
	-WorkingDirectory $m.Worktree -WindowStyle Hidden -PassThru `
	-RedirectStandardOutput $rojoLog -RedirectStandardError $rojoErr
Start-Sleep -Seconds 2
if ($proc.HasExited) {
	Remove-Item -Path $lockFile -Force
	Stop-WithMessage "rojo serve exited at once. See $rojoErr"
}
$newLock.rojoPid = $proc.Id
$newLock | ConvertTo-Json | Set-Content -Path $lockFile -Encoding UTF8
Write-Host "   rojo serve PID $($proc.Id), port $port"

# 6. studio
if (-not $NoStudio) {
	Step "Opening $fileName in Studio"
	Start-Process -FilePath $m.TestCopy
}

Write-Host ""
Write-Host "Ready for $($m.Name):" -ForegroundColor Green
Write-Host "  - Test copy: $($m.TestCopy) (ForceGame = $($m.ForceGame))"
Write-Host "  - Rojo: port $port from $($m.Worktree). Click Connect in the Rojo plugin in the $fileName tab only."
if ($m.Qa) { Write-Host "  - QA checklist: $($m.Qa)" }
Write-Host "  - When done: tools\playtest.ps1 -Mode $($m.Name) -Action Stop"
