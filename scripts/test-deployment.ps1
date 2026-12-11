$ErrorActionPreference = 'Continue'

$script:PassedCount = 0
$script:FailedCount = 0
$projectRoot = Split-Path -Parent $PSScriptRoot

function Write-Check {
    param(
        [bool]$Passed,
        [string]$Name,
        [string]$Details = ''
    )

    if ($Passed) {
        Write-Host "[PASS] $Name" -ForegroundColor Green
        $script:PassedCount++
    }
    else {
        $message = "[FAIL] $Name"
        if ($Details) {
            $message += ": $Details"
        }
        Write-Host $message -ForegroundColor Red
        $script:FailedCount++
    }
}

function Get-HttpResponse {
    param([string]$Uri)

    $tempFile = [System.IO.Path]::GetTempFileName()
    try {
        $statusOutput = & curl.exe --silent --show-error --insecure --output $tempFile --write-out '%{http_code}' $Uri 2>&1
        $curlExitCode = $LASTEXITCODE
        if ($curlExitCode -ne 0) {
            throw "curl.exe exited with code $curlExitCode. $($statusOutput -join ' ')"
        }

        $statusText = ($statusOutput -join '').Trim()
        if ($statusText -notmatch '^\d{3}$') {
            throw "Could not read HTTP status from curl.exe output: $statusText"
        }

        return [pscustomobject]@{
            StatusCode = [int]$statusText
            Body       = Get-Content -LiteralPath $tempFile -Raw -Encoding UTF8
        }
    }
    finally {
        Remove-Item -LiteralPath $tempFile -Force -ErrorAction SilentlyContinue
    }
}

function Test-Page {
    param(
        [string]$Name,
        [string]$Uri
    )

    try {
        $response = Get-HttpResponse -Uri $Uri
        $passed = $response.StatusCode -eq 200 -and $response.Body -match 'INT504 Mock Deployment'
        Write-Check -Passed $passed -Name $Name -Details "HTTP $($response.StatusCode)"
    }
    catch {
        Write-Check -Passed $false -Name $Name -Details $_.Exception.Message
    }
}

