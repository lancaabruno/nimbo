# Nimbo · Interface nativa

O app é uma ferramenta de consulta e ação rápida no topo da tela. O acabamento segue o Impeccable, preservando a identidade existente e as convenções de macOS/AppKit. Referências: https://github.com/pbakaus/impeccable (animate, polish, craft-floor).

## Superfície e hierarquia

- A silhueta preta se une à câmera. O recorte físico permanece livre de controles.
- Cantos do painel aberto iguais aos das janelas do macOS: contínuos (squircle), 16 pt no macOS 26 e 27 e 10 pt até o macOS 15. Na notch valem para os cantos de baixo; os ombros do topo continuam.
- Formato em Aparência: Notch (padrão, colada à câmera) ou Dynamic Island, uma ilha preta em cápsula (por padrão 3 pt abaixo do topo) que, conforme abre, troca a cápsula pelos cantos das janelas do macOS. A ilha abre com uma mola mais viva (≈ 7% de overshoot) e, ao fechar, aperta até 6% antes de assentar. O vão acima dela continua sensível ao mouse. A ilha recolhida tem tamanho próprio, ajustável em Aparência (padrão 160 × 28 pt; largura de 80 a 280 pt, altura de 24 a 40 pt), com margem lateral de 14 pt. A largura escolhida é o mínimo: a ilha recolhida mede o que está mostrando (música, foco, avisos, o item da vez) e cresce ou encolhe com a mesma mola para caber, com os dois lados simétricos; nunca fica menor que a câmera, quando há uma. A posição da ilha também é ajustável (horizontal da esquerda à direita; vertical em pontos, do topo (3 pt abaixo da borda, o mais alto e o padrão) até a base; padrão no centro do topo). Até 6 pt de vão acima da ilha continuam sensíveis ao mouse: a ilha recolhida marca o ponto e o painel aberto cresce dali, empurrado para dentro da tela quando não cabe. A notch fica sempre no centro do topo, colada à câmera.
- Texto branco, secundário em branco a 65%. Acento do tema escolhido em Aparência (só a cor muda): Menta 0.65/0.94/0.77 (padrão), Vermelho 1/0.3/0.3, Azul oceano 0.16/0.56/1, Rosa cereja 1/0.52/0.72 e Roxo profundo 0.62/0.46/1. Todos aceitam texto preto por cima (contraste ≥ 4,5:1) e aparecem sobre o preto da notch. Avisos continuam laranja; erro, cinza-azulado.
- Fonte do sistema arredondada; números de tempo, temperatura e percentuais com dígitos tabulares.
- Painel padrão de 480 × 320 pt. Em Aparência, largura ajustável de 400 a 720 pt e altura de 280 a 520 pt, limitadas à tela disponível. A notch retraída preserva as medidas da câmera.
- Abas Foco, Clima, Calendário, Música, Resumo, Volume, Agentes, Arquivos e Notas; cada uma pode ser escondida em Ajustes (sempre fica ao menos uma). A barra usa a forma mais completa que cabe para todas as abas ao mesmo tempo: ícone e título, só o título ou só o ícone (com o nome na dica e no VoiceOver). Todas as opções ficam na janela de Ajustes (engrenagem no rodapé, menu da barra ou ⌘,).
- Nenhuma barra de rolagem no Nimbo. Cada página recebe o tamanho exato da área (`notchPageSize`) e escolhe o que mostrar para caber: tirar detalhes secundários antes dos principais, encolher a capa e os números grandes, trocar listas de duas linhas por uma linha só e contar o resto ("+3 mais"). O Foco leva o "Manter o Mac acordado" para um botão na coluna da direita; o Clima troca as próximas horas por uma faixa de uma linha e, sem altura, as esconde; a Música tira o título da aba. Listas que dependem do uso (apps no Volume, arquivos, sessões, um pedido longo do agente) e as seções longas dos Ajustes ainda rolam pelo trackpad, sem barra. O editor das notas também não mostra barra.
- Preservar estados reais: carregando, sem rede, cache desatualizado, player fechado, player não autorizado e nenhuma faixa. Não fabricar conteúdo para preencher a UI.

## Resumo e widgets

