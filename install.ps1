# Windows one-liner installer.
#   irm https://raw.githubusercontent.com/sovit79/lazzy-anthropic-alibaba/main/install.ps1 | iex
#
# It runs the bash installer inside the "Lazzy" WSL distro as root.
# The API key is asked for inside the distro (hidden input), never on this command line.

$ErrorActionPreference = 'Continue'
$repo   = if ($env:REPO)   { $env:REPO }   else { 'sovit79/lazzy-anthropic-alibaba' }
$branch = if ($env:BRANCH) { $env:BRANCH } else { 'main' }

# Detect the distro by actually executing in it. `wsl -l -q` returns UTF-16LE text that
# Windows PowerShell 5.1 decodes unreliably, so name matching fails there.
Write-Host "==> checking WSL distro 'Lazzy'"
& wsl.exe -d Lazzy -u root -e bash -c 'echo OK' 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Host "WSL distro 'Lazzy' is not available. Install and start the Lazzy desktop app first." -ForegroundColor Red
    exit 1
}

$url = "https://raw.githubusercontent.com/$repo/$branch/scripts/bootstrap.sh"
Write-Host "==> installing inside 'Lazzy'"
& wsl.exe -d Lazzy -u root -e bash -c "curl -fsSL $url | bash"
exit $LASTEXITCODE