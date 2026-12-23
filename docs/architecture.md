# Arquitetura do SteamBacklogPicker

## Justificativa tecnológica

- **C#/.NET 8**: mantém domínio, parsing de manifests e integrações locais em uma base testável e multiplataforma.
- **WPF no Windows**: entrega a experiência nativa Windows e integrações específicas como notificações e atualização via Squirrel quando o app está instalado nesse formato.
- **Avalonia no Linux**: reutiliza AppCore e domínio, mantendo uma UI desktop Linux sem duplicar regras de seleção, localização ou leitura da biblioteca. O release Linux usa AppImage nativo quando `appimagetool` está disponível no CI.
- **SwiftUI no macOS**: entrega cliente nativo macOS em SwiftPM, com os mesmos recursos dos outros dois. É uma implementação separada, com as regras reescritas em Swift e conferidas dos dois lados contra os mesmos casos.

O projeto é offline-first: a biblioteca é descoberta a partir de arquivos locais do Steam e do cliente Steam instalado, sem depender de serviços em nuvem. A consulta de nomes pela internet e o login familiar são complementos opcionais.

## Visão de componentes

```mermaid
flowchart LR
    subgraph Windows["Windows UI (WPF)"]
        WpfView["XAML views"]
        WpfBootstrap["Windows bootstrap"]
    end

    subgraph Linux["Linux UI (Avalonia)"]
        LinuxView["AXAML views"]
        LinuxBootstrap["Linux bootstrap"]
    end

    subgraph Mac["macOS UI (SwiftUI)"]
        MacView["SwiftUI views"]
        MacRules["Regras em Swift"]
        MacServices["macOS Steam services"]
        MacFiles["Preferências e um arquivo por conta"]
    end

    subgraph AppCore["AppCore compartilhado"]
        ViewModels["ViewModels"]
        LibraryService["CatalogLibraryService / CombinedGameLibraryService"]
        UserData["BacklogStore e UserPreferencesStore"]
        Vocabulary["StoreVocabulary e LibrarySearchIndex"]
        Localization["LocalizationService"]
        Launch["GameLaunchService"]
    end

    subgraph Infrastructure["Infrastructure / Integration"]
        Discovery["SteamDiscovery"]
        Parser["ValveFormatParser"]
        Adapter["SteamClientAdapter"]
        Catalog["SteamCatalog"]
        Telemetry["Telemetry"]
    end

    Domain["Domain: sorteio, duelo e raio-X"]
    SteamFiles["Steam manifests e libraryfolders.vdf"]
    ProfileFiles["Perfil local e appinfo.vdf"]
    SteamClient["Steam client / Steamworks"]
    Cache["catalog.db"]
    Online["Steam PICS, loja e Steam Families"]

    WpfView --> WpfBootstrap --> AppCore
    LinuxView --> LinuxBootstrap --> AppCore
    MacView --> MacServices
    MacView --> MacRules
    Domain -. mesmos casos de teste .-> MacRules
    MacServices --> SteamFiles
    MacServices --> ProfileFiles
    MacServices --> MacFiles
    MacServices -. opcional .-> Online
    ViewModels --> Domain
    ViewModels --> LibraryService
    ViewModels --> UserData
    ViewModels --> Vocabulary
    LibraryService --> Discovery
    LibraryService --> Adapter
    LibraryService --> Catalog
    Catalog -. opcional .-> Online
    Catalog --> Cache
    Discovery --> Parser
    Discovery --> SteamFiles
    Discovery --> Adapter
    Adapter --> SteamClient
    Adapter --> Parser
    Adapter --> ProfileFiles
    AppCore --> Telemetry
```

## Responsabilidades por camada

- **Domain**: modelos imutáveis, preferências, histórico e regras. Não faz I/O.
  - `SelectionEngine/DrawPlanner` decide quem entra em cada modo, com que peso e por quais motivos. É a fonte única do sorteio, do duelo, dos números ao lado dos modos e do "Por que este?".
  - `SelectionEngine/DailyPicks` escolhe as sugestões do dia. `WeightedSampler` faz a amostragem com pesos.
  - `Duel/DuelBracket` é uma chave imutável: cada escolha devolve uma chave nova, e desfazer é voltar à anterior.
  - `Insights/BacklogAnalyzer` calcula o Raio-X a partir da biblioteca, das classificações e do histórico.