- O Resumo é uma grade de 4 colunas que sempre preenche a página: as linhas dividem a altura disponível, então nada rola. Cada widget ocupa colunas e linhas (Pequeno 1 × 1, Largo 2 × 1, Grande 2 × 2, Faixa 4 × 1, Extra grande 4 × 2) e segue uma ordem; o encaixe é denso, cada um no primeiro lugar livre.
- Widgets: Calendário, Clima, Agentes, Música, Notas e Foco. Padrão: Calendário largo, Clima e Agentes pequenos em cima; Música e Notas largos embaixo. O Foco começa fora e entra pelo menu.
- Mover: arrastar um widget (a partir de 5 pt; menos que isso é clique e abre a aba). Ele sobe 4%, ganha sombra e segue o mouse; passar por cima de outro toma o lugar dele e os demais abrem espaço com a mola. Células livres aparecem tracejadas enquanto se arruma.
- Redimensionar: o canto de baixo à direita aparece ao passar o mouse; arrastar muda o tamanho em passos da grade. Um tamanho que passaria do limite de linhas (de 2 a 4, pela altura do painel, com linhas de ao menos 56 pt) é recusado. Se o painel diminuir depois, a grade continua valendo e as linhas apertam.
- Botão direito: abrir a aba, tamanhos prontos, remover, adicionar os que estão fora e o layout padrão. Os mesmos controles ficam em Ajustes → Resumo, e o VoiceOver tem ações para abrir, mover, aumentar, diminuir e remover.
- O conteúdo de cada widget decide pelo tamanho que recebe, sem medir a cada quadro: o cabeçalho some quando falta altura e encurta (sem seta, sem ícone) quando falta largura, nunca cortando o título; o Clima mostra as próximas horas que couberem; o Calendário mostra o próximo compromisso num widget pequeno e, nos largos, os eventos em colunas, com horário primeiro e "+N mais"; a Música vira capa com play, linha com controles ou capa grande com os três botões.
- Enquanto um widget é arrastado ou redimensionado, o painel não recolhe.

## Conteúdo ao vivo

- A notch recolhida mostra o que está acontecendo agora, não só a bateria. Um lado da câmera recebe a imagem (capa do álbum, ícone da atividade ou o mascote); o outro, o indicador curto (tempo restante, carga ou a onda da música), sempre antes da bateria.
- Só um conteúdo ocupa o lugar, por prioridade: atividade ao vivo, música e então agentes. Empate dentro da mesma prioridade mantém a ordem das fontes (a tomada vem antes do foco, que é mais longo).
- Atividades ao vivo são as do próprio Nimbo, por APIs públicas: a sessão de foco em andamento e um aviso de quatro segundos ao entrar ou sair da tomada. O macOS não expõe as Live Activities do sistema nem as do iPhone a apps de terceiros; nada é inventado para preencher o lugar. Fontes novas entram pelo mesmo valor `NotchActivity`, sem tocar na view.
- A notch recolhida cresce e encolhe com a mesma mola da expansão para caber o conteúdo da vez, preservando a largura da câmera como mínimo. Sem conteúdo ao vivo, volta à medida de sempre.
- A onda da música informa só o estado real: pulsa tocando, para em pausa. Nada de nível de áudio simulado. Fica parada com Reduzir Movimento, em tela cheia e com a tela apagada.

## Indicadores do sistema

- Volume e brilho têm prioridade sobre tudo por 1,6 s: ícone à esquerda da câmera, barra de nível à direita. Com Acessibilidade, as teclas de mídia passam pelo Nimbo e o aviso do macOS não aparece; sem ela, só mudanças de volume são acompanhadas e o aviso do sistema aparece junto.
- Bluetooth, foco do macOS e espelhamento são avisos de 4 s, como a tomada. Foco e espelhamento ligados ficam como símbolo fixo antes da bateria, no lugar do item que o Nimbo escondeu da barra de menus.
- Nos avisos do sistema a notch recolhida cresce 5% na altura e só o necessário na largura.
- AirDrop abre o Nimbus com Aceitar e Recusar, que apertam os botões do aviso do macOS. Se o aviso for respondido ou sumir no sistema, a caixa fecha sozinha.
- Nada consulta o sistema em intervalos curtos: volume por listener do Core Audio, Bluetooth por notificação do IOBluetooth, foco por observação da pasta (com conferência a cada 30 s), espelhamento pelo callback de reconfiguração das telas e AirDrop pelo observador de Acessibilidade.

