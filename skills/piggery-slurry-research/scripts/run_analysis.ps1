[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$InputCsv,

    [Parameter(Mandatory = $true)]
    [string]$OutputDir,

    [string]$BenchmarkCsv = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$script:Invariant = [System.Globalization.CultureInfo]::InvariantCulture
if ([string]::IsNullOrWhiteSpace($BenchmarkCsv)) {
    $BenchmarkCsv = Join-Path (Split-Path -Parent $PSScriptRoot) "references\benchmarks.csv"
}

function New-List {
    return ,(New-Object 'System.Collections.Generic.List[object]')
}

function Normalize-Text {
    param([AllowNull()][string]$Text)
    if ($null -eq $Text) { return "" }
    return (($Text.Trim().ToLowerInvariant()) -replace '\s+', ' ')
}

function Get-LooseToken {
    param([AllowNull()][string]$Text)
    if ($null -eq $Text) { return "" }
    return (($Text.Trim().ToLowerInvariant()) -replace '[\s_]+', '')
}

function Parse-InvariantDouble {
    param([AllowNull()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) {
        return [pscustomobject]@{ Ok = $false; Value = $null }
    }
    $parsed = 0.0
    $ok = [double]::TryParse(
        $Text.Trim(),
        [System.Globalization.NumberStyles]::Float,
        $script:Invariant,
        [ref]$parsed
    )
    if ($ok) {
        return [pscustomobject]@{ Ok = $true; Value = $parsed }
    }
    return [pscustomobject]@{ Ok = $false; Value = $null }
}

function Format-CsvNumber {
    param([AllowNull()]$Value)
    if ($null -eq $Value) { return "" }
    return ([double]$Value).ToString("G12", $script:Invariant)
}

function Convert-ToBaseUnit {
    param(
        [double]$Value,
        [string]$Unit
    )
    switch ($Unit) {
        "g/L" {
            return [pscustomobject]@{ Value = $Value * 1000.0; Unit = "mg/L" }
        }
        "mg/L" {
            return [pscustomobject]@{ Value = $Value; Unit = "mg/L" }
        }
        "ug/L" {
            return [pscustomobject]@{ Value = $Value / 1000.0; Unit = "mg/L" }
        }
        "ng/L" {
            return [pscustomobject]@{ Value = $Value / 1000000.0; Unit = "mg/L" }
        }
        default {
            return [pscustomobject]@{ Value = $Value; Unit = $Unit }
        }
    }
}

function Get-NormalizedUnit {
    param([AllowNull()][string]$Unit)
    $u = Normalize-Text $Unit
    $u = $u.Replace([char]0x03BC, "u").Replace([char]0x00B5, "u")
    switch -Regex ($u) {
        '^(g/l|g l-1|克/升)$' { return "g/L" }
        '^(mg/l|mg l-1|毫克/升)$' { return "mg/L" }
        '^(ug/l|ug l-1|微克/升)$' { return "ug/L" }
        '^(ng/l|ng l-1|纳克/升)$' { return "ng/L" }
        '^(mg/kg|mg kg-1|毫克/千克)$' { return "mg/kg" }
        '^(g/kg|g kg-1|克/千克)$' { return "g/kg" }
        '^(ms/cm|毫西门子/厘米)$' { return "mS/cm" }
        '^(ph|dimensionless|无量纲)$' { return "pH" }
        '^(%|percent|percentage)$' { return "percent" }
        '^(ratio|无量纲比值)$' { return "ratio" }
        default { return $u }
    }
}

function Get-NormalizedStage {
    param([AllowNull()][string]$Stage)
    $token = Get-LooseToken $Stage
    if ($script:StageAliases.ContainsKey($token)) {
        return [pscustomobject]@{
            Value = $script:StageAliases[$token]
            Mapped = $true
        }
    }
    return [pscustomobject]@{
        Value = (Normalize-Text $Stage)
        Mapped = $false
    }
}

function Get-NormalizedParameter {
    param([AllowNull()][string]$Parameter)
    $token = Get-LooseToken $Parameter
    if ($script:ParameterAliases.ContainsKey($token)) {
        return [pscustomobject]@{
            Value = $script:ParameterAliases[$token]
            Mapped = $true
        }
    }
    return [pscustomobject]@{
        Value = (Normalize-Text $Parameter)
        Mapped = $false
    }
}

function Get-Percentile {
    param(
        [double[]]$SortedValues,
        [double]$Probability
    )
    if ($SortedValues.Count -eq 0) { return $null }
    if ($SortedValues.Count -eq 1) { return $SortedValues[0] }
    $position = ($SortedValues.Count - 1) * $Probability
    $lower = [int][Math]::Floor($position)
    $upper = [int][Math]::Ceiling($position)
    if ($lower -eq $upper) { return $SortedValues[$lower] }
    $fraction = $position - $lower
    return $SortedValues[$lower] +
        ($SortedValues[$upper] - $SortedValues[$lower]) * $fraction
}

function Get-Statistics {
    param([double[]]$Values)
    if ($Values.Count -eq 0) {
        return [pscustomobject]@{
            N = 0; Min = $null; Q25 = $null; Median = $null; Q75 = $null
            P95 = $null; Max = $null; Mean = $null; SD = $null; CVPercent = $null
        }
    }
    $sorted = [double[]]($Values | Sort-Object)
    $n = $sorted.Count
    $sum = 0.0
    foreach ($v in $sorted) { $sum += $v }
    $mean = $sum / $n
    $sumSq = 0.0
    foreach ($v in $sorted) {
        $delta = $v - $mean
        $sumSq += $delta * $delta
    }
    $sd = $null
    if ($n -gt 1) { $sd = [Math]::Sqrt($sumSq / ($n - 1)) }
    $cv = $null
    if ($null -ne $sd -and $mean -ne 0) { $cv = $sd / $mean * 100.0 }
    return [pscustomobject]@{
        N = $n
        Min = $sorted[0]
        Q25 = (Get-Percentile $sorted 0.25)
        Median = (Get-Percentile $sorted 0.50)
        Q75 = (Get-Percentile $sorted 0.75)
        P95 = (Get-Percentile $sorted 0.95)
        Max = $sorted[$n - 1]
        Mean = $mean
        SD = $sd
        CVPercent = $cv
    }
}

function HtmlEncode {
    param([AllowNull()]$Text)
    if ($null -eq $Text) { return "" }
    return [System.Net.WebUtility]::HtmlEncode([string]$Text)
}

$script:StageAliases = @{
    "raw" = "raw"
    "原水" = "raw"
    "集污" = "raw"
    "rawwastewater" = "raw"
    "rawpigslurry" = "raw"
    "separation" = "separation"
    "固液分离" = "separation"
    "分离液" = "separation"
    "separationdigestate" = "separation_digestate"
    "厌氧后固液分离" = "separation_digestate"
    "anaerobic" = "anaerobic"
    "厌氧" = "anaerobic"
    "厌氧沼液" = "anaerobic"
    "沼液出口" = "anaerobic"
    "digestate" = "anaerobic"
    "treatment" = "treatment"
    "后处理" = "treatment"
    "好氧" = "treatment"
    "好氧处理" = "treatment"
    "mbr" = "treatment"
    "a/o" = "treatment"
    "treatmenteffluent" = "treatment_effluent"
    "mbr出水" = "treatment_effluent"
    "a/o出水" = "treatment_effluent"
    "storagestart" = "storage_start"
    "storage" = "storage_start"
    "储存" = "storage_start"
    "贮存" = "storage_start"
    "陈化" = "storage_start"
    "storage150d" = "storage_150d"
    "储存150d" = "storage_150d"
    "贮存150天" = "storage_150d"
    "储存150天" = "storage_150d"
    "limit" = "limit"
    "还田" = "limit"
    "还田前" = "limit"
    "landapplication" = "limit"
}

$script:ParameterAliases = @{
    "ph" = "pH"
    "cod" = "COD"
    "codcr" = "COD"
    "化学需氧量" = "COD"
    "bod5" = "BOD5"
    "ss" = "SS"
    "ts" = "TS"
    "dm" = "DM"
    "tkn" = "TKN"
    "tn" = "TN"
    "总氮" = "TN"
    "nh4-n" = "NH4-N"
    "nh4+-n" = "NH4-N"
    "nh3-n" = "NH4-N"
    "tan" = "NH4-N"
    "氨氮" = "NH4-N"
    "no3-n" = "NO3-N"
    "硝酸盐氮" = "NO3-N"
    "no2-n" = "NO2-N"
    "tp" = "TP"
    "总磷" = "TP"
    "po4-p" = "PO4-P"
    "tk" = "TK"
    "总钾" = "TK"
    "ec" = "EC"
    "电导率" = "EC"
    "ecsoil" = "EC_soil"
    "ecfoliar" = "EC_foliar"
    "cu" = "Cu"
    "铜" = "Cu"
    "zn" = "Zn"
    "锌" = "Zn"
    "pb" = "Pb"
    "铅" = "Pb"
    "cd" = "Cd"
    "镉" = "Cd"
    "ni" = "Ni"
    "镍" = "Ni"
    "cr" = "Cr"
    "铬" = "Cr"
    "cr6" = "Cr6"
    "六价铬" = "Cr6"
    "as" = "As"
    "砷" = "As"
    "hg" = "Hg"
    "汞" = "Hg"
    "抗生素总量" = "antibiotics_total"
    "antibioticstotal" = "antibiotics_total"
    "四环素类" = "tetracyclines"
    "tetracyclines" = "tetracyclines"
    "磺胺类" = "sulfonamides"
    "sulfonamides" = "sulfonamides"
    "喹诺酮类" = "quinolones"
    "quinolones" = "quinolones"
    "水不溶物" = "water_insoluble"
    "waterinsoluble" = "water_insoluble"
    "蛔虫卵死亡率" = "ascaris_mortality"
    "ascarismortality" = "ascaris_mortality"
    "臭气排放浓度" = "odor"
    "odor" = "odor"
    "tn去除率" = "TN_removal_percent"
    "tnremovalpercent" = "TN_removal_percent"
    "tp去除率" = "TP_removal_percent"
    "tpremovalpercent" = "TP_removal_percent"
}

$requiredColumns = @("sample_id", "stage", "parameter", "value", "unit")
if (-not (Test-Path -LiteralPath $InputCsv)) { throw "Input CSV not found: $InputCsv" }
if (-not (Test-Path -LiteralPath $BenchmarkCsv)) { throw "Benchmark CSV not found: $BenchmarkCsv" }

$rawRows = @(Import-Csv -LiteralPath $InputCsv -Encoding UTF8)
if ($rawRows.Count -eq 0) { throw "Input CSV contains no data rows." }
$headers = @($rawRows[0].PSObject.Properties.Name)
foreach ($column in $requiredColumns) {
    if ($headers -notcontains $column) {
        throw "Missing required column '$column'. Required: $($requiredColumns -join ', ')"
    }
}

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
$OutputDir = (Resolve-Path -LiteralPath $OutputDir).Path

$benchmarks = @(Import-Csv -LiteralPath $BenchmarkCsv -Encoding UTF8)
$benchmarkMap = @{}
$benchmarkRows = New-List
foreach ($b in $benchmarks) {
    if ([string]::IsNullOrWhiteSpace($b.stage) -or [string]::IsNullOrWhiteSpace($b.parameter)) {
        continue
    }
    $bUnit = Get-NormalizedUnit $b.unit
    $bLow = $null
    $bHigh = $null
    if (-not [string]::IsNullOrWhiteSpace($b.low)) {
        $p = Parse-InvariantDouble $b.low
        if ($p.Ok) { $bLow = (Convert-ToBaseUnit $p.Value $bUnit).Value }
    }
    if (-not [string]::IsNullOrWhiteSpace($b.high)) {
        $p = Parse-InvariantDouble $b.high
        if ($p.Ok) { $bHigh = (Convert-ToBaseUnit $p.Value $bUnit).Value }
    }
    $base = Convert-ToBaseUnit 1.0 $bUnit
    $obj = [pscustomobject]@{
        id = $b.id
        stage = $b.stage
        category = $b.category
        parameter = $b.parameter
        unit = $base.Unit
        low = $bLow
        high = $bHigh
        operator = $b.operator
        source_id = $b.source_id
        legal = ($b.legal -eq "true")
        note = $b.note
    }
    $benchmarkRows.Add($obj) | Out-Null
    $benchmarkMap["$($obj.stage)|$($obj.parameter)"] = $obj
}

$cleanRows = New-List
$duplicateKeys = New-Object 'System.Collections.Generic.HashSet[string]'
$rowNumber = 0

foreach ($raw in $rawRows) {
    $rowNumber += 1
    $issues = New-Object 'System.Collections.Generic.List[string]'

    $sampleId = [string]$raw.sample_id
    if ($null -eq $sampleId) { $sampleId = "" }
    $sampleId = $sampleId.Trim()

    $batchId = ""
    if ($headers -contains "batch_id" -and $null -ne $raw.batch_id) {
        $batchId = ([string]$raw.batch_id).Trim()
    }
    if ([string]::IsNullOrWhiteSpace($batchId)) { $batchId = $sampleId }

    $replicate = "1"
    if ($headers -contains "replicate" -and $null -ne $raw.replicate -and
        -not [string]::IsNullOrWhiteSpace([string]$raw.replicate)) {
        $replicate = ([string]$raw.replicate).Trim()
    }

    $dateText = ""
    if ($headers -contains "date" -and $null -ne $raw.date) {
        $dateText = ([string]$raw.date).Trim()
    }

    $stageResult = Get-NormalizedStage ([string]$raw.stage)
    $parameterResult = Get-NormalizedParameter ([string]$raw.parameter)
    $unitRaw = Normalize-Text ([string]$raw.unit)
    $unitBase = Get-NormalizedUnit $unitRaw
    $valueText = ""
    if ($null -ne $raw.value) { $valueText = ([string]$raw.value).Trim() }
    $missingTokens = @("na", "n/a", "null", ".")
    if ($missingTokens -contains $valueText.ToLowerInvariant()) {
        $valueText = ""
    }

    if (-not $stageResult.Mapped) { $issues.Add("unmapped_stage") }
    if (-not $parameterResult.Mapped) { $issues.Add("unmapped_parameter") }
    if ([string]::IsNullOrWhiteSpace($sampleId)) { $issues.Add("missing_sample_id") }
    if ([string]::IsNullOrWhiteSpace($valueText)) { $issues.Add("missing_value") }

    $isCensored = $false
    $valueBase = $null
    $lodBase = $null
    $lodHalfBase = $null

    if (-not [string]::IsNullOrWhiteSpace($valueText)) {
        $lodMatch = [regex]::Match(
            $valueText,
            '^<\s*([+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?)$'
        )
        if ($lodMatch.Success) {
            $isCensored = $true
            $lodParsed = Parse-InvariantDouble $lodMatch.Groups[1].Value
            if ($lodParsed.Ok) {
                $lodBase = (Convert-ToBaseUnit $lodParsed.Value $unitBase).Value
                $lodHalfBase = $lodBase / 2.0
            } else {
                $issues.Add("invalid_lod")
            }
        } else {
            $numeric = Parse-InvariantDouble $valueText
            if ($numeric.Ok) {
                $converted = Convert-ToBaseUnit $numeric.Value $unitBase
                $valueBase = $converted.Value
                $unitBase = $converted.Unit
                if ($numeric.Value -lt 0) {
                    $issues.Add("negative_value")
                }
                if ($parameterResult.Value -eq "pH" -and
                    ($numeric.Value -lt 0 -or $numeric.Value -gt 14)) {
                    $issues.Add("plausibility_pH")
                }
                if ($unitBase -eq "percent" -and
                    ($numeric.Value -lt 0 -or $numeric.Value -gt 100)) {
                    $issues.Add("plausibility_percent")
                }
            } else {
                $issues.Add("non_numeric")
            }
        }
    }

    $dupKey = "$sampleId|$dateText|$($stageResult.Value)|$($parameterResult.Value)|$replicate"
    if (-not $duplicateKeys.Add($dupKey)) {
        $issues.Add("duplicate_row")
    }

    $qcFlag = ""
    if ($headers -contains "qc_flag" -and $null -ne $raw.qc_flag) {
        $qcFlag = ([string]$raw.qc_flag).Trim()
    }
    if ($qcFlag -match "(?i)reject|invalid|failed") {
        $issues.Add("qc_excluded")
    }

    $eligible = -not ($issues -contains "duplicate_row") -and
        -not ($issues -contains "qc_excluded") -and
        -not ($issues -contains "missing_value") -and
        -not ($issues -contains "negative_value") -and
        -not ($issues -contains "non_numeric") -and
        -not ($issues -contains "invalid_lod")

    $site = ""
    if ($headers -contains "site" -and $null -ne $raw.site) { $site = ([string]$raw.site).Trim() }
    $season = ""
    if ($headers -contains "season" -and $null -ne $raw.season) { $season = ([string]$raw.season).Trim() }
    $method = ""
    if ($headers -contains "method" -and $null -ne $raw.method) { $method = ([string]$raw.method).Trim() }
    $notes = ""
    if ($headers -contains "notes" -and $null -ne $raw.notes) { $notes = ([string]$raw.notes).Trim() }

    $cleanRows.Add([pscustomobject]@{
        row_number = $rowNumber
        sample_id = $sampleId
        batch_id = $batchId
        replicate = $replicate
        site = $site
        season = $season
        date = $dateText
        stage_raw = ([string]$raw.stage).Trim()
        stage = $stageResult.Value
        parameter_raw = ([string]$raw.parameter).Trim()
        parameter = $parameterResult.Value
        unit_raw = ([string]$raw.unit).Trim()
        unit = $unitBase
        value_raw = $valueText
        value_base = $valueBase
        lod_base = $lodBase
        lod_half_sensitivity = $lodHalfBase
        is_censored = $isCensored
        qc_flag = $qcFlag
        issue_flags = ($issues -join ";")
        analysis_eligible = $eligible
        method = $method
        notes = $notes
    }) | Out-Null
}

$cleanCsvRows = foreach ($r in $cleanRows) {
    [pscustomobject]@{
        row_number = $r.row_number
        sample_id = $r.sample_id
        batch_id = $r.batch_id
        replicate = $r.replicate
        site = $r.site
        season = $r.season
        date = $r.date
        stage = $r.stage
        parameter = $r.parameter
        unit = $r.unit
        value_raw = $r.value_raw
        value_base = Format-CsvNumber $r.value_base
        lod_base = Format-CsvNumber $r.lod_base
        lod_half_sensitivity = Format-CsvNumber $r.lod_half_sensitivity
        is_censored = $r.is_censored
        qc_flag = $r.qc_flag
        issue_flags = $r.issue_flags
        analysis_eligible = $r.analysis_eligible
        method = $r.method
        notes = $r.notes
    }
}
$cleanPath = Join-Path $OutputDir "clean_long.csv"
$cleanCsvRows | Export-Csv -LiteralPath $cleanPath -NoTypeInformation -Encoding UTF8

$rangeRows = New-List
foreach ($r in $cleanRows) {
    if (-not $r.analysis_eligible) { continue }

    $key = "$($r.stage)|$($r.parameter)"
    $benchmark = $null
    if ($benchmarkMap.ContainsKey($key)) { $benchmark = $benchmarkMap[$key] }

    $status = "无法判定"
    $legalExceedance = $false
    $reason = "no_matching_benchmark"

    if ($null -ne $benchmark) {
        if ($benchmark.unit -ne $r.unit) {
            $reason = "unit_mismatch"
        } elseif ($r.is_censored -and $null -ne $r.lod_base) {
            if ($benchmark.operator -eq "max" -and $r.lod_base -le $benchmark.high) {
                $status = "参考窗口内"
                $reason = "censored_upper_bound_within_max"
            } elseif ($benchmark.operator -eq "between" -and
                $r.lod_base -le $benchmark.low) {
                $status = "低于参考窗口"
                $reason = "censored_upper_bound_below_low"
            } else {
                $reason = "censored_not_determinable"
            }
        } elseif ($null -ne $r.value_base) {
            if ($benchmark.operator -eq "max") {
                if ($r.value_base -gt $benchmark.high) {
                    $status = "高于参考窗口"
                    $legalExceedance = $benchmark.legal
                } else {
                    $status = "参考窗口内"
                }
            } elseif ($benchmark.operator -eq "min") {
                if ($r.value_base -lt $benchmark.low) {
                    $status = "低于参考窗口"
                    $legalExceedance = $benchmark.legal
                } else {
                    $status = "参考窗口内"
                }
            } elseif ($r.value_base -lt $benchmark.low) {
                $status = "低于参考窗口"
                $legalExceedance = $benchmark.legal
            } elseif ($r.value_base -gt $benchmark.high) {
                $status = "高于参考窗口"
                $legalExceedance = $benchmark.legal
            } else {
                $status = "参考窗口内"
            }
            $reason = "numeric_comparison"
        }
    }

    $rangeRows.Add([pscustomobject]@{
        row_number = $r.row_number
        sample_id = $r.sample_id
        batch_id = $r.batch_id
        site = $r.site
        season = $r.season
        date = $r.date
        stage = $r.stage
        parameter = $r.parameter
        unit = $r.unit
        value_raw = $r.value_raw
        value_base = $r.value_base
        is_censored = $r.is_censored
        benchmark_id = if ($benchmark) { $benchmark.id } else { "" }
        benchmark_low = if ($benchmark) { $benchmark.low } else { $null }
        benchmark_high = if ($benchmark) { $benchmark.high } else { $null }
        benchmark_operator = if ($benchmark) { $benchmark.operator } else { "" }
        source_id = if ($benchmark) { $benchmark.source_id } else { "" }
        legal = if ($benchmark) { $benchmark.legal } else { $false }
        range_status = $status
        legal_exceedance = $legalExceedance
        reason = $reason
        note = if ($benchmark) { $benchmark.note } else { "" }
    }) | Out-Null
}

$rangeExport = foreach ($r in $rangeRows) {
    [pscustomobject]@{
        row_number = $r.row_number
        sample_id = $r.sample_id
        batch_id = $r.batch_id
        site = $r.site
        season = $r.season
        date = $r.date
        stage = $r.stage
        parameter = $r.parameter
        unit = $r.unit
        value_raw = $r.value_raw
        value_base = Format-CsvNumber $r.value_base
        is_censored = $r.is_censored
        benchmark_id = $r.benchmark_id
        benchmark_low = Format-CsvNumber $r.benchmark_low
        benchmark_high = Format-CsvNumber $r.benchmark_high
        benchmark_operator = $r.benchmark_operator
        source_id = $r.source_id
        legal = $r.legal
        range_status = $r.range_status
        legal_exceedance = $r.legal_exceedance
        reason = $r.reason
        note = $r.note
    }
}
$rangePath = Join-Path $OutputDir "range_assessment.csv"
$rangeExport | Export-Csv -LiteralPath $rangePath -NoTypeInformation -Encoding UTF8

$anomalyRows = @($rangeRows | Where-Object {
    $_.range_status -eq "低于参考窗口" -or
    $_.range_status -eq "高于参考窗口" -or
    $_.legal_exceedance
})
$anomalyExport = foreach ($r in $anomalyRows) {
    [pscustomobject]@{
        row_number = $r.row_number
        sample_id = $r.sample_id
        batch_id = $r.batch_id
        site = $r.site
        stage = $r.stage
        parameter = $r.parameter
        unit = $r.unit
        value_base = Format-CsvNumber $r.value_base
        benchmark_low = Format-CsvNumber $r.benchmark_low
        benchmark_high = Format-CsvNumber $r.benchmark_high
        benchmark_operator = $r.benchmark_operator
        range_status = $r.range_status
        legal_exceedance = $r.legal_exceedance
        source_id = $r.source_id
        diagnosis_file = "references/diagnosis.md"
        note = $r.note
    }
}
$anomalyPath = Join-Path $OutputDir "anomalies.csv"
if ($anomalyExport.Count -eq 0) {
    @([pscustomobject]@{
        row_number = ""; sample_id = ""; batch_id = ""; site = ""; stage = ""
        parameter = ""; unit = ""; value_base = ""; benchmark_low = ""
        benchmark_high = ""; benchmark_operator = ""; range_status = ""
        legal_exceedance = ""; source_id = ""; diagnosis_file = ""; note = ""
    }) | Export-Csv -LiteralPath $anomalyPath -NoTypeInformation -Encoding UTF8
} else {
    $anomalyExport | Export-Csv -LiteralPath $anomalyPath -NoTypeInformation -Encoding UTF8
}

$eligibleRows = @($cleanRows | Where-Object { $_.analysis_eligible })
$summaryRows = New-List
$grouped = $eligibleRows | Group-Object {
    "$($_.stage)|$($_.parameter)|$($_.unit)"
}
foreach ($group in $grouped) {
    $parts = $group.Name.Split("|")
    $numericValues = @($group.Group | Where-Object {
        (-not $_.is_censored) -and ($null -ne $_.value_base)
    } | ForEach-Object { [double]$_.value_base })
    $stats = Get-Statistics ([double[]]$numericValues)
    $censored = @($group.Group | Where-Object { $_.is_censored }).Count
    $missing = @($group.Group | Where-Object {
        $_.issue_flags -match "missing_value"
    }).Count
    $summaryRows.Add([pscustomobject]@{
        stage = $parts[0]
        parameter = $parts[1]
        unit = $parts[2]
        total_n = @($group.Group).Count
        numeric_n = $stats.N
        censored_n = $censored
        missing_n = $missing
        min = $stats.Min
        q25 = $stats.Q25
        median = $stats.Median
        q75 = $stats.Q75
        p95 = $stats.P95
        max = $stats.Max
        mean = $stats.Mean
        sd = $stats.SD
        cv_percent = $stats.CVPercent
    }) | Out-Null
}

$summaryExport = foreach ($r in $summaryRows) {
    [pscustomobject]@{
        stage = $r.stage
        parameter = $r.parameter
        unit = $r.unit
        total_n = $r.total_n
        numeric_n = $r.numeric_n
        censored_n = $r.censored_n
        missing_n = $r.missing_n
        min = Format-CsvNumber $r.min
        q25 = Format-CsvNumber $r.q25
        median = Format-CsvNumber $r.median
        q75 = Format-CsvNumber $r.q75
        p95 = Format-CsvNumber $r.p95
        max = Format-CsvNumber $r.max
        mean = Format-CsvNumber $r.mean
        sd = Format-CsvNumber $r.sd
        cv_percent = Format-CsvNumber $r.cv_percent
    }
}
$summaryPath = Join-Path $OutputDir "summary_by_stage_parameter.csv"
$summaryExport | Export-Csv -LiteralPath $summaryPath -NoTypeInformation -Encoding UTF8

$stageOrder = @{
    "raw" = 1
    "separation" = 2
    "separation_digestate" = 3
    "anaerobic" = 4
    "treatment" = 5
    "storage_start" = 6
    "storage_150d" = 7
    "treatment_effluent" = 8
    "limit" = 9
}

$batchStageData = @()
foreach ($g in ($eligibleRows | Group-Object {
    "$($_.batch_id)|$($_.parameter)|$($_.unit)|$($_.stage)"
})) {
    $values = @($g.Group | Where-Object {
        (-not $_.is_censored) -and ($null -ne $_.value_base)
    })
    if ($values.Count -eq 0) { continue }
    $vals = @($values | ForEach-Object { [double]$_.value_base })
    $meanValue = ($vals | Measure-Object -Average).Average
    $first = $g.Group[0]
    $batchStageData += [pscustomobject]@{
        batch_id = $first.batch_id
        parameter = $first.parameter
        unit = $first.unit
        stage = $first.stage
        mean_value = $meanValue
    }
}

$changeRows = New-List
foreach ($g in ($batchStageData | Group-Object {
    "$($_.batch_id)|$($_.parameter)|$($_.unit)"
})) {
    $ordered = @($g.Group | Sort-Object @{ Expression = {
        if ($stageOrder.ContainsKey($_.stage)) { $stageOrder[$_.stage] } else { 99 }
    }}, stage)
    for ($i = 0; $i -lt $ordered.Count - 1; $i++) {
        $from = $ordered[$i]
        $to = $ordered[$i + 1]
        if ($from.stage -eq $to.stage) { continue }
        $absolute = $to.mean_value - $from.mean_value
        $relative = $null
        $logRatio = $null
        if ($from.mean_value -ne 0) {
            $relative = $absolute / $from.mean_value * 100.0
        }
        if ($from.mean_value -gt 0 -and $to.mean_value -gt 0) {
            $logRatio = [Math]::Log($to.mean_value / $from.mean_value)
        }
        $changeRows.Add([pscustomobject]@{
            batch_id = $from.batch_id
            parameter = $from.parameter
            unit = $from.unit
            from_stage = $from.stage
            to_stage = $to.stage
            from_value = $from.mean_value
            to_value = $to.mean_value
            absolute_change = $absolute
            relative_change_percent = $relative
            log_ratio = $logRatio
        }) | Out-Null
    }
}

$changeExport = foreach ($r in $changeRows) {
    [pscustomobject]@{
        batch_id = $r.batch_id
        parameter = $r.parameter
        unit = $r.unit
        from_stage = $r.from_stage
        to_stage = $r.to_stage
        from_value = Format-CsvNumber $r.from_value
        to_value = Format-CsvNumber $r.to_value
        absolute_change = Format-CsvNumber $r.absolute_change
        relative_change_percent = Format-CsvNumber $r.relative_change_percent
        log_ratio = Format-CsvNumber $r.log_ratio
    }
}
$changePath = Join-Path $OutputDir "paired_stage_changes.csv"
if ($changeExport.Count -eq 0) {
    @([pscustomobject]@{
        batch_id = ""; parameter = ""; unit = ""; from_stage = ""; to_stage = ""
        from_value = ""; to_value = ""; absolute_change = ""
        relative_change_percent = ""; log_ratio = ""
    }) | Export-Csv -LiteralPath $changePath -NoTypeInformation -Encoding UTF8
} else {
    $changeExport | Export-Csv -LiteralPath $changePath -NoTypeInformation -Encoding UTF8
}

$qualityRows = @(
    [pscustomobject]@{ metric = "input_rows"; count = $rawRows.Count }
    [pscustomobject]@{ metric = "eligible_rows"; count = $eligibleRows.Count }
    [pscustomobject]@{ metric = "excluded_rows"; count = ($rawRows.Count - $eligibleRows.Count) }
    [pscustomobject]@{ metric = "missing_value"; count = @($cleanRows | Where-Object { $_.issue_flags -match "missing_value" }).Count }
    [pscustomobject]@{ metric = "non_numeric"; count = @($cleanRows | Where-Object { $_.issue_flags -match "non_numeric" }).Count }
    [pscustomobject]@{ metric = "censored"; count = @($cleanRows | Where-Object { $_.is_censored -and $_.analysis_eligible }).Count }
    [pscustomobject]@{ metric = "duplicate_row"; count = @($cleanRows | Where-Object { $_.issue_flags -match "duplicate_row" }).Count }
    [pscustomobject]@{ metric = "unmapped_stage"; count = @($cleanRows | Where-Object { $_.issue_flags -match "unmapped_stage" }).Count }
    [pscustomobject]@{ metric = "unmapped_parameter"; count = @($cleanRows | Where-Object { $_.issue_flags -match "unmapped_parameter" }).Count }
    [pscustomobject]@{ metric = "unbenchmarked"; count = @($rangeRows | Where-Object { $_.range_status -eq "无法判定" }).Count }
    [pscustomobject]@{ metric = "below_reference"; count = @($rangeRows | Where-Object { $_.range_status -eq "低于参考窗口" }).Count }
    [pscustomobject]@{ metric = "within_reference"; count = @($rangeRows | Where-Object { $_.range_status -eq "参考窗口内" }).Count }
    [pscustomobject]@{ metric = "above_reference"; count = @($rangeRows | Where-Object { $_.range_status -eq "高于参考窗口" }).Count }
    [pscustomobject]@{ metric = "legal_exceedance"; count = @($rangeRows | Where-Object { $_.legal_exceedance }).Count }
)
$qualityPath = Join-Path $OutputDir "data_quality.csv"
$qualityRows | Export-Csv -LiteralPath $qualityPath -NoTypeInformation -Encoding UTF8

$statusByGroup = New-List
foreach ($g in ($rangeRows | Group-Object { "$($_.stage)|$($_.parameter)|$($_.unit)" })) {
    $parts = $g.Name.Split("|")
    $statusByGroup.Add([pscustomobject]@{
        stage = $parts[0]
        parameter = $parts[1]
        unit = $parts[2]
        assessed_n = @($g.Group).Count
        below_n = @($g.Group | Where-Object { $_.range_status -eq "低于参考窗口" }).Count
        within_n = @($g.Group | Where-Object { $_.range_status -eq "参考窗口内" }).Count
        above_n = @($g.Group | Where-Object { $_.range_status -eq "高于参考窗口" }).Count
        undetermined_n = @($g.Group | Where-Object { $_.range_status -eq "无法判定" }).Count
        legal_exceedance_n = @($g.Group | Where-Object { $_.legal_exceedance }).Count
    }) | Out-Null
}
$statusPath = Join-Path $OutputDir "range_status_summary.csv"
$statusByGroup | Export-Csv -LiteralPath $statusPath -NoTypeInformation -Encoding UTF8

$inputHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $InputCsv).Hash
$benchmarkHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $BenchmarkCsv).Hash
$scriptHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $PSCommandPath).Hash

