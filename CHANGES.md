# CHANGES

## 0.8.0: Os mesmos recursos no Windows, no Linux e no macOS

O macOS recebe tudo o que só existia no Windows e no Linux, e as diferenças que sobravam entre os três foram fechadas dos dois lados.

No macOS:

- **Exportação em CSV e JSON**, com o mesmo formato dos outros dois, em **Configurações**, na barra de menus e por **⌘E** e **⇧⌘E**.
- **Biblioteca da família do Steam**, com login por QR. A senha não passa pelo aplicativo, e a sessão fica só na memória. Depois de conectar, cada jogo diz se é da conta ou da família, na tela e no arquivo exportado.
- **Página Biblioteca**: busca por nome, estúdio, gênero, tag ou App ID, todos os filtros e as oito ordenações.
- **Classificação do backlog por conta**, na linha, no jogo, com o botão direito ou por **⌥⌘1** a **⌥⌘5**, com desfazer. O arquivo `backlog.json` tem o mesmo formato nos três.
- **Página Histórico**, com os últimos 200 sorteios de cada conta e o que aconteceu depois de cada um. **Evitar repetições** percorre todos os candidatos antes de repetir.
- **Página Configurações**: conexão, exportação, uso da rede, suspense, repetições, idioma, diagnóstico e atalhos.
- **Sugestões de hoje**, suspense antes da revelação, **Ver na loja** e **Ver no Steam**.
- As barras do Raio-X abrem a Biblioteca filtrada. A Curadoria, o modo Continuar e as joias esquecidas passam a considerar as classificações.
- Atalhos **⌘1** a **⌘6** para as páginas e **⌘F** para a busca.
- A última biblioteca lida fica guardada por conta e aparece mesmo quando o Steam não está acessível.

Nos três:

- A exportação espera a lista ficar completa, com a família e os nomes, para o arquivo não sair pela metade. Cancelar a sincronização libera os botões com o que já há.
- Quando a sincronização para no meio, uma frase diz o que falta e por quê. Antes, o Windows e o Linux mostravam um código interno, como `steam_logon_result_5`.
- Ligar a rede em **Configurações** completa a biblioteca na hora, sem pedir uma sincronização manual.
- Casos de teste compartilhados agora cobrem também busca, filtros, sugestões, família e exportação, e um teste acusa um texto que só o Linux ou só o macOS mostra.

Correções de defeitos anteriores a esta versão:

- No Windows e no Linux, trilhas sonoras e outros conteúdos que só a família tem contavam como jogos: podiam ser sorteados e saíam como `Game` na exportação.
- No Windows e no Linux, se uma sincronização terminasse no instante do sorteio, o jogo ia para o histórico e a tela não mostrava nenhum.
- No Windows e no Linux, sincronizar com a família conectada tirava os jogos dela da tela até a Steam responder. Nesse meio tempo o jogo aberto dava lugar a outro, e o ciclo sem repetição esquecia os que já tinham saído.
- No Windows e no Linux, trocar o idioma sem estar conectado escondia os jogos da família, porque a resposta da Steam ficava guardada por idioma.
- No Windows e no Linux, sem internet, a sincronização insistia uns três segundos em cada jogo e podia levar minutos. Agora ela desiste depois de quatro seguidos sem resposta e fica com o que já sabia.
- No Windows e no Linux, um único jogo que a Steam não descreve desviava a consulta de todos os outros para a loja durante um minuto, e a loja recusa pedidos demais.
- No Linux, o aviso do jogo sorteado trazia só o nome do jogo, sem dizer do que se tratava. Agora é igual ao dos outros dois, no idioma da interface.
- No macOS, o aviso do jogo sorteado nunca aparecia, porque ninguém pedia a permissão ao sistema.
- No macOS, a frase que aparece no lugar da capa, antes do primeiro sorteio ou quando falta a imagem, era quase da cor do fundo.
- No macOS, sincronizar esvaziava a tela até a leitura terminar. Agora os jogos continuam nela, como nos outros dois.
- No macOS, um nome buscado na loja era descartado depois de sete dias, mesmo sem outro para pôr no lugar, e o jogo voltava a se chamar `App 620`. Agora ele fica até chegar um novo.
- No macOS, a última tentativa de achar uma capa ia para um site que não é da Steam. Agora só a Steam é consultada.
- No macOS, os filtros tinham uma caixa "Steam" em "Lojas". Com uma loja só, desmarcá-la servia apenas para esvaziar a tela. Windows e Linux já a tinham tirado na 0.5.0, e agora ela sai também daqui.

