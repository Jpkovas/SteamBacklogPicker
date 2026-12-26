import Foundation

/// Names for the genre and tag identifiers found in Steam's local files, which carry numbers only.
/// They come from store-vocabulary.tsv, which the other apps embed. A test keeps both lists equal.
enum StoreVocabulary {
    struct Term: Equatable {
        let english: String
        let portuguese: String

        func name(in language: AppLanguage) -> String {
            language == .portuguese ? portuguese : english
        }
    }

    static let genres = parse(genreLines)
    static let tags = parse(tagLines)

    /// Nil for identifiers created by Steam after this list was collected.
    static func genreName(_ id: Int, language: AppLanguage) -> String? {
        genres[id]?.name(in: language)
    }

    /// Nil for identifiers created by Steam after this list was collected.
    static func tagName(_ id: Int, language: AppLanguage) -> String? {
        tags[id]?.name(in: language)
    }

    private static func parse(_ lines: String) -> [Int: Term] {
        var terms: [Int: Term] = [:]
        for line in lines.split(separator: "\n") {
            let fields = line.split(separator: "|").map(String.init)
            guard fields.count == 3, let id = Int(fields[0]) else { continue }
            terms[id] = Term(english: fields[1], portuguese: fields[2])
        }
        return terms
    }

    private static let genreLines = """
        1|Action|Ação
        2|Strategy|Estratégia
        3|RPG|RPG
        4|Casual|Casual
        9|Racing|Corrida
        18|Sports|Esportes
        23|Indie|Indie
        25|Adventure|Aventura
        28|Simulation|Simulação
        29|Massively Multiplayer|Multijogador Massivo
        37|Free To Play|Gratuitos para Jogar
        70|Early Access|Acesso Antecipado
        """

