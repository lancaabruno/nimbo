# Nimbo

Uma notch mais tranquila para o Mac. Um app nativo, pequeno e local, inspirado na interação de painéis junto à câmera do MacBook.

**[Baixar em nimbo-notch.app](https://nimbo-notch.app) · macOS 14.2 ou superior, Apple Silicon · SwiftUI + AppKit · sem bibliotecas externas**

## O que já funciona

- **Painel expansível:** abertura com bounce discreto, topo preso à câmera e fechamento mais rápido. É possível inverter a animação durante o movimento. Passe o mouse pela notch; retire o cursor para recolher. O alfinete mantém o painel aberto. Clique no cabeçalho ou pressione Esc com o painel ativo para fechar. Respeita Reduzir Movimento do macOS.
- **Ocultação em tela cheia:** ao entrar em tela cheia na tela da notch, o painel recolhe e fica totalmente invisível, incluindo ícones. A área do topo continua detectando o mouse: passe por ela para expandir e usar o Nimbo. Ao retirar o mouse, recolhe e some novamente, mesmo se estava fixado. Sair de tela cheia restaura a aparência configurada; suas opacidades permanecem salvas.
- **Conteúdo ao vivo na notch:** com o painel fechado, a notch mostra o que está acontecendo, não só a bateria. De um lado da câmera a imagem (capa do álbum, ícone da atividade ou o mascote); do outro, o indicador curto antes da bateria. Só um conteúdo por vez, nesta prioridade: **atividade ao vivo** (sessão de foco em andamento e um aviso de quatro segundos ao entrar ou sair da tomada), **música** (capa e uma onda que pulsa tocando e para em pausa) e **agentes** (o mascote e seu humor). A notch cresce e encolhe com a mesma mola da expansão para caber o conteúdo da vez; com o painel aberto, o mascote volta ao lado dele. O macOS não entrega as Live Activities do sistema nem as do iPhone a apps de terceiros, então as atividades são as do próprio Nimbo, por APIs públicas — nada é inventado para preencher o espaço.
- **Notch recolhida a seu gosto:** em Ajustes → Geral → Notch recolhida, escolha o que fica à direita da câmera quando nada está ao vivo: bateria (padrão), clima, timer de foco, foco do macOS, data, relógio, nada, ou revezar entre os itens marcados a cada 3, 5, 10 ou 30 s. A notch cresce pelo item mais largo da vez, para não mudar de largura a cada troca; conteúdo ao vivo passa na frente, e com o painel aberto a bateria volta.
- **Indicadores do sistema:** volume e brilho aparecem na notch no lugar do aviso do macOS (as teclas passam pelo Nimbo; ⌥⇧ para passos finos), além de Bluetooth conectando e desconectando (com a carga, quando o macOS informa), foco do macOS ligado e desligado e espelhamento de tela. Pedidos de AirDrop abrem o Nimbus com Aceitar e Recusar, que respondem ao próprio aviso do sistema. Nesses avisos a notch recolhida fica 5% mais alta. O que o Nimbo mostra sai da barra de menus (Som, Tela, Foco e Espelhamento de Tela ficam em "Não mostrar"); desligar em Ajustes → Indicadores devolve o valor anterior. Pede Acessibilidade (teclas e AirDrop) e Acesso Total ao Disco (foco). Ler o AirDrop e o brilho usa caminhos não documentados do macOS e pode parar de funcionar numa atualização do sistema.
- **Clima:** escolha a cidade em Ajustes → Clima (busca pelo nome; Campinas/SP é o padrão). Temperatura, sensação térmica, máximas/mínimas, probabilidade de chuva e próximas cinco horas. Atualiza a cada 20 minutos, com cache local e indicação de falha de conexão.
- **Música:** Apple Music e Spotify por Apple Events públicos, com faixa/artista, progresso, anterior, play/pause e próxima. A faixa e o estado chegam pelas notificações que os próprios players publicam, então aparecem na notch e na aba sem pedir nada e sem consultar o player em repouso. Selecione Música → Conectar para autorizar o controle da reprodução, a capa e a posição exata. O app não abre players nem inicia reprodução automaticamente.
- **Opacidade:** controles independentes para aberto e retraído em Ajustes → Aparência. Preferências persistentes, aplicadas ao fundo sem apagar textos/controles. Reduzir Transparência do macOS mantém o fundo opaco.
- **Dimensões:** painel padrão menor, de 480 × 320 pt. Em Aparência, ajuste largura (400–720 pt) e altura (280–520 pt), com atualização imediata e valores salvos. “Tamanho padrão” restaura apenas as medidas, preservando as opacidades. Nada rola: cada aba mostra o que cabe no tamanho escolhido e se reorganiza na hora, sem barra de rolagem em nenhuma parte do app; a notch retraída mantém seu tamanho.
- **Calendário:** aba com o mês (pontos nos dias com eventos) ao lado da agenda do dia escolhido; em painéis estreitos, a semana numa faixa no alto. Eventos do app Calendário do macOS (iCloud, Google, Exchange…), com a cor de cada calendário, horário, local e “em 12 min” para o próximo. Links do Zoom, Meet, Teams e outros viram o botão **Entrar**; clicar num evento abre no Calendário. Conecte na própria aba ou em Ajustes → Calendário, onde também dá para esconder calendários, eventos de dia todo e convites recusados. Só leitura.
- **Resumo com widgets:** Calendário, Clima, Agentes, Música, Notas e Foco numa grade que sempre preenche o painel. Arraste um widget para mudar de lugar e o canto de baixo para mudar o tamanho; o botão direito tem tamanhos prontos, remover, adicionar e o layout padrão (também em Ajustes → Resumo). Cada widget ajusta o que mostra ao próprio tamanho; clicar abre a aba completa, que cresce a partir dele.
- **Volume por app:** aba Volume com a saída do sistema (troque entre alto-falantes, AirPods…), volume geral e o volume de cada app de 0 a 200%, com mudo, medidor de pico e voltar para 100%. Ajustes salvos por app valem de novo quando ele abre; apps em 100% tocam direto, sem passar pelo mixer. Clique direito numa linha para fixar no topo ou ocultar. Teclado: ↑/↓ escolhem o app, ←/→ mudam 5%, `M` silencia, `0` volta para 100%. Apps com o microfone aberto (chamadas) não são interceptados. Pede a permissão Gravação de Áudio do Sistema; nenhum áudio é gravado nem sai do Mac.
- **Bateria:** carga e carregamento do sistema, atualizados por eventos do IOKit.
- **Foco:** sessões de 15, 25 ou 50 minutos, pausa, retomada, progresso e contador diário. O prazo é salvo; continua correto após repouso ou reinício do app. Há um sinal sonoro ao concluir enquanto o app está aberto.
- **Mac acordado:** evita repouso automático do sistema enquanto ativado. Não impede fechar a tampa nem o comando Repousar. É liberado ao desativar ou sair.
- **Arquivos:** solte até 24 itens na notch ou use o seletor. Arraste para o Finder ou outro app; a lupa mostra o original. Remover ou limpar a bandeja não apaga os arquivos.
- **Notas rápidas:** texto salvo automaticamente neste Mac.
- **Agentes:** aba Agentes com um mascote próprio (uma nuvenzinha) que reage ao Claude Code e ao Codex em tempo real: pensando, trabalhando, malabarismo com subagentes, compactando, pedindo atenção, erro, comemorando ao concluir e cochilando sem atividade. Os olhos seguem o cursor e um clique cutuca. O mascote fica sempre visível na notch, inclusive recolhida. Lista as sessões com o estado e um botão para ir ao terminal de cada uma.
- **Permissões na notch:** quando um agente pede para usar uma ferramenta, a notch abre com um card para Permitir, Negar ou deixar no terminal. Se você responder no terminal primeiro, o card some sozinho.
- **Perguntas e decisões:** quando o Claude faz uma pergunta de múltipla escolha (AskUserQuestion), a notch abre sozinha com as opções e você responde nela, com uma resposta livre se quiser. Quando o turno termina com uma decisão para você no app Claude (a caixa de próximo passo), a notch abre com a pergunta, as opções e o botão Ir para o Claude. Com a notch recolhida, ela abre só o **Nimbus**: a caixa do pedido, um pouco mais estreita que o painel e com a altura do conteúdo, sem abas nem rodapé. Clique no topo para abrir o painel completo. Enquanto houver algo esperando você, a notch não recolhe ao tirar o ponteiro; respondeu, ela fecha sozinha. Abre também em tela cheia.
- **Avisos e Não perturbe:** som ao concluir e ao pedir permissão (no máximo um a cada 10 s). Não perturbe silencia os sons, não abre a notch e deixa as permissões no terminal.
- **Ajustes:** janela com todas as opções (engrenagem no rodapé, menu da barra ou ⌘,): abrir ao iniciar sessão, abrir ao passar o mouse, tempo para recolher, abas visíveis e aba inicial, aparência, widgets do Resumo, agentes, foco, calendário, música, volume e clima.
- **Atualizações:** pela release mais recente do GitHub, em Ajustes → Atualizações, sem `git pull` nem recompilar.
- **Barra de menus:** abrir, fixar, Não perturbe, Ajustes, procurar atualizações e sair, sem ícone permanente no Dock.

O app prefere a tela com câmera integrada. Em uma tela sem notch, usa um painel no centro superior. Recalcula a posição quando a configuração das telas muda.

## Executar

Requer Xcode 16+ ou uma toolchain Swift 6 com o SDK do macOS.

```bash
git clone git@github.com:lancaabruno/nimbo.git
cd nimbo
./scripts/build.sh
```

Antes do primeiro build neste Mac, rode `./scripts/make-signing-cert.sh` uma vez: ele cria o certificado autoassinado "Nimbo Signing" no chaveiro de login (ou importa um `.p12` exportado de outro Mac, com `./scripts/make-signing-cert.sh Nimbo.p12`).

O script compila, assina com o "Nimbo Signing" (ad hoc, com aviso, se ele faltar), gera `dist/Nimbo.zip` e instala uma única cópia em `/Applications/Nimbo.app`, reabrindo o Nimbo se ele estava aberto. Use `--no-install` para gerar só o ZIP. O app é montado numa pasta temporária e nunca fica em `dist/`: se o projeto estiver no iCloud, o File Provider criaria cópias como `Nimbo 2.app` e mexeria na assinatura. Para iniciar com o Mac, ative em Ajustes → Geral → Abrir ao iniciar sessão.

### Atualizações

Ajustes → Atualizações (ou Procurar atualizações… na barra de menus) consulta a última release do GitHub, mostra as novidades e, com um clique, baixa o `Nimbo.zip`, confere identificador, versão e assinatura, troca o app no lugar e reabre. Procura sozinho ao abrir e a cada 6 horas (dá para desligar); nunca instala sem você pedir. O repositório é público, então não usa login nenhum. Só instala um app assinado com o mesmo certificado da cópia instalada: uma release com outra assinatura, mesmo com o identificador certo, é recusada. Antes de trocar o certificado (por exemplo, pelo Developer ID da Apple), publique uma versão ainda assinada com o atual que aceite os dois; senão as cópias instaladas recusam a nova.

Para publicar uma versão, na `main` atualizada e sem alterações:

```bash
./scripts/release.sh 0.4.0
```

Ele roda os testes, compila com essa versão, cria e envia a tag `v0.4.0` e publica a release com o ZIP. A versão do app vem da última tag `vX.Y.Z` (o `Info.plist` só vale antes da primeira) e o número de build, da contagem de commits.

Observação: as releases exigem o certificado "Nimbo Signing" (o `release.sh` não aceita ad hoc). Com a assinatura estável, o macOS mantém as permissões (Acessibilidade, Gravação de Áudio do Sistema, Automação) entre builds e atualizações; quem vem de uma versão assinada ad hoc dá as permissões de novo uma única vez. Guarde um `.p12` do certificado num lugar seguro fora deste Mac: com outro certificado, todos perdem as permissões de novo e as atualizações automáticas param de aceitar o app.

Os builds usam o hardened runtime, que impede outros programas de injetar código no Nimbo. Cada acesso protegido que o app usa (Agenda, Automação para Música e Spotify, áudio do Mixer) precisa estar em `Resources/Nimbo.entitlements`: sem a entrada, o macOS nega o acesso sem avisar.

### Site

A página de download fica em `site/` (HTML estático, sem build) e é publicada pela Vercel em [nimbo-notch.app](https://nimbo-notch.app). O botão aponta para o `Nimbo.zip` da última release, e a versão, o tamanho e as novidades vêm da API do GitHub quando a página abre: uma release nova não pede deploy.

Pushes na `main` não publicam o site (`site/vercel.json`). Ele vai ao ar toda segunda-feira às 12h UTC e quando alguém pede:

```bash
gh workflow run deploy-site.yml
```

O workflow precisa dos segredos `VERCEL_TOKEN`, `VERCEL_ORG_ID` e `VERCEL_PROJECT_ID` no repositório. Pull requests que mexem no site ganham uma prévia da Vercel.

O QR Code do Pix (`site/assets/pix-qr.svg`) sai de `scripts/make-pix-qr.swift`, que confere o código e lê o QR de volta antes de salvar. Para trocar a chave, gere de novo e ponha o código que ele imprime no `data-code` do botão "Copiar código Pix":

```bash
swift scripts/make-pix-qr.swift --key <chave aleatória> --name NIMBO --city 'São Paulo'
```

Desenvolvimento e testes:

```bash
open Package.swift   # abre o pacote no Xcode
swift test
./scripts/build.sh debug
```

## Estrutura

| Pasta | Responsabilidade |
| --- | --- |
| `Sources/NimboCore` | Timer, mola de animação, geometria, grade do Resumo, agenda do calendário, prioridade do conteúdo ao vivo, faixa de música, modelos do Open-Meteo, estados dos agentes, HTTP local e hooks, assinatura de código |
| `Sources/NimboMixer` | Volume por app: Core Audio Process Taps, saída do sistema e a aba Volume |
| `Sources/Nimbo` | Painel AppKit, views SwiftUI e serviços locais |
| `Tests/NimboCoreTests` | Timer, geometria, mola, grade do Resumo, agenda do calendário, prioridade do conteúdo ao vivo, notificações dos players, clima, estados dos agentes, HTTP local, filtro de pedidos e instalação dos hooks, assinatura das atualizações |
| `Tests/NimboMixerTests` | Mixer com dependências falsas, processamento do áudio, permissão e textos |
| `Resources` | Identidade e metadados do app |
| `scripts` | Compilação do bundle e ícone desenhado em AppKit |
| `site` | Página de download (nimbo-notch.app) |
| `.github/workflows` | Testes, build e artefato de instalação; deploy semanal do site |

`AppModel` possui os serviços e o estado do painel. `PanelController` cuida apenas da janela e das telas. As views recebem as dependências explicitamente. O timer só agenda atualizações enquanto roda; a bateria usa notificações do sistema.

A animação atualiza o tamanho real da janela a 60 Hz somente durante a transição (900 ms ao abrir, 700 ms ao fechar). A mola foi desacelerada junto com a duração para tornar o movimento mais calmo. Preserva posição e velocidade ao inverter a direção; o conteúdo mantém sua largura e é revelado por recorte. As escolhas de interface e movimento seguem o [Impeccable](https://github.com/pbakaus/impeccable) e estão registradas em [DESIGN.md](DESIGN.md).

## Dados e limites desta versão

- Não há conta, telemetria nem monitoramento da área de transferência. O clima faz chamadas HTTPS ao Open-Meteo com as coordenadas da cidade escolhida, sem pedir localização do dispositivo; a busca de cidades envia só o nome digitado. Dados meteorológicos: [Open-Meteo](https://open-meteo.com/), sob [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/); geocodificação baseada em [GeoNames](https://www.geonames.org/).
- A detecção de tela cheia usa sinais de apresentação do AppKit e metadados de posição das janelas do Window Server. Não lê títulos nem imagens de outras janelas e não requer acesso à gravação da tela ou Acessibilidade. Em tela cheia, observa apenas movimentos/arrastes do mouse para reativar a notch invisível; não registra teclas nem armazena posições.
- Notas, timer, contador e o layout do Resumo ficam no domínio local `com.lancaabruno.nimbo` do UserDefaults. Não há criptografia adicional nem sincronização.
- O calendário é lido pelo EventKit, com a permissão Calendários (Acesso Total) pedida só ao conectar. Os eventos ficam na memória do Nimbo e não saem do Mac; nada é criado nem alterado. Se o acesso foi negado, libere em Ajustes do Sistema → Privacidade e Segurança → Calendários.
- A bandeja guarda referências temporárias. Esvazia ao sair; arquivos movidos ou apagados na origem deixam de estar disponíveis.
- Mostrar a faixa não depende de permissão: os players Apple Music e Spotify publicam título, artista, duração e estado numa notificação pública do macOS, que o Nimbo apenas escuta. O controle da reprodução, a capa e a posição exata dependem da permissão de Automação para cada player. Metadados e comandos são locais; o app não lê conteúdo de outros apps. Players em navegadores não são controlados nesta versão. Se o acesso foi negado, libere Nimbo em Ajustes do Sistema → Privacidade e Segurança → Automação.
- O volume por app intercepta só os apps que você alterou, por um *process tap* e um dispositivo agregado privado. Sem a permissão Gravação de Áudio do Sistema, nenhum app é interceptado e os ajustes ficam salvos. Libere em Ajustes do Sistema → Privacidade e Segurança → Gravação de Tela e Áudio do Sistema.
- Os agentes falam com o Nimbo por um servidor HTTP que só escuta em `127.0.0.1:48233` e só aceita pedidos no formato do script (JSON, `Host` 127.0.0.1, sem `Origin`): um site aberto no navegador não consegue mandar eventos nem abrir cards. Em Ajustes → Agentes, Conectar adiciona hooks do Nimbo a `~/.claude/settings.json` ou `~/.codex/hooks.json` (uma cópia fica em `.nimbo-backup`), sem mexer nos hooks de outros apps; Desconectar remove só os do Nimbo. Os hooks chamam `~/Library/Application Support/Nimbo/nimbo-hook.sh`, que envia o evento com `curl`. Com o Nimbo fechado o agente segue normalmente. O Codex precisa de `[features] hooks = true` no `~/.codex/config.toml`.
- Não há brilho, Face ID, agente de IA ou histórico de clipboard nesta versão.
- O executável de desenvolvimento não é notarizado. Assinatura Developer ID e distribuição de releases são etapas futuras.

## Diagnóstico do volume

Lista os apps que o Core Audio vê e sai, sem alterar nada:

```bash
dist/Nimbo.app/Contents/MacOS/Nimbo --list
```

Passa um app pelo mixer em 100% por 4 s e mostra o layout dos streams e o pico de cada canal. Feche o Nimbo antes:

```bash
open -n -W --stdout /dev/stdout dist/Nimbo.app --args --diagnose com.spotify.client
```

## Validação manual

1. Abra o app, teste hover, fixação, clique no cabeçalho e Esc.
2. Inicie uma sessão, pause, retome, saia e abra novamente: o prazo deve continuar correto.
3. Salve uma nota, reinicie o app e confira o texto.
4. Adicione arquivos pelo seletor e por arraste. Remova da bandeja e confira que os originais permanecem.
5. Ative “Manter o Mac acordado”, confira a assertion de energia com `pmset -g assertions`, desative e confira a liberação.
6. Confira bateria/carregamento, troca de Spaces, tela cheia, repouso e monitor externo no hardware de destino.
7. Abra/feche e reverta rapidamente a notch; confira continuidade, recorte e alinhamento superior. Repita com Reduzir Movimento.
8. Abra Clima, atualize e teste sem rede: a última previsão deve permanecer identificada como cache. Troque a cidade em Ajustes → Clima e confira o nome e o horário local na aba.
9. Conecte cada player instalado, teste play/pause/anterior/próxima e encerre o player. Confira também os estados sem permissão e sem faixa.
    - Com o painel fechado: toque algo e confira a capa e a onda na notch, que deve alargar e voltar ao normal ao pausar. Inicie uma sessão de foco e confira que o tempo restante assume o lugar da música; termine-a e a música volta. Ligue e desligue o carregador e confira o aviso de alguns segundos na frente dos dois. Sem nada ao vivo, o mascote fica com o lugar.
10. Mude as opacidades, recolha/abra e reinicie. Confira que os valores permanecem independentes; Restaurar retorna ambos a 100%.
11. Ajuste largura e altura ao mínimo/máximo e confira as abas. Reinicie para verificar persistência; Restaurar retorna as dimensões a 480 × 320 pt.
12. Entre em tela cheia nativa e fullscreen sem bordas na tela da notch: ela deve desaparecer recolhida, expandir pelo mouse e sumir ao sair da área. Saia da tela cheia e confira a opacidade original. Repita com o painel fixado e com outro monitor.
13. Abra Volume, permita a Gravação de Áudio do Sistema e toque algo. Mude o volume de um app, silencie, volte para 100% e troque a saída. Reinicie o app e confira que o ajuste continua valendo. Numa chamada, o app deve aparecer como “Microfone em uso”.
14. Em Ajustes → Agentes, conecte o Claude Code. Numa sessão nova, confira os estados do mascote, um pedido de permissão (Permitir, Negar e responder no terminal), uma pergunta com opções respondida na notch, a caixa de decisão do app Claude abrindo a notch sozinha e Não perturbe. Desconecte e confira que só os hooks do Nimbo saíram.
15. Abra Calendário e conecte. Confira os pontos nos dias com eventos, a agenda do dia escolhido, "em N min", o botão Entrar num evento com link do Meet ou Zoom e o clique abrindo o evento no Calendário. Crie um evento no app Calendário e confira que aparece sem reabrir o Nimbo. Esconda um calendário em Ajustes → Calendário. Repita negando o acesso.
16. No Resumo, arraste um widget sobre outro e solte; aumente e diminua um pelo canto; use o botão direito para tamanhos, remover e adicionar; arraste até a borda do painel e confira que ele não recolhe. Reinicie e confira o layout. Com o painel no tamanho mínimo e no máximo, confira que nenhuma aba mostra barra de rolagem nem conteúdo cortado.

## Próximas versões

Prioridade: validar estabilidade no uso diário e em diferentes MacBooks. Depois, adicionar preferências de tela, outras cidades e distribuição assinada.

O volume por app foi trazido do projeto [volume_mixer](https://github.com/eduardobispof/volume_mixer). O acompanhamento de agentes é inspirado no [Clawd on Desk](https://github.com/rullerzhou-afk/clawd-on-desk), com mascote, animações e código próprios: nenhuma arte ou código do Clawd está no Nimbo.

Projeto independente. Não usa código, marca nem serviços do Sapphire.
