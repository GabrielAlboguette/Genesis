# Backup do banco

O workflow **Backup do banco** (`.github/workflows/backup.yml`) roda toda segunda-feira e também
pelo botão **Run workflow** na aba **Actions**. Ele gera um arquivo `genesis-AAAA-MM-DD.dump.gpg`,
criptografado com a senha `BACKUP_SENHA`, e guarda por 90 dias como artefato da execução.

O arquivo é criptografado porque o repositório é público: sem a senha, ninguém consegue abrir.

## Configuração (uma vez)

Em **Settings → Secrets and variables → Actions → New repository secret**:

| Nome | Valor |
|---|---|
| `NEON_DATABASE_URL` | Connection string do Neon (botão **Connect** no painel do projeto `genesis`) |
| `BACKUP_SENHA` | Uma senha forte só sua. **Guarde-a**: sem ela o backup não abre. |

## Restaurar

1. Baixe o artefato na execução do workflow (aba Actions) e descompacte o `.zip`.
2. Descriptografe: `gpg -d genesis-AAAA-MM-DD.dump.gpg > banco.dump` (pede a `BACKUP_SENHA`).
3. Restaure num banco vazio:
   `pg_restore --no-owner --no-privileges -d "<connection string>" banco.dump`

Além disso, o Neon guarda algumas horas de histórico do banco e foi criado um snapshot manual
(`backup-manual-2026-12-14`) no painel do Neon, em **Backup & Restore**.
