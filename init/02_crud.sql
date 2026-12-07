-- =========================================================
--  FUNCTIONS PARA ADICIONAR / EDITAR / EXCLUIR LINHAS
--  Usadas pela interface web, mas também funcionam direto no SQL.
--  Pode rodar este arquivo quantas vezes quiser (CREATE OR REPLACE).
-- =========================================================

-- ---------------------------------------------------------
-- Validações comuns (mensagens em português)
-- ---------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_validar_nome(p_nome TEXT)
RETURNS TEXT LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF p_nome IS NULL OR trim(p_nome) = '' THEN
        RAISE EXCEPTION 'O nome é obrigatório.';
    END IF;
    IF length(trim(p_nome)) > 100 THEN
        RAISE EXCEPTION 'O nome pode ter no máximo 100 caracteres.';
    END IF;
    RETURN trim(p_nome);
END $$;

CREATE OR REPLACE FUNCTION fn_validar_valor(p_valor NUMERIC, p_campo TEXT)
RETURNS NUMERIC LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF p_valor IS NULL THEN
        RAISE EXCEPTION 'O campo "%" é obrigatório.', p_campo;
    END IF;
    IF p_valor < 0 THEN
        RAISE EXCEPTION 'O campo "%" não pode ser negativo.', p_campo;
    END IF;
    RETURN round(p_valor, 2);
END $$;

CREATE OR REPLACE FUNCTION fn_validar_dia(p_dia INTEGER)
RETURNS INTEGER LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF p_dia IS NULL OR p_dia NOT BETWEEN 1 AND 31 THEN
        RAISE EXCEPTION 'O dia precisa ser um número de 1 a 31.';
    END IF;
    RETURN p_dia;
END $$;


-- =========================================================
--  CONTAS DE CASA
-- =========================================================
CREATE OR REPLACE FUNCTION fn_adicionar_conta_casa(
    p_nome TEXT, p_valor NUMERIC, p_dia INTEGER, p_pago BOOLEAN DEFAULT FALSE)
RETURNS INTEGER LANGUAGE plpgsql AS $$
DECLARE v_id INTEGER;
BEGIN
    INSERT INTO contas_casa (nome, valor, dia_pagamento, pago)
    VALUES (fn_validar_nome(p_nome),
            fn_validar_valor(p_valor, 'Valor'),
            fn_validar_dia(p_dia),
            COALESCE(p_pago, FALSE))
    RETURNING id INTO v_id;
    RETURN v_id;
END $$;

CREATE OR REPLACE FUNCTION fn_editar_conta_casa(
    p_id INTEGER, p_nome TEXT, p_valor NUMERIC, p_dia INTEGER, p_pago BOOLEAN)
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    UPDATE contas_casa
       SET nome          = fn_validar_nome(p_nome),
           valor         = fn_validar_valor(p_valor, 'Valor'),
           dia_pagamento = fn_validar_dia(p_dia),
           pago          = COALESCE(p_pago, FALSE)
     WHERE id = p_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Conta de casa % não encontrada.', p_id;
    END IF;
END $$;

CREATE OR REPLACE FUNCTION fn_excluir_conta_casa(p_id INTEGER)
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    DELETE FROM contas_casa WHERE id = p_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Conta de casa % não encontrada.', p_id;
    END IF;
END $$;

-- Marca uma conta como paga / não paga
CREATE OR REPLACE FUNCTION fn_marcar_pago(p_id INTEGER, p_pago BOOLEAN DEFAULT TRUE)
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    UPDATE contas_casa SET pago = COALESCE(p_pago, TRUE) WHERE id = p_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Conta de casa % não encontrada.', p_id;
    END IF;
END $$;

-- Começo do mês: marca todas as contas como "não pago". Retorna quantas mudaram.
CREATE OR REPLACE FUNCTION fn_zerar_pagos()
RETURNS INTEGER LANGUAGE plpgsql AS $$
DECLARE v_qtd INTEGER;
BEGIN
    UPDATE contas_casa SET pago = FALSE WHERE pago;
    GET DIAGNOSTICS v_qtd = ROW_COUNT;
    RETURN v_qtd;
END $$;


-- =========================================================
--  PESSOAS FÍSICAS
-- =========================================================
CREATE OR REPLACE FUNCTION fn_adicionar_pessoa(p_nome TEXT, p_valor NUMERIC)
RETURNS INTEGER LANGUAGE plpgsql AS $$
DECLARE v_id INTEGER;
BEGIN
    INSERT INTO pessoas_fisicas (nome, valor_a_pagar)
    VALUES (fn_validar_nome(p_nome), fn_validar_valor(p_valor, 'Valor a pagar'))
    RETURNING id INTO v_id;
    RETURN v_id;
