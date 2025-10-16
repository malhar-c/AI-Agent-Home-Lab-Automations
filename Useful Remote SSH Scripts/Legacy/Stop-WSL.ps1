# Stop-WSL.ps1
# Stops WSL2 distribution and returns clear status for AI agent parsing
# Usage: .\Stop-WSL.ps1 [distribution_name]

param(
    [string]$DistributionName = ""
)

function Write-Status {
    param([string]$Message, [string]$Status = "INFO")
    Write-Host "[$Status] $Message"
}

Write-Status "Checking WSL status..."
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

        # 4) Check if distribution is running
        $running = $false
        try {
            $rawOutput = & wsl.exe -l -v 2>$null
            # Convert from Unicode and remove null characters
            $statusLines = $rawOutput | ForEach-Object {
                $bytes = [System.Text.Encoding]::Unicode.GetBytes($_)
                $ascii = [System.Text.Encoding]::ASCII.GetString($bytes)
                $ascii -replace "`0", ""
            }
            $statusText = $statusLines -join "`n"
            if ($statusText -like "*$distName*Running*") {
                $running = $true
            }
        } catch {
            $running = $false
        }
        
        if (-not $running) { 
            Write-Status "WSL distribution '$distName' is already stopped" "SUCCESS"; exit 0 
        }

        # 5) Stop the specific distribution
        Write-Status "Stopping WSL distribution '$distName'..."
        $null = & wsl --terminate $distName 2>&1
        if ($LASTEXITCODE -eq 0) { 
            Write-Status "WSL distribution '$distName' stopped successfully" "SUCCESS"; exit 0 
        }

        # Fallback: shutdown all WSL
        Write-Status "Attempting to shutdown all WSL instances..."
        $null = & wsl --shutdown 2>&1
        if ($LASTEXITCODE -eq 0) { 
            Write-Status "WSL shutdown completed successfully" "SUCCESS"; exit 0 
        }

        Write-Status "Failed to stop WSL" "ERROR"; exit 1

    } catch {
        Write-Status "Unexpected error: $($_.Exception.Message)" "ERROR"; exit 1
    }