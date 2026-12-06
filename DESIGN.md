# Nimbo · Interface nativa

O app é uma ferramenta de consulta e ação rápida no topo da tela. O acabamento segue o Impeccable, preservando a identidade existente e as convenções de macOS/AppKit. Referências: https://github.com/pbakaus/impeccable (animate, polish, craft-floor).

## Superfície e hierarquia

- A silhueta preta se une à câmera. O recorte físico permanece livre de controles.
- Texto branco, secundário em branco a 65%, acento menta RGB 0.65/0.94/0.77.
- Fonte do sistema arredondada; números de tempo, temperatura e percentuais com dígitos tabulares.
- Painel padrão de 480 × 320 pt. Em Aparência, largura ajustável de 400 a 720 pt e altura de 280 a 520 pt, limitadas à tela disponível. A notch retraída preserva as medidas da câmera.
- Abas Foco, Clima, Música, Volume, Arquivos e Notas. Em larguras menores, mostrar os títulos sem ícones; adaptar o foco e o clima e permitir rolagem quando a altura não comportar o conteúdo. Aparência permanece no rodapé e no menu.
- Preservar estados reais: carregando, sem rede, cache desatualizado, player fechado, player não autorizado e nenhuma faixa. Não fabricar conteúdo para preencher a UI.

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

- Clima de Campinas/SP pelo Open-Meteo, com cache local, atualização a cada 20 minutos e crédito visível.
- Música via Apple Events públicos de Apple Music e Spotify. Pedir acesso somente ao conectar; não abrir players nem iniciar reprodução em segundo plano.
- Volume por app via Core Audio Process Taps. Interceptar só apps alterados; em 100% o app toca direto. Pedir a permissão Gravação de Áudio do Sistema ao primeiro ajuste ou pelo aviso da aba. Medidor de pico só com a aba visível. Nunca interceptar apps com o microfone aberto.
