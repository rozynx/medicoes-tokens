param(
  [string]$desde = (Get-Date).AddDays(-7).ToString("yyyy-MM-dd"),
  [string]$projeto = ""
)
# resumo-tokens.ps1 - uma linha por sessao, e o total por projeto, a partir da ultima
# medicao de cada pasta em medicoes\. Nao mede: rode medir-tokens.ps1 antes.
# Sem acento de proposito (ver comum.ps1).

. (Join-Path $PSScriptRoot 'comum.ps1')

$s = @(Get-SessoesDeTodos $projeto | Where-Object {
  [datetime]$_.firstActivity -ge [datetime]"$($desde)T00:00:00Z"
} | Sort-Object { [datetime]$_.firstActivity })

if ($s.Count -eq 0) {
  if (-not (Get-ChildItem -LiteralPath $PastaMedicoes -Recurse -Filter 'session-*.json' -ErrorAction SilentlyContinue)) {
    "Nenhuma medicao em $PastaMedicoes. Rode medir-tokens.ps1 antes."
  } else {
    "Nenhuma sessao desde $desde" + $(if ($projeto) { " no projeto '$projeto'" } else { "" }) + "."
  }
  return
}

foreach ($x in $s) {
  $ini = [datetime]$x.firstActivity; $fim = [datetime]$x.lastActivity
  $r = if ($x.outputTokens -gt 0) { $x.cacheReadTokens / $x.outputTokens } else { 0 }
  $alerta = if ($r -gt 120) { "  <-- ALTO" } else { "" }
  "{0} {1:dd/MM HH:mm} {2,4:N0}min {3,-16} US$ {4,5:N2}  leitura {5,4:N1}M  saida {6,3:N0}k  r {7,4:N0}  {8}{9}" -f `
    $x.sessionId.Substring(0,8), $ini, ($fim-$ini).TotalMinutes, $x.modelsUsed[0], `
    $x.totalCost, ($x.cacheReadTokens/1e6), ($x.outputTokens/1e3), $r, (Get-NomeProjeto $x.projectPath), $alerta
}
""
"POR PROJETO:"
$s | Group-Object pasta | Sort-Object Name | ForEach-Object {
  "  {0,-22} {1,3} sessoes  US$ {2,7:N2}" -f $_.Name, $_.Count, ($_.Group | Measure-Object totalCost -Sum).Sum
}
"TOTAL: {0} sessoes, US$ {1:N2}, media US$ {2:N2}" -f $s.Count, ($s | Measure-Object totalCost -Sum).Sum, ($s | Measure-Object totalCost -Average).Average
