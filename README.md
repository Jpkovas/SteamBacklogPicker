# Steam Backlog Picker

Centenas de jogos na conta e você abre sempre os mesmos três. Este aplicativo desktop lê a biblioteca Steam que já está no seu computador, sabe o que você nunca abriu, escolhe o próximo e explica por quê. Depois abre o jogo, ou a instalação, pelo cliente Steam.

Funciona offline, não pede senha e não altera nenhum arquivo do Steam. Windows, Linux e macOS têm os mesmos recursos. Os dois primeiros compartilham o código; o macOS tem um aplicativo próprio, em SwiftUI, e os testes cobram dele as mesmas regras.

| Descobrir | Duelo |
| --- | --- |
| ![Página Descobrir com sete modos de sorteio, o jogo escolhido, a chance que ele tinha e os motivos da escolha](docs/images/descobrir.png) | ![Página Duelo com dois jogos lado a lado nas quartas de final](docs/images/duelo.png) |
| **Biblioteca** | **Raio-X** |
| ![Página Biblioteca com tempo de jogo, última sessão, avaliação e gênero em cada linha](docs/images/biblioteca.png) | ![Página Raio-X informando que 59% dos jogos nunca foram abertos, com barras por tempo de jogo e por gênero](docs/images/raio-x.png) |

As capturas mostram o cliente Linux com uma biblioteca fictícia, de nomes e capas inventados. No Windows a tela é a mesma, em WPF: [veja a captura](docs/images/descobrir-windows.png), feita sob Wine e por isso com a fonte substituta dele. No macOS o visual é o do sistema: veja a [Biblioteca](docs/images/biblioteca-macos.png), o [Duelo](docs/images/duelo-macos.png) e as [Configurações](docs/images/configuracoes-macos.png), onde ficam a exportação e a conexão com a família.

## O que ele faz por você

- **Sorteia com intenção.** Sete modos decidem quem entra: Surpresa, Curadoria, Nunca abri, Segunda chance, Continuar, Aclamados e Sessão curta. Cada um mostra quantos jogos tem. O resultado informa a chance que aquele jogo tinha e responde "Por que este?".
- **Resolve no duelo.** Até oito jogos entram, você escolhe entre dois por vez e sobra o de hoje. Dá para jogar só com as setas do teclado e voltar atrás.
- **Tira um raio-X da biblioteca.** Quanto dela nunca foi aberto, para onde foi o seu tempo, quais jogos aclamados você esqueceu, o que ocupa disco à toa, quando você termina nesse ritmo e se você obedece o sorteio. Cada barra abre a lista de jogos por trás dela.
- **Encontra rápido.** Busca por nome, estúdio, gênero, tag ou App ID, sem ligar para acento ou pontuação. Filtros por tempo de jogo, gênero ou tag, com quem jogar, avaliação mínima, idioma, controle, coleção, Steam Deck e tipo de conteúdo. Oito ordenações.
- **Organiza o backlog por conta.** Quero jogar, Jogando, Concluído, Mais tarde e Oculto, direto na lista ou no jogo, com desfazer.
- **Entrega os seus dados.** Exporta a biblioteca inteira em CSV ou JSON, com os jogos da família do Steam junto se você conectar a conta.

O tempo de jogo, as conquistas, os gêneros, as tags e as avaliações vêm dos arquivos que o cliente Steam já mantém no computador. O [guia do usuário](docs/user-guide.md) explica cada modo e cada número.

## Recursos por plataforma

Os recursos são os mesmos nos três: modos de sorteio, Duelo, Biblioteca com busca, filtros, ordenação e classificação, Raio-X, Histórico, exportação, conexão com a família do Steam, controle de rede, dois idiomas e uso completo pelo teclado. Muda o que está por baixo:

