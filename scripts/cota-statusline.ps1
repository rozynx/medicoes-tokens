# cota-statusline.ps1 - status line do Claude Code que tambem registra a cota semanal.
# Sem acento de proposito (ver comum.ps1).
#
# O Claude Code roda este script a cada resposta e manda um JSON na entrada. Para
# assinantes (pro/max), o JSON traz rate_limits.seven_day.used_percentage (cota semanal
# usada, 0-100) e resets_at (quando a semana zera, epoch). Traz tambem
# cost.total_cost_usd: custo da sessao a preco de lista (zera no /clear).
#
# Quando o % da semana muda, grava uma linha em medicoes\_cota\cota-<PC>.csv.
# O resumo-cota.ps1 usa isso para calcular "US$ por 1% da cota" por semana: se cair de
# uma semana para outra, a mesma cota passou a render menos (issue #103376).
#
# Nunca pode quebrar a tela: qualquer erro vira linha curta, e sempre sai com 0.

$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture

try {
  $j = [Console]::In.ReadToEnd() | ConvertFrom-Json
} catch {
  Write-Output ''
  exit 0
}

$sem   = $j.rate_limits.seven_day
$cinco = $j.rate_limits.five_hour
$custo = 0.0
if ($null -ne $j.cost.total_cost_usd) { $custo = [double]$j.cost.total_cost_usd }

# --- Registro (so quando o % da semana muda) ---
if ($sem -and $null -ne $sem.used_percentage -and $j.session_id) {
  try {
    $pasta = Join-Path (Split-Path -Parent $PSScriptRoot) 'medicoes\_cota'
    if (-not (Test-Path -LiteralPath $pasta)) { New-Item -ItemType Directory -Force -Path $pasta | Out-Null }
    $arq = Join-Path $pasta ("cota-" + $env:COMPUTERNAME + ".csv")
    $pct = ([double]$sem.used_percentage).ToString($inv)
    $grava = $true
    if (Test-Path -LiteralPath $arq) {
      $c = (Get-Content -LiteralPath $arq -Tail 1) -split ','
      if ($c.Count -ge 5 -and $c[1] -eq $j.session_id -and $c[2] -eq "$($sem.resets_at)" -and $c[3] -eq $pct) { $grava = $false }
    } else {
      Set-Content -LiteralPath $arq -Value 'quando_utc,sessao,reset_semana,pct_semana,custo_sessao_usd' -Encoding ASCII
    }
    if ($grava) {
      $linha = '{0},{1},{2},{3},{4}' -f (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'), `
        $j.session_id, $sem.resets_at, $pct, $custo.ToString('0.0000', $inv)
      Add-Content -LiteralPath $arq -Value $linha -Encoding ASCII
    }
  } catch { }   # registro falhou (ex.: duas sessoes gravando juntas): perde uma linha, nao a tela
}

# --- O que aparece na tela ---
$partes = @()
if ($sem -and $null -ne $sem.used_percentage) {
  $txt = 'semana {0:N0}%' -f [double]$sem.used_percentage
  try {
    $r = [DateTimeOffset]::FromUnixTimeSeconds([long]$sem.resets_at).ToLocalTime()
    $dias = @('dom','seg','ter','qua','qui','sex','sab')
    $txt += ' (zera {0} {1:HH}h)' -f $dias[[int]$r.DayOfWeek], $r
  } catch { }
  $partes += $txt
}
if ($cinco -and $null -ne $cinco.used_percentage) { $partes += ('5h {0:N0}%' -f [double]$cinco.used_percentage) }
$partes += ('sessao US$ {0:N2}' -f $custo)
Write-Output ($partes -join ' | ')
exit 0
