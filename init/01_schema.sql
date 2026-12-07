-- =========================================================
--  BANCO: contas_casa
--  3 tabelas independentes (sem relacionamento entre elas)
-- =========================================================

-- ---------------------------------------------------------
-- 1) CONTAS DE CASA
-- ---------------------------------------------------------
CREATE TABLE contas_casa (
    id             SERIAL PRIMARY KEY,
    nome           VARCHAR(100)  NOT NULL,
    valor          NUMERIC(12,2) NOT NULL CHECK (valor >= 0),
    dia_pagamento  SMALLINT      NOT NULL CHECK (dia_pagamento BETWEEN 1 AND 31),
    pago           BOOLEAN       NOT NULL DEFAULT FALSE
);

-- ---------------------------------------------------------
-- 2) PESSOAS FÍSICAS
-- ---------------------------------------------------------
CREATE TABLE pessoas_fisicas (
    id             SERIAL PRIMARY KEY,
    nome           VARCHAR(100)  NOT NULL,
    valor_a_pagar  NUMERIC(12,2) NOT NULL CHECK (valor_a_pagar >= 0)
);

-- ---------------------------------------------------------
-- 3) DÍVIDAS
-- ---------------------------------------------------------
CREATE TABLE dividas (
    id              SERIAL PRIMARY KEY,
    nome            VARCHAR(100)  NOT NULL,                      -- ex.: "Empréstimo banco"
    valor_parcela   NUMERIC(12,2) NOT NULL CHECK (valor_parcela >= 0),
    dia_parcela     SMALLINT      NOT NULL CHECK (dia_parcela BETWEEN 1 AND 31),
    parcela_atual   SMALLINT      NOT NULL CHECK (parcela_atual >= 1),  -- parcela a ser paga
    total_parcelas  SMALLINT      NOT NULL CHECK (total_parcelas >= 1),
    valor_total     NUMERIC(12,2) NOT NULL CHECK (valor_total >= 0),
    CHECK (parcela_atual <= total_parcelas)
);


-- =========================================================
--  FUNCTIONS DE TOTAL
-- =========================================================

-- Total das contas de casa (só as que ainda não foram pagas)
CREATE FUNCTION fn_total_contas_casa()
RETURNS NUMERIC LANGUAGE sql STABLE AS $$
    SELECT COALESCE(SUM(valor), 0) FROM contas_casa WHERE NOT pago;
$$;

-- Total a pagar para pessoas físicas
CREATE FUNCTION fn_total_pessoas_fisicas()
RETURNS NUMERIC LANGUAGE sql STABLE AS $$
    SELECT COALESCE(SUM(valor_a_pagar), 0) FROM pessoas_fisicas;
$$;

-- Total das dívidas (soma do valor total de cada dívida)
CREATE FUNCTION fn_total_dividas()
RETURNS NUMERIC LANGUAGE sql STABLE AS $$
    SELECT COALESCE(SUM(valor_total), 0) FROM dividas;
$$;

-- Total geral: tudo somado
CREATE FUNCTION fn_total_geral()
RETURNS NUMERIC LANGUAGE sql STABLE AS $$
    SELECT fn_total_contas_casa()
         + fn_total_pessoas_fisicas()
         + fn_total_dividas();
$$;


-- =========================================================
--  VIEWS
-- =========================================================

-- Uma view para cada tabela, com linha de TOTAL no final
CREATE VIEW vw_contas_casa AS
SELECT id, nome, valor, dia_pagamento, pago
FROM (
    SELECT 0 AS ord, id::TEXT AS id, nome, valor, dia_pagamento,
           CASE WHEN pago THEN 'Sim' ELSE 'Não' END AS pago
    FROM contas_casa
    UNION ALL
    SELECT 1, '', 'TOTAL', fn_total_contas_casa(), NULL, NULL
) t
ORDER BY ord, dia_pagamento, nome;

CREATE VIEW vw_pessoas_fisicas AS
SELECT id, nome, valor_a_pagar
FROM (
    SELECT 0 AS ord, id::TEXT AS id, nome, valor_a_pagar FROM pessoas_fisicas
    UNION ALL
    SELECT 1, '', 'TOTAL', fn_total_pessoas_fisicas()
) t
ORDER BY ord, nome;

CREATE VIEW vw_dividas AS
SELECT id, nome, valor_parcela, dia_parcela, parcela, valor_total
FROM (
    SELECT 0 AS ord, id::TEXT AS id, nome, valor_parcela, dia_parcela,
           parcela_atual || '/' || total_parcelas AS parcela, valor_total
    FROM dividas
    UNION ALL
    SELECT 1, '', 'TOTAL', NULL, NULL, NULL, fn_total_dividas()
) t
ORDER BY ord, dia_parcela, nome;

-- A planilha completa: as 3 tabelas juntas + TOTAL GERAL no final
CREATE VIEW vw_planilha_completa AS
SELECT categoria, nome, valor, dia, situacao
FROM (
    SELECT 1 AS ord, 'Conta de casa' AS categoria, nome,
           valor, dia_pagamento AS dia,
           CASE WHEN pago THEN 'Pago' ELSE 'Pendente' END AS situacao
    FROM contas_casa
    UNION ALL
    SELECT 2, 'Pessoa física', nome, valor_a_pagar, NULL, NULL
    FROM pessoas_fisicas
    UNION ALL
    SELECT 3, 'Dívida', nome, valor_total, dia_parcela,
           'Parcela ' || parcela_atual || '/' || total_parcelas
           || ' de R$ ' || valor_parcela
    FROM dividas
    UNION ALL
    SELECT 4, '=== TOTAL GERAL ===', NULL, fn_total_geral(), NULL, NULL
) t
ORDER BY ord, dia NULLS LAST, nome;

-- Resumo rápido: total por categoria + total geral
CREATE VIEW vw_resumo AS
SELECT 'Contas de casa'  AS categoria, fn_total_contas_casa()     AS total
UNION ALL SELECT 'Pessoas físicas', fn_total_pessoas_fisicas()
UNION ALL SELECT 'Dívidas',         fn_total_dividas()
UNION ALL SELECT 'TOTAL GERAL',     fn_total_geral();
