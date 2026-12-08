# Real process contracts for the PowerShell 7 campaign harness, without Godot.
[CmdletBinding()]
param(
    [string]$OutputDirectory = (Join-Path ([System.IO.Path]::GetTempPath()) ('xeno-campaign-process-' + [Guid]::NewGuid().ToString('N'))),
    [string]$EvaluatorScript = ''
)
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSVersion.Major -lt 7) { throw 'The campaign harness requires PowerShell 7' }
$RepoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $RepoRoot 'packaging/Profile-Owner.ps1') -FunctionsOnly
Set-StrictMode -Version Latest
$Evidence = [System.IO.Path]::GetFullPath($OutputDirectory)
[System.IO.Directory]::CreateDirectory($Evidence) | Out-Null
$Steps = [System.Collections.Generic.List[object]]::new()
$Failures = [System.Collections.Generic.List[string]]::new()
$Cases = [System.Collections.Generic.List[object]]::new()
$Checks = 0
function Assert-CampaignProcess {
    param([bool]$Condition, [string]$Message)
    $script:Checks += 1
    if (-not $Condition) { $script:Failures.Add($Message) }
    Write-Host ($(if ($Condition) { 'PASS ' } else { 'FAIL ' }) + $Message)
}
function Get-StageField {
    param($Entry, [string]$Name)
    if ($Entry.Contains($Name)) { return $Entry[$Name] }
    return $null
}
$Source = $(if ($EvaluatorScript) { [System.IO.Path]::GetFullPath($EvaluatorScript) } else { Join-Path $RepoRoot 'tools/windows_evaluator.ps1' })
$Tokens = $null
$ParseErrors = $null
$Ast = [System.Management.Automation.Language.Parser]::ParseFile($Source, [ref]$Tokens, [ref]$ParseErrors)
$Definitions = @($Ast.FindAll({ param($Node)
    $Node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $Node.Name -eq 'Invoke-Checked'
}, $true))
Assert-CampaignProcess ($ParseErrors.Count -eq 0 -and $Definitions.Count -eq 1) 'The exact campaign launcher parses with one production definition'
if ($Definitions.Count -ne 1) { throw 'Cannot extract the production launcher' }
. ([scriptblock]::Create($Definitions[0].Extent.Text))
$Python = (Get-Command python -ErrorAction Stop).Source
$Fixture = Join-Path $Evidence 'process fixture.py'
$FixtureSource = @'
import codecs, json, os, subprocess, sys, time
from pathlib import Path
mode, output = sys.argv[1:3]
if mode == 'leaf':
    time.sleep(float(output))
    raise SystemExit(0)
if mode.startswith('bom-'):
    encoding = mode[4:]
    bom = {'utf-8': codecs.BOM_UTF8, 'utf-16-le': codecs.BOM_UTF16_LE,
           'utf-16-be': codecs.BOM_UTF16_BE, 'utf-32-le': codecs.BOM_UTF32_LE,
           'utf-32-be': codecs.BOM_UTF32_BE}[encoding]
    raw = bom + 'SCRIPT ERROR: controlled encoded failure\n'.encode(encoding)
    Path(output).write_bytes(raw)
    target = sys.stderr.buffer if encoding.endswith('be') else sys.stdout.buffer
    target.write(raw); target.flush()
    raise SystemExit(0)
if mode == 'large':
    sys.stdout.buffer.write(b'O' * 262144 + b' stdout tail\n'); sys.stdout.buffer.flush()
    sys.stderr.buffer.write(b'E' * 262144 + b' stderr tail\n'); sys.stderr.buffer.flush()
    raise SystemExit(0)
sys.stdout.write('available stdout without newline'); sys.stdout.flush()
sys.stderr.write('ERROR: controlled stderr failure' if mode == 'engine-error' else 'available stderr without newline'); sys.stderr.flush()
if mode == 'valid':
    Path(output).write_text(json.dumps(sys.argv[3:]), encoding='utf-8')
if mode in ('timeout', 'closed-pipes'):
    if mode == 'closed-pipes':
        os.close(1); os.close(2)
    time.sleep(3)
if mode in ('stdout-only', 'stderr-only', 'both-pipes', 'late-wrapper'):
    if mode == 'late-wrapper':
        time.sleep(.5)
    subprocess.Popen([sys.executable, __file__, 'leaf', '.9' if mode == 'late-wrapper' else '3'],
                     stdout=subprocess.DEVNULL if mode == 'stderr-only' else None,
                     stderr=subprocess.DEVNULL if mode == 'stdout-only' else None,
                     close_fds=False)
