-- =========================================================
--  Contas de casa marcadas como PAGAS não entram mais no total.
--  fn_total_contas_casa (e por consequência fn_total_geral,
--  vw_contas_casa, vw_planilha_completa e vw_resumo) passam a
--  somar só as contas pendentes.
--  Pode rodar este arquivo quantas vezes quiser.
-- =========================================================

-- Total das contas de casa = só o que ainda falta pagar
CREATE OR REPLACE FUNCTION fn_total_contas_casa()
RETURNS NUMERIC LANGUAGE sql STABLE AS $$
    SELECT COALESCE(SUM(valor), 0) FROM contas_casa WHERE NOT pago;
$$;

-- Quanto já foi pago no mês (só para informação, não entra em nenhum total)
CREATE OR REPLACE FUNCTION fn_total_contas_pagas()
RETURNS NUMERIC LANGUAGE sql STABLE AS $$
    SELECT COALESCE(SUM(valor), 0) FROM contas_casa WHERE pago;
$$;

-- Rótulos das views deixam claro que é o valor a pagar
CREATE OR REPLACE VIEW vw_contas_casa AS
SELECT id, nome, valor, dia_pagamento, pago
FROM (
    SELECT 0 AS ord, id::TEXT AS id, nome, valor, dia_pagamento,
           CASE WHEN pago THEN 'Sim' ELSE 'Não' END AS pago
    FROM contas_casa
    UNION ALL
    SELECT 1, '', 'TOTAL A PAGAR', fn_total_contas_casa(), NULL, NULL
) t
ORDER BY ord, dia_pagamento, nome;

CREATE OR REPLACE VIEW vw_resumo AS
SELECT 'Contas de casa (a pagar)' AS categoria, fn_total_contas_casa() AS total
UNION ALL SELECT 'Pessoas físicas', fn_total_pessoas_fisicas()
UNION ALL SELECT 'Dívidas',         fn_total_dividas()
UNION ALL SELECT 'TOTAL GERAL',     fn_total_geral();
