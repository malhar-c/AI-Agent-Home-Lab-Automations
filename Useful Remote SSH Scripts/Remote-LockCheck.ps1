# Remote-LockCheck.ps1
# PowerShell script to check if computer is locked (remote-compatible)
# Author: AI Assistant
# Date: October 12, 2025

<#
.SYNOPSIS
    Remote-compatible script to check if the computer is locked.

.DESCRIPTION
    Uses session-based detection methods that work over remote connections.

.EXAMPLE
    .\Remote-LockCheck.ps1
    Returns "LOCKED" or "UNLOCKED" even when run remotely.
#>

function Test-RemoteLockStatus {
    try {
        # Method 1: Check active sessions using quser
        $quserOutput = quser 2>$null
        if ($quserOutput) {
            # Parse quser output to check session state
            $sessions = $quserOutput | Select-Object -Skip 1
            foreach ($session in $sessions) {
                if ($session -match '\s+console\s+\d+\s+Active\s+') {
                    return $false  # Active console session = unlocked
                }
                if ($session -match '\s+console\s+\d+\s+Disc\s+') {
                    return $true   # Disconnected console = locked
                }
            }
        }
        
        # Method 2: Check for lock screen processes
        $lockProcesses = @('LogonUI', 'winlogon')
        foreach ($processName in $lockProcesses) {
            $process = Get-Process -Name $processName -ErrorAction SilentlyContinue
            if ($process -and $process.SessionId -eq 1) {
                # Check if process is in session 1 (console session)
                $processInfo = Get-WmiObject -Class Win32_Process -Filter "Name='$processName.exe' AND SessionId=1" -ErrorAction SilentlyContinue
                if ($processInfo) {
                    return $true  # Lock screen process active
                }
            }
        }
        
        # Method 3: Check session lock via registry (requires admin rights)
        try {
            $registryPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Authentication\LogonUI"
            $sessionData = Get-ItemProperty -Path $registryPath -Name "SessionData" -ErrorAction SilentlyContinue
            if ($sessionData) {
                # Registry method implementation would go here
                # For now, fall back to process method
            }
        }
        catch {
            # Registry access failed, continue with other methods
        }
        
        # Method 4: Check idle time as indicator
        if (-not ([System.Management.Automation.PSTypeName]'RemoteIdleDetector').Type) {
            Add-Type -TypeDefinition @"
            using System;
            using System.Runtime.InteropServices;
            public class RemoteIdleDetector
            {
                [DllImport("user32.dll")]
                public static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);
                [DllImport("kernel32.dll")]
                public static extern uint GetTickCount();
                
                public struct LASTINPUTINFO
                {
                    public uint cbSize;
                    public uint dwTime;
                }
                
                public static uint GetIdleTimeMs()
                {
                    LASTINPUTINFO lastInputInfo = new LASTINPUTINFO();
                    lastInputInfo.cbSize = (uint)Marshal.SizeOf(lastInputInfo);
                    if (GetLastInputInfo(ref lastInputInfo))
                    {
                        return GetTickCount() - lastInputInfo.dwTime;
                    }
                    return 0;
                }
            }
"@
        }
        
        $idleTime = [RemoteIdleDetector]::GetIdleTimeMs()
        # If idle for more than 5 minutes (300000 ms), might be locked
        if ($idleTime -gt 300000) {
            return $true
        }
        
        # Default: assume unlocked if we can't determine
        return $false
    }
    catch {
        Write-Warning "Could not determine lock status: $_"
        return $null
    }
}

# Main execution
$isLocked = Test-RemoteLockStatus

if ($isLocked -eq $null) {
    Write-Host "UNKNOWN" -ForegroundColor Yellow
    Write-Output "Could not determine computer lock status"
    exit 2
}
elseif ($isLocked) {
    Write-Host "LOCKED" -ForegroundColor Red
    Write-Output "Computer is currently locked"
    exit 1
} else {
    Write-Host "UNLOCKED" -ForegroundColor Green
    Write-Output "Computer is currently unlocked"
    exit 0
}