## Movimento

- Momento principal: expandir a notch a partir do centro superior, preservando a conexão com a câmera.
- Expansão com mola amortecida de 900 ms e overshoot aproximado de 2–3%. Largura e altura têm respostas ligeiramente diferentes para um wobble discreto.
- Fechamento em 700 ms. Reverter uma interação conserva posição e velocidade; nunca reinicia da extremidade anterior.
- O conteúdo é recortado pela silhueta e ganha opacidade durante a expansão. Não comprimir colunas e textos a cada frame.
- Trocar de aba: a seleção desliza na barra e a página entra pelo lado da aba escolhida (28 pt e opacidade), com mola de 0,42 s. Do Resumo, a aba nasce do widget tocado e cresce até ocupar o painel enquanto o Resumo avança na direção dele e some; voltar ao Resumo faz o caminho inverso, encolhendo a página para dentro do widget. Com Reduzir Movimento, só troca de opacidade.
- Timer de animação somente durante a transição, limitado a 60 Hz. Sem loops decorativos em repouso.
- Reduzir Movimento do macOS elimina o deslocamento e o bounce. Reduzir Transparência mantém o fundo opaco.

## Opacidade

- Preferências independentes de 0 a 100% para aberto e retraído, persistidas localmente.
- Aplicar ao fundo e às superfícies; texto e controles preservam sua opacidade.
- Interpolar a opacidade junto com a expansão para evitar saltos.
- Em tela cheia na tela da notch, aplicar visibilidade zero ao painel inteiro quando retraído, preservando as preferências. Revelar junto com a expansão pelo mouse; recolher ao sair da área. A área de hover continua ativa independentemente da transparência, inclusive com Reduzir Transparência ativo.

## Integrações

- Clima da cidade escolhida nos Ajustes (Campinas/SP por padrão) pelo Open-Meteo, com cache local, atualização a cada 20 minutos e crédito visível.
- Música via Apple Events públicos de Apple Music e Spotify. Pedir acesso somente ao conectar; não abrir players nem iniciar reprodução em segundo plano. A faixa e o estado chegam pelas notificações públicas dos próprios players (`com.apple.Music.playerInfo` e `com.spotify.client.PlaybackStateChanged`), que não custam nada em repouso e não exigem Automação: por isso a notch recolhida acompanha a música sem consultar ninguém. Apple Events só para a capa e a posição exata, um por troca de faixa ou com a aba aberta.
- Volume por app via Core Audio Process Taps. Interceptar só apps alterados; em 100% o app toca direto. Pedir a permissão Gravação de Áudio do Sistema ao primeiro ajuste ou pelo aviso da aba. Medidor de pico só com a aba visível. Nunca interceptar apps com o microfone aberto.
- Agentes pelos hooks oficiais do Claude Code e do Codex, num servidor só em 127.0.0.1. Alterar as configurações dos agentes apenas quando o usuário clicar em Conectar, com cópia de segurança e sem tocar em hooks de terceiros. Pedidos de permissão sem resposta voltam ao terminal antes do tempo limite do hook.

- Calendário pelo EventKit, lendo o app Calendário do macOS (iCloud, Google, Exchange e outras contas do Mac). Pedir Acesso Total só quando o usuário clicar em Conectar (na aba, no widget, nos Ajustes ou nas boas-vindas); negado, levar aos Ajustes do Sistema. Só leitura: nada é criado nem alterado. Sem consultas em intervalos: o EventKit avisa mudanças e a virada do dia também; os rótulos ("em 12 min", "Agora") andam com uma TimelineView por minuto. Eventos cancelados e convites recusados ficam de fora (o recusado pode voltar em Ajustes → Calendário), assim como calendários escondidos ali. Links de videochamada (Zoom, Meet, Teams, Webex, FaceTime…) na URL, no local ou nas notas viram o botão Entrar. Clicar num evento abre no Calendário.

