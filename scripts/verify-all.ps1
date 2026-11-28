<#
.SYNOPSIS
  Runs every check of the project and prints one summary: backend, ML service, web, mobile and,
  on request, the whole Docker stack with the smoke test.

.DESCRIPTION
  A suite whose tool is not installed (Go, Python packages, Node modules, Flutter, Docker) is
  SKIPPED with the reason, not failed, so the script is useful on any machine. The exit code is 1
  when any check FAILED, or when nothing ran at all.

  Works in Windows PowerShell 5.1 and PowerShell 7. Run it from anywhere:
      ./scripts/verify-all.ps1
      ./scripts/verify-all.ps1 -Only web,mobile
      ./scripts/verify-all.ps1 -SkipBuild -WithStack

.PARAMETER Only
  Run just these suites: backend, ml, web, mobile, stack.

.PARAMETER WithStack
  Also build and start the Docker stack, run the smoke test, and stop the stack again
  (needs Docker and a .env file in the repository root; see .env.example).

.PARAMETER Race
  Run the Go tests with the race detector (needs a C compiler).

.PARAMETER SkipBuild
  Skip `npm run build` (it takes a while).
#>
[CmdletBinding()]
param(
    [ValidateSet('backend', 'ml', 'web', 'mobile', 'stack')]
    [string[]]$Only,
    [switch]$WithStack,
    [switch]$Race,
    [switch]$SkipBuild
)

$root = Split-Path -Parent $PSScriptRoot
$results = New-Object System.Collections.Generic.List[object]

function Test-Wanted {
    param([string]$Suite)
    if ($Only) { return ($Only -contains $Suite) }
    if ($Suite -eq 'stack') { return [bool]$WithStack }
    return $true
}

function Add-Result {
    param([string]$Label, [string]$Status, [double]$Seconds, [string]$Note = '')
    $results.Add([pscustomobject]@{ Label = $Label; Status = $Status; Seconds = $Seconds; Note = $Note })
    if ($Status -eq 'SKIP') {
        Write-Host ('-- skipped ' + $Label + ': ' + $Note) -ForegroundColor Yellow
    }
}

# Runs one check in a folder of the repository. $Tool is the program that has to exist, $Needs an
# optional file or folder (relative to $Dir) that has to exist, with $Hint telling how to get it.
function Invoke-Check {
    param(
        [string]$Suite,
        [string]$Name,
        [string]$Dir,
        [string]$Tool,
        [scriptblock]$Command,
        [string]$Needs = '',
        [string]$Hint = ''
    )
    if (-not (Test-Wanted $Suite)) { return }
    $label = $Suite + ' / ' + $Name
    if (-not (Get-Command $Tool -ErrorAction SilentlyContinue)) {
        Add-Result $label 'SKIP' 0 ($Tool + ' is not installed')
        return
    }
    if ($Needs -and -not (Test-Path -LiteralPath (Join-Path $root ($Dir + '/' + $Needs)))) {
        Add-Result $label 'SKIP' 0 $Hint
        return
    }

    Write-Host ('>> ' + $label) -ForegroundColor Cyan
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $global:LASTEXITCODE = 0
    Push-Location (Join-Path $root $Dir)
    try {
        & $Command
    } catch {
        Write-Host $_.Exception.Message -ForegroundColor Red
        $global:LASTEXITCODE = 1
    } finally {
        Pop-Location
    }
    $watch.Stop()
    $code = $global:LASTEXITCODE
    if ($code -eq 0) {
        Add-Result $label 'PASS' $watch.Elapsed.TotalSeconds
    } else {
        Add-Result $label 'FAIL' $watch.Elapsed.TotalSeconds ('exit code ' + $code)
    }
}

# ---------------------------------------------------------------- backend (Go)
# The database tests need TEST_DATABASE_URL. They work in a schema of their own and never touch
# your real tables. Without it they skip themselves and the run would look greener than it is.
if (Test-Wanted 'backend') {
    if (-not $env:TEST_DATABASE_URL) {
        $envFile = Join-Path $root 'backend/.env'
        if (Test-Path -LiteralPath $envFile) {
            foreach ($line in Get-Content -LiteralPath $envFile) {
                if ($line -match '^\s*DATABASE_URL\s*=\s*(.+?)\s*$') {
                    $env:TEST_DATABASE_URL = $Matches[1].Trim('"').Trim("'")
                    Write-Host 'backend: using DATABASE_URL from backend/.env for the database tests (they use their own schema).' -ForegroundColor DarkGray
                    break
                }
            }
        }
    }
    if (-not $env:TEST_DATABASE_URL) {
        Write-Host 'backend: TEST_DATABASE_URL is not set, so the database tests will be skipped by Go.' -ForegroundColor Yellow
    }
}
Invoke-Check -Suite 'backend' -Name 'go vet' -Dir 'backend' -Tool 'go' -Command { go vet ./... }
if ($Race) {
    Invoke-Check -Suite 'backend' -Name 'go test -race' -Dir 'backend' -Tool 'go' -Command { go test -race -count=1 ./... }
} else {
    Invoke-Check -Suite 'backend' -Name 'go test' -Dir 'backend' -Tool 'go' -Command { go test -count=1 ./... }
}

