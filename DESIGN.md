# Nimbo · Interface nativa

O app é uma ferramenta de consulta e ação rápida no topo da tela. O acabamento segue o Impeccable, preservando a identidade existente e as convenções de macOS/AppKit. Referências: https://github.com/pbakaus/impeccable (animate, polish, craft-floor).

## Superfície e hierarquia

- A silhueta preta se une à câmera. O recorte físico permanece livre de controles.
- Texto branco, secundário em branco a 65%. Acento do tema escolhido em Aparência (só a cor muda): Menta 0.65/0.94/0.77 (padrão), Vermelho 1/0.3/0.3, Azul oceano 0.16/0.56/1, Rosa cereja 1/0.52/0.72 e Roxo profundo 0.62/0.46/1. Todos aceitam texto preto por cima (contraste ≥ 4,5:1) e aparecem sobre o preto da notch. Avisos continuam laranja; erro, cinza-azulado.
- Fonte do sistema arredondada; números de tempo, temperatura e percentuais com dígitos tabulares.
- Painel padrão de 480 × 320 pt. Em Aparência, largura ajustável de 400 a 720 pt e altura de 280 a 520 pt, limitadas à tela disponível. A notch retraída preserva as medidas da câmera.
- Abas Foco, Clima, Música, Volume, Agentes, Arquivos e Notas; cada uma pode ser escondida em Ajustes (sempre fica ao menos uma). Em larguras menores, mostrar os títulos sem ícones; adaptar o foco e o clima e permitir rolagem quando a altura não comportar o conteúdo. Todas as opções ficam na janela de Ajustes (engrenagem no rodapé, menu da barra ou ⌘,).
- Preservar estados reais: carregando, sem rede, cache desatualizado, player fechado, player não autorizado e nenhuma faixa. Não fabricar conteúdo para preencher a UI.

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

## Mascote

- Dois personagens originais, escolhidos em Aparência, desenhados em código (Canvas), sem imagens. Bochechas, sombra e efeitos seguem a cor do tema.
  - Nimbo: uma nuvem pequena, branca, com bochechas e sombra na cor do tema.
  - Bittie: um bichinho de 8 bits com antena, numa grade de 22 × 22 pixels (1 pt por pixel na notch). Movimento só em pixels inteiros; a luz da antena acompanha o humor. Os mesmos estados do Nimbo, traduzidos para pixels: subagentes viram Bitties em miniatura, o erro traz uma nuvenzinha de chuva sobre a cabeça e os brilhos alternam a cor do tema com dourado.
  - Blake: um robô sóbrio, para quem prefere algo menos infantil. Cabeça lisa com visor escuro e olhos em barra que brilham na cor do tema; sem bochechas nem boca. Sério, nunca bravo: movimentos menores e efeitos discretos (anel de carregamento ao pensar, linha que varre o visor ao trabalhar, drones em órbita, selo de aviso laranja, triângulo de erro que pulsa devagar, selo de visto ao concluir).
- Estados: aguardando (respira e pisca), pensando (bolhas menta), trabalhando (teclas), subagentes (nuvenzinhas em órbita), compactando (aperta e solta), atenção (exclamação laranja), erro (chuva), concluído (pulos e brilhos), dormindo (zzz). Clique cutuca.
- O mascote fica sempre na notch, inclusive recolhida, no lugar do ícone. Quando a notch recolhida está mostrando uma atividade ao vivo ou a música, o mascote dá o lugar e volta junto com a revelação do painel, ao lado do conteúdo ao vivo. Na notch, cada humor tem um ciclo de quadros desenhado uma vez e tocado pelo Core Animation (12 quadros/s; 4 dormindo; aguardando, só a piscada), sem trabalho do app a cada quadro. Fica parado com a notch invisível (tela cheia) ou a tela apagada. Na aba Agentes, 30 Hz enquanto ela está aberta. "Animar o mascote na notch" ou Reduzir Movimento o deixam parado.
- Bateria: nada consulta o sistema em intervalos curtos com o painel fechado. Música não pergunta nada em repouso: ouve as notificações do player e só consulta a posição com a aba aberta; o volume por app só checa os processos com a aba aberta (1 s) ou com algum app passando pelo mixer (3 s); a detecção de tela cheia usa notificações e uma checagem de reserva a cada 2 s.