| Detalhe | Windows (WPF) | Linux (Avalonia) | macOS (SwiftUI) |
| --- | --- | --- | --- |
| Regras e textos | AppCore, em C# | AppCore, em C# | Implementação em Swift, conferida com os mesmos casos de teste |
| Nomes e tipos que faltam, por idioma | PICS ou loja, cache SQLite | PICS ou loja, cache SQLite | `ICommunityService/GetApps` ou loja, cache JSON |
| Login por QR e biblioteca da família | SteamKit2 | SteamKit2 | API web da Steam, por HTTPS |
| Cache de capas | Até 300 arquivos e 200 MB | Até 300 arquivos e 200 MB | Cache HTTP do sistema, até 256 MB |
| Atualização automática | Desligada até existir assinatura Authenticode | Feed assinado, com chave pública configurada | Não implementada |
| Pacote gerado pelos scripts | ZIP portátil x64 com runtime incluído | AppImage x64 ou executável portátil com runtime incluído | ZIP de desenvolvimento contendo `.app`, na arquitetura do build |

A presença de um título no cache não comprova uma licença atual. **Instalação e acesso são independentes**: o estado instalado vem de evidência local de instalação completa; compartilhamento familiar pertence à informação de acesso. `LastOwner`, histórico e appinfo global não transformam um jogo em comprado ou compartilhado. O filtro “Instalados” não inclui um jogo apenas por ser familiar. Ao jogar ou instalar, o cliente Steam confirma licença, disponibilidade de cópias e restrições da conta.

## Uso

1. Abra o app com o Steam instalado. A biblioteca local e o cache aparecem primeiro; nomes e detalhes que faltam chegam em segundo plano. A consulta pela internet começa ligada e pode ser desligada em **Configurações**; essa escolha é preservada.
2. Em **Descobrir**, escolha um modo e clique em **Escolher para mim**. A busca e os filtros valem para o sorteio, para o duelo e para a biblioteca. As sugestões mudam a cada dia e excluem a seleção atual. A opção de evitar repetições percorre os candidatos antes de iniciar outro ciclo.
3. Em **Duelo**, decida entre dois jogos por vez até sobrar um. O modo de sorteio escolhido define quem entra.
4. Em **Biblioteca**, pesquise, ordene e classifique os jogos sem sair da lista. **Desfazer** recupera a última alteração do backlog da conta atual.
5. Em **Raio-X**, veja o que a biblioteca diz sobre você. Os números cobrem todos os jogos, não só os filtrados. Cada barra abre a Biblioteca com os jogos dela.
6. Em **Histórico**, consulte os sorteios ou limpe a lista. Preferências, backlog e histórico são persistidos localmente; as decisões do backlog são separadas por conta.
7. Para incluir a família, abra **Configurações → Conectar ao Steam** e aprove o QR pelo aplicativo Steam. Essa ação habilita a rede. O app não pede sua senha: o desafio QR e as credenciais da sessão ficam somente em memória. Após encerrar o app, um novo acesso autenticado requer login novamente. **Cancelar** interrompe a operação; **Desconectar** encerra a sessão e invalida os dados familiares daquela sessão.
8. Para levar a biblioteca a outro programa, use **Exportar CSV** ou **Exportar JSON**, também em **Configurações**. Conecte antes se quiser saber o que é seu e o que é da família: os arquivos locais do Steam não dizem isso.

| O que faz | Windows e Linux | macOS |
| --- | --- | --- |
| Sorteia um jogo | **Ctrl+D** | **⌘D** |
| Abre a Biblioteca e foca a busca | **Ctrl+F** | **⌘F** |
| Abre as páginas, na ordem do menu | **Ctrl+1** a **Ctrl+6** | **⌘1** a **⌘6** |
| Sincroniza a biblioteca | **F5** | **⌘R** |
| Abre o jogo selecionado na lista | **Enter** | **Return** |
| Classifica o jogo selecionado na lista | **Shift+F10** ou a tecla de menu | **⌥⌘1** a **⌥⌘5**, na ordem do menu **Jogo**; **⌥⌘0** tira a classificação |
| Escolhe um lado no duelo | **←** e **→** | **←** e **→** |
| Volta uma escolha no duelo | **Backspace** ou **Ctrl+Z** | **Delete** ou **⌘Z** |
| Fecha os filtros e cancela a conexão ou a sincronização em andamento | **Esc** | **Esc** |

