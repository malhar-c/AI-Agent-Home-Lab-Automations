# Restart-WSL.ps1
# Restarts WSL2 distribution and returns clear status for AI agent parsing
# Usage: .\Restart-WSL.ps1 [distribution_name]

param(
    [string]$DistributionName = ""
)

function Write-Status {
    param([string]$Message, [string]$Status = "INFO")
    Write-Host "[$Status] $Message"
}

Write-Status "Restarting WSL..."
try {
        # 1) Ensure WSL exists
        if (-not (Get-Command wsl -ErrorAction SilentlyContinue)) {
            Write-Status "WSL is not installed on this system" "ERROR"; exit 1
        }

        # 2) List distributions (quiet mode)
        $names = @(wsl -l -q 2>$null | ForEach-Object { $_.ToString().Trim() } | Where-Object { $_ })
        if ($LASTEXITCODE -ne 0 -or $names.Count -eq 0) { Write-Status "No WSL distributions found" "ERROR"; exit 1 }

        # 3) Pick target distro: provided name, else default (* in verbose), else first
        $distName = $DistributionName
        if (-not $distName) {
            $defaultName = $null
            $verbose = wsl -l -v 2>$null
            if ($LASTEXITCODE -eq 0 -and $verbose) {
                foreach ($v in $verbose) { if ($v -match '^\s*\*\s*(\S+)') { $defaultName = $matches[1]; break } }
            }
            $distName = $defaultName
            if (-not $distName) { $distName = $names[0] }
        }
        # Sanitize just in case of odd characters
        $distName = ($distName -replace "[^A-Za-z0-9\.-]", "").Trim()
        Write-Status "Target distribution: $distName"

        # Check WSL timeout configuration
        $wslConfigPath = "$env:USERPROFILE\.wslconfig"
        if (Test-Path $wslConfigPath) {
            $configContent = Get-Content $wslConfigPath -Raw
            $instanceTimeout = if ($configContent -match 'instanceIdleTimeout\s*=\s*(-?\d+)') { $matches[1] } else { "default" }
            $vmTimeout = if ($configContent -match 'vmIdleTimeout\s*=\s*(-?\d+)') { $matches[1] } else { "default" }
            
            if ($instanceTimeout -eq "-1" -and $vmTimeout -eq "-1") {
                Write-Status "WSL timeouts: Never shut down (indefinite keep-alive)" "INFO"
            } elseif ($instanceTimeout -ne "default" -or $vmTimeout -ne "default") {
                $instanceHours = if ($instanceTimeout -ne "default" -and $instanceTimeout -ne "-1") { [math]::Round($instanceTimeout / 3600000, 1) } else { $instanceTimeout }
                $vmHours = if ($vmTimeout -ne "default" -and $vmTimeout -ne "-1") { [math]::Round($vmTimeout / 3600000, 1) } else { $vmTimeout }
                Write-Status "WSL timeouts: Instance=${instanceHours}h, VM=${vmHours}h" "INFO"
            } else {
                Write-Status "WSL timeouts: Using defaults (8s instance, 60s VM)" "WARNING"
            }
        } else {
            Write-Status "WSL timeouts: No .wslconfig found, using defaults (8s instance, 60s VM)" "WARNING"
        }

        # 4) Stop the distribution first
        Write-Status "Stopping WSL distribution '$distName'..."
        $null = & wsl --terminate $distName 2>&1
        
        # Wait a moment for clean shutdown
        Start-Sleep -Seconds 2
        
        # 5) Start the distribution
        Write-Status "Starting WSL distribution '$distName'..."
        $null = & wsl -d $distName -- /bin/true 2>&1
        if ($LASTEXITCODE -eq 0) { 
            Write-Status "WSL distribution '$distName' restarted successfully" "SUCCESS"; exit 0 
        }

        # Fallback: shutdown all WSL and start default
        Write-Status "Attempting full WSL restart..."
        $null = & wsl --shutdown 2>&1
        Start-Sleep -Seconds 3
        $null = & wsl -- /bin/true 2>&1
        if ($LASTEXITCODE -eq 0) { 
            Write-Status "WSL restarted successfully (default distro)" "SUCCESS"; exit 0 
        }

        Write-Status "Failed to restart WSL" "ERROR"; exit 1

    } catch {
        Write-Status "Unexpected error: $($_.Exception.Message)" "ERROR"; exit 1
    }