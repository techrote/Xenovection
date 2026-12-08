# Exercise the actual evaluator ProcessStartInfo body from a PowerShell 7 parent.
# Windows uses stock 5.1; the Linux branch checks child-environment logic only.
[CmdletBinding()]
param(
    [string]$OutputDirectory = (Join-Path ([System.IO.Path]::GetTempPath()) ('xeno-module-boundary-' + [Guid]::NewGuid().ToString('N'))),
    [string]$EvaluatorScript = ''
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSVersion.Major -lt 7) { throw 'Run this parent-boundary contract under PowerShell 7' }
$RepoRoot = Split-Path -Parent $PSScriptRoot
# The production launcher shares its finite collector/decoder with this helper.
. (Join-Path $RepoRoot 'packaging/Profile-Owner.ps1') -FunctionsOnly
Set-StrictMode -Version Latest
$Evidence = [System.IO.Path]::GetFullPath($OutputDirectory)
[System.IO.Directory]::CreateDirectory($Evidence) | Out-Null
$Steps = [System.Collections.Generic.List[object]]::new()
$Failures = [System.Collections.Generic.List[string]]::new()
$Checks = 0
function Assert-ModuleBoundary {
    param([bool]$Condition, [string]$Message)
    $script:Checks += 1
    if (-not $Condition) { $script:Failures.Add($Message) }
    Write-Host ($(if ($Condition) { 'PASS ' } else { 'FAIL ' }) + $Message)
}
$Source = $(if ($EvaluatorScript) { [System.IO.Path]::GetFullPath($EvaluatorScript) } else { Join-Path $RepoRoot 'tools/windows_evaluator.ps1' })
$Tokens = $null
$ParseErrors = $null
$Ast = [System.Management.Automation.Language.Parser]::ParseFile($Source, [ref]$Tokens, [ref]$ParseErrors)
$Definitions = @($Ast.FindAll({ param($Node)
    $Node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $Node.Name -eq 'Invoke-Checked'
}, $true))
Assert-ModuleBoundary ($ParseErrors.Count -eq 0 -and $Definitions.Count -eq 1) 'The actual evaluator launcher parses and has one definition'
if ($Definitions.Count -ne 1) { throw 'Cannot extract the production launcher' }
. ([scriptblock]::Create($Definitions[0].Extent.Text))
$HashInput = Join-Path $Evidence 'hash input.txt'
[System.IO.File]::WriteAllBytes($HashInput, [System.Text.Encoding]::ASCII.GetBytes('abc'))
$PythonProbe = Join-Path $Evidence 'environment probe.py'
$PythonSource = @'
#!/usr/bin/env python3
import hashlib,json,os,pathlib,sys
result={"module_path":os.environ.get("PSModulePath"),"sentinel":os.environ.get("XENOVECTION_MODULE_BOUNDARY_SENTINEL"),
        "path":os.environ.get("PATH"),"vulkan":os.environ.get("VK_ICD_FILENAMES"),"threads":os.environ.get("LP_NUM_THREADS"),
        "hash":hashlib.sha256(pathlib.Path(sys.argv[2]).read_bytes()).hexdigest(),"powershell":None}
pathlib.Path(sys.argv[1]).write_text(json.dumps(result),encoding="utf-8")
'@
[System.IO.File]::WriteAllText($PythonProbe, $PythonSource + "`n", [System.Text.UTF8Encoding]::new($false))
$ShellProbe = Join-Path $Evidence 'stock shell probe.ps1'
$ShellSource = @'
param([string]$OutputPath, [string]$InputPath)
$ErrorActionPreference = 'Stop'
$Observed = [ordered]@{ powershell = $PSVersionTable.PSVersion.ToString(); module_path = $env:PSModulePath
    sentinel = $env:XENOVECTION_MODULE_BOUNDARY_SENTINEL; path = $env:PATH; vulkan = $env:VK_ICD_FILENAMES; threads = $env:LP_NUM_THREADS
    hash = (Get-FileHash -LiteralPath $InputPath -Algorithm SHA256).Hash.ToLowerInvariant() }