A lista também aparece em **Configurações**. No macOS, a barra de menus traz ainda **Exportar CSV** (**⌘E**), **Exportar JSON** (**⇧⌘E**) e **Desfazer** (**⌘Z**). Filtros avançados ficam ocultos inicialmente e não cobrem as outras páginas.

A leitura local pode cobrir apenas parte da biblioteca familiar. A consulta autenticada complementa essa informação, mas não garante que todos os jogos possam ser abertos naquele momento. Troca de conta, desconexão e revogação impedem que permissões antigas sejam reaplicadas à conta errada.

## Cache e funcionamento offline

No Windows/Linux, o app mantém seu próprio catálogo SQLite, snapshots locais e cache de capas no diretório de dados do usuário, sob `SteamBacklogPicker`. Metadados são separados por AppID/idioma; resultados válidos têm TTL de sete dias e ausências confirmadas de seis horas; falhas de rede não são gravadas como jogo inexistente. Informações familiares são separadas por conta/idioma e têm validade curta, de trinta minutos; dados antigos podem ser apresentados como desatualizados quando a rede falha, mas uma resposta de acesso negado invalida esse uso. O cache não contém tokens de login e não modifica os arquivos do cliente Steam.

Desative a rede em Configurações para usar a informação local disponível. O catálogo e as capas já armazenadas continuam úteis; nomes ausentes podem permanecer como `App <id>` e a cobertura familiar pode ser incompleta. Falhas parciais de atualização preservam dados anteriores quando ainda são aplicáveis. Um snapshot recuperado sem evidência atual de instalação/licença não é tratado como prova de acesso.

No macOS, os nomes e tipos que faltam nos arquivos locais são consultados em lotes de 100 no serviço `ICommunityService/GetApps` da Steam ou, se ele recusar, um a um em `appdetails` da loja. O cache JSON dura sete dias e é separado por idioma. As consultas têm concorrência limitada, cancelamento e prazo global de 25 segundos. As respostas sobre a família e a última biblioteca lida ficam em um arquivo por conta, com as mesmas regras do Windows e do Linux: trinta minutos de validade para os acessos, e uma negativa da Steam apaga o que estava guardado. Os parsers VDF/appinfo validam limites e truncamentos; o appinfo comprimido usa zstd oficial fixado no SwiftPM.

## Executar um pacote

### Windows

Extraia **todo** o ZIP `SteamBacklogPicker-<versão>-win-x64.zip` e execute `SteamBacklogPicker.UI.exe` dentro da pasta extraída. O runtime .NET Desktop está incluído; não é preciso instalar .NET separadamente. O app continua usando o perfil do usuário para configurações/cache, mesmo sendo portátil.