$html = New-Object System.Text.StringBuilder
[void]$html.AppendLine('<!doctype html><html lang="zh-CN"><head><meta charset="utf-8">')
[void]$html.AppendLine('<meta name="viewport" content="width=device-width,initial-scale=1">')
[void]$html.AppendLine('<title>Piggery Slurry Analysis Report</title><style>')
[void]$html.AppendLine('body{margin:0;background:#f4f7f2;color:#18231d;font-family:"Microsoft YaHei",system-ui,sans-serif;line-height:1.6}.page{max-width:1320px;margin:24px auto;padding:0 18px}.hero{padding:34px;border-radius:22px;background:linear-gradient(130deg,#0c3424,#246649);color:white}.hero h1{margin:0 0 8px;font-size:2.3rem}.hero p{margin:0;color:#d6e9dc}.grid{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:12px;margin:18px 0}.card,.section{background:#fff;border:1px solid #cfdbd3;border-radius:16px;box-shadow:0 8px 24px rgba(25,60,39,.05)}.card{padding:16px}.num{font-size:1.45rem;font-weight:700;color:#1f6b4f}.label{color:#5b6c61;font-size:.82rem}.section{margin:18px 0;padding:22px}.section h2{margin:0 0 12px}.table-wrap{overflow:auto}table{width:100%;border-collapse:collapse;font-size:.86rem}th,td{padding:8px 10px;border-bottom:1px solid #d8e2db;text-align:left;vertical-align:top}th{background:#f0f5f1;position:sticky;top:0}.bar-row{display:grid;grid-template-columns:190px 1fr 150px;gap:10px;align-items:center;margin:7px 0;font-size:.84rem}.track{height:14px;border-radius:999px;background:#e5eee8;overflow:hidden}.bar{height:100%;background:#2b795b;border-radius:999px}.note{padding:12px 14px;border-radius:12px;background:#f6ead2;color:#583c0e}.muted{color:#65746a}.footer{color:#65746a;font-size:.82rem;margin:22px 0}@media(max-width:760px){.grid{grid-template-columns:1fr 1fr}.bar-row{grid-template-columns:1fr}.track{min-height:14px}}@media print{body{background:white}.section,.card{box-shadow:none;break-inside:avoid}}')
[void]$html.AppendLine('</style></head><body><div class="page">')
[void]$html.AppendLine('<header class="hero"><h1>养猪废水沼液还田分析报告</h1><p>自动完成数据质量审计、分组描述统计、阶段范围比对、异常筛查与批次配对变化。</p></header>')

