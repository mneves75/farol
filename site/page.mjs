const repo='https://github.com/mneves75/farol';
const home='https://mneves75.github.io/farol/';
const esc=value=>String(value).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
const stamp=seconds=>Math.floor(seconds/60)+':'+String(Math.floor(seconds%60)).padStart(2,'0');
const icons={
 arrow:'M4 12h16m-6-6 6 6-6 6',
 out:'M6 18 18 6M7 6h11v11',
 globe:'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0M2 12h20M12 2c6 6 6 14 0 20-6-6-6-14 0-20',
 sun:'M16 12a4 4 0 1 0-8 0 4 4 0 1 0 8 0M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.5 1.5m11 11L19 19M5 19l1.5-1.5m11-11L19 5',
 moon:'M20.8 14.2A9.2 9.2 0 0 1 9.8 3.1a9.1 9.1 0 1 0 11 11.1Z',
 play:'m8 5 11 7-11 7Z',
 check:'m5 12 5 5L20 7',
 copy:'M9 8h10a2 2 0 0 1 2 2v10a1 1 0 0 1-1 1H10a2 2 0 0 1-2-2V9a1 1 0 0 1 1-1Zm7-4H5a1 1 0 0 0-1 1v11',
 plus:'M5 12h14M12 5v14',
 terminal:'m4 6 6 6-6 6m9 0h7',
 books:'M3 4h7v16H3zM13 5l5-1 3 15-5 1z',
 shield:'M12 2 4 5v6c0 5 4 9 8 11 4-2 8-6 8-11V5ZM8 11l3 3 5-5',
 network:'M3 15h7v6H3zm11 0h7v6h-7zM9 3h6v6H9zm3 6v3m-6 3v-3h12v3'
};
const icon=name=>`<svg class="icon ${name}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" stroke-linecap="round" aria-hidden="true"><path d="${icons[name]}"/></svg>`;
export function page(lang, lessons, timing, assets){
const pt=lang==='pt', t=(a,b)=>pt?a:b, prefix=pt?'./':'../', locale=t('pt-BR','en-US');
const url=home+t('','en/');
const title=t('Farol — Seu Mac mini, seu servidor','Farol — Your Mac mini, your server');
const desc=t('Envie tarefas de IA ao seu Mac mini, feche o notebook e volte para conferir cada teste. Um servidor privado em Swift, com fila local e acesso via MCP.','Send jobs to your Mac mini, close your laptop and come back to verify every test. A private Swift server with a local queue and MCP access.');
const brand=`<a class="brand" href="#top"><img src="${prefix}mark.svg" width="36" height="36" alt="">Farol</a>`;
const steps=[
  [t('Enviar','Submit'),t('O agente envia uma tarefa','The agent sends a job'),t('O cliente consulta as capacidades do Mac e usa um identificador único. A fila local registra o pedido antes de responder.','The client checks what the Mac can run and supplies a unique ID. The local queue records the job before replying.'),'./farol submit "$epoch" first-job canary','"id": "first-job",\n"state": "queued",\n"attempt": 0'],
  [t('Executar','Run'),t('O Mac assume o trabalho','The Mac takes over'),t('O executor compila e roda o programa. Se a conexão cair, consulte o mesmo pedido. Uma execução incerta fica retida para revisão.','The worker compiles and runs the program. If you disconnect, look up the same ID. An uncertain run stays on hold for review.'),'./farol status first-job','"id": "first-job",\n"state": "running",\n"attempt": 1'],
  [t('Conferir','Verify'),t('Você confere a entrega','You check the result'),t('Após o estado succeeded, use o cliente para conferir os testes, a origem da execução e o conteúdo do arquivo recebido.','Once the job succeeds, use the client to check the tests, execution origin and contents of the returned file.'),'./farol status first-job','"state": "succeeded",\n"receipt": {\n  "testCount": 12,\n  "mode": "rehearsal"\n}']
];
const faq=[
[t('Preciso de um Mac mini para testar?','Do I need a Mac mini to try it?'),t('O ensaio funciona em outro Mac com Apple silicon e as ferramentas de desenvolvimento. A instalação permanente exige um Mac mini qualificado, contas separadas e uma versão assinada.','You can rehearse on another Apple silicon Mac with developer tools. Permanent installation requires a qualified mini, separate accounts and a signed build.')],
[t('Qual versão do macOS está qualificada?','Which macOS version is qualified?'),t('A versão 27.3 é a referência de laboratório. A 27.3.1 (26C91) é candidata à qualificação. O ensaio local passou no macOS 27.4, em um MacBook Pro. Nenhum desses resultados certifica um servidor em produção.','27.3 is the lab reference. 27.3.1 (26C91) is a qualification candidate. The rehearsal passed on a MacBook Pro running macOS 27.4. Production qualification on a mini is still pending.')],
[t('Posso executar código de terceiros?','Can it run third-party code?'),t('A execução nativa exige revisão. O programa herda as permissões do executor. A opção Linux fica desativada até que o operador valide o isolamento e a limpeza do ambiente.','Native execution requires review. Programs inherit worker permissions. The Linux option stays disabled until an operator verifies isolation and cleanup.')],
[t('O que acontece se faltar energia?','What happens after a power failure?'),t('A fila fica no SQLite. Após uma interrupção, o operador precisa conferir tarefas em andamento antes de tentar de novo. O FileVault pode exigir desbloqueio humano.','SQLite stores the queue. After an interruption, an operator must reconcile in-flight jobs before retrying. FileVault may require a human to unlock the machine.')],
[t('Como conectar um agente?','How do I connect an agent?'),t('O cliente local fala JSON e MCP por entrada e saída padrão. Para acesso remoto, configure uma rota SSH privada e restrita. O agente não recebe um terminal administrativo.','The local client speaks JSON and MCP over standard input and output. Remote access requires a private, restricted SSH route. Agents get no administrative shell.')]
];
const cards=[
 ['terminal',t('Operação e recuperação','Operations and recovery'),t('Fila, aprovações e cópias criptografadas.','Queues, approvals and encrypted backups.'),'docs/OPERATIONS.md'],
 ['network',t('Conecte seu agente','Connect your agent'),t('Cliente MCP, SSH e monitoramento.','MCP client, SSH and monitoring.'),'docs/CLIENT.md'],
 ['shield',t('Antes de instalar','Before installation'),t('Assinatura, contas e testes no Mac mini.','Signing, accounts and Mac mini checks.'),'docs/DEPLOY.md']
];
return `<!doctype html>
<html lang="${locale}">
<head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta property="csp-nonce" content="">
<meta name="app-commit" content="${assets.commit}">
<meta http-equiv="Content-Security-Policy" content="default-src 'self'; base-uri 'none'; object-src 'none'; form-action 'none'; connect-src 'none'; script-src 'self' '${assets.scriptHash}'; style-src 'self' '${assets.styleHash}'; frame-src 'none'">
<meta name="referrer" content="no-referrer"><meta name="color-scheme" content="light dark">
<title>${title}</title><meta name="description" content="${desc}">
<link rel="canonical" href="${url}"><link rel="alternate" hreflang="pt-BR" href="${home}"><link rel="alternate" hreflang="en-US" href="${home}en/"><link rel="alternate" hreflang="x-default" href="${home}">
<meta property="og:title" content="${title}"><meta property="og:type" content="website"><meta property="og:url" content="${url}"><meta property="og:description" content="${desc}"><meta property="og:image" content="${home}farol-${lang}.webp">
<link rel="icon" href="${prefix}mark.svg">
<script>${assets.theme}</script><style>${assets.css}</style><script type="module" src="${prefix}main.js"></script>
</head>
<body id="top"><a href="#main" class="skip">${t('Ir ao conteúdo','Skip to content')}</a>
<header><div class="wrap head">${brand}
<nav><a href="#flow">${t('Como funciona','How it works')}</a><a href="#tutorial">Tutorial</a><a href="#guide">${t('Documentação','Docs')}</a></nav>
<div class="tools"><a id="locale" href="${pt?'./en/':'../'}" hreflang="${t('en-US','pt-BR')}" aria-label="${t('Switch to English','Mudar para português')}">${icon('globe')}${t('EN','PT')}</a>
<button id="theme" aria-label="${t('Alternar tema','Toggle theme')}">${icon('moon')}${icon('sun')}</button>
<a class="github" href="${repo}">GitHub ${icon('out')}</a></div></div></header>
<main id="main">
<section class="wrap hero"><div class="lead"><div class="eyebrow"><i></i>${t('Servidor privado para macOS','Private server for macOS')}</div>
<h1>${t('Seu Mac mini,','Your Mac mini,')}<br>${t('seu servidor','your server')}<em>.</em></h1>
<p>${t('Envie tarefas de IA, feche o notebook e volte para conferir cada teste. O Farol mantém a fila e os resultados no seu Mac.','Send AI jobs, close your laptop and come back to verify every test. Farol keeps the queue and the results on your Mac.')}</p>
<div class="actions"><a class="primary" href="#start">${t('Começar agora','Get started')} ${icon('arrow')}</a><a class="second" href="#tutorial">${icon('play')} ${t('Ver tutorial','Watch tutorial')}</a></div>
</div>
<div class="machine" aria-hidden="true"><img src="${prefix}mini.svg" fetchpriority="high" alt="" width="700" height="540">
<div class="chip">ARM64 <b>+</b> SWIFT</div><div class="job"><div class="check">${icon('check')}</div><div><small>first-job</small><strong>${t('12 de 12 testes','12 of 12 tests')}</strong></div><div class="bars">${'<i></i>'.repeat(12)}</div></div>
</div></section>
<div class="cert"><div class="wrap facts">${[[icon('terminal'),'Swift + SQLite'],[icon('network'),t('CLI e MCP','CLI and MCP')],[icon('shield'),t('Execução local','Local execution')],[icon('books'),t('Licença MIT','MIT license')]].map(([i,s])=>`<span>${i}${s}</span>`).join('')}</div></div>
<section id="flow" class="wrap section">
<div class="eyebrow">${t('Como funciona','How it works')}</div>
<h2>${t('Do pedido ao comprovante.','From request to receipt.')}</h2>
<ui-tabs default-value="0"><ui-tabs-list aria-label="${t('Etapas da tarefa','Job stages')}">${steps.map(([label],i)=>`<ui-tabs-tab value="${i}"><button>${label}</button></ui-tabs-tab>`).join('')}</ui-tabs-list>
${steps.map(([,heading,body,cmd,result],i)=>`<ui-tabs-panel value="${i}"><div><h3>${heading}</h3><p>${body}</p>${i===2?`<a class="link" href="${repo}/blob/main/docs/CLIENT.md#verify-a-native-result-independently">${t('Verificar com o cliente','Verify with the client')} ${icon('out')}</a>`:''}</div><div class="console"><small>${icon('terminal')} ${t('Exemplo de saída','Example output')}</small><pre><code><b>$ ${esc(cmd)}</b>\n\n${esc(result)}</code></pre></div></ui-tabs-panel>`).join('')}</ui-tabs></section>
<section class="band" id="start"><div class="wrap section split"><div><div class="eyebrow">${t('Ensaio local','Local rehearsal')}</div><h2>${t('Teste no seu Mac.','Try it on your Mac.')}</h2>
<p>${t('Use uma conta comum, Swift 6, as ferramentas do Xcode e 22 GiB livres. A demonstração roda em uma pasta temporária sem instalar serviços.','Use a standard account, Swift 6, Xcode tools and 22 GiB of free space. The demo uses a temporary folder and installs no services.')}</p><a class="link" href="${repo}#run-one-job">${t('Guia de início','Quickstart guide')} ${icon('out')}</a></div>
<div><div class="console"><small>${icon('terminal')} Terminal <button class="copy" data-copy="${t('Copiar','Copy')}" aria-label="${t('Copiar comandos','Copy commands')}">${icon('copy')}<span>${t('Copiar','Copy')}</span></button></small><pre><code>git clone https://github.com/mneves75/farol.git
cd farol
swift build -c release -j 4
./farol demo</code></pre></div>
<p class="small"><span id="copy-status" role="status"></span>${t('Procure o estado succeeded e 12 linhas PASS.','Look for the succeeded state and 12 PASS lines.')}</p></div></div></section>
<section class="wrap section" id="tutorial"><div class="eyebrow">${t('Tutorial em vídeo','Video tutorial')}</div>
<div class="film-head"><h2>${t('Acompanhe no Terminal.','Follow along in Terminal.')}</h2>
<a class="preview" href="${prefix}launch-${lang}.mp4" aria-haspopup="dialog">${icon('play')}${t('Filme de lançamento','Launch film')} · 20 s</a></div>
<div class="lesson"><video controls preload="none" playsinline aria-label="${title}" width="1920" height="1080" data-poster="${prefix}farol-${lang}.webp" src="${prefix}farol-${lang}.mp4"><track kind="captions" src="${prefix}farol-${lang}.vtt" srclang="${locale}" label="${t('Português','English')}"></video>
<div class="chapters" aria-label="${t('Capítulos','Chapters')}">${lessons.map((s,i)=>`<button class="chapter" data-time="${esc(timing[i])}"><time>${stamp(timing[i])}</time>${esc(s[lang].title)}</button>`).join('')}</div></div>
<div class="resources"><a href="${prefix}farol-${lang}.mp4" download>${t('Baixar vídeo','Download video')} ↓</a><a href="${prefix}farol-${lang}.vtt" download>${t('Legendas','Captions')} ↓</a></div>
<details><summary>${t('Transcrição e comandos','Transcript and commands')}</summary>${lessons.map((s,i)=>`<article><h3>${stamp(timing[i])} · ${esc(s[lang].title)}</h3><p>${esc(s[lang].speech)}</p><pre>${esc(s.lines.join('\n'))}</pre></article>`).join('')}</details>
<dialog aria-labelledby="film-title"><div class="film-head"><h3 id="film-title">${t('Farol em 20 segundos','Farol in 20 seconds')}</h3>
<form method="dialog"><button autofocus>${t('Fechar','Close')} ×</button></form></div>
<video width="1920" height="1080" aria-labelledby="film-title" aria-describedby="film-description" controls playsinline preload="none" src="${prefix}launch-${lang}.mp4"></video>
<p id="film-description">${t('Com trilha instrumental, o filme mostra o comando ./farol demo, os 12 testes aprovados e a marca Farol.','Over an instrumental score, the film shows ./farol demo, the twelve passed checks and the Farol logo.')}</p>
<a class="link" href="${prefix}launch-${lang}.mp4" download>${t('Baixar filme','Download film')} ↓</a></dialog></section>
<section class="band" id="guide"><div class="wrap section"><div class="eyebrow">${t('Documentação','Documentation')}</div><h2>${t('Do ensaio ao servidor.','From trial to server.')}</h2>
<p>${t('O ensaio local foi verificado. A instalação permanente ainda requer validação em um Mac mini dedicado. Guias em inglês.','Local rehearsal has been verified. Permanent installation still requires qualification on a dedicated Mac mini.')}</p>
<div class="guides">${cards.map(([i,title,text,path])=>`<a href="${repo}/blob/main/${path}">${icon(i)}${icon('out')}<h3>${title}</h3><p>${text}</p></a>`).join('')}</div>
</div></section>
<section class="wrap section split"><div><div class="eyebrow">FAQ</div><h2>${t('Dúvidas comuns.','Common questions.')}</h2></div>
<ui-accordion aria-label="FAQ">${faq.map(([q,a],i)=>`<ui-accordion-item value="q${i}"><ui-accordion-header><h3><ui-accordion-trigger><button aria-expanded="false">${q}${icon('plus')}</button></ui-accordion-trigger></h3></ui-accordion-header><ui-accordion-panel><p>${a}</p></ui-accordion-panel></ui-accordion-item>`).join('')}</ui-accordion>
</section></main><footer><div class="wrap">${brand}<a href="${repo}/blob/main/SECURITY.md">${t('Segurança','Security')}</a><a href="${repo}/blob/main/LICENSE">MIT</a><a href="${repo}">GitHub ${icon('out')}</a></div></footer></body></html>`;
}