Compare o resultado abaixo com o arquivo `.zip.sha256` entregue junto do pacote:

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath .\SteamBacklogPicker-1.0.0-win-x64.zip
```

A interface WPF usa a seleção automática de renderização do Windows. A aceleração foi revalidada no refino da interface; forçar software deixou de ser o padrão. Em drivers problemáticos, use `SBP_SOFTWARE_RENDERING=1` (ou o alias legado `SBP_HARDWARE_RENDERING=0`). Microinterações duram de 100 a 190 ms, não executam loops em repouso e respeitam a preferência do Windows por reduzir animações; `SBP_REDUCED_MOTION=1` também as desativa. O suspense antes de revelar o jogo sorteado dura cerca de 1,3 s, segue a mesma preferência e pode ser desligado em **Configurações**.

O ZIP não recebe assinatura Authenticode pelo script atual. O checksum detecta alteração dos bytes baixados; não substitui a autenticação do publicador. O atualizador Squirrel legado permanece desativado. Para atualizar, extraia a nova versão em outra pasta.

### Linux

O AppImage exige Linux x64, sessão gráfica e as bibliotecas nativas do desktop. Valide o SHA-256 publicado e então execute:

```bash
sha256sum SteamBacklogPicker-1.0.0-linux-x64.AppImage
chmod +x SteamBacklogPicker-1.0.0-linux-x64.AppImage
./SteamBacklogPicker-1.0.0-linux-x64.AppImage
```

O runtime .NET está incluído. A descoberta considera `STEAM_PATH`, `XDG_DATA_HOME/Steam`, instalações tradicionais, Flatpak e Snap, validando cada candidato pelo manifesto `steamapps/libraryfolders.vdf`. Acesso aos arquivos ainda depende das permissões do sistema.

O auto-update Linux exige `SBP_LINUX_UPDATE_FEED_URL` e `SBP_LINUX_UPDATE_PUBLIC_KEY` com uma chave PEM confiável do publicador. O feed e seu hash são verificados; os bytes pendentes são novamente validados antes da substituição. O script de release só assina quando uma chave real está configurada. A opção `SBP_ENABLE_UNSIGNED_LINUX_UPDATE_FEED=true` é destinada a testes locais, não à distribuição confiável.

### macOS

A implementação nativa exige macOS 13 ou superior. O pacote de desenvolvimento contém uma `.app` produzida para a arquitetura da máquina que o compilou; não é um binário universal. Por padrão, a assinatura é ad hoc. Developer ID e notarização exigem credenciais reais e etapas de distribuição adicionais. Não há atualizador macOS implementado.

Sem notarização, o macOS bloqueia a primeira abertura do ZIP baixado. Se você confia na origem do arquivo, tente abrir uma vez e depois clique em **Abrir Mesmo Assim**, em **Ajustes do Sistema → Privacidade e Segurança**. A [Apple explica o caminho e o risco](https://support.apple.com/pt-br/102445).

## Compilar e testar

Para Windows/Linux, use o SDK .NET 8. Para a implementação SwiftUI, use macOS com Swift 5.9 ou superior/Xcode compatível. O Steam é necessário para validar dados e ações reais; os testes automatizados usam fixtures e serviços simulados.

```powershell
# Na raiz do repositório, em Windows:
dotnet restore SteamBacklogPicker.sln
dotnet build SteamBacklogPicker.sln -c Release --no-restore
dotnet test SteamBacklogPicker.sln -c Release --no-build
dotnet run --project src/Presentation/SteamBacklogPicker.UI/SteamBacklogPicker.UI.csproj
```

```bash
# Linux: compile a apresentação Avalonia e execute sua suíte.
dotnet restore tests/Presentation/SteamBacklogPicker.Linux.Tests/SteamBacklogPicker.Linux.Tests.csproj
dotnet test tests/Presentation/SteamBacklogPicker.Linux.Tests/SteamBacklogPicker.Linux.Tests.csproj -c Release --no-restore
dotnet run --project src/Presentation/SteamBacklogPicker.Linux/SteamBacklogPicker.Linux.csproj

# macOS: SwiftPM resolve a dependência zstd fixada em Package.resolved.
swift package resolve
swift build
swift test
swift run SteamBacklogPickerMac
```

O workflow comum testa .NET em Windows/Linux; o job Windows executa a suíte WPF. Os testes Avalonia headless verificam controles, bindings, QR e capas sem abrir janelas. Nos três clientes, parte da suíte abre as páginas em uma janela com uma biblioteca fictícia e as usa pelo teclado; no Windows e no Linux, também pelo mouse. Os testes de troca de binário Linux são explicitamente ignorados em Windows. O job macOS compila/testa o pacote Swift, gera a `.app` de desenvolvimento, percorre o aplicativo empacotado com uma biblioteca inventada, pelo teclado e pelo mouse, confere os arquivos que ele exporta e guarda uma imagem de cada página. As regras do sorteio, do Raio-X, da biblioteca e da exportação existem em C# e em Swift, e as duas suítes leem os mesmos casos de `tests/TestUtilities/SharedCases`: mudar uma regra só de um lado quebra um teste. Outro teste compara os textos dos três clientes e acusa o que só um lado mostra. Uma compilação cruzada ou um teste headless não substitui o smoke test no sistema de destino.

## Gerar pacotes

Os comandos abaixo usam diretórios novos de saída e não removem resultados anteriores.

```powershell
# Windows: restore para win-x64, publish self-contained, pasta portátil, ZIP e SHA-256.
./scripts/package-windows.ps1 -Version 1.0.0 -OutputDirectory ./artifacts/windows-1.0.0

