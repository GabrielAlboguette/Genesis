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
db/                        scripts SQL do banco, em ordem (001, 002, ...)
fonte/homebrewery.md       texto do livro (baixado do Homebrewery)
tools/                     geradores do livro e das habilidades
docs/backup.md             como funciona e como restaurar o backup
src/Genesis.Web/           site (Blazor WebAssembly)
  Services/AuthService.cs  login (Neon Auth)
  Services/DataApi.cs      acesso ao banco (Neon Data API)
  wwwroot/appsettings.json endereços do Neon
.github/workflows/         deploy automático no GitHub Pages
```

Site: https://gabrielalboguette.github.io/Genesis/

## Fases

1. [x] Contas e banco
2. [x] Esqueleto do site (login, esqueci a senha, deploy)
3. [x] Ficha do jogador (planilha 2.4) e painel do GM
4. [x] Skills e rolagens (extraídas do Homebrewery por tools/extrair_skills.py)
5. [x] Painel do GM (fichas, liberar classes/raças, log de rolagens)
6. [x] Livro do sistema (gerado por tools/gerar_livro.py a partir do Homebrewery)

## Atualizar o livro

Na aba **Actions**, escolha **Atualizar livro do Homebrewery** → **Run workflow**. O GitHub baixa o
texto do Homebrewery, gera de novo o livro e as habilidades da ficha e publica o site.

## Recursos extras

- **Rolagens:** vantagem/desvantagem, bônus situacional, rolagem secreta (só o GM vê), destaque de 20 e 1 natural
- **Combate** (`/combate`): iniciativa, turnos, dano/cura (Barreira absorve primeiro), condições, NPCs ocultos
- **NPCs e monstros** (`/npcs`, só o GM): atributos, ataques e rolagens
- **Subir de nível guiado** na ficha
- **Loja** (`/loja` e aba Loja da ficha) com Korins — itens extraídos do livro por `tools/extrair_loja.py`
- **Retrato** do personagem e **ficha para imprimir/PDF** (`/ficha/{id}/imprimir`)
- **Campanha** (`/campanha`): diário de sessões, quests, lore revelada aos poucos e notas privadas do GM
- **Discord:** rolagens públicas enviadas para o canal (webhook no Painel do GM)
- **Backup** semanal criptografado (ver `docs/backup.md`)
