# Windows one-liner installer.
#   irm https://raw.githubusercontent.com/sovit79/lazzy-anthropic-alibaba/main/install.ps1 | iex
#
# It runs the bash installer inside the "Lazzy" WSL distro as root.
# The API key is asked for inside the distro (hidden input), never on this command line.

$ErrorActionPreference = 'Stop'
$repo   = if ($env:REPO)   { $env:REPO }   else { 'sovit79/lazzy-anthropic-alibaba' }
$branch = if ($env:BRANCH) { $env:BRANCH } else { 'main' }

Write-Host "==> checking WSL distro 'Lazzy'"
$distros = (& wsl.exe -l -q) -split "`r?`n" | Where-Object { $_ -match '\S' }
if (-not ($distros -match '^\s*Lazzy\s*$')) {
    Write-Error "WSL distro 'Lazzy' not found. Install and start the Lazzy desktop app first."
}

$url = "https://raw.githubusercontent.com/$repo/$branch/scripts/bootstrap.sh"
Write-Host "==> installing inside 'Lazzy'"
& wsl.exe -d Lazzy -u root -e bash -c "curl -fsSL $url | bash"
exit $LASTEXITCODE