# ---------------------------------------------------------------- ML service (Python)
$python = $null
foreach ($candidate in 'python', 'python3') {
    if (Get-Command $candidate -ErrorAction SilentlyContinue) { $python = $candidate; break }
}
if (Test-Wanted 'ml') {
    if (-not $python) {
        Add-Result 'ml / pytest' 'SKIP' 0 'Python is not installed'
    } else {
        $global:LASTEXITCODE = 0
        & $python -c "import pytest, fastapi, sklearn, httpx" 2>$null
        if ($LASTEXITCODE -ne 0) {
            Add-Result 'ml / pytest' 'SKIP' 0 'the packages are missing: pip install -r ml-service/requirements-dev.txt'
        } else {
            Invoke-Check -Suite 'ml' -Name 'pytest' -Dir 'ml-service' -Tool $python -Command { & $python -m pytest }
        }
    }
}

# ---------------------------------------------------------------- web (Next.js)
$nodeHint = 'run: npm ci   (in the web folder)'
Invoke-Check -Suite 'web' -Name 'lint' -Dir 'web' -Tool 'npm' -Needs 'node_modules' -Hint $nodeHint -Command { npm run lint }
Invoke-Check -Suite 'web' -Name 'typecheck' -Dir 'web' -Tool 'npm' -Needs 'node_modules' -Hint $nodeHint -Command { npm run typecheck }
Invoke-Check -Suite 'web' -Name 'test' -Dir 'web' -Tool 'npm' -Needs 'node_modules' -Hint $nodeHint -Command { npm test }
if (-not $SkipBuild) {
    Invoke-Check -Suite 'web' -Name 'build' -Dir 'web' -Tool 'npm' -Needs 'node_modules' -Hint $nodeHint -Command { npm run build }
}

# ---------------------------------------------------------------- mobile (Flutter)
Invoke-Check -Suite 'mobile' -Name 'flutter analyze' -Dir 'mobile' -Tool 'flutter' -Command { flutter analyze }
Invoke-Check -Suite 'mobile' -Name 'flutter test' -Dir 'mobile' -Tool 'flutter' -Command { flutter test }

# ---------------------------------------------------------------- the whole stack
# Builds the images, starts everything, plays a short game, and always stops the stack again.
$stackLabel = 'stack / docker compose + smoke test'
$stackCanRun = $true
if ((Test-Wanted 'stack') -and (Get-Command docker -ErrorAction SilentlyContinue)) {
    $global:LASTEXITCODE = 0
    docker info *> $null
    if ($LASTEXITCODE -ne 0) {
        $stackCanRun = $false
        Add-Result $stackLabel 'SKIP' 0 'Docker is installed but not running: start Docker Desktop'
    }
}
if ($stackCanRun) {
    Invoke-Check -Suite 'stack' -Name 'docker compose + smoke test' -Dir '.' -Tool 'docker' -Needs '.env' `
        -Hint 'there is no .env in the repository root: copy .env.example and fill in the secrets' -Command {
        $code = 1
        try {
            docker compose up -d --build --wait --wait-timeout 300
            $code = $LASTEXITCODE
            if ($code -eq 0) {
                ./scripts/smoke-test.ps1 -RequireMl
                $code = $LASTEXITCODE
            } else {
                docker compose logs --no-color --tail 60
            }
        } finally {
            docker compose down
        }
        $global:LASTEXITCODE = $code
    }
}

# ---------------------------------------------------------------- summary
Write-Host ''
Write-Host 'Summary' -ForegroundColor Cyan
foreach ($item in $results) {
    $color = 'Green'
    if ($item.Status -eq 'FAIL') { $color = 'Red' }
    if ($item.Status -eq 'SKIP') { $color = 'Yellow' }
    $time = ''
    if ($item.Status -ne 'SKIP') { $time = ('{0,6:N1}s' -f $item.Seconds) }
    $note = ''
    if ($item.Note) { $note = '  ' + $item.Note }
    Write-Host ('  {0,-4}  {1,-38} {2}{3}' -f $item.Status, $item.Label, $time, $note) -ForegroundColor $color
}

$failed = @($results | Where-Object { $_.Status -eq 'FAIL' }).Count
$passed = @($results | Where-Object { $_.Status -eq 'PASS' }).Count
$skipped = @($results | Where-Object { $_.Status -eq 'SKIP' }).Count
Write-Host ''
Write-Host ('{0} passed, {1} failed, {2} skipped' -f $passed, $failed, $skipped) -ForegroundColor $(if ($failed -eq 0) { 'Green' } else { 'Red' })

if ($failed -gt 0) { exit 1 }
if ($passed -eq 0) {
    Write-Host 'Nothing ran. Install the tools or pick suites with -Only.' -ForegroundColor Red
    exit 1
}
exit 0
