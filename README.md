# Contas de Casa — banco local com Docker

PostgreSQL 16 rodando no Docker, com 3 tabelas independentes, functions de total, views
e uma **interface web** para adicionar, editar e excluir linhas.

```
contas-casa/
├── docker-compose.yml
├── init/
│   ├── 01_schema.sql   tabelas, functions de total, views
│   ├── 02_crud.sql     functions de adicionar / editar / excluir
│   └── 03_pagas_fora_do_total.sql  contas pagas não entram no total
└── web/                interface web (Python + Flask)
```

## Como subir

```bash
docker compose up -d --build
```

Depois abra **http://localhost:8000** no navegador.

Na primeira vez, os scripts da pasta `init/` criam tudo automaticamente.
Os dados ficam salvos no volume `dados_contas` (não somem ao desligar o container).

> Troque a senha: crie um arquivo `.env` na mesma pasta com
> `POSTGRES_PASSWORD=sua_senha_aqui`
> (use só letras, números, `-` e `_` na senha; caracteres como `@`, `:` e `/` atrapalham a conexão da interface web).

### Já tinha o banco rodando da versão anterior?

O `init/` só roda com o banco vazio, então aplique o script novo uma vez (seus dados continuam lá):

```bash
docker cp init/02_crud.sql contas_casa_db:/tmp/02_crud.sql
docker exec contas_casa_db psql -U casa -d contas_casa -f /tmp/02_crud.sql
docker compose up -d --build
```

## Interface web (http://localhost:8000)

- **Abas** para Contas de casa, Pessoas físicas, Dívidas e a Planilha completa.
- **Adicionar:** preencha a última linha da tabela e clique em *Adicionar* (ou aperte Enter).
- **Editar:** clique em *Editar*, mude os campos, clique em *Salvar* (Enter salva, Esc cancela).
- **Excluir:** clique em *Excluir* e confirme.
- **Pago / Pendente:** clique no selo da conta para alternar.
- **Novo mês:** o botão marca todas as contas de casa como pendentes de novo.
- **+1 parcela:** em Dívidas, avança a parcela depois de pagar.
- No topo ficam os totais de cada tabela e o total geral (vindos das functions do banco).

Se digitar algo inválido (dia 40, valor negativo, parcela maior que o total, nome vazio),
aparece um aviso explicando o problema e nada é salvo.

## Outros jeitos de acessar

- **Adminer (tabelas "cruas"):** http://localhost:8080
  Sistema: PostgreSQL · Servidor: `db` · Usuário: `casa` · Senha: a do `.env` · Base: `contas_casa`
- **Pelo terminal:**
  ```bash
  docker exec -it contas_casa_db psql -U casa -d contas_casa
  ```
- Ou qualquer cliente (DBeaver, pgAdmin) em `localhost:5432`.

## Tabelas

| Tabela | Colunas |
|---|---|
| `contas_casa` | nome, valor, dia_pagamento, pago (true/false) |
| `pessoas_fisicas` | nome, valor_a_pagar |
| `dividas` | nome, valor_parcela, dia_parcela, parcela_atual, total_parcelas, valor_total |

## Functions de adicionar / editar / excluir (02_crud.sql)

São as que a interface web usa, mas dá para chamar direto no SQL:

```sql
SELECT fn_adicionar_conta_casa('Energia', 230.50, 10, false);  -- devolve o id
SELECT fn_editar_conta_casa(1, 'Energia', 240.00, 10, true);
SELECT fn_excluir_conta_casa(1);
SELECT fn_marcar_pago(1, true);
SELECT fn_zerar_pagos();                                       -- novo mês

SELECT fn_adicionar_pessoa('João', 150);
SELECT fn_editar_pessoa(1, 'João', 200);
SELECT fn_excluir_pessoa(1);

-- nome, valor_parcela, dia, parcela_atual, total_parcelas, valor_total
SELECT fn_adicionar_divida('Geladeira', 250, 20, 3, 10, 2500);
SELECT fn_editar_divida(1, 'Geladeira', 250, 20, 4, 10, 2500);
SELECT fn_excluir_divida(1);
SELECT fn_avancar_parcela(1);
```

## Exemplos com SQL puro

```sql
-- Inserir
INSERT INTO contas_casa (nome, valor, dia_pagamento, pago) VALUES ('Energia', 230.50, 10, false);
INSERT INTO pessoas_fisicas (nome, valor_a_pagar) VALUES ('João', 150);
INSERT INTO dividas (nome, valor_parcela, dia_parcela, parcela_atual, total_parcelas, valor_total)
VALUES ('Geladeira', 250, 20, 3, 10, 2500);

-- Marcar conta como paga
UPDATE contas_casa SET pago = true WHERE nome = 'Energia';

-- Avançar parcela da dívida
UPDATE dividas SET parcela_atual = parcela_atual + 1 WHERE nome = 'Geladeira';

-- Zerar o "pago" no início do mês
UPDATE contas_casa SET pago = false;
```

## Functions (totais)

```sql
SELECT fn_total_contas_casa();     -- só as contas de casa PENDENTES (pagas não entram)
SELECT fn_total_contas_pagas();    -- quanto já foi pago (informativo)
SELECT fn_total_pessoas_fisicas();
SELECT fn_total_dividas();
SELECT fn_total_geral();      -- tudo somado
```

## Views (imprimir as tabelas)

```sql
SELECT * FROM vw_contas_casa;         -- contas + linha de TOTAL
SELECT * FROM vw_pessoas_fisicas;     -- pessoas + linha de TOTAL
SELECT * FROM vw_dividas;             -- dívidas + linha de TOTAL
SELECT * FROM vw_planilha_completa;   -- tudo junto + TOTAL GERAL
SELECT * FROM vw_resumo;              -- total por categoria + geral
```

## Backup

```bash
docker exec contas_casa_db pg_dump -U casa contas_casa > backup.sql
```

## Observação

Os scripts de `init/` só rodam quando o volume está vazio. Se quiser recriar
tudo do zero (**apaga os dados**): `docker compose down -v && docker compose up -d --build`.

Se mexer nos arquivos da pasta `web/`, rode `docker compose up -d --build` para atualizar a interface.

-----------------------------------------------------------------------------

Backup


docker exec contas_casa_db pg_dump -U casa -d contas_casa --clean --if-exists -f /tmp/backup.sql
docker cp contas_casa_db:/tmp/backup.sql ".\backup-contas.sql"


docker cp ".\backup-contas.sql" contas_casa_db:/tmp/backup.sql
docker exec contas_casa_db psql -U casa -d contas_casa -f /tmp/backup.sql
