<#
.SYNOPSIS
  QYNVIX OS — Step 2: Safe Windows Host Helper (WSL2 Linux Build Lab)
.DESCRIPTION
  Installs WSL2 (Ubuntu) on Windows so you can safely build bootable QYNVIX Linux ISOs
  using Podman and bootc-image-builder without modifying any physical partitions.
  Run this script in an ELEVATED (Administrator) PowerShell terminal.
#>

Write-Host "=== QYNVIX OS — Safe Windows WSL2 Build Lab Check ===" -ForegroundColor Cyan

# Check Admin privileges
$isAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator
)
if (-not $isAdmin) {
    Write-Host "NOTE: To install WSL2, right-click PowerShell and select 'Run as Administrator'." -ForegroundColor Yellow
}

# Check existing WSL distros
Write-Host "`nChecking WSL status..." -ForegroundColor White
$wslCheck = wsl --list --verbose 2>&1
Write-Host $wslCheck

Write-Host "`n--- SAFE SETUP INSTRUCTIONS (Windows Host) ---" -ForegroundColor Green
Write-Host "1. Install WSL2 with Ubuntu (run in Administrator PowerShell, then reboot if asked):"
Write-Host "   wsl --install -d Ubuntu" -ForegroundColor Yellow
Write-Host ""
Write-Host "2. (Optional, recommended for fast KVM VM testing inside WSL2):"
Write-Host "   Create %USERPROFILE%\.wslconfig with:"
Write-Host "   [wsl2]" -ForegroundColor Gray
Write-Host "   memory=8GB" -ForegroundColor Gray
Write-Host "   processors=4" -ForegroundColor Gray
Write-Host "   nestedVirtualization=true" -ForegroundColor Gray
Write-Host ""
Write-Host "3. Open your Ubuntu WSL2 terminal and navigate to this project:"
Write-Host "   cd '/mnt/e/ප්‍රොජෙට් සොෆ්ට් වෙඅර්/new os'" -ForegroundColor Yellow
Write-Host "   chmod +x lab/*.sh build/*.sh" -ForegroundColor Yellow
Write-Host "   ./lab/setup-linux-host.sh" -ForegroundColor Yellow
Write-Host ""
Write-Host "4. Build the bootable QYNVIX ISO (runs safely inside Podman containers):"
Write-Host "   ./build/build-qynvix.sh iso" -ForegroundColor Yellow
Write-Host ""
Write-Host "SAFETY GUARANTEE: Nothing in this setup modifies your Windows C:/E: partitions or bootloader." -ForegroundColor Cyan