function Test-ReadyApi {
    param(
        [string]$Name,
        [string]$Uri
    )

    try {
        $response = Get-HttpResponse -Uri $Uri
        $payload = $response.Body | ConvertFrom-Json -ErrorAction Stop
        $properties = @($payload.PSObject.Properties.Name)
        $passed = $response.StatusCode -eq 200 `
            -and $payload.status -eq 'ready' `
            -and $properties.Count -eq 1 `
            -and $properties[0] -eq 'status'
        Write-Check -Passed $passed -Name $Name -Details "HTTP $($response.StatusCode); body $($response.Body.Trim())"
    }
    catch {
        Write-Check -Passed $false -Name $Name -Details $_.Exception.Message
    }
}

function Test-ScheduleApi {
    param(
        [string]$Name,
        [string]$Uri
    )

    try {
        $response = Get-HttpResponse -Uri $Uri
        $payload = $response.Body | ConvertFrom-Json -ErrorAction Stop
        $hasCourses = $payload.PSObject.Properties.Name -contains 'courses'
        $courses = @()
        if ($hasCourses -and $null -ne $payload.courses) {
            $courses = @($payload.courses)
        }
        $requiredFields = @(
            'section',
            'course_code',
            'course_name',
            'class_day',
            'start_time',
            'end_time',
            'classroom',
            'instructor'
        )
        $validCourses = $hasCourses -and $courses.Count -eq 5
        foreach ($course in $courses) {
            foreach ($field in $requiredFields) {
                if ([string]::IsNullOrWhiteSpace([string]$course.$field)) {
                    $validCourses = $false
                }
            }
        }

        $passed = $response.StatusCode -eq 200 -and $validCourses
        $details = if ($hasCourses) {
            "HTTP $($response.StatusCode); courses $($courses.Count)"
        }
        else {
            "HTTP $($response.StatusCode); response has no courses field"
        }
        Write-Check -Passed $passed -Name $Name -Details $details
    }
    catch {
        Write-Check -Passed $false -Name $Name -Details $_.Exception.Message
    }
}

function Test-ScheduleMarkup {
    try {
        $response = Get-HttpResponse -Uri 'http://localhost:8080/'
        $passed = $response.StatusCode -eq 200 -and $response.Body -match 'id="schedule-body"'
        Write-Check -Passed $passed -Name 'Schedule table markup' -Details "HTTP $($response.StatusCode)"
    }
    catch {
        Write-Check -Passed $false -Name 'Schedule table markup' -Details $_.Exception.Message
    }
}

function Get-DatabaseRowCount {
    param(
        [ValidateSet('deployment_check', 'class_schedule')]
        [string]$TableName
    )

    $sql = "SELECT COUNT(*) FROM $TableName;"
    $output = $sql | & docker compose exec -T db sh -c 'export MYSQL_PWD="$MYSQL_ROOT_PASSWORD"; mysql -uroot "$MYSQL_DATABASE" --batch --skip-column-names' 2>&1
    $exitCode = $LASTEXITCODE
    if ($exitCode -ne 0) {
        throw ($output -join ' ')
    }

    $count = 0
    if (-not [int]::TryParse(($output -join '').Trim(), [ref]$count)) {
        throw "Unexpected database count output: $($output -join ' ')"
    }
    return $count
}

function Test-DatabaseRowCount {
    param(
        [string]$Name,
        [ValidateSet('deployment_check', 'class_schedule')]
        [string]$TableName,
        [int]$ExpectedCount
    )

    try {
        $actualCount = Get-DatabaseRowCount -TableName $TableName
        $passed = $actualCount -eq $ExpectedCount
        Write-Check -Passed $passed -Name $Name -Details "Expected $ExpectedCount rows; got $actualCount"
    }
    catch {
        Write-Check -Passed $false -Name $Name -Details $_.Exception.Message
    }
}

Push-Location $projectRoot
try {
    $runningOutput = & docker compose ps --services --filter status=running 2>&1
    $composeExitCode = $LASTEXITCODE
    if ($composeExitCode -eq 0) {
        $runningServices = @($runningOutput | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
        $requiredServices = @('db', 'backend', 'frontend', 'proxy')
        $missingServices = @($requiredServices | Where-Object { $runningServices -notcontains $_ })
        $details = if ($missingServices.Count -gt 0) { "Not running: $($missingServices -join ', ')" } else { '' }
        Write-Check -Passed ($missingServices.Count -eq 0) -Name 'Compose services running' -Details $details
    }
    else {
        Write-Check -Passed $false -Name 'Compose services running' -Details ($runningOutput -join ' ')
    }

    $nginxOutput = & docker compose exec -T proxy nginx -t 2>&1
    $nginxExitCode = $LASTEXITCODE
    Write-Check -Passed ($nginxExitCode -eq 0) -Name 'Nginx configuration' -Details ($nginxOutput -join ' ')

    if (Get-Command curl.exe -ErrorAction SilentlyContinue) {
        Test-Page -Name 'Local frontend' -Uri 'http://localhost:8080/'
        Test-ScheduleMarkup
        Test-ReadyApi -Name 'Local API' -Uri 'http://localhost:8080/api/status'
        Test-ScheduleApi -Name 'Local schedule API' -Uri 'http://localhost:8080/api/schedule'
        Test-Page -Name 'TEAM-PATH frontend' -Uri 'http://localhost:8080/intproj26/ip26-pulse/'
        Test-ReadyApi -Name 'TEAM-PATH API' -Uri 'http://localhost:8080/intproj26/ip26-pulse/api/status'
        Test-ScheduleApi -Name 'TEAM-PATH schedule API' -Uri 'http://localhost:8080/intproj26/ip26-pulse/api/schedule'
        Test-Page -Name 'HTTPS frontend' -Uri 'https://localhost:8443/intproj26/ip26-pulse/'
        Test-ReadyApi -Name 'HTTPS API' -Uri 'https://localhost:8443/intproj26/ip26-pulse/api/status'
        Test-ScheduleApi -Name 'HTTPS schedule API' -Uri 'https://localhost:8443/intproj26/ip26-pulse/api/schedule'
    }
    else {
        Write-Check -Passed $false -Name 'HTTP route checks' -Details 'curl.exe is not available on PATH'
    }

    Test-DatabaseRowCount -Name 'Deployment seed rows' -TableName 'deployment_check' -ExpectedCount 2
    Test-DatabaseRowCount -Name 'Schedule seed rows' -TableName 'class_schedule' -ExpectedCount 5
}
finally {
    Pop-Location
}

Write-Host ''
Write-Host "Results: $script:PassedCount passed, $script:FailedCount failed"
if ($script:FailedCount -gt 0) {
    exit 1
}

exit 0
