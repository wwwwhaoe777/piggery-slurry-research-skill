[CmdletBinding()]
param(
    [string]$Stage = "",
    [string]$Parameter = "",
    [switch]$Json
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$referenceDir = Join-Path (Split-Path -Parent $PSScriptRoot) "references"
$benchmarkPath = Join-Path $referenceDir "benchmarks.csv"
$diagnosisPath = Join-Path $referenceDir "diagnosis_index.csv"

function Get-LooseToken {
    param([AllowNull()][string]$Text)
    if ($null -eq $Text) { return "" }
    return (($Text.Trim().ToLowerInvariant()) -replace '[\s_]+', "")
}

$stageAliases = @{
    "raw" = "raw"; "原水" = "raw"; "集污" = "raw"; "rawwastewater" = "raw"
    "separation" = "separation"; "固液分离" = "separation"; "分离液" = "separation"
    "separationdigestate" = "separation_digestate"; "厌氧后固液分离" = "separation_digestate"
    "anaerobic" = "anaerobic"; "厌氧" = "anaerobic"; "厌氧沼液" = "anaerobic"; "digestate" = "anaerobic"
    "treatment" = "treatment"; "后处理" = "treatment"; "好氧" = "treatment"; "mbr" = "treatment"
    "treatmenteffluent" = "treatment_effluent"; "mbr出水" = "treatment_effluent"
    "storagestart" = "storage_start"; "储存" = "storage_start"; "贮存" = "storage_start"
    "storage150d" = "storage_150d"; "储存150d" = "storage_150d"; "贮存150天" = "storage_150d"
    "limit" = "limit"; "还田" = "limit"; "还田前" = "limit"; "landapplication" = "limit"
}

$parameterAliases = @{
    "ph" = "pH"; "cod" = "COD"; "codcr" = "COD"; "化学需氧量" = "COD"
    "bod5" = "BOD5"; "ss" = "SS"; "ts" = "TS"; "dm" = "DM"; "tkn" = "TKN"
    "tn" = "TN"; "总氮" = "TN"; "nh4-n" = "NH4-N"; "nh4+-n" = "NH4-N"
    "nh3-n" = "NH4-N"; "tan" = "NH4-N"; "氨氮" = "NH4-N"; "no3-n" = "NO3-N"
    "tp" = "TP"; "总磷" = "TP"; "po4-p" = "PO4-P"; "tk" = "TK"; "ec" = "EC"
    "cu" = "Cu"; "铜" = "Cu"; "总铜" = "Cu"; "zn" = "Zn"; "锌" = "Zn"; "总锌" = "Zn"
    "pb" = "Pb"; "铅" = "Pb"; "总铅" = "Pb"; "cd" = "Cd"; "镉" = "Cd"; "总镉" = "Cd"
    "ni" = "Ni"; "镍" = "Ni"; "cr" = "Cr"; "铬" = "Cr"; "总铬" = "Cr"
    "cr6" = "Cr6"; "六价铬" = "Cr6"; "as" = "As"; "砷" = "As"; "总砷" = "As"
    "hg" = "Hg"; "汞" = "Hg"; "总汞" = "Hg"
    "抗生素总量" = "antibiotics_total"; "四环素类" = "tetracyclines"
    "磺胺类" = "sulfonamides"; "喹诺酮类" = "quinolones"
    "antibioticstotal" = "antibiotics_total"
}

$stageFilter = Get-LooseToken $Stage
if ($stageAliases.ContainsKey($stageFilter)) {
    $stageFilter = $stageAliases[$stageFilter]
}

$parameterFilter = Get-LooseToken $Parameter
if ($parameterAliases.ContainsKey($parameterFilter)) {
    $parameterFilter = $parameterAliases[$parameterFilter]
}

$benchmarks = @(Import-Csv -LiteralPath $benchmarkPath -Encoding UTF8)
$diagnoses = @(Import-Csv -LiteralPath $diagnosisPath -Encoding UTF8)

$matchedBenchmarks = @($benchmarks | Where-Object {
    ($stageFilter -eq "" -or (Get-LooseToken $_.stage) -eq (Get-LooseToken $stageFilter)) -and
    ($parameterFilter -eq "" -or (Get-LooseToken $_.parameter) -eq (Get-LooseToken $parameterFilter))
})

$matchedParameterCodes = @($matchedBenchmarks | ForEach-Object { $_.parameter })
if ($parameterFilter -ne "") {
    $matchedParameterCodes += $parameterFilter
}
$matchedParameterCodes = @($matchedParameterCodes | Sort-Object -Unique)

$matchedDiagnoses = @($diagnoses | Where-Object {
    $codes = @($_.parameters -split '\|')
    $matches = $false
    foreach ($code in $matchedParameterCodes) {
        if ($codes -contains $code) { $matches = $true }
    }
    $matches
})

if ($Json) {
    [pscustomobject]@{
        stage_filter = $stageFilter
        parameter_filter = $parameterFilter
        benchmarks = $matchedBenchmarks
        diagnosis = $matchedDiagnoses
    } | ConvertTo-Json -Depth 6
    exit 0
}

if ($matchedBenchmarks.Count -eq 0 -and $matchedDiagnoses.Count -eq 0) {
    Write-Output "No matching benchmark or diagnosis. Try a stage code such as raw, anaerobic, storage_start, storage_150d, limit, or a parameter such as COD, TN, NH4-N, TP, Cu, antibiotics_total."
    exit 0
}

if ($matchedBenchmarks.Count -gt 0) {
    Write-Output "Benchmarks"
    $matchedBenchmarks | Select-Object id, stage, category, parameter, unit, low, high, operator, source_id, legal, note |
        Format-Table -AutoSize
}

if ($matchedDiagnoses.Count -gt 0) {
    Write-Output "Diagnosis and treatment"
    $matchedDiagnoses | Select-Object id, parameters, low_interpretation, high_causes, treatment, verification |
        Format-Table -Wrap
}