[System.IO.File]::WriteAllText($OutputPath, ($Observed | ConvertTo-Json -Depth 4))
'@
[System.IO.File]::WriteAllText($ShellProbe, $ShellSource, [System.Text.UTF8Encoding]::new($false))
$StockOutput = Join-Path $Evidence 'stock-shell-environment.json'
$OrdinaryOutput = Join-Path $Evidence 'ordinary-child-environment.json'
$NativeWindows = [Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT
$Original = @{}
foreach ($Key in @('PSModulePath', 'XENOVECTION_MODULE_BOUNDARY_SENTINEL', 'VK_ICD_FILENAMES', 'LP_NUM_THREADS')) {
    $Original[$Key] = [Environment]::GetEnvironmentVariable($Key, 'Process')
}
$OriginalPath = $env:PATH
$Poison = 'xenovection-inherited-module-marker' + [System.IO.Path]::PathSeparator + $Original.PSModulePath
$StockObserved = $null
$OrdinaryObserved = $null
try {
    $env:PSModulePath = $Poison
    $env:XENOVECTION_MODULE_BOUNDARY_SENTINEL = 'preserved-session-environment'
    $env:VK_ICD_FILENAMES = 'preserved-vulkan-selection'
    $env:LP_NUM_THREADS = '4'
    if ($NativeWindows) {
        $Shell = 'powershell.exe'
        $ShellArguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $ShellProbe, '-OutputPath', $StockOutput, '-InputPath', $HashInput)
    }
    else {
        # This executable name takes the real selective-removal branch. It is
        # explicitly not evidence of Windows PowerShell behavior.
        $Shell = Join-Path $Evidence 'powershell.exe'
        [System.IO.File]::WriteAllText($Shell, $PythonSource + "`n", [System.Text.UTF8Encoding]::new($false))
        & chmod +x $Shell
        if ($LASTEXITCODE -ne 0) { throw 'Cannot make the local environment probe executable' }
        $ShellArguments = @($StockOutput, $HashInput)
    }
    Invoke-Checked -Name 'stock-shell-boundary' -Executable $Shell -Arguments $ShellArguments -TimeoutSeconds 30
    $StockObserved = Get-Content -Raw -LiteralPath $StockOutput | ConvertFrom-Json
    if ($NativeWindows) {
        Assert-ModuleBoundary ($StockObserved.powershell.StartsWith('5.1.')) 'The child really is stock Windows PowerShell 5.1'
        Assert-ModuleBoundary ($StockObserved.module_path -notmatch 'xenovection-inherited-module-marker' -and
            $StockObserved.module_path.ToLowerInvariant().IndexOf((Join-Path $PSHOME 'Modules').ToLowerInvariant()) -lt 0) 'Stock Windows PowerShell rebuilds its own module search paths'
    }
    else {
        Assert-ModuleBoundary ($null -eq $StockObserved.powershell) 'The non-Windows surrogate makes no native shell-version claim'
        Assert-ModuleBoundary ($null -eq $StockObserved.module_path) 'The actual launcher removes PSModulePath from this child environment'
    }
    Assert-ModuleBoundary ($StockObserved.hash -eq 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad') 'The child can compute the complete expected SHA-256'
    Assert-ModuleBoundary ($StockObserved.path -eq $OriginalPath -and $StockObserved.sentinel -eq 'preserved-session-environment') 'Child PATH and unrelated session state remain inherited'
    Assert-ModuleBoundary ($StockObserved.vulkan -eq 'preserved-vulkan-selection' -and $StockObserved.threads -eq '4') 'Vulkan selection and renderer-thread settings remain inherited'
    Assert-ModuleBoundary ($env:PSModulePath -eq $Poison) 'Launching the child does not alter the parent module path'
    $Python = $(if ($NativeWindows) { 'python' } else { 'python3' })
    Invoke-Checked -Name 'ordinary-child-boundary' -Executable $Python -Arguments @($PythonProbe, $OrdinaryOutput, $HashInput) -TimeoutSeconds 30
    $OrdinaryObserved = Get-Content -Raw -LiteralPath $OrdinaryOutput | ConvertFrom-Json
    Assert-ModuleBoundary ($OrdinaryObserved.module_path -eq $Poison) 'Other executable types retain their original module environment'
    Assert-ModuleBoundary ($OrdinaryObserved.path -eq $OriginalPath -and $OrdinaryObserved.vulkan -eq 'preserved-vulkan-selection' -and
        $OrdinaryObserved.sentinel -eq 'preserved-session-environment') 'Ordinary child launch conditions remain intact'
    Assert-ModuleBoundary ($Steps.Count -eq 2 -and @($Steps | Where-Object status -ne 'PASS').Count -eq 0) 'Both observations use successful production Invoke-Checked launches'
}
finally {
    foreach ($Key in $Original.Keys) { [Environment]::SetEnvironmentVariable($Key, $Original[$Key], 'Process') }
}
Assert-ModuleBoundary ($env:PSModulePath -eq $Original.PSModulePath -and $env:PATH -eq $OriginalPath) 'The contract restores its process environment'
$Receipt = [ordered]@{ schema = 'xenovection.windows-powershell-environment.v1'; checks = $Checks; failures = @($Failures.ToArray())
    parent_powershell = $PSVersionTable.PSVersion.ToString(); native_windows_powershell = $NativeWindows
    launcher_source_sha256 = (Get-FileHash -LiteralPath $Source -Algorithm SHA256).Hash.ToLowerInvariant()
    stock_shell = $StockObserved; ordinary_child = $OrdinaryObserved; steps = @($Steps.ToArray())
    scope = 'Actual AST-extracted evaluator ProcessStartInfo execution. Windows exercises stock 5.1; Linux tests selective environment inheritance only.' }
[System.IO.File]::WriteAllText((Join-Path $Evidence 'powershell-environment-contracts.json'), ($Receipt | ConvertTo-Json -Depth 8), [System.Text.UTF8Encoding]::new($false))
Write-Host ('POWERSHELL_ENVIRONMENT_CONTRACTS ' + ($Receipt | ConvertTo-Json -Compress -Depth 8))
if ($Failures.Count -gt 0) { exit 1 }
exit 0