Notas de distribuição em `docs/releases/v0.8.0.md`.

## 0.7.0: Sorteio com intenção, Duelo e Raio-X

O aplicativo passa a saber o que você jogou e usa isso para escolher. Vale para Windows e Linux; o macOS recebe os modos de sorteio, o Duelo e o Raio-X.

- **Dados novos, sem rede.** Tempo de jogo, última sessão e conquistas do perfil local, mais gêneros, tags, avaliações, Metacritic, lançamento, estúdio, idiomas e suporte a controle do `appinfo.vdf`. Os jogos da família também recebem os dados da loja.
- **Sete modos de sorteio**: Surpresa, Curadoria, Nunca abri, Segunda chance, Continuar, Aclamados e Sessão curta, cada um com a quantidade de jogos. O resultado mostra a chance real e os motivos em "Por que este?", com um suspense opcional antes da revelação. Um modo vazio diz se o motivo são os filtros ou a falta dos dados da loja.
- **Duelo**: chave eliminatória de até oito jogos, jogável só pelo teclado e com desfazer.
- **Raio-X**: porcentagem nunca aberta, faixas de tempo e gêneros clicáveis, mais jogados, joias esquecidas, instalações paradas, previsão de término e quantos sorteados você jogou de fato.
- **Busca** por nome, estúdio, gênero, tag ou App ID, sem depender de acento ou pontuação. **Filtros** por tempo de jogo, gênero ou tag, com quem jogar, avaliação mínima, idioma e controle. **Oito ordenações** e sugestões que mudam a cada dia.
- **Listas operáveis pelo teclado**: Enter abre, Shift+F10 classifica e o foco permanece na linha. Classificação direto na linha, com clique direito ou botão. Ctrl+D sorteia e Ctrl+1 a Ctrl+6 abrem as páginas.
- **Exportação com `schemaVersion` 2**: doze colunas novas, todas no fim, para não quebrar quem já lê o formato anterior.
- Idioma, ordenação e suspense ficam guardados em `preferences.json`. Sem escolha salva, a interface segue o idioma do sistema.
- **macOS**: seletor de páginas com Descobrir, Duelo e Raio-X, os sete modos com quantidade, chance e "Por que este?", e a faixa de fatos do jogo. As regras são reescritas em Swift, e testes dos dois lados leem os mesmos casos.
- **Leitura do `appinfo.vdf` refeita**: em um arquivo sintético de 44,6 MB com 12.000 aplicativos, 1.500 deles na biblioteca, caiu de 2,0 a 3,9 s e 1.068 MB alocados para cerca de 40 ms e 27 MB.

Correções de defeitos anteriores a esta versão:

