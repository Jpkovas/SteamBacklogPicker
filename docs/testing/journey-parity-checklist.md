# Journey parity checklist (Windows WPF x Linux Avalonia x macOS SwiftUI)

Este checklist mapeia as funcionalidades visíveis da tela principal WPF (`MainWindow.xaml`) e acompanha a paridade da janela Avalonia (`MainWindow.axaml`) e do cliente macOS SwiftUI (`ContentView.swift`).

## Blocos visíveis mapeados da UI WPF

| Bloco visível | Elementos da UI WPF | Paridade Avalonia | Paridade macOS SwiftUI |
| --- | --- | --- | --- |
| Filtros de seleção | `RequireInstalled`, `ExcludeDeckUnsupported`, tipos de conteúdo, coleção (`ComboBox`) | ✅ Implementado com bindings diretos em `Preferences.*` | ✅ Implementado em SwiftUI com preferências persistidas e coleção Steam real |
| Ações principais | Botões para atualizar biblioteca e sortear | ✅ Botões `RefreshCommand` e `DrawCommand` | ✅ Botões `Refresh library`/`Draw` e comandos de menu equivalentes |
| Estado da elegibilidade | Mensagem de status com contagem/resultado de filtros e sorteio | ✅ `StatusMessage` exibido em seção dedicada | ✅ Status localizado com contagens e resultado do sorteio |
| Detalhes do jogo | Título sorteado, loja/origem, arte de capa, estado de instalação e tags | ✅ Bloco de detalhes com os mesmos bindings essenciais | ✅ Painel SwiftUI com título, Steam badge, arte, instalação e chips |
| Ações de execução | Botões de jogar e instalar com habilitação condicional | ✅ `LaunchCommand`/`InstallCommand` com `CanLaunch`/`CanInstall` | ✅ `steam://run`/`steam://install` com a mesma matriz de habilitação |
| Idioma | Alternância PT-BR/EN-US com atualização dinâmica de texto | ✅ Botões de idioma + atualização de recursos no bootstrap Linux | ✅ Controle BR/US atualiza janela, status e comandos |

## Checklist de jornadas (paridade funcional)

- [x] **Abrir app**: janelas Windows/Linux/macOS inicializam o estado principal e disparam carregamento inicial.
- [x] **Carregar biblioteca**: ação de atualização ligada ao botão de atualização em todas as plataformas.
- [x] **Filtrar biblioteca**: controles de instalado, Steam Deck, tipos de conteúdo, loja e coleção alteram o conjunto elegível.
- [x] **Sortear jogo**: ação de sorteio disponível no painel de filtros.
- [x] **Exibir elegibilidade/resultado**: mensagem de status mostra estados de carregamento, filtros e sorteio.
- [x] **Inspecionar detalhes**: dados do jogo selecionado (título, instalação, tags e origem) renderizados no painel direito.
- [x] **Acionar jogar/instalar**: botões ligados ao mesmo comportamento `steam://run` e `steam://install`.
- [x] **Trocar idioma**: recursos da janela atualizados entre PT-BR e EN-US.
- [x] **Escolher um modo de sorteio**: os sete modos mostram quantos jogos têm, e o resultado mostra a chance e os motivos nas três plataformas.
- [x] **Duelar**: chave de até oito jogos, com setas, desfazer e resultado, nas três plataformas.
- [x] **Ler o Raio-X**: mesmos números e mesmas frases nas três plataformas, e cada barra abre a Biblioteca filtrada.
- [x] **Buscar, ordenar e filtrar**: a mesma consulta devolve a mesma lista nas três plataformas, conferida por casos compartilhados.
- [x] **Classificar e desfazer**: na linha, no jogo, com o botão direito e pelo teclado, separado por conta.
- [x] **Consultar o Histórico**: últimos 200 sorteios de cada conta, com o que aconteceu depois, e limpeza da lista.
- [x] **Receber sugestões do dia**: as mesmas três para a mesma biblioteca e o mesmo dia.
- [x] **Exportar em CSV e JSON**: o mesmo arquivo para a mesma biblioteca, liberado quando a lista fica completa.
- [x] **Conectar a família do Steam por QR**: mesmo fluxo, mesma validade de 30 minutos e mesmas mensagens. Os testes conversam com uma Steam inventada. Uma pessoa conferiu o login com uma conta real, que tem família, no Windows em setembro de 2026 e no macOS em dezembro de 2026. O Linux usa a mesma conexão do Windows.
- [x] **Usar sem rede**: um controle em Configurações desliga nomes, capas e família, e a última leitura local fica guardada.

## Validação executada nesta entrega

1. Revisão estática dos bindings e comandos dos front-ends Windows, Linux e macOS.
2. Testes de apresentação no cliente Linux para comandos mínimos e cobertura de bindings esperados no XAML.
3. Verificação do bootstrap Linux para atualização dinâmica dos recursos de idioma.
4. Testes Swift do cliente macOS para VDF, appinfo, fallback de nomes, biblioteca, coleções, filtros, comandos e notificação, além dos casos compartilhados de sorteio, biblioteca e exportação.
5. Validação runtime do `.app` macOS com Computer Use registrada em `docs/testing/macos-port-checklist.md`.
