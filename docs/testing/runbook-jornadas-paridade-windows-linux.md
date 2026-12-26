# Runbook manual – Jornadas equivalentes (Windows/Linux/macOS)

Objetivo: executar jornadas de usuário críticas e validar paridade funcional entre clientes.

## Jornadas e critérios de aceite

| Jornada | Passos (todas as plataformas) | Resultado esperado |
| --- | --- | --- |
| Filtrar biblioteca | Abrir filtros, aplicar tags + instalado, confirmar contagem de resultados | Contagem e comportamento coerentes com os filtros aplicados |
| Sortear jogo | Acionar sorteio, repetir 3 vezes | Cada sorteio retorna título válido sem travar a UI |
| Buscar e classificar | Abrir a Biblioteca, buscar por nome, classificar pelo teclado e desfazer | Mesma lista em todas as plataformas, e a classificação volta ao valor anterior |
| Conectar a família | Em Configurações, conectar ao Steam e aprovar o QR pelo celular | Jogos da família aparecem como compartilhados, e nenhuma credencial fica em disco |
| Exportar a biblioteca | Logo depois da sincronização, exportar em CSV e em JSON | A mesma quantidade de jogos nos dois arquivos, com `ownership` preenchido |
| Abrir jogo | Com um jogo sorteado, acionar `Abrir no Steam` | Cliente Steam recebe comando para o appid correto |
| Modo offline | Fechar rede/usar Steam offline, repetir sorteio e leitura de biblioteca | App usa cache local e informa fallback sem erro crítico |
| Logs e diagnóstico | Forçar erro controlado (ex.: caminho inválido) e revisar log | Log local registra falha com contexto útil |

## Procedimento de execução

1. Executar todas as jornadas no Windows.
2. Repetir os mesmos passos no Linux.
3. Repetir os mesmos passos no macOS usando o cliente SwiftUI.
4. Comparar saídas e classificar cada jornada como:
   - **Paridade total**
   - **Paridade com diferença temporária**
   - **Sem paridade**

## Regra para diferenças temporárias

Quando houver "Paridade com diferença temporária", abrir item em `CHANGES.md` com a convenção de portabilidade definida em `docs/requirements.md` (incluindo data-alvo de convergência).

## Evidências mínimas

- Tabela preenchida com status por jornada.
- Captura/log para qualquer diferença encontrada.
- Link para item de portabilidade no changelog quando aplicável.
- Para macOS, anexar também o resultado de `docs/testing/macos-port-checklist.md`.
