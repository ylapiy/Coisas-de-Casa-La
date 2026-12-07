"""Interface web das Contas de Casa.

API simples em Flask que chama as functions do banco (init/02_crud.sql)
e serve a tela em static/index.html.
"""
import os

import psycopg
from flask import Flask, jsonify, request
from psycopg.rows import dict_row

DSN = os.environ.get(
    "DATABASE_URL", "postgresql://casa:troque_esta_senha@db:5432/contas_casa"
)

app = Flask(__name__, static_folder="static", static_url_path="")


# ---------------------------------------------------------------------------
# Configuração de cada tabela: campos aceitos e as functions SQL usadas
# ---------------------------------------------------------------------------
TABELAS = {
    "contas_casa": {
        "campos": ["nome", "valor", "dia_pagamento", "pago"],
        "listar": "SELECT * FROM contas_casa ORDER BY dia_pagamento, nome, id",
        "adicionar": "SELECT fn_adicionar_conta_casa(%(nome)s::text, %(valor)s::numeric,"
                     " %(dia_pagamento)s::int, %(pago)s::boolean) AS id",
        "editar": "SELECT fn_editar_conta_casa(%(id)s::int, %(nome)s::text, %(valor)s::numeric,"
                  " %(dia_pagamento)s::int, %(pago)s::boolean)",
        "excluir": "SELECT fn_excluir_conta_casa(%(id)s::int)",
    },
    "pessoas_fisicas": {
        "campos": ["nome", "valor_a_pagar"],
        "listar": "SELECT * FROM pessoas_fisicas ORDER BY nome, id",
        "adicionar": "SELECT fn_adicionar_pessoa(%(nome)s::text, %(valor_a_pagar)s::numeric) AS id",
        "editar": "SELECT fn_editar_pessoa(%(id)s::int, %(nome)s::text, %(valor_a_pagar)s::numeric)",
        "excluir": "SELECT fn_excluir_pessoa(%(id)s::int)",
    },
    "dividas": {
        "campos": ["nome", "valor_parcela", "dia_parcela",
                   "parcela_atual", "total_parcelas", "valor_total"],
        "listar": "SELECT * FROM dividas ORDER BY dia_parcela, nome, id",
        "adicionar": "SELECT fn_adicionar_divida(%(nome)s::text, %(valor_parcela)s::numeric,"
                     " %(dia_parcela)s::int, %(parcela_atual)s::int, %(total_parcelas)s::int,"
                     " %(valor_total)s::numeric) AS id",
        "editar": "SELECT fn_editar_divida(%(id)s::int, %(nome)s::text, %(valor_parcela)s::numeric,"
                  " %(dia_parcela)s::int, %(parcela_atual)s::int, %(total_parcelas)s::int,"
                  " %(valor_total)s::numeric)",
        "excluir": "SELECT fn_excluir_divida(%(id)s::int)",
    },
    "historico": {
        "campos": ["mes", "valor_total", "observacao"],
        # o mês vai para a tela como texto 'AAAA-MM' (formato do campo de mês)
        "listar": "SELECT id, to_char(mes, 'YYYY-MM') AS mes, valor_total, observacao"
                  " FROM historico_mensal ORDER BY historico_mensal.mes DESC",
        "adicionar": "SELECT fn_adicionar_historico(%(mes)s::text, %(valor_total)s::numeric,"
                     " %(observacao)s::text) AS id",
        "editar": "SELECT fn_editar_historico(%(id)s::int, %(mes)s::text, %(valor_total)s::numeric,"
                  " %(observacao)s::text)",
        "excluir": "SELECT fn_excluir_historico(%(id)s::int)",
    },
}


def sql(query, params=None):
    """Executa uma consulta e devolve as linhas (se houver)."""
    with psycopg.connect(DSN, row_factory=dict_row) as conn:
        with conn.cursor() as cur:
            cur.execute(query, params or {})
            return cur.fetchall() if cur.description else []


def limpar(valor):
    """Campos vazios viram NULL, para o banco devolver a mensagem certa."""
    if isinstance(valor, str):
        valor = valor.strip()
        if valor == "":
            return None
        # aceita "1.234,56" ou "1234,56" vindos do formulário
        if "," in valor and valor.replace(".", "").replace(",", "").lstrip("-").isdigit():
            valor = valor.replace(".", "").replace(",", ".")
    return valor


