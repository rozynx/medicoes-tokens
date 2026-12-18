# Medição de tokens do Claude Code

Scripts em PowerShell (Windows) para acompanhar quanto o Claude Code gasta, **por projeto e por sessão**, e quanto cada 1% da cota semanal do plano por assinatura rende em dólar.

- **`medir-tokens.ps1`** tira uma foto do uso (via [ccusage](https://github.com/ryoppippi/ccusage)) e guarda por projeto. As fotos são cumulativas: o Claude Code apaga o histórico depois de ~30 dias, e as sessões apagadas continuam guardadas aqui.
- **`resumo-tokens.ps1`** mostra uma linha por sessão e o total por projeto.
- **`cota-statusline.ps1`** é uma *status line* do Claude Code: mostra `semana 42% (zera qui 13h) | 5h 10% | sessao US$ 1,85` e registra o % da cota semanal sempre que ele muda.
- **`resumo-cota.ps1`** calcula, por semana, **US$ por 1% da cota**. Se o número cai de uma semana para outra, a mesma cota passou a render menos.

Os dados ficam só no seu PC, na pasta `medicoes\`, que o `.gitignore` mantém fora do git.

> Nos exemplos abaixo, o repositório está em `C:\projetos\medicoes-tokens`. Troque pelo caminho onde você clonou.

## Como a pasta está organizada

```
medicoes-tokens\
  README.md
  .claude\
    settings.json           liga o guarda de comando destrutivo (ver 1.8)
    hooks\guarda-bash.js    o guarda
  scripts\
    medir-tokens.ps1        mede
    resumo-tokens.ps1       mostra o resumo por sessão e por projeto
    comum.ps1               peças que os dois usam
    cota-statusline.ps1     status line + registro da cota semanal
    resumo-cota.ps1         US$ por 1% da cota, por semana
  medicoes\                 só no seu PC
    <projeto>\              um session-<data-hora>.json e um daily-<data-hora>.json por medição
    _outros\                sessões abertas fora da pasta dos projetos
    _cota\                  cota-<nome-do-PC>.csv, gravado pela status line
```

- **Projeto parado não ganha arquivo novo.** Se nada mudou desde a última medição, nada é gravado.
- **O arquivo mais novo de cada pasta é completo**: cada medição junta a anterior com o que o ccusage vê agora.
- **Pasta de projeto novo nasce sozinha** na primeira medição depois que você trabalhar nele.

---

# 1. Instalação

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

> Se o PowerShell recusar com *"a execução de scripts foi desabilitada neste sistema"*, use `npm.cmd install -g ccusage`. O `.cmd` não passa pela política de execução.

## 1.4 Dizer onde ficam os seus projetos

O script separa as sessões por projeto olhando a **pasta-mãe** dos repositórios. Com os projetos em `C:\projetos\app1`, `C:\projetos\app2`..., a pasta-mãe é `projetos`.

- **Se o `medicoes-tokens` está na mesma pasta-mãe dos outros projetos**, pule este passo: ela é detectada sozinha.
- **Senão**, crie a variável com o nome da pasta-mãe. Mais de uma (outro disco, pasta antiga), separe por vírgula:

```powershell
setx MEDICOES_PASTAS_PROJETOS "projetos"
```

Sessão aberta fora dessa pasta vai para `medicoes\_outros\`.

**Atenção a nomes terminados em hífen e uma letra** (`app1-b`, `plano-b`): o script os junta ao projeto sem o sufixo (`app1`, `plano`). É de propósito, para quem usa uma segunda cópia do mesmo repositório (*git worktree*) ao lado da primeira. Um projeto que só se chame assim por acaso aparece junto com o outro.

## 1.5 Criar a variável que aponta para o medidor

Ela encurta os comandos e permite que hooks e skills chamem a medição:

```powershell
setx MEDICOES_TOKENS "C:\projetos\medicoes-tokens\scripts\medir-tokens.ps1"
```

⚠️ **Depois de qualquer `setx`, feche o VS Code inteiro (ou o terminal) e abra de novo.** Sem isso, a variável nova não aparece.

## 1.6 Testar

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File $env:MEDICOES_TOKENS
```

Deve aparecer a pasta `medicoes`, com uma pasta por projeto e um par `daily-*.json` / `session-*.json` em cada uma.

## 1.7 (Opcional) Status line da cota semanal

> **Só no Claude Code do terminal (o comando `claude`).** A status line não roda no painel de chat da extensão do VS Code. Quem usa só o painel não precisa dela para ver a cota: o painel **Account and usage** já mostra. Sem a status line, porém, não há registros para o passo 2.4.

No arquivo `%USERPROFILE%\.claude\settings.json`, acrescente (dentro das chaves principais):

```json
"statusLine": {
  "type": "command",
  "command": "powershell -NoProfile -ExecutionPolicy Bypass -File C:/projetos/medicoes-tokens/scripts/cota-statusline.ps1"
}
```

**Use `/` no caminho, não `\`.** Com o Git Bash instalado (o comum para quem usa Claude Code no Windows), o Claude Code roda o comando por ele, e o Bash come as barras invertidas: o caminho quebra e a status line some sem aviso. O PowerShell aceita `/` normalmente.

A cota (`semana` e `5h`) só aparece para assinantes Pro/Max. O custo da sessão aparece sempre.

## 1.8 O guarda de comando destrutivo (já vem ligado)

A pasta `.claude\` traz um *hook* (gancho) do Claude Code que roda antes de cada comando que o Claude executa, nas ferramentas `Bash`, `PowerShell` e `Monitor`. Ele recusa o que apaga trabalho sem volta: `rm -rf`, `Remove-Item -Recurse -Force`, `git push --force`, push que apaga ramo remoto, `git reset --hard` e `git clean -f`. O Claude recebe o motivo e pede a sua autorização.

- **Ele limita o Claude, não você.** No seu próprio terminal, tudo continua funcionando.
- **Precisa do `node` no PATH.** Sem ele o hook falha e o comando passa sem aviso. Para conferir, rode `node --version`.
- **Vale só para sessões abertas nesta pasta.** Para levar o guarda a outro projeto, copie a pasta `.claude\` para lá.

---

# 2. Uso no dia a dia

Cada comando abaixo **mede agora e mostra o resumo**, na mesma linha. A medição leva alguns segundos.

## 2.1 Todos os projetos, últimos 7 dias

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File $env:MEDICOES_TOKENS; powershell -NoProfile -ExecutionPolicy Bypass -File C:\projetos\medicoes-tokens\scripts\resumo-tokens.ps1
```

## 2.2 Um projeto só

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File $env:MEDICOES_TOKENS; powershell -NoProfile -ExecutionPolicy Bypass -File C:\projetos\medicoes-tokens\scripts\resumo-tokens.ps1 -projeto app1
```

`-projeto` filtra por um pedaço do nome da pasta: `-projeto app` pega `app1` e `app2`.

## 2.3 A partir de uma data

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File $env:MEDICOES_TOKENS; powershell -NoProfile -ExecutionPolicy Bypass -File C:\projetos\medicoes-tokens\scripts\resumo-tokens.ps1 -desde 2026-11-01
```

Dá para juntar com `-projeto`.

## 2.4 US$ por 1% da cota semanal

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\projetos\medicoes-tokens\scripts\resumo-cota.ps1
```

Requer a status line do passo 1.7, que vai juntando os registros.

Atenção: a status line só roda no Claude Code do terminal, não no painel de chat da extensão do VS Code (ver 1.7).

## 2.5 Medir sozinho, por hook

Para medir a cada sessão sem lembrar, chame a medição de um hook do Claude Code (ex.: `SessionEnd`, **não testado**) ou de uma skill sua:

```
powershell -NoProfile -ExecutionPolicy Bypass -File C:/projetos/medicoes-tokens/scripts/medir-tokens.ps1
```

Caminho escrito por extenso e com `/`, pelo mesmo motivo do passo 1.7: o hook pode rodar pelo Git Bash, que não entende `%VARIAVEL%` e come as `\`.

O script sempre sai com código 0, mesmo quando falha, para nunca travar quem o chamou. Quando falha, avisa numa linha.

---

# 3. Como ler o resumo

## 3.1 Cada linha é uma sessão

    79beb1b9 17/11 10:10   18min claude-opus-5-5  US$  2,25  leitura  3,7M  saida  26k  r  144  app1  <-- ALTO

| Pedaço | Significado |
|---|---|
| `79beb1b9` | começo do código da sessão |
| `17/11 10:10` | quando a sessão começou |
| `18min` | tempo entre a primeira e a última mensagem (tempo parado não custa nada) |
| `claude-opus-5-5` | modelo usado |
| `US$ 2,25` | custo pela tabela de preços (no plano por assinatura você não paga por token, mas o número serve para comparar sessões) |
| `leitura 3,7M` | milhões de tokens que o Claude **releu** da conversa (cache) |
| `saida 26k` | milhares de tokens que o Claude **escreveu** |
| `r 144` | leitura ÷ saída: tokens relidos para cada token escrito (ver 5.3) |
| `app1` | projeto |
| `<-- ALTO` | aparece quando `r` passa de 120 |

## 3.2 O que olhar, nesta ordem

1. **Linha TOTAL, a média por sessão.**
2. **Linhas com `<-- ALTO`.** O Claude releu muito para escrever pouco. A causa comum é uma conversa longa demais (ver 5.3).
3. **Ignore `r` absurdo com `saida 0k`.** É uma sessão aberta e fechada sem trabalho; a conta perde o sentido.
4. **POR PROJETO.** Mostra onde o dinheiro foi.

## 3.3 Teste com aviso (opcional)

No começo de `scripts\medir-tokens.ps1` há um teste opcional: preencha `$projeto` (nome da pasta em `medicoes\`), `$modelo`, `$desde`, `$meta` e `$referencia`. Quando o projeto juntar `$meta` sessões daquele modelo desde a data, a medição avisa com a média: **"Medicao de tokens: ... Hora de analisar."** Com `$projeto` vazio, não há aviso.

Atingida a `$meta`, o aviso aparece **em toda medição** dali em diante, não uma vez só. Para parar, esvazie `$projeto` ou mude `$desde`.

---

# 4. Como ler o US$ por 1% da cota

Atenção: os registros vêm da status line, que só roda no Claude Code do terminal, não no painel de chat da extensão do VS Code (ver 1.7).

    PC              semana (zera)       % visto     % ativo  US$ ativo  US$ por 1%  linhas

- **% visto:** do menor ao maior % da semana registrado neste PC.
- **% ativo:** só o quanto o % subiu enquanto este PC estava em uso (registros com até 30 min de distância). Fica de fora o que subiu com o PC parado: outro PC, ou o claude.ai usado sozinho.
- **US$ ativo:** custo das sessões no mesmo período, pela tabela de preços (régua fixa, não cobrança).
- **US$ por 1%:** a divisão dos dois. **Compare semanas; não leia o número isolado.** O claude.ai usado *ao mesmo tempo* que o Claude Code entra no %, e puxa o valor para baixo.

Para mudar a folga de 30 minutos: `resumo-cota.ps1 -folgaMin 60`.

---

# 5. Entender tokens e custo

## Resumo

- **Token** é um pedaço de texto e funciona como unidade de medida, igual ao kWh. Todo modelo usa a mesma unidade; o que muda é o preço e quantos tokens cada um gasta para a mesma tarefa.
- **Toda rodada relê a conversa inteira**, e cada ferramenta que o Claude usa (ler arquivo, rodar comando) é uma rodada. Conversa longa custa mais a cada passo.
- **Tempo parado não custa**, mas o cache expira depois de um tempo sem uso. Ao voltar, a conversa inteira é gravada no cache de novo, e gravar é a parte mais cara.
- **Mensagem gigante não economiza**: o tamanho da sua mensagem quase não pesa. Misturar assuntos ainda piora a qualidade (*contexto poluído*).
- **O que funciona: uma tarefa por sessão.** Terminou, abra uma sessão nova.

## 5.1 O que é token

Token é um **pedaço de texto**: uma palavra curta, parte de uma palavra comprida ou uma pontuação. O modelo lê e escreve em tokens. Em português, uma palavra dá em média um pouco mais de um token.

Token não é moeda, é unidade de medida. Pense no kWh: ele é igual em toda casa, e o que muda é a tarifa. Um modelo **mais rápido não é mais barato**: velocidade é quantos tokens por segundo ele escreve, e o preço por token não muda com ela.

## 5.2 Preços por modelo

Fonte oficial: **[Preços da Anthropic](https://platform.claude.com/docs/en/about-claude/pricing)**. Preço em dólar por **1 milhão de tokens**.

**Conferido em 17/12/2026:**

| Modelo | Ler texto novo | Gravar cache (5 min) | Gravar cache (1 h) | Reler (cache) | Escrever |
|---|---|---|---|---|---|
| Haiku 5.5 ¹ | US$ 0,10 | US$ 0,125 | US$ 0,20 | US$ 0,01 | US$ 0,50 |
| Sonnet 5.5 | US$ 2 | US$ 2,50 | US$ 4 | US$ 0,10 | US$ 10 |
| **Opus 5.5** | **US$ 4** | **US$ 5** | **US$ 8** | **US$ 0,20** | **US$ 20** |
| Opus 5 | US$ 5 | US$ 6,25 | US$ 10 | US$ 0,50 | US$ 25 |
| Fable 5.2 | US$ 8 | US$ 10 | US$ 16 | US$ 0,20 | US$ 40 |

¹ Haiku 5.5: preços para pedidos de até 100 mil tokens. Acima disso, cada item custa 5 vezes mais.

## 5.3 O que é "relido" (o `r` do resumo)

O Claude não guarda memória entre uma rodada e outra. **Toda vez que ele age, a conversa inteira é enviada de novo**, do começo até ali, e ele relê tudo. Rodada não é só quando você manda mensagem: **cada ferramenta que ele usa também é uma rodada**. Numa tarefa só, ele pode reler a conversa inteira 40 vezes.

`r 144` quer dizer: para cada token que ele escreveu, releu 144. Reler é barato (no Opus 5.5, 20 vezes menos que ler texto novo), mas a quantidade é enorme.

**Exemplo real, uma sessão de US$ 2,25:**

| Parte | Tokens | Custo |
|---|---|---|
| Releitura (cache) | 3,73 milhões | ~US$ 0,75 |
| Escrita do Claude | 26 mil | ~US$ 0,52 |
| Gravar o cache | 124 mil | ~US$ 0,98 |

A parte mais cara foi **gravar o cache**. No Opus 5.5, gravar custa US$ 8 por milhão, o dobro de ler texto novo: é o preço oficial da gravação de cache de 1 hora (ver 5.2), que é o que o ccusage usa na conta.

## 5.4 Tempo de sessão e cache

O tempo da sessão (ex.: `11min`) vai da primeira à última mensagem. Uma sessão aberta o dia todo, com poucas mensagens, aparece com `300min` e quase nada gasto: **tempo parado não custa**.

A pegadinha: o cache **expira** depois de um tempo sem uso (hoje, até 1 hora). Quando você volta depois disso, a conversa inteira é **gravada no cache de novo**, que é a parte mais cara. Uma sessão longa, usada aos poucos ao longo do dia, paga essa gravação a cada volta, e cada volta sai mais cara que a anterior.

## 5.5 Mensagem gigante ou várias pequenas?

- **O tamanho da sua mensagem quase não pesa.** Uma frase custa poucos tokens, e cada rodada relê milhões. Escreva do jeito natural.
- **O que pesa é o número de rodadas e o tamanho da conversa.** Uma mensagem gigante não diminui as ferramentas que o Claude precisa usar para fazer o trabalho.
- **Misturar assuntos piora a qualidade.** O nome técnico é **contexto poluído** (*context rot*): quanto mais coisa sem relação na conversa, pior o modelo acerta o que importa.

**Na prática:**
1. **Uma tarefa por sessão.** Terminou a tarefa, abra uma sessão nova.
2. **Perguntas sobre o mesmo assunto podem ficar juntas** numa mensagem.
3. **`/clear` e "New session" fazem praticamente o mesmo**: a conversa recomeça do zero.
4. **Assunto novo que surgiu no meio da tarefa** vai para outra sessão.

---

Licença: [MIT](LICENSE).