- Ferramentas que o Steam instala sozinho, como o Proton, contavam como jogos e podiam ser sorteadas. Programas como o Blender viravam jogos depois de sincronizar, porque a loja chama todos eles de jogo.
- No Linux, uma conta sem `~/.config` perdia configurações e histórico a cada reinício, porque eles iam para `/tmp`. Sem `~/.local/share`, as capas iam para a pasta atual.
- Trocar o idioma ou o modo de rede durante a primeira leitura deixava a biblioteca vazia até uma sincronização manual.
- Se o SQLite não conseguisse iniciar, por exemplo com a DLL bloqueada pelo antivírus, a biblioteca local inteira sumia junto com o cache do catálogo. Agora o aplicativo segue sem o cache.
- Sem rede, jogos com arte trocada na loja apareciam sem capa, porque o Steam guarda as versões novas em uma subpasta. Eram 15 dos 53 jogos reais conferidos. Corrigido também no macOS.
- O idioma escolhido era esquecido ao fechar o aplicativo. O filtro de estado do backlog ficava no idioma antigo depois da troca, e as datas do histórico ignoravam o idioma da interface.
- **Limpar histórico** limpava a tela, mas deixava os últimos 50 sorteios em `settings.json`.
- As listas não podiam ser usadas pelo teclado. No WPF, a barra de rolagem e o botão principal desabilitado quase não apareciam.
- No WPF, a dica da busca ficava por cima do texto durante a digitação, e Esc fechava o painel de filtros junto com a lista aberta dentro dele.
- No Linux, a página escolhida no menu ficava cinza até o mouse sair de cima dela, e as listas ficavam pretas sob o mouse.
- Sem biblioteca, a tela oferecia limpar filtros em vez de sincronizar.
- No macOS, "Sorteando..." aparecia por cima do texto que ocupa o lugar da capa e quase sumia no modo claro.
- No macOS, o VoiceOver lia "Título do jogo selecionado" no lugar do nome do jogo e não avisava qual tinha sido sorteado.
- No macOS, um jogo com mais de uma capa ilegível podia ficar com o indicador de carregamento girando para sempre.
- No macOS, sem o `appinfo.vdf` do Steam, um jogo podia aparecer com o nome de uma conquista, de uma carta ou do estúdio. O nome agora sai só da parte do documento que descreve o aplicativo.
- No macOS, os nomes que faltavam eram pedidos à loja um por um, até ela recusar, e programas sem tipo contavam como jogos. Agora nomes e tipos chegam em lotes: 700 números de aplicativo levam cerca de 1,5 s.
- O Steam regrava alguns JSON do perfil sem cortar o texto antigo, que sobra no fim. No Windows e no Linux, um só arquivo assim fazia o perfil inteiro ser lido três vezes a cada atualização. No macOS, as conquistas ou as coleções sumiriam se a sobra estivesse no arquivo delas.

Diferença de plataforma explícita: o cliente macOS continua sem busca, filtros novos, sugestões do dia, classificação do backlog, página de histórico, exportação e login familiar. Não há data de paridade prometida.

Notas de distribuição em `docs/releases/v0.7.0.md`.

## 0.6.0 — Exportação da biblioteca

- Configurações (WPF e Avalonia) ganham **Exportar CSV** e **Exportar JSON** com todos os jogos conhecidos, incluindo Steam Family, sem filtros, com status de backlog e metadados da loja. Diálogo nativo de salvar em cada plataforma; AppCore usa a pasta Documentos como alternativa.
- `SteamLibraryLocator` revalida o cache pelo tamanho e data de modificação de `libraryfolders.vdf`, corrigindo leituras vazias quando o watcher lia o arquivo durante a gravação.
- CI do macOS migra de `macos-14`, não mais aceito pelo GitHub Actions, para `macos-15`.
- Notas de distribuição em `docs/releases/v0.6.0.md`.

## 0.5.0 — Revisão e publicação

- Corrigidas regressões de histórico/snapshots com campos nulos, troca de conta durante falha de descoberta, status de refresh inalterado e notificações em modo offline.
- Respostas Family recentes prevalecem sobre cache antigo quando a gravação falha; encerramento de conexões passa a ser idempotente.
- Appinfo aceita o terminador real de quatro bytes; cancelamento no macOS preserva filtros; QR excessivo é rejeitado sem interromper WPF/Avalonia.
- Tags semânticas acionam testes Windows/Linux/macOS e só publicam a release após reunir e verificar os pacotes das três plataformas. Pacotes Windows/macOS têm checksums próprios; releases públicas existentes não são sobrescritas.
- Notas de distribuição em `docs/releases/v0.5.0.md`; revisão em `docs/testing/2026-09-06/CODE-REVIEW-RELEASE.md`.

## 2026-09-06 — Refino de interface e performance

- Controles com alturas consistentes, origem segmentada, filtros expansíveis com indicador de critérios ativos e menu único de backlog. O cartão/contador Steam Family e textos redundantes saem da lateral; jogar/instalar compartilham uma ação contextual.
- Microinterações curtas de opacidade/deslocamento, sem loops em repouso, com respeito a movimento reduzido. WPF volta a selecionar automaticamente a renderização, mantendo override de compatibilidade por software.
- Catálogo consulta SQLite em lote, preserva snapshots imutáveis e agrupa mudanças para reduzir reconstruções da UI. Leitura de 2.000 jogos no teste controlado caiu de cerca de 1.295 ms para 87 ms; refresh inalterado passou de 102 eventos de biblioteca para 1.
- Revisão de miniaturas, histórico e preferências com regressões automatizadas. Evidências e limites em `docs/testing/2026-09-06/refinement/REFINAMENTO.md`.

