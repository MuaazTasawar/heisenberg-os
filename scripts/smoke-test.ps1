<#
.SYNOPSIS
  Plays one short game against a running Heisenberg OS stack and reports what works.

.DESCRIPTION
  Waits for the API, then: opens the web page, registers a throw-away player, signs in (with the
  Bearer token, as the mobile app does), cooks a batch, opens a front business, launders money
  through it, reads the DEA file, asks Saul and signs out. Works in Windows PowerShell 5.1 and
  PowerShell 7. Exit code 0 = every check passed, 1 = something failed.

  Start the stack first:  docker compose up -d --build --wait

.PARAMETER ApiUrl
  Address of the API without /api/v1 (docker compose publishes it on 8180).

.PARAMETER WebUrl
  Address of the web client (docker compose publishes it on 3100). Use -SkipWeb to leave it out.

.PARAMETER RequireMl
  Fail (instead of warn) when the API is not using the ML service.
#>
[CmdletBinding()]
param(
    [string]$ApiUrl = 'http://localhost:8180',
    [string]$WebUrl = 'http://localhost:3100',
    [int]$TimeoutSec = 120,
    [switch]$SkipWeb,
    [switch]$RequireMl
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Net.Http

$api = $ApiUrl.TrimEnd('/') + '/api/v1'
$web = $WebUrl.TrimEnd('/')
$script:failed = 0
$script:passed = 0
$script:warned = 0
$script:token = $null
$client = New-Object System.Net.Http.HttpClient
$client.Timeout = [TimeSpan]::FromSeconds(30)

# One request. Never throws for an HTTP error status: returns Status, Json (or $null) and Raw.
function Send-Request {
    param([string]$Method, [string]$Url, $Body = $null, [switch]$Anonymous)
    $request = New-Object System.Net.Http.HttpRequestMessage ([System.Net.Http.HttpMethod]::new($Method), $Url)
    if ($null -ne $Body) {
        $json = $Body | ConvertTo-Json -Compress -Depth 6
        $request.Content = New-Object System.Net.Http.StringContent ($json, [System.Text.Encoding]::UTF8, 'application/json')
    }
    if ($script:token -and -not $Anonymous) {
        $request.Headers.Authorization = New-Object System.Net.Http.Headers.AuthenticationHeaderValue ('Bearer', $script:token)
    }
    try {
        $response = $client.SendAsync($request).GetAwaiter().GetResult()
    } catch {
        return [pscustomobject]@{ Status = 0; Json = $null; Raw = $_.Exception.Message }
    }
    $raw = $response.Content.ReadAsStringAsync().GetAwaiter().GetResult()
    $parsed = $null
    if ($raw) { try { $parsed = $raw | ConvertFrom-Json } catch { $parsed = $null } }
    return [pscustomobject]@{ Status = [int]$response.StatusCode; Json = $parsed; Raw = $raw }
}

function Get-Failure {
    param($Result)
    if ($Result.Json -and $Result.Json.error) { return [string]$Result.Json.error }
    $text = [string]$Result.Raw
    if ($text.Length -gt 120) { $text = $text.Substring(0, 120) }
    return $text
}

function Test-Check {
    param([string]$Name, [bool]$Condition, [string]$Detail = '')
    if ($Condition) {
        $script:passed++
        Write-Host ('  PASS  ' + $Name) -ForegroundColor Green
    } else {
        $script:failed++
        Write-Host ('  FAIL  ' + $Name + $(if ($Detail) { '  (' + $Detail + ')' } else { '' })) -ForegroundColor Red
    }
    return $Condition
}

# A step the rest of the run depends on: stop right here when it fails.
function Assert-Check {
    param([string]$Name, [bool]$Condition, [string]$Detail = '')
    if (-not (Test-Check $Name $Condition $Detail)) { throw "Cannot continue without: $Name" }
}

function Show-Warning {
    param([string]$Text)
    $script:warned++
    Write-Host ('  WARN  ' + $Text) -ForegroundColor Yellow
}

function Show-Summary {
    Write-Host ''
    $color = if ($script:failed -eq 0) { 'Green' } else { 'Red' }
    Write-Host ("{0} passed, {1} failed, {2} warning(s)" -f $script:passed, $script:failed, $script:warned) -ForegroundColor $color
}

try {
    Write-Host ">> Waiting for the API at $api (up to $TimeoutSec s)" -ForegroundColor Cyan
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    $health = $null
    do {
        $health = Send-Request 'GET' ($ApiUrl.TrimEnd('/') + '/healthz') -Anonymous
        if ($health.Status -eq 200) { break }
        Start-Sleep -Seconds 2
    } while ((Get-Date) -lt $deadline)
    Assert-Check 'API answers /healthz' ($health.Status -eq 200) ('last status ' + $health.Status)

    if (-not $SkipWeb) {
        Write-Host '>> Web client' -ForegroundColor Cyan
        $page = Send-Request 'GET' ($web + '/') -Anonymous
        [void](Test-Check 'home page loads' ($page.Status -eq 200) ('status ' + $page.Status))
        $login = Send-Request 'GET' ($web + '/login') -Anonymous
        [void](Test-Check 'sign-in page loads' ($login.Status -eq 200) ('status ' + $login.Status))
    }

    Write-Host '>> Public and protected routes' -ForegroundColor Cyan
    $stats = Send-Request 'GET' ($api + '/stats') -Anonymous
    [void](Test-Check 'public /stats works' ($stats.Status -eq 200 -and $stats.Json.success -eq $true) ('status ' + $stats.Status))
    $locked = Send-Request 'GET' ($api + '/game/state') -Anonymous
    [void](Test-Check '/game/state refuses a visitor with 401' ($locked.Status -eq 401) ('status ' + $locked.Status))

    Write-Host '>> A new player' -ForegroundColor Cyan
    $name = 'smoke_' + ([guid]::NewGuid().ToString('N').Substring(0, 8))
    $password = 'Smoke-Test-' + ([guid]::NewGuid().ToString('N').Substring(0, 6))
    $registered = Send-Request 'POST' ($api + '/auth/register') @{ username = $name; email = ($name + '@example.com'); password = $password; alias = 'Smoke Test' } -Anonymous
    Assert-Check 'register' ($registered.Status -eq 201) ('status ' + $registered.Status + ' ' + (Get-Failure $registered))
    $signedIn = Send-Request 'POST' ($api + '/auth/login') @{ email = ($name + '@example.com'); password = $password } -Anonymous
    Assert-Check 'sign in returns a token' ($signedIn.Status -eq 200 -and $signedIn.Json.data.token) ('status ' + $signedIn.Status + ' ' + (Get-Failure $signedIn))
    $script:token = [string]$signedIn.Json.data.token
    $wrong = Send-Request 'POST' ($api + '/auth/login') @{ email = ($name + '@example.com'); password = 'definitely-wrong' } -Anonymous
    [void](Test-Check 'a wrong password is refused with 401' ($wrong.Status -eq 401) ('status ' + $wrong.Status))
    $me = Send-Request 'GET' ($api + '/auth/me')
    $who = $null
    if ($me.Status -eq 200 -and $me.Json.data) { $who = if ($me.Json.data.user) { $me.Json.data.user } else { $me.Json.data } }
    [void](Test-Check '/auth/me knows the player' ($null -ne $who -and $who.username -eq $name) ('status ' + $me.Status))

    Write-Host '>> The game' -ForegroundColor Cyan
    $state = Send-Request 'GET' ($api + '/game/state')
    Assert-Check '/game/state loads' ($state.Status -eq 200 -and $state.Json.data.rules -and $state.Json.data.empire) ('status ' + $state.Status + ' ' + (Get-Failure $state))
    $rules = $state.Json.data.rules

    $effort = [double]$rules.optimal_effort
    $advice = Send-Request 'GET' ($api + '/empire/advice?effort=' + $effort.ToString([System.Globalization.CultureInfo]::InvariantCulture))
    if (Test-Check 'cook advice loads' ($advice.Status -eq 200) ('status ' + $advice.Status + ' ' + (Get-Failure $advice))) {
        $source = [string]$advice.Json.data.source
        if ($source -eq 'ml') {
            [void](Test-Check 'the API uses the ML service' $true)
        } elseif ($RequireMl) {
            [void](Test-Check 'the API uses the ML service' $false ('source is "' + $source + '"; check ML_API_KEY and ML_SERVICE_URL'))
        } else {
            Show-Warning ('the API answered from its built-in rules (source "' + $source + '"), not the ML service')
        }
    }

    $cook = Send-Request 'POST' ($api + '/empire/cook') @{ effort = $effort }
    Assert-Check 'cook a batch' ($cook.Status -eq 200 -and [double]$cook.Json.data.dirty_gained -gt 0) ('status ' + $cook.Status + ' ' + (Get-Failure $cook))

    $types = Send-Request 'GET' ($api + '/empire/front-types')
    Assert-Check 'front types load' ($types.Status -eq 200 -and @($types.Json.data).Count -gt 0) ('status ' + $types.Status)
    $front = Send-Request 'POST' ($api + '/empire/front') @{ name = 'Smoke Test Laundromat'; type = [string]@($types.Json.data)[0].type }
    Assert-Check 'open a front business' ($front.Status -eq 201 -and $front.Json.data.id) ('status ' + $front.Status + ' ' + (Get-Failure $front))

    $amount = [double]$rules.launder_min
    $launder = Send-Request 'POST' ($api + '/launder') @{ amount = $amount; business_id = [int]$front.Json.data.id }
    Assert-Check 'launder money' ($launder.Status -eq 200 -and [double]$launder.Json.data.cleaned_amount -gt 0) ('status ' + $launder.Status + ' ' + (Get-Failure $launder))
    $expected = $amount * [double]$rules.launder_rate
    [void](Test-Check 'the clean amount follows the server rules' ([math]::Abs([double]$launder.Json.data.cleaned_amount - $expected) -lt 0.01) ('got ' + $launder.Json.data.cleaned_amount + ', expected ' + $expected))
    $ledger = Send-Request 'GET' ($api + '/transactions?limit=5')
    [void](Test-Check 'the transfer is in the ledger' ($ledger.Status -eq 200 -and [int]$ledger.Json.data.total -ge 1) ('status ' + $ledger.Status))

    Write-Host '>> DEA and Saul' -ForegroundColor Cyan
    foreach ($path in '/dea/threat', '/dea/history?limit=10', '/dea/evidence') {
        $result = Send-Request 'GET' ($api + $path)
        [void](Test-Check ("GET $path") ($result.Status -eq 200) ('status ' + $result.Status + ' ' + (Get-Failure $result)))
    }
    $saul = Send-Request 'POST' ($api + '/legal/consult') @{ charge = 'Smoke test: possession of a very clean laundromat' }
    if ($saul.Status -eq 200 -or $saul.Status -eq 201) {
        [void](Test-Check 'Saul answers' $true)
    } elseif ($saul.Status -eq 503 -or $saul.Status -eq 502) {
        [void](Test-Check 'Saul is handled when unavailable (no API key)' $true)
        Show-Warning ('Saul said: ' + (Get-Failure $saul))
    } else {
        [void](Test-Check 'Saul answers or says clearly that he cannot' $false ('status ' + $saul.Status + ' ' + (Get-Failure $saul)))
    }

    Write-Host '>> Sign out' -ForegroundColor Cyan
    $out = Send-Request 'POST' ($api + '/auth/logout')
    [void](Test-Check 'sign out' ($out.Status -eq 200) ('status ' + $out.Status))
} catch {
    Write-Host ('  STOP  ' + $_.Exception.Message) -ForegroundColor Red
    if ($script:failed -eq 0) { $script:failed++ }
} finally {
    $client.Dispose()
}

Show-Summary
if ($script:failed -gt 0) { exit 1 }
exit 0
