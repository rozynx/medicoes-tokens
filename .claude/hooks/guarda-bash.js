#!/usr/bin/env node
/* =====================================================
   HOOK PreToolUse (Bash · PowerShell · Monitor) — recusa comandos destrutivos.

   Bloqueia o que apaga trabalho sem volta: `rm -rf`, `Remove-Item -Recurse
   -Force` (e `rd /s`, `[IO.Directory]::Delete`), `git push --force` (e
   refspec com `+`), push que apaga ramo remoto, `git reset --hard` e
   `git clean -f`.

   O nome diz "bash" por historia: o mesmo hook vigia as tres ferramentas que
   executam comando — `Bash`, `PowerShell` e `Monitor` —, porque as tres
   mandam o comando em `tool_input.command`. Uma ferramenta de execucao fora
   do matcher do `settings.json` e uma porta lateral.

   Sair com codigo 2 BLOQUEIA a chamada e devolve o stderr ao Claude.

   Isto protege o AGENTE, nao o usuario: quem quiser rodar um destes
   comandos roda no proprio terminal.
===================================================== */

function temRmRecursivoForcado(trecho) {
  if (!/\brm\b/.test(trecho)) return false;
  const flags = (trecho.match(/(^|\s)--?[\w-]+/g) || []).join(" ");
  const recursivo = /(^|\s)-\w*[rR]/.test(flags) || /--recursive\b/.test(flags);
  const forcado = /(^|\s)-\w*f/.test(flags) || /--force\b/.test(flags);
  return recursivo && forcado;
}

/* O equivalente PowerShell do `rm -rf`. `Remove-Item` e os aliases dele
   aceitam o nome do parametro ABREVIADO e em qualquer caixa: `-Recurse`,
   `-rec`, `-r` e `-Force`, `-fo`, `-FORCE:$true` sao o mesmo pedido. */
