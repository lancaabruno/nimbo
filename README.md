# Nimbo

Uma notch mais tranquila para o Mac. Um app nativo, pequeno e local, inspirado na interação de painéis junto à câmera do MacBook.

**Versão 0.1.0 · macOS 14 ou superior · SwiftUI + AppKit · sem dependências externas**

## O que já funciona

- **Painel expansível:** passe o mouse pela notch; retire o cursor para recolher. O alfinete mantém o painel aberto. Clique no cabeçalho ou pressione Esc com o painel ativo para fechar.
- **Bateria:** carga e carregamento do sistema, atualizados por eventos do IOKit.
- **Foco:** sessões de 15, 25 ou 50 minutos, pausa, retomada, progresso e contador diário. O prazo é salvo; continua correto após repouso ou reinício do app. Há um sinal sonoro ao concluir enquanto o app está aberto.
- **Mac acordado:** evita repouso automático do sistema enquanto ativado. Não impede fechar a tampa nem o comando Repousar. É liberado ao desativar ou sair.
- **Arquivos:** solte até 24 itens na notch ou use o seletor. Arraste para o Finder ou outro app; a lupa mostra o original. Remover ou limpar a bandeja não apaga os arquivos.
- **Notas rápidas:** texto salvo automaticamente neste Mac.
- **Barra de menus:** abrir, fixar e sair, sem ícone permanente no Dock.

O app prefere a tela com câmera integrada. Em uma tela sem notch, usa um painel no centro superior. Recalcula a posição quando a configuração das telas muda.

## Executar

Requer Xcode 16+ ou uma toolchain Swift 6 com o SDK do macOS.

```bash
git clone git@github.com:lancaabruno/nimbo.git
cd nimbo
./scripts/build.sh
open dist/Nimbo.app
```

O script compila para a arquitetura da máquina e gera um `.app` com assinatura local ad hoc e `dist/Nimbo.zip` para instalação. Para usar diariamente, extraia o ZIP e copie o app para a pasta Aplicativos. Para iniciar com o Mac, adicione o app em Ajustes do Sistema → Geral → Itens de Início.

O bundle é assinado e empacotado em uma pasta temporária. Se o projeto estiver no iCloud, o File Provider pode adicionar metadados ao `.app` de desenvolvimento em `dist/`; use o ZIP e instale fora das pastas sincronizadas para preservar a assinatura.

Desenvolvimento e testes:

```bash
open Package.swift   # abre o pacote no Xcode
swift test
./scripts/build.sh debug
```

## Estrutura

| Pasta | Responsabilidade |
| --- | --- |
| `Sources/NimboCore` | Máquina de estados do timer e medidas do painel, sem UI |
| `Sources/Nimbo` | Painel AppKit, views SwiftUI e serviços locais |
| `Tests/NimboCoreTests` | Pausa, retomada, repouso, restauração e geometria |
| `Resources` | Identidade e metadados do app |
| `scripts` | Compilação do bundle e ícone desenhado em AppKit |
| `.github/workflows` | Testes, build e artefato de instalação no GitHub Actions |

`AppModel` possui os serviços e o estado do painel. `PanelController` cuida apenas da janela e das telas. As views recebem as dependências explicitamente. O timer só agenda atualizações enquanto roda; a bateria usa notificações do sistema.

## Dados e limites desta versão

- Não há conta, telemetria, chamadas de rede ou monitoramento da área de transferência.
- Notas, timer e contador ficam no domínio local `com.lancaabruno.nimbo` do UserDefaults. Não há criptografia adicional nem sincronização.
- A bandeja guarda referências temporárias. Esvazia ao sair; arquivos movidos ou apagados na origem deixam de estar disponíveis.
- Não há controles de música, áudio, brilho, Face ID, agente de IA ou histórico de clipboard nesta versão.
- O executável de desenvolvimento não é notarizado. Assinatura Developer ID e distribuição de releases são etapas futuras.

## Validação manual

1. Abra o app, teste hover, fixação, clique no cabeçalho e Esc.
2. Inicie uma sessão, pause, retome, saia e abra novamente: o prazo deve continuar correto.
3. Salve uma nota, reinicie o app e confira o texto.
4. Adicione arquivos pelo seletor e por arraste. Remova da bandeja e confira que os originais permanecem.
5. Ative “Manter o Mac acordado”, confira a assertion de energia com `pmset -g assertions`, desative e confira a liberação.
6. Confira bateria/carregamento, troca de Spaces, tela cheia, repouso e monitor externo no hardware de destino.

## Próximas versões

Prioridade: validar estabilidade no uso diário e em diferentes MacBooks. Depois, integrar controles de música de forma isolada e opcional; adicionar preferências de tela e distribuição assinada.

Projeto independente. Não usa código, marca nem serviços do Sapphire.
