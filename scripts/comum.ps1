# comum.ps1 - pecas usadas por medir-tokens.ps1 e resumo-tokens.ps1 (dot-source).
#
# Sem acento de proposito: a Windows PowerShell 5.1 le .ps1 sem BOM como ANSI.
#
# MODELO DOS DADOS
#   medicoes\<projeto>\session-<carimbo>.json   sessoes daquele projeto
#   medicoes\<projeto>\daily-<carimbo>.json     uso por dia daquele projeto
#   medicoes\_outros\                           sessoes abertas fora da pasta dos projetos
#
# Cada snapshot novo de um projeto e CUMULATIVO: junta o snapshot anterior do projeto com
# o que o ccusage ve agora. Motivo: o Claude Code apaga o historico de sessao depois de
# ~30 dias (cleanupPeriodDays), e o ccusage deixa de enxergar. Sem acumular, o resumo
# perderia as sessoes antigas em silencio. Com isso, o ULTIMO arquivo de cada pasta e
# sempre completo, e o resumo le um arquivo por projeto.
#
# Snapshot igual ao anterior nao e gravado: projeto parado nao gera arquivo novo.

Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

# PS 5.1: sem isto, ConvertTo-Json de array as vezes vira {"value":[...],"Count":n}.
Remove-TypeData System.Array -ErrorAction SilentlyContinue

$RaizRepo      = Split-Path -Parent $PSScriptRoot
$PastaMedicoes = Join-Path $RaizRepo 'medicoes'

# Pasta-mae dos seus projetos: o NOME da pasta onde ficam os repositorios (ex.: com os
# projetos em C:\projetos\app1 e C:\projetos\app2, o nome e "projetos"). Mais de uma
# (outro PC, outra epoca): separe por virgula. Vem da variavel MEDICOES_PASTAS_PROJETOS;
# sem ela, vale a pasta onde este repositorio foi clonado.
# O ccusage grava o caminho do projeto trocando \ e : por - (C:\projetos\app1 vira
# C--projetos-app1); por isso o padrao procura "<pasta-mae>-<projeto>" no fim.
$nomesPastas = if ($env:MEDICOES_PASTAS_PROJETOS) { $env:MEDICOES_PASTAS_PROJETOS -split ',' }
               else { @(Split-Path -Leaf (Split-Path -Parent $RaizRepo)) }
$nomesPastas = @($nomesPastas | ForEach-Object { $_.Trim() } | Where-Object { $_ } |
  ForEach-Object { [regex]::Escape(($_ -replace '[\\/: ]', '-')) })
$PadraoRaizProjetos = '(?i)(?:' + ($nomesPastas -join '|') + ')-(.+)$'

function Get-NomeProjeto([string]$projectPath) {
  # Nome curto para exibir. Fora da pasta dos projetos: tira o perfil do Windows do caminho.
  if ($projectPath -match $PadraoRaizProjetos) { return $Matches[1] }
  return ($projectPath -replace '(?i)^[a-z]--Users-[^-]+-?', '')
}

function Get-PastaProjeto([string]$projectPath) {
  # Pasta de medicao do projeto. Arvore secundaria do git com sufixo de uma letra
  # (app1-b, app1-c, ao lado de app1) entra na pasta do projeto: e o mesmo repositorio.
  if ($projectPath -notmatch $PadraoRaizProjetos) { return '_outros' }
  $nome = $Matches[1]
  if ($nome -match '^(.+)-[a-z]$') { $nome = $Matches[1] }
  return $nome
}

function Read-Json([string]$caminho) {
  return ([IO.File]::ReadAllText($caminho) | ConvertFrom-Json)
}

function Get-UltimoSnapshot([string]$pasta, [string]$tipo) {
  # Ordena pelo nome (o carimbo), nao pela data do arquivo: copia entre PCs muda a data.
  if (-not (Test-Path -LiteralPath $pasta)) { return $null }
  return Get-ChildItem -LiteralPath $pasta -Filter "$tipo-*.json" -File |
    Sort-Object Name | Select-Object -Last 1
}