## 2026-09-06 — Biblioteca, Steam Families e redesenho

- Windows/WPF e Linux/Avalonia ganham Descobrir, Biblioteca pesquisável, Histórico, Configurações, backlog por conta, desfazer e sorteio sem repetições entre candidatos elegíveis.
- Catálogo .NET com SteamKit PICS, fallback da loja, SQLite por AppID/idioma, atualização em segundo plano, limites de concorrência, TTL, cancelamento e preservação de dados válidos. Capas têm cache próprio limitado.
- Login QR opcional e consulta autenticada de Steam Families; credenciais somente em memória. Propriedade, compartilhamento e instalação são informações independentes. Cache global e LastOwner deixam de servir como prova de licença.
- Descoberta corrige instalação sem evidência, identidade/invalidação de cache, tipos DLC, VR e valores Steam Deck. Parsers .NET/Swift validam limites e truncamentos; Swift recebe zstd e resolvedor de nomes limitado.
- Telemetria opcional não impede startup; atualização Linux revalida assinatura/hash na aplicação; CI usa testes nativos e skips explícitos. Windows recebe script de ZIP portátil com runtime e checksum; macOS recebe pacote de desenvolvimento.
- Diferença de plataforma explícita: a nova UI, SteamKit/SQLite/Steam Families e gestão de backlog são Windows/Linux. SwiftUI mantém a apresentação anterior; não há data de paridade prometida. Execução Swift e troca de AppImage exigem runners nativos. Distribuição assinada exige credenciais do mantenedor.
- Evidências desta entrega em `docs/testing/2026-09-06/IMPLEMENTACAO-E-VALIDACAO.md`; as entradas abaixo descrevem implementações anteriores e podem ter sido substituídas por estas correções.

## Histórico anterior

