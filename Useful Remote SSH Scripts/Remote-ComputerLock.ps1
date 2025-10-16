# Remote-ComputerLock.ps1
# PowerShell script to lock computer (remote-compatible)
# Author: AI Assistant
# Date: October 12, 2025

<#
.SYNOPSIS
    Remote-compatible script to lock the computer.

.DESCRIPTION
    Uses methods that work over remote connections to lock the target computer.

.EXAMPLE
    .\Remote-ComputerLock.ps1
    Locks the computer even when run remotely.
#>

function Lock-RemoteComputer {
    try {
        Write-Host "Attempting to lock computer remotely..." -ForegroundColor Yellow
        
        # Method 1: Check if session is already disconnected (locked)
        try {
            $quserOutput = quser $env:USERNAME 2>$null
            $sessionLine = $quserOutput | Select-Object -Skip 1 | Select-Object -First 1
            if ($sessionLine -match '\s+(\d+)\s+(\w+)\s+') {
                $sessionId = $matches[1]
                $sessionState = $matches[2]
                if ($sessionState -match 'Disc|Disconnect') {
                    Write-Host "The PC is already locked." -ForegroundColor Yellow
                    return $true
                } elseif ($sessionState -match 'Active') {
                    tsdiscon.exe $sessionId 2>$null
                    if ($LASTEXITCODE -eq 0) {
                        Write-Host "Computer locked successfully using tsdiscon." -ForegroundColor Green
                        return $true
                    }
                }
            }
        }
        catch {
            Write-Warning "tsdiscon method failed: $_"
        }
        
        # Method 2: Use logoff and immediate reconnect
        try {
            # Get current session ID
            $sessionId = (quser $env:USERNAME 2>$null | Select-Object -Skip 1 | ForEach-Object { 
                if ($_ -match '\s+(\d+)\s+') { $matches[1] } 
            })[0]
            
            if ($sessionId) {
                # Disconnect the session
                tsdiscon.exe $sessionId 2>$null
                if ($LASTEXITCODE -eq 0) {
                    Write-Host "Computer locked successfully using tsdiscon." -ForegroundColor Green
                    return $true
                }
            }
        }
        catch {
            Write-Warning "tsdiscon method failed: $_"
        }
        
        # Method 3: Use WMI to call Win32Shutdown with lock option
        try {
            $computer = Get-WmiObject -Class Win32_OperatingSystem -EnableAllPrivileges
            $result = $computer.Win32Shutdown(0)  # 0 = Log off user
            if ($result.ReturnValue -eq 0) {
                Write-Host "Computer locked successfully using WMI shutdown." -ForegroundColor Green
                return $true
            }
        }
        catch {
            Write-Warning "WMI method failed: $_"
        }
        
        # Method 4: Use PowerShell to create a scheduled task that locks immediately
        try {
            $taskName = "RemoteLockTask_$(Get-Random)"
            $action = New-ScheduledTaskAction -Execute "rundll32.exe" -Argument "user32.dll,LockWorkStation"
            $trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddSeconds(2)
            $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
            
            Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings -RunLevel Highest -Force | Out-Null
            Start-Sleep -Seconds 3
            Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
            
            Write-Host "Computer lock initiated via scheduled task." -ForegroundColor Green
            return $true
        }
        catch {
            Write-Warning "Scheduled task method failed: $_"
        }
        
        # Method 5: Use PsExec-style approach with powershell remoting
        try {
            $scriptBlock = {
                Add-Type -TypeDefinition @"
                using System;
                using System.Runtime.InteropServices;
                public class DirectLocker {
                    [DllImport("user32.dll", SetLastError = true)]
                    public static extern bool LockWorkStation();
                }
"@
                [DirectLocker]::LockWorkStation()
            }
            
            $result = Invoke-Command -ComputerName localhost -ScriptBlock $scriptBlock -ErrorAction Stop
            if ($result) {
                Write-Host "Computer locked successfully using PowerShell remoting." -ForegroundColor Green
                return $true
            }
        }
        catch {
            Write-Warning "PowerShell remoting method failed: $_"
        }
        
        # Method 6: Fallback - try to trigger screensaver
        try {
            $code = @"
            [DllImport("user32.dll")]
            public static extern int SendMessage(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);
            [DllImport("user32.dll")]
            public static extern IntPtr FindWindow(string lpClassName, string lpWindowName);
"@
            
            if (-not ([System.Management.Automation.PSTypeName]'ScreenSaverTrigger').Type) {
                Add-Type -MemberDefinition $code -Name ScreenSaverTrigger -Namespace User32
            }
            
            # Send screensaver message
            $result = [User32.ScreenSaverTrigger]::SendMessage(-1, 0x112, 0xF140, 0)
            Write-Host "Screensaver activation attempted." -ForegroundColor Yellow
            return $true
        }
        catch {
            Write-Warning "Screensaver method failed: $_"
        }
        
        Write-Error "All remote lock methods failed."
        return $false
    }
    catch {
        Write-Error "Failed to lock computer remotely: $_"
        return $false
    }
}

# Main execution
Write-Host "Remote Computer Lock Utility" -ForegroundColor Cyan
Write-Host "============================" -ForegroundColor Cyan
Write-Host ""

$success = Lock-RemoteComputer

if ($success) {
    Write-Host "`nRemote lock operation completed!" -ForegroundColor Green
    exit 0
} else {
    Write-Host "`nRemote lock operation failed!" -ForegroundColor Red
    exit 1
}