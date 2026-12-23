$ErrorActionPreference = "Stop"
$here = $PSScriptRoot
$check = Join-Path $here "fork-check.ps1"
$start = Join-Path $here "start-fork.ps1"
$root = Join-Path ([System.IO.Path]::GetTempPath()) ("fork-check-selftest-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $root -Force | Out-Null

function Assert([bool]$condition, [string]$message) {
  if (-not $condition) { throw "fork-check.test: $message" }
}

try {
  $out = Join-Path $root "blocked"
  & powershell -NoProfile -ExecutionPolicy Bypass -File $check -Candidate $root -Case "popup,smoke" -Modes "00,01" -Out $out | Out-Null
  $verdict = Get-Content -LiteralPath (Join-Path $out "verdict.json") -Raw | ConvertFrom-Json
  Assert ($verdict.ok -eq $false) "blocked cases do not count as a passing run"
  Assert ($verdict.results.Count -eq 2) "comma separated cases bind as an array"
  Assert ($verdict.results[0].case -eq "popup" -and $verdict.results[0].status -eq "BLOCKED") "popup is blocked without a fixture"
  Assert ($verdict.results[1].case -eq "smoke" -and $verdict.results[1].status -eq "BLOCKED") "smoke is blocked without an app"
  foreach ($case in @("popup", "smoke")) {
    $dir = Join-Path $out $case
    Assert (Test-Path -LiteralPath (Join-Path $dir "manifest.json")) "$case has no manifest.json"
    Assert (Test-Path -LiteralPath (Join-Path $dir "samples.jsonl")) "$case has no samples.jsonl"
    Assert (Test-Path -LiteralPath (Join-Path $dir "verdict.json")) "$case has no verdict.json"
  }
  $manifest = Get-Content -LiteralPath (Join-Path $out "manifest.json") -Raw | ConvertFrom-Json
  Assert ($manifest.modes.Count -eq 2) "modes are a list"
  Assert ($manifest.modes[0] -eq "00" -and $manifest.modes[1] -eq "01") "leading zeros survive in modes"
  Assert ($manifest.session.isolated -eq $false -or $manifest.session.isolated -eq $true) "session facts are recorded"

  $unknown = Join-Path $root "unknown"
  & powershell -NoProfile -ExecutionPolicy Bypass -File $check -Case "not-a-case" -Out $unknown | Out-Null
  $unknownVerdict = Get-Content -LiteralPath (Join-Path $unknown "verdict.json") -Raw | ConvertFrom-Json
  Assert ($unknownVerdict.ok -eq $false) "an unknown case fails the run"
  Assert ($unknownVerdict.results[0].status -eq "FAIL") "an unknown case is FAIL, never PASS or BLOCKED"

  $missing = Join-Path $root "missing"
  $previous = $ErrorActionPreference
  $ErrorActionPreference = "Continue"
  $captured = & powershell -NoProfile -ExecutionPolicy Bypass -File $start -App (Join-Path $root "no-app") -DataDir (Join-Path $root "data") 2>&1
  $code = $LASTEXITCODE
  $ErrorActionPreference = $previous
  Assert ($code -ne 0) "start-fork refuses a folder without Ardia.exe"
  Assert (($captured -join " ") -match "is not a folder|has no Ardia.exe") "start-fork explains the missing executable"

  Write-Output "fork-check.test: PASS"
} finally {
  if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
}