- Adicionei o filtro opt-in "Somente compatíveis com macOS" em Windows, Linux e macOS; quando ativo, a pool de sorteio mantém apenas jogos com suporte macOS explicitamente informado pelo `appcache/appinfo.vdf`, removendo também entradas sem metadado de plataforma.
- Adicionei o cliente nativo macOS em SwiftUI em `src/Presentation/SteamBacklogPicker.Mac`, com pacote SwiftPM no repositório para manter Windows, Linux e macOS como três versões separadas.
- Portabilizei para macOS a descoberta local da Steam, parsing de `libraryfolders.vdf`/`appmanifest_*.acf`, hidratação de coleções via `sharedconfig.vdf`, arte local/CDN, filtros, sorteio, histórico persistido e ações `steam://run`/`steam://install`.
- Ampliei a descoberta macOS para combinar manifests instalados, `localconfig.vdf`, `librarycache` e nomes/tipos oficiais de `appcache/appinfo.vdf`, evitando limitar a biblioteca aos jogos instalados; o filtro "Somente instalados" agora usa apenas manifests reais como fonte de instalação.
- Reforcei a cobertura macOS para garantir que flags `Installed=1` vindas do cache de perfil da Steam não transformem apps sem `appmanifest_*.acf` em instalados.
- Alinhei a prioridade de nomes da descoberta macOS ao AppCore: nomes oficiais de `appinfo.vdf` agora enriquecem também manifests instalados, sem transformar todo o cache appinfo em biblioteca disponível.
- Alinhei a ordenação da biblioteca macOS ao provider compartilhado, usando título e desempate por identificador para manter ordem determinística quando há títulos duplicados.
- Adicionei fallback macOS de nomes via `store.steampowered.com/api/appdetails`, com cache local em `Application Support/SteamBacklogPicker`, para reduzir entradas que ficavam como `App <id>` quando a Steam local só tinha playtime/appid.
- Completei a leitura de coleções macOS a partir do cache local da Steam em `cloudstorage/cloud-storage-namespace-1.json`, incluindo coleções dinâmicas como instalados, um jogador, multijogador, VR e compatibilidade Steam Deck.
- Alinhei a avaliação macOS de coleções dinâmicas ao provider compartilhado: grupos vazios em `filterSpec` agora são ignorados, preservando o resultado dos outros grupos válidos da coleção.
- Alinhei também o parser macOS de `filterSpec`: grupos vazios são descartados como no fallback compartilhado, e coleções dinâmicas com todos os grupos vazios não são aplicadas.
- Alinhei o parser macOS de coleções cloud ao fallback compartilhado para aceitar apenas números JSON em `added` e `rgOptions`, evitando que strings numéricas criem membros/opções só no cliente macOS.
- Cobri a descoberta macOS de jogos via compartilhamento familiar, preservando `OwnershipType.familyShared` e `InstallState.shared` tanto para manifests com proprietário diferente quanto para entradas disponíveis vindas do metadata da Steam.
- Ampliei a descoberta local da Steam no fallback compartilhado e no cliente macOS para ler árvores reais de `localconfig.vdf` em profundidade e incluir entradas de Steam Family sinalizadas em `appcache/appinfo.vdf`, sem exigir chave de API ou configuração do usuário.
- Recriei a tela principal em SwiftUI com header, seletor PT/EN, sidebar de filtros, status, painel de arte, botão de instalar e botão de jogar, mantendo a composição visual das versões Windows/Linux.
- Ajustei a sidebar macOS para colocar o seletor de coleção dentro da área rolável de filtros, separar melhor as ações fixas de atualizar/sortear e alinhar paddings/largura do dropdown à composição Windows/Linux.
- Compactei o header macOS, troquei o seletor de coleção por um menu de largura total e limitei o redimensionamento máximo da janela ao tamanho visual validado para evitar layouts excessivamente esticados.
- Adicionei rótulos e identificadores de acessibilidade no macOS para os mesmos controles principais expostos pela automação do WPF: painéis, idioma, filtros, seleção de coleção, status, título selecionado, instalação, instalar, jogar e overlay de sorteio.
- Alinhei o estado vazio dos detalhes macOS ao `GameDetailsViewModel` compartilhado: o prompt de sorteio fica no placeholder de arte, enquanto a linha de metadados mostra o estado de instalação desconhecido.
- Alinhei os chips de tags no painel de detalhes macOS ao `GameDetailsViewModel`: tags vazias são removidas, espaços extras são aparados e duplicatas por capitalização aparecem apenas uma vez.
- Corrigi cortes e espaçamentos da UI macOS: o header não compete mais com o título nativo da janela, o painel de arte ajusta altura conforme a janela, os chips de coleção não invadem os botões e os botões Install/Play ficam agrupados sem espaçamento excessivo.
- Troquei a inicialização macOS para um ciclo AppKit explícito hospedando a tela SwiftUI em `NSHostingView`, preparando o bundle manual para abrir a janela principal sem depender do `WindowGroup` do SwiftUI.
- Ajustei a renderização de arte no macOS para carregar arquivos locais da Steam com `NSImage` e usar carregamento assíncrono apenas para capas remotas, mantendo o comportamento equivalente aos paths locais usados por WPF/Avalonia.
- Alinhei os fallbacks remotos de arte do macOS à UI WPF, incluindo a tentativa final `library_600x900.jpg` após header, capsule e SteamDB.
- Alinhei a matriz de ações macOS com o AppCore: Play só fica disponível para jogos instalados e Install cobre jogos disponíveis, compartilhados ou com estado desconhecido.
- Cobri a limpeza da seleção macOS quando uma alteração de filtros torna o jogo selecionado inelegível, preservando o comportamento do `MainViewModel` compartilhado.
- Alinhei também as mensagens de falha de Play/Install no macOS com o `GameLaunchService` compartilhado, diferenciando loja não suportada, appid Steam ausente, jogo não instalado e jogo já instalado.
- Alinhei a execução de links Steam no macOS ao tratamento de falha das outras plataformas: se o sistema não conseguir abrir `steam://run` ou `steam://install`, o erro aparece no status e é registrado no diagnóstico local.
- Alinhei o texto de estado de instalação macOS ao `GameDetailsViewModel`: jogos `Available` vindos de compartilhamento familiar agora mostram `Disponível via compartilhamento familiar`.
- Cobri e normalizei os filtros macOS de tipo de conteúdo: jogos, trilhas sonoras, softwares, ferramentas, vídeos e outros conteúdos, tratando entradas DLC legadas como `Other` para manter o comportamento visível do AppCore.
- Reforcei a cobertura da UI macOS para garantir que cada checkbox de tipo de conteúdo esteja ligado à categoria correta antes do sorteio.
- Reforcei também a cobertura do checkbox de loja Steam no macOS para garantir que ele ative o filtro de storefront e altere a lista de lojas incluídas como no ViewModel compartilhado.
- Isolei a persistência macOS de preferências para permitir testes sem tocar nas preferências reais do usuário e cobri a restauração de filtros de conteúdo, idioma e histórico recente entre sessões.
- Ampliei a cobertura de descoberta macOS para garantir que `appinfo.vdf` classifique todos os tipos visíveis de conteúdo antes dos filtros agirem: soundtrack, software, tool, video e other.
- Adicionei um smoke test de renderização SwiftUI para montar o `ContentView` em `NSHostingView` no tamanho mínimo de janela e verificar bitmap não vazio.
- Normalizei também no domínio compartilhado as categorias legadas `DLC` como `Other`, mantendo o filtro visível "Outros conteúdos" consistente entre Windows, Linux e macOS mesmo com settings ou providers antigos.
- Ajustei o macOS para preservar e re-localizar o status de jogo sorteado ao alternar BR/US, respeitar a exclusão de sorteios recentes e mostrar Play desabilitado como botão secundário.
- Re-localizei também os comandos de menu do app macOS ao alternar BR/US, mantendo `Atualizar biblioteca`/`Sortear` sincronizados com a tela SwiftUI mesmo após trocar para bootstrap AppKit explícito.
- Fixei os itens de menu macOS de `Atualizar biblioteca` e `Sortear` no delegate do app, garantindo que atalhos e menu disparem os mesmos comandos validados por `canRefresh`/`canDraw`.
- Completei no macOS as chaves de localização compartilhadas relevantes do AppCore para labels de loja/arte/metadados, contagem comum, storefront desconhecida e mensagens de launch/install.
- Adicionei um teste macOS que lê as chaves do `LocalizationService` compartilhado e garante que todas resolvem em BR/US no Swift, evitando regressões de paridade textual entre clientes.
- Alinhei literalmente as mensagens macOS compartilhadas de falha de Play/Install às frases do AppCore em português e inglês, evitando divergência visível entre Windows/Linux e macOS.
- Normalizei preferências persistidas no macOS, incluindo categorias legadas, coleção com espaços, storefronts desconhecidas e limites negativos de histórico/exclusão recente.
- Tornei a decodificação de preferências macOS tolerante a JSON parcial/legado, aplicando defaults por campo ausente antes da normalização, como o `SelectionEngine` faz ao carregar settings antigos; preferências antigas sem storefronts persistidas agora continuam sem filtro de loja enquanto `FilterByStorefront` estiver desligado.
- Alinhei o refresh macOS ao ViewModel compartilhado: se uma coleção persistida não existe mais na biblioteca carregada, o filtro é limpo para evitar uma tela presa em zero resultados.
- Alinhei também o caminho de falha do refresh macOS ao ViewModel compartilhado: quando a biblioteca não carrega, a coleção selecionada é limpa junto com a lista vazia, mantendo a mensagem de erro como status final.
- Alinhei também a seleção de coleção persistida no macOS ao ViewModel compartilhado: coleções salvas aparecem nas opções antes do refresh e são normalizadas para o nome/capitalização real retornado pela Steam.
- Alinhei a lista de coleções macOS ao ViewModel compartilhado deduplicando nomes sem diferenciar maiúsculas/minúsculas e removendo espaços extras antes de renderizar o seletor.
- Alinhei o sorteio macOS ao AppCore: candidatos agora são recalculados após a animação, usando filtros alterados durante o atraso, e requisições duplicadas enquanto um sorteio está em andamento são ignoradas.
- Alinhei também o refresh macOS ao comportamento dos comandos assíncronos do AppCore: o botão e o menu de atualizar ficam indisponíveis durante o carregamento e requisições duplicadas são ignoradas.
- Alinhei o bloqueio de sorteio durante refresh no macOS ao AppCore: a biblioteca antiga é limpa no início do carregamento, `Draw` fica indisponível e chamadas de sorteio são ignoradas até a nova biblioteca terminar de carregar.
- Alinhei o sorteio seedado macOS ao `Random(seed)` do .NET, incluindo persistência de `randomPosition`, retomada determinística entre sessões e reset da posição quando a seed muda.
- Alinhei o histórico de sorteios macOS ao `SelectionEngine`: mudanças no `historyLimit` agora apararem o histórico imediatamente, fazendo a exclusão de jogos recentes refletir a nova configuração sem esperar o próximo sorteio.
- Alinhei também o carregamento inicial do histórico macOS ao `SelectionEngine`: histórico persistido acima de `historyLimit` é aparado já no bootstrap do `AppStore`, antes de calcular elegibilidade.
- Cobri no macOS a disponibilidade do botão `Draw` após o histórico recente excluir o único candidato restante, garantindo que a UI reflita candidatos atuais depois do sorteio.
- Adicionei o contrato de checagem de updates no bootstrap macOS com implementação no-op injetável, mantendo a jornada de startup alinhada sem introduzir download automático antes de existir release macOS.
- Adicionei diagnóstico local no macOS via unified logging para refresh da biblioteca, falhas de descoberta e ações/falhas de `steam://run`/`steam://install`, mantendo a jornada de observabilidade equivalente às outras plataformas.
- Corrigi a pluralização das mensagens de disponibilidade em português no AppCore e no macOS, evitando frases como `1 jogo disponíveis` nas versões desktop.
- Adicionei notificação macOS best-effort para jogo sorteado, alinhada ao comportamento opcional de Windows/Linux sem interromper o usuário com prompt de permissão durante o sorteio.
- Adicionei testes Swift para parser VDF, appinfo, fallback de nomes, leitura de biblioteca, coleções dinâmicas, filtros de seleção, refresh, idioma, histórico recente, notificação de sorteio e comandos `steam://`, além de checklist macOS em `docs/testing/macos-port-checklist.md`.