function Merge-Registros($antigos, $novos, [scriptblock]$chave) {
  # Junta por chave. Vale o registro com MAIS tokens: enquanto a sessao (ou o dia) esta
  # viva, os numeros so crescem; depois da limpeza do Claude Code eles so encolhem ou
  # somem. O maior e o verdadeiro. Empate: vale o novo.
  $mapa = @{}
  foreach ($r in @($antigos) + @($novos)) {
    if ($null -eq $r) { continue }
    $k = & $chave $r
    $atual = $mapa[$k]
    if ($null -eq $atual -or [double]$r.totalTokens -ge [double]$atual.totalTokens) { $mapa[$k] = $r }
  }
  return @($mapa.Values)
}

function Save-Snapshot([string]$pasta, [string]$tipo, [string]$carimbo, $conteudo) {
  # Grava so se mudou. Escreve num temporario e renomeia: um resumo rodando ao mesmo
  # tempo nunca le arquivo pela metade. Devolve $true se gravou.
  $texto = $conteudo | ConvertTo-Json -Depth 10
  $ultimo = Get-UltimoSnapshot $pasta $tipo
  if ($ultimo -and ([IO.File]::ReadAllText($ultimo.FullName) -ceq $texto)) { return $false }
  New-Item -ItemType Directory -Force -Path $pasta | Out-Null
  $destino = Join-Path $pasta "$tipo-$carimbo.json"
  $tmp = Join-Path $pasta ".gravando-$tipo-$carimbo.tmp"
  [IO.File]::WriteAllText($tmp, $texto, (New-Object Text.UTF8Encoding($false)))
  Move-Item -LiteralPath $tmp -Destination $destino -Force
  return $true
}

function Save-Projeto([string]$nomePasta, [string]$carimbo, $sessoes, $dias) {
  # Acumula com o ultimo snapshot do projeto e grava os que mudaram.
  $pasta = Join-Path $PastaMedicoes $nomePasta

  $ant = Get-UltimoSnapshot $pasta 'session'
  $antS = if ($ant) { @((Read-Json $ant.FullName).sessions) } else { @() }
  $s = Merge-Registros $antS $sessoes { param($r) $r.sessionId } |
    Sort-Object @{ e = { $_.firstActivity } }, @{ e = { $_.sessionId } }
  $null = Save-Snapshot $pasta 'session' $carimbo ([pscustomobject]@{ sessions = @($s) })

  if ($null -ne $dias) {
    $ant = Get-UltimoSnapshot $pasta 'daily'
    $antD = if ($ant) { @((Read-Json $ant.FullName).daily) } else { @() }
    $d = Merge-Registros $antD $dias { param($r) "$($r.date)|$($r.project)" } |
      Sort-Object @{ e = { $_.date } }, @{ e = { $_.project } }
    $null = Save-Snapshot $pasta 'daily' $carimbo ([pscustomobject]@{ daily = @($d) })
  }
  return @($s)
}

function Get-SessoesDeTodos([string]$filtro = '') {
  # Ultimo snapshot de cada pasta de projeto (fora _cota). Com filtro, so as pastas cujo
  # nome contem o filtro - e, em _outros, as sessoes cujo caminho o contem.
  $todas = @()
  if (-not (Test-Path -LiteralPath $PastaMedicoes)) { return $todas }
  foreach ($p in Get-ChildItem -LiteralPath $PastaMedicoes -Directory) {
    if ($p.Name -eq '_cota') { continue }
    $f = Get-UltimoSnapshot $p.FullName 'session'
    if (-not $f) { continue }
    $pastaCasa = $p.Name -like "*$filtro*"
    foreach ($x in @((Read-Json $f.FullName).sessions)) {
      if ($pastaCasa -or $x.projectPath -like "*$filtro*") {
        $x | Add-Member -NotePropertyName pasta -NotePropertyValue $p.Name -Force
        $todas += $x
      }
    }
  }
  return $todas
}