const REMOCAO_PS = /(^|[\s&("'{])(remove-item|rm|ri|del|erase|rd|rmdir)(?=\s|$)/i;

function temRemoveItemRecursivoForcado(trecho) {
  if (!REMOCAO_PS.test(trecho)) return false;
  const nomes = (trecho.match(/(^|\s)-[a-z]+(:\S*)?/gi) || []).map((t) =>
    t.trim().slice(1).split(":")[0].toLowerCase()
  );
  const recursivo = nomes.some((n) => "recurse".startsWith(n));
  const forcado = nomes.some((n) => "force".startsWith(n));
  return recursivo && forcado;
}

/* Os outros dois jeitos de apagar uma arvore a partir do PowerShell:
   `rd /s` do cmd e o .NET direto (`[IO.Directory]::Delete(x, $true)`). */
function temApagamentoDeArvoreWindows(trecho) {
  return (
    /(^|[\s&("'])(rd|rmdir)\s(.*\s)?\/s\b/i.test(trecho) ||
    /\[(system\.)?io\.directory\]::delete\s*\([^)]*,\s*\$true/i.test(trecho)
  );
}

/* `git` chamado como o PowerShell costuma chama-lo (`git.exe`, caminho entre
   aspas depois de `&`), e com OPCOES GLOBAIS entre `git` e o subcomando
   (`git -C pasta reset --hard`, `git -c a=b push --force`). As que recebem
   valor separado por espaco estao em OPCAO_GLOBAL_COM_VALOR. So se pula o
   que vem ANTES do subcomando: `git log --grep reset` nao casa. */
const VALOR = String.raw`(?:"[^"]*"|'[^']*'|\S+)`;
const OPCAO_GLOBAL_COM_VALOR =
  String.raw`(?:-C|-c|--git-dir|--work-tree|--namespace|--super-prefix|--config-env|--attr-source)\s+` + VALOR;
const OPCAO_GLOBAL = String.raw`--?(?:[^\s="']|"[^"]*"|'[^']*')+(?:=` + VALOR + ")?";
const GIT =
  String.raw`\bgit(?:\.exe)?["']?\s+(?:(?:` + OPCAO_GLOBAL_COM_VALOR + "|" + OPCAO_GLOBAL + String.raw`)\s+)*`;
const ehGit = (sub, t) => new RegExp(GIT + sub + String.raw`\b`, "i").test(t);

/* Push forcado pelo REFSPEC: um `+` na frente (`git push origin +main`)
   reescreve o ramo remoto como `--force`. So argumento DEPOIS de `push` que
   COMECA com `+`: `git commit -m "a +b"` nao e push. */
function temRefspecForcado(t) {
  const m = new RegExp(GIT + String.raw`push\b(.*)$`, "is").exec(t);
  return !!m && /(^|\s)["']?\+[^\s"']/.test(m[1]);
}

/* Push que APAGA o publicado: `--delete`/`-d`, `origin :ramo`, `--mirror`,
   `--prune`. So o trecho do proprio push, cortado no primeiro `;`, `&`, `|`
   ou quebra de linha: `git push origin main; git branch -d velho` passa. */
function temPushQueApaga(t) {
  const m = new RegExp(GIT + String.raw`push\b(.*)$`, "is").exec(t);
  if (!m) return false;
  const args = m[1].split(/[;&|\r\n]/)[0];
  return (
    /(^|\s)--(?:delete|mirror|prune)(?=[\s=]|$)/i.test(args) ||
    /(^|\s)-[nqvuf46]*d[nqvuf46]*(?=\s|$)/.test(args) ||
    /(^|\s)["']?:[^\s"']/.test(args)
  );
}

const PECA = "Peça autorização expressa ao usuário, ou que ele rode no próprio terminal.";

const GUARDAS = [
  {
    casa: (t) => temRmRecursivoForcado(t),
    recado: "rm -rf. Apague caminhos específicos sem -rf. " + PECA,
  },
  {
    casa: (t) => temRemoveItemRecursivoForcado(t) || temApagamentoDeArvoreWindows(t),
    recado:
      "Remove-Item -Recurse -Force (ou rd /s, ou Directory.Delete recursivo) é o rm -rf do PowerShell. " + PECA,
  },
  {
    casa: (t) =>
      ehGit("push", t) &&
      (/\s-f\b/.test(t) || /--force\b/.test(t) || temRefspecForcado(t)),
    recado: "git push --force (ou refspec com +) reescreve o que já foi publicado. " + PECA,
  },
  {
    casa: (t) => ehGit("push", t) && temPushQueApaga(t),
    recado:
      "git push --delete / -d / origin :ramo apaga o ramo remoto, e --mirror ou --prune podem apagar ramos publicados. " +
      PECA,
  },
  {
    casa: (t) => ehGit("reset", t) && /--hard\b/.test(t),
    recado: "git reset --hard descarta trabalho não commitado. Use git stash, ou: " + PECA,
  },
  {
    casa: (t) => ehGit("clean", t) && /(^|\s)-\w*f|--force\b/.test(t),
    recado: "git clean -f apaga arquivos não rastreados. Liste antes com `git clean -n`. " + PECA,
  },
];

/* O corpo de um heredoc e DADO, nao comando: `cat > x <<'EOF' ... EOF`
   escreve texto. Sem esta poda, escrever documentacao que *menciona* um
   comando perigoso seria bloqueado. Excecao: heredoc alimentando um
   interpretador (`bash <<EOF`), em que o corpo e executado. */
const INTERPRETADORES = /\b(bash|sh|zsh|dash|node|python3?|perl|ruby|pwsh|powershell)\b\s*$/;

function podarHeredocs(comando) {
  const linhas = comando.split("\n");
  const saida = [];
  for (let i = 0; i < linhas.length; i++) {
    saida.push(linhas[i]);
    const abre = linhas[i].match(/<<-?\s*(['"]?)([A-Za-z_][A-Za-z0-9_]*)\1/);
    if (!abre) continue;

    const antes = linhas[i].slice(0, abre.index);
    if (INTERPRETADORES.test(antes.trim())) continue;

    const delimitador = abre[2];
    i++;
    while (i < linhas.length && linhas[i].trim() !== delimitador) i++;
    if (i < linhas.length) saida.push(linhas[i]);
  }
  return saida.join("\n");
}

module.exports = { GUARDAS, podarHeredocs };

/* O guarda le o stdin SEMPRE, exceto quando um teste declara modo de teste.
   Com `require.main === module` no lugar, qualquer outra forma de carregar o
   arquivo terminaria com codigo 0, que o Claude Code le como LIBERADO: falha
   calada. Assim o caminho nao previsto continua bloqueando. */
const EM_TESTE = process.env.GUARDA_EM_TESTE === "1";

if (!EM_TESTE) {
  let bruto = "";
  process.stdin.on("data", (pedaco) => (bruto += pedaco));
  process.stdin.on("end", () => {
    let comando = "";
    try {
      comando = JSON.parse(bruto).tool_input?.command || "";
    } catch {
      process.exit(0);
    }

    const trechos = podarHeredocs(comando).split(/\|\||&&|;|\|/);
    for (const trecho of trechos) {
      for (const guarda of GUARDAS) {
        if (guarda.casa(trecho)) {
          process.stderr.write(`[guarda] Bloqueado: ${guarda.recado}\n`);
          process.exit(2);
        }
      }
    }
    process.exit(0);
  });
}