def dados_do_formulario(tabela):
    corpo = request.get_json(silent=True) or {}
    return {campo: limpar(corpo.get(campo)) for campo in TABELAS[tabela]["campos"]}


def tabela_ou_404(tabela):
    if tabela not in TABELAS:
        return jsonify(erro=f"Tabela '{tabela}' não existe."), 404
    return None


# ---------------------------------------------------------------------------
# Erros do banco voltam como mensagem amigável
# ---------------------------------------------------------------------------
@app.errorhandler(psycopg.Error)
def erro_banco(e):
    msg = getattr(e.diag, "message_primary", None) or str(e)
    if isinstance(e, psycopg.errors.InvalidTextRepresentation):
        msg = "Algum campo numérico está com um valor inválido."
    elif isinstance(e, psycopg.errors.NumericValueOutOfRange):
        msg = "Algum número está grande demais."
    elif isinstance(e, psycopg.OperationalError):
        msg = "Não consegui conectar ao banco de dados. Ele está rodando?"
        return jsonify(erro=msg), 503
    return jsonify(erro=msg), 400


# ---------------------------------------------------------------------------
# Rotas
# ---------------------------------------------------------------------------
@app.get("/")
def inicio():
    return app.send_static_file("index.html")


@app.get("/api/resumo")
def resumo():
    linha = sql("""
        SELECT fn_total_contas_casa()      AS contas_casa,
               fn_total_contas_pagas()     AS contas_pagas,
               fn_total_pessoas_fisicas()  AS pessoas_fisicas,
               fn_total_dividas()          AS dividas,
               fn_total_geral()            AS total_geral
    """)[0]
    return jsonify(linha)


@app.get("/api/planilha")
def planilha():
    return jsonify(sql("SELECT * FROM vw_planilha_completa"))


@app.get("/api/<tabela>")
def listar(tabela):
    if (r := tabela_ou_404(tabela)):
        return r
    return jsonify(sql(TABELAS[tabela]["listar"]))


@app.post("/api/<tabela>")
def adicionar(tabela):
    if (r := tabela_ou_404(tabela)):
        return r
    novo_id = sql(TABELAS[tabela]["adicionar"], dados_do_formulario(tabela))[0]["id"]
    return jsonify(id=novo_id), 201


@app.put("/api/<tabela>/<int:id_>")
def editar(tabela, id_):
    if (r := tabela_ou_404(tabela)):
        return r
    dados = dados_do_formulario(tabela)
    dados["id"] = id_
    sql(TABELAS[tabela]["editar"], dados)
    return jsonify(ok=True)


@app.delete("/api/<tabela>/<int:id_>")
def excluir(tabela, id_):
    if (r := tabela_ou_404(tabela)):
        return r
    sql(TABELAS[tabela]["excluir"], {"id": id_})
    return jsonify(ok=True)


# Ações rápidas ---------------------------------------------------------------
@app.post("/api/contas_casa/<int:id_>/pago")
def marcar_pago(id_):
    pago = bool((request.get_json(silent=True) or {}).get("pago", True))
    sql("SELECT fn_marcar_pago(%(id)s::int, %(pago)s::boolean)", {"id": id_, "pago": pago})
    return jsonify(ok=True)


@app.post("/api/contas_casa/zerar_pagos")
def zerar_pagos():
    qtd = sql("SELECT fn_zerar_pagos() AS qtd")[0]["qtd"]
    return jsonify(qtd=qtd)


@app.post("/api/contas_casa/fechar_mes")
def fechar_mes():
    """Salva o total das contas de casa no histórico do mês escolhido e zera os pagos."""
    mes = limpar((request.get_json(silent=True) or {}).get("mes"))
    total = sql("SELECT fn_fechar_mes(%(mes)s::text) AS total", {"mes": mes})[0]["total"]
    return jsonify(mes=mes, total=total)


@app.post("/api/dividas/<int:id_>/avancar")
def avancar_parcela(id_):
    sql("SELECT fn_avancar_parcela(%(id)s::int)", {"id": id_})
    return jsonify(ok=True)


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8000, debug=True)
