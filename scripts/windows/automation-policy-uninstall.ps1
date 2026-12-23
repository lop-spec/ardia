param(
  [Parameter(Mandatory = $true)][string]$BackupDir,
  [switch]$DryRun
)

$ErrorActionPreference = "Stop"
$utf8 = New-Object System.Text.UTF8Encoding $false
$backup = [System.IO.Path]::GetFullPath($BackupDir)
$manifestPath = Join-Path $backup "restore-manifest.json"
if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { throw "automation-policy-uninstall: '$manifestPath' is missing" }
$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
$id = [string]$manifest.extensionId
if ($id -notmatch '^[a-p]{32}$') { throw "automation-policy-uninstall: restore manifest has no extension id" }

$policyRoot = "HKCU:\Software\Policies\Helium"
$settingsKey = Join-Path $policyRoot "ExtensionSettings"
if (-not $DryRun) {
  if (Test-Path -LiteralPath $settingsKey) {
    Remove-ItemProperty -LiteralPath $settingsKey -Name $id -ErrorAction SilentlyContinue
  }
  if (-not $manifest.policyKeyExisted) {
    if (Test-Path -LiteralPath $settingsKey) {
      $remaining = @(Get-Item -LiteralPath $settingsKey | Select-Object -ExpandProperty Property)
      $children = @(Get-ChildItem -LiteralPath $settingsKey)
      if ($remaining.Count -eq 0 -and $children.Count -eq 0) { Remove-Item -LiteralPath $settingsKey -Force }
    }
    if (Test-Path -LiteralPath $policyRoot) {
      $values = @(Get-Item -LiteralPath $policyRoot | Select-Object -ExpandProperty Property)
      $children = @(Get-ChildItem -LiteralPath $policyRoot)
      if ($values.Count -eq 0 -and $children.Count -eq 0) { Remove-Item -LiteralPath $policyRoot -Force }
    }
  }
}

foreach ($entry in @($manifest.piBackups)) {
  if (-not $entry) { continue }
  if (-not (Test-Path -LiteralPath $entry.backup -PathType Leaf)) { throw "automation-policy-uninstall: backup '$($entry.backup)' is missing" }
  Copy-Item -LiteralPath $entry.backup -Destination $entry.file -Force
  $text = [System.IO.File]::ReadAllText($entry.file)
  if ($text -notmatch ("extensionId:\s*'" + [regex]::Escape([string]$entry.previousId) + "'")) {
    throw "automation-policy-uninstall: '$($entry.file)' was not restored to its previous extension id"
  }
}

if (-not $DryRun) {
  $stillThere = $false
  if (Test-Path -LiteralPath $settingsKey) {
    $value = Get-ItemProperty -LiteralPath $settingsKey -Name $id -ErrorAction SilentlyContinue
    $stillThere = $null -ne $value
  }
  if ($stillThere) { throw "automation-policy-uninstall: the policy value is still present" }
}
Write-Output ("automation-policy-uninstall: removed {0} and restored {1} Pi config file(s){2}" -f $id, @($manifest.piBackups).Count, $(if ($DryRun) { " (dry run)" } else { "" }))