[void]$html.AppendLine('<div class="grid">')
[void]$html.AppendLine("<div class='card'><div class='label'>输入记录</div><div class='num'>$($rawRows.Count)</div></div>")
[void]$html.AppendLine("<div class='card'><div class='label'>有效记录</div><div class='num'>$($eligibleRows.Count)</div></div>")
[void]$html.AppendLine("<div class='card'><div class='label'>阶段 × 指标组</div><div class='num'>$($summaryRows.Count)</div></div>")
[void]$html.AppendLine("<div class='card'><div class='label'>法定超限记录</div><div class='num'>$(@($rangeRows | Where-Object { $_.legal_exceedance }).Count)</div></div>")
[void]$html.AppendLine('</div>')

[void]$html.AppendLine('<section class="section"><h2>1. 数据质量审计</h2><div class="table-wrap"><table><thead><tr><th>检查项</th><th>数量</th></tr></thead><tbody>')
foreach ($q in $qualityRows) {
    [void]$html.AppendLine("<tr><td>$(HtmlEncode $q.metric)</td><td>$($q.count)</td></tr>")
}
[void]$html.AppendLine('</tbody></table></div>')
[void]$html.AppendLine('<p class="note">自动流程只执行规则筛查。统计离群值不等于错误；非检出默认不参与连续数值统计，LOD/2 仅保存在敏感性列中。</p></section>')

