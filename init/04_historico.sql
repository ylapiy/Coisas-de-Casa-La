-- =========================================================
--  HISTÓRICO MENSAL das contas de casa
--  Guarda quanto as contas de casa somaram em cada mês.
--  É preenchido pelo botão "Fechar mês" da tela (fn_fechar_mes)
--  e também pode ser editado à mão.
--  Pode rodar este arquivo quantas vezes quiser.
-- =========================================================

CREATE TABLE IF NOT EXISTS historico_mensal (
    id             SERIAL PRIMARY KEY,
    mes            DATE          NOT NULL UNIQUE,      -- sempre o dia 1 do mês (ex.: 2026-12-01)
    valor_total    NUMERIC(12,2) NOT NULL CHECK (valor_total >= 0),
    observacao     VARCHAR(200),                       -- opcional (ex.: "luz alta por causa do calor")
    registrado_em  TIMESTAMPTZ   NOT NULL DEFAULT now(),
    CHECK (mes = date_trunc('month', mes)::date)       -- garante que é o dia 1
);


-- ---------------------------------------------------------
-- Validações
-- ---------------------------------------------------------

-- Aceita '2026-12' (formato do campo de mês da tela) ou '2026-12-15'
-- e devolve sempre o dia 1 daquele mês.
CREATE OR REPLACE FUNCTION fn_validar_mes(p_mes TEXT)
RETURNS DATE LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE v_mes DATE;
BEGIN
    IF p_mes IS NULL OR trim(p_mes) = '' THEN
        RAISE EXCEPTION 'O mês é obrigatório.';
    END IF;
    BEGIN
        IF trim(p_mes) ~ '^\d{4}-\d{1,2}$' THEN
            v_mes := to_date(trim(p_mes) || '-01', 'YYYY-MM-DD');
        ELSE
            v_mes := date_trunc('month', trim(p_mes)::date)::date;
        END IF;
    EXCEPTION WHEN OTHERS THEN
        RAISE EXCEPTION 'Mês inválido: "%". Use o formato AAAA-MM (ex.: 2026-12).', p_mes;
    END;
    IF extract(year FROM v_mes) NOT BETWEEN 2000 AND 2100 THEN
        RAISE EXCEPTION 'Ano fora do esperado: %.', extract(year FROM v_mes);
    END IF;
    RETURN v_mes;
END $$;

CREATE OR REPLACE FUNCTION fn_validar_observacao(p_obs TEXT)
RETURNS TEXT LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF length(trim(p_obs)) > 200 THEN
        RAISE EXCEPTION 'A observação pode ter no máximo 200 caracteres.';
    END IF;
    RETURN NULLIF(trim(p_obs), '');   -- vazio vira NULL
END $$;


-- ---------------------------------------------------------
-- Adicionar / editar / excluir à mão
-- ---------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_adicionar_historico(p_mes TEXT, p_valor NUMERIC, p_obs TEXT DEFAULT NULL)
RETURNS INTEGER LANGUAGE plpgsql AS $$
DECLARE v_id INTEGER; v_mes DATE := fn_validar_mes(p_mes);
BEGIN
    INSERT INTO historico_mensal (mes, valor_total, observacao)
    VALUES (v_mes, fn_validar_valor(p_valor, 'Gasto no mês'), fn_validar_observacao(p_obs))
    RETURNING id INTO v_id;
    RETURN v_id;
EXCEPTION WHEN unique_violation THEN
    RAISE EXCEPTION 'Já existe um registro para %. Edite a linha que já existe.', to_char(v_mes, 'MM/YYYY');
END $$;

CREATE OR REPLACE FUNCTION fn_editar_historico(p_id INTEGER, p_mes TEXT, p_valor NUMERIC, p_obs TEXT DEFAULT NULL)
RETURNS VOID LANGUAGE plpgsql AS $$
DECLARE v_mes DATE := fn_validar_mes(p_mes);
BEGIN
    UPDATE historico_mensal
       SET mes         = v_mes,
           valor_total = fn_validar_valor(p_valor, 'Gasto no mês'),
           observacao  = fn_validar_observacao(p_obs)
     WHERE id = p_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Registro % do histórico não encontrado.', p_id;
    END IF;
EXCEPTION WHEN unique_violation THEN
    RAISE EXCEPTION 'Já existe outro registro para %.', to_char(v_mes, 'MM/YYYY');
END $$;

CREATE OR REPLACE FUNCTION fn_excluir_historico(p_id INTEGER)
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    DELETE FROM historico_mensal WHERE id = p_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Registro % do histórico não encontrado.', p_id;
    END IF;
END $$;


-- ---------------------------------------------------------
-- FECHAR O MÊS (botão "Fechar mês" da tela)
--  1. Soma TODAS as contas de casa (pagas e pendentes) = gasto do mês
--  2. Salva no histórico (se o mês já existir, atualiza o valor)
--  3. Marca todas as contas como pendentes para o mês seguinte
-- Tudo acontece junto: se algo der erro, nada é alterado.
-- ---------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_fechar_mes(p_mes TEXT)
RETURNS NUMERIC LANGUAGE plpgsql AS $$
DECLARE
    v_mes   DATE := fn_validar_mes(p_mes);
    v_total NUMERIC;
BEGIN
    SELECT COALESCE(SUM(valor), 0) INTO v_total FROM contas_casa;

    INSERT INTO historico_mensal (mes, valor_total)
    VALUES (v_mes, v_total)
    ON CONFLICT (mes) DO UPDATE
        SET valor_total   = EXCLUDED.valor_total,
            registrado_em = now();          -- a observação que já existia é mantida

    UPDATE contas_casa SET pago = FALSE WHERE pago;

    RETURN v_total;
END $$;


-- ---------------------------------------------------------
-- View: histórico com a variação em relação ao mês anterior
-- ---------------------------------------------------------
CREATE OR REPLACE VIEW vw_historico_mensal AS
SELECT to_char(mes, 'MM/YYYY')                            AS mes,
       valor_total,
       valor_total - LAG(valor_total) OVER (ORDER BY mes) AS diferenca,
       round(100.0 * (valor_total - LAG(valor_total) OVER (ORDER BY mes))
             / NULLIF(LAG(valor_total) OVER (ORDER BY mes), 0), 1) AS variacao_pct,
       observacao
FROM historico_mensal
ORDER BY historico_mensal.mes;
