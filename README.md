# Medição de tokens do Claude Code

Scripts em PowerShell (Windows) que guardam um **histórico permanente do custo do Claude Code por projeto e por sessão**, e mostram um resumo com custo, tokens e duração de cada sessão.

## O que ele faz

- **Guarda o histórico para sempre.** O Claude Code apaga o registro das sessões depois de ~30 dias. Cada medição junta o que já estava guardado com o que o [ccusage](https://github.com/ryoppippi/ccusage) vê agora, e as sessões apagadas continuam aqui.
- **Separa por projeto**, pela pasta onde a sessão foi aberta.
- **Mostra cada sessão numa linha:** data, duração, modelo, custo em US$, tokens relidos, tokens escritos e a razão entre os dois (`r`), além do total e da média por projeto.
- **Filtra por período e por projeto** (`-desde`, `-projeto`), inclusive meses atrás.

## O que ele NÃO faz

- **Não mede por task, skill ou pedido.** A menor unidade é a **sessão** (uma conversa do Claude Code, do início até o `/clear` ou "New session"). Se você roda três tasks ou três skills na mesma sessão, aparece uma linha só, com o custo das três somado. Para ter custo por task, faça **uma task por sessão**: aí cada linha é uma task.
- **Não mostra a sua cota.** Quanto da cota de 5 horas e da semanal você já usou, e quais skills mais gastaram nos últimos 7 dias, o próprio Claude Code mostra no painel **Account and usage**. Este repositório não substitui isso.
- **O US$ não é cobrança.** É o custo pela tabela de preços da API, usado como régua para comparar sessões. No plano por assinatura você não paga por token.
- **Não mede o claude.ai** (chat no navegador ou no app), só o Claude Code.
- **Não junta PCs.** Cada computador guarda só o que rodou nele.
- **Só Windows** (PowerShell).

## Quando vale usar

Quando você quer responder perguntas que o painel do Claude Code não responde: *quanto custou cada projeto no mês passado? A média por sessão subiu depois que troquei de modelo ou mudei as instruções do projeto? Quais sessões saíram muito caras, e por quê?*

---

# 1. Instalação

> Nos exemplos, o repositório está em `C:\projetos\medicoes-tokens`. Troque pelo caminho onde você clonou.

## 1.1 Pré-requisitos

```powershell
git --version; node -v
```

Os dois devem responder com um número de versão. Sem Git: [git-scm.com](https://git-scm.com). Sem Node: [nodejs.org](https://nodejs.org) (versão LTS). Depois de instalar, feche e abra o terminal.

## 1.2 Baixar o repositório

```powershell
mkdir C:\projetos -Force; cd C:\projetos; git clone https://github.com/rozynx/medicoes-tokens.git
```

## 1.3 Instalar o ccusage

```powershell
npm install -g ccusage
```

> Se o PowerShell recusar com *"a execução de scripts foi desabilitada neste sistema"*, use `npm.cmd install -g ccusage`.

## 1.4 Dizer onde ficam os seus projetos

O script separa as sessões por projeto olhando a **pasta-mãe** dos repositórios. Com os projetos em `C:\projetos\app1`, `C:\projetos\app2`..., a pasta-mãe é `projetos`.

- **Se o `medicoes-tokens` está na mesma pasta-mãe dos outros projetos**, pule este passo.
- **Senão**, crie a variável com o nome da pasta-mãe (mais de uma: separe por vírgula):

```powershell
setx MEDICOES_PASTAS_PROJETOS "projetos"
```

Sessão aberta fora dessa pasta vai para `medicoes\_outros\`.

**Nomes terminados em hífen e uma letra** (`app1-b`, `plano-b`) são juntados ao projeto sem o sufixo (`app1`, `plano`). É de propósito, para quem usa uma segunda cópia do mesmo repositório (*git worktree*). Um projeto que só se chame assim por acaso aparece junto com o outro.

## 1.5 Criar a variável que aponta para o medidor

```powershell
setx MEDICOES_TOKENS "C:\projetos\medicoes-tokens\scripts\medir-tokens.ps1"
```

⚠️ **Depois de qualquer `setx`, feche o VS Code inteiro (ou o terminal) e abra de novo.**

## 1.6 Testar

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File $env:MEDICOES_TOKENS
```

Deve aparecer a pasta `medicoes`, com uma pasta por projeto e um par `daily-*.json` / `session-*.json` em cada uma. Os dados ficam só no seu PC: o `.gitignore` mantém `medicoes\` fora do git.

---

# 2. Uso

**A medição não roda sozinha.** Rode à mão (abaixo) ou chame o medidor de um hook ou skill seu (2.4). Como o histórico é cumulativo, basta medir pelo menos uma vez a cada 30 dias para não perder nada.

Cada comando abaixo **mede agora e mostra o resumo**.

## 2.1 Todos os projetos, últimos 7 dias

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File $env:MEDICOES_TOKENS; powershell -NoProfile -ExecutionPolicy Bypass -File C:\projetos\medicoes-tokens\scripts\resumo-tokens.ps1
```

## 2.2 Um projeto só

Acrescente `-projeto app1` ao final do comando acima. Filtra por pedaço do nome: `-projeto app` pega `app1` e `app2`.

## 2.3 A partir de uma data

Acrescente `-desde 2026-11-01`. Dá para juntar com `-projeto`.

## 2.4 Medir sozinho

Chame de um hook do Claude Code ou de uma skill sua:

```
powershell -NoProfile -ExecutionPolicy Bypass -File C:/projetos/medicoes-tokens/scripts/medir-tokens.ps1
```

Use o caminho por extenso e com `/`: o Claude Code pode rodar o comando pelo Git Bash, que não entende `%VARIAVEL%` e come as `\`. O script sempre sai com código 0, mesmo quando falha, para não travar quem o chamou.

> Não testado como hook `SessionEnd`. A medição leva alguns segundos; se o hook for interrompido ao fechar a sessão, aquela rodada se perde (a próxima pega tudo).

---

# 3. Como ler o resumo

## 3.1 Cada linha é uma sessão

    79beb1b9 17/11 10:10   18min claude-opus-5-5  US$  2,25  leitura  3,7M  saida  26k  r  144  app1  <-- ALTO

| Pedaço | Significado |
|---|---|
| `79beb1b9` | começo do código da sessão |
| `17/11 10:10` | quando a sessão começou |
| `18min` | tempo entre a primeira e a última mensagem (tempo parado não custa) |
| `claude-opus-5-5` | modelo usado |
| `US$ 2,25` | custo pela tabela de preços da API (régua, não cobrança) |
| `leitura 3,7M` | milhões de tokens que o Claude **releu** da conversa (cache) |
| `saida 26k` | milhares de tokens que o Claude **escreveu** |
| `r 144` | leitura ÷ saída: tokens relidos para cada token escrito |
| `app1` | projeto |
| `<-- ALTO` | aparece quando `r` passa de 120 |

## 3.2 O que olhar, nesta ordem

1. **Linha TOTAL, a média por sessão.** É o número para comparar ao longo do tempo.
2. **Sessões caras.** Quase sempre são conversas longas: cada ferramenta que o Claude usa (ler arquivo, rodar comando) relê a conversa inteira.
3. **Ignore `r` absurdo com `saida 0k`.** É sessão aberta e fechada sem trabalho.
4. **POR PROJETO.** Mostra onde o custo foi.

## 3.3 Aviso de teste (opcional)

No começo de `scripts\medir-tokens.ps1` há um aviso opcional para quem está testando uma mudança: preencha `$projeto`, `$modelo`, `$desde`, `$meta` e `$referencia`. Quando o projeto juntar `$meta` sessões daquele modelo desde a data, a medição mostra a média: **"Medicao de tokens: ... Hora de analisar."** Depois de atingida a meta, o aviso aparece **em toda medição**; terminou o teste, deixe `$projeto` vazio.

---

# 4. Entender o custo

- **Toda rodada relê a conversa inteira**, e cada ferramenta que o Claude usa é uma rodada. Conversa longa custa mais a cada passo.
- **Tempo parado não custa**, mas o cache expira (até 1 hora). Ao voltar, a conversa inteira é gravada no cache de novo, e gravar é a parte mais cara.
- **O tamanho da sua mensagem quase não pesa.** O que pesa é o número de rodadas e o tamanho da conversa.
- **Uma tarefa por sessão** é o que mais economiza, e de quebra faz cada linha do resumo valer uma tarefa.

Preços por 1 milhão de tokens, [página oficial](https://platform.claude.com/docs/en/about-claude/pricing), conferidos em 22/12/2026:

| Modelo | Entrada | Gravar cache 5 min | Gravar cache 1 h | Reler cache | Saída |
|---|---|---|---|---|---|
| Haiku 5.5 ¹ | 0,10 | 0,125 | 0,20 | 0,01 | 0,50 |
| Sonnet 5.6 e 5.5 | 2 | 2,50 | 4 | 0,10 | 10 |
| **Opus 5.6 e 5.5** | **4** | **5** | **8** | **0,20** | **20** |
| Opus 5 | 5 | 6,25 | 10 | 0,50 | 25 |
| Fable 5.2 | 8 | 10 | 16 | 0,20 | 40 |

¹ Até 100 mil tokens por pedido; acima disso, 5 vezes mais.

O ccusage usa o preço certo para cada tipo de gravação de cache (5 min ou 1 h).

> **Modelo recém-lançado com US$ 0,00?** O ccusage busca na internet o preço dos modelos que ainda não conhece. Sem conexão na hora da medição, a sessão sai com custo zero (testado com o Opus 5.6 no ccusage 20.1.4). Meça de novo com internet: o valor é corrigido, desde que o Claude Code ainda não tenha apagado a sessão (~30 dias).

---

# 5. Extras

## 5.1 Guarda de comando destrutivo (já vem ligado)

A pasta `.claude\` traz um *hook* que roda antes de cada comando que o Claude executa (`Bash`, `PowerShell`, `Monitor`) e recusa o que apaga trabalho sem volta: `rm -rf`, `Remove-Item -Recurse -Force`, `git push --force`, push que apaga ramo remoto, `git reset --hard` e `git clean -f`. Limita o Claude, não você. Precisa do `node` no PATH; vale só para sessões abertas nesta pasta (para outro projeto, copie a pasta `.claude\`).

## 5.2 Registro da cota semanal (experimental, só no terminal)

`cota-statusline.ps1` e `resumo-cota.ps1` tentam calcular **quantos US$ cada 1% da cota semanal rende**, semana a semana. **Limitações:** a status line só roda no Claude Code do **terminal** (comando `claude`); no painel de chat da extensão do VS Code ela não aparece e nada é gravado. E o US$ registrado é só o das sessões do terminal. Se você usa o painel, ignore esta parte: o % da cota já está no Account and usage.

Para ligar, em `%USERPROFILE%\.claude\settings.json`:

```json
"statusLine": {
  "type": "command",
  "command": "powershell -NoProfile -ExecutionPolicy Bypass -File C:/projetos/medicoes-tokens/scripts/cota-statusline.ps1"
}
```

E para ver o resultado: `powershell -NoProfile -ExecutionPolicy Bypass -File C:\projetos\medicoes-tokens\scripts\resumo-cota.ps1`.

---

Licença: [MIT](LICENSE).