- **SteamDiscovery**: localiza instalações Steam, lê `libraryfolders.vdf`, acompanha manifests `appmanifest_*.acf` e mantém cache de jogos.
- **SteamClientAdapter**: isola Steamworks.NET, fallback de VDF do Steam e ciclo de vida da API nativa. `SteamActivityReader` lê tempo de jogo, última sessão e conquistas; `SteamStoreDataReader` lê os dados da loja guardados no `appinfo.vdf`.
- **ValveFormatParser**: faz parsing dos formatos Valve usados por SteamDiscovery e SteamClientAdapter. `AppInfoScope` limita a leitura do `appinfo.vdf` aos aplicativos e à seção pedidos.
- **SteamCatalog**: nomes e metadados via PICS ou loja, cache SQLite por idioma e sessão opcional de Steam Families. Não conhece Domain nem AppCore; detalhes no [README do módulo](../src/Integration/SteamCatalog/README.md).
- **Telemetry**: registra diagnósticos locais quando habilitado.
- **AppCore**: contém ViewModels, serviços compartilhados de biblioteca, busca, ordenação, exportação, localização, arte, lançamento e contratos de UX. `MainViewModel` é dividido por assunto em arquivos parciais: `Workspace`, `Draw`, `Duel`, `Insights`, `Shortcuts` e `Export`.
- **SteamBacklogPicker.UI**: WPF, notificações/atualização Windows e bootstrap específico do Windows. Páginas maiores ficam em `Views/`; os estilos do workspace, em `Themes/Workspace.xaml`.
- **SteamBacklogPicker.Linux**: Avalonia, notificações/atualização Linux e bootstrap específico do Linux. `Views/` segue a mesma divisão do WPF.
- **SteamBacklogPicker.Mac**: SwiftUI, sem dependência do runtime .NET.
  - `Models/` repete em Swift as regras de Domain e da biblioteca, com os mesmos nomes onde há equivalente: `DrawPlanner`, `DuelBracket`, `BacklogAnalyzer` e `DailyPicks`. `LibraryQuery` cobre busca e filtros, e `LibrarySnapshot` junta a leitura local com a resposta da família.
  - `Services/` lê os arquivos do Steam (`SteamLibraryService`), completa nomes e tipos (`SteamAppNameResolver`), conversa com a Steam sobre a família (`SteamFamilyClient` e `SteamFamilySession`) e junta tudo em etapas (`LibrarySynchronizer`). `BacklogStore` guarda classificações e histórico no mesmo formato do `backlog.json` dos outros aplicativos. `LibraryExporter` escreve o CSV e o JSON.
  - `AppStore` faz o papel do `MainViewModel` e é dividido por assunto do mesmo jeito: `Library`, `Workspace`, `Backlog`, `Drawing`, `Duel`, `Insights` e `Export`.

## De onde vêm os dados da escolha

| Informação | Arquivo local do Steam | Leitor |
| --- | --- | --- |
| Instalação, tamanho e última sessão | `steamapps/appmanifest_*.acf` | `SteamAppManifestCache` |
| Tempo de jogo total, das últimas duas semanas e última sessão | `userdata/<conta>/config/localconfig.vdf` | `SteamActivityReader` |
| Conquistas | `userdata/<conta>/config/librarycache/achievement_progress.json` | `SteamActivityReader` |
| Gêneros, tags, avaliações, Metacritic, lançamento, estúdio, idiomas e controle | `appcache/appinfo.vdf`, seção `common` | `SteamStoreDataReader` |
| Coleções | `sharedconfig.vdf` e `cloud-storage-namespace-1.json` do perfil | `SteamVdfFallback` |

Três regras valem para todos eles:

- **Ausência não é zero.** Um jogo sem registro de atividade é `PlayState.Unknown`, nunca "nunca aberto", e fica fora dos percentuais.
- **A atividade pertence à conta local.** Se a conta conectada por QR é outra, o tempo de jogo deste computador não é atribuído a ela.
- **O `appinfo.vdf` não é lido inteiro.** Ele descreve tudo o que o cliente já viu. Materializar um arquivo sintético de 44,6 MB alocava mais de 1 GB; ler só os aplicativos da biblioteca, com `AppInfoScope`, aloca 27 MB.

O Steam guarda gêneros e tags como números. `Services/Store/store-vocabulary.tsv` traduz esses números para inglês e português; um número desconhecido é ignorado, não exibido.

## Como um sorteio acontece

1. `MainViewModel` aplica busca e filtros e guarda o resultado como lista elegível.
2. `DrawPlanner` reduz essa lista aos candidatos do modo atual e, na Curadoria, calcula o peso de cada um. Com **Evitar repetições**, os já sorteados no ciclo saem da lista.
3. `SelectionEngine` sorteia, e o resultado é gravado antes de qualquer animação.
4. Só então começa o suspense, que é cancelável e não altera nada.
5. A chance exibida usa os mesmos candidatos e pesos do sorteio, então a tela não consegue discordar dele.

## Encapsulamento de dependências externas