[void]$html.AppendLine('<section class="section"><h2>2. 阶段中位数对比</h2><p class="muted">同一指标内使用 log10(1+x) 相对条形便于跨数量级查看；只能在同一指标内部比较条形，具体数值以右侧标签为准。</p>')
$plotGroups = @($summaryRows | Where-Object { $null -ne $_.median -and $_.median -gt 0 } |
    Group-Object parameter | Sort-Object Name)
foreach ($pg in $plotGroups) {
    $maxMedian = ($pg.Group | Measure-Object -Property median -Maximum).Maximum
    if ($null -eq $maxMedian -or $maxMedian -le 0) { continue }
    [void]$html.AppendLine("<h3>$(HtmlEncode $pg.Name)</h3>")
    foreach ($row in ($pg.Group | Sort-Object stage)) {
        $scaled = [Math]::Log10(1.0 + [double]$row.median) /
            [Math]::Log10(1.0 + [double]$maxMedian) * 100.0
        if ($scaled -lt 1) { $scaled = 1 }
        $valueLabel = "$(HtmlEncode $row.stage) | n=$($row.numeric_n) | median=$(Format-CsvNumber $row.median) $($row.unit)"
        [void]$html.AppendLine("<div class='bar-row'><span>$(HtmlEncode $row.stage)</span><div class='track'><div class='bar' style='width:$([Math]::Round($scaled,1))%'></div></div><span>$((Format-CsvNumber $row.median)) $(HtmlEncode $row.unit) (n=$($row.numeric_n))</span></div>")
    }
}
[void]$html.AppendLine('</section>')