- Redesenhei a tela principal Windows e Linux para aproximar o app do mock escuro de referencia: header com marca/idiomas, sidebar de filtros, card principal com arte ampla, badges de loja, acoes e status unificados.
- Extrai paleta, tipografia, controles, icones e bandeiras do WPF para dicionarios de tema e espelhei os recursos equivalentes no Avalonia, mantendo chips de metadata retangulares e estados desabilitados legiveis.

- Endureci o auto-update Linux exigindo SHA-256 obrigatório e válido no feed, além de restringir URLs de feed/download para HTTPS (com exceção de loopback para testes locais), bloqueando staging de binários sem integridade mínima.

- Adicionei CI/release Linux com build/test/publish do projeto `SteamBacklogPicker.Linux`, geração de pacote `.AppImage` compatível, publicação do feed JSON de update e validação automatizada de checksum + atualização pendente em ambiente Linux.
- Atualizei README e runbook de instalação para documentar o fluxo de release Linux com verificação de integridade via SHA-256 e uso do feed `linux-appimage-update.json`.

- Corrigi o fallback de capa na UI Linux: a mensagem `GameDetails_NoCoverSubtitle` agora só aparece quando `SelectedGame.CoverImagePath` está vazio e deixa de sobrepor artes válidas.
- Adicionei converter + testes de apresentação/conversão para garantir a visibilidade condicional de imagem e mensagem de fallback.

