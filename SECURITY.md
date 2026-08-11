# 🔐 Política de Segurança

Este repositório é um **artefato acadêmico** (SBSeg 2026 — Call for Artifacts). Durante o período de avaliação, vulnerabilidades devem ser reportadas **em privado**.

## Reportando uma vulnerabilidade

**Não** abra uma issue pública para vulnerabilidades enquanto o artefato estiver em avaliação.

Envie um e-mail para **vjr.joseroberto@gmail.com** com:

- Descrição do problema e impacto potencial;
- Passos para reprodução (de preferência com um PoC);
- Branch/versão e ambiente utilizado;
- Severidade estimada (se souber).

## Expectativa de resposta

| Etapa       | Prazo            |
| ----------- | ---------------- |
| Confirmação | até 2 dias úteis |
| Análise     | até 7 dias úteis |

Após a correção, o problema é divulgado com crédito ao reportante (se desejado).

## Escopo

- **Coberto:** as correções de hardening deste fork (reentrância, timelock no `diamondCut`, RBAC por token) e o restante do código do repositório.
- **Fora do escopo:** o código do projeto base de [Renan Corrêa](https://github.com/renancorreadev/diamond-erc3643-protocol) também pode ser reportado diretamente ao mantenedor original.

## Boas práticas

- Não exponha chaves privadas; use carteira descartável na testnet.
- Teste preferencialmente na rede local (Anvil) ou no Docker Compose.
