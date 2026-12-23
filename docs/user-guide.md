# Guia do usuário do Steam Backlog Picker

Este guia descreve os clientes Windows e Linux, que têm os mesmos recursos. O do macOS tem os mesmos modos de sorteio, o Duelo e o Raio-X; o que muda nele está em [No macOS](#no-macos).

## Primeiros passos

1. Instale ou extraia o pacote da sua plataforma, como explica o [README](../README.md#executar-um-pacote).
2. Abra o aplicativo em um computador onde o Steam já foi usado com a sua conta. Ele encontra a instalação sozinho.
3. Clique em **Escolher para mim**. É isso. O resto deste guia é para quem quer entender ou mandar no resultado.

O idioma segue o do sistema até você escolher outro em **Configurações**.

## Descobrir

### Modos de sorteio

O número ao lado de cada modo diz quantos jogos ele tem agora, já com a busca e os filtros aplicados.

| Modo | Quem entra |
| --- | --- |
| **Surpresa** | Todos, com a mesma chance. |
| **Curadoria** | Todos, com pesos. Sobem os que você quer jogar, os nunca abertos, os pouco jogados, os bem avaliados e os já instalados. Descem os que passaram de 20 horas, os mal avaliados e os jogados nas últimas duas semanas. |
| **Nunca abri** | Só os que não têm nenhuma sessão registrada. |
| **Segunda chance** | Até 5 horas de jogo e parados há pelo menos 3 meses. |
| **Continuar** | Jogados no último mês ou marcados como **Jogando**. |
| **Aclamados** | Pelo menos 90% de avaliações positivas, com avaliações suficientes para sustentar a nota, ou 85 no Metacritic. |
| **Sessão curta** | Um palpite por gêneros e tags, porque o Steam não informa duração. Entram casuais, corrida, esportes, arcade, puzzle, roguelike e parecidos. RPGs, mundos abertos e jogos de estratégia longos ficam de fora. |

Só a Curadoria mexe nas chances. Nos outros modos, todos os que entram têm a mesma.

### O resultado

- **Sorteado entre N jogos, com X% de chance** é a chance real que aquele jogo tinha no momento do sorteio.
- **Por que este?** lista os fatos que combinam com a escolha: nunca foi aberto, está parado há dois anos, tem 96% de avaliações positivas. Se não houver motivo especial, nada é inventado.
- A faixa de fatos mostra tempo de jogo, última sessão, avaliações, conquistas, gêneros, estúdio, lançamento, suporte a controle e Steam Deck. O que o Steam não informou não aparece.
- **Jogar** ou **Instalar** entrega o jogo ao cliente Steam. **Ver na loja** e **Ver no Steam** abrem a página dele no cliente.

O suspense antes da revelação é só teatro: o jogo já foi escolhido e gravado quando os nomes começam a passar. Dá para desligar em **Configurações**, e ele não aparece quando o sistema pede menos animação.

**Evitar repetições**, também em **Configurações**, percorre todos os candidatos antes de repetir algum.

### Sugestões de hoje

Mudam uma vez por dia e ficam estáveis até a virada. Usam os mesmos critérios da Curadoria. Classificar uma sugestão como concluída, por exemplo, troca só ela.

## Duelo

Até oito jogos do modo atual entram em uma chave. Você escolhe entre dois por vez até sobrar um: quartas de final, semifinal e final. Com menos jogos disponíveis a chave tem quatro ou dois.

Use **←** e **→** para escolher e **Backspace** para voltar. O vencedor vai para o histórico, como qualquer sorteio.

## Biblioteca

- **Busca**: nome, estúdio, gênero, tag ou App ID, com as palavras em qualquer ordem e sem se importar com acento, maiúscula ou pontuação. "stalker" encontra S.T.A.L.K.E.R.
- **Ordenação**: título, mais jogados, menos jogados, jogados por último, parados há mais tempo, mais bem avaliados, lançamentos recentes e maiores no disco. A escolha fica guardada.
- **Classificação**: o botão no fim de cada linha, o clique direito ou **Shift+F10** marcam o jogo como **Quero jogar**, **Jogando**, **Concluído**, **Mais tarde** ou **Oculto**. **Desfazer** recupera a última mudança.

A lista começa em **Para jogar**, que reúne os não classificados, os que você quer jogar e os que está jogando. Concluídos, adiados e ocultos aparecem ao trocar esse seletor. O sorteio usa a mesma lista: o que não está nela não é sorteado.

### Mais filtros

| Filtro | Observação |
| --- | --- |
| Tempo de jogo | Faixas de nunca aberto a mais de 100 horas |
| Gênero ou tag | Só lista o que existe na sua biblioteca, com a quantidade |
| Com quem | Só eu, no mesmo sofá, online ou cooperativo |
| Avaliação mínima | Porcentagem de avaliações positivas |
| Coleção | Suas coleções do Steam, inclusive as dinâmicas |
| Idioma e controle | Jogos no idioma da interface e com suporte a controle |
| Steam Deck e macOS | Exclui incompatíveis com o Deck ou exige versão para macOS |
| Tipos de conteúdo | Jogos, trilhas sonoras, softwares, ferramentas, vídeos e outros |

Um jogo sem a informação necessária fica fora do filtro correspondente. Sem dado, o aplicativo não chuta.

## Raio-X

Considera todos os jogos conhecidos, sem aplicar os filtros da tela, e ignora trilhas sonoras, ferramentas e outros conteúdos. Clique em uma barra para ver os jogos dela na Biblioteca.

| Bloco | Como é calculado |
| --- | --- |
| Porcentagem nunca aberta | Jogos sem sessão registrada, entre os que o Steam acompanha para a sua conta |
| Tempo de jogo e últimas 2 semanas | Somas do que o Steam registrou neste computador |
| Joias esquecidas | Aclamados com menos de 1 hora de jogo, exceto concluídos e ocultos |
| Ocupando espaço à toa | Instalados e nunca abertos, do maior para o menor |
| Previsão de término | A pilha nunca aberta, supondo 10 horas por jogo e o ritmo das últimas duas semanas |
| Você obedece o sorteio? | Quantos dos últimos 20 jogos sorteados tiveram uma sessão depois do sorteio |

Jogos sem registro de atividade ficam fora dos percentuais, e a página informa quantos são. Se a conta conectada não é a que usa o Steam neste computador, o tempo de jogo local não é atribuído a ela.

## Histórico

Guarda os últimos 200 sorteios e vitórias de duelo de cada conta. **Limpar histórico** apaga essa lista e não mexe nas classificações.

## Configurações

- **Conectar Steam** consulta a biblioteca da família depois que você aprova um código QR no aplicativo Steam. O aplicativo não vê a sua senha e guarda a sessão só na memória.
- **Atualizar nomes e capas pela internet** liga ou desliga o acesso à rede. Desligado, tudo funciona com o que já está no computador.
- **Exportar CSV** e **Exportar JSON** geram um arquivo com todos os jogos conhecidos, ignorando filtros.
- **Atalhos de teclado** lista todos eles.

### Formato da exportação

O JSON tem `schemaVersion` 2, data, conta, totais e a lista `games`. O CSV segue a RFC 4180, em UTF-8 sem BOM, com valores múltiplos separados por `|`. As colunas novas entram sempre no fim, para não quebrar planilhas existentes. Um valor vazio quer dizer que o Steam não informou, não que é zero.

| Colunas do CSV | Conteúdo |
| --- | --- |
| `steam_app_id`, `store`, `store_id`, `title` | Identificação |
| `ownership`, `install_state`, `category`, `backlog_status` | Acesso, instalação, tipo e a sua classificação |
| `size_on_disk_bytes`, `last_played_utc` | Tamanho instalado e última sessão |
| `deck_compatibility`, `platforms`, `collections`, `store_category_ids` | Compatibilidade, coleções e categorias da loja |
| `playtime_minutes`, `playtime_two_weeks_minutes` | Tempo de jogo total e recente |
| `achievements_unlocked`, `achievements_total` | Conquistas |
| `genres`, `tags` | Nomes em inglês, seja qual for o idioma da interface |
| `review_percentage`, `metacritic_score` | Avaliações |
| `release_date`, `developer`, `controller_support`, `languages` | Dados da loja |

## No macOS

O seletor no topo alterna entre **Descobrir**, **Duelo** e **Raio-X**. Os modos e os filtros ficam na lateral: instalados, Steam Deck, versão para macOS, tipo de conteúdo e coleção.

As regras são as deste guia, com uma diferença: o aplicativo do Mac não classifica jogos. Por isso, nele:

- A **Curadoria** considera só tempo de jogo, avaliações e instalação.
- **Continuar** reúne só os jogados no último mês.
- As joias esquecidas incluem os jogos que você já terminou ou não quer mais ver.

Também não há busca, sugestões do dia, página de histórico, exportação nem conexão com a biblioteca da família. Clicar em uma barra do Raio-X abre a lista dos jogos ali mesmo, e clicar em um deles leva para **Descobrir**. Os atalhos estão no [README](../README.md#uso-no-macos).

## Privacidade e arquivos

O aplicativo lê os arquivos do Steam e nunca os altera. O que ele grava fica no seu perfil:

| Conteúdo | Windows | Linux |
| --- | --- | --- |
| `settings.json`: filtros, modo e histórico do sorteio | `%APPDATA%\SteamBacklogPicker` | `~/.config/SteamBacklogPicker` |
| `backlog.json`: classificações e histórico por conta | `%LOCALAPPDATA%\SteamBacklogPicker\catalog` | `~/.local/share/SteamBacklogPicker/catalog` |
| `preferences.json`: idioma, ordenação e suspense | `%LOCALAPPDATA%\SteamBacklogPicker\catalog` | `~/.local/share/SteamBacklogPicker/catalog` |
| `catalog.db` e `snapshots`: nomes, dados da família e última leitura local | `%LOCALAPPDATA%\SteamBacklogPicker\catalog` | `~/.local/share/SteamBacklogPicker/catalog` |
| `artwork`: capas baixadas | `%LOCALAPPDATA%\SteamBacklogPicker` | `~/.local/share/SteamBacklogPicker` |

Para fazer backup do que é seu, copie `settings.json`, `backlog.json` e `preferences.json`. O resto é recriado.

No macOS, os filtros, o modo, o idioma e os últimos 50 sorteios ficam nas preferências do aplicativo, em `~/Library/Preferences/com.steambacklogpicker.mac.plist`. Os nomes consultados na loja ficam em `~/Library/Application Support/SteamBacklogPicker/steam-app-names.json`.

A telemetria começa desligada, e hoje a interface não tem nenhum controle que a ligue.

## Solução de problemas

- **A biblioteca está vazia.** Abra o Steam com a sua conta neste computador pelo menos uma vez e clique em **Sincronizar**. No Linux e no macOS, se o Steam está em uma pasta incomum, inicie o aplicativo com a variável `STEAM_PATH` apontando para ela.
- **Há jogos chamados `App 12345`.** O Steam ainda não guardou o nome deles neste computador. Ligue a atualização pela internet em **Configurações** e sincronize. No macOS a consulta é automática, e só ficam com número os itens que a própria Steam não descreve.
- **Faltam jogos da família.** Conecte a conta em **Configurações**. Mesmo assim, é o Steam que confirma se há uma cópia disponível na hora de jogar.
- **O Raio-X diz que não há histórico.** O tempo de jogo vem do perfil local. Entre no Steam com a sua conta neste computador e sincronize.
- **Faltam gêneros ou notas, ou Aclamados e Sessão curta estão vazios.** Esses dados vêm do cache do cliente Steam, o `appcache/appinfo.vdf`, que um programa de limpeza pode ter apagado. Abra o Steam e depois sincronize. Até lá, o jogo fica fora dos filtros e dos modos que dependem deles.
- **Quero menos animação.** O aplicativo respeita a preferência do Windows, a do macOS e a do GNOME. Em outros ambientes, defina `SBP_REDUCED_MOTION=1`.

## Suporte

Para bugs ou sugestões, abra uma issue no repositório com a versão do aplicativo, a plataforma e os passos para reproduzir. Confira antes se capturas e exportações não expõem a sua conta.
