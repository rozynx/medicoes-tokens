# medir-tokens.ps1 - tira uma foto do uso de token (ccusage) e guarda por projeto em
# medicoes\<projeto>\. Rode a mao, ou chame de um hook ou skill seu (ver README).
# Sem acento de proposito (ver comum.ps1).

# --- Teste opcional: avisa quando um projeto juntar sessoes suficientes de um modelo ---
# Deixe $projeto vazio para so medir, sem aviso.
$projeto    = ""                 # nome da pasta em medicoes\ (ex.: "meu-app")
$modelo     = "claude-opus-5-5"
$desde      = [datetime]"2026-01-01T00:00:00Z"
$meta       = 10                 # quantas sessoes ate avisar
$referencia = ""                 # texto livre de comparacao (ex.: "US$ 1,40 a 2,05")

. (Join-Path $PSScriptRoot 'comum.ps1')

$carimbo = (Get-Date -Format "yyyy-MM-dd-HHmmss") + "-$PID"
# Saida do ccusage chega como UTF-8; sem isto a PS 5.1 decodifica como OEM.
[Console]::OutputEncoding = New-Object Text.UTF8Encoding($false)

try {
  $sessoes = (ccusage claude session --json | Out-String | ConvertFrom-Json).sessions
  $dias    = (ccusage claude daily --json --instances | Out-String | ConvertFrom-Json).projects

  # daily --instances vem como { "<projectPath>": [dias...] }; cada dia ja traz .project
  $diasPorPasta = @{}
  if ($dias) {
    foreach ($prop in $dias.PSObject.Properties) {
      $pasta = Get-PastaProjeto $prop.Name
      $diasPorPasta[$pasta] = @($diasPorPasta[$pasta]) + @($prop.Value) | Where-Object { $_ }
    }
  }
  $sessoesPorPasta = @{}
  foreach ($g in @($sessoes) | Where-Object { $_ } | Group-Object { Get-PastaProjeto $_.projectPath }) {
    $sessoesPorPasta[$g.Name] = @($g.Group)
  }

  $doTeste = @()
  foreach ($pasta in @($sessoesPorPasta.Keys) + @($diasPorPasta.Keys) | Sort-Object -Unique) {
    $acumuladas = Save-Projeto $pasta $carimbo @($sessoesPorPasta[$pasta]) @($diasPorPasta[$pasta])
    if ($projeto -and $pasta -eq $projeto) { $doTeste = $acumuladas }
  }

  $alvo = @($doTeste | Where-Object {
    $_.modelsUsed -contains $modelo -and [datetime]$_.firstActivity -ge $desde
  })
  if ($projeto -and $alvo.Count -ge $meta) {
    $media = ($alvo | Measure-Object totalCost -Average).Average
    $ref = if ($referencia) { " (referencia $referencia por sessao)" } else { "" }
    Write-Output ("Medicao de tokens: {0} sessoes {1} desde {2:dd/MM}. Media US$ {3:N2} por sessao{4}. Hora de analisar." -f $alvo.Count, $modelo, $desde, $media, $ref)
  }
} catch {
  Write-Output "Medicao de tokens: falha ao medir ($($_.Exception.Message))."
}
# Medicao e registro, nao verificacao: sai sempre com 0, para nunca travar quem a chamou.
exit 0
