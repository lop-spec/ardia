$ErrorActionPreference = "Stop"
$repository = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$root = Join-Path $env:TEMP ("ardia-automation-policy-test-" + [guid]::NewGuid().ToString("N"))
$ext = Join-Path $root "ext"
$vendor = Join-Path $root "vendor"
$backup = Join-Path $root "backup"
try {
  New-Item -ItemType Directory -Path $ext, $vendor -Force | Out-Null
  $original = "export const cfg = { extensionId: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' }`n"
  [System.IO.File]::WriteAllText((Join-Path $ext "pi-background-config.mjs"), $original)
  [System.IO.File]::WriteAllText((Join-Path $vendor "pi-background-config.mjs"), $original)
  & (Join-Path $PSScriptRoot "automation-policy-install.ps1") -BackupDir $backup -PiExtensionDir $ext -PiVendorDir $vendor -DryRun | Out-Null
  $id = (Get-Content -Raw (Join-Path $repository "docs\automation-extension\id.txt")).Trim()
  $text = [System.IO.File]::ReadAllText((Join-Path $ext "pi-background-config.mjs"))
  if ($text -notmatch ("extensionId: '" + $id + "'")) { throw "extension config was not rewritten" }
  $manifest = Get-Content -Raw (Join-Path $backup "restore-manifest.json") | ConvertFrom-Json
  if (-not $manifest.dryRun -or -not $manifest.completed -or @($manifest.piBackups).Count -ne 2) { throw "manifest mismatch" }
  $refused = $false
  try {
    & (Join-Path $PSScriptRoot "automation-policy-install.ps1") -BackupDir $backup -PiExtensionDir $ext -PiVendorDir $vendor -DryRun 2>$null | Out-Null
  } catch {
    $refused = $true
  }
  if (-not $refused) { throw "reuse was not refused" }
  & (Join-Path $PSScriptRoot "automation-policy-uninstall.ps1") -BackupDir $backup -DryRun | Out-Null
  foreach ($file in @((Join-Path $ext "pi-background-config.mjs"), (Join-Path $vendor "pi-background-config.mjs"))) {
    $restored = [System.IO.File]::ReadAllText($file)
    if ($restored -notmatch "extensionId: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'") { throw "config was not restored: $file" }
  }
  $missing = $false
  try {
    & (Join-Path $PSScriptRoot "automation-policy-uninstall.ps1") -BackupDir (Join-Path $root "nope") -DryRun 2>$null | Out-Null
  } catch {
    $missing = $true
  }
  if (-not $missing) { throw "missing manifest was not refused" }
  Write-Output "automation-policy test: PASS"
} finally {
  if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
}