    private static let tagLines = """
        9|Strategy|Estratégia
        19|Action|Ação
        21|Adventure|Aventura
        84|Design & Illustration|Design e Ilustração
        87|Utilities|Utilitários
        113|Free to Play|Gratuito para Jogar
        122|RPG|RPG
        128|Massively Multiplayer|Multijogador Massivo
        492|Indie|Indie
        493|Early Access|Acesso Antecipado
        597|Casual|Casual
        599|Simulation|Simulação
        699|Racing|Corrida
        701|Sports|Esportes
        784|Video Production|Produção de Vídeo
        809|Photo Editing|Edição de Fotos
        872|Animation & Modeling|Animação e Modelagem
        1027|Audio Production|Produção de Áudio
        1036|Education|Educativo
        1445|Software Training|Software de Treinamento
        1616|Trains|Trens
        1621|Music|Música
        1625|Platformer|Plataforma
        1628|Metroidvania|Metroidvania
        1637|Dogs|Cachorros
        1643|Building|Construção
        1644|Driving|Direção
        1645|Tower Defense|Defesa de Torres
        1646|Hack and Slash|Hack and Slash
        1647|Western|Velho Oeste
        1651|Satire|Sátira
        1654|Relaxing|Relaxante
        1659|Zombies|Zumbis
        1662|Survival|Sobrevivência
        1663|FPS|Tiro em Primeira Pessoa (FPS)
        1664|Puzzle|Quebra-Cabeça
        1665|Match 3|Combinar 3
        1666|Card Game|Cartas
        1667|Horror|Terror
        1669|Moddable|Compatível com Mods
        1670|4X|4X
        1671|Superhero|Super-Heróis
        1673|Aliens|Alienígenas
        1674|Typing|Digitação
        1676|RTS|Estratégia em Tempo Real (RTS)
        1677|Turn-Based|Em Turnos
        1678|War|Guerra
        1680|Heist|Assalto
        1681|Pirates|Piratas
        1684|Fantasy|Fantasia
        1685|Co-op|Cooperativo
        1687|Stealth|Furtivo
        1688|Ninja|Ninja
        1693|Classic|Clássico
        1695|Open World|Mundo Aberto
        1697|Third Person|Terceira Pessoa
        1698|Point & Click|Apontar e Clicar
        1702|Crafting|Fabricação
        1708|Tactical|Tático
        1710|Surreal|Surrealista
        1714|Psychedelic|Psicodélico
        1716|Roguelike|Roguelike
        1717|Hex Grid|Grade Hexagonal
        1718|MOBA|MOBA
        1719|Comedy|Comédia
        1720|Dungeon Crawler|Explorador de Calabouços
        1721|Psychological Horror|Terror Psicológico
        1723|Action RTS|Estratégia em Tempo Real com Ação
        1730|Sokoban|Sokoban
        1732|Voxel|Voxel
        1734|Fast-Paced|Ritmo Rápido
        1738|Hidden Object|Objetos Ocultos
        1741|Turn-Based Strategy|Estratégia em Turnos
        1742|Story Rich|Boa Trama
        1743|Fighting|Luta
        1746|Basketball|Basquete
        1751|Comic Book|História em Quadrinhos
        1752|Rhythm|Ritmo
        1753|Skateboarding|Skate
        1754|MMORPG|MMORPG
        1755|Space|Espacial
        1756|Great Soundtrack|Trilha Sonora Boa
        1759|Perma Death|Morte Permanente
        1770|Board Game|Jogo de Tabuleiro
        1773|Arcade|Arcade
        1774|Shooter|Tiro
        1775|PvP|Jogador x Jogador (PvP)
        1776|Espionage|Espionagem
        1777|Steampunk|Steampunk
        3796|Based On A Novel|Baseado em um Romance
        3798|Side Scroller|Câmera Lateral
        3799|Visual Novel|Romance Visual
        3810|Sandbox|Faça o que Quiser
        3813|Real Time Tactics|Tática em Tempo Real
        3814|Third-Person Shooter|Tiro em Terceira Pessoa
        3834|Exploration|Exploração
        3835|Post-apocalyptic|Pós-Apocalíptico
        3839|First-Person|Primeira Pessoa
        3841|Local Co-Op|Cooperativo Local
        3843|Online Co-Op|Cooperativo On-line
        3854|Lore-Rich|Enredo Rico
        3859|Multiplayer|Multijogador
        3871|2D|2D
        3877|Precision Platformer|Plataforma de Precisão
        3878|Competitive|Competitivo
        3916|Old School|Velha-Guarda
        3920|Cooking|Culinária
        3934|Immersive|Imersivo
        3942|Sci-fi|Ficção Científica
        3952|Gothic|Gótico
        3955|Character Action Game|Jogo de Ação Focado em Personagem
        3959|Roguelite|Roguelite
        3964|Pixel Graphics|Gráficos Pixelados
        3965|Epic|Épico
        3968|Physics|Física
        3978|Survival Horror|Terror de Sobrevivência
        3987|Historical|Histórico
        3993|Combat|Combate
        4004|Retro|Retrô
        4026|Difficult|Impiedoso
        4036|Parkour|Parkour
        4046|Dragons|Dragões
        4057|Magic|Mágica
        4064|Thriller|Thriller
        4085|Anime|Anime
        4094|Minimalist|Minimalista
        4102|Combat Racing|Corrida com Combate
        4106|Action-Adventure|Ação / Aventura
        4115|Cyberpunk|Cyberpunk
        4136|Funny|Engraçado
        4137|Transhumanism|Transumanismo
        4145|Cinematic|Cinematográfico
        4150|World War II|Segunda Guerra Mundial
        4155|Class-Based|Baseado em Classes
        4158|Beat 'em up|Porradaria
        4161|Real-Time|Tempo Real
        4166|Atmospheric|Atmosférico
        4168|Military|Militar
        4172|Medieval|Medieval
        4175|Realistic|Realístico
        4182|Singleplayer|Um Jogador
        4184|Chess|Xadrez
        4190|Addictive|Viciante
        4191|3D|3D
        4195|Cartoony|Cartunizado
        4202|Trading|Troca
        4231|Action RPG|RPG de Ação
        4234|Short|Curta-Metragem
        4236|Loot|Saques
        4242|Episodic|Episódico
        4252|Stylized|Estilizado
        4255|Shoot 'Em Up|Mandando Bala
        4291|Spaceships|Naves Espaciais
        4295|Futuristic|Futurista
        4305|Colorful|Colorido
        4325|Turn-Based Combat|Combate em Turnos
        4328|City Builder|Construção de Cidades
        4342|Dark|Sombrio
        4345|Gore|Violência Detalhada
        4364|Grand Strategy|Grande Estratégia
        4400|Abstract|Abstrato
        4434|JRPG|JRPG
        4474|CRPG|CRPG
        4486|Choose Your Own Adventure|Escolha a sua Aventura
        4508|Co-op Campaign|Campanha Cooperativa
        4520|Farming|Rural
        4535|Dwarves|Anões
        4559|Quick-Time Events|Eventos Rápidos
        4562|Cartoon|Desenho Animado
        4598|Alternate History|História Alternativa
        4604|Dark Fantasy|Fantasia Sombria
        4608|Swordplay|Espada
        4637|Top-Down Shooter|SHMUP com Visão Superior
        4667|Violent|Violento
        4684|Wargame|Jogo de Guerra
        4695|Economy|Economia
        4711|Replay Value|Alta Rejogabilidade
        4726|Cute|Fofo
        4736|2D Fighter|Luta 2D
        4747|Character Customization|Personalização de Personagem
        4758|Twin Stick Shooter|Controle com Alavanca Dupla
        4777|Spectacle fighter|Luta Espetacular
        4791|Top-Down|Visão Superior
        4821|Mechs|Mechas
        4835|6DOF|Seis Graus de Liberdade
        4840|4 Player Local|Local para 4 Jogadores
        4845|Capitalism|Capitalismo
        4852|Billiards|Sinuca
        4878|Parody|Paródia
        4885|Bullet Hell|Inferno de Balas
        4947|Romance|Romance
        4975|2.5D|2,5D
        4994|Naval Combat|Combate Naval
        5030|Dystopian|Distópico
        5055|eSports|eSports
        5125|Procedural Generation|Geração Procedural
        5154|Score Attack|Pontos, Pontos, Pontos!
        5160|Dinosaurs|Dinossauros
        5179|Cold War|Guerra Fria
        5186|Psychological|Psicológico
        5230|Sequel|Sequência
        5300|God Game|Jogo de Divindade
        5348|Mod|Mod
        5350|Family Friendly|Para Toda a Família
        5363|Destruction|Destruição
        5372|Conspiracy|Conspiração
        5379|2D Platformer|Plataforma 2D
        5382|World War I|Primeira Guerra Mundial
        5390|Time Attack|Corrida Contra o Tempo
        5395|3D Platformer|Plataforma 3D
        5407|Benchmark|Teste de Desempenho
        5411|Beautiful|Bonito
        5432|Programming|Programação
        5502|Hacking|Hacker
        5537|Puzzle Platformer|Plataforma com Quebra-Cabeça
        5547|Arena Shooter|Tiro em Arena
        5608|Emotional|Comovente
        5613|Detective|Detetive
        5652|Collectathon|Colete Tudo
        5673|Modern|Moderno
        5708|Remake|Remake
        5711|Team-Based|Baseado em Equipes
        5716|Mystery|Mistério
        5727|Baseball|Beisebol
        5752|Robots|Robôs
        5765|Gun Customization|Personalização de Armas
        5794|Science|Ciência
        5796|Bullet Time|Parar o Tempo
        5851|Isometric|Isométrico
        5900|Walking Simulator|Simulador de Caminhada
        5914|Tennis|Tênis
        5923|Dark Humor|Humor Ácido
        5941|Reboot|Remontagem
        5981|Mining|Mineração
        6041|Horses|Cavalos
        6052|Noir|Noir
        6054|Elves|Elfos
        6129|Logic|Lógica
        6214|Birds|Aves
        6276|Inventory Management|Gerenciamento de Inventário
        6310|Diplomacy|Diplomacia
        6378|Crime|Crime
        6426|Choices Matter|Você Decide
        6506|3D Fighter|Luta 3D
        6621|Pinball|Pinball
        6625|Time Manipulation|Manipulação de Tempo
        6650|Nudity|Nudez
        6691|1990's|Anos 90
        6702|Mars|Marte
        6730|PvE|Jogador X Ambiente (PvE)
        6815|Hand-drawn|Desenhado à Mão
        6835|Poker|Pôquer
        6869|Nonlinear|Não Linear
        6910|Naval|Naval
        6915|Martial Arts|Artes Marciais
        6948|Rome|Roma
        6971|Multiple Endings|Vários Finais
        7038|Golf|Golfe
        7107|Real-Time with Pause|Tempo Real com Pausa
        7108|Party|Em Grupos
        7178|Party Game|Reúna a Galera
        7208|Female Protagonist|Protagonista Mulher
        7250|Linear|Linear
        7309|Skiing|Esqui
        7328|Bowling|Boliche
        7332|Base Building|Construção de Bases
        7368|Local Multiplayer|Multijogador Local
        7423|Sniper|Franco-Atirador
        7432|Lovecraftian|Lovecraftiano
        7481|Controller|Controle
        7556|Dice|Dados
        7569|Grid-Based Movement|Movimento em Grade
        7622|Offroad|Estrada de Terra
        7702|Narrative|Narrativa
        7743|1980s|Anos 80
        7926|Artificial Intelligence|Inteligência Artificial
        7948|Soundtrack|Trilha Sonora
        8013|Software|Software
        8075|TrackIR|TrackIR
        8093|Minigames|Minijogos
        8122|Level Editor|Editor de Níveis
        8253|Music-Based Procedural Generation|Musical Procedural
        8369|Investigation|Investigação
        8666|Runner|Corredor
        8945|Resource Management|Gerenciamento de Recursos
        9130|Hentai|Hentai
        9157|Underwater|Subaquático
        9204|Immersive Sim|Simulador Imersivo
        9271|Trading Card Game|Jogo de Cartas
        9541|Demons|Demônios
        9551|Dating Sim|Simulador de Encontros
        9564|Hunting|Caça
        9592|Dynamic Narration|Narração Dinâmica
        9626|Animals|Animais
        9803|Snow|Neve
        10235|Life Sim|Simulador de Vida Real
        10383|Transportation|Transportes
        10397|Memes|Memes
        10437|Trivia|Perguntas e Respostas
        10617|Samurai|Samurai
        10679|Time Travel|Viagem no Tempo
        10695|Party-Based RPG|RPG de Grupos
        10808|Supernatural|Sobrenatural
        10816|Split Screen|Tela Dividida
        11014|Interactive Fiction|Ficção Interativa
        11095|Boss Rush|Duelo contra Chefões
        11104|Vehicular Combat|Combate com Veículos
        11123|Mouse Only|Só Mouse
        11333|Villain Protagonist|Protagonista Vilão
        11634|Vikings|Vikings
        12057|Tutorial|Tutorial
        12095|Sexual Content|Conteúdo Sexual
        12190|Boxing|Boxe
        12472|Management|Gerenciamento
        12686|Vampires|Vampiros
        13070|Solitaire|Solitário
        13276|Tanks|Tanques
        13382|Archery|Arco e Flecha
        13577|Sailing|Navegação
        13782|Experimental|Experimental
        13906|Game Development|Desenvolvimento de Jogos
        14139|Turn-Based Tactics|Tática por Turnos
        14720|Nostalgia|Nostalgia
        14906|Intentionally Awkward Controls|Controles Intencionalmente Bizarros
        15045|Flight|Voo
        15277|Philosophical|Filosófico
        15564|Fishing|Pesca
        15868|Motocross|Motocross
        15954|Silent Protagonist|Protagonista Mudo
        16094|Mythology|Mitologia
        16250|Gambling|Jogos de Azar
        16598|Space Sim|Simulador Espacial
        16689|Time Management|Gerenciamento de Tempo
        17015|Werewolves|Lobisomens
        17305|Strategy RPG|RPG de Estratégia
        17337|Lemmings|Lemmings
        17389|Tabletop|Jogo de Mesa
        17770|Asynchronous Multiplayer|Multijogador Assíncrono
        17894|Cats|Gatos
        18594|FMV|FMV
        19568|Cycling|Ciclismo
        19780|Submarine|Submarino
        19995|Dark Comedy|Humor Pesado
        20486|Wolves|Lobos
        21006|Underground|Subterrâneo
        21635|Language Learning|Aprendizado de Idiomas
        21725|Tactical RPG|RPG Tático
        21978|VR|RV
        22602|Agriculture|Agricultura
        22955|Mini Golf|Minigolfe
        23491|Cleaning|Limpeza
        24003|Word Game|Jogo de Palavras
        25085|Touch-Friendly|Controle por Toque
        25959|Wuxia|Wuxia
        26921|Political Sim|Simulador Político
        27758|Voice Control|Controle por Voz
        28444|Snowboarding|Snowboard
        29482|Souls-like|Soulslike
        30358|Nature|Natureza
        31275|Text-Based|Baseado em Texto
        31579|Otome|Otome
        32322|Deckbuilding|Montagem de Decks
        33572|Mahjong|Mahjong
        35079|Job Simulator|Simulador de Emprego
        37376|Falling Blocks|Blocos que Caem
        42089|Jump Scare|Jump Scare
        42152|Dialogue Heavy|Rico em Diálogos
        42804|Action Roguelike|Roguelike de Ação
        44868|LGBTQ+|LGBTQIA+
        46348|Zoo|Zoológico
        47827|Wrestling|Luta Livre
        49213|Rugby|Rugby
        52406|Cult|Cultos
        56690|On-Rails Shooter|Tiro sobre Trilhos
        61357|Electronic Music|Música Eletrônica
        71389|Spelling|Soletração
        87918|Farming Sim|Simulador Rural
        91114|Shop Keeper|Gerenciamento de Lojas
        96359|Skating|Patinação (e Skate)
        97070|Assassins|Assassinos
        97376|Cozy|Aconchegante
        117648|8-bit Music|Música Estilo 8 Bits
        123332|Bikes|Bicicletas (e Motocicletas)
        129761|ATV|ATV
        150626|Gaming|Jogos
        158638|Cricket|Críquete
        176981|Battle Royale|Battle Royale
        180368|Faith|Fé
        189941|Instrumental Music|Música Instrumental
        198631|Mystery Dungeon|Calabouço Misterioso
        198913|Motorbike|Motocicletas
        220585|Colony Sim|Simulador de Colônias
        252854|BMX|BMX
        255534|Automation|Automação
        323922|Musou|Musou
        324176|Hockey|Hóquei
        337964|Rock Music|Rock
        353880|Looter Shooter|Tiro com Saques
        454187|Traditional Roguelike|Roguelike Tradicional
        507423|Foxes|Raposas
        552282|Wholesome|Do Bem
        560542|Incremental|Incremental
        603297|Hardware|Hardware
        615955|Idler|Progressão Ociosa
        620519|Hero Shooter|Tiro de Heróis
        723991|Bullet Heaven|Paraíso de Balas
        745697|Social Deduction|Dedução Social
        760247|Xianxia|Xianxia
        769306|Escape Room|Fuja da Sala
        776177|360 Video|Vídeo em 360°
        791774|Card Battler|Batalha com Cartas
        847164|Volleyball|Vôlei
        856791|Asymmetric VR|RV Assimétrico
        889937|Decorating|Decoração
        916648|Creature Collector|Coleção de Criaturas
        1023537|Boomer Shooter|Tiro de Tiozão
        1084988|Auto Battler|Batalha Automática
        1091588|Roguelike Deckbuilder|Montagem de Decks Roguelike
        1100686|Outbreak Sim|Simulador de Epidemias
        1100687|Automobile Sim|Simulador Automobilístico
        1100688|Medical Sim|Simulador Médico
        1100689|Open World Survival Craft|Sobrevivência em Mundo Aberto
        1199779|Extraction Shooter|Tiro de Extração
        1220528|Hobby Sim|Simulador de Passatempo
        1239876|Organizing|Organização
        1254546|Football (Soccer)|Futebol
        1254552|Football (American)|Futebol Americano
        1320952|Desktop Companion|Companheiro de Área de Trabalho
        1352486|Capybaras|Capivaras
        """
}
