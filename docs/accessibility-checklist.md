# Checklist de Acessibilidade

Vale para os três clientes. Os itens marcados com **teste** quebram a suíte do Windows e a do Linux se regredirem; o que a suíte do macOS confere está em [No macOS](#no-macos). O resto precisa de revisão manual a cada entrega.

## Controles interativos
- [x] Todo botão, seletor, caixa de texto e caixa de seleção tem nome acessível, em todas as páginas e com os filtros abertos. **teste**
- [x] Nenhum texto ou controle fica cortado na horizontal na menor janela permitida. **teste**
- [x] O botão **Escolher para mim** expõe `AutomationProperties.HelpText` com o efeito do comando. **teste no WPF**
- [x] A seleção de coleção tem nome e texto de ajuda. **teste no WPF**
- [x] Os modos de sorteio são botões de rádio: o leitor de tela anuncia o nome, a descrição e qual está ativo.
- [x] Biblioteca e Histórico funcionam só com o teclado: setas percorrem, Enter abre, Shift+F10 ou a tecla de menu classifica (no Mac, ⌥⌘1 a ⌥⌘5), e o foco continua na linha. **teste**
- [x] O Duelo é jogável do começo ao fim com as setas e Backspace (Delete no Mac). **teste**
- [x] Esc fecha primeiro a lista aberta, depois os filtros, e devolve o foco ao botão que os abriu. **teste**
- [x] O elemento com foco tem contorno visível, inclusive nas listas, nos modos e nas cartas do Duelo.

## Comunicação assistiva
- [x] A mensagem de status usa `AutomationProperties.LiveSetting="Polite"`: é lida sem interromper o que está sendo falado. **teste no WPF**
- [x] O progresso do Duelo ("Semifinal, duelo 1 de 2") também é anunciado como `Polite`.
- [x] Título e capa do jogo selecionado têm o nome do jogo. Cada fato, bloco e barra do Raio-X é lido como uma frase, com rótulo e valor juntos.
- [x] Os botões do Duelo dizem qual jogo escolhem, não só "Quero este".

## Ajustes de conteúdo
- [x] Situação de instalação, acesso e classificação aparecem em texto, nunca só por cor ou ícone.
- [x] As barras do Raio-X mostram o valor ao lado, então o tamanho da barra é complemento.
- [x] Um botão principal desabilitado continua legível.
- [x] Movimento reduzido do Windows, do macOS e do GNOME desliga microinterações e o suspense do sorteio. `SBP_REDUCED_MOTION=1` força o mesmo resultado, e o suspense também pode ser desligado em Configurações.
- [x] As datas do histórico e o texto das listas fechadas acompanham o idioma da interface quando ele muda. **teste**

## No macOS
- [x] `PageTests` confere que tudo cabe na menor janela, que o Duelo, a busca e a lista da Biblioteca respondem ao teclado e que a linha seguinte assume o lugar do jogo que saiu da lista.
- [x] `scripts/smoke-macos-app.swift` usa o aplicativo empacotado pela API de acessibilidade, a mesma do VoiceOver: só aperta o que está exposto ali e confere o nome do jogo sorteado, cada rodada do Duelo e o vencedor anunciados.
- [x] A mensagem de status e o progresso do Duelo são anunciados sem tirar o foco do lugar.
- [x] Verde, laranja e vermelho ficam em ícones, nunca nas letras: no tema claro do macOS eles não chegam a 3:1 como texto. Nenhuma informação usa a cor mais apagada do sistema.
- [ ] Nenhum teste automático procura controles sem nome no macOS, como os outros dois fazem. O roteiro imprime a árvore de acessibilidade de cada página para revisão.

## Testes e validação
- [x] `MainWindowAccessibilityTests` confere os atributos no XAML; `WorkspaceWindowTests`, nas duas suítes, usa a janela real.
- [ ] Revisar com um leitor de tela de verdade (Narrador ou NVDA no Windows, Orca no Linux, VoiceOver no macOS). Os testes conferem nomes e papéis, não a experiência de ouvir a tela.