END $$;

CREATE OR REPLACE FUNCTION fn_editar_pessoa(p_id INTEGER, p_nome TEXT, p_valor NUMERIC)
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    UPDATE pessoas_fisicas
       SET nome          = fn_validar_nome(p_nome),
           valor_a_pagar = fn_validar_valor(p_valor, 'Valor a pagar')
     WHERE id = p_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Pessoa % não encontrada.', p_id;
    END IF;
END $$;

CREATE OR REPLACE FUNCTION fn_excluir_pessoa(p_id INTEGER)
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    DELETE FROM pessoas_fisicas WHERE id = p_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Pessoa % não encontrada.', p_id;
    END IF;
END $$;


-- =========================================================
--  DÍVIDAS
-- =========================================================
CREATE OR REPLACE FUNCTION fn_validar_parcelas(p_atual INTEGER, p_total INTEGER)
RETURNS VOID LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF p_total IS NULL OR p_total < 1 THEN
        RAISE EXCEPTION 'O total de parcelas precisa ser 1 ou mais.';
    END IF;
    IF p_atual IS NULL OR p_atual < 1 THEN
        RAISE EXCEPTION 'A parcela atual precisa ser 1 ou mais.';
    END IF;
    IF p_atual > p_total THEN
        RAISE EXCEPTION 'A parcela atual (%) não pode ser maior que o total de parcelas (%).',
                        p_atual, p_total;
    END IF;
END $$;

CREATE OR REPLACE FUNCTION fn_adicionar_divida(
    p_nome TEXT, p_valor_parcela NUMERIC, p_dia INTEGER,
    p_parcela_atual INTEGER, p_total_parcelas INTEGER, p_valor_total NUMERIC)
RETURNS INTEGER LANGUAGE plpgsql AS $$
DECLARE v_id INTEGER;
BEGIN
    PERFORM fn_validar_parcelas(p_parcela_atual, p_total_parcelas);
    INSERT INTO dividas (nome, valor_parcela, dia_parcela, parcela_atual, total_parcelas, valor_total)
    VALUES (fn_validar_nome(p_nome),
            fn_validar_valor(p_valor_parcela, 'Valor da parcela'),
            fn_validar_dia(p_dia),
            p_parcela_atual, p_total_parcelas,
            fn_validar_valor(p_valor_total, 'Valor total'))
    RETURNING id INTO v_id;
    RETURN v_id;
END $$;

CREATE OR REPLACE FUNCTION fn_editar_divida(
    p_id INTEGER, p_nome TEXT, p_valor_parcela NUMERIC, p_dia INTEGER,
    p_parcela_atual INTEGER, p_total_parcelas INTEGER, p_valor_total NUMERIC)
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    PERFORM fn_validar_parcelas(p_parcela_atual, p_total_parcelas);
    UPDATE dividas
       SET nome           = fn_validar_nome(p_nome),
           valor_parcela  = fn_validar_valor(p_valor_parcela, 'Valor da parcela'),
           dia_parcela    = fn_validar_dia(p_dia),
           parcela_atual  = p_parcela_atual,
           total_parcelas = p_total_parcelas,
           valor_total    = fn_validar_valor(p_valor_total, 'Valor total')
     WHERE id = p_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Dívida % não encontrada.', p_id;
    END IF;
END $$;

CREATE OR REPLACE FUNCTION fn_excluir_divida(p_id INTEGER)
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    DELETE FROM dividas WHERE id = p_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Dívida % não encontrada.', p_id;
    END IF;
END $$;

-- Paguei a parcela do mês: passa para a próxima
CREATE OR REPLACE FUNCTION fn_avancar_parcela(p_id INTEGER)
RETURNS VOID LANGUAGE plpgsql AS $$
DECLARE v_atual INTEGER; v_total INTEGER;
BEGIN
    SELECT parcela_atual, total_parcelas INTO v_atual, v_total
      FROM dividas WHERE id = p_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Dívida % não encontrada.', p_id;
    END IF;
    IF v_atual >= v_total THEN
        RAISE EXCEPTION 'Essa dívida já está na última parcela (%/%). Se já quitou, pode excluir a linha.',
                        v_atual, v_total;
    END IF;
    UPDATE dividas SET parcela_atual = parcela_atual + 1 WHERE id = p_id;
END $$;


-- =========================================================
--  Total ainda pendente nas contas de casa (usado no painel)
-- =========================================================
CREATE OR REPLACE FUNCTION fn_total_contas_pendentes()
RETURNS NUMERIC LANGUAGE sql STABLE AS $$
    SELECT COALESCE(SUM(valor), 0) FROM contas_casa WHERE NOT pago;
$$;