| Dependência | Função | Estratégia |
| --- | --- | --- |
| Steamworks.NET | Consulta capacidades do cliente Steam quando disponível. | Isolado por `ISteamClientAdapter`; falhas retornam fallback seguro. |
| Steam API nativa | Inicialização e chamadas locais do Steam client. | Carregamento e reset ficam no adapter; consumidores usam contratos internos. |
| Arquivos Steam (`libraryfolders.vdf`, `appmanifest_*.acf`) | Fonte principal da biblioteca offline. | Lidos por `SteamDiscovery` com comparação de caminho por plataforma e testes de fixture. |
| Perfil local e `appinfo.vdf` | Atividade, conquistas, coleções e dados da loja. | Lidos por `SteamClientAdapter`, nunca escritos; `SteamProfileBuilder` gera perfis fictícios para os testes. |
| SteamKit2 e loja Steam | Nomes ausentes e biblioteca familiar. | Restritos ao `SteamCatalog`; desligados no modo offline. |
| Microsoft.Data.Sqlite | Cache de catálogo e de evidência familiar. | Restrito ao `SteamCatalog`; um banco corrompido não impede o uso do app. |
| Avalonia | UI Linux. | Restrita ao projeto Linux; ViewModels ficam em AppCore. |
| Tmds.DBus.Protocol | Notificações Freedesktop no Linux. | Restrito ao projeto Linux; falhas são opcionais e não interrompem o sorteio. |
| WPF/Squirrel | UI e update Windows. | Restritos ao projeto Windows; Squirrel legado exige opt-in até existir Authenticode/pinning. |

## Garantias de operação offline

- A descoberta de biblioteca usa apenas Steam local e arquivos em disco.
- Preferências, classificações e histórico ficam no perfil do usuário. A [lista de arquivos](user-guide.md#privacidade-e-arquivos) está no guia.
- Watchers atualizam o cache quando manifests mudam, mas falhas transitórias preservam o último estado válido.
- Updates Linux aceitam feeds assinados por RSA SHA-256; feeds sem assinatura exigem opt-in explícito para teste local.
- Updates Windows via Squirrel ficam desativados por padrão enquanto não houver verificação independente de autenticidade.
- Linux e Windows compartilham as mesmas regras de domínio e seleção via AppCore; o macOS repete essas regras em Swift, para manter o cliente nativo sem runtime .NET.

## Fluxo de bootstrap

1. O projeto de plataforma chama os registros compartilhados de AppCore.
2. AppCore registra domínio, parsing, descoberta Steam, biblioteca combinada, localização e ViewModels.
3. O projeto de plataforma registra apenas serviços UX específicos: notificações, update e o diálogo de salvar da exportação.
4. A janela principal resolve `MainViewModel` pelo provedor de DI.

## Regras em duas linguagens

`tests/TestUtilities/SharedCases` guarda bibliotecas pequenas e o que se espera delas. Testes de mesmo nome, em C# e em Swift, leem os mesmos arquivos:

| Arquivo | O que descreve | Testes |
| --- | --- | --- |
| `backlog-rules.json` | Quem entra em cada modo, com que peso e por quais motivos, como um duelo avança, o que o Raio-X conclui e como cada frase é escrita nos dois idiomas | `SharedRuleTests` |
| `library-rules.json` | Busca, filtros e ordenação, sugestões do dia, o tipo de cada aplicativo e o que muda quando a Steam responde sobre a família | `LibraryRuleTests` |
| `library-export.json` | O CSV e o JSON que uma biblioteca gera, incluindo aspas, acentos e valores ausentes | `LibraryExportTests` |

Para mudar uma regra, mude o caso e depois os dois lados. `LocalizationTests`, em Swift, fecha as outras duas frestas: compara cada texto com o do `LocalizationService` e procura no aplicativo do Mac todo texto que as janelas do Linux mostram. Um recurso novo com texto próprio em um lado só quebra esse teste.

## Testes das telas

`tests/TestUtilities/WorkspaceTestUtilities` monta um `MainViewModel` completo sobre uma biblioteca fictícia, sem Steam e sem rede. As suítes WPF e Avalonia abrem a janela principal com ele e a usam pelo mouse e pelo teclado. As duas verificam, em todas as páginas, se nada fica cortado na menor janela permitida e se todo controle tem nome para o leitor de tela. A suíte WPF também falha quando um binding não encontra a propriedade.

No macOS, `PageTests` abre cada página em uma janela, nos tamanhos mínimo, inicial e máximo, confere se tudo cabe no menor deles e usa pelo teclado o duelo, a busca e a lista da Biblioteca. Depois, `scripts/smoke-macos-app.swift` abre o aplicativo empacotado com uma biblioteca inventada e o usa como um leitor de tela faria: sorteia, leva um duelo até o fim, percorre a Biblioteca, classifica, desfaz, busca, abre as outras páginas, exporta nos dois formatos e lê os arquivos, clica com o ponteiro numa linha e nos dois menus dela, e confere o que chega ao VoiceOver. O CI guarda as imagens dos dois no artifact `macos-screenshots`.

## Próximos passos arquiteturais

- Provisionar chaves oficiais para assinatura do feed Linux e assinatura Authenticode/pinning no Windows.
- Validar empacotamento/update em ambiente Linux real de release.