[void]$html.AppendLine('<section class="section"><h2>3. 分组描述统计</h2><div class="table-wrap"><table><thead><tr><th>阶段</th><th>指标</th><th>单位</th><th>n</th><th>非检出</th><th>Min</th><th>Q25</th><th>Median</th><th>Q75</th><th>P95</th><th>Max</th><th>CV%</th></tr></thead><tbody>')
foreach ($r in ($summaryRows | Sort-Object stage, parameter)) {
    [void]$html.AppendLine("<tr><td>$(HtmlEncode $r.stage)</td><td>$(HtmlEncode $r.parameter)</td><td>$(HtmlEncode $r.unit)</td><td>$($r.numeric_n)</td><td>$($r.censored_n)</td><td>$(Format-CsvNumber $r.min)</td><td>$(Format-CsvNumber $r.q25)</td><td>$(Format-CsvNumber $r.median)</td><td>$(Format-CsvNumber $r.q75)</td><td>$(Format-CsvNumber $r.p95)</td><td>$(Format-CsvNumber $r.max)</td><td>$(Format-CsvNumber $r.cv_percent)</td></tr>")
}
[void]$html.AppendLine('</tbody></table></div></section>')

[void]$html.AppendLine('<section class="section"><h2>4. 异常与限值筛查</h2><div class="table-wrap"><table><thead><tr><th>样品</th><th>阶段</th><th>指标</th><th>归一化值</th><th>单位</th><th>基准</th><th>状态</th><th>法定超限</th><th>来源</th></tr></thead><tbody>')
$displayAnomalies = @($anomalyRows | Select-Object -First 250)
foreach ($r in $displayAnomalies) {
    $rangeLabel = ""
    if ($r.benchmark_operator -eq "max") {
        $rangeLabel = "<= $(Format-CsvNumber $r.benchmark_high)"
    } elseif ($r.benchmark_operator -eq "min") {
        $rangeLabel = ">= $(Format-CsvNumber $r.benchmark_low)"
    } else {
        $rangeLabel = "$(Format-CsvNumber $r.benchmark_low) - $(Format-CsvNumber $r.benchmark_high)"
    }
    [void]$html.AppendLine("<tr><td>$(HtmlEncode $r.sample_id)</td><td>$(HtmlEncode $r.stage)</td><td>$(HtmlEncode $r.parameter)</td><td>$(Format-CsvNumber $r.value_base)</td><td>$(HtmlEncode $r.unit)</td><td>$rangeLabel</td><td>$(HtmlEncode $r.range_status)</td><td>$($r.legal_exceedance)</td><td>$(HtmlEncode $r.source_id)</td></tr>")
}
[void]$html.AppendLine('</tbody></table></div>')
if ($anomalyRows.Count -gt 250) {
    [void]$html.AppendLine('<p class="muted">HTML 仅显示前 250 条；完整结果见 anomalies.csv。</p>')
}
[void]$html.AppendLine('</section>')

