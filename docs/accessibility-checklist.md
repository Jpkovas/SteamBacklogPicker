# Checklist de Acessibilidade

Vale para os clientes Windows (WPF) e Linux (Avalonia). Os itens marcados com **teste** quebram a suíte se regredirem; os outros precisam de revisão manual a cada entrega.

## Controles interativos
- [x] Todo botão, seletor, caixa de texto e caixa de seleção tem nome acessível, em todas as páginas e com os filtros abertos. **teste**
- [x] Nenhum texto ou controle fica cortado na horizontal na menor janela permitida. **teste**
- [x] O botão **Escolher para mim** expõe `AutomationProperties.HelpText` com o efeito do comando. **teste no WPF**
- [x] A seleção de coleção tem nome e texto de ajuda. **teste no WPF**
- [x] Os modos de sorteio são botões de rádio: o leitor de tela anuncia o nome, a descrição e qual está ativo.
- [x] Biblioteca e Histórico funcionam só com o teclado: setas percorrem, Enter abre, Shift+F10 ou a tecla de menu classifica, e o foco continua na linha. **teste**
- [x] O Duelo é jogável do começo ao fim com as setas e Backspace. **teste**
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
- [x] Movimento reduzido do Windows e do GNOME desliga microinterações e o suspense do sorteio. `SBP_REDUCED_MOTION=1` força o mesmo resultado, e o suspense também pode ser desligado em Configurações.
- [x] As datas do histórico e o texto das listas fechadas acompanham o idioma da interface quando ele muda. **teste**

## Testes e validação
- [x] `MainWindowAccessibilityTests` confere os atributos no XAML; `WorkspaceWindowTests`, nas duas suítes, usa a janela real.
- [ ] Revisar com um leitor de tela de verdade (Narrador ou NVDA no Windows, Orca no Linux). Os testes conferem nomes e papéis, não a experiência de ouvir a tela.