- Mapeei a paridade visual WPF→Avalonia na tela principal Linux, expandi os blocos de filtros/status/detalhes com bindings do `MainViewModel` e conectei atualização dinâmica de recursos de idioma no bootstrap Avalonia.
- Adicionei testes de apresentação no cliente Linux cobrindo jornadas mínimas de abrir, filtrar, sortear e acionar launch/install, além de checklist atualizado em `docs/testing/journey-parity-checklist.md`.

- Ajustei o bootstrap Linux para registrar `ISteamEnvironment`, padronizar `ISteamInstallPathProvider` com `DefaultSteamInstallPathProvider`, construir `ISteamVdfFallback` via `environment.GetSteamDirectory()` e tentar inicializar a Steam API ao criar `ISteamClientAdapter`.
- Adicionei testes de composição Linux cobrindo tentativa de init da API no bootstrap e fallback de manifestos VDF quando a biblioteca nativa não é encontrada.

- Introduzi `IPathComparisonStrategy` no `SteamDiscovery` para comparação de paths sensível à plataforma (Windows case-insensitive, Linux case-sensitive) e apliquei em `SteamLibraryLocator` e caches/lookups de manifests para evitar colisões indevidas por case.
- Adicionei testes parametrizados por plataforma simulada para validar colisão de paths, comparação em `FilePathMatches` e refresh após rename com diferença apenas de caixa.