[void]$html.AppendLine('<section class="section"><h2>5. 批次配对阶段变化</h2><div class="table-wrap"><table><thead><tr><th>批次</th><th>指标</th><th>从</th><th>到</th><th>起始值</th><th>结束值</th><th>绝对变化</th><th>相对变化%</th><th>单位</th></tr></thead><tbody>')
$displayChanges = @($changeRows | Sort-Object parameter, batch_id | Select-Object -First 250)
foreach ($r in $displayChanges) {
    [void]$html.AppendLine("<tr><td>$(HtmlEncode $r.batch_id)</td><td>$(HtmlEncode $r.parameter)</td><td>$(HtmlEncode $r.from_stage)</td><td>$(HtmlEncode $r.to_stage)</td><td>$(Format-CsvNumber $r.from_value)</td><td>$(Format-CsvNumber $r.to_value)</td><td>$(Format-CsvNumber $r.absolute_change)</td><td>$(Format-CsvNumber $r.relative_change_percent)</td><td>$(HtmlEncode $r.unit)</td></tr>")
}
[void]$html.AppendLine('</tbody></table></div><p class="muted">相对变化仅在 batch_id/sample_id 与指标可配对时计算；没有流量时，浓度变化不能直接等同于总量削减。</p></section>')

[void]$html.AppendLine('<section class="section"><h2>6. 结论边界</h2><p>本自动报告只给出描述性统计、规则筛查和可配对浓度变化，不自动给出统计学显著性、因果关系或法定合规总评。研究者应在项目分析环境中完成假设检查、统计检验、效应量、置信区间和敏感性分析后再形成研究结论。</p></section>')
[void]$html.AppendLine("<footer class='footer'>分析单元口径、清洗规则、方法限制和来源见技能 references；输入文件 SHA-256：$(HtmlEncode $inputHash)</footer>")
[void]$html.AppendLine('</div></body></html>')
$htmlPath = Join-Path $OutputDir "report.html"
[System.IO.File]::WriteAllText($htmlPath, $html.ToString(), (New-Object System.Text.UTF8Encoding($true)))

