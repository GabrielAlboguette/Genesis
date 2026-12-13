# Genesis
Meu sistema de RPG de mesa — **Gênesis: Ascension**.

Site com as regras do sistema, as skills com rolagens e as fichas dos jogadores.

## Como funciona

- **Front-end:** Blazor WebAssembly (C#), publicado no GitHub Pages
- **Banco + login:** Neon (Postgres) com Neon Auth e Data API — plano gratuito
- **Segurança:** Row Level Security no banco
  - cada jogador vê e edita só a própria ficha
  - o GM vê todas as fichas e todas as rolagens
  - os dados são sorteados no servidor (função `rolar()`), nunca no navegador

## Estrutura

```
db/   scripts SQL do banco, em ordem (001, 002, ...)
```

## Fases

1. [ ] Contas e banco
2. [ ] Esqueleto do site (login + deploy)
3. [ ] Ficha do jogador
4. [ ] Skills e rolagens
5. [ ] Painel do GM
6. [ ] Livro do sistema (regras e lore do Homebrewery)
