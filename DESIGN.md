# Nimbo · Interface nativa

O app é uma ferramenta de consulta e ação rápida no topo da tela. O acabamento segue o Impeccable, preservando a identidade existente e as convenções de macOS/AppKit. Referências: https://github.com/pbakaus/impeccable (animate, polish, craft-floor).

## Superfície e hierarquia

- A silhueta preta se une à câmera. O recorte físico permanece livre de controles.
- Texto branco, secundário em branco a 65%, acento menta RGB 0.65/0.94/0.77.
- Fonte do sistema arredondada; números de tempo, temperatura e percentuais com dígitos tabulares.
- Painel de 560 pt, corpo de 324 pt; abas Foco, Clima, Música, Arquivos e Notas. Aparência é um ajuste secundário no rodapé e no menu.
- Preservar estados reais: carregando, sem rede, cache desatualizado, player fechado, player não autorizado e nenhuma faixa. Não fabricar conteúdo para preencher a UI.

## Movimento

- Momento principal: expandir a notch a partir do centro superior, preservando a conexão com a câmera.
- Expansão com mola amortecida de 460 ms e overshoot aproximado de 2–3%. Largura e altura têm respostas ligeiramente diferentes para um wobble discreto.
- Fechamento em 320 ms. Reverter uma interação conserva posição e velocidade; nunca reinicia da extremidade anterior.
- O conteúdo é recortado pela silhueta e ganha opacidade durante a expansão. Não comprimir colunas e textos a cada frame.
- Timer de animação somente durante a transição, limitado a 60 Hz. Sem loops decorativos em repouso.
- Reduzir Movimento do macOS elimina o deslocamento e o bounce. Reduzir Transparência mantém o fundo opaco.

## Opacidade

- Preferências independentes de 0 a 100% para aberto e retraído, persistidas localmente.
- Aplicar ao fundo e às superfícies; texto e controles preservam sua opacidade.
- Interpolar a opacidade junto com a expansão para evitar saltos.

## Integrações

- Clima de Campinas/SP pelo Open-Meteo, com cache local, atualização a cada 20 minutos e crédito visível.
- Música via Apple Events públicos de Apple Music e Spotify. Pedir acesso somente ao conectar; não abrir players nem iniciar reprodução em segundo plano.
