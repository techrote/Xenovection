[CmdletBinding()]
param([string]$Source, [string]$Fixture, [string]$Python, [string]$OutputDirectory)
$ErrorActionPreference = 'Stop'
$tokens = $null
$parseErrors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($Source, [ref]$tokens, [ref]$parseErrors)
if ($parseErrors.Count -ne 0) { throw 'Candidate harness did not parse' }
$function = $ast.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Invoke-Checked'}, $true)
if ($null -eq $function) { throw 'Missing Invoke-Checked' }
Invoke-Expression $function.Extent.Text
$RepoRoot = Split-Path -Parent (Split-Path -Parent $Source)
$Evidence = $OutputDirectory
New-Item -ItemType Directory -Force -Path $Evidence | Out-Null
$Steps = [System.Collections.Generic.List[object]]::new()
$timer = [System.Diagnostics.Stopwatch]::StartNew()
$failure = $null
try {
    Invoke-Checked -Name 'bounded-inherited-pipe-control' -Executable $Python -Arguments @($Fixture, 'wrapper') -TimeoutSeconds 1
} catch { $failure = $_.Exception.Message }
$timer.Stop()
$result = [ordered]@{
    schema = 'xenovection.campaign-pipe-review.v1'
    source_sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $Source).Hash.ToLowerInvariant()
    powershell = $PSVersionTable.PSVersion.ToString()
    timeout_seconds = 1
    leaf_lifetime_seconds = 3
    returned_seconds = $timer.Elapsed.TotalSeconds
    function_threw = $null -ne $failure
    error = $failure
    steps = @($Steps.ToArray())
    scope = 'Actual Invoke-Checked AST body from frozen source; bounded Python wrapper/leaf only. No Godot, native Windows or numerical execution.'
}
$result | ConvertTo-Json -Depth 10 | Set-Content -Encoding utf8 (Join-Path $OutputDirectory 'result.json')
$result | ConvertTo-Json -Depth 10
