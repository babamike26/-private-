# start-test.ps1: replaced by tools\playtest.ps1 (Dec 14). Kept so old notes still work.
#
#   powershell -ExecutionPolicy Bypass -File tools\start-test.ps1            = playtest.ps1 -Mode naval
#   powershell -ExecutionPolicy Bypass -File tools\start-test.ps1 -Mode duels
#
# See tools\playtest.ps1 for what it does and tools\playtest-modes.json for the modes.

param(
	[string]$Mode = "naval"
)

& (Join-Path $PSScriptRoot "playtest.ps1") -Mode $Mode @args
exit $LASTEXITCODE