$evidence = New-Object System.Text.StringBuilder
[void]$evidence.AppendLine("# Automated evidence ledger")
[void]$evidence.AppendLine("")
[void]$evidence.AppendLine("- Input rows: $($rawRows.Count)")
[void]$evidence.AppendLine("- Eligible rows: $($eligibleRows.Count)")
[void]$evidence.AppendLine("- Stage x parameter groups: $($summaryRows.Count)")
[void]$evidence.AppendLine("- Below reference window: $(@($rangeRows | Where-Object { $_.range_status -eq '低于参考窗口' }).Count)")
[void]$evidence.AppendLine("- Within reference window: $(@($rangeRows | Where-Object { $_.range_status -eq '参考窗口内' }).Count)")
[void]$evidence.AppendLine("- Above reference window: $(@($rangeRows | Where-Object { $_.range_status -eq '高于参考窗口' }).Count)")
[void]$evidence.AppendLine("- Legal exceedances: $(@($rangeRows | Where-Object { $_.legal_exceedance }).Count)")
[void]$evidence.AppendLine("- Censored eligible rows: $(@($cleanRows | Where-Object { $_.is_censored -and $_.analysis_eligible }).Count)")
[void]$evidence.AppendLine("- Paired stage transitions: $($changeRows.Count)")
[void]$evidence.AppendLine("")
[void]$evidence.AppendLine("## Interpretation gate")
[void]$evidence.AppendLine("")
[void]$evidence.AppendLine("These outputs are descriptive. They do not establish statistical significance, causality, or overall legal compliance.")
[void]$evidence.AppendLine("Before writing research conclusions, inspect assumptions, choose and run the methods in references/preprocessing_eda_methods.md, report effect sizes and confidence intervals, and complete sensitivity analyses.")
[void]$evidence.AppendLine("")
[void]$evidence.AppendLine("## Source files")
[void]$evidence.AppendLine("")
[void]$evidence.AppendLine("- clean_long.csv")
[void]$evidence.AppendLine("- data_quality.csv")
[void]$evidence.AppendLine("- summary_by_stage_parameter.csv")
[void]$evidence.AppendLine("- range_assessment.csv")
[void]$evidence.AppendLine("- range_status_summary.csv")
[void]$evidence.AppendLine("- anomalies.csv")
[void]$evidence.AppendLine("- paired_stage_changes.csv")
[void]$evidence.AppendLine("- report.html")
$evidencePath = Join-Path $OutputDir "evidence_ledger.md"
[System.IO.File]::WriteAllText($evidencePath, $evidence.ToString(), (New-Object System.Text.UTF8Encoding($true)))

