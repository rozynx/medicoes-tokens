param(
  [int]$folgaMin = 30
)
# resumo-cota.ps1 - "US$ por 1% da cota semanal", uma linha por semana, a partir do que
# o cota-statusline.ps1 gravou em medicoes\_cota\cota-*.csv.
# Sem acento de proposito (ver comum.ps1).
#
# Como conta, por arquivo (um por PC) e por semana da cota (reset_semana):
#   - US$: soma do quanto cada sessao cresceu entre duas linhas dela com no maximo
#     $folgaMin minutos de distancia.
#   - %:   soma do quanto o % da semana subiu entre duas linhas seguidas do arquivo
#     (qualquer sessao), tambem com no maximo $folgaMin minutos de distancia.
# A folga deixa de fora o % que subiu enquanto este PC estava parado (o outro PC, ou o
# claude.ai sozinho). O claude.ai usado AO MESMO TEMPO que o Claude Code ainda entra no
# %, e puxa o US$ por 1% para baixo: comparar semanas, nao ler o numero isolado.
# US$ = preco de lista do proprio Claude Code (cost.total_cost_usd): regua fixa, nao cobranca.

$inv = [Globalization.CultureInfo]::InvariantCulture
$pasta = Join-Path (Split-Path -Parent $PSScriptRoot) 'medicoes\_cota'
$arquivos = @(Get-ChildItem -LiteralPath $pasta -Filter 'cota-*.csv' -File -ErrorAction SilentlyContinue)
if ($arquivos.Count -eq 0) { "Nenhum registro em $pasta. A status line ainda nao gravou nada."; return }

"PC              semana (zera)       % visto     % ativo  US$ ativo  US$ por 1%  linhas"
foreach ($f in $arquivos | Sort-Object Name) {
  $pc = $f.BaseName -replace '^cota-', ''
  $linhas = @(Import-Csv -LiteralPath $f.FullName | ForEach-Object {
    [pscustomobject]@{
      t      = [datetime]::Parse($_.quando_utc, $inv, [Globalization.DateTimeStyles]::AdjustToUniversal)
      sessao = $_.sessao
      reset  = [long]$_.reset_semana
      pct    = [double]::Parse($_.pct_semana, $inv)
      custo  = [double]::Parse($_.custo_sessao_usd, $inv)
    }
  } | Sort-Object t)

  foreach ($g in $linhas | Group-Object reset | Sort-Object { [long]$_.Name }) {
    $rows = @($g.Group | Sort-Object t)
    $pctAtivo = 0.0
    for ($i = 1; $i -lt $rows.Count; $i++) {
      $dp = $rows[$i].pct - $rows[$i-1].pct
      if ($dp -gt 0 -and ($rows[$i].t - $rows[$i-1].t).TotalMinutes -le $folgaMin) { $pctAtivo += $dp }
    }
    $usd = 0.0
    foreach ($s in $rows | Group-Object sessao) {
      $sr = @($s.Group | Sort-Object t)
      for ($i = 1; $i -lt $sr.Count; $i++) {
        $dc = $sr[$i].custo - $sr[$i-1].custo
        if ($dc -gt 0 -and ($sr[$i].t - $sr[$i-1].t).TotalMinutes -le $folgaMin) { $usd += $dc }
      }
    }
    $zera = [DateTimeOffset]::FromUnixTimeSeconds([long]$g.Name).ToLocalTime()
    $min = ($rows | Measure-Object pct -Minimum).Minimum
    $max = ($rows | Measure-Object pct -Maximum).Maximum
    $porPct = if ($pctAtivo -gt 0) { '{0,10:N2}' -f ($usd / $pctAtivo) } else { '         -' }
    "{0,-15} {1:dd/MM HH}h          {2,4:N0}-{3,3:N0}%  {4,8:N1}  {5,9:N2}  {6}  {7,6}" -f `
      $pc, $zera, $min, $max, $pctAtivo, $usd, $porPct, $rows.Count
  }
}
