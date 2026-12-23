$ErrorActionPreference = "Stop"
$utf8 = New-Object System.Text.UTF8Encoding $false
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

  $policyTestRoot = "HKCU:\Software\ArdiaForkPolicyTest-" + [guid]::NewGuid().ToString("N")
  $policyTestSettings = Join-Path $policyTestRoot "ExtensionSettings"
  $backup2 = Join-Path $root "backup-roundtrip"
  $pairing = Join-Path $root "pi-background-pairing.json"
  try {
    New-Item -Path $policyTestSettings -Force | Out-Null
    $originalValue = '{"installation_mode":"blocked"}'
    Set-ItemProperty -Path $policyTestSettings -Name $id -Value $originalValue -Type String
    Set-ItemProperty -Path $policyTestSettings -Name "other" -Value "keep" -Type String
    [System.IO.File]::WriteAllText($pairing, '{"token":"synthetic-test-pairing"}' + "`n")
    $originalPairing = [System.IO.File]::ReadAllText($pairing)
    & (Join-Path $PSScriptRoot "automation-policy-install.ps1") -BackupDir $backup2 -PiExtensionDir $ext -PiVendorDir $vendor -PiPairingFile @($pairing) -PolicyRoot $policyTestRoot | Out-Null
    $manifest2 = Get-Content -Raw (Join-Path $backup2 "restore-manifest.json") | ConvertFrom-Json
    if ([string]$manifest2.previousValue -ne $originalValue) { throw "previous policy value was not captured" }
    if (@($manifest2.pairingBackups).Count -ne 1) { throw "pairing backup was not recorded" }
    $installed = (Get-ItemProperty -LiteralPath $policyTestSettings -Name $id).$id
    if ($installed -notmatch "normal_installed") { throw "policy value was not installed" }
    if ([System.IO.File]::ReadAllText($ext + "\pi-background-config.mjs") -notmatch $id) { throw "extension config was not rewritten in roundtrip" }
    [System.IO.File]::WriteAllText($pairing, '{"token":"tampered"}')
    $manifest2.completed = $false
    [System.IO.File]::WriteAllText((Join-Path $backup2 "restore-manifest.json"), ($manifest2 | ConvertTo-Json -Depth 8), $utf8)
    & (Join-Path $PSScriptRoot "automation-policy-uninstall.ps1") -BackupDir $backup2 -PolicyRoot $policyTestRoot | Out-Null
    $restoredValue = (Get-ItemProperty -LiteralPath $policyTestSettings -Name $id).$id
    if ([string]$restoredValue -ne $originalValue) { throw "previous policy value was not restored: $restoredValue" }
    if ((Get-ItemProperty -LiteralPath $policyTestSettings -Name "other")."other" -ne "keep") { throw "unrelated policy value changed" }
    if ([System.IO.File]::ReadAllText($pairing) -ne $originalPairing) { throw "pairing file was not restored" }
    if ([System.IO.File]::ReadAllText($ext + "\pi-background-config.mjs") -notmatch "extensionId: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'") { throw "extension config was not restored after roundtrip" }
  } finally {
    if (Test-Path -LiteralPath $policyTestRoot) { Remove-Item -LiteralPath $policyTestRoot -Recurse -Force -ErrorAction SilentlyContinue }
  }

  Write-Output "automation-policy test: PASS"
} finally {
  if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
}