raise SystemExit(7 if mode == 'nonzero' else 0)
'@
[System.IO.File]::WriteAllText($Fixture, $FixtureSource, [System.Text.UTF8Encoding]::new($false))

function Invoke-ProcessCase {
    param([string]$Mode, [int]$Deadline = 5, [string[]]$Extra = @(), [string]$EngineLog = '')
    $Name = 'process-' + $Mode
    $Output = Join-Path $Evidence ($Name + '-output.bin')
    $Before = $Steps.Count
    $Timer = [System.Diagnostics.Stopwatch]::StartNew()
    $Caught = $null
    # Expected negative children retain their raw logs, but their deliberate
    # engine-error text must not poison an outer successful contract stage.
    try { Invoke-Checked -Name $Name -Executable $Python -Arguments (@($Fixture, $Mode, $Output) + $Extra) -TimeoutSeconds $Deadline -EngineLog $EngineLog 6>$null }
    catch { $Caught = $_.Exception.Message }
    $Entry = $(if ($Steps.Count -eq $Before + 1) { $Steps[$Before] } else { [ordered]@{} })
    $Case = [pscustomobject]@{ mode = $Mode; requested_deadline = $Deadline; returned_seconds = $Timer.Elapsed.TotalSeconds
        threw = $null -ne $Caught; error = $Caught; entry = $Entry; output = $Output }
    $Cases.Add($Case)
    Assert-CampaignProcess ($Steps.Count -eq $Before + 1) "$Mode retains exactly one real stage receipt"
    return $Case
}
function Test-ExactLog {
    param([string]$Name, [string]$Suffix, [byte[]]$Expected)
    $Path = Join-Path $Evidence ('process-' + $Name + '-' + $Suffix + '.log')
    return (Test-Path -LiteralPath $Path) -and
        [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($Path)) -ceq [Convert]::ToBase64String($Expected)
}
$Arguments = @('', 'spaces & embedded "quote" and trailing\', 'line one' + "`n" + 'line two', 'dollar $ and unicode ' + [char]0x03A9)
$Result = Invoke-ProcessCase 'valid' -Extra $Arguments
Assert-CampaignProcess (-not $Result.threw -and $Result.entry.status -eq 'PASS' -and $Result.entry.exit_code -eq 0 -and -not $Result.entry.timeout) 'A complete successful child remains successful'
Assert-CampaignProcess ((Get-StageField $Result.entry 'process_exited') -and (Get-StageField $Result.entry 'pipes_complete')) 'Success explicitly requires direct exit and both EOFs'
Assert-CampaignProcess (((Get-Content -Raw $Result.output | ConvertFrom-Json) | ConvertTo-Json -Compress) -ceq ($Arguments | ConvertTo-Json -Compress)) 'ArgumentList preserves empty, quoted, multiline and Unicode arguments'
$Stdout = [System.Text.Encoding]::UTF8.GetBytes('available stdout without newline')
$Stderr = [System.Text.Encoding]::UTF8.GetBytes('available stderr without newline')
Assert-CampaignProcess ((Test-ExactLog 'valid' 'stdout' $Stdout) -and (Test-ExactLog 'valid' 'stderr' $Stderr)) 'Complete raw logs retain exact unterminated bytes separately'
$Result = Invoke-ProcessCase 'nonzero'
Assert-CampaignProcess ($Result.threw -and $Result.entry.status -eq 'FAIL' -and $Result.entry.exit_code -eq 7 -and -not $Result.entry.timeout) 'Nonzero child exit is preserved and fails the stage'
$Result = Invoke-ProcessCase 'engine-error'
Assert-CampaignProcess ($Result.threw -and $Result.entry.exit_code -eq 0 -and $Result.entry.engine_error_detected) 'A stderr error after unterminated stdout still fails at exit zero'
$EngineLog = Join-Path $Evidence 'separate-engine.log'
[System.IO.File]::WriteAllText($EngineLog, 'ERROR: controlled engine-log failure')
$Result = Invoke-ProcessCase 'engine-log' -EngineLog $EngineLog
Assert-CampaignProcess ($Result.threw -and $Result.entry.engine_error_detected) 'The separately retained engine log still participates in failure detection'
foreach ($Mode in @('stdout-only', 'stderr-only', 'both-pipes', 'late-wrapper')) {
    $Result = Invoke-ProcessCase $Mode -Deadline 1
    Assert-CampaignProcess ($Result.threw -and $Result.entry.status -eq 'FAIL' -and $Result.entry.timeout -and $Result.entry.exit_code -eq 0 -and
        (Get-StageField $Result.entry 'process_exited') -and -not (Get-StageField $Result.entry 'pipes_complete')) "$Mode cannot pass after its wrapper exits but the total output deadline expires"
    Assert-CampaignProcess ($Result.returned_seconds -lt 2.5) "$Mode returns after bounded output cleanup, without waiting for inherited EOF"
    Assert-CampaignProcess ((Test-ExactLog $Mode 'stdout' $Stdout) -and (Test-ExactLog $Mode 'stderr' $Stderr)) "$Mode preserves all available partial bytes"
    Assert-CampaignProcess ((Get-StageField $Result.entry 'tree_termination_attempted') -eq $false -and
        (Get-StageField $Result.entry 'descendant_cleanup_verified') -eq $false) "$Mode does not tree-kill an exited wrapper or claim unverified descendant cleanup"
}
foreach ($Mode in @('timeout', 'closed-pipes')) {
    $Result = Invoke-ProcessCase $Mode -Deadline 1
    Assert-CampaignProcess ($Result.threw -and $Result.entry.timeout -and $Result.entry.status -eq 'FAIL' -and
        (Get-StageField $Result.entry 'process_exited') -and (Get-StageField $Result.entry 'pipes_complete')) "$Mode requires the live process to finish even if its pipes close first"
    Assert-CampaignProcess ($Result.returned_seconds -lt 2.5 -and (Get-StageField $Result.entry 'tree_termination_attempted')) "$Mode terminates only the still-live process tree with bounded waiting"
}
$Result = Invoke-ProcessCase 'large'
Assert-CampaignProcess (-not $Result.threw -and $Result.entry.status -eq 'PASS' -and (Get-StageField $Result.entry 'pipes_complete')) 'Large dual-stream output reports success with complete pipe evidence'
Assert-CampaignProcess ((Test-ExactLog 'large' 'stdout' ([System.Text.Encoding]::UTF8.GetBytes(('O' * 262144) + " stdout tail`n"))) -and
    (Test-ExactLog 'large' 'stderr' ([System.Text.Encoding]::UTF8.GetBytes(('E' * 262144) + " stderr tail`n")))) 'Large dual-stream output is retained byte-for-byte'
foreach ($Encoding in @('utf-8', 'utf-16-le', 'utf-16-be', 'utf-32-le', 'utf-32-be')) {
    $Result = Invoke-ProcessCase ('bom-' + $Encoding)
    Assert-CampaignProcess ($Result.threw -and $Result.entry.exit_code -eq 0 -and -not $Result.entry.timeout -and $Result.entry.engine_error_detected -and
        (Get-StageField $Result.entry 'pipes_complete')) "BOM-marked error reports failure and complete pipe evidence: $Encoding"
    $Suffix = $(if ($Encoding.EndsWith('be')) { 'stderr' } else { 'stdout' })
    Assert-CampaignProcess (Test-ExactLog ('bom-' + $Encoding) $Suffix ([System.IO.File]::ReadAllBytes($Result.output))) "BOM-marked raw bytes remain unchanged: $Encoding"
}
$Receipt = [ordered]@{ schema = 'xenovection.windows-campaign-process-contracts.v1'; checks = $Checks; failures = @($Failures.ToArray())
    powershell = $PSVersionTable.PSVersion.ToString(); native_windows = [Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT
    launcher_source_sha256 = (Get-FileHash -LiteralPath $Source -Algorithm SHA256).Hash.ToLowerInvariant()
    shared_helper_sha256 = (Get-FileHash -LiteralPath (Join-Path $RepoRoot 'packaging/Profile-Owner.ps1') -Algorithm SHA256).Hash.ToLowerInvariant()
    cases = @($Cases.ToArray())
    scope = 'Actual AST-extracted PowerShell 7 campaign launcher and bounded real Python children. Process exit, pipe EOF, partial bytes, arguments and diagnostics only; no Godot, graphics or numerical simulation. Native Windows is reported independently.' }
[System.IO.File]::WriteAllText((Join-Path $Evidence 'campaign-process-contracts.json'), ($Receipt | ConvertTo-Json -Depth 10), [System.Text.UTF8Encoding]::new($false))
Write-Host ('CAMPAIGN_PROCESS_CONTRACTS ' + ($Receipt | ConvertTo-Json -Compress -Depth 10))
if ($Failures.Count -gt 0) { exit 1 }
exit 0