$manifest = [pscustomobject]@{
    generated_at = [DateTimeOffset]::Now.ToString("o")
    powershell_version = $PSVersionTable.PSVersion.ToString()
    input_csv = (Resolve-Path -LiteralPath $InputCsv).Path
    input_sha256 = $inputHash
    benchmark_csv = (Resolve-Path -LiteralPath $BenchmarkCsv).Path
    benchmark_sha256 = $benchmarkHash
    script_sha256 = $scriptHash
    outputs = @(
        "clean_long.csv", "data_quality.csv", "summary_by_stage_parameter.csv",
        "range_assessment.csv", "range_status_summary.csv", "anomalies.csv",
        "paired_stage_changes.csv", "report.html", "evidence_ledger.md"
    )
    counts = [pscustomobject]@{
        input_rows = $rawRows.Count
        eligible_rows = $eligibleRows.Count
        summary_groups = $summaryRows.Count
        anomaly_rows = $anomalyRows.Count
        legal_exceedances = @($rangeRows | Where-Object { $_.legal_exceedance }).Count
        paired_transitions = $changeRows.Count
    }
}
$manifestPath = Join-Path $OutputDir "manifest.json"
[System.IO.File]::WriteAllText(
    $manifestPath,
    ($manifest | ConvertTo-Json -Depth 6),
    (New-Object System.Text.UTF8Encoding($true))
)

Write-Output "Analysis complete: $OutputDir"
Write-Output "Report: $htmlPath"