- Atualizei a descoberta de instalação Steam no Linux com prioridade documentada (`STEAM_PATH` > caminhos tradicionais incluindo `~/.steam/debian-installation` > Flatpak/Snap) mantendo validação por `steamapps/libraryfolders.vdf` e cobrindo novos cenários em testes.
- Corrigi a documentação de distribuição Linux para refletir o estado real da automação: não há pipeline de release Linux gerando artefatos instaláveis no repositório.
- Ajustei requisitos/runbook para orientar execução local no Linux até a esteira de empacotamento Linux ser implementada.

- Atualizei a documentação de portabilidade com requisitos, instalação/execução paralela Windows/Linux, critérios de paridade por jornada e runbooks manuais equivalentes em `docs/testing`.
- Padronizei a convenção de changelog de portabilidade com data-alvo de convergência e alinhei o `docs/user-guide.md` para manter a UX unificada entre plataformas.

- Separei `SteamMemoryPollingHookClient` por implementação explícita de SO (Windows com `ReadProcessMemory`, Linux com `/proc/<pid>/mem` sob feature flag), adicionei contrato de baixo nível para leitura de memória e degradação controlada com diagnósticos estruturados.
- Adicionei testes independentes de plataforma para parser de snapshot e testes de seleção/degradação da implementação por SO no factory de hooks, além de atualizar `docs/advanced-integration.md` com riscos de compliance/anti-cheat em Windows e Linux.

- Criei o projeto compartilhado `SteamBacklogPicker.AppCore` (net8.0), movendo ViewModels e serviços de UI sem dependência WPF para centralizar fluxos e contratos usados por múltiplos clientes.
- Mantive o cliente WPF como host Windows e adicionei o cliente `SteamBacklogPicker.Linux` (Avalonia) consumindo os mesmos ViewModels/serviços do `AppCore`, além de registrar checklist de paridade em `docs/testing/journey-parity-checklist.md`.
- Substituí o acesso direto ao registry por `ISteamInstallPathProvider` no SteamDiscovery, com providers de Windows (registry) e Linux (STEAM_PATH + heurísticas de diretórios padrão/Flatpak) e integração no `SteamLibraryLocator`.
- Adicionei testes de resolução de path de instalação e cobertura da nova injeção no `SteamLibraryLocator` em `tests/Infrastructure/SteamDiscovery.Tests`.
- Extraí a geração de candidatos de bibliotecas nativas Steam por plataforma para `AppCore`, incluindo caminhos Linux (`libsteam_api.so`/`steamclient.so`) e mantive o fallback explícito de Windows.

- Centralizei o binding de UX por plataforma em extensões de DI (`AddPlatformUserExperienceServices`) e mantive `IToastNotificationService`/`IAppUpdateService` como contrato comum no `AppCore` para Windows e Linux.
- Implementei notificações Linux via `notify-send` (Freedesktop) e atualização para AppImage com etapas de feed, download, validação SHA-256 e aplicação no próximo start via marcador pendente.
- Adicionei testes de composição de DI no cliente Linux validando o binding por plataforma (Linux vs fallback no-op).

- Converti `SteamDiscovery` e seus testes para multi-target (`net8.0` + `net8.0-windows10.0.17763.0`) com implementação Windows-only isolada por TFM, mantendo dependências nativas apenas no target Windows.
- Reestruturei o workflow de CI com matriz `ubuntu-latest` + `windows-latest`, separação entre suíte comum e suíte Windows-only, e publicação de relatório de paridade por camada em `docs/testing/test-parity-report.md`.

- Desativei a execução automática de `CheckForUpdatesAsync` no startup da aplicação WPF para impedir aplicação silenciosa de releases remotos sem âncora de confiança independente.