## Mascote

- Dois personagens originais, escolhidos em Aparência, desenhados em código (Canvas), sem imagens. Bochechas, sombra e efeitos seguem a cor do tema.
  - Nimbo: uma nuvem pequena, branca, com bochechas e sombra na cor do tema.
  - Bittie: um bichinho de 8 bits com antena, numa grade de 22 × 22 pixels (1 pt por pixel na notch). Movimento só em pixels inteiros; a luz da antena acompanha o humor. Os mesmos estados do Nimbo, traduzidos para pixels: subagentes viram Bitties em miniatura, o erro traz uma nuvenzinha de chuva sobre a cabeça e os brilhos alternam a cor do tema com dourado.
  - Blake: um robô sóbrio, para quem prefere algo menos infantil. Cabeça lisa com visor escuro e olhos em barra que brilham na cor do tema; sem bochechas nem boca. Sério, nunca bravo: movimentos menores e efeitos discretos (anel de carregamento ao pensar, linha que varre o visor ao trabalhar, drones em órbita, selo de aviso laranja, triângulo de erro que pulsa devagar, selo de visto ao concluir).
  - Zen: um gato malhado de tom sóbrio. Olhos amendoados e calmos, com a pálpebra um pouco baixa; boca fechada com um sorriso discreto; movimentos contidos. Sem coração nem boca aberta: o concluído é um selo de visto na cor do tema e olhos contentes; cutucado, só fecha os olhos por um instante.
  - Echo: um orbe de ondas circulares. Núcleo de luz com um anel fino, quatro marcas em cruz e quatro anéis de ondas sobrepostos (harmônicos inteiros do ângulo, com brilho largo por baixo e traço fino por cima), na cor do tema. Cada humor muda as ondas: respiram devagar aguardando, um cometa percorre o anel pensando, ondas rápidas em rajadas trabalhando, um ponto em órbita por subagente, aperta e solta compactando, laranja com ondas que saem do orbe na atenção, cinza-azulado e tracejado no erro, assenta num círculo quase perfeito com uma onda de saída no concluído, apagado e lento dormindo; cutucado, as ondas dão um salto. O orbe segue o cursor de leve. Cada humor tem um ciclo próprio em que toda onda fecha a volta, e as ondas continuam se mexendo mesmo aguardando (os outros mascotes só piscam). Traços com no mínimo 0,7 pt, para ler a 22 pt. Trocas de humor não saltam: em 0,7 s o humor novo entra por cima da mistura que está na tela (forma das ondas, cor, brilho e efeitos ponderados), e uma troca no meio de outra continua de onde estava. A cutucada sobe em 0,1 s e assenta em 0,8 s, com um tremor amortecido e uma onda de saída. Na notch, a troca de ciclo é uma fusão de 0,45 s.
- Estados: aguardando (respira e pisca), pensando (bolhas menta), trabalhando (teclas), subagentes (nuvenzinhas em órbita), compactando (aperta e solta), atenção (exclamação laranja), erro (chuva), concluído (pulos e brilhos), dormindo (zzz). Clique cutuca.
- O mascote fica sempre na notch, inclusive recolhida, no lugar do ícone. Quando a notch recolhida está mostrando uma atividade ao vivo ou a música, o mascote dá o lugar e volta junto com a revelação do painel, ao lado do conteúdo ao vivo. Na notch, cada humor tem um ciclo de quadros desenhado uma vez e tocado pelo Core Animation (12 quadros/s; 4 dormindo; aguardando, só a piscada), sem trabalho do app a cada quadro. Fica parado com a notch invisível (tela cheia) ou a tela apagada. Na aba Agentes, 30 Hz enquanto ela está aberta. "Animar o mascote na notch" ou Reduzir Movimento o deixam parado.
- Bateria: nada consulta o sistema em intervalos curtos com o painel fechado. Música não pergunta nada em repouso: ouve as notificações do player e só consulta a posição com a aba aberta; o volume por app só checa os processos com a aba aberta (1 s) ou com algum app passando pelo mixer (3 s); a detecção de tela cheia usa notificações e uma checagem de reserva a cada 2 s.
