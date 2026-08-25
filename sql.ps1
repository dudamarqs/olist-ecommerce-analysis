# Shortcut for running SQL against olist.duckdb.
#
#   .\sql.ps1 analysis                          -> runs queries\analysis.sql
#   .\sql.ps1 "SELECT * FROM pedidos LIMIT 5"   -> runs the query directly
#
# It does not matter which folder you call it from: paths are resolved from
# the folder this file lives in.

param(
    [Parameter(Mandatory = $true, ValueFromRemainingArguments = $true)]
    [string[]]$Alvo
)

$raiz = Split-Path -Parent $MyInvocation.MyCommand.Path

# Looks for Python in three places, in this order:
#   1. a venv inside the project (what you get after cloning)
#   2. a venv in ~\.venvs\<project>
#   3. whatever python is on PATH
$candidatos = @(
    (Join-Path $raiz ".venv\Scripts\python.exe"),
    (Join-Path $HOME (".venvs\" + (Split-Path -Leaf $raiz) + "\Scripts\python.exe"))
)
$python = $candidatos | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $python) { $python = "python" }
$runner = Join-Path $raiz "run.py"
$entrada = $Alvo -join " "

# If it looks like a file name (no spaces, no SELECT), look inside queries\.
if ($entrada -notmatch '\s') {
    $nome = if ($entrada.EndsWith(".sql")) { $entrada } else { "$entrada.sql" }
    $caminho = Join-Path $raiz "queries\$nome"
    if (-not (Test-Path $caminho)) {
        Write-Output "File not found: queries\$nome"
        Write-Output ""
        Write-Output "Available files:"
        Get-ChildItem (Join-Path $raiz "queries") -Filter *.sql | ForEach-Object { "  " + $_.BaseName }
        exit 1
    }
    & $python $runner $caminho
}
else {
    & $python $runner $entrada
}