# Opcional: selecionar explicitamente um SDK sem alterar a instalação global.
./scripts/package-windows.ps1 -Version 1.0.0 -OutputDirectory ./artifacts/windows-isolated-1.0.0 -DotnetPath ./artifacts/audit/runtime/dotnet/dotnet.exe
```

```bash
# Linux: APPIMAGETOOL_PATH produz AppImage; sem ele, sai um executável portátil.
bash scripts/package-linux-appimage.sh 1.0.0 ./artifacts/linux-1.0.0

# macOS: assinatura ad hoc por padrão; MACOS_SIGNING_IDENTITY usa identidade existente.
bash scripts/package-macos-app.sh 1.0.0 ./artifacts/macos-1.0.0
```

O CI de `main` disponibiliza pacotes Windows/macOS e checksums como artifacts de build, com versão de candidato `0.0.0`. Tags no formato `vMAJOR.MINOR.PATCH` acionam o workflow `Release`: testes nativos Windows/Linux/macOS e empacotamento precisam passar antes da publicação. Windows ZIP, Linux AppImage, macOS ZIP por arquitetura e checksums são reunidos em um rascunho, publicado apenas quando completo. Uma release pública existente nunca é substituída automaticamente. As notas ficam em `docs/releases/<tag>.md`.

Se o GitHub não tiver uma máquina macOS para a execução da tag, nada é publicado, mas os pacotes Windows e Linux saem assim mesmo. Um Mac com o `gh` autenticado termina o resto, na raiz do repositório:

```bash
# Baixa os dois pacotes da execução da tag, testa e empacota o macOS. Não publica nada.
bash scripts/prepare-release-on-mac.sh v1.0.0 ./artifacts/release-1.0.0

# Confere as somas e publica os três pacotes juntos.
bash scripts/publish-release.sh v1.0.0 ./artifacts/release-1.0.0
```

Esse caminho não percorre as páginas do aplicativo empacotado, como faz o job macOS. Para percorrê-las antes de publicar, use `scripts/smoke-macos-app.swift`, que precisa do teclado e do mouse livres.

O workflow Linux usa appimagetool e runtime fixados e verifica os digests antes de executá-los. Builds locais sem URL pública não inventam um feed de atualização: use `SBP_LINUX_DOWNLOAD_URL` quando existir um destino real. O workflow `Package Linux` também pode ser executado manualmente para gerar um candidato sem publicar. Windows continua sem assinatura Authenticode; macOS tem assinatura ad-hoc de desenvolvimento, sem Developer ID/notarização. O feed Linux só é assinado quando `SBP_LINUX_UPDATE_PRIVATE_KEY` está configurado.

## Privacidade e limites

A telemetria .NET exige consentimento explícito e começa desativada. Logs opcionais ficam no perfil do usuário; falta de permissão para esse destino não impede a inicialização. Consultas de catálogo/capas e login Steam são funcionalidades de rede separadas da telemetria. O app não armazena senha, QR ou token em seu banco de catálogo.

O protocolo `steam://` delega execução e instalação ao Steam. O app não contorna DRM, limitações do Steam Families ou requisitos de compatibilidade. A composição padrão .NET faz descoberta local sem carregar automaticamente DLLs de jogos para obter Steamworks. Notificações, acesso à instalação, login real e empacotamento precisam de validação no sistema de destino. Veja [a validação por plataforma](docs/testing/platform-fixes-validation.md) para evidências, dependências fixadas e limites da distribuição.
