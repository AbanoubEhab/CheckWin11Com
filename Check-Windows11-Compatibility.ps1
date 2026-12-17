
# Windows 11 Compatibility Checker
# Read-only hardware and OS assessment

$ErrorActionPreference = "SilentlyContinue"

$Results = @()

function Add-Check {
    param(
        [string]$Component,
        [string]$Detected,
        [string]$Requirement,
        [string]$Status
    )

    $script:Results += [PSCustomObject]@{
        Component  = $Component
        Detected   = $Detected
        Requirement = $Requirement
        Status     = $Status
    }
}

Write-Host "`n============================================" -ForegroundColor Cyan
Write-Host "       WINDOWS 11 COMPATIBILITY CHECK" -ForegroundColor Cyan
Write-Host "============================================`n" -ForegroundColor Cyan

# 1. Operating System
$OS = Get-CimInstance Win32_OperatingSystem
$OSVersion = [version]$OS.Version

Write-Host "Checking Operating System..." -ForegroundColor Yellow

if ($OS.ProductType -eq 1 -and $OSVersion.Major -ge 10) {
    if ($OSVersion.Build -ge 22000) {
        $OSStatus = "Already Windows 11"
        $OSResult = "PASS"
    }
    elseif ($OSVersion.Build -ge 19041) {
        $OSStatus = "Windows 10 - Upgrade path available"
        $OSResult = "PASS"
    }
    else {
        $OSStatus = "Windows version too old for direct upgrade"
        $OSResult = "FAIL"
    }
}
else {
    $OSStatus = "Unsupported OS type"
    $OSResult = "FAIL"
}

Add-Check "Operating System" `
    "$($OS.Caption) | Version $($OS.Version) | Build $($OS.Build)" `
    "Windows 10 2004 or later for direct upgrade" $OSResult

# 2. Processor
$CPU = Get-CimInstance Win32_Processor | Select-Object -First 1
$CPUDetails = "$($CPU.Name) | $($CPU.NumberOfCores) Cores | $($CPU.MaxClockSpeed) MHz"

if ($CPU.AddressWidth -eq 64 -and
    $CPU.NumberOfCores -ge 2 -and
    $CPU.MaxClockSpeed -ge 1000) {
    $CPUResult = "CHECK REQUIRED"
}
else {
    $CPUResult = "FAIL"
}

Add-Check "Processor" $CPUDetails `
    "64-bit, 1 GHz+, 2+ cores and Microsoft-approved CPU model" $CPUResult

# 3. RAM
$RAMGB = [math]::Round($OS.TotalVisibleMemorySize / 1MB, 2)

$RAMResult = if ($RAMGB -ge 4) { "PASS" } else { "FAIL" }

Add-Check "RAM" "$RAMGB GB" "Minimum 4 GB" $RAMResult

# 4. System Disk
$SystemDrive = $env:SystemDrive
$DiskLetter = $SystemDrive.TrimEnd(':')
$Partition = Get-Partition -DriveLetter $DiskLetter
$Disk = Get-Disk -Number $Partition.DiskNumber

$DiskGB = [math]::Round($Disk.Size / 1GB, 2)
$DiskStyle = $Disk.PartitionStyle

$DiskResult = if ($DiskGB -ge 64) { "PASS" } else { "FAIL" }

Add-Check "System Disk" `
    "$DiskGB GB | Partition: $DiskStyle" `
    "Minimum 64 GB storage device" $DiskResult

# 5. TPM
$TPM = Get-Tpm

if ($TPM.TpmPresent) {
    $TPMInfo = Get-CimInstance `
        -Namespace "root\CIMV2\Security\MicrosoftTpm" `
        -ClassName Win32_Tpm

    $TPMVersion = $TPMInfo.SpecVersion

    if ($TPMVersion -match '2\.0') {
        $TPMResult = "PASS"
    }
    else {
        $TPMResult = "FAIL"
    }

    $TPMDetails = "Present | Version: $TPMVersion | Ready: $($TPM.TpmReady)"
}
else {
    $TPMDetails = "Not detected"
    $TPMResult = "FAIL"
}

Add-Check "TPM" $TPMDetails "TPM 2.0 required" $TPMResult

# 6. UEFI Firmware
$Firmware = (Get-ItemProperty `
    "HKLM:\SYSTEM\CurrentControlSet\Control" `
    -Name PEFirmwareType).PEFirmwareType

if ($Firmware -eq 2) {
    $FirmwareDetails = "UEFI"
    $FirmwareResult = "PASS"
}
elseif ($Firmware -eq 1) {
    $FirmwareDetails = "Legacy BIOS"
    $FirmwareResult = "FAIL"
}
else {
    $FirmwareDetails = "Unknown"
    $FirmwareResult = "CHECK REQUIRED"
}

Add-Check "Firmware" $FirmwareDetails "UEFI required" $FirmwareResult

# 7. Secure Boot
try {
    $SecureBoot = Confirm-SecureBootUEFI -ErrorAction Stop

    if ($SecureBoot) {
        $SecureBootResult = "PASS"
        $SecureBootDetails = "Enabled"
    }
    else {
        $SecureBootResult = "FAIL"
        $SecureBootDetails = "Disabled"
    }
}
catch {
    $SecureBootResult = "CHECK REQUIRED"
    $SecureBootDetails = "Unable to verify Secure Boot"
}

Add-Check "Secure Boot" $SecureBootDetails `
    "UEFI Secure Boot capable and enabled" $SecureBootResult

# 8. Architecture
$Architecture = $OS.OSArchitecture

$ArchResult = if ($Architecture -match "64") { "PASS" } else { "FAIL" }

Add-Check "Architecture" $Architecture "64-bit OS" $ArchResult

# 9. Graphics
$GPU = Get-CimInstance Win32_VideoController |
    Select-Object -First 1

$GPUDetails = "$($GPU.Name) | Driver: $($GPU.DriverVersion)"

Add-Check "Graphics" $GPUDetails `
    "DirectX 12 and WDDM 2.0 compatible" "CHECK REQUIRED"

# 10. Summary
Write-Host "`n========== COMPATIBILITY RESULTS ==========" -ForegroundColor Cyan

$Results | Format-Table Component, Detected, Requirement, Status -AutoSize -Wrap

$Results | Export-Csv `
    -Path "$env:USERPROFILE\Desktop\Windows11-Compatibility-Report.csv" `
    -NoTypeInformation

$Failed = @($Results | Where-Object Status -eq "FAIL").Count
$Unknown = @($Results | Where-Object Status -eq "CHECK REQUIRED").Count

Write-Host "`n============================================" -ForegroundColor Cyan

if ($Failed -gt 0) {
    Write-Host "RESULT: NOT COMPATIBLE - REQUIREMENTS FAILED" -ForegroundColor Red
}
elseif ($Unknown -gt 0) {
    Write-Host "RESULT: FURTHER VERIFICATION REQUIRED" -ForegroundColor Yellow
}
else {
    Write-Host "RESULT: HARDWARE CHECKS PASSED" -ForegroundColor Green
}

Write-Host "`nFailed checks: $Failed"
Write-Host "Checks requiring verification: $Unknown"

Write-Host "`nReport saved to Desktop:"
Write-Host "Windows11-Compatibility-Report.csv" -ForegroundColor Green

Write-Host "`nNote: CPU model approval and graphics compatibility"
Write-Host "must be independently verified."
Write-Host "============================================`n